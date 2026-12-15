from wow_stubs import new_runtime, load_addon_file

lua = new_runtime()
lua.execute(r'''
now = 100
function GetTime() return now end
SOUNDKIT = { IG_ABILITY_PAGE_TURN = 1, IG_MAINMENU_OPTION_CHECKBOX_ON = 2 }
played = 0
function PlaySound() played = played + 1 end
printed = {}
function print(text) printed[#printed + 1] = text end
passed = {}
local realCreateFrame = CreateFrame
function CreateFrame(...) lastFrame = realCreateFrame(...); return lastFrame end
SlashCmdList.REDBOOK = function(msg) passed[#passed + 1] = msg end
''')
load_addon_file(lua, "RedBook_Extras.lua")
lua.execute(r'''
local E = ns.Eggs
RedBookDB = {}
assert(E.Count() == 0)

-- 1. page flip: five wheel notches over the button
local button = NW()
E.AttachButton(button)
for i = 1, 4 do button._s.OnMouseWheel(button, 1); now = now + 1 end
assert(not RedBookDB.eggs.flip and played == 4, "not yet")
button._s.OnMouseWheel(button, 1)
assert(RedBookDB.eggs.flip == true, "found after five notches")

-- 2. the credit line: three clicks
local book, line = NW(), NW()
line._text = "credit"
E.AttachCredit(book, line)
local hit = lastFrame
for i = 1, 2 do hit._s.OnClick(hit, "LeftButton") end
assert(not RedBookDB.eggs.credit and line._text == "credit")
hit._s.OnClick(hit, "LeftButton")
assert(RedBookDB.eggs.credit == true and line._text:find("caffeine"), "third click shows the small print")

-- 3. dizzy ring: five opens within five seconds
local mega
for i = 1, 5 do mega = E.NoteRingOpen(); now = now + 0.5 end
assert(mega == true and RedBookDB.eggs.dizzy == true)
now = now + 30
assert(E.NoteRingOpen() == false, "slow opening does nothing")

-- 4. the black hole
assert(not RedBookDB.eggs.hole)
E.BlackHole(button)
assert(RedBookDB.eggs.hole == true)

-- 5. xyzzy then plugh toggles the teal glow; other words go to the normal command
SlashCmdList.REDBOOK("plugh")
assert(printed[#printed]:find("Nothing happens") and not RedBookDB.eggs.plugh)
SlashCmdList.REDBOOK("xyzzy")
assert(printed[#printed]:find("Plugh"))
SlashCmdList.REDBOOK("plugh")
assert(RedBookDB.eggs.plugh == true and E.IsTeal() == true)
SlashCmdList.REDBOOK("xyzzy"); SlashCmdList.REDBOOK("plugh")
assert(E.IsTeal() == false, "the glow can be switched off again")
SlashCmdList.REDBOOK("reset")
assert(passed[#passed] == "reset", "normal commands still work")

-- the counter never says how
SlashCmdList.REDBOOKSECRETS()
assert(printed[#printed]:find("5 of 5"), printed[#printed])
print("EGGS OK")
''')
print("EGGS OK")
