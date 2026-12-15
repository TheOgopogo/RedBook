local addonName, ns = ...

-- Hearth > Troop Deployment is a small tree: "Raid Setup" (the existing squad tool and Calls to Arms)
-- and "Group Finder" (a guild-wide board where people post that they need members or a group).

local NAV_HEIGHT, NAV_INSET = 34, 44
local FINDER_TTL = 3600
local COMPOSER_W = 300

local NAV = {
    { key = "SETUP", label = "Raid Setup", icon = "Interface\\Icons\\Achievement_Boss_KelThuzad_01" },
    { key = "FINDER", label = "Group Finder", icon = "Interface\\Icons\\INV_Misc_GroupLooking" },
    { key = "CALLS", label = "Calls to Arms", icon = "Interface\\Icons\\INV_Misc_Horn_02" },
}
local KINDS = {
    { key = "DUNGEON", label = "Dungeon", color = "ff55bbff", icon = "Interface\\Icons\\INV_Misc_Key_01" },
    { key = "RAID", label = "Raid", color = "ffff8040", icon = "Interface\\Icons\\Achievement_Boss_KelThuzad_01" },
    { key = "QUEST", label = "Quest", color = "ff44dd88", icon = "Interface\\Icons\\INV_Misc_Map_01" },
    { key = "FUN", label = "Fun", color = "ffffd100", icon = "Interface\\Icons\\INV_Misc_Horn_02" },
}
local KIND_BY_KEY = {}
for _, kind in ipairs(KINDS) do KIND_BY_KEY[kind.key] = kind end
local ROLES = { "Tank", "Healer", "DPS" }
local ROLE_COLOR = { Tank = "ff5599ff", Healer = "ff44dd88", DPS = "ffff6655" }

ns.troopView = ns.troopView or "SETUP"
ns.finderDraft = ns.finderDraft or { kind = "DUNGEON", mode = "LFM", roles = {}, activity = "", note = "" }
ns.finderFilter = ns.finderFilter or { kind = "ALL", mode = "ALL" }
ns.finderRequested = ns.finderRequested or {}

local function Say(text) print("|cffd9383a[The Red Book]|r " .. text) end
local function Me() return ns.GetPlayerFullName() end
local function Clean(value, max)
    return (strtrim((tostring(value or ""):gsub("[|%c]", " "))):sub(1, max))
end
local function Store()
    ns.InitDB()
    RedBookDB.finderListings = RedBookDB.finderListings or {}
    return RedBookDB.finderListings
end
local function ExpireListings()
    local store, now = Store(), time()
    for id, listing in pairs(store) do
        if now - (tonumber(listing.time) or 0) >= FINDER_TTL then store[id] = nil end
    end
end
local function FinderVisible()
    return ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "CAMP_FIRE"
        and ns.currentFilter == "CALLS" and ns.troopView == "FINDER"
end
local function RefreshFinderIfOpen()
    if FinderVisible() then ns.bookFrame:RefreshPages() end
end

-- ---------------------------------------------------------------------------
-- Listings and sync
-- ---------------------------------------------------------------------------
local function SendPost(listing)
    ns.QueueGuildSync(string.format("FIND_POST|%s|%s|%s|%s|%d|%s|%s", listing.id, listing.kind, listing.mode,
        listing.roles, listing.time, listing.activity, listing.note))
end

function ns.PostFinderListing(kind, mode, roleList, activity, note)
    activity, note = Clean(activity, 40), Clean(note, 100)
    if activity == "" then return false, "Say what you are doing first." end
    local store, me, now = Store(), Me(), time()
    for id, listing in pairs(store) do
        if listing.leader == me then
            store[id] = nil
            ns.QueueGuildSync("FIND_CLOSE|" .. id)
        end
    end
    local listing = {
        id = string.format("%d-%s", now, (me:gsub("%s", ""))), leader = me,
        kind = KIND_BY_KEY[kind] and kind or "FUN", mode = mode == "LFG" and "LFG" or "LFM",
        roles = table.concat(roleList or {}, "/"), activity = activity, note = note, time = now, requests = {},
    }
    store[listing.id] = listing
    SendPost(listing)
    return true, listing
