local addonName, ns = ...

local function CleanText(text)
    return strtrim(tostring(text or "")):gsub("|", "-"):gsub("\n", " ")
end

local function MakeInput(parent, name, w, h)
    local eb = CreateFrame("EditBox", name, parent, "BackdropTemplate")
    eb:SetSize(w, h)
    eb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    eb:SetBackdropColor(0.13, 0.14, 0.17, 1)
    eb:SetBackdropBorderColor(ns.Palette and ns.Palette.border.r or 46 / 255,
        ns.Palette and ns.Palette.border.g or 50 / 255,
        ns.Palette and ns.Palette.border.b or 60 / 255, 1)
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetTextInsets(6, 6, 0, 0)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return eb
end

local function EnsureBankDB()
    ns.InitDB()
    RedBookDB.bankSnapshot = RedBookDB.bankSnapshot or {}
    RedBookDB.bankSnapshot.tabs = RedBookDB.bankSnapshot.tabs or {}
    RedBookDB.bankSnapshot.items = RedBookDB.bankSnapshot.items or {}
    RedBookDB.bankSnapshot.gold = tonumber(RedBookDB.bankSnapshot.gold) or tonumber(RedBookDB.bankGold) or 0
    RedBookDB.bankSnapshot.timestamp = tonumber(RedBookDB.bankSnapshot.timestamp) or 0
    RedBookDB.bankSnapshot.scanner = tostring(RedBookDB.bankSnapshot.scanner or "")
    RedBookDB.bankLog = RedBookDB.bankLog or {}
    RedBookDB.bankStash = RedBookDB.bankStash or {}
    RedBookDB.bankRequests = RedBookDB.bankRequests or {}
end

-- Guild bank money is in copper.
local function FormatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    local sign = copper < 0 and "-" or ""
    copper = math.abs(copper)
    return string.format("%s%d|cffffd700g|r %d|cffc0c0c0s|r %d|cffcc8844c|r", sign, math.floor(copper / 10000),
        math.floor(copper / 100) % 100, copper % 100)
end
ns.FormatBankMoney = FormatMoney

