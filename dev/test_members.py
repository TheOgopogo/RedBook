import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = { border = {r=0,g=0,b=0}, gold = {r=1,g=1,b=1} }, SYNC_PREFIX = "RB" }
sent = {}
function ns.RegisterForm() end
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB() RedBookDB = RedBookDB or {}; RedBookCharDB = RedBookCharDB or {} end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
date = os.date; time = os.time
function IsInGuild() return true end
roster = { {"Aaa-R","Rank1",1,60,"Mage"}, {"Bbb-R","Rank2",2,50,"Priest"}, {"Ccc-R","Rank2",2,40,"Rogue"}, {"Ddd-R","Rank2",2,30,"Druid"} }
function GetNumGuildMembers() return #roster end
function GetGuildRosterInfo(i) local r = roster[i]; if r then return r[1], r[2], r[3], r[4], r[5] end end
officers = { Aaa = true }
function ns.IsOfficerName(n) return officers[ns.CleanName(n)] or false end
imOfficer = true
function ns.IsOfficer() return imOfficer end
me = "Aaa"
function ns.GetPlayerFullName() return me end
StaticPopupDialogs = {}; SlashCmdList = {}
function print(...) log = (log or "") .. table.concat({...}, " ") .. "\n" end
local stub = setmetatable({}, {__index = function(t, k) return function() return t end end})
function CreateFrame() return stub end
C_Timer = { After = function(_, f) end }
entries = {}
function ns.AddEntry(...) entries[#entries+1] = {...} end
''')
src = open(os.path.join(D, "RedBook_Members.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Members")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
-- birthday parsing
assert(ns.ParseBirthday("12/25") == "12-25")
assert(ns.ParseBirthday("Dec 25") == "12-25")
assert(ns.ParseBirthday("25 december") == "12-25")
assert(ns.ParseBirthday("2-29") == "02-29")
assert(ns.ParseBirthday("2/30") == nil and ns.ParseBirthday("13/1") == nil and ns.ParseBirthday("hello") == nil)
assert(ns.FormatBirthday("12-25") == "Dec 25")
-- birthdays: officer may set anyone, a non-officer only themselves
local now = os.time({year=2026, month=12, day=12, hour=12})
ns.InitDB()
assert(ns.SetBirthday("Aaa", "12-12"))
assert(ns.SetBirthday("bbb", "01-05"))
imOfficer = false; me = "Bbb"; officers = {}
assert(ns.SetBirthday("Bbb", "01-06"))
assert(ns.SetBirthday("Ccc", "02-02") == false)
imOfficer = true; me = "Aaa"; officers = { Aaa = true }
assert(RedBookDB.birthdays.Bbb == "01-06")
local up = ns.GetUpcomingBirthdays(now)
assert(up[1].name == "Aaa" and up[1].days == 0, up[1].name .. tostring(up[1].days))
assert(up[2].name == "Bbb" and up[2].days == 25, tostring(up[2].days))   -- Dec 12 -> Jan 6
-- sync auth
ns.OnBirthdaySync("Ccc-R", "Ccc", "03-03"); assert(RedBookDB.birthdays.Ccc == "03-03")
ns.OnBirthdaySync("Ccc-R", "Ddd", "04-04"); assert(RedBookDB.birthdays.Ddd == nil, "non-officer cannot set others")
ns.OnBirthdaySync("Aaa-R", "Ddd", "04-04"); assert(RedBookDB.birthdays.Ddd == "04-04")
ns.OnBirthdaySync("Ccc-R", "Ccc", "-"); assert(RedBookDB.birthdays.Ccc == nil)
ns.OnBirthdaySync("Ccc-R", "Ccc", "99-99"); assert(RedBookDB.birthdays.Ccc == nil)
-- marks
assert(ns.SetMemberMark("ccc", "TRIAL", "new recruit"))
assert(ns.ListMemberMarks()[1].name == "Ccc")
assert(ns.SetMemberMark("Nobody", "TRIAL", "") == false)
assert(ns.SetMemberMark("Ccc", "BOGUS", "") == false)
imOfficer = false; assert(ns.SetMemberMark("Bbb", "WARN", "") == false); imOfficer = true
assert(ns.TrialDay({ ts = os.time() - 3 * 86400 }) == 4)
ns.ClearMemberMark("Ccc", "TRIAL"); assert(#ns.ListMemberMarks() == 0 and RedBookDB.memberMarks.Ccc == nil)
-- departures: first scan only snapshots
ns.ScanRosterDepartures(); assert(next(RedBookDB.formerMembers) == nil)
table.remove(roster, 3)  -- Ccc leaves
ns.ScanRosterDepartures()
assert(RedBookDB.formerMembers.Ccc and RedBookDB.formerMembers.Ccc.level == 40 and RedBookDB.formerMembers.Ccc.rank == "Rank2")
assert(#ns.ListFormerMembers() == 1)
-- partial roster load (<70%) does not mark anyone
local saved = roster; roster = { saved[1] }
ns.ScanRosterDepartures(); assert(RedBookDB.formerMembers.Bbb == nil)
roster = saved
-- hidden offline members never flag departures
GetGuildRosterShowOffline = function() return false end
roster = { saved[1], saved[2] }; ns.ScanRosterDepartures(); assert(RedBookDB.formerMembers.Ddd == nil)
GetGuildRosterShowOffline = nil; roster = saved
-- returning member is cleared
roster = { saved[1], saved[2], {"Ccc-R","Rank2",2,41,"Rogue"}, saved[3] }
ns.ScanRosterDepartures(); assert(RedBookDB.formerMembers.Ccc == nil)
ns.ForgetFormerMember("Zzz")
print("MEMBERS OK")''')
print(lua.eval('log'))

