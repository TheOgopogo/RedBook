local addonName, ns = ...

-- Other Addons: lists installed addons that overlap Red Book (GuildOS, OneForAll, EllesmereUI modules) and lets you
-- turn them off or on for this character. Changes take effect after a UI reload; their saved data is never touched.
local PATTERNS = { "guildos", "oneforall", "ellesmere" }
local A = C_AddOns or {}

local function Player() return UnitName("player") end

local function Info(index)
    local fn = A.GetAddOnInfo or GetAddOnInfo
    if not fn then return nil end
    local first, second = fn(index)
    if type(first) == "table" then return first.name, first.title end
    return first, second
end

local function IsEnabled(name)
    local fn = A.GetAddOnEnableState
    if fn then
        local ok, value = pcall(fn, name, Player())
        if ok and type(value) == "number" then return value > 0 end
        ok, value = pcall(fn, Player(), name)
        if ok and type(value) == "number" then return value > 0 end
    end
    if GetAddOnEnableState then
        local ok, value = pcall(GetAddOnEnableState, Player(), name)
        if ok and type(value) == "number" then return value > 0 end
    end
    return nil
end

local function SetEnabled(name, on)
    local fn = on and (A.EnableAddOn or EnableAddOn) or (A.DisableAddOn or DisableAddOn)
    if fn then pcall(fn, name, Player()) end
end

function ns.FindOverlappingAddons()
    local out = {}
    local count = (A.GetNumAddOns or GetNumAddOns or function() return 0 end)()
    for i = 1, count do
        local name, title = Info(i)
        if name and not name:lower():find("redbook", 1, true) then
            local haystack = (name .. " " .. tostring(title or "")):lower()
            for _, pattern in ipairs(PATTERNS) do
                if haystack:find(pattern, 1, true) then
                    out[#out + 1] = { name = name, title = tostring(title or name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""),
                        enabled = IsEnabled(name) }
                    break
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end

