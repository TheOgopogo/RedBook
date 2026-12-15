local addonName, ns = ...

local BuildStandings

local DEFAULT_DKP_RULES = {
    pricingMode = "BID_CAP",
    fixedItemCost = 25,
    bidCap = 50,
    weeklyDecayPct = 0,
    offSpecPct = 50
}

local RequestGuildRoster
local DKP_COLUMN_X = 332
local EARNED_COLUMN_X = 382
local SPENT_COLUMN_X = 432
local DKP_COLUMN_WIDTH = 46

local function EnsureDKPStorage()
    if ns.InitDB then ns.InitDB() end
    RedBookDB = RedBookDB or {}
    RedBookDB.dkp = type(RedBookDB.dkp) == "table" and RedBookDB.dkp or {}
    RedBookDB.dkpStats = type(RedBookDB.dkpStats) == "table" and RedBookDB.dkpStats or {}
    RedBookDB.dkpHistory = type(RedBookDB.dkpHistory) == "table" and RedBookDB.dkpHistory or {}
    RedBookDB.dkpAuditLog = type(RedBookDB.dkpAuditLog) == "table" and RedBookDB.dkpAuditLog or {}
    RedBookDB.dkpRules = type(RedBookDB.dkpRules) == "table" and RedBookDB.dkpRules or {}
    for key, value in pairs(DEFAULT_DKP_RULES) do
        if RedBookDB.dkpRules[key] == nil then RedBookDB.dkpRules[key] = value end
    end
    RedBookDB.treasure = type(RedBookDB.treasure) == "table" and RedBookDB.treasure or {}
    RedBookDB.treasure.dkp = type(RedBookDB.treasure.dkp) == "table" and RedBookDB.treasure.dkp or RedBookDB.dkp
    RedBookDB.treasure.history = type(RedBookDB.treasure.history) == "table" and RedBookDB.treasure.history or RedBookDB.dkpHistory
    RedBookDB.treasure.rules = type(RedBookDB.treasure.rules) == "table" and RedBookDB.treasure.rules or RedBookDB.dkpRules
end

local function IsSecretValue(value)
    return issecretvalue and issecretvalue(value) or false
end

local function SafeText(fontString, value)
    if not fontString or IsSecretValue(value) then
        if fontString then fontString:SetText("") end
        return
    end
    fontString:SetText(tostring(value or ""))
end

local function StyleTreasureButton(button)
    if not button then return end
    button.defaultR, button.defaultG, button.defaultB = 28 / 255, 30 / 255, 36 / 255
    button.defaultBR, button.defaultBG, button.defaultBB = 46 / 255, 50 / 255, 60 / 255
    button:SetBackdropColor(button.defaultR, button.defaultG, button.defaultB, 1)
    button:SetBackdropBorderColor(button.defaultBR, button.defaultBG, button.defaultBB, 1)
    button:SetScript("OnEnter", function(self)
        self:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
        self:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
        if self.txt then self.txt:SetTextColor(212 / 255, 175 / 255, 55 / 255, 1) end
    end)
    button:SetScript("OnLeave", function(self)
        self:SetBackdropColor(self.defaultR or 28 / 255, self.defaultG or 30 / 255, self.defaultB or 36 / 255, 1)
        self:SetBackdropBorderColor(self.defaultBR or 46 / 255, self.defaultBG or 50 / 255, self.defaultBB or 60 / 255, 1)
        if self.txt then self.txt:SetTextColor(0.94, 0.88, 0.72, 1) end
    end)
end

local function FlatInput(parent, name, width, value)
    local edit = CreateFrame("EditBox", name, parent, "BackdropTemplate")
    edit:SetSize(width, 24)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(80)
    edit:SetFontObject(GameFontHighlightSmall)
    edit:SetTextInsets(7, 7, 0, 0)
    edit:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    edit:SetBackdropColor(0.08, 0.085, 0.10, 1)
    edit:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    edit:SetText(tostring(value or ""))
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return edit
end

