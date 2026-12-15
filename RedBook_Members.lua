local addonName, ns = ...

-- Members & Officers: private officer marks and trials, guild birthdays, and former-member tracking.
-- Marks and the former-member list are stored on this client only and are never broadcast.

local TRIAL_DAYS = 14
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local DAYS_IN_MONTH = { 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local TAGS = {
    { key = "TRIAL", label = "Trial", color = "ff55bbff" },
    { key = "WARN", label = "Warning", color = "ffffa030" },
    { key = "WATCH", label = "Watch", color = "ffd4af37" },
    { key = "TRUSTED", label = "Reliable", color = "ff44dd88" },
    { key = "NOINVITE", label = "Do Not Invite", color = "ffff5555" },
}
local TAG_BY_KEY = {}
for _, tag in ipairs(TAGS) do TAG_BY_KEY[tag.key] = tag end

local function Say(text) print("|cffd9383a[The Red Book]|r " .. text) end

local function DB()
    ns.InitDB()
    RedBookDB.memberMarks = RedBookDB.memberMarks or {}
    RedBookDB.birthdays = RedBookDB.birthdays or {}
    RedBookDB.formerMembers = RedBookDB.formerMembers or {}
    RedBookDB.rosterSnapshot = RedBookDB.rosterSnapshot or {}
    return RedBookDB
end

local function IsOfficerSelf()
    return (ns.IsOfficer and ns.IsOfficer()) and true or false
end

-- Canonical spelling of a guild member (current or former) from any capitalization.
local function ResolveName(input)
    local wanted = ns.CleanName(input):lower()
    if wanted == "" then return nil end
    for i = 1, (GetNumGuildMembers() or 0) do
        local full = GetGuildRosterInfo(i)
        if full and ns.CleanName(full):lower() == wanted then return ns.CleanName(full) end
    end
    for name in pairs(DB().formerMembers) do
        if name:lower() == wanted then return name end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- Officer marks and trials (local only)
-- ---------------------------------------------------------------------------
function ns.SetMemberMark(name, tagKey, note)
    if not IsOfficerSelf() then return false, "Marks are officer-only." end
    if not TAG_BY_KEY[tagKey] then return false, "Unknown mark." end
    local resolved = ResolveName(name)
    if not resolved then return false, "That name is not in the guild roster." end
    local marks = DB().memberMarks
    marks[resolved] = marks[resolved] or {}
    marks[resolved][tagKey] = { note = tostring(note or ""):sub(1, 120), by = ns.GetPlayerFullName(), ts = time() }
    return true, resolved
end

function ns.ClearMemberMark(name, tagKey)
    local marks = DB().memberMarks
    local key = ns.CleanName(name)
    if marks[key] then
        marks[key][tagKey] = nil
        if next(marks[key]) == nil then marks[key] = nil end
    end
end

-- Sorted flat list of every mark: { name, tag, note, by, ts }.
function ns.ListMemberMarks()
    local out = {}
    for name, tags in pairs(DB().memberMarks) do
        for tagKey, mark in pairs(tags) do
            if TAG_BY_KEY[tagKey] then
                out[#out + 1] = { name = name, tag = tagKey, note = mark.note or "", by = mark.by or "", ts = tonumber(mark.ts) or 0 }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.tag ~= b.tag then return a.tag < b.tag end
        return a.name:lower() < b.name:lower()
    end)
    return out
end

function ns.TrialDay(mark, now)
    return math.floor(((now or time()) - (tonumber(mark.ts) or 0)) / 86400) + 1
end

-- ---------------------------------------------------------------------------
-- Birthdays (synced)
-- ---------------------------------------------------------------------------
local MONTH_LOOKUP = {}
for i, m in ipairs(MONTHS) do MONTH_LOOKUP[m:lower()] = i end

function ns.ParseBirthday(text)
    local s = tostring(text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local mm, dd = s:match("^(%d%d?)[/%-%.](%d%d?)$")
    if not mm then
        local mon, day = s:match("^(%a+)%s+(%d%d?)$")
        if not mon then day, mon = s:match("^(%d%d?)%s+(%a+)$") end
        mm, dd = mon and MONTH_LOOKUP[mon:sub(1, 3)], day
    end
    mm, dd = tonumber(mm), tonumber(dd)
    if not mm or not dd or mm < 1 or mm > 12 or dd < 1 or dd > DAYS_IN_MONTH[mm] then return nil end
    return string.format("%02d-%02d", mm, dd)
end

function ns.FormatBirthday(mmdd)
    local mm, dd = tostring(mmdd or ""):match("^(%d%d)-(%d%d)$")
    if not mm then return "" end
    return string.format("%s %d", MONTHS[tonumber(mm)] or "?", tonumber(dd))
end

local function DaysUntil(mmdd, now)
    local mm, dd = tostring(mmdd):match("^(%d%d)-(%d%d)$")
    if not mm then return nil end
    now = now or time()
    local t = date("*t", now)
    local today = time({ year = t.year, month = t.month, day = t.day, hour = 12 })
    local target = time({ year = t.year, month = tonumber(mm), day = tonumber(dd), hour = 12 })
    if target < today then target = time({ year = t.year + 1, month = tonumber(mm), day = tonumber(dd), hour = 12 }) end
    return math.floor((target - today) / 86400 + 0.5)
end

-- Birthdays sorted by how soon they come: { name, mmdd, days }.
function ns.GetUpcomingBirthdays(now)
    local out = {}
    for name, mmdd in pairs(DB().birthdays) do
        local days = DaysUntil(mmdd, now)
        if days then out[#out + 1] = { name = name, mmdd = mmdd, days = days } end
    end
    table.sort(out, function(a, b)
        if a.days ~= b.days then return a.days < b.days end
        return a.name:lower() < b.name:lower()
    end)
    return out
end

local function SendBirthday(name, mmdd)
    if ns.QueueGuildSync then ns.QueueGuildSync("BDAY|" .. name .. "|" .. (mmdd or "-")) end
end

function ns.SetBirthday(name, mmdd)
    local self = ns.GetPlayerFullName()
    local resolved = ResolveName(name) or ns.CleanName(name)
    if resolved:lower() ~= self:lower() and not IsOfficerSelf() then
        return false, "Only officers can set another member's birthday."
    end
    if mmdd and mmdd ~= "-" then
        if not ns.ParseBirthday(mmdd) then return false, "Use a date like 12/25 or Dec 25." end
        DB().birthdays[resolved] = mmdd
        SendBirthday(resolved, mmdd)
    else
        DB().birthdays[resolved] = nil
        SendBirthday(resolved, nil)
    end
    return true, resolved
end

-- Anyone may set their own birthday; only officers may set someone else's.
function ns.OnBirthdaySync(sender, name, mmdd)
    if not name or name == "" then return end
    local from, who = ns.CleanName(sender), ns.CleanName(name)
    if from:lower() ~= who:lower() and not (ns.IsOfficerName and ns.IsOfficerName(from)) then return end
    if mmdd == "-" or mmdd == nil or mmdd == "" then
        DB().birthdays[who] = nil
    elseif ns.ParseBirthday(mmdd) then
        DB().birthdays[who] = ns.ParseBirthday(mmdd)
    end
    if ns.RefreshOfficerDesk and ns.bookFrame and ns.bookFrame:IsShown() then ns.RefreshOfficerDesk(ns.bookFrame) end
end

local lastBirthdayReplay = 0
function ns.BroadcastBirthdays()
    if not IsOfficerSelf() or (time() - lastBirthdayReplay) < 60 then return end
    lastBirthdayReplay = time()
    local sent = 0
    for name, mmdd in pairs(DB().birthdays) do
        SendBirthday(name, mmdd)
        sent = sent + 1
        if sent >= 80 then break end
    end
end

function ns.AnnounceBirthdays()
    for _, entry in ipairs(ns.GetUpcomingBirthdays()) do
        if entry.days == 0 then Say("|cffffd100Today is " .. entry.name .. "'s birthday!|r")
        elseif entry.days == 1 then Say(entry.name .. "'s birthday is tomorrow.")
        else break end
    end
end

-- ---------------------------------------------------------------------------
-- Former members (local only)
-- ---------------------------------------------------------------------------
local function RecordDeparture(name, snap, reason)
    local former = DB().formerMembers
    local entry = former[name]
    if entry then
        if reason then entry.reason = reason end
        return entry
    end
    entry = { class = snap.class, level = snap.level, rank = snap.rank, seen = snap.seen, left = time(), reason = reason }
    former[name] = entry
    return entry
end

-- Diffs the live roster against the last snapshot. Skipped while offline members are hidden or the
-- roster looks only partly loaded, since either would report current members as departures.
function ns.ScanRosterDepartures()
    if not IsInGuild() then return end
    local total = GetNumGuildMembers() or 0
    if total == 0 then return end
    if GetGuildRosterShowOffline and GetGuildRosterShowOffline() == false then return end
    local db = DB()
    local current, count, now = {}, 0, time()
    for i = 1, total do
        local full, rank, _, level, class = GetGuildRosterInfo(i)
        if full then
            current[ns.CleanName(full)] = { class = class or "", level = tonumber(level) or 0, rank = rank or "", seen = now }
            count = count + 1
        end
    end
    local previous = db.rosterSnapshot
    local previousCount = 0
    for _ in pairs(previous) do previousCount = previousCount + 1 end
    if previousCount > 0 and count < previousCount * 0.7 then return end
    for name, snap in pairs(previous) do
        if not current[name] then RecordDeparture(name, snap) end
    end
    for name in pairs(current) do db.formerMembers[name] = nil end
    db.rosterSnapshot = current
end

function ns.ForgetFormerMember(name)
    DB().formerMembers[name] = nil
end

function ns.ListFormerMembers()
    local out = {}
    for name, entry in pairs(DB().formerMembers) do
        out[#out + 1] = { name = name, class = entry.class or "", level = entry.level or 0, rank = entry.rank or "",
            left = tonumber(entry.left) or 0, reason = entry.reason }
    end
    table.sort(out, function(a, b)
        if a.left ~= b.left then return a.left > b.left end
        return a.name:lower() < b.name:lower()
    end)
    return out
end

local pendingScan = false
local function QueueScan()
    if pendingScan then return end
    pendingScan = true
    C_Timer.After(5, function()
        pendingScan = false
        ns.ScanRosterDepartures()
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "ROSTER" and ns.currentFilter == "DESK" then
            ns.RefreshOfficerDesk(ns.bookFrame)
        end
    end)
end

local function OnSystemMessage(msg)
    local left = msg:match("^(.+) has left the guild%.$")
    local kicked, by = msg:match("^(.+) has been kicked out of the guild by (.+)%.$")
    local joined = msg:match("^(.+) has joined the guild%.$")
    local db = DB()
    if joined then
        db.formerMembers[ns.CleanName(joined)] = nil
        return
    end
    local who = left or kicked
    if not who then return end
    who = ns.CleanName(who)
    local snap = db.rosterSnapshot[who] or { class = "", level = 0, rank = "", seen = time() }
    RecordDeparture(who, snap, left and "left the guild" or ("kicked by " .. ns.CleanName(by)))
    db.rosterSnapshot[who] = nil
    if ns.AddEntry then ns.AddEntry("Guild Roster", who .. (left and " left the guild" or (" was removed by " .. ns.CleanName(by))), false, false, who) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("CHAT_MSG_SYSTEM")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event, msg)
    if event == "GUILD_ROSTER_UPDATE" then
        QueueScan()
    elseif event == "CHAT_MSG_SYSTEM" then
        pcall(OnSystemMessage, tostring(msg or ""))
    elseif event == "PLAYER_ENTERING_WORLD" and not ns._membersLoginDone then
        ns._membersLoginDone = true
        C_Timer.After(12, function()
            if not IsInGuild() then return end
            local mine = DB().birthdays[ns.GetPlayerFullName()]
            RedBookCharDB = RedBookCharDB or {}
            if mine and (time() - (RedBookCharDB.bdayAnnounced or 0)) > 86400 then
                RedBookCharDB.bdayAnnounced = time()
                SendBirthday(ns.GetPlayerFullName(), mine)
            end
            ns.AnnounceBirthdays()
        end)
    end
end)

ns.RegisterForm("BDAY_SET", {
    icon = "Interface\\Icons\\INV_Misc_Gift_01", color = "ffffd100",
    title = "Your birthday",
    desc = "Guildmates see it in the Officer Desk and get a reminder on the day. Leave it empty to clear it.",
    accept = "Save",
    fields = { { key = "date", label = "Month / day", hint = "e.g. 12/25 or Dec 25", max = 12, optional = true,
        default = function()
            local mine = DB().birthdays[ns.GetPlayerFullName()]
            return mine and ns.FormatBirthday(mine) or ""
        end } },
    onAccept = function(v)
        local parsed = v.date ~= "" and ns.ParseBirthday(v.date) or "-"
        if not parsed then return false, "Use a date like 12/25 or Dec 25." end
        local ok, result = ns.SetBirthday(ns.GetPlayerFullName(), parsed)
        if not ok then return false, tostring(result) end
        if ns.bookFrame and ns.RefreshOfficerDesk then ns.RefreshOfficerDesk(ns.bookFrame) end
    end,
})

SLASH_REDBOOKBDAY1 = "/rbbday"
SlashCmdList["REDBOOKBDAY"] = function(arg)
    arg = strtrim(arg or "")
    if arg == "" then
        ns.ShowForm("BDAY_SET")
        return
    end
    local name, date = arg:match("^(%S+)%s+(.+)$")
    if not name then name, date = ns.GetPlayerFullName(), arg end
    if name:lower() == "clear" then name, date = ns.GetPlayerFullName(), "-" end
    if date:lower() == "clear" then date = "-" end
    local ok, result = ns.SetBirthday(name, date == "-" and "-" or (ns.ParseBirthday(date) or date))
    Say(ok and ("Birthday saved for " .. result .. ".") or tostring(result))
end

-- ---------------------------------------------------------------------------
-- Officer Desk tab
-- ---------------------------------------------------------------------------
local function MakeInput(parent, name, h)
    local eb = CreateFrame("EditBox", name, parent, "BackdropTemplate")
    eb:SetHeight(h)
    eb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    eb:SetBackdropColor(0.11, 0.11, 0.14, 1)
    eb:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetTextInsets(6, 6, 0, 0)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return eb
end

local function MakeList(card, topInset)
    local scroll = CreateFrame("ScrollFrame", nil, card)
    scroll:SetPoint("TOPLEFT", 10, -topInset)
    scroll:SetPoint("BOTTOMRIGHT", -10, 10)
    scroll:EnableMouseWheel(true)
    scroll:SetClipsChildren(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    ns.StyleScrollFrame(scroll)
    return { scroll = scroll, child = child, rows = {} }
end

local function MakeRow(list, index, height, build)
    local row = list.rows[index]
    if not row then
        row = CreateFrame("Frame", nil, list.child, "BackdropTemplate")
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        row:SetBackdropColor(0.075, 0.08, 0.10, 1)
        row:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 0.6)
        build(row)
        list.rows[index] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", list.child, "TOPLEFT", 0, -(index - 1) * (height + 4))
    row:SetPoint("TOPRIGHT", list.child, "TOPRIGHT", 0, -(index - 1) * (height + 4))
    row:SetHeight(height)
    row:Show()
    return row
end

local function FinishList(list, count, height)
    for i = count + 1, #list.rows do list.rows[i]:Hide() end
    list.child:SetWidth(math.max(1, list.scroll:GetWidth()))
    list.child:SetHeight(math.max(1, count * (height + 4)))
end

local function DateText(ts)
    return ts and ts > 0 and date("%b %d", ts) or "?"
end

local function BuildDesk(f)
    local p = ns.CreateCard(f, "", 0, 0)
    ns.ApplySubpanelGeometry(p, f)
    p.title:Hide()
    f.officerDeskPanel = p
    p.tagIndex = 1

    -- Marks card (left half)
    p.marksCard = ns.CreateCard(p, "Officer Marks & Trials", 0, 0)
    p.marksCard:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -12)
    p.marksCard:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -6, 12)
    p.marksHint = p.marksCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.marksHint:SetPoint("TOPRIGHT", -12, -14)
    p.marksHint:SetText("|cff9a9488Private - stays on this computer|r")

    p.nameInput = MakeInput(p.marksCard, "RedBookDeskNameInput", 22)
    p.nameInput:SetPoint("TOPLEFT", 10, -38)
    p.nameInput:SetPoint("TOPRIGHT", -10, -38)
    p.nameInput:SetMaxLetters(30)
    ns.AddEditHint(p.nameInput, "Member name")

    p.tagButton = ns.MakeFlatBtn(p.marksCard, 112, 22, "Trial", "|cfff0e2c6")
    p.tagButton:SetPoint("TOPLEFT", 10, -66)
    p.tagButton:SetScript("OnClick", function()
        p.tagIndex = (p.tagIndex % #TAGS) + 1
        ns.RefreshOfficerDesk(f)
    end)

    p.noteInput = MakeInput(p.marksCard, "RedBookDeskNoteInput", 22)
    p.noteInput:SetPoint("TOPLEFT", 128, -66)
    p.noteInput:SetPoint("TOPRIGHT", -10, -66)
    p.noteInput:SetMaxLetters(120)
    ns.AddEditHint(p.noteInput, "Note (optional)")

    p.addButton = ns.CreatePillButton(p.marksCard, 0, 22, "Add / Update Mark")
    p.addButton:SetPoint("TOPLEFT", 10, -94)
    p.addButton:SetPoint("TOPRIGHT", -10, -94)
    p.addButton:SetScript("OnClick", function()
        local tag = TAGS[p.tagIndex]
        local ok, result = ns.SetMemberMark(p.nameInput:GetText(), tag.key, p.noteInput:GetText())
        if ok then
            p.nameInput:SetText(""); p.noteInput:SetText("")
            p.nameInput:ClearFocus(); p.noteInput:ClearFocus()
            ns.RefreshOfficerDesk(f)
        else
            Say(tostring(result))
        end
    end)

    p.marksEmpty = p.marksCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.marksEmpty:SetPoint("TOPLEFT", 14, -132)
    p.marksEmpty:SetPoint("TOPRIGHT", -14, -132)
    p.marksEmpty:SetJustifyH("LEFT"); p.marksEmpty:SetJustifyV("TOP")
    p.marksList = MakeList(p.marksCard, 126)

    -- Birthdays card (right, top)
    p.bdayCard = ns.CreateCard(p, "Birthdays", 0, 200)
    p.bdayCard:SetPoint("TOPLEFT", p, "TOP", 6, -12)
    p.bdayCard:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -12)
    p.bdayButton = ns.CreatePillButton(p.bdayCard, 120, 20, "Set My Birthday")
    p.bdayButton:SetPoint("TOPRIGHT", -10, -9)
    p.bdayButton:SetScript("OnClick", function() ns.ShowForm("BDAY_SET") end)
    p.bdayEmpty = p.bdayCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.bdayEmpty:SetPoint("TOPLEFT", 14, -42)
    p.bdayEmpty:SetPoint("TOPRIGHT", -14, -42)
    p.bdayEmpty:SetJustifyH("LEFT"); p.bdayEmpty:SetJustifyV("TOP")
    p.bdayEmpty:SetText("|cffaaa38fNo birthdays yet. Everyone can add theirs with the button above or /rbbday 12/25.|r")
    p.bdayList = MakeList(p.bdayCard, 36)

    -- Former members card (right, bottom)
    p.formerCard = ns.CreateCard(p, "Former Members", 0, 0)
    p.formerCard:SetPoint("TOPLEFT", p.bdayCard, "BOTTOMLEFT", 0, -12)
    p.formerCard:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 12)
    p.formerHint = p.formerCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.formerHint:SetPoint("TOPRIGHT", -12, -14)
    p.formerHint:SetText("|cff9a9488Seen leaving the roster|r")
    p.formerEmpty = p.formerCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.formerEmpty:SetPoint("TOPLEFT", 14, -42)
    p.formerEmpty:SetPoint("TOPRIGHT", -14, -42)
    p.formerEmpty:SetJustifyH("LEFT"); p.formerEmpty:SetJustifyV("TOP")
    p.formerList = MakeList(p.formerCard, 36)
    return p
