local addonName, ns = ...

-- Roster > Leaderboards: two boards side by side, each ranking the guild on one statistic from the game's own Statistics page, with a
-- searchable picker; plus a small Top 10 applet on the Hearth page. The numbers and the sharing are in RedBook_Leaderboard.lua (ns.Lead).
-- Built on the shared list helpers (ns.ListKit) like Roster > Recruitment.

local L = ns.Lead
local Kit = ns.ListKit
local GOLD, GREY, GREEN, RED, BLUE = "|cffd4af37", "|cff8e887e", "|cff44ff88", "|cffff5555", "|cff88ccff"

local function Say(text) print("|cffd9383a[The Red Book]|r " .. tostring(text)) end

local function ClassRGB(className)
    local color = className and RAID_CLASS_COLORS and RAID_CLASS_COLORS[className]
    if color then return color.r, color.g, color.b end
    return 0.83, 0.69, 0.22
end

local function ClassHex(className)
    local r, g, b = ClassRGB(className)
    return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
end

-- name -> { level, online, class } from the guild roster (the row's colour and level)
local function RosterInfo()
    local map = {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, level, _, _, _, _, online, _, className = GetGuildRosterInfo(i)
        if full then map[ns.CleanName(full)] = { level = tonumber(level) or 0, online = online and true or false, class = className } end
    end
    local me = ns.CleanName(ns.GetPlayerFullName())
    if not map[me] then map[me] = { level = UnitLevel and UnitLevel("player") or 0, online = true, class = select(2, UnitClass("player")) } end
    return map
end

-- ---------------------------------------------------------------------------
-- The statistic picker
-- ---------------------------------------------------------------------------
local PICK_ROW = 26

local function SubtreeCount(tree, avail, cat, memo)
    if memo[cat.id] then return memo[cat.id] end
    local n = 0
    for _, id in ipairs(cat.stats) do if avail[id] then n = n + 1 end end
    for _, child in ipairs(tree.children[cat.id] or {}) do n = n + SubtreeCount(tree, avail, child, memo) end
    memo[cat.id] = n
    return n
end

-- What the picker lists: matches for the search text, else the categories (and statistics) under the current category.
local function PickerEntries(pk)
    local out = {}
    local query = strtrim(pk.query or "")
    local tree = L.Tree()
    if query ~= "" or #tree.cats == 0 then
        for _, hit in ipairs(L.Search(query, 120)) do out[#out + 1] = { kind = "stat", id = hit.id, name = hit.name, count = hit.count, note = hit.category } end
        return out
    end
    local avail = L.Available()
    local memo = {}
    if pk.cat ~= -1 then out[1] = { kind = "back" } end
    for _, cat in ipairs(tree.children[pk.cat] or {}) do
        local n = SubtreeCount(tree, avail, cat, memo)
        if n > 0 then out[#out + 1] = { kind = "cat", id = cat.id, name = cat.name, count = n } end
    end
    local here = tree.byId[pk.cat]
    if here then
        for _, id in ipairs(here.stats) do
            if avail[id] then out[#out + 1] = { kind = "stat", id = id, name = L.StatName(id), count = avail[id] } end
        end
    end
    return out
end

local function RenderPicker(pk)
    local entries = PickerEntries(pk)
    local current = L.BoardStat(pk.board)
    pk.child:SetHeight(math.max(1, #entries * PICK_ROW))
    for i, entry in ipairs(entries) do
        local row = pk.rows[i]
        if not row then
            row = ns.MakeFlatBtn(pk.child, 100, PICK_ROW - 2, "", "|cfff0e2c6")
            row:SetPoint("TOPLEFT", pk.child, "TOPLEFT", 0, -(i - 1) * PICK_ROW)
            row:SetPoint("TOPRIGHT", pk.child, "TOPRIGHT", 0, -(i - 1) * PICK_ROW)
            row.txt:ClearAllPoints()
            row.txt:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -7)
            row.txt:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -7)
            row.txt:SetJustifyH("LEFT"); row.txt:SetWordWrap(false); row.txt:SetMaxLines(1)
            pk.rows[i] = row
        end
        if entry.kind == "back" then
            row.txt:SetText(BLUE .. "< Back|r")
        elseif entry.kind == "cat" then
            row.txt:SetText(GOLD .. "> |r|cfff0e2c6" .. entry.name .. "|r  " .. GREY .. "(" .. entry.count .. ")|r")
        else
            local picked = entry.id == current
            row.txt:SetText((picked and GREEN or "|cfff0e2c6") .. entry.name .. "|r  " .. GREY .. "(" .. entry.count .. " sharing" ..
                ((entry.note and entry.note ~= "") and ("  -  " .. entry.note) or "") .. ")|r")
        end
        row:SetScript("OnClick", function()
            if entry.kind == "back" then
                local tree = L.Tree()
                local here = tree.byId[pk.cat]
                pk.cat = here and tree.byId[here.parent] and here.parent or -1
                pk.scroll:SetVerticalScroll(0)
                RenderPicker(pk)
            elseif entry.kind == "cat" then
                pk.cat = entry.id
                pk.scroll:SetVerticalScroll(0)
                RenderPicker(pk)
            else
                L.SetBoardStat(pk.board, entry.id)
                pk:Hide()
                if ns.RefreshLeaderboardView then ns.RefreshLeaderboardView() end
            end
        end)
        row:Show()
    end
    for i = #entries + 1, #pk.rows do pk.rows[i]:Hide() end
    pk.empty:SetText(#entries == 0 and (GREY .. "Nothing matches. Only statistics that at least one sharing guildmate has a number for are listed.|r") or "")
    if pk.scroll.redBookRefreshScrollbar then pk.scroll:redBookRefreshScrollbar() end
end

local function EnsurePicker()
    if ns.leadPicker then return ns.leadPicker end
    local pk = ns.MakeFlatBox(UIParent, 0.06, 0.06, 0.08, 0.99, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    pk:SetSize(400, 460); pk:SetPoint("CENTER", 0, 40)
    pk:SetFrameStrata("DIALOG"); pk:SetFrameLevel(470); pk:EnableMouse(true)
    ns.ConfigureInternalPopover(pk)
    pk.rows, pk.cat, pk.query, pk.board = {}, -1, "", 1
    pk.title = pk:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pk.title:SetPoint("TOPLEFT", 14, -12); pk.title:SetPoint("TOPRIGHT", -14, -12)
    pk.title:SetJustifyH("LEFT"); pk.title:SetWordWrap(false)
    pk.search = CreateFrame("EditBox", nil, pk, "BackdropTemplate")
    pk.search:SetPoint("TOPLEFT", 14, -40); pk.search:SetPoint("TOPRIGHT", -14, -40)
    pk.search:SetHeight(24)
    pk.search:SetAutoFocus(false); pk.search:SetMaxLetters(40)
    pk.search:SetFontObject(GameFontHighlightSmall)
    pk.search:SetTextInsets(8, 8, 0, 0)
    pk.search:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    pk.search:SetBackdropColor(0.13, 0.14, 0.17, 1)
    pk.search:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    pk.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    ns.AddEditHint(pk.search, "Search statistics, e.g. deaths, quests, fish")
    pk.search:SetScript("OnTextChanged", function(self)
        pk.query = self:GetText() or ""
        pk.scroll:SetVerticalScroll(0)
        RenderPicker(pk)
    end)
    pk.scroll = CreateFrame("ScrollFrame", nil, pk)
    pk.scroll:SetPoint("TOPLEFT", 14, -72)
    pk.scroll:SetPoint("BOTTOMRIGHT", -14, 46)
    pk.scroll:EnableMouseWheel(true)
    pk.child = CreateFrame("Frame", nil, pk.scroll)
    pk.child:SetSize(1, 1)
    pk.scroll:SetScrollChild(pk.child)
    ns.StyleScrollFrame(pk.scroll)
    pk.empty = pk.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pk.empty:SetPoint("TOPLEFT", 4, -6); pk.empty:SetPoint("TOPRIGHT", -4, -6)
    pk.empty:SetJustifyH("LEFT"); pk.empty:SetJustifyV("TOP"); pk.empty:SetWordWrap(true)
    pk.close = ns.MakeFlatBtn(pk, 80, 24, "Close", "|cfff0e2c6")
    pk.close:SetPoint("BOTTOMRIGHT", -14, 12)
    pk.close:SetScript("OnClick", function() pk:Hide() end)
    pk.note = pk:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pk.note:SetPoint("BOTTOMLEFT", 14, 16); pk.note:SetPoint("BOTTOMRIGHT", pk.close, "BOTTOMLEFT", -8, 0)
    pk.note:SetJustifyH("LEFT"); pk.note:SetWordWrap(false)
    pk.note:SetText(GREY .. "Pick a category, or type to search.|r")
    _G.RedBookLeaderPicker = pk
    tinsert(UISpecialFrames, "RedBookLeaderPicker")
    ns.leadPicker = pk
    return pk
end

function L.OpenPicker(board)
    local pk = EnsurePicker()
    pk.board, pk.cat, pk.query = board, -1, ""
    pk.search:SetText("")
    pk.title:SetText(GOLD .. "Pick the statistic for board " .. board .. "|r")
    pk.scroll:SetVerticalScroll(0)
    RenderPicker(pk)
    pk:Show(); pk:Raise()
end

-- ---------------------------------------------------------------------------
-- The tab
-- ---------------------------------------------------------------------------
local function Refresh() if ns.RefreshLeaderboardView then ns.RefreshLeaderboardView() end end

local function FillBoard(card, index, roster)
    local statID = L.BoardStat(index)
    card.statID = statID
    if not statID then
        card.title:SetText(GOLD .. "Board " .. index .. "|r")
        card.blurb:SetText(GREY .. "Nothing to rank yet. Guildmates who run the Red Book share their numbers when they log in, and nobody has shared any so far. Press Ask the guild to request them.|r")
        card.list:Fill({}, function() end, "No numbers yet.")
        return
    end
    local rows = L.Board(statID)
    local cat = L.Tree().byStat[statID]
    card.title:SetText(GOLD .. L.StatName(statID) .. "|r")
    card.blurb:SetText(GREY .. (cat and (cat.name .. "  -  ") or "") .. #rows .. " character" .. (#rows == 1 and "" or "s") .. " with a number. Pick statistic ranks something else.|r")
    local top = rows[1] and rows[1].value or 1
    card.list:Fill(rows, function(row, rec, i)
        local info = roster[rec.name] or {}
        local rank = i == 1 and GOLD or GREY
        row.title:SetText(rank .. i .. ".|r  " .. ClassHex(info.class) .. rec.name .. "|r" .. (rec.isMe and (GOLD .. "  (you)|r") or ""))
        local level = info.level and info.level > 0 and ("Level " .. info.level .. (info.online and "  -  online" or "")) or "not in the guild list"
        row.sub:SetText(GREY .. level .. "|r")
        row.tip = rec.name .. "\n" .. L.StatName(statID) .. ": " .. L.Format(statID, rec.value) .. "\nRank " .. i .. " of " .. #rows
        if not row.value then
            row.value = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.value:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
            row.value:SetJustifyH("RIGHT")
        end
        row.value:ClearAllPoints()
        row.value:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -9)
        row.value:SetText(GOLD .. L.Format(statID, rec.value) .. "|r")
        local bar = row:EnsureBar()
        row:SetButtons({})
        row.title:ClearAllPoints()
        row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -5)
        row.title:SetPoint("TOPRIGHT", row, "TOPRIGHT", -110, -5)
        row.sub:ClearAllPoints()
        row.sub:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -21)
        row.sub:SetPoint("TOPRIGHT", row, "TOPRIGHT", -110, -21)
        row.value:ClearAllPoints()
        row.value:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -7)
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 10, 3)
        bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 3)
        bar:SetHeight(4)
        local r, g, b = ClassRGB(info.class)
        bar:SetStatusBarColor(r, g, b, 0.9)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(math.max(0.02, rec.value / top))
        bar:Show()
        if rec.isMe then row:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        else row:SetBackdropBorderColor(0.22, 0.20, 0.17, 1) end
    end, "Nobody has shared a number for this yet.")
end

local function EnsurePanel(f)
    if f.leadPanel then return f.leadPanel end
    local p = ns.CreateCard(f, "Roster - Leaderboards", 0, 0)
    ns.ApplySubpanelGeometry(p, f)
    p:SetBackdropColor(0.055, 0.058, 0.070, 1)
    p.summary = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.summary:SetPoint("TOPLEFT", p.title, "TOPRIGHT", 12, -1)
    p.summary:SetJustifyH("LEFT"); p.summary:SetWordWrap(false)
    p.shareBtn = ns.MakeFlatBtn(p, 130, 22, "Sharing", GREEN)
    p.shareBtn:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -8)
    p.shareBtn:SetScript("OnClick", function() L.SetSharing(not L.Sharing()); Refresh() end)
    p.shareBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Share my numbers", 1, 0.95, 0.78)
        GameTooltip:AddLine("When on, your own Statistics page numbers are shared with guildmates who run the Red Book so you appear on their boards. Only your own numbers are ever sent. Turn it off and your row disappears from their boards.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.shareBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    p.askBtn = ns.MakeFlatBtn(p, 110, 22, "Ask the guild", "|cff88ccff")
    p.askBtn:SetPoint("TOPRIGHT", p.shareBtn, "TOPLEFT", -6, 0)
    p.askBtn:SetScript("OnClick", function()
        if L.Now() - (L.lastAsk or -1e9) < 60 then Say("You asked a moment ago. Guildmates answer within about half a minute."); return end
        L.lastAsk = L.Now()
        if IsInGuild() then ns.QueueGuildSync("LB_ASK") end
        Say("Asked the guild for fresh numbers. Boards fill in as guildmates answer.")
    end)
    local view = Kit.NewView(p, 0.5)
    p.boards = {}
    for i = 1, 2 do
        local card = Kit.NewCard(view, "", "")
        card.list = Kit.NewList(card, 74)
        card.pick = card:AddAction("Pick statistic", GREEN, 120, function() L.OpenPicker(i) end)
        card.title:ClearAllPoints()
        card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -12)
        card.title:SetPoint("TOPRIGHT", card, "TOPRIGHT", -150, -12)
        card.title:SetWordWrap(false); card.title:SetMaxLines(1)
        p.boards[i] = card
    end
    Kit.SplitCards(view, p.boards[1], p.boards[2])
    view:Show()
    p.view = view
    f.leadPanel = p
    return p
end

function ns.RenderLeaderboardTab(f)
    local p = EnsurePanel(f)
    p:Show()
    p.title:SetText(GOLD .. "Roster - Leaderboards|r")
    if L.Now() - (L.lastOwnRead or -1e9) > 60 then L.lastOwnRead = L.Now(); L.RefreshOwn() end
    local roster = RosterInfo()
    FillBoard(p.boards[1], 1, roster)
    FillBoard(p.boards[2], 2, roster)
    p.summary:SetText(GREY .. L.Sharers() .. " character" .. (L.Sharers() == 1 and "" or "s") .. " sharing" .. "|r")
    p.shareBtn.txt:SetText(L.Sharing() and (GREEN .. "Sharing: on|r") or (RED .. "Sharing: off|r"))
end

function ns.HideLeaderboardPanels(f)
    if f and f.leadPanel then f.leadPanel:Hide() end
end

-- ---------------------------------------------------------------------------
-- Top 10 on the Hearth page
-- ---------------------------------------------------------------------------
ns.HEARTH_LEADERBOARD_H = 108

function ns.BuildHallLeaderboard(panel)
    if panel.lbCard then return panel.lbCard end
    local card = ns.MakeFlatBox(panel, 0.070, 0.075, 0.090, 0.98, 0.35, 0.30, 0.22, 1)
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.title:SetPoint("TOPLEFT", 12, -10)
    card.title:SetText("|cffe5b84bTop 10|r")
    card.stat = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.stat:SetPoint("TOPLEFT", card.title, "TOPRIGHT", 10, -1)
    card.stat:SetPoint("TOPRIGHT", card, "TOPRIGHT", -100, -11)
    card.stat:SetJustifyH("LEFT"); card.stat:SetWordWrap(false); card.stat:SetMaxLines(1)
    card.full = ns.MakeFlatBtn(card, 84, 20, "Full board", "|cffd4af37")
    card.full:SetPoint("TOPRIGHT", -10, -8)
    card.full:SetScript("OnClick", function()
        ns.mainPage, ns.currentFilter = "ROSTER", "LEADERBOARD"
        if ns.bookFrame then ns.bookFrame:RefreshPages() end
    end)
    card.cells = {}
    for i = 1, 10 do
        local fs = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        local y = -32 - ((i - 1) % 5) * 15
        if i <= 5 then
            fs:SetPoint("TOPLEFT", card, "TOPLEFT", 12, y); fs:SetPoint("TOPRIGHT", card, "TOP", -8, y)
        else
            fs:SetPoint("TOPLEFT", card, "TOP", 8, y); fs:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, y)
        end
        fs:SetJustifyH("LEFT"); fs:SetWordWrap(false); fs:SetMaxLines(1)
        card.cells[i] = fs
    end
    card.empty = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.empty:SetPoint("TOPLEFT", 12, -34); card.empty:SetPoint("TOPRIGHT", -12, -34)
    card.empty:SetJustifyH("LEFT"); card.empty:SetWordWrap(true)
    panel.lbCard = card
    return card