local function EnsureTreasurePanel(f)
    if f.treasurePanel then return f.treasurePanel end
    EnsureDKPStorage()
    local p = ns.MakeFlatBox(f, 0.055, 0.060, 0.070, 0.98, 46 / 255, 50 / 255, 60 / 255, 1)
    ns.ApplySubpanelGeometry(p, f)

    p.rules = ns.MakeFlatBox(p, 28 / 255, 30 / 255, 36 / 255, 1, 46 / 255, 50 / 255, 60 / 255, 1)
    p.rules:SetPoint("TOPLEFT", 12, -10)
    p.rules:SetPoint("TOPRIGHT", -12, -10)
    p.rules:SetHeight(84)
    p.rules.title = p.rules:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.rules.title:SetPoint("TOPLEFT", 12, -10)
    p.rules.title:SetText("|cffe5b84bGuild Loot Rules|r")
    p.rules.body = p.rules:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.rules.body:SetPoint("TOPLEFT", 12, -32)
    p.rules.body:SetPoint("RIGHT", -150, 0)
    p.rules.body:SetJustifyH("LEFT")
    p.rules.edit = ns.MakeFlatBtn(p.rules, 116, 22, "Edit Rules", "|cffe5b84b")
    p.rules.edit:SetPoint("TOPRIGHT", -10, -10)
    StyleTreasureButton(p.rules.edit)
    p.rules.edit:SetScript("OnClick", function()
        if ns.IsOfficer and ns.IsOfficer() then ns.ShowDKPRulesEditor(f) end
    end)
    p.rules.decay = ns.MakeFlatBtn(p.rules, 132, 22, "Apply Weekly Decay", "|cffffcc66")
    p.rules.decay:SetPoint("BOTTOMRIGHT", -10, 10)
    StyleTreasureButton(p.rules.decay)
    p.rules.decay:SetScript("OnClick", function()
        if ns.IsOfficer and ns.IsOfficer() then ns.ConfirmWeeklyDecay(f) end
    end)
    p.rules.adjust = ns.MakeFlatBtn(p.rules, 116, 22, "+ Adjust DKP", "|cffe5b84b")
    p.rules.adjust:SetPoint("RIGHT", p.rules.edit, "LEFT", -8, 0)
    StyleTreasureButton(p.rules.adjust)
    p.rules.adjust:SetScript("OnClick", function()
        if ns.IsOfficer and ns.IsOfficer() and p.adjustCard then
            p.adjustCard:Show()
            p.adjustTarget:SetText(p.selectedStandingName or "")
            p.adjustDelta:SetText("")
            p.adjustTarget:SetFocus()
        end
    end)

    p.rules.start = ns.MakeFlatBtn(p.rules, 132, 22, "Start DKP Ledger", "|cff44ff88")
    p.rules.start:SetPoint("RIGHT", p.rules.decay, "LEFT", -8, 0)
    StyleTreasureButton(p.rules.start)
    p.rules.start:SetScript("OnClick", function()
        if ns.IsOfficer and ns.IsOfficer() and ns.ConfirmStartDKPLedger then ns.ConfirmStartDKPLedger() end
    end)

    p.standingsPane = CreateFrame("Frame", nil, p)
    p.standingsPane:SetPoint("TOPLEFT", p.rules, "BOTTOMLEFT", 0, -10)
    p.standingsPane:SetPoint("BOTTOMRIGHT", -12, 12)
    p.auditPane = CreateFrame("Frame", nil, p)
    p.auditPane:SetAllPoints(p.standingsPane)
    p.lootPane = CreateFrame("Frame", nil, p)
    p.lootPane:SetAllPoints(p.standingsPane)
    p.auctionPane = CreateFrame("Frame", nil, p)
    p.auctionPane:SetAllPoints(p.standingsPane)

    local sh = ns.MakeFlatBox(p.standingsPane, 28 / 255, 30 / 255, 36 / 255, 1, 46 / 255, 50 / 255, 60 / 255, 1)
    sh:SetPoint("TOPLEFT"); sh:SetPoint("RIGHT", p.standingsPane, "RIGHT", ns.IsDKPOfficer() and -232 or 0, 0); sh:SetHeight(26)
    local standingsColumns = {
        { "Member", 34, 140, "LEFT" },
        { "Rank", 178, 84, "LEFT" },
        { "Class", 266, 62, "LEFT" },
        { "DKP", DKP_COLUMN_X, DKP_COLUMN_WIDTH, "RIGHT" },
        { "Earned", EARNED_COLUMN_X, DKP_COLUMN_WIDTH, "RIGHT" },
        { "Spent", SPENT_COLUMN_X, DKP_COLUMN_WIDTH, "RIGHT" }
    }
    for _, col in ipairs(standingsColumns) do
        local fs = sh:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", col[2], 0); fs:SetWidth(col[3]); fs:SetJustifyH(col[4]); fs:SetText("|cffe5b84b" .. col[1] .. "|r")
    end
    p.standingsScroll = CreateFrame("ScrollFrame", nil, p.standingsPane)
    p.standingsScroll:SetPoint("TOPLEFT", sh, "BOTTOMLEFT", 0, -4)
    p.standingsScroll:SetPoint("RIGHT", p.standingsPane, "RIGHT", ns.IsDKPOfficer() and -232 or 0, 0)
    p.standingsScroll:SetPoint("BOTTOMLEFT")
    p.standingsChild = CreateFrame("Frame", nil, p.standingsScroll)
    p.standingsChild:SetSize(720, 1); p.standingsScroll:SetScrollChild(p.standingsChild); p.standingsRows = {}
    ns.StyleScrollFrame(p.standingsScroll)
    p.standingsScroll:SetClipsChildren(true)
    p.standingsScroll:GetScrollChild():SetClipsChildren(true)
    p.standingsEmpty = p.standingsChild:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.standingsEmpty:SetPoint("TOP", 0, -24)
    p.standingsEmpty:SetWidth(560)
    p.standingsEmpty:SetJustifyH("CENTER")
    p.standingsEmpty:Hide()

    p:SetScript("OnHide", function()
        p.adjustCard:Hide()
        if ns.dkpRulesDialog then ns.dkpRulesDialog:Hide() end
        if ns.dkpDecayDialog then ns.dkpDecayDialog:Hide() end
        if ns.setupAuctionFrame then ns.setupAuctionFrame:Hide() end
        if ns.auctionFrame then ns.auctionFrame:Hide() end
        if ns.HideForm then ns.HideForm() end
    end)
    p:RegisterEvent("GUILD_ROSTER_UPDATE")
    p:SetScript("OnEvent", function(self, event)
        if event == "GUILD_ROSTER_UPDATE" and self:IsShown() then
            RequestGuildRoster()
            BuildStandings(p)
        end
    end)

    p.standingsSearch = FlatInput(p.standingsPane, "RedBookDKPStandingsSearch", 220, "")
    p.standingsSearch:SetPoint("BOTTOMRIGHT", p.standingsScroll, "TOPRIGHT", 0, 4)
    p.standingsSearch:SetScript("OnTextChanged", function() BuildStandings(p) end)

    p.adjustCard = ns.CreateCard(p.standingsPane, "Adjust DKP", 220, 94)
    p.adjustCard:SetPoint("BOTTOMRIGHT", -8, 8)
    p.adjustCard:SetScript("OnHide", function()
        if p.adjustTarget then p.adjustTarget:ClearFocus() end
    end)
    p.adjustCard:Hide()
    ns.ConfigureInternalPopover(p.adjustCard)
    p.adjustCard.close = ns.MakeFlatBtn(p.adjustCard, 24, 24, "X", "|cfff0e2c6")
    p.adjustCard.close:SetPoint("TOPRIGHT", -4, -4)
    StyleTreasureButton(p.adjustCard.close)
    p.adjustCard.close:SetScript("OnClick", function() p.adjustCard:Hide() end)
    p.adjustTarget = FlatInput(p.adjustCard, "RedBookDKPAdjustTarget", 196, 24)
    p.adjustTarget:SetPoint("TOPLEFT", 12, -38)
    p.adjustDelta = FlatInput(p.adjustCard, "RedBookDKPAdjustDelta", 92, 24)
    p.adjustDelta:SetPoint("BOTTOMLEFT", 12, 10)
    p.adjustDelta:SetNumeric(true)
    p.adjustSave = ns.MakeFlatBtn(p.adjustCard, 92, 24, "Adjust", "|cffe5b84b")
    p.adjustSave:SetPoint("BOTTOMRIGHT", -12, 10)
    StyleTreasureButton(p.adjustSave)
    p.adjustSave:SetScript("OnClick", function()
        EnsureDKPStorage()
        local target = strtrim(p.adjustTarget:GetText() or "")
        local delta = tonumber(p.adjustDelta:GetText() or "")
        if target ~= "" and delta then
            ns.ShowForm("DKP_CHANGE", target, { delta = delta })
        end
    end)

    p.auditTitle = p.auditPane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.auditTitle:SetPoint("TOPLEFT", 6, -4); p.auditTitle:SetText("|cffe5b84bDKP Audit Trail|r")
    p.auditFilter = FlatInput(p.auditPane, "RedBookDKPAuditFilter", 220, "")
    p.auditFilter:SetPoint("TOPRIGHT", -4, 0)
    ns.AddEditHint(p.auditFilter, "Filter by member, reason or item...")
    p.auditFilter:SetScript("OnTextChanged", function() if p.auditPane:IsShown() then ns.RenderTreasureTab(f, "DKP_AUDIT") end end)
    p.auditTitle:SetPoint("TOPRIGHT", p.auditFilter, "TOPLEFT", -8, -5)
    p.auditTitle:SetJustifyH("LEFT"); p.auditTitle:SetWordWrap(false)
    p.auditButtons = {}
    p.auditScroll = CreateFrame("ScrollFrame", nil, p.auditPane)
    p.auditScroll:SetPoint("TOPLEFT", 6, -30); p.auditScroll:SetPoint("BOTTOMRIGHT", -4, 4)
    p.auditChild = CreateFrame("Frame", nil, p.auditScroll)
    p.auditChild:SetSize(720, 1); p.auditScroll:SetScrollChild(p.auditChild); p.auditRows = {}
    ns.StyleScrollFrame(p.auditScroll)
    p.auditScroll:SetClipsChildren(true)
    p.auditChild:SetClipsChildren(true)
    p.auditEmpty = p.auditChild:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.auditEmpty:SetPoint("TOP", 0, -24)
    p.auditEmpty:SetWidth(560)
    p.auditEmpty:SetJustifyH("CENTER")
    p.auditEmpty:SetText("|cffaaa38fNo DKP audit entries recorded yet.|r")
    p.auditEmpty:Hide()

    p.lootTitle = p.lootPane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.lootTitle:SetPoint("TOPLEFT", 6, -4); p.lootTitle:SetText("|cffe5b84bLoot Claims & Awards|r")
    p.lootFilter = FlatInput(p.lootPane, "RedBookDKPLootFilter", 220, "")
    p.lootFilter:SetPoint("TOPRIGHT", -4, 0)
    ns.AddEditHint(p.lootFilter, "Filter by item or winner...")
    p.lootFilter:SetScript("OnTextChanged", function() if p.lootPane:IsShown() then ns.RenderTreasureTab(f, "LOOT") end end)
    p.lootTitle:SetPoint("TOPRIGHT", p.lootFilter, "TOPLEFT", -8, -5)
    p.lootTitle:SetJustifyH("LEFT"); p.lootTitle:SetWordWrap(false)
    p.lootScroll = CreateFrame("ScrollFrame", nil, p.lootPane)
    p.lootScroll:SetPoint("TOPLEFT", 6, -30); p.lootScroll:SetPoint("BOTTOMRIGHT", -4, 4)
    p.lootChild = CreateFrame("Frame", nil, p.lootScroll)
    p.lootChild:SetSize(720, 1); p.lootScroll:SetScrollChild(p.lootChild); p.lootRows = {}
    ns.StyleScrollFrame(p.lootScroll)
    p.lootScroll:SetClipsChildren(true)
    p.lootChild:SetClipsChildren(true)
    p.lootEmpty = p.lootChild:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.lootEmpty:SetPoint("TOP", 0, -24)
    p.lootEmpty:SetWidth(560)
    p.lootEmpty:SetJustifyH("CENTER")
    p.lootEmpty:SetText("|cffaaa38fNo loot awards recorded yet.|r")
    p.lootEmpty:Hide()

    if ns.BindWindowRaise then ns.BindWindowRaise(p) end
    f.treasurePanel = p
    return p