end

local MARK_ROW, BDAY_ROW, FORMER_ROW = 44, 24, 40

function ns.RefreshOfficerDesk(f)
    local p = f.officerDeskPanel
    if not p then return end
    local db = DB()
    local officer = IsOfficerSelf()
    local tag = TAGS[p.tagIndex]
    p.tagButton.txt:SetText("|c" .. tag.color .. tag.label .. "|r")

    if ns.deskPrefill then
        p.nameInput:SetText(ns.deskPrefill)
        ns.deskPrefill = nil
    end

    -- Marks
    for _, widget in ipairs({ p.nameInput, p.tagButton, p.noteInput, p.addButton }) do widget:SetShown(officer) end
    p.marksList.scroll:SetShown(officer)
    local marks = officer and ns.ListMemberMarks() or {}
    p.marksEmpty:SetShown(not officer or #marks == 0)
    p.marksEmpty:SetText(officer
        and "|cffaaa38fNo marks yet. Pick a tag, type a member name and press Add. Trials show their day count.|r"
        or "|cffaaa38fMarks and trials are visible to officers only.|r")
    for i, mark in ipairs(marks) do
        local tagInfo = TAG_BY_KEY[mark.tag]
        local row = MakeRow(p.marksList, i, MARK_ROW, function(r)
            r.line1 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.line1:SetPoint("TOPLEFT", 8, -7); r.line1:SetPoint("TOPRIGHT", -70, -7)
            r.line1:SetJustifyH("LEFT"); r.line1:SetWordWrap(false)
            r.line2 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.line2:SetPoint("TOPLEFT", 8, -24); r.line2:SetPoint("TOPRIGHT", -70, -24)
            r.line2:SetJustifyH("LEFT"); r.line2:SetWordWrap(false)
            r.remove = ns.MakeFlatBtn(r, 56, 20, "Remove", "|cffd8cfc0")
            r.remove:SetPoint("TOPRIGHT", -6, -12)
        end)
        local extra = ""
        if mark.tag == "TRIAL" then
            local day = ns.TrialDay(mark)
            extra = string.format("  |cff9a9488Day %d of %d%s|r", day, TRIAL_DAYS, day > TRIAL_DAYS and " - review due" or "")
        end
        row.line1:SetText(string.format("|cffffffff%s|r  |c%s[%s]|r%s", mark.name, tagInfo.color, tagInfo.label, extra))
        row.line2:SetText(string.format("|cffaaa38f%s%s - %s %s|r", mark.note ~= "" and (mark.note .. " - ") or "",
            mark.by ~= "" and mark.by or "?", "set", DateText(mark.ts)))
        row.remove:SetScript("OnClick", function()
            ns.ClearMemberMark(mark.name, mark.tag)
            ns.RefreshOfficerDesk(f)
        end)
    end
    FinishList(p.marksList, #marks, MARK_ROW)

    -- Birthdays
    local birthdays = ns.GetUpcomingBirthdays()
    p.bdayEmpty:SetShown(#birthdays == 0)
    for i, entry in ipairs(birthdays) do
        local row = MakeRow(p.bdayList, i, BDAY_ROW, function(r)
            r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.name:SetPoint("TOPLEFT", 8, -6); r.name:SetWidth(150)
            r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
            r.when = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.when:SetPoint("TOPRIGHT", -8, -6); r.when:SetWidth(170)
            r.when:SetJustifyH("RIGHT"); r.when:SetWordWrap(false)
        end)
        row.name:SetText((entry.days == 0 and "|cffffd100" or "|cffffffff") .. entry.name .. "|r")
        row.when:SetText(string.format("|cffaaa38f%s - %s|r", ns.FormatBirthday(entry.mmdd),
            entry.days == 0 and "|cffffd100today!|r|cffaaa38f" or (entry.days == 1 and "tomorrow" or ("in " .. entry.days .. " days"))))
    end
    FinishList(p.bdayList, #birthdays, BDAY_ROW)

    -- Former members
    local former = officer and ns.ListFormerMembers() or {}
    p.formerList.scroll:SetShown(officer)
    p.formerEmpty:SetShown(not officer or #former == 0)
    p.formerEmpty:SetText(officer
        and "|cffaaa38fNobody has left since Red Book started watching the roster. Departures appear here.|r"
        or "|cffaaa38fFormer members are visible to officers only.|r")
    for i, entry in ipairs(former) do
        local row = MakeRow(p.formerList, i, FORMER_ROW, function(r)
            r.line1 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.line1:SetPoint("TOPLEFT", 8, -6); r.line1:SetPoint("TOPRIGHT", -126, -6)
            r.line1:SetJustifyH("LEFT"); r.line1:SetWordWrap(false)
            r.line2 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.line2:SetPoint("TOPLEFT", 8, -22); r.line2:SetPoint("TOPRIGHT", -126, -22)
            r.line2:SetJustifyH("LEFT"); r.line2:SetWordWrap(false)
            r.mark = ns.MakeFlatBtn(r, 50, 20, "Mark", "|cffe5b84b")
            r.mark:SetPoint("TOPRIGHT", -66, -10)
            r.forget = ns.MakeFlatBtn(r, 56, 20, "Forget", "|cffd8cfc0")
            r.forget:SetPoint("TOPRIGHT", -6, -10)
        end)
        row.line1:SetText(string.format("|cffffffff%s|r  |cffaaa38f%s%s|r", entry.name,
            entry.level > 0 and ("Lv " .. entry.level) or "", entry.rank ~= "" and (" - " .. entry.rank) or ""))
        row.line2:SetText(string.format("|cffaaa38fLeft %s%s|r", DateText(entry.left), entry.reason and (" - " .. entry.reason) or ""))
        row.mark:SetScript("OnClick", function()
            p.nameInput:SetText(entry.name)
            p.tagIndex = 5
            ns.RefreshOfficerDesk(f)
        end)
        row.forget:SetScript("OnClick", function()
            ns.ForgetFormerMember(entry.name)
            ns.RefreshOfficerDesk(f)
        end)
    end
    FinishList(p.formerList, #former, FORMER_ROW)
end

function ns.RenderOfficerDeskTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffe5b84bOfficer Desk|r |cff8e887e(Marks, trials, birthdays and former members)|r")
    if not f.officerDeskPanel then BuildDesk(f) end
    f.officerDeskPanel:Show()
    ns.RefreshOfficerDesk(f)
end

function ns.HideOfficerDesk(f)
    if f and f.officerDeskPanel then f.officerDeskPanel:Hide() end
end
