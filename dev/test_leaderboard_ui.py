from wow_stubs import new_runtime, load_addon_file

# Leaderboards UI: the two boards, the statistic picker and the Top 10 on the Hearth page, on the real shared list kit.
lua = new_runtime()
lua.execute(r'''
function Rich(w)
    w.CreateFontString = function() return Rich(NW()) end
    w.CreateTexture = function() return Rich(NW()) end
    return w
end
function CreateFrame(_, name) local w = Rich(NW()); if name then _G[name] = w end; return w end
ns.MakeFlatBox = function() return Rich(NW()) end
ns.MakeFlatBtn = function() local b = Rich(NW()); b.txt = Rich(NW()); return b end
ns.CreatePillButton = ns.MakeFlatBtn
ns.CreateCard = function() local c = Rich(NW()); c.title = Rich(NW()); return c end
ns.ApplySubpanelGeometry = function() end
ns.AddEditHint = function() end
ns.ConfigureInternalPopover = function() end
ns.RegisterForm = function() end
ns.QueueGuildSync = function(m) queued = queued or {}; queued[#queued + 1] = m; return true end
ns.CleanName = function(raw) local s = tostring(raw or ""); return (s:match("^([^%-]+)") or s) end
ns.GetPlayerFullName = function() return "Neos Trinity" end
GameTooltip = NW()
StaticPopupDialogs = {}
SECRET = {}
function issecretvalue(v) return v == SECRET end
function IsInGuild() return true end
function GetGuildInfo() return "Social Justice" end
function UnitLevel() return 28 end
function UnitClass() return "Paladin", "PALADIN" end
RAID_CLASS_COLORS = { PALADIN = { r = 0.96, g = 0.55, b = 0.73 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
clock = 100
function GetTime() return clock end
function time() return 5000000 end
function print(...) said = (said or "") .. table.concat({ ... }, " ") .. "\n" end
RedBookDB = { entries = {} }

-- the game's Statistics page and guild list
local cats = {
    [10] = { name = "Kills", parent = -1, rows = { { 5, false, 101 }, { 7, false, 102 } } },
    [20] = { name = "Quests", parent = -1, rows = { { 284, false, 201 }, { 55, false, 202 } } },
    [30] = { name = "Creatures", parent = 10, rows = { { 12, false, 301 } } },
}
statNames = { [101] = "Creatures killed", [102] = "Players killed", [201] = "Quests completed", [202] = "Total deaths", [301] = "Raid bosses killed" }
function GetStatisticsCategoryList() return { 10, 20, 30 } end
function GetCategoryInfo(id) return cats[id].name, cats[id].parent end
function GetCategoryNumAchievements(id) return #cats[id].rows end
function GetStatistic(id, i) local r = cats[id].rows[i]; return r[1], r[2], r[3] end
function GetAchievementInfo(id) return id, statNames[id] end
members = { { "Freda Nobelle", 28, "WARRIOR", true }, { "Neos Trinity", 28, "PALADIN", true } }
function GetNumGuildMembers() return #members end
function GetGuildRosterInfo(i) local m = members[i]; return m[1], "Rank", 1, m[2], "", "", "", "", m[4], "", m[3] end

local f = Rich(NW())
f.sidebar = NW(); f.compact = nil
f.IsShown = function() return true end
ns.bookFrame = f
ns.mainPage, ns.currentFilter = "ROSTER", "LEADERBOARD"
''')
for name in ("RedBook_Guild.lua", "RedBook_Giving.lua", "RedBook_GivingUI.lua", "RedBook_Leaderboard.lua", "RedBook_LeaderboardUI.lua"):
    load_addon_file(lua, name)