end

function ns.ShowDKPRulesEditor(f)
    if not ns.IsOfficer or not ns.IsOfficer() then return end
    EnsureDKPStorage()
    local rules = RedBookDB.dkpRules
    if not ns.dkpRulesDialog then
        local d = ns.MakeFlatBox(f.treasurePanel or f, 28 / 255, 30 / 255, 36 / 255, 0.99, 46 / 255, 50 / 255, 60 / 255, 1)
        d:SetSize(410, 340)
        d:SetPoint("BOTTOMRIGHT", d:GetParent(), "BOTTOMRIGHT", -12, 12)
        ns.ConfigureInternalPopover(d)
        d.title = d:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        d.title:SetPoint("TOPLEFT", 16, -14); d.title:SetText("|cffe5b84bGuild Loot Rules|r")
        d.close = ns.MakeFlatBtn(d, 24, 24, "X", "|cfff0e2c6")
        d.close:SetPoint("TOPRIGHT", -6, -6)
        StyleTreasureButton(d.close)
        d.close:SetScript("OnClick", function() d:Hide() end)
        d.inputs = {}
        local defs = {
            { "Fixed item cost", "fixedItemCost", 25 }, { "Maximum bid", "bidCap", 50 },
            { "Weekly decay percent", "weeklyDecayPct", 0 }, { "Off-spec percent", "offSpecPct", 50 }
        }
        for i, def in ipairs(defs) do
            local label = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("TOPLEFT", 18, -48 - (i - 1) * 48); label:SetText("|cffe5b84b" .. def[1] .. "|r")
            local input = FlatInput(d, "RedBookDKPRule" .. def[2], 110, def[3])
            input:SetPoint("TOPRIGHT", -18, -42 - (i - 1) * 48); input:SetNumeric(true)
            d.inputs[def[2]] = input
        end
        d.mode = "BID_CAP"
        d.fixed = ns.MakeFlatBtn(d, 150, 24, "Fixed Price", "|cfff0e2c6"); d.fixed:SetPoint("BOTTOMLEFT", 18, 54)
        d.cap = ns.MakeFlatBtn(d, 150, 24, "Capped Bids", "|cfff0e2c6"); d.cap:SetPoint("LEFT", d.fixed, "RIGHT", 8, 0)
        StyleTreasureButton(d.fixed)
        StyleTreasureButton(d.cap)
        d.fixed:SetScript("OnClick", function() d.mode = "FIXED"; d.fixed:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1); d.cap:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1) end)
        d.cap:SetScript("OnClick", function() d.mode = "BID_CAP"; d.cap:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1); d.fixed:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1) end)
        d.save = ns.MakeFlatBtn(d, 100, 24, "Save & Sync", "|cff44dd88"); d.save:SetPoint("BOTTOMRIGHT", -18, 14)
        StyleTreasureButton(d.save)
        d.save:SetScript("OnClick", function()
            if ns.SetDKPRules({
                pricingMode = d.mode,
                fixedItemCost = d.inputs.fixedItemCost:GetText(),
                bidCap = d.inputs.bidCap:GetText(),
                weeklyDecayPct = d.inputs.weeklyDecayPct:GetText(),
                offSpecPct = d.inputs.offSpecPct:GetText()
            }, true) then d:Hide(); f:RefreshPages() end
        end)
        d.cancel = ns.MakeFlatBtn(d, 88, 24, "Cancel", "|cfff0e2c6"); d.cancel:SetPoint("RIGHT", d.save, "LEFT", -8, 0)
        StyleTreasureButton(d.cancel)
        d.cancel:SetScript("OnClick", function() d:Hide() end)
        ns.dkpRulesDialog = d
    end
    local d = ns.dkpRulesDialog
    for key, input in pairs(d.inputs) do input:SetText(tostring(rules[key] or 0)) end
    d.mode = rules.pricingMode == "FIXED" and "FIXED" or "BID_CAP"
    d.fixed:GetScript("OnClick")(d.fixed)
    if d.mode == "BID_CAP" then d.cap:GetScript("OnClick")(d.cap) end
    d:Show()
