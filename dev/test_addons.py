import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = { border = {r=0,g=0,b=0} } }
function ns.ButtonBackdrop() return {} end
function ns.ConfigureInternalPopover() end
tinsert = table.insert; UISpecialFrames = {}
function UnitName() return "Neos" end
addons = {
  { "RedBook", "The Red Book" }, { "GuildOS", "|cffd9383aGuild OS|r" }, { "EllesmereUI", "EllesmereUI" },
  { "EllesmereUIChat", "Ellesmere Chat" }, { "Details", "Details!" }, { "OneForAll_Core", "OneForAll" },
}
state = { GuildOS = 2, EllesmereUI = 2, EllesmereUIChat = 2, OneForAll_Core = 0 }
calls = {}
C_AddOns = {
  GetNumAddOns = function() return #addons end,
  GetAddOnInfo = function(i) return addons[i][1], addons[i][2] end,
  GetAddOnEnableState = function(name, char) return state[name] or 2 end,
  DisableAddOn = function(name, char) calls[#calls + 1] = "off:" .. name .. ":" .. char; state[name] = 0 end,
  EnableAddOn = function(name, char) calls[#calls + 1] = "on:" .. name .. ":" .. char; state[name] = 2 end,
}
local W = {}
W.__index = function(t, k)
    if type(k) == "string" and (k:sub(1, 1) == "_" or k == "pending" or k == "changed") then return nil end
    if k == "SetText" then return function(self, v) self._text = v end end
    if k == "GetText" then return function(self) return self._text or "" end end
    if k == "SetScript" then return function(self, n, fn) self._s = self._s or {}; self._s[n] = fn end end
    if k == "SetShown" then return function(self, v) self._shown = v end end
    return function(self) return self end
end
function NW() return setmetatable({}, W) end
function CreateFrame(_, name) local w = NW(); if name then _G[name] = w end; return w end
ns.MakeFlatBtn = function() local c = NW(); c.txt = NW(); return c end
ns.MakeFlatBox = function() return NW() end
ns.Form = { CreateIconHolder = function() return NW() end }
SlashCmdList = {}
''')
src = open(os.path.join(D, "RedBook_Addons.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Addons")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
local list = ns.FindOverlappingAddons()
local names = {}
for _, a in ipairs(list) do names[#names + 1] = a.name end
assert(table.concat(names, ",") == "EllesmereUI,EllesmereUIChat,GuildOS,OneForAll_Core", table.concat(names, ","))
assert(list[3].title == "Guild OS", "color codes stripped: " .. list[3].title)
assert(list[1].enabled == true and list[4].enabled == false)
ns.ShowAddonManager()
local d = RedBookAddonManager
assert(d.rows[1] and d.rows[4] and d.rows[1].state._text:find("On") and d.rows[4].state._text:find("Off"))
-- disable the Ellesmere chat module for this character only
d.rows[2].toggle._s.OnClick()
assert(calls[1] == "off:EllesmereUIChat:Neos", calls[1])
assert(d.rows[2].state._text:find("Off") and d.rows[2].state._text:find("reload"))
assert(d.reload._shown == true)
-- and back on
d.rows[2].toggle._s.OnClick()
assert(calls[2] == "on:EllesmereUIChat:Neos")
assert(not d.rows[2].state._text:find("reload"), "no pending change when back to the original state")
-- a long list scrolls inside a window that never outgrows the screen
for i = 1, 30 do addons[#addons + 1] = { "EllesmereUIModule" .. i, "Module " .. i } end
d.SetHeight = function(self, h) self._h = h end
ns.ShowAddonManager()
assert(d._h <= 640 and d._h >= 260, "window height is capped: " .. tostring(d._h))
assert(#d.rows >= 30, "all rows exist inside the scroll area")
print("ADDONS OK")
''')
print("ADDONS OK")
