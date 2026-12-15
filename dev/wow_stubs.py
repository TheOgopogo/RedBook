"""Shared stubbed WoW environment for the Red Book lupa (Lua 5.1) tests.

Usage:
    from wow_stubs import new_runtime, load_addon_file, source_slice
    lua = new_runtime()
    load_addon_file(lua, "RedBook_Settings.lua")   # runs the file with (addonName, ns)
    lua.execute("...asserts...")

The widget stub (NW) behaves like a WoW frame / texture / font string: every unknown method returns the widget itself so
calls chain, but fields your code reads that are NOT methods (compact, current, choice, active, anything starting with
"_") return nil like real frames do. Add more names to NIL_FIELDS when a test trips over a field that should be nil.
"""
import os
from lupa.lua51 import LuaRuntime

ADDON_DIR = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"

# Fields addon code stores on frames and reads back; real frames return nil for them until they are set.
NIL_FIELDS = (
    "compact", "current", "banner", "choice", "active", "dynamicHeight", "height", "everyLogin", "minimized",
    "maximized", "menu", "transient", "cards", "redBookRefreshScrollbar", "givingPanel", "standingPanel", "recruitPanel", "leadPanel", "lbCard", "guildHallPanel", "value", "bar", "tip",
    "rbFlipAttached", "rbEgg", "brickSkinned", "brickHover", "activeLine", "portraitView", "portraitBox", "postHooked", "secure", "mirrored",
)

PRELUDE = r'''
NIL_FIELDS = {%s}
local W = {}
W.__index = function(t, k)
    if type(k) == "string" and (k:sub(1, 1) == "_" or NIL_FIELDS[k]) then return nil end
    if k == "GetStringHeight" or k == "GetWidth" or k == "GetHeight" or k == "GetFrameLevel" then return function() return 100 end end
    if k == "GetLeft" or k == "GetTop" then return function() return 10 end end
    if k == "IsShown" then return function(s) return s._shown end end
    if k == "Show" then return function(s) s._shown = true; if s._s and s._s.OnShow then s._s.OnShow(s) end end end
    if k == "Hide" then return function(s) s._shown = false; if s._s and s._s.OnHide then s._s.OnHide(s) end end end
    if k == "SetShown" then return function(s, v) if v then s:Show() else s:Hide() end end end
    if k == "GetChecked" then return function(s) return s.checked end end
    if k == "SetChecked" then return function(s, v) s.checked = v and true or false end end
    if k == "SetScript" or k == "HookScript" then return function(s, n, f) s._s = s._s or {}; s._s[n] = f end end
    if k == "GetText" then return function(s) return s._text or "" end end
    if k == "SetText" then return function(s, v) s._text = v end end
    return function(s) return s end
end
function NW() return setmetatable({}, W) end
function CreateFrame(_, name) local w = NW(); if name then _G[name] = w end; return w end
function strtrim(s) return (tostring(s):gsub("^%%s+", ""):gsub("%%s+$", "")) end
function tinsert(t, v) table.insert(t, v) end
UISpecialFrames = {}
UIParent = NW()
SlashCmdList = {}
C_Timer = { After = function() end }
function CreateColor() end
function IsInGuild() return false end
function GetNumGuildMembers() return 0, 0 end
function UnitName() return "Neos Trinity" end
function ReloadUI() end
ns = { Palette = { border = {r=0,g=0,b=0}, gold = {r=1,g=1,b=1}, canvas = {r=0,g=0,b=0}, goldHover = {r=1,g=1,b=1}, card = {r=0,g=0,b=0}, elevated = {r=0,g=0,b=0} } }
ns.MakeFlatBox = function() return NW() end
ns.MakeFlatBtn = function() local b = NW(); b.txt = NW(); return b end
ns.StyleScrollFrame = function() end
ns.Form = { StyleInput = function() end }
ns.InitDB = function() RedBookDB = RedBookDB or { chatWindow = {} } end
ns.GetPlayerFullName = function() return "Neos Trinity" end
'''


def new_runtime():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(PRELUDE % ", ".join('%s = true' % name for name in NIL_FIELDS))
    return lua


def load_addon_file(lua, name):
    """Runs one addon file the way WoW does: as a chunk called with (addonName, ns)."""
    src = open(os.path.join(ADDON_DIR, name), "rb").read().decode("latin-1")
    chunk = lua.eval("loadstring")(src, name)
    assert not isinstance(chunk, tuple), chunk
    lua.eval("function(c) c('RedBook', ns) end")(chunk)


def source_slice(name, start_marker, end_marker):
    """Returns the part of an addon file between two markers (use it to test a single real function)."""
    src = open(os.path.join(ADDON_DIR, name), "rb").read().decode("latin-1")
    return src[src.index(start_marker):src.index(end_marker)]
