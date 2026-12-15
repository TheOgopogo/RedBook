local addonName, ns = ...

-- Roster > Recruitment: the click-only scanner for unguilded players and the guild finder ad (logic in RedBook_Recruit.lua).
-- One panel with two cards, built like Roster > Standing on the shared list helpers (ns.ListKit).

local R = ns.Recruit
local Kit = ns.ListKit
local GOLD, GREY, GREEN, RED, BLUE, ORANGE = "|cffd4af37", "|cff8e887e", "|cff44ff88", "|cffff5555", "|cff55bbff", "|cffffa030"

local function Say(text) print("|cffd9383a[The Red Book]|r " .. tostring(text)) end
local function Refresh() if ns.RefreshRecruitView then ns.RefreshRecruitView() end end

-- ---------------------------------------------------------------------------
-- Forms
-- ---------------------------------------------------------------------------
ns.RegisterForm("RECRUIT_FILTER", {
    icon = "Interface\\Icons\\INV_Misc_Spyglass_03", color = "ff55bbff",
    title = "Scanner filters",
    desc = "The scanner asks the game who is online in this level range and keeps the players who are not in a guild. Add more /who words to narrow it, such as c-\"Mage\" or z-\"Stormwind City\". The game lists at most 50 players per scan.",
    accept = "Save",
    fields = {
        { key = "min", label = "Lowest level", hint = "e.g. 10", max = 2, numeric = true, default = function() return R.Config().minLevel end },
        { key = "max", label = "Highest level", hint = "e.g. 60", max = 2, numeric = true, default = function() return R.Config().maxLevel end },
        { key = "extra", label = "More /who words", hint = "c-\"Mage\" z-\"Stormwind City\"", max = 60, optional = true, default = function() return R.Config().extra end },
    },
    onAccept = function(v)
        if v.min < 1 or v.max < v.min or v.max > 90 then return false, "Use levels from 1 to 90, with the lowest not above the highest." end
        local cfg = R.Config()
        cfg.minLevel, cfg.maxLevel, cfg.extra = math.floor(v.min), math.floor(v.max), strtrim(tostring(v.extra or ""))
        Refresh()
    end,
})

ns.RegisterForm("RECRUIT_WHISPER", {
    icon = "Interface\\Icons\\INV_Letter_15", color = "ff88ccff",
    title = "Greeting whisper",
    desc = "Sent when you click Whisper on a scanned player. {name} is their name and {guild} is your guild. Each player is whispered only once in two weeks.",
    accept = "Save",
    fields = {
        { key = "text", label = "Message", hint = "Hi {name}! ...", max = R.AD_MAX, multiline = true, default = function() return R.Config().whisper end },
    },
    onAccept = function(v)
        if #R.Expand(v.text, "Longestcharname") > 255 then return false, "That is too long once the names are filled in." end
        R.Config().whisper = v.text
        Refresh()
    end,
})

ns.RegisterForm("RECRUIT_AD", {
    icon = "Interface\\Icons\\INV_Misc_Horn_02", color = "ffd4af37",
    title = "Guild finder ad",
    desc = "The text you post to a public channel. {guild} is your guild and {me} is your name. It is posted only when you click Post ad, at most once every 30 seconds.",
    accept = "Save",
    fields = {
        { key = "text", label = "Ad", hint = "<{guild}> is recruiting! ...", max = R.AD_MAX, multiline = true, default = function() return R.Config().ad end },
    },
    onAccept = function(v)
        local expanded = R.Expand(v.text)
        if #expanded > 255 then return false, "That is " .. #expanded .. " characters once the names are filled in; the game allows 255." end
        R.Config().ad = v.text
        Refresh()
    end,
})

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
local MODES = { { key = "SCAN", label = "Scanner" }, { key = "AD", label = "Guild ad" } }

local function Age(stamp) return Kit.Age(stamp) end

local function FillScanner(card)
    card.title:SetText(GOLD .. "Recruit scanner|r")
    card.blurb:SetText(GREY .. "Click Scan to see who is online in your level range and not in a guild. Whisper sends your greeting; Invite opens a small helper with the game's own guild window (the game blocks guild invites from addons). Officers also see ban-list warnings here; the ban list itself is never shared with other ranks.|r")
    local list = R.Visible()
    card.list:Fill(list, function(row, rec)
        local ban = R.BanOf(rec.name)
        local contact = R.Contact(rec.name)
        row.title:SetText((ban and RED or "|cfff0e2c6") .. rec.name .. "|r  " .. GREY .. "Lv " .. rec.level .. " " .. rec.race .. " " .. rec.class .. "|r")
        local status = ""
        if ban then status = RED .. "  On the ban list: " .. tostring(ban.reason) .. "|r"
        elseif contact and contact.invited then status = GREEN .. "  invited " .. Age(contact.invited) .. "|r"
        elseif contact and contact.whispered then status = BLUE .. "  whispered " .. Age(contact.whispered) .. "|r" end
        row.sub:SetText(GREY .. (rec.zone ~= "" and rec.zone or "somewhere") .. "|r" .. status)
        row.tip = rec.name .. ", level " .. rec.level .. " " .. rec.race .. " " .. rec.class .. (rec.zone ~= "" and ("\nIn " .. rec.zone) or "")
            .. (ban and ("\n\nBanned: " .. tostring(ban.reason) .. " (listed by " .. tostring(ban.by) .. ")") or "")
        local name = rec.name
        row:SetButtons({
            { text = ban and "Banned" or "Invite", color = ban and RED or GREEN, width = 62, fn = function()
                if ban then return end
                R.MarkInvited(name)
                ns.ShowSecureCommand("/ginvite " .. name)
                Refresh()
            end },
            { text = "Whisper", color = "|cff88ccff", width = 66, fn = function()
                local ok, err = R.Whisper(name)
                if not ok then Say(err) end
            end },
            { text = "Skip", color = "|cffaaa38f", width = 46, fn = function() R.Skip(name) end },
        })
    end, R.lastScan < 0 and "No scan yet. Press Scan." or (R.scanning and "Scanning..." or "Nobody unguilded was found. Try other levels in Filters, or scan again in a moment."))
    local shown = #list
    return R.scanning and "scanning..." or (shown .. " unguilded of " .. R.total .. " found")
