from wow_stubs import new_runtime, load_addon_file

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
ns.RegisterForm = function(key, spec) forms = forms or {}; forms[key] = spec end
ns.ShowForm = function(key, arg, data) shown = { key = key, arg = arg, data = data } end
GameTooltip = NW()
function CreateColor() end
function ns.CleanName(raw) local s = tostring(raw or ""); return (s:match("^([^%-]+)") or s) end
ns.GetPlayerFullName = function() return "Neos" end
officer = true
ns.IsOfficer = function() return officer end
ns.QueueGuildSync = function() return true end
function IsInGuild() return true end
C_ChatInfo = { SendAddonMessage = function() end }
ns.SYNC_PREFIX = "REDBOOK_SYNC"
C_Timer.After = function(_, fn) fn() end
function print(...) said = (said or "") .. table.concat({...}, " ") .. "\n" end
function strsplit(sep, str, n) return str end
time = os.time; date = os.date
ns.GetBankSnapshot = function() return { items = {} }, false end
ns.InitDB()
RedBookDB.entries = {}
ns.ListMemberMarks = function() return { { name = "Troll", tag = "NOINVITE", note = "ninja", by = "Boss", ts = 100 } } end
local f = Rich(NW())
f.sidebar = NW(); f.compact = nil
ns.bookFrame = f
ns.mainPage, ns.currentFilter = "ROSTER", "STANDING"
''')
for name in ("RedBook_Giving.lua", "RedBook_GivingUI.lua", "RedBook_Standing.lua", "RedBook_StandingUI.lua"):
    load_addon_file(lua, name)
lua.execute(r'''
local f = ns.bookFrame
local S = ns.Standing
local function Mode(key) f.standingPanel.mode = key; ns.RenderStandingTab(f) end

-- empty states render in every mode
ns.RenderStandingTab(f)
assert(f.standingPanel._shown)
for _, key in ipairs({ "BANS", "DISCIPLINE", "TRIALS" }) do Mode(key) end

-- forms feed the logic
assert(forms.STAND_BAN.onAccept({ name = "Griefer", reason = "Scam", days = nil, alts = "Alt1" }) ~= false)
assert(forms.STAND_BAN.onAccept({ name = "", reason = "x" }) == false)
assert(forms.STAND_ACT.onAccept({ name = "Pat", level = 2, reason = "Rude" }) ~= false)
assert(forms.STAND_ACT.onAccept({ name = "Pat", level = 9, reason = "Rude" }) == false)
assert(forms.STAND_ACT.onAccept({ name = "Pat", level = 4, reason = "Ninja", days = 3 }) ~= false)
assert(forms.STAND_TRIAL.onAccept({ name = "Sherry", days = 14, note = "Mage" }) ~= false)
assert(forms.STAND_TRIAL.onAccept({ name = "Bob", days = 500 }) == false)
assert(forms.STAND_EXTEND.onAccept({ days = 7 }, "Sherry") ~= false)
assert(forms.STAND_EXTEND.onAccept({ days = 7 }, "Nobody") == false)
for _, key in ipairs({ "BANS", "DISCIPLINE", "TRIALS" }) do Mode(key) end

-- row buttons work: lift the ban, resolve the warning, pass the trial
Mode("BANS")
local rows = f.standingPanel.card.list.rows
assert(rows[1]._shown and rows[1].pool[1]._s.OnClick)
rows[1].pool[1]._s.OnClick()
assert(S.IsBanned("Griefer") == nil)
Mode("DISCIPLINE")
local list = f.standingPanel.card.list.rows
list[1].pool[1]._s.OnClick()
assert(S.ListActions()[1].resolved == true)
Mode("TRIALS")
local trialRows = f.standingPanel.card.list.rows
assert(trialRows[1].pool[1] and trialRows[1].pool[3], "pass / extend / fail")
trialRows[1].pool[1]._s.OnClick()
assert(S.ListTrials()[1].status == "PASSED")
Mode("TRIALS")

-- import button
Mode("BANS")
f.standingPanel.card.importMarks._s.OnClick()
assert(S.IsBanned("Troll") and said:find("Imported 1 ban"))

-- non-officers see nothing private
officer = false
for _, key in ipairs({ "BANS", "DISCIPLINE", "TRIALS" }) do Mode(key) end
assert(f.standingPanel.card.addBan._shown == false and f.standingPanel.summary._text == "")
officer = true

-- refresh hook and hide
ns.RefreshStandingView()
ns.HideStandingPanels(f)
assert(f.standingPanel._shown == false)
assert(SlashCmdList.REDBOOKSTAND ~= nil)
print = nil
''')
import builtins
builtins.print("STANDING UI OK")
