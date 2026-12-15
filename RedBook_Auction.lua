local addonName, ns = ...
ns.activeAuction = nil
ns.auctionFrame = nil
ns.setupAuctionFrame = nil

function ns.OnAuctionSync(kind, sender, p1, p2, p3, p4)
    ns.InitDB()
    local from = ns.CleanName(sender)
    if kind == "AUCTION_START" then
        if from == ns.CleanName(ns.GetPlayerFullName()) then return end
        if not ns.CanAuthorDKP(from, "WIN") then return end
        local itemLink = (tostring(p3 or ""):gsub("~", "|"))
        if not itemLink:find("|Hitem:", 1, true) then return end
        local mode, secs = strsplit("^", tostring(p4 or ""), 2)
        ns.ShowBidPopup(from, itemLink, tonumber(p2) or 10, mode == "FIXED" and "FIXED" or "BID_CAP", tonumber(secs))
    elseif kind == "BID" then
        local a = ns.activeAuction
        if not a or a.closed then return end
        local bidder = from
        local amount = math.floor(tonumber(p2) or -1)
        local spec = p3 == "OFF" and "OFF" or "MAIN"
        if bidder == "" or amount < 0 then return end
        if IsInGroup and IsInGroup() then
            local short = bidder
            local inGroup = (UnitInRaid and UnitInRaid(short)) or (UnitInParty and UnitInParty(short))
            if not inGroup then return end
        end
        local balance = ns.GetDKP(bidder)
        local ok
        if spec == "OFF" then
            ok = amount == a.offCost and balance >= amount
        elseif a.mode == "FIXED" then
            ok = amount == a.mainCost and balance >= amount
        else
            local cap = tonumber((RedBookDB.dkpRules or {}).bidCap) or balance
            ok = amount >= a.minBid and amount <= math.min(balance, cap)
        end
        if not ok or amount == 0 and spec ~= "OFF" then return end
        a.bids[bidder] = { amount = amount, spec = spec, submittedAt = GetTime and GetTime() or 0 }
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "TREASURE" then ns.bookFrame:RefreshPages() end
    end
end

function ns.SafeGetItemInfo(itemLink)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(itemLink)
    elseif GetItemInfo then
        return GetItemInfo(itemLink)
    end
end

function ns.SafeGetItemIcon(itemLink)
    if C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(itemLink)
    elseif GetItemIcon then
        return GetItemIcon(itemLink)
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ns.CalcItemDKP(itemLink)
    local _, _, q, _, _, _, _, _, equipLoc = ns.SafeGetItemInfo(itemLink)
    local base = (q == 5 and 50) or (q == 4 and 25) or 10
    if equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_2HWEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND"
    or equipLoc == "INVTYPE_WEAPONOFFHAND" or equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_TRINKET" then
        base = base + ((q and q >= 4) and 10 or 5)
    end
    return base
end

function ns.GetGroupChannel()
    if IsInRaid() then return "RAID"
    elseif IsInGroup() then return "PARTY"
    else return "GUILD" end
end