local dialog
local function Refresh()
    local d = dialog
    local list = ns.FindOverlappingAddons()
    local anyChange = false
    for i, item in ipairs(list) do
        local row = d.rows[i]
        if not row then
            row = ns.MakeFlatBox(d.child, 0.085, 0.085, 0.105, 0.98)
            row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.name:SetPoint("TOPLEFT", 10, -7); row.name:SetPoint("TOPRIGHT", -110, -7)
            row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
            row.state = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.state:SetPoint("TOPLEFT", 10, -24); row.state:SetPoint("TOPRIGHT", -110, -24)
            row.state:SetJustifyH("LEFT"); row.state:SetWordWrap(false)
            row.toggle = ns.MakeFlatBtn(row, 92, 24, "Disable", "|cffff6666")
            row.toggle:SetPoint("TOPRIGHT", -8, -10)
            d.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", d.child, "TOPLEFT", 0, -((i - 1) * 46))
        row:SetPoint("TOPRIGHT", d.child, "TOPRIGHT", 0, -((i - 1) * 46))
        row:SetHeight(42)
        local nowOn = item.enabled
        if d.pending[item.name] ~= nil then nowOn = d.pending[item.name] end
        if d.original[item.name] == nil then d.original[item.name] = item.enabled end
        if nowOn ~= d.original[item.name] then anyChange = true end
        row.name:SetText("|cffffffff" .. item.title .. "|r |cff77736a(" .. item.name .. ")|r")
        local pendingText = nowOn ~= d.original[item.name] and "  |cffffd100(change applies after reload)|r" or ""
        row.state:SetText((nowOn and "|cff44dd88On|r" or "|cffff6666Off|r") .. pendingText)
        row.toggle.txt:SetText(nowOn and "|cffff6666Disable|r" or "|cff44ff88Enable|r")
        row.toggle:SetScript("OnClick", function()
            local target = not nowOn
            SetEnabled(item.name, target)
            d.pending[item.name] = target
            Refresh()
        end)
        row:Show()
    end
    for i = #list + 1, #d.rows do d.rows[i]:Hide() end
    d.empty:SetShown(#list == 0)
    d.reload:SetShown(anyChange)
    -- The window never outgrows the screen: a long list scrolls inside it.
    local screen = (UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 800
    local wanted = 92 + math.max(1, #list) * 46 + 56
    d:SetHeight(math.max(260, math.min(wanted, screen - 160, 640)))
    d.child:SetHeight(math.max(1, #list * 46))
    if d.scroll.redBookRefreshScrollbar then d.scroll.redBookRefreshScrollbar() end
end

function ns.ShowAddonManager()
    if not dialog then
        local d = CreateFrame("Frame", "RedBookAddonManager", UIParent, "BackdropTemplate")
        d:SetSize(480, 260)
        d:SetPoint("CENTER", 0, 40)
        d:SetBackdrop(ns.ButtonBackdrop())
        d:SetBackdropColor(0.07, 0.075, 0.09, 0.99)
        d:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        d:EnableMouse(true); d:SetMovable(true); d:SetClampedToScreen(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", function(self) self:StartMoving() end)
        d:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ns.ConfigureInternalPopover(d)
        tinsert(UISpecialFrames, "RedBookAddonManager")
        d.holder = ns.Form.CreateIconHolder(d, 34)
        d.holder:SetPoint("TOPLEFT", 18, -18)
        d.holder:SetLook("Interface\\Icons\\INV_Misc_Gear_01", "ffd4af37")
        d.title = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        d.title:SetPoint("TOPLEFT", 64, -20)
        d.title:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
        d.title:SetText("|cffd4af37Other Addons|r")
        d.desc = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        d.desc:SetPoint("TOPLEFT", 64, -40); d.desc:SetPoint("TOPRIGHT", -16, -40)
        d.desc:SetJustifyH("LEFT"); d.desc:SetJustifyV("TOP"); d.desc:SetWordWrap(true)
        d.desc:SetText("|cffd8cfc0Addons that overlap what Red Book does. Turn one off if it interferes (for example with the chat). It changes this character only, takes effect after a reload, and its saved data is never touched.|r")
        d.rows, d.pending = {}, {}
        -- The list scrolls: there can be dozens of overlapping addon modules (EllesmereUI alone has about twenty).
        d.scroll = CreateFrame("ScrollFrame", nil, d)
        d.scroll:SetPoint("TOPLEFT", 16, -92); d.scroll:SetPoint("BOTTOMRIGHT", -16, 52)
        d.scroll:EnableMouseWheel(true)
        d.child = CreateFrame("Frame", nil, d.scroll)
        d.child:SetSize(1, 1)
        d.scroll:SetScrollChild(d.child)
        if ns.StyleScrollFrame then ns.StyleScrollFrame(d.scroll) end
        d.scroll:SetScript("OnMouseWheel", function(self, delta)
            local range = math.max(0, tonumber(self:GetVerticalScrollRange()) or 0)
            self:SetVerticalScroll(math.max(0, math.min(range, (tonumber(self:GetVerticalScroll()) or 0) - delta * 46)))
        end)
        d.empty = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        d.empty:SetPoint("TOPLEFT", 18, -100); d.empty:SetText("|cffaaa38fNo overlapping addons found.|r")
        d.close = ns.MakeFlatBtn(d, 90, 26, "Close", "|cffd8cfc0")
        d.close:SetPoint("BOTTOMRIGHT", -16, 14)
        d.close:SetScript("OnClick", function() d:Hide() end)
        d.reload = ns.MakeFlatBtn(d, 130, 26, "Reload UI now", "|cff44ff88")
        d.reload:SetPoint("RIGHT", d.close, "LEFT", -8, 0)
        d.reload:SetScript("OnClick", function() if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end end)
        dialog = d
    end
    dialog.pending, dialog.original = {}, {}
    Refresh()
    -- Opened from Settings: sit above it (its strata is higher), so the rows are never interleaved with the Settings window.
    dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    dialog:Show()
    dialog:Raise()
end

SLASH_REDBOOKADDONS1 = "/rbaddons"
SlashCmdList["REDBOOKADDONS"] = function() ns.ShowAddonManager() end
