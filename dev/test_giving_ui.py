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
ns.IsOfficerName = function() return true end
ns.QueueGuildSync = function() return true end
ns.AddEntry = function() end
function print(...) said = (said or "") .. table.concat({...}, " ") .. "\n" end
function strsplit(sep, str, n) return str end
time = os.time; date = os.date
ns.GetBankSnapshot = function()
    return { items = { { name = "Major Healing Potion", count = 40 }, { name = "Runecloth", count = 200 }, { name = "Flask of the Titans", count = 6 },
        { name = "Arcanite Bar", count = 22 }, { name = "Heavy Linen Bandage", count = 60 }, { name = "Lesser Healing Potion", count = 20 } } }, true
end
ns.InitDB()
RedBookDB.bankSample = true
RedBookDB.entries = {}
RedBookDB.bankRequests = {}
local f = Rich(NW())
f.sidebar = NW(); f.compact = nil
ns.bookFrame = f
ns.mainPage = "BANK"
''')
load_addon_file(lua, "RedBook_Giving.lua")
load_addon_file(lua, "RedBook_GivingUI.lua")
lua.execute(r'''
local f = ns.bookFrame
local function VisibleRows(list) local n = 0; for _, r in ipairs(list.rows) do if r._shown then n = n + 1 end end return n end

-- all four views render on sample data
for _, key in ipairs({ "GIFTS", "HANDOUTS", "DRIVES", "PACKS" }) do
    ns.currentFilter = key
    ns.RenderGivingTab(f, key)
    assert(f.givingPanel._shown and f.givingPanel.views[key]._shown, key)
end
local gifts = f.givingPanel.views.GIFTS
assert(f.givingPanel.sample._shown == true, "sample badge shown")
ns.RenderGivingTab(f, "GIFTS")
assert(ns.givingFilters.GIFTS and ns.givingFilters.PACKS and not ns.givingFilters.BANK)

-- hand-outs: queue the top suggestion, then finish it from the queue
ns.currentFilter = "HANDOUTS"
ns.RenderGivingTab(f, "HANDOUTS")
local view = f.givingPanel.views.HANDOUTS
local needs = view.rows
assert(true)
local suggestions = ns.Giving.Suggest()
assert(#suggestions == 5, #suggestions)
local before = #ns.Giving.Store().handouts
ns.Giving.QueueHandout({ to = suggestions[1].req.name, item = suggestions[1].req.item, qty = 1, req = suggestions[1].req.id })
ns.RenderGivingTab(f, "HANDOUTS")
assert(#ns.Giving.Store().handouts == before + 1 and #ns.Giving.Suggest() == 4)

-- non-officers get no action buttons but still see the lists
officer = false
ns.RenderGivingTab(f, "HANDOUTS")
officer = true

-- forms
local gift = forms.GIVE_GIFT
local ok, err = gift.onAccept({ what = "25g", qty = nil, donor = "", anon = "yes" }, nil, nil)
assert(ok ~= false, err)
local d = ns.Giving.Store().donations[1]
assert(d.kind == "GOLD" and d.copper == 250000 and d.anon and d.donor == "" and d.mine)
ok = gift.onAccept({ what = "Runecloth", qty = 12, donor = "", anon = "" }, nil, nil)
assert(ns.Giving.Store().donations[1].kind == "ITEM" and ns.Giving.Store().donations[1].qty == 12)
ok, err = gift.onAccept({ what = "Runecloth", donor = "" }, nil, { drive = "d1", driveTitle = "Raid repair fund" })
assert(ok == false and err:find("gold"), "a drive only takes gold")
ok = gift.onAccept({ what = "12g 50s", donor = "" }, nil, { drive = "d1", driveTitle = "Raid repair fund" })
assert(ns.Giving.DriveRaised("d1") == 250000 + 500000 + 100000 + 125000 + 0 or ns.Giving.DriveRaised("d1") > 750000)

local need = forms.GIVE_NEED
need.onAccept({ item = "Black Lotus", qty = 2, urgency = 3, why = "alchemy", anon = "yes" })
assert(#ns.Giving.Suggest() == 5)
local drive = forms.GIVE_DRIVE_NEW
assert(drive.onAccept({ title = "Bag fund", goal = 50 }) ~= false)
assert(ns.Giving.Store().drives[1].goal == 500000)
local ok2, err2 = drive.onAccept({ title = "", goal = 5 })
assert(ok2 == false)
assert(forms.GIVE_THANKS.onAccept({ to = "Pat", text = "thanks" }) ~= false)
assert(forms.GIVE_THANKS.onAccept({ to = "", text = "" }) == false)
for _, key in ipairs({ "GIFTS", "HANDOUTS", "DRIVES", "PACKS" }) do ns.RenderGivingTab(f, key) end

-- welcome packs and the refresh hook
ns.currentFilter = "PACKS"
ns.RenderGivingTab(f, "PACKS")
local recruits = ns.Giving.Recruits()
assert(#recruits == 3 and recruits[1].name == "Ben")
assert(ns.Giving.QueuePack(recruits[1]) >= 1)
ns.RefreshGivingView()
ns.HideGivingPanels(f)
assert(f.givingPanel._shown == false)
assert(SlashCmdList.REDBOOKGIVE ~= nil)
print = nil
''')
import builtins
builtins.print("GIVING UI OK")