end

function ns.RefreshHallLeaderboard(panel)
    local card = panel and panel.lbCard
    if not card then return end
    local statID = L.BoardStat(1)
    local rows = statID and L.Board(statID) or {}
    local roster = RosterInfo()
    card.stat:SetText(statID and (GREY .. L.StatName(statID) .. "|r") or "")
    for i, fs in ipairs(card.cells) do
        local rec = rows[i]
        if rec then
            local info = roster[rec.name] or {}
            fs:SetText((i == 1 and GOLD or GREY) .. i .. ".|r " .. ClassHex(info.class) .. rec.name .. "|r  " .. GOLD .. L.Format(statID, rec.value) .. "|r")
            fs:Show()
        else
            fs:SetText(""); fs:Hide()
        end
    end
    card.empty:SetText(#rows == 0 and (GREY .. "No numbers yet. Guildmates who run the Red Book share them when they log in.|r") or "")
end

function ns.RefreshLeaderboardView()
    local f = ns.bookFrame
    if not (f and f:IsShown()) or f.compact then return end
    if f.leadPanel and f.leadPanel:IsShown() and ns.mainPage == "ROSTER" and ns.currentFilter == "LEADERBOARD" then ns.RenderLeaderboardTab(f) end
    if f.guildHallPanel and f.guildHallPanel:IsShown() and ns.RefreshHallLeaderboard then ns.RefreshHallLeaderboard(f.guildHallPanel) end
    local pk = ns.leadPicker
    if pk and pk:IsShown() then RenderPicker(pk) end
end

ns.tourExtras = ns.tourExtras or {}
table.insert(ns.tourExtras, {
    name = "Leaderboard statistic picker",
    open = function() L.OpenPicker(1) end,
    frame = function() return ns.leadPicker end,
    close = function() if ns.leadPicker then ns.leadPicker:Hide() end end,
})

SLASH_REDBOOKBOARD1 = "/rbboard"
SlashCmdList["REDBOOKBOARD"] = function()
    if ns.CreateBookUI then ns.CreateBookUI() end
    ns.mainPage, ns.currentFilter = "ROSTER", "LEADERBOARD"
    local f = ns.bookFrame
    if f then f:Show(); f:RefreshPages() end
end
