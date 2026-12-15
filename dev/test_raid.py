import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
src = open(os.path.join(D, "RedBook_Raid.lua"), "rb").read().decode("latin-1")

lua.execute(r'''
ns = { Palette = {}, SYNC_PREFIX = "RB", RegisterForm = function() end }
sent = {}
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB() RedBookDB = RedBookDB or {} end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return strtrim(s) end
me = "Neos Trinity"
function ns.GetPlayerFullName() return me end
officers = { ["Neos Trinity"] = true }
function ns.IsOfficerName(n) return officers[ns.CleanName(n)] or false end
function ns.IsDKPOfficer() return officers[me] or false end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(d, s, n)
  local out, pos = {}, 1
  while true do
    if n and #out == n - 1 then out[#out+1] = s:sub(pos); break end
    local i = s:find(d, pos, true)
    if not i then out[#out+1] = s:sub(pos); break end
    out[#out+1] = s:sub(pos, i-1); pos = i + 1
  end
  return unpack(out)
end
StaticPopupDialogs = {}
SlashCmdList = {}
function GetServerTime() return os.time() end
date = os.date; time = os.time
function IsInGuild() return false end
GetNumGuildMembers = function() return 0 end
RedBookCharDB = {}
''')
chunk = lua.eval("loadstring")(src, "Raid")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('Raid', ns) end")(chunk)

lua.execute(r'''
local P = ns.ParseRaidDateTime
local function show(s) local t = P(s); print(s, "=>", t and os.date("%Y-%m-%d %H:%M", t) or "nil") end
for _, s in ipairs({"12/20 8pm","Dec 20 8:30pm","2027-01-05 20:00","12/20/2027 7 pm","20 Dec 9:15am","December 25","feb 30 8pm","fri 8pm","12/20 12am","1/5/27 noon"}) do show(s) end
print(ns.FormatRaidDate(P("12/05 8pm")))

-- sync flow
RedBookDB = { raidEvents = {} }
local start = os.time() + 86400
ns.OnRaidSync("RAID_EVT", "Neos Trinity-Realm", "ev1", tostring(start), "2", "-|Neos Trinity|Karazhan|bring flasks")
assert(#RedBookDB.raidEvents == 1, "event created")
local ev = RedBookDB.raidEvents[1]
assert(ev.title == "Karazhan" and ev.maxSize == 2)
-- non-officer cannot create
ns.OnRaidSync("RAID_EVT", "Rando-Realm", "ev2", tostring(start), "2", "-|x|Bad|n")
assert(#RedBookDB.raidEvents == 1, "non officer rejected")
-- RSVPs: waitlist at max 2
local t = os.time()
ns.OnRaidSync("RAID_RSVP", "A-R", "ev1", "YES", "Tank", "A|" .. t)
ns.OnRaidSync("RAID_RSVP", "B-R", "ev1", "YES", "DPS", "B|" .. (t+1))
ns.OnRaidSync("RAID_RSVP", "C-R", "ev1", "YES", "DPS", "C|" .. (t+2))
ns.OnRaidSync("RAID_RSVP", "D-R", "ev1", "MAYBE", "", "D|" .. t)
ns.OnRaidSync("RAID_RSVP", "E-R", "ev1", "NO", "", "E|" .. t)
-- spoof attempt: Rando sets A's rsvp -> applied to Rando instead
ns.OnRaidSync("RAID_RSVP", "Rando-R", "ev1", "NO", "", "A|" .. (t+50))
assert(ev.signups.A.s == "YES", "spoof blocked")
assert(ev.signups.Rando.s == "NO")
-- older ts ignored
ns.OnRaidSync("RAID_RSVP", "A-R", "ev1", "NO", "", "A|" .. (t-100))
assert(ev.signups.A.s == "YES", "stale ignored")
-- attendance
ns.OnRaidSync("RAID_ATT", "Neos Trinity-R", "ev1", "1", "A,B,Walkin")
assert(ev.attended.Walkin and ev.attendanceAt)
ns.OnRaidSync("RAID_ATT", "Neos Trinity-R", "ev1", "0", "Zed")
assert(ev.attended.Zed and ev.attended.A)

-- legacy migration
RedBookDB.raidEvent = { title = "Old", date = "Dec 30 8pm", signups = { Bob = "Tank", Sue = "Absent", Jo = "Tentative" } }
local evs = ns.GetNextRaidSummary()
assert(RedBookDB.raidEvent == nil)
local old
for _, e in ipairs(RedBookDB.raidEvents) do if e.title == "Old" then old = e end end
assert(old and old.signups.Bob.s == "YES" and old.signups.Bob.role == "Tank" and old.signups.Sue.s == "NO" and old.signups.Jo.s == "MAYBE")

print("next:", ns.GetNextRaidSummary())
print("sent msgs:", #sent)
-- delete
ns.OnRaidSync("RAID_DEL", "Neos Trinity-R", "ev1")
for _, e in ipairs(RedBookDB.raidEvents) do assert(e.id ~= "ev1") end
print("ALL OK")
''')