function ns.ShowBidPopup(host, itemLink, minBid, auctionMode, duration)
    ns.InitDB()
    local myName = ns.GetPlayerFullName()
    local myDKP = ns.GetDKP(myName)
    local rules = RedBookDB.dkpRules or {}
    auctionMode = auctionMode or rules.pricingMode or "BID_CAP"
    local mainCost = tonumber(rules.fixedItemCost) or tonumber(minBid) or 10
    local offCost = math.floor(mainCost * (tonumber(rules.offSpecPct) or 50) / 100 + 0.5)
    local bidCap = tonumber(rules.bidCap)
    local maxDKP = bidCap and math.min(myDKP, bidCap) or myDKP
    if not ns.auctionFrame then
        local f = CreateFrame("Frame", "RedBookBidFrame", UIParent, "BackdropTemplate")
        f:SetSize(340, 210); f:SetPoint("CENTER", 0, 120); f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.08, 0.08, 0.11, 0.98); f:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)

        local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetPoint("TOP", 0, -12); hdr:SetText("|cffe5b84bSilent DKP Loot Auction (Sealed)|r")

        local itemBtn = CreateFrame("Button", nil, f)
        itemBtn:SetSize(300, 32); itemBtn:SetPoint("TOP", 0, -34)
        local ic = itemBtn:CreateTexture(nil, "OVERLAY"); ic:SetSize(28, 28); ic:SetPoint("LEFT", 8, 0); f.ic = ic
        local itxt = itemBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal"); itxt:SetPoint("LEFT", ic, "RIGHT", 8, 0); f.itxt = itxt
        itemBtn:SetScript("OnEnter", function(self) if f.link then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(f.link); GameTooltip:Show() end end)
        itemBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

        local info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        info:SetPoint("TOP", 0, -72); f.info = info

        local subNote = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        subNote:SetPoint("TOP", 0, -90); subNote:SetText("Sealed Vickrey Auction: Winner pays 2nd-highest bid + 1")

        local timerLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        timerLbl:SetPoint("TOPRIGHT", -12, -14); f.timerLbl = timerLbl
        local acc = 0
        f:SetScript("OnUpdate", function(self, elapsed)
            acc = acc + elapsed
            if acc < 0.25 or not self.endsAt then return end
            acc = 0
            local left = self.endsAt - GetTime()
            if left <= 0 then
                self.endsAt = nil
                self.timerLbl:SetText("")
                self:Hide()
            else
                self.timerLbl:SetText(string.format("|cffffcc66%d:%02d|r", math.floor(left / 60), math.floor(left % 60)))
            end
        end)

        local chosen = 0
        local bidLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        bidLbl:SetPoint("TOP", 0, -112); f.bidLbl = bidLbl

        local function SetBid(val)
            chosen = math.max(f.minBid or 10, math.min(f.maxDKP or 0, val))
            bidLbl:SetText(string.format("|cffffffffYour Max Bid:|r |cff44ff88%d DKP|r", chosen))
        end
        f.SetBid = SetBid

        local minus = ns.MakeFlatBtn(f, 52, 22, "-5", "|cfff0e2c6"); minus:SetPoint("TOPLEFT", 24, -140)
        minus:SetScript("OnClick", function() SetBid(chosen - 5) end)
        local plus = ns.MakeFlatBtn(f, 52, 22, "+5", "|cfff0e2c6"); plus:SetPoint("LEFT", minus, "RIGHT", 8, 0)
        plus:SetScript("OnClick", function() SetBid(chosen + 5) end)
        local plus10 = ns.MakeFlatBtn(f, 58, 22, "+10", "|cfff0e2c6"); plus10:SetPoint("LEFT", plus, "RIGHT", 8, 0)
        plus10:SetScript("OnClick", function() SetBid(chosen + 10) end)
        local maxB = ns.MakeFlatBtn(f, 74, 22, "Max DKP", "|cff44ff88"); maxB:SetPoint("LEFT", plus10, "RIGHT", 8, 0)
        maxB:SetScript("OnClick", function() SetBid(f.maxDKP or 0) end)

        local function SubmitClaim(spec, amount)
            if amount <= 0 or amount > (f.maxDKP or 0) then
                print("|cffff7766[The Red Book]|r This claim exceeds your available/capped DKP.")
                return
            end
            local me = ns.GetPlayerFullName()
            if f.host == me and ns.activeAuction then
                ns.activeAuction.bids[me] = { amount = amount, spec = spec, submittedAt = GetTime and GetTime() or 0 }
                print("|cffe5b84b[The Red Book]|r " .. spec .. " claim recorded at " .. amount .. " DKP.")
            elseif C_ChatInfo and C_ChatInfo.SendAddonMessage then
                C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, string.format("BID|%s|%d|%s", me, amount, spec), "WHISPER", f.host)
                print("|cffe5b84b[The Red Book]|r Sent " .. spec .. " claim to " .. tostring(f.host) .. ".")
            end
            f:Hide()
        end
        local mainClaim = ns.MakeFlatBtn(f, 112, 24, "Main Spec", "|cff44dd88")
        mainClaim:SetPoint("BOTTOMLEFT", 12, 14)
        mainClaim:SetScript("OnClick", function()
            SubmitClaim("MAIN", f.mode == "FIXED" and f.mainCost or chosen)
        end)
        local offClaim = ns.MakeFlatBtn(f, 96, 24, "Off Spec", "|cffe5b84b")
        offClaim:SetPoint("LEFT", mainClaim, "RIGHT", 6, 0)
        offClaim:SetScript("OnClick", function() SubmitClaim("OFF", f.offCost) end)
        local pass = ns.MakeFlatBtn(f, 72, 24, "Pass", "|cffaaa38f")
        pass:SetPoint("BOTTOMRIGHT", -12, 14)
        pass:SetScript("OnClick", function() f:Hide() end)
        f.mainClaim, f.offClaim, f.pass = mainClaim, offClaim, pass
        f.bidControls = { minus, plus, plus10, maxB, bidLbl }
        ns.auctionFrame = f
    end

    local f = ns.auctionFrame
    f.host = host
    f.link = itemLink
    f.minBid = tonumber(minBid) or 10
    f.mode = auctionMode
    f.mainCost = mainCost
    f.offCost = offCost
    f.maxDKP = math.max(0, maxDKP)
    f.endsAt = (tonumber(duration) and duration > 0) and (GetTime() + duration) or nil
    if not f.endsAt then f.timerLbl:SetText("") end
    f.ic:SetTexture(ns.SafeGetItemIcon(itemLink))
    f.itxt:SetText(itemLink)
    f.info:SetText(string.format("|cffe5b84b%s|r  Main: %d DKP  Off spec: %d DKP  |cff44ff88Balance: %d  Cap: %d|r",
        auctionMode == "FIXED" and "Fixed price" or "Capped bids", f.mainCost, f.offCost, myDKP, f.maxDKP))
    local fixed = auctionMode == "FIXED"
    for _, control in ipairs(f.bidControls or {}) do control:SetShown(not fixed) end
    f.mainClaim:SetText(fixed and ("Main Spec - " .. f.mainCost) or "Main Spec Bid")
    f.offClaim:SetText("Off Spec - " .. f.offCost)
    f.SetBid(f.minBid)
    f:Show()