end

function ns.BumpFinderListing(id)
    local listing = Store()[id]
    if not listing or listing.leader ~= Me() then return end
    listing.time = time()
    SendPost(listing)
end

function ns.CloseFinderListing(id)
    local listing = Store()[id]
    if not listing or listing.leader ~= Me() then return end
    Store()[id] = nil
    ns.QueueGuildSync("FIND_CLOSE|" .. id)
end

function ns.RequestFinderInvite(id)
    local listing = Store()[id]
    if not listing or listing.leader == Me() then return end
    ns.finderRequested[id] = true
    ns.QueueGuildSync("FIND_REQ|" .. id)
end

-- The invite itself is sent by the secure Accept button (ns.AttachSecureMacro); this only records and syncs the answer.
function ns.RespondFinderRequest(id, who, accept)
    local listing = Store()[id]
    if not listing or listing.leader ~= Me() then return end
    listing.requests[who] = nil
    ns.QueueGuildSync(string.format("FIND_ACK|%s|%s|%s", id, who, accept and "ACCEPT" or "DECLINE"))
end

local lastReplay = 0
function ns.BroadcastFinder()
    if (time() - lastReplay) < 60 then return end
    lastReplay = time()
    for _, listing in pairs(Store()) do
        if listing.leader == Me() then SendPost(listing) end
    end
end

-- The leader is always the authenticated sender, so nobody can post or close in someone else's name.
function ns.OnFinderSync(msg, sender)
    local kind, p1, p2, p3, p4, p5, p6, p7 = strsplit("|", tostring(msg or ""), 8)
    local from, store, now = ns.CleanName(sender), Store(), time()
    if kind == "FIND_POST" then
        local id = Clean(p1, 48)
        local activity = Clean(p6, 40)
        if id == "" or activity == "" then return end
        local existing = store[id]
        if existing and existing.leader ~= from then return end
        local stamp = math.min(tonumber(p5) or now, now)
        if now - stamp >= FINDER_TTL then return end
        for otherId, listing in pairs(store) do
            if listing.leader == from and otherId ~= id then store[otherId] = nil end
        end
        store[id] = {
            id = id, leader = from, kind = KIND_BY_KEY[p2] and p2 or "FUN", mode = p3 == "LFG" and "LFG" or "LFM",
            roles = Clean(p4, 24), activity = activity, note = Clean(p7, 100), time = stamp,
            requests = existing and existing.requests or {},
        }
        RefreshFinderIfOpen()
    elseif kind == "FIND_REQ" then
        local listing = store[Clean(p1, 48)]
        if listing and listing.leader == Me() and from ~= Me() then
            listing.requests[from] = now
            Say(from .. " would like to join your " .. listing.activity .. " group. Open Hearth > Troop Deployment > Group Finder to invite them.")
            RefreshFinderIfOpen()
        end
    elseif kind == "FIND_CLOSE" then
        local listing = store[Clean(p1, 48)]
        if listing and listing.leader == from then
            store[listing.id] = nil
            RefreshFinderIfOpen()
        end
    elseif kind == "FIND_ACK" then
        local listing = store[Clean(p1, 48)]
        if listing and listing.leader == from and ns.CleanName(p2):lower() == Me():lower() then
            if p3 == "ACCEPT" then Say(from .. " invited you to " .. listing.activity .. ". Check your invites!")
            else Say(from .. " cannot fit you into " .. listing.activity .. " right now.") end
            ns.finderRequested[listing.id] = nil
            RefreshFinderIfOpen()
        end
    end
end

-- ---------------------------------------------------------------------------
-- Group Finder view
-- ---------------------------------------------------------------------------
local function Hex(hex)
    return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

