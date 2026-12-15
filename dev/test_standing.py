from wow_stubs import new_runtime, load_addon_file

lua = new_runtime()
lua.execute(r'''
function ns.CleanName(raw) local s = tostring(raw or ""); return (s:match("^([^%-]+)") or s) end
ns.GetPlayerFullName = function() return "Neos" end
officer = true
ns.IsOfficer = function() return officer end
sent, said = {}, {}
function IsInGuild() return true end
C_Timer.After = function(_, fn) fn() end
C_ChatInfo = { SendAddonMessage = function(prefix, msg, dist) sent[#sent + 1] = { msg = msg, dist = dist } end }
ns.SYNC_PREFIX = "REDBOOK_SYNC"
function print(...) said[#said + 1] = table.concat({...}, " ") end
function strsplit(sep, str, n)
    local out, pos = {}, 1
    while (not n) or #out < n - 1 do
        local i = str:find(sep, pos, true)
        if not i then break end
        out[#out + 1] = str:sub(pos, i - 1); pos = i + 1
    end
    out[#out + 1] = str:sub(pos)
    return unpack(out)
end
time = os.time; date = os.date
ns.InitDB()
marks = {}
ns.ListMemberMarks = function() return marks end
''')
load_addon_file(lua, "RedBook_Standing.lua")
lua.execute(r'''
local S = ns.Standing
local DAY = 86400

-- everything private goes out on the OFFICER channel
local ban = S.Ban("Griefer-Realm", "Scammed a member", 0, "Altone, Alttwo")
assert(ban and ban.expires == 0 and #sent == 1 and sent[1].dist == "OFFICER" and sent[1].msg:find("^STAND_BAN|Griefer|0|"))
assert(S.IsBanned("griefer") == ban and S.IsBanned("ALTTWO") == ban, "bans cover listed alts, any capitalization")
assert(S.IsBanned("Innocent") == nil)
local temp = S.Ban("Loudmouth", "Spam", 7)
assert(temp.expires > time() and S.IsBanned("Loudmouth") == temp)
temp.expires = time() - 10
assert(S.IsBanned("Loudmouth") == nil, "timed bans expire")
assert(#S.ListBans() == 1 and #S.ListBans(true) == 2)
assert(S.Lift("Griefer") and S.IsBanned("Griefer") == nil and S.IsBanned("Altone") == nil)
assert(sent[#sent].msg:find("|%-1|"), "the lift is sent as a tombstone")
officer = false
assert(select(2, S.Ban("X", "y")):find("officers") and S.Lift("Loudmouth") == false)
officer = true

-- discipline and escalation
assert(S.NextStep("Pat") == "Verbal warning")
assert(select(2, S.AddAction("Pat", "VERBAL", "")):find("why"), "a reason is required")
assert(select(2, S.AddAction("Pat", "SUSPEND", "Ninja looted")):find("days"))
local a1 = S.AddAction("Pat", "VERBAL", "Rude in chat")
assert(S.ActiveStrikes("pat") == 1 and S.NextStep("Pat") == "Written warning")
local a2 = S.AddAction("Pat", "NOTE", "Apologised")
assert(S.ActiveStrikes("Pat") == 1, "notes are not strikes")
local a3 = S.AddAction("Pat", "WRITTEN", "Again")
assert(S.NextStep("Pat") == "Suspension")
local a4 = S.AddAction("Pat", "SUSPEND", "Ninja looted", 3)
assert(S.IsSuspended("Pat") == a4 and S.NextStep("Pat"):find("removal"))
assert(S.ResolveAction(a4, true) and S.IsSuspended("Pat") == nil and S.ActiveStrikes("Pat") == 2)
a1.stamp = time() - 100 * DAY
assert(S.ActiveStrikes("Pat") == 1, "strikes age out after 90 days")
assert(#S.ListActions("Pat") == 4 and #S.ListActions() == 4)

-- trials
local trial = S.StartTrial("Sherry", 14, "Mage, friendly")
assert(trial and S.TrialDay(trial) == 1 and S.TrialDaysLeft(trial) == 14 and #S.TrialsDue() == 0)
trial.start = time() - 12 * DAY
assert(#S.TrialsDue() == 1 and S.TrialDaysLeft(trial) == 2)
assert(S.SetTrial("Sherry", "EXTEND", 7) and trial.days == 21 and #S.TrialsDue() == 0)
assert(S.SetTrial("Sherry", "PASSED") and trial.status == "PASSED" and #S.ListTrials(true) == 0 and #S.ListTrials() == 1)
assert(not S.StartTrial("Bob", 200) and select(2, S.StartTrial("Bob", 200)):find("1 to 90"))

-- standing line (officers' member page)
S.StartTrial("Ben", 14, "")
S.Ban("Ben", "Test", 0)
local line = S.StandingLine("Ben")
assert(line:find("Banned: Test") and line:find("Trial day 1 of 14"), line)
assert(S.StandingLine("Nobody") == nil)

-- incoming sync: officer channel only, newest revision wins
sent = {}
local before = #S.ListBans(true)
ns.OnStandingSync("STAND_BAN|Hacker|0|50|a1|Botting", "Boss-Realm", "GUILD")
assert(S.IsBanned("Hacker") == nil, "guild-channel copies are ignored")
ns.OnStandingSync("STAND_BAN|Hacker|0|50|a1|Botting", "Boss-Realm", "OFFICER")
assert(S.IsBanned("Hacker") and S.IsBanned("a1"))
ns.OnStandingSync("STAND_BAN|Hacker|-1|40|a1|old", "Boss-Realm", "OFFICER")
assert(S.IsBanned("Hacker"), "an older revision does not undo it")
ns.OnStandingSync("STAND_BAN|Hacker|-1|60|a1|Botting", "Boss-Realm", "OFFICER")
assert(S.IsBanned("Hacker") == nil, "a newer lift wins")
ns.OnStandingSync("STAND_BAN|Self|0|50||x", "Neos-Realm", "OFFICER")
assert(S.IsBanned("Self") == nil, "own echo ignored")
ns.OnStandingSync("STAND_ACT|zz1|Pat|WRITTEN|0|" .. time() .. "|Late to raid", "Boss-Realm", "OFFICER")
ns.OnStandingSync("STAND_ACT|zz1|Pat|WRITTEN|0|" .. time() .. "|Late to raid", "Boss-Realm", "OFFICER")
assert(#S.ListActions("Pat") == 5, "duplicates ignored")
ns.OnStandingSync("STAND_ACT|zz2|Pat|BOGUS|0|1|x", "Boss-Realm", "OFFICER")
assert(#S.ListActions("Pat") == 5)
ns.OnStandingSync("STAND_ACTR|zz1|1|" .. (time() + 5), "Boss-Realm", "OFFICER")
local synced
for _, r in ipairs(S.ListActions("Pat")) do if r.id == "zz1" then synced = r end end
assert(synced.resolved == true)
ns.OnStandingSync("STAND_TRIAL|Zed|" .. time() .. "|14|ACTIVE|10|Rogue", "Boss-Realm", "OFFICER")
assert(S.StandingLine("Zed"):find("Trial day 1"))
ns.OnStandingSync("STAND_TRIAL|Zed|" .. time() .. "|14|FAILED|20|Rogue", "Boss-Realm", "OFFICER")
assert(S.StandingLine("Zed") == nil)
assert(#sent == 0, "receiving never re-sends")

-- importing the old local marks, once
marks = { { name = "Troll", tag = "NOINVITE", note = "ninja", by = "Boss", ts = 100 },
    { name = "Newbie", tag = "TRIAL", note = "", by = "Boss", ts = time() },
    { name = "Pat", tag = "WARN", note = "Rude", by = "Boss", ts = 50 } }
local counts = S.ImportMarks()
assert(counts.bans == 1 and counts.trials == 1 and counts.warnings == 1)
counts = S.ImportMarks()
assert(counts.bans == 0 and counts.trials == 0 and counts.warnings == 0, "second import adds nothing")
assert(S.IsBanned("Troll").reason == "ninja")

-- alerts
said = {}
S.OnMemberJoined("Troll")
assert(said[1]:find("on the ban list") and said[1]:find("ninja"))
said = {}
S.OnMemberJoined("Friend")
assert(#said == 0)
RedBookDB.standingJoinAlert = false
S.OnMemberJoined("Troll")
assert(#said == 0)
said = {}
local due = S.StartTrial("Late", 3, "")
due.start = time() - 5 * DAY
S.LoginReminders()
assert(said[1]:find("Late") and said[1]:find("ended") and said[1]:find("decision"), said[1])
RedBookDB.standingReminders = false
said = {}
S.LoginReminders()
assert(#said == 0)

-- officer broadcast goes out on the officer channel
sent = {}
S.Broadcast()
assert(#sent > 5)
for _, s in ipairs(sent) do assert(s.dist == "OFFICER") end
print = nil
''')
import builtins
builtins.print("STANDING OK")