end
function ns.ShowStartAuctionWindow()
    if not ns.setupAuctionFrame then
        local f = CreateFrame("Frame", "RedBookStartAuctionFrame", UIParent, "BackdropTemplate")
        f:SetSize(330, 175); f:SetPoint("CENTER", 0, 120); f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.08, 0.08, 0.11, 0.98); f:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)

        local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetPoint("TOP", 0, -12); hdr:SetText("|cffe5b84bStart Silent DKP Auction|r")

        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOP", 0, -32); hint:SetText("Drag & drop an item from your bag onto the slot:")

        local slot = CreateFrame("Button", nil, f, "BackdropTemplate")
        slot:SetSize(44, 44); slot:SetPoint("TOP", 0, -54)
        slot:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        slot:SetBackdropColor(0.14, 0.14, 0.18, 1); slot:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)

        local ic = slot:CreateTexture(nil, "OVERLAY")
        ic:SetSize(38, 38); ic:SetPoint("CENTER"); ic:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")

        local itemLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        itemLbl:SetPoint("TOP", slot, "BOTTOM", 0, -8); itemLbl:SetText("|cff8e887e[Drop Item Here]|r")

        local function GrabCursorItem()
            local cType, _, cLink = GetCursorInfo()
            if cType == "item" and cLink then
                f.itemLink = cLink
                f.minBid = ns.CalcItemDKP(cLink)
                ic:SetTexture(ns.SafeGetItemIcon(cLink))
                itemLbl:SetText(string.format("%s  |cffe5b84b(%d DKP Min)|r", cLink, f.minBid))
                ClearCursor()
            end
        end
        slot:SetScript("OnReceiveDrag", GrabCursorItem)
        slot:SetScript("OnClick", GrabCursorItem)

        local openBtn = ns.MakeFlatBtn(f, 130, 24, "Open Bidding", "|cff44ff88")
        openBtn:SetPoint("BOTTOMLEFT", 24, 14)
        openBtn:SetScript("OnClick", function()
            if not f.itemLink then
                print("|cffe5b84b[The Red Book]|r Drag an item onto the slot first!")
                return
            end
            if not ns.StartAuction(f.itemLink) then return end
            f.itemLink = nil; ic:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); itemLbl:SetText("|cff8e887e[Drop Item Here]|r")
            f:Hide()
        end)

        local cancelBtn = ns.MakeFlatBtn(f, 110, 24, "Cancel", "|cffd8cfc0")
        cancelBtn:SetPoint("BOTTOMRIGHT", -24, 14)
        cancelBtn:SetScript("OnClick", function() f:Hide() end)
        ns.setupAuctionFrame = f
    end
    ns.setupAuctionFrame:Show()
