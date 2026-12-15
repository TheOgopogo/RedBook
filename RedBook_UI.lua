local addonName, ns = ...

ns.Palette = {
    canvas = { r = 20 / 255, g = 21 / 255, b = 24 / 255 },
    card = { r = 28 / 255, g = 30 / 255, b = 36 / 255 },
    elevated = { r = 28 / 255, g = 30 / 255, b = 36 / 255 },
    border = { r = 84 / 255, g = 78 / 255, b = 66 / 255 },
    gold = { r = 212 / 255, g = 175 / 255, b = 55 / 255 },
    goldHover = { r = 0.95, g = 0.78, b = 0.38 },
}

if ns.ShowLoginRecap and not ns._redBookRecapWrapped then
    ns._redBookRecapWrapped = true
    local ShowLoginRecap = ns.ShowLoginRecap
    ns.ShowLoginRecap = function()
        local now = GetTime and GetTime() or 0
        if ns._redBookRecapGuard and (now - ns._redBookRecapGuard) < 5 then return end
        ns._redBookRecapGuard = now
        ShowLoginRecap()
        local modal = ns.loginRecap
        if not modal then return end
        local width, height = 440, tonumber(modal:GetHeight()) or 230
        if height < 230 then height = 230 end
        if height > 440 then height = 440 end
        modal:SetSize(width, height)
        modal:SetFrameStrata("FULLSCREEN_DIALOG")
        modal:SetFrameLevel(100)
        modal:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
            tile = false,
        })
        modal:SetBackdropColor(ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1)
        modal:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        if modal.banner then
            modal.banner:SetTexture(ns.GetHeaderBannerPath())
            local frameAspect = 440 / 86
            local assetAspect = 1024 / 256
            if frameAspect > assetAspect then
                local visibleV = assetAspect / frameAspect
                local topV = (1 - visibleV) / 2
                modal.banner:SetTexCoord(0, 1, topV, topV + visibleV)
            elseif frameAspect < assetAspect then
                local visibleU = frameAspect / assetAspect
                local leftU = (1 - visibleU) / 2
                modal.banner:SetTexCoord(leftU, leftU + visibleU, 0, 1)
            else
                modal.banner:SetTexCoord(0, 1, 0, 1)
            end
        end
        modal:Show()
    end
end

function ns.RaiseMainWindow()
    if ns.bookFrame and ns.bookFrame:IsShown() then
        ns.bookFrame:SetFrameStrata("DIALOG")
        ns.bookFrame:Raise()
        if ns.SyncChatStrata then ns.SyncChatStrata() end
    end
end

-- Recursively hooks OnMouseDown (HookScript keeps existing handlers) so a click anywhere inside
-- a RedBook window raises the main frame above other HIGH-strata addon windows.
function ns.BindWindowRaise(root)
    if not root then return end
    local function bind(frame)
        if frame._rbRaiseBound then return end
        frame._rbRaiseBound = true
        if frame.HookScript and frame.HasScript and frame:HasScript("OnMouseDown") then
            frame:HookScript("OnMouseDown", function()
                ns.RaiseMainWindow()
            end)
        end
    end
    local function walk(frame)
        bind(frame)
        if frame.GetChildren then
            for _, child in ipairs({ frame:GetChildren() }) do
                walk(child)
            end
        end
    end
    walk(root)
end

ns.internalPopovers = ns.internalPopovers or setmetatable({}, { __mode = "k" })

function ns.HideInternalPopovers()
    for popover in pairs(ns.internalPopovers) do
        if popover and popover.IsShown and popover:IsShown() then popover:Hide() end
    end
    if ns.loginRecap and ns.loginRecap.IsShown and ns.loginRecap:IsShown() then
        ns.loginRecap:Hide()
    end
end

function ns.DemoteMainWindow()
    if ns.bookFrame and ns.bookFrame:IsShown() then
        ns.bookFrame:SetFrameStrata("MEDIUM")
        if ns.SyncChatStrata then ns.SyncChatStrata() end
    end
end

function ns.IsRedBookMouseOver()
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.bookFrame:IsMouseOver() then
        return true
    end
    for popover in pairs(ns.internalPopovers or {}) do
        if popover:IsShown() and popover:IsMouseOver() then
            return true
        end
    end
    if ns.loginRecap and ns.loginRecap:IsShown() and ns.loginRecap:IsMouseOver() then
        return true
    end
    -- Working in the chat window beside the book must not push the book down.
    if ns.IsChatWindowMouseOver and ns.IsChatWindowMouseOver() then return true end
    return false
end

if not ns._rbOutsidePriorityHooked then
    ns._rbOutsidePriorityHooked = true
    if WorldFrame and WorldFrame.HookScript then
        WorldFrame:HookScript("OnMouseDown", function()
            ns.DemoteMainWindow()
        end)
    end
end

-- Internal popovers, dropdowns and modals stay above the DIALOG main window.
function ns.ConfigureInternalPopover(frame)
    if not frame then return end
    ns.internalPopovers[frame] = true
    frame:SetToplevel(false)
    if not frame._rbPopoverHooked then
        frame._rbPopoverHooked = true
        frame:HookScript("OnShow", function(self)
            self:SetFrameStrata("FULLSCREEN_DIALOG")
            self:Raise()
            ns.BindWindowRaise(self)
        end)
        frame:HookScript("OnHide", function(self)
            self:SetFrameStrata("MEDIUM")
        end)
    end
    if frame:IsShown() then
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
    else
        frame:SetFrameStrata("MEDIUM")
    end
end

function ns.ApplyCardStyle(frame, bgHex, borderHex)
    if not frame then return end
    if frame.SetBackdrop then
        if not frame.backdrop then
            frame:SetBackdrop(ns.ButtonBackdrop())
            frame.backdrop = true
        end
        frame:SetBackdropColor(ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 1)
        frame:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    end
end

-- Rounded corners use Blizzard's tooltip border (no extra texture files). /rbstyle square restores flat boxes.
local ROUND_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local FLAT_BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }
function ns.ButtonBackdrop()
    return (RedBookDB and RedBookDB.uiStyle == "square") and FLAT_BACKDROP or ROUND_BACKDROP
end

-- Soft highlight across the top half of a button so it reads as raised.
function ns.AddGloss(button)
    if not button or button._rbGloss then return end
    local gloss = button:CreateTexture(nil, "ARTWORK")
    gloss:SetPoint("TOPLEFT", 4, -4); gloss:SetPoint("TOPRIGHT", -4, -4)
    gloss:SetHeight(math.max(4, (button:GetHeight() or 24) * 0.45))
    gloss:SetColorTexture(1, 1, 1, 0.05)
    pcall(function() gloss:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.09)) end)
    button._rbGloss = gloss
end

-- Hover sparkle for round buttons: a slowly pulsing star plus twinkles around the rim. Also brightens the ring.
function ns.AddSparkle(button)
    if button._rbSparks then return end
    local sparks = {}
    local function Spark(size, x, y, period, delay)
        local tex = button:CreateTexture(nil, "OVERLAY", nil, 2)
        tex:SetTexture("Interface\\Cooldown\\star4")
        tex:SetBlendMode("ADD"); tex:SetVertexColor(1, 0.88, 0.45)
        tex:SetSize(size, size); tex:SetPoint("CENTER", button, "CENTER", x, y)
        tex:SetAlpha(0)
        local group
        pcall(function()
            group = tex:CreateAnimationGroup()
            group:SetLooping("BOUNCE")
            local fade = group:CreateAnimation("Alpha")
            fade:SetFromAlpha(0.1); fade:SetToAlpha(1); fade:SetDuration(period); fade:SetStartDelay(delay)
            fade:SetSmoothing("IN_OUT")
        end)
        sparks[#sparks + 1] = { tex = tex, group = group }
    end
    Spark(30, 0, 0, 0.9, 0)
    Spark(13, -12, 12, 0.5, 0.1)
    Spark(10, 13, 9, 0.6, 0.3)
    Spark(9, 8, -13, 0.45, 0.5)
    Spark(8, -13, -7, 0.55, 0.2)
    button._rbSparks = sparks
    local function Sparkle(on)
        for _, s in ipairs(sparks) do
            if on then
                s.tex:SetAlpha(0.8)
                if s.group then s.group:Play() end
            else
                if s.group then s.group:Stop() end
                s.tex:SetAlpha(0)
            end
        end
        if button.ring then
            local c = on and ns.Palette.goldHover or ns.Palette.gold
            button.ring:SetColorTexture(c.r, c.g, c.b, on and 1 or 0.95)
        end
    end
    button:HookScript("OnEnter", function() Sparkle(true) end)
    button:HookScript("OnLeave", function() Sparkle(false) end)
    button:HookScript("OnHide", function() Sparkle(false) end)
end

-- Icons sit slightly dimmed and light up with a pulsing golden ring while hovered.
function ns.AddIconGlow(button, icon, scale)
    if not button or not icon or button._rbGlow then return end
    local size = (icon:GetWidth() or 16) * (scale or 1.9)
    local glow = button:CreateTexture(nil, "OVERLAY")
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetSize(size, size)
    glow:SetPoint("CENTER", icon, "CENTER", 0, 0)
    glow:SetVertexColor(1, 0.82, 0.35)
    glow:SetAlpha(0)
    button._rbGlow = glow
    icon:SetVertexColor(0.82, 0.82, 0.82)
    local pulse
    pcall(function()
        pulse = glow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.55); fade:SetToAlpha(1); fade:SetDuration(0.7); fade:SetSmoothing("IN_OUT")
    end)
    local function Off()
        if pulse then pulse:Stop() end
        glow:SetAlpha(0)
        icon:SetVertexColor(0.82, 0.82, 0.82)
    end
    button:HookScript("OnEnter", function()
        glow:SetAlpha(0.9)
        icon:SetVertexColor(1, 1, 1)
        if pulse then pulse:Play() end
    end)
    button:HookScript("OnLeave", Off)
    button:HookScript("OnHide", Off)
end

function ns.MakeContainerBorderless(frame)
    if not frame then return end
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        frame:SetBackdropColor(ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 0)
        frame:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 0)
    end
end

function ns.ApplySubpanelGeometry(frame, f)
    if not frame or not f or not f.sidebar then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", f.sidebar, "TOPRIGHT", 12, -(ns.subpanelTopInset or 0))
    frame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 20)
    ns.MakeContainerBorderless(frame)
end

function ns.MakeFlatBox(parent, r, g, b, a, br, bg, bb, ba)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetSize(1, 1)
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1, tile = false })
    box:SetBackdropColor(r or ns.Palette.card.r, g or ns.Palette.card.g, b or ns.Palette.card.b, a or 0.98)
    box:SetBackdropBorderColor(br or ns.Palette.border.r, bg or ns.Palette.border.g, bb or ns.Palette.border.b, ba or 1)
    return box
end

-- Grey hint shown inside an EditBox while it is empty and unfocused. It is a separate
-- FontString, never the box's text, so the box value stays truly empty.
function ns.AddEditHint(edit, text)
    if not edit then return end
    if edit.hint then edit.hint:SetText("|cff77736a" .. tostring(text) .. "|r"); return edit.hint end
    local hint = edit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("LEFT", 9, 0)
    hint:SetPoint("RIGHT", -9, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    hint:SetText("|cff77736a" .. tostring(text) .. "|r")
    edit.hint = hint
    local function Update()
        hint:SetShown((edit:GetText() or "") == "" and not edit:HasFocus())
    end
    edit:HookScript("OnTextChanged", Update)
    edit:HookScript("OnEditFocusGained", Update)
    edit:HookScript("OnEditFocusLost", Update)
    edit:HookScript("OnShow", Update)
    Update()
    return hint
end

function ns.StyleScrollFrame(scrollFrame)
    if not scrollFrame then
        return
    end
    scrollFrame:SetClipsChildren(true)
    local scrollChild = scrollFrame.GetScrollChild and scrollFrame:GetScrollChild()
    if scrollChild and scrollChild.SetClipsChildren then
        scrollChild:SetClipsChildren(true)
    end
    if scrollChild and not scrollChild.redBookWidthClamped then
        scrollChild.redBookWidthClamped = true
        local setWidth = scrollChild.SetWidth
        scrollChild.SetWidth = function(self, width)
            local limit = (scrollFrame:GetWidth() or 0) - 12
            if limit > 1 and type(width) == "number" and width > limit then width = limit end
            setWidth(self, width)
        end
    end
    if scrollFrame.redBookSlimScrollbar then
        return scrollFrame
    end

    scrollFrame.redBookSlimScrollbar = true

    local sb = scrollFrame.ScrollBar or
        (_G and scrollFrame:GetName() and _G[scrollFrame:GetName() .. "ScrollBar"])
    if sb then
        sb:Hide()
        sb:SetAlpha(0)
        if sb.EnableMouse then sb:EnableMouse(false) end
        if sb.HookScript then
            sb:HookScript("OnShow", function(self) self:Hide() end)
        end
    end

    local function HideTextureTree(frame)
        if not frame then return end
        if frame.GetRegions then
            for _, region in ipairs({ frame:GetRegions() }) do
                if region:GetObjectType() == "Texture" then
                    region:SetAlpha(0)
                end
            end
        end
    end

    if scrollFrame.ScrollBar then
        scrollFrame.ScrollBar:Hide()
        HideTextureTree(scrollFrame.ScrollBar)
    end
    if scrollFrame.ScrollUpButton then
        scrollFrame.ScrollUpButton:Hide()
    end
    if scrollFrame.ScrollDownButton then
        scrollFrame.ScrollDownButton:Hide()
    end
    HideTextureTree(scrollFrame)

    local track = CreateFrame("Frame", nil, scrollFrame)
    track:SetPoint("TOPRIGHT", scrollFrame, "TOPRIGHT", -2, 0)
    track:SetPoint("BOTTOMRIGHT", scrollFrame, "BOTTOMRIGHT", -2, 0)
    track:SetWidth(6)
    track:SetFrameLevel(scrollFrame:GetFrameLevel() + 20)
    track.texture = track:CreateTexture(nil, "BACKGROUND")
    track.texture:SetAllPoints(track)
    track.texture:SetColorTexture(16 / 255, 17 / 255, 20 / 255, 0.75)

    local slider = CreateFrame("Slider", nil, track)
    slider:SetPoint("TOPLEFT", 0, 0)
    slider:SetPoint("BOTTOMRIGHT", 0, 0)
    slider:SetOrientation("VERTICAL")
    slider:SetMinMaxValues(0, 1)
    slider:SetValue(0)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(false)
    slider:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
    slider.thumb = slider:GetThumbTexture()
    if slider.thumb then
        slider.thumb:SetWidth(6)
        slider.thumb:SetColorTexture(58 / 255, 63 / 255, 75 / 255, 1)
        slider.thumb:SetPoint("CENTER")
    end

    local dragging = false
    local function SetThumbGold()
        if slider.thumb then
            slider.thumb:SetColorTexture(212 / 255, 175 / 255, 55 / 255, 1)
        end
    end
    local function SetThumbSlate()
        if not dragging and slider.thumb then
            slider.thumb:SetColorTexture(58 / 255, 63 / 255, 75 / 255, 1)
        end
    end

    slider:SetScript("OnEnter", SetThumbGold)
    slider:SetScript("OnLeave", SetThumbSlate)
    slider:SetScript("OnMouseDown", function()
        dragging = true
        SetThumbGold()
    end)
    slider:SetScript("OnMouseUp", function()
        dragging = false
        SetThumbSlate()
    end)

    local function RefreshScrollbar()
        local range = math.max(0, scrollFrame:GetVerticalScrollRange() or 0)
        local height = math.max(1, scrollFrame:GetHeight() or 1)
        local child = scrollFrame:GetScrollChild()

        if child then
            child:SetWidth(math.max(1, (scrollFrame:GetWidth() or 1) - 12))
        end

        if range <= 0 then
            track:Hide()
            scrollFrame:SetVerticalScroll(0)
            return
        end

        track:Show()
        slider:SetMinMaxValues(0, range)
        slider:SetValue(scrollFrame:GetVerticalScroll() or 0)

        local thumbHeight = math.max(24, math.min(height, height * height / (height + range)))
        if slider.thumb then
            slider.thumb:SetHeight(thumbHeight)
        end
    end

    -- Only a drag of the bar is the user moving the view; the bar's own refreshes also set the value and must not count.
    slider:SetScript("OnValueChanged", function(self, value)
        scrollFrame:SetVerticalScroll(value)
        if dragging and scrollFrame.onUserScroll then scrollFrame.onUserScroll(value) end
    end)

    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, self:GetVerticalScrollRange() or 0)
        local current = self:GetVerticalScroll() or 0
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, current - (delta * 24))))
        RefreshScrollbar()
    end)

    scrollFrame:HookScript("OnSizeChanged", RefreshScrollbar)
    scrollFrame:HookScript("OnVerticalScroll", RefreshScrollbar)
    scrollFrame.redBookRefreshScrollbar = RefreshScrollbar
    track.redBookRefreshScrollbar = RefreshScrollbar

    local updateElapsed = 0
    scrollFrame:SetScript("OnUpdate", function(self, elapsed)
        updateElapsed = updateElapsed + (elapsed or 0)
        if updateElapsed >= 0.25 then
            updateElapsed = 0
            RefreshScrollbar()
        end
    end)

    if C_Timer and C_Timer.After then
        C_Timer.After(0, RefreshScrollbar)
    else
        RefreshScrollbar()
    end

    return scrollFrame
