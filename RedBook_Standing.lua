local addonName, ns = ...

-- Standing: the officers' private records. Ban list (do not invite), discipline (notes, warnings, suspensions) and trials.
-- Everything syncs over the OFFICER addon channel only, so non-officers never receive it. Records carry a revision
-- (a timestamp); the newest revision wins, and a lifted ban stays as a tombstone so the lift reaches every officer.
-- The views are in RedBook_StandingUI.lua.

local S = {}
ns.Standing = S

local DAY = 86400
S.TRIAL_DAYS = 14
S.STRIKE_DAYS = 90
S.LEVELS = {
    { key = "NOTE", label = "Note", color = "|cffaaa38f" },
    { key = "VERBAL", label = "Verbal warning", color = "|cffffa030" },
    { key = "WRITTEN", label = "Written warning", color = "|cffff7733" },
    { key = "SUSPEND", label = "Suspension", color = "|cffff4444" },
}
local LEVEL_BY_KEY, LEVEL_INDEX = {}, {}
for i, level in ipairs(S.LEVELS) do LEVEL_BY_KEY[level.key] = level; LEVEL_INDEX[level.key] = i end
S.LEVEL_BY_KEY = LEVEL_BY_KEY

local function Say(text) print("|cffd9383a[The Red Book]|r " .. text) end
local function Clean(text) return (strtrim(tostring(text or "")):gsub("|", "-"):gsub("[\r\n]+", " ")) end
local function Me() return ns.CleanName(ns.GetPlayerFullName()) end
local function IsOfficer() return ns.IsOfficer and ns.IsOfficer() and true or false
end
local function Key(name) return ns.CleanName(name):lower() end
local function NewId() return string.format("%x%03x", time(), math.random(0, 4095)) end

local function DB()
    ns.InitDB()
    local s = RedBookDB.standing
    if not s then s = {}; RedBookDB.standing = s end
    s.bans = s.bans or {}
    s.actions = s.actions or {}
    s.trials = s.trials or {}
    return s
end

