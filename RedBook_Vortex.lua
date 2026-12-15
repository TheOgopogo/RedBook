local addonName, ns = ...

-- The button vortex. Bars (the game's Menu Bar, the bag bar, any bar you pick) become HUBS at the end of the Red Book button
-- ring. Click a hub and the bar's buttons swirl out into a ring of their own; the rings hold copies that forward clicks and
-- tooltips to the real buttons, so nothing is moved or re-parented. Each bar also has two switches for the ORIGINAL bar:
-- show it out of combat, show it in combat (it is only made transparent and click-through, never hidden or moved, so
-- protected frames are safe).
--
-- Saved in RedBookDB.vortex = { stayOpen, ringInCombat, showAdd, bars = { KEY = { hub, showOut, showIn } }, custom = { { key, name, frameName } } }

local V = {}
ns.Vortex = V

local PI = math.pi
local MAX_CUSTOM = 8
local MAX_SUB = 30
local SPACING = 34

local MICRO_NAMES = {
    "CharacterMicroButton", "ProfessionMicroButton", "SpellbookMicroButton", "TalentMicroButton", "QuestLogMicroButton",
    "AchievementMicroButton", "GuildMicroButton", "CollectionsMicroButton", "EJMicroButton", "LFDMicroButton",
    "PVPMicroButton", "StoreMicroButton", "MainMenuMicroButton", "HelpMicroButton",
}
local BAG_NAMES = {
    "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot", "CharacterReagentBag0Slot",
}

-- Used when a button's own icon cannot be read (some modern buttons draw their art from atlases of several layers).
local FALLBACK_ICONS = {
    { "Character", "Interface\\Icons\\INV_Shirt_White_01" }, { "Profession", "Interface\\Icons\\Trade_BlackSmithing" },
    { "Spellbook", "Interface\\Icons\\INV_Misc_Book_09" }, { "Talent", "Interface\\Icons\\Ability_Marksmanship" },
    { "QuestLog", "Interface\\Icons\\INV_Misc_Map_01" }, { "Achievement", "Interface\\Icons\\Achievement_General" },
    { "Guild", "Interface\\Icons\\INV_Shirt_GuildTabard_01" }, { "Collections", "Interface\\Icons\\Ability_Mount_RidingHorse" },
    { "EJ", "Interface\\Icons\\INV_Misc_Spyglass_02" }, { "LFD", "Interface\\Icons\\INV_Misc_GroupLooking" },
    { "PVP", "Interface\\Icons\\Achievement_PVP_A_01" }, { "Store", "Interface\\Icons\\INV_Misc_Coin_01" },
    { "MainMenu", "Interface\\Icons\\INV_Misc_Gear_01" }, { "Help", "Interface\\Icons\\INV_Misc_QuestionMark" },
    { "Backpack", "Interface\\Icons\\INV_Misc_Bag_08" }, { "Bag", "Interface\\Icons\\INV_Misc_Bag_10_Blue" },
}

local BUILTIN = {
    MENU = { key = "MENU", name = "Menu Bar", icon = { tex = "Interface\\Icons\\INV_Misc_Gear_01" }, names = MICRO_NAMES, hubDefault = true,
        frame = function() return _G.MicroMenu or _G.MicroMenuContainer end },
    BAGS = { key = "BAGS", name = "Bag Bar", icon = { tex = "Interface\\Icons\\INV_Misc_Bag_08" }, names = BAG_NAMES, hubDefault = false,
        frame = function() return _G.BagsBar end },
}
local BUILTIN_ORDER = { "MENU", "BAGS" }

local ADD_HUB = { key = "ADD", name = "Add a bar", hint = "Click, then hover over any bar on screen and press Enter to add it to the ring.",
    icon = { tex = "Interface\\PaperDollInfoFrame\\Character-Plus" } }

-- ---------------------------------------------------------------------------
-- Saved settings
-- ---------------------------------------------------------------------------
local function DB()
    ns.InitDB()
    -- per character: a new character starts with the defaults (the old account-wide set is RedBookDB.vortex, see V.UseLegacy)
    RedBookCharDB = RedBookCharDB or {}
    RedBookCharDB.vortex = RedBookCharDB.vortex or {}
    local v = RedBookCharDB.vortex
    v.bars = v.bars or {}
    v.custom = v.custom or {}
    return v
end

function V.Options() return DB() end

-- The addon buttons get a hub of their own (the "Addons" ring) instead of crowding the main ring.
function V.AddonHubEnabled() return DB().addonHub ~= false end

function V.GetCfg(key)
    local v = DB()
    local cfg = v.bars[key]
    if not cfg then
        local def = BUILTIN[key]
        cfg = { hub = (def and def.hubDefault) or (not def), showOut = true, showIn = true }
        v.bars[key] = cfg
    end
    return cfg
end

function V.SetOption(key, option, value)
    V.GetCfg(key)[option] = value
    if option == "showOut" or option == "showIn" then V.ApplyOriginals() end
    if ns.buttonBag and ns.buttonBag:IsShown() and option == "hub" and ns.LayoutButtonBag then ns.LayoutButtonBag() end
end

function V.CustomList() return DB().custom end

-- ---------------------------------------------------------------------------
-- Bars and their buttons
-- ---------------------------------------------------------------------------
local customDefs = {}
local function CustomDef(entry)
    local def = customDefs[entry.key]
    if not def then
        def = { key = entry.key, name = entry.name, custom = true }
        customDefs[entry.key] = def
    end
    def.name = entry.name
    def.frameName = entry.frameName
    def.frame = function() return _G[entry.frameName] end
    return def
end

local function BarExists(def)
    if def.frame() then return true end
    for _, n in ipairs(def.names or {}) do if _G[n] then return true end end
    return false
end

function V.Builtins()
    local list = {}
    for _, key in ipairs(BUILTIN_ORDER) do list[#list + 1] = BUILTIN[key] end
    return list
end

function V.Bars()
    local list = {}
    for _, key in ipairs(BUILTIN_ORDER) do
        if BarExists(BUILTIN[key]) then list[#list + 1] = BUILTIN[key] end
    end
    for _, entry in ipairs(DB().custom) do
        local def = CustomDef(entry)
        if BarExists(def) then list[#list + 1] = def end
    end
    return list
end

local function Safe(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

local function IsButton(f)
    local kind = Safe(f.GetObjectType, f)
    return kind == "Button" or kind == "CheckButton"
end

local function FallbackIcon(name)
    for _, pair in ipairs(FALLBACK_ICONS) do
        if name:find(pair[1], 1, true) then return { tex = pair[2] } end
    end
    return { tex = "Interface\\Icons\\INV_Misc_QuestionMark" }
end

local function CopyName(frame)
    local name = ns.RingKit and ns.RingKit.SafeGetName(frame) or "?"
    return name
end

-- Readable names for tooltips (the frame names are things like QuestLogMicroButton).
local LABELS = {
    CharacterMicroButton = "Character Info", ProfessionMicroButton = "Professions", SpellbookMicroButton = "Spellbook",
    TalentMicroButton = "Talents", QuestLogMicroButton = "Quest Log", AchievementMicroButton = "Achievements",
    GuildMicroButton = "Guild", CollectionsMicroButton = "Collections", EJMicroButton = "Adventure Guide",
    LFDMicroButton = "Group Finder", PVPMicroButton = "PvP", StoreMicroButton = "Shop", MainMenuMicroButton = "Game Menu",
    HelpMicroButton = "Help", MainMenuBarBackpackButton = "Backpack",
}
local function FriendlyLabel(name)
    if LABELS[name] then return LABELS[name] end
    local clean = tostring(name):gsub("MicroButton$", ""):gsub("([a-z])([A-Z])", "%1 %2"):gsub("[_%-]+", " ")
    return clean
end

-- The real buttons of a bar, in ring order. opts.noIcons skips icon work (used by the show / hide switches).
-- report(name, accepted, why) is the /rbvortex probe.
function V.CollectButtons(def, opts, report)
    local kit = ns.RingKit
    -- the Addons hub hands over the buttons the ring scan found
    if def.provider then return def.provider() end
    local out, seen = {}, {}
    if not kit then return out end
    local function try(frame, via)
        if not frame or seen[frame] or #out >= MAX_SUB then return end
        seen[frame] = true
        local name = CopyName(frame)
        if not IsButton(frame) then if report then report(name, false, "not a button") end return end
        if Safe(frame.IsForbidden, frame) then if report then report(name, false, "forbidden") end return end
        if not Safe(frame.IsShown, frame) then if report then report(name, false, "not shown") end return end
        if via == "name" and Safe(frame.GetParent, frame) == nil then if report then report(name, false, "no parent (not on screen)") end return end
        local entry = { target = frame, name = name, label = FriendlyLabel(name) }
        -- the Character button shows your portrait, which is drawn live and cannot be copied as a texture path
        if name == "CharacterMicroButton" then entry.portrait = "player" end
        if not (opts and opts.noIcons) then
            -- empty action-bar slots have no icon: leave them out of picked bars instead of showing blank circles
            local iconRegion = frame.icon or frame.Icon
            if def.custom and type(iconRegion) == "table" and Safe(iconRegion.IsShown, iconRegion) == false then
                if report then report(name, false, "empty slot") end
                return
            end
            local spec = kit.ResolveIconTexture(frame)
            if kit.IsValidAddonIcon(spec) then
                entry.icon, entry.iconSource = spec, "button"
            elseif def.custom then
                if report then report(name, false, "no icon (empty slot?)") end
                return
            else
                entry.icon, entry.iconSource = FallbackIcon(name), "fallback"
            end
        end
        out[#out + 1] = entry
        if report then report(name, true, entry.iconSource or "no icon work") end
    end

    for _, n in ipairs(def.names or {}) do try(_G[n], "name") end
    local root = def.frame and def.frame()
    local function walk(frame, depth)
        if not frame or depth > 2 then return end
        local children = Safe(function() return { frame:GetChildren() } end)
        if not children then return end
        for _, child in ipairs(children) do
            if IsButton(child) then try(child, "child") else walk(child, depth + 1) end
        end
    end
    if root then
        if IsButton(root) then try(root, "child") else walk(root, 0) end
    end
    -- bars without a fixed order (picked ones) read left to right, top to bottom, like they look on screen
    if def.custom and #out > 1 then
        table.sort(out, function(a, b)
            local ax, ay = Safe(a.target.GetLeft, a.target), Safe(a.target.GetTop, a.target)
            local bx, by = Safe(b.target.GetLeft, b.target), Safe(b.target.GetTop, b.target)
            if not (ax and bx and ay and by) then return false end
            if math.abs(ay - by) > 8 then return ay > by end
            return ax < bx
        end)
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Hubs
-- ---------------------------------------------------------------------------
function V.GetHubs()
    local hubs = {}
    for _, def in ipairs(V.Bars()) do
        if V.GetCfg(def.key).hub then
            local icon = def.icon
            if not icon then
                local first = V.CollectButtons(def, nil)[1]
                icon = first and first.icon or { tex = "Interface\\Icons\\INV_Misc_Gear_01" }
            end
            hubs[#hubs + 1] = { key = def.key, name = def.name, icon = icon, bar = def, hint = "Click to open this bar as a ring." }
        end
    end
    if DB().showAdd ~= false then hubs[#hubs + 1] = ADD_HUB end
    return hubs
end

-- ---------------------------------------------------------------------------
-- The bar ring (a sub ring that grows out of a hub)
-- ---------------------------------------------------------------------------
local ring, pool, spool = nil, {}, {}   -- plain proxies (used in combat) and secure ones (out of combat)
local DURATION, STAGGER = 0.35, 0.03
local state = { open = nil, t = 0, dir = 0, count = 0, pool = pool }

local function InCombat() return InCombatLockdown and InCombatLockdown() end

local function Place(t)
    for i = 1, state.count do
        local proxy = state.pool[i]
        local u = math.max(0, math.min(1, (t - (i - 1) * STAGGER) / DURATION))
        local e = 1 - (1 - u) ^ 3
        -- secure (protected) proxies cannot be moved in combat; they keep their last place
        if not (proxy.secure and InCombat()) then
            proxy:ClearAllPoints()
            proxy:SetPoint("CENTER", ring, "CENTER", proxy.subX * e, proxy.subY * e)
        end
        proxy:SetAlpha(e)
    end
end

local function Total() return DURATION + STAGGER * math.max(0, state.count - 1) end

local function HideAll()
    state.open, state.dir, state.t = nil, 0, 0
    if ring then ring:Hide() end
    -- the ring frame hides everything under it; the secure proxies themselves can only be hidden out of combat
    if not InCombat() then
        for _, proxy in ipairs(pool) do proxy:Hide() end
        for _, proxy in ipairs(spool) do proxy:Hide() end
    end
end

-- after combat: secure proxies that could not be hidden then are hidden now
function V.HideStale()
    if state.open then return end
    for _, proxy in ipairs(spool) do proxy:Hide() end
end

local function EnsureRing()
    if ring then return ring end
    ring = CreateFrame("Frame", "RedBookVortexRing", UIParent)
    ring:SetSize(1, 1)
    ring:SetFrameStrata("MEDIUM")
    ring:SetFrameLevel(60)
    ring:Hide()
    ring:SetScript("OnUpdate", function(_, elapsed)
        if state.dir == 0 then return end
        state.t = state.t + state.dir * (elapsed or 0)
        local total = Total()
        if state.dir > 0 and state.t >= total then state.t, state.dir = total, 0
        elseif state.dir < 0 and state.t <= 0 then HideAll(); return end
        Place(state.t)
    end)
    return ring
end

function V.CloseAll(immediate)
    if not state.open and not (ring and ring:IsShown()) then return end
    if immediate or not ring or not ring:IsShown() then HideAll(); return end
    state.dir = -1
    if state.t <= 0 then state.t = Total() end
end

function V.IsSubRingOpen() return state.open ~= nil end

local function CloseEverything()
    if ns.SetButtonBagOpen then ns.SetButtonBagOpen(false) else V.CloseAll(true) end
end

local function SubClick(proxy, mouseButton)
    if ns.RingKit and proxy.target then ns.RingKit.ForwardTargetClick(proxy, mouseButton) end
    if not DB().stayOpen then CloseEverything() end
end

-- Out of combat the ring copy of a secure button (an action-bar button) is given the same action as the real one: its attributes are
-- read and copied (type, spell, item, macro text, action slot...). This does not depend on how the real button reads a forwarded
-- click. A button with no secure action of its own falls back to the secure "click" action. Returns a short description.
local MIRROR_KEYS = { "spell", "item", "macro", "macrotext", "action", "toy", "unit", "pet", "petaction", "target", "flyout", "mount", "clickbutton",
    "checkselfcast", "checkfocuscast", "checkmouseovercast" }
local SUFFIXES = { "", "1", "2", "3" }

local function MirrorAttributes(proxy, target)
    for _, name in ipairs(proxy.mirrored or {}) do pcall(proxy.SetAttribute, proxy, name, nil) end
    proxy.mirrored = {}
    local function Put(name, value)
        pcall(proxy.SetAttribute, proxy, name, value)
        proxy.mirrored[#proxy.mirrored + 1] = name
    end
    local read = {}
    local function Get(name)
        local ok, value = pcall(target.GetAttribute, target, name)
        if ok and value ~= nil and value ~= "" then read[name] = value; return value end
    end
    for _, suffix in ipairs(SUFFIXES) do
        Get("type" .. suffix)
        for _, key in ipairs(MIRROR_KEYS) do Get(key .. suffix) end
    end
    if read.type == nil and read.type1 == nil and read.action ~= nil then read.type = "action" end
    if read.type == nil and read.type1 == nil then
        Put("type", "click"); Put("clickbutton", target)
        return "click"
    end
    for name, value in pairs(read) do Put(name, value) end
    return "copy:" .. tostring(read.type or read.type1)
end

V.Mirror = MirrorAttributes

function V.OpenSub(hub, hubProxy)
    local kit = ns.RingKit
    if not (kit and hub and hub.bar) then return false end
    local items = V.CollectButtons(hub.bar, nil)
    if #items == 0 then
        print("|cffd9383a[Red Book ring]|r No buttons found for " .. tostring(hub.name) .. ". /rbvortex shows what was found and why.")
        return false
    end
    EnsureRing()
    ring:ClearAllPoints()
    ring:SetPoint("CENTER", hubProxy, "CENTER", 0, 0)
    local count = math.min(#items, MAX_SUB)
    -- The bar's buttons sit on an arc just outside the main ring (a second outer arc for long lists), centred on the hub's
    -- direction, so they stay close to the Red Book button and never cross the main ring. They grow out of the hub.
    local hubAngle = tonumber(hubProxy.ringAngle) or (PI / 2)
    local hubRadius = tonumber(hubProxy.ringRadius) or 54
    local hubX, hubY = math.cos(hubAngle) * hubRadius, math.sin(hubAngle) * hubRadius

    local function Layout(centerAngle)
        local spots, remaining, placed = {}, count, 0
        local radius = hubRadius + 44
        while remaining > 0 do
            local step = SPACING / radius
            local capacity = math.max(1, math.floor((1.55 * PI) / step) + 1)
            local inRow = math.min(remaining, capacity)
            for j = 1, inRow do
                local a = centerAngle + (j - (inRow + 1) / 2) * step
                placed = placed + 1
                -- ax, ay: from the Red Book button; x, y: from the hub the ring grows out of
                spots[placed] = { ax = math.cos(a) * radius, ay = math.sin(a) * radius }
                spots[placed].x, spots[placed].y = spots[placed].ax - hubX, spots[placed].ay - hubY
            end
            remaining = remaining - inRow
            radius = radius + 36
        end
        return spots
    end

    -- if the arc would run off the screen, try centring it toward the middle of the screen instead
    local spots = Layout(hubAngle)
    local bagFrame = ns.buttonBag
    local cx, cy = Safe(bagFrame and bagFrame.GetCenter or function() end, bagFrame)
    local sw, sh = Safe(UIParent.GetWidth, UIParent), Safe(UIParent.GetHeight, UIParent)
    if type(cx) == "number" and type(cy) == "number" and sw and sh then
        local scale = (Safe(bagFrame.GetEffectiveScale, bagFrame) or 1) / (Safe(UIParent.GetEffectiveScale, UIParent) or 1)
        cx, cy = cx * scale, cy * scale
        local function OffCount(list)
            local n = 0
            for _, spot in ipairs(list) do
                local px, py = cx + spot.ax, cy + spot.ay
                if px < 18 or py < 18 or px > sw - 18 or py > sh - 18 then n = n + 1 end
            end
            return n
        end
        if OffCount(spots) > 0 then
            local centered = Layout(math.atan2(sh / 2 - cy, sw / 2 - cx))
            if OffCount(centered) < OffCount(spots) then spots = centered end
        end
    end

    state.count = count
    -- Out of combat the copies are secure buttons that click the real button through the game's own secure "click" action, which is
    -- the only way to use secure buttons such as action-bar buttons (a plain Click() from an addon does nothing on them). In
    -- combat they cannot be created or moved, so plain copies are used (those can only forward the click the ordinary way).
    local secure = not InCombat()
    local list = secure and spool or pool
    state.pool = list
    for _, other in ipairs(secure and pool or spool) do
        if not (other.secure and InCombat()) then other:Hide() end
    end
    for i = 1, count do
        local proxy = list[i]
        if not proxy then
            if secure then
                proxy = kit.MakeProxy(ring, "RedBookVortexSecure" .. i, "SecureActionButtonTemplate")
                proxy.secure = true
            else
                proxy = kit.MakeProxy(ring, "RedBookVortexProxy" .. i)
            end
            list[i] = proxy
        end
        local item = items[i]
        proxy:SetParent(ring)
        proxy:SetFrameLevel(ring:GetFrameLevel() + i)
        proxy.target = item.target
        proxy.cleanName = item.label or item.name
        kit.ApplyProxyIcon(proxy, item.icon)
        if item.portrait and SetPortraitTexture then
            pcall(SetPortraitTexture, proxy.icon, item.portrait)
            proxy.icon:SetTexCoord(0, 1, 0, 1)
        end
        proxy.subX, proxy.subY = spots[i].x, spots[i].y
        if secure then
            proxy.mode = MirrorAttributes(proxy, item.target)
            -- the copy fires on the same press phase as the game's own buttons (they follow the "cast on key down" setting)
            pcall(proxy.RegisterForClicks, proxy, "AnyUp", "AnyDown")
            if not proxy.postHooked then
                proxy.postHooked = true
                proxy:HookScript("PostClick", function(self, button, down)
                    V.lastClick = string.format("%s %s down=%s mode=%s", tostring(self.target and self.target.GetName and self.target:GetName()), tostring(button), tostring(down), tostring(self.mode))
                    if not down and not DB().stayOpen then CloseEverything() end
                end)
            end
        else
            proxy:SetScript("OnClick", function(_, mouseButton) SubClick(proxy, mouseButton) end)
        end
        proxy:SetScript("OnEnter", function()
            kit.SetProxyBorder(proxy, true)
            kit.ForwardTargetHover(proxy, true)
            -- Some buttons (the game's Menu Bar among them) show nothing from a forwarded hover; give them a tooltip of our own.
            local owner = GameTooltip:IsShown() and GameTooltip:GetOwner() or nil
            if not owner or (owner ~= proxy.target and owner ~= proxy) then
                GameTooltip:SetOwner(proxy, "ANCHOR_RIGHT")
                GameTooltip:SetText(proxy.cleanName or "Button", 1, 0.95, 0.78)
                GameTooltip:AddLine("Click to use", 0.8, 0.8, 0.8)
                GameTooltip:Show()
            end
        end)
        proxy:SetScript("OnLeave", function() kit.SetProxyBorder(proxy, false); kit.ForwardTargetHover(proxy, false); GameTooltip:Hide() end)
        proxy:Show()
    end
    for i = count + 1, #list do list[i]:Hide() end
    state.open = hub.key
    ring:Show()
    if RedBookDB.buttonBagAnim ~= false then
        state.t, state.dir = 0, 1
        Place(0)
    else
        state.t, state.dir = Total(), 0
        Place(state.t)
    end
    return true
end

function V.ActivateHub(hub, hubProxy)
    if hub.key == "ADD" then
        CloseEverything()
        V.StartPick()
        return
    end
    if state.open == hub.key then V.CloseAll(false); return end
    V.OpenSub(hub, hubProxy)
end

-- The ring stays closed in combat unless the owner allows it (some buttons cannot be clicked in combat, and a ring covers the view).
function V.RingAllowed(warn)
    local combat = InCombatLockdown and InCombatLockdown()
    if not combat or DB().ringInCombat == true then return true end
    if warn then
        local text = "The Red Book button ring stays closed in combat. You can allow it in Settings > Vortex."
        if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(text, 1, 0.4, 0.3) else print("|cffd9383a[Red Book ring]|r " .. text) end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- The original bars: out-of-combat / in-combat switches
-- ---------------------------------------------------------------------------
local forced = setmetatable({}, { __mode = "k" })
local origAlpha = setmetatable({}, { __mode = "k" })
local origMouse = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })
local guard = false
local hiddenNow = {}

local function HookAlpha(frame)
    if hooked[frame] or not frame.SetAlpha then return end
    hooked[frame] = true
    pcall(hooksecurefunc, frame, "SetAlpha", function(self, alpha)
        if guard or not forced[self] or alpha == 0 then return end
        guard = true
        pcall(self.SetAlpha, self, 0)
        guard = false
    end)
end

local function SetFrameHidden(frame, hide, isButton)
    if not frame then return end
    local protectedInCombat = Safe(frame.IsProtected, frame) and InCombatLockdown and InCombatLockdown()
    if hide then
        if not forced[frame] then origAlpha[frame] = Safe(frame.GetAlpha, frame) or 1 end
        forced[frame] = true
        HookAlpha(frame)
        guard = true; pcall(frame.SetAlpha, frame, 0); guard = false
        if isButton and not protectedInCombat and frame.EnableMouse then
            if origMouse[frame] == nil then origMouse[frame] = Safe(frame.IsMouseEnabled, frame) end
            pcall(frame.EnableMouse, frame, false)
        end
    elseif forced[frame] then
        forced[frame] = nil
        guard = true; pcall(frame.SetAlpha, frame, origAlpha[frame] or 1); guard = false
        if isButton and origMouse[frame] ~= nil and frame.EnableMouse then
            pcall(frame.EnableMouse, frame, origMouse[frame] ~= false)
            origMouse[frame] = nil
        end
    end
end

local function WantHidden(key)
    local cfg = V.GetCfg(key)
    if InCombatLockdown and InCombatLockdown() then return cfg.showIn == false end
    return cfg.showOut == false
end

local function ApplyBar(def, hide)
    hiddenNow[def.key] = hide or nil
    SetFrameHidden(def.frame and def.frame(), hide, false)
    for _, entry in ipairs(V.CollectButtons(def, { noIcons = true })) do SetFrameHidden(entry.target, hide, true) end
end

local ticker
function V.ApplyOriginals()
    local any = false
    for _, def in ipairs(V.Bars()) do
        local hide = WantHidden(def.key)
        ApplyBar(def, hide)
        if hide then any = true end
    end
    -- other addons re-show things now and then; while a bar is hidden keep re-applying
    if any and not ticker and C_Timer and C_Timer.NewTicker then
        ticker = C_Timer.NewTicker(1, function() V.ApplyOriginals() end)
    elseif not any and ticker then
        ticker:Cancel(); ticker = nil
    end
end

-- ---------------------------------------------------------------------------
-- Adding and removing picked bars
-- ---------------------------------------------------------------------------
local function FriendlyName(frameName)
    local clean = frameName:gsub("^_", ""):gsub("([a-z])([A-Z])", "%1 %2"):gsub("[_%-]+", " ")
    return clean
end

function V.AddCustom(frameName)
    if type(frameName) ~= "string" or frameName == "" then return nil, "Give the name of a frame." end
    local frame = _G[frameName]
    if type(frame) ~= "table" or not frame.GetObjectType then return nil, "There is no frame called " .. frameName .. "." end
    if frameName:lower():find("^redbook") then return nil, "That is part of Red Book." end
    local v = DB()
    for _, entry in ipairs(v.custom) do
        if entry.frameName == frameName then return nil, "That bar is already in the ring." end
    end
    for _, def in pairs(BUILTIN) do
        local f = def.frame()
        if f and f == frame then return nil, def.name .. " is already built in; turn it on in Settings > Vortex." end
    end
    if #v.custom >= MAX_CUSTOM then return nil, "The ring holds up to " .. MAX_CUSTOM .. " added bars; remove one first." end
    local n = 1
    local taken = {}
    for _, entry in ipairs(v.custom) do taken[entry.key] = true end
    while taken["C" .. n] do n = n + 1 end
    local entry = { key = "C" .. n, name = FriendlyName(frameName), frameName = frameName }
    v.custom[#v.custom + 1] = entry
    v.bars[entry.key] = { hub = true, showOut = true, showIn = true }
    local def = CustomDef(entry)
    local count = #V.CollectButtons(def, { noIcons = true })
    if ns.buttonBag and ns.buttonBag:IsShown() and ns.LayoutButtonBag then ns.LayoutButtonBag() end
    if ns.RefreshVortexSettings then ns.RefreshVortexSettings() end
    return entry.key, count
end

function V.RemoveCustom(key)
    local v = DB()
    for i, entry in ipairs(v.custom) do
        if entry.key == key then
            local def = CustomDef(entry)
            ApplyBar(def, false)
            table.remove(v.custom, i)
            v.bars[key] = nil
            customDefs[key] = nil
            if ns.buttonBag and ns.buttonBag:IsShown() and ns.LayoutButtonBag then ns.LayoutButtonBag() end
            if ns.RefreshVortexSettings then ns.RefreshVortexSettings() end
            return true
        end
    end
    return false
end

-- Vortex settings used to be one set shared by every character (RedBookDB.vortex). They are per character now, so a new
-- character starts with the defaults; the old shared set is kept and can be copied onto a character from Settings > Vortex.
local function DeepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = DeepCopy(v) end
    return out
end

function V.LegacyAvailable()
    local old = RedBookDB and RedBookDB.vortex
    return type(old) == "table" and (next(old.bars or {}) ~= nil or #(old.custom or {}) > 0)
end

function V.UseLegacy()
    if not V.LegacyAvailable() then return false end
    for _, entry in ipairs(DB().custom) do ApplyBar(CustomDef(entry), false) end
    RedBookCharDB.vortex = DeepCopy(RedBookDB.vortex)
    customDefs = {}
    V.ApplyOriginals()
    if ns.buttonBag and ns.buttonBag:IsShown() and ns.LayoutButtonBag then ns.LayoutButtonBag() end
    if ns.RefreshVortexSettings then ns.RefreshVortexSettings() end
    return true
end

-- Said once per character, so nobody wonders where their ring settings went.
function V.LegacyNotice()
    RedBookCharDB = RedBookCharDB or {}
    if RedBookCharDB.vortexNoticed or not V.LegacyAvailable() then return end
    RedBookCharDB.vortexNoticed = true
    print("|cffd9383a[The Red Book]|r The button ring settings are now saved per character. Your earlier settings are kept: open Settings > Vortex and press 'Use my old shared settings' to bring them to this character.")
end

-- ---------------------------------------------------------------------------
-- Picking a bar with the mouse: hover over any button of the bar and press Enter
-- ---------------------------------------------------------------------------
local picker
local function MouseFocus()
    if GetMouseFoci then
        local list = GetMouseFoci()
        return list and list[1]
    end
    return GetMouseFocus and GetMouseFocus() or nil
end

local function ButtonChildCount(frame)
    local count = 0
    local children = Safe(function() return { frame:GetChildren() } end) or {}
    for _, child in ipairs(children) do
        if IsButton(child) and Safe(child.IsShown, child) then count = count + 1 end
    end
    return count
end

-- The bar under the mouse: the nearest named ancestor that holds at least two buttons (or the button itself).
function V.BarFromFrame(frame)
    local kit = ns.RingKit
    if not (frame and kit) then return nil end
    local current, depth = frame, 0
    while current and depth < 6 do
        local name = kit.SafeGetName(current)
        if current ~= UIParent and current ~= _G.WorldFrame and name and not name:lower():find("^redbook") and name ~= "Minimap" then
            if ButtonChildCount(current) >= 2 then return current, name end
        end
        current = Safe(current.GetParent, current)
        depth = depth + 1
    end
    local name = kit.SafeGetName(frame)
    if name and IsButton(frame) and not name:lower():find("^redbook") then return frame, name end
    return nil
end

local function StopPick()
    if picker then
        picker:Hide()
        picker:EnableKeyboard(false)
    end
end

function V.StartPick()
    if InCombatLockdown and InCombatLockdown() then
        print("|cffd9383a[Red Book ring]|r Adding a bar is not possible in combat.")
        return
    end
    if not picker then
        picker = CreateFrame("Frame", "RedBookVortexPicker", UIParent)
        picker:SetSize(1, 1)
        picker:SetPoint("CENTER")
        picker:SetFrameStrata("TOOLTIP")
        picker.note = ns.MakeFlatBox(picker, 0.07, 0.075, 0.09, 0.97, ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        picker.note:SetSize(520, 54)
        picker.note:SetPoint("TOP", UIParent, "TOP", 0, -90)
        picker.text = picker.note:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        picker.text:SetPoint("TOPLEFT", 12, -8); picker.text:SetPoint("TOPRIGHT", -12, -8)
        picker.text:SetJustifyH("CENTER"); picker.text:SetWordWrap(true)
        picker.glow = CreateFrame("Frame", nil, picker)
        picker.glow:SetFrameStrata("TOOLTIP")
        picker.glow.tex = picker.glow:CreateTexture(nil, "OVERLAY")
        picker.glow.tex:SetAllPoints()
        picker.glow.tex:SetColorTexture(1, 0.82, 0.3, 0.35); picker.glow.tex:SetBlendMode("ADD")
        picker.glow.beat = ns.MakeBeat(picker.glow.tex, "slow")
        picker.glow:EnableMouse(false)
        picker:SetScript("OnKeyDown", function(self, key)
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
            if key == "ESCAPE" then
                StopPick()
                print("|cffd9383a[Red Book ring]|r Adding a bar cancelled.")
            elseif key == "ENTER" or key == "SPACE" then
                local name = self.candidateName
                local egg = self.egg
                StopPick()
                if egg and ns.Eggs then ns.Eggs.BlackHole(); return end
                if not name then print("|cffd9383a[Red Book ring]|r Nothing to add there; hover over a bar and try again."); return end
                local added, extra = V.AddCustom(name)
                if added then
                    print("|cffd9383a[Red Book ring]|r Added " .. name .. " to the ring (" .. tostring(extra) .. " buttons). Settings > Vortex has its options.")
                else
                    print("|cffd9383a[Red Book ring]|r " .. tostring(extra))
                end
            end
        end)
        picker:SetScript("OnUpdate", function(self, elapsed)
            self.age = (self.age or 0) + (elapsed or 0)
            if self.age > 90 then StopPick(); return end
            local focus = MouseFocus()
            local frame, name = V.BarFromFrame(focus)
            self.egg = focus ~= nil and focus == ns.minimapBtn
            self.candidateName = name
            if frame and frame ~= self.candidate then
                self.candidate = frame
                self.glow:ClearAllPoints()
                self.glow:SetPoint("TOPLEFT", frame, "TOPLEFT", -3, 3)
                self.glow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 3, -3)
                self.glow:Show()
                self.glow.beat:Start()
            elseif not frame then
                self.candidate = nil
                self.glow.beat:Stop()
                self.glow:Hide()
            end
            self.text:SetText("|cffe5b84bAdd a bar to the ring|r\nHover over any button of the bar and press |cffffffffEnter|r (Esc cancels).  "
                .. (self.egg and "|cffc080ffFound: the Red Book itself...?|r" or name and ("|cff66ff99Found: " .. name .. "|r") or "|cff9a9488Nothing found under the mouse|r"))
        end)
    end
    picker.age = 0
    picker.candidate, picker.candidateName = nil, nil
    picker:Show()
    picker.note:Show()
    picker:EnableKeyboard(true)
    if picker.SetPropagateKeyboardInput then picker:SetPropagateKeyboardInput(false) end
end

-- ---------------------------------------------------------------------------
-- Events, slash command, diagnostics
-- ---------------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    pcall(events.RegisterEvent, events, name)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        -- other UI addons arrange the bars a little after login, so apply again later
        if C_Timer and C_Timer.After then
            C_Timer.After(2, function() V.ApplyOriginals() end)
            C_Timer.After(8, function() V.ApplyOriginals() end)
            C_Timer.After(12, function() V.LegacyNotice() end)
        end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" and not V.RingAllowed(false) then
        if ns.SetButtonBagOpen and ns.buttonBag and ns.buttonBag:IsShown() then ns.SetButtonBagOpen(false) else V.CloseAll(true) end
    end
    V.HideStale()
    V.ApplyOriginals()
end)

function V.Describe()
    local parts = {}
    for _, def in ipairs(V.Bars()) do
        local cfg = V.GetCfg(def.key)
        parts[#parts + 1] = string.format("%s(hub=%s,out=%s,in=%s,buttons=%d,hidden=%s)", def.key, tostring(cfg.hub), tostring(cfg.showOut ~= false),
            tostring(cfg.showIn ~= false), #V.CollectButtons(def, { noIcons = true }), tostring(hiddenNow[def.key] == true))
    end
    local v = DB()
    return (#parts > 0 and table.concat(parts, ", ") or "no bars found") .. string.format("; stayOpen=%s ringInCombat=%s showAdd=%s; lastClick=%s; keyDown=%s",
        tostring(v.stayOpen == true), tostring(v.ringInCombat == true), tostring(v.showAdd ~= false), tostring(V.lastClick),
        tostring(GetCVar and GetCVar("ActionButtonUseKeyDown")))
end

SLASH_REDBOOKVORTEX1 = "/rbvortex"
SlashCmdList["REDBOOKVORTEX"] = function(msg)
    local function say(text) print("|cffd9383a[Red Book vortex]|r " .. text) end
    local arg, rest = tostring(msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    arg = (arg or ""):lower()
    if arg == "add" and rest ~= "" then
        local key, extra = V.AddCustom(rest)
        say(key and ("Added " .. rest .. " (" .. tostring(extra) .. " buttons).") or tostring(extra))
    elseif arg == "add" or arg == "pick" then
        V.StartPick()
    elseif arg == "remove" and rest ~= "" then
        say(V.RemoveCustom(rest) and ("Removed " .. rest .. ".") or ("No added bar with the key " .. rest .. " (see /rbvortex)."))
    else
        -- The report is long, so it opens in a window you can scroll and copy (Ctrl+C) instead of flying past in chat.
        local lines = {}
        for _, def in ipairs(V.Bars()) do
            lines[#lines + 1] = def.key .. " - " .. def.name .. (def.frameName and (" (" .. def.frameName .. ")") or "")
            V.CollectButtons(def, nil, function(name, ok, why) lines[#lines + 1] = (ok and "  + " or "  - ") .. tostring(name) .. " [" .. tostring(why) .. "]" end)
        end
        lines[#lines + 1] = ""
        lines[#lines + 1] = V.Describe()
        lines[#lines + 1] = "/rbvortex add <FrameName>, /rbvortex pick, /rbvortex remove <key>"
        if ns.ShowCopyTextFrame then
            ns.ShowCopyTextFrame(table.concat(lines, "\n"), "Red Book vortex report - Ctrl+C to copy")
        else
            for _, line in ipairs(lines) do say(line) end
        end
    end
end

-- the originals follow their switches once the addon has loaded
if C_Timer and C_Timer.After then C_Timer.After(1, function() V.ApplyOriginals() end) end
