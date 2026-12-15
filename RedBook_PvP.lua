local addonName, ns = ...

-- PvP flag helper. A red badge beside the Red Book button shows while you are flagged (with the flag timer counting down),
-- clicking it or typing /rbpvp off switches PvP off, and the status line of the book and chat window says "PvP flagged".
-- Settings (General page): RedBookDB.pvpBadge and RedBookDB.pvpChat, both on unless set to false.

local RED = "|cffff4040"
local PREFIX = "|cffd9383a[The Red Book]|r "

local function DB() ns.InitDB(); return RedBookDB end
local function Say(text) print(PREFIX .. text) end

-- Seconds left on the flag timer, or nil when no timer is running (the game reports 301000 for "no timer").
local function TimerSeconds()
    if not GetPVPTimer then return nil end
    local ok, ms = pcall(GetPVPTimer)
    if ok and type(ms) == "number" and ms > 0 and ms <= 300000 then return math.floor(ms / 1000) end
    return nil
end

local function Clock(seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- flagged: you are PvP flagged right now. desired: the PvP switch is on (nil when the client cannot say).
function ns.GetPvPState()
    local ffa = UnitIsPVPFreeForAll and UnitIsPVPFreeForAll("player") and true or false
    local flagged = (UnitIsPVP and UnitIsPVP("player") and true or false) or ffa
    local desired
    if GetPVPDesired then
        local ok, value = pcall(GetPVPDesired)
        if ok then desired = value and true or false end
    end
    return { flagged = flagged, ffa = ffa, desired = desired, seconds = TimerSeconds() }
end

function ns.PvPStatusText()
    if ns.GetPvPState().flagged then return RED .. "PvP flagged|r" end
end

-- The game does not drop a flag at once after PvP combat; switching PvP off starts (or lets run) the wait.
function ns.TurnPvPOff()
    local state = ns.GetPvPState()
    if not state.flagged and not state.desired then
        Say("You are not flagged for PvP.")
        return false
    end
    if state.desired == false then
        Say("PvP is already switched off. " .. (state.seconds and ("Your flag drops in " .. Clock(state.seconds) .. ".")
            or "You are still flagged because of recent combat or the area you are in, so it will end by itself."))
        return false
    end
    -- This client has no global TogglePVP; try the explicit setter first (it cannot flip the wrong way), then the toggles.
    local attempts = {}
    if SetPVP then attempts[#attempts + 1] = function() SetPVP(false) end end
    if C_PvP and C_PvP.SetPVP then attempts[#attempts + 1] = function() C_PvP.SetPVP(false) end end
    if TogglePVP then attempts[#attempts + 1] = function() TogglePVP() end end
    if C_PvP and C_PvP.TogglePVP then attempts[#attempts + 1] = function() C_PvP.TogglePVP() end end
    if #attempts == 0 then
        Say("This client does not let addons change the PvP switch. Use the PvP option in your character portrait menu.")
        return false
    end
    local done = false
    for _, attempt in ipairs(attempts) do
        if pcall(attempt) then done = true; break end
    end
    if not done then
        Say("The game refused to change PvP right now. Try again out of combat.")
        return false
    end
    Say("PvP is switched off. The game removes the flag after a short wait; the badge counts it down.")
    if ns.UpdatePvPBadge then ns.UpdatePvPBadge() end
    return true
end

-- ---------------------------------------------------------------------------
-- Badge
-- ---------------------------------------------------------------------------
local badge, ticker, lastFlagged

local function FactionEmblem(texture)
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if faction == "Horde" or faction == "Alliance" then
        texture:SetTexture("Interface\\TargetingFrame\\UI-PVP-" .. faction)
        texture:SetTexCoord(0, 0.609375, 0, 0.640625)
    else
        texture:SetTexture("Interface\\Icons\\INV_BannerPVP_02")
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

local function BuildBadge()
    if badge then return badge end
    badge = CreateFrame("Button", "RedBookPvPBadge", UIParent)
    badge:SetSize(22, 22)
    badge:SetFrameStrata("MEDIUM"); badge:SetFrameLevel(60)
    badge:SetClampedToScreen(true)
    local function Round(region)
        if not badge.CreateMaskTexture then return end
        local mask = badge:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(region)
        region:AddMaskTexture(mask)
    end
    badge.ring = badge:CreateTexture(nil, "BACKGROUND", nil, 0)
    badge.ring:SetAllPoints(); badge.ring:SetColorTexture(0.9, 0.12, 0.1, 1); Round(badge.ring)
    badge.disc = badge:CreateTexture(nil, "BACKGROUND", nil, 1)
    badge.disc:SetPoint("TOPLEFT", 2, -2); badge.disc:SetPoint("BOTTOMRIGHT", -2, 2)
    badge.disc:SetColorTexture(0.1, 0.04, 0.04, 1); Round(badge.disc)
    badge.emblem = badge:CreateTexture(nil, "ARTWORK")
    badge.emblem:SetPoint("TOPLEFT", 3, -3); badge.emblem:SetPoint("BOTTOMRIGHT", -3, 3)
    FactionEmblem(badge.emblem)
    badge.time = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge.time:SetPoint("TOP", badge, "BOTTOM", 0, -1)
    badge.time:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    badge.time:SetTextColor(1, 0.45, 0.4)
    pcall(function()
        badge.pulse = badge.ring:CreateAnimationGroup()
        badge.pulse:SetLooping("BOUNCE")
        local fade = badge.pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1); fade:SetToAlpha(0.35); fade:SetDuration(0.7); fade:SetSmoothing("IN_OUT")
    end)
    badge:SetScript("OnClick", function() ns.TurnPvPOff() end)
    badge:SetScript("OnEnter", function(self)
        local state = ns.GetPvPState()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(state.ffa and "Flagged for free-for-all PvP" or "You are flagged for PvP", 1, 0.35, 0.3)
        if state.seconds then
            GameTooltip:AddLine("Your flag drops in " .. Clock(state.seconds) .. " if nothing renews it.", 1, 1, 1, true)
        elseif state.desired then
            GameTooltip:AddLine("The PvP switch is on.", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Set by recent combat or by the area you are in.", 1, 1, 1, true)
        end
        GameTooltip:AddLine("Click: switch PvP off (the game drops the flag after a short wait, never instantly after PvP combat).", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    badge:Hide()
    return badge
end

local function RefreshStatusLines()
    local book = ns.bookFrame
    if book and book.sub and book:IsShown() and ns.BuildStatusLine then book.sub:SetText(ns.BuildStatusLine("book", book.compact)) end
    local chat = _G.RedBookChatWindow
    if chat and chat.banner and chat.banner.sub and ns.BuildStatusLine then chat.banner.sub:SetText(ns.BuildStatusLine("chat", chat.minimized)) end
end

local function Update(announce)
    local state = ns.GetPvPState()
    local cfg = DB()
    local show = state.flagged and cfg.pvpBadge ~= false
    if show then
        BuildBadge()
        FactionEmblem(badge.emblem)
        local anchor = _G.RedBookMinimapButton
        badge:ClearAllPoints()
        if anchor then badge:SetPoint("CENTER", anchor, "TOPRIGHT", -3, -3)
        else badge:SetPoint("TOP", UIParent, "TOP", 0, -140) end
        badge.time:SetText(state.seconds and Clock(state.seconds) or "")
        badge:Show()
        if badge.pulse and not badge.pulse:IsPlaying() then badge.pulse:Play() end
    elseif badge then
        if badge.pulse then badge.pulse:Stop() end
        badge:Hide()
    end
    if state.flagged ~= lastFlagged then
        if lastFlagged ~= nil and announce and cfg.pvpChat ~= false then
            if state.flagged then
                Say(RED .. "You are now flagged for PvP.|r " .. (cfg.pvpBadge ~= false and "Click the red badge by the Red Book button or type" or "Type") .. " /rbpvp off to switch it off.")
            else
                Say("Your PvP flag is off again.")
            end
        end
        lastFlagged = state.flagged
        RefreshStatusLines()
    end
    if state.flagged and not ticker and C_Timer and C_Timer.NewTicker then
        ticker = C_Timer.NewTicker(1, function() Update(false) end)
    elseif not state.flagged and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

function ns.UpdatePvPBadge() Update(false) end

local events = CreateFrame("Frame")
for _, name in ipairs({ "PLAYER_FLAGS_CHANGED", "UNIT_FACTION", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED" }) do
    pcall(events.RegisterEvent, events, name)
end
events:SetScript("OnEvent", function(_, event, unit)
    if (event == "PLAYER_FLAGS_CHANGED" or event == "UNIT_FACTION") and unit ~= "player" then return end
    if event == "PLAYER_ENTERING_WORLD" then
        -- Let the flag settle after loading, and record the starting state without announcing it.
        if C_Timer and C_Timer.After then C_Timer.After(2, function() Update(false) end) else Update(false) end
        return
    end
    Update(true)
end)

SLASH_REDBOOKPVP1 = "/rbpvp"
SlashCmdList["REDBOOKPVP"] = function(arg)
    arg = strtrim(arg or ""):lower()
    if arg == "off" then
        ns.TurnPvPOff()
        return
    end
    local state = ns.GetPvPState()
    if state.flagged then
        Say(RED .. "You are flagged for PvP.|r " .. (state.seconds and ("The flag drops in " .. Clock(state.seconds) .. " if nothing renews it. ") or "")
            .. "Type /rbpvp off to switch PvP off.")
    else
        Say("You are not flagged for PvP.")
    end
end