end

local function ItemId(link)
    return tostring(link or ""):match("item:(%d+)")
end

local function FindCandidateIndex(slot, name)
    if not GetMasterLootCandidate then return nil end
    local want = ns.CleanName(name):lower()
    for i = 1, 40 do
        local ok, cand = pcall(GetMasterLootCandidate, slot, i)
        if ok and cand and ns.CleanName(cand):lower() == want then return i end
    end
    return nil
end

ns.pendingGives = ns.pendingGives or {}

-- Gives an item in the open loot window to a player (master looter only). Returns true when handed over.
local function TryGiveLoot(link, name, slotHint)
    if not (ns.lootOpen and GetNumLootItems and GetLootSlotLink and GiveMasterLoot) then return false end
    local want = ItemId(link)
    local order = {}
    if slotHint then order[1] = slotHint end
    for s = 1, (GetNumLootItems() or 0) do order[#order + 1] = s end
    for _, slot in ipairs(order) do
        local l = GetLootSlotLink(slot)
        if l and ItemId(l) == want then
            local idx = FindCandidateIndex(slot, name)
            if not idx then return false end
            return pcall(GiveMasterLoot, slot, idx)
        end
    end
    return false
end

function ns.GiveLootTo(link, name, slotHint)
    if TryGiveLoot(link, name, slotHint) then
        print("|cffe5b84b[The Red Book]|r Gave " .. link .. " to " .. name .. ".")
        return true
    end
    table.insert(ns.pendingGives, { link = link, name = name })
    print("|cffe5b84b[The Red Book]|r Could not hand " .. link .. " to " .. name
        .. " from the loot window (it is closed or they are out of range). Reopen the loot window and it will be given automatically.")
    return false
end

function ns.RunPendingGives()
    for i = #ns.pendingGives, 1, -1 do
        local g = ns.pendingGives[i]
        if TryGiveLoot(g.link, g.name) then
            print("|cffe5b84b[The Red Book]|r Gave " .. g.link .. " to " .. g.name .. ".")
            table.remove(ns.pendingGives, i)
        end
    end
end

local function AuctionPrice(a, order, i)
    local w = order[i]
    if w.spec == "OFF" then return tonumber(a.offCost) or 0 end
    if a.mode == "FIXED" then return tonumber(a.mainCost) or w.bid end
    local nextBid = order[i + 1] and order[i + 1].spec == "MAIN" and order[i + 1].bid
    return nextBid and math.min(w.bid, nextBid + 1) or a.minBid
end

function ns.StartAuction(link)
    ns.InitDB()
    local me = ns.GetPlayerFullName()
    if not tostring(link or ""):find("|Hitem:", 1, true) then
        print("|cffd9383a[The Red Book]|r That is not an item.")
        return false
    end
    if not (ns.DKPLedgerActive and ns.DKPLedgerActive()) then
        print("|cffd9383a[The Red Book]|r The DKP ledger has not been started (Treasure tab, officer button).")
        return false
    end
    if not ns.CanAuthorDKP(me, "WIN") then
        print("|cffd9383a[The Red Book]|r Only officers or the master looter can start an auction.")
        return false
    end
    if ns.activeAuction and not ns.activeAuction.closed then
        print("|cffd9383a[The Red Book]|r An auction is already running. Close or wait for it first.")
        return false
    end
    local rules = RedBookDB.dkpRules or {}
    local mode = rules.pricingMode == "FIXED" and "FIXED" or "BID_CAP"
    local minBid = ns.CalcItemDKP(link)
    local fixed = tonumber(rules.fixedItemCost) or minBid
    local secs = math.max(15, math.min(600, tonumber(RedBookDB.auctionSeconds) or 120))
    local a = {
        link = link, minBid = minBid, bids = {}, chan = ns.GetGroupChannel(), mode = mode, host = me,
        mainCost = fixed, offCost = math.floor(fixed * (tonumber(rules.offSpecPct) or 50) / 100 + 0.5),
        endsAt = GetTime() + secs,
    }
    ns.activeAuction = a
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, string.format("AUCTION_START|%s|%d|%s|%s^%d", ns.CleanName(me),
            minBid, (link:gsub("|", "~")), mode, secs), a.chan)
    end
    if IsInGuild() then
        SendChatMessage(string.format("[Red Book Auction] %s - sealed DKP bids close in %ds. Use the Red Book bid window.", link, secs), a.chan)
    end
    ns.ShowBidPopup(me, link, minBid, mode, secs)
    C_Timer.After(secs, function()
        if ns.activeAuction == a and not a.closed then ns.AwardActiveAuction() end
    end)
    if ns.RefreshLootPanel then ns.RefreshLootPanel() end
    if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
    return true
