import os
from lupa.lua51 import LuaRuntime

# The guild writes (notes, MOTD, guild info) must use C_GuildInfo: this client has no GuildRosterSet* functions.
D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = { border = {r=0,g=0,b=0}, gold = {r=1,g=1,b=1}, card = {r=0,g=0,b=0} }, SYNC_PREFIX = "RB" }
function ns.InitDB() RedBookDB = rawget(_G, "RedBookDB") or {}; RedBookDB.rules = RedBookDB.rules or {} end
function ns.CleanName(r) local s = tostring(r or ""); return (s:match("^([^%-]+)") or s) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
date = os.date; time = os.time
function ns.GetPlayerFullName() return "Neos" end
function ns.IsOfficer() return true end
function ns.IsDKPOfficer() return false end
function ns.QueueGuildSync() end
function ns.IsOfficerName() return false end
forms = {}
function ns.RegisterForm(k, spec) forms[k] = spec end
StaticPopupDialogs = {}
SlashCmdList = {}
local W = {}
W.__index = function(t, k)
    if k == "SetScript" then return function(self, name, fn) local s = rawget(self, "_s") or {}; rawset(self, "_s", s); s[name] = fn end end
    if k == "RegisterEvent" then return function(self, ev) if ev == "ADDON_ACTION_FORBIDDEN" then forbidFrame = self end end end
    return function(self) return self end