-- Sample data (/rbbank sample): lets the Bank be built and checked before the guild has an unlocked bank.
-- It never touches the real snapshot; a real bank scan switches it off.
local QUALITY_HEX = { [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000" }
local SAMPLE_TABS = { "Consumables", "Crafting", "Gear & Sets", "Raid Supplies", "Officer Stash" }
local SAMPLE_ITEMS = {
    { 1, 1, 13446, "Major Healing Potion", 1, 40 }, { 1, 2, 13444, "Major Mana Potion", 1, 36 },
    { 1, 3, 13510, "Flask of the Titans", 3, 6 }, { 1, 4, 13511, "Flask of Distilled Wisdom", 3, 4 },
    { 1, 5, 12662, "Demonic Rune", 1, 25 }, { 1, 6, 20520, "Dark Rune", 1, 30 },
    { 1, 7, 2581, "Heavy Linen Bandage", 1, 60 }, { 1, 8, 858, "Lesser Healing Potion", 1, 20 },
    { 1, 9, 3385, "Lesser Mana Potion", 1, 20 }, { 1, 10, 118, "Minor Healing Potion", 1, 15 },
    { 1, 11, 1251, "Linen Bandage", 1, 40 }, { 2, 7, 4241, "Wool Bag", 1, 4 },
    { 2, 1, 12360, "Arcanite Bar", 3, 22 }, { 2, 2, 14047, "Runecloth", 1, 200 },
    { 2, 3, 7909, "Aquamarine", 2, 12 }, { 2, 4, 12803, "Living Essence", 2, 18 },
    { 2, 5, 12808, "Essence of Undeath", 2, 9 }, { 2, 6, 12811, "Righteous Orb", 3, 3 },
    { 3, 1, 19019, "Thunderfury, Blessed Blade of the Windseeker", 5, 1 }, { 3, 2, 16795, "Arcanist Crown", 4, 1 },
    { 3, 3, 16921, "Halo of Transcendence", 4, 1 }, { 3, 4, 12939, "Dal'Rend's Tribal Guardian", 3, 1 },
    { 3, 5, 18816, "Perdition's Blade", 4, 1 }, { 3, 6, 13143, "Mark of the Dragon Lord", 3, 1 },
    { 4, 1, 21177, "Symbol of Kings", 1, 120 }, { 4, 2, 17020, "Arcane Powder", 1, 90 },
    { 4, 3, 17030, "Ankh", 1, 15 }, { 4, 4, 5565, "Infernal Stone", 1, 30 },
    { 4, 5, 16309, "Drakefire Amulet", 4, 1 }, { 5, 1, 13468, "Black Lotus", 3, 5 },
    { 5, 2, 18562, "Elementium Ore", 3, 7 }, { 5, 3, 17203, "Sulfuron Ingot", 3, 4 },
    { 5, 4, 12363, "Arcane Crystal", 3, 6 }, { 5, 5, 14344, "Large Brilliant Shard", 3, 8 },
}

local function BuildSample()
    local tabs, items = {}, {}
    for i, name in ipairs(SAMPLE_TABS) do tabs[i] = { name = name, canDeposit = true } end
    for _, s in ipairs(SAMPLE_ITEMS) do
        items[#items + 1] = { key = s[1] .. ":" .. s[2], tab = s[1], slot = s[2], itemId = s[3], name = s[4],
            quality = s[5], count = s[6], sample = true }
    end
    local t = time()
    local log = {
        { kind = "Deposit", text = "x40 Major Healing Potion placed in Consumables", ts = t - 600, scanner = "Sample" },
        { kind = "Withdrawal", text = "x2 Flask of the Titans removed from Raid Supplies", ts = t - 3600, scanner = "Sample" },
        { kind = "Request", text = "Pat requested x5 Major Mana Potion", ts = t - 7200, scanner = "Sample" },
        { kind = "Deposit", text = "x22 Arcanite Bar placed in Crafting", ts = t - 86400, scanner = "Sample" },
        { kind = "Gold move", text = "+25g 0s 0c", ts = t - 90000, scanner = "Sample" },
    }
    return { tabs = tabs, items = items, gold = 1534200, timestamp = t, scanner = "Sample data", sample = true }, log
end

local sampleSnapshot, sampleLog
function ns.GetBankSnapshot()
    EnsureBankDB()
    if RedBookDB.bankSample == true then
        if not sampleSnapshot then sampleSnapshot, sampleLog = BuildSample() end
        return sampleSnapshot, true
    end
    return RedBookDB.bankSnapshot, false
end

function ns.GetBankLog()
    local _, sample = ns.GetBankSnapshot()
    if sample then return sampleLog end
    return RedBookDB.bankLog
end

function ns.SetBankSample(on)
    EnsureBankDB()
    RedBookDB.bankSample = on and true or false
    sampleSnapshot, sampleLog = nil, nil
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "BANK" and ns.RefreshBankView then ns.RefreshBankView(ns.bookFrame) end
end

SLASH_REDBOOKBANK1 = "/rbbank"
SlashCmdList["REDBOOKBANK"] = function(msg)
    msg = strtrim(tostring(msg or "")):lower()
    if msg == "sample" then
        ns.SetBankSample(not (RedBookDB and RedBookDB.bankSample))
        print("|cffe5b84b[The Red Book]|r Bank sample data " .. (RedBookDB.bankSample and "ON" or "OFF") .. ".")
    else
        print("|cffe5b84b[The Red Book]|r /rbbank sample toggles sample data for the Bank tab (nothing is synced or saved as real bank data).")
    end
end

local function AddBankLog(kind, text)
    EnsureBankDB()
    local entry = { kind = kind, text = text, ts = time(), scanner = ns.GetPlayerFullName and ns.GetPlayerFullName() or UnitName("player") }
    table.insert(RedBookDB.bankLog, 1, entry)
    while #RedBookDB.bankLog > 100 do table.remove(RedBookDB.bankLog) end
end

local function SendBankDiff(action, name, qty, location)
    if not ns.QueueGuildSync then return end
    local cleanName = CleanText(name)
    local cleanLocation = tostring(location or "")
    ns.QueueGuildSync(string.format("BANK_ITEM|%s|%s|%d|%s", action, cleanName, tonumber(qty) or 1, cleanLocation))
end

local function SendGoldBalance(amount)
    if not ns.QueueGuildSync then return end
    ns.QueueGuildSync(string.format("BANK_GOLD|%d|||", tonumber(amount) or 0))
end

local function ItemKey(tabIndex, slot)
    return tostring(tabIndex) .. ":" .. tostring(slot)
end

local function FormatTimestamp(ts)
    if not ts or ts <= 0 then return "Never scanned" end
    return date("%b %d, %H:%M:%S", ts)
end

function ns.ScanGuildBank(force)
    EnsureBankDB()
    if not IsInGuild() then return false end

    local now = time()
    if not force and (tonumber(RedBookDB.bankSnapshot.timestamp) or 0) > 0 and now - (RedBookDB.bankSnapshot.timestamp or 0) < 2 then
        return false
    end

    local tabs = {}
    local items = {}
    local tabCount = 6
    if GetNumGuildBankTabs then tabCount = math.max(0, tonumber(GetNumGuildBankTabs()) or 0) end
    tabCount = math.min(6, tabCount)

    for tabIndex = 1, tabCount do
        local tabName, icon, isViewable, canDeposit = nil, nil, true, true
        if GetGuildBankTabInfo then
            tabName, icon, isViewable, canDeposit = GetGuildBankTabInfo(tabIndex)
        end
        if isViewable ~= false then
            tabs[tabIndex] = {
                name = CleanText(tabName ~= nil and tabName ~= "" and tabName or ("Tab " .. tabIndex)),
                icon = icon,
                canDeposit = canDeposit ~= false,
            }
            for slot = 1, 98 do
                local itemLink
                if GetGuildBankItemLink then itemLink = GetGuildBankItemLink(tabIndex, slot) end
                if itemLink then
                    local texture, itemCount = nil, 1
                    if GetGuildBankItemInfo then
                        texture, itemCount = GetGuildBankItemInfo(tabIndex, slot)
                    end
                    local name = GetItemInfo and select(1, GetItemInfo(itemLink)) or itemLink
                    if not name or name == "" then name = itemLink end
                    table.insert(items, {
                        key = ItemKey(tabIndex, slot),
                        tab = tabIndex,
                        slot = slot,
                        link = itemLink,
                        name = CleanText(name),
                        count = math.max(1, tonumber(itemCount) or 1),
                        texture = texture,
                    })
                end
            end
        end
    end

    local gold = tonumber(RedBookDB.bankSnapshot.gold) or tonumber(RedBookDB.bankGold) or 0
    if GetGuildBankMoney then gold = tonumber(GetGuildBankMoney()) or gold end

    local hadSnapshot = (tonumber(RedBookDB.bankSnapshot.timestamp) or 0) > 0
    local oldItems = hadSnapshot and (RedBookDB.bankSnapshot.items or {}) or {}
    local oldByKey = {}
    for _, item in ipairs(oldItems) do oldByKey[tostring(item.key or "")] = item end
    local newByKey = {}
    for _, item in ipairs(items) do newByKey[item.key] = item end

    if hadSnapshot then
        for key, item in pairs(oldByKey) do
            local newItem = newByKey[key]
            if not newItem or (tonumber(newItem.count) or 0) < (tonumber(item.count) or 0) then
                local qty = math.max(1, (tonumber(item.count) or 1) - (newItem and tonumber(newItem.count) or 0))
                local tabName = tabs[tonumber(item.tab)] and tabs[tonumber(item.tab)].name or ("Tab " .. tostring(item.tab))
                AddBankLog("Withdrawal", string.format("x%d %s removed from %s", qty, item.name or "Unknown item", tabName))
                SendBankDiff("REMOVE", item.name or "Unknown item", qty, key)
            end
        end
        for key, item in pairs(newByKey) do
            local oldItem = oldByKey[key]
            if not oldItem or (tonumber(item.count) or 0) > (tonumber(oldItem.count) or 0) then
                local qty = math.max(1, (tonumber(item.count) or 1) - (oldItem and tonumber(oldItem.count) or 0))
                local tabName = tabs[item.tab] and tabs[item.tab].name or ("Tab " .. tostring(item.tab))
                AddBankLog("Deposit", string.format("x%d %s placed in %s", qty, item.name or "Unknown item", tabName))
                SendBankDiff("ADD", item.name or "Unknown item", qty, key)
            end
        end
    end

    local oldGold = tonumber(RedBookDB.bankSnapshot.gold) or tonumber(RedBookDB.bankGold) or 0
    if hadSnapshot and gold ~= oldGold then
        local delta = gold - oldGold
        AddBankLog("Gold move", string.format("%s%s", delta >= 0 and "+" or "-", FormatMoney(math.abs(delta))))
        SendGoldBalance(gold)
    end

    RedBookDB.bankSnapshot = {
        tabs = tabs,
        items = items,
        gold = gold,
        timestamp = now,
        scanner = ns.GetPlayerFullName and ns.GetPlayerFullName() or UnitName("player"),
    }
    RedBookDB.bankGold = gold
    RedBookDB.bankSample = false
    sampleSnapshot, sampleLog = nil, nil

    if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "BANK" then ns.RefreshBankView(ns.bookFrame) end
    return true
end

local bankScanTimer
local function ScheduleGuildBankScan(force)
    if bankScanTimer then return end
    if C_Timer and C_Timer.After then
        bankScanTimer = true
        C_Timer.After(0.25, function()
            bankScanTimer = nil
            ns.ScanGuildBank(force)
        end)
    else
        ns.ScanGuildBank(force)
    end
end

function ns.OnBankSync(kind, sender, p1, p2, p3, p4)
    EnsureBankDB()
    if kind == "BANK_GOLD" then
        local amount = tonumber(p1)
        if amount then
            local oldGold = tonumber(RedBookDB.bankGold) or 0
            RedBookDB.bankGold = amount
            RedBookDB.bankSnapshot.gold = amount
            if amount ~= oldGold then
                local delta = amount - oldGold
                AddBankLog("Gold move", string.format("%s%s (synced)", delta >= 0 and "+" or "-", FormatMoney(math.abs(delta))))
            end
        end
    elseif kind == "BANK_ITEM" then
        local action = tostring(p1 or "")
        local name = CleanText(p2)
        local qty = tonumber(p3) or 1
        if name ~= "" and (action == "ADD" or action == "REMOVE") then
            local found
            for i, item in ipairs(RedBookDB.bankStash) do
                if tostring(item.name or ""):lower() == name:lower() then found = i; break end
            end
            if action == "ADD" then
                if found then RedBookDB.bankStash[found].qty = (tonumber(RedBookDB.bankStash[found].qty) or 0) + qty
                else table.insert(RedBookDB.bankStash, { name = name, qty = qty }) end
                AddBankLog("Deposit", string.format("Synced x%d %s", qty, name))
            else
                if found then
                    local remaining = (tonumber(RedBookDB.bankStash[found].qty) or 0) - qty
                    if remaining <= 0 then table.remove(RedBookDB.bankStash, found)
                    else RedBookDB.bankStash[found].qty = remaining end
                end
                AddBankLog("Withdrawal", string.format("Synced x%d %s", qty, name))
            end
        end
    elseif kind == "BANK_REQ" then
        local item = CleanText(p1)
        local qty = tonumber(p2) or 1
        local requester = CleanText(p3)
        if requester == "" then requester = ns.CleanName(sender) end
        local id = CleanText(p4)
        if id == "" then id = nil end
        if item ~= "" then
            local dup
            for _, r in ipairs(RedBookDB.bankRequests) do
                if (id and r.id == id) or (not id and r.name == requester and r.item == item and r.qty == qty) then dup = true break end
            end
            if not dup then
                table.insert(RedBookDB.bankRequests, 1, { id = id, name = requester, item = item, qty = qty, ts = date("%b %d, %H:%M") })
                while #RedBookDB.bankRequests > 40 do table.remove(RedBookDB.bankRequests) end
                AddBankLog("Request", string.format("%s requested x%d %s", requester, qty, item))
            end
        end
    elseif kind == "BANK_REQS" then
        -- status changes are accepted from officers only
        if ns.IsOfficerName and ns.IsOfficerName(sender) and (p2 == "Approved" or p2 == "Fulfilled" or p2 == "Denied" or p2 == "Pending") then
            for _, r in ipairs(RedBookDB.bankRequests) do
                if r.id and r.id == p1 and r.status ~= p2 then
                    r.status = p2 ~= "Pending" and p2 or nil
                    if r.name == (ns.GetPlayerFullName and ns.GetPlayerFullName()) and r.status then
                        print("|cffe5b84b[The Red Book]|r Your guild bank request for x" .. tostring(r.qty) .. " " .. tostring(r.item) .. " was " .. r.status:lower() .. ".")
                    end
                end
            end
        end
    end
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "BANK" then ns.RefreshBankView(ns.bookFrame) end
end

local function CreateBankInput(parent, name, w)
    local eb = MakeInput(parent, name, w, 24)
    eb:ClearFocus()
    return eb
end

local function FindOfficerName()
    if not GetNumGuildMembers or not GetGuildRosterInfo then return nil end
    for i = 1, GetNumGuildMembers() do
        local full, rankName, rankIndex = GetGuildRosterInfo(i)
        if full then
            local lower = tostring(rankName or ""):lower()
            if (tonumber(rankIndex) or 99) <= 1 or lower:find("officer") or lower:find("leader") then
                return ns.CleanName(full)
            end
        end
    end
    return nil
end

function ns.BuildBankView(f)
    EnsureBankDB()
    if f.bankPanel then
        f.bankPanel:Show()
        ns.RefreshBankView(f)
        return f.bankPanel
    end

    local p = ns.CreateCard(f, "Guild Bank", 0, 0)
    ns.ApplySubpanelGeometry(p, f)
    p:SetBackdropColor(0.055, 0.058, 0.070, 1)

    p.mainCard = ns.CreateCard(p, "Items", 0, 0)
    p.mainCard:SetPoint("TOPLEFT", 12, -10)
    p.mainCard:SetPoint("BOTTOMLEFT", 12, 12)
    p.rightCard = ns.CreateCard(p, "Guild Gold & Bank Log", 0, 0)
    p.rightCard:SetPoint("TOPRIGHT", -12, -10)
    p.rightCard:SetPoint("BOTTOMRIGHT", -12, 12)
    p:SetScript("OnSizeChanged", function(self)
        local gap = 12
        local leftW = math.floor((self:GetWidth() - 24 - gap) * 0.56)
        local rightW = self:GetWidth() - 24 - gap - leftW
        p.mainCard:ClearAllPoints()
        p.mainCard:SetPoint("TOPLEFT", 12, -10)
        p.mainCard:SetPoint("BOTTOMLEFT", 12, 12)
        p.mainCard:SetWidth(leftW)
        p.rightCard:ClearAllPoints()
        p.rightCard:SetPoint("TOPRIGHT", -12, -10)
        p.rightCard:SetPoint("BOTTOMRIGHT", -12, 12)
        p.rightCard:SetWidth(rightW)
        local mainInner = math.max(220, leftW - 28)
        local pillGap = 4
        local allWidth = 52
        local tabWidth = math.max(34, math.floor((mainInner - 8 - pillGap * 6 - allWidth) / 6))
        local pillX = 4
        for i = 0, 6 do
            local pill = p.tabPills and p.tabPills[i]
            if pill and p.tabHeader then
                local w = (i == 0) and allWidth or tabWidth
                pill:SetWidth(w)
                pill:ClearAllPoints()
                pill:SetPoint("TOPLEFT", p.tabHeader, "BOTTOMLEFT", pillX, -6)
                pillX = pillX + w + pillGap
            end
        end
        if p.tabHeader then p.tabHeader:SetWidth(mainInner) end
        if p.searchHeader then p.searchHeader:SetWidth(mainInner) end
        if p.itemHeader then p.itemHeader:SetWidth(mainInner) end
        if p.requestQueueHeader then p.requestQueueHeader:SetWidth(mainInner) end
        for _, row in ipairs(p.requestQueueRows or {}) do row:SetWidth(mainInner) end
        local rightInner = math.max(180, rightW - 28)
        if p.goldHeader then p.goldHeader:SetWidth(rightInner) end
        if p.logHeader then p.logHeader:SetWidth(rightInner) end
        for _, row in ipairs(p.logRows or {}) do row:SetWidth(rightInner - 20) end
    end)

    p.tabHeader = ns.CreateHeaderBar(p.mainCard, "Tabs", 0, 30)
    p.tabHeader:SetPoint("TOPLEFT", 14, -44)
    p.tabPills = {}
    local all = ns.CreatePillButton(p.mainCard, 60, 22, "All Tabs")
    all:SetPoint("TOPLEFT", p.tabHeader, "BOTTOMLEFT", 4, -6)
    p.tabPills[0] = all
    local x = 68
    for tabIndex = 1, 6 do
        local pill = ns.CreatePillButton(p.mainCard, 60, 22, "Tab " .. tabIndex)
        pill:SetPoint("TOPLEFT", p.tabHeader, "BOTTOMLEFT", x, -6)
        pill.tabIndex = tabIndex
        p.tabPills[tabIndex] = pill
        x = x + 66
    end
    p.activeTab = 0

    p.searchHeader = ns.CreateHeaderBar(p.mainCard, "Search & Snapshot", 0, 30)
    p.searchHeader:SetPoint("TOPLEFT", 14, -102)
    p.searchInput = CreateBankInput(p.mainCard, "RedBookBankItemSearch", 260)
    p.searchInput:SetPoint("TOPLEFT", p.searchHeader, "BOTTOMLEFT", 14, -2)
    p.searchInput:SetScript("OnTextChanged", function() ns.RefreshBankView(f) end)
    p.lastScanned = p.mainCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.lastScanned:SetPoint("TOPLEFT", p.searchInput, "TOPRIGHT", 10, 0)
    p.lastScanned:SetPoint("TOPRIGHT", p.searchHeader, "BOTTOMRIGHT", -14, -2)
    p.lastScanned:SetHeight(24)
    p.lastScanned:SetJustifyH("LEFT")
    p.lastScanned:SetJustifyV("TOP")
    p.lastScanned:SetWordWrap(true)
    p.lastScanned:SetMaxLines(2)

    p.itemHeader = ns.CreateHeaderBar(p.mainCard, "Item", 0, 28)
    p.itemHeader:SetPoint("TOPLEFT", 14, -158)
    p.sortMode = "SLOT"
    p.sortButton = ns.MakeFlatBtn(p.mainCard, 96, 20, "Sort: Slot", "|cffe5b84b")
    p.sortButton:SetPoint("TOPRIGHT", p.itemHeader, "TOPRIGHT", -6, -4)
    p.sortButton:SetScript("OnClick", function()
        local nextMode = { SLOT = "NAME", NAME = "COUNT", COUNT = "SLOT" }
        local labels = { SLOT = "Slot", NAME = "Name", COUNT = "Count" }
        p.sortMode = nextMode[p.sortMode] or "SLOT"
        p.sortButton:SetText("Sort: " .. labels[p.sortMode])
        ns.RefreshBankView(f)
    end)

    p.itemScroll = CreateFrame("ScrollFrame", nil, p.mainCard)
    p.itemScroll:SetPoint("TOPLEFT", p.itemHeader, "BOTTOMLEFT", 0, -4)
    p.itemScroll:SetPoint("BOTTOMRIGHT", p.mainCard, "BOTTOMRIGHT", -14, 12)
    p.itemScroll:EnableMouseWheel(true)
    p.itemScroll:SetClipsChildren(true)
    p.itemChild = CreateFrame("Frame", nil, p.itemScroll)
    p.itemChild:SetSize(1, 1)
    p.itemScroll:SetScrollChild(p.itemChild)
    ns.StyleScrollFrame(p.itemScroll)

    p.rows = {}
    p.itemEmpty = p.itemChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.itemEmpty:SetPoint("TOPLEFT", 8, -10)
    p.itemEmpty:SetPoint("TOPRIGHT", -8, -10)
    p.itemEmpty:SetJustifyH("LEFT")
    p.itemEmpty:SetJustifyV("TOP")
    p.itemEmpty:Hide()
    function p.GetRow(i)
        local row = p.rows[i]
        if row then return row end
        row = CreateFrame("Button", nil, p.itemChild, "BackdropTemplate")
        row:SetHeight(24)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * 24)
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        row:SetBackdropColor(i % 2 == 0 and 0.105 or 0.085, i % 2 == 0 and 0.108 or 0.088, i % 2 == 0 and 0.125 or 0.105, 1)
        row:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 0.6)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("TOPLEFT", 4, -2)
        row.location = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.location:SetPoint("TOPRIGHT", -6, -6)
        row.location:SetWidth(84)
        row.location:SetHeight(12)
        row.location:SetJustifyH("RIGHT")
        row.location:SetWordWrap(false)
        row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.count:SetPoint("TOPRIGHT", row.location, "TOPLEFT", -6, 0)
        row.count:SetWidth(46)
        row.count:SetHeight(12)
        row.count:SetJustifyH("RIGHT")
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -4)
        row.name:SetPoint("TOPRIGHT", row.count, "TOPLEFT", -6, 0)
        row.name:SetHeight(12)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row:SetScript("OnEnter", function(self)
            local link = self.itemLink or (self.itemId and ("item:" .. self.itemId))
            if link then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, link)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:Hide()
        p.rows[i] = row
        return row
    end

    p.goldHeader = ns.CreateHeaderBar(p.rightCard, "Guild Gold", 0, 30)
    p.goldHeader:SetPoint("TOPLEFT", 14, -44)
    p.goldValue = p.rightCard:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    p.goldValue:SetPoint("TOPLEFT", p.goldHeader, "BOTTOMLEFT", 14, -16)
    p.goldValue:SetText("0 gold")

    p.logHeader = ns.CreateHeaderBar(p.rightCard, "Recent Bank Log", 0, 30)
    p.logHeader:SetPoint("TOPLEFT", 14, -132)
    p.logSearchLabel = p.rightCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.logSearchLabel:SetPoint("TOPRIGHT", p.logHeader, "BOTTOMRIGHT", -174, -10)
    p.logSearchLabel:SetText("|cffaaa38fSearch:|r")
    p.logSearch = CreateBankInput(p.rightCard, "RedBookBankLogSearch", 150)
    p.logSearch:SetPoint("TOPRIGHT", p.logHeader, "BOTTOMRIGHT", -14, -6)
    p.logSearch:SetScript("OnTextChanged", function() ns.RefreshBankView(f) end)

    p.logRows = {}
    for i = 1, 8 do
        local row = p.rightCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row:SetPoint("TOPLEFT", 14, -192 - (i - 1) * 24)
        row:SetWidth(294)
        row:SetJustifyH("LEFT")
        row:Hide()
        p.logRows[i] = row
    end

    p.requestQueueHeader = ns.CreateHeaderBar(p.mainCard, "Guild Bank Item Requests", 0, 30)
    p.requestQueueHeader:SetPoint("TOPLEFT", 14, -44)
    p.requestQueueHeader:Hide()
    p.requestQueueRows = {}
    for i = 1, 10 do
        local row = ns.MakeFlatBox(p.mainCard, 0.070, 0.075, 0.090, 0.95, 0.22, 0.20, 0.17, 1)
        row:SetSize(0, 34)
        row:SetPoint("TOPLEFT", 14, -82 - (i - 1) * 36)
        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", 10, 0)
        row.label:SetWidth(360)
        row.label:SetJustifyH("LEFT")
        row.approve = ns.MakeFlatBtn(row, 70, 22, "Approve", "|cff44ff88")
        row.approve:SetPoint("RIGHT", -152, 0)
        row.fulfill = ns.MakeFlatBtn(row, 70, 22, "Fulfill", "|cffe5b84b")
        row.fulfill:SetPoint("RIGHT", -76, 0)
        row.deny = ns.MakeFlatBtn(row, 64, 22, "Deny", "|cffff7766")
        row.deny:SetPoint("RIGHT", -6, 0)
        row:Hide()
        p.requestQueueRows[i] = row
    end

    p.requestInput = CreateBankInput(p.rightCard, "RedBookBankRequestInput", 160)
    p.requestInput:SetPoint("BOTTOMLEFT", 14, 50)
    p.requestInput:SetMaxLetters(80)
    p.requestQty = CreateBankInput(p.rightCard, "RedBookBankRequestQty", 50)
    p.requestQty:SetPoint("LEFT", p.requestInput, "RIGHT", 6, 0)
    p.requestQty:SetText("1")
    p.requestQty:SetMaxLetters(4)
    p.requestButton = ns.CreatePillButton(p.rightCard, 96, 24, "Request Item")
    p.requestButton:SetPoint("LEFT", p.requestQty, "RIGHT", 6, 0)

    p.requestButton:SetScript("OnClick", function()
        if not IsInGuild or not IsInGuild() then
            print("|cffd9383a[The Red Book]|r Guild membership is required to request bank items.")
            return
        end
        local item = CleanText(p.requestInput:GetText())
        local qty = math.max(1, tonumber(p.requestQty:GetText()) or 1)
        if item == "" then return end
        local requester = ns.GetPlayerFullName and ns.GetPlayerFullName() or UnitName("player")
        local id = string.format("%d-%s-%d", time(), tostring(requester):gsub("%W", ""), math.random(100, 999))
        table.insert(RedBookDB.bankRequests, 1, { id = id, name = requester, item = item, qty = qty, ts = date("%b %d, %H:%M") })
        while #RedBookDB.bankRequests > 40 do table.remove(RedBookDB.bankRequests) end
        AddBankLog("Request", string.format("%s requested x%d %s", requester, qty, item))
        if ns.QueueGuildSync then ns.QueueGuildSync(string.format("BANK_REQ|%s|%d|%s|%s", item, qty, requester, id)) end

        local message = "[Red Book Bank Request] " .. requester .. " needs x" .. qty .. " " .. item
        local officer = FindOfficerName()
        if officer and SendChatMessage then
            SendChatMessage(message, "WHISPER", nil, officer)
        elseif ns.IsDKPOfficer and ns.IsDKPOfficer() and SendChatMessage then
            SendChatMessage(message, "OFFICER")
        elseif SendChatMessage then
            SendChatMessage(message, "GUILD")
        end
        p.requestInput:SetText("")
        p.requestQty:SetText("1")
        ns.RefreshBankView(f)
    end)

    p:SetScript("OnHide", function(self)
        for _, row in ipairs(self.rows or {}) do row:Hide() end
    end)
    f.bankPanel = p

    for tabIndex = 0, 6 do
        local pill = p.tabPills[tabIndex]
        pill:SetScript("OnClick", function()
            p.activeTab = tabIndex
            for i = 0, 6 do p.tabPills[i]:SetActive(i == tabIndex) end
            ns.RefreshBankView(f)
        end)
    end
    p.tabPills[0]:SetActive(true)

    if p:GetScript("OnSizeChanged") then p:GetScript("OnSizeChanged")(p) end
    ns.RefreshBankView(f)
    return p
