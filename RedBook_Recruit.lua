local addonName, ns = ...

-- Recruitment, round 1: a click-only scanner for unguilded players, a guild finder ad with a cooldown, and a greeting whisper.
-- Nothing here runs on a timer: every /who, whisper, ad and invite starts from a click on a button. Guild invites are never sent
-- by calling GuildInvite: the view types /ginvite into the game's own chat box (ns.ShowSecureCommand). Views: RedBook_RecruitUI.lua.

local R = {}
ns.Recruit = R

R.SCAN_GAP = 6          -- seconds between two /who scans (the server throttles /who)
R.AD_GAP = 30           -- seconds between two guild ads, from the owner
R.AD_MAX = 200          -- characters in the template (the game allows 255 once the names are filled in)
R.CONTACT_DAYS = 14     -- a player we already whispered or invited is flagged for this long

R.DEFAULT_AD = "<{guild}> is recruiting! A friendly, drama-free guild for all levels. Whisper {me} for an invite."
R.DEFAULT_WHISPER = "Hi {name}! {guild} is a friendly, drama-free guild and we would love to have you. Would you like an invite?"

local DAY = 86400

local function Key(name) return ns.CleanName(name):lower() end

function R.Config()
    ns.InitDB()
    local db = RedBookDB.recruit
    if type(db) ~= "table" then db = {}; RedBookDB.recruit = db end
    if db.minLevel == nil then db.minLevel = 1 end
    if db.maxLevel == nil then db.maxLevel = 80 end
    if db.extra == nil then db.extra = "" end
    if not db.ad or db.ad == "" then db.ad = R.DEFAULT_AD end
    if not db.whisper or db.whisper == "" then db.whisper = R.DEFAULT_WHISPER end
    db.contacted = db.contacted or {}
    return db
end

function R.GuildName()
    local name = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    return (name and name ~= "") and name or "our guild"
end

-- {guild}, {me} and {name} in a template
function R.Expand(text, name)
    local me = ns.CleanName(ns.GetPlayerFullName())
    local out = tostring(text or "")
    out = out:gsub("{guild}", function() return R.GuildName() end)
    out = out:gsub("{me}", function() return me end)
    out = out:gsub("{name}", function() return ns.CleanName(name or "") end)
    return out
end

-- Any rank except the lowest (Baby Cahouna) may recruit. A rank that has not loaded yet is allowed; the server refuses a
-- real invite from a rank without the right anyway.
function R.CanInvite()
    if not (IsInGuild and IsInGuild()) then return false end
    local rankName, rankIndex = ns.GetGuildRank()
    local lower = ns.RankKey(rankName)
    if lower == "baby kahuna" then return false end
    local ranks = tonumber(GuildControlGetNumRanks and (GuildControlGetNumRanks() or 0)) or 0
    rankIndex = tonumber(rankIndex) or 99
    if rankIndex < 99 and ranks > 1 and rankIndex >= ranks - 1 then return false end
    return true
end

-- ---------------------------------------------------------------------------
-- Contacts: who we already whispered or invited (kept for two weeks so nobody is pestered twice)
-- ---------------------------------------------------------------------------
function R.Contact(name)
    local rec = R.Config().contacted[Key(name)]
    if rec and (time() - (rec.stamp or 0)) > R.CONTACT_DAYS * DAY then
        R.Config().contacted[Key(name)] = nil
        return nil
    end
    return rec
end

local function MarkContact(name, what)
    local rec = R.Config().contacted[Key(name)] or {}
    rec[what] = time()
    rec.stamp = time()
    R.Config().contacted[Key(name)] = rec
end

function R.MarkInvited(name) MarkContact(name, "invited") end

-- ---------------------------------------------------------------------------
-- Scanner
-- ---------------------------------------------------------------------------
R.results, R.total, R.scanning, R.lastScan, R.skipped = {}, 0, false, -100, {}

local function Now() return GetTime and GetTime() or time() end

function R.ScanWait()
    return math.max(0, math.ceil(R.lastScan + R.SCAN_GAP - Now()))
end

local function ReadWhoRow(i)
    local info = C_FriendList and C_FriendList.GetWhoInfo and C_FriendList.GetWhoInfo(i)
    if type(info) == "table" then
        return info.fullName, info.fullGuildName, info.level, info.raceStr, info.classStr, info.area, info.filename
    end
    if GetWhoInfo then return GetWhoInfo(i) end
end

local function ReadWho()
    local count = 0
    if C_FriendList and C_FriendList.GetNumWhoResults then count = C_FriendList.GetNumWhoResults()
    elseif GetNumWhoResults then count = GetNumWhoResults() end
    count = tonumber(count) or 0
    local me, out = Key(ns.GetPlayerFullName()), {}
    for i = 1, math.min(count, 50) do
        local name, guild, level, race, class, zone, classFile = ReadWhoRow(i)
        name = type(name) == "string" and ns.CleanName(name) or ""
        -- every row teaches the guild cache, so the right-click menu knows who is already guilded
        if name ~= "" and ns.NoteGuildName then ns.NoteGuildName(name, type(guild) == "string" and guild or "") end
        if name ~= "" and Key(name) ~= me and (guild == nil or guild == "") then
            out[#out + 1] = { name = name, level = tonumber(level) or 0, race = tostring(race or ""), class = tostring(class or ""),
                classFile = classFile, zone = tostring(zone or "") }
        end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    R.results, R.total = out, count
