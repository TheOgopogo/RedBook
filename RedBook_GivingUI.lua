local addonName, ns = ...

-- Views for the guild bank's social side (Bank > Gifts, Hand-outs, Drives, Welcome Packs). The logic is in
-- RedBook_Giving.lua (ns.Giving). All four views share one panel (f.givingPanel) with two cards each; rows are pooled and
-- anchored TOPLEFT + TOPRIGHT so they follow the window width.

local G = ns.Giving
local ROW_H = 46
local FILTERS = { GIFTS = true, HANDOUTS = true, DRIVES = true, PACKS = true }
local GOLD, GREY, GREEN, RED, BLUE = "|cffd4af37", "|cff8e887e", "|cff44ff88", "|cffff7766", "|cff88ccff"

local function Age(stamp)
    local diff = time() - (tonumber(stamp) or 0)
    if diff < 90 then return "just now" end
    if diff < 3600 then return math.floor(diff / 60) .. "m ago" end
    if diff < 86400 then return math.floor(diff / 3600) .. "h ago" end
    return math.floor(diff / 86400) .. "d ago"
end

local function ParseGold(text)
    local t = tostring(text or ""):lower():gsub("%s+", ""):gsub("gold", "g"):gsub("silver", "s")
    if not (t:match("^%d+g%d*s?$") or t:match("^%d+s$")) then return nil end
    local copper = (tonumber(t:match("(%d+)g")) or 0) * 10000 + (tonumber(t:match("(%d+)s")) or 0) * 100
    return copper > 0 and copper or nil
end

local function IsYes(value)
    value = tostring(value or ""):lower()
    return value == "yes" or value == "y" or value == "true" or value == "1"
end

local function ClassName(classFile)
    if not classFile then return "adventurer" end
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (names and names[classFile]) or (classFile:sub(1, 1) .. classFile:sub(2):lower())
end

local function Refresh() if ns.RefreshGivingView then ns.RefreshGivingView() end end

-- ---------------------------------------------------------------------------
-- Forms
-- ---------------------------------------------------------------------------
ns.RegisterForm("GIVE_GIFT", {
    icon = "Interface\\Icons\\INV_Misc_Gift_01", color = "ff44dd88",
    title = function(_, data) return data and data.driveTitle and ("Give to: " .. data.driveTitle) or "Log a gift" end,
    desc = "Record something you gave the guild bank. Type an item name (Runecloth) or an amount of gold (25g or 12g 50s). Gifts are tracked separately from DKP.",
    accept = "Log Gift",
    fields = {
        { key = "what", label = "What did you give?", hint = "Runecloth, or 25g", max = 40 },
        { key = "qty", label = "How many", hint = "items only, e.g. 20", max = 4, numeric = true, optional = true },
        { key = "donor", label = "Given by", hint = "officers: another member's name", max = 20, optional = true },
        { key = "anon", label = "Give anonymously?", hint = "type yes to hide your name from other members", max = 3, optional = true },
    },
    onAccept = function(v, _, data)
        local what = strtrim(tostring(v.what or ""))
        local copper = ParseGold(what)
        if data and data.driveTitle and not copper then return false, "A drive takes gold, for example 25g." end
        local donor = strtrim(tostring(v.donor or ""))
        local gift, err = G.LogGift({ kind = copper and "GOLD" or "ITEM", item = what, copper = copper, qty = tonumber(v.qty) or 1,
            donor = donor ~= "" and donor or nil, anon = IsYes(v.anon), drive = data and data.drive })
        if not gift then return false, err end
        Refresh()
    end,
})

