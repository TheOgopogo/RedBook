local addonName, ns = ...
ns.SYNC_PREFIX = "REDBOOK_SYNC"
local DAY_SECONDS = 86400
local FOUNDING_WINDOW_DAYS = 14
ns.currentFilter = "HOME"
ns.mainPage = "CAMP_FIRE"
ns.selectedMember = nil
ns.selectedRosterMember = nil
ns.bookFrame = nil

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(ns.SYNC_PREFIX)
end

local guildSyncQueue, guildSyncBusy = {}, false
function ns.QueueGuildSync(payload)
    if not (IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    table.insert(guildSyncQueue, tostring(payload or ""))
    if guildSyncBusy then return true end
    guildSyncBusy = true
    local function sendNext()
        local nextPayload = table.remove(guildSyncQueue, 1)
        if not nextPayload then guildSyncBusy = false; return end
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, nextPayload, "GUILD")
        if #guildSyncQueue > 0 and C_Timer and C_Timer.After then
            C_Timer.After(0.20, sendNext)
        else
            guildSyncBusy = false
            if #guildSyncQueue > 0 then
                local pending = guildSyncQueue; guildSyncQueue = {}
                for _, queued in ipairs(pending) do C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, queued, "GUILD") end
            end
        end
    end
    sendNext()
    return true
end

function ns.CleanName(raw)
    local s = tostring(raw or "")
    s = s:match("^([^%-]+)") or s
    return strtrim(s)
end

function ns.GetPlayerFullName()
    -- This client returns the surname as the second value of UnitName ("Neos", "Trinity"); the guild roster shows both.
    local name, surname = UnitName("player")
    local first = ns.CleanName(name or "Hero")
    if IsInGuild() then
        for i = 1, GetNumGuildMembers() do
            local full = GetGuildRosterInfo(i)
            if full then
                local clean = ns.CleanName(full)
                if clean == first or clean:match("^([^%s]+)") == first then
                    return clean
                end
            end
        end
    end
    if type(surname) == "string" and surname ~= "" and not first:find("%s") then return first .. " " .. surname end
    return first
end
function ns.InitDB()
    RedBookDB = RedBookDB or {}
    RedBookCharDB = RedBookCharDB or {}
    RedBookDB.memberPresence = RedBookDB.memberPresence or {}
    RedBookDB.playerPresence = RedBookDB.playerPresence or "ONLINE"
    RedBookDB.entries = RedBookDB.entries or {}
    RedBookDB.bannerRequests = nil -- retired feature: the saved requests are dropped
    RedBookDB.notices = RedBookDB.notices or {}
    RedBookDB.rules = RedBookDB.rules or {}
    RedBookDB.pollHistory = RedBookDB.pollHistory or {}
    RedBookDB.calls = RedBookDB.calls or {}
    RedBookDB.callTemplates = RedBookDB.callTemplates or {}
    RedBookDB.troopFormat = RedBookDB.troopFormat or "5-Man"
    RedBookDB.troopSquad = RedBookDB.troopSquad or {}
    RedBookCharDB.alerts = RedBookCharDB.alerts or {
        popups = true,
        sound = true,
        quiet = true,
        categories = { ["Dungeon / Raid"] = true, ["World Boss"] = true, ["World PvP"] = true, ["Defend"] = true, ["Rally"] = true },
        preferredRole = "DPS"
    }
    RedBookDB.killedBosses = RedBookDB.killedBosses or {}
    RedBookDB.dkp = RedBookDB.dkp or {}
    RedBookDB.dkpStats = RedBookDB.dkpStats or {}
    RedBookDB.dkpAuditLog = RedBookDB.dkpAuditLog or {}
    RedBookDB.dkpRules = RedBookDB.dkpRules or {
        pricingMode = "BID_CAP",
        fixedItemCost = 25,
        bidCap = 50,
        weeklyDecayPct = 0,
        offSpecPct = 50
    }
    RedBookDB.crafters = RedBookDB.crafters or {}
    RedBookDB.chatHistory = RedBookDB.chatHistory or { general = {}, officers = {}, raid = {}, lfg = {}, bank = {} }
    RedBookDB.customChannels = RedBookDB.customChannels or {}
    if RedBookDB.chatSoundEnabled == nil then RedBookDB.chatSoundEnabled = true end
    RedBookDB.bankStash = RedBookDB.bankStash or {}
    RedBookDB.bankGold = tonumber(RedBookDB.bankGold) or 0
    RedBookDB.bankRequests = RedBookDB.bankRequests or {}
    RedBookDB.raidEvent = RedBookDB.raidEvent or nil
    RedBookDB.minimapAngle = tonumber(RedBookDB.minimapAngle) or 215
    RedBookDB.minimapX = tonumber(RedBookDB.minimapX) or nil
    RedBookDB.minimapY = tonumber(RedBookDB.minimapY) or nil
    RedBookDB.window = RedBookDB.window or {}
    RedBookDB.chatChannels = RedBookDB.chatChannels or {
        general = "Guild - General", officers = "Guild - Officers", raid = "Guild - Raid",
        lfg = "Guild - LFG", bank = "Guild - Bank"
    }
    if RedBookDB.announceGuild == nil then RedBookDB.announceGuild = false end
    if RedBookDB.autoWelcome == nil then RedBookDB.autoWelcome = false end
    if RedBookDB.hideZoneDiscoveries == nil then RedBookDB.hideZoneDiscoveries = false end
    if RedBookDB.hideSetupChecklist == nil then RedBookDB.hideSetupChecklist = false end
    RedBookDB.setupChecklist = RedBookDB.setupChecklist or {}
    if RedBookDB.minimapEnabled == nil then RedBookDB.minimapEnabled = true end
    if RedBookCharDB.customBanner == nil then RedBookCharDB.customBanner = "" end
    RedBookDB.foundingMembers = RedBookDB.foundingMembers or {}
    RedBookDB.accountChars = RedBookDB.accountChars or {}
    RedBookDB.alts = RedBookDB.alts or {}
    ns.chronicleHideZone = RedBookDB.hideZoneDiscoveries == true
    RedBookDB.chatChannels = RedBookDB.chatChannels or {
        general = "Guild - General",
        officers = "Guild - Officers",
        raid = "Guild - Raid",
        lfg = "Guild - LFG",
        bank = "Guild - Bank"
    }
