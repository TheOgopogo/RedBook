local addonName, ns = ...

-- Diagnostics: a one-paste report for testers (/rbdiag), a small Lua error log for Red Book errors, and a version
-- handshake so a build can tell when guildmates run a newer or older build of Red Book.

local function Meta(field)
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(addonName, field) or nil
end

function ns.GetBuildNumber() return tonumber(Meta("X-Build")) or 0 end
function ns.GetVersionString()
    local build = Meta("X-Build")
    return tostring(Meta("Version") or "?") .. (build and (" build " .. build) or "")
end

-- ---------------------------------------------------------------------------
-- Error log (best effort: other error addons may replace the handler later)
-- ---------------------------------------------------------------------------
local function InstallErrorCapture()
    if not (seterrorhandler and geterrorhandler) or ns._errorCaptureInstalled then return end
    ns._errorCaptureInstalled = true
    local previous = geterrorhandler()
    seterrorhandler(function(message)
        local text = tostring(message)
        if text:find("RedBook", 1, true) then
            RedBookDB = RedBookDB or {}
            local log = RedBookDB.errorLog
            if not log then log = {}; RedBookDB.errorLog = log end
            log[#log + 1] = date("%Y-%m-%d %H:%M:%S") .. " " .. text:sub(1, 400)
            while #log > 20 do table.remove(log, 1) end
        end
        if previous then return previous(message) end
    end)
end
InstallErrorCapture()

-- ---------------------------------------------------------------------------
-- Version handshake: "VER|<version>|<build>" over the guild addon channel
-- ---------------------------------------------------------------------------
function ns.BroadcastVersion()
    if not (IsInGuild and IsInGuild()) then return end
    local msg = string.format("VER|%s|%d", tostring(Meta("Version") or "?"), ns.GetBuildNumber())
    if ns.QueueGuildSync then ns.QueueGuildSync(msg)
    elseif C_ChatInfo and C_ChatInfo.SendAddonMessage then C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, msg, "GUILD") end
end

function ns.OnPeerVersion(sender, version, build)
    ns.InitDB()
    local clean = ns.CleanName(sender)
    local number = tonumber(build) or 0
    if clean == "" or clean == ns.CleanName(ns.GetPlayerFullName()) then return end
    RedBookDB.peerBuilds = RedBookDB.peerBuilds or {}
    RedBookDB.peerBuilds[clean] = { version = tostring(version or "?"), build = number, seen = time() }
    if number > ns.GetBuildNumber() and not ns._newerBuildNotice then
        ns._newerBuildNotice = true
        print(string.format("|cffe5b84b[The Red Book]|r %s runs Red Book build %d and you have build %d. Ask your guild for the latest zip so everything stays in sync.",
            clean, number, ns.GetBuildNumber()))
    end
end

-- Counts guildmates seen in the last 14 days: total, on a newer build, on an older build.
function ns.PeerBuildSummary()
    local mine, total, newer, older = ns.GetBuildNumber(), 0, 0, 0
    local cutoff = time() - 14 * 86400
    for _, peer in pairs((RedBookDB and RedBookDB.peerBuilds) or {}) do
        if (tonumber(peer.seen) or 0) >= cutoff then
            total = total + 1
            if (peer.build or 0) > mine then newer = newer + 1 elseif (peer.build or 0) < mine then older = older + 1 end
        end
    end
    return total, newer, older
end

-- ---------------------------------------------------------------------------
-- /rbdiag report
-- ---------------------------------------------------------------------------
local FEATURES = {
    "CreateBookUI", "CreateSettingsModal", "ShowTutorial", "CreateChatLauncher", "ToggleChatWindow", "MakeCompactable",
    "AttachSecureMacro", "BuildBanner", "OnFinderSync", "ScanReagents", "RequestHistorySync", "RenderTroopDeploymentTab", "GetPvPState", "RenderGivingTab", "OnGivingSync", "RenderStandingTab", "RenderRecruitTab",
    -- one marker per source file, so a missing or old file shows up by name (WoW silently skips a file that is not there)
    "AttachPageRenderer", "RenderGuildRosterTab", "RenderGuildInfoTab", "RenderChatTab", "ShowAddonManager", "ShowPersonMenu", "ShowGuildCommand",
    "GetChatFriends", "RankKey", "GuildAPI", "Vortex", "Portrait", "Recruit", "Standing", "Giving", "Eggs", "ListKit", "RingKit", "ApplyGuildKey",
    "Lead", "RenderLeaderboardTab", "LevelUp",
}
local OTHER_ADDONS = { "EllesmereUI", "EllesmereUIChat", "GuildOS", "OneForAll", "ElvUI", "Prat-3.0", "Chatter", "BugSack" }