ns.RegisterForm("GIVE_NEED", {
    icon = "Interface\\Icons\\INV_Letter_15", color = "ff88ccff",
    title = "Ask the guild for something",
    desc = "Tell the bankers what would help and why. Officers match needs to what the guild bank holds, fairly, and you are told when it is ready.",
    accept = "Post Need",
    fields = {
        { key = "item", label = "What do you need?", hint = "Major Healing Potion", max = 40 },
        { key = "qty", label = "How many", hint = "e.g. 5", max = 4, numeric = true, default = 1 },
        { key = "urgency", label = "How soon? (1-3)", hint = "1 whenever, 2 soon, 3 urgent", max = 1, numeric = true, optional = true, default = 1 },
        { key = "why", label = "Why? (helps the bankers)", hint = "e.g. first raid tomorrow", max = 60, optional = true },
        { key = "anon", label = "Ask anonymously?", hint = "type yes to hide your name from other members (officers still see it)", max = 3, optional = true },
    },
    onAccept = function(v)
        local req, err = G.CreateNeed(v.item, tonumber(v.qty) or 1, tonumber(v.urgency) or 1, v.why, IsYes(v.anon))
        if not req then return false, err end
        Refresh()
    end,
})

ns.RegisterForm("GIVE_DRIVE_NEW", {
    icon = "Interface\\Icons\\INV_Misc_Coin_02", color = "ffd4af37",
    title = "Start a drive",
    desc = "A shared goal everyone can chip in to, such as a repair fund. Progress is shown as a bar on the Drives tab.",
    accept = "Start Drive",
    fields = {
        { key = "title", label = "Name", hint = "Raid repair fund", max = 40 },
        { key = "goal", label = "Goal in gold", hint = "e.g. 150", max = 7, numeric = true },
    },
    onAccept = function(v)
        local drive, err = G.CreateDrive(v.title, (tonumber(v.goal) or 0) * 10000)
        if not drive then return false, err end
        Refresh()
    end,
})

ns.RegisterForm("GIVE_THANKS", {
    icon = "Interface\\Icons\\Spell_ChargePositive", color = "ff44dd88",
    title = function(who) return who and who ~= "" and ("Say thanks to " .. who) or "Say thanks" end,
    desc = function(who)
        return who and who ~= "" and "Your note goes on the thank-you wall and into their folder as Kudos." or "Leave a note for everyone on the thank-you wall. Add a name to also give them Kudos."
    end,
    accept = "Send Thanks",
    fields = {
        { key = "to", label = "To", hint = "a member's name, or leave empty for everyone", max = 20, optional = true, default = function(who) return who end },
        { key = "text", label = "Message", hint = "What are you thankful for?", max = 120, multiline = true },
    },
    onAccept = function(v)
        local note, err = G.PostThanks(v.to, v.text)
        if not note then return false, err end
        Refresh()
    end,
})

-- ---------------------------------------------------------------------------
-- Row and list helpers
-- ---------------------------------------------------------------------------
local function MakeRow(child, index)
    local row = ns.MakeFlatBox(child, 0.070, 0.075, 0.090, 0.95, 0.22, 0.20, 0.17, 1)
    row:SetHeight(ROW_H - 4)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", 0, -(index - 1) * ROW_H)
    row:EnableMouse(true)
    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.title:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    row.title:SetJustifyH("LEFT"); row.title:SetWordWrap(false); row.title:SetMaxLines(1)
    row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.sub:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    row.sub:SetJustifyH("LEFT"); row.sub:SetWordWrap(false); row.sub:SetMaxLines(1)
    row.pool = {}
    row:SetScript("OnEnter", function(self)
        if self.tip and self.tip ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- specs = { { text, color, width, fn } }: buttons right to left; the text lines stop short of them.
    function row:SetButtons(specs)
        local reserve, previous = 0, nil
        for i, spec in ipairs(specs or {}) do
            local button = self.pool[i]
            if not button then
                button = ns.MakeFlatBtn(self, 64, 22, "", "|cffe5b84b")
                self.pool[i] = button
            end
            local width = spec.width or 64
            button:SetWidth(width)
            button:ClearAllPoints()
            if previous then button:SetPoint("RIGHT", previous, "LEFT", -4, 0) else button:SetPoint("RIGHT", self, "RIGHT", -6, 0) end
            button.txt:SetText((spec.color or "|cffe5b84b") .. spec.text .. "|r")
            button:SetScript("OnClick", spec.fn)
            button:Show()
            previous = button
            reserve = reserve + width + 4
        end
        for i = #(specs or {}) + 1, #self.pool do self.pool[i]:Hide() end
        local right = -(reserve > 0 and reserve + 8 or 10)
        self.title:ClearAllPoints()
        self.title:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -7)
        self.title:SetPoint("TOPRIGHT", self, "TOPRIGHT", right, -7)
        self.sub:ClearAllPoints()
        self.sub:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -24)
        self.sub:SetPoint("TOPRIGHT", self, "TOPRIGHT", right, -24)
        if self.bar then
            self.bar:ClearAllPoints()
            self.bar:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 10, 5)
            self.bar:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", right, 5)
        end
    end
    -- A thin progress bar along the bottom (StatusBar scales with the row, no stored widths).
    function row:EnsureBar()
        if self.bar then return self.bar end
        local bar = CreateFrame("StatusBar", nil, self)
        bar:SetHeight(5)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        bar:SetMinMaxValues(0, 1)
        bar.back = bar:CreateTexture(nil, "BACKGROUND")
        bar.back:SetAllPoints()
        bar.back:SetColorTexture(0.16, 0.15, 0.12, 1)
        self.bar = bar
        return bar
    end
    return row