end

function ns.NormalizePresence(presence)
    local value = tostring(presence or ""):upper()
    if value == "HIDDEN" or value == "BUSY" or value == "AFK" or value == "ONLINE" then
        return value
    end
    if value == "AWAY" or value == "DND" then
        return value == "DND" and "BUSY" or "AFK"
    end
    return "ONLINE"
end

function ns.GetMemberPresenceState(memberName, isWoWOnline, isWoWAFK, isWoWDND, isBNetAFK, isBNetDND)
    RedBookDB = RedBookDB or {}
    RedBookDB.memberPresence = RedBookDB.memberPresence or {}
    local clean = ns.CleanName(memberName)
    local presence = ns.NormalizePresence(RedBookDB.memberPresence[clean])
    if presence == "HIDDEN" or isWoWOnline == false then
        return "Offline", 0.48, 0.52, 0.56, 1
    end
    if isWoWDND or isBNetDND or presence == "BUSY" then
        return "Busy", 0.90, 0.30, 0.24, 1
    end
    if isWoWAFK or isBNetAFK or presence == "AFK" then
        return "AFK", 0.95, 0.65, 0.15, 1
    end
    if presence == "HIDDEN" or isWoWOnline == false then
        return "Offline", 0.48, 0.52, 0.56, 1
    end
    if isWoWOnline then return "Online", 0.22, 0.78, 0.42, 1 end
    return "Offline", 0.48, 0.52, 0.56, 1
end

function ns.BroadcastPresence(presence)
    presence = ns.NormalizePresence(presence)
    RedBookDB = RedBookDB or {}
    RedBookDB.playerPresence = presence
    RedBookDB.memberPresence = RedBookDB.memberPresence or {}
    RedBookDB.memberPresence[ns.CleanName(ns.GetPlayerFullName())] = presence
    if C_ChatInfo and C_ChatInfo.SendAddonMessage and IsInGuild and IsInGuild() then
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, "PRESENCE|" .. presence, "GUILD")
    end
    return presence
end

function ns.GetGuildRank()
    if not IsInGuild() then return "Adventurer", 99 end
    local name = ns.GetPlayerFullName()
    for i = 1, GetNumGuildMembers() do
        local full, rankName, rankIndex = GetGuildRosterInfo(i)
        if full and ns.CleanName(full) == name then
            return rankName or "Member", tonumber(rankIndex) or 99
        end
    end
    return "Member", 99
end

function ns.IsDKPOfficer()
    return ns.IsOfficer and ns.IsOfficer()
end

-- The guild's ranks are spelled Kahuna in game (older code here says Cahouna): compare rank names through this.
function ns.RankKey(name)
    return (tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("cahouna", "kahuna"))
end

function ns.IsOfficer()
    if not IsInGuild() then return true end
    local rankName, rankIndex = ns.GetGuildRank()
    local lower = ns.RankKey(rankName)
    if lower == "kahuna" or lower == "baby kahuna" then return false end
    if lower == "big kahuna" or lower == "little kahuna" then return true end
    if IsGuildLeader() or rankIndex <= 1 or (CanEditOfficerNote and CanEditOfficerNote()) then return true end
    return lower:find("officer") or lower:find("leader") or lower:find("dkp") or lower:find("raid")
end

function ns.IsDKPOfficerName(name)
    return ns.IsOfficerName and ns.IsOfficerName(name) or false
end

function ns.IsOfficerName(name)
    if not IsInGuild() or not name then return false end
    local wanted = ns.CleanName(name):lower()
    for i = 1, (GetNumGuildMembers() or 0) do
        local full, rankName, rankIndex = GetGuildRosterInfo(i)
        if full and ns.CleanName(full):lower() == wanted then
            local lower = ns.RankKey(rankName)
            if lower == "kahuna" or lower == "baby kahuna" then return false end
            if lower == "big kahuna" or lower == "little kahuna" then return true end
            return (tonumber(rankIndex) or 99) <= 1 or lower:find("officer") ~= nil
                or lower:find("leader") ~= nil or lower:find("dkp") ~= nil or lower:find("raid") ~= nil
        end
    end
    return false
end

function ns.GetGuildLabel()
    local gName = GetGuildInfo("player")
    return (gName and gName ~= "") and gName or "Solo Adventurer"
end

function ns.GetPopupText(dialog)
    local eb = (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox
    return strtrim((eb and eb:GetText()) or "")
end

function ns.RequestHistorySync()
    if IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage then
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, "SYNC_REQ", "GUILD")
        if ns.RequestDKPLedger then ns.RequestDKPLedger(true) end
        print("|cffe5b84b[The Red Book]|r Requested history & DKP sync from online officers...")
    end
end

local RECAP_ROWS, RECAP_ROW_H = 6, 46

local function RecapAge(stamp)
    local diff = time() - (tonumber(stamp) or 0)
    if diff < 90 then return "just now" end
    if diff < 3600 then return math.floor(diff / 60) .. "m ago" end
    if diff < 86400 then return math.floor(diff / 3600) .. "h ago" end
    return math.floor(diff / 86400) .. "d ago"
end