end

function ns.CreateCard(parent, title, w, h)
    local card = ns.MakeFlatBox(parent)
    card:SetSize(w or 348, h or 160)
    ns.ApplyCardStyle(card)
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.title:SetPoint("TOPLEFT", 14, -12)
    card.title:SetJustifyH("LEFT")
    card.title:SetText("|cffd4af37" .. tostring(title or "") .. "|r")
    card.title:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    return card
end

function ns.CreateHeaderBar(parent, title, w, h)
    local header = ns.MakeFlatBox(parent)
    header:SetSize(w or 400, h or 32)
    header:SetBackdropColor(0.10, 0.105, 0.125, 1)
    header:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    header.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header.title:SetPoint("LEFT", 14, 0)
    header.title:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    header.title:SetText("|cffd4af37" .. tostring(title or "") .. "|r")
    return header
end

function ns.CreatePillButton(parent, w, h, label)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or 96, h or 24)
    b:SetBackdrop(ns.ButtonBackdrop())
    b:SetBackdropColor(0.105, 0.115, 0.135, 1)
    b:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    ns.AddGloss(b)
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetPoint("CENTER")
    b.txt:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    b.txt:SetText("|cffd4af37" .. tostring(label or "") .. "|r")
    b.SetActive = function(self, active)
        self.active = active and true or false
        self:SetBackdropColor(active and 0.24 or 0.105,
            active and 0.17 or 0.115,
            active and 0.095 or 0.135, 1)
        self:SetBackdropBorderColor(active and ns.Palette.gold.r or ns.Palette.border.r,
            active and ns.Palette.gold.g or ns.Palette.border.g,
            active and ns.Palette.gold.b or ns.Palette.border.b, 1)
    end
    b:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.14, 0.125, 0.085, 1)
        self:SetBackdropBorderColor(ns.Palette.goldHover.r, ns.Palette.goldHover.g, ns.Palette.goldHover.b, 1)
    end)
    b:SetScript("OnLeave", function(self) self:SetActive(self.active) end)
    b:SetActive(false)
    return b
end

function ns.ClearPooledRows(rows)
    for _, row in ipairs(rows or {}) do
        if row then
            row:Hide()
            if row.GetRegions then
                for _, region in ipairs({ row:GetRegions() }) do
                    if region:GetObjectType() == "FontString" then
                        region:SetText("")
                    end
                end
            end
        end
    end
end

function ns.CreateTabButton(parent, w, h, label)
    local tab = ns.CreatePillButton(parent, w, h, label)
    tab.txt:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    tab.activeLine = tab:CreateTexture(nil, "OVERLAY")
    tab.activeLine:SetPoint("BOTTOMLEFT", 10, -1)
    tab.activeLine:SetPoint("BOTTOMRIGHT", -10, -1)
    tab.activeLine:SetHeight(3)
    tab.activeLine:SetColorTexture(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
    tab.activeLine:Hide()
    tab.SetActive = function(self, active)
        self.active = active and true or false
        self:SetBackdropColor(active and 0.24 or 0.095, active and 0.17 or 0.105, active and 0.095 or 0.125, 1)
        self:SetBackdropBorderColor(active and ns.Palette.gold.r or ns.Palette.border.r,
            active and ns.Palette.gold.g or ns.Palette.border.g,
            active and ns.Palette.gold.b or ns.Palette.border.b, 1)
        self.txt:SetText((active and "|cffd4af37" or "|cffaaa38f") .. tostring(label or "") .. "|r")
        self.activeLine:SetShown(active)
    end
    tab:SetActive(false)
    tab:SetScript("OnLeave", function(self)
        if ns.mainPage then self:SetActive(self.active) end
    end)
    return tab
end

function ns.CreateIconTab(parent, h, label, iconPath)
    local tab = ns.CreateTabButton(parent, 96, h, label)
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetSize(h >= 30 and 18 or (h >= 26 and 16 or 12), h >= 30 and 18 or (h >= 26 and 16 or 12))
    tab.icon:SetPoint("LEFT", 11, 0)
    tab.icon:SetTexture(iconPath)
    tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ns.AddIconGlow(tab, tab.icon)
    tab.txt:ClearAllPoints()
    tab.txt:SetPoint("LEFT", tab.icon, "RIGHT", 5, 0)
    tab.txt:SetJustifyH("LEFT")
    tab.txt:SetText((tab.active and "|cffd4af37" or "|cffaaa38f") .. tostring(label or "") .. "|r")
    tab:SetWidth(tab.icon:GetWidth() + tab.txt:GetStringWidth() + 22)
    tab.SetIconText = function(self, active)
        self.txt:SetText((active and "|cffd4af37" or "|cffaaa38f") .. tostring(label or "") .. "|r")
        self:SetWidth(self.icon:GetWidth() + self.txt:GetStringWidth() + 22)
    end
    tab.SetActive = function(self, active)
        self.active = active and true or false
        self:SetBackdropColor(active and 0.24 or 0.095, active and 0.17 or 0.105, active and 0.095 or 0.125, 1)
        self:SetBackdropBorderColor(active and ns.Palette.gold.r or ns.Palette.border.r,
            active and ns.Palette.gold.g or ns.Palette.border.g,
            active and ns.Palette.gold.b or ns.Palette.border.b, 1)
        self:SetIconText(active)
        self.activeLine:SetShown(active)
    end
    tab:SetActive(false)
    ns.ApplyBrickSkin(tab)
    tab:SetIconText(tab.active)
    return tab
end

-- Inlaid-plate tab skin: a dark plate with a thin gold edge and bright lettering (high contrast over the header art). The plate
-- sits slightly raised over a shadow; pressing a tab pushes it down onto the shadow and it springs back up. The tab icon is
-- cut into a small round medallion. Used by the book's page tabs and sub tabs. The tab keeps its own behaviour; only how it
-- looks and moves changes.
local PRESS, LIFT = 2, 3
local ICON_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local BRICK = {
    on    = { fill = { 0.27, 0.19, 0.07 }, edge = { 1.00, 0.84, 0.30 }, text = { 1.00, 0.88, 0.42 }, top = { 1.0, 0.86, 0.45, 0.45 } },
    off   = { fill = { 0.08, 0.09, 0.11 }, edge = { 0.50, 0.40, 0.18 }, text = { 0.86, 0.82, 0.72 }, top = { 1.0, 0.90, 0.60, 0.10 } },
    hover = { fill = { 0.17, 0.14, 0.09 }, edge = { 0.85, 0.70, 0.26 }, text = { 1.00, 0.96, 0.80 }, top = { 1.0, 0.88, 0.55, 0.28 } },
}

local function BrickHex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

function ns.ApplyBrickSkin(tab, opts)
    if tab.brickSkinned then return end
    tab.brickSkinned = true
    local height = (tab.GetHeight and tab:GetHeight()) or 24

    -- the old flat look is switched off (its colour calls become no-ops)
    pcall(tab.SetBackdropColor, tab, 0, 0, 0, 0)
    pcall(tab.SetBackdropBorderColor, tab, 0, 0, 0, 0)
    tab.SetBackdropColor = function() end
    tab.SetBackdropBorderColor = function() end
    if tab.activeLine then tab.activeLine:Hide(); tab.activeLine.SetShown = function() end end

    -- the shadow under the raised plate, then the plate: a fill, a 1px edge on each side and a light line along the top
    tab.brickShadow = tab:CreateTexture(nil, "BACKGROUND", nil, -6)
    tab.brickShadow:SetPoint("BOTTOMLEFT", 2, 0); tab.brickShadow:SetPoint("BOTTOMRIGHT", -2, 0); tab.brickShadow:SetHeight(LIFT + 2)
    tab.brickShadow:SetColorTexture(0, 0, 0, 0.65)
    tab.brickPieces = {}
    for _, name in ipairs({ "C", "T", "B", "L", "R", "S" }) do
        local texture = tab:CreateTexture(nil, "BACKGROUND", nil, name == "C" and -5 or (name == "S" and -3 or -4))
        texture:SetColorTexture(1, 1, 1, 1)
        tab.brickPieces[name] = texture
    end

    -- the lettering is the real text, recoloured per state
    local fontPath, fontSize = tab.txt:GetFont()
    if type(fontPath) ~= "string" then fontPath, fontSize = "Fonts\\FRIZQT__.TTF", 12 end
    tab.txt:SetFont(fontPath, tonumber(fontSize) or 12, "")
    local plainSetText = tab.txt.SetText
    tab.txt.SetText = function(self, text)
        local plain = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local palette = tab.brickHover and BRICK.hover or (tab.active and BRICK.on or BRICK.off)
        plainSetText(self, BrickHex(palette.text) .. plain .. "|r")
    end

    local iconX = 8
    if tab.icon and tab.icon.GetPoint then
        local _, _, _, x = tab.icon:GetPoint(1)
        if type(x) == "number" then iconX = x end
    end
    -- a round medallion instead of a square picture
    if tab.icon and tab.CreateMaskTexture then
        local mask = tab:CreateMaskTexture()
        mask:SetTexture(ICON_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(tab.icon)
        tab.icon:AddMaskTexture(mask)
        tab.icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
        tab.iconMask = mask
    end

    local press = { p = 0, phase = nil, held = false }
    local function Tint()
        local palette = tab.brickHover and BRICK.hover or (tab.active and BRICK.on or BRICK.off)
        local dim = 1 - 0.16 * press.p
        local P = tab.brickPieces
        P.C:SetVertexColor(palette.fill[1] * dim, palette.fill[2] * dim, palette.fill[3] * dim)
        for _, name in ipairs({ "T", "B", "L", "R" }) do
            P[name]:SetVertexColor(palette.edge[1] * dim, palette.edge[2] * dim, palette.edge[3] * dim)
        end
        P.S:SetVertexColor(palette.top[1], palette.top[2], palette.top[3], palette.top[4])
    end
    local function Layout(depth)
        local d = depth * PRESS
        local top, bottom = -1 - d, LIFT - d
        local P = tab.brickPieces
        P.C:ClearAllPoints(); P.C:SetPoint("TOPLEFT", tab, "TOPLEFT", 1, top); P.C:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -1, bottom)
        P.T:ClearAllPoints(); P.T:SetPoint("TOPLEFT", tab, "TOPLEFT", 1, top); P.T:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -1, top); P.T:SetHeight(1)
        P.B:ClearAllPoints(); P.B:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 1, bottom); P.B:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -1, bottom); P.B:SetHeight(1)
        P.L:ClearAllPoints(); P.L:SetPoint("TOPLEFT", tab, "TOPLEFT", 1, top); P.L:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 1, bottom); P.L:SetWidth(1)
        P.R:ClearAllPoints(); P.R:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -1, top); P.R:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -1, bottom); P.R:SetWidth(1)
        P.S:ClearAllPoints(); P.S:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, top - 1); P.S:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -2, top - 1); P.S:SetHeight(1)
        Tint()
        local y = (LIFT - 1) / 2 - d
        if tab.icon then
            tab.icon:ClearAllPoints()
            tab.icon:SetPoint("LEFT", tab, "LEFT", iconX, y)
        else
            tab.txt:ClearAllPoints()
            tab.txt:SetPoint("CENTER", tab, "CENTER", 0, y)
        end
    end

    local function Paint()
        Tint()
        local text = tab.txt:GetText()
        if text and text ~= "" then tab.txt:SetText(text) end
    end
    tab.RepaintBrick = Paint

    local plainSetActive = tab.SetActive
    if plainSetActive then
        tab.SetActive = function(self, active)
            plainSetActive(self, active)
            Paint()
        end
    end

    -- the press: down quickly, held while the mouse is down, back up a little slower
    local function Step(self, dt)
        if press.phase == "down" then
            press.p = press.p + dt / 0.05
            if press.p >= 1 then
                press.p = 1
                if not press.held then press.phase = "up" end
            end
        elseif press.phase == "up" then
            press.p = press.p - dt / 0.17
            if press.p <= 0 then press.p, press.phase = 0, nil end
        end
        Layout(press.p)
        if not press.phase then self:SetScript("OnUpdate", nil) end
    end
    local function Start(held)
        press.held = held
        if press.phase == nil or press.phase == "up" then press.phase = "down" end
        tab:SetScript("OnUpdate", Step)
    end
    tab:HookScript("OnMouseDown", function() Start(true) end)
    tab:HookScript("OnMouseUp", function()
        press.held = false
        if press.phase == "down" and press.p >= 1 then press.phase = "up" end
    end)
    -- a keyboard or scripted click has no mouse press: give it a quick down-and-up
    tab:HookScript("OnClick", function() if not press.phase then Start(false) end end)
    tab:HookScript("OnEnter", function() tab.brickHover = true; Paint() end)
    tab:HookScript("OnLeave", function() tab.brickHover = false; Paint() end)

    Layout(0)
    Paint()
