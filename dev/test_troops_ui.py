import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = {}, SYNC_PREFIX = "RB" }
sent = {}
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB() RedBookDB = rawget(_G, "RedBookDB") or {} end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
time = os.time
function ns.GetPlayerFullName() return "Neos Trinity" end
function print(...) end
local W = {}
W.__index = function(t, k)
    if type(k) == "string" and k:sub(1, 1) == "_" then return nil end
    if k == "GetWidth" or k == "GetHeight" then return function() return 100 end end
    if k == "GetText" then return function(self) return self._text or "" end end
    if k == "SetText" then return function(self, v) self._text = v end end
    if k == "SetScript" then return function(self, n, fn) self._s = self._s or {}; self._s[n] = fn end end
    return function(self) return self end
end
Wd = W
function NW() return setmetatable({}, W) end
CreateFrame = function() return NW() end
ns.Form = { StyleInput = function() end, CreateIconHolder = function() return NW() end }
ns.CreateCard = function() local c = NW(); c.title = NW(); return c end
ns.CreatePillButton = function() local c = NW(); c.txt = NW(); return c end
ns.CreateIconTab = function() local c = NW(); c.txt = NW(); return c end
ns.MakeFlatBtn = function() local c = NW(); c.txt = NW(); return c end
ns.AttachSecureMacro = function() end
ns.MakeFlatBox = function() return NW() end
ns.StyleScrollFrame = function() end
ns.AddEditHint = function() end
ns.SetSectionTitle = function() end
ns.ApplySubpanelGeometry = function() end
setupCalls = 0
ns.RenderCallToArmsTab = function() setupCalls = setupCalls + 1; assert(ns.subpanelTopInset == 44) end
function strsplit(delim, s, limit)
    local out, pos = {}, 1
    while true do
        if limit and #out == limit - 1 then out[#out + 1] = s:sub(pos); break end
        local i = s:find(delim, pos, true)
        if not i then out[#out + 1] = s:sub(pos); break end
        out[#out + 1] = s:sub(pos, i - 1); pos = i + 1
    end
    return unpack(out)
end
''')
src = open(os.path.join(D, "RedBook_Troops.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Troops")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
local f = { sidebar = NW() }
f.RefreshPages = function() end
f.IsShown = function() return true end
ns.mainPage, ns.currentFilter = "CAMP_FIRE", "CALLS"
ns.bookFrame = f
-- setup view delegates to the existing tool with the inset, then resets it
ns.troopView = "CALLS"
ns.RenderTroopDeploymentTab(f)
assert(setupCalls == 1 and ns.subpanelTopInset == 0)
-- finder view: empty, then with a listing, a request on mine, and a filter
ns.troopView = "FINDER"
ns.RenderTroopDeploymentTab(f)
assert(f.finderPanel and ns.subpanelTopInset == 0)
ns.PostFinderListing("RAID", "LFM", { "Tank" }, "MC run", "bring flasks")
ns.OnFinderSync("FIND_POST|bob-1|DUNGEON|LFG|DPS|" .. os.time() .. "|Stockade|hi", "Bob-Realm")
local mine
for id, l in pairs(RedBookDB.finderListings) do if l.leader == "Neos Trinity" then mine = id end end
ns.OnFinderSync("FIND_REQ|" .. mine, "Eve-Realm")
ns.RenderTroopDeploymentTab(f)
ns.finderFilter.kind = "RAID"; ns.finderFilter.mode = "LFG"
ns.RenderTroopDeploymentTab(f)
-- a render error still resets the inset
ns.finderFilter = nil
ns.troopView = "FINDER"
local ok = pcall(ns.RenderTroopDeploymentTab, f)
assert(not ok and ns.subpanelTopInset == 0)
print("TROOPS UI OK")
''')
print("TROOPS UI OK")
