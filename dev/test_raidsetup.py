import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = {}, SYNC_PREFIX = "RB" }
function ns.InitDB() RedBookDB = rawget(_G, "RedBookDB") or {} end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
time = os.time
function IsInGuild() return true end
roster = {}
function GetNumGuildMembers() return #roster end
function GetGuildRosterInfo(i) local r = roster[i]; return r[1], "R", 1, 60, "", "", "", "", r[3], "", r[2] end
local W = {}
W.__index = function(t, k)
    if type(k) == "string" and k:sub(1, 1) == "_" then return nil end
    if k == "GetWidth" or k == "GetHeight" then return function() return 100 end end
    if k == "GetText" then return function(self) return self._text or "" end end
    if k == "SetText" then return function(self, v) self._text = v end end
    if k == "SetScript" then return function(self, n, fn) self._s = self._s or {}; self._s[n] = fn end end
    return function(self) return self end
end
function NW() return setmetatable({}, W) end
CreateFrame = function() return NW() end
ns.Form = { StyleInput = function() end }
ns.CreateCard = function() local c = NW(); c.title = NW(); return c end
ns.CreatePillButton = function() local c = NW(); c.txt = NW(); return c end
ns.MakeFlatBtn = function() local c = NW(); c.txt = NW(); return c end
ns.MakeFlatBox = function() return NW() end
ns.StyleScrollFrame = function() end
ns.AddEditHint = function() end
ns.SetSectionTitle = function() end
ns.ApplySubpanelGeometry = function() end
ns.RaidEventDateText = function() return "Dec 20, 8:00 PM" end
function print(...) log = (log or "") .. table.concat({...}, " ") .. "\n" end
''')
src = open(os.path.join(D, "RedBook_RaidSetup.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "RaidSetup")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
local RS = ns.RS
ns.InitDB()
local plan = RS.Get(); assert(plan.size == 10)
-- roles
assert(RS.NormalizeRole("Tank") == "Tank" and RS.NormalizeRole("healer") == "Healer" and RS.NormalizeRole("??") == "DPS")
assert(RS.DefaultRole("PRIEST") == "Healer" and RS.DefaultRole("MAGE") == "DPS")
-- place, move and swap
assert(RS.Place(1, 1, { name = "Ann", classFile = "WARRIOR", role = "Tank" }))
assert(RS.Place(1, 2, { name = "Bob", classFile = "PRIEST" }))
assert(plan.groups[1][2].role == "Healer")
RS.Place(2, 1, { name = "Ann", classFile = "WARRIOR", role = "Tank" })
assert(plan.groups[1][1] == nil and plan.groups[2][1].name == "Ann", "move")
RS.Place(2, 1, { name = "Bob", classFile = "PRIEST", role = "Healer" })
assert(plan.groups[2][1].name == "Bob" and plan.groups[1][2].name == "Ann", "swap puts the displaced member in the old slot")
assert(RS.Find("ann") == 1 and select(2, RS.Find("ann")) == 2)
assert(not RS.Place(3, 1, { name = "X" }), "group 3 does not exist at size 10")
assert(not RS.Place(1, 6, { name = "X" }))
-- role cycle, remove, counts
RS.CycleRole(1, 2); assert(plan.groups[1][2].role == "Tank" or plan.groups[1][2].role == "Healer")
RS.Remove(1, 2); assert(plan.groups[1][2] == nil)
local counts = RS.Counts(); assert(counts.total == 1 and counts.Healer == 1)
-- size change drops groups that no longer exist
RS.SetSize(20); RS.Place(4, 5, { name = "Cy", classFile = "MAGE" }); assert(RS.Counts().total == 2)
RS.SetSize(10); assert(RS.Counts().total == 1)
-- auto-build: tanks together, a healer per group, extras reported
RS.SetSize(10)
local cands = {}
for i = 1, 2 do cands[#cands + 1] = { name = "T" .. i, classFile = "WARRIOR", role = "Tank" } end
for i = 1, 2 do cands[#cands + 1] = { name = "H" .. i, classFile = "PRIEST", role = "Healer" } end
for i = 1, 9 do cands[#cands + 1] = { name = "D" .. i, classFile = "MAGE", role = "DPS" } end
local placed, unplaced = RS.AutoBuild(cands)
assert(placed == 10 and unplaced == 3, placed .. "/" .. unplaced)
assert(plan.groups[1][1].name == "T1" and plan.groups[1][2].name == "T2")
local function healersIn(g) local n = 0; for s = 1, 5 do if plan.groups[g][s] and plan.groups[g][s].role == "Healer" then n = n + 1 end end return n end
assert(healersIn(1) == 1 and healersIn(2) == 1, "one healer per group")
local c = RS.Counts(); assert(c.total == 10 and c.Tank == 2 and c.Healer == 2 and c.DPS == 6)
local tt, ht = RS.Targets(); assert(tt == 2 and ht == 2)
-- event candidates: YES before MAYBE, NO ignored, roles and classes resolved
local event = { id = "e1", title = "MC", start = os.time() + 3600, signups = {
    Zed = { s = "MAYBE", role = "Tank", ts = 1 }, Amy = { s = "YES", role = "Healer", ts = 5 },
    Ben = { s = "YES", ts = 2 }, Nope = { s = "NO", ts = 1 } } }
local list = RS.EventCandidates(event, { amy = "PRIEST", ben = "MAGE" })
assert(#list == 3 and list[1].name == "Ben" and list[2].name == "Amy" and list[3].name == "Zed", list[1].name)
assert(list[2].role == "Healer" and list[1].role == "DPS" and list[3].role == "Tank" and list[2].classFile == "PRIEST")
RedBookDB.raidEvents = { event, { id = "old", start = os.time() - 99999, signups = {} } }
assert(#RS.UpcomingEvents() == 1)
-- view smoke: renders, filters, clicking pool and slots works
roster = { { "Amy", "PRIEST", true }, { "Ben", "MAGE", true }, { "Cat", "ROGUE", false } }
local f = {}
ns.ShowRaidSetup(f)
assert(f.raidSetupPanel)
ns.rsFilter.signed = true; ns.RefreshRaidSetup(f)
ns.rsFilter.signed = false; ns.rsFilter.online = true; ns.rsFilter.search = "a"; ns.RefreshRaidSetup(f)
local pool = f.raidSetupPanel.pool
assert(pool.rows[1] and pool.rows[1]._s.OnClick)
pool.rows[1]._s.OnClick()
assert(ns.rsArmed and ns.rsArmed.name == "Amy")
local box = f.raidSetupPanel.board.boxes[1]
box.slots[3]._s.OnClick(nil, "LeftButton")
assert(plan.groups[1][3] and plan.groups[1][3].name == "Amy" and ns.rsArmed == nil)
box.slots[3]._s.OnClick(nil, "RightButton")
assert(plan.groups[1][3] == nil)
f.raidSetupPanel.board.build._s.OnClick()
assert(log:find("placed 3 from signups for MC", 1, true), log)
print("RAIDSETUP OK")
''')
print("RAIDSETUP OK")