end

function ns.CreateIconButton(parent, w, h, iconPath, tooltipText)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w, h)
    b:SetBackdrop(ns.ButtonBackdrop())
    b:SetBackdropColor(ns.Palette.elevated.r, ns.Palette.elevated.g, ns.Palette.elevated.b, 1)
    b:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    ns.AddGloss(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("CENTER")
    b.icon:SetSize(h - 10, h - 10)
    b.icon:SetTexture(iconPath)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ns.AddIconGlow(b, b.icon)
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(ns.Palette.goldHover.r, ns.Palette.goldHover.g, ns.Palette.goldHover.b, 1)
        if tooltipText then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(tooltipText, 1, 0.95, 0.78)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        GameTooltip:Hide()
    end)
    b:SetScript("OnMouseDown", function() ns.RaiseMainWindow() end)
    return b
end

function ns.MakeFlatBtn(parent, w, h, label, prefix)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w, h)
    b:SetBackdrop(ns.ButtonBackdrop())
    ns.AddGloss(b)
    b:SetBackdropColor(0.105, 0.115, 0.135, 1)
    b:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetPoint("CENTER"); b.txt:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE"); b.txt:SetText((prefix or "|cfff0e2c6") .. label .. "|r")
    b:SetScript("OnEnter", function(self) self:SetBackdropColor(0.18, 0.155, 0.095, 1); self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1) end)
    b:SetScript("OnLeave", function(self)
        if self.active then
            self:SetBackdropColor(0.19, 0.145, 0.075, 1); self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        elseif self.key and ns.currentFilter == self.key then
            self:SetBackdropColor(0.16, 0.125, 0.070, 1); self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        else
            self:SetBackdropColor(self.defaultR or 0.105, self.defaultG or 0.115, self.defaultB or 0.135, 1); self:SetBackdropBorderColor(self.defaultBR or ns.Palette.border.r, self.defaultBG or ns.Palette.border.g, self.defaultBB or ns.Palette.border.b, 1)
        end
    end)
    b:SetScript("OnMouseDown", function() ns.RaiseMainWindow() end)
    return b
end

local SECTION_ICONS = {
    ALL = "Interface\\Icons\\INV_Misc_Book_09", RECENT = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    LOOT = "Interface\\Icons\\INV_Misc_Coin_01", BOSS = "Interface\\Icons\\Ability_Warrior_SavageBlow",
    DUNGEON = "Interface\\Icons\\INV_Misc_Map_01", NOTES = "Interface\\Icons\\INV_Misc_Note_01",
    GUILD_ROSTER = "Interface\\Icons\\INV_Misc_GroupLooking", GUILD_INFO = "Interface\\Icons\\INV_Letter_15",
    FOLDERS = "Interface\\Icons\\INV_Misc_Book_08", DESK = "Interface\\Icons\\INV_Misc_Note_05", CRAFTERS = "Interface\\Icons\\Trade_BlackSmithing",
    CRAFT_REQUESTS = "Interface\\Icons\\Trade_BlackSmithing",
    CALENDAR = "Interface\\Icons\\INV_Misc_EngGizmos_17", CHAT = "Interface\\Icons\\INV_Letter_15",
    POLLS = "Interface\\Icons\\INV_Misc_Note_02", DKP = "Interface\\Icons\\INV_Misc_Coin_01",
    BANK = "Interface\\Icons\\INV_Misc_Bag_08", BANK_REQUESTS = "Interface\\Icons\\INV_Misc_Bag_08",
    RAID = "Interface\\Icons\\INV_Misc_Map_01", OFFICERS = "Interface\\Icons\\INV_Misc_Note_01"
}

function ns.SetSectionTitle(f, text)
    local icon = SECTION_ICONS[ns.currentFilter] or SECTION_ICONS.ALL
    f.sec2:SetText("|T" .. icon .. ":16:16|t " .. tostring(text or ""))
    f.sec2:Hide()
end

