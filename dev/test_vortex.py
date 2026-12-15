from wow_stubs import new_runtime, load_addon_file

lua = new_runtime()
lua.execute(r'''
ns.InitDB = function() RedBookDB = RedBookDB or {} end
inCombat = false
function InCombatLockdown() return inCombat end
UIErrorsFrame = { AddMessage = function(_, text) warned = text end }

-- a small fake of the frames the module talks to
function F(name, kind, parent)
    local f = { _name = name, _kind = kind or "Button", _shown = true, _alpha = 1, _parent = parent, _kids = {}, _mouse = true, _protected = false }
    function f.GetName(s) return s._name end
    function f.GetObjectType(s) return s._kind end
    function f.IsShown(s) return s._shown end
    function f.IsForbidden() return false end
    function f.IsProtected(s) return s._protected end
    function f.GetParent(s) return s._parent end
    function f.GetChildren(s) return unpack(s._kids) end
    function f.GetAlpha(s) return s._alpha end
    function f.SetAlpha(s, a) s._alpha = a end
    function f.IsMouseEnabled(s) return s._mouse end
    function f.EnableMouse(s, v) s._mouse = v end
    function f.GetLeft(s) return s._x or 0 end
    function f.GetTop(s) return s._y or 0 end
    if parent then table.insert(parent._kids, f) end
    if name then _G[name] = f end
    return f
end
function hooksecurefunc(frame, method, fn)
    local orig = frame[method]
    frame[method] = function(s, ...) orig(s, ...); fn(s, ...) end
end

MicroMenu = F("MicroMenu", "Frame")
F("CharacterMicroButton", "Button", MicroMenu)
local spell = F("SpellbookMicroButton", "Button", MicroMenu); spell._shown = false
F("QuestLogMicroButton", "Button", MicroMenu)
F("AchievementMicroButton", "Button", nil)          -- parentless: not on screen
F("ExtraMicroButton", "Button", MicroMenu)

clicks, hovers = {}, {}
ns.RingKit = {
    SafeGetName = function(f) return f._name end,
    ResolveIconTexture = function(f) if f._name == "ExtraMicroButton" then return nil end return { tex = "icon-" .. f._name } end,
    IsValidAddonIcon = function(spec) return type(spec) == "table" and spec.tex ~= nil end,
    MakeProxy = function(parent, name, template)
        local p = NW(); p._name = name; p._template = template; p._attr = {}; _G[name] = p
        p.SetAttribute = function(self, k, v) self._attr[k] = v end
        return p
    end,
    ApplyProxyIcon = function(proxy, spec) proxy.spec = spec end,
    SetProxyBorder = function() end,
    ForwardTargetClick = function(proxy, button) clicks[#clicks + 1] = proxy.target._name end,
    ForwardTargetHover = function(proxy, entered) hovers[#hovers + 1] = entered end,
}
closedAll = 0
ns.SetButtonBagOpen = function(open) if not open then closedAll = closedAll + 1; ns.Vortex.CloseAll(true) end end
ns.buttonBag = NW()
ns.MakeBeat = function() return { Start = function() end, Stop = function() end } end
''')
load_addon_file(lua, "RedBook_Vortex.lua")
lua.execute(r'''
local V = ns.Vortex
local function names(list) local out = {} for _, e in ipairs(list) do out[#out + 1] = e.name end return table.concat(out, ",") end

-- the Menu Bar: canonical order first, then other buttons found inside the bar; hidden and parentless ones are skipped
local menu = V.Bars()[1]
assert(menu.key == "MENU", menu.key)
local found = V.CollectButtons(menu, nil)
assert(names(found) == "CharacterMicroButton,QuestLogMicroButton,ExtraMicroButton", names(found))
assert(found[1].icon.tex == "icon-CharacterMicroButton" and found[1].iconSource == "button")
assert(found[3].iconSource == "fallback", "unreadable icons fall back to a generic one")
assert(found[1].label == "Character Info" and found[2].label == "Quest Log", "readable tooltip names")
assert(found[1].portrait == "player" and not found[2].portrait, "the Character button shows your live portrait")

-- the Addons hub: its buttons come from the ring scan, laid out as a C that opens toward the main ring
local addonTargets = {}
for i = 1, 6 do
    local target = F("AddonButton" .. i, "Button")
    addonTargets[i] = { target = target, name = "Addon " .. i, icon = { tex = "x" } }
end
local addonHub = { key = "ADDONS", name = "Addons", bar = { key = "ADDONS", name = "Addons", provider = function() return addonTargets end } }
local mainHub = NW(); mainHub.ringAngle = 0; mainHub.ringRadius = 54
assert(V.OpenSub(addonHub, mainHub) == true and V.IsSubRingOpen())
for i = 1, 6 do
    local p = _G["RedBookVortexSecure" .. i]
    assert(p.cleanName == "Addon " .. i and p.subX and p.subY, "addon proxies are placed")
    local dist = math.sqrt((54 + p.subX) ^ 2 + p.subY ^ 2)
    assert(dist > 90 and dist < 110, "buttons sit on an arc just outside the main ring: " .. dist)
end
V.CloseAll(true)
assert(V.AddonHubEnabled() == true)
V.Options().addonHub = false; assert(V.AddonHubEnabled() == false); V.Options().addonHub = nil

-- hubs: the Menu Bar is on by default, the + button can be switched off
local hubs = V.GetHubs()
assert(#hubs == 2 and hubs[1].key == "MENU" and hubs[2].key == "ADD")
V.Options().showAdd = false
assert(#V.GetHubs() == 1)
V.Options().showAdd = nil
V.SetOption("MENU", "hub", false); assert(#V.GetHubs() == 1 and V.GetHubs()[1].key == "ADD")
V.SetOption("MENU", "hub", true)

-- the original bar: separate switches for out of combat and in combat; protected frames are never moved, only faded
V.SetOption("MENU", "showOut", false)
assert(MicroMenu._alpha == 0 and CharacterMicroButton._alpha == 0 and CharacterMicroButton._mouse == false, "hidden out of combat")
MicroMenu:SetAlpha(1)
assert(MicroMenu._alpha == 0, "another addon showing it again is undone")
inCombat = true; V.ApplyOriginals()
assert(MicroMenu._alpha == 1 and CharacterMicroButton._mouse == true, "shown in combat while that switch is on")
V.SetOption("MENU", "showIn", false)
assert(MicroMenu._alpha == 0, "hidden in combat too")
inCombat = false; V.SetOption("MENU", "showOut", true); V.SetOption("MENU", "showIn", true)
assert(MicroMenu._alpha == 1 and CharacterMicroButton._alpha == 1 and CharacterMicroButton._mouse == true, "everything is restored")
assert(V.Describe():find("MENU%(hub=true"))

-- combat: the ring stays closed unless allowed, with a warning
inCombat = true
assert(V.RingAllowed(true) == false and warned and warned:find("Settings > Vortex"))
V.Options().ringInCombat = true; assert(V.RingAllowed(false) == true)
V.Options().ringInCombat = nil
inCombat = false; assert(V.RingAllowed(false) == true)

-- a hub opens the bar's own ring, a click forwards to the real button and closes the rings
local hubProxy = NW(); hubProxy.ringAngle = 1
V.ActivateHub(hubs[1], hubProxy)
assert(V.IsSubRingOpen() and RedBookVortexRing._shown == true)
local sub = RedBookDB and nil
V.ActivateHub(hubs[1], hubProxy)         -- the same hub again starts closing it
RedBookVortexRing._s.OnUpdate(RedBookVortexRing, 5)
assert(not V.IsSubRingOpen() and RedBookVortexRing._shown == false, "second click closes it")
V.ActivateHub(hubs[1], hubProxy)
-- out of combat the copies are secure buttons that click the real button through the secure "click" action
local proxy1 = RedBookVortexSecure1
assert(proxy1 and proxy1._shown == true and proxy1.target._name == "CharacterMicroButton")
assert(proxy1._template == "SecureActionButtonTemplate" and proxy1._attr.type == "click" and proxy1._attr.clickbutton == proxy1.target and proxy1._attr.useOnKeyDown == nil)
assert(proxy1._s.OnClick == nil, "secure proxies get no OnClick script")
-- a button with its own secure action is mirrored, not clicked
local spellButton = F("SpellBtn", "Button"); spellButton._x = 1
local attrs = { type = "spell", spell = "Alchemy", type2 = "macro", macrotext2 = "/x" }
spellButton.GetAttribute = function(_, name) return attrs[name] end
local mirrorProxy = NW(); mirrorProxy._attr = {}; mirrorProxy.SetAttribute = function(self, k, v) self._attr[k] = v end
local plainButton = F("PlainBtn", "Button")
plainButton.GetAttribute = function() return nil end
local mode = V.Mirror(mirrorProxy, spellButton)
assert(mode == "copy:spell" and mirrorProxy._attr.spell == "Alchemy" and mirrorProxy._attr.type == "spell" and mirrorProxy._attr.macrotext2 == "/x" and mirrorProxy._attr.clickbutton == nil)
attrs = { action = 5 }
assert(V.Mirror(mirrorProxy, spellButton) == "copy:action" and mirrorProxy._attr.type == "action" and mirrorProxy._attr.action == 5 and mirrorProxy._attr.spell == nil, "stale attributes are cleared")
assert(V.Mirror(mirrorProxy, plainButton) == "click" and mirrorProxy._attr.type == "click" and mirrorProxy._attr.clickbutton == plainButton and mirrorProxy._attr.action == nil)
local before = closedAll
proxy1._s.PostClick(proxy1, "LeftButton")
assert(closedAll > before and not V.IsSubRingOpen(), "a click closes the rings")
V.Options().stayOpen = true
V.ActivateHub(hubs[1], hubProxy)
before = closedAll
RedBookVortexSecure2._s.PostClick(RedBookVortexSecure2, "LeftButton")
assert(closedAll == before and V.IsSubRingOpen(), "stay-open keeps the rings up")
V.CloseAll(true)
V.Options().stayOpen = nil

-- in combat the plain copies are used and forward the click the ordinary way
inCombat = true
V.Options().ringInCombat = true
V.ActivateHub(hubs[1], hubProxy)
local plain = RedBookVortexProxy1
assert(plain and plain._template == nil and plain._shown == true and plain.target._name == "CharacterMicroButton")
plain._s.OnClick(plain, "LeftButton")
assert(clicks[#clicks] == "CharacterMicroButton" and not V.IsSubRingOpen(), "plain copy forwards and closes")
V.Options().ringInCombat = nil
inCombat = false

-- picking and adding any bar
local bar = F("MyBar", "Frame")
local b1 = F("MyBarOne", "Button", bar); b1._x = 10; b1._y = 0
local b2 = F("MyBarTwo", "Button", bar); b2._x = 5; b2._y = 0
local b3 = F("MyBarEmpty", "Button", bar); b3._x = 20; b3._y = 0; b3.icon = { IsShown = function() return false end }
assert(V.BarFromFrame(b1) == bar, "hovering a button finds its bar")
local key, count = V.AddCustom("MyBar")
assert(key == "C1" and count == 3, tostring(key) .. tostring(count))
assert(select(2, V.AddCustom("MyBar")):find("already"), "no duplicates")
assert(select(2, V.AddCustom("NoSuchFrame")):find("no frame"))
assert(select(2, V.AddCustom("MicroMenu")):find("built in"), "built-in bars are refused")
local custom = V.Bars()[2]
assert(custom.key == "C1" and names(V.CollectButtons(custom, nil)) == "MyBarTwo,MyBarOne", "picked bars read left to right and skip empty slots")
assert(#V.GetHubs() == 3)
V.SetOption("C1", "showOut", false); assert(bar._alpha == 0 and b1._alpha == 0)
assert(V.RemoveCustom("C1") == true and bar._alpha == 1 and b1._alpha == 1 and #V.GetHubs() == 2, "removing restores the original")

-- settings are per character: a new character starts clean, the old shared set can be copied over
RedBookDB.vortex = { bars = { C9 = { hub = true, showOut = true, showIn = true } }, custom = { { key = "C9", name = "Old Bar", frameName = "MyBar" } } }
assert(V.LegacyAvailable() == true)
RedBookCharDB = {}
assert(#V.CustomList() == 0, "a new character does not inherit")
assert(#RedBookCharDB.vortex.custom == 0, "a new character starts with no added bars")
said = nil
function print(...) said = (said or "") .. table.concat({...}, " ") .. "\n" end
V.LegacyNotice()
assert(said and said:find("per character") and RedBookCharDB.vortexNoticed, "told once")
said = nil; V.LegacyNotice(); assert(said == nil, "only once")
assert(V.UseLegacy() == true and #RedBookCharDB.vortex.custom == 1 and RedBookCharDB.vortex.custom[1].key == "C9")
RedBookCharDB.vortex.custom[1].name = "Changed"
assert(RedBookDB.vortex.custom[1].name == "Old Bar", "the old set is kept untouched (a copy, not a link)")
RedBookDB.vortex = nil
assert(V.LegacyAvailable() == false and V.UseLegacy() == false)
print("VORTEX OK")
''')
print("VORTEX OK")