end

function ns.AwardActiveAuction()
    local a = ns.activeAuction
    if not a or a.closed then return end
    a.closed = true
    local mains, offs = {}, {}
    for bidder, offer in pairs(a.bids) do
        local candidate = { name = bidder, bid = tonumber(offer.amount) or 0, spec = offer.spec == "OFF" and "OFF" or "MAIN" }
        if candidate.spec == "OFF" then table.insert(offs, candidate) else table.insert(mains, candidate) end
    end
    local pool = #mains > 0 and mains or offs

    -- highest bid first; equal bids (and every off-spec or fixed-price claim) are settled by a recorded random roll
    local rolls = {}
    for _, c in ipairs(pool) do c.roll = math.random(1, 1000000); rolls[c.name] = c.roll end
    table.sort(pool, function(x, y)
        if a.mode ~= "FIXED" and x.spec == "MAIN" and x.bid ~= y.bid then return x.bid > y.bid end
        return x.roll > y.roll
    end)

    local cleanName = a.link:match("%[(.-)%]") or a.link
    local winner, price, tied
    for i, c in ipairs(pool) do
        local p = AuctionPrice(a, pool, i)
        if ns.GetDKP(c.name) >= p then
            winner, price = c, p
            tied = pool[i + 1] ~= nil and (a.mode == "FIXED" or c.spec == "OFF" or pool[i + 1].bid == c.bid)
            break
        end
    end
    if not winner then
        print("|cffe5b84b[The Red Book]|r Auction closed with no valid bids on " .. a.link .. ".")
        if a.chan and IsInGuild() then SendChatMessage("[Red Book Auction] No valid bids for " .. a.link .. ".", a.chan) end
        ns.activeAuction = nil
        if ns.RefreshLootPanel then ns.RefreshLootPanel() end
        if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
        return
    end

    if price > 0 then
        local reason = "Won " .. cleanName .. " (" .. winner.spec .. (tied and ", roll" or "") .. ")"
        if not ns.AdjustDKP(winner.name, -price, reason, true, false, a.link) then
            print("|cffd9383a[The Red Book]|r The DKP charge for " .. winner.name .. " was refused; the item was not awarded.")
            ns.activeAuction = nil
            if ns.RefreshLootPanel then ns.RefreshLootPanel() end
            return
        end
    end
    if a.chan and IsInGuild() then
        SendChatMessage(string.format("[Red Book Auction] %s won %s (%s) for %d DKP%s!", winner.name, a.link, winner.spec, price,
            tied and ", decided by roll" or ""), a.chan)
    end
    ns.activeAuction = nil
    ns.GiveLootTo(a.link, winner.name)
    if ns.RefreshLootPanel then ns.RefreshLootPanel() end
    if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
