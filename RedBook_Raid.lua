local addonName, ns = ...

-- Raids & Events. Signups live in RedBookDB.raidEvents (own data, synced over the guild addon channel);
-- the WoW guild calendar is an optional one-way mirror for the event itself.
-- event = { id, title, start (epoch), date (display), notes, host, maxSize, confirmed, locked, cal,
--           signups[name] = { s = "YES"|"NO"|"MAYBE", role = "Tank"|"Healer"|"DPS", ts },
--           attended[name] = true, attendanceAt }

local function CleanText(text)
    local s = strtrim(tostring(text or "")):gsub("|", "-"):gsub("\n", " ")
    return s
end

local function Now()
    return GetServerTime and GetServerTime() or time()
end

local function SendRaidSync(payload)
    if ns.QueueGuildSync then
        ns.QueueGuildSync(payload)
    elseif IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage then
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, payload, "GUILD")
    end
end

local STATUS_LABEL = { YES = "Yes", MAYBE = "Maybe", NO = "No" }
local ROLE_SET = { Tank = true, Healer = true, DPS = true }
local PAST_GRACE = 6 * 3600

-- ---------------------------------------------------------------------------
-- Date parsing and formatting
-- ---------------------------------------------------------------------------
local MONTHS = { jan = 1, feb = 2, mar = 3, apr = 4, may = 5, jun = 6, jul = 7, aug = 8, sep = 9, oct = 10, nov = 11, dec = 12 }