end

function ns.ConfirmWeeklyDecay(f)
    if not ns.IsOfficer or not ns.IsOfficer() then return end
    EnsureDKPStorage()
    if not ns.dkpDecayDialog then
        local d = ns.MakeFlatBox(f.treasurePanel or f, 28 / 255, 30 / 255, 36 / 255, 0.99, 46 / 255, 50 / 255, 60 / 255, 1)
        d:SetSize(360, 150)
        d:SetPoint("BOTTOMRIGHT", d:GetParent(), "BOTTOMRIGHT", -12, 12)
        ns.ConfigureInternalPopover(d)
        d.text = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        d.text:SetPoint("TOPLEFT", 18, -18); d.text:SetWidth(324); d.text:SetJustifyH("LEFT")
        d.close = ns.MakeFlatBtn(d, 24, 24, "X", "|cfff0e2c6")
        d.close:SetPoint("TOPRIGHT", -6, -6)
        StyleTreasureButton(d.close)
        d.close:SetScript("OnClick", function() d:Hide() end)
        d.apply = ns.MakeFlatBtn(d, 126, 24, "Apply Decay", "|cffffcc66"); d.apply:SetPoint("BOTTOMRIGHT", -16, 14)
        d.cancel = ns.MakeFlatBtn(d, 86, 24, "Cancel", "|cfff0e2c6"); d.cancel:SetPoint("RIGHT", d.apply, "LEFT", -8, 0)
        StyleTreasureButton(d.apply)
        StyleTreasureButton(d.cancel)
        d.cancel:SetScript("OnClick", function() d:Hide() end)
        d.apply:SetScript("OnClick", function()
            local count, total = ns.ApplyDKPDecay()
            d:Hide()
            if f and f:IsShown() then f:RefreshPages() end
            print(string.format("|cffe5b84b[The Red Book]|r Weekly decay applied to %d members (%d DKP total).", count or 0, total or 0))
        end)
        ns.dkpDecayDialog = d
    end
    local pct = RedBookDB.dkpRules.weeklyDecayPct or 0
    ns.dkpDecayDialog.text:SetText(string.format("Apply the configured %.1f%% weekly decay to positive DKP balances? This will be recorded in the public audit trail.", pct))
    ns.dkpDecayDialog:Show()
end