end

local function UpdateDynamic(p)
    local scan = p.scanCard.scanBtn
    local wait = R.ScanWait()
    if R.scanning then scan.txt:SetText(GREY .. "Scanning...|r")
    elseif wait > 0 then scan.txt:SetText(GREY .. "Scan (" .. wait .. "s)|r")
    else scan.txt:SetText(GREEN .. "Scan|r") end
    local post = p.adCard.postBtn
    local adWait = R.AdWait()
    if adWait > 0 then post.txt:SetText(GREY .. "Post ad (" .. adWait .. "s)|r") else post.txt:SetText(GREEN .. "Post ad|r") end
    p.adCard.channelBtn.txt:SetText("|cff88ccffChannel: " .. R.AdChannelName() .. "|r")
end

local function FillAd(p)
    local card = p.adCard
    card.title:SetText(GOLD .. "Guild finder ad|r")
    card.blurb:SetText(GREY .. "Post your recruitment ad to a public channel. It goes out only when you click, and you can post one ad every " .. R.AD_GAP .. " seconds.|r")
    local text = R.AdText()
    card.preview:SetText("|cfff0e2c6" .. text .. "|r")
    card.count:SetText((#text > 255 and RED or GREY) .. #text .. " of 255 characters|r")
    card.note:SetText(GREY .. "Join the channel from Blizzard's chat settings if it is not in the list. The ad text and channel are saved.|r")
end

local function EnsurePanel(f)
    if f.recruitPanel then return f.recruitPanel end
    local p = ns.CreateCard(f, "Roster - Recruitment", 0, 0)
    ns.ApplySubpanelGeometry(p, f)
    p:SetBackdropColor(0.055, 0.058, 0.070, 1)
    p.mode = "SCAN"
    p.pills = {}
    local previous
    for _, mode in ipairs(MODES) do
        local pill = ns.CreatePillButton(p, 96, 22, mode.label)
        pill.mode = mode.key
        if previous then pill:SetPoint("LEFT", previous, "RIGHT", 4, 0) else pill:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -36) end
        pill:SetScript("OnClick", function() p.mode = mode.key; Refresh() end)
        p.pills[#p.pills + 1] = pill
        previous = pill
    end
    p.summary = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.summary:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -14)
    p.summary:SetJustifyH("RIGHT")

    local function NewCard()
        local card = Kit.NewCard(p, "", "")
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -66)
        card:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 12)
        return card
    end
    local function Action(card, text, color, width, anchor, fn)
        local button = ns.MakeFlatBtn(card, width, 22, text, color)
        if anchor then button:SetPoint("RIGHT", anchor, "LEFT", -4, 0) else button:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -8) end
        button:SetScript("OnClick", fn)
        return button
    end

    -- scanner
    local scan = NewCard()
    scan.list = Kit.NewList(scan, 84)
    scan.scanBtn = Action(scan, "Scan", GREEN, 110, nil, function()
        local ok, err = R.Scan()
        if not ok then Say(err) end
    end)
    scan.filterBtn = Action(scan, "Filters", "|cff55bbff", 70, scan.scanBtn, function() ns.ShowForm("RECRUIT_FILTER") end)
    scan.greetBtn = Action(scan, "Greeting", "|cff88ccff", 80, scan.filterBtn, function() ns.ShowForm("RECRUIT_WHISPER") end)
    -- the game's own guild window (its Invite Member button always works); a secure click, so nothing is tainted
    scan.blizzBtn = Action(scan, "Blizzard guild window", "|cffaaa38f", 150, scan.greetBtn, function() end)
    ns.AttachSecureMacro(scan.blizzBtn, function() return "/click GuildMicroButton" end)
    p.scanCard = scan

    -- guild ad
    local ad = NewCard()
    ad.previewLabel = ad:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ad.previewLabel:SetPoint("TOPLEFT", ad, "TOPLEFT", 14, -92)
    ad.previewLabel:SetText(GOLD .. "Your ad, as it will be posted|r")
    ad.preview = ad:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ad.preview:SetPoint("TOPLEFT", ad, "TOPLEFT", 14, -112); ad.preview:SetPoint("TOPRIGHT", ad, "TOPRIGHT", -14, -112)
    ad.preview:SetJustifyH("LEFT"); ad.preview:SetJustifyV("TOP"); ad.preview:SetWordWrap(true); ad.preview:SetMaxLines(5)
    ad.count = ad:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ad.count:SetPoint("TOPLEFT", ad, "TOPLEFT", 14, -192)
    ad.channelBtn = ns.MakeFlatBtn(ad, 200, 24, "Channel", "|cff88ccff")
    ad.channelBtn:SetPoint("TOPLEFT", ad, "TOPLEFT", 14, -216)
    ad.channelBtn:SetScript("OnClick", function()
        if not R.CycleAdChannel() then Say("You are not in any public channel. Join General or Trade from Blizzard's chat settings.") end
        Refresh()
    end)
    ad.editBtn = ns.MakeFlatBtn(ad, 90, 24, "Edit ad", "|cffe5b84b")
    ad.editBtn:SetPoint("LEFT", ad.channelBtn, "RIGHT", 6, 0)
    ad.editBtn:SetScript("OnClick", function() ns.ShowForm("RECRUIT_AD") end)
    ad.postBtn = ns.MakeFlatBtn(ad, 130, 24, "Post ad", GREEN)
    ad.postBtn:SetPoint("LEFT", ad.editBtn, "RIGHT", 6, 0)
    ad.postBtn:SetScript("OnClick", function()
        local ok, err = R.PostAd()
        if not ok then Say(err) end
    end)
    ad.note = ad:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ad.note:SetPoint("TOPLEFT", ad, "TOPLEFT", 14, -252); ad.note:SetPoint("TOPRIGHT", ad, "TOPRIGHT", -14, -252)
    ad.note:SetJustifyH("LEFT"); ad.note:SetWordWrap(true)
    p.adCard = ad

    local elapsed = 0
    p:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + (dt or 0)
        if elapsed < 0.5 then return end
        elapsed = 0
        if self:IsVisible() then UpdateDynamic(self) end
    end)
    f.recruitPanel = p
    return p