local function IsLoaded(name)
    local check = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return check and check(name) and true or false
end

function ns.BuildDiagnostics()
    ns.InitDB()
    local db = RedBookDB
    local out = {}
    local function add(line) out[#out + 1] = line end
    add("Red Book diagnostics " .. date("%Y-%m-%d %H:%M:%S"))
    add("Red Book " .. ns.GetVersionString())
    local clientVersion, clientBuild, clientDate, toc = GetBuildInfo and GetBuildInfo()
    add(string.format("Client %s build %s (%s) interface %s", tostring(clientVersion), tostring(clientBuild), tostring(clientDate), tostring(toc)))
    add(string.format("UI scale %.2f, screen %dx%d", UIParent:GetEffectiveScale() or 1, math.floor(GetScreenWidth and GetScreenWidth() or 0), math.floor(GetScreenHeight and GetScreenHeight() or 0)))
    add(string.format("Character %s, guild %s, rank %s, officer %s", tostring(ns.GetPlayerFullName()), tostring(ns.GetGuildLabel and ns.GetGuildLabel() or "?"),
        tostring(ns.GetGuildRank and (ns.GetGuildRank()) or "?"), tostring(ns.IsOfficer and ns.IsOfficer() or false)))
    local missing = {}
    for _, name in ipairs(FEATURES) do if not ns[name] then missing[#missing + 1] = name end end
    add("Missing functions: " .. (#missing > 0 and table.concat(missing, ", ") .. "  <-- an old or partial install" or "none"))
    local loaded = {}
    for _, name in ipairs(OTHER_ADDONS) do if IsLoaded(name) then loaded[#loaded + 1] = name end end
    add("Other addons that matter: " .. (#loaded > 0 and table.concat(loaded, ", ") or "none loaded"))
    local clash = ns.FindSlashCollisions("/rb")
    add("Other addons using the /rb command: " .. (#clash > 0 and table.concat(clash, ", ") .. "  (use /redbook instead)" or "none"))
    local chat = db.chatWindow or {}
    add(string.format("Settings: minimapEnabled=%s ring=%s style=%s tutorialEveryLogin=%s", tostring(db.minimapEnabled), tostring(db.buttonBagAnim ~= false),
        tostring(db.uiStyle or "round"), tostring(db.tutorialEveryLogin == true)))
    add(string.format("Chat window: replaceBlizzard=%s locked=%s openAtLogin=%s escapeCloses=%s keepBlizzardHidden=%s alpha=%s scale=%s", tostring(chat.hideBlizzard), tostring(chat.locked),
        tostring(chat.openAtLogin ~= false), tostring(chat.escapeClosesChat ~= false), tostring(chat.keepBlizzardHidden == true), tostring(chat.alpha or 0.92), tostring(chat.scale or 1)))
    local pvp = ns.GetPvPState and ns.GetPvPState() or {}
    add(string.format("PvP: flagged=%s desired=%s timer=%s freeForAll=%s; API UnitIsPVP=%s GetPVPDesired=%s GetPVPTimer=%s SetPVP=%s TogglePVP=%s C_PvP.SetPVP=%s C_PvP.TogglePVP=%s", tostring(pvp.flagged), tostring(pvp.desired),
        tostring(pvp.seconds), tostring(pvp.ffa), tostring(UnitIsPVP ~= nil), tostring(GetPVPDesired ~= nil), tostring(GetPVPTimer ~= nil), tostring(SetPVP ~= nil), tostring(TogglePVP ~= nil),
        tostring(C_PvP ~= nil and C_PvP.SetPVP ~= nil), tostring(C_PvP ~= nil and C_PvP.TogglePVP ~= nil)))
    add(string.format("Chat links: inline=%s broken=%s %s", tostring(db.chatInlineLinks ~= false), tostring(ns.linkFramesBroken == true), ns.linkFramesError and ("reason: " .. ns.linkFramesError) or ""))
    -- The swap: what the game's own chat is doing while the Red Book chat window is open.
    do
        local function state(name)
            local f = _G[name]
            if not f then return name .. "=missing" end
            local alpha, vis, parent = "?", "?", "?"
            pcall(function() alpha = string.format("%.1f", f:GetAlpha()) end)
            pcall(function() vis = tostring(f:IsVisible()) end)
            pcall(function() parent = f:GetParent() and (f:GetParent():GetName() or "unnamed") or "nil" end)
            return string.format("%s(visible=%s,alpha=%s,parent=%s)", name, vis, alpha, parent)
        end
        local win = _G.RedBookChatWindow
        add(string.format("Blizzard chat swap: window shown=%s sweepError=%s; %s, %s, %s", tostring(win and win:IsShown() or false),
            tostring(ns.chatSweepError), state("ChatFrame1"), state("ChatFrame1Tab"), state("GeneralDockManager")))
    end
    -- Probe of the game's Menu Bar for the planned Vortex hub: which frames exist, are shown and are protected.
    do
        local names = { "MicroMenu", "MicroMenuContainer", "MicroButtonAndBagsBar", "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
            "QuestLogMicroButton", "AchievementMicroButton", "GuildMicroButton", "CollectionsMicroButton", "EJMicroButton", "LFDMicroButton",
            "StoreMicroButton", "MainMenuMicroButton", "HelpMicroButton" }
        local found = {}
        for _, n in ipairs(names) do
            local f = _G[n]
            if f then
                local shown, prot, parent = "?", "?", "?"
                pcall(function() shown = tostring(f:IsShown()) end)
                pcall(function() prot = tostring(f:IsProtected()) end)
                pcall(function() parent = f:GetParent() and f:GetParent():GetName() or "nil" end)
                found[#found + 1] = string.format("%s(shown=%s,protected=%s,parent=%s)", n, shown, prot, tostring(parent))
            end
        end
        add("Menu bar frames: " .. (#found > 0 and table.concat(found, ", ") or "none found"))
    end
    add("Vortex: " .. (ns.Vortex and ns.Vortex.Describe() or "not loaded (needs a full game restart after installing)"))
    add("Portrait: " .. (ns.Portrait and ns.Portrait.Describe() or "not loaded (needs a full game restart after installing)"))
    -- Which guild functions this client has (the guild window parity work relies on them)
    do
        local present, missing = {}, {}
        local function check(label, fn)
            local list = type(fn) == "function" and present or missing
            list[#list + 1] = label
        end
        for _, name in ipairs({ "SetNote", "SetMOTD", "SetInfoText", "RemoveFromGuild", "SetGuildRankOrder", "IsGuildRankAssignmentAllowed", "Promote", "Demote",
            "Uninvite", "Invite", "SetLeader", "Leave", "Disband", "CanEditOfficerNote", "CanViewOfficerNote", "IsGuildOfficer", "GetGuildNewsInfo",
            "IsGuildReputationEnabled", "QueryGuildMembersForRecipe", "RequestGuildRename" }) do
            check("C_GuildInfo." .. name, C_GuildInfo and C_GuildInfo[name])
        end
        for _, name in ipairs({ "CanGuildInvite", "CanGuildPromote", "CanGuildDemote", "CanGuildRemove", "CanEditMOTD", "CanEditGuildInfo", "CanEditPublicNote",
            "GuildControlGetNumRanks", "GuildControlGetRankName", "GuildControlSaveRank", "GuildControlAddRank", "GuildControlDelRank", "GuildControlSetRank",
            "QueryGuildEventLog", "GetNumGuildEvents", "GetGuildEventInfo", "GetGuildRosterLastOnline", "GetNumGuildPerks", "GetNumGuildNews",
            "GuildRosterSetPublicNote", "GuildRosterSetOfficerNote", "GuildRosterSetMOTD", "SetGuildRosterShowOffline", "GetGuildRosterInfo", "IsGuildLeader" }) do
            check(name, _G[name])
        end
        check("C_ClubFinder.IsEnabled", C_ClubFinder and C_ClubFinder.IsEnabled)
        check("C_Club.GetMemberInfo", C_Club and C_Club.GetMemberInfo)
        add("Guild API present: " .. table.concat(present, " "))
        add("Guild API MISSING: " .. (#missing > 0 and table.concat(missing, " ") or "none"))
        local function result(fn)
            if type(fn) ~= "function" then return "n/a" end
            local okCall, value = pcall(fn)
            return okCall and tostring(value) or "error"
        end
        local rankName, rankIndex = ns.GetGuildRank()
        local unitName, surname = UnitName("player")
        add(string.format("Guild rights: rank=%s(%s) CanGuildInvite=%s CanGuildRemove=%s CanGuildPromote=%s CanEditMOTD=%s IsGuildLeader=%s; Red Book canRecruit=%s",
            tostring(rankName), tostring(rankIndex), result(CanGuildInvite), result(CanGuildRemove), result(CanGuildPromote), result(CanEditMOTD),
            result(IsGuildLeader), tostring(ns.Recruit and ns.Recruit.CanInvite and ns.Recruit.CanInvite())))
        add(string.format("Names: UnitName=%s surname=%s ownName=%s roster[1]=%s", tostring(unitName), tostring(surname), tostring(ns.GetPlayerFullName()),
            tostring((GetNumGuildMembers and (GetNumGuildMembers() or 0) > 0 and (GetGuildRosterInfo(1))) or "-")))
        add("Last guild command sent to the guild window helper: " .. tostring(ns.lastGuildCommand or "none yet"))
    end
    local total, newer, older = ns.PeerBuildSummary()
    add(string.format("Guildmates seen running Red Book in the last 14 days: %d (%d newer build, %d older build)", total, newer, older))
    add(string.format("Saved: %d chronicle entries, %d crafters, last tour: %s", #(db.entries or {}), (function() local n = 0 for _ in pairs(db.crafters or {}) do n = n + 1 end return n end)(),
        tostring(db.tourReport and db.tourReport[1] or "never")))
    local log = db.errorLog or {}
    add("Red Book Lua errors captured: " .. #log)
    for i = math.max(1, #log - 4), #log do add("  " .. log[i]) end
    local text = table.concat(out, "\n")
    db.lastDiagnostics = out
    return text
end

-- Other addons that registered the same slash word (ForeverBuffs also uses /rb, and which one WoW picks can change from one
-- login to the next).
function ns.FindSlashCollisions(word)
    local out = {}
    for key, handler in pairs(SlashCmdList or {}) do
        if type(handler) == "function" and not tostring(key):find("^REDBOOK") then
            for i = 1, 20 do
                local alias = _G["SLASH_" .. tostring(key) .. i]
                if type(alias) == "string" and alias:lower() == word then out[#out + 1] = tostring(key) end
            end
        end
    end
    return out
end

SLASH_REDBOOKDIAG1 = "/rbdiag"
SlashCmdList["REDBOOKDIAG"] = function(msg)
    local arg = strtrim(tostring(msg or "")):lower()
    if arg == "clear" then
        ns.InitDB()
        RedBookDB.errorLog = {}
        print("|cffe5b84b[Red Book]|r Error log cleared.")
        return
    end
    local text = ns.BuildDiagnostics()
    if ns.ShowCopyTextFrame then ns.ShowCopyTextFrame(text, "Red Book diagnostics - Ctrl+C to copy and send") else print(text) end
end

-- Tell the guild which build this is a little after login, and when someone asks for a sync.
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(self, event, isInitialLogin)
    InstallErrorCapture()
    if not isInitialLogin then return end
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    if C_Timer and C_Timer.After then
        C_Timer.After(20, function() ns.BroadcastVersion() end)
        C_Timer.After(12, function()
            local clash = ns.FindSlashCollisions("/rb")
            if #clash > 0 and RedBookDB and not RedBookDB.slashNoticeShown then
                RedBookDB.slashNoticeShown = true
                print("|cffe5b84b[The Red Book]|r Another addon (" .. table.concat(clash, ", ") .. ") also answers /rb, so /rb may open that instead. Use |cffe5b84b/redbook|r to open the book (or click the round button).")
            end
        end)
    end
end)