end

-- ---------------------------------------------------------------------------
-- Master-loot window: lists the corpse's items next to the loot frame, one Auction button each.
-- ---------------------------------------------------------------------------
local lootPanel
local LOOT_ROW_H = 30

local function MinLootQuality()
    return tonumber(RedBookDB and RedBookDB.lootMinQuality) or 3
end

local function EnsureLootPanel()
    if lootPanel then return lootPanel end
    local p = ns.MakeFlatBox(UIParent, 0.055, 0.060, 0.070, 0.98, 46 / 255, 50 / 255, 60 / 255, 1)
    p:SetWidth(300)
    p:SetFrameStrata("DIALOG")
    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.title:SetPoint("TOPLEFT", 10, -9)
    p.title:SetPoint("TOPRIGHT", -10, -9)
    p.title:SetJustifyH("LEFT")
    p.title:SetText("|cffe5b84bRed Book - Master Loot|r")
    p.rows = {}
    p:Hide()
    lootPanel = p
    return p
end

local function GetLootRow(p, i)
    local row = p.rows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, p)
    row:SetHeight(LOOT_ROW_H - 2)
    row:SetPoint("TOPLEFT", 6, -(28 + (i - 1) * LOOT_ROW_H))
    row:SetPoint("TOPRIGHT", -6, -(28 + (i - 1) * LOOT_ROW_H))
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("TOPLEFT", 0, -2)
    row.btn = ns.MakeFlatBtn(row, 76, 22, "Auction", "|cff44ff88")
    row.btn:SetPoint("TOPRIGHT", 0, -3)
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -5)
    row.label:SetPoint("TOPRIGHT", row.btn, "TOPLEFT", -6, 0)
    row.label:SetHeight(14)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    p.rows[i] = row
    return row
end

function ns.RefreshLootPanel()
    local p = EnsureLootPanel()
    local me = ns.CleanName(ns.GetPlayerFullName())
    if not (ns.lootOpen and GetNumLootItems and GetLootSlotLink and ns.MasterLooterName and ns.MasterLooterName() == me) then
        p:Hide()
        return
    end
    local shown = 0
    local running = ns.activeAuction and not ns.activeAuction.closed
    for slot = 1, (GetNumLootItems() or 0) do
        local link = GetLootSlotLink(slot)
        local isItem = not GetLootSlotType or GetLootSlotType(slot) == (LOOT_SLOT_ITEM or 1)
        if link and isItem then
            local quality = select(3, ns.SafeGetItemInfo(link))
            if not quality or quality >= MinLootQuality() then
                shown = shown + 1
                local row = GetLootRow(p, shown)
                local tex = GetLootSlotInfo and GetLootSlotInfo(slot)
                row.icon:SetTexture(tex or ns.SafeGetItemIcon(link))
                row.label:SetText(link)
                local this = running and ns.activeAuction.link == link
                row.btn:SetText(this and "Running" or "Auction")
                row.btn:SetScript("OnClick", function()
                    if running then
                        print("|cffd9383a[The Red Book]|r An auction is already running.")
                    else
                        ns.StartAuction(link)
                    end
                end)
                row:Show()
            end
        end
    end
    for i = shown + 1, #p.rows do p.rows[i]:Hide() end
    if shown == 0 then p:Hide(); return end
    p:SetHeight(34 + shown * LOOT_ROW_H)
    p:ClearAllPoints()
    if LootFrame and LootFrame:IsShown() then
        p:SetPoint("TOPLEFT", LootFrame, "TOPRIGHT", 6, 0)
    else
        p:SetPoint("CENTER", UIParent, "CENTER", 260, 0)
    end
    p:Show()