end

function ns.RenderRecruitTab(f)
    local p = EnsurePanel(f)
    p:Show()
    p.title:SetText(GOLD .. "Roster - Recruitment|r")
    for _, pill in ipairs(p.pills) do pill:SetActive(pill.mode == p.mode) end
    p.scanCard:SetShown(p.mode == "SCAN")
    p.adCard:SetShown(p.mode == "AD")
    local allowed = R.CanInvite()
    for _, control in ipairs({ p.scanCard.scanBtn, p.scanCard.filterBtn, p.scanCard.greetBtn, p.scanCard.blizzBtn }) do control:SetShown(allowed) end
    if not allowed then
        p.scanCard.title:SetText(GOLD .. "Not available for your rank|r")
        p.scanCard.blurb:SetText(GREY .. "Recruiting needs a rank that can invite. Ask an officer to promote you, or join the guild first.|r")
        p.scanCard.list:Fill({}, function() end, "Nothing to show.")
        p.adCard.title:SetText(GOLD .. "Not available for your rank|r")
        p.adCard.blurb:SetText(GREY .. "Recruiting needs a rank that can invite.|r")
        for _, control in ipairs({ p.adCard.previewLabel, p.adCard.preview, p.adCard.count, p.adCard.channelBtn, p.adCard.editBtn, p.adCard.postBtn, p.adCard.note }) do
            control:Hide()
        end
        p.summary:SetText("")
        return
    end
    for _, control in ipairs({ p.adCard.previewLabel, p.adCard.preview, p.adCard.count, p.adCard.channelBtn, p.adCard.editBtn, p.adCard.postBtn, p.adCard.note }) do
        control:Show()
    end
    local summary
    if p.mode == "SCAN" then summary = FillScanner(p.scanCard) else FillAd(p); summary = "one ad every " .. R.AD_GAP .. "s" end
    p.summary:SetText(GREY .. summary .. "|r")
    UpdateDynamic(p)
end

function ns.RefreshRecruitView()
    local f = ns.bookFrame
    if f and f.recruitPanel and f.recruitPanel:IsShown() and not f.compact and ns.mainPage == "ROSTER" and ns.currentFilter == "RECRUIT" then
        ns.RenderRecruitTab(f)
    end
end

function ns.HideRecruitPanels(f)
    if f and f.recruitPanel then f.recruitPanel:Hide() end
end

SLASH_REDBOOKRECRUIT1 = "/rbrecruit"
SlashCmdList["REDBOOKRECRUIT"] = function(arg)
    arg = strtrim(arg or ""):lower()
    if ns.CreateBookUI then ns.CreateBookUI() end
    ns.mainPage, ns.currentFilter = "ROSTER", "RECRUIT"
    local f = ns.bookFrame
    if f then
        if f.recruitPanel then f.recruitPanel.mode = arg == "ad" and "AD" or "SCAN" end
        f:Show(); f:RefreshPages()
    end
end