lua.execute(r'''
local L = ns.Lead
local f = ns.bookFrame

-- nothing shared yet but my own numbers: the tab still builds
L.RefreshOwn()
ns.RenderLeaderboardTab(f)
local p = f.leadPanel
assert(p and p._shown and #p.boards == 2)
assert(p.boards[1].title._text:find("Quests completed", 1, true) and p.boards[2].title._text:find("Total deaths", 1, true), "defaults")
assert(#p.boards[1].list.rows >= 1 and p.boards[1].list.rows[1].title._text:find("Neos Trinity", 1, true) and p.boards[1].list.rows[1].title._text:find("(you)", 1, true))
assert(p.boards[1].list.rows[1].value._text:find("284", 1, true), p.boards[1].list.rows[1].value._text)
assert(p.shareBtn.txt._text:find("on", 1, true))

-- guildmates' numbers arrive
L.Store()["Freda Nobelle"] = { t = 1, v = { [201] = 235, [202] = 27, [101] = 9 } }
L.Store()["Uber Storm"] = { t = 1, v = { [201] = 104 } }
L.Changed()
ns.RenderLeaderboardTab(f)
local rows = p.boards[1].list.rows
assert(rows[1].title._text:find("Neos Trinity", 1, true) and rows[2].title._text:find("Freda Nobelle", 1, true) and rows[3].title._text:find("Uber Storm", 1, true), rows[2].title._text)
assert(rows[3].sub._text:find("not in the guild list", 1, true), "a name the roster does not know")
assert(rows[2].bar and rows[2].bar._shown ~= false, "a bar per row")
assert(p.summary._text:find("3 characters", 1, true), p.summary._text)

-- the picker: categories first, drill in, back, search, choose
L.OpenPicker(2)
local pk = ns.leadPicker
assert(pk._shown and pk.rows[1].txt._text:find("Kills", 1, true) and pk.rows[2].txt._text:find("Quests", 1, true), pk.rows[1].txt._text)
pk.rows[1]._s.OnClick()   -- into Kills
assert(pk.rows[1].txt._text:find("Back", 1, true) and pk.rows[2].txt._text:find("Creatures", 1, true) and pk.rows[2].txt._text:find("> ", 1, true)
    and pk.rows[3].txt._text:find("Creatures killed", 1, true), "drilled in: back, the child category, then the statistics here")
pk.rows[2]._s.OnClick()   -- into Creatures
assert(pk.rows[1].txt._text:find("Back", 1, true) and pk.rows[2].txt._text:find("Raid bosses killed", 1, true))
pk.rows[1]._s.OnClick()   -- back to Kills
pk.rows[1]._s.OnClick()   -- back to the top
assert(pk.rows[1].txt._text:find("Kills", 1, true), "back at the top")
pk.search._text = "deaths"; pk.search._s.OnTextChanged(pk.search)
assert(pk.rows[1].txt._text:find("Total deaths", 1, true) and not pk.rows[2]._shown, "search lists matching statistics only")
pk.search._text = "zzz"; pk.search._s.OnTextChanged(pk.search)
assert(pk.empty ~= nil)
pk.search._text = "killed"; pk.search._s.OnTextChanged(pk.search)
assert(pk.rows[1].txt._text:find("Creatures killed", 1, true))
pk.rows[1]._s.OnClick()   -- choose it for board 2
assert(not pk._shown and L.BoardStat(2) == 101)
assert(p.boards[2].title._text:find("Creatures killed", 1, true), p.boards[2].title._text)

-- sharing and asking
p.shareBtn._s.OnClick()
assert(not L.Sharing() and p.shareBtn.txt._text:find("off", 1, true))
p.shareBtn._s.OnClick()
queued = {}
p.askBtn._s.OnClick()
assert(queued[1] == "LB_ASK")
queued = {}; said = ""
p.askBtn._s.OnClick()
assert(#queued == 0 and said:find("a moment ago", 1, true), "asking is limited")

-- Top 10 on the Hearth page
local panel = Rich(NW())
local card = ns.BuildHallLeaderboard(panel)
assert(panel.lbCard == card and #card.cells == 10 and ns.HEARTH_LEADERBOARD_H == 108)
for i = 1, 8 do L.Store()["Guest " .. i] = { t = 1, v = { [201] = 100 - i } } end
L.Changed()
ns.RefreshHallLeaderboard(panel)
assert(card.stat._text:find("Quests completed", 1, true))
assert(card.cells[1]._text:find("Neos Trinity", 1, true) and card.cells[10]._text:find("Guest", 1, true) and card.cells[1]._text:find("284", 1, true), card.cells[10]._text)
assert(card.empty._text == "")
L.Store()["Neos Trinity"] = nil
for k in pairs(L.Store()) do L.Store()[k] = nil end
L.Changed()
ns.RefreshHallLeaderboard(panel)
assert(card.cells[1]._text == "" and card.empty._text:find("No numbers yet", 1, true))
card.full._s.OnClick()
assert(ns.mainPage == "ROSTER" and ns.currentFilter == "LEADERBOARD")

-- the Hearth layout: the applet takes room from the right column only when the window is tall enough, and the setting switches it off
local function layout(height)
    local hall = Rich(NW())
    hall.GetWidth = function() return 800 end
    hall.GetHeight = function() return height end
    hall.cards = {}
    for i = 1, 6 do hall.cards[i] = Rich(NW()) end
    hall.intro = Rich(NW()); hall.introH = 52
    return hall
end
local hallFrame = Rich(NW()); hallFrame.sidebar = NW()
local realBox = ns.MakeFlatBox
local boxes = {}
ns.MakeFlatBox = function() local b = realBox(); b.GetWidth = function() return 800 end; b.GetHeight = function() return boxes.height end; return b end
boxes.height = 560
local hall = ns.BuildHallView(hallFrame)
assert(hall.lbCard and hall.lbCard._shown, "a tall window has the applet")
hall.GetHeight = function() return 300 end
hall.LayoutHall(hall)
assert(not hall.lbCard._shown, "a short window hides it to leave room")
hall.GetHeight = function() return 560 end
RedBookDB.lead.hearth = false
hall.LayoutHall(hall)
assert(not hall.lbCard._shown, "the setting hides it")
RedBookDB.lead.hearth = nil
hall.LayoutHall(hall)
assert(hall.lbCard._shown)
ns.MakeFlatBox = realBox

-- hiding
ns.HideLeaderboardPanels(f)
assert(not f.leadPanel._shown)
print("LEADERBOARD UI OK")
''')
print("LEADERBOARD UI OK")


