from wow_stubs import new_runtime, load_addon_file

lua = new_runtime()
lua.execute(r'''
function Rich(w)
    w.CreateFontString = function() return Rich(NW()) end
    w.CreateTexture = function() return Rich(NW()) end
    return w
end
frames = {}
function CreateFrame(_, name) local w = Rich(NW()); if name then _G[name] = w end; frames[#frames + 1] = w; return w end
ns.MakeFlatBox = function() return Rich(NW()) end
ns.MakeFlatBtn = function() local b = Rich(NW()); b.txt = Rich(NW()); return b end
ns.CreatePillButton = ns.MakeFlatBtn
ns.CreateCard = function() local c = Rich(NW()); c.title = Rich(NW()); return c end
ns.ApplySubpanelGeometry = function() end
ns.RegisterForm = function(key, spec) forms = forms or {}; forms[key] = spec end
ns.ShowForm = function(key, arg, data) shown = { key = key, arg = arg, data = data } end
ns.AttachSecureMacro = function(button, macroFn, after)
    local overlay = button.secure or Rich(NW())
    overlay.macroFn, overlay.afterClick = macroFn, after
    button.secure = overlay
    return overlay
end
GameTooltip = NW()
function CreateColor() end
function ns.CleanName(raw) local s = tostring(raw or ""); return (s:match("^([^%-]+)") or s) end
function ns.RankKey(name) return (tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("cahouna", "kahuna")) end
ns.GetPlayerFullName = function() return "Neos" end
rank, rankIndex, ranks = "Big Cahouna", 0, 4
ns.GetGuildRank = function() return rank, rankIndex end
function GuildControlGetNumRanks() return ranks end
function GetGuildInfo() return "Social Justice" end
officer = true
ns.IsOfficer = function() return officer end
ns.QueueGuildSync = function() return true end
function IsInGuild() return true end
C_ChatInfo = { SendAddonMessage = function() end }
ns.SYNC_PREFIX = "REDBOOK_SYNC"
C_Timer.After = function() end
said = ""
function print(...) said = said .. table.concat({...}, " ") .. "\n" end
function strsplit(sep, str, n) return str end
now = 1000000
function time() return now end
clock = 50
function GetTime() return clock end
date = os.date
ns.GetBankSnapshot = function() return { items = {} }, false end
ns.InitDB()
RedBookDB.entries = {}
ns.ListMemberMarks = function() return {} end
local f = Rich(NW())
f.sidebar = NW(); f.compact = nil
ns.bookFrame = f
ns.mainPage, ns.currentFilter = "ROSTER", "RECRUIT"

-- the game
whoQueries = {}
whoRows = {}
C_FriendList = {
    SendWho = function(q) whoQueries[#whoQueries + 1] = q end,
    SetWhoToUi = function() end,
    GetNumWhoResults = function() return #whoRows end,
    GetWhoInfo = function(i) return whoRows[i] end,
}
sentChat = {}
function SendChatMessage(text, kind, lang, target) sentChat[#sentChat + 1] = { text = text, kind = kind, target = target } end
function GetChannelList() return 1, "General - Stormwind City", 0, 2, "Trade - City", 0 end
''')
for name in ("RedBook_Giving.lua", "RedBook_GivingUI.lua", "RedBook_Standing.lua", "RedBook_StandingUI.lua", "RedBook_Recruit.lua", "RedBook_RecruitUI.lua"):
    load_addon_file(lua, name)