-- Turns the chronicle entries newer than lastSeen into display rows, newest first: zone discoveries are merged into one
-- "Explored" row per character, repeats are dropped, and the Hide Zone Discoveries setting is respected.
-- Returns the rows, how many updates there were, and how many of them came from other characters.
local function BuildRecapRows(lastSeen)
    local me = ns.CleanName(ns.GetPlayerFullName())
    local hideZone = RedBookDB.hideZoneDiscoveries == true
    local rows, explored, seen = {}, {}, {}
    local updates, fromOthers = 0, 0
    local function Count(who)
        updates = updates + 1
        if who ~= me then fromOthers = fromOthers + 1 end
    end
    for i = #RedBookDB.entries, 1, -1 do
        local entry = RedBookDB.entries[i]
        if entry and tonumber(entry.stamp or 0) > lastSeen then
            local who = ns.CleanName(entry.char or "")
            local cat, text = tostring(entry.cat or "Chronicle"), tostring(entry.text or "")
            if cat == "Discover" or text:match("^Discovered ") then
                if not hideZone then
                    local place = (text:gsub("^Discovered ", ""))
                    local row = explored[who]
                    if not row then
                        row = { cat = "Explored", who = who, stamp = entry.stamp, places = {}, placeSet = {} }
                        explored[who] = row
                        rows[#rows + 1] = row
                    end
                    if not row.placeSet[place] then
                        row.placeSet[place] = true
                        row.places[#row.places + 1] = place
                        Count(who)
                    end
                end
            else
                local key = who .. "|" .. cat .. "|" .. text
                if not seen[key] then
                    seen[key] = true
                    rows[#rows + 1] = { cat = cat, who = who, stamp = entry.stamp, text = text }
                    Count(who)
                end
            end
        end
    end
    return rows, updates, fromOthers, me
end

function ns.ShowLoginRecap()
    ns.InitDB()
    RedBookCharDB = RedBookCharDB or {}
    RedBookCharDB.lastSeenChronicle = RedBookCharDB.lastSeenChronicle or 0
    local rows, updates, fromOthers, me = BuildRecapRows(RedBookCharDB.lastSeenChronicle)
    if #rows == 0 then return end
    local shown = math.min(#rows, RECAP_ROWS)

    local modal = ns.loginRecap
    if not modal then
        modal = ns.MakeFlatBox(UIParent, ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1,
            ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        modal:SetPoint("CENTER")
        modal:SetFrameStrata("FULLSCREEN_DIALOG")
        modal:SetMovable(true)
        modal:EnableMouse(true)
        modal:RegisterForDrag("LeftButton")
        modal:SetScript("OnDragStart", modal.StartMoving)
        modal:SetScript("OnDragStop", modal.StopMovingOrSizing)

        modal.banner = modal:CreateTexture(nil, "ARTWORK")
        modal.banner:SetPoint("TOPLEFT", 1, -1)
        modal.banner:SetPoint("TOPRIGHT", -1, -1)
        modal.banner:SetHeight(86)
        modal.banner:SetTexture(ns.GetHeaderBannerPath())

        local bannerFrameWidth = 440
        local bannerFrameHeight = 86
        local frameAspect = bannerFrameWidth / bannerFrameHeight
        local assetAspect = 1024 / 256
        local topV, bottomV = 0, 1
        if frameAspect > assetAspect then
            local visibleV = assetAspect / frameAspect
            topV = (1 - visibleV) / 2
            bottomV = topV + visibleV
        elseif frameAspect < assetAspect then
            local visibleU = frameAspect / assetAspect
            local leftU = (1 - visibleU) / 2
            modal.banner:SetTexCoord(leftU, leftU + visibleU, topV, bottomV)
        end
        if topV ~= 0 or bottomV ~= 1 then
            modal.banner:SetTexCoord(0, 1, topV, bottomV)
        else
            modal.banner:SetTexCoord(0, 1, 0, 1)
        end

        modal.bannerShade = modal:CreateTexture(nil, "OVERLAY")
        modal.bannerShade:SetPoint("TOPLEFT", 1, -1)
        modal.bannerShade:SetHeight(86)
        modal.bannerShade:SetWidth(270)
        if modal.bannerShade.SetGradient and CreateColor then
            modal.bannerShade:SetGradient("HORIZONTAL", CreateColor(8 / 255, 9 / 255, 11 / 255, 0.92),
                CreateColor(8 / 255, 9 / 255, 11 / 255, 0.12))
        else
            modal.bannerShade:SetColorTexture(8 / 255, 9 / 255, 11 / 255, 0.72)
        end

        modal.bannerTitle = modal:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        modal.bannerTitle:SetPoint("TOPLEFT", 16, -24)
        modal.bannerTitle:SetFont("Fonts\\FRIZQT__.TTF", 15, "OUTLINE")
        modal.bannerTitle:SetText("|cffd4af37Since Your Last Login|r")

        modal.bannerSubtitle = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modal.bannerSubtitle:SetPoint("TOPLEFT", 16, -48)
        modal.bannerSubtitle:SetText("|cffaaa38fGuild & Character Recap|r")

        modal.bannerRule = modal:CreateTexture(nil, "OVERLAY")
        modal.bannerRule:SetPoint("TOPLEFT", 1, -86)
        modal.bannerRule:SetPoint("TOPRIGHT", -1, -86)
        modal.bannerRule:SetHeight(1)
        modal.bannerRule:SetColorTexture(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)

        modal.close = ns.MakeFlatBtn(modal, 22, 22, "X", "|cffd4af37")
        modal.close:SetPoint("TOPRIGHT", -8, -8)
        modal.close:SetScript("OnClick", function() modal:Hide() end)

        modal.scroll = CreateFrame("ScrollFrame", nil, modal)
        modal.scroll:SetPoint("TOPLEFT", 12, -98)
        modal.scroll:SetPoint("TOPRIGHT", -12, -98)
        modal.scroll:SetPoint("BOTTOMLEFT", 12, 50)
        modal.scroll:SetPoint("BOTTOMRIGHT", -12, 50)
        modal.child = CreateFrame("Frame", nil, modal.scroll)
        modal.child:SetWidth(1)
        modal.scroll:SetScrollChild(modal.child)
        modal.scroll:SetClipsChildren(true)
        modal.child:SetClipsChildren(true)
        ns.StyleScrollFrame(modal.scroll)

        modal.rows = {}
        for i = 1, RECAP_ROWS do
            local card = ns.MakeFlatBox(modal.child)
            card:SetHeight(RECAP_ROW_H - 4)
            card:SetPoint("TOPLEFT", 0, -((i - 1) * RECAP_ROW_H))
            card:SetPoint("TOPRIGHT", 0, -((i - 1) * RECAP_ROW_H))
            card:SetBackdropColor(ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 1)
            card:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)

            card.icon = card:CreateTexture(nil, "ARTWORK")
            card.icon:SetSize(24, 24)
            card.icon:SetPoint("LEFT", 8, 0)
            card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

            card.age = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            card.age:SetPoint("TOPRIGHT", -8, -6)
            card.age:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
            card.head = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            card.head:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 8, 3)
            card.head:SetPoint("TOPRIGHT", card.age, "TOPLEFT", -6, 0)
            card.head:SetJustifyH("LEFT"); card.head:SetWordWrap(false); card.head:SetMaxLines(1)
            card.head:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
            card.text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            card.text:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 8, -13)
            card.text:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -19)
            card.text:SetJustifyH("LEFT"); card.text:SetWordWrap(false); card.text:SetMaxLines(1)
            card.text:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
            modal.rows[i] = card
        end

        modal.open = ns.MakeFlatBtn(modal, 180, 26, "Open The Red Book", "|cffd4af37")
        modal.open:SetPoint("BOTTOMLEFT", 12, 12)
        modal.open.icon = modal.open:CreateTexture(nil, "ARTWORK")
        modal.open.icon:SetSize(18, 18)
        modal.open.icon:SetPoint("LEFT", 8, 0)
        modal.open.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
        modal.open.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        modal.open.txt:ClearAllPoints()
        modal.open.txt:SetPoint("LEFT", modal.open.icon, "RIGHT", 6, 0)
        modal.open.txt:SetPoint("RIGHT", -8, 0)
        modal.open.txt:SetJustifyH("CENTER")
        modal.open:SetScript("OnEnter", function(self)
            self:SetBackdropColor(0.18, 0.155, 0.095, 1)
            self:SetBackdropBorderColor(ns.Palette.goldHover.r, ns.Palette.goldHover.g, ns.Palette.goldHover.b, 1)
        end)
        modal.open:SetScript("OnLeave", function(self)
            self:SetBackdropColor(ns.Palette.elevated.r, ns.Palette.elevated.g, ns.Palette.elevated.b, 1)
            self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        end)
        modal.open:SetBackdropColor(ns.Palette.elevated.r, ns.Palette.elevated.g, ns.Palette.elevated.b, 1)
        modal.open:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        modal.open:SetScript("OnClick", function()
            modal:Hide()
            local f = ns.CreateBookUI()
            ns.AttachPageRenderer(f)
            ns.mainPage = "CAMP_FIRE"
            ns.currentFilter = "HOME"
            f:RefreshPages()
            f:Show()
        end)

        modal.dismiss = ns.MakeFlatBtn(modal, 72, 26, "Dismiss", "|cffaaa38f")
        modal.dismiss:SetPoint("BOTTOMRIGHT", -12, 12)
        modal.dismiss:SetScript("OnClick", function() modal:Hide() end)
        modal.more = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modal.more:SetPoint("LEFT", modal.open, "RIGHT", 10, 0)
        modal.more:SetPoint("RIGHT", modal.dismiss, "LEFT", -10, 0)
        modal.more:SetJustifyH("CENTER"); modal.more:SetWordWrap(false); modal.more:SetMaxLines(1)
        ns.loginRecap = modal
    end

    modal:SetSize(440, math.min(440, math.max(230, 148 + shown * RECAP_ROW_H)))
    modal.banner:SetTexture(ns.GetHeaderBannerPath())
    modal.bannerSubtitle:SetText("|cffaaa38f" .. updates .. (updates == 1 and " update" or " updates") .. " since you were last here"
        .. (fromOthers > 0 and (" - " .. fromOthers .. " from guildmates") or "") .. "|r")
    modal.more:SetText(#rows > shown and ("|cff8e887e+" .. (#rows - shown) .. " more in the book|r") or "")
    modal.child:SetWidth(math.max(1, modal.scroll:GetWidth() - 12))
    modal.child:SetHeight(math.max(RECAP_ROW_H, shown * RECAP_ROW_H))
    modal.scroll:SetVerticalScroll(0)
    if modal.scroll.redBookRefreshScrollbar then modal.scroll:redBookRefreshScrollbar() end

    for _, card in ipairs(modal.rows) do card:Hide() end
    for i = 1, shown do
        local row, card = rows[i], modal.rows[i]
        local lower = row.cat:lower()
        local iconPath = "Interface\\Icons\\INV_Misc_Note_01"
        if lower:find("explore", 1, true) or lower:find("discover", 1, true) then
            iconPath = "Interface\\Icons\\INV_Misc_Map_01"
        elseif lower:find("kill", 1, true) or lower:find("boss", 1, true) then
            iconPath = "Interface\\Icons\\INV_Misc_Head_Dragon_01"
        elseif lower:find("level", 1, true) then
            iconPath = "Interface\\Icons\\Spell_Holy_BlessedRecovery"
        elseif lower:find("dkp", 1, true) or lower:find("loot", 1, true) then
            iconPath = "Interface\\Icons\\INV_Misc_Coin_01"
        end
        card.icon:SetTexture(iconPath)
        local text = row.text
        if row.places then
            text = #row.places == 1 and row.places[1] or (#row.places .. " places: " .. table.concat(row.places, ", "))
        end
        card.head:SetText((row.who == me and "|cff88ddffYou|r" or "|cffffffff" .. row.who .. "|r") .. "  |cffd4af37" .. row.cat .. "|r")
        card.age:SetText("|cff8e887e" .. RecapAge(row.stamp) .. "|r")
        card.text:SetText("|cfff0e2c6" .. text .. "|r")
        card:Show()
    end
    modal:Show()
end

-- One-time officer popup to record the guild's founding date. Shown once per login
-- (see RedBook_Events.lua PLAYER_ENTERING_WORLD) while RedBookDB.guildFounding is unset.
function ns.ShowFoundingPopup()
    ns.InitDB()
    local modal = ns.foundingPopup
    if not modal then
        modal = _G.RedBookFoundingPopup or CreateFrame("Frame", "RedBookFoundingPopup", UIParent, "BackdropTemplate")
        modal:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1, tile = false })
        modal:SetBackdropColor(ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1)
        modal:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        modal:SetSize(360, 196)
        modal:SetPoint("CENTER")
        modal:SetMovable(true)
        modal:EnableMouse(true)
        modal:SetClampedToScreen(true)
        modal:RegisterForDrag("LeftButton")
        modal:SetScript("OnDragStart", modal.StartMoving)
        modal:SetScript("OnDragStop", modal.StopMovingOrSizing)
        ns.ConfigureInternalPopover(modal)
        if UISpecialFrames then
            local registered = false
            for _, frameName in ipairs(UISpecialFrames) do
                if frameName == "RedBookFoundingPopup" then registered = true; break end
            end
            if not registered then tinsert(UISpecialFrames, "RedBookFoundingPopup") end
        end

        modal.title = modal:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        modal.title:SetPoint("TOPLEFT", 14, -12)
        modal.title:SetPoint("TOPRIGHT", -34, -12)
        modal.title:SetJustifyH("LEFT")
        modal.title:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
        modal.title:SetText("|cffd4af37Record your guild's founding|r")

        modal.close = ns.MakeFlatBtn(modal, 22, 22, "X", "|cffd4af37")
        modal.close:SetPoint("TOPRIGHT", -8, -8)
        modal.close:SetScript("OnClick", function() modal:Hide() end)

        modal.subtitle = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modal.subtitle:SetPoint("TOPLEFT", 14, -36)
        modal.subtitle:SetPoint("TOPRIGHT", -14, -36)
        modal.subtitle:SetJustifyH("LEFT")
        modal.subtitle:SetWordWrap(true)
        modal.subtitle:SetText("|cffaaa38fSet the date the guild was founded. Members who join within 14 days of it are marked as founding members.|r")

        modal.dateRow = ns.MakeFlatBox(modal, ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 1,
            ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        modal.dateRow:SetPoint("TOPLEFT", 14, -84)
        modal.dateRow:SetPoint("TOPRIGHT", -14, -84)
        modal.dateRow:SetHeight(30)

        modal.dateText = modal.dateRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        modal.dateText:SetPoint("LEFT", 36, 0)
        modal.dateText:SetPoint("RIGHT", -36, 0)
        modal.dateText:SetJustifyH("CENTER")

        local function ShiftDay(delta)
            modal.pendingDate = modal.pendingDate + delta * DAY_SECONDS
            modal.dateText:SetText("|cfff0e2c6" .. ns.FormatFoundingDate(modal.pendingDate) .. "|r")
        end
        modal.prevDay = ns.MakeFlatBtn(modal.dateRow, 24, 24, "<", "|cffd4af37")
        modal.prevDay:SetPoint("LEFT", 4, 0)
        modal.prevDay:SetScript("OnClick", function() ShiftDay(-1) end)
        modal.nextDay = ns.MakeFlatBtn(modal.dateRow, 24, 24, ">", "|cffd4af37")
        modal.nextDay:SetPoint("RIGHT", -4, 0)
        modal.nextDay:SetScript("OnClick", function() ShiftDay(1) end)
        modal.ShiftDay = ShiftDay

        modal.later = ns.MakeFlatBtn(modal, 100, 26, "Later", "|cffaaa38f")
        modal.later:SetPoint("BOTTOMLEFT", 14, 14)
        modal.later:SetScript("OnClick", function() modal:Hide() end)

        modal.record = ns.MakeFlatBtn(modal, 170, 26, "Record Founding", "|cffd4af37")
        modal.record:SetPoint("BOTTOMRIGHT", -14, 14)
        modal.record:SetScript("OnClick", function()
            ns.SetGuildFounding(modal.pendingDate, ns.GetPlayerFullName(), true)
            modal:Hide()
        end)

        ns.foundingPopup = modal
    end

    modal.pendingDate = ns.DayStamp(RedBookDB.guildFounding and RedBookDB.guildFounding.date or time())
    modal.title:SetText(RedBookDB.guildFounding and "|cffd4af37Change your guild's founding date|r" or "|cffd4af37Record your guild's founding|r")
    modal.later.txt:SetText("|cffaaa38f" .. (RedBookDB.guildFounding and "Cancel" or "Later") .. "|r")
    modal.dateText:SetText("|cfff0e2c6" .. ns.FormatFoundingDate(modal.pendingDate) .. "|r")
    modal:Show()
end

ns.tourExtras = ns.tourExtras or {}
table.insert(ns.tourExtras, {
    name = "Founding date",
    open = function() ns.ShowFoundingPopup() end,
    frame = function() return ns.foundingPopup end,
})

-- One-time prompt (per character) to link this account's characters as alts of a main.
-- preview = true shows the layout with sample names and never writes data or syncs.
function ns.ShowAltsPopup(preview, sample)
    ns.InitDB()
    local me = ns.GetPlayerFullName()
    local others = sample or ns.GetOtherAccountChars()
    if #others == 0 then return end

    local modal = ns.altsPopup
    if not modal then
        modal = _G.RedBookAltsPopup or CreateFrame("Frame", "RedBookAltsPopup", UIParent, "BackdropTemplate")
        modal:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1, tile = false })
        modal:SetBackdropColor(ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1)
        modal:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        modal:SetSize(380, 226)
        modal:SetPoint("CENTER")
        modal:SetMovable(true)
        modal:EnableMouse(true)
        modal:SetClampedToScreen(true)
        modal:RegisterForDrag("LeftButton")
        modal:SetScript("OnDragStart", modal.StartMoving)
        modal:SetScript("OnDragStop", modal.StopMovingOrSizing)
        ns.ConfigureInternalPopover(modal)
        if UISpecialFrames then
            local registered = false
            for _, frameName in ipairs(UISpecialFrames) do
                if frameName == "RedBookAltsPopup" then registered = true; break end
            end
            if not registered then tinsert(UISpecialFrames, "RedBookAltsPopup") end
        end

        modal.title = modal:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        modal.title:SetPoint("TOPLEFT", 14, -12)
        modal.title:SetPoint("TOPRIGHT", -34, -12)
        modal.title:SetJustifyH("LEFT")
        modal.title:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
        modal.title:SetText("|cffd4af37Link your alts|r")

        modal.close = ns.MakeFlatBtn(modal, 22, 22, "X", "|cffd4af37")
        modal.close:SetPoint("TOPRIGHT", -8, -8)
        modal.close:SetScript("OnClick", function() modal:Hide() end)

        modal.body = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modal.body:SetPoint("TOPLEFT", 14, -36)
        modal.body:SetPoint("TOPRIGHT", -14, -36)
        modal.body:SetHeight(44)
        modal.body:SetJustifyH("LEFT")
        modal.body:SetJustifyV("TOP")
        modal.body:SetWordWrap(true)

        modal.mainLabel = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modal.mainLabel:SetPoint("TOPLEFT", 14, -88)
        modal.mainLabel:SetText("|cffaaa38fWhich character is your main?|r")

        modal.mainBtn = ns.MakeFlatBtn(modal, 100, 26, "", "|cfff0e2c6")
        modal.mainBtn:SetPoint("TOPLEFT", 14, -106)
        modal.mainBtn:SetPoint("TOPRIGHT", -14, -106)
        modal.mainBtn.txt:ClearAllPoints()
        modal.mainBtn.txt:SetPoint("LEFT", 10, 0)
        modal.mainBtn.txt:SetPoint("RIGHT", -24, 0)
        modal.mainBtn.txt:SetJustifyH("LEFT")
        modal.mainBtn.arrow = modal.mainBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modal.mainBtn.arrow:SetPoint("RIGHT", -8, 0)
        modal.mainBtn.arrow:SetText("|cffd4af37v|r")

        modal.list = ns.MakeFlatBox(modal, ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 1,
            ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        modal.list:SetPoint("TOPLEFT", modal.mainBtn, "BOTTOMLEFT", 0, -2)
        modal.list:SetPoint("TOPRIGHT", modal.mainBtn, "BOTTOMRIGHT", 0, -2)
        modal.list:SetFrameLevel(modal:GetFrameLevel() + 20)
        modal.list:Hide()
        modal.rows = {}
        modal:HookScript("OnHide", function() modal.list:Hide() end)
        modal.mainBtn:SetScript("OnClick", function() modal.list:SetShown(not modal.list:IsShown()) end)

        modal.hint = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modal.hint:SetPoint("TOPLEFT", 14, -142)
        modal.hint:SetPoint("TOPRIGHT", -14, -142)
        modal.hint:SetHeight(28)
        modal.hint:SetJustifyH("LEFT")
        modal.hint:SetJustifyV("TOP")
        modal.hint:SetWordWrap(true)
        modal.hint:SetText("|cff8e887eLinked alts are shown under their main in the guild Roster. Your guildmates running Red Book will see it too.|r")

        modal.dontAsk = ns.MakeFlatBtn(modal, 112, 26, "Don't ask again", "|cffaaa38f")
        modal.dontAsk:SetPoint("BOTTOMLEFT", 14, 14)
        modal.dontAsk:SetScript("OnClick", function()
            if not modal.preview then RedBookCharDB.altsDontAsk = true end
            modal:Hide()
        end)

        modal.linkAll = ns.MakeFlatBtn(modal, 96, 26, "Link all", "|cffd4af37")
        modal.linkAll:SetPoint("BOTTOMRIGHT", -14, 14)
        modal.linkAll:SetScript("OnClick", function()
            if not modal.preview then
                local members = { modal.me }
                for _, name in ipairs(modal.others) do members[#members + 1] = name end
                ns.LinkAlts(modal.main, members, true)
                print("|cffe5b84b[The Red Book]|r Linked " .. #modal.others .. " alt(s) to " .. modal.main .. ".")
            end
            modal:Hide()
        end)

        modal.notNow = ns.MakeFlatBtn(modal, 84, 26, "Not now", "|cffaaa38f")
        modal.notNow:SetPoint("RIGHT", modal.linkAll, "LEFT", -8, 0)
        modal.notNow:SetScript("OnClick", function() modal:Hide() end)

        ns.altsPopup = modal
    end

    modal.preview = preview and true or false
    modal.me = me
    modal.others = others
    if not modal.preview then RedBookCharDB.altsPromptedFor = #others end

    local names = { me }
    for _, name in ipairs(others) do names[#names + 1] = name end
    modal.body:SetText("|cfff0e2c6These characters are on your account:|r |cffd4af37" .. table.concat(others, ", ") .. "|r")

    -- Default the main to the highest-level character we know about.
    local bestLevel = UnitLevel("player") or 0
    modal.main = me
    for _, name in ipairs(others) do
        local info = RedBookDB.accountChars[name]
        if info and (tonumber(info.level) or 0) > bestLevel then
            bestLevel = tonumber(info.level) or 0
            modal.main = name
        end
    end
    local function SetMain(name)
        modal.main = name
        modal.mainBtn.txt:SetText("|cfff0e2c6" .. name .. "|r")
    end
    SetMain(modal.main)

    for _, row in ipairs(modal.rows) do row:Hide() end
    for i, name in ipairs(names) do
        local row = modal.rows[i]
        if not row then
            row = ns.MakeFlatBtn(modal.list, 100, 22, "", "|cfff0e2c6")
            row.txt:ClearAllPoints()
            row.txt:SetPoint("LEFT", 10, 0)
            row.txt:SetPoint("RIGHT", -10, 0)
            row.txt:SetJustifyH("LEFT")
            modal.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", modal.list, "TOPLEFT", 1, -1 - (i - 1) * 22)
        row:SetPoint("TOPRIGHT", modal.list, "TOPRIGHT", -1, -1 - (i - 1) * 22)
        row.txt:SetText("|cfff0e2c6" .. name .. "|r")
        row:SetScript("OnClick", function()
            SetMain(name)
            modal.list:Hide()
        end)
        row:Show()
    end
    modal.list:SetHeight(#names * 22 + 2)
    modal.list:Hide()
    modal:Show()
end

table.insert(ns.tourExtras, {
    name = "Link alts (preview)",
    open = function() ns.ShowAltsPopup(true, { "Altone", "Alttwo", "Altthree" }) end,
    frame = function() return ns.altsPopup end,
})

SLASH_REDBOOKALTS1 = "/rbalts"
SlashCmdList["REDBOOKALTS"] = function()
    local sample = #ns.GetOtherAccountChars() == 0 and { "Altone", "Alttwo" } or nil
    ns.ShowAltsPopup(true, sample)
end

-- True the first time this character enters a place (zone discoveries used to be logged on every zone change, so the same
-- place filled the chronicle). The seen list starts from the "Discovered ..." entries already saved for this character.
function ns.IsNewDiscovery(place)
    ns.InitDB()
    RedBookCharDB = RedBookCharDB or {}
    if not RedBookCharDB.discovered then
        local me = ns.CleanName(ns.GetPlayerFullName())
        RedBookCharDB.discovered = {}
        for _, entry in ipairs(RedBookDB.entries) do
            if entry and entry.char == me and tostring(entry.text or ""):match("^Discovered ") then
                RedBookCharDB.discovered[(tostring(entry.text):gsub("^Discovered ", ""))] = true
            end
        end
    end
    if RedBookCharDB.discovered[place] then return false end
    RedBookCharDB.discovered[place] = true
    return true
end

function ns.AddEntry(cat, text, shareInGuild, syncToGuild, ownerChar, customLvl)
    ns.InitDB()
    local target = ns.CleanName(ownerChar or ns.GetPlayerFullName())
    local lvl = customLvl or tostring(UnitLevel("player") or "?")
    local ts = date("%b %d, %H:%M")
    for i = #RedBookDB.entries, math.max(1, #RedBookDB.entries - 12), -1 do
        local prev = RedBookDB.entries[i]
        if prev and prev.ts == ts and prev.char == target and prev.text == text then return end
    end
    table.insert(RedBookDB.entries, { ts = ts, stamp = time(), char = target, lvl = lvl, cat = cat, text = text })
    print("|cffe5b84b[The Red Book]|r Saved for " .. target .. ": " .. text)
    if shareInGuild and RedBookDB.announceGuild and IsInGuild() then
        SendChatMessage("[Red Book] " .. target .. " - " .. text, "GUILD")
    end
    if syncToGuild and IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage then
        local payload = string.format("ENTRY|%s|%s|%s|%s", target, lvl, cat, text:gsub("|", "-"))
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, payload, "GUILD")
    end
    if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
end

function ns.DayStamp(ts)
    local t = date("*t", ts or time())
    t.hour, t.min, t.sec = 0, 0, 0
    return time(t)
end

function ns.FormatFoundingDate(ts)
    return date("%B %d, %Y", tonumber(ts) or time())
end

function ns.IsFoundingMember(name)
    ns.InitDB()
    return RedBookDB.foundingMembers[ns.CleanName(name)] == true
end

-- Rebuilds RedBookDB.foundingMembers from the recorded founding date, the officer who
-- recorded it, and any "joined the guild" chronicle entries within the founding window.
function ns.RecomputeFoundingMembers()
    ns.InitDB()
    local founding = RedBookDB.guildFounding
    if not founding or not founding.date then return end
    RedBookDB.foundingMembers = {}
    local windowEnd = founding.date + FOUNDING_WINDOW_DAYS * DAY_SECONDS
    if founding.recordedBy and founding.recordedBy ~= "" then
        RedBookDB.foundingMembers[ns.CleanName(founding.recordedBy)] = true
    end
    for _, entry in ipairs(RedBookDB.entries or {}) do
        if entry and entry.cat == "Guild Roster" and type(entry.text) == "string" then
            local joinedName = entry.text:match("^(.-) joined ")
            local stamp = tonumber(entry.stamp)
            if joinedName and stamp and stamp >= founding.date and stamp <= windowEnd then
                RedBookDB.foundingMembers[ns.CleanName(joinedName)] = true
            end
        end
    end
end

-- Checks a freshly logged guild-join against the recorded founding window and marks the
-- joining member as a founding member if they joined within FOUNDING_WINDOW_DAYS of it.
function ns.CheckFoundingJoin(name, joinStamp)
    ns.InitDB()
    local founding = RedBookDB.guildFounding
    if not founding or not founding.date then return end
    joinStamp = tonumber(joinStamp) or time()
    if joinStamp >= founding.date and joinStamp <= founding.date + FOUNDING_WINDOW_DAYS * DAY_SECONDS then
        RedBookDB.foundingMembers[ns.CleanName(name)] = true
    end
end

function ns.SetGuildFounding(dayStamp, recordedBy, broadcast)
    ns.InitDB()
    dayStamp = ns.DayStamp(dayStamp)
    recordedBy = ns.CleanName(recordedBy or ns.GetPlayerFullName())
    RedBookDB.guildFounding = { date = dayStamp, recordedBy = recordedBy, stamp = time() }
    ns.RecomputeFoundingMembers()
    if broadcast then
        ns.QueueGuildSync(string.format("FOUNDING|%d|%s", dayStamp, recordedBy))
    end
    if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
end

function ns.OnFoundingSync(sender, dayStamp, recordedBy)
    if not ns.IsOfficerName(sender) then return end
    dayStamp = tonumber(dayStamp)
    if not dayStamp then return end
    ns.InitDB()
    RedBookDB.guildFounding = { date = ns.DayStamp(dayStamp), recordedBy = ns.CleanName(recordedBy or sender), stamp = time() }
    ns.RecomputeFoundingMembers()
    if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
end

-- Characters on this WoW account that have run Red Book (RedBookDB is account-wide).
function ns.RegisterAccountChar()
    ns.InitDB()
    local name = ns.GetPlayerFullName()
    if name == "" then return end
    -- Earlier logins may have stored the short unit name before the roster was loaded.
    local short = ns.CleanName(UnitName("player") or "")
    if short ~= name then RedBookDB.accountChars[short] = nil end
    local _, classFile = UnitClass("player")
    RedBookDB.accountChars[name] = {
        class = classFile, level = UnitLevel("player") or 0, seen = time(),
        guild = GetGuildInfo("player") or "",
    }
end

-- Other characters that have run Red Book on this account and share this character's
-- guild; only those can appear in this guild's Roster.
function ns.GetOtherAccountChars()
    ns.InitDB()
    local me = ns.GetPlayerFullName()
    local guild = GetGuildInfo("player") or ""
    local list = {}
    for name, info in pairs(RedBookDB.accountChars) do
        if name ~= me and guild ~= "" and type(info) == "table" and info.guild == guild then
            list[#list + 1] = name
        end
    end
    table.sort(list)
    return list
end

function ns.GetAltsOf(name)
    ns.InitDB()
    return RedBookDB.alts[ns.CleanName(name)]
end

function ns.GetMainOf(name)
    ns.InitDB()
    local clean = ns.CleanName(name)
    for main, list in pairs(RedBookDB.alts) do
        for _, alt in ipairs(list) do
            if alt == clean then return main end
        end
    end
    return nil
end

function ns.ShouldPromptAlts()
    ns.InitDB()
    if RedBookCharDB.altsDontAsk or not IsInGuild() then return false end
    return (tonumber(RedBookCharDB.altsPromptedFor) or 0) < #ns.GetOtherAccountChars()
end

-- Records main -> alts. A character belongs to a single main, so any earlier link that
-- involves these names is replaced.
function ns.LinkAlts(main, members, broadcast)
    ns.InitDB()
    main = ns.CleanName(main)
    if main == "" then return end
    local alts, used = {}, { [main] = true }
    for _, raw in ipairs(members or {}) do
        local name = ns.CleanName(raw)
        if name ~= "" and not used[name] and not name:find("[|,]") then
            used[name] = true
            alts[#alts + 1] = name
        end
    end
    table.sort(alts)
    for otherMain, list in pairs(RedBookDB.alts) do
        if otherMain ~= main then
            if used[otherMain] then
                RedBookDB.alts[otherMain] = nil
            else
                for i = #list, 1, -1 do
                    if used[list[i]] then table.remove(list, i) end
                end
                if #list == 0 then RedBookDB.alts[otherMain] = nil end
            end
        end
    end
    RedBookDB.alts[main] = #alts > 0 and alts or nil
    if ns.RecomputeDKP then ns.RecomputeDKP() end
    if broadcast and #alts > 0 then
        ns.QueueGuildSync("ALTS|" .. main .. "|" .. table.concat(alts, ","))
    end
    if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
end

-- Only a character named in the link may announce it, so nobody can attach alts to others.
function ns.OnAltsSync(sender, main, list)
    main = ns.CleanName(main)
    local from = ns.CleanName(sender)
    if main == "" then return end
    local names, owned = {}, (from == main)
    for name in tostring(list or ""):gmatch("[^,]+") do
        name = ns.CleanName(name)
        if name == from then owned = true end
        if #names < 15 then names[#names + 1] = name end
    end
    if owned then ns.LinkAlts(main, names, false) end
end

local function CleanSyncField(value)
    return tostring(value or ""):gsub("|", "/"):gsub("\n", " "):gsub("\r", " ")
end

function ns.SetDKPRules(values, broadcast)
    ns.InitDB()
    if not ns.IsDKPOfficer() then return false end
    values = values or {}
    local old = RedBookDB.dkpRules
    local mode = values.pricingMode == "FIXED" and "FIXED" or "BID_CAP"
    local rules = {
        pricingMode = mode,
        fixedItemCost = math.max(0, math.min(100000, math.floor(tonumber(values.fixedItemCost) or old.fixedItemCost or 25))),
        bidCap = math.max(1, math.min(100000, math.floor(tonumber(values.bidCap) or old.bidCap or 50))),
        weeklyDecayPct = math.max(0, math.min(90, tonumber(values.weeklyDecayPct) or old.weeklyDecayPct or 0)),
        offSpecPct = math.max(0, math.min(100, tonumber(values.offSpecPct) or old.offSpecPct or 50))
    }
    RedBookDB.dkpRules = rules
    ns.AddEntry("DKP Rules", string.format("Loot mode %s, fixed %d, bid cap %d, weekly decay %.1f%%, off-spec %.1f%%", rules.pricingMode, rules.fixedItemCost, rules.bidCap, rules.weeklyDecayPct, rules.offSpecPct), false, false)
    if broadcast then ns.BroadcastDKPRules() end
    return true
end

function ns.BroadcastDKPRules()
    ns.InitDB()
    local rules = RedBookDB.dkpRules
    return ns.QueueGuildSync(string.format("DKP_RULES|%s|%d|%d|%.1f|%.1f|%s", rules.pricingMode, rules.fixedItemCost, rules.bidCap, rules.weeklyDecayPct, rules.offSpecPct, CleanSyncField(ns.GetPlayerFullName())))
end

function ns.OnDKPRulesSync(msg, sender)
    ns.InitDB()
    if not ns.IsDKPOfficerName(sender) then return end
    local kind, mode, fixed, cap, decay, offspec, officer = strsplit("|", tostring(msg or ""), 7)
    if kind ~= "DKP_RULES" or not tonumber(fixed) or not tonumber(cap) then return end
    RedBookDB.dkpRules = {
        pricingMode = mode == "FIXED" and "FIXED" or "BID_CAP",
        fixedItemCost = math.max(0, tonumber(fixed) or 25),
        bidCap = math.max(1, tonumber(cap) or 50),
        weeklyDecayPct = math.max(0, math.min(90, tonumber(decay) or 0)),
        offSpecPct = math.max(0, math.min(100, tonumber(offspec) or 50)),
        updatedBy = ns.CleanName(officer or sender)
    }
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "TREASURE" then ns.bookFrame:RefreshPages() end
end

function ns.AwardGroupDKP(delta, reason, countAsRaid)
    ns.InitDB()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    if n == 0 then ns.AdjustDKP(ns.GetPlayerFullName(), delta, reason, true, countAsRaid); return end
    local prefix = IsInRaid() and "raid" or "party"
    local count = 0
    for i = 1, n do
        local u = (prefix == "party" and i == n) and "player" or (prefix .. i)
        local name = (u == "player") and ns.GetPlayerFullName() or UnitName(u)
        if name and name ~= "Unknown" then ns.AdjustDKP(name, delta, reason, true, countAsRaid); count = count + 1 end
    end
    print(string.format("|cffe5b84b[The Red Book]|r Awarded %+d DKP to %d group members.", delta, count))
end

function ns.ApplyDKPDecay(pct)
    ns.InitDB()
    if not ns.IsDKPOfficer() then return 0, 0 end
    local pctValue = tonumber(pct) or tonumber(RedBookDB.dkpRules.weeklyDecayPct) or 0
    local rate = math.max(0, math.min(90, pctValue)) / 100
    if rate <= 0 then return 0, 0 end
    local changed, totalLoss = 0, 0
    local names = {}
    for name, bal in pairs(RedBookDB.dkp) do
        if (tonumber(bal) or 0) > 0 and not ns.GetMainOf(name) then names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local cur = tonumber(RedBookDB.dkp[name]) or 0
        local loss = math.floor(cur * rate + 0.5)
        if loss > 0 and ns.AdjustDKP(name, -loss, string.format("Weekly Decay %.1f%%", pctValue), false, false, nil, true) then
            changed = changed + 1
            totalLoss = totalLoss + loss
        end
    end
    if changed > 0 then
        ns.AddEntry("DKP Decay", string.format("Weekly decay %.1f%% applied to %d members; %d DKP removed in total.", pctValue, changed, totalLoss), true, true)
    end
    return changed, totalLoss
end