local function MakeList(card, top)
    local scroll = CreateFrame("ScrollFrame", nil, card)
    scroll:SetPoint("TOPLEFT", 10, -top); scroll:SetPoint("BOTTOMRIGHT", -10, 10)
    scroll:EnableMouseWheel(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    ns.StyleScrollFrame(scroll)
    return { scroll = scroll, child = child, listings = {}, requests = {} }
end

local function GetRow(pool, index, build)
    local row = pool[index]
    if not row then
        row = ns.MakeFlatBox(pool.parent, 0.085, 0.085, 0.105, 0.98)
        build(row)
        pool[index] = row
    end
    return row
end

local function BuildComposer(p)
    local d = ns.finderDraft
    local c = ns.CreateCard(p, "", COMPOSER_W, 0)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", 10, -10); c:SetPoint("BOTTOMLEFT", 10, 10)
    c:SetWidth(COMPOSER_W)
    c.title:Hide()
    c.stripe = c:CreateTexture(nil, "ARTWORK")
    c.stripe:SetPoint("TOPLEFT", 1, -1); c.stripe:SetPoint("TOPRIGHT", -1, -1); c.stripe:SetHeight(3)
    c.holder = ns.Form.CreateIconHolder(c, 36)
    c.holder:SetPoint("TOPLEFT", 12, -14)
    c.head = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.head:SetPoint("TOPLEFT", 58, -17); c.head:SetPoint("TOPRIGHT", -12, -17)
    c.head:SetJustifyH("LEFT"); c.head:SetWordWrap(false)
    c.sub = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.sub:SetPoint("TOPLEFT", 58, -35); c.sub:SetPoint("TOPRIGHT", -12, -35)
    c.sub:SetJustifyH("LEFT"); c.sub:SetWordWrap(false)

    c.modePills = {}
    for i, mode in ipairs({ { key = "LFM", label = "I need members" }, { key = "LFG", label = "I need a group" } }) do
        local pill = ns.CreatePillButton(c, 134, 22, mode.label)
        if i == 1 then pill:SetPoint("TOPLEFT", 12, -62) else pill:SetPoint("TOPLEFT", c.modePills[1], "TOPRIGHT", 4, 0) end
        pill:SetScript("OnClick", function() d.mode = mode.key; c:Update() end)
        pill.key = mode.key
        c.modePills[i] = pill
    end
    c.kindPills = {}
    for i, kind in ipairs(KINDS) do
        local pill = ns.CreatePillButton(c, 66, 22, kind.label)
        pill.txt:SetText("|c" .. kind.color .. kind.label .. "|r")
        if i == 1 then pill:SetPoint("TOPLEFT", 12, -90) else pill:SetPoint("TOPLEFT", c.kindPills[i - 1], "TOPRIGHT", 4, 0) end
        pill:SetScript("OnClick", function() d.kind = kind.key; c:Update() end)
        c.kindPills[i] = pill
    end
    c.rolesLabel = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.rolesLabel:SetPoint("TOPLEFT", 14, -122)
    c.rolePills = {}
    for i, role in ipairs(ROLES) do
        local pill = ns.CreatePillButton(c, 88, 22, role)
        pill.txt:SetText("|c" .. ROLE_COLOR[role] .. role .. "|r")
        if i == 1 then pill:SetPoint("TOPLEFT", 12, -138) else pill:SetPoint("TOPLEFT", c.rolePills[i - 1], "TOPRIGHT", 4, 0) end
        pill:SetScript("OnClick", function() d.roles[role] = not d.roles[role]; c:Update() end)
        c.rolePills[i] = pill
    end

    c.activity = CreateFrame("EditBox", nil, c, "BackdropTemplate")
    c.activity:SetPoint("TOPLEFT", 12, -172); c.activity:SetPoint("TOPRIGHT", -12, -172)
    c.activity:SetHeight(24); c.activity:SetMaxLetters(40); c.activity:SetTextInsets(8, 8, 0, 0)
    ns.Form.StyleInput(c.activity)
    ns.AddEditHint(c.activity, "What are you doing? e.g. Stockade run")
    c.note = CreateFrame("EditBox", nil, c, "BackdropTemplate")
    c.note:SetPoint("TOPLEFT", 12, -202); c.note:SetPoint("TOPRIGHT", -12, -202)
    c.note:SetHeight(24); c.note:SetMaxLetters(100); c.note:SetTextInsets(8, 8, 0, 0)
    ns.Form.StyleInput(c.note)
    ns.AddEditHint(c.note, "Note (optional): level range, gear, vibe")
    c.activity:SetText(d.activity or ""); c.note:SetText(d.note or "")
    c.activity:SetScript("OnTextChanged", function(self) d.activity = self:GetText(); c:Update() end)
    c.note:SetScript("OnTextChanged", function(self) d.note = self:GetText() end)
    c.activity:SetScript("OnTabPressed", function() c.note:SetFocus() end)
    c.activity:SetScript("OnEnterPressed", function() c.post:Click() end)

    c.tip = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.tip:SetPoint("TOPLEFT", 14, -238); c.tip:SetPoint("TOPRIGHT", -14, -238)
    c.tip:SetJustifyH("LEFT"); c.tip:SetJustifyV("TOP"); c.tip:SetWordWrap(true)
    c.tip:SetText("|cff9a9488One listing each. Posting again replaces your old one, and listings fade after an hour (Bump keeps it fresh). Everyone in the guild running Red Book sees it.|r")

    c.post = ns.MakeFlatBtn(c, 0, 28, "Post to Finder", "|cff44ff88")
    c.post:SetPoint("BOTTOMLEFT", 12, 12); c.post:SetPoint("BOTTOMRIGHT", -12, 12)
    c.post:SetScript("OnClick", function()
        local roleList = {}
        for _, role in ipairs(ROLES) do if d.roles[role] then roleList[#roleList + 1] = role end end
        local ok, result = ns.PostFinderListing(d.kind, d.mode, roleList, c.activity:GetText(), c.note:GetText())
        if not ok then
            c.sub:SetText("|cffff5555" .. result .. "|r")
            c.activity:SetFocus()
            return
        end
        d.activity, d.note = "", ""
        ns.finderJustPosted = true
        ns.bookFrame:RefreshPages()
    end)

    function c:Update()
        local kind = KIND_BY_KEY[d.kind] or KINDS[1]
        local r, g, b = Hex(kind.color)
        self.stripe:SetColorTexture(r, g, b, 0.9)
        self.holder:SetLook(kind.icon, kind.color)
        local activity = strtrim(d.activity or "")
        self.head:SetText("|c" .. kind.color .. (activity ~= "" and activity or "New listing") .. "|r")
        if ns.finderJustPosted then
            ns.finderJustPosted = nil
            self.sub:SetText("|cff44ff88Posted! The guild can see it now.|r")
        else
            self.sub:SetText("|cffaaa38f" .. kind.label .. " - " .. (d.mode == "LFG" and "looking for a group" or "looking for members") .. "|r")
        end
        for _, pill in ipairs(self.modePills) do pill:SetActive(pill.key == d.mode) end
        for i, pill in ipairs(self.kindPills) do pill:SetActive(KINDS[i].key == d.kind) end
        for i, pill in ipairs(self.rolePills) do pill:SetActive(d.roles[ROLES[i]] == true) end
        self.rolesLabel:SetText("|cffd4af37" .. (d.mode == "LFG" and "Roles I can play" or "Roles needed") .. "|r |cff77736a(optional)|r")
        self.post.txt:SetText((activity ~= "" and "|cff44ff88" or "|cff777777") .. "Post to Finder|r")
    end
    c:Update()
    return c
end

local function BuildBoard(p, composer)
    local b = ns.CreateCard(p, "Open Listings", 0, 0)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", composer, "TOPRIGHT", 10, 0); b:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 10)
    local flt = ns.finderFilter
    b.modePills = {}
    local previous
    for i = 3, 1, -1 do
        local mode = ({ { key = "ALL", label = "All" }, { key = "LFM", label = "Groups" }, { key = "LFG", label = "Players" } })[i]
        local pill = ns.CreatePillButton(b, 62, 20, mode.label)
        if previous then pill:SetPoint("TOPRIGHT", previous, "TOPLEFT", -4, 0) else pill:SetPoint("TOPRIGHT", -10, -9) end
        pill.key = mode.key
        pill:SetScript("OnClick", function() flt.mode = mode.key; ns.bookFrame:RefreshPages() end)
        b.modePills[#b.modePills + 1] = pill
        previous = pill
    end
    b.kindPills = {}
    local items = { { key = "ALL", label = "All" } }
    for _, kind in ipairs(KINDS) do items[#items + 1] = kind end
    for i, item in ipairs(items) do
        local pill = ns.CreatePillButton(b, 66, 22, item.label)
        if item.color then pill.txt:SetText("|c" .. item.color .. item.label .. "|r") end
        if i == 1 then pill:SetPoint("TOPLEFT", 10, -36) else pill:SetPoint("TOPLEFT", b.kindPills[i - 1], "TOPRIGHT", 4, 0) end
        pill.key = item.key
        pill:SetScript("OnClick", function() flt.kind = item.key; ns.bookFrame:RefreshPages() end)
        b.kindPills[i] = pill
    end
    b.empty = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.empty:SetPoint("TOPLEFT", 16, -72); b.empty:SetPoint("TOPRIGHT", -16, -72)
    b.empty:SetJustifyH("LEFT"); b.empty:SetJustifyV("TOP"); b.empty:SetWordWrap(true)
    b.list = MakeList(b, 66)
    b.list.listings.parent, b.list.requests.parent = b.list.child, b.list.child
    return b
end

local function AgeText(listing)
    local minutes = math.max(0, math.floor((time() - (tonumber(listing.time) or time())) / 60))
    return minutes == 0 and "just now" or (minutes .. "m ago")
end

local function RefreshFinder(p)
    ExpireListings()
    local d, flt, b, me = ns.finderDraft, ns.finderFilter, p.board, Me()
    p.composer:Update()
    for _, pill in ipairs(b.modePills) do pill:SetActive(pill.key == flt.mode) end
    for _, pill in ipairs(b.kindPills) do pill:SetActive(pill.key == flt.kind) end

    local store = Store()
    local requests, listings = {}, {}
    for _, listing in pairs(store) do
        if listing.leader == me then
            for who, stamp in pairs(listing.requests or {}) do requests[#requests + 1] = { who = who, stamp = stamp, listing = listing } end
        end
        if (flt.kind == "ALL" or listing.kind == flt.kind) and (flt.mode == "ALL" or listing.mode == flt.mode) then
            listings[#listings + 1] = listing
        end
    end
    table.sort(requests, function(a, c) return a.stamp < c.stamp end)
    table.sort(listings, function(a, c)
        local mineA, mineC = a.leader == me, c.leader == me
        if mineA ~= mineC then return mineA end
        return (tonumber(a.time) or 0) > (tonumber(c.time) or 0)
    end)

    local list = b.list
    local y = 0
    for i, req in ipairs(requests) do
        local row = GetRow(list.requests, i, function(r)
            r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.text:SetPoint("TOPLEFT", 10, -13); r.text:SetPoint("TOPRIGHT", -150, -13)
            r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
            r.invite = ns.MakeFlatBtn(r, 64, 22, "Invite", "|cff44ff88")
            r.invite:SetPoint("TOPRIGHT", -78, -8)
            r.decline = ns.MakeFlatBtn(r, 64, 22, "Decline", "|cffff6666")
            r.decline:SetPoint("TOPRIGHT", -8, -8)
        end)
        row:SetBackdropColor(0.12, 0.17, 0.12, 0.98)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", list.child, "TOPLEFT", 0, -y); row:SetPoint("TOPRIGHT", list.child, "TOPRIGHT", 0, -y)
        row:SetHeight(38)
        row.text:SetText(string.format("|cff44ff88%s|r wants to join |cffd4af37%s|r", req.who, req.listing.activity))
        row.reqWho = req.who
        ns.AttachSecureMacro(row.invite, function() return row.reqWho and ("/invite " .. row.reqWho) or "" end, function()
            ns.RespondFinderRequest(req.listing.id, req.who, true); ns.bookFrame:RefreshPages()
        end)
        row.decline:SetScript("OnClick", function() ns.RespondFinderRequest(req.listing.id, req.who, false); ns.bookFrame:RefreshPages() end)
        row:Show()
        y = y + 42
    end
    for i = #requests + 1, #list.requests do list.requests[i]:Hide() end

    for i, listing in ipairs(listings) do
        local kind = KIND_BY_KEY[listing.kind] or KINDS[4]
        local mine = listing.leader == me
        local row = GetRow(list.listings, i, function(r)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(32, 32); r.icon:SetPoint("TOPLEFT", 10, -12)
            r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.line1 = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r.line1:SetPoint("TOPLEFT", 52, -10); r.line1:SetPoint("TOPRIGHT", -100, -10)
            r.line1:SetJustifyH("LEFT"); r.line1:SetWordWrap(false)
            r.line2 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.line2:SetPoint("TOPLEFT", 52, -32); r.line2:SetPoint("TOPRIGHT", -100, -32)
            r.line2:SetJustifyH("LEFT"); r.line2:SetWordWrap(false)
            r.primary = ns.MakeFlatBtn(r, 84, 22, "Request", "|cff44ff88")
            r.primary:SetPoint("TOPRIGHT", -8, -7)
            r.secondary = ns.MakeFlatBtn(r, 84, 22, "Whisper", "|cff66ccff")
            r.secondary:SetPoint("TOPRIGHT", -8, -31)
        end)
        row:SetBackdropColor(mine and 0.16 or 0.085, mine and 0.14 or 0.085, mine and 0.08 or 0.105, 0.98)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", list.child, "TOPLEFT", 0, -y); row:SetPoint("TOPRIGHT", list.child, "TOPRIGHT", 0, -y)
        row:SetHeight(60)
        row.icon:SetTexture(kind.icon)
        row.line1:SetText(string.format("|c%s%s|r  %s", kind.color, listing.activity,
            listing.mode == "LFG" and "|cff55bbffseeking a group|r" or "|cff44dd88needs members|r"))
        row.line2:SetText(string.format("|cffffffff%s|r%s |cff9a9488- %s - %s%s|r", listing.leader, mine and " |cffd4af37(you)|r" or "",
            (listing.mode == "LFG" and "can play: " or "needs: ") .. (listing.roles ~= "" and listing.roles or "Any"), AgeText(listing),
            listing.note ~= "" and (" - " .. listing.note) or ""))
        if mine then
            row.primary.txt:SetText("|cffd4af37Bump|r")
            row.primary:SetScript("OnClick", nil)
            ns.AttachSecureMacro(row.primary, function() return "" end, function() ns.BumpFinderListing(listing.id); ns.bookFrame:RefreshPages() end)
            row.secondary.txt:SetText("|cffff6666Close|r")
            row.secondary:SetScript("OnClick", function() ns.CloseFinderListing(listing.id); ns.bookFrame:RefreshPages() end)
        else
            local asked = ns.finderRequested[listing.id]
            row.primary.txt:SetText(asked and "|cff777777Requested|r" or ("|cff44ff88" .. (listing.mode == "LFG" and "Invite them" or "Request") .. "|r"))
            row.primary.macroName = (listing.mode == "LFG") and listing.leader or nil
            local function primaryAction()
                if listing.mode == "LFG" then return end
                if not ns.finderRequested[listing.id] then
                    ns.RequestFinderInvite(listing.id)
                    ns.bookFrame:RefreshPages()
                end
            end
            row.primary:SetScript("OnClick", nil)
            ns.AttachSecureMacro(row.primary, function() return row.primary.macroName and ("/invite " .. row.primary.macroName) or "" end, primaryAction)
            row.secondary.txt:SetText("|cff66ccffWhisper|r")
            row.secondary:SetScript("OnClick", function()
                if ChatFrame_OpenChat then
                    ChatFrame_OpenChat(string.format("/w %s Hi! I saw your %s listing in Red Book.", listing.leader, listing.activity))
                end
            end)
        end
        row:Show()
        y = y + 64
    end
    for i = #listings + 1, #list.listings do list.listings[i]:Hide() end

    b.empty:SetShown(#listings == 0 and #requests == 0)
    b.empty:SetText("|cffaaa38fNo listings match. Post one on the left: tell the guild what you are doing and who you need, or what you can play if you are looking for a group.|r")
    list.child:SetWidth(math.max(1, list.scroll:GetWidth()))
    list.child:SetHeight(math.max(1, y))
end

local function ShowFinder(f)
    ns.SetSectionTitle(f, "|cffd4af37Group Finder|r |cff8e887e(Find or fill a group with your guild)|r")
    if not f.finderPanel then
        local p = ns.CreateCard(f, "", 0, 0)
        ns.ApplySubpanelGeometry(p, f)
        p.title:Hide()
        f.finderPanel = p
        p.composer = BuildComposer(p)
        p.board = BuildBoard(p, p.composer)
    end
    f.finderPanel:Show()
    RefreshFinder(f.finderPanel)
end

function ns.HideDungeonPanels(f)
    if f and f.finderPanel then f.finderPanel:Hide() end
    if ns.HideRaidSetup then ns.HideRaidSetup(f) end
end

-- ---------------------------------------------------------------------------
-- Troop Deployment tree
-- ---------------------------------------------------------------------------
local RenderSetup = ns.RenderCallToArmsTab

local function EnsureNav(f)
    if f.troopNav then return f.troopNav end
    local nav = CreateFrame("Frame", nil, f)
    nav:SetPoint("TOPLEFT", f.sidebar, "TOPRIGHT", 12, 0)
    nav:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -160)
    nav:SetHeight(NAV_HEIGHT)
    nav.tabs = {}
    local x = 0
    for i, item in ipairs(NAV) do
        local tab = ns.CreateIconTab(nav, 30, item.label, item.icon)
        tab:SetPoint("TOPLEFT", x, -2)
        x = x + tab:GetWidth() + 8
        tab.view = item.key
        tab:SetScript("OnClick", function() ns.troopView = item.key; f:RefreshPages() end)
        nav.tabs[i] = tab
    end
    nav.hint = nav:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nav.hint:SetPoint("TOPRIGHT", -6, -12)
    nav.hint:SetWidth(300)
    nav.hint:SetJustifyH("RIGHT"); nav.hint:SetWordWrap(false)
    f.troopNav = nav
    return nav
end

function ns.RenderTroopDeploymentTab(f)
    ns.InitDB()
    if ns.troopView ~= "FINDER" and ns.troopView ~= "CALLS" then ns.troopView = "SETUP" end
    local nav = EnsureNav(f)
    nav:Show()
    for _, tab in ipairs(nav.tabs) do tab:SetActive(tab.view == ns.troopView) end
    nav.hint:SetText(ns.troopView == "FINDER" and "|cff9a9488Post or answer guild group listings|r"
        or (ns.troopView == "CALLS" and "|cff9a9488Squad slots and calls to arms for the guild|r"
        or "|cff9a9488Click a member, then a slot, to build your raid|r"))
    ns.subpanelTopInset = NAV_INSET
    local ok, err = pcall(function()
        if ns.troopView == "FINDER" then ShowFinder(f)
        elseif ns.troopView == "SETUP" and ns.ShowRaidSetup then ns.ShowRaidSetup(f)
        else RenderSetup(f) end
    end)
    ns.subpanelTopInset = 0
    if not ok then error(err, 0) end
end