lua.execute(r'''
local R, S = ns.Recruit, ns.Standing
local f = ns.bookFrame

-- who may recruit: everyone except the lowest rank
assert(R.CanInvite())
rank, rankIndex = "Baby Cahouna", 3; assert(not R.CanInvite(), "recruits cannot invite")
rank, rankIndex = "Baby Kahuna", 3; assert(not R.CanInvite(), "the game's own spelling works too")
rank, rankIndex = "Whoever", 3; assert(not R.CanInvite(), "the lowest rank cannot invite, whatever it is called")
rank, rankIndex = "Member", 2; assert(R.CanInvite())
rank, rankIndex = "Member", 99; assert(R.CanInvite(), "an unloaded roster is allowed")
rank, rankIndex = "Big Cahouna", 0

assert(R.Expand("<{guild}> {me} -> {name}", "Pat-Realm") == "<Social Justice> Neos -> Pat")

-- scanner: a click sends one /who, keeps only unguilded players, and is throttled
local ok = R.Scan()
assert(ok and #whoQueries == 1 and whoQueries[1] == "1-80", whoQueries[1])
R.Config().extra = "c-\"Mage\""
assert(R.Query() == "1-80 c-\"Mage\"")
R.Config().extra = ""
local again, why = R.Scan()
assert(not again and why:find("already"), "no second scan while one runs")
whoRows = {
    { fullName = "Alpha", fullGuildName = "", level = 20, raceStr = "Orc", classStr = "Mage", area = "Orgrimmar", filename = "MAGE" },
    { fullName = "Beta", fullGuildName = "Other Guild", level = 30, raceStr = "Human", classStr = "Priest", area = "Stormwind", filename = "PRIEST" },
    { fullName = "Neos", fullGuildName = "", level = 28, raceStr = "Orc", classStr = "Warrior", area = "Stormwind", filename = "WARRIOR" },
    { fullName = "Gamma", fullGuildName = "", level = 44, raceStr = "Troll", classStr = "Hunter", area = "Barrens", filename = "HUNTER" },
}
for _, frame in ipairs(frames) do if frame._s and frame._s.OnEvent then frame._s.OnEvent(frame, "WHO_LIST_UPDATE") end end
local list = R.Visible()
assert(#list == 2 and list[1].name == "Gamma" and list[2].name == "Alpha", "unguilded only, you excluded, highest level first")
assert(R.total == 4 and not R.scanning)
local early, wait = R.Scan()
assert(not early and wait:find("Wait"), "throttled")
clock = clock + 7
assert(R.ScanWait() == 0)

-- the view: Invite types /ginvite into the game's chat box, a banned name has no working Invite
ns.RenderRecruitTab(f)
local card = f.recruitPanel.scanCard
local rows = card.list.rows
assert(#rows >= 2)
secureCalls = {}
ns.ShowSecureCommand = function(text) secureCalls[#secureCalls + 1] = text; return true end
rows[1].pool[1]._s.OnClick()
assert(secureCalls[1] == "/ginvite Gamma", tostring(secureCalls[1]))
assert(R.Contact("Gamma").invited, "an invite is remembered")
S.Ban("Alpha", "Scammed a member", 0)
ns.RenderRecruitTab(f)
assert(card.list.rows[2].pool[1].txt._text:find("Banned"))
card.list.rows[2].pool[1]._s.OnClick()
assert(#secureCalls == 1, "no invite for a banned name")

-- whisper once
assert(R.Whisper("Gamma"))
assert(sentChat[1].kind == "WHISPER" and sentChat[1].target == "Gamma" and sentChat[1].text:find("Hi Gamma!") and sentChat[1].text:find("Social Justice"))
local twice, err = R.Whisper("Gamma")
assert(not twice and err:find("already"), "never whispered twice")
sentChat = {}

-- skip hides a row
R.Skip("Gamma")
assert(#R.Visible() == 1)

-- the ad: one every 30 seconds, only by a call from a click
assert(R.AdChannelName() == "General")
assert(R.PostAd())
assert(sentChat[1].kind == "CHANNEL" and sentChat[1].target == 1 and sentChat[1].text:find("Social Justice") and sentChat[1].text:find("Neos"))
local soon, soonWhy = R.PostAd()
assert(not soon and soonWhy:find("Wait"))
now = now + 29; assert(R.AdWait() == 1 and not R.PostAd())
now = now + 2; assert(R.AdWait() == 0 and R.PostAd() and #sentChat == 2)
assert(R.CycleAdChannel() == "Trade")
now = now + 31
assert(R.PostAd() and sentChat[3].target == 2)
R.Config().ad = string.rep("x", 300)
now = now + 31
local long, longWhy = R.PostAd()
assert(not long and longWhy:find("too long") and #sentChat == 3)
R.Config().ad = R.DEFAULT_AD
R.Config().adChannel = "Nowhere"
now = now + 31
local gone, goneWhy = R.PostAd()
assert(not gone and goneWhy:find("not in the Nowhere"))
R.Config().adChannel = nil

-- the ad view and the forms
f.recruitPanel.mode = "AD"
ns.RenderRecruitTab(f)
assert(f.recruitPanel.adCard._shown and not f.recruitPanel.scanCard._shown)
assert(forms.RECRUIT_FILTER.onAccept({ min = 10, max = 5 }) == false)
assert(forms.RECRUIT_FILTER.onAccept({ min = 10, max = 40, extra = "z-\"Barrens\"" }) ~= false and R.Query() == "10-40 z-\"Barrens\"")
assert(forms.RECRUIT_AD.onAccept({ text = string.rep("y", 200) .. string.rep("{guild}", 5) }) == false, "an ad that grows past 255 is refused")
assert(forms.RECRUIT_AD.onAccept({ text = "Join {guild}!" }) ~= false and R.AdText() == "Join Social Justice!")

-- a recruit-rank member gets no tools
rank, rankIndex = "Baby Cahouna", 3
ns.RenderRecruitTab(f)
local n = #whoQueries
local denied = R.Scan()
assert(not denied and #whoQueries == n)
assert(not R.Whisper("Delta") and not R.PostAd())
print("RECRUIT OK")
''')
print("RECRUIT OK")
