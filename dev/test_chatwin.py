import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
src = open(r'D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook\RedBook_Forms.lua').read()
kit = src[src.index('function ns.MakeCompactable'):src.index('-- The line under a window title')]
kit += src[src.index('-- Clickable links in chat cards'):src.index('-- Title banner used by Red Book windows')]
lua.execute(r'''
ns = { Palette = { border = {r=0,g=0,b=0}, gold = {r=1,g=1,b=1} } }
function ns.InitDB() RedBookDB = rawget(_G, "RedBookDB") or { chatUnread = {} }; RedBookDB.chatUnread = RedBookDB.chatUnread or {} end
function ns.ButtonBackdrop() return {} end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
tinsert = table.insert; UISpecialFrames = {}
time = os.time
function print(...) log = (log or "") .. table.concat({...}, " ") .. "\n" end
local W = {}
W.__index = function(t, k)
    if type(k) == "string" and (k:sub(1, 1) == "_" or k == "menu" or k == "minimized" or k == "compact" or k == "maximized" or k == "transient" or k == "cards") then return nil end
    if k == "GetWidth" or k == "GetHeight" or k == "GetFrameLevel" then return function() return 100 end end
    if k == "GetName" then return function() return "" end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return NW() end end
    if k == "GetStringHeight" or k == "GetVerticalScrollRange" then return function() return 14 end end
    if k == "GetText" then return function(self) return self._text or "" end end
    if k == "SetText" then return function(self, v) self._text = v end end
    if k == "SetScript" then return function(self, n, fn) self._s = self._s or {}; self._s[n] = fn end end
    if k == "IsShown" then return function(self) return self._shown end end
    if k == "Show" then return function(self) self._shown = true; if self._s and self._s.OnShow then self._s.OnShow() end end end
    if k == "Hide" then return function(self) self._shown = false; if self._s and self._s.OnHide then self._s.OnHide() end end end
    if k == "SetShown" then return function(self, v) if v then self:Show() else self:Hide() end end end
    if k == "AddMessage" then return function(self, m) self._lines = self._lines or {}; self._lines[#self._lines + 1] = m end end
    if k == "Clear" then return function(self) self._lines = {} end end
    if k == "SetAlpha" then return function(self, a) self._alpha = a end end
    if k == "GetLeft" or k == "GetTop" then return function() return 10 end end
    return function(self) return self end
end
function NW() return setmetatable({}, W) end
function CreateFrame(_, name) local w = NW(); if name then _G[name] = w end; return w end
ns.MakeFlatBtn = function() local c = NW(); c.txt = NW(); return c end
ns.Form = { StyleInput = function() end }
ns.BuildStatusLine = function() return 'status' end
ns.CropBannerArt = function() end
ns.KeepOutOfLayoutCache = function() end
ns.AttachBannerEye = function() end
ns.StyleScrollFrame = function() end
ns.CreateCard = function() local c = NW(); c.title = NW(); return c end
ns.MakeFlatBox = function() return NW() end
ns.SetChatClassIcon = function() end
ns.GetChatSenderClass = function() return "WARRIOR" end
function ns.CleanName(raw) local s = tostring(raw or ""); return (s:match("^([^%-]+)") or s) end
roster = {
    { name = "Neos", rank = "Big Kahuna", level = 28, zone = "Stormwind", online = true, classFile = "WARRIOR" },
    { name = "Pat", rank = "Kahuna", level = 52, zone = "Ironforge", online = true, classFile = "MAGE" },
    { name = "Sherry", rank = "Baby Kahuna", level = 14, zone = "", online = false, classFile = "MAGE" },
}
ns.GetChatGuildMembers = function() return roster end
ns.GetChatPresenceColor = function() return 0.2, 0.8, 0.3 end
ns.StartDirectMessage = function(name)
    RedBookDB.chatDMs = RedBookDB.chatDMs or {}
    RedBookDB.chatDMs[name] = RedBookDB.chatDMs[name] or { name = name, messages = {}, unreadCount = 0, lastUpdate = 1 }
    return "dm:" .. name
end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitName() return "Neos Trinity" end
function IsInGuild() return false end
function GetNumGuildMembers() return 0 end
ns.CreateCard = ns.CreateCard
ns.AddEditHint = function() end
ns.GetGuildChatRooms = function() return { { key = "general", label = "# guild" }, { key = "system", label = "# system" } } end
RedBookDM = true
function ns.GetPlayerFullName() return "Neos Trinity" end
history = { general = { { sender = "Ann", msg = "hello", ts = "12:00" } }, system = {} }
ns.CollectChatChannel = function(ch) return history[ch] or {} end
ns.FormatChatSender = function(s) return "<" .. s .. ">" end
ns.FormatChatGuildTag = function(s, channel) if s == "Ann" then return " |g" .. tostring(channel) .. "|r" end return "" end
sentTo = {}
ns.SendChatToChannel = function(ch, text) sentTo[#sentTo + 1] = ch .. ":" .. text; return true end
slashed = {}
ns.RunChatSlash = function(t) slashed[#slashed + 1] = t; return true end
recorded = {}
ns.RecordChatMessage = function(...) recorded[#recorded + 1] = { ... } end
hooksecurefunc = function() end
date = date or os.date
SetOverrideBindingClick = function(_, _, key, btn) bound = (bound or "") .. key .. ">" .. btn .. ";" end
ClearOverrideBindings = function() bound = "CLEARED" end
NUM_CHAT_WINDOWS = 2
ChatFrame1 = NW(); ChatFrame2 = NW(); ChatFrame1Tab = NW()
C_Timer = { After = function(_, f) end }
SlashCmdList = {}
''')
lua.execute(kit)
src = open(os.path.join(D, "RedBook_ChatWindow.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "ChatWindow")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
ns.InitDB()
ns.SetChatWindowShown(true)
local win = RedBookChatWindow
assert(win._shown and RedBookDB.chatWindow.shown)
assert(win.cards[1] and win.cards[1].text._text == "hello" and win.cards[1].name._text:find("<Ann>"), "message card")
-- a message with an item link gets a clickable link strip; plain messages do not
history.general[2] = { sender = "Ann", msg = "look |cnIQ2:|Hitem:13510|h[Flask of the Titans]|h|r", ts = "12:01" }
ns.RefreshChatWindow("general")
assert(win.cards[2].name._text:find("|ggeneral|r", 1, true), "guild tag is added after the sender name in the room: " .. tostring(win.cards[2].name._text))
assert(win.cards[2]._rbLinkText and win.cards[2]._rbLinkText._shown, "message frame for a linked message")
assert(not (win.cards[1]._rbLinkText and win.cards[1]._rbLinkText._shown), "plain messages keep the font string")
history.general[2] = nil
ns.RefreshChatWindow("general")

-- scrolling: wheel up leaves the bottom and stays put, new messages are counted, wheel down or the jump button resumes
local sc = win.msgScroll
local offset = 900
sc.GetVerticalScrollRange = function() return 1000 end
sc.GetVerticalScroll = function() return offset end
sc.SetVerticalScroll = function(_, v) offset = v end
sc.GetHeight = function() return 300 end
win.following = true
sc._s.OnMouseWheel(sc, 1)
assert(offset == 834 and win.following == false, "wheel up scrolls a fixed step and stops following")
assert(win.jump._shown == true and win.jump.txt._text:find("Jump to latest"), "jump button")
history.general[#history.general + 1] = { sender = "Ann", msg = "new line", ts = "12:05" }
ns.RefreshChatWindow("general")
assert(offset == 834 and win.following == false and win.unseen == 1, "a new message does not move the view: " .. offset)
assert(win.jump.txt._text:find("New messages %(1%)"), win.jump.txt._text)
for _ = 1, 5 do sc._s.OnMouseWheel(sc, -1) end
assert(win.following == true and win.unseen == 0 and win.jump._shown == false, "back at the bottom: following again")
-- dragging the scroll bar is you scrolling; the bar's own refreshes (which also set the scroll) are not
sc.onUserScroll(500); assert(win.following == false, "a drag away from the bottom stops following")
sc.onUserScroll(998); assert(win.following == true, "a drag back to the bottom resumes following")
if sc._s.OnVerticalScroll then sc._s.OnVerticalScroll(sc, 100) end
history.general[#history.general + 1] = { sender = "Ann", msg = "reply", ts = "12:06" }
ns.RefreshChatWindow("general")
assert(win.following == true and win.unseen == 0, "an incoming message while following stays at the bottom")
history.general[#history.general] = nil
ns.RefreshChatWindow("general")
sc._s.OnMouseWheel(sc, 1)
assert(win.following == false)
win.jump._s.OnClick()
assert(win.following == true and win.jump._shown == false, "jump button resumes following")
sc._s.OnMouseWheel(sc, 1)
ns.chatWindowRoom = "system"; ns.RefreshChatWindow(); ns.chatWindowRoom = "general"; ns.RefreshChatWindow()
assert(win.following == true, "switching rooms follows the newest")
history.general[#history.general] = nil
ns.RefreshChatWindow("general")
-- Red Book's own messages are shown in the window while Blizzard's chat is hidden (the egg replies, ring notices, ...)
local before = #recorded
assert(ns.ChatWindowNotice("|cffd9383a[The Red Book]|r A hollow voice says: Plugh.") == true, "notice shows in the open room")
assert(#recorded == before + 1 and recorded[#recorded][1] == "system", "and is kept in the system room")
assert(win.transient[#win.transient].msg:find("Plugh"), "shown at once")
win.transient = {}
-- sending: plain text goes to the room, slash goes to the command runner
win.composer._text = "hi all"; win.composer._s.OnEnterPressed(win.composer)
assert(sentTo[1] == "general:hi all" and win.composer._text == "")
win.composer._text = "/rbring"; win.composer._s.OnEnterPressed(win.composer)
assert(slashed[1] == "/rbring")
-- room switch and refresh only for the shown room
history.system = { { sender = "System", msg = "Welcome", ts = "12:01" } }
win.pubList.rows[1]._s.OnClick()
assert(ns.chatWindowRoom == "system" and win.cards[1].text._text == "Welcome" and win.cards[1].name._shown == false)
local before = #win.transient
ns.RefreshChatWindow("general")
assert(#win.transient == before, "other room does not redraw")
-- whispers: DM threads join the room list, incoming ones echo inline while you watch another room
RedBookDB.chatDMs = { Sherry = { name = "Sherry Pearl", isBNet = true, bnAccountID = 7, unreadCount = 5, lastUpdate = 10 } }
history["dm:bn:7"] = { { sender = "Sherry Pearl", msg = "ok", ts = "14:38" } }
ns.RefreshChatWindow()
assert(win.dmList.rows[1] and win.dmList.rows[1].txt._text:find("Sherry Pearl"), "dm thread listed")
-- update indicators: heartbeat on the whisper row, the section header, the banner; channels without unread stay calm
assert(win.dmList.rows[1].beat.playing == true and win.dmList.rows[1].badge._text:find("5"), "whisper row heartbeat and count")
assert(win.dmList.headBeat.playing == true and win.dmList.title._text:find("DIRECT MESSAGES") and win.dmList.title._text:find("5"), "header")
assert(win.banner.pingBeat.playing == true and win.banner.ping._shown == true, "banner ping")
assert(not win.chList.rows[1].beat.playing and win.chList.headBeat.playing ~= true, "no glow without unread")
RedBookDB.chatUnread.general = 3
ns.RefreshChatWindow("system")
ns.chatWindowRoom = "system"; ns.RefreshChatWindow()
assert(win.chList.rows[1].beat.playing == true and win.chList.rows[1].badge._text:find("3"), "channel with unread glows and counts")
RedBookDB.chatUnread.general = 0
RedBookDB.chatHeartbeatDM = false
ns.RefreshChatWindow()
assert(win.dmList.rows[1].beat.playing ~= true and win.banner.ping._shown == false, "toggle turns the heartbeat off")
RedBookDB.chatHeartbeatDM = nil
ns.RefreshChatWindow()
assert(win.dmList.rows[1].beat.playing == true)
win.dmList.rows[1]._s.OnClick()
assert(ns.chatWindowRoom == "dm:bn:7" and win.cards[1].text._text == "ok" and RedBookDB.chatDMs.Sherry.unreadCount == 0)
ns.chatWindowRoom = "general"; ns.RefreshChatWindow()
ns.RefreshChatWindow("dm:bn:7", { sender = "Sherry Pearl", msg = "hey", ts = "14:39" })
assert(win.cards[2] and win.cards[2].text._text == "hey" and win.cards[2].name._text:find("[Whisper]", 1, true))
local count = #win.transient
ns.RefreshChatWindow("dm:bn:7", { sender = "Neos Trinity", msg = "mine", ts = "14:39" })
assert(#win.transient == count, "own outgoing whisper is not echoed as incoming")
-- minimize and restore
win.msgBox._shown = true; win.left._shown = true
win.minimize._s.OnClick(); assert(win.minimized == true and win.msgBox._shown == false)
win.minimize._s.OnClick(); assert(win.minimized == false and win.msgBox._shown == true)
-- guild members pane: shown by default, online first, a toggle hides it and the window narrows again
assert(win.membersShown == true and win.members._shown == true, "members pane on by default")
local pane = win.members
assert(pane.rows[1].member.name == "Neos" and pane.rows[2].member.name == "Pat" and pane.rows[3].member.name == "Sherry", "online first")
assert(pane.count._text:find("2") and pane.count._text:find("3"), pane.count._text)
local widthBefore = 0
win.GetWidth = function() return widthBefore end
widthBefore = 900
local setWidth
win.SetWidth = function(_, w) setWidth = w end
win.membersBtn._s.OnClick()
assert(win.membersShown == false and win.members._shown == false and RedBookDB.chatWindow.showMembers == false, "toggle hides the pane")
assert(setWidth == 900 - 220, "window narrows by the pane width: " .. tostring(setWidth))
win.membersBtn._s.OnClick()
assert(win.membersShown == true and win.members._shown == true and setWidth == 900 + 220, "window widens again: " .. tostring(setWidth))
-- clicking a member opens the direct message room; a waiting whisper from a member beats on their row
pane.rows[2]._s.OnClick(pane.rows[2], "LeftButton")
assert(ns.chatWindowRoom == "dm:Pat" and RedBookDB.chatDMs.Pat, "click opens the DM")
RedBookDB.chatDMs.Pat.unreadCount = 3
ns.RefreshChatMembers(true)
assert(pane.rows[2].beat.playing == true and pane.rows[2].badge._text:find("3") and not pane.rows[1].beat.playing, "member row heartbeat")
RedBookDB.chatDMs.Pat.unreadCount = 0
ns.RefreshChatMembers(true)
assert(pane.rows[2].beat.playing ~= true)
-- search filters the list
pane.search.GetText = function() return "sher" end
ns.RefreshChatMembers()
assert(pane.rows[1].member.name == "Sherry" and not pane.rows[2]._shown)
pane.search.GetText = function() return "" end
ns.RefreshChatMembers()

-- friends come first, above the guild; without a guild they are the whole list
ns.GetChatFriends = function() return {
    { name = "Ben", online = true, level = 30, zone = "Barrens", classFile = "HUNTER", rank = "Friend", isFriend = true },
    { name = "Zed", online = false, level = 0, zone = "", classFile = "", rank = "Friend", isFriend = true },
} end
ns.RefreshChatMembers()
assert(pane.rows[1].member.name == "Ben" and pane.rows[2].member.name == "Zed" and pane.rows[3].member.name == "Neos", "friends above the guild list")
assert(pane.title._text:find("FRIENDS & GUILD"), pane.title._text)
local guildMembers = ns.GetChatGuildMembers
ns.GetChatGuildMembers = function() return {} end
ns.RefreshChatMembers()
assert(pane.rows[1].member.name == "Ben" and pane.rows[2].member.name == "Zed" and not pane.rows[3]._shown, "solo: friends only")
assert(pane.title._text:find("FRIENDS") and not pane.title._text:find("GUILD"))
assert(pane.count._text:find("1") and pane.count._text:find("2"), pane.count._text)
ns.GetChatFriends = function() return {} end
ns.RefreshChatMembers()
assert(pane.empty._shown and pane.empty._text:find("Add Friend"), "an empty list says how to add friends")
ns.GetChatFriends = nil
ns.GetChatGuildMembers = guildMembers
ns.RefreshChatMembers()
ns.chatWindowRoom = "general"; ns.RefreshChatWindow()
win.GetWidth = nil; win.SetWidth = nil

-- the book's header buttons are in the chat window too
local used = {}
ns.ShowTutorial = function() used.help = true end
ns.CreateSettingsModal = function() used.settings = true end
ns.RequestHistorySync = function() used.sync = true end
win.helpBtn._s.OnClick(); win.settingsBtn._s.OnClick(); win.syncBtn._s.OnClick()
assert(used.help and used.settings and used.sync, "header buttons work")

-- replace Blizzard: hidden only while the window is open; keys bound
SlashCmdList.REDBOOKCHAT("blizzard on")
assert(RedBookDB.chatWindow.hideBlizzard and ChatFrame1._alpha == 0 and ChatFrame1Tab._alpha == 0)
assert(bound:find("ENTER>RedBookChatWinEnter") and bound:find("SLASH>RedBookChatWinSlash"), bound)
win.close._s.OnClick()
assert(ChatFrame1._alpha == 1 and bound == "CLEARED", "Blizzard chat comes back when the window closes")
ns.SetChatWindowShown(true)
assert(ChatFrame1._alpha == 0, "hidden again on reopen")
-- Red Book no longer touches Blizzard's chat box for guild commands (the game blocks the Enter that follows)
assert(ns.OpenBlizzardCommand == nil)
SlashCmdList.REDBOOKCHAT("blizzard off")
assert(ChatFrame1._alpha == 1)
-- the Enter / slash catcher buttons focus the composer
RedBookChatWinSlash._s.OnClick()
assert(win.composer._text == "/")
-- minimized with "keep Blizzard chat hidden" on: stays hidden, Enter / slash restore the window
SlashCmdList.REDBOOKCHAT("blizzard on")
RedBookDB.chatWindow.keepBlizzardHidden = true
win.minimize._s.OnClick()
assert(win.minimized == true and ChatFrame1._alpha == 0 and bound:find("ENTER>RedBookChatWinEnter"), "hidden while minimized")
RedBookChatWinEnter._s.OnClick()
assert(win.minimized == false and ChatFrame1._alpha == 0, "Enter restores the minimized window")
win.minimize._s.OnClick(); RedBookChatWinSlash._s.OnClick()
assert(win.minimized == false and win.composer._text == "/", "slash restores the minimized window")
RedBookDB.chatWindow.keepBlizzardHidden = nil
SlashCmdList.REDBOOKCHAT("blizzard off")
assert(ChatFrame1._alpha == 1)
-- width handle on the minimized bar
win.minimize._s.OnClick()
assert(win.compactGrip._shown == true, "handle shown while minimized")
win.compactGrip._s.OnMouseDown(win.compactGrip, "LeftButton")
win.GetWidth = function() return 450 end
win.compactGrip._s.OnMouseUp(win.compactGrip)
assert(RedBookDB.chatWindow.compactWidth == 450, "width remembered")
local sized
win.SetSize = function(_, w) sized = w end
win.minimize._s.OnClick(); assert(win.compactGrip._shown == false)
win.minimize._s.OnClick(); assert(sized == 450, "minimizing again uses the chosen width")
win.minimize._s.OnClick()
win.minimize._s.OnClick()
win.compact, win.minimized = nil, nil

-- swap is the default (nothing saved): opening the chat window hides Blizzard's, closing it brings it back
RedBookDB.chatWindow.hideBlizzard = nil
ns.SetChatWindowShown(false)
ns.SetChatWindowShown(true)
assert(ChatFrame1._alpha == 0, "swap by default")
ns.SetChatWindowShown(false)
assert(ChatFrame1._alpha == 1, "closing restores Blizzard chat")
-- the Red Book button is the front door: left-click toggles chat, and carries the unread badge and the heartbeat
local button = CreateFrame("Button", "RedBookMinimapButton")
button.ring = CreateFrame("Frame"); button.chatBadge = CreateFrame("Frame"); button.chatBadgeBack = CreateFrame("Frame"); button.ping = CreateFrame("Frame")
button.pingBeat = ns.MakeBeat(button.ping, "heart")
ns.minimapBtn = button
ns.CreateChatLauncher()
ns.ToggleChatWindow()
assert(win._shown == true and ChatFrame1._alpha == 0, "button opens Red Book chat and hides Blizzard's")
ns.ToggleChatWindow()
assert(win._shown == false and ChatFrame1._alpha == 1, "button again restores Blizzard's chat")
RedBookDB.chatUnread = { general = 0 }
RedBookDB.chatDMs.Sherry.unreadCount = 2
ns.UpdateChatLauncher()
assert(button.pingBeat.playing == true and button.ping._shown == true, "button heartbeat while a whisper waits")
RedBookDB.chatDMs.Sherry.unreadCount = 0
ns.UpdateChatLauncher()
assert(button.pingBeat.playing ~= true)

-- the book's Chat page stands in for the window: window hides, Blizzard stays hidden, window returns on any other page
local book = CreateFrame("Frame"); book.compact = false
ns.bookFrame = book
ns.SetChatWindowShown(true)
assert(win._shown == true)
ns.mainPage, ns.currentFilter = "CAMP_FIRE", "CHAT"
book:Show(); ns.SyncChatWindow()
assert(win._shown == false and ChatFrame1._alpha == 0, "chat window steps aside on the Chat page; Blizzard stays hidden")
ns.currentFilter = "HOME"; ns.SyncChatWindow()
assert(win._shown == true and ChatFrame1._alpha == 0, "window comes back on another page")
ns.currentFilter = "CHAT"; ns.SyncChatWindow()
assert(win._shown == false)
-- Escape steps down: book -> chat window -> the button
assert(RedBookEscapeProxy._shown == true, "escape proxy is up while the book is open")
RedBookEscapeProxy:Hide()
assert(book._shown == false and win._shown == true and RedBookEscapeProxy._shown == true, "escape from the book lands on the chat window")
RedBookEscapeProxy:Hide()
assert(win._shown == false and ChatFrame1._alpha == 1 and RedBookEscapeProxy._shown == false, "escape from the chat window closes it and brings Blizzard back")
-- the button while the Chat page is open closes the book and the chat
ns.SetChatWindowShown(true); ns.currentFilter = "CHAT"; book:Show(); ns.SyncChatWindow()
ns.ToggleChatWindow()
assert(book._shown == false and win._shown == false and RedBookDB.chatWindow.shown == false)
-- escape can be switched off for the chat window
RedBookDB.chatWindow.escapeClosesChat = false
ns.SetChatWindowShown(true)
assert(RedBookEscapeProxy._shown == false, "no escape handling for the chat window when switched off")
RedBookDB.chatWindow.escapeClosesChat = nil
-- default (keep hidden off): minimizing brings Blizzard chat back, restoring hides it again; on keeps it hidden
ns.SetChatWindowShown(true); win.minimize._s.OnClick()
assert(win.minimized == true and ChatFrame1._alpha == 1, "Blizzard chat returns while minimized by default")
win.minimize._s.OnClick()
assert(win.minimized == false and ChatFrame1._alpha == 0, "restoring hides Blizzard chat again")
RedBookDB.chatWindow.keepBlizzardHidden = true
win.minimize._s.OnClick(); ns.ApplyBlizzardChatVisibility()
assert(ChatFrame1._alpha == 0, "kept hidden while minimized when the toggle is on")
win.minimize._s.OnClick()
-- toggle on: closing keeps Blizzard hidden, and Enter reopens the window
ns.SetChatWindowShown(false)
assert(win._shown == false and ChatFrame1._alpha == 0, "Blizzard chat stays hidden after closing when the toggle is on")
RedBookChatWinEnter._s.OnClick()
assert(win._shown == true, "Enter reopens the chat window")
RedBookDB.chatWindow.keepBlizzardHidden = nil
ns.SetChatWindowShown(false)
assert(ChatFrame1._alpha == 1, "default: closing brings Blizzard chat back")
ns.bookFrame = nil
print("CHATWIN OK")
''')
print("CHATWIN OK")