end

local lootEvents = CreateFrame("Frame")
for _, name in ipairs({ "LOOT_OPENED", "LOOT_READY", "LOOT_CLOSED", "LOOT_SLOT_CLEARED" }) do
    pcall(lootEvents.RegisterEvent, lootEvents, name)
end
lootEvents:SetScript("OnEvent", function(_, event)
    if event == "LOOT_CLOSED" then
        ns.lootOpen = false
        if lootPanel then lootPanel:Hide() end
        return
    end
    ns.lootOpen = true
    ns.RunPendingGives()
    ns.RefreshLootPanel()
end)

-- Read-only probe of the loot / master-loot API on this client. Writes RedBookDB.lootProbe; gives nothing to anyone.
function ns.ProbeLoot()
    ns.InitDB()
    local out = { stamp = time(), api = {}, calls = {} }
    local globals = { "GetLootMethod", "GetNumLootItems", "GetLootSlotInfo", "GetLootSlotLink", "GetMasterLootCandidate",
        "GiveMasterLoot", "LootSlotHasItem", "GetLootSlotType", "SetLootMethod", "GetLootThreshold", "IsMasterLooter",
        "GetLootRollItemInfo", "UnitIsGroupLeader" }
    for _, n in ipairs(globals) do out.api[n] = type(_G[n]) == "function" end
    local partyNames = { "GetLootMethod", "SetLootMethod", "GetLootThreshold", "GetLootSlotInfo", "GetNumLootItems",
        "GetMasterLootCandidate", "GiveMasterLoot", "LootSlotHasItem", "GetLootSlotLink" }
    out.hasPartyInfo = type(C_PartyInfo) == "table"
    out.hasLootAPI = type(C_Loot) == "table"
    if out.hasPartyInfo then
        for _, n in ipairs(partyNames) do out.api["C_PartyInfo." .. n] = type(C_PartyInfo[n]) == "function" end
    end
    if out.hasLootAPI then
        for k, v in pairs(C_Loot) do out.api["C_Loot." .. tostring(k)] = type(v) == "function" end
    end
    local function Try(label, fn, ...)
        if type(fn) ~= "function" then out.calls[label] = "missing"; return end
        local res = { pcall(fn, ...) }
        for i = 1, #res do res[i] = tostring(res[i]) end
        out.calls[label] = table.concat(res, ",")
    end
    Try("GetLootMethod", GetLootMethod)
    if out.hasPartyInfo then Try("C_PartyInfo.GetLootMethod", C_PartyInfo.GetLootMethod) end
    Try("GetLootThreshold", GetLootThreshold)
    Try("GetNumLootItems", GetNumLootItems)
    Try("IsInGroup", IsInGroup)
    out.calls.masterLooterName = tostring(ns.MasterLooterName and ns.MasterLooterName())
    RedBookDB.lootProbe = out
    print("|cffd9383a[The Red Book]|r Loot probe saved to RedBookDB.lootProbe (/reload, then read the file). Loot method: "
        .. tostring(out.calls.GetLootMethod))
end

SLASH_REDBOOKLOOTPROBE1 = "/rblootprobe"
SlashCmdList["REDBOOKLOOTPROBE"] = function()
    local ok, err = pcall(ns.ProbeLoot)
    if not ok then print("|cffd9383a[The Red Book]|r Loot probe failed: " .. tostring(err)) end
end