local function MonthFromWord(word)
    local w = tostring(word or ""):lower()
    local m = MONTHS[w:sub(1, 3)]
    if m and (#w == 3 or ("january february march april may june july august september october november december"):find(w, 1, true)) then
        return m
    end
    return nil
end

-- Accepts "12/20 8pm", "12/20/2026 20:00", "2026-12-20 20:00", "Dec 20 8:30pm", "20 Dec 8pm".
-- Time defaults to 8:00 PM. Returns epoch (local time) or nil.
function ns.ParseRaidDateTime(text)
    local s = " " .. CleanText(text):lower() .. " "
    local nowT = date("*t", Now())
    local y, m, d, rest

    local a, b, c = s:match("(%d%d%d%d)%-(%d%d?)%-(%d%d?)")
    if a then
        y, m, d = tonumber(a), tonumber(b), tonumber(c)
        rest = s:gsub("%d%d%d%d%-%d%d?%-%d%d?", " ", 1)
    end
    if not m then
        a, b, c = s:match("(%d%d?)/(%d%d?)/(%d%d%d?%d?)")
        if a then
            m, d, y = tonumber(a), tonumber(b), tonumber(c)
            if y < 100 then y = y + 2000 end
            rest = s:gsub("%d%d?/%d%d?/%d%d%d?%d?", " ", 1)
        end
    end
    if not m then
        a, b = s:match("(%d%d?)/(%d%d?)")
        if a then
            m, d = tonumber(a), tonumber(b)
            rest = s:gsub("%d%d?/%d%d?", " ", 1)
        end
    end
    if not m then
        for word, day in s:gmatch("(%a+)%.?%s+(%d%d?)%f[^%d:]") do
            local mm = MonthFromWord(word)
            if mm then
                m, d = mm, tonumber(day)
                rest = s:gsub(word .. "%.?%s+" .. day .. ",?", " ", 1)
                break
            end
        end
    end
    if not m then
        for day, word in s:gmatch("(%d%d?)%s+(%a+)") do
            local mm = MonthFromWord(word)
            if mm then
                m, d = mm, tonumber(day)
                rest = s:gsub(day .. "%s+" .. word, " ", 1)
                break
            end
        end
    end
    if not m then return nil end

    rest = rest or s
    local yr = rest:match("%f[%d](20%d%d)%f[%D]")
    if yr and not y then
        y = tonumber(yr)
        rest = rest:gsub(yr, " ", 1)
    end

    local hour, min = 20, 0
    local h1, m1, ap1 = rest:match("(%d%d?):(%d%d)%s*([ap]?)m?")
    if h1 then
        hour, min = tonumber(h1), tonumber(m1)
        if ap1 == "p" and hour < 12 then hour = hour + 12 end
        if ap1 == "a" and hour == 12 then hour = 0 end
    else
        local h2, ap2 = rest:match("(%d%d?)%s*([ap])m")
        if h2 then
            hour = tonumber(h2)
            if ap2 == "p" and hour < 12 then hour = hour + 12 end
            if ap2 == "a" and hour == 12 then hour = 0 end
        end
    end
    if hour > 23 or min > 59 or m < 1 or m > 12 or d < 1 or d > 31 then return nil end

    local explicitYear = y ~= nil
    y = y or nowT.year
    local stamp = time({ year = y, month = m, day = d, hour = hour, min = min })
    if not stamp then return nil end
    local check = date("*t", stamp)
    if check.day ~= d or check.month ~= m then return nil end
    if not explicitYear and stamp < Now() - 86400 then
        stamp = time({ year = y + 1, month = m, day = d, hour = hour, min = min })
    end
    return stamp
end

function ns.FormatRaidDate(stamp)
    if not stamp or stamp <= 0 then return "Date TBD" end
    local text = date("%a %b %d, %I:%M %p", stamp)
    return (text:gsub(" 0(%d)", " %1"))
end

function ns.RaidEventDateText(event)
    if event and event.start and event.start > 0 then return ns.FormatRaidDate(event.start) end
    return CleanText(event and event.date or "Date TBD")
end

-- ---------------------------------------------------------------------------
-- Data
-- ---------------------------------------------------------------------------
local function NewEventId()
    local me = tostring(ns.GetPlayerFullName() or "x"):gsub("%W", "")
    return string.format("%d-%s-%d", Now(), me, math.random(100, 999))
end

local function NormalizeEvent(event)
    event.signups = event.signups or {}
    for who, v in pairs(event.signups) do
        if type(v) ~= "table" then
            local status, role = "MAYBE", nil
            if ROLE_SET[v] then status, role = "YES", v
            elseif v == "Absent" then status = "NO" end
            event.signups[who] = { s = status, role = role, ts = tonumber(event.created) or 0 }
        end
    end
    if not event.id or event.id == "" then
        event.id = (CleanText(event.title):lower():gsub("[^%w]+", "-")) .. "-" .. (CleanText(event.date):lower():gsub("[^%w]+", "-"))
    end
    if not event.start then event.start = ns.ParseRaidDateTime(event.date) end
end

local function EnsureRaidEvents()
    ns.InitDB()
    RedBookDB.raidEvents = RedBookDB.raidEvents or {}
    local list = RedBookDB.raidEvents

    -- the old single-event field is folded into the list once
    local legacy = RedBookDB.raidEvent
    if type(legacy) == "table" and legacy.title then
        NormalizeEvent(legacy)
        local found = false
        for _, event in ipairs(list) do
            if event.id == legacy.id then found = true break end
        end
        if not found then table.insert(list, 1, legacy) end
    end
    RedBookDB.raidEvent = nil

    for _, event in ipairs(list) do
        if not event.normalized then
            NormalizeEvent(event)
            event.normalized = true
        end
    end
    return list
end

local function IsPast(event)
    return event.start ~= nil and event.start > 0 and event.start < Now() - PAST_GRACE
end

local function SortedEvents()
    local list = {}
    for _, event in ipairs(EnsureRaidEvents()) do list[#list + 1] = event end
    table.sort(list, function(a, b)
        local pa, pb = IsPast(a) and 1 or 0, IsPast(b) and 1 or 0
        if pa ~= pb then return pa < pb end
        local sa, sb = a.start or 0, b.start or 0
        if sa ~= sb then
            if pa == 0 then return sa < sb end
            return sa > sb
        end
        return tostring(a.id) < tostring(b.id)
    end)
    return list
end

local function FindEvent(id)
    for _, event in ipairs(EnsureRaidEvents()) do
        if event.id == id then return event end
    end
    return nil
end

local function GetSelectedEvent()
    local list = SortedEvents()
    if #list == 0 then return nil end
    if RedBookDB.selectedRaidId then
        for _, event in ipairs(list) do
            if event.id == RedBookDB.selectedRaidId then return event end
        end
    end
    RedBookDB.selectedRaidId = list[1].id
    return list[1]
end

local function StatusCounts(event)
    local counts = { YES = 0, MAYBE = 0, NO = 0 }
    for _, sig in pairs(event and event.signups or {}) do
        if counts[sig.s] then counts[sig.s] = counts[sig.s] + 1 end
    end
    return counts
end

local function StatusText(event)
    if IsPast(event) then return "Past" end
    if event.locked then return "Locked" end
    if event.confirmed then return "Confirmed" end
    return "Upcoming"
end

-- Splits signups into role columns, putting YES signups beyond max size on the waitlist (first come, first served).
local function BuildRoster(event)
    local groups = { Tank = {}, Healer = {}, DPS = {}, Maybe = {}, No = {} }
    local yes = {}
    for name, sig in pairs(event and event.signups or {}) do
        if sig.s == "YES" then
            yes[#yes + 1] = { name = name, role = ROLE_SET[sig.role] and sig.role or "DPS", ts = sig.ts or 0 }
        elseif sig.s == "MAYBE" then
            table.insert(groups.Maybe, { name = name, tag = "Maybe" })
        elseif sig.s == "NO" then
            table.insert(groups.No, { name = name, tag = "No" })
        end
    end
    table.sort(yes, function(a, b)
        if a.ts ~= b.ts then return a.ts < b.ts end
        return a.name < b.name
    end)
    local maxSize = tonumber(event and event.maxSize) or 40
    for i, entry in ipairs(yes) do
        table.insert(groups[entry.role], { name = entry.name, tag = i > maxSize and "wait" or nil, order = i })
    end
    for _, list in pairs(groups) do
        table.sort(list, function(a, b) return a.name < b.name end)
    end
    return groups
end

local function MyRoleDefault()
    RedBookCharDB = RedBookCharDB or {}
    if ROLE_SET[RedBookCharDB.raidRole] then return RedBookCharDB.raidRole end
    local role
    if GetSpecialization and GetSpecializationRole then
        local ok, r = pcall(function() return GetSpecializationRole(GetSpecialization()) end)
        if ok then role = r end
    end
    if role == "TANK" then return "Tank" end
    if role == "HEALER" then return "Healer" end
    return "DPS"
end

local function ClassColor(name)
    if GetGuildRosterInfo then
        local wanted = ns.CleanName(name):lower()
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local full, _, _, _, _, _, _, _, _, _, className = GetGuildRosterInfo(i)
            if full and ns.CleanName(full):lower() == wanted and className then
                local color = CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[className]
                    or RAID_CLASS_COLORS and RAID_CLASS_COLORS[className]
                if color then return string.format("ff%02x%02x%02x", color.r * 255, color.g * 255, color.b * 255) end
            end
        end
    end
    return "fff0e2c6"
end

-- Next upcoming (or in-progress) event, for Hearth summaries.
function ns.GetNextRaidSummary()
    for _, event in ipairs(SortedEvents()) do
        if not IsPast(event) then
            return event.title or "Guild Event", ns.RaidEventDateText(event), StatusCounts(event).YES, event
        end
    end
    return nil, nil, 0, nil
end

-- ---------------------------------------------------------------------------
-- Stats
-- ---------------------------------------------------------------------------
local function ComputeStats()
    local attend, yesTotal, titles = {}, {}, {}
    for _, event in ipairs(EnsureRaidEvents()) do
        local key = CleanText(event.title):lower()
        local t = titles[key]
        if not t then t = { title = CleanText(event.title), events = 0, yes = 0 }; titles[key] = t end
        t.events = t.events + 1
        for name, sig in pairs(event.signups or {}) do
            if sig.s == "YES" then
                t.yes = t.yes + 1
                yesTotal[name] = (yesTotal[name] or 0) + 1
            end
        end
        if event.attendanceAt then
            local seen = {}
            for name, sig in pairs(event.signups or {}) do
                if sig.s == "YES" then seen[name] = true end
            end
            for name in pairs(event.attended or {}) do seen[name] = true end
            for name in pairs(seen) do
                local a = attend[name]
                if not a then a = { signed = 0, came = 0, missed = 0, events = 0 }; attend[name] = a end
                a.events = a.events + 1
                local signed = event.signups and event.signups[name] and event.signups[name].s == "YES"
                local came = event.attended and event.attended[name]
                if signed then a.signed = a.signed + 1 end
                if came then a.came = a.came + 1 end
                if signed and not came then a.missed = a.missed + 1 end
            end
        end
    end
    return attend, yesTotal, titles
end

local function BuildStatColumns()
    local attend, yesTotal, titles = ComputeStats()
    local c1, c2, c3, c4 = {}, {}, {}, {}
    for name, a in pairs(attend) do
        local rate = a.events > 0 and (a.came / a.events) or 0
        table.insert(c1, { name = name, text = string.format("%d/%d  %d%%", a.came, a.events, math.floor(rate * 100 + 0.5)), key = rate, tie = a.came })
        if a.missed > 0 then table.insert(c2, { name = name, text = tostring(a.missed), key = a.missed, tie = 0 }) end
    end
    for name, n in pairs(yesTotal) do
        table.insert(c4, { name = name, text = tostring(n), key = n, tie = 0 })
    end
    for _, t in pairs(titles) do
        local avg = t.events > 0 and (t.yes / t.events) or 0
        table.insert(c3, { label = t.title, text = string.format("avg %.1f (%d)", avg, t.events), key = avg, tie = t.events })
    end
    local function Sort(list)
        table.sort(list, function(a, b)
            if a.key ~= b.key then return a.key > b.key end
            if a.tie ~= b.tie then return a.tie > b.tie end
            return tostring(a.name or a.label) < tostring(b.name or b.label)
        end)
    end
    Sort(c1); Sort(c2); Sort(c3); Sort(c4)
    return { c1, c2, c3, c4 }
end

-- ---------------------------------------------------------------------------
-- Sync
-- ---------------------------------------------------------------------------
local function SendEvent(event)
    local flags = (event.confirmed and "c" or "") .. (event.locked and "l" or "") .. (event.cal and "m" or "") .. (event.awarded and "a" or "")
    if flags == "" then flags = "-" end
    SendRaidSync(table.concat({ "RAID_EVT", event.id, tostring(event.start or 0), tostring(event.maxSize or 40), flags,
        CleanText(event.host), CleanText(event.title):sub(1, 40), CleanText(event.notes):sub(1, 150) }, "|"))
end

local function SendRsvp(event, who, sig)
    SendRaidSync(table.concat({ "RAID_RSVP", event.id, sig and sig.s or "REMOVE", sig and sig.role or "", who, tostring(sig and sig.ts or Now()) }, "|"))
end

local function SendAttendance(event)
    local names = {}
    for name in pairs(event.attended or {}) do names[#names + 1] = name end
    table.sort(names)
    local chunk, first = {}, true
    local function Flush()
        SendRaidSync("RAID_ATT|" .. event.id .. "|" .. (first and "1" or "0") .. "|" .. table.concat(chunk, ","))
        first = false
        chunk = {}
    end
    local len = 0
    for _, name in ipairs(names) do
        if len + #name + 1 > 190 then Flush(); len = 0 end
        chunk[#chunk + 1] = name
        len = len + #name + 1
    end
    if #chunk > 0 or first then Flush() end
end

-- Officer-only; answers a SYNC_REQ from a member who just logged in.
function ns.BroadcastRaidState()
    if not (ns.IsDKPOfficer and ns.IsDKPOfficer()) then return end
    local cutoff = Now() - 30 * 86400
    local sent = 0
    for _, event in ipairs(SortedEvents()) do
        if (event.start or 0) >= cutoff and sent < 12 then
            sent = sent + 1
            SendEvent(event)
            for who, sig in pairs(event.signups or {}) do SendRsvp(event, who, sig) end
            if event.attendanceAt then SendAttendance(event) end
        end
    end
end

local function RefreshIfOpen()
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshRaidView then
        ns.RefreshRaidView(ns.bookFrame)
    end
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.bookFrame.RefreshPages and ns.currentFilter == "CALENDAR" then
        ns.bookFrame:RefreshPages()
    end
end

function ns.OnRaidSync(kind, sender, p1, p2, p3, p4)
    ns.InitDB()
    EnsureRaidEvents()
    local from = ns.CleanName(sender)
    local fromOfficer = ns.IsOfficerName and ns.IsOfficerName(from)

    if kind == "RAID_EVT" then
        if not fromOfficer then return end
        local flags, host, title, notes = strsplit("|", p4 or "", 4)
        if not p1 or p1 == "" or not title or title == "" then return end
        local event = FindEvent(p1)
        if not event then
            event = { id = p1, signups = {}, created = Now(), normalized = true }
            table.insert(RedBookDB.raidEvents, 1, event)
        end
        local start = tonumber(p2) or 0
        event.start = start > 0 and start or nil
        event.date = ns.RaidEventDateText({ start = event.start })
        event.maxSize = tonumber(p3) or 40
        event.confirmed = flags and flags:find("c", 1, true) ~= nil or false
        event.locked = flags and flags:find("l", 1, true) ~= nil or false
        event.cal = flags and flags:find("m", 1, true) ~= nil or false
        event.awarded = (flags and flags:find("a", 1, true) ~= nil) or event.awarded
        event.host = ns.CleanName(host or from)
        event.title = CleanText(title)
        event.notes = CleanText(notes)
    elseif kind == "RAID_RSVP" then
        local event = FindEvent(p1)
        if not event then return end
        local who, ts = strsplit("|", p4 or "", 2)
        who = ns.CleanName(who ~= "" and who or from)
        if who ~= from and not fromOfficer then who = from end
        if event.locked and who == from and not fromOfficer then return end
        ts = tonumber(ts) or Now()
        local old = event.signups[who]
        if old and (old.ts or 0) > ts then return end
        if p2 == "REMOVE" then
            event.signups[who] = nil
        elseif p2 == "YES" or p2 == "NO" or p2 == "MAYBE" then
            event.signups[who] = { s = p2, role = ROLE_SET[p3] and p3 or nil, ts = ts }
        end
    elseif kind == "RAID_DEL" then
        if not fromOfficer then return end
        for i, event in ipairs(RedBookDB.raidEvents) do
            if event.id == p1 then table.remove(RedBookDB.raidEvents, i) break end
        end
    elseif kind == "RAID_ATT" then
        if not fromOfficer then return end
        local event = FindEvent(p1)
        if not event then return end
        if p2 == "1" or not event.attended then event.attended = {} end
        for name in tostring(p3 or ""):gmatch("[^,]+") do event.attended[name] = true end
        event.attendanceAt = event.attendanceAt or Now()
    else
        return
    end
    RefreshIfOpen()
end

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------
local function SetMyRsvp(event, status, role)
    local me = ns.GetPlayerFullName()
    local old = event.signups[me]
    local sig = status and { s = status, role = role, ts = Now() } or nil
    if status == "YES" and not sig.role then sig.role = MyRoleDefault() end
    if status and status ~= "YES" then sig.role = (old and old.role) or role end
    event.signups[me] = sig
    SendRsvp(event, me, sig)
end

local function CollectGroupNames()
    local names = {}
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers() or 0) do
            local n = GetRaidRosterInfo(i)
            if n then names[ns.CleanName(n)] = true end
        end
    elseif IsInGroup and IsInGroup() then
        names[ns.GetPlayerFullName()] = true
        for i = 1, 4 do
            local n = UnitName("party" .. i)
            if n then names[ns.CleanName(n)] = true end
        end
    end
    return names
end

local function RecordAttendance(event)
    local names = CollectGroupNames()
    if not next(names) then
        print("|cffd9383a[The Red Book]|r Join the raid group first; attendance is taken from who is in it.")
        return false
    end
    event.attended = names
    event.attendanceAt = Now()
    SendAttendance(event)
    local count = 0
    for _ in pairs(names) do count = count + 1 end
    print("|cffd9383a[The Red Book]|r Attendance recorded for " .. CleanText(event.title) .. ": " .. count .. " in the group.")
    return true
end

-- Realm (calendar) time differs from local time; derive the offset to the nearest 15 minutes.
local function RealmFields(stamp)
    local offset = 0
    local cal = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    if type(cal) == "table" and cal.year then
        local asLocal = time({ year = cal.year, month = cal.month, day = cal.monthDay, hour = cal.hour, min = cal.minute })
        if asLocal then offset = math.floor((asLocal - Now()) / 900 + 0.5) * 900 end
    end
    return date("*t", stamp + offset)
end

function ns.MirrorRaidToCalendar(event)
    local C = C_Calendar
    if not (C and C.CreateGuildSignUpEvent and C.AddEvent and C.EventSetTitle and C.EventSetDate and C.EventSetTime) then
        return false, "The WoW calendar API is not available on this client."
    end
    if not event.start then return false, "This event has no readable date." end
    if C.CanAddEvent and not C.CanAddEvent() then return false, "The WoW calendar will not let you add events right now." end
    local t = RealmFields(event.start)
    local ok, err = pcall(function()
        if C.OpenCalendar then C.OpenCalendar() end
        C.CreateGuildSignUpEvent()
        C.EventSetTitle(CleanText(event.title):sub(1, 31))
        if C.EventSetDescription then C.EventSetDescription(CleanText(event.notes)) end
        C.EventSetDate(t.month, t.day, t.year)
        C.EventSetTime(t.hour, t.min)
        C.AddEvent()
    end)
    if not ok then return false, tostring(err) end
    event.cal = true
    SendEvent(event)
    return true
end

StaticPopupDialogs["REDBOOK_RAID_MIRROR"] = {
    text = "Post \"%s\" to the WoW guild calendar? Every guild member will see it there.",
    button1 = "Post", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(self, id)
        local event = FindEvent(id)
        if not event then return end
        local ok, err = ns.MirrorRaidToCalendar(event)
        if ok then
            print("|cffd9383a[The Red Book]|r Posted to the WoW guild calendar.")
        else
            print("|cffd9383a[The Red Book]|r Calendar post failed: " .. tostring(err))
        end
        RefreshIfOpen()
    end,
}

ns.RegisterForm("RAID_AWARD", {
    icon = "Interface\\Icons\\INV_Misc_Coin_01", color = "ff44dd88",
    title = "Award attendance DKP",
    desc = function(eventTitle)
        return string.format("Everyone recorded as present at \"%s\" gets this much DKP. It is paid once per main and only once per event.", tostring(eventTitle))
    end,
    accept = "Award",
    fields = { { key = "amount", label = "DKP per member", hint = "e.g. 10", max = 4, numeric = true,
        default = function() return (RedBookCharDB or {}).lastAttendDKP or 10 end } },
    onAccept = function(v, _, id)
        local event = FindEvent(id)
        if not event or event.awarded then return false, "That event was already awarded." end
        if v.amount <= 0 then return false, "Enter a positive amount." end
        RedBookCharDB = RedBookCharDB or {}
        RedBookCharDB.lastAttendDKP = v.amount
        local paid = ns.AwardEventAttendance(event, v.amount)
        if paid > 0 then
            event.awarded = true
            SendEvent(event)
            print("|cffd9383a[The Red Book]|r Awarded " .. math.floor(v.amount) .. " DKP to " .. paid .. " members.")
        else
            return false, "Nobody was paid - record attendance first and check the DKP ledger is started."
        end
        RefreshIfOpen()
    end,
})

StaticPopupDialogs["REDBOOK_RAID_DELETE"] = {
    text = "Delete \"%s\" for the whole guild? Its signups and attendance are lost.",
    button1 = "Delete", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(self, id)
        for i, event in ipairs(RedBookDB.raidEvents or {}) do
            if event.id == id then table.remove(RedBookDB.raidEvents, i) break end
        end
        SendRaidSync("RAID_DEL|" .. tostring(id))
        RefreshIfOpen()
    end,
}

-- ---------------------------------------------------------------------------
-- Read-only probe of C_Calendar on this client. Writes RedBookDB.calProbe; never creates or edits anything.
-- ---------------------------------------------------------------------------
function ns.ProbeCalendarRun()
    local out = { stamp = time(), api = {}, calls = {} }
    local names = { "OpenCalendar", "GetDate", "GetMonthInfo", "GetNumDayEvents", "GetDayEvent", "GetEventIndex",
        "CanSendInvite", "CanAddEvent", "CreateGuildSignUpEvent", "CreatePlayerEvent", "CreateGuildAnnouncementEvent",
        "ContextMenuEventSignUp", "EventSetTitle", "EventSetDate", "EventSetTime", "EventSetDescription", "EventSetType",
        "AddEvent", "UpdateEvent", "RemoveEvent", "EventAvailable", "EventSignUp", "EventTentative", "EventDecline",
        "GetNumInvites", "EventGetInvite", "SetAbsMonth", "SetMonth" }
    out.hasNamespace = type(C_Calendar) == "table"
    if out.hasNamespace then
        for _, n in ipairs(names) do out.api[n] = type(C_Calendar[n]) == "function" end
    end
    out.calls.CurrentCalendarTime = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
        and select(2, pcall(function()
            local c = C_DateAndTime.GetCurrentCalendarTime()
            return string.format("%d-%d-%d %d:%02d", c.year, c.month, c.monthDay, c.hour, c.minute)
        end)) or "missing"
    out.calls.ServerTime = tostring(Now())
    if out.hasNamespace and C_Calendar.CanAddEvent then
        out.calls.CanAddEvent = tostring(select(2, pcall(C_Calendar.CanAddEvent)))
    end
    RedBookDB.calProbe = out
    print("|cffd9383a[The Red Book]|r Calendar probe: C_Calendar " .. (out.hasNamespace and "present" or "MISSING")
        .. ". Saved to RedBookDB.calProbe (/reload then read the file).")
end

function ns.ProbeCalendar()
    ns.InitDB()
    local ok, err = pcall(ns.ProbeCalendarRun)
    if not ok then
        RedBookDB.calProbe = { stamp = time(), fatal = tostring(err) }
        print("|cffd9383a[The Red Book]|r Calendar probe failed: " .. tostring(err))
    end
end

SLASH_REDBOOKCALPROBE1 = "/rbcalprobe"
SlashCmdList["REDBOOKCALPROBE"] = function() ns.ProbeCalendar() end

-- ---------------------------------------------------------------------------
-- UI
-- ---------------------------------------------------------------------------
local function MakeInput(parent, name, w, h)
    local eb = CreateFrame("EditBox", name, parent, "BackdropTemplate")
    eb:SetSize(w, h)
    eb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    eb:SetBackdropColor(0.11, 0.11, 0.14, 1)
    eb:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetTextInsets(6, 6, 0, 0)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return eb
end

function ns.HideRaidPanels(f)
    if f and f.raidPanel then f.raidPanel:Hide() end
    if f and f.calendarPanel then f.calendarPanel:Hide() end
end

local DETAIL_HEIGHT_MEMBER, DETAIL_HEIGHT_OFFICER = 158, 186

function ns.BuildRaidView(f)
    ns.InitDB()
    if f.raidPanel then
        f.raidPanel:Show()
        ns.RefreshRaidView(f)
        return f.raidPanel
    end

    local p = ns.CreateCard(f, "", 0, 0)
    ns.ApplySubpanelGeometry(p, f)
    p.title:Hide()
    f.raidPanel = p

    p.leftCard = ns.CreateCard(p, "Upcoming Raids & Events", 330, 0)
    p.leftCard:SetPoint("TOPLEFT", 12, -10)
    p.leftCard:SetPoint("BOTTOMLEFT", 12, 12)

    p.eventCard = ns.CreateCard(p.leftCard, "Event List", 0, 0)
    p.eventCard:SetPoint("TOPLEFT", 0, 0)
    p.eventCard:SetPoint("TOPRIGHT", 0, 0)
    p.eventCard:SetPoint("BOTTOMLEFT", 0, 215)
    p.eventCard:SetPoint("BOTTOMRIGHT", 0, 215)

    p.scroll = CreateFrame("ScrollFrame", nil, p.eventCard)
    p.scroll:SetPoint("TOPLEFT", 10, -34)
    p.scroll:SetPoint("BOTTOMRIGHT", -10, 10)
    p.scroll:EnableMouseWheel(true)
    p.scroll:SetClipsChildren(true)
    p.scrollChild = CreateFrame("Frame", nil, p.scroll)
    p.scrollChild:SetWidth(310)
    p.scrollChild:SetClipsChildren(true)
    p.scroll:SetScrollChild(p.scrollChild)
    ns.StyleScrollFrame(p.scroll)
    p.eventRows = {}

    p.emptyText = p.scrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.emptyText:SetPoint("TOPLEFT", 4, -6)
    p.emptyText:SetPoint("TOPRIGHT", -4, -6)
    p.emptyText:SetJustifyH("LEFT")
    p.emptyText:SetJustifyV("TOP")
    p.emptyText:SetText("|cffaaa38fNo events yet. Officers can post one below; everyone can then answer Yes, Maybe or No.|r")

    p.createCard = ns.CreateCard(p.leftCard, "+ Create Event", 0, 205)
    p.createCard:SetPoint("BOTTOMLEFT", 10, 10)
    p.createCard:SetPoint("BOTTOMRIGHT", -10, 10)

    p.titleInputLabel = p.createCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.titleInputLabel:SetPoint("TOPLEFT", 10, -32)
    p.titleInputLabel:SetText("|cffd4af37Title|r")
    p.titleInput = MakeInput(p.createCard, "RedBookRaidTitleInput", 0, 22)
    p.titleInput:SetPoint("TOPLEFT", 10, -48)
    p.titleInput:SetPoint("RIGHT", -10, 0)
    p.titleInput:SetMaxLetters(40)

    p.dateInputLabel = p.createCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.dateInputLabel:SetPoint("TOPLEFT", 10, -76)
    p.dateInputLabel:SetText("|cffd4af37Date / Time|r |cff9a9488(your local time)|r")
    p.dateInput = MakeInput(p.createCard, "RedBookRaidDateInput", 0, 22)
    p.dateInput:SetPoint("TOPLEFT", 10, -92)
    p.dateInput:SetPoint("RIGHT", -10, 0)
    p.dateInput:SetMaxLetters(40)
    if ns.AddEditHint then ns.AddEditHint(p.dateInput, "e.g. 12/20 8pm   or   Dec 20 8:30pm") end

    p.maxInputLabel = p.createCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.maxInputLabel:SetPoint("TOPLEFT", 10, -120)
    p.maxInputLabel:SetText("|cffd4af37Max Size|r")
    p.maxInput = MakeInput(p.createCard, "RedBookRaidMaxInput", 70, 22)
    p.maxInput:SetPoint("TOPLEFT", 10, -136)
    p.maxInput:SetText("40")
    p.maxInput:SetMaxLetters(3)

    p.notesInputLabel = p.createCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.notesInputLabel:SetPoint("TOPLEFT", 92, -120)
    p.notesInputLabel:SetText("|cffd4af37Notes|r")
    p.notesInput = MakeInput(p.createCard, "RedBookRaidNotesInput", 0, 22)
    p.notesInput:SetPoint("TOPLEFT", 92, -136)
    p.notesInput:SetPoint("RIGHT", -10, 0)
    p.notesInput:SetMaxLetters(150)

    p.createButton = ns.CreatePillButton(p.createCard, 0, 24, "+ Create Event")
    p.createButton:SetPoint("BOTTOMLEFT", 10, 10)
    p.createButton:SetPoint("BOTTOMRIGHT", -10, 10)
    p.createButton:SetScript("OnClick", function()
        if not ns.IsDKPOfficer() then
            print("|cffd9383a[The Red Book]|r Raid posting is officer-only.")
            return
        end
        local title = CleanText(p.titleInput:GetText())
        if title == "" then
            print("|cffd9383a[The Red Book]|r Enter a raid title.")
            return
        end
        local start = ns.ParseRaidDateTime(p.dateInput:GetText())
        if not start then
            print("|cffd9383a[The Red Book]|r Could not read that date. Try 12/20 8pm or Dec 20 8:30pm.")
            return
        end
        EnsureRaidEvents()
        local event = {
            id = NewEventId(), title = title:sub(1, 40), start = start, date = ns.FormatRaidDate(start),
            maxSize = tonumber(p.maxInput:GetText()) or 40, notes = CleanText(p.notesInput:GetText()):sub(1, 150),
            host = ns.GetPlayerFullName(), signups = {}, confirmed = false, locked = false,
            created = Now(), normalized = true,
        }
        table.insert(RedBookDB.raidEvents, 1, event)
        RedBookDB.selectedRaidId = event.id
        SendEvent(event)
        p.titleInput:SetText("")
        p.dateInput:SetText("")
        p.maxInput:SetText("40")
        p.notesInput:SetText("")
        ns.RefreshRaidView(f)
    end)

    p.rightCard = ns.CreateCard(p, "Event Details", 0, DETAIL_HEIGHT_MEMBER)
    p.rightCard:SetPoint("TOPLEFT", p.leftCard, "TOPRIGHT", 12, -10)
    p.rightCard:SetPoint("TOPRIGHT", -12, -10)
    p.rightCard.title:ClearAllPoints()
    p.rightCard.title:SetPoint("TOPLEFT", 12, -10)

    p.deleteButton = ns.CreatePillButton(p.rightCard, 64, 20, "Delete")
    p.deleteButton:SetPoint("TOPRIGHT", -10, -8)
    p.deleteButton:SetScript("OnClick", function()
        local event = GetSelectedEvent()
        if event and ns.IsDKPOfficer() then StaticPopup_Show("REDBOOK_RAID_DELETE", event.title, nil, event.id) end
    end)

    p.awardButton = ns.CreatePillButton(p.rightCard, 84, 20, "Award DKP")
    p.awardButton:SetPoint("TOPRIGHT", p.deleteButton, "TOPLEFT", -6, 0)
    p.awardButton:SetScript("OnClick", function()
        local event = GetSelectedEvent()
        if event and ns.IsDKPOfficer() and event.attendanceAt and not event.awarded then
            ns.ShowForm("RAID_AWARD", event.title, event.id)
        end
    end)

    p.detailTitle = p.rightCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.detailTitle:SetPoint("TOPLEFT", 12, -34)
    p.detailTitle:SetPoint("TOPRIGHT", -12, -34)
    p.detailTitle:SetJustifyH("LEFT")
    p.detailTitle:SetWordWrap(false)
    p.detailTitle:SetText("|cffd4af37No Event Selected|r")

    p.detailDate = p.rightCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.detailDate:SetPoint("TOPLEFT", 12, -52)
    p.detailDate:SetPoint("TOPRIGHT", -12, -52)
    p.detailDate:SetJustifyH("LEFT")
    p.detailDate:SetWordWrap(false)

    p.detailNotes = p.rightCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.detailNotes:SetPoint("TOPLEFT", 12, -70)
    p.detailNotes:SetPoint("TOPRIGHT", -12, -70)
    p.detailNotes:SetHeight(28)
    p.detailNotes:SetJustifyH("LEFT")
    p.detailNotes:SetJustifyV("TOP")
    p.detailNotes:SetWordWrap(true)

    p.detailCard = p.rightCard

    local function RequireOpenEvent()
        local event = GetSelectedEvent()
        if not event then
            print("|cffd9383a[The Red Book]|r Create or select an event first.")
            return nil
        end
        if IsPast(event) then
            print("|cffd9383a[The Red Book]|r That event has already happened.")
            return nil
        end
        if event.locked and not ns.IsDKPOfficer() then
            print("|cffd9383a[The Red Book]|r This roster is locked.")
            return nil
        end
        return event
    end

    p.statusButtons = {}
    local function MakeStatusButton(status, label)
        local button = ns.CreatePillButton(p.rightCard, 0, 22, label)
        button:SetScript("OnClick", function()
            local event = RequireOpenEvent()
            if not event then return end
            local mine = event.signups[ns.GetPlayerFullName()]
            if mine and mine.s == status then
                SetMyRsvp(event, nil)
            else
                SetMyRsvp(event, status, mine and mine.role or MyRoleDefault())
            end
            ns.RefreshRaidView(f)
        end)
        p.statusButtons[status] = button
        return button
    end
    p.yesButton = MakeStatusButton("YES", "Yes - I'm in")
    p.maybeButton = MakeStatusButton("MAYBE", "Maybe")
    p.noButton = MakeStatusButton("NO", "No")

    p.roleButtons = {}
    local function MakeRoleButton(role)
        local button = ns.CreatePillButton(p.rightCard, 0, 22, role)
        button:SetScript("OnClick", function()
            RedBookCharDB = RedBookCharDB or {}
            RedBookCharDB.raidRole = role
            local event = GetSelectedEvent()
            if event and not IsPast(event) and not (event.locked and not ns.IsDKPOfficer()) then
                local mine = event.signups[ns.GetPlayerFullName()]
                if mine then SetMyRsvp(event, mine.s, role) end
            end
            ns.RefreshRaidView(f)
        end)
        p.roleButtons[role] = button
        return button
    end
    p.tankButton = MakeRoleButton("Tank")
    p.healerButton = MakeRoleButton("Healer")
    p.dpsButton = MakeRoleButton("DPS")

    p.lockButton = ns.CreatePillButton(p.rightCard, 0, 22, "Lock Roster")
    p.lockButton:SetScript("OnClick", function()
        if not ns.IsDKPOfficer() then return end
        local event = GetSelectedEvent()
        if not event then return end
        event.locked = not event.locked
        SendEvent(event)
        ns.RefreshRaidView(f)
    end)

    p.confirmButton = ns.CreatePillButton(p.rightCard, 0, 22, "Confirm Roster")
    p.confirmButton:SetScript("OnClick", function()
        if not ns.IsDKPOfficer() then return end
        local event = GetSelectedEvent()
        if not event then return end
        event.confirmed = not event.confirmed
        SendEvent(event)
        ns.RefreshRaidView(f)
    end)

    p.attendanceButton = ns.CreatePillButton(p.rightCard, 0, 22, "Attendance")
    p.attendanceButton:SetScript("OnClick", function()
        if not ns.IsDKPOfficer() then return end
        local event = GetSelectedEvent()
        if event and RecordAttendance(event) then ns.RefreshRaidView(f) end
    end)

    p.calendarButton = ns.CreatePillButton(p.rightCard, 0, 22, "WoW Calendar")
    p.calendarButton:SetScript("OnClick", function()
        if not ns.IsDKPOfficer() then return end
        local event = GetSelectedEvent()
        if event and not event.cal then StaticPopup_Show("REDBOOK_RAID_MIRROR", event.title, nil, event.id) end
    end)

    p.rosterCard = CreateFrame("Frame", nil, p.rightCard, "BackdropTemplate")
    p.rosterCard:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1
    })
    p.rosterCard:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
    p.rosterCard:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
    p.rosterCard:ClearAllPoints()
    p.rosterCard:SetPoint("TOPLEFT", p.rightCard, "BOTTOMLEFT", 0, -10)
    p.rosterCard:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 12)

    p.rosterHeader = p.rosterCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.rosterHeader:SetPoint("TOPLEFT", 12, -10)

    p.statsButton = ns.CreatePillButton(p.rosterCard, 130, 20, "Show Stats")
    p.statsButton:SetPoint("TOPRIGHT", -10, -7)
    p.statsButton:SetScript("OnClick", function()
        p.statsMode = not p.statsMode
        ns.RefreshRaidView(f)
    end)

    p.rosterColumnHeaders = {}
    for i = 1, 4 do
        local header = p.rosterCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        header:SetJustifyH("CENTER")
        p.rosterColumnHeaders[i] = header
    end

    p.rosterScroll = CreateFrame("ScrollFrame", nil, p.rosterCard)
    p.rosterScroll:SetPoint("TOPLEFT", 10, -58)
    p.rosterScroll:SetPoint("BOTTOMRIGHT", -10, 8)
    p.rosterScroll:EnableMouseWheel(true)
    p.rosterScroll:SetClipsChildren(true)
    p.rosterScrollChild = CreateFrame("Frame", nil, p.rosterScroll)
    p.rosterScroll:SetScrollChild(p.rosterScrollChild)
    p.rosterScrollChild:SetClipsChildren(true)
    ns.StyleScrollFrame(p.rosterScroll)

    p.rosterColumns = {}
    for i = 1, 4 do
        local col = CreateFrame("Frame", nil, p.rosterScrollChild)
        col.lines = {}
        p.rosterColumns[i] = col
    end

    ns.RefreshRaidView(f)
    return p
end

local ROSTER_HEADERS = { "Tanks", "Healers", "DPS", "Maybe / No" }
local STAT_HEADERS = { "Attendance", "No-shows", "Popular events", "Most signups" }

function ns.RefreshRaidView(f)
    if not f or not f.raidPanel then return end
    ns.InitDB()
    EnsureRaidEvents()
    local p = f.raidPanel
    local officer = ns.IsDKPOfficer() and true or false
    local event = GetSelectedEvent()

    p.createCard:SetShown(officer)
    p.deleteButton:SetShown(officer and event ~= nil)
    p.awardButton:SetShown(officer and event ~= nil and event.attendanceAt ~= nil and not event.awarded
        and ns.DKPLedgerActive ~= nil and ns.DKPLedgerActive())
    p.lockButton:SetShown(officer)
    p.confirmButton:SetShown(officer)
    p.attendanceButton:SetShown(officer)
    p.calendarButton:SetShown(officer)
    p.rightCard:SetHeight(officer and DETAIL_HEIGHT_OFFICER or DETAIL_HEIGHT_MEMBER)

    p.eventCard:ClearAllPoints()
    p.eventCard:SetPoint("TOPLEFT", 0, 0)
    p.eventCard:SetPoint("TOPRIGHT", 0, 0)
    p.eventCard:SetPoint("BOTTOMLEFT", 0, officer and 215 or 0)
    p.eventCard:SetPoint("BOTTOMRIGHT", 0, officer and 215 or 0)

    local actionWidth = math.max(120, math.max(240, p.rightCard:GetWidth() or 0) - 24)
    local function LayoutRow(list, y)
        local shown = {}
        for _, b in ipairs(list) do if b:IsShown() then shown[#shown + 1] = b end end
        local n = #shown
        if n == 0 then return end
        local w = math.floor((actionWidth - 6 * (n - 1)) / n)
        for i, b in ipairs(shown) do
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 12 + (i - 1) * (w + 6), y)
            b:SetSize(w, 22)
        end
    end
    for _, b in ipairs({ p.yesButton, p.maybeButton, p.noButton, p.tankButton, p.healerButton, p.dpsButton }) do b:Show() end
    LayoutRow({ p.yesButton, p.maybeButton, p.noButton }, -102)
    LayoutRow({ p.tankButton, p.healerButton, p.dpsButton }, -128)
    LayoutRow({ p.lockButton, p.confirmButton, p.attendanceButton, p.calendarButton }, -154)

    local rosterInnerWidth = math.max(240, p.rosterCard:GetWidth() or 0) - 20
    local columnWidth = math.floor((rosterInnerWidth - 30) / 4)
    p.rosterScrollChild:SetWidth(math.max(1, p.rosterScroll:GetWidth() or rosterInnerWidth))
    for i, col in ipairs(p.rosterColumns) do
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", (i - 1) * (columnWidth + 6), 0)
        col:SetPoint("BOTTOMLEFT", (i - 1) * (columnWidth + 6), 0)
        col:SetWidth(columnWidth)
        local header = p.rosterColumnHeaders[i]
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", p.rosterCard, "TOPLEFT", 10 + (i - 1) * (columnWidth + 6), -36)
        header:SetWidth(columnWidth)
    end

    -- event list
    for _, row in ipairs(p.eventRows) do row:Hide() end
    local events = SortedEvents()
    p.emptyText:SetShown(#events == 0)
    p.scrollChild:SetHeight(math.max(220, #events * 60))
    p.scrollChild:SetWidth(math.max(1, (p.scroll:GetWidth() or 310) - 12))
    for i, ev in ipairs(events) do
        local row = p.eventRows[i]
        if not row then
            row = ns.CreatePillButton(p.scrollChild, 0, 54, "")
            row.txt:ClearAllPoints()
            row.txt:SetPoint("TOPLEFT", 8, -6)
            row.txt:SetPoint("BOTTOMRIGHT", -8, 6)
            row.txt:SetJustifyH("LEFT")
            row.txt:SetJustifyV("MIDDLE")
            row.txt:SetWordWrap(false)
            p.eventRows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -((i - 1) * 60))
        row:SetPoint("TOPRIGHT", 0, -((i - 1) * 60))
        row:SetScript("OnClick", function()
            RedBookDB.selectedRaidId = ev.id
            ns.RefreshRaidView(f)
        end)
        row:Show()
        row:SetActive(event ~= nil and event.id == ev.id)
        local c = StatusCounts(ev)
        local past = IsPast(ev)
        row.txt:SetText((past and "|cff9a9488" or "|cffd4af37") .. CleanText(ev.title) .. "|r\n"
            .. "|cfff0e2c6" .. ns.RaidEventDateText(ev) .. "|r\n"
            .. "|cff44ff88Yes " .. c.YES .. "|r  |cffe5b84bMaybe " .. c.MAYBE .. "|r  |cffd9383aNo " .. c.NO .. "|r"
            .. "  |cff9a9488" .. StatusText(ev) .. (ev.cal and " - WoW calendar" or "") .. "|r")
    end

    -- detail header
    local mine
    if not event then
        p.detailTitle:SetText("|cffd4af37No Event Selected|r")
        p.detailDate:SetText("|cfff0e2c6Date TBD|r")
        p.detailNotes:SetText("|cffaaa38fCreate an event or wait for guild officers to post one.|r")
    else
        local c = StatusCounts(event)
        p.detailTitle:SetText("|cffd4af37" .. CleanText(event.title) .. "|r")
        p.detailDate:SetText("|cfff0e2c6" .. ns.RaidEventDateText(event) .. "|r  |cff9a9488Yes " .. c.YES .. "/"
            .. tostring(event.maxSize or 40) .. "  Maybe " .. c.MAYBE .. "  No " .. c.NO .. "  " .. StatusText(event) .. "|r")
        p.detailNotes:SetText("|cffaaa38f" .. (CleanText(event.notes) ~= "" and CleanText(event.notes) or "No notes") .. "|r")
        p.confirmButton:SetActive(event.confirmed and true or false)
        p.lockButton:SetActive(event.locked and true or false)
        p.calendarButton:SetActive(event.cal and true or false)
        p.calendarButton.txt:SetText("|cffd4af37" .. (event.cal and "On Calendar" or "WoW Calendar") .. "|r")
        p.attendanceButton:SetActive(event.attendanceAt and true or false)
        mine = event.signups[ns.GetPlayerFullName()]
    end
    for status, button in pairs(p.statusButtons) do button:SetActive(mine ~= nil and mine.s == status) end
    local shownRole = (mine and ROLE_SET[mine.role]) and mine.role or MyRoleDefault()
    for role, button in pairs(p.roleButtons) do button:SetActive(shownRole == role) end

    -- roster or stats
    local columns, headers = { {}, {}, {}, {} }, ROSTER_HEADERS
    if p.statsMode then
        headers = STAT_HEADERS
        p.rosterHeader:SetText("|cffd4af37Attendance & Popularity|r")
        p.statsButton.txt:SetText("|cffd4af37Show Roster|r")
        local stat = BuildStatColumns()
        for i = 1, 4 do
            for _, e in ipairs(stat[i]) do
                columns[i][#columns[i] + 1] = { text = (e.label or e.name) .. "  |cff9a9488" .. e.text .. "|r", name = e.name }
            end
        end
    else
        p.rosterHeader:SetText("|cffd4af37Roster Signups|r")
        p.statsButton.txt:SetText("|cffd4af37Show Stats|r")
        if event then
            local groups = BuildRoster(event)
            local keys = { "Tank", "Healer", "DPS" }
            for i, key in ipairs(keys) do
                for _, e in ipairs(groups[key]) do
                    columns[i][#columns[i] + 1] = { name = e.name, text = e.name .. (e.tag and ("  |cff9a9488(" .. e.tag .. ")|r") or "") }
                end
            end
            for _, e in ipairs(groups.Maybe) do
                columns[4][#columns[4] + 1] = { name = e.name, text = e.name .. "  |cffe5b84b(Maybe)|r" }
            end
            for _, e in ipairs(groups.No) do
                columns[4][#columns[4] + 1] = { name = e.name, text = e.name .. "  |cffd9383a(No)|r" }
            end
        end
    end
    for i = 1, 4 do p.rosterColumnHeaders[i]:SetText("|cffd4af37" .. headers[i] .. "|r") end

    local maxRows = 0
    for i = 1, 4 do maxRows = math.max(maxRows, #columns[i]) end
    p.rosterScrollChild:SetHeight(math.max(p.rosterScroll:GetHeight() or 120, maxRows * 18 + 8))
    for i, col in ipairs(p.rosterColumns) do
        for _, line in ipairs(col.lines) do line:Hide() end
        for j, e in ipairs(columns[i]) do
            local line = col.lines[j]
            if not line then
                line = col:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                line:SetPoint("TOPLEFT", 4, -4 - (j - 1) * 18)
                line:SetPoint("TOPRIGHT", -4, -4 - (j - 1) * 18)
                line:SetHeight(14)
                line:SetJustifyH("LEFT")
                line:SetWordWrap(false)
                col.lines[j] = line
            end
            line:SetText((e.name and not p.statsMode) and ("|c" .. ClassColor(e.name) .. e.text .. "|r") or e.text)
            line:Show()
        end
    end
end

function ns.RenderRaidTab(f)
    ns.BuildRaidView(f)
    ns.RefreshRaidView(f)
end

function ns.RenderCalendarTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffe5b84bGuild Calendar|r |cff8e887e(Raid events and guild activity)|r")
    if not f.calendarPanel then
        f.calendarPanel = ns.CreateCard(f, "Guild Calendar", 0, 0)
        ns.ApplySubpanelGeometry(f.calendarPanel, f)
        f.calendarPanel.summary = f.calendarPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.calendarPanel.summary:SetPoint("TOPLEFT", 14, -44)
        f.calendarPanel.summary:SetPoint("TOPRIGHT", -14, -44)
        f.calendarPanel.summary:SetJustifyH("LEFT")
        f.calendarPanel.summary:SetJustifyV("TOP")
    end
    f.calendarPanel:Show()
    local event = GetSelectedEvent()
    if event then
        local c = StatusCounts(event)
        f.calendarPanel.summary:SetText("|cffd4af37" .. CleanText(event.title) .. "|r\n"
            .. "|cfff0e2c6" .. ns.RaidEventDateText(event) .. "|r\n\n"
            .. (CleanText(event.notes) ~= "" and CleanText(event.notes) or "No notes yet.") .. "\n\n"
            .. "|cff9a9488Yes " .. c.YES .. "  Maybe " .. c.MAYBE .. "  No " .. c.NO .. " - " .. StatusText(event) .. "|r")
    else
        f.calendarPanel.summary:SetText("|cff9a9488No upcoming raid or event is scheduled.|r")
    end
end
