import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = { border = {r=0,g=0,b=0}, gold = {r=1,g=1,b=1} }, SYNC_PREFIX = "RB" }
sent = {}
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB() RedBookDB = RedBookDB or {}; RedBookDB.notices = RedBookDB.notices or {} end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
date = os.date; time = os.time
function ns.GetPlayerFullName() return "Neos" end
function ns.AddEditHint() end
local W = {}
W.__index = function(t, k)
    if type(k) == "string" and k:sub(1, 1) == "_" then return nil end
    if k == "SetText" then return function(self, v) self._text = v end end
    if k == "GetWidth" or k == "GetHeight" or k == "GetStringWidth" or k == "GetStringHeight" then return function() return 100 end end
    if k == "GetText" then return function(self) return self._text or "" end end
    if k == "SetScript" then return function(self, n, fn) self._s = self._s or {}; self._s[n] = fn end end
    if k == "CreateAnimationGroup" then return function() error("no anim") end end
    return function(self) return self end
end
function NewW() return setmetatable({}, W) end
function CreateFrame() return NewW() end
cards = {}
function ns.CreateCard() local c = NewW(); c.title = NewW(); cards[#cards+1] = c; return c end
function ns.IsDKPOfficer() return true end
function ns.StyleScrollFrame() end
function ns.SetSectionTitle() end
function ns.ApplySubpanelGeometry() end
function ns.CreateIconButton() return NewW() end
bookFrame = nil
function ns.CreatePillButton() local c = NewW(); c.txt = NewW(); return c end
function ns.MakeFlatBtn() local c = NewW(); c.txt = NewW(); return c end
GameFontHighlightSmall = {}
ns.Form = { StyleInput = function() end, CreateIconHolder = function() return NewW() end }
''')
src = open(os.path.join(D, "RedBook_Polls.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Polls")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
ns.InitDB()
-- sync: new format carries category and title; old format still works
ns.OnNoticeSync("Neos-R", "Raid at 8", "0", "id1", "RAID|Raid tonight!")
local n = RedBookDB.notices[1]
assert(n.cat == "RAID" and n.title == "Raid tonight!" and n.text == "Raid at 8" and n.expires == 0)
ns.OnNoticeSync("Neos-R", "Old style", "0", "id2")
n = RedBookDB.notices[1]
assert(n.cat == "INFO" and n.title == nil and n.text == "Old style")
ns.OnNoticeSync("Neos-R", "Raid at 8", "0", "id1", "RAID|Raid tonight!")
assert(#RedBookDB.notices == 2, "dedupe by id")
ns.OnNoticeSync("Neos-R", "Pipe ~7C here", "0", "id3", "URGENT|A ~7C B")
assert(RedBookDB.notices[1].text == "Pipe | here" and RedBookDB.notices[1].title == "A | B")
ns.OnNoticeSync("Neos-R", "x", "0", "id4", "BOGUS|T")
assert(RedBookDB.notices[1].cat == "INFO")
''')
lua.execute(r'''
local f = { pollPanel = NewW() }
ns.RenderPollsTab(f)
local composer
for _, c in ipairs(cards) do if type(rawget(c, 'post')) == 'table' then composer = c end end
assert(composer, 'composer built')
local d = ns.noticeDraft
-- empty message is refused
composer.post._s.OnClick()
assert(#sent == 0)
-- fill and post
composer.titleBox:SetText('Raid | tonight')
composer.titleBox._s.OnTextChanged(composer.titleBox)
composer.msgBox:SetText(string.rep('x', 160))
composer.msgBox._s.OnTextChanged(composer.msgBox)
d.cat = 'RAID'; d.expiry = 2
composer.post._s.OnClick()
assert(#sent == 1, 'sent')
assert(#sent[1] < 255, #sent[1])
local kind, text, exp, id, cat, title = sent[1]:match('^(%S-)|(.-)|(%d+)|(%d+)|(%u+)|(.*)$')
assert(kind == 'NOTICE_POST' and cat == 'RAID' and title == 'Raid ~7C tonight', sent[1])
assert(tonumber(exp) > os.time() + 200000 and tonumber(exp) < os.time() + 260000)
assert(RedBookDB.notices[1].cat == 'RAID' and d.text == '' and d.title == '')
''')
print('NOTICE OK')




