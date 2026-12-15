import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = { border = {r=0,g=0,b=0}, gold = {r=1,g=1,b=1} }, SYNC_PREFIX = "RB" }
function ns.ButtonBackdrop() return {} end
function ns.ConfigureInternalPopover() end
function ns.InitDB() RedBookDB = RedBookDB or {} end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
tinsert = table.insert; UISpecialFrames = {}
function CreateColor() return {} end
SlashCmdList = {}
local W = {}
W.__index = function(t, k)
    if type(k) == "string" and k:sub(1,1) == "_" or k == "counter" then return nil end
    if k == "GetWidth" or k == "GetHeight" or k == "GetStringWidth" then return function() return 100 end end
    if k == "GetStringHeight" then return function() return 28 end end
    if k == "SetText" then return function(self, v) self._text = v end end
    if k == "GetText" then return function(self) return self._text or "" end end
    if k == "SetScript" then return function(self, n, fn) self._s = self._s or {}; self._s[n] = fn end end
    if k == "Hide" then return function(self) self._shown = false end end
    if k == "Show" then return function(self) self._shown = true end end
    if k == "IsShown" then return function(self) return self._shown end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return NewW() end end
    if k == "CreateAnimationGroup" then return function() error("no anim") end end
    return function(self) return self end
end
function NewW() return setmetatable({}, W) end
function CreateFrame(_, name) local w = NewW(); if name then _G[name] = w end; return w end
function ns.MakeFlatBtn() local c = NewW(); c.txt = NewW(); return c end
function ns.AddEditHint(e) e.hint = NewW(); return e.hint end
adjusted = {}
function ns.AdjustDKP(...) adjusted[#adjusted+1] = {...}; return ok_adjust and {} or nil end
ok_adjust = true
function ns.GetDKP() return 42 end
function ns.GetPlayerFullName() return "Neos" end
group = {}
function ns.AwardGroupDKP(...) group[#group+1] = {...} end
decay = {}
function ns.ApplyDKPDecay(p) decay[#decay+1] = p end
entries = {}
function ns.AddEntry(...) entries[#entries+1] = {...} end
''')
src = open(os.path.join(D, "RedBook_Forms.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Forms")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
local function field(i) return RedBookFormDialog.fields[i].box end
local function submit() RedBookFormDialog.accept._s.OnClick() end
-- DKP change: opens, shows balance, validates, applies
ns.ShowForm("DKP_CHANGE", "Bob", { delta = 15 })
assert(RedBookFormDialog._shown)
assert(RedBookFormDialog.title._text:find("Bob"), RedBookFormDialog.title._text)
assert(RedBookFormDialog.desc._text:find("42"))
assert(field(1)._text == "15", "prefilled delta")
field(1):SetText(""); submit()
assert(RedBookFormDialog.error._text:find("Amount"), "empty amount refused")
assert(#adjusted == 0 and RedBookFormDialog._shown)
field(1):SetText("abc"); submit()
assert(RedBookFormDialog.error._text:find("number"))
field(1):SetText("0"); submit()
assert(RedBookFormDialog.error._text:find("zero"))
field(1):SetText("-25"); field(2):SetText("Won Shield"); submit()
assert(#adjusted == 1 and adjusted[1][1] == "Bob" and adjusted[1][2] == -25 and adjusted[1][3] == "Won Shield")
assert(RedBookFormDialog._shown == false, "closed on success")
-- default reason, refused change keeps the form open
ns.ShowForm("DKP_CHANGE", "Cy", {})
field(1):SetText("10"); field(2):SetText(""); submit()
assert(adjusted[2][3] == "DKP Update")
ok_adjust = false
ns.ShowForm("DKP_CHANGE", "Cy", {}); field(1):SetText("10"); submit()
assert(RedBookFormDialog._shown and RedBookFormDialog.error._text:find("not changed"))
ok_adjust = true
-- SPEND mode forces a negative amount
ns.ShowForm("DKP_CHANGE", "Di", { mode = "SPEND" }); field(1):SetText("30"); submit()
assert(adjusted[#adjusted][2] == -30)
-- group + decay validation
ns.ShowForm("GROUP_DKP"); field(1):SetText("15"); submit()
assert(group[1][1] == 15 and group[1][2] == "Group Run" and group[1][3] == true)
ns.ShowForm("DKP_DECAY"); field(1):SetText("95"); submit()
assert(#decay == 0 and RedBookFormDialog.error._text:find("1 to 90"))
field(1):SetText("10"); submit()
assert(decay[1] == 10)
-- kudos and memory
ns.ShowForm("GIVE_KUDOS", "Eve"); assert(RedBookFormDialog.title._text:find("Eve"))
submit(); assert(#entries == 0 and RedBookFormDialog.error._text:find("Message"))
field(1):SetText("Great tanking"); submit()
assert(entries[1][1] == "Kudos" and entries[1][2]:find("Great tanking") and entries[1][5] == "Eve")
ns.ShowForm("CUSTOM_NOTE"); field(1):SetText("remember this"); submit()
assert(entries[2][1] == "Memory" and entries[2][2] == "remember this")
-- unknown form is ignored; style slash command
ns.ShowForm("NOPE")
SlashCmdList.REDBOOKSTYLE("square"); assert(RedBookDB.uiStyle == "square")
SlashCmdList.REDBOOKSTYLE("bogus"); assert(RedBookDB.uiStyle == "square")
-- an unused field row is hidden when a form with fewer fields opens after one with more
ns.ShowForm("DKP_CHANGE", "Zed", {}); ns.ShowForm("DKP_DECAY")
assert(RedBookFormDialog.fields[2].box._shown == false)
ns.HideForm(); assert(RedBookFormDialog._shown == false)
''')
print("FORMS OK")
