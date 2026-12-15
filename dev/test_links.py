from wow_stubs import new_runtime, source_slice

lua = new_runtime()
code = source_slice("RedBook_Forms.lua", "-- Clickable links in chat cards", "-- Title banner used by Red Book windows")
lua.execute(r'''
refs, inserted = {}, {}
hooks = {}
function hooksecurefunc(a, b, c)
    if type(a) == "string" then hooks[a] = b else hooks[b] = c end
end
function ChatEdit_InsertLink() end
ChatFrameUtil = { InsertLink = function() end }
activeBlizzard = nil
function ChatEdit_GetActiveWindow() return activeBlizzard end
clock = 100
function GetTime() return clock end
RedBookDB = { chatWindow = {} }
function SetItemRef(data, link, button) refs[#refs + 1] = { data = data, link = link, button = button } end
modified = false
function IsModifiedClick(name) return name == "CHATLINK" and modified end
GameTooltip = NW()
tips = {}
GameTooltip.SetHyperlink = function(_, data) tips[#tips + 1] = data end
''' + code + r'''
local item = "|cnIQ2:|Hitem:13510::::::::60:::::|h[Flask of the Titans]|h|r"
local plain = "just [brackets] and a | pipe, no links"

-- messages with links get a message frame over their text; the font string stays as the (invisible) measuring stick
local row = CreateFrame("Frame")
row.GetScript = function(self, name) return self._s and self._s[name] end
local fs = NW()
fs.alpha = 1
fs.SetAlpha = function(self, a) self.alpha = a end
assert(ns.LayoutLinkText(row, fs, "buy " .. item .. " now", "GameFontHighlight") == true)
local smf = row._rbLinkText
assert(smf and smf._shown and fs.alpha == 0, "frame shown, text measured but hidden")
assert(ns.LayoutLinkText(row, fs, plain, "GameFontHighlight") == false and smf._shown == false and fs.alpha == 1, "plain text goes back to the font string")
assert(ns.LayoutLinkText(row, fs, item, "GameFontHighlight") == true and row._rbLinkText == smf and smf._shown == true, "the frame is reused")
assert(ns.LayoutLinkText(row, fs, nil, "GameFontHighlight") == false)

-- text with < > & is escaped for the HTML frame
local escaped
smf.SetText = function(_, value) escaped = value end
ns.LayoutLinkText(row, fs, "<Guild> a&b " .. item, "GameFontHighlight")
assert(escaped:find("&lt;Guild&gt; a&amp;b", 1, true) and escaped:find("|Hitem:13510", 1, true), escaped)

-- the setting turns it off; any error switches it off for the session and the plain text shows
RedBookDB.chatInlineLinks = false
assert(ns.LayoutLinkText(row, fs, item, "GameFontHighlight") == false and fs.alpha == 1 and smf._shown == false)
RedBookDB.chatInlineLinks = nil
local row2 = CreateFrame("Frame")
local realCreate = CreateFrame
CreateFrame = function() error("boom") end
assert(ns.LayoutLinkText(row2, fs, item, "GameFontHighlight") == false and ns.linkFramesBroken == true and fs.alpha == 1)
CreateFrame = realCreate
assert(ns.linkFramesError and ns.linkFramesError:find("boom"), "the reason is kept for /rbdiag")
assert(ns.LayoutLinkText(row, fs, item, "GameFontHighlight") == false, "stays off for the session")
ns.linkFramesBroken = nil
-- a frame type without SetHyperlinksEnabled still works (that call is optional)
CreateFrame = function() local f = realCreate(); f.SetHyperlinksEnabled = false; return f end
local row3 = realCreate()
row3.GetScript = function() end
assert(ns.LayoutLinkText(row3, fs, item, "GameFontHighlight") == true and ns.linkFramesBroken == nil, "missing optional method")
CreateFrame = realCreate
assert(ns.LayoutLinkText(row, fs, item, "GameFontHighlight") == true)
smf.SetText = nil

-- hover shows the real tooltip, a plain click opens the link
local data = "item:13510::::::::60:::::"
smf._s.OnHyperlinkEnter(smf, data, item)
assert(tips[1] == data, tips[1])
smf._s.OnHyperlinkClick(smf, data, item, "LeftButton")
assert(refs[1].data == data and refs[1].link == item and refs[1].button == "LeftButton")

-- hovering a trade skill (or player / channel) link must not ask the tooltip, which opens their skill window; clicking still works
local tipsBefore = #tips
smf._s.OnHyperlinkEnter(smf, "trade:Player-1-ABC:2550:300:300:ABCD", "[Cooking]")
smf._s.OnHyperlinkEnter(smf, "player:Name:123", "[Name]")
assert(#tips == tipsBefore, "no tooltip request for non-tooltip links")
smf._s.OnHyperlinkClick(smf, "trade:Player-1-ABC:2550:300:300:ABCD", "[Cooking]", "LeftButton")
assert(refs[#refs].data:find("^trade:"), "a click on a trade link still opens it")
refs[#refs] = nil

-- tooltip-type links are shown directly, so a second click on the same link does not close it (Blizzard's toggle)
local shownLinks = {}
ItemRefTooltip = NW()
ItemRefTooltip.SetHyperlink = function(_, d) shownLinks[#shownLinks + 1] = d end
ItemRefTooltip.IsShown = function() return true end
function ShowUIPanel() end
smf._s.OnHyperlinkClick(smf, data, item, "LeftButton")
smf._s.OnHyperlinkClick(smf, data, item, "LeftButton")
assert(#shownLinks == 2 and shownLinks[2] == data and #refs == 1, "no toggling through SetItemRef")
smf._s.OnHyperlinkClick(smf, "player:Bob", "[Bob]", "LeftButton")
assert(#refs == 2 and refs[2].data == "player:Bob", "player links still use SetItemRef")
ItemRefTooltip = nil

-- hover is handed to the card (the book's row toolbar)
local entered = 0
row._s = row._s or {}
row._s.OnEnter = function() entered = entered + 1 end
smf._s.OnEnter(smf)
assert(entered == 1, "card OnEnter forwarded")

-- shift-click goes to the composer when one is visible
local composer = NW()
composer.focus = false
composer.IsShown = function() return true end
composer.HasFocus = function(self) return self.focus end
composer.Insert = function(_, text) inserted[#inserted + 1] = text end
composer.SetFocus = function(self) self.focus = true end
ns.RegisterChatComposer(composer)
modified = true
smf._s.OnHyperlinkClick(smf, data, item, "LeftButton")
assert(inserted[1] == item and #refs == 2, "shift-click inserts the full link instead of opening")
modified = false

-- bag shift-click path only inserts when you are typing in a Red Book composer
composer.focus = false
assert(ns.InsertIntoComposer("x", true) == false)
composer.focus = true
assert(ns.InsertIntoComposer("[bag item]", true) == true and inserted[2] == "[bag item]")

-- both client routes are hooked; the hook inserts only into a focused Red Book composer
assert(hooks.ChatEdit_InsertLink and hooks.InsertLink, "both hook names")
StackSplitFrame = NW()
StackSplitFrame._shown = true
hooks.InsertLink("|Hitem:1|h[A]|h")
assert(inserted[3] == "|Hitem:1|h[A]|h")
assert(StackSplitFrame._shown == false, "the stack-split dialog the bag opens is closed again")
hooks.ChatEdit_InsertLink("|Hitem:1|h[A]|h")
assert(#inserted == 3, "the same link twice in 0.3s (both routes) inserts once")
clock = 101
activeBlizzard = NW()
hooks.InsertLink("|Hitem:2|h[B]|h")
assert(#inserted == 3, "Blizzard's own open box wins")
activeBlizzard = nil
composer.focus = false
hooks.InsertLink("|Hitem:3|h[C]|h")
assert(#inserted == 3, "nothing focused and Blizzard chat visible: do nothing (keeps shift-click stack splitting)")

-- replace-Blizzard mode: no other box exists, so the window composer takes it, unfocused or minimized
local winComposer = NW()
winComposer.Insert = function(_, text) inserted[#inserted + 1] = text end
winComposer.SetFocus = function() end
RedBookChatWindow = NW()
RedBookChatWindow._shown = true
RedBookChatWindow.composer = winComposer
RedBookDB.chatWindow.hideBlizzard = true
clock = 102
hooks.InsertLink("|Hitem:4|h[D]|h")
assert(inserted[#inserted] == "|Hitem:4|h[D]|h")
''')
import builtins
builtins.print("LINKS OK")