end

local function Changed() if ns.RefreshRecruitView then ns.RefreshRecruitView() end end

function R.Query()
    local cfg = R.Config()
    local query = string.format("%d-%d", cfg.minLevel, cfg.maxLevel)
    local extra = strtrim(tostring(cfg.extra or "")):gsub("|", "")
    if extra ~= "" then query = query .. " " .. extra end
    return query
end

-- Must be called from a click (the game only lets /who run from one).
function R.Scan()
    if not R.CanInvite() then return false, "Your rank cannot invite, so the scanner is off for you." end
    if R.scanning then return false, "A scan is already running." end
    local wait = R.ScanWait()
    if wait > 0 then return false, "Wait " .. wait .. "s before the next scan." end
    local send = (C_FriendList and C_FriendList.SendWho) or SendWho
    if not send then return false, "This client has no /who." end
    R.lastScan, R.scanning = Now(), true
    -- results come back as an event instead of a chat dump or the friends window
    if C_FriendList and C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, true) end
    if not pcall(send, R.Query()) then
        R.scanning = false
        return false, "The game refused the /who."
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(8, function()
            if R.scanning then R.scanning = false; Changed() end
        end)
    end
    Changed()
    return true
end

function R.Visible()
    local out = {}
    for _, rec in ipairs(R.results) do
        if not R.skipped[Key(rec.name)] then out[#out + 1] = rec end
    end
    return out
end

function R.Skip(name)
    R.skipped[Key(name)] = true
    Changed()
end

-- the ban list is an officer-only record, so only officers can see the warning
function R.BanOf(name)
    local S = ns.Standing
    return S and S.IsBanned and S.IsBanned(name) or nil
end

local frame = CreateFrame("Frame")
pcall(frame.RegisterEvent, frame, "WHO_LIST_UPDATE")
frame:SetScript("OnEvent", function()
    if not R.scanning then return end
    R.scanning = false
    pcall(ReadWho)
    if C_FriendList and C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, false) end
    Changed()
end)

-- ---------------------------------------------------------------------------
-- Whisper
-- ---------------------------------------------------------------------------
function R.Whisper(name)
    if not R.CanInvite() then return false, "Your rank cannot recruit." end
    local rec = R.Contact(name)
    if rec and rec.whispered then return false, ns.CleanName(name) .. " was already whispered." end
    local text = R.Expand(R.Config().whisper, name)
    if #text > 255 then return false, "The greeting is too long once the names are filled in." end
    if not SendChatMessage then return false, "This client cannot whisper." end
    local ok = pcall(SendChatMessage, text, "WHISPER", nil, ns.CleanName(name))
    if not ok then return false, "The whisper was refused." end
    MarkContact(name, "whispered")
    Changed()
    return true
end

-- ---------------------------------------------------------------------------
-- Guild finder ad
-- ---------------------------------------------------------------------------
function R.AdWait()
    local last = tonumber(R.Config().lastAd) or 0
    return math.max(0, math.ceil(last + R.AD_GAP - time()))
end

-- Public channels you are in: { { id, name } }. Names lose the zone ("General - Stormwind" -> "General").
function R.Channels()
    local out = {}
    if not GetChannelList then return out end
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local id, name = tonumber(list[i]), list[i + 1]
        if id and type(name) == "string" and name ~= "" then
            out[#out + 1] = { id = id, name = (name:match("^%s*([^-]-)%s*%-") or name):gsub("^%s+", ""):gsub("%s+$", "") }
        end
    end
    return out
end

function R.AdChannelName()
    local cfg = R.Config()
    if cfg.adChannel then return cfg.adChannel end
    local list = R.Channels()
    for _, channel in ipairs(list) do if channel.name == "General" then return "General" end end
    return list[1] and list[1].name or "General"
end

function R.CycleAdChannel()
    local list, cfg = R.Channels(), R.Config()
    if #list == 0 then return nil end
    local current, nextIndex = R.AdChannelName(), 1
    for i, channel in ipairs(list) do
        if channel.name == current then nextIndex = i % #list + 1; break end
    end
    cfg.adChannel = list[nextIndex].name
    return cfg.adChannel
end

function R.AdText() return R.Expand(R.Config().ad) end

-- Must be called from a click (the game only lets channel text out from one). One ad per R.AD_GAP seconds.
function R.PostAd()
    if not R.CanInvite() then return false, "Your rank cannot recruit." end
    local wait = R.AdWait()
    if wait > 0 then return false, "Wait " .. wait .. "s before the next ad." end
    local text = R.AdText()
    if text == "" then return false, "The ad is empty." end
    if #text > 255 then return false, "The ad is too long once the names are filled in (" .. #text .. " of 255)." end
    local wanted, id = R.AdChannelName()
    for _, channel in ipairs(R.Channels()) do
        if channel.name == wanted then id = channel.id; break end
    end
    if not id then return false, "You are not in the " .. wanted .. " channel. Join it, or pick another channel." end
    if not SendChatMessage or not pcall(SendChatMessage, text, "CHANNEL", nil, id) then return false, "The game refused the ad." end
    R.Config().lastAd = time()
    Changed()
    return true
end
