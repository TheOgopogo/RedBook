import os
from lupa.lua51 import LuaRuntime

# Level-up Congrats cards: what counts as a level-up, the card queue, and that only a click sends anything.
D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = { gold = { r = 1, g = 1, b = 1 }, border = { r = 0, g = 0, b = 0 } } }
function ns.CleanName(r) local s = tostring(r or ""); return (s:match("^([^%-]+)") or s) end
function ns.GetPlayerFullName() return "Neos Trinity" end
function ns.RegisterForm(k, spec) forms = forms or {}; forms[k] = spec end
function ns.ConfigureInternalPopover() end
queued = {}
function ns.QueueGuildSync(m) queued[#queued + 1] = m; return true end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function IsInGuild() return true end
function UnitLevel() return 10 end
SlashCmdList = {}
function UnitClass() return "Mage", "MAGE" end
sentChat = {}
function SendChatMessage(msg, channel) sentChat[#sentChat + 1] = { msg, channel } end
now = 100
function GetTime() return now end
timers = {}
C_Timer = { After = function(s, fn) timers[#timers + 1] = fn end }
function runTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end

W2 = {}
W2.__index = function(t, k)
    if k == "SetScript" then return function(self, name, fn) local s = rawget(self, "_s") or {}; rawset(self, "_s", s); s[name] = fn end end
    return function(self) return self end
end
frames = {}
function CreateFrame() local f = setmetatable({}, W2); frames[#frames + 1] = f; return f end
UIParent = setmetatable({}, W2)
ns.MakeFlatBox = function() return setmetatable({}, W2) end
ns.MakeFlatBtn = function() return setmetatable({ txt = setmetatable({}, W2) }, W2) end

-- the guild roster
members = {}
function GetNumGuildMembers() return #members end
function GetGuildRosterInfo(i) local m = members[i]; return m.name, "Rank", 1, m.level, "", "", "", "", true, "", m.class end
function setMembers(list) members = list end
''')
src = open(os.path.join(D, "RedBook_LevelUp.lua"), "rb").read().decode("latin-1")
assert all(ord(c) < 128 for c in src), "ASCII only"
chunk = lua.eval("loadstring")(src, "LevelUp")
assert not isinstance(chunk, tuple), chunk
lua.execute("RedBookDB = {}")
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
local U = ns.LevelUp
local function active() return #U.active end

-- the first read only records levels
setMembers({ { name = "Freda Nobelle", level = 28, class = "WARRIOR" }, { name = "Neos Trinity", level = 28, class = "PALADIN" }, { name = "Uber Storm", level = 16, class = "MAGE" } })
U.OnRoster()
assert(active() == 0 and U.levels["Freda Nobelle"] == 28, "the first read of a session pops nothing")

-- a level gained
setMembers({ { name = "Freda Nobelle", level = 29, class = "WARRIOR" }, { name = "Neos Trinity", level = 29, class = "PALADIN" }, { name = "Uber Storm", level = 16, class = "MAGE" },
    { name = "New Person", level = 40, class = "ROGUE" } })
U.OnRoster()
assert(active() == 1 and U.active[1].data.name == "Freda Nobelle" and U.active[1].data.level == 29, "one card, for Freda only")
U.OnRoster()
assert(active() == 1, "the same level never pops twice")
assert(U.waiting[1] == nil)

-- never my own level, a lower reading, a name first seen later
setMembers({ { name = "Freda Nobelle", level = 20, class = "WARRIOR" }, { name = "Neos Trinity", level = 30, class = "PALADIN" } })
U.OnRoster()
assert(active() == 1, "own level-ups and drops do nothing")

-- a guildmate's own announcement shows a card at once, and the roster read that follows does not repeat it
U.HideAll()
assert(U.OnAnnounce("Uber Storm-Realm", "17") == true and active() == 1 and U.active[1].data.name == "Uber Storm")
setMembers({ { name = "Uber Storm", level = 17, class = "MAGE" } })
U.OnRoster()
assert(active() == 1, "the announcement and the roster read are one card")
U.HideAll()
for _, bad in ipairs({ "1", "101", "28.5", "x", "" }) do assert(U.Notify("Pat Test", bad) == false, "bad level " .. bad) end
assert(U.OnAnnounce("Pat Test", nil) == false)
assert(U.Notify("Neos Trinity", 40) == false, "never myself")

-- off switch
RedBookDB.congrats = false
assert(U.Notify("Pat Test", 12) == false and active() == 0)
RedBookDB.congrats = nil

-- at most three at a time, the rest wait their turn
for i = 1, 5 do U.Notify("Guest" .. i, 10 + i) end
assert(active() == 3 and #U.waiting == 2)
local first = U.active[1]
first.close._s.OnClick()
assert(active() == 3 and #U.waiting == 1, "a free slot brings the next card")

-- only the click sends, once, to the guild, with the first name and the level
U.HideAll(); sentChat = {}
U.Notify("Coryanne Trevor", 7, "PRIEST")
assert(#sentChat == 0, "showing a card sends nothing")
local card = U.active[1]
card.cheer._s.OnClick()
assert(#sentChat == 1 and sentChat[1][2] == "GUILD" and sentChat[1][1]:find("Coryanne", 1, true) and sentChat[1][1]:find("7", 1, true), sentChat[1] and sentChat[1][1])
card.cheer._s.OnClick()
assert(#sentChat == 1, "a second click sends nothing more")
runTimers()
assert(active() == 0, "the card goes after it was used")

-- the try-out card sends nothing
U.ShowSample()
assert(active() == 1)
U.active[1].cheer._s.OnClick()
assert(#sentChat == 1 and active() == 0, "a sample card only closes")

-- cards fade after a minute
U.Notify("Late Card", 9)
now = now + 61
U.active[1]._s.OnUpdate(U.active[1])
assert(active() == 0)

-- messages: the built-in pool, my own lines, placeholders, no commands
assert(#U.Messages() == #U.DEFAULT_MESSAGES)
assert(U.SetMessages("Grats {name}!\n/gquit {level}\n\n  Level {level} for {fullname}  \n" .. string.char(7) .. "bell") == 4)
local list = U.Messages()
assert(list[1] == "Grats {name}!" and list[2] == "gquit {level}" and list[3] == "Level {level} for {fullname}" and list[4] == "bell", list[2])
assert(U.Format("{name} is {level} ({fullname})", "Neos Trinity-Realm", 12) == "Neos is 12 (Neos Trinity)")
assert(#U.Format(string.rep("a", 400), "A", 1) == 255)
local seen = {}
for i = 1, 30 do local m = U.PickMessage("Neos Trinity", 9); assert(m ~= seen.last, "never the same line twice in a row"); seen.last = m end
assert(U.SetMessages("") == #U.DEFAULT_MESSAGES and #U.Messages() == #U.DEFAULT_MESSAGES, "empty goes back to the defaults")
local many = {}
for i = 1, 40 do many[i] = "line " .. i end
assert(U.SetMessages(table.concat(many, "\n")) == 20)
assert(forms.CONGRATS_MESSAGES.fields[1].default():find("line 1", 1, true))
U.SetMessages("")

-- announcing my own level-up (a toggle), through the events frame
local events
for _, f in ipairs(frames) do if rawget(f, "_s") and f._s.OnEvent then events = f end end
assert(events, "events frame")
queued = {}; timers = {}
events._s.OnEvent(events, "PLAYER_LEVEL_UP", 12); runTimers()
assert(queued[1] == "LB_LVL|12", queued[1])
RedBookDB.levelAnnounce = false
queued = {}
events._s.OnEvent(events, "PLAYER_LEVEL_UP", 13); runTimers()
assert(#queued == 0, "the toggle turns the announcement off")
print("LEVELUP OK")
''')