end
function onEvent(...) return forbidFrame._s.OnEvent(...) end
function CreateFrame() return setmetatable({}, W) end
setmetatable(_G, { __index = function(t, k) return function() return setmetatable({}, W) end end })
-- names this client does not have
GuildRosterSetPublicNote, GuildRosterSetOfficerNote, GuildRosterSetMOTD, GuildSetMOTD, SetGuildInfoText = false, false, false, false, false
CanEditOfficerNote, CanEditMOTD, CanEditGuildInfo = false, false, false
calls = {}
C_GuildInfo = {
    SetNote = function(guid, text, isPublic) calls[#calls + 1] = { "note", guid, text, isPublic } end,
    SetMOTD = function(text) calls[#calls + 1] = { "motd", text } end,
    SetInfoText = function(text) calls[#calls + 1] = { "info", text } end,
    GetMOTD = function() return "current motd" end,
    GetInfoText = function() return "current info" end,
    CanEditOfficerNote = function() return true end,
}
canMotd = true
CanEditMOTD = function() return canMotd end
CanEditGuildInfo = function() return false end
CanEditPublicNote = function() return true end
''')
src = open(os.path.join(D, "RedBook_Guild.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Guild")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
local G = ns.GuildAPI
-- permissions come from the game's own checks
assert(G.CanEditPublicNote() and G.CanEditOfficerNote(), "the officer note check uses C_GuildInfo")
assert(G.CanEditMOTD() and not G.CanEditInfo())
canMotd = false; assert(not G.CanEditMOTD())

-- notes by guid: public = true, officer = false
assert(G.SetNote({ guid = "Player-1-ABC", index = 3 }, "hello", false))
assert(calls[1][1] == "note" and calls[1][2] == "Player-1-ABC" and calls[1][3] == "hello" and calls[1][4] == true)
assert(G.SetNote({ guid = "Player-1-ABC" }, "secret", true))
assert(calls[2][4] == false)
local ok, why = G.SetNote({ index = 3 }, "x", false)
assert(not ok and why:find("cannot"), "no guid and no old setter: a clear reason, not a silent nothing")

assert(G.SetMOTD("Raid at 8"))
assert(calls[#calls][1] == "motd" and calls[#calls][2] == "Raid at 8")
assert(G.SetInfo("We are Social Justice"))
assert(calls[#calls][1] == "info")

-- the forms feed them, and show the current text
assert(forms.GUILD_MOTD.fields[1].default() == "current motd" and forms.GUILD_MOTD.fields[1].max == 255)
assert(forms.GUILD_INFO.fields[1].default() == "current info" and forms.GUILD_INFO.fields[1].max == 499)
assert(forms.GUILD_MOTD.onAccept({ text = "  Welcome  " }) ~= false and calls[#calls][2] == "Welcome")

-- a game that refuses reports it
C_GuildInfo.SetMOTD = function() error("restricted") end
local refused, err = G.SetMOTD("x")
assert(not refused and err:find("refused"))
-- the old names still work on a client that has them
C_GuildInfo.SetNote = nil
oldCalls = {}
GuildRosterSetPublicNote = function(index, text) oldCalls[#oldCalls + 1] = { index, text } end
assert(G.SetNote({ index = 7 }, "old", false) and oldCalls[1][1] == 7)
print("GUILDAPI OK")
''')
lua.execute(r'''
local G = ns.GuildAPI
-- a call the game refuses fires ADDON_ACTION_FORBIDDEN and does nothing: it must not be reported as saved
C_GuildInfo.SetInfoText = function() onEvent(nil, "ADDON_ACTION_FORBIDDEN", "RedBook", "C_GuildInfo.SetInfoText") end
local ok, err, needsWindow = G.SetInfo("x")
assert(not ok and needsWindow and err:find("does not let addons"), "a refused write opens the game's window instead")
C_GuildInfo.SetInfoText = function() onEvent(nil, "ADDON_ACTION_FORBIDDEN", "SomeOtherAddon", "x") end
assert(G.SetInfo("x"), "another addon's refusal is not ours")

-- rank rules: you can only promote to a rank below your own, never touch your rank or above
IsGuildLeader = function() return false end
CanGuildPromote = function() return true end
CanGuildDemote = function() return true end
CanGuildRemove = function() return true end
GuildControlGetNumRanks = function() return 4 end
GuildControlGetRankName = function(i) return ({ "Big Kahuna", "Little Kahuna", "Kahuna", "Baby Kahuna" })[i] end
local myIndex = 1
GetGuildInfo = function() return "Social Justice", "Little Kahuna", myIndex end
local function can(action, rankIndex, name) return (G.CanRankAction(action, { name = name or "Annice Brightmantle", rankIndex = rankIndex })) end
assert(can("promote", 3) and not can("promote", 2), "Kahuna would become Little Kahuna: your own rank")
assert(can("demote", 2) and not can("demote", 3) and not can("demote", 1), "lowest rank and equal rank cannot be demoted")
assert(can("remove", 3) and not can("remove", 1) and not can("remove", 0))
assert(not can("remove", 3, "Neos"), "never yourself")
assert(not can("leader", 3), "only the guild leader hands over leadership")
CanGuildPromote = function() return false end
assert(not can("promote", 3), "the game's own permission wins")
myIndex = 0; IsGuildLeader = function() return true end; CanGuildPromote = function() return true end
assert(can("promote", 2) and not can("promote", 1) and can("leader", 1))
assert(G.RankName(0) == "Big Kahuna" and G.RankName(nil) == nil)

-- the command is the game's own secure slash, with the roster's spelling (a space in the surname)
assert(G.RankCommand("promote", "Annice Brightmantle") == "/gpromote Annice Brightmantle")
assert(G.RankCommand("remove", "A B") == "/guninvite A B" and G.RankCommand("leader", "A B") == "/gleader A B")
assert(G.RankCommand("promote", "A;/script x") == nil and G.RankCommand("promote", "A|B") == nil and G.RankCommand("nope", "A") == nil)

-- the rank window: promote sends at once, remove and leadership arm first and disarm after one send
local macros = {}
W2 = {}
W2.__index = function(t, k)
    if k == "SetScript" then return function(self, name, fn) local s = rawget(self, "_s") or {}; rawset(self, "_s", s); s[name] = fn end end
    if k == "GetScript" then return function(self, name) local s = rawget(self, "_s"); return s and s[name] end end
    return function(self) return self end
end
InCombatLockdown = function() return false end
GetTime = function() return 100 end
C_Timer = { After = function() end }
local member = { name = "Annice Brightmantle", rank = "Baby Kahuna", rankIndex = 3, level = 60 }
ns.MakeFlatBox = function() return setmetatable({}, W2) end
ns.AttachSecureMacro = function(b, fn, after) b.secure = { macroFn = fn, afterClick = after, SetAttribute = function() end }; return b.secure end
ns.ShowGuildCommand = function(t) shown = t end
ns.ConfigureInternalPopover = function() end
ns.MakeFlatBtn = function() return setmetatable({ txt = setmetatable({}, W2) }, W2) end
ns.ShowRankDialog(member)
local d = ns.guildRankDialog
assert(d.promote.secure.macroFn() == "/gpromote Annice Brightmantle")
assert(d.remove.secure.macroFn() == "", "remove needs a second click")
d.remove.secure.afterClick()
assert(d.remove.secure.macroFn() == "/guninvite Annice Brightmantle", "armed by the first click")
d.remove.secure.afterClick()
assert(d.remove.secure.macroFn() == "", "disarmed after sending")
d.armed = "remove"; d:Hide()
d:GetScript("OnHide")(d)
assert(type(d.armed) ~= "string", "closing the window disarms it")
-- adding a friend: BattleTag / email go to Battle.net, a plain name to the character list, a refusal is reported
local G2 = ns.GuildAPI
local bn, chars = {}, {}
BNSendFriendInvite = function(t, note) bn[#bn + 1] = t end
C_FriendList = { AddFriend = function(n) chars[#chars + 1] = n end }
assert(G2.AddFriend("  Pat#1234 ") and bn[1] == "Pat#1234" and #chars == 0)
assert(G2.AddFriend("pat@example.com") and bn[2] == "pat@example.com")
assert(G2.AddFriend("Annice Brightmantle") and chars[1] == "Annice Brightmantle")
for _, bad in ipairs({ "", "   ", "a|cffff0000b", string.rep("x", 65) }) do assert(not G2.AddFriend(bad), bad) end
BNSendFriendInvite = function() onEvent(nil, "ADDON_ACTION_FORBIDDEN", "RedBook", "BNSendFriendInvite") end
local fok, ferr, fwin = G2.AddFriend("Pat#1234")
assert(not fok and fwin and ferr:find("does not let addons"), "a refused request is reported, not shown as sent")
print("RANK OK")
''')
print("GUILDAPI OK")