end

function ns.RefreshBankView(f)
    EnsureBankDB()
    if not f then f = ns.bookFrame end
    if not f or not f.bankPanel then
        if f then ns.BuildBankView(f) end
        return
    end
    local p = f.bankPanel
    p:Show()
    local requestMode = ns.mainPage == "BANK" and ns.currentFilter == "BANK_REQUESTS"
    p.mainCard.title:SetText(requestMode and "|cffe5b84bGuild Bank Item Requests|r" or "|cffe5b84bItems|r")
    p.tabHeader:SetShown(not requestMode)
    p.searchHeader:SetShown(not requestMode)
    p.searchInput:SetShown(not requestMode)
    p.lastScanned:SetShown(not requestMode)
    p.itemHeader:SetShown(not requestMode)
    p.requestQueueHeader:SetShown(requestMode)
    for i = 0, 6 do
        if p.tabPills[i] then p.tabPills[i]:SetShown(not requestMode) end
    end
    p.itemScroll:SetShown(not requestMode)
    p.sortButton:SetShown(not requestMode)
    for _, row in ipairs(p.requestQueueRows or {}) do row:SetShown(false) end

    local snapshot, isSample = ns.GetBankSnapshot()
    p.lastScanned:SetText(isSample and "|cffffcc66Sample data|r |cff8e887e- no guild bank access yet. Nothing here is real or synced. /rbbank sample turns it off.|r"
        or ("|cff8e887eLast scanned:|r " .. FormatTimestamp(snapshot.timestamp)
        .. "\n|cff8e887eScanner:|r " .. (snapshot.scanner ~= "" and snapshot.scanner or "Unknown")))
    p.goldValue:SetText(FormatMoney(tonumber(snapshot.gold) or tonumber(RedBookDB.bankGold) or 0))

    for tabIndex = 1, 6 do
        p.tabPills[tabIndex]:SetShown(not requestMode)
        local tabInfo = snapshot.tabs and snapshot.tabs[tabIndex]
        p.tabPills[tabIndex].txt:SetText("|cffd4af37" .. (tabInfo and tabInfo.name:sub(1, 6) or ("Tab " .. tabIndex)) .. "|r")
    end

    local query = tostring(p.searchInput:GetText() or ""):lower()
    local visible, totalCount = {}, 0
    for _, item in ipairs(snapshot.items or {}) do
        if (p.activeTab == 0 or item.tab == p.activeTab)
            and (query == "" or tostring(item.name or ""):lower():find(query, 1, true)) then
            table.insert(visible, item)
            totalCount = totalCount + (tonumber(item.count) or 1)
        end
    end
    local mode = p.sortMode
    table.sort(visible, function(a, b)
        if mode == "NAME" then
            local an, bn = tostring(a.name or ""):lower(), tostring(b.name or ""):lower()
            if an ~= bn then return an < bn end
        elseif mode == "COUNT" then
            if (a.count or 0) ~= (b.count or 0) then return (a.count or 0) > (b.count or 0) end
        end
        if a.tab == b.tab then return (tonumber(a.slot) or 0) < (tonumber(b.slot) or 0) end
        return (tonumber(a.tab) or 0) < (tonumber(b.tab) or 0)
    end)

    p.itemHeader.title:SetText(string.format("|cffd4af37Item|r  |cff8e887e%d stacks, %d items|r", #visible, totalCount))
    p.itemChild:SetHeight(math.max(p.itemScroll:GetHeight() or 1, #visible * 24))
    for _, row in ipairs(p.rows) do row:Hide() end
    p.itemEmpty:SetShown(#visible == 0 and not requestMode)
    p.itemEmpty:SetText(isSample and "|cffaaa38fNo sample items match.|r"
        or (#(snapshot.items or {}) == 0 and "|cffaaa38fNo guild bank scan yet. Open the guild bank at the vault once and Red Book records its contents. Use /rbbank sample to preview this tab with sample data.|r"
        or "|cffaaa38fNo items match your search or tab.|r"))
    for i, item in ipairs(visible) do
        local row = p.GetRow(i)
        row.itemLink = item.link
        row.itemId = item.itemId
        local texture = item.texture
        if not texture and item.itemId then texture = ns.SafeGetItemIcon and ns.SafeGetItemIcon(item.itemId) end
        row.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.name:SetText(item.link or ("|c" .. (QUALITY_HEX[item.quality or 1] or "ffffffff") .. tostring(item.name) .. "|r"))
        row.count:SetText("x" .. (tonumber(item.count) or 1))
        local tabInfo = snapshot.tabs[item.tab]
        row.location:SetText(tabInfo and tabInfo.name or ("Tab " .. item.tab))
        row:Show()
    end
    if requestMode then for _, row in ipairs(p.rows) do row:Hide() end end

    local logQuery = tostring(p.logSearch:GetText() or ""):lower()
    local logEntries = {}
    for _, entry in ipairs(ns.GetBankLog() or {}) do
        local text = tostring(entry.kind or "") .. " " .. tostring(entry.text or "")
        if logQuery == "" or text:lower():find(logQuery, 1, true) then table.insert(logEntries, entry) end
    end
    for i = 1, 8 do
        local row = p.logRows[i]
        local entry = logEntries[i]
        if entry then
            local ts = entry.ts and date("%b %d, %H:%M", entry.ts) or ""
            local kindColor = "|cffe5b84b"
            if entry.kind == "Withdrawal" then kindColor = "|cffff8c78"
            elseif entry.kind == "Deposit" then kindColor = "|cff44ff88"
            elseif entry.kind == "Request" then kindColor = "|cff88aaff" end
            row:SetText(string.format("%s%s|r  |cffffffff%s|r  |cff8e887e%s|r", kindColor, entry.kind or "", entry.text or "", ts))
            row:Show()
        else
            row:Hide()
        end
    end

    p.requestButton:SetShown((not requestMode) and IsInGuild and IsInGuild())
    p.requestInput:SetShown((not requestMode) and IsInGuild and IsInGuild())
    p.requestQty:SetShown((not requestMode) and IsInGuild and IsInGuild())
    if requestMode then
        local officer = ns.IsDKPOfficer and ns.IsDKPOfficer()
        for i, req in ipairs(RedBookDB.bankRequests or {}) do
            if i > 10 then break end
            local row = p.requestQueueRows[i]
            if row then
                row.label:SetText(string.format("|cfff0e2c6%s|r requested x%d |cffe5b84b%s|r\n|cff888888%s|r %s",
                    req.name or "Unknown", tonumber(req.qty) or 1, req.item or "Unknown item", req.ts or "",
                    req.status == "Fulfilled" and "|cff44ff88Fulfilled|r" or req.status == "Approved" and "|cffe5b84bApproved|r"
                    or req.status == "Denied" and "|cffd9383aDenied|r" or "|cff8e887ePending|r"))
                row.approve:SetShown(officer)
                row.fulfill:SetShown(officer)
                row.deny:SetShown(officer)
                local function SetStatus(status)
                    req.status = status
                    AddBankLog("Request", string.format("%s: %s for %s", status, req.item or "item", req.name or "member"))
                    if req.id and ns.QueueGuildSync then ns.QueueGuildSync(string.format("BANK_REQS|%s|%s|", req.id, status)) end
                    ns.RefreshBankView(f)
                end
                row.approve:SetScript("OnClick", function() SetStatus("Approved") end)
                row.fulfill:SetScript("OnClick", function() SetStatus("Fulfilled") end)
                row.deny:SetScript("OnClick", function() SetStatus("Denied") end)
                row:Show()
            end
        end
    end
end

function ns.RenderBankTab(f)
    ns.BuildBankView(f)
end

function ns.HideBankPanels(f)
    if f and f.bankPanel then f.bankPanel:Hide() end
end