end

local function NewList(card, top)
    local list = { rows = {} }
    list.scroll = CreateFrame("ScrollFrame", nil, card)
    list.scroll:SetPoint("TOPLEFT", 10, -top)
    list.scroll:SetPoint("BOTTOMRIGHT", -10, 10)
    list.scroll:EnableMouseWheel(true)
    list.scroll:SetClipsChildren(true)
    list.child = CreateFrame("Frame", nil, list.scroll)
    list.child:SetSize(1, 1)
    list.scroll:SetScrollChild(list.child)
    ns.StyleScrollFrame(list.scroll)
    list.empty = list.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    list.empty:SetPoint("TOPLEFT", 6, -8); list.empty:SetPoint("TOPRIGHT", -6, -8)
    list.empty:SetJustifyH("LEFT"); list.empty:SetJustifyV("TOP"); list.empty:SetWordWrap(true)
    -- fill(row, item, index) sets row.title / row.sub / row.tip and calls row:SetButtons.
    function list:Fill(items, fill, emptyText)
        for i, item in ipairs(items) do
            local row = self.rows[i]
            if not row then row = MakeRow(self.child, i); self.rows[i] = row end
            row.tip = nil
            if row.bar then row.bar:Hide() end
            fill(row, item, i)
            row:Show()
        end
        for i = #items + 1, #self.rows do self.rows[i]:Hide() end
        self.child:SetHeight(math.max(1, #items * ROW_H))
        self.empty:SetText(emptyText and (GREY .. emptyText .. "|r") or "")
        self.empty:SetShown(#items == 0)
    end
    return list
end

-- A card with a title, an optional description line and up to two buttons in its top-right corner.
local function NewCard(view, title, blurb)
    local card = ns.CreateCard(view, title, 0, 0)
    card.blurb = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.blurb:SetPoint("TOPLEFT", 14, -34); card.blurb:SetPoint("TOPRIGHT", -14, -34)
    card.blurb:SetJustifyH("LEFT"); card.blurb:SetJustifyV("TOP"); card.blurb:SetWordWrap(true); card.blurb:SetMaxLines(3)
    card.blurb:SetText(GREY .. blurb .. "|r")
    card.actions = {}
    function card:AddAction(text, color, width, fn)
        local button = ns.MakeFlatBtn(self, width, 22, text, color)
        local previous = self.actions[#self.actions]
        if previous then button:SetPoint("RIGHT", previous, "LEFT", -4, 0) else button:SetPoint("TOPRIGHT", self, "TOPRIGHT", -10, -8) end
        button:SetScript("OnClick", fn)
        self.actions[#self.actions + 1] = button
        return button
    end
    return card
end

-- Two cards side by side; the left one takes `ratio` of the width, the right one fills the rest.
local function NewView(panel, ratio)
    local view = CreateFrame("Frame", nil, panel)
    view:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -34)
    view:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    view.ratio = ratio
    view:Hide()
    return view
end

local function SplitCards(view, left, right)
    left:SetParent(view); right:SetParent(view)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", view, "TOPLEFT", 12, -4)
    left:SetPoint("BOTTOMLEFT", view, "BOTTOMLEFT", 12, 12)
    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
    right:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -12, 12)
    local function Resize(_, width)
        width = tonumber(width) or view:GetWidth() or 0
        left:SetWidth(math.max(240, math.floor((width - 36) * view.ratio)))
    end
    view:SetScript("OnSizeChanged", Resize)
    Resize(view, view:GetWidth())
end

local function IsOfficer() return ns.IsOfficer and ns.IsOfficer() and true or false end
ns.ListKit = { NewList = NewList, NewCard = NewCard, NewView = NewView, SplitCards = SplitCards, Age = Age, ROW_H = ROW_H }

-- ---------------------------------------------------------------------------
-- Gifts
-- ---------------------------------------------------------------------------
local function BuildGifts(panel)
    local view = NewView(panel, 0.46)
    local board = NewCard(view, "Generosity board", "Everyone who gives is recorded here. It is its own thing, separate from DKP: simply a way to say thank you.")
    local recent = NewCard(view, "Recent gifts", "Gifts are logged by hand for now. Once the guild bank is unlocked, Red Book reads the bank log when you open the bank and records deposits for you.")
    SplitCards(view, board, recent)
    view.period = 0
    view.pills = {}
    local function SetPeriod(days)
        view.period = days
        for _, pill in ipairs(view.pills) do pill:SetActive(pill.days == days) end
        view:Refresh()
    end
    local previous
    for _, spec in ipairs({ { "30 days", 30 }, { "All time", 0 } }) do
        local pill = ns.CreatePillButton(board, 70, 22, spec[1])
        pill.days = spec[2]
        if previous then pill:SetPoint("RIGHT", previous, "LEFT", -4, 0) else pill:SetPoint("TOPRIGHT", board, "TOPRIGHT", -10, -8) end
        pill:SetScript("OnClick", function() SetPeriod(spec[2]) end)
        view.pills[#view.pills + 1] = pill
        previous = pill
    end
    view.pills[2]:SetActive(true)
    board.list = NewList(board, 78)
    recent.list = NewList(recent, 78)
    recent:AddAction("Log a gift", "|cff44ff88", 90, function() ns.ShowForm("GIVE_GIFT") end)
    view.simulate = recent:AddAction("Simulate", "|cff88ccff", 70, function()
        local donors = { "Pat", "Mira", "Thor", "Ben" }
        local items = { "Runecloth", "Arcanite Bar", "Major Mana Potion", "Black Lotus" }
        if math.random(1, 3) == 1 then
            G.LogGift({ kind = "GOLD", copper = math.random(1, 20) * 50000, donor = donors[math.random(#donors)] })
        else
            G.LogGift({ kind = "ITEM", item = items[math.random(#items)], qty = math.random(1, 40), donor = donors[math.random(#donors)] })
        end
        Refresh()
    end)

    function view:Refresh()
        local sample = G.IsSample()
        self.simulate:SetShown(sample)
        local rows = G.Generosity(self.period > 0 and (time() - self.period * 86400) or 0)
        local showBoard = G.Setting("giveShowBoard", true) or IsOfficer()
        board.list:Fill(showBoard and rows or {}, function(row, entry, index)
            local rank = entry.anonymous and "" or ("#" .. index .. "  ")
            row.title:SetText((index <= 3 and not entry.anonymous and GOLD or "|cfff0e2c6") .. rank .. entry.name .. "|r")
            local parts = { entry.gifts .. (entry.gifts == 1 and " gift" or " gifts") }
            if entry.copper > 0 then parts[#parts + 1] = G.MoneyText(entry.copper) end
            if entry.items > 0 then parts[#parts + 1] = entry.items .. " items" end
            parts[#parts + 1] = "last " .. Age(entry.last)
            row.sub:SetText(GREY .. table.concat(parts, "  -  ") .. (entry.hidden > 0 and ("  -  includes " .. entry.hidden .. " anonymous") or "") .. "|r")
            local buttons = {}
            if not entry.anonymous and entry.name ~= ns.CleanName(ns.GetPlayerFullName()) then
                buttons[1] = { text = "Thank", color = "|cff44ff88", fn = function() ns.ShowForm("GIVE_THANKS", entry.name) end }
            end
            row:SetButtons(buttons)
        end, showBoard and "No gifts logged in this period yet. Be the first!" or "The officers have hidden the generosity board.")
        board.list.child:SetHeight(math.max(1, (showBoard and #rows or 0) * ROW_H))

        local store = G.Store()
        local gifts = {}
        for i = 1, math.min(#store.donations, 40) do gifts[i] = store.donations[i] end
        recent.list:Fill(gifts, function(row, d)
            local who = d.donor ~= "" and d.donor or (d.mine and "You (anonymous)" or "Anonymous")
            local what = d.kind == "GOLD" and G.MoneyText(d.copper) or ("x" .. (d.qty or 1) .. " " .. (d.item or "?"))
            row.title:SetText("|cfff0e2c6" .. who .. "|r gave " .. GOLD .. what .. "|r")
            local drive
            for _, candidate in ipairs(store.drives) do if candidate.id == d.drive then drive = candidate end end
            row.sub:SetText(GREY .. Age(d.stamp) .. "  -  " .. (d.confirmed and "from the bank log" or "reported by the giver") .. (drive and ("  -  " .. drive.title) or "") .. "|r")
            local buttons = {}
            if d.donor ~= "" and d.donor ~= ns.CleanName(ns.GetPlayerFullName()) then
                buttons[1] = { text = "Thank", color = "|cff44ff88", fn = function() ns.ShowForm("GIVE_THANKS", d.donor) end }
            end
            row:SetButtons(buttons)
        end, "Nothing logged yet.")
    end
    return view
end

-- ---------------------------------------------------------------------------
-- Hand-outs
-- ---------------------------------------------------------------------------
local STATUS_TEXT = { QUEUED = "Queued", CONTACTED = "Contacted", DONE = "Done" }

local function BuildHandouts(panel)
    local view = NewView(panel, 0.55)
    local needs = NewCard(view, "Open needs - best match first", "Each need is scored for fairness: time waited, new members, urgency and officer priority count for it; recent hand-outs count against. Hover a row for the full reasons.")
    local queue = NewCard(view, "Hand-out queue", "Red Book prepares the whisper and tracks every hand-out. Mail and trade are still done by you, in game.")
    SplitCards(view, needs, queue)
    needs.list = NewList(needs, 78)
    queue.list = NewList(queue, 78)
    needs:AddAction("Ask for something", "|cff88ccff", 130, function() ns.ShowForm("GIVE_NEED") end)

    function view:Refresh()
        local officer = IsOfficer()
        local suggestions = G.Suggest()
        needs.list:Fill(suggestions, function(row, s)
            local req = s.req
            local urgency = (tonumber(req.urgency) or 1) >= 3 and (RED .. " urgent|r") or ((tonumber(req.urgency) or 1) == 2 and (GOLD .. " soon|r") or "")
            row.title:SetText("|cfff0e2c6" .. G.RequesterLabel(req) .. "|r needs " .. GOLD .. "x" .. (req.qty or 1) .. " " .. tostring(req.item) .. "|r" .. urgency
                .. (req.priority and (GREEN .. "  *|r") or ""))
            local stock
            if s.available > 0 then stock = GREEN .. "in stash x" .. s.available .. "|r"
            else stock = RED .. "not in stash|r" .. ((s.crafters and #s.crafters > 0) and (GREY .. " - crafters: " .. table.concat(s.crafters, ", ") .. "|r") or "") end
            row.sub:SetText(GREY .. "score " .. s.score .. "|r  -  " .. stock .. (req.why and req.why ~= "" and (GREY .. "  -  " .. req.why .. "|r") or ""))
            row.tip = "Score " .. s.score .. ":\n" .. (#s.why > 0 and table.concat(s.why, "\n") or "base score only") .. ((req.why and req.why ~= "") and ("\n\nWhy: " .. req.why) or "")
            local buttons = {}
            if officer then
                buttons[#buttons + 1] = { text = "Queue", color = "|cff44ff88", fn = function()
                    local h, err = G.QueueHandout({ to = req.name, item = s.stockName or req.item, qty = math.min(tonumber(req.qty) or 1, s.available > 0 and s.available or (tonumber(req.qty) or 1)),
                        req = req.id, why = "Score " .. s.score })
                    if not h then print("|cffd9383a[The Red Book]|r " .. tostring(err)) end
                    Refresh()
                end }
                buttons[#buttons + 1] = { text = req.priority and "Unstar" or "Star", color = "|cffe5b84b", width = 56, fn = function()
                    G.SetPriority(req, not req.priority)
                    Refresh()
                end }
            end
            row:SetButtons(buttons)
        end, "No open needs. When someone asks the guild for something it appears here, best match first.")

        local store = G.Store()
        local handouts = {}
        for _, h in ipairs(store.handouts) do handouts[#handouts + 1] = h end
        table.sort(handouts, function(a, b)
            local order = { QUEUED = 1, CONTACTED = 2, DONE = 3 }
            if order[a.status] ~= order[b.status] then return (order[a.status] or 9) < (order[b.status] or 9) end
            return (a.stamp or 0) > (b.stamp or 0)
        end)
        queue.list:Fill(handouts, function(row, h)
            local color = h.status == "DONE" and GREY or (h.status == "CONTACTED" and BLUE or GOLD)
            row.title:SetText("|cfff0e2c6" .. tostring(h.to) .. "|r  x" .. (h.qty or 1) .. " " .. tostring(h.item))
            row.sub:SetText(color .. (STATUS_TEXT[h.status] or "Queued") .. "|r" .. GREY .. "  -  " .. Age(h.doneAt or h.stamp) .. ((h.why and h.why ~= "") and ("  -  " .. h.why) or "") .. "|r")
            local buttons = {}
            if officer then
                if h.status ~= "DONE" then
                    buttons[#buttons + 1] = { text = "Done", color = "|cff44ff88", width = 48, fn = function() G.CompleteHandout(h); Refresh() end }
                    buttons[#buttons + 1] = { text = h.status == "CONTACTED" and "Re-whisper" or "Whisper", color = "|cff88ccff", width = 76, fn = function() G.WhisperHandout(h); Refresh() end }
                end
                buttons[#buttons + 1] = { text = "X", color = "|cffff7766", width = 26, fn = function() G.RemoveHandout(h); Refresh() end }
            end
            row:SetButtons(buttons)
        end, "The queue is empty. Queue a need from the left, or a welcome pack.")
    end
    return view
end

-- ---------------------------------------------------------------------------
-- Drives and the thank-you wall
-- ---------------------------------------------------------------------------
local function BuildDrives(panel)
    local view = NewView(panel, 0.55)
    local drives = NewCard(view, "Drives & goals", "Shared goals the whole guild can chip in to. Every gold gift to a drive moves its bar.")
    local wall = NewCard(view, "Thank-you wall", "Notes of thanks from members. Naming someone also gives them Kudos in their folder.")
    SplitCards(view, drives, wall)
    drives.list = NewList(drives, 78)
    wall.list = NewList(wall, 78)
    drives:AddAction("New drive", "|cffd4af37", 90, function() ns.ShowForm("GIVE_DRIVE_NEW") end)
    wall:AddAction("Say thanks", "|cff44ff88", 100, function() ns.ShowForm("GIVE_THANKS") end)
    view.newDrive = drives.actions[1]

    function view:Refresh()
        local officer = IsOfficer()
        self.newDrive:SetShown(officer or G.IsSample())
        local store = G.Store()
        local list = {}
        for _, drive in ipairs(store.drives) do list[#list + 1] = drive end
        table.sort(list, function(a, b)
            if (a.closed and 1 or 0) ~= (b.closed and 1 or 0) then return not a.closed end
            return (a.stamp or 0) > (b.stamp or 0)
        end)
        drives.list:Fill(list, function(row, drive)
            local raised = G.DriveRaised(drive.id)
            local pct = drive.goal > 0 and math.min(1, raised / drive.goal) or 0
            row.title:SetText((drive.closed and GREY or "|cfff0e2c6") .. drive.title .. "|r" .. (drive.closed and (GREY .. "  (closed)|r") or ""))
            row.sub:SetText(GOLD .. G.MoneyText(raised) .. "|r" .. GREY .. " of " .. G.MoneyText(drive.goal) .. "  (" .. math.floor(pct * 100) .. "%)  -  started by " .. tostring(drive.by) .. "|r")
            local bar = row:EnsureBar()
            bar:SetValue(pct)
            bar:SetStatusBarColor(pct >= 1 and 0.27 or 0.83, pct >= 1 and 1 or 0.69, pct >= 1 and 0.53 or 0.22, 1)
            bar:Show()
            local buttons = {}
            if not drive.closed then
                buttons[#buttons + 1] = { text = "Give", color = "|cff44ff88", width = 50, fn = function() ns.ShowForm("GIVE_GIFT", nil, { drive = drive.id, driveTitle = drive.title }) end }
            end
            if officer or G.IsSample() then
                buttons[#buttons + 1] = { text = drive.closed and "Reopen" or "Close", color = "|cffe5b84b", width = 58, fn = function() G.SetDriveClosed(drive, not drive.closed); Refresh() end }
            end
            row:SetButtons(buttons)
        end, "No drives yet. Officers can start one, for example a raid repair fund.")

        local notes = {}
        for i = 1, math.min(#store.thanks, 30) do notes[i] = store.thanks[i] end
        wall.list:Fill(notes, function(row, note)
            local target = (note.to and note.to ~= "") and note.to or "everyone"
            row.title:SetText("|cfff0e2c6" .. tostring(note.from) .. "|r " .. GREY .. "thanked|r |cfff0e2c6" .. target .. "|r")
            row.sub:SetText(GREY .. tostring(note.text) .. "|r")
            row.tip = tostring(note.from) .. " to " .. target .. " (" .. Age(note.stamp) .. "):\n" .. tostring(note.text)
            row:SetButtons({})
        end, "No notes yet. Say thanks to someone who helped you.")
    end
    return view
end

-- ---------------------------------------------------------------------------
-- Welcome packs
-- ---------------------------------------------------------------------------
local function BuildPacks(panel)
    local view = NewView(panel, 0.5)
    local recruits = NewCard(view, "New recruits", "Members who joined in the last two weeks and have no pack yet. Pick one to see what a starter pack for their level holds.")
    local contents = NewCard(view, "Starter pack", "Suggested from the recruit's level and class. Items the guild bank cannot cover are skipped when you queue the pack.")
    SplitCards(view, recruits, contents)
    recruits.list = NewList(recruits, 78)
    contents.list = NewList(contents, 78)
    view.selected = nil

    function view:Refresh()
        local officer = IsOfficer()
        local list = G.Recruits()
        local current
        for _, r in ipairs(list) do if r.name == self.selected then current = r end end
        if not current then current = list[1]; self.selected = current and current.name or nil end
        recruits.list:Fill(list, function(row, r)
            local pack = G.PackFor(r.level, r.classFile)
            row.title:SetText((r == current and GOLD or "|cfff0e2c6") .. r.name .. "|r  " .. GREY .. "level " .. (r.level or "?") .. " " .. ClassName(r.classFile) .. "|r")
            row.sub:SetText(GREY .. "joined " .. Age(r.joined) .. "  -  " .. pack.title .. "|r")
            row:SetScript("OnMouseUp", function() view.selected = r.name; view:Refresh() end)
            local buttons = {}
            if officer or G.IsSample() then
                buttons[1] = { text = "Queue pack", color = "|cff44ff88", width = 84, fn = function()
                    local queued = G.QueuePack(r)
                    print("|cffe5b84b[The Red Book]|r " .. (queued > 0 and ("Queued " .. queued .. " hand-out" .. (queued == 1 and "" or "s") .. " for " .. r.name .. ". See Bank > Hand-outs.")
                        or "The guild bank holds nothing from this pack right now."))
                    Refresh()
                end }
            end
            row:SetButtons(buttons)
        end, "No recent recruits without a pack. When someone joins the guild they appear here, and officers get a reminder.")

        local stock = G.Stock()
        local items = {}
        if current then for _, item in ipairs(G.PackFor(current.level, current.classFile).items) do items[#items + 1] = item end end
        contents.list:Fill(items, function(row, item)
            local entry = G.FindStock(stock, item[1], true)
            row.title:SetText("|cfff0e2c6x" .. item[2] .. " " .. item[1] .. "|r")
            row.sub:SetText(entry and (GREEN .. "in stash x" .. entry.qty .. "|r") or (RED .. "not in stash|r"))
            row:SetButtons({})
        end, "Pick a recruit on the left.")
    end
    return view
end

-- ---------------------------------------------------------------------------
-- Panel and dispatch
-- ---------------------------------------------------------------------------
local TITLES = {
    GIFTS = "Guild Bank - Gifts & Generosity",
    HANDOUTS = "Guild Bank - Hand-outs",
    DRIVES = "Guild Bank - Drives & Thanks",
    PACKS = "Guild Bank - Welcome Packs",
}
local BUILDERS = { GIFTS = BuildGifts, HANDOUTS = BuildHandouts, DRIVES = BuildDrives, PACKS = BuildPacks }

local function EnsurePanel(f)
    if f.givingPanel then return f.givingPanel end
    local p = ns.CreateCard(f, TITLES.GIFTS, 0, 0)
    ns.ApplySubpanelGeometry(p, f)
    p:SetBackdropColor(0.055, 0.058, 0.070, 1)
    p.views = {}
    p.sample = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.sample:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -14)
    p.sample:SetJustifyH("RIGHT")
    p.sample:SetText("|cffffcc66Sample data|r |cff8e887e- nothing here is real or synced (/rbbank sample)|r")
    f.givingPanel = p
    return p
end

function ns.RenderGivingTab(f, filt)
    if not BUILDERS[filt] then return end
    local p = EnsurePanel(f)
    p:Show()
    p.title:SetText(GOLD .. TITLES[filt] .. "|r")
    p.sample:SetShown(G.IsSample())
    if not p.views[filt] then p.views[filt] = BUILDERS[filt](p) end
    for key, view in pairs(p.views) do view:SetShown(key == filt) end
    p.views[filt]:Refresh()
end

function ns.RefreshGivingView()
    local f = ns.bookFrame
    if f and f.givingPanel and f.givingPanel:IsShown() and not f.compact and ns.mainPage == "BANK" and FILTERS[ns.currentFilter or ""] then
        ns.RenderGivingTab(f, ns.currentFilter)
    end
end

function ns.HideGivingPanels(f)
    if f and f.givingPanel then f.givingPanel:Hide() end
end

ns.givingFilters = FILTERS

SLASH_REDBOOKGIVE1 = "/rbgive"
SlashCmdList["REDBOOKGIVE"] = function()
    if ns.CreateBookUI then ns.CreateBookUI() end
    ns.mainPage, ns.currentFilter = "BANK", "GIFTS"
    if ns.bookFrame then ns.bookFrame:Show(); ns.bookFrame:RefreshPages() end
end
