local addonName, ns = ...

local function RequestRoster(force)
    if not IsInGuild() then return end
    local now = GetTime and GetTime() or 0
    if not force and now - (ns.lastGuildRosterRequest or 0) < 10 then return end
    ns.lastGuildRosterRequest = now
    if SetGuildRosterShowOffline and not ns.guildRosterOfflineOverride then
        ns.guildRosterPreviousOffline = GetGuildRosterShowOffline and GetGuildRosterShowOffline() or false
        SetGuildRosterShowOffline(true)
        ns.guildRosterOfflineOverride = true
    end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

-- This client moved the guild functions into C_GuildInfo and no longer has GuildRosterSetMOTD / GuildRosterSetPublicNote /
-- GuildRosterSetOfficerNote (read from the game's own UI code). Every guild write goes through here; the old names are the fallback.
local GuildAPI = {}
ns.GuildAPI = GuildAPI

local function Yes(fn, ...) return fn and fn(...) and true or false end

-- A call the game refuses to an addon does not raise an error: it fires ADDON_ACTION_FORBIDDEN / BLOCKED and does nothing. Count those
-- so a write that was refused is not reported as saved.
local refused = 0
local refusedFrame = CreateFrame("Frame")
for _, event in ipairs({ "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do pcall(refusedFrame.RegisterEvent, refusedFrame, event) end
refusedFrame:SetScript("OnEvent", function(_, _, who) if who == addonName then refused = refused + 1 end end)

local REFUSED = "The game does not let addons save this."
local function Guarded(fn, ...)
    local before = refused
    local ok = pcall(fn, ...)
    if not ok then return false, "The game refused the change." end
    if refused ~= before then return false, REFUSED, true end
    return true
end

function GuildAPI.CanEditPublicNote() return Yes(CanEditPublicNote) end
function GuildAPI.CanEditOfficerNote()
    if C_GuildInfo and C_GuildInfo.CanEditOfficerNote then return Yes(C_GuildInfo.CanEditOfficerNote) end
    return Yes(CanEditOfficerNote)
end
function GuildAPI.CanEditMOTD()
    if CanEditMOTD then return Yes(CanEditMOTD) end
    return ns.IsDKPOfficer() and true or false
end
function GuildAPI.CanEditInfo()
    if CanEditGuildInfo then return Yes(CanEditGuildInfo) end
    return ns.IsDKPOfficer() and true or false
end

-- Returns true, or false, a short reason and whether the player has to do it in the game's own guild window.
function GuildAPI.SetNote(member, text, officer)
    if C_GuildInfo and C_GuildInfo.SetNote and member.guid then
        return Guarded(C_GuildInfo.SetNote, member.guid, text, not officer)
    end
    local setter = officer and GuildRosterSetOfficerNote or GuildRosterSetPublicNote
    if setter and member.index then
        return Guarded(setter, member.index, text)
    end
    return false, "This client cannot set notes from an addon.", true
end

function GuildAPI.SetMOTD(text)
    local setter = (C_GuildInfo and C_GuildInfo.SetMOTD) or GuildSetMOTD or GuildRosterSetMOTD
    if not setter then return false, "This client cannot set the message of the day from an addon.", true end
    return Guarded(setter, text)
end

function GuildAPI.SetInfo(text)
    local setter = (C_GuildInfo and C_GuildInfo.SetInfoText) or SetGuildInfoText
    if not setter then return false, "This client cannot set the guild information from an addon.", true end
    return Guarded(setter, text)
end

-- Adding a friend: a BattleTag (Name#1234) or an email goes to Battle.net as a Real ID / BattleTag request; anything else is a character name.
-- The game may refuse an addon's call; that is detected (see Guarded) and reported, and the O menu's own Add Friend button always works.
function GuildAPI.AddFriend(text)
    text = strtrim(tostring(text or ""))
    if text == "" or #text > 64 or text:find("[%c|]") then return false, "Enter a BattleTag such as Name#1234, an email, or a character name." end
    if text:find("#", 1, true) or text:find("@", 1, true) then
        if not BNSendFriendInvite then return false, "This client cannot send Battle.net friend requests from an addon.", true end
        return Guarded(BNSendFriendInvite, text, "")
    end
    local add = C_FriendList and C_FriendList.AddFriend
    if not add then return false, "This client cannot add character friends from an addon.", true end
    return Guarded(add, text)
end

ns.RegisterForm("ADD_FRIEND", {
    icon = "Interface\\Icons\\INV_Letter_15", color = "ff88ccff",
    title = "Add a friend",
    desc = "A BattleTag (Name#1234) or a Real ID email sends a Battle.net friend request; a plain name adds a character friend. The other person has to accept a Battle.net request.",
    accept = "Send Request",
    fields = { { key = "name", label = "BattleTag, email or character name", hint = "Name#1234", max = 64 } },
    onAccept = function(v)
        local ok, err = GuildAPI.AddFriend(v.name)
        if not ok then return false, err .. (err:find("does not let") and " Use the Add Friend button in the game's friends window (the O key)." or "") end
        print("|cffe5b84b[The Red Book]|r Friend request sent to " .. strtrim(tostring(v.name)) .. ".")
    end,
})

SLASH_REDBOOKFRIEND1 = "/rbfriend"
SlashCmdList["REDBOOKFRIEND"] = function(arg)
    arg = strtrim(arg or "")
    if arg == "" then ns.ShowForm("ADD_FRIEND"); return end
    local ok, err = GuildAPI.AddFriend(arg)
    print("|cffe5b84b[The Red Book]|r " .. (ok and ("Friend request sent to " .. arg .. ".") or tostring(err)))
end

-- Rank actions. The game refuses these functions to addons, but it registers /gpromote, /gdemote, /guninvite and /gleader as
-- secure slash commands, so a secure button the player clicks can send them. These only build the line and say what the rank allows.
local RANK_SLASH = {
    promote = { "SLASH_GUILD_PROMOTE1", "/gpromote" },
    demote = { "SLASH_GUILD_DEMOTE1", "/gdemote" },
    remove = { "SLASH_GUILD_UNINVITE1", "/guninvite" },
    leader = { "SLASH_GUILD_LEADER1", "/gleader" },
}

function GuildAPI.MyRankIndex()
    if not (IsInGuild and IsInGuild()) or not GetGuildInfo then return nil end
    local _, _, index = GetGuildInfo("player")
    return tonumber(index)
end

function GuildAPI.RankName(index)
    local name = GuildControlGetRankName and tonumber(index) and GuildControlGetRankName(index + 1)
    return (name and name ~= "") and name or nil
end

-- The roster spells a surname with a space and the game's commands want it that way. Names that could carry a second command are refused.
function GuildAPI.RankCommand(action, name)
    local slash = RANK_SLASH[action]
    name = strtrim(tostring(name or ""))
    if not slash or name == "" or name:find("[;/\\|\r\n]") then return nil end
    local command = _G[slash[1]]
    if type(command) ~= "string" or not command:match("^/%S+$") then command = slash[2] end
    return command .. " " .. name
end

-- Returns whether the action is open to you for this member, and a short reason when it is not.
function GuildAPI.CanRankAction(action, member)
    if not (member and member.name) then return false, "No member selected." end
    if member.name == ns.GetPlayerFullName() then return false, "That is you." end
    local mine, theirs = GuildAPI.MyRankIndex(), tonumber(member.rankIndex)
    if not mine or not theirs or theirs >= 99 then return false, "Rank not known yet." end
    local total = GuildControlGetNumRanks and tonumber(GuildControlGetNumRanks()) or 0
    if action == "promote" then
        if not Yes(CanGuildPromote) then return false, "Your rank cannot promote." end
        if theirs - 1 <= mine then return false, "You can only promote people to a rank below your own." end
    elseif action == "demote" then
        if not Yes(CanGuildDemote) then return false, "Your rank cannot demote." end
        if theirs <= mine then return false, "You cannot demote someone of your rank or above." end
        if total > 0 and theirs >= total - 1 then return false, "They are already at the lowest rank." end
    elseif action == "remove" then
        if not Yes(CanGuildRemove) then return false, "Your rank cannot remove members." end
        if theirs <= mine then return false, "You cannot remove someone of your rank or above." end
    elseif action == "leader" then
        if not Yes(IsGuildLeader) then return false, "Only the guild leader can hand over leadership." end
    else
        return false, "Unknown action."
    end
    return true
end

local function MakeInput(parent, name, width)
    local edit = CreateFrame("EditBox", name, parent, "BackdropTemplate")
    edit:SetSize(width, 24)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(80)
    edit:SetFontObject(GameFontHighlightSmall)
    edit:SetTextInsets(7, 7, 0, 0)
    edit:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    edit:SetBackdropColor(0.13, 0.14, 0.17, 1)
    edit:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return edit
end

local function SafeMemberInRange(member)
    if not member or not member.online then return false end

    local inRange
    if CheckInteractDistance then
        inRange = CheckInteractDistance(member.name, 1)
    end
    if issecretvalue and issecretvalue(inRange) then inRange = nil end

    if not inRange and UnitInRange then
        inRange = UnitInRange(member.name)
        if issecretvalue and issecretvalue(inRange) then inRange = nil end
    end

    if inRange then return true end
    return false
end

local function RosterRow(index)
    local fullName, rankName, rankIndex, level, _, zone, publicNote, officerNote, online, status, className, _, _, _, _, _, guid = GetGuildRosterInfo(index)
    if not fullName then return nil end
    return {
        index = index, name = ns.CleanName(fullName), rank = rankName or "", rankIndex = tonumber(rankIndex) or 99,
        level = tonumber(level) or 0, zone = zone or "", note = publicNote or "", officerNote = officerNote or "",
        online = online and true or false, status = status or "", class = className or "", guid = guid
    }
end

-- One member by name, without building and sorting the whole roster.
local function FindRosterRow(name)
    for index = 1, (GetNumGuildMembers() or 0) do
        local row = RosterRow(index)
        if row and row.name == name then return row end
    end
end

local function BuildRows()
    local rows = {}
    if not IsInGuild() then return rows end
    for index = 1, (GetNumGuildMembers() or 0) do
        local row = RosterRow(index)
        if row and (not ns.guildRosterOnlineOnly or row.online) then rows[#rows + 1] = row end
    end
    local sortKey = ns.guildRosterSort or "name"
    table.sort(rows, function(a, b)
        if sortKey == "rank" and a.rankIndex ~= b.rankIndex then return a.rankIndex < b.rankIndex end
        if sortKey == "level" and a.level ~= b.level then return a.level > b.level end
        if a.online ~= b.online then return a.online end
        return a.name:lower() < b.name:lower()
    end)
    return rows
end

local function FindNamedValue(values, name)
    local wanted = ns.CleanName(name):lower()
    for key, value in pairs(values or {}) do
        if ns.CleanName(key):lower() == wanted then return value end
    end
end

local function MemberLedgerText(member)
    local balance = FindNamedValue(RedBookDB.dkp, member.name)
    local stats = FindNamedValue(RedBookDB.dkpStats, member.name) or {}
    local dkpLine = balance ~= nil and tostring(tonumber(balance) or 0) .. " DKP" or "No DKP record"
    local statLine = string.format("Earned %d  |  Spent %d  |  Raids %d",
        tonumber(stats.earned) or 0, tonumber(stats.spent) or 0, tonumber(stats.raids) or 0)
    local professionMap = FindNamedValue(RedBookDB.crafters, member.name) or {}
    local professions = {}
    for profession, recipes in pairs(professionMap) do
        if type(recipes) == "table" then
            local count = 0
            for recipe in pairs(recipes) do if not recipe:match("^__") then count = count + 1 end end
            local skill, maxSkill = tonumber(recipes.__SKILL__), tonumber(recipes.__MAX__)
            if skill and maxSkill and maxSkill > 0 then
                professions[#professions + 1] = string.format("%s %d/%d (%d recipes)", profession, skill, maxSkill, count)
            else
                professions[#professions + 1] = string.format("%s (%d recipes)", profession, count)
            end
        end
    end
    table.sort(professions)
    local professionText = #professions > 0 and table.concat(professions, ", ") or "No profession data"

    local recent, kudos = {}, 0
    for i = #RedBookDB.entries, 1, -1 do
        local entry = RedBookDB.entries[i]
        if entry and ns.CleanName(entry.char):lower() == ns.CleanName(member.name):lower() then
            if entry.cat == "Kudos" then kudos = kudos + 1 end
            if #recent < 3 then
                local text = tostring(entry.text or "")
                if #text > 72 then text = text:sub(1, 69) .. "..." end
                recent[#recent + 1] = string.format("|cff888888[%s]|r %s", entry.ts or "", text)
            end
        end
    end
    local activityText = #recent > 0 and table.concat(recent, "\n") or "No recent chronicle entries"
    local lastReason = stats.last and stats.last ~= "" and ("  |  Last: " .. stats.last) or ""
    local standing = ns.IsOfficer and ns.IsOfficer() and ns.StandingLine and ns.StandingLine(member.name)
    return string.format("|cffe5b84bDKP:|r %s\n|cffaaa38f%s%s|r\n\n|cffe5b84bProfessions:|r\n%s\n\n|cffe5b84bKudos:|r %d\n\n|cffe5b84bGenerosity:|r %s\n\n%s|cffe5b84bRecent Chronicle:|r\n%s",
        dkpLine, statLine, lastReason, professionText, kudos, ns.GenerosityLine and ns.GenerosityLine(member.name) or "No gifts logged yet",
        standing and ("|cffe5b84bStanding (officers):|r " .. standing .. "\n\n") or "", activityText)
end

local function ShowMemberDetails(panel, member)
    ns.selectedGuildMember = member
    local balance = FindNamedValue(RedBookDB.dkp, member.name)
    local stats = FindNamedValue(RedBookDB.dkpStats, member.name) or {}
    local kudos = 0
    local professionMap = FindNamedValue(RedBookDB.crafters, member.name) or {}
    local professions = {}
    for profession, recipes in pairs(professionMap) do
        if type(recipes) == "table" then
            local count = 0
            for recipe in pairs(recipes) do if not recipe:match("^__") then count = count + 1 end end
            local skill, maxSkill = tonumber(recipes.__SKILL__), tonumber(recipes.__MAX__)
            professions[#professions + 1] = skill and maxSkill and
                string.format("%s %d/%d (%d recipes)", profession, skill, maxSkill, count) or
                string.format("%s (%d recipes)", profession, count)
        end
    end
    table.sort(professions)
    for i = #RedBookDB.entries, 1, -1 do
        local entry = RedBookDB.entries[i]
        if entry and ns.CleanName(entry.char):lower() == ns.CleanName(member.name):lower() and entry.cat == "Kudos" then
            kudos = kudos + 1
        end
    end

    panel.detail.title:SetText("|cffe5b84b" .. member.name .. "|r")
    panel.detail.rank:SetText("|cfff0e2c6Rank:|r " .. member.rank .. "  |cfff0e2c6Level:|r " .. (member.level > 0 and member.level or "Unknown"))
    panel.detail.zone:SetText("|cfff0e2c6" .. (member.online and "Zone" or "Last online") .. ":|r " .. (member.zone ~= "" and member.zone or "-")
        .. (ns.IsFoundingMember(member.name) and "  |cffd4af37[Founding Member]|r" or ""))
    local alts, mainName = ns.GetAltsOf(member.name), ns.GetMainOf(member.name)
    if alts then
        panel.detail.alts:SetText("|cfff0e2c6Alts:|r " .. table.concat(alts, ", "))
    elseif mainName then
        panel.detail.alts:SetText("|cfff0e2c6Alt of|r " .. mainName)
    else
        panel.detail.alts:SetText("")
    end
    panel.detail.publicNoteText:SetText("|cffe5b84bPublic Note|r\n" .. (member.note ~= "" and member.note or "No public note"))
    panel.detail.officerNoteText:SetText("|cffe5b84bOfficer Note|r\n" .. (member.officerNote ~= "" and member.officerNote or "No officer note"))
    panel.detail.dkp:SetText("|cffe5b84bRed Book DKP|r\n" .. tostring(tonumber(balance) or 0) ..
        "  |cffaaa38fEarned " .. (tonumber(stats.earned) or 0) .. "  Spent " .. (tonumber(stats.spent) or 0) .. "|r")
    panel.detail.kudos:SetText("|cffe5b84bKudos|r\n" .. kudos)
    panel.detail.professions:SetText("|cffe5b84bProfessions|r\n" .. (#professions > 0 and table.concat(professions, "\n") or "No profession data"))
    panel.detail.professions:SetHeight(panel.detail.professions:GetStringHeight())
    panel.detail.professionsChild:SetHeight(math.max(1, panel.detail.professions:GetHeight()))
    panel.detail.publicEdit:SetShown(GuildAPI.CanEditPublicNote())
    panel.detail.officerEdit:SetShown(GuildAPI.CanEditOfficerNote())

    local activity = panel.activity
    activity.title:SetText("|cffe5b84bMember Chronicles|r")
    for _, row in ipairs(activity.chronicleLines) do
        row:SetText("")
        row:Hide()
    end
    local count = 0
    for i = #RedBookDB.entries, 1, -1 do
        local entry = RedBookDB.entries[i]
        if entry and ns.CleanName(entry.char):lower() == ns.CleanName(member.name):lower() then
            count = count + 1
            local row = activity.chronicleLines[count]
            if not row then
                row = activity.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row:SetJustifyH("LEFT"); row:SetWordWrap(true)
                activity.chronicleLines[count] = row
            end
            row:ClearAllPoints(); row:SetPoint("TOPLEFT", 12, -(count - 1) * 44)
            row:SetWidth(activity.scroll:GetWidth() - 24)
            local text = tostring(entry.text or "")
            if #text > 92 then text = text:sub(1, 89) .. "..." end
            row:SetText(string.format("|cff888888%s|r  |cffe5b84b%s|r\n%s", entry.ts or "", entry.cat or "Note", text))
            row:Show()
            if count >= 7 then break end
        end
    end
    if count == 0 then
        activity.empty:SetText("|cffaaa38fNo recent chronicle entries.|r")
        activity.empty:Show()
    else
        activity.empty:Hide()
    end
    activity.child:SetWidth(activity.scroll:GetWidth())
    activity.child:SetHeight(math.max(activity.scroll:GetHeight(), count * 44))
    activity.scroll:SetVerticalScroll(0)
    activity.whisper:SetShown(member.name ~= ns.GetPlayerFullName())
    local inRange = SafeMemberInRange(member)
    activity.inspect:SetShown(inRange and (InspectUnit or NotifyInspect) and true or false)
end

-- Rank and removal window for one member. Promote, Demote, Remove and Make Leader are secure buttons that send the game's own commands.
-- Remove and Make Leader need two clicks (the first arms them, and they disarm after a few seconds).
local function RefreshRankDialog(dialog)
    local member = dialog.member
    if not member then return end
    local mine = GuildAPI.MyRankIndex()
    dialog.title:SetText("|cffe5b84b" .. member.name .. "|r")
    local theirs = tonumber(member.rankIndex)
    dialog.info:SetText("|cfff0e2c6Rank:|r " .. (member.rank ~= "" and member.rank or "?")
        .. "    |cfff0e2c6Your rank:|r " .. (GuildAPI.RankName(mine) or "?"))
    local reasons = {}
    for _, key in ipairs({ "promote", "demote", "remove", "leader" }) do
        local button = dialog[key]
        local ok, why = GuildAPI.CanRankAction(key, member)
        button.allowed = ok
        local label = button.baseLabel
        if key == "promote" and ok then label = "Promote to " .. (GuildAPI.RankName(theirs - 1) or "next rank")
        elseif key == "demote" and ok then label = "Demote to " .. (GuildAPI.RankName(theirs + 1) or "next rank") end
        if ok and dialog.armed == key then label = "|cffff5555Click again: " .. button.baseLabel .. "|r" end
        button.txt:SetText((ok and (button.prefix or "") or "|cff6f6a62") .. label .. "|r")
        button:SetAlpha(ok and 1 or 0.55)
        if not ok and why and (key ~= "leader" or Yes(IsGuildLeader)) then reasons[#reasons + 1] = button.baseLabel .. ": " .. why end
        if button.secure and not (InCombatLockdown and InCombatLockdown()) then
            button.secure:SetAttribute("macrotext", tostring(button.secure.macroFn and button.secure.macroFn() or ""))
        end
    end
    dialog.reasons:SetText(#reasons > 0 and ("|cff8e887e" .. table.concat(reasons, "\n") .. "|r") or "")
    local isLeader = Yes(IsGuildLeader)
    dialog.leader:SetShown(isLeader)
    dialog.remove:ClearAllPoints()
    dialog.remove:SetPoint("TOPLEFT", 14, -128)
    if isLeader then dialog.remove:SetPoint("TOPRIGHT", dialog, "TOP", -4, -128) else dialog.remove:SetPoint("TOPRIGHT", -14, -128) end
end

local function ShowRankDialog(member)
    if not member then return end
    if InCombatLockdown and InCombatLockdown() then
        print("|cffe5b84b[The Red Book]|r Rank changes cannot be sent during combat.")
        return
    end
    local dialog = ns.guildRankDialog
    if not dialog then
        dialog = ns.MakeFlatBox(UIParent, 0.06, 0.06, 0.08, 0.99, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        dialog:SetSize(380, 300); dialog:SetPoint("CENTER", 0, 80)
        dialog:SetFrameStrata("DIALOG"); dialog:SetFrameLevel(450); dialog:EnableMouse(true)
        ns.ConfigureInternalPopover(dialog)
        dialog.title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        dialog.title:SetPoint("TOPLEFT", 14, -12); dialog.title:SetPoint("TOPRIGHT", -14, -12)
        dialog.title:SetJustifyH("LEFT"); dialog.title:SetWordWrap(false)
        dialog.info = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        dialog.info:SetPoint("TOPLEFT", 14, -38); dialog.info:SetPoint("TOPRIGHT", -14, -38)
        dialog.info:SetJustifyH("LEFT"); dialog.info:SetWordWrap(false)
        dialog.reasons = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        dialog.reasons:SetPoint("TOPLEFT", 14, -176); dialog.reasons:SetPoint("TOPRIGHT", -14, -176)
        dialog.reasons:SetJustifyH("LEFT"); dialog.reasons:SetJustifyV("TOP"); dialog.reasons:SetWordWrap(true)
        local function Make(key, label, color, confirm)
            local button = ns.MakeFlatBtn(dialog, 170, 28, label, color)
            button.baseLabel, button.prefix = label, color
            dialog[key] = button
            ns.AttachSecureMacro(button, function()
                if not button.allowed or (confirm and dialog.armed ~= key) then return "" end
                return GuildAPI.RankCommand(key, dialog.member and dialog.member.name) or ""
            end, function()
                if button.allowed and not (confirm and dialog.armed ~= key) then
                    ns.guildCommandAt = GetTime and GetTime() or 0
                    ns.lastGuildCommand = GuildAPI.RankCommand(key, dialog.member and dialog.member.name) or ""
                    dialog.armed = nil
                    RequestRoster(true)
                    dialog.waitRoster = true
                    if C_Timer and C_Timer.After then
                        C_Timer.After(1.5, function()
                            if dialog.waitRoster then RequestRoster(true) end
                        end)
                    end
                elseif button.allowed then
                    dialog.armed, dialog.armedAt = key, GetTime and GetTime() or 0
                end
                RefreshRankDialog(dialog)
            end)
        end
        Make("promote", "Promote", "|cff44ff88")
        dialog.promote:SetPoint("TOPLEFT", 14, -64); dialog.promote:SetPoint("TOPRIGHT", -14, -64)
        Make("demote", "Demote", "|cffe5b84b")
        dialog.demote:SetPoint("TOPLEFT", 14, -96); dialog.demote:SetPoint("TOPRIGHT", -14, -96)
        Make("remove", "Remove from guild", "|cffff7766", true)
        dialog.remove:SetPoint("TOPLEFT", 14, -128); dialog.remove:SetPoint("TOPRIGHT", dialog, "TOP", -4, -128)
        Make("leader", "Make Guild Leader", "|cffff5555", true)
        dialog.leader:SetPoint("TOPLEFT", dialog, "TOP", 4, -128); dialog.leader:SetPoint("TOPRIGHT", -14, -128)
        dialog.control = ns.MakeFlatBtn(dialog, 170, 24, "Guild Control: ranks and permissions", "|cffb9c4cf")
        dialog.control:SetPoint("BOTTOMLEFT", 14, 12)
        dialog.control:SetScript("OnClick", function() ns.ShowGuildCommand("/rbguildcontrol") end)
        dialog.close = ns.MakeFlatBtn(dialog, 80, 24, "Close", "|cfff0e2c6")
        dialog.close:SetPoint("BOTTOMRIGHT", -14, 12)
        dialog.control:SetPoint("BOTTOMRIGHT", dialog.close, "BOTTOMLEFT", -6, 0)
        dialog.close:SetScript("OnClick", function() dialog:Hide() end)
        dialog:SetScript("OnHide", function(self) self.armed = nil; self.waitRoster = nil end)
        -- The game says the roster changed: take the member's new rank from it (one member, not a full redraw).
        dialog:RegisterEvent("GUILD_ROSTER_UPDATE")
        dialog:SetScript("OnEvent", function(self)
            if not (self:IsShown() and self.member) or self.eventPending then return end
            self.eventPending = true
            C_Timer.After(0.3, function()
                self.eventPending = false
                local row = self.member and FindRosterRow(self.member.name)
                if row and self:IsShown() then
                    if row.rankIndex ~= self.member.rankIndex then self.waitRoster = nil end
                    self.member = row
                    RefreshRankDialog(self)
                end
            end)
        end)
        dialog:SetScript("OnUpdate", function(self, elapsed)
            if self.armed and (GetTime() - (self.armedAt or 0)) > 8 then
                self.armed = nil
                RefreshRankDialog(self)
            end
        end)
        _G.RedBookGuildRankDialog = dialog
        tinsert(UISpecialFrames, "RedBookGuildRankDialog")
        ns.guildRankDialog = dialog
    end
    dialog.member, dialog.armed = member, nil
    RefreshRankDialog(dialog)
    dialog:Show(); dialog:Raise()
end
ns.ShowRankDialog = ShowRankDialog

ns.tourExtras = ns.tourExtras or {}
table.insert(ns.tourExtras, {
    name = "Rank window",
    open = function() ShowRankDialog({ name = "Tour Member", rank = "Kahuna", rankIndex = 2, level = 60, online = false }) end,
    frame = function() return ns.guildRankDialog end,
    close = function() if ns.guildRankDialog then ns.guildRankDialog:Hide() end end,
})

local function ShowMemberMenu(f, member, anchor)
    local menu = ns.guildMemberMenu
    if not menu then
        menu = CreateFrame("Frame", "RedBookGuildMemberContextMenu", UIParent, "BackdropTemplate")
        menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        menu:SetBackdropColor(0.045, 0.050, 0.060, 0.99)
        menu:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        menu:SetFrameStrata("DIALOG"); menu:SetFrameLevel(400); menu:SetClampedToScreen(true)
        menu:SetSize(230, 230); menu:EnableMouse(true)
        menu.title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        menu.title:SetPoint("TOPLEFT", 12, -10); menu.title:SetTextColor(0.94, 0.78, 0.40)
        menu.actions = {}
        -- Closes shortly after the pointer leaves it, so it never lingers on screen.
        menu.outsideFor = 0
        menu:SetScript("OnShow", function(self) self.outsideFor = 0 end)
        menu:SetScript("OnUpdate", function(self, elapsed)
            if self:IsMouseOver(8, -8, -8, 8) then
                self.outsideFor = 0
            else
                self.outsideFor = self.outsideFor + (elapsed or 0)
                if self.outsideFor > 0.4 then self:Hide() end
            end
        end)
        tinsert(UISpecialFrames, "RedBookGuildMemberContextMenu")
        ns.guildMemberMenu = menu
    end

    local actions = {
        { label = "View Chronicles", run = function(m)
            ns.selectedRosterMember = m.name
            ns.selectedMember = m.name
            ns.mainPage = "ROSTER"
            ns.currentFilter = "GUILD_ROSTER"
            f:RefreshPages()
        end },
        { label = "View Professions", run = function(m)
            ns.selectedCrafter = m.name; ns.craftFilterProf = "All"; ns.craftSearchText = ""
            ns.mainPage = "ROSTER"; ns.currentFilter = "CRAFTERS"; f:RefreshPages()
        end },
        { label = "View DKP", run = function()
            ns.mainPage = "TREASURE"; ns.currentFilter = "DKP"; f:RefreshPages()
        end },
        { label = "Whisper", run = function(m)
            if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. m.name .. " ") end
        end },
        { label = "Invite to Group", secure = function(m) return "/invite " .. m.name end,
            available = function(m) return m.online and m.name ~= ns.GetPlayerFullName() end },
        { label = "Target", secure = function(m) return "/target " .. m.name end,
            available = function(m) return m.online and m.name ~= ns.GetPlayerFullName() end },
        { label = "Add Friend", available = function(m) return m.name ~= ns.GetPlayerFullName() and C_FriendList and C_FriendList.AddFriend and true or false end,
            run = function(m) C_FriendList.AddFriend(m.name) end },
        { label = "Inspect", available = function(m) return m.online and (InspectUnit or NotifyInspect) end, run = function(m)
            if InspectUnit then InspectUnit(m.name)
            elseif NotifyInspect then
                if InspectFrame_LoadUI then InspectFrame_LoadUI() end
                NotifyInspect(m.name)
                if InspectFrame_Show then InspectFrame_Show(m.name) end
            end
        end },
        { label = "Give Kudos", run = function(m)
            ns.ShowForm("GIVE_KUDOS", m.name)
        end },
        { label = "Rank, Promote and Remove", available = function() return IsInGuild() end, run = function(m)
            ShowRankDialog(m)
        end },
        { label = "Officer Mark", available = function() return ns.IsOfficer() end, run = function(m)
            ns.deskPrefill = m.name
            ns.mainPage = "ROSTER"; ns.currentFilter = "DESK"; f:RefreshPages()
        end }
    }

    menu.currentMember = member
    menu.title:SetText("|cffe5b84b" .. member.name .. "|r")
    local visible = 0
    for i, action in ipairs(actions) do
        local button = menu.actions[i]
        if not button then
            button = ns.MakeFlatBtn(menu, 206, 26, action.label, "|cfff0e2c6")
            menu.actions[i] = button
        end
        local allowed = not action.available or action.available(member)
        button:SetShown(allowed)
        if allowed then
            visible = visible + 1
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 12, -34 - (visible - 1) * 29)
            if action.secure then
                button:SetScript("OnClick", nil)
                ns.AttachSecureMacro(button, function() return action.secure(menu.currentMember) end, function() menu:Hide() end)
            else
                button:SetScript("OnClick", function() menu:Hide(); action.run(menu.currentMember) end)
            end
        end
    end
    menu:SetHeight(42 + visible * 29)
    menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:SetFrameLevel(1000)
    menu:ClearAllPoints()
    -- Open at the mouse pointer so it is never hidden behind other windows.
    if GetCursorPosition then
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 12, y / scale + 12)
    else
        menu:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    end
    menu:Show()
end

local function EnsureRosterPanel(f)
    if f.guildRosterPanel then return f.guildRosterPanel end
    local panel = ns.MakeFlatBox(f, 0.055, 0.060, 0.070, 0.98, 0.42, 0.36, 0.24, 1)
    ns.ApplySubpanelGeometry(panel, f)

    panel.heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel.heading:SetPoint("TOPLEFT", 14, -12)
    panel.heading:SetTextColor(0.94, 0.78, 0.40)
    panel.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.status:SetPoint("LEFT", panel.heading, "RIGHT", 12, 0)
    panel.status:SetJustifyH("LEFT")

    panel.search = MakeInput(panel, "RedBookGuildRosterSearch", 210)
    panel.search:SetPoint("TOPLEFT", 14, -42)
    panel.search:SetText(ns.guildRosterSearch or "")
    panel.search:SetScript("OnTextChanged", function(self, userInput)
        if userInput then ns.guildRosterSearch = strtrim(self:GetText() or "") end
        if f:IsShown() and ns.mainPage == "ROSTER" and ns.currentFilter == "GUILD_ROSTER" then ns.RenderGuildRosterTab(f) end
    end)

    panel.onlineButton = ns.MakeFlatBtn(panel, 112, 24, "Online Only", "|cfff0e2c6")
    panel.onlineButton:SetPoint("LEFT", panel.search, "RIGHT", 8, 0)
    panel.onlineButton:SetScript("OnClick", function()
        ns.guildRosterOnlineOnly = not ns.guildRosterOnlineOnly
        ns.RenderGuildRosterTab(f)
    end)

    panel.refreshButton = ns.MakeFlatBtn(panel, 92, 24, "Refresh", "|cffe5b84b")
    panel.refreshButton:SetPoint("TOPRIGHT", -14, -42)
    panel.refreshButton:SetScript("OnClick", function() RequestRoster(true) end)

    panel.columnHeader = ns.MakeFlatBox(panel, 0.075, 0.080, 0.095, 0.98, 0.35, 0.30, 0.22, 1)
    panel.columnHeader:SetPoint("TOPLEFT", 14, -76)
    panel.columnHeader:SetWidth(262)
    panel.columnHeader:SetHeight(26)
    panel.sortButtons = {}
    local columns = {
        { key = "name", label = "Member", x = 8, width = 118 },
        { key = "rank", label = "Guild Rank", x = 126, width = 92 },
        { key = "level", label = "Lvl", x = 220, width = 28 }
    }
    for i, column in ipairs(columns) do
        local sortKey = column.key
        local button = ns.MakeFlatBtn(panel.columnHeader, column.width, 22, column.label, "|cffe5b84b")
        button:SetPoint("LEFT", panel.columnHeader, "LEFT", column.x, 0)
        button:SetScript("OnClick", function()
            ns.guildRosterSort = sortKey
            ns.RenderGuildRosterTab(f)
        end)
        panel.sortButtons[i] = button
    end

    panel.list = CreateFrame("ScrollFrame", nil, panel)
    panel.list:SetPoint("TOPLEFT", panel.columnHeader, "BOTTOMLEFT", 0, -4)
    panel.list:SetPoint("BOTTOMLEFT", 14, 14)
    panel.list:SetWidth(panel.columnHeader:GetWidth())
    panel.list:EnableMouseWheel(true)
    panel.child = CreateFrame("Frame", nil, panel.list)
    panel.child:SetSize(panel.list:GetWidth(), 1)
    panel.list:SetScrollChild(panel.child)
    ns.StyleScrollFrame(panel.list)
    panel.rows = {}
    panel:SetScript("OnHide", function()
        if ns.guildRosterOfflineOverride and SetGuildRosterShowOffline then
            SetGuildRosterShowOffline(ns.guildRosterPreviousOffline and true or false)
            ns.guildRosterOfflineOverride = nil
            ns.guildRosterPreviousOffline = nil
        end
    end)

    panel.detail = ns.MakeFlatBox(panel, 0.070, 0.075, 0.090, 0.98, 0.35, 0.30, 0.22, 1)
    panel.detail:SetPoint("TOPLEFT", panel.columnHeader, "TOPRIGHT", 10, 0)
    panel.detail:SetPoint("BOTTOMLEFT", panel.list, "BOTTOMRIGHT", 10, 0)
    panel.detail:SetWidth(250)
    panel.detail.title = panel.detail:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.detail.title:SetPoint("TOPLEFT", 10, -10)
    panel.detail.title:SetWidth(226)
    panel.detail.title:SetJustifyH("LEFT")
    panel.detail.title:SetMaxLines(1)
    panel.detail.title:SetWordWrap(false)
    panel.detail.rank = panel.detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.detail.rank:SetPoint("TOPLEFT", 12, -38); panel.detail.rank:SetWidth(226); panel.detail.rank:SetJustifyH("LEFT")
    panel.detail.zone = panel.detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.detail.zone:SetPoint("TOPLEFT", 12, -56); panel.detail.zone:SetWidth(226); panel.detail.zone:SetJustifyH("LEFT")
    panel.detail.zone:SetWordWrap(false); panel.detail.zone:SetMaxLines(1)
    panel.detail.alts = panel.detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.detail.alts:SetPoint("TOPLEFT", 12, -200); panel.detail.alts:SetWidth(226); panel.detail.alts:SetJustifyH("LEFT")
    panel.detail.alts:SetWordWrap(false); panel.detail.alts:SetMaxLines(1)
    panel.detail.publicNoteText = panel.detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.detail.publicNoteText:SetPoint("TOPLEFT", 12, -82); panel.detail.publicNoteText:SetWidth(226); panel.detail.publicNoteText:SetJustifyH("LEFT"); panel.detail.publicNoteText:SetHeight(28); panel.detail.publicNoteText:SetJustifyV("TOP")
    panel.detail.officerNoteText = panel.detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.detail.officerNoteText:SetPoint("TOPLEFT", 12, -114); panel.detail.officerNoteText:SetWidth(226); panel.detail.officerNoteText:SetJustifyH("LEFT"); panel.detail.officerNoteText:SetHeight(28); panel.detail.officerNoteText:SetJustifyV("TOP")
    panel.detail.dkp = panel.detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.detail.dkp:SetPoint("TOPLEFT", 12, -158); panel.detail.dkp:SetWidth(108); panel.detail.dkp:SetJustifyH("LEFT"); panel.detail.dkp:SetWordWrap(true)
    panel.detail.kudos = panel.detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.detail.kudos:SetPoint("TOPLEFT", 130, -158); panel.detail.kudos:SetWidth(108); panel.detail.kudos:SetJustifyH("LEFT"); panel.detail.kudos:SetWordWrap(true)
    panel.detail.professionsScroll = CreateFrame("ScrollFrame", nil, panel.detail)
    panel.detail.professionsScroll:SetPoint("TOPLEFT", 12, -218)
    panel.detail.professionsScroll:SetPoint("BOTTOMRIGHT", -12, 40)
    panel.detail.professionsScroll:EnableMouseWheel(true)
    panel.detail.professionsChild = CreateFrame("Frame", nil, panel.detail.professionsScroll)
    panel.detail.professionsChild:SetSize(226, 1)
    panel.detail.professionsScroll:SetScrollChild(panel.detail.professionsChild)
    panel.detail.professions = panel.detail.professionsChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.detail.professions:SetPoint("TOPLEFT", 0, 0); panel.detail.professions:SetWidth(276); panel.detail.professions:SetJustifyH("LEFT"); panel.detail.professions:SetJustifyV("TOP"); panel.detail.professions:SetWordWrap(true)
    ns.StyleScrollFrame(panel.detail.professionsScroll)

    local function OpenNoteEditor(member, officer)
        local canEdit = officer and GuildAPI.CanEditOfficerNote() or (not officer and GuildAPI.CanEditPublicNote())
        if not canEdit then
            print("|cffff7766[The Red Book]|r Note editing is not available for your rank.")
            return
        end
        if not ns.guildNoteDialog then
            local dialog = ns.MakeFlatBox(UIParent, 0.06, 0.06, 0.08, 0.99, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            dialog:SetSize(380, 156); dialog:SetPoint("CENTER"); dialog:SetFrameStrata("DIALOG")
            dialog.label = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            dialog.label:SetPoint("TOPLEFT", 14, -12)
            dialog.input = MakeInput(dialog, nil, 350)
            dialog.input:SetPoint("TOPLEFT", 14, -42); dialog.input:SetMaxLetters(31)
            dialog.save = ns.MakeFlatBtn(dialog, 82, 22, "Save", "|cff44dd88")
            dialog.save:SetPoint("BOTTOMRIGHT", -14, 12)
            dialog.cancel = ns.MakeFlatBtn(dialog, 82, 22, "Cancel", "|cfff0e2c6")
            dialog.cancel:SetPoint("RIGHT", dialog.save, "LEFT", -8, 0)
            dialog.cancel:SetScript("OnClick", function() dialog:Hide() end)
            ns.guildNoteDialog = dialog
        end
        local dialog = ns.guildNoteDialog
        dialog.member = member
        dialog.officer = officer
        dialog.label:SetText(string.format("|cffe5b84b%s for %s|r", officer and "Officer note" or "Public note", member.name))
        dialog.input:SetText(officer and member.officerNote or member.note or "")
        dialog.save:SetScript("OnClick", function()
            local text = dialog.input:GetText() or ""
            local ok, err, needsWindow = GuildAPI.SetNote(dialog.member, text, dialog.officer)
            if not ok then
                print("|cffff7766[The Red Book]|r " .. tostring(err))
                if needsWindow then ns.ShowGuildCommand("/rbguildwindow " .. text) end
            end
            dialog:Hide()
            RequestRoster(true)
        end)
        dialog:Show()
    end

    panel.detail.publicEdit = ns.MakeFlatBtn(panel.detail, 108, 22, "Edit Public Note", "|cffe5b84b")
    panel.detail.publicEdit:SetPoint("BOTTOMLEFT", 10, 10)
    panel.detail.publicEdit:SetScript("OnClick", function()
        if ns.selectedGuildMember then OpenNoteEditor(ns.selectedGuildMember, false) end
    end)
    panel.detail.officerEdit = ns.MakeFlatBtn(panel.detail, 108, 22, "Edit Officer Note", "|cffe5b84b")
    panel.detail.officerEdit:SetPoint("BOTTOMRIGHT", -10, 10)
    panel.detail.officerEdit:SetScript("OnClick", function()
        if ns.selectedGuildMember then OpenNoteEditor(ns.selectedGuildMember, true) end
    end)
    panel.detail.publicEdit:Hide(); panel.detail.officerEdit:Hide()

    panel.activity = ns.MakeFlatBox(panel, 0.070, 0.075, 0.090, 0.98, 0.35, 0.30, 0.22, 1)
    panel.activity:SetPoint("TOPLEFT", panel.detail, "TOPRIGHT", 10, 0)
    panel.activity:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -14, 14)
    panel.activity.title = panel.activity:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.activity.empty = panel.activity:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.activity.empty:SetPoint("TOPLEFT", 12, -12); panel.activity.empty:SetPoint("RIGHT", -12, 0); panel.activity.empty:SetJustifyH("LEFT")
    panel.activity.empty:SetText("|cffaaa38fSelect a member to view recent activity.|r")
    panel.activity.chronicleLines = {}
    panel.activity.scroll = CreateFrame("ScrollFrame", nil, panel.activity)
    panel.activity.scroll:SetPoint("TOPLEFT", 10, -34)
    panel.activity.scroll:SetPoint("BOTTOMRIGHT", panel.activity, "BOTTOMRIGHT", -22, 126)
    panel.activity.scroll:EnableMouseWheel(true)
    panel.activity.child = CreateFrame("Frame", nil, panel.activity.scroll)
    panel.activity.child:SetSize(1, 1)
    panel.activity.scroll:SetScrollChild(panel.activity.child)
    ns.StyleScrollFrame(panel.activity.scroll)
    panel.activity.empty:SetParent(panel.activity.child)

    panel.activity.copy = ns.MakeFlatBtn(panel.activity, 82, 22, "Copy for AI", "|cffb9c4cf")
    panel.activity.copy:SetPoint("TOPRIGHT", -10, -8)
    panel.activity.copy:SetBackdropColor(0.16, 0.20, 0.24, 1)
    panel.activity.copy:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    panel.activity.title:ClearAllPoints()
    panel.activity.title:SetPoint("TOPLEFT", 10, -10)
    panel.activity.title:SetPoint("RIGHT", panel.activity.copy, "LEFT", -6, 0)
    panel.activity.copy:SetScript("OnClick", function()
        local member = ns.selectedGuildMember
        if not member then return end
        if not ns.guildCopyDialog then
            local dialog = ns.MakeFlatBox(UIParent, 0.06, 0.06, 0.08, 0.99, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            dialog:SetSize(480, 220); dialog:SetPoint("CENTER"); dialog:SetFrameStrata("DIALOG")
            dialog.label = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            dialog.label:SetPoint("TOPLEFT", 14, -12)
            dialog.input = CreateFrame("EditBox", nil, dialog, "BackdropTemplate")
            dialog.input:SetPoint("TOPLEFT", 14, -42)
            dialog.input:SetPoint("BOTTOMRIGHT", -14, 42)
            dialog.input:SetFontObject(GameFontHighlight)
            dialog.input:SetMultiLine(true)
            dialog.input:SetAutoFocus(false)
            dialog.input:SetTextInsets(8, 8, 8, 8)
            dialog.input:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            dialog.input:SetBackdropColor(0.08, 0.085, 0.10, 1)
            dialog.input:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            dialog.input:SetScript("OnEscapePressed", function(self) self:ClearFocus(); dialog:Hide() end)
            dialog.close = ns.MakeFlatBtn(dialog, 82, 24, "Close", "|cffb9c4cf")
            dialog.close:SetPoint("BOTTOMRIGHT", -14, 10)
            dialog.close:SetBackdropColor(0.16, 0.20, 0.24, 1)
            dialog.close:SetScript("OnClick", function() dialog:Hide() end)
            ns.guildCopyDialog = dialog
        end
        local dialog = ns.guildCopyDialog
        dialog.label:SetText("|cffe5b84bCopy member summary|r")
        dialog.input:SetText(MemberLedgerText(member))
        dialog.input:HighlightText()
        dialog:Show()
        dialog.input:SetFocus()
    end)
    panel.activity.whisper = ns.MakeFlatBtn(panel.activity, 72, 22, "Whisper", "|cffb9c4cf")
    panel.activity.whisper:SetBackdropColor(0.16, 0.20, 0.24, 1)
    panel.activity.whisper:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    panel.activity.whisper:SetScript("OnClick", function()
        if ns.selectedGuildMember and ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. ns.selectedGuildMember.name .. " ") end
    end)
    panel.activity.invite = ns.MakeFlatBtn(panel.activity, 72, 22, "Invite", "|cffb9c4cf")
    panel.activity.invite:SetBackdropColor(0.16, 0.20, 0.24, 1)
    panel.activity.invite:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    -- Party invite through a secure macro (the old guild-invite call was blocked as taint).
    ns.AttachSecureMacro(panel.activity.invite, function()
        local member = ns.selectedGuildMember
        return member and ("/invite " .. member.name) or ""
    end)
    panel.activity.inspect = ns.MakeFlatBtn(panel.activity, 88, 22, "Inspect", "|cffaaa38f")
    panel.activity.inspect:SetScript("OnClick", function()
        local member = ns.selectedGuildMember
        if not member or not member.online then return end
        if InspectUnit then InspectUnit(member.name)
        elseif NotifyInspect then
            if InspectFrame_LoadUI then InspectFrame_LoadUI() end
            NotifyInspect(member.name)
            if InspectFrame_Show then InspectFrame_Show(member.name) end
        end
    end)
    panel.activity.kudos = ns.MakeFlatBtn(panel.activity, 88, 22, "+1 Kudos", "|cff44ff88")
    panel.activity.kudos:SetScript("OnClick", function()
        if ns.selectedGuildMember then ns.ShowForm("GIVE_KUDOS", ns.selectedGuildMember.name) end
    end)
    panel.activity.adjust = ns.MakeFlatBtn(panel.activity, 182, 24, "Adjust DKP", "|cffe5b84b")
    panel.activity.adjust:SetPoint("BOTTOMLEFT", 10, 64)
    panel.activity.adjust:SetPoint("BOTTOMRIGHT", -10, 64)
    panel.activity.adjust:SetScript("OnClick", function()
        if ns.selectedGuildMember then
            ns.ShowForm("DKP_CHANGE", ns.selectedGuildMember.name, {})
        end
    end)
    panel.activity.rank = ns.MakeFlatBtn(panel.activity, 182, 24, "Rank, Promote and Remove", "|cff44ff88")
    panel.activity.rank:SetPoint("BOTTOMLEFT", 10, 92)
    panel.activity.rank:SetPoint("BOTTOMRIGHT", -10, 92)
    panel.activity.rank:SetScript("OnClick", function()
        if ns.selectedGuildMember then ns.ShowRankDialog(ns.selectedGuildMember) end
    end)

    local function LayoutActivityActions()
        local width = panel.activity:GetWidth()
        local buttonWidth = math.max(40, math.floor((width - 20 - 4) / 2))
        panel.activity.inspect:SetSize(buttonWidth, 22)
        panel.activity.kudos:SetSize(buttonWidth, 22)
        panel.activity.whisper:SetSize(buttonWidth, 22)
        panel.activity.invite:SetSize(buttonWidth, 22)
        panel.activity.inspect:ClearAllPoints()
        panel.activity.inspect:SetPoint("BOTTOMLEFT", 10, 10)
        panel.activity.kudos:ClearAllPoints()
        panel.activity.kudos:SetPoint("LEFT", panel.activity.inspect, "RIGHT", 4, 0)
        panel.activity.whisper:ClearAllPoints()
        panel.activity.whisper:SetPoint("BOTTOMLEFT", 10, 36)
        panel.activity.invite:ClearAllPoints()
        panel.activity.invite:SetPoint("LEFT", panel.activity.whisper, "RIGHT", 4, 0)
    end
    panel.activity:SetScript("OnSizeChanged", LayoutActivityActions)
    LayoutActivityActions()

    f.guildRosterPanel = panel
    return panel
end

function ns.RenderGuildRosterTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffe5b84bGuild Roster|r |cff8e887e(Member directory and public notes)|r")
    local panel = EnsureRosterPanel(f)
    panel:Show()
    RequestRoster(false)

    local rows = BuildRows()
    local query = (ns.guildRosterSearch or ""):lower()
    local visible = {}
    for _, row in ipairs(rows) do
        if query == "" or row.name:lower():find(query, 1, true) or row.rank:lower():find(query, 1, true) or row.zone:lower():find(query, 1, true) then
            visible[#visible + 1] = row
        end
    end

    local onlineCount = 0
    for _, row in ipairs(rows) do if row.online then onlineCount = onlineCount + 1 end end
    panel.heading:SetText(ns.GetGuildLabel())
    panel.status:SetText(string.format("|cffaaa38f%d members  |cff44dd88%d online|r", #rows, onlineCount))
    panel.onlineButton.txt:SetText((ns.guildRosterOnlineOnly and "|cff44dd88Online Only|r" or "|cfff0e2c6All Members|r"))
    panel.child:SetWidth(panel.list:GetWidth())
    panel.child:SetHeight(math.max(panel.list:GetHeight(), #visible * 24))

    for _, rowFrame in ipairs(panel.rows) do rowFrame:Hide() end
    for index, member in ipairs(visible) do
        local selectedMember = member
        local rowFrame = panel.rows[index]
        if not rowFrame then
            rowFrame = ns.MakeFlatBox(panel.child, 0.065, 0.070, 0.082, 0.95, 0.22, 0.20, 0.17, 1)
            rowFrame:SetHeight(24)
            rowFrame.name = rowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rowFrame.rank = rowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rowFrame.name:SetPoint("LEFT", 10, 0); rowFrame.name:SetWidth(112); rowFrame.name:SetJustifyH("LEFT")
            rowFrame.rank:SetPoint("LEFT", 128, 0); rowFrame.rank:SetWidth(90); rowFrame.rank:SetJustifyH("LEFT")
            rowFrame.rank:SetNonSpaceWrap(false)
            rowFrame.level = rowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rowFrame.level:SetPoint("LEFT", 220, 0); rowFrame.level:SetWidth(26); rowFrame.level:SetJustifyH("CENTER")
            rowFrame.click = CreateFrame("Button", nil, rowFrame)
            rowFrame.click:SetAllPoints()
            rowFrame.click:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            panel.rows[index] = rowFrame
        end
        rowFrame:ClearAllPoints()
        rowFrame:SetPoint("TOPLEFT", panel.child, "TOPLEFT", 0, -(index - 1) * 24)
        rowFrame:SetWidth(panel.child:GetWidth())
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[member.class]
        if color then rowFrame.name:SetTextColor(color.r, color.g, color.b) else rowFrame.name:SetTextColor(0.94, 0.88, 0.72) end
        rowFrame.name:SetText((member.online and "|cff44dd88+|r " or "|cff888888-|r ") .. member.name)
        rowFrame.rank:SetText("|cffe5b84b" .. member.rank .. "|r")
        rowFrame.level:SetText(tostring(member.level > 0 and member.level or "-"))
        local currentMember = selectedMember
        rowFrame.click:SetScript("OnClick", function(_, mouseButton)
            if mouseButton == "RightButton" then ShowMemberMenu(f, currentMember, rowFrame)
            else ShowMemberDetails(panel, currentMember) end
        end)
        rowFrame.click:SetScript("OnEnter", function()
            if not (ns.selectedGuildMember and ns.CleanName(ns.selectedGuildMember.name) == ns.CleanName(selectedMember.name)) then
                rowFrame:SetBackdropColor(0.13, 0.135, 0.16, 1)
                rowFrame:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            end
        end)
        rowFrame.click:SetScript("OnLeave", function()
            local isSelected = ns.selectedGuildMember and ns.CleanName(ns.selectedGuildMember.name) == ns.CleanName(selectedMember.name)
            rowFrame:SetBackdropColor(isSelected and 0.15 or 0.065, isSelected and 0.125 or 0.070, isSelected and 0.075 or 0.082, 1)
            rowFrame:SetBackdropBorderColor(isSelected and ns.Palette.gold.r or ns.Palette.border.r,
                isSelected and ns.Palette.gold.g or ns.Palette.border.g,
                isSelected and ns.Palette.gold.b or ns.Palette.border.b, 1)
        end)
        local isSelected = ns.selectedGuildMember and ns.CleanName(ns.selectedGuildMember.name) == ns.CleanName(selectedMember.name)
        rowFrame:SetBackdropColor(isSelected and 0.13 or 0.065, isSelected and 0.105 or 0.070, isSelected and 0.065 or 0.082, 1)
        rowFrame:SetBackdropBorderColor(isSelected and ns.Palette.gold.r or ns.Palette.border.r,
            isSelected and ns.Palette.gold.g or ns.Palette.border.g,
            isSelected and ns.Palette.gold.b or ns.Palette.border.b, 1)
        rowFrame:Show()
    end
    local requestedMember = ns.selectedRosterMember or ns.selectedMember
    if requestedMember then
        local refreshed
        for _, member in ipairs(visible) do
            if ns.CleanName(member.name):lower() == ns.CleanName(requestedMember):lower() then refreshed = member; break end
        end
        if refreshed then
            ns.selectedRosterMember = refreshed.name
            ns.selectedMember = refreshed.name
            ShowMemberDetails(panel, refreshed)
        end
    elseif ns.selectedGuildMember then
        local refreshed
        for _, member in ipairs(visible) do
            if ns.CleanName(member.name) == ns.CleanName(ns.selectedGuildMember.name) then refreshed = member; break end
        end
        if refreshed then ShowMemberDetails(panel, refreshed)
        else ns.selectedGuildMember = nil end
    end
    if not ns.selectedGuildMember and not requestedMember and #visible > 0 then
        local selected = visible[1]
        local playerName = ns.GetPlayerFullName and ns.GetPlayerFullName() or UnitName("player")
        if playerName then
            for _, member in ipairs(visible) do
                if ns.CleanName(member.name) == ns.CleanName(playerName) then selected = member; break end
            end
        end
        ShowMemberDetails(panel, selected)
    end
    if not ns.selectedGuildMember then
        panel.detail.publicEdit:Hide(); panel.detail.officerEdit:Hide()
        panel.detail.title:SetText("|cffe5b84bSelect a member|r")
        panel.detail.rank:SetText("|cffaaa38fClick a roster row to view member details.|r")
        panel.detail.zone:SetText("")
        panel.detail.alts:SetText("")
        panel.detail.publicNoteText:SetText("")
        panel.detail.officerNoteText:SetText("")
        panel.detail.dkp:SetText("")
        panel.detail.kudos:SetText("")
        panel.detail.professions:SetText("")
        for _, row in ipairs(panel.activity.chronicleLines) do
            row:SetText("")
            row:Hide()
        end
        panel.activity.empty:SetText("|cffaaa38fSelect a member to view recent activity.|r")
        panel.activity.empty:Show()
        panel.activity.child:SetHeight(math.max(panel.activity.scroll:GetHeight(), 1))
        panel.activity.scroll:SetVerticalScroll(0)
    end
    local member = ns.selectedGuildMember
    local canInvite = member and member.online and member.name ~= ns.GetPlayerFullName()
    panel.activity.invite:SetShown(canInvite and true or false)
    panel.activity.whisper:SetShown(member and member.name ~= ns.GetPlayerFullName() or false)
    local inRange = SafeMemberInRange(member)
    panel.activity.inspect:SetShown(inRange and (InspectUnit or NotifyInspect) and true or false)
    panel.activity.kudos:SetShown(member and true or false)
    panel.activity.adjust:SetShown(member and ns.IsDKPOfficer() or false)
end

ns.RegisterForm("GUILD_MOTD", {
    icon = "Interface\\Icons\\INV_Misc_Note_01", color = "ffe5b84b",
    title = "Guild message of the day",
    desc = "Shown to every member when they log in and at the top of guild chat. Up to 255 characters.",
    accept = "Save",
    fields = {
        { key = "text", label = "Message", hint = "Welcome to the guild!", max = 255, multiline = true, optional = true,
            default = function() return C_GuildInfo and C_GuildInfo.GetMOTD and C_GuildInfo.GetMOTD() or "" end },
    },
    onAccept = function(v)
        local text = strtrim(tostring(v.text or ""))
        local ok, err, needsWindow = GuildAPI.SetMOTD(text)
        if not ok and needsWindow then
            print("|cffff7766[The Red Book]|r " .. tostring(err))
            ns.ShowGuildCommand("/rbguildwindow " .. text)
            return
        end
        if not ok then return false, err end
        if ns.bookFrame and ns.bookFrame.RefreshPages then C_Timer.After(1, function() ns.bookFrame:RefreshPages() end) end
    end,
})

ns.RegisterForm("GUILD_INFO", {
    icon = "Interface\\Icons\\INV_Misc_Book_09", color = "ffe5b84b",
    title = "Guild information",
    desc = "The long description every member can read in the guild window: who you are, your raid times, your rules. Up to 499 characters.",
    accept = "Save",
    fields = {
        { key = "text", label = "Information", hint = "About the guild", max = 499, multiline = true, optional = true, height = 160,
            default = function() return C_GuildInfo and C_GuildInfo.GetInfoText and C_GuildInfo.GetInfoText() or "" end },
    },
    onAccept = function(v)
        local text = tostring(v.text or "")
        local ok, err, needsWindow = GuildAPI.SetInfo(text)
        if not ok and needsWindow then
            print("|cffff7766[The Red Book]|r " .. tostring(err))
            ns.ShowGuildCommand("/rbguildwindow " .. text)
            return
        end
        if not ok then return false, err end
        if ns.bookFrame and ns.bookFrame.RefreshPages then C_Timer.After(1, function() ns.bookFrame:RefreshPages() end) end
    end,
})

function ns.RenderGuildInfoTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffe5b84bGuild Information|r |cff8e887e(Server-provided guild details)|r")
    if not f.guildInfoPanel then
        local panel = ns.MakeFlatBox(f, ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1,
            ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 0)
        ns.ApplySubpanelGeometry(panel, f)

        panel.left = ns.CreateCard(panel, "Guild Roster", 280, 0)
        panel.left:SetPoint("TOPLEFT", 12, -12)
        panel.left:SetPoint("BOTTOMLEFT", 12, 12)
        panel.center = ns.CreateCard(panel, "Guild Text", 0, 0)
        panel.center:SetPoint("TOPLEFT", panel.left, "TOPRIGHT", 12, 0)
        panel.center:SetPoint("BOTTOMRIGHT", -12, 12)

        panel.rank = panel.left:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        panel.rank:SetPoint("TOPLEFT", 14, -38)
        panel.rank:SetWidth(252)
        panel.rank:SetJustifyH("LEFT")
        panel.rank:SetWordWrap(true)
        panel.rank:SetTextColor(0.66, 0.62, 0.54)

        panel.motd = panel.center:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        panel.motd:SetPoint("TOPLEFT", 14, -38)
        panel.motd:SetPoint("RIGHT", -14, 0)
        panel.motd:SetHeight(78)
        panel.motd:SetJustifyH("LEFT")
        panel.motd:SetJustifyV("TOP")
        panel.motd:SetWordWrap(true)
        panel.about = panel.center:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        panel.about:SetPoint("TOPLEFT", 14, -126)
        panel.about:SetPoint("RIGHT", -14, 0)
        panel.about:SetHeight(120)
        panel.about:SetJustifyH("LEFT")
        panel.about:SetJustifyV("TOP")
        panel.about:SetWordWrap(true)
        panel.editMotd = ns.MakeFlatBtn(panel.center, 110, 24, "Edit MOTD", "|cffe5b84b")
        panel.editMotd:SetPoint("BOTTOMRIGHT", -14, 12)
        panel.editMotd:SetScript("OnClick", function()
            if GuildAPI.CanEditMOTD() then ns.ShowForm("GUILD_MOTD") end
        end)
        panel.editInfo = ns.MakeFlatBtn(panel.center, 140, 24, "Edit Guild Info", "|cffe5b84b")
        panel.editInfo:SetPoint("RIGHT", panel.editMotd, "LEFT", -6, 0)
        panel.editInfo:SetScript("OnClick", function()
            if GuildAPI.CanEditInfo() then ns.ShowForm("GUILD_INFO") end
        end)
        panel.control = ns.MakeFlatBtn(panel.center, 150, 24, "Guild Control: ranks", "|cff44ff88")
        panel.control:SetPoint("BOTTOMLEFT", 14, 12)
        panel.control:SetScript("OnClick", function() ns.ShowGuildCommand("/rbguildcontrol") end)
        f.guildInfoPanel = panel
    end

    local panel = f.guildInfoPanel
    panel:Show()
    if not IsInGuild() then
        panel.motd:SetText("|cffaaa38fYou are not currently in a guild.|r")
        panel.about:SetText("")
        panel.rank:SetText("")
        return
    end
    local motd = C_GuildInfo and C_GuildInfo.GetMOTD and C_GuildInfo.GetMOTD() or ""
    local about = C_GuildInfo and C_GuildInfo.GetInfoText and C_GuildInfo.GetInfoText() or ""
    panel.motd:SetText(motd ~= "" and motd or "|cffaaa38fNo message of the day has been set.|r")
    panel.about:SetText(about ~= "" and about or "|cffaaa38fNo guild information has been set.|r")
    panel.editMotd:SetShown(GuildAPI.CanEditMOTD())
    panel.editInfo:SetShown(GuildAPI.CanEditInfo())
    panel.control:SetShown(Yes(IsGuildLeader) or Yes(C_GuildInfo and C_GuildInfo.IsGuildOfficer))

    local rankCounts = { ["Big Cahouna"] = 0, ["Little Cahouna"] = 0, ["Cahouna"] = 0, ["Baby Cahouna"] = 0 }
    local total, online = GetNumGuildMembers()
    for i = 1, (total or 0) do
        local _, rankName, rankIndex = GetGuildRosterInfo(i)
        local normalized = tostring(rankName or "")
        for label in pairs(rankCounts) do
            if normalized:lower():find(label:lower(), 1, true) then rankCounts[label] = rankCounts[label] + 1 end
        end
    end
    if rankCounts["Big Cahouna"] == 0 and rankCounts["Little Cahouna"] == 0 then
        rankCounts["Cahouna"] = rankCounts["Cahouna"] + 1
    end
    panel.rank:SetText(string.format("|cffe5b84bRank Breakdown|r\n|cffaaa38fBig Cahouna:|r %d\n|cffaaa38fLittle Cahouna:|r %d\n|cffaaa38fCahouna:|r %d\n|cffaaa38fBaby Cahouna:|r %d\n\n|cffe5b84bGuild Stats|r\n|cffaaa38fMembers:|r %d  |cffaaa38fOnline:|r %d",
        rankCounts["Big Cahouna"], rankCounts["Little Cahouna"], rankCounts["Cahouna"], rankCounts["Baby Cahouna"], total or 0, online or 0))
    local _, rankName = GetGuildInfo("player")
    local total, online = GetNumGuildMembers()
    panel.rank:SetText(string.format("|cffe5b84b%s|r  |cffaaa38f%d members, %d online|r", rankName or "Member", total or 0, online or 0))
end

function ns.RefreshHallIntro(panel)
    if not panel or not panel.intro then return end
    local intro = panel.intro
    RedBookCharDB = RedBookCharDB or {}
    local lastSeen = tonumber(RedBookCharDB.lastSeenChronicle) or 0
    local counts, order, latest, total = {}, {}, {}, 0
    for i = #(RedBookDB.entries or {}), 1, -1 do
        local entry = RedBookDB.entries[i]
        if entry and tonumber(entry.stamp or 0) > lastSeen then
            total = total + 1
            local cat = tostring(entry.cat or "Chronicle")
            if not counts[cat] then counts[cat] = 0; order[#order + 1] = cat end
            counts[cat] = counts[cat] + 1
            if #latest < 3 then latest[#latest + 1] = entry end
        end
    end
    if total == 0 then
        intro.summary:SetText("|cff44dd88All caught up|r  |cffaaa38fNothing new in the guild chronicle since your last visit.|r")
        for _, line in ipairs(intro.lines) do line:SetText("") end
        intro.markRead:Hide()
        panel.introH = 52
    else
        local parts = {}
        for _, cat in ipairs(order) do parts[#parts + 1] = counts[cat] .. " " .. cat end
        intro.summary:SetText(string.format("|cfff0e2c6%d new|r  |cffaaa38f%s|r", total, table.concat(parts, "  -  ")))
        for i, line in ipairs(intro.lines) do
            local entry = latest[i]
            line:SetText(entry and string.format("|cffd4af37[%s]|r %s", tostring(entry.cat or "Chronicle"), tostring(entry.text or "")) or "")
        end
        intro.markRead:Show()
        panel.introH = 100
    end
    if panel.LayoutHall then panel.LayoutHall(panel) end
end

function ns.BuildHallView(f)
    ns.InitDB()
    if f.guildHallPanel then return f.guildHallPanel end

    local panel = ns.MakeFlatBox(f, 0.055, 0.060, 0.070, 0.98, 0.42, 0.36, 0.24, 1)
    ns.ApplySubpanelGeometry(panel, f)
    panel.cards = {}

    local titleNames = { "Guild Setup Checklist", "Action Required", "Hearth Chat", "By The Hearth", "Upcoming Raids", "Pinned Notices & Guild Wall" }
    for i = 1, 6 do
        local card = ns.MakeFlatBox(panel, 0.070, 0.075, 0.090, 0.98, 0.35, 0.30, 0.22, 1)
        card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        card.title:SetPoint("TOPLEFT", 12, -10)
        card.title:SetText("|cffe5b84b" .. titleNames[i] .. "|r")
        card.rows = {}
        panel.cards[i] = card
    end

    local intro = ns.MakeFlatBox(panel, 0.085, 0.075, 0.055, 0.98, 0.50, 0.42, 0.22, 1)
    intro.title = intro:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    intro.title:SetPoint("TOPLEFT", 12, -10)
    intro.title:SetText("|cffd4af37Since Your Last Login|r")
    intro.summary = intro:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro.summary:SetPoint("TOPLEFT", 12, -30)
    intro.summary:SetPoint("TOPRIGHT", -12, -30)
    intro.summary:SetJustifyH("LEFT")
    intro.summary:SetWordWrap(false)
    intro.lines = {}
    for i = 1, 3 do
        local line = intro:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        line:SetPoint("TOPLEFT", 12, -34 - i * 16)
        line:SetPoint("TOPRIGHT", -12, -34 - i * 16)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
        line:SetMaxLines(1)
        intro.lines[i] = line
    end
    intro.markRead = ns.MakeFlatBtn(intro, 104, 22, "Mark as Read", "|cffd4af37")
    intro.markRead:SetPoint("TOPRIGHT", -10, -8)
    intro.markRead:SetScript("OnClick", function()
        RedBookCharDB = RedBookCharDB or {}
        RedBookCharDB.lastSeenChronicle = time()
        if ns.RefreshHallIntro then ns.RefreshHallIntro(panel) end
    end)
    panel.intro = intro
    panel.introH = 52

    local function LayoutHall(self)
        local w, h = self:GetWidth(), self:GetHeight()
        local gap, margin = 10, 10
        local leftW = math.floor((w - margin * 2 - gap) * 0.58)
        local rightW = w - margin * 2 - gap - leftW
        local setupH = 148
        local actionH = 64
        local hidden = RedBookDB.hideSetupChecklist == true
        local introH = panel.introH or 52
        local top = margin + introH + gap

        intro:ClearAllPoints()
        intro:SetPoint("TOPLEFT", margin, -margin)
        intro:SetPoint("TOPRIGHT", -margin, -margin)
        intro:SetHeight(introH)

        if hidden then
            panel.cards[1]:Hide()
            panel.cards[2]:ClearAllPoints(); panel.cards[2]:SetPoint("TOPLEFT", margin, -top); panel.cards[2]:SetSize(leftW, actionH)
            panel.cards[3]:ClearAllPoints(); panel.cards[3]:SetPoint("TOPLEFT", margin, -(top + actionH + gap)); panel.cards[3]:SetPoint("BOTTOMLEFT", margin, margin)
            panel.cards[3]:SetWidth(leftW)
        else
            panel.cards[1]:ClearAllPoints(); panel.cards[1]:SetPoint("TOPLEFT", margin, -top); panel.cards[1]:SetSize(leftW, setupH)
            panel.cards[2]:ClearAllPoints(); panel.cards[2]:SetPoint("TOPLEFT", panel.cards[1], "BOTTOMLEFT", 0, -gap); panel.cards[2]:SetSize(leftW, actionH)
            panel.cards[3]:ClearAllPoints(); panel.cards[3]:SetPoint("TOPLEFT", panel.cards[2], "BOTTOMLEFT", 0, -gap); panel.cards[3]:SetPoint("BOTTOMLEFT", margin, margin)
            panel.cards[3]:SetWidth(leftW)
            panel.cards[1]:Show()
        end

        -- Right column: the notice and wall card needs the most room (notice box plus a scrolling wall), so the
        -- online list shares what is left and shows only as many rows as fit. The Top 10 applet sits under the online list when
        -- there is room for it (it hides itself on a short window, or when switched off in Settings).
        local rightMidH = 80
        local lb = ns.BuildHallLeaderboard and ns.BuildHallLeaderboard(panel)
        local lbH = (lb and ns.Lead and ns.Lead.HearthOn()) and ns.HEARTH_LEADERBOARD_H or 0
        if lbH > 0 and (h - top - margin - gap * 3 - rightMidH - lbH) < 226 then lbH = 0 end
        local avail = h - top - margin - gap * 2 - rightMidH - (lbH > 0 and (lbH + gap) or 0)
        local rightTopH = math.max(96, math.floor(avail * (lbH > 0 and 0.34 or 0.40)))
        panel.onlineMax = math.max(1, math.min(8, math.floor((rightTopH - 38) / 20)))
        panel.cards[4]:ClearAllPoints(); panel.cards[4]:SetPoint("TOPRIGHT", -margin, -top); panel.cards[4]:SetSize(rightW, rightTopH)
        local above = panel.cards[4]
        if lb then
            lb:SetShown(lbH > 0)
            if lbH > 0 then
                lb:ClearAllPoints(); lb:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -gap); lb:SetSize(rightW, lbH)
                above = lb
            end
        end
        panel.cards[5]:ClearAllPoints(); panel.cards[5]:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -gap); panel.cards[5]:SetSize(rightW, rightMidH)
        panel.cards[6]:ClearAllPoints(); panel.cards[6]:SetPoint("TOPLEFT", panel.cards[5], "BOTTOMLEFT", 0, -gap); panel.cards[6]:SetPoint("BOTTOMRIGHT", -margin, margin)
        panel.cards[6]:SetWidth(rightW)
    end
    panel.LayoutHall = LayoutHall
    panel:HookScript("OnSizeChanged", LayoutHall)
    LayoutHall(panel)

    f.guildHallPanel = panel
    return panel
end

function ns.RefreshHallView(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffd4af37Hearth|r |cffaaa38fGuild overview|r")
    local panel = ns.BuildHallView(f)
    panel:Show()
    ns.RefreshHallIntro(panel)
    if panel.LayoutHall then panel.LayoutHall(panel) end
    if ns.RefreshHallLeaderboard then ns.RefreshHallLeaderboard(panel) end

    local setupCard = panel.cards[1]
    local actionCard = panel.cards[2]
    local chatCard = panel.cards[3]
    local onlineCard = panel.cards[4]
    local squadsCard = panel.cards[5]
    local bulletinCard = panel.cards[6]

    for _, card in ipairs(panel.cards) do
        for _, row in ipairs(card.rows or {}) do row:Hide() end
        card:Show()
    end

    local setupHidden = RedBookDB.hideSetupChecklist == true
    local setupHide = setupCard.hideToggle
    if not setupHide then
        setupHide = ns.MakeFlatBtn(setupCard, 92, 22, "Hide Checklist", "|cffd4af37")
        setupHide:SetPoint("TOPRIGHT", -10, -8)
        setupHide:SetScript("OnClick", function()
            RedBookDB.hideSetupChecklist = true
            if panel.LayoutHall then panel.LayoutHall(panel) end
            ns.RefreshHallView(f)
        end)
        setupCard.hideToggle = setupHide
    end
    setupHide:SetShown(not setupHidden)

    local showSetup = actionCard.showSetup
    if not showSetup then
        showSetup = ns.CreatePillButton(actionCard, 82, 20, "Show Setup")
        showSetup:SetPoint("TOPRIGHT", -10, -8)
        showSetup:SetScript("OnClick", function()
            RedBookDB.hideSetupChecklist = false
            if panel.LayoutHall then panel.LayoutHall(panel) end
            ns.RefreshHallView(f)
        end)
        actionCard.showSetup = showSetup
    end
    showSetup:SetShown(setupHidden)

    local checklist = RedBookDB.setupChecklist
    local doneCount = 0
    local function ChecklistDone(key)
        if key == "ranks" then return checklist.ranks == true or ns.IsOfficer() end
        if key == "rules" then return checklist.rules == true or RedBookDB.rulesCustomized == true or #(RedBookDB.rules or {}) > 0 end
        if key == "troop" then return checklist.troop == true or #(RedBookDB.calls or {}) > 0 or next(RedBookDB.troopSquad or {}) ~= nil end
        if key == "welcome" then
            if checklist.welcome == true then return true end
            for _, notice in ipairs(RedBookDB.notices or {}) do
                if notice.by == ns.GetPlayerFullName() then return true end
            end
            return false
        end
        if key == "bank" then return checklist.bank == true or next(RedBookDB.dkp or {}) ~= nil or #(RedBookDB.dkpAuditLog or {}) > 0 end
        return false
    end

    local actions = {
        { key = "ranks", label = "Verify Officer Ranks", main = "ROSTER", filter = "GUILD_INFO" },
        { key = "rules", label = "Publish Guild Charter & Rules", main = "CAMP_FIRE", filter = "RULES" },
        { key = "troop", label = "Configure Troop Deployment Alerts", main = "CAMP_FIRE", filter = "CALLS" },
        { key = "welcome", label = "Post a Welcome Notice", main = "CAMP_FIRE", filter = "NOTICES" },
        { key = "bank", label = "Review Guild Bank & DKP", main = "TREASURE", filter = "DKP" }
    }

    if not setupHidden then
        for i = 1, 5 do
            if ChecklistDone(actions[i].key) then doneCount = doneCount + 1 end
        end
        if not setupCard.progress then
            setupCard.progress = ns.MakeFlatBox(setupCard, 0.12, 0.12, 0.13, 1, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            setupCard.progress:SetPoint("TOPLEFT", 12, -34)
            setupCard.progress:SetPoint("TOPRIGHT", -12, -34)
            setupCard.progress:SetHeight(7)
            setupCard.progress.fill = setupCard.progress:CreateTexture(nil, "ARTWORK")
            setupCard.progress.fill:SetPoint("TOPLEFT", 1, -1)
            setupCard.progress.fill:SetPoint("BOTTOMLEFT", 1, 1)
            setupCard.progress.fill:SetColorTexture(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
            setupCard.progressText = setupCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            setupCard.progressText:SetPoint("LEFT", setupCard.progress, "RIGHT", 8, 0)
        end
        setupCard.progress:SetShown(true)
        setupCard.progressText:SetShown(true)
        setupCard.progressText:SetText("|cffd4af37" .. doneCount .. " / 5 Ready|r")
        setupCard.progressText:ClearAllPoints()
        setupCard.progressText:SetPoint("RIGHT", setupHide, "LEFT", -8, 0)
        local fillW = math.max(1, setupCard.progress:GetWidth() * (doneCount / 5) - 2)
        setupCard.progress.fill:SetWidth(fillW)

        for i, item in ipairs(actions) do
            local row = setupCard.rows[i]
            if not row then
                row = CreateFrame("Frame", nil, setupCard)
                row:SetHeight(18)
                row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.label:SetPoint("LEFT", 12, 0)
                row.badge = ns.MakeFlatBtn(row, 48, 18, "", "|cff44ff88")
                row.badge:SetPoint("RIGHT", -12, 0)
                setupCard.rows[i] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -48 - (i - 1) * 18)
            row:SetWidth(setupCard:GetWidth())
            row.label:SetText("|cfff0e2c6" .. item.label .. "|r")
            local done = ChecklistDone(item.key)
            if done then
                row.badge.txt:SetText("|cff44ff88Done|r")
                row.badge:SetBackdropBorderColor(0.18, 0.58, 0.32, 1)
                row.badge:SetScript("OnClick", nil)
            else
                row.badge.txt:SetText("|cffd4af37Open|r")
                row.badge:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
                row.badge:SetScript("OnClick", function()
                    checklist[item.key] = false
                    ns.mainPage = item.main
                    ns.currentFilter = item.filter
                    if ns.bookFrame then ns.bookFrame:RefreshPages() end
                end)
            end
            row:Show()
        end
    else
        setupCard:Hide()
    end

    local actionText = actionCard.actionText
    if not actionText then
        actionText = actionCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        actionText:SetPoint("TOPLEFT", 12, -38)
        actionText:SetPoint("RIGHT", -12, 0)
        actionText:SetJustifyH("LEFT")
        actionText:SetWordWrap(false)
        actionCard.actionText = actionText
    end
    local actionParts = {}
    if ns.IsOfficer() then
        local bankCount = 0
        for _, request in ipairs(RedBookDB.bankRequests or {}) do
            if request and not request.fulfilled then bankCount = bankCount + 1 end
        end
        if bankCount > 0 then table.insert(actionParts, "|cff88ccff" .. bankCount .. " bank request" .. (bankCount == 1 and "" or "s") .. "|r") end
    end
    if ns.GetNextRaidSummary then
        local title, _, signups, event = ns.GetNextRaidSummary()
        if title then
            local me = ns.GetPlayerFullName()
            if event and event.signups and not event.signups[me] then
                table.insert(actionParts, "|cffe5b84bUn-RSVP'd: " .. tostring(title) .. "|r")
            end
        end
    end
    actionText:SetText(#actionParts > 0 and table.concat(actionParts, "  |cffaaa38f|  |r") or "|cff44ff88All caught up - no pending actions|r")

    if not chatCard.fullChat then
        chatCard.fullChat = ns.MakeFlatBtn(chatCard, 72, 20, "Full Chat", "|cffd4af37")
        chatCard.fullChat:SetPoint("TOPRIGHT", -10, -8)
        chatCard.fullChat:SetScript("OnClick", function()
            ns.mainPage = "CAMP_FIRE"
            ns.currentFilter = "CHAT"
            ns.chatFilter = "ALL"
            if ns.bookFrame then ns.bookFrame:RefreshPages() end
        end)
    end
    chatCard.fullChat:Show()

    if not chatCard.scroll then
        chatCard.scroll = CreateFrame("ScrollFrame", nil, chatCard)
        chatCard.scroll:SetPoint("TOPLEFT", 10, -34)
        chatCard.scroll:SetPoint("BOTTOMRIGHT", -10, 38)
        chatCard.scroll:EnableMouseWheel(true)
        chatCard.child = CreateFrame("Frame", nil, chatCard.scroll)
        chatCard.child:SetSize(1, 1)
        chatCard.scroll:SetScrollChild(chatCard.child)
        ns.StyleScrollFrame(chatCard.scroll)
        chatCard.rows = {}

        chatCard.input = CreateFrame("EditBox", nil, chatCard, "BackdropTemplate")
        chatCard.input:SetPoint("BOTTOMLEFT", 10, 8)
        chatCard.input:SetPoint("BOTTOMRIGHT", -10, 8)
        chatCard.input:SetHeight(24)
        chatCard.input:SetAutoFocus(false)
        chatCard.input:SetMaxLetters(255)
        chatCard.input:SetFontObject(GameFontHighlightSmall)
        chatCard.input:SetTextInsets(8, 8, 0, 0)
        chatCard.input:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        chatCard.input:SetBackdropColor(0.10, 0.10, 0.13, 1)
        chatCard.input:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        chatCard.input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    end
    if chatCard.input:GetText() == "" then chatCard.input:SetText("Say to Social Justice...") end
    chatCard.input:SetScript("OnEditFocusGained", function(self)
        if self:GetText() == "Say to Social Justice..." then self:SetText("") end
    end)
    chatCard.input:SetScript("OnEditFocusLost", function(self)
        if strtrim(self:GetText()) == "" then self:SetText("Say to Social Justice...") end
    end)
    chatCard.input:SetScript("OnEnterPressed", function(self)
        local text = strtrim(self:GetText() or "")
        if text ~= "" and text ~= "Say to Social Justice..." then
            ns.activeChatChannel = "general"
            ns.RecordChatMessage("general", ns.GetPlayerFullName(), text, date("%H:%M"), false)
        end
        self:SetText("")
        self:ClearFocus()
        if panel.LayoutHall then panel.LayoutHall(panel) end
    end)

    local feed = {}
    for _, msg in ipairs(RedBookDB.chatHistory.general or {}) do
        table.insert(feed, { stamp = msg.ts or "", sender = msg.sender or "", text = msg.msg or "", order = tonumber(msg.order) or 0 })
    end
    for _, entry in ipairs(RedBookDB.entries or {}) do
        local cat = tostring(entry.cat or "")
        local text = tostring(entry.text or "")
        if cat:lower():find("boss") or cat:lower():find("kudos") or cat:lower():find("guild") then
            table.insert(feed, { stamp = entry.ts or "", sender = "Red Book", text = text, order = tonumber(entry.stamp) or 0, event = true })
        end
    end
    table.sort(feed, function(a, b) return (a.order or 0) < (b.order or 0) end)
    local feedWidth = chatCard.scroll:GetWidth()
    chatCard.child:SetWidth(math.max(1, feedWidth - 12))
    chatCard.child:SetHeight(math.max(chatCard.scroll:GetHeight(), #feed * 18))
    for _, row in ipairs(chatCard.rows) do row:Hide() end
    local rowY = 0
    for i, item in ipairs(feed) do
        if i > 100 then break end
        local row = chatCard.rows[i]
        if not row then
            row = chatCard.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row:SetJustifyH("LEFT")
            row:SetWordWrap(true)
            chatCard.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -rowY)
        row:SetWidth(chatCard.child:GetWidth())
        local senderText = tostring(item.sender or "")
        local senderColor = item.event and "|cffe5b84bRed Book|r" or senderText
        if not item.event then
            for member = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
                local full, _, _, _, _, _, _, _, _, _, className = GetGuildRosterInfo(member)
                if full and ns.CleanName(full):lower() == ns.CleanName(senderText):lower() then
                    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[className]
                    if color then senderColor = string.format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, ns.CleanName(senderText)) end
                    break
                end
            end
        end
        row:SetText("|cff888888[" .. tostring(item.stamp or "") .. "]|r " .. senderColor .. ": " .. tostring(item.text or ""))
        row:Show()
        rowY = rowY + math.max(14, row:GetStringHeight() or 14) + 4
    end
    chatCard.child:SetHeight(math.max(chatCard.scroll:GetHeight(), rowY))
    chatCard.scroll:SetVerticalScroll(math.max(0, chatCard.child:GetHeight() - chatCard.scroll:GetHeight()))
    if chatCard.scroll.redBookRefreshScrollbar then chatCard.scroll:redBookRefreshScrollbar() end

    local onlineCount = 0
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local name, rank, _, _, _, zone, _, _, online, _, className = GetGuildRosterInfo(i)
        if online and name then
            onlineCount = onlineCount + 1
            local row = onlineCard.rows[onlineCount]
            if not row then
                row = CreateFrame("Frame", nil, onlineCard)
                row:SetHeight(20)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(16, 16)
                row.icon:SetPoint("LEFT", 12, 0)
                row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
                row.text:SetPoint("RIGHT", -12, 0)
                row.text:SetJustifyH("LEFT")
                row.text:SetWordWrap(false)
                onlineCard.rows[onlineCount] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -32 - (onlineCount - 1) * 20)
            row:SetWidth(onlineCard:GetWidth())
            local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[className]
            if coords then
                row.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                row.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
                row.icon:Show()
            else
                row.icon:Hide()
            end
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[className]
            local nameText = ns.CleanName(name)
            if color then nameText = string.format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, nameText) end
            row.text:SetText(nameText .. "  |cffaaa38f" .. tostring(rank or "") .. " - " .. tostring(zone or "") .. "|r")
            row:Show()
            if onlineCount >= (panel.onlineMax or 8) then break end
        end
    end
    if onlineCount == 0 then
        local row = onlineCard.rows[1]
        if not row then
            row = onlineCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            onlineCard.rows[1] = row
        end
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 12, -38); row:SetText("|cffaaa38fNo guildies online|r"); row:Show()
    end
    if not onlineCard.roster then
        onlineCard.roster = ns.MakeFlatBtn(onlineCard, 58, 20, "Roster", "|cffd4af37")
        onlineCard.roster:SetPoint("TOPRIGHT", -10, -8)
        onlineCard.roster:SetScript("OnClick", function()
            ns.mainPage = "ROSTER"; ns.currentFilter = "GUILD_ROSTER"
            if ns.bookFrame then ns.bookFrame:RefreshPages() end
        end)
    end
    onlineCard.roster:Show()

    if not onlineCard.founded then
        onlineCard.founded = onlineCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        onlineCard.founded:SetPoint("LEFT", onlineCard.title, "RIGHT", 10, 0)
        onlineCard.founded:SetJustifyH("LEFT")
        onlineCard.founded:SetWordWrap(false)
        onlineCard.foundedEdit = ns.MakeFlatBtn(onlineCard, 30, 20, "Edit", "|cffd4af37")
        onlineCard.foundedEdit:SetPoint("RIGHT", onlineCard.roster, "LEFT", -4, 0)
        onlineCard.foundedEdit:SetScript("OnClick", function()
            if ns.IsOfficer() and ns.ShowFoundingPopup then ns.ShowFoundingPopup() end
        end)
    end
    local founding = RedBookDB.guildFounding
    local canEdit = founding and founding.date and IsInGuild() and ns.IsOfficer()
    onlineCard.foundedEdit:SetShown(canEdit and true or false)
    onlineCard.founded:ClearAllPoints()
    onlineCard.founded:SetPoint("LEFT", onlineCard.title, "RIGHT", 10, 0)
    onlineCard.founded:SetPoint("RIGHT", canEdit and onlineCard.foundedEdit or onlineCard.roster, "LEFT", -6, 0)
    if founding and founding.date then
        onlineCard.founded:SetText("|cffaaa38fEst. " .. date("%b %d '%y", founding.date) .. "|r")
        onlineCard.founded:Show()
    else
        onlineCard.founded:Hide()
    end
    if not squadsCard.deploy then
        squadsCard.deploy = ns.MakeFlatBtn(squadsCard, 92, 20, "Deploy Squad", "|cffd4af37")
        squadsCard.deploy:SetPoint("TOPRIGHT", -82, -8)
        squadsCard.deploy:SetScript("OnClick", function()
            ns.mainPage = "CAMP_FIRE"; ns.currentFilter = "CALLS"
            if ns.bookFrame then ns.bookFrame:RefreshPages() end
        end)
        squadsCard.calendar = ns.MakeFlatBtn(squadsCard, 68, 20, "Calendar", "|cffd4af37")
        squadsCard.calendar:SetPoint("TOPRIGHT", -10, -8)
        squadsCard.calendar:SetScript("OnClick", function()
            ns.mainPage = "RAIDS"; ns.currentFilter = "CALENDAR"
            if ns.bookFrame then ns.bookFrame:RefreshPages() end
        end)
    end
    squadsCard.deploy:Show(); squadsCard.calendar:Show()
    if not squadsCard.summary then
        squadsCard.summary = squadsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        squadsCard.summary:SetPoint("TOPLEFT", 12, -34)
        squadsCard.summary:SetPoint("RIGHT", -12, 0)
        squadsCard.summary:SetJustifyH("LEFT")
        squadsCard.summary:SetWordWrap(true)
    end
    local squadCount = 0
    for _, slot in pairs(RedBookDB.troopSquad or {}) do
        if slot and slot.name then squadCount = squadCount + 1 end
    end
    local raidTitle, raidDate, raidSignups
    if ns.GetNextRaidSummary then raidTitle, raidDate, raidSignups = ns.GetNextRaidSummary() end
    local parts = {}
    if raidTitle then table.insert(parts, "|cffe5b84bNext:|r " .. tostring(raidTitle) .. "  |cffaaa38f" .. tostring(raidDate or "") .. " - " .. tostring(raidSignups or 0) .. " signed|r")
    else table.insert(parts, "|cffaaa38fNo upcoming raid or event|r") end
    if squadCount > 0 then table.insert(parts, "|cff88ccffActive squad:|r " .. squadCount .. " deployed")
    else table.insert(parts, "|cffaaa38fNo active squad|r") end
    squadsCard.summary:SetText(table.concat(parts, "\n"))

    if not bulletinCard.noticeFrame then
        bulletinCard.noticeFrame = ns.MakeFlatBox(bulletinCard, 0.075, 0.078, 0.090, 0.98, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        bulletinCard.noticeFrame:SetPoint("TOPLEFT", 8, -32)
        bulletinCard.noticeFrame:SetPoint("TOPRIGHT", -8, -32)
        bulletinCard.noticeFrame:SetHeight(52)
        bulletinCard.noticeText = bulletinCard.noticeFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bulletinCard.noticeText:SetPoint("TOPLEFT", 8, -8)
        bulletinCard.noticeText:SetPoint("RIGHT", -8, 0)
        bulletinCard.noticeText:SetJustifyH("LEFT")
        bulletinCard.noticeText:SetWordWrap(true)
        bulletinCard.noticeButton = ns.MakeFlatBtn(bulletinCard, 70, 20, "+ Notice", "|cffd4af37")
        bulletinCard.noticeButton:SetPoint("TOPRIGHT", -10, -8)
        bulletinCard.noticeButton:SetScript("OnClick", function()
            ns.mainPage = "CAMP_FIRE"; ns.currentFilter = "NOTICES"
            if ns.bookFrame then ns.bookFrame:RefreshPages() end
        end)

        bulletinCard.wallScroll = CreateFrame("ScrollFrame", nil, bulletinCard)
        bulletinCard.wallScroll:SetPoint("TOPLEFT", 8, -90)
        bulletinCard.wallScroll:SetPoint("BOTTOMRIGHT", -8, 8)
        bulletinCard.wallScroll:EnableMouseWheel(true)
        bulletinCard.wallChild = CreateFrame("Frame", nil, bulletinCard.wallScroll)
        bulletinCard.wallScroll:SetScrollChild(bulletinCard.wallChild)
        ns.StyleScrollFrame(bulletinCard.wallScroll)
        bulletinCard.wallRows = {}
    end
    bulletinCard.noticeButton:SetShown(ns.IsOfficer())
    local pinned = nil
    for _, notice in ipairs(RedBookDB.notices or {}) do
        if notice and (notice.expires == 0 or notice.expires > time()) then pinned = notice; break end
    end
    for _, notice in ipairs(RedBookDB.notices or {}) do
        if notice and notice.pinned and (notice.expires == 0 or notice.expires > time()) then
            pinned = notice
            break
        end
    end
    bulletinCard.noticeText:SetText(pinned and "|cffe5b84bPinned:|r " .. tostring(pinned.text or "") or "|cffaaa38fNo pinned notices|r")

    if bulletinCard.wallChild then
        bulletinCard.wallScroll:SetPoint("TOPLEFT", 8, -90)
        bulletinCard.wallScroll:SetPoint("BOTTOMRIGHT", -8, 8)
        bulletinCard.wallChild:SetWidth(math.max(1, bulletinCard.wallScroll:GetWidth() - 18))
        for _, row in ipairs(bulletinCard.wallRows) do row:Hide() end
        local count, wallY = 0, 0
        for i = #RedBookDB.entries, 1, -1 do
            local entry = RedBookDB.entries[i]
            local cat = tostring(entry.cat or "")
            local text = tostring(entry.text or "")
            local lower = cat:lower()
            if entry and not text:match("^Discovered ") and (lower:find("boss") or lower:find("kudos") or lower:find("guild") or lower:find("loot")) then
                count = count + 1
                local row = bulletinCard.wallRows[count]
                if not row then
                    row = CreateFrame("Frame", nil, bulletinCard.wallChild)
                    row:SetHeight(18)
                    row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.left:SetPoint("TOPLEFT", 0, -2)
                    row.left:SetJustifyH("LEFT")
                    row.left:SetWordWrap(true)
                    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.right:SetPoint("TOPRIGHT", -18, -2)
                    row.right:SetWidth(62)
                    row.right:SetJustifyH("RIGHT")
                    row.right:SetTextColor(0.556, 0.573, 0.592, 1)
                    bulletinCard.wallRows[count] = row
                end
                row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -wallY)
                row:SetWidth(bulletinCard.wallChild:GetWidth())
                row.left:SetWidth(math.max(40, bulletinCard.wallChild:GetWidth() - 80))
                row.left:SetText(text:sub(1, 110))
                local stamp = tonumber(entry.stamp)
                row.right:SetText(stamp and stamp > 0 and date("%H:%M", stamp) or tostring(entry.ts or ""):match("%d%d:%d%d") or "")
                local rowH = math.max(18, (row.left:GetStringHeight() or 12) + 6)
                row:SetHeight(rowH)
                wallY = wallY + rowH
                row:Show()
                if count >= 20 then break end
            end
        end
        bulletinCard.wallChild:SetHeight(math.max(bulletinCard.wallScroll:GetHeight(), wallY))
        bulletinCard.wallScroll:SetVerticalScroll(0)
        if bulletinCard.wallScroll.redBookRefreshScrollbar then bulletinCard.wallScroll:redBookRefreshScrollbar() end
    end

    panel:Show()
    return panel
end

-- Rules sync in one addon message (255 byte cap), so each field is length-limited.
local RULE_TITLE_MAX, RULE_TEXT_MAX = 40, 150

local function GetDefaultGuildRules()
    return {
        {
            title = "Welcome to Social Justice",
            text = "A friendly, inclusive Alliance home for LGBTQ2S+ players, allies and anyone who wants fun. Come as you are and let's make great memories."
        },
        {
            title = "1. Be Kind & Respectful",
            text = "We're here to have fun. Treat everyone the way you'd like to be treated: no slurs, harassment or hate. Respect names, pronouns and boundaries."
        },
        {
            title = "2. Be Yourself & Have Fun",
            text = "Bring your humor and your playstyle! Friendly banter is the heart of guild chat; just make sure everyone's laughing with you."
        },
        {
            title = "3. Teamwork & Patience",
            text = "We all started somewhere. Help newer and returning players, share what you know, and shrug off the wipes - they happen to everyone."
        },
        {
            title = "4. Real Life Comes First",
            text = "Family, health and work beat Azeroth. Take breaks when you need them; a quick heads-up if you're away is appreciated, never guilt."
        },
        {
            title = "5. Fair Play with Loot",
            text = "Loot and DKP follow the rules your officers set in The Red Book. Main spec before off spec. Ask an officer if anything seems off."
        }
    }
end

-- Until the guild changes a rule it shows the built-in charter, so wording updates reach everyone.
local function EffectiveRules()
    if RedBookDB.rulesCustomized or #RedBookDB.rules > 0 then return RedBookDB.rules end
    return GetDefaultGuildRules()
end

local function CustomizeRules()
    if not RedBookDB.rulesCustomized and #RedBookDB.rules == 0 then RedBookDB.rules = GetDefaultGuildRules() end
    RedBookDB.rulesCustomized = true
end

local function CleanRuleField(value, max)
    return (strtrim((tostring(value or ""):gsub("[|\r\n]", " "))):sub(1, max))
end

local function RefreshRulesView()
    if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
end

-- Adds a rule, or edits one in place (oldTitle = the title it had before). Returns ok, err.
function ns.SaveGuildRule(oldTitle, title, text)
    ns.InitDB()
    if not (ns.IsOfficer and ns.IsOfficer()) then return false, "Only the guild leader and officers can change the rules." end
    title, text = CleanRuleField(title, RULE_TITLE_MAX), CleanRuleField(text, RULE_TEXT_MAX)
    if title == "" or text == "" then return false, "A rule needs a title and some text." end
    local list = EffectiveRules()
    local index
    for i, rule in ipairs(list) do
        if oldTitle and rule.title == oldTitle then index = i end
    end
    for i, rule in ipairs(list) do
        if rule.title == title and i ~= index then return false, "Another rule already uses that title." end
    end
    CustomizeRules()
    local entry = { title = title, text = text, by = ns.GetPlayerFullName() }
    if index then RedBookDB.rules[index] = entry else table.insert(RedBookDB.rules, entry) end
    ns.QueueGuildSync(string.format("RULE_SET|%s|%s|%s|", title, text, (oldTitle and oldTitle ~= title) and oldTitle or ""))
    return true
end

function ns.DeleteGuildRule(title)
    ns.InitDB()
    if not (ns.IsOfficer and ns.IsOfficer()) then return false end
    CustomizeRules()
    for i = #RedBookDB.rules, 1, -1 do
        if RedBookDB.rules[i].title == title then table.remove(RedBookDB.rules, i) end
    end
    ns.QueueGuildSync("RULE_DELETE|" .. CleanRuleField(title, RULE_TITLE_MAX) .. "||")
    return true
end

function ns.ResetGuildRules()
    ns.InitDB()
    if not (ns.IsOfficer and ns.IsOfficer()) then return false end
    RedBookDB.rules, RedBookDB.rulesCustomized = {}, false
    ns.QueueGuildSync("RULE_RESET|||")
    return true
end

function ns.OnGuildRuleSync(sender, kind, title, text, oldTitle)
    if not ns.IsOfficerName(sender) then return end
    kind = tostring(kind or "RULE_SET")
    if kind == "RULE_RESET" then
        RedBookDB.rules, RedBookDB.rulesCustomized = {}, false
    elseif kind == "RULE_DELETE" then
        title = CleanRuleField(title, RULE_TITLE_MAX)
        if title == "" then return end
        CustomizeRules()
        for i = #RedBookDB.rules, 1, -1 do
            if RedBookDB.rules[i].title == title then table.remove(RedBookDB.rules, i) end
        end
    else
        title, text = CleanRuleField(title, RULE_TITLE_MAX), CleanRuleField(text, RULE_TEXT_MAX)
        oldTitle = CleanRuleField(oldTitle, RULE_TITLE_MAX)
        if title == "" or text == "" then return end
        CustomizeRules()
        local index
        for i, rule in ipairs(RedBookDB.rules) do
            if oldTitle ~= "" and rule.title == oldTitle then index = i; break end
        end
        if not index then
            for i, rule in ipairs(RedBookDB.rules) do
                if rule.title == title then index = i; break end
            end
        end
        local entry = { title = title, text = text, by = ns.CleanName(sender) }
        if index then RedBookDB.rules[index] = entry else table.insert(RedBookDB.rules, entry) end
    end
    RefreshRulesView()
end

StaticPopupDialogs["REDBOOK_RULE_DELETE"] = {
    text = "Remove the rule \"%s\" for the whole guild?",
    button1 = "Remove", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(_, title)
        ns.DeleteGuildRule(title)
        RefreshRulesView()
    end,
}

StaticPopupDialogs["REDBOOK_RULES_RESET"] = {
    text = "Replace every rule with the built-in friendly charter, for the whole guild?",
    button1 = "Replace", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function()
        ns.ResetGuildRules()
        RefreshRulesView()
    end,
}

ns.RegisterForm("RULE_EDIT", {
    icon = "Interface\\Icons\\INV_Misc_Book_09", color = "ffd4af37",
    title = function(_, rule) return rule and "Edit rule" or "Add a rule" end,
    desc = "Keep it short and kind. Rules sync to every member, so they are limited in length. Everyone sees the change right away.",
    accept = "Save Rule",
    fields = {
        { key = "title", label = "Title", hint = "e.g. 6. Have fun!", max = RULE_TITLE_MAX,
            default = function(_, rule) return rule and rule.title end },
        { key = "text", label = "What it means", hint = "Say it the way you'd say it to a friend", max = RULE_TEXT_MAX, multiline = true, height = 64,
            default = function(_, rule) return rule and rule.text end },
    },
    onAccept = function(v, _, rule)
        local ok, err = ns.SaveGuildRule(rule and rule.title, v.title, v.text)
        if not ok then return false, err end
        RefreshRulesView()
    end,
})

local RULE_CARD_HEIGHT = 92

function ns.RenderGuildRulesTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffd4af37Guild Rules & Charter|r")
    if f.guildRulesPanel then f.guildRulesPanel:Hide() end
    local panel = ns.MakeFlatBox(f)
    panel:ClearAllPoints()
    ns.ApplySubpanelGeometry(panel, f)
    panel:SetBackdropColor(ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 0.98)
    f.guildRulesPanel = panel

    local officer = ns.IsOfficer and ns.IsOfficer() or ns.IsDKPOfficer()
    local left = ns.CreateCard(panel, "Guild Rules & Charter", 0, 0)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", 10, -10); left:SetPoint("BOTTOMRIGHT", -10, 10)

    if officer then
        local add = ns.CreatePillButton(left, 104, 22, "+ Add Rule")
        add.txt:SetText("|cff44ff88+ Add Rule|r")
        add:SetPoint("TOPRIGHT", -12, -8)
        add:SetScript("OnClick", function() ns.ShowForm("RULE_EDIT") end)
        local reset = ns.CreatePillButton(left, 150, 22, "Reset to Default")
        reset:SetPoint("TOPRIGHT", add, "TOPLEFT", -6, 0)
        reset:SetScript("OnClick", function() StaticPopup_Show("REDBOOK_RULES_RESET") end)
        local hint = left:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", 190, -14); hint:SetPoint("TOPRIGHT", reset, "TOPLEFT", -10, -6)
        hint:SetJustifyH("LEFT"); hint:SetWordWrap(false)
        hint:SetText("|cff9a9488Guild leader and officers can edit the rules|r")
    end

    local scroller = CreateFrame("ScrollFrame", nil, left)
    scroller:SetPoint("TOPLEFT", 10, -40); scroller:SetPoint("BOTTOMRIGHT", -10, 10)
    scroller:EnableMouseWheel(true)
    local child = CreateFrame("Frame", nil, scroller)
    child:SetSize(1, 1)
    scroller:SetScrollChild(child)
    scroller:SetScript("OnSizeChanged", function(_, width) child:SetWidth(math.max(1, width)) end)
    ns.StyleScrollFrame(scroller)
    child:SetWidth(math.max(1, scroller:GetWidth()))

    local rules = EffectiveRules()
    for i, rule in ipairs(rules) do
        local top = -(i - 1) * (RULE_CARD_HEIGHT + 10) - 4
        local card = ns.CreateCard(child, "", 0, RULE_CARD_HEIGHT)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", child, "TOPLEFT", 2, top)
        card:SetPoint("TOPRIGHT", child, "TOPRIGHT", -2, top)
        card:SetHeight(RULE_CARD_HEIGHT)
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", 14, -12); card.title:SetPoint("TOPRIGHT", officer and -140 or -14, -12)
        card.title:SetWordWrap(false)
        card.title:SetText("|cffd4af37" .. tostring(rule.title or "") .. "|r")
        card.body = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        card.body:SetPoint("TOPLEFT", 14, -36); card.body:SetPoint("TOPRIGHT", -14, -36)
        card.body:SetHeight(48)
        card.body:SetJustifyH("LEFT"); card.body:SetJustifyV("TOP"); card.body:SetWordWrap(true)
        card.body:SetText("|cffe6dccb" .. tostring(rule.text or "") .. "|r")
        if officer then
            local edit = ns.MakeFlatBtn(card, 56, 22, "Edit", "|cffe5b84b")
            edit:SetPoint("TOPRIGHT", -72, -8)
            edit:SetScript("OnClick", function() ns.ShowForm("RULE_EDIT", nil, rule) end)
            local delete = ns.MakeFlatBtn(card, 56, 22, "Delete", "|cffff6666")
            delete:SetPoint("TOPRIGHT", -10, -8)
            delete:SetScript("OnClick", function() StaticPopup_Show("REDBOOK_RULE_DELETE", rule.title, nil, rule.title) end)
        end
    end
    if #rules == 0 then
        local empty = left:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        empty:SetPoint("TOPLEFT", 16, -52); empty:SetPoint("TOPRIGHT", -16, -52)
        empty:SetJustifyH("LEFT")
        empty:SetText("|cffaaa38fNo rules yet." .. (officer and " Press + Add Rule, or Reset to Default for the friendly starter charter." or "") .. "|r")
    end
    child:SetHeight(math.max(1, #rules * (RULE_CARD_HEIGHT + 10) + 8))
    panel:Show()
end

function ns.ShowCallBanner(category, message, sender)
    RedBookCharDB = RedBookCharDB or {}
    ns.InitDB()
    local settings = RedBookCharDB.alerts or {}
    if settings.popups == false then return end
    if settings.categories and settings.categories[category] == false then return end
    if settings.quiet then
        local inInstance = IsInInstance and IsInInstance()
        local inCombat = UnitAffectingCombat and UnitAffectingCombat("player")
        if inInstance or inCombat then return end
    end
    if not ns.callBanner then
        local banner = ns.MakeFlatBox(UIParent, ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 1,
            ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        banner:SetSize(380, 112)
        banner:SetPoint("TOP", 0, -120)
        banner:SetFrameStrata("FULLSCREEN_DIALOG")
        banner.title = banner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        banner.title:SetPoint("TOPLEFT", 14, -12)
        banner.body = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        banner.body:SetPoint("TOPLEFT", 14, -38); banner.body:SetWidth(352); banner.body:SetJustifyH("LEFT")
        banner.body:SetWordWrap(true)
        banner.close = ns.MakeFlatBtn(banner, 70, 22, "Dismiss", "|cffaaa38f")
        banner.close:SetPoint("BOTTOMRIGHT", -12, 10)
        banner.close:SetScript("OnClick", function() banner:Hide() end)
        ns.callBanner = banner
    end
    ns.callBanner.title:SetText("|cffd4af37Troop Deployment - " .. tostring(category or "Rally") .. "|r")
    ns.callBanner.body:SetText("|cffffffff" .. tostring(message or "") .. "|r\n|cffaaa38fFrom " .. tostring(sender or "Guild") .. "|r")
    ns.callBanner:Show()
    if settings.sound ~= false then
        if PlaySoundFile then PlaySoundFile("Interface\\AddOns\\RedBook\\RedBook_Logo.tga", "Master")
        elseif PlaySound then PlaySound("ReadyCheck") end
    end
end

function ns.RenderCallToArmsTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffd4af37Troop Deployment|r")
    if ns.troopFilterPopover then ns.troopFilterPopover:Hide() end
    if f.callPanel then f.callPanel:Hide() end

    RedBookCharDB = RedBookCharDB or {}
    RedBookCharDB.alerts = RedBookCharDB.alerts or { popups = true, sound = true, quiet = true, categories = {}, preferredRole = "DPS" }
    local settings = RedBookCharDB.alerts
    settings.categories = settings.categories or {}
    settings.preferredRole = settings.preferredRole or "DPS"
    RedBookDB.calls = RedBookDB.calls or {}
    RedBookDB.callTemplates = RedBookDB.callTemplates or {}
    RedBookDB.troopSquad = RedBookDB.troopSquad or {}
    RedBookDB.troopFormat = RedBookDB.troopFormat or "5-Man"

    local panel = ns.MakeFlatBox(f)
    panel:ClearAllPoints()
    ns.ApplySubpanelGeometry(panel, f)
    f.callPanel = panel

    local categories = { "Dungeon", "Raid", "World Boss", "World PvP", "Defense", "Rally" }
    local categoryIcons = {
        Dungeon = "Interface\\Icons\\INV_Misc_Key_01",
        Raid = "Interface\\Icons\\Achievement_Boss_KelThuzad_01",
        ["World Boss"] = "Interface\\Icons\\Spell_Shadow_UnholyFrenzy",
        ["World PvP"] = "Interface\\Icons\\INV_BannerPVP_02",
        Defense = "Interface\\Icons\\Ability_Defend",
        Rally = "Interface\\Icons\\INV_Misc_Horn_02"
    }
    local roleIcons = {
        Tank = "Interface\\Icons\\Ability_Defend",
        Healer = "Interface\\Icons\\Spell_Holy_Heal",
        DPS = "Interface\\Icons\\Ability_DualWield"
    }
    local formats = {
        { name = "5-Man", count = 5, roles = { "Tank", "Healer", "DPS", "DPS", "DPS" } },
        { name = "10-Man", count = 10, roles = { "Tank", "Tank", "Healer", "Healer", "DPS", "DPS", "DPS", "DPS", "DPS", "DPS" } },
        { name = "20-Man", count = 20, roles = nil },
        { name = "40-Man", count = 40, roles = nil }
    }
    local function GetFormatData(name)
        for _, item in ipairs(formats) do if item.name == name then return item end end
        return formats[1]
    end
    local function RoleAt(formatData, index)
        if formatData.roles and formatData.roles[index] then return formatData.roles[index] end
        if index <= formatData.count * 0.10 then return "Tank" end
        if index <= formatData.count * 0.30 then return "Healer" end
        return "DPS"
    end
    local formatData = GetFormatData(RedBookDB.troopFormat)
    for i = 1, formatData.count do RedBookDB.troopSquad[i] = RedBookDB.troopSquad[i] or {} end
    for i = formatData.count + 1, #RedBookDB.troopSquad do RedBookDB.troopSquad[i] = nil end

    local w, h = panel:GetWidth(), panel:GetHeight()
    local gap, margin = 10, 10
    local leftW = math.floor((w - margin * 2 - gap) * 0.38)
    local rightW = w - margin * 2 - gap - leftW

    local roleCard = ns.CreateCard(panel, "My Battle Role", leftW, 74)
    roleCard:ClearAllPoints()
    roleCard:SetPoint("TOPLEFT", margin, -margin)
    roleCard.title:ClearAllPoints()
    roleCard.title:SetPoint("TOPLEFT", 12, -10)
    roleCard.title:SetText("|cffd4af37My Battle Role|r")

    local alertButton = ns.MakeFlatBtn(roleCard, 88, 20, "Alert Filters", "|cffd4af37")
    alertButton:SetPoint("TOPRIGHT", -10, -8)
    local pop = ns.troopFilterPopover
    if not pop then
        pop = ns.MakeFlatBox(UIParent)
        pop:SetFrameStrata("FULLSCREEN_DIALOG")
        pop:SetSize(220, 304)
        pop.title = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        pop.title:SetPoint("TOPLEFT", 12, -10)
        pop.title:SetText("|cffd4af37Alert Filters|r")
        pop.close = ns.MakeFlatBtn(pop, 22, 20, "x", "|cffd4af37")
        pop.close:SetPoint("TOPRIGHT", -8, -8)
        pop.close:SetScript("OnClick", function() pop:Hide() end)
        pop.rows = {}
        ns.troopFilterPopover = pop
    end
    alertButton:SetScript("OnClick", function()
        if pop:IsShown() then pop:Hide() else
            pop:ClearAllPoints()
            pop:SetPoint("TOPRIGHT", alertButton, "BOTTOMRIGHT", 0, -6)
            pop:Show()
        end
    end)

    local rolePills = {}
    local roleWidth = math.floor((leftW - 24 - 12) / 3)
    for i, role in ipairs({ "Tank", "Healer", "DPS" }) do
        local pill = ns.CreatePillButton(roleCard, roleWidth, 24, role)
        pill:SetPoint("TOPLEFT", 12 + (i - 1) * (roleWidth + 6), -38)
        pill.icon = pill:CreateTexture(nil, "ARTWORK")
        pill.icon:SetSize(14, 14)
        pill.icon:SetPoint("LEFT", 5, 0)
        pill.icon:SetTexture(roleIcons[role])
        pill.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        pill.txt:ClearAllPoints()
        pill.txt:SetPoint("LEFT", pill.icon, "RIGHT", 4, 0)
        pill.roleName = role
        pill:SetScript("OnClick", function()
            settings.preferredRole = role
            for _, other in ipairs(rolePills) do other:SetActive(other.roleName == role) end
        end)
        pill:SetActive(settings.preferredRole == role)
        rolePills[i] = pill
    end

    for _, row in ipairs(pop.rows or {}) do row:Hide() end
    local popOptions = {
        { key = "popups", label = "Popups" },
        { key = "sound", label = "Sound" },
        { key = "quiet", label = "Quiet in Combat" }
    }
    local py = -34
    for i, opt in ipairs(popOptions) do
        local row = pop.rows[i]
        if not row then
            row = CreateFrame("Frame", nil, pop)
            row:SetHeight(24)
            row.box = ns.MakeFlatBtn(row, 20, 20, "", "|cfff0e2c6")
            row.box:SetPoint("LEFT", 0, 0)
            row.mark = row.box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.mark:SetPoint("CENTER")
            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.label:SetPoint("LEFT", row.box, "RIGHT", 6, 0)
            pop.rows[i] = row
        end
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 12, py); row:SetWidth(pop:GetWidth() - 24)
        row.checked = settings[opt.key] ~= false
        row.mark:SetText(row.checked and "|cff44ff88X|r" or "")
        row.label:SetText("|cffaaa38f" .. opt.label .. "|r")
        row.box:SetScript("OnClick", function()
            row.checked = not row.checked
            settings[opt.key] = row.checked
            row.mark:SetText(row.checked and "|cff44ff88X|r" or "")
        end)
        row:Show()
        py = py - 30
    end
    for i, category in ipairs(categories) do
        local index = i + 3
        local row = pop.rows[index]
        if not row then
            row = CreateFrame("Frame", nil, pop)
            row:SetHeight(24)
            row.box = ns.MakeFlatBtn(row, 20, 20, "", "|cfff0e2c6")
            row.box:SetPoint("LEFT", 0, 0)
            row.mark = row.box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.mark:SetPoint("CENTER")
            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.label:SetPoint("LEFT", row.box, "RIGHT", 6, 0)
            pop.rows[index] = row
        end
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 12, py); row:SetWidth(pop:GetWidth() - 24)
        row.checked = settings.categories[category] ~= false
        row.mark:SetText(row.checked and "|cff44ff88X|r" or "")
        row.label:SetText("|cffaaa38f" .. category .. "|r")
        row.box:SetScript("OnClick", function()
            row.checked = not row.checked
            settings.categories[category] = row.checked
            row.mark:SetText(row.checked and "|cff44ff88X|r" or "")
        end)
        row:Show()
        py = py - 30
    end

    local dispatch = ns.CreateCard(panel, "Dispatch Orders", leftW, 215)
    dispatch:ClearAllPoints()
    dispatch:SetPoint("TOPLEFT", roleCard, "BOTTOMLEFT", 0, -gap)
    local broadcaster = { category = ns.troopSelectedCategory or "Rally" }
    local missionPills = {}
    local missionW = math.floor((leftW - 24 - 8) / 2)
    for i, category in ipairs(categories) do
        local rowIndex = math.floor((i - 1) / 2)
        local colIndex = (i - 1) % 2
        local pill = ns.CreatePillButton(dispatch, missionW, 26, category)
        pill:SetPoint("TOPLEFT", 12 + colIndex * (missionW + 8), -34 - rowIndex * 30)
        pill.icon = pill:CreateTexture(nil, "ARTWORK")
        pill.icon:SetSize(14, 14)
        pill.icon:SetPoint("LEFT", 7, 0)
        pill.icon:SetTexture(categoryIcons[category])
        pill.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        pill.txt:ClearAllPoints()
        pill.txt:SetPoint("LEFT", pill.icon, "RIGHT", 5, 0)
        pill.category = category
        pill:SetScript("OnClick", function()
            broadcaster.category = category
            ns.troopSelectedCategory = category
            for _, other in ipairs(missionPills) do other:SetActive(other.category == category) end
        end)
        pill:SetActive(broadcaster.category == category)
        missionPills[i] = pill
    end

    local zone = GetRealZoneText and GetRealZoneText() or (GetZoneText and GetZoneText()) or "Azeroth"
    local objective = MakeInput(dispatch, "RedBookTroopObjective", leftW - 24)
    objective:SetPoint("TOPLEFT", 12, -128)
    objective:SetMaxLetters(180)
    objective:SetText(RedBookDB.callTemplates[broadcaster.category] or "Deploying to " .. zone .. "...")

    local guildChat = ns.MakeFlatBtn(dispatch, 20, 20, "", "|cfff0e2c6")
    guildChat:SetPoint("TOPLEFT", 12, -158)
    guildChat.checked = true
    guildChat.mark = guildChat:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    guildChat.mark:SetPoint("CENTER")
    guildChat.mark:SetText("|cff44ff88X|r")
    guildChat:SetScript("OnClick", function()
        guildChat.checked = not guildChat.checked
        guildChat.mark:SetText(guildChat.checked and "|cff44ff88X|r" or "")
    end)
    local guildLabel = dispatch:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    guildLabel:SetPoint("LEFT", guildChat, "RIGHT", 5, 0)
    guildLabel:SetText("|cffaaa38fPost to Guild Chat|r")
    local savePreset = ns.MakeFlatBtn(dispatch, 54, 20, "Save", "|cffd4af37")
    savePreset:SetPoint("TOPRIGHT", -66, -158)
    savePreset:SetScript("OnClick", function() RedBookDB.callTemplates[broadcaster.category] = objective:GetText() end)
    local loadPreset = ns.MakeFlatBtn(dispatch, 54, 20, "Load", "|cffd4af37")
    loadPreset:SetPoint("TOPRIGHT", -8, -158)
    loadPreset:SetScript("OnClick", function() objective:SetText(RedBookDB.callTemplates[broadcaster.category] or "") end)

    local deploy = ns.MakeFlatBtn(dispatch, leftW - 24, 26, "Sound the Horn (Deploy)", "|cffd4af37")
    deploy:SetPoint("BOTTOMLEFT", 12, 8)
    deploy:SetScript("OnClick", function()
        local text = strtrim(objective:GetText() or "")
        if text == "" then return end
        text = text:gsub("{zone}", zone)
        local stamp = time()
        local call = { id = tostring(stamp) .. "-" .. ns.GetPlayerFullName(), category = broadcaster.category,
            message = text, sender = ns.GetPlayerFullName(), stamp = stamp }
        table.insert(RedBookDB.calls, 1, call)
        while #RedBookDB.calls > 30 do table.remove(RedBookDB.calls) end
        ns.QueueGuildSync("CALL|" .. broadcaster.category:gsub("|", "-") .. "|" .. text:gsub("|", "-"):gsub("\n", " ") .. "|" .. tostring(stamp) .. "|" .. ns.GetPlayerFullName())
        if guildChat.checked and IsInGuild() then SendChatMessage("[Troop Deployment] " .. text, "GUILD") end
        if ns.ShowCallBanner then ns.ShowCallBanner(broadcaster.category, text, ns.GetPlayerFullName()) end
        ns.RenderCallToArmsTab(f)
    end)

    local operations = ns.CreateCard(panel, "Active Operations", leftW, 0)
    operations:ClearAllPoints()
    operations:SetPoint("TOPLEFT", dispatch, "BOTTOMLEFT", 0, -gap)
    operations:SetPoint("BOTTOMLEFT", margin, margin)
    local activeScroll = CreateFrame("ScrollFrame", nil, operations)
    activeScroll:SetPoint("TOPLEFT", 8, -34)
    activeScroll:SetPoint("BOTTOMRIGHT", -8, 8)
    ns.StyleScrollFrame(activeScroll)
    local activeContent = CreateFrame("Frame", nil, activeScroll)
    activeScroll:SetScrollChild(activeContent)
    activeContent:SetWidth(math.max(1, activeScroll:GetWidth() - 12))
    for i, call in ipairs(RedBookDB.calls) do
        if i > 12 then break end
        local row = ns.MakeFlatBox(activeContent)
        row:SetHeight(56)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 62)
        row:SetPoint("RIGHT", activeContent, "RIGHT", 0, 0)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("TOPLEFT", 8, -8)
        icon:SetTexture(categoryIcons[call.category] or categoryIcons.Rally)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local head = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        head:SetPoint("TOPLEFT", 32, -8)
        head:SetPoint("RIGHT", -76, 0)
        head:SetJustifyH("LEFT")
        head:SetText("|cffd4af37" .. tostring(call.category or "Rally") .. "|r  |cffaaa38f" .. tostring(call.sender or "Guild") .. "|r")
        local body = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", 32, -27)
        body:SetPoint("RIGHT", -76, 0)
        body:SetJustifyH("LEFT")
        body:SetWordWrap(false)
        body:SetText(tostring(call.message or ""))
        local enlist = ns.MakeFlatBtn(row, 58, 22, "Enlist", "|cff44ff88")
        enlist:SetPoint("RIGHT", -8, 0)
        enlist:SetScript("OnClick", function()
            local role = settings.preferredRole or "DPS"
            local name = ns.GetPlayerFullName()
            local _, classFile = UnitClass("player")
            for j = 1, formatData.count do
                if RoleAt(formatData, j) == role and not RedBookDB.troopSquad[j].name then
                    RedBookDB.troopSquad[j] = { name = name, classFile = classFile }
                    break
                end
            end
            ns.QueueGuildSync("ENLIST|" .. tostring(call.id or "") .. "|" .. role .. "|" .. name)
            ns.RenderCallToArmsTab(f)
        end)
    end
    activeContent:SetHeight(math.max(activeScroll:GetHeight(), math.min(12, #(RedBookDB.calls or {})) * 62))

    local war = ns.CreateCard(panel, "Tactical War Table", rightW, 0)
    war:ClearAllPoints()
    war:SetPoint("TOPRIGHT", -margin, -margin)
    war:SetPoint("BOTTOMRIGHT", -margin, margin)

    for i, formatItem in ipairs(formats) do
        local formatWidth = math.floor((rightW - 180 - 18) / 4)
        formatWidth = math.max(52, formatWidth)
        local pill = ns.CreatePillButton(war, formatWidth, 22, formatItem.name)
        pill:SetPoint("TOPRIGHT", -12 - (4 - i) * (formatWidth + 4), -8)
        pill:SetScript("OnClick", function()
            RedBookDB.troopFormat = formatItem.name
            ns.RenderCallToArmsTab(f)
        end)
        pill:SetActive(formatItem.name == RedBookDB.troopFormat)
    end

    local readiness = war:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    readiness:SetPoint("TOPLEFT", 12, -42)
    readiness:SetPoint("RIGHT", -12, 0)
    readiness:SetJustifyH("LEFT")
    local counters = { Tank = 0, Healer = 0, DPS = 0 }
    local targets = { Tank = 0, Healer = 0, DPS = 0 }
    for i = 1, formatData.count do
        local role = RoleAt(formatData, i)
        targets[role] = targets[role] + 1
        if RedBookDB.troopSquad[i] and RedBookDB.troopSquad[i].name then counters[role] = counters[role] + 1 end
    end
    readiness:SetText(string.format("|cffaaa38fTanks:|r %d/%d  |cffaaa38fHealers:|r %d/%d  |cffaaa38fDPS:|r %d/%d",
        counters.Tank, targets.Tank, counters.Healer, targets.Healer, counters.DPS, targets.DPS))

    local rosterScroll = CreateFrame("ScrollFrame", nil, war)
    rosterScroll:SetPoint("TOPLEFT", 10, -64)
    rosterScroll:SetPoint("BOTTOMRIGHT", -10, 42)
    ns.StyleScrollFrame(rosterScroll)
    local rosterContent = CreateFrame("Frame", nil, rosterScroll)
    rosterScroll:SetScrollChild(rosterContent)

    local function OnlineGuildies()
        local members = {}
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local full, _, _, _, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
            if full and online then members[#members + 1] = { name = ns.CleanName(full), classFile = classFile } end
        end
        table.sort(members, function(a, b) return a.name < b.name end)
        return members
    end

    local function ClassColor(name)
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local full, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
            if full and ns.CleanName(full):lower() == ns.CleanName(name):lower() then
                local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
                if color then return color end
            end
        end
        if ns.CleanName(name):lower() == ns.CleanName(ns.GetPlayerFullName()):lower() then
            local _, classFile = UnitClass("player")
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
            if color then return color end
        end
    end

    local function ShowAssignMenu(slotIndex)
        local menu = { { text = "Assign War Table member", isTitle = true, notCheckable = true } }
        menu[#menu + 1] = { text = ns.GetPlayerFullName(), notCheckable = true, func = function()
            local _, classFile = UnitClass("player")
            RedBookDB.troopSquad[slotIndex] = { name = ns.GetPlayerFullName(), classFile = classFile }
            ns.RenderCallToArmsTab(f)
        end }
        for _, member in ipairs(OnlineGuildies()) do
            menu[#menu + 1] = { text = member.name, notCheckable = true, func = function()
                RedBookDB.troopSquad[slotIndex] = { name = member.name, classFile = member.classFile }
                ns.RenderCallToArmsTab(f)
            end }
        end
        if EasyMenu then
            if not ns.troopMenuFrame then ns.troopMenuFrame = CreateFrame("Frame", "RedBookTroopMenu", UIParent, "UIDropDownMenuTemplate") end
            EasyMenu(menu, ns.troopMenuFrame, "cursor", 0, 0, "MENU")
        end
    end

    local groupCount = math.ceil(formatData.count / 5)
    local contentWidth = math.max(1, rosterScroll:GetWidth() - 12)
    local groupWidth = math.floor((contentWidth - 8) / 2)
    rosterContent:SetWidth(contentWidth)
    rosterContent:SetHeight(math.max(rosterScroll:GetHeight(), math.ceil(groupCount / 2) * 142))

    for i = 1, formatData.count do
        local groupIndex = math.floor((i - 1) / 5) + 1
        local slotIndex = ((i - 1) % 5) + 1
        local col = (groupIndex - 1) % 2
        local rowIndex = math.floor((groupIndex - 1) / 2)
        local group = rosterContent["group" .. groupIndex]
        if not group then
            group = ns.MakeFlatBox(rosterContent)
            group:SetWidth(groupWidth)
            group:SetHeight(132)
            group:SetPoint("TOPLEFT", col * (groupWidth + 8), -rowIndex * 140)
            group.title = group:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            group.title:SetPoint("TOPLEFT", 8, -6)
            group.title:SetText("|cffd4af37Group " .. groupIndex .. "|r")
            rosterContent["group" .. groupIndex] = group
        end
        local role = RoleAt(formatData, i)
        local slot = group["slot" .. slotIndex]
        if not slot then
            slot = CreateFrame("Button", nil, group)
            slot:SetHeight(18)
            slot:SetPoint("TOPLEFT", 8, -20 - (slotIndex - 1) * 20)
            slot:SetPoint("RIGHT", group, "RIGHT", -8, 0)
            slot.icon = slot:CreateTexture(nil, "ARTWORK")
            slot.icon:SetSize(14, 14)
            slot.icon:SetPoint("LEFT", 0, 0)
            slot.name = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            slot.name:SetPoint("LEFT", slot.icon, "RIGHT", 5, 0)
            slot.name:SetPoint("RIGHT", -18, 0)
            slot.name:SetJustifyH("LEFT")
            slot.name:SetWordWrap(false)
            slot.clear = ns.MakeFlatBtn(slot, 16, 16, "x", "|cff777777")
            slot.clear:SetPoint("RIGHT", 0, 0)
            group["slot" .. slotIndex] = slot
        end
        slot.icon:SetTexture(roleIcons[role])
        slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local assigned = RedBookDB.troopSquad[i]
        if assigned and assigned.name then
            slot.name:SetText(ns.CleanName(assigned.name))
            local color = ClassColor(assigned.name)
            if color then slot.name:SetTextColor(color.r, color.g, color.b)
            else slot.name:SetTextColor(0.94, 0.89, 0.72) end
            slot.clear:Show()
        else
            slot.name:SetText("|cff777777Open Slot - Click|r")
            slot.name:SetTextColor(0.47, 0.48, 0.52)
            slot.clear:Hide()
        end
        slot:SetScript("OnClick", function() ShowAssignMenu(i) end)
        slot.clear:SetScript("OnClick", function()
            RedBookDB.troopSquad[i] = {}
            ns.RenderCallToArmsTab(f)
        end)
    end

    local autoFill = ns.MakeFlatBtn(war, 118, 24, "Auto-Fill Online", "|cff44ff88")
    autoFill:SetPoint("BOTTOMLEFT", 10, 8)
    autoFill:SetScript("OnClick", function()
        local used = {}
        for i = 1, formatData.count do
            if not RedBookDB.troopSquad[i].name then
                for _, member in ipairs(OnlineGuildies()) do
                    if not used[member.name] then
                        RedBookDB.troopSquad[i] = { name = member.name, classFile = member.classFile }
                        used[member.name] = true
                        break
                    end
                end
            end
        end
        ns.RenderCallToArmsTab(f)
    end)
    local clearTable = ns.MakeFlatBtn(war, 94, 24, "Clear Table", "|cfff0e2c6")
    clearTable:SetPoint("BOTTOM", 0, 8)
    clearTable:SetScript("OnClick", function()
        wipe(RedBookDB.troopSquad)
        for i = 1, formatData.count do RedBookDB.troopSquad[i] = {} end
        ns.RenderCallToArmsTab(f)
    end)
    local inviteSquad = ns.MakeFlatBtn(war, 112, 24, "Invite Squad", "|cffd4af37")
    inviteSquad:SetPoint("BOTTOMRIGHT", -10, 8)
    -- One secure macro invites everyone slotted who is not already in the group.
    ns.AttachSecureMacro(inviteSquad, function()
        local lines = {}
        for i = 1, formatData.count do
            local slot = RedBookDB.troopSquad[i]
            if slot and slot.name and not UnitInParty(slot.name) and not UnitInRaid(slot.name) then
                lines[#lines + 1] = "/invite " .. slot.name
            end
        end
        return table.concat(lines, "\n"):sub(1, 255)
    end, function()
        local slotted = 0
        for i = 1, formatData.count do
            local slot = RedBookDB.troopSquad[i]
            if slot and slot.name then slotted = slotted + 1 end
        end
        if slotted > 5 and GetNumGroupMembers and GetNumGroupMembers() <= 5 and ConvertToRaid then ConvertToRaid() end
    end)

    panel:Show()
end

function ns.OnTroopSync(kind, sender, p1, p2, p3, p4)
    ns.InitDB()
    if kind == "CALL" then
        sender = ns.CleanName(sender)
        local stamp = tonumber(p3) or time()
        local id = tostring(stamp) .. "-" .. sender
        local found = false
        for _, call in ipairs(RedBookDB.calls or {}) do
            if call.id == id then found = true break end
        end
        if not found then
            table.insert(RedBookDB.calls, 1, {
                id = id,
                category = p1 or "Rally",
                message = p2 or "",
                sender = p4 and p4 ~= "" and p4 or sender,
                stamp = stamp
            })
            while #RedBookDB.calls > 30 do table.remove(RedBookDB.calls) end
        end
        if ns.ShowCallBanner then ns.ShowCallBanner(p1, p2, p4 and p4 ~= "" and p4 or sender) end
    elseif kind == "ENLIST" then
        local role = p2
        local name = ns.CleanName(p3 and p3 ~= "" and p3 or sender)
        local formatName = RedBookDB.troopFormat or "5-Man"
        local counts = { ["5-Man"] = 5, ["10-Man"] = 10, ["20-Man"] = 20, ["40-Man"] = 40 }
        local count = counts[formatName] or 5
        for i = 1, count do
            local groupRole
            if formatName == "5-Man" then
                groupRole = ({ "Tank", "Healer", "DPS", "DPS", "DPS" })[i]
            elseif formatName == "10-Man" then
                groupRole = ({ "Tank", "Tank", "Healer", "Healer", "DPS", "DPS", "DPS", "DPS", "DPS", "DPS" })[i]
            elseif i <= count * 0.10 then
                groupRole = "Tank"
            elseif i <= count * 0.30 then
                groupRole = "Healer"
            else
                groupRole = "DPS"
            end
            if groupRole == role and not RedBookDB.troopSquad[i].name then
                RedBookDB.troopSquad[i] = { name = name }
                break
            end
        end
    end
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "CAMP_FIRE" and ns.currentFilter == "CALLS" then
        ns.RenderCallToArmsTab(ns.bookFrame)
    end
end

ns.RenderTroopDeploymentTab = ns.RenderCallToArmsTab

local originalAttachPageRenderer = ns.AttachPageRenderer
if originalAttachPageRenderer then
    function ns.AttachPageRenderer(f)
        originalAttachPageRenderer(f)
        ns.RenderDashboard = ns.RefreshHallView
    end
end

function ns.RenderMemberFoldersTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffe5b84bMember Folders|r |cff8e887e(Search guildmates and open their chronicles)|r")
    if not f.guildFolderPanel then
        local panel = ns.MakeFlatBox(f, ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1,
            ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 0)
        ns.ApplySubpanelGeometry(panel, f)
        panel.search = CreateFrame("EditBox", "RedBookMemberFolderSearch", panel, "BackdropTemplate")
        panel.search:SetPoint("TOPLEFT", 12, -12)
        panel.search:SetSize(280, 26)
        panel.search:SetAutoFocus(false)
        panel.search:SetFontObject(GameFontHighlightSmall)
        panel.search:SetTextInsets(8, 8, 0, 0)
        panel.search:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        panel.search:SetBackdropColor(0.10, 0.11, 0.14, 1)
        panel.search:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        panel.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

        panel.scroll = CreateFrame("ScrollFrame", nil, panel)
        panel.scroll:SetPoint("TOPLEFT", 12, -48)
        panel.scroll:SetPoint("BOTTOMRIGHT", -12, 12)
        panel.scroll:EnableMouseWheel(true)
        panel.child = CreateFrame("Frame", nil, panel.scroll)
        panel.scroll:SetScrollChild(panel.child)
        ns.StyleScrollFrame(panel.scroll)
        panel.rows = {}
        f.guildFolderPanel = panel
    end

    local panel = f.guildFolderPanel
    panel:Show()
    panel.search:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            ns.memberFolderSearch = strtrim(self:GetText() or "")
            ns.RenderMemberFoldersTab(f)
        end
    end)
    if ns.memberFolderSearch and panel.search:GetText() ~= ns.memberFolderSearch then
        panel.search:SetText(ns.memberFolderSearch)
    end
    local query = tostring(ns.memberFolderSearch or ""):lower()
    local members = {}
    if IsInGuild() then
        for i = 1, (GetNumGuildMembers() or 0) do
            local name, rank, _, level, _, zone, note, officerNote, online, _, class = GetGuildRosterInfo(i)
            if name then
                local clean = ns.CleanName(name)
                if query == "" or clean:lower():find(query, 1, true) or tostring(rank or ""):lower():find(query, 1, true) then
                    table.insert(members, { name = clean, rank = rank, level = level, zone = zone, note = note, officerNote = officerNote, online = online, class = class })
                end
            end
        end
    end
    table.sort(members, function(a, b) return a.name:lower() < b.name:lower() end)
    ns.ClearPooledRows(panel.rows)
    panel.child:SetWidth(math.max(1, panel.scroll:GetWidth()))
    panel.child:SetHeight(math.max(panel.scroll:GetHeight(), #members * 82))
    for i, member in ipairs(members) do
        local row = panel.rows[i]
        if not row then
            row = ns.CreateCard(panel.child, "", panel.child:GetWidth(), 72)
            row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.name:SetPoint("TOPLEFT", 12, -10)
            row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.info:SetPoint("TOPLEFT", 12, -32)
            row.info:SetPoint("RIGHT", -140, 0)
            row.info:SetJustifyH("LEFT")
            row.info:SetWordWrap(false)
            row.view = ns.MakeFlatBtn(row, 118, 24, "View Chronicle", "|cffe5b84b")
            row.view:SetPoint("RIGHT", -10, 0)
            panel.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -((i - 1) * 82))
        row:SetWidth(panel.child:GetWidth())
        row.name:SetText("|cffd4af37" .. member.name .. "|r")
        row.info:SetText(string.format("|cffaaa38fRank:|r %s  |cffaaa38fLv:|r %s  |cffaaa38fZone:|r %s\n|cffaaa38fNotes:|r %s",
            member.rank or "?", member.level or "?", member.zone or "?", member.note ~= "" and member.note or "None"))
        row.view:SetScript("OnClick", function()
            ns.selectedMember = member.name
            ns.mainPage = "CHRONICLES"
            ns.currentFilter = "ALL"
            f:RefreshPages()
        end)
        row:Show()
    end
    panel.scroll:SetVerticalScroll(0)
end

function ns.RenderActivityLogTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffe5b84bActivity Log|r |cff8e887e(Guild joins, leaves, promotions and notes)|r")
    if not f.guildActivityPanel then
        local panel = ns.MakeFlatBox(f, ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1,
            ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 0)
        ns.ApplySubpanelGeometry(panel, f)
        panel.filters = {}
        local labels = { "All", "Joins/Leaves", "Promotions", "Notes" }
        local keys = { "ALL", "ROSTER", "PROMOTION", "NOTES" }
        local x = 12
        for i, label in ipairs(labels) do
            local pill = ns.CreatePillButton(panel, 96, 24, label)
            pill:SetPoint("TOPLEFT", x, -12)
            pill.filterKey = keys[i]
            pill:SetScript("OnClick", function()
                ns.guildActivityFilter = pill.filterKey
                ns.RenderActivityLogTab(f)
            end)
            panel.filters[i] = pill
            x = x + pill:GetWidth() + 6
        end
        panel.scroll = CreateFrame("ScrollFrame", nil, panel)
        panel.scroll:SetPoint("TOPLEFT", 12, -48)
        panel.scroll:SetPoint("BOTTOMRIGHT", -12, 12)
        panel.scroll:EnableMouseWheel(true)
        panel.child = CreateFrame("Frame", nil, panel.scroll)
        panel.scroll:SetScrollChild(panel.child)
        ns.StyleScrollFrame(panel.scroll)
        panel.rows = {}
        f.guildActivityPanel = panel
    end

    local panel = f.guildActivityPanel
    panel:Show()
    local filter = ns.guildActivityFilter or "ALL"
    for _, pill in ipairs(panel.filters) do pill:SetActive(pill.filterKey == filter) end
    local entries = {}
    for i = #RedBookDB.entries, 1, -1 do
        local entry = RedBookDB.entries[i]
        if entry then
            local cat = tostring(entry.cat or "")
            local include = filter == "ALL"
                or (filter == "ROSTER" and (cat:find("Join") or cat:find("Leave") or cat:find("Roster")))
                or (filter == "PROMOTION" and cat:find("Promot"))
                or (filter == "NOTES" and (cat:find("Note") or cat:find("Memory")))
            if include then table.insert(entries, entry) end
        end
    end
    ns.ClearPooledRows(panel.rows)
    panel.child:SetWidth(math.max(1, panel.scroll:GetWidth()))
    panel.child:SetHeight(math.max(panel.scroll:GetHeight(), #entries * 44))
    for i, entry in ipairs(entries) do
        local row = panel.rows[i]
        if not row then
            row = ns.CreateCard(panel.child, "", panel.child:GetWidth(), 36)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", 12, 0)
            row.text:SetPoint("RIGHT", -76, 0)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(false)
            row.time = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.time:SetPoint("RIGHT", -12, 0)
            row.time:SetWidth(64)
            row.time:SetJustifyH("RIGHT")
            panel.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -((i - 1) * 44))
        row:SetWidth(panel.child:GetWidth())
        row.text:SetText("|cffd4af37" .. tostring(entry.cat or "Activity") .. "|r  " .. tostring(entry.text or ""))
        row.time:SetText(tostring(entry.ts or ""):sub(1, 12))
        row:Show()
    end
    panel.scroll:SetVerticalScroll(0)
end

function ns.HideGuildPanels(f)
    if f and f.guildHallPanel then f.guildHallPanel:Hide() end
    if f and f.guildRosterPanel then f.guildRosterPanel:Hide() end
    if f and f.guildInfoPanel then f.guildInfoPanel:Hide() end
    if f and f.guildFolderPanel then f.guildFolderPanel:Hide() end
    if f and f.guildActivityPanel then f.guildActivityPanel:Hide() end
    if ns.HideOfficerDesk then ns.HideOfficerDesk(f) end
    if f and f.troopNav then f.troopNav:Hide() end
    if f and f.guildRulesPanel then f.guildRulesPanel:Hide() end
    if f and f.callPanel then f.callPanel:Hide() end
    if ns.troopFilterPopover then ns.troopFilterPopover:Hide() end
    if ns.callBanner then ns.callBanner:Hide() end
end

local rosterEvents = CreateFrame("Frame")
rosterEvents:RegisterEvent("GUILD_ROSTER_UPDATE")
local rosterRedrawPending = false
rosterEvents:SetScript("OnEvent", function(_, event, text, sender)
    -- The game fires this in bursts (every rank change, every online/offline); one redraw shortly after the last is enough.
    if rosterRedrawPending then return end
    rosterRedrawPending = true
    C_Timer.After(1.5, function()
        rosterRedrawPending = false
        local f = ns.bookFrame
        if f and f:IsShown() and not f.compact then
            if ns.mainPage == "ROSTER" and ns.currentFilter == "GUILD_ROSTER" then
                ns.RenderGuildRosterTab(f)
            elseif ns.mainPage == "ROSTER" and ns.currentFilter == "HOME" then
                ns.RefreshHallView(f)
            end
        end
    end)
end)