function ns.ShowCopyExport()
    ns.InitDB()
    if not ns.copyFrame then
        local cf = ns.MakeFlatBox(UIParent, 0.07, 0.07, 0.09, 0.98, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        cf:SetSize(520, 340); cf:SetPoint("CENTER")
        ns.ConfigureInternalPopover(cf)
        local hdr = cf:CreateFontString(nil, "OVERLAY", "GameFontNormal"); hdr:SetPoint("TOP", 0, -12); hdr:SetText("|cffe5b84bPress Ctrl+C to Copy Chronicle|r")
        local eb = CreateFrame("EditBox", nil, cf); eb:SetMultiLine(true); eb:SetFontObject(GameFontHighlightSmall)
        eb:SetPoint("TOPLEFT", 14, -36); eb:SetPoint("BOTTOMRIGHT", -14, 42); eb:SetAutoFocus(true)
        local cl = ns.MakeFlatBtn(cf, 90, 24, "Close", "|cffd8cfc0"); cl:SetPoint("BOTTOM", 0, 10); cl:SetScript("OnClick", function() cf:Hide() end)
        cf.eb = eb; ns.copyFrame = cf
    end
    local out = {}
    for i = math.max(1, #RedBookDB.entries - 40), #RedBookDB.entries do
        local e = RedBookDB.entries[i]
        if e then table.insert(out, string.format("[%s] %s (%s): %s", e.ts or "", e.char or "?", e.cat or "Note", e.text or "")) end
    end
    ns.copyFrame.eb:SetText(table.concat(out, "\n")); ns.copyFrame:Show(); ns.copyFrame.eb:HighlightText()
end

function ns.GetHeaderBannerPath()
    ns.InitDB()
    local custom = strtrim(tostring(RedBookCharDB.customBanner or "")):gsub("/", "\\")
    if custom ~= "" then
        if not custom:lower():match("^interface\\") then
            custom = "Interface\\AddOns\\RedBook\\Banners\\" .. custom
        end
        custom = custom:gsub("%.tga$", "")
        return custom
    end
    return "Interface\\AddOns\\RedBook\\RedBook_Banner"
end

local function CreateModalCheckbox(parent, label, checked)
    local row = ns.MakeFlatBtn(parent, 22, 22, "", "|cfff0e2c6")
    row.mark = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.mark:SetPoint("CENTER")
    row.SetChecked = function(self, value)
        self.checked = value and true or false
        self.mark:SetText(self.checked and "|cff44ff88X|r" or "")
    end
    row.GetChecked = function(self) return self.checked and true or false end
    row:SetChecked(checked)
    row.label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetPoint("LEFT", row, "RIGHT", 7, 0)
    row.label:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    row.label:SetText("|cffcfc7af" .. label .. "|r")
    row:SetScript("OnClick", function(self) self:SetChecked(not self:GetChecked()) end)
    return row
end
ns.CreateModalCheckbox = CreateModalCheckbox

-- The Settings window lives in RedBook_Settings.lua (ns.CreateSettingsModal).

function ns.ShowCopyTextFrame(text, title)
    if not ns.copyFrame then
        ns.copyFrame = ns.MakeFlatBox(UIParent, 0.07, 0.07, 0.09, 0.98, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        ns.copyFrame:SetSize(520, 340)
        ns.copyFrame:SetPoint("CENTER")
        ns.ConfigureInternalPopover(ns.copyFrame)
        local hdr = ns.copyFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetPoint("TOP", 0, -12)
        ns.copyFrame.hdr = hdr
        -- Long text (the tour report is 60+ lines) needs a scroll frame and a raised letter limit, otherwise the box
        -- cuts the text off and Ctrl+C silently copies nothing new.
        local scroll = CreateFrame("ScrollFrame", nil, ns.copyFrame)
        scroll:SetPoint("TOPLEFT", 14, -36)
        scroll:SetPoint("BOTTOMRIGHT", -30, 42)
        scroll:EnableMouseWheel(true)
        ns.copyFrame.eb = CreateFrame("EditBox", nil, scroll)
        ns.copyFrame.eb:SetMultiLine(true)
        ns.copyFrame.eb:SetFontObject(GameFontHighlightSmall)
        ns.copyFrame.eb:SetMaxLetters(0)
        ns.copyFrame.eb:SetWidth(470)
        ns.copyFrame.eb:SetAutoFocus(false)
        ns.copyFrame.eb:SetScript("OnEscapePressed", function() ns.copyFrame:Hide() end)
        scroll:SetScrollChild(ns.copyFrame.eb)
        if ns.StyleScrollFrame then ns.StyleScrollFrame(scroll) end
        ns.copyFrame.scroll = scroll
        local selectAll = ns.MakeFlatBtn(ns.copyFrame, 90, 24, "Select All", "|cffd4af37")
        selectAll:SetPoint("BOTTOM", -50, 10)
        selectAll:SetScript("OnClick", function() ns.copyFrame.eb:SetFocus(); ns.copyFrame.eb:HighlightText() end)
        local close = ns.MakeFlatBtn(ns.copyFrame, 90, 24, "Close", "|cffd8cfc0")
        close:SetPoint("BOTTOM", 50, 10)
        close:SetScript("OnClick", function() ns.copyFrame:Hide() end)
    end
    ns.copyFrame.hdr:SetText("|cffe5b84b" .. (title or "Press Ctrl+C to Copy Banner Request") .. "|r")
    ns.copyFrame.eb:SetText(text or "")
    ns.copyFrame:Show()
    -- Highlight after the box has laid out its text; highlighting in the same frame can select nothing.
    local function Select()
        if ns.copyFrame:IsShown() then ns.copyFrame.eb:SetFocus(); ns.copyFrame.eb:HighlightText() end
    end
    Select()
    if C_Timer and C_Timer.After then C_Timer.After(0.1, Select) end
end

function ns.CreateMinimapButton()
    if ns.minimapBtn then return ns.minimapBtn end
    ns.InitDB()
    RedBookDB.launcherPos = RedBookDB.launcherPos or {}
    if RedBookDB.buttonBagOpen == nil then RedBookDB.buttonBagOpen = false end

    local b = _G.RedBookMinimapButton
    if not b then b = CreateFrame("Button", "RedBookMinimapButton", UIParent) end
    b:SetSize(36, 36)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(40)
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:EnableMouse(true)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")

    for _, region in ipairs({ b:GetRegions() }) do
        if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
    end

    -- Gold ring and dark disc replace the logo's baked-in brass rim; the logo is cropped to its inner disc.
    local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
    local function Round(region)
        if not b.CreateMaskTexture then return end
        local mask = b:CreateMaskTexture()
        mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(region)
        region:AddMaskTexture(mask)
    end
    b.ring = b:CreateTexture(nil, "BACKGROUND", nil, 0)
    b.ring:SetAllPoints(); b.ring:SetColorTexture(212 / 255, 175 / 255, 55 / 255, 0.95); Round(b.ring)
    b.disc = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.disc:SetPoint("TOPLEFT", 2, -2); b.disc:SetPoint("BOTTOMRIGHT", -2, 2)
    b.disc:SetColorTexture(0.08, 0.09, 0.11, 1); Round(b.disc)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3); icon:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:SetTexture("Interface\\AddOns\\RedBook\\RedBook_Logo")
    icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    Round(icon)

    local pip = b:CreateTexture(nil, "OVERLAY")
    pip:SetSize(4, 4)
    pip:SetPoint("RIGHT", -1, 0)
    pip:SetColorTexture(212 / 255, 175 / 255, 55 / 255, 0.95)
    if pip.SetMask then pip:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask") end

    local bag = CreateFrame("Frame", "RedBookButtonBag", UIParent)
    bag:SetSize(1, 1)
    bag:SetFrameStrata("LOW")
    bag:SetFrameLevel(0)
    bag:SetClampedToScreen(true)
    bag:EnableMouse(false)
    if bag.SetBackdrop then bag:SetBackdrop(nil) end
    bag.buttons = {}
    bag.proxyPool = {}
    bag.targets = {}
    bag:Hide()

    local function UpdateBagPosition()
        bag:ClearAllPoints()
        bag:SetPoint("CENTER", b, "CENTER", 0, 0)
        pip:SetPoint("RIGHT", -1, 0)
        pip:SetSize(RedBookDB.buttonBagOpen and 4 or 3, RedBookDB.buttonBagOpen and 4 or 3)
    end

    local function UpdateLauncherPos()
        b:ClearAllPoints()
        b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", RedBookDB.launcherPos.x, RedBookDB.launcherPos.y)
        UpdateBagPosition()
    end

    -- First run: park the button just beside the minimap (it used to sit at the minimap's centre, hidden underneath it).
    -- The spot is recomputed a few seconds after login (other UI addons move the minimap) until the owner drags it.
    local function DefaultLauncherPos()
        local ui = UIParent:GetEffectiveScale() or 1
        local w, h = UIParent:GetWidth() or 1024, UIParent:GetHeight() or 768
        local mx, my
        if Minimap and Minimap:GetCenter() then
            mx, my = Minimap:GetCenter()
            local ratio = (Minimap:GetEffectiveScale() or ui) / ui
            local half = (Minimap:GetWidth() or 140) * ratio / 2
            mx, my = mx * ratio, my * ratio
            local x = mx - half - 26
            if x < 30 then x = mx + half + 26 end
            return math.max(24, math.min(w - 24, x)), math.max(24, math.min(h - 24, my))
        end
        return w - 140, h - 120
    end

    function ns.ResetLauncherPosition()
        RedBookDB.launcherPos = { auto = true }
        RedBookDB.launcherPos.x, RedBookDB.launcherPos.y = DefaultLauncherPos()
        UpdateLauncherPos()
        b:Show()
    end

    if RedBookDB.launcherPos.x and RedBookDB.launcherPos.y then
        UpdateLauncherPos()
    elseif RedBookDB.minimapX and RedBookDB.minimapY then
        local scale = UIParent:GetEffectiveScale()
        RedBookDB.launcherPos.x = RedBookDB.minimapX / scale
        RedBookDB.launcherPos.y = RedBookDB.minimapY / scale
        UpdateLauncherPos()
    else
        RedBookDB.launcherPos.auto = true
        RedBookDB.launcherPos.x, RedBookDB.launcherPos.y = DefaultLauncherPos()
        UpdateLauncherPos()
    end
    if RedBookDB.launcherPos.auto and C_Timer and C_Timer.After then
        C_Timer.After(5, function()
            if RedBookDB.launcherPos.auto then
                RedBookDB.launcherPos.x, RedBookDB.launcherPos.y = DefaultLauncherPos()
                UpdateLauncherPos()
            end
        end)
    end

    local function SafeGetName(frame)
        local ok, name = pcall(function()
            if frame.IsForbidden and frame:IsForbidden() then return nil end
            if not frame.GetName then return nil end
            return frame:GetName()
        end)
        if not ok or type(name) ~= "string" then return nil end
        return name
    end

    local function IsForbiddenFrame(frame)
        local ok, forbidden = pcall(function()
            if frame.IsForbidden then return frame:IsForbidden() == true end
            return false
        end)
        return not ok or forbidden
    end

    local function IsExcludedAddonButton(frame)
        if not frame or frame == b or frame == bag or frame == Minimap or frame == UIParent then return true end
        if IsForbiddenFrame(frame) then return true end

        local name = SafeGetName(frame)
        if type(name) ~= "string" or name == "" then return true end
        local lowerName = string.lower(name)
        if lowerName:find("redbook", 1, true) or lowerName:find("collector", 1, true) then return true end

        local exclusions = {
            "gametime", "calendar", "clock", "timemanager", "zoom",
            "ping", "quest", "poi", "pin", "waypoint", "vignette", "compass", "blip", "arrow",
        }
        for _, pattern in ipairs(exclusions) do
            if lowerName:find(pattern, 1, true) then return true end
        end
        return false
    end

    local function SafeIsVisible(frame)
        local ok, visible = pcall(function()
            if frame.IsForbidden and frame:IsForbidden() then return false end
            if frame.IsShown and not frame:IsShown() then return false end
            if frame.IsVisible and not frame:IsVisible() then return false end
            return true
        end)
        return ok and visible == true
    end

    local BORDER_ART = { "trackingborder", "background", "highlight", "border", "white8x8", "solid" }

    local function CaptureLook(spec, candidate)
        pcall(function()
            if candidate.GetTexCoord then
                local coords = { candidate:GetTexCoord() }
                if #coords == 4 or #coords == 8 then spec.coords = coords end
            end
            if candidate.GetVertexColor then
                local r, g, b = candidate:GetVertexColor()
                if type(r) == "number" and type(g) == "number" and type(b) == "number" then
                    if (r + g + b) > 0.25 then spec.color = { r, g, b } else spec.dark = true end
                end
            end
            if candidate.IsDesaturated then spec.desat = candidate:IsDesaturated() == true end
        end)
        return spec
    end

    local function ReadIconSpec(candidate, isRegion)
        local ok, tex, atlas = pcall(function()
            if not candidate then return nil end
            if candidate.IsForbidden and candidate:IsForbidden() then return nil end
            if candidate.GetAtlas then
                local a = candidate:GetAtlas()
                if type(a) == "string" and a ~= "" then return nil, a end
            end
            if candidate.GetTexture then return candidate:GetTexture() end
            if type(candidate) == "string" or type(candidate) == "number" then return candidate end
            return nil
        end)
        if not ok then return nil end
        if type(atlas) == "string" and atlas ~= "" then return { atlas = atlas } end
        if type(tex) == "number" then
            local spec = CaptureLook({ tex = tex }, candidate)
            if isRegion and spec.dark then return nil end
            return spec
        end
        if type(tex) == "string" and tex ~= "" then
            if isRegion then
                local lower = string.lower(tex)
                for _, art in ipairs(BORDER_ART) do
                    if lower:find(art, 1, true) then return nil end
                end
            end
            local spec = CaptureLook({ tex = tex }, candidate)
            if isRegion and spec.dark then return nil end
            return spec
        end
        return nil
    end

    local function ResolveIconTexture(frame)
        if frame.dataObject and frame.dataObject.icon then
            local spec = ReadIconSpec(frame.dataObject.icon, false)
            if spec then return spec end
        end
        local candidates = {}
        if frame.icon then candidates[#candidates + 1] = frame.icon end
        if frame.Icon then candidates[#candidates + 1] = frame.Icon end
        pcall(function()
            if frame.GetNormalTexture then
                local normal = frame:GetNormalTexture()
                if normal then candidates[#candidates + 1] = normal end
            end
        end)
        for _, candidate in ipairs(candidates) do
            local spec = ReadIconSpec(candidate, false)
            if spec then return spec end
        end
        if frame.GetRegions then
            local ok, regions = pcall(function() return { frame:GetRegions() } end)
            if ok then
                for pass = 1, 2 do
                    for _, region in ipairs(regions) do
                        local typeOk, objectType = pcall(region.GetObjectType, region)
                        if typeOk and objectType == "Texture" then
                            local layerOk, layer = pcall(region.GetDrawLayer, region)
                            local wanted
                            if pass == 1 then
                                wanted = layerOk and layer == "ARTWORK"
                            else
                                wanted = not (layerOk and (layer == "BACKGROUND" or layer == "OVERLAY" or layer == "HIGHLIGHT"))
                            end
                            if wanted then
                                local spec = ReadIconSpec(region, true)
                                if spec then return spec end
                            end
                        end
                    end
                end
            end
        end
        return nil
    end

    local function IsValidAddonIcon(spec)
        return type(spec) == "table" and (spec.tex ~= nil or spec.atlas ~= nil)
    end

    local function CleanAddonName(name)
        local clean = name:gsub("^LibDBIcon10_", "")
        clean = clean:gsub("MinimapButton$", "")
        clean = clean:gsub("MinimapIcon$", "")
        clean = clean:gsub("Launcher$", "")
        clean = clean:gsub("^LibDBIcon%-", "")
        clean = clean:gsub("([a-z])([A-Z])", "%1 %2")
        clean = clean:gsub("^[_%- ]+", "")
        clean = clean:gsub("[_%- ]+$", "")
        if clean == "" then clean = name end
        return clean
    end

    local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

    local function SetProxyBorder(proxy, gold)
        if not proxy.rim then return end
        if gold then
            proxy.rim:SetColorTexture(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        else
            proxy.rim:SetColorTexture(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        end
    end

    local function MakeProxy(parent, name, template)
        local proxy = CreateFrame("Button", name, parent, template)
        proxy:SetSize(30, 30)
        proxy.rim = proxy:CreateTexture(nil, "BACKGROUND", nil, 0)
        proxy.rim:SetAllPoints(proxy)
        proxy.face = proxy:CreateTexture(nil, "BACKGROUND", nil, 1)
        proxy.face:SetPoint("TOPLEFT", 2, -2)
        proxy.face:SetPoint("BOTTOMRIGHT", -2, 2)
        proxy.face:SetColorTexture(ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 1)
        proxy.icon = proxy:CreateTexture(nil, "ARTWORK")
        proxy.icon:SetPoint("TOPLEFT", 4, -4)
        proxy.icon:SetPoint("BOTTOMRIGHT", -4, 4)
        proxy.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if proxy.CreateMaskTexture then
            for _, region in ipairs({ proxy.rim, proxy.face, proxy.icon }) do
                local mask = proxy:CreateMaskTexture()
                mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                mask:SetAllPoints(region)
                region:AddMaskTexture(mask)
            end
        end
        SetProxyBorder(proxy, false)
        proxy:EnableMouse(true)
        proxy:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
        proxy:Hide()
        return proxy
    end

    local function EnsureProxy(index)
        local proxy = bag.proxyPool[index]
        if proxy then return proxy end
        proxy = MakeProxy(bag, "RedBookProxyRingButton" .. index)
        proxy:SetFrameStrata("LOW")
        proxy:SetFrameLevel(10 + index)
        bag.proxyPool[index] = proxy
        return proxy
    end

    local function ForwardTargetClick(proxy, mouseButton)
        local target = proxy.target
        if not target then return end
        if target.Click then
            local clicked = pcall(target.Click, target, mouseButton)
            if clicked then return end
        end
        if target.dataObject then
            local dataObject = target.dataObject
            if dataObject.OnClick then
                local ok = pcall(dataObject.OnClick, dataObject, target, mouseButton)
                if ok then return end
            end
            if dataObject.OnClick == nil and dataObject.onClick then
                local ok = pcall(dataObject.onClick, dataObject, target, mouseButton)
                if ok then return end
            end
        end
        local handler = nil
        pcall(function()
            if target.GetScript then handler = target:GetScript("OnClick") end
        end)
        if handler then pcall(handler, target, mouseButton) end
    end

    local function ForwardTargetHover(proxy, entered)
        local target = proxy.target
        if not target then
            if entered then
                GameTooltip:SetOwner(proxy, "ANCHOR_LEFT")
                GameTooltip:SetText(proxy.cleanName or "Red Book")
                GameTooltip:Show()
            else
                GameTooltip:Hide()
            end
            return
        end
        local handler = nil
        pcall(function()
            if target.GetScript then
                handler = target:GetScript(entered and "OnEnter" or "OnLeave")
            end
        end)
        if handler then
            pcall(handler, target)
            pcall(function()
                if GameTooltip:IsShown() and GameTooltip:GetOwner() == target then
                    GameTooltip:ClearAllPoints()
                    GameTooltip:SetPoint("BOTTOMLEFT", proxy, "TOPRIGHT", 4, 4)
                end
            end)
            -- Some buttons (action buttons, the game menu) put their tooltip back in the screen corner a moment later; keep it
            -- beside the copy for as long as the mouse is on it. The anchor is re-applied right after anyone else moves the
            -- tooltip (so it never shows in two places), with a per-frame check as a safety net.
            proxy.rbTipTarget = entered and target or nil
            if entered then ns.ringTipProxy = proxy elseif ns.ringTipProxy == proxy then ns.ringTipProxy = nil end
            if not ns._ringTipHooked and GameTooltip then
                ns._ringTipHooked = true
                local busy = false
                local function Reanchor()
                    local held = ns.ringTipProxy
                    if busy or not (held and held.rbTipTarget) then return end
                    if GameTooltip:GetOwner() ~= held.rbTipTarget then return end
                    busy = true
                    GameTooltip:ClearAllPoints()
                    GameTooltip:SetPoint("BOTTOMLEFT", held, "TOPRIGHT", 4, 4)
                    busy = false
                end
                for _, method in ipairs({ "SetPoint", "SetOwner", "Show" }) do
                    pcall(hooksecurefunc, GameTooltip, method, Reanchor)
                end
            end
            if entered and not proxy.rbTipHooked then
                proxy.rbTipHooked = true
                proxy:SetScript("OnUpdate", function(self)
                    local held = self.rbTipTarget
                    if held and GameTooltip:IsShown() and GameTooltip:GetOwner() == held then
                        GameTooltip:ClearAllPoints()
                        GameTooltip:SetPoint("BOTTOMLEFT", self, "TOPRIGHT", 4, 4)
                    end
                end)
            end
            return
        end
        if target.dataObject then
            local dataObject = target.dataObject
            local dataHandler = dataObject[entered and "OnEnter" or "OnLeave"]
            if not dataHandler then dataHandler = dataObject[entered and "onEnter" or "onLeave"] end
            if dataHandler then
                local ok = pcall(dataHandler, dataObject, target)
                if ok then return end
            end
        end
        if entered then
            GameTooltip:SetOwner(proxy, "ANCHOR_LEFT")
            GameTooltip:SetText(proxy.cleanName or "Addon")
            GameTooltip:Show()
        else
            GameTooltip:Hide()
        end
    end

    local function AddTarget(frame, seen, opts)
        if not frame or seen[frame] then return false, "duplicate" end
        if IsExcludedAddonButton(frame) then return false, "excluded" end
        local objectOk, objectType = pcall(function()
            if frame.GetObjectType then return frame:GetObjectType() end
            return nil
        end)
        if not objectOk then return false, "unreadable" end
        if objectType ~= "Button" and objectType ~= "CheckButton" and not (opts and opts.allowFrame and objectType == "Frame") then
            return false, "not a button"
        end
        if not (opts and opts.allowHidden) and not SafeIsVisible(frame) then return false, "hidden" end
        local spec = ResolveIconTexture(frame)
        if not IsValidAddonIcon(spec) then return false, "no icon" end
        seen[frame] = true
        table.insert(bag.targets, frame)
        return true, spec.atlas and ("atlas " .. tostring(spec.atlas)) or ("texture " .. tostring(spec.tex))
    end

    local function OpenQuickJump(item)
        ns.CreateBookUI()
        if not ns.bookFrame then return end
        ns.mainPage = item.mainPage
        ns.currentFilter = item.filter
        ns.selectedMember = nil
        ns.selectedRosterMember = nil
        ns.bookFrame:Show()
        if ns.bookFrame.RefreshPages then ns.bookFrame:RefreshPages() end
    end

    local quickItems = {
        { name = "Hearth", icon = "Interface\\Icons\\INV_Misc_Rune_01", mainPage = "CAMP_FIRE", filter = "HOME" },
        { name = "Roster", icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend", mainPage = "ROSTER", filter = "GUILD_ROSTER" },
        { name = "Raids", icon = "Interface\\Icons\\Achievement_Boss_KelThuzad_01", mainPage = "RAIDS", filter = "RAID" },
        { name = "Treasure & DKP", icon = "Interface\\Icons\\INV_Misc_Coin_01", mainPage = "TREASURE", filter = "DKP" },
        { name = "Bank", icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", mainPage = "BANK", filter = "BANK" },
        { name = "Chronicles", icon = "Interface\\Icons\\INV_Misc_Book_09", mainPage = "CHRONICLES", filter = "ALL" },
    }

    local function ScanTierA(seen, report)
        pcall(function()
            local lib = LibStub and LibStub("LibDBIcon-1.0", true)
            if not lib or not lib.GetButtonList then return end
            local names = lib:GetButtonList()
            if type(names) ~= "table" then return end
            for _, name in ipairs(names) do
                if type(name) == "string" and name ~= "RedBook" then
                    local ok, target = pcall(lib.GetMinimapButton, lib, name)
                    if ok and target then
                        local hiddenByUser = false
                        pcall(function() hiddenByUser = target.db and target.db.hide == true end)
                        local added, why
                        if hiddenByUser then added, why = false, "hidden in its own settings"
                        else added, why = AddTarget(target, seen, { allowHidden = true }) end
                        if added then bag.targets[#bag.targets].cleanName = CleanAddonName(name) end
                        if report then report("LibDBIcon", name, added, why) end
                    end
                end
            end
        end)
    end

    local BLIZZARD_BUTTONS = {
        "QueueStatusButton", "QueueStatusMinimapButton", "MiniMapBattlefieldFrame", "MiniMapLFGFrame",
        "MiniMapMailFrame", "MiniMapTrackingButton", "MiniMapTracking",
        "ExpansionLandingPageMinimapButton", "GarrisonLandingPageMinimapButton",
    }

    local function LooksLikeAddonButtonName(name)
        local lower = string.lower(name)
        if lower:find("^libdbicon10_") then return true end
        if lower:find("minimapbutton", 1, true) or lower:find("minimapicon", 1, true) then return true end
        if lower:find("launcher", 1, true) then return true end
        return lower:find("minimap", 1, true) ~= nil and lower:find("button", 1, true) ~= nil
    end

    local function ScanTierB(seen, report)
        pcall(function()
            local blizzard = {}
            for _, globalName in ipairs(BLIZZARD_BUTTONS) do
                if _G[globalName] then blizzard[#blizzard + 1] = _G[globalName] end
            end
            local cluster = _G.MinimapCluster
            if cluster then
                pcall(function()
                    if cluster.Tracking then blizzard[#blizzard + 1] = cluster.Tracking.Button or cluster.Tracking end
                    if cluster.IndicatorFrame and cluster.IndicatorFrame.MailFrame then
                        blizzard[#blizzard + 1] = cluster.IndicatorFrame.MailFrame
                    end
                end)
            end
            for _, frame in ipairs(blizzard) do
                local added, why = AddTarget(frame, seen, { allowFrame = true })
                if report then report("Blizzard", SafeGetName(frame) or "?", added, why) end
            end

            local roots = {}
            if Minimap then roots[#roots + 1] = { frame = Minimap, allowHidden = false } end
            if _G.MinimapBackdrop then roots[#roots + 1] = { frame = _G.MinimapBackdrop, allowHidden = false } end
            if cluster then roots[#roots + 1] = { frame = cluster, allowHidden = false } end
            local okChildren, uiChildren = pcall(function() return { UIParent:GetChildren() } end)
            if okChildren then
                for _, frame in ipairs(uiChildren) do
                    if frame ~= b and frame ~= bag and frame ~= cluster then
                        local name = SafeGetName(frame)
                        if name and string.lower(name):find("minimap", 1, true) and not IsForbiddenFrame(frame) then
                            roots[#roots + 1] = { frame = frame, allowHidden = true }
                        end
                    end
                end
            end

            local visited = {}
            local function walk(frame, depth, allowHidden)
                if not frame or visited[frame] or depth > 3 then return end
                visited[frame] = true
                local ok, children = pcall(function() return { frame:GetChildren() } end)
                if not ok then return end
                for _, child in ipairs(children) do
                    local name = SafeGetName(child)
                    if name and LooksLikeAddonButtonName(name) then
                        local added, why = AddTarget(child, seen, { allowHidden = allowHidden })
                        if report then report("Minimap", name, added, why) end
                    end
                    walk(child, depth + 1, allowHidden)
                end
            end
            for _, root in ipairs(roots) do walk(root.frame, 0, root.allowHidden) end
        end)
    end

    local function ApplyProxyIcon(proxy, spec)
        proxy.icon:SetTexture(nil)
        proxy.icon:SetVertexColor(1, 1, 1, 1)
        proxy.icon:SetDesaturated(false)
        if type(spec) ~= "table" then return end
        if spec.atlas then
            proxy.icon:SetAtlas(spec.atlas)
        else
            proxy.icon:SetTexture(spec.tex)
            if spec.coords then
                proxy.icon:SetTexCoord(unpack(spec.coords))
            else
                proxy.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            if spec.color then proxy.icon:SetVertexColor(spec.color[1], spec.color[2], spec.color[3], 1) end
            if spec.desat then proxy.icon:SetDesaturated(true) end
        end
    end

    -- The ring's building blocks, shared with the Vortex module (RedBook_Vortex.lua): bars become hubs that open their own rings.
    ns.RingKit = {
        MakeProxy = MakeProxy, ApplyProxyIcon = ApplyProxyIcon, SetProxyBorder = SetProxyBorder,
        ResolveIconTexture = ResolveIconTexture, IsValidAddonIcon = IsValidAddonIcon,
        ForwardTargetClick = ForwardTargetClick, ForwardTargetHover = ForwardTargetHover,
        SafeGetName = SafeGetName, SafeIsVisible = SafeIsVisible,
    }

    -- Buttons spiral out from behind the book icon into the ring (and back in on close), one after another.
    local SWIRL, DURATION, STAGGER = math.pi * 1.5, 0.6, 0.035
    local anim = CreateFrame("Frame")
    anim.dir = 0
    local function AnimTotal()
        return DURATION + STAGGER * math.max(0, #bag.buttons - 1)
    end
    local function PlaceProxies(t)
        t = t or AnimTotal()
        for i, proxy in ipairs(bag.buttons) do
            local u = math.max(0, math.min(1, (t - (i - 1) * STAGGER) / DURATION))
            local e = 1 - (1 - u) ^ 3
            local angle = (proxy.ringAngle or 0) - (1 - e) * SWIRL
            local r = (proxy.ringRadius or 0) * e
            proxy:ClearAllPoints()
            proxy:SetPoint("CENTER", bag, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
            proxy:SetAlpha(e)
        end
    end
    anim:SetScript("OnUpdate", function(self, elapsed)
        if self.dir == 0 then return end
        self.t = (self.t or 0) + self.dir * elapsed
        local total = AnimTotal()
        if self.dir > 0 and self.t >= total then
            self.t, self.dir = total, 0
        elseif self.dir < 0 and self.t <= 0 then
            self.t, self.dir = 0, 0
            bag:Hide()
            for _, proxy in ipairs(bag.proxyPool) do proxy:Hide() end
        end
        PlaceProxies(self.t)
    end)

    local function LayoutButtonBag(report)
        bag.targets = {}
        bag.buttons = {}
        local seen = {}

        ScanTierA(seen, report)
        ScanTierB(seen, report)

        for _, proxy in ipairs(bag.proxyPool) do
            proxy.target = nil
            proxy.quickItem = nil
            proxy.hub = nil
            proxy.cleanName = nil
            proxy.icon:SetTexture(nil)
            proxy:Hide()
        end

        -- Any bar sub rings from the last layout belong to proxies that are about to be reused.
        if ns.Vortex then ns.Vortex.CloseAll(true) end

        local items = {}
        if #bag.targets > 0 then
            for i, target in ipairs(bag.targets) do
                table.insert(items, {
                    target = target,
                    name = target.cleanName or CleanAddonName(SafeGetName(target) or "Addon"),
                    icon = ResolveIconTexture(target),
                })
            end
        else
            for _, item in ipairs(quickItems) do
                table.insert(items, { name = item.name, mainPage = item.mainPage, filter = item.filter, icon = { tex = item.icon }, raw = item })
            end
        end

        -- Bars (the Menu Bar, the bag bar, bars you added) are hubs at the end of the ring: click one to open its own ring.
        -- The addon buttons get a hub of their own too (the "Addons" ring), so the main ring stays small and tidy.
        local hubs = ns.Vortex and ns.Vortex.GetHubs() or {}
        if ns.Vortex and ns.Vortex.AddonHubEnabled() and #bag.targets > 0 then
            local addonItems = items
            items = {}
            table.insert(hubs, 1, {
                key = "ADDONS", name = "Addons", icon = { tex = "Interface\\Icons\\Trade_Engineering" },
                hint = #addonItems .. " addon button" .. (#addonItems == 1 and "" or "s") .. ". Click to open them as a ring.",
                bar = { key = "ADDONS", name = "Addons", provider = function() return addonItems end },
            })
        end
        while #items > math.max(0, 24 - #hubs) do table.remove(items) end
        for _, hub in ipairs(hubs) do
            table.insert(items, { hub = hub, name = hub.name, icon = hub.icon })
        end

        local count = math.min(#items, 24)
        for i = 1, count do
            local item = items[i]
            local proxy = EnsureProxy(i)
            proxy.target = item.target
            proxy.quickItem = item.mainPage and (item.raw or item) or nil
            proxy.hub = item.hub
            proxy.cleanName = item.name
            ApplyProxyIcon(proxy, item.icon)
            proxy:SetScript("OnClick", function(_, mouseButton)
                if proxy.hub then
                    if ns.Vortex then ns.Vortex.ActivateHub(proxy.hub, proxy) end
                    return
                end
                if proxy.quickItem then
                    OpenQuickJump(proxy.quickItem)
                else
                    ForwardTargetClick(proxy, mouseButton)
                end
                if ns.SetButtonBagOpen then ns.SetButtonBagOpen(false) end
            end)
            proxy:SetScript("OnEnter", function()
                SetProxyBorder(proxy, true)
                if proxy.hub then
                    GameTooltip:SetOwner(proxy, "ANCHOR_LEFT")
                    GameTooltip:SetText(proxy.hub.name, 1, 0.95, 0.78)
                    GameTooltip:AddLine(proxy.hub.hint or "Click to open", 1, 1, 1, true)
                    GameTooltip:Show()
                    return
                end
                ForwardTargetHover(proxy, true)
            end)
            proxy:SetScript("OnLeave", function()
                SetProxyBorder(proxy, false)
                if proxy.hub then GameTooltip:Hide(); return end
                ForwardTargetHover(proxy, false)
            end)
            table.insert(bag.buttons, proxy)
        end

        local radius = math.max(54, (count * 36) / (2 * math.pi))
        bag:SetSize(1, 1)

        for i, proxy in ipairs(bag.buttons) do
            proxy.ringAngle = -math.pi / 2 + (i - 1) * (2 * math.pi / count)
            proxy.ringRadius = radius
        end
        PlaceProxies(anim.dir ~= 0 and anim.t or nil)
        UpdateBagPosition()
    end

    local function SetButtonBagOpen(open)
        RedBookDB.buttonBagOpen = open and true or false
        local animate = RedBookDB.buttonBagAnim ~= false
        if open then
            -- Easter egg hook: opening the ring five times in five seconds makes one very dizzy swirl.
            local mega = ns.Eggs and ns.Eggs.NoteRingOpen()
            SWIRL, DURATION = mega and (math.pi * 6) or (math.pi * 1.5), mega and 1.4 or 0.6
            if not (bag:IsShown() and anim.dir < 0) then LayoutButtonBag() end
            bag:Show()
            for _, proxy in ipairs(bag.buttons) do proxy:Show() end
            if animate then
                if not bag:IsShown() or anim.dir == 0 then anim.t = 0 end
                anim.dir = 1
                PlaceProxies(anim.t)
            else
                anim.dir = 0
                PlaceProxies(nil)
            end
            pip:SetSize(4, 4)
        else
            if ns.Vortex then ns.Vortex.CloseAll(true) end
            if animate and bag:IsShown() then
                if anim.dir == 0 then anim.t = AnimTotal() end
                anim.dir = -1
            else
                anim.dir = 0
                bag:Hide()
                for _, proxy in ipairs(bag.proxyPool) do proxy:Hide() end
            end
            pip:SetSize(3, 3)
        end
    end

    ns.LayoutButtonBag = LayoutButtonBag
    ns.SetButtonBagOpen = SetButtonBagOpen

    ns.DebugButtonBag = function()
        local function say(text) print("|cffd9383a[Red Book ring]|r " .. text) end
        local accepted, rejected = 0, 0
        LayoutButtonBag(function(source, name, added, why)
            if added then
                accepted = accepted + 1
                say("+ " .. source .. ": " .. tostring(name) .. " [" .. tostring(why) .. "]")
            else
                rejected = rejected + 1
                say("- " .. source .. ": " .. tostring(name) .. " (" .. tostring(why) .. ")")
            end
        end)
        say(accepted .. " collected, " .. rejected .. " skipped, " .. #bag.buttons .. " shown in ring.")
    end
    if not ns._ringSlashRegistered then
        ns._ringSlashRegistered = true
        SLASH_REDBOOKRING1 = "/rbring"
        SlashCmdList["REDBOOKRING"] = function() ns.DebugButtonBag() end
    end

    if not ns._ringEventFrame then
        local ringEvents = CreateFrame("Frame")
        ns._ringEventFrame = ringEvents
        for _, eventName in ipairs({ "UPDATE_BATTLEFIELD_STATUS", "LFG_QUEUE_STATUS_UPDATE", "UPDATE_PENDING_MAIL" }) do
            pcall(ringEvents.RegisterEvent, ringEvents, eventName)
        end
        ringEvents:SetScript("OnEvent", function()
            if ns._ringRefreshPending or not bag:IsShown() then return end
            ns._ringRefreshPending = true
            C_Timer.After(0.5, function()
                ns._ringRefreshPending = false
                if bag:IsShown() then LayoutButtonBag() end
            end)
        end)
    end
    bag.Layout = LayoutButtonBag
    ns.buttonBag = bag

    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local scale = UIParent:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            local x = math.max(16, math.min((UIParent:GetWidth() or 1024) - 16, cx / scale))
            local y = math.max(16, math.min((UIParent:GetHeight() or 768) - 16, cy / scale))
            RedBookDB.launcherPos.x = x
            RedBookDB.launcherPos.y = y
            RedBookDB.launcherPos.auto = nil
            UpdateLauncherPos()
        end)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    b:SetScript("OnClick", function(_, btn)
        if btn == "LeftButton" then
            if not IsShiftKeyDown() and ns.ToggleChatWindow then
                ns.ToggleChatWindow()
                return
            end
            -- Shift-click goes straight to the book.
            if ns.CreateBookUI then
                ns.CreateBookUI()
            end
            if ns.bookFrame then
                if ns.bookFrame:IsShown() then
                    ns.bookFrame:Hide()
                else
                    ns.bookFrame:Show()
                    if ns.bookFrame.RefreshPages then ns.bookFrame:RefreshPages() end
                end
            elseif SlashCmdList and SlashCmdList["REDBOOK"] then
                SlashCmdList["REDBOOK"]()
            end
        elseif btn == "RightButton" then
            -- Shift-right-click: pick a bar on screen to add to the ring (see RedBook_Vortex.lua).
            if IsShiftKeyDown() and ns.Vortex then
                ns.Vortex.StartPick()
                return
            end
            if bag:IsShown() then
                SetButtonBagOpen(false)
            elseif not ns.Vortex or ns.Vortex.RingAllowed(true) then
                SetButtonBagOpen(true)
            end
        end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("The Red Book")
        GameTooltip:AddLine("Left-Click: open or close Red Book chat", 1, 1, 1)
        GameTooltip:AddLine("Shift-Click: open or close the book itself", 1, 1, 1)
        local dms = ns.GetDMUnreadTotal and ns.GetDMUnreadTotal() or 0
        if dms > 0 then GameTooltip:AddLine(dms .. " direct message" .. (dms == 1 and "" or "s") .. " waiting", 1, 0.5, 0.9) end
        GameTooltip:AddLine("Right-Click: Toggle Addon Button Ring", 1, 1, 1)
        GameTooltip:AddLine("Shift-Right-Click: add a bar to the ring", 1, 1, 1)
        GameTooltip:AddLine("Drag: Move", 0.75, 0.75, 0.75)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.AddSparkle(b)

    ns.minimapBtn = b
    -- The Red Book button is the front door to the chat: unread badge, a heartbeat ring for waiting whispers.
    b.chatBadgeBack = b:CreateTexture(nil, "OVERLAY", nil, 3)
    b.chatBadgeBack:SetSize(18, 14); b.chatBadgeBack:SetPoint("TOPRIGHT", 5, 5)
    b.chatBadgeBack:SetColorTexture(0.75, 0.12, 0.12, 0.95)
    b.chatBadgeBack:Hide()
    b.chatBadge = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.chatBadge:SetPoint("CENTER", b.chatBadgeBack, "CENTER", 0, 0)
    b.ping = b:CreateTexture(nil, "OVERLAY", nil, 1)
    b.ping:SetTexture("Interface\\Cooldown\\star4")
    b.ping:SetBlendMode("ADD"); b.ping:SetVertexColor(1, 0.4, 0.9)
    b.ping:SetSize(70, 70); b.ping:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.ping:SetAlpha(0); b.ping:Hide()
    b.pingBeat = ns.MakeBeat(b.ping, "heart")
    if ns.UpdateChatLauncher then ns.UpdateChatLauncher() end
    if ns.Eggs then ns.Eggs.AttachButton(b) end
    if RedBookDB.minimapEnabled then b:Show() else b:Hide() end
    pcall(SetButtonBagOpen, RedBookDB.buttonBagOpen == true)

    if not ns._buttonBagLoginHooked then
        ns._buttonBagLoginHooked = true
        local loginFrame = CreateFrame("Frame")
        loginFrame:RegisterEvent("PLAYER_LOGIN")
        loginFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
        loginFrame:SetScript("OnEvent", function()
            if ns._buttonBagLoginDone then return end
            ns._buttonBagLoginDone = true
            if ns.LayoutButtonBag then ns.LayoutButtonBag() end
            if C_Timer and C_Timer.After then
                C_Timer.After(2, function()
                    if ns.LayoutButtonBag then ns.LayoutButtonBag() end
                end)
            end
        end)
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(2.5, LayoutButtonBag)
    end
    return b
end

-- Takes a frame out of Blizzard's per-character layout cache (see the note in CreateBookUI). SetUserPlaced raises an error on a
-- frame that is not yet movable or resizable, so it is wrapped; call it again after SetMovable.
function ns.KeepOutOfLayoutCache(frame)
    if frame and frame.SetUserPlaced then pcall(frame.SetUserPlaced, frame, false) end
end

function ns.CreateBookUI()
    ns.CreateMinimapButton()
    if ns.bookFrame then return ns.bookFrame end
    ns.InitDB()
    local f = _G.RedBookMainFrame
    if not f then
        f = CreateFrame("Frame", "RedBookMainFrame", UIParent, "BackdropTemplate")
    end
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
        tile = false,
    })
    f:SetBackdropColor(ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1)
    f:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    f:SetSize(1040, 690); f:SetFrameStrata("MEDIUM"); f:SetToplevel(true); f:SetClampedToScreen(true)
    -- Blizzard's per-character layout cache (layout-local.txt) remembers the size of any frame that was moved or sized with
    -- StartMoving / StartSizing and puts it back after login, overriding SetSize. If you log out while the book is minimized,
    -- that character's book then comes back as a 780x66 strip with its pages hanging out of it. Keep the book out of the
    -- cache and re-assert the real size every time it is shown.
    ns.KeepOutOfLayoutCache(f)
    local function EnforceBookSize()
        if f.compact then return end
        local saved = RedBookDB.window or {}
        local width = tonumber(saved.width) or 1040
        f:SetSize(math.max(624, math.min(1600, width)), math.max(690, math.min(900, tonumber(saved.height) or 690)))
    end
    f.EnforceSize = EnforceBookSize
    f:SetScript("OnShow", function(self)
        EnforceBookSize()
        self:SetFrameStrata("DIALOG")
        self:Raise()
        if ns.SyncChatWindow then ns.SyncChatWindow() end
    end)
    f:SetScript("OnHide", function()
        ns.HideInternalPopovers()
        if ns.SyncChatWindow then ns.SyncChatWindow() end
    end)
    f:SetScript("OnMouseDown", function(self)
        self:SetFrameStrata("DIALOG")
        self:Raise()
        if ns.SyncChatStrata then ns.SyncChatStrata() end
    end)
    do
        local elapsedSinceCheck = 0
        f:SetScript("OnUpdate", function(self, elapsed)
            elapsedSinceCheck = elapsedSinceCheck + (tonumber(elapsed) or 0)
            if elapsedSinceCheck < 0.1 then return end
            elapsedSinceCheck = 0
            if not self:IsShown() then return end
            if (IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton"))) then
                if not ns.IsRedBookMouseOver() then
                    ns.DemoteMainWindow()
                end
            end
        end)
    end
    RedBookDB.window = RedBookDB.window or {}
    if RedBookDB.window.left and RedBookDB.window.top then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", RedBookDB.window.left, RedBookDB.window.top)
    else
        f:SetPoint("CENTER")
    end
    f:Hide()
    f:SetMovable(true); f:EnableMouse(true)
    ns.KeepOutOfLayoutCache(f)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.KeepOutOfLayoutCache(self)
        RedBookDB.window = RedBookDB.window or {}
        local left, top = self:GetLeft(), self:GetTop()
        if left and top then RedBookDB.window.left, RedBookDB.window.top = left, top end
    end)
    -- Escape is handled by RedBookEscapeProxy (RedBook_ChatWindow.lua): book -> chat window -> the Red Book button.

    local moveHandle = CreateFrame("Button", nil, f)
    moveHandle:SetPoint("TOPLEFT", 4, -4)
    moveHandle:SetPoint("TOPRIGHT", -160, -4)
    moveHandle:SetHeight(66)
    moveHandle:SetFrameLevel(f:GetFrameLevel() + 1)
    moveHandle:RegisterForDrag("LeftButton")
    moveHandle:SetScript("OnMouseDown", function() f:Raise() end)
    moveHandle:SetScript("OnDragStart", function() f:StartMoving() end)
    moveHandle:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        ns.KeepOutOfLayoutCache(f)
        local left, top = f:GetLeft(), f:GetTop()
        if left and top then RedBookDB.window.left, RedBookDB.window.top = left, top end
    end)

    local function ApplyWindowSize(height, scale)
        local left, top = f:GetLeft(), f:GetTop()
        local oldScale = f:GetScale() or 1
        height = math.max(690, math.min(900, tonumber(height) or f:GetHeight()))
        scale = math.max(0.6, math.min(1.4, tonumber(scale) or f:GetScale()))
        local maxScaleByHeight = math.max(0.6, (UIParent:GetHeight() - 30) / height)
        local maxScaleByWidth = math.max(0.6, (UIParent:GetWidth() - 30) / 1040)
        scale = math.min(scale, maxScaleByHeight, maxScaleByWidth)
        f:SetHeight(height)
        f:SetScale(scale)
        RedBookDB.window = RedBookDB.window or {}
        RedBookDB.window.height = height
        RedBookDB.window.scale = scale
        if left and top then
            local anchoredLeft = left * oldScale / scale
            local anchoredTop = top * oldScale / scale
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", anchoredLeft, anchoredTop)
            RedBookDB.window.left = anchoredLeft
            RedBookDB.window.top = anchoredTop
        end
    end

    ApplyWindowSize(RedBookDB.window.height or 690, RedBookDB.window.scale or 1)

    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(624, 414, 1600, 1050)
    elseif f.SetMinResize and f.SetMaxResize then
        f:SetMinResize(624, 414)
        f:SetMaxResize(1600, 1050)
    end

    local resizeBtn = CreateFrame("Button", nil, f)
    resizeBtn:SetSize(16, 16); resizeBtn:SetPoint("BOTTOMRIGHT", -4, 4)
    resizeBtn:SetFrameLevel(f:GetFrameLevel() + 20)
    resizeBtn:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeBtn:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeBtn:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizeBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText("Resize Red Book")
        GameTooltip:AddLine("Drag this corner to resize the window.", 1, 1, 1)
        GameTooltip:Show()
    end)
    resizeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    resizeBtn:SetScript("OnMouseDown", function()
        f:Raise()
        local s = f:GetScale() or 1
        if f.SetResizeBounds then f:SetResizeBounds(624 / s, 414 / s, 1600 / s, 1050 / s) end
        f:StartSizing("BOTTOMRIGHT")
    end)
    resizeBtn:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        ns.KeepOutOfLayoutCache(f)
        local currentScale = f:GetScale() or 1
        local visualW, visualH = f:GetWidth() * currentScale, f:GetHeight() * currentScale
        local fit = math.min(visualW / 1040, visualH / 690)
        if fit < 1 then
            f:SetSize(1040, 690)
            ApplyWindowSize(690, fit)
        elseif currentScale ~= 1 then
            f:SetWidth(math.min(1600, visualW))
            ApplyWindowSize(math.min(900, visualH), 1)
        end
        RedBookDB.window = RedBookDB.window or {}
        RedBookDB.window.width = f:GetWidth()
        RedBookDB.window.height = f:GetHeight()
        local left, top = f:GetLeft(), f:GetTop()
        if left and top then RedBookDB.window.left, RedBookDB.window.top = left, top end
        local function RefreshAfterResize()
            if f.RefreshPages then f:RefreshPages() end
            if ns.RefreshChatView and ns.bookFrame and ns.bookFrame.chatPanel then ns.RefreshChatView(ns.bookFrame) end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0.05, RefreshAfterResize) else RefreshAfterResize() end
    end)

    local header = f:CreateTexture(nil, "ARTWORK")
    header:SetPoint("TOPLEFT", 1, -1); header:SetPoint("TOPRIGHT", -1, -1); header:SetHeight(151)
    header:SetTexture(ns.GetHeaderBannerPath())
    function ns.ApplyHeaderBannerCrop(banner)
        local bannerFrameWidth = banner:GetWidth()
        local bannerFrameHeight = banner:GetHeight()
        if bannerFrameWidth == 0 then bannerFrameWidth = 1038 end
        if bannerFrameHeight == 0 then bannerFrameHeight = 151 end
        ns.CropBannerArt(banner, bannerFrameWidth, bannerFrameHeight)
    end
    ns.ApplyHeaderBannerCrop(header)
    f.banner = header
    ns.AttachBannerEye(f, header)
    local headerShade = f:CreateTexture(nil, "OVERLAY")
    headerShade:SetPoint("TOPLEFT", 1, -1)
    headerShade:SetHeight(151)
    headerShade:SetWidth(360)
    if headerShade.SetGradient and CreateColor then
        headerShade:SetGradient("HORIZONTAL",
            CreateColor(0.02, 0.02, 0.025, 0.72),
            CreateColor(0.02, 0.02, 0.025, 0.08))
    else
        headerShade:SetColorTexture(0.02, 0.02, 0.025, 0.62)
    end
    local goldLine = f:CreateTexture(nil, "ARTWORK")
    goldLine:SetPoint("TOPLEFT", 16, -152); goldLine:SetPoint("TOPRIGHT", -16, -152); goldLine:SetHeight(1)
    goldLine:SetColorTexture(0.72, 0.55, 0.25, 0.95)

    local hdrIcon = f:CreateTexture(nil, "OVERLAY"); hdrIcon:SetSize(48, 48); hdrIcon:SetPoint("TOPLEFT", 16, -14); hdrIcon:SetTexture("Interface\\AddOns\\RedBook\\RedBook_Logo.tga")
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 76, -18); f.title:SetFont("Fonts\\FRIZQT__.TTF", 22, "OUTLINE")
    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.sub:SetPoint("TOPLEFT", 77, -46); f.sub:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    f.sub:SetJustifyH("LEFT"); f.sub:SetWordWrap(false); f.sub:SetMaxLines(1)
    f.sub:SetText(ns.BuildStatusLine and ns.BuildStatusLine("book") or ns.GetGuildLabel())

    local closeBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -14, -14)
    closeBtn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    closeBtn:SetBackdropColor(ns.Palette.elevated.r, ns.Palette.elevated.g, ns.Palette.elevated.b, 1)
    closeBtn:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    closeBtn.txt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeBtn.txt:SetPoint("CENTER", 0, 1)
    closeBtn.txt:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    closeBtn.txt:SetText("|cffd4af37X|r")
    closeBtn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(ns.Palette.goldHover.r, ns.Palette.goldHover.g, ns.Palette.goldHover.b, 1)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Close", 1, 0.95, 0.78)
        GameTooltip:Show()
    end)
    closeBtn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        GameTooltip:Hide()
    end)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    local minBtn = ns.MakeFlatBtn(f, 26, 26, "-", "|cffd4af37")
    minBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    minBtn:SetScript("OnClick", function() f:ToggleCompact() end)
    minBtn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Minimize / restore", 1, 0.95, 0.78)
        GameTooltip:Show()
    end)
    minBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    local syncBtn = ns.CreateIconButton(f, 30, 30, "Interface\\Icons\\Spell_ChargePositive", "Sync Guild History")
    syncBtn:SetPoint("RIGHT", minBtn, "LEFT", -6, 0); syncBtn:SetScript("OnClick", function() ns.RequestHistorySync() end)
    local settingsBtn = ns.CreateIconButton(f, 30, 30, "Interface\\Icons\\Trade_Engineering", "Addon Settings")
    settingsBtn:SetPoint("RIGHT", syncBtn, "LEFT", -6, 0)
    f.settingsBtn = settingsBtn
    settingsBtn:SetScript("OnClick", function() ns.CreateSettingsModal() end)
    local helpBtn = ns.CreateIconButton(f, 30, 30, "Interface\\Icons\\INV_Misc_QuestionMark", "Tutorial - how The Red Book works")
    helpBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -6, 0)
    helpBtn:SetScript("OnClick", function() if ns.ShowTutorial then ns.ShowTutorial(1) end end)
    -- The drag strip stops at the first button, and every header button sits well above the strip, the banner eye and the
    -- minimized-width handle, so nothing can sit on top of a button and shrink its clickable area.
    moveHandle:ClearAllPoints()
    moveHandle:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    moveHandle:SetPoint("TOPRIGHT", helpBtn, "TOPLEFT", -6, 10)
    for _, headerButton in ipairs({ closeBtn, minBtn, syncBtn, settingsBtn, helpBtn }) do
        headerButton:SetFrameLevel(f:GetFrameLevel() + 40)
    end
    -- Keep the status line clear of the button row.
    f.sub:SetPoint("TOPRIGHT", helpBtn, "TOPLEFT", -12, -34)
    -- A long title is cut short instead of running under the buttons when the minimized bar is narrowed.
    f.title:SetPoint("TOPRIGHT", helpBtn, "TOPLEFT", -12, -6)
    f.title:SetJustifyH("LEFT"); f.title:SetWordWrap(false); f.title:SetMaxLines(1)

    -- Minimize: the book collapses to its header bar (same behaviour as the chat window, via the shared window kit).
    f.goldLine, f.headerShade = goldLine, headerShade
    ns.MakeCompactable(f, {
        width = 780, height = 66, minWidth = 520, maxWidth = 1600,
        bounds = function() local s = f:GetScale() or 1; return 624 / s, 414 / s, 1600 / s, 1050 / s end,
        savedWidth = function() return RedBookDB.window and RedBookDB.window.compactWidth end,
        onWidth = function(width) RedBookDB.window = RedBookDB.window or {}; RedBookDB.window.compactWidth = width end,
        onResize = function() ns.ApplyHeaderBannerCrop(header) end,
        parts = function()
            local parts = { f.subTabStrip, f.sidebar, resizeBtn, f.copyBtn, f.delBtn, f.credit }
            for _, tab in ipairs(f.topTabs or {}) do parts[#parts + 1] = tab end
            return parts
        end,
        onChange = function(compact)
            local h = compact and 66 or 151
            header:SetHeight(h); headerShade:SetHeight(h)
            goldLine:ClearAllPoints()
            goldLine:SetPoint("TOPLEFT", 16, -(h + 1)); goldLine:SetPoint("TOPRIGHT", -16, -(h + 1))
            if C_Timer and C_Timer.After then C_Timer.After(0, function() ns.ApplyHeaderBannerCrop(header) end) else ns.ApplyHeaderBannerCrop(header) end
            if compact then
                f:RenderPagesBody()
                if ns.SyncChatWindow then ns.SyncChatWindow() end
            else
                f:RefreshPages()
            end
        end,
    })

    f.topTabs = {}
    local topItems = {
        { label = "Hearth", key = "CAMP_FIRE", filt = "HOME", icon = "Interface\\Icons\\INV_Misc_Rune_01" },
        { label = "Roster", key = "ROSTER", filt = "GUILD_ROSTER", icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend" },
        { label = "Raids & Events", key = "RAIDS", filt = "RAID", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
        { label = "Treasure & DKP", key = "TREASURE", filt = "DKP", icon = "Interface\\Icons\\INV_Misc_Coin_01" },
        { label = "Workshop", key = "WORKSHOP", filt = "CRAFTERS", icon = "Interface\\Icons\\Trade_BlackSmithing" },
        { label = "Bank", key = "BANK", filt = "BANK", icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue" },
        { label = "Chronicles", key = "CHRONICLES", filt = "ALL", icon = "Interface\\Icons\\INV_Misc_Book_09" }
    }
    local topX = 16
    for i, item in ipairs(topItems) do
        local tab = ns.CreateIconTab(f, 30, item.label, item.icon)
        tab:SetPoint("TOPLEFT", f, "TOPLEFT", topX, -84)
        topX = topX + tab:GetWidth() + 6
        tab.label = item.label
        tab.mainKey = item.key
        tab.activeGlow = tab:CreateTexture(nil, "BACKGROUND")
        tab.activeGlow:SetPoint("TOPLEFT", 1, -1); tab.activeGlow:SetPoint("BOTTOMRIGHT", -1, 1)
        tab.activeGlow:SetColorTexture(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 0.10); tab.activeGlow:Hide()
        tab:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(ns.Palette.goldHover.r, ns.Palette.goldHover.g, ns.Palette.goldHover.b, 1)
        end)
        tab:SetScript("OnLeave", function(self)
            if self.SetActive and ns.mainPage then
                self:SetActive(ns.mainPage == self.mainKey)
                if self.activeGlow then self.activeGlow:SetShown(ns.mainPage == self.mainKey) end
            end
        end)
        tab:SetScript("OnClick", function()
            ns.mainPage = item.key
            ns.currentFilter = item.filt
            if item.key == "CAMP_FIRE" then ns.currentFilter = "HOME"
            elseif item.key == "ROSTER" then ns.currentFilter = "GUILD_ROSTER"
            elseif item.key == "RAIDS" then ns.currentFilter = "RAID"
            elseif item.key == "TREASURE" then ns.currentFilter = "DKP"
            elseif item.key == "WORKSHOP" then ns.currentFilter = "CRAFTERS"
            elseif item.key == "BANK" then ns.currentFilter = "BANK"
            elseif item.key == "CHRONICLES" then ns.currentFilter = "ALL" end
            ns.selectedMember = nil
            ns.selectedRosterMember = nil
            f:RefreshPages()
        end)
        f.topTabs[i] = tab
    end

    f.subTabStrip = ns.MakeFlatBox(f, 0.075, 0.078, 0.090, 0, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 0)
    f.subTabStrip:SetPoint("TOPLEFT", 16, -118); f.subTabStrip:SetPoint("TOPRIGHT", -16, -118); f.subTabStrip:SetHeight(30)
    f.subTabs = {}

    f.sidebar = ns.MakeFlatBox(f, 0.038, 0.050, 0.064, 0.99, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    f.sidebar:SetPoint("TOPLEFT", 16, -160); f.sidebar:SetPoint("BOTTOMLEFT", 16, 20); f.sidebar:SetWidth(230)
    -- Credit line in the strip under the sidebar.
    f.credit = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.credit:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 5)
    f.credit:SetJustifyH("LEFT"); f.credit:SetWordWrap(false)
    f.credit:SetText("|cff77736aAuthor: TheOgopogo (Neos Trinity)  -  v" .. (ns.GetVersionString and ns.GetVersionString() or "?") .. "|r")
    if ns.Eggs then ns.Eggs.AttachCredit(f, f.credit) end

    ns.mainPageSpecs = {
        CAMP_FIRE = {
            { key = "HOME", label = "Home" }, { key = "NOTICES", label = "Notices" },
            { key = "RULES", label = "Rules" }, { key = "CALLS", label = "Troop Deployment" },
            { key = "CHAT", label = "Chat" }
        },
        CHRONICLES = {
            { key = "ALL", label = "All Chronicles" }, { key = "RECENT", label = "Recent" },
            { key = "LOOT", label = "Loot History" }, { key = "BOSS", label = "Boss Kills" },
            { key = "DUNGEON", label = "Dungeon Clears" }, { key = "NOTES", label = "Guild & Notes" }
        },
        ROSTER = {
            { key = "GUILD_ROSTER", label = "Members" }, { key = "GUILD_INFO", label = "Guild Info" },
            { key = "FOLDERS", label = "Member Folders" }, { key = "NOTES", label = "Activity Log" },
            { key = "DESK", label = "Officer Desk" }, { key = "STANDING", label = "Standing" },
            { key = "RECRUIT", label = "Recruitment" }, { key = "LEADERBOARD", label = "Leaderboards" }
        },
        RAIDS = {
            { key = "RAID", label = "Raid Planner" },
            { key = "CALENDAR", label = "Guild Calendar" }, { key = "POLLS", label = "Guild Polls" }
        },
        TREASURE = {
            { key = "DKP", label = "DKP Standings" }, { key = "DKP_AUDIT", label = "Audit Log" },
            { key = "LOOT", label = "Loot History" }, { key = "AUCTIONS", label = "Auctions" }
        },
        WORKSHOP = {
            { key = "CRAFTERS", label = "Crafters" }, { key = "CRAFT_REQUESTS", label = "Craft Requests" }
        },
        BANK = {
            { key = "BANK", label = "Guild Stash" }, { key = "BANK_REQUESTS", label = "Requests" },
            { key = "GIFTS", label = "Gifts" }, { key = "HANDOUTS", label = "Hand-outs" },
            { key = "DRIVES", label = "Drives" }, { key = "PACKS", label = "Welcome Packs" }
        },
    }

    function ns.RefreshSubTabs(f)
        local page = ns.mainPage or "CAMP_FIRE"
        local items = ns.mainPageSpecs[page] or ns.mainPageSpecs.CAMP_FIRE
        for _, tab in ipairs(f.subTabs or {}) do tab:Hide() end
        f.subTabs = f.subTabs or {}
        local x = 0
        local campIcons = {
            HOME = "Interface\\Icons\\INV_Misc_Rune_01",
            NOTICES = "Interface\\Icons\\INV_Misc_Note_01",
            RULES = "Interface\\Icons\\INV_Misc_Book_09",
            CALLS = "Interface\\Icons\\INV_Misc_Horn_02",
            CHAT = "Interface\\Icons\\INV_Misc_Bag_09",
            GUILD_ROSTER = "Interface\\Icons\\INV_Misc_GroupNeedMore",
            GUILD_INFO = "Interface\\Icons\\INV_Misc_Book_09",
            FOLDERS = "Interface\\Icons\\INV_Misc_Bag_09",
            DESK = "Interface\\Icons\\INV_Misc_Note_05",
            STANDING = "Interface\\Icons\\Ability_Rogue_Disguise",
            RECRUIT = "Interface\\Icons\\INV_Misc_GroupNeedMore",
            LEADERBOARD = "Interface\\Icons\\Achievement_Quests_Completed_08",
            RAID = "Interface\\Icons\\Achievement_Boss_KelThuzad_01",
            DUNGEON = "Interface\\Icons\\INV_Misc_Key_01",
            CALENDAR = "Interface\\Icons\\INV_Misc_Map_01",
            POLLS = "Interface\\Icons\\INV_Misc_Note_02",
            DKP = "Interface\\Icons\\INV_Misc_Coin_01",
            DKP_AUDIT = "Interface\\Icons\\INV_Misc_Note_01",
            LOOT = "Interface\\Icons\\INV_Box_01",
            AUCTIONS = "Interface\\Icons\\INV_Misc_Gem_01",
            CRAFTERS = "Interface\\Icons\\Trade_BlackSmithing",
            CRAFT_REQUESTS = "Interface\\Icons\\INV_Misc_Gear_01",
            BANK = "Interface\\Icons\\INV_Misc_Bag_10",
            BANK_REQUESTS = "Interface\\Icons\\INV_Letter_15",
            GIFTS = "Interface\\Icons\\INV_Misc_Gift_01",
            HANDOUTS = "Interface\\Icons\\INV_Misc_Bag_08",
            DRIVES = "Interface\\Icons\\INV_Misc_Coin_02",
            PACKS = "Interface\\Icons\\INV_Misc_Bag_10_Blue",
            ALL = "Interface\\Icons\\INV_Misc_Book_09",
            RECENT = "Interface\\Icons\\INV_Misc_Note_02",
            KUDOS = "Interface\\Icons\\Spell_ChargePositive",
            BOSS = "Interface\\Icons\\Achievement_Boss_KelThuzad_01",
            NOTES = "Interface\\Icons\\INV_Misc_Note_01",
        }
        for i, item in ipairs(items) do
            local tab = f.subTabs[i]
            if not tab then
                tab = ns.CreatePillButton(f.subTabStrip, 96, 24, item.label)
                tab:SetPoint("TOPLEFT", x, -3)
                tab.icon = tab:CreateTexture(nil, "ARTWORK")
                tab.icon:SetSize(16, 16)
                tab.icon:SetPoint("LEFT", 8, 0)
                tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                ns.AddIconGlow(tab, tab.icon)
                tab.txt:ClearAllPoints()
                tab.txt:SetPoint("LEFT", tab.icon, "RIGHT", 5, 0)
                tab.txt:SetJustifyH("LEFT")
                ns.ApplyBrickSkin(tab)
                tab:SetScript("OnEnter", function(self)
                    self:SetBackdropBorderColor(ns.Palette.goldHover.r, ns.Palette.goldHover.g, ns.Palette.goldHover.b, 1)
                end)
                tab:SetScript("OnLeave", function(self) self:SetActive(self.active) end)
                f.subTabs[i] = tab
            end
            tab.icon:SetTexture(campIcons[item.key])
            tab.subKey = item.key
            tab.txt:SetText((ns.currentFilter == item.key and "|cffd4af37" or "|cffaaa38f") .. item.label .. "|r")
            tab:SetWidth(tab.icon:GetWidth() + tab.txt:GetStringWidth() + 22)
            tab:SetPoint("TOPLEFT", x, -3)
            tab:SetActive(ns.currentFilter == item.key)
            tab.txt:SetText((ns.currentFilter == item.key and "|cffd4af37" or "|cffaaa38f") .. item.label .. "|r")
            tab:SetScript("OnClick", function()
                ns.mainPage = page
                ns.currentFilter = item.key
                ns.selectedMember = nil
                ns.selectedRosterMember = nil
                f:RefreshPages()
            end)
            tab:Show()
            x = x + tab:GetWidth() + 6
        end
    end

    function ns.RefreshSidebarNav(f)
        local page = ns.mainPage or "CAMP_FIRE"
        ns.RefreshSubTabs(f)
        f.navBtns = {}
        for _, b in ipairs(f.navBtnList or {}) do b:Hide() end
        if not f.guildPulse then
            f.guildPulse = {}
            f.sidebarStatus = f.sidebar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            f.sidebarStatus:SetPoint("TOPLEFT", 12, -12)
            f.sidebarStatus:SetWidth(206)
            f.sidebarStatus:SetJustifyH("LEFT")
            f.sidebarStatus:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")

            f.guildPulse.search = CreateFrame("EditBox", "RedBookGuildPulseSearch", f.sidebar, "BackdropTemplate")
            f.guildPulse.search:SetPoint("TOPLEFT", 10, -52)
            f.guildPulse.search:SetSize(210, 24)
            f.guildPulse.search:SetAutoFocus(false)
            f.guildPulse.search:SetFontObject(GameFontHighlightSmall)
            f.guildPulse.search:SetTextInsets(7, 7, 0, 0)
            f.guildPulse.search:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f.guildPulse.search:SetBackdropColor(0.10, 0.10, 0.13, 1)
            f.guildPulse.search:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            f.guildPulse.search:SetScript("OnEscapePressed", function(self)
                self:SetText("")
                self:ClearFocus()
                ns.guildPulseQuery = ""
                ns.RefreshSidebarNav(f)
            end)
            ns.AddEditHint(f.guildPulse.search, "Search guild members...")

            f.guildPulse.onlineLabel = f.sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f.guildPulse.onlineLabel:SetPoint("TOPLEFT", 12, -82)
            f.guildPulse.offlineLabel = f.sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f.guildPulse.offlineLabel:SetPoint("TOPLEFT", 12, -82)

            f.guildPulse.scroll = CreateFrame("ScrollFrame", nil, f.sidebar, "UIPanelScrollFrameTemplate")
            f.guildPulse.scroll:SetPoint("TOPLEFT", 8, -104)
            f.guildPulse.scroll:SetPoint("BOTTOMRIGHT", -8, 8)
            f.guildPulse.child = CreateFrame("Frame", nil, f.guildPulse.scroll)
            f.guildPulse.child:SetWidth(214)
            f.guildPulse.scroll:SetScrollChild(f.guildPulse.child)
            ns.StyleScrollFrame(f.guildPulse.scroll)
            f.guildPulse.rows = {}
            f.guildPulse.headers = {}
        end

        local online, offline = {}, {}
        local total = 0
        if IsInGuild and IsInGuild() then
            total = GetNumGuildMembers and GetNumGuildMembers() or 0
            for i = 1, total do
                local name, rank, _, level, _, zone, _, _, isOnline, status, classFile = GetGuildRosterInfo(i)
                if name then
                    local member = {
                        name = ns.CleanName(name),
                        rank = rank or "",
                        level = level or 0,
                        zone = zone or "",
                        classFile = classFile,
                        status = status,
                        online = isOnline and true or false,
                    }
                    if isOnline then table.insert(online, member) else table.insert(offline, member) end
                end
            end
        end
        table.sort(online, function(a, b) return a.name:lower() < b.name:lower() end)
        table.sort(offline, function(a, b) return a.name:lower() < b.name:lower() end)
        f.sidebarStatus:SetText("|cffd4af37Social Justice|r\n|cffaaa38fOnline:|r " .. tostring(#online) .. " / Total: " .. tostring(total))
        f.sidebarStatus:Show()

        local query = tostring(f.guildPulse.search:GetText() or ""):lower()
        f.guildPulse.search:SetScript("OnTextChanged", function(self, userInput)
            if userInput then ns.guildPulseQuery = strtrim(self:GetText() or ""):lower(); ns.RefreshSidebarNav(f) end
        end)
        if ns.guildPulseQuery and f.guildPulse.search:GetText() ~= ns.guildPulseQuery then
            f.guildPulse.search:SetText(ns.guildPulseQuery)
        end
        query = tostring(ns.guildPulseQuery or ""):lower()

        for _, row in ipairs(f.guildPulse.rows) do row:Hide() end
        for _, header in ipairs(f.guildPulse.headers) do header:Hide() end
        local y, count = 0, 0
        local function AddMember(member, isOnline)
            if query ~= "" and not member.name:lower():find(query, 1, true) then return end
            count = count + 1
            local row = f.guildPulse.rows[count]
            if not row then
                row = ns.MakeFlatBox(f.guildPulse.child, 0.075, 0.080, 0.095, 0.98, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
                row:SetHeight(46)
                row.dot = row:CreateTexture(nil, "OVERLAY")
                row.dot:SetSize(6, 6); row.dot:SetPoint("TOPLEFT", 8, -8)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT", 16, 0)
                row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.name:SetPoint("TOPLEFT", 44, -7); row.name:SetWidth(138); row.name:SetJustifyH("LEFT")
                row.level = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.level:SetPoint("TOPRIGHT", -8, -7); row.level:SetJustifyH("RIGHT")
                row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.sub:SetPoint("TOPLEFT", 44, -25); row.sub:SetPoint("RIGHT", -8, 0); row.sub:SetJustifyH("LEFT")
                row.click = CreateFrame("Button", nil, row); row.click:SetAllPoints()
                row.click:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                f.guildPulse.rows[count] = row
            end
            row:ClearAllPoints(); row:SetPoint("TOPLEFT", f.guildPulse.child, "TOPLEFT", 0, -y)
            row:SetWidth(f.guildPulse.child:GetWidth())
            local status = tonumber(member.status) or 0
            local state, r, g, b = ns.GetMemberPresenceState(member.name, member.online, status == 1, status == 2)
            row.dot:SetColorTexture(r, g, b, 1)
            row.dot:EnableMouse(true)
            row.dot:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(state)
                GameTooltip:Show()
            end)
            row.dot:SetScript("OnLeave", function() GameTooltip:Hide() end)
            if member.classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[member.classFile] then
                row.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
                row.icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[member.classFile]))
            else
                row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            row.icon:SetDesaturated(not isOnline)
            local color = member.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[member.classFile]
            if color then row.name:SetTextColor(color.r, color.g, color.b) else row.name:SetTextColor(0.75, 0.75, 0.75) end
            row.name:SetText(member.name)
            row.level:SetText("|cffaaa38fLv." .. tostring(member.level or "?") .. "|r")
            local sub = isOnline and (member.zone ~= "" and member.zone or member.rank) or ("Offline - " .. (member.rank ~= "" and member.rank or "Member"))
            row.sub:SetText("|cffaaa38f" .. sub .. "|r")
            row.click:SetScript("OnClick", function(_, button)
                if button == "RightButton" and isOnline then
                    if ns.ShowPersonMenu then ns.ShowPersonMenu({ name = member.name, online = true }, row); return end
                    local menu = {
                        { text = "Whisper", notCheckable = true, func = function() if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. member.name .. " ") end end },
                        { text = "Invite", notCheckable = true, func = function() if ChatFrame_OpenChat then ChatFrame_OpenChat("/invite " .. member.name) end end },
                    }
                    if EasyMenu then
                        if not f.guildPulseMenu then
                            f.guildPulseMenu = CreateFrame("Frame", "RedBookGuildPulseMenu", UIParent, "UIDropDownMenuTemplate")
                            ns.ConfigureInternalPopover(f.guildPulseMenu)
                        end
                        EasyMenu(menu, f.guildPulseMenu, "cursor", 0, 0, "MENU")
                    end
                else
                    ns.selectedMember = member.name
                    ns.selectedRosterMember = member.name
                    ns.mainPage = "CHRONICLES"
                    ns.currentFilter = "ALL"
                    f:RefreshPages()
                end
            end)
            row:Show()
            y = y + 50
        end

        local visibleOnline = {}
        for _, member in ipairs(online) do if query == "" or member.name:lower():find(query, 1, true) then visibleOnline[#visibleOnline + 1] = member end end
        if #visibleOnline > 0 then
            local header = f.guildPulse.headers[1]
            if not header then
                header = f.guildPulse.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f.guildPulse.headers[1] = header
            end
            header:SetPoint("TOPLEFT", 4, -y - 2); header:SetText("|cff44dd88Online (" .. #visibleOnline .. ")|r"); header:Show(); y = y + 20
        end
        for _, member in ipairs(visibleOnline) do AddMember(member, true) end

        local visibleOffline = {}
        for _, member in ipairs(offline) do if query == "" or member.name:lower():find(query, 1, true) then visibleOffline[#visibleOffline + 1] = member end end
        if #visibleOffline > 0 then
            y = y + 6
            local header = f.guildPulse.headers[2]
            if not header then
                header = f.guildPulse.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f.guildPulse.headers[2] = header
            end
            header:SetPoint("TOPLEFT", 4, -y); header:SetText("|cff888888Offline (" .. #visibleOffline .. ")|r"); header:Show(); y = y + 20
        end
        for _, member in ipairs(visibleOffline) do AddMember(member, false) end
        f.guildPulse.child:SetHeight(math.max(f.guildPulse.scroll:GetHeight(), y))
        if f.guildPulse.scroll.redBookRefreshScrollbar then f.guildPulse.scroll:redBookRefreshScrollbar() end
    end

    f.navBtns = {}
    f.navBtnList = {}
    for i = 1, 14 do
        local item = ns.mainPageSpecs.CHRONICLES[i] or { key = "", label = "" }
        local         b = ns.MakeFlatBtn(f.sidebar, 114, 24, item.label, "|cfff0e2c6")
        b.txt:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
        b.defaultR, b.defaultG, b.defaultB = 0.075, 0.080, 0.095
        b.defaultBR, b.defaultBG, b.defaultBB = 0.26, 0.22, 0.16
        b.navMark = b:CreateTexture(nil, "OVERLAY")
        b.navMark:SetPoint("TOPLEFT", 1, -4); b.navMark:SetPoint("BOTTOMLEFT", 1, 4); b.navMark:SetWidth(2)
        b.navMark:SetColorTexture(0.90, 0.70, 0.34, 1); b.navMark:Hide()
        b.keyLabel = item.label
        b:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 26); b.key = item.key
        b:SetScript("OnClick", function()
            if b.navItem and b.navItem.room then
                ns.activeChatChannel = b.navItem.room
                ns.mainPage = "CAMP_FIRE"
                ns.currentFilter = "CHAT"
            else
                ns.currentFilter = b.key
            end
            ns.selectedMember = nil
            ns.selectedRosterMember = nil
            f:RefreshPages()
        end)
        if item.key ~= "" then f.navBtns[item.key] = b end
        f.navBtnList[i] = b
    end

    local cards = {
        { title = "Cleared Dungeon", desc = "Log & sync current dungeon clear", fn = function() ns.AddEntry("Dungeon Clear", "Cleared " .. (GetInstanceInfo() or "Dungeon") .. " with the party!", true, true) end },
        { title = "Guild Adventure", desc = "Log & sync fun run with guildies", fn = function() ns.AddEntry("Guild Memory", "Great adventure with " .. ns.GetGuildLabel() .. " in " .. (GetZoneText() or "Azeroth") .. "!", true, true) end },
        { title = "Close Call!", desc = "Log surviving a wild pull", fn = function() ns.AddEntry("Adventure", "Barely survived a chaotic pull in " .. (GetZoneText() or "combat") .. "!", true, true) end },
        { title = "Write Custom Note", desc = "Type a short personal note", fn = function() ns.ShowForm("CUSTOM_NOTE") end }
    }
    f.quickCards = {}
    for i, c in ipairs(cards) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local card = ns.MakeFlatBox(f, 0.105, 0.115, 0.135, 1, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        card:SetSize(348, 28); card:SetPoint("TOPLEFT", f.sidebar, "TOPRIGHT", 12 + col * 358, 0 - row * 32)
        local cb = CreateFrame("Button", nil, card); cb:SetAllPoints(); cb:SetScript("OnClick", c.fn)
        cb:SetScript("OnEnter", function() card:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1); card:SetBackdropColor(0.105, 0.115, 0.135, 0.99) end)
        cb:SetScript("OnLeave", function() card:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1); card:SetBackdropColor(0.105, 0.115, 0.135, 1) end)
        local t = card:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOPLEFT", 10, -6); t:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE"); t:SetText("|cffe5b84b" .. c.title .. "|r")
        local d = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); d:SetPoint("LEFT", t, "RIGHT", 8, 0); d:SetFont("Fonts\\FRIZQT__.TTF", 8, "OUTLINE"); d:SetText("|cffaaa38f" .. c.desc .. "|r")
        table.insert(f.quickCards, card)
    end

    f.sec2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.sec2:SetPoint("TOPLEFT", f.sidebar, "TOPRIGHT", 12, 0); f.sec2:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")

    local copyBtn = ns.MakeFlatBtn(f, 130, 24, "Copy for AI (Ctrl+C)", "|cfff0e2c6"); copyBtn:SetPoint("BOTTOMLEFT", f.sidebar, "BOTTOMRIGHT", 16, 16)
    copyBtn:SetScript("OnClick", function() ns.ShowCopyExport() end)
    f.copyBtn = copyBtn
    local delBtn = ns.MakeFlatBtn(f, 92, 24, "Delete Last", "|cffd8cfc0"); delBtn:SetPoint("LEFT", copyBtn, "RIGHT", 8, 0)
    delBtn:SetScript("OnClick", function() if #RedBookDB.entries > 0 then table.remove(RedBookDB.entries); f:RefreshPages() end end)
    f.delBtn = delBtn

    local chk1 = ns.MakeFlatBtn(f, 22, 22, "", "|cfff0e2c6"); chk1:SetPoint("BOTTOMLEFT", f.sidebar, "BOTTOMRIGHT", 16, 14)
    chk1.mark = chk1:CreateFontString(nil, "OVERLAY", "GameFontNormal"); chk1.mark:SetPoint("CENTER"); chk1.mark:SetText("")
    chk1.SetChecked = function(self, checked) self.checked = checked and true or false; self.mark:SetText(self.checked and "|cff44ff88X|r" or "") end
    chk1.GetChecked = function(self) return self.checked and true or false end
    chk1:SetChecked(RedBookDB.announceGuild); chk1:SetScript("OnClick", function(self) self:SetChecked(not self:GetChecked()); RedBookDB.announceGuild = self:GetChecked() end)
    chk1:Hide()
    f.chk1 = chk1
    local lbl1 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); lbl1:SetPoint("LEFT", chk1, "RIGHT", 2, 0); lbl1:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE"); lbl1:SetText("|cffaaa38fPost milestones & DKP in /g|r")
    lbl1:Hide()
    f.lbl1 = lbl1

    local chk2 = ns.MakeFlatBtn(f, 22, 22, "", "|cfff0e2c6"); chk2:SetPoint("LEFT", lbl1, "RIGHT", 20, 0)
    chk2.mark = chk2:CreateFontString(nil, "OVERLAY", "GameFontNormal"); chk2.mark:SetPoint("CENTER"); chk2.mark:SetText("")
    chk2.SetChecked = function(self, checked) self.checked = checked and true or false; self.mark:SetText(self.checked and "|cff44ff88X|r" or "") end
    chk2.GetChecked = function(self) return self.checked and true or false end
    chk2:SetChecked(RedBookDB.autoWelcome); chk2:SetScript("OnClick", function(self) self:SetChecked(not self:GetChecked()); RedBookDB.autoWelcome = self:GetChecked() end)
    chk2:Hide()
    f.chk2 = chk2
    local lbl2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); lbl2:SetPoint("LEFT", chk2, "RIGHT", 2, 0); lbl2:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE"); lbl2:SetText("|cffaaa38fAuto-welcome new recruits in /g|r")
    lbl2:Hide()
    f.lbl2 = lbl2

    ns.bookFrame = f; ns.currentFilter = ns.currentFilter or "ALL"
    ns.BindWindowRaise(f)
    return f
end