-- ---------------------------------------------------------------------------
-- Officer channel (throttled like the guild queue)
-- ---------------------------------------------------------------------------
local queue, busy = {}, false
function ns.QueueOfficerSync(payload)
    if not (IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    queue[#queue + 1] = tostring(payload or "")
    if busy then return true end
    busy = true
    local function pump()
        local nextPayload = table.remove(queue, 1)
        if not nextPayload then busy = false; return end
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, nextPayload, "OFFICER")
        if C_Timer and C_Timer.After then C_Timer.After(0.2, pump) else pump() end
    end
    pump()
    return true
end
local function Send(payload) if ns.QueueOfficerSync then ns.QueueOfficerSync(payload) end end

local function Refresh() if ns.RefreshStandingView then ns.RefreshStandingView() end end

-- ---------------------------------------------------------------------------
-- Ban list
-- ---------------------------------------------------------------------------
local function SendBan(rec)
    Send(string.format("STAND_BAN|%s|%d|%d|%s|%s", rec.name, rec.expires or 0, rec.rev or 0, rec.alts or "", rec.reason or ""))
end

function S.Ban(name, reason, days, alts)
    if not IsOfficer() then return nil, "Only officers can manage the ban list." end
    name = ns.CleanName(name)
    if name == "" then return nil, "Enter a character name." end
    days = tonumber(days) or 0
    local now = time()
    local rec = { name = name, reason = Clean(reason):sub(1, 100), by = Me(), stamp = now, expires = days > 0 and (now + math.floor(days) * DAY) or 0,
        alts = Clean(alts):sub(1, 60), rev = now }
    DB().bans[Key(name)] = rec
    SendBan(rec)
    Refresh()
    return rec
end

function S.Lift(name)
    if not IsOfficer() then return false end
    local rec = DB().bans[Key(name)]
    if not rec or rec.expires == -1 then return false end
    rec.expires = -1
    rec.rev = math.max(time(), (rec.rev or 0) + 1)
    SendBan(rec)
    Refresh()
    return true
end

local function BanActive(rec, now)
    return rec.expires == 0 or (rec.expires or 0) > (now or time())
end

-- The active ban covering a character, matching the name itself or one of the listed alts.
function S.IsBanned(name)
    local wanted = Key(name)
    if wanted == "" then return nil end
    local bans, now = DB().bans, time()
    local direct = bans[wanted]
    if direct and BanActive(direct, now) then return direct end
    for _, rec in pairs(bans) do
        if BanActive(rec, now) and rec.alts and rec.alts ~= "" then
            for alt in rec.alts:gmatch("[^,%s]+") do
                if alt:lower() == wanted then return rec end
            end
        end
    end
end

function S.ListBans(includeLifted)
    local out, now = {}, time()
    for _, rec in pairs(DB().bans) do
        local active = BanActive(rec, now)
        if active or (includeLifted and true) then out[#out + 1] = rec end
    end
    table.sort(out, function(a, b) return (a.stamp or 0) > (b.stamp or 0) end)
    return out
end

-- ---------------------------------------------------------------------------
-- Discipline
-- ---------------------------------------------------------------------------
local function SendAction(rec)
    Send(string.format("STAND_ACT|%s|%s|%s|%d|%d|%s", rec.id, rec.name, rec.level, rec.untilStamp or 0, rec.stamp or 0, rec.reason or ""))
end

function S.AddAction(name, level, reason, days)
    if not IsOfficer() then return nil, "Only officers can record discipline." end
    name = ns.CleanName(name)
    if name == "" then return nil, "Enter a character name." end
    if not LEVEL_BY_KEY[level] then return nil, "Choose note, verbal, written or suspension." end
    reason = Clean(reason):sub(1, 100)
    if reason == "" then return nil, "Say why, so the next officer understands." end
    local now = time()
    local untilStamp = 0
    if level == "SUSPEND" then
        days = math.floor(tonumber(days) or 0)
        if days < 1 then return nil, "A suspension needs a number of days." end
        untilStamp = now + days * DAY
    end
    local rec = { id = NewId(), name = name, level = level, reason = reason, by = Me(), stamp = now, untilStamp = untilStamp, resolved = false, rev = now }
    table.insert(DB().actions, 1, rec)
    SendAction(rec)
    Refresh()
    return rec
end

function S.ResolveAction(rec, resolved)
    if not IsOfficer() then return false end
    rec.resolved = resolved and true or false
    rec.rev = math.max(time(), (rec.rev or 0) + 1)
    Send(string.format("STAND_ACTR|%s|%d|%d", rec.id, rec.resolved and 1 or 0, rec.rev))
    Refresh()
    return true
end

function S.ListActions(name)
    local out, wanted = {}, name and Key(name) or nil
    for _, rec in ipairs(DB().actions) do
        if not wanted or Key(rec.name) == wanted then out[#out + 1] = rec end
    end
    return out
end

-- Unresolved warnings and suspensions in the last 90 days (notes do not count).
function S.ActiveStrikes(name)
    local count, since = 0, time() - S.STRIKE_DAYS * DAY
    for _, rec in ipairs(S.ListActions(name)) do
        if not rec.resolved and rec.level ~= "NOTE" and (rec.stamp or 0) >= since then count = count + 1 end
    end
    return count
end

-- A suggested next step, so officers treat people consistently.
function S.NextStep(name)
    local strikes = S.ActiveStrikes(name)
    if strikes == 0 then return "Verbal warning" end
    if strikes == 1 then return "Written warning" end
    if strikes == 2 then return "Suspension" end
    return "Consider removal from the guild"
end

function S.IsSuspended(name)
    local now = time()
    for _, rec in ipairs(S.ListActions(name)) do
        if rec.level == "SUSPEND" and not rec.resolved and (rec.untilStamp or 0) > now then return rec end
    end
end

-- ---------------------------------------------------------------------------
-- Trials
-- ---------------------------------------------------------------------------
local function SendTrial(rec)
    Send(string.format("STAND_TRIAL|%s|%d|%d|%s|%d|%s", rec.name, rec.start or 0, rec.days or S.TRIAL_DAYS, rec.status or "ACTIVE", rec.rev or 0, rec.note or ""))
end

function S.StartTrial(name, days, note)
    if not IsOfficer() then return nil, "Only officers can start a trial." end
    name = ns.CleanName(name)
    if name == "" then return nil, "Enter a character name." end
    days = math.floor(tonumber(days) or S.TRIAL_DAYS)
    if days < 1 or days > 90 then return nil, "A trial lasts 1 to 90 days." end
    local now = time()
    local rec = { name = name, start = now, days = days, status = "ACTIVE", note = Clean(note):sub(1, 100), by = Me(), rev = now }
    DB().trials[Key(name)] = rec
    SendTrial(rec)
    Refresh()
    return rec
end

-- status: "PASSED", "FAILED" or "EXTEND" (adds extraDays and stays active).
function S.SetTrial(name, status, extraDays)
    if not IsOfficer() then return false end
    local rec = DB().trials[Key(name)]
    if not rec then return false end
    if status == "EXTEND" then
        rec.days = (rec.days or S.TRIAL_DAYS) + math.max(1, math.floor(tonumber(extraDays) or 7))
        rec.status = "ACTIVE"
    elseif status == "PASSED" or status == "FAILED" then
        rec.status = status
    else
        return false
    end
    rec.rev = math.max(time(), (rec.rev or 0) + 1)
    SendTrial(rec)
    Refresh()
    return true
end

function S.TrialDay(rec, now)
    return math.floor(((now or time()) - (rec.start or 0)) / DAY) + 1
end

function S.TrialDaysLeft(rec, now)
    return (rec.days or S.TRIAL_DAYS) - S.TrialDay(rec, now) + 1
end

function S.ListTrials(activeOnly)
    local out = {}
    for _, rec in pairs(DB().trials) do
        if not activeOnly or rec.status == "ACTIVE" then out[#out + 1] = rec end
    end
    table.sort(out, function(a, b)
        if (a.status == "ACTIVE") ~= (b.status == "ACTIVE") then return a.status == "ACTIVE" end
        return (a.start or 0) > (b.start or 0)
    end)
    return out
end

-- Active trials with two days or fewer left (or overdue).
function S.TrialsDue(now)
    local out = {}
    for _, rec in ipairs(S.ListTrials(true)) do
        if S.TrialDaysLeft(rec, now) <= 2 then out[#out + 1] = rec end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- One line for the member detail page (officers only)
-- ---------------------------------------------------------------------------
function S.StandingLine(name)
    local parts = {}
    local ban = S.IsBanned(name)
    if ban then parts[#parts + 1] = "|cffff5555Banned: " .. tostring(ban.reason) .. "|r" end
    local suspended = S.IsSuspended(name)
    if suspended then parts[#parts + 1] = "|cffff4444Suspended until " .. date("%b %d", suspended.untilStamp) .. "|r" end
    local strikes = S.ActiveStrikes(name)
    if strikes > 0 then parts[#parts + 1] = "|cffffa030" .. strikes .. " active warning" .. (strikes == 1 and "" or "s") .. "|r" end
    local trial = DB().trials[Key(name)]
    if trial and trial.status == "ACTIVE" then
        parts[#parts + 1] = "|cff55bbffTrial day " .. S.TrialDay(trial) .. " of " .. (trial.days or S.TRIAL_DAYS) .. "|r"
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "  |  ")
end

-- ---------------------------------------------------------------------------
-- Imports from the older local-only marks
-- ---------------------------------------------------------------------------
function S.ImportMarks()
    local counts = { bans = 0, trials = 0, warnings = 0 }
    if not (IsOfficer() and ns.ListMemberMarks) then return counts end
    local db = DB()
    for _, mark in ipairs(ns.ListMemberMarks()) do
        local key = Key(mark.name)
        if mark.tag == "NOINVITE" and not db.bans[key] then
            local rec = { name = mark.name, reason = Clean(mark.note ~= "" and mark.note or "Marked do not invite"):sub(1, 100), by = mark.by ~= "" and mark.by or Me(),
                stamp = mark.ts > 0 and mark.ts or time(), expires = 0, alts = "", rev = time() }
            db.bans[key] = rec
            SendBan(rec)
            counts.bans = counts.bans + 1
        elseif mark.tag == "TRIAL" and not db.trials[key] then
            local rec = { name = mark.name, start = mark.ts > 0 and mark.ts or time(), days = S.TRIAL_DAYS, status = "ACTIVE", note = Clean(mark.note):sub(1, 100),
                by = mark.by ~= "" and mark.by or Me(), rev = time() }
            db.trials[key] = rec
            SendTrial(rec)
            counts.trials = counts.trials + 1
        elseif mark.tag == "WARN" then
            local exists
            for _, a in ipairs(db.actions) do if Key(a.name) == key and a.reason == Clean(mark.note):sub(1, 100) then exists = true end end
            if not exists then
                local rec = { id = NewId(), name = mark.name, level = "VERBAL", reason = Clean(mark.note ~= "" and mark.note or "Warning (imported mark)"):sub(1, 100),
                    by = mark.by ~= "" and mark.by or Me(), stamp = mark.ts > 0 and mark.ts or time(), untilStamp = 0, resolved = false, rev = time() }
                table.insert(db.actions, 1, rec)
                SendAction(rec)
                counts.warnings = counts.warnings + 1
            end
        end
    end
    Refresh()
    return counts
end

-- ---------------------------------------------------------------------------
-- Sync (OFFICER channel only)
-- ---------------------------------------------------------------------------
local function FindAction(id)
    for _, rec in ipairs(DB().actions) do if rec.id == id then return rec end end
end

function ns.OnStandingSync(msg, sender, dist)
    if dist ~= "OFFICER" then return end
    if ns.CleanName(sender) == Me() then return end
    local db = DB()
    local kind, a, b, c, d, e, f = strsplit("|", tostring(msg or ""), 7)
    if kind == "STAND_BAN" then
        -- a=name b=expires c=rev d=alts e=reason
        local name = ns.CleanName(a)
        if name == "" then return end
        local rev = tonumber(c) or 0
        local existing = db.bans[Key(name)]
        if existing and (existing.rev or 0) >= rev then return end
        db.bans[Key(name)] = { name = name, expires = tonumber(b) or 0, rev = rev, alts = Clean(d):sub(1, 60), reason = Clean(e):sub(1, 100),
            by = existing and existing.by or ns.CleanName(sender), stamp = existing and existing.stamp or time() }
    elseif kind == "STAND_ACT" then
        -- a=id b=name c=level d=until e=stamp f=reason
        if not a or a == "" or FindAction(a) or not LEVEL_BY_KEY[c or ""] then return end
        table.insert(db.actions, 1, { id = a, name = ns.CleanName(b), level = c, untilStamp = tonumber(d) or 0, stamp = tonumber(e) or time(),
            reason = Clean(f):sub(1, 100), by = ns.CleanName(sender), resolved = false, rev = tonumber(e) or 0 })
        table.sort(db.actions, function(x, y) return (x.stamp or 0) > (y.stamp or 0) end)
        while #db.actions > 300 do table.remove(db.actions) end
    elseif kind == "STAND_ACTR" then
        local rec = FindAction(a)
        local rev = tonumber(c) or 0
        if rec and rev > (rec.rev or 0) then rec.resolved = b == "1"; rec.rev = rev end
    elseif kind == "STAND_TRIAL" then
        -- a=name b=start c=days d=status e=rev f=note
        local name = ns.CleanName(a)
        local rev = tonumber(e) or 0
        local existing = db.trials[Key(name)]
        if name == "" or (existing and (existing.rev or 0) >= rev) then return end
        local status = (d == "PASSED" or d == "FAILED") and d or "ACTIVE"
        db.trials[Key(name)] = { name = name, start = tonumber(b) or time(), days = math.max(1, math.min(180, tonumber(c) or S.TRIAL_DAYS)), status = status,
            rev = rev, note = Clean(f):sub(1, 100), by = existing and existing.by or ns.CleanName(sender) }
    else
        return
    end
    Refresh()
end

function S.Broadcast()
    if not IsOfficer() then return end
    local db = DB()
    local n = 0
    for _, rec in pairs(db.bans) do if n < 120 then SendBan(rec); n = n + 1 end end
    for i = math.min(#db.actions, 60), 1, -1 do SendAction(db.actions[i]) end
    for _, rec in pairs(db.trials) do SendTrial(rec) end
end
ns.BroadcastStanding = S.Broadcast

-- ---------------------------------------------------------------------------
-- Alerts
-- ---------------------------------------------------------------------------
function S.Setting(key, default)
    ns.InitDB()
    local value = RedBookDB[key]
    if value == nil then return default end
    return value
end

function S.OnMemberJoined(name)
    if not IsOfficer() or not S.Setting("standingJoinAlert", true) then return end
    local ban = S.IsBanned(name)
    if ban then
        Say("|cffff5555" .. tostring(name) .. " just joined the guild but is on the ban list:|r " .. tostring(ban.reason) .. " (listed by " .. tostring(ban.by) .. ")")
    end
end

function S.LoginReminders()
    if not IsOfficer() or not S.Setting("standingReminders", true) then return end
    for _, rec in ipairs(S.TrialsDue()) do
        local left = S.TrialDaysLeft(rec)
        Say(rec.name .. "'s trial " .. (left < 0 and ("ended " .. (-left) .. " day" .. (left == -1 and "" or "s") .. " ago and needs a decision.")
            or (left == 0 and "ends today." or ("ends in " .. left .. " day" .. (left == 1 and "" or "s") .. "."))) .. " See Roster > Standing.")
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    if C_Timer and C_Timer.After then C_Timer.After(14, S.LoginReminders) end
end)

function ns.StandingLine(name)
    return S.StandingLine(name)
end