local function RefreshRulesCard(p)
    EnsureDKPStorage()
    if p.adjustCard then p.adjustCard:Hide() end
    if ns.dkpRulesDialog then ns.dkpRulesDialog:Hide() end
    if ns.dkpDecayDialog then ns.dkpDecayDialog:Hide() end
    local rules = RedBookDB.dkpRules
    local ledgerOn = ns.DKPLedgerActive and ns.DKPLedgerActive()
    local ledgerText = ledgerOn and string.format("|cff44ff88Ledger: %d entries|r", #RedBookDB.dkpLedger)
        or "|cffffcc66Ledger: not started (balances are not protected yet)|r"
    p.rules.body:SetText(string.format("|cfff0e2c6Mode:|r %s  |cfff0e2c6Fixed:|r %d  |cfff0e2c6Bid cap:|r %d\n|cfff0e2c6Weekly decay:|r %.1f%%  |cfff0e2c6Off-spec:|r %.1f%%  %s",
        rules.pricingMode == "FIXED" and "Fixed Item Cost" or "Capped Bids", rules.fixedItemCost, rules.bidCap, rules.weeklyDecayPct, rules.offSpecPct, ledgerText))
    local officer = ns.IsOfficer and ns.IsOfficer() or false
    p.rules.edit:SetShown(officer)
    p.rules.decay:SetShown(officer)
    p.rules.adjust:SetShown(officer)
    p.rules.start:SetShown(officer and not ledgerOn)
    p.adjustCard:Hide()
end

function RequestGuildRoster()
    if not IsInGuild or not IsInGuild() then return end
    if SetGuildRosterShowOffline then
        SetGuildRosterShowOffline(true)
    end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

local function CleanGuildName(raw)
    if not raw or IsSecretValue(raw) then return nil end
    local name = tostring(raw)
    if Ambiguate then
        name = Ambiguate(name, "short")
    end
    name = name:match("^([^%-]+)") or name
    name = strtrim(name)
    return name ~= "" and name or nil
end

local function MergeCachedRoster(roster, seen)
    EnsureDKPStorage()
    local sources = {}
    if RedBookDB and type(RedBookDB.roster) == "table" then
        sources[#sources + 1] = RedBookDB.roster
    end
    if ns.roster and type(ns.roster) == "table" then
        sources[#sources + 1] = ns.roster
    end
    if RedBookDB and type(RedBookDB.treasure) == "table" then
        if type(RedBookDB.treasure.roster) == "table" then
            sources[#sources + 1] = RedBookDB.treasure.roster
        end
        if type(RedBookDB.treasure.members) == "table" then
            sources[#sources + 1] = RedBookDB.treasure.members
        end
        sources[#sources + 1] = RedBookDB.treasure
    end
    local byName = {}
    for _, member in ipairs(roster) do
        byName[member.name] = member
    end
    for _, cached in ipairs(sources) do
        for name, entry in pairs(cached) do
            if type(name) == "string" and (name == "roster" or name == "members" or name == "dkp" or name == "dkpStats") then
                -- Nested Treasure data is handled by its own tables or the DKP loops below.
            else
            local memberName
            local member
            if type(entry) == "table" then
                memberName = CleanGuildName(entry.name or entry.fullName or entry.player or (type(name) == "string" and name or nil))
                member = entry
            elseif type(name) == "string" then
                memberName = CleanGuildName(name)
            end
            if memberName then
                local existing = byName[memberName]
                if existing then
                    if (not existing.rank or existing.rank == "") and member and member.rank then
                        existing.rank = tostring(member.rank)
                    end
                    if not existing.class and member then
                        existing.class = member.class or member.classFile or member.className
                    end
                    existing.online = existing.online or (member and member.online == true)
                elseif not seen[memberName] then
                    local stats = RedBookDB.dkpStats[memberName] or {}
                    existing = {
                        name = memberName,
                        rank = member and not IsSecretValue(member.rank) and tostring(member.rank or "") or "",
                        online = member and member.online and true or false,
                        class = member and (member.class or member.classFile or member.className) or nil,
                        balance = tonumber(RedBookDB.dkp[memberName]) or tonumber(member and (member.balance or member.dkp)) or 0,
                        earned = tonumber(stats.earned) or tonumber(member and member.earned) or 0,
                        spent = tonumber(stats.spent) or tonumber(member and member.spent) or 0
                    }
                    roster[#roster + 1] = existing
                    byName[memberName] = existing
                    seen[memberName] = true
                end
            end
            end
        end
    end
end

BuildStandings = function(p)
    EnsureDKPStorage()
    RedBookDB.roster = RedBookDB.roster or {}
    local roster, seen = {}, {}
    local query = p.standingsSearch and tostring(p.standingsSearch:GetText() or ""):lower() or ""
    local totalMembers = 0
    if GetNumGuildMembers then
        local total = GetNumGuildMembers()
        totalMembers = (tonumber(total) or 0)
    end
    if IsInGuild() then
        if totalMembers > 0 and GetGuildRosterInfo then
            for i = 1, totalMembers do
                local name, rank, _, _, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
                local clean = CleanGuildName(name)
                if clean then
                    local stats = RedBookDB.dkpStats[clean] or {}
                    local member = {
                        name = clean,
                        rank = IsSecretValue(rank) and "" or tostring(rank or ""),
                        online = IsSecretValue(online) and false or online == true,
                        class = IsSecretValue(class) and nil or class,
                        balance = tonumber(RedBookDB.dkp[clean]) or 0,
                        earned = tonumber(stats.earned) or 0,
                        spent = tonumber(stats.spent) or 0
                    }
                    roster[#roster + 1] = member
                    seen[clean] = true
                    RedBookDB.roster[clean] = {
                        name = clean,
                        rank = member.rank,
                        online = member.online,
                        class = member.class
                    }
                end
            end
        else
            RequestGuildRoster()
        end
    end
    MergeCachedRoster(roster, seen)
    for name, balance in pairs(RedBookDB.dkp) do
        local clean = ns.CleanName(name)
        if not seen[clean] then
            local stats = RedBookDB.dkpStats[clean] or {}
            roster[#roster + 1] = { name = clean, rank = "", balance = tonumber(balance) or 0, earned = tonumber(stats.earned) or 0, spent = tonumber(stats.spent) or 0 }
            seen[clean] = true
        end
    end
    if RedBookDB.treasure and type(RedBookDB.treasure) == "table" then
        local treasureBalances = RedBookDB.treasure.dkp or RedBookDB.treasure.balances
        if type(treasureBalances) == "table" then
            for name, value in pairs(treasureBalances) do
                local clean = CleanGuildName(name)
                local balance = type(value) == "table" and (value.balance or value.dkp) or value
                if clean then
                    local stats = RedBookDB.dkpStats[clean] or (type(value) == "table" and value.stats) or {}
                    if seen[clean] then
                        for _, member in ipairs(roster) do
                            if member.name == clean then
                                if tonumber(member.balance) == nil or member.balance == 0 then
                                    member.balance = tonumber(balance) or 0
                                end
                                member.earned = tonumber(stats.earned) or tonumber(member.earned) or 0
                                member.spent = tonumber(stats.spent) or tonumber(member.spent) or 0
                                break
                            end
                        end
                    else
                        roster[#roster + 1] = {
                            name = clean,
                            rank = type(value) == "table" and tostring(value.rank or "") or "",
                            class = type(value) == "table" and (value.class or value.classFile or value.className) or nil,
                            balance = tonumber(balance) or 0,
                            earned = tonumber(stats.earned) or 0,
                            spent = tonumber(stats.spent) or 0
                        }
                        seen[clean] = true
                    end
                end
            end
        end
    end
    table.sort(roster, function(a, b) if a.balance ~= b.balance then return a.balance > b.balance end return a.name:lower() < b.name:lower() end)
    local filtered = {}
    for _, member in ipairs(roster) do
        if query == ""
            or member.name:lower():find(query, 1, true)
            or tostring(member.rank or ""):lower():find(query, 1, true)
            or tostring(member.class or ""):lower():find(query, 1, true) then
            table.insert(filtered, member)
        end
    end
    roster = filtered
    local childWidth = p.standingsScroll:GetWidth()
    if not childWidth or childWidth <= 1 then childWidth = 720 end
    p.standingsChild:SetWidth(childWidth)
    p.standingsChild:SetHeight(math.max(p.standingsScroll:GetHeight() or 1, math.max(#roster * 28, 28)))
    p.standingsEmpty:SetShown(#roster == 0)
    if #roster == 0 then
        p.standingsEmpty:SetText("|cffaaa38fNo guild members are available.|r")
    end
    for _, row in ipairs(p.standingsRows) do
        for _, fs in ipairs(row.fields or {}) do fs:SetText("") end
        if row.icon then row.icon:SetTexture(nil) end
        row:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0)
        row:Hide()
    end
    for i, member in ipairs(roster) do
        local row = p.standingsRows[i]
        if not row then
            local alternate = (i % 2 == 0)
            row = CreateFrame("Button", nil, p.standingsChild, "BackdropTemplate")
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            row:SetBackdropColor(
                alternate and 28 / 255 or 20 / 255,
                alternate and 30 / 255 or 21 / 255,
                alternate and 36 / 255 or 24 / 255,
                1)
            row:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0)
            row:SetHeight(26)
            row.fields = {}
            for n = 1, 6 do row.fields[n] = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") end
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(18, 18)
            row.icon:SetPoint("LEFT", 12, 0)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.fields[1]:SetPoint("LEFT", 34, 0); row.fields[1]:SetWidth(140); row.fields[1]:SetJustifyH("LEFT")
            row.fields[2]:SetPoint("LEFT", 178, 0); row.fields[2]:SetWidth(84); row.fields[2]:SetJustifyH("LEFT")
            row.fields[3]:SetPoint("LEFT", 266, 0); row.fields[3]:SetWidth(62); row.fields[3]:SetJustifyH("LEFT")
            row.fields[4]:SetPoint("LEFT", DKP_COLUMN_X, 0); row.fields[4]:SetWidth(DKP_COLUMN_WIDTH); row.fields[4]:SetJustifyH("RIGHT")
            row.fields[5]:SetPoint("LEFT", EARNED_COLUMN_X, 0); row.fields[5]:SetWidth(DKP_COLUMN_WIDTH); row.fields[5]:SetJustifyH("RIGHT")
            row.fields[6]:SetPoint("LEFT", SPENT_COLUMN_X, 0); row.fields[6]:SetWidth(DKP_COLUMN_WIDTH); row.fields[6]:SetJustifyH("RIGHT")
            row:EnableMouse(true)
            p.standingsRows[i] = row
        end
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", p.standingsChild, "TOPLEFT", 0, -(i - 1) * 28); row:SetWidth(p.standingsChild:GetWidth())
        row:SetBackdropColor(i % 2 == 0 and 28 / 255 or 20 / 255,
            i % 2 == 0 and 30 / 255 or 21 / 255,
            i % 2 == 0 and 36 / 255 or 24 / 255, 1)
        if p.selectedStandingName == member.name then
            row:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
        else
            row:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0)
        end
        local className = member.class
        local classKey = type(className) == "string" and className or nil
        local color = classKey and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classKey]
        if classKey and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classKey] then
            row.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            row.icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[classKey]))
        else
            row.icon:SetTexture("Interface\\Icons\\INV_Misc_Head_Human_01")
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        SafeText(row.fields[1], (member.online and "|cff44dd88+|r " or "|cff888888-|r ") .. member.name)
        if color then row.fields[1]:SetTextColor(color.r, color.g, color.b) else row.fields[1]:SetTextColor(0.94, 0.88, 0.72) end
        SafeText(row.fields[2], "|cffe5b84b" .. member.rank .. "|r")
        SafeText(row.fields[3], classKey or "")
        SafeText(row.fields[4], "|cffffffff" .. member.balance .. "|r")
        SafeText(row.fields[5], "|cff44dd88" .. member.earned .. "|r")
        SafeText(row.fields[6], "|cffff8866" .. member.spent .. "|r")
        row:SetScript("OnClick", function()
            EnsureDKPStorage()
            p.selectedStandingName = member.name
            for _, standingRow in ipairs(p.standingsRows) do
                if standingRow:IsShown() then
                    standingRow:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0)
                end
            end
            row:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
            if ns.IsOfficer and ns.IsOfficer() and p.adjustCard then
                p.adjustTarget:SetText(member.name)
                p.adjustDelta:SetText("")
                p.adjustCard:Show()
                p.adjustTarget:SetFocus()
            end
        end)
        row:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
        end)
        row:SetScript("OnLeave", function(self)
            if p.selectedStandingName == member.name then
                self:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
            else
                self:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0)
            end
        end)
        row:Show()
    end
    p.standingsScroll:SetVerticalScroll(0)
end

local function BuildAudit(p)
    EnsureDKPStorage()
    local log = ns.GetDKPAuditView and ns.GetDKPAuditView() or RedBookDB.dkpAuditLog
    local count = math.min(#log, 200)
    p.auditChild:SetWidth(p.auditScroll:GetWidth())
    local q = strtrim(p.auditFilter and p.auditFilter:GetText() or ""):lower()
    local shown = {}
    for i = #log, 1, -1 do
        local record = log[i]
        if record and (q == "" or (tostring(record.targetPlayer) .. " " .. tostring(record.reason) .. " "
            .. tostring(record.itemLink) .. " " .. tostring(record.officer)):lower():find(q, 1, true)) then
            shown[#shown + 1] = record
            if #shown >= 200 then break end
        end
    end
    local summary = "|cffe5b84bDKP Audit Trail|r"
    for name, st in pairs(RedBookDB.dkpStats or {}) do
        if q ~= "" and tostring(name):lower() == q then
            summary = string.format("|cffe5b84b%s|r |cfff0e2c6%d DKP|r  |cffaaa38fearned %d  spent %d  raids %d|r", name,
                tonumber(RedBookDB.dkp[name]) or 0, st.earned or 0, st.spent or 0, st.raids or 0)
        end
    end
    p.auditTitle:SetText(summary)
    p.auditChild:SetHeight(math.max(p.auditScroll:GetHeight(), #shown * 44))
    if p.auditEmpty then p.auditEmpty:SetShown(#shown == 0) end
    for _, row in ipairs(p.auditRows) do row:SetText(""); row:Hide() end
    for _, b in ipairs(p.auditButtons) do b:Hide() end
    local officer = ns.IsDKPOfficer and ns.IsDKPOfficer()
    for rowIndex, record in ipairs(shown) do
        local row = p.auditRows[rowIndex]
        if not row then row = p.auditChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); p.auditRows[rowIndex] = row end
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 10, -8 - (rowIndex - 1) * 44); row:SetWidth(p.auditChild:GetWidth() - 90); row:SetJustifyH("LEFT")
        row:SetText(string.format("|cff888888[%s]|r |cffe5b84bTarget: %s|r  |cffffdd88Delta: %+d  Balance: %d DKP|r%s\nReason: %s  |cffaaa38fOfficer: %s|r  %s",
            record.timestamp or "", record.targetPlayer or "?", tonumber(record.delta) or 0, tonumber(record.newBalance) or 0,
            record.reversed and "  |cffd9383a(undone)|r" or "", record.reason or "", record.officer or "?", record.itemLink or ""))
        row:Show()
        local canUndo = officer and record.id and not record.reversed and record.kind
            and record.kind ~= "REVERSE" and record.kind ~= "OPEN" and (tonumber(record.delta) or 0) ~= 0
        if canUndo then
            local b = p.auditButtons[rowIndex]
            if not b then
                b = ns.MakeFlatBtn(p.auditChild, 60, 20, "Undo", "|cffff7766")
                StyleTreasureButton(b)
                p.auditButtons[rowIndex] = b
            end
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", p.auditChild, "TOPRIGHT", -8, -8 - (rowIndex - 1) * 44)
            b:SetScript("OnClick", function() StaticPopup_Show("REDBOOK_DKP_UNDO", record.targetPlayer, record.reason, record.id) end)
            b:Show()
        end
    end
    p.auditScroll:SetVerticalScroll(0)
end

StaticPopupDialogs["REDBOOK_DKP_UNDO"] = {
    text = "Undo this DKP entry for %s (\"%s\")? An opposite entry is added to the ledger and shown to the whole guild.",
    button1 = "Undo", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(self, id)
        if ns.ReverseDKPEntry and ns.ReverseDKPEntry(id) and ns.bookFrame and ns.bookFrame.RefreshPages then ns.bookFrame:RefreshPages() end
    end,
}

local function BuildLoot(p)
    EnsureDKPStorage()
    local found = {}
    local log = ns.GetDKPAuditView and ns.GetDKPAuditView() or RedBookDB.dkpAuditLog or {}
    local q = strtrim(p.lootFilter and p.lootFilter:GetText() or ""):lower()
    local total = 0
    for i = #log, 1, -1 do
        local record = log[i]
        if record and record.itemLink ~= "" and tonumber(record.delta) and tonumber(record.delta) < 0 and not record.reversed
            and (q == "" or (tostring(record.itemLink) .. " " .. tostring(record.targetPlayer)):lower():find(q, 1, true)) then
            found[#found + 1] = record
            total = total + math.abs(tonumber(record.delta) or 0)
        end
        if #found >= 120 then break end
    end
    if q ~= "" and #found > 0 then
        p.lootTitle:SetText(string.format("|cffe5b84b%d awards|r  |cffaaa38faverage %d DKP, latest %d DKP|r", #found,
            math.floor(total / #found + 0.5), math.abs(tonumber(found[1].delta) or 0)))
    else
        p.lootTitle:SetText("|cffe5b84bLoot Claims & Awards|r")
    end
    p.lootChild:SetWidth(p.lootScroll:GetWidth())
    p.lootChild:SetHeight(math.max(p.lootScroll:GetHeight(), #found * 44))
    if p.lootEmpty then p.lootEmpty:SetShown(#found == 0) end
    for _, row in ipairs(p.lootRows) do row:SetText(""); row:Hide() end
    for i, record in ipairs(found) do
        local row = p.lootRows[i]
        if not row then row = p.lootChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); p.lootRows[i] = row end
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 10, -8 - (i - 1) * 44); row:SetWidth(p.lootChild:GetWidth() - 20); row:SetJustifyH("LEFT")
        row:SetText(string.format("|cff888888[%s]|r %s\n|cffe5b84bWinner: %s|r  |cffffdd88Cost: %d DKP|r",
            record.timestamp or "", record.itemLink or "", record.targetPlayer or "?", math.abs(tonumber(record.delta) or 0)))
        row:Show()
    end
    p.lootScroll:SetVerticalScroll(0)
end

local function BuildAuctionPane(p)
    if p.auctionPane.built then return end
    p.auctionPane.built = true

    p.auctionPane.title = p.auctionPane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.auctionPane.title:SetPoint("TOPLEFT", 6, -4)
    p.auctionPane.title:SetText("|cffe5b84bDKP Auction / Claim|r")

    p.auctionPane.itemCard = ns.CreateCard(p.auctionPane, "Active Loot", 0, 150)
    p.auctionPane.itemCard:SetPoint("TOPLEFT", 6, -34)
    p.auctionPane.itemCard:SetPoint("RIGHT", -6, 0)
    p.auctionPane.itemCard.body = p.auctionPane.itemCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.auctionPane.itemCard.body:SetPoint("TOPLEFT", 12, -38)
    p.auctionPane.itemCard.body:SetPoint("RIGHT", -12, 0)
    p.auctionPane.itemCard.body:SetJustifyH("LEFT")

    p.auctionPane.start = ns.MakeFlatBtn(p.auctionPane.itemCard, 130, 24, "Start Auction", "|cff44ff88")
    p.auctionPane.start:SetPoint("BOTTOMLEFT", 12, 12)
    StyleTreasureButton(p.auctionPane.start)
    p.auctionPane.start:SetScript("OnClick", function()
        if ns.ShowStartAuctionWindow then ns.ShowStartAuctionWindow() end
    end)
    p.auctionPane.claim = ns.MakeFlatBtn(p.auctionPane.itemCard, 130, 24, "Claim / Bid", "|cffe5b84b")
    p.auctionPane.claim:SetPoint("LEFT", p.auctionPane.start, "RIGHT", 8, 0)
    StyleTreasureButton(p.auctionPane.claim)
    p.auctionPane.claim:SetScript("OnClick", function()
        local auction = ns.activeAuction
        if auction then ns.ShowBidPopup(ns.GetPlayerFullName(), auction.link, auction.minBid, auction.mode, math.max(0, (auction.endsAt or 0) - GetTime()))
        else print("|cffd9383a[The Red Book]|r No active auction to claim.") end
    end)
    p.auctionPane.close = ns.MakeFlatBtn(p.auctionPane.itemCard, 130, 24, "Close / Award", "|cffff7766")
    p.auctionPane.close:SetPoint("LEFT", p.auctionPane.claim, "RIGHT", 8, 0)
    StyleTreasureButton(p.auctionPane.close)
    p.auctionPane.close:SetScript("OnClick", function()
        if ns.AwardActiveAuction then ns.AwardActiveAuction() end
    end)

    p.auctionPane.bidTitle = p.auctionPane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.auctionPane.bidTitle:SetPoint("TOPLEFT", 6, -196)
    p.auctionPane.bidTitle:SetText("|cffe5b84bCurrent Claims|r")
    p.auctionPane.bidScroll = CreateFrame("ScrollFrame", nil, p.auctionPane)
    p.auctionPane.bidScroll:SetPoint("TOPLEFT", 6, -220)
    p.auctionPane.bidScroll:SetPoint("BOTTOMRIGHT", -6, 6)
    p.auctionPane.bidChild = CreateFrame("Frame", nil, p.auctionPane.bidScroll)
    p.auctionPane.bidChild:SetSize(720, 1)
    p.auctionPane.bidScroll:SetScrollChild(p.auctionPane.bidChild)
    ns.StyleScrollFrame(p.auctionPane.bidScroll)
    p.auctionPane.bidScroll:SetClipsChildren(true)
    p.auctionPane.bidChild:SetClipsChildren(true)
end

local function RefreshAuctionPane(p)
    BuildAuctionPane(p)
    local auction = ns.activeAuction
    p.auctionPane.start:SetShown(ns.IsDKPOfficer())
    p.auctionPane.close:SetShown(ns.IsDKPOfficer())
    p.auctionPane.claim:SetShown(auction ~= nil)
    if auction then
        p.auctionPane.itemCard.body:SetText(string.format("%s\n|cfff0e2c6Mode:|r %s  |cfff0e2c6Minimum:|r %d DKP",
            auction.link or "Unknown item", auction.mode or "BID_CAP", tonumber(auction.minBid) or 10))
    else
        p.auctionPane.itemCard.body:SetText("|cffaaa38fNo active DKP auction.|r")
    end
    for _, row in ipairs(p.auctionPane.bidRows or {}) do row:SetText(""); row:Hide() end
    p.auctionPane.bidRows = p.auctionPane.bidRows or {}
    local bids = {}
    if auction and auction.bids then
        for name, offer in pairs(auction.bids) do
            table.insert(bids, { name = name, offer = offer })
        end
        table.sort(bids, function(a, b)
            local aa = type(a.offer) == "table" and tonumber(a.offer.amount) or tonumber(a.offer) or 0
            local bb = type(b.offer) == "table" and tonumber(b.offer.amount) or tonumber(b.offer) or 0
            return aa > bb
        end)
    end
    p.auctionPane.bidChild:SetWidth(p.auctionPane.bidScroll:GetWidth())
    p.auctionPane.bidChild:SetHeight(math.max(p.auctionPane.bidScroll:GetHeight(), #bids * 28))
    for i, bid in ipairs(bids) do
        local row = p.auctionPane.bidRows[i]
        if not row then
            row = p.auctionPane.bidChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            p.auctionPane.bidRows[i] = row
        end
        local amount = type(bid.offer) == "table" and tonumber(bid.offer.amount) or tonumber(bid.offer) or 0
        local spec = type(bid.offer) == "table" and bid.offer.spec or "MAIN"
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 10, -(i - 1) * 28)
        row:SetWidth(p.auctionPane.bidChild:GetWidth() - 20)
        row:SetJustifyH("LEFT")
        row:SetText(string.format("|cff88ccff%s|r  |cffffffff%d DKP|r  |cffaaa38f%s|r", bid.name, amount, spec))
        row:Show()
    end
end

function ns.RenderTreasureTab(f, mode)
    EnsureDKPStorage()
    mode = mode or "DKP"
    ns.SetSectionTitle(f, "|cffe5b84bTreasure|r |cff8e887e(DKP, audit trail and loot claims)|r")
    local p = EnsureTreasurePanel(f)
    if p.adjustCard then p.adjustCard:Hide() end
    if ns.dkpRulesDialog then ns.dkpRulesDialog:Hide() end
    if ns.dkpDecayDialog then ns.dkpDecayDialog:Hide() end
    if ns.setupAuctionFrame then ns.setupAuctionFrame:Hide() end
    if ns.auctionFrame then ns.auctionFrame:Hide() end
    if ns.HideForm then ns.HideForm() end
    ns.treasurePanel = p
    p:Show()
    RefreshRulesCard(p)
    p.standingsPane:SetShown(mode == "DKP")
    p.auditPane:SetShown(mode == "DKP_AUDIT")
    p.lootPane:SetShown(mode == "LOOT")
    p.auctionPane:SetShown(mode == "AUCTIONS")
    local subtabModes = { "DKP", "DKP_AUDIT", "LOOT", "AUCTIONS" }
    for i, tab in ipairs(f.subTabs or {}) do
        local explicitMode = subtabModes[i]
        if explicitMode then
            tab:SetActive(explicitMode == mode)
            tab:SetScript("OnClick", function()
                ns.mainPage = "TREASURE"
                ns.currentFilter = explicitMode
                ns.RenderTreasureTab(f, explicitMode)
            end)
        end
    end
    if mode == "DKP_AUDIT" and p.selectedStandingName and p.selectedStandingName ~= "" and p.filteredFor ~= p.selectedStandingName then
        p.filteredFor = p.selectedStandingName
        p.auditFilter:SetText(p.selectedStandingName)
    end
    if mode == "DKP" then BuildStandings(p)
    elseif mode == "DKP_AUDIT" then BuildAudit(p)
    elseif mode == "LOOT" then BuildLoot(p)
    elseif mode == "AUCTIONS" then RefreshAuctionPane(p) end
end

function ns.HideTreasurePanels()
    if ns.treasurePanel then
        if ns.treasurePanel.adjustCard then ns.treasurePanel.adjustCard:Hide() end
        ns.treasurePanel:Hide()
    end
    if ns.bookFrame and ns.bookFrame.treasurePanel then
        if ns.bookFrame.treasurePanel.adjustCard then ns.bookFrame.treasurePanel.adjustCard:Hide() end
        ns.bookFrame.treasurePanel:Hide()
    end
    if ns.dkpRulesDialog then ns.dkpRulesDialog:Hide() end
    if ns.dkpDecayDialog then ns.dkpDecayDialog:Hide() end
    if ns.auctionFrame then ns.auctionFrame:Hide() end
    if ns.setupAuctionFrame then ns.setupAuctionFrame:Hide() end
    if ns.HideForm then ns.HideForm() end
end

local treasureRosterEvents = CreateFrame("Frame")
treasureRosterEvents:RegisterEvent("GUILD_ROSTER_UPDATE")
treasureRosterEvents:SetScript("OnEvent", function()
    local p = ns.treasurePanel
    if p and p:IsShown() and p.standingsPane and p.standingsPane:IsShown() then
        BuildStandings(p)
    end
end)
