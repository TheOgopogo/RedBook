local addonName, ns = ...

function ns.AttachPageRenderer(f)
    if f.mainPanel then return end
    local p = ns.MakeFlatBox(f, 0.06, 0.06, 0.08, 0.98, 0.24, 0.22, 0.19, 1)
    ns.ApplySubpanelGeometry(p, f)
    f.mainPanel = p; f.lines = {}; f.dynBtns = {}
    f.dashboardCards = f.dashboardCards or {}
    f.dashboardScrollers = f.dashboardScrollers or {}

    local function RenderGuildCalendar(calendarFrame)
        ns.InitDB()
        ns.SetSectionTitle(calendarFrame, "|cffe5b84bGuild Calendar|r |cff8e887e(Raid events and guild activity)|r")
        if not calendarFrame.calendarPanel then
            calendarFrame.calendarPanel = ns.CreateCard(calendarFrame, "", 0, 0)
            ns.ApplySubpanelGeometry(calendarFrame.calendarPanel, calendarFrame)
        end

        local panel = calendarFrame.calendarPanel
        panel:Show()
        panel:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1
        })
        panel:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
        panel:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)

        if not panel.header then
            panel.header = CreateFrame("Frame", nil, panel, "BackdropTemplate")
            panel.header:SetPoint("TOPLEFT", 12, -12)
            panel.header:SetPoint("TOPRIGHT", -12, -12)
            panel.header:SetHeight(42)
            panel.header:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            panel.header:SetBackdropColor(18 / 255, 20 / 255, 26 / 255, 1)
            panel.header:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)

            panel.monthTitle = panel.header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            panel.monthTitle:SetPoint("LEFT", 12, 0)
            panel.monthTitle:SetJustifyH("LEFT")

            panel.scheduleButton = ns.MakeFlatBtn(panel.header, 128, 24, "+ Schedule Event", "|cffd4af37")
            panel.scheduleButton:SetPoint("RIGHT", -8, 0)

            panel.grid = CreateFrame("Frame", nil, panel)
            panel.grid:SetPoint("TOPLEFT", 12, -66)
            panel.grid:SetPoint("BOTTOMLEFT", 12, 12)
            panel.grid:SetWidth(1)

            panel.eventsCard = ns.CreateCard(panel, "Upcoming Scheduled Events", 0, 0)
            panel.eventsCard:SetPoint("TOPRIGHT", -12, -66)
            panel.eventsCard:SetPoint("BOTTOMRIGHT", -12, 12)
            panel.eventsCard:SetWidth(1)
            panel.eventsCard.title:ClearAllPoints()
            panel.eventsCard.title:SetPoint("TOPLEFT", 12, -10)
            panel.eventsCard.scroll = CreateFrame("ScrollFrame", nil, panel.eventsCard)
            panel.eventsCard.scroll:SetPoint("TOPLEFT", 10, -34)
            panel.eventsCard.scroll:SetPoint("BOTTOMRIGHT", -10, 10)
            panel.eventsCard.scroll:EnableMouseWheel(true)
            panel.eventsCard.child = CreateFrame("Frame", nil, panel.eventsCard.scroll)
            panel.eventsCard.scroll:SetScrollChild(panel.eventsCard.child)
            panel.eventsCard.scroll:SetClipsChildren(true)
            ns.StyleScrollFrame(panel.eventsCard.scroll)
            panel.eventsCard.rows = {}
        end

        panel.scheduleButton:SetShown(ns.IsOfficer and ns.IsOfficer())
        panel.scheduleButton:SetScript("OnClick", function()
            ns.mainPage = "RAIDS"
            ns.currentFilter = "RAID"
            if ns.bookFrame then ns.bookFrame:RefreshPages() end
        end)

        local now = date("*t")
        local monthNames = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
        panel.monthTitle:SetText("|cffd4af37" .. monthNames[now.month] .. " " .. tostring(now.year) .. "|r")

        local panelWidth = panel:GetWidth()
        local available = math.max(420, panelWidth - 24)
        local eventsWidth = math.max(220, math.min(340, math.floor(available * 0.34)))
        local gridWidth = available - eventsWidth - 10
        panel.grid:SetWidth(gridWidth)
        panel.eventsCard:SetWidth(eventsWidth)

        if not panel.weekLabels then panel.weekLabels = {} end
        local dayNames = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
        local cellGap = 4
        local cellWidth = math.max(44, math.floor((gridWidth - cellGap * 6 - 8) / 7))
        local gridTop = panel.grid:GetHeight()
        local headerHeight = 24
        local availableHeight = math.max(180, gridTop)
        local rowHeight = math.max(42, math.floor((availableHeight - headerHeight - 8 - cellGap * 5) / 6))

        for i, name in ipairs(dayNames) do
            local label = panel.weekLabels[i]
            if not label then
                label = panel.grid:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                label:SetJustifyH("CENTER")
                panel.weekLabels[i] = label
            end
            label:SetPoint("TOPLEFT", 4 + (i - 1) * (cellWidth + cellGap), 0)
            label:SetWidth(cellWidth)
            label:SetText("|cffaaa38f" .. name .. "|r")
            label:Show()
        end

        if not panel.dayCells then panel.dayCells = {} end
        local first = time({ year = now.year, month = now.month, day = 1, hour = 12 })
        local firstWeekday = tonumber(date("%w", first)) + 1
        local last = time({ year = now.year, month = now.month + 1, day = 0, hour = 12 })
        local daysInMonth = tonumber(date("%d", last))

        for i = 1, 42 do
            local cell = panel.dayCells[i]
            if not cell then
                cell = CreateFrame("Frame", nil, panel.grid, "BackdropTemplate")
                cell:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                cell:SetBackdropColor(24 / 255, 26 / 255, 32 / 255, 1)
                cell:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                cell.day = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                cell.day:SetPoint("TOPRIGHT", -5, -5)
                cell.day:SetJustifyH("RIGHT")
                panel.dayCells[i] = cell
            end
            local col = ((i - 1) % 7)
            local row = math.floor((i - 1) / 7)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", 4 + col * (cellWidth + cellGap), -(headerHeight + row * (rowHeight + cellGap)))
            cell:SetSize(cellWidth, rowHeight)
            local day = i - firstWeekday + 1
            if day >= 1 and day <= daysInMonth then
                local marker = nil
                local events = RedBookDB.raidEvents or {}
                for _, event in ipairs(events) do
                    if event.start and event.start > 0 then
                        local et = date("*t", event.start)
                        if et.day == day and et.month == now.month and et.year == now.year then marker = event end
                    end
                end
                cell.day:SetText("|cfff0e2c6" .. tostring(day) .. "|r")
                cell:SetBackdropBorderColor(marker and ns.Palette.gold.r or 46 / 255,
                    marker and ns.Palette.gold.g or 50 / 255,
                    marker and ns.Palette.gold.b or 60 / 255, 1)
                cell:Show()
            else
                cell.day:SetText("")
                cell:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0.45)
                cell:Show()
            end
        end

        RedBookDB.raidEvents = RedBookDB.raidEvents or {}
        local events = {}
        for _, event in ipairs(RedBookDB.raidEvents) do events[#events + 1] = event end
        table.sort(events, function(a, b)
            return (a.start or 0) < (b.start or 0)
        end)

        panel.eventsCard.child:SetWidth(math.max(1, panel.eventsCard.scroll:GetWidth()))
        panel.eventsCard.child:SetHeight(math.max(panel.eventsCard.scroll:GetHeight(), #events * 52))
        for _, row in ipairs(panel.eventsCard.rows) do row:Hide() end
        if #events == 0 then
            if not panel.eventsCard.empty then
                panel.eventsCard.empty = panel.eventsCard.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                panel.eventsCard.empty:SetPoint("TOPLEFT", 8, -8)
                panel.eventsCard.empty:SetWidth(math.max(1, panel.eventsCard.scroll:GetWidth() - 16))
                panel.eventsCard.empty:SetJustifyH("LEFT")
            end
            panel.eventsCard.empty:SetText("|cffaaa38fNo upcoming raid or event is scheduled.|r")
            panel.eventsCard.empty:Show()
        else
            if panel.eventsCard.empty then panel.eventsCard.empty:Hide() end
            for i, event in ipairs(events) do
                if i > 8 then break end
                local row = panel.eventsCard.rows[i]
                if not row then
                    row = ns.CreateCard(panel.eventsCard.child, "", 0, 44)
                    row:SetPoint("TOPLEFT", 0, -((i - 1) * 52))
                    row:SetPoint("TOPRIGHT", 0, -((i - 1) * 52))
                    row.titleText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.titleText:SetPoint("TOPLEFT", 8, -6)
                    row.titleText:SetPoint("RIGHT", -8, 0)
                    row.titleText:SetJustifyH("LEFT")
                    row.dateText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.dateText:SetPoint("TOPLEFT", 8, -24)
                    row.dateText:SetPoint("RIGHT", -8, 0)
                    row.dateText:SetJustifyH("LEFT")
                    panel.eventsCard.rows[i] = row
                end
                row:Show()
                row.titleText:SetText("|cffd4af37" .. strtrim(tostring(event.title or "Guild Event")):gsub("|", "-") .. "|r")
                row.dateText:SetText("|cffaaa38f" .. (ns.RaidEventDateText and ns.RaidEventDateText(event) or "Date TBD") .. "|r")
            end
        end
        panel.eventsCard.scroll:SetVerticalScroll(0)
    end

    if not ns._redBookGuildSetupRoutesWrapped and ns.RefreshHallView then
        ns._redBookGuildSetupRoutesWrapped = true
        local refreshHallView = ns.RefreshHallView
        ns.RefreshHallView = function(hallFrame)
            local result = refreshHallView(hallFrame)
            local panel = hallFrame and hallFrame.guildHallPanel
            if panel and panel.cards then
                local setupCard = panel.cards[1]
                if setupCard and setupCard.rows then
                    local routes = {
                        { "Verify Officer Ranks", "ROSTER", "GUILD_ROSTER" },
                        { "Publish Guild Charter & Rules", "CAMP_FIRE", "RULES" },
                        { "Configure Squad Deployment Alerts", "CAMP_FIRE", "CALLS" },
                        { "Post a Welcome Notice", "CAMP_FIRE", "NOTICES" },
                        { "Verify Guild Bank Access", "BANK", "BANK" }
                    }
                    for i, route in ipairs(routes) do
                        local row = setupCard.rows[i]
                        if row then
                            local capturedRoute = route
                            row.label:SetText("|cfff0e2c6" .. route[1] .. "|r")
                            if not row.badge.done then
                                row.badge.done = true
                                row.badge:SetScript("OnClick", function()
                                    ns.mainPage = capturedRoute[2]
                                    ns.currentFilter = capturedRoute[3]
                                    if ns.bookFrame then ns.bookFrame:RefreshPages() end
                                end)
                            end
                        end
                    end
                end

                local chatCard = panel.cards[3]
                if chatCard and chatCard.scroll then
                    chatCard.scroll:SetClipsChildren(true)
                    if chatCard.child then chatCard.child:SetClipsChildren(true) end
                    ns.StyleScrollFrame(chatCard.scroll)
                end

                local wallCard = panel.cards[6]
                if wallCard then
                    if wallCard.scroll then
                        wallCard.scroll:SetClipsChildren(true)
                        if wallCard.child then wallCard.child:SetClipsChildren(true) end
                        ns.StyleScrollFrame(wallCard.scroll)
                    end
                    if wallCard.wallScroll then
                        wallCard.wallScroll:SetClipsChildren(true)
                        if wallCard.wallChild then wallCard.wallChild:SetClipsChildren(true) end
                        ns.StyleScrollFrame(wallCard.wallScroll)
                    end
                end
            end
            return result
        end
    end

    ns.RenderCalendarTab = RenderGuildCalendar

    local function ClearDynamic()
        for _, fs in ipairs(f.lines) do fs:Hide() end
        for _, b in ipairs(f.dynBtns) do b:Hide() end
    end

    local function ClearDashboard()
        for _, card in ipairs(f.dashboardCards or {}) do if card then card:Hide() end end
        for _, scr in ipairs(f.dashboardScrollers or {}) do if scr then scr:Hide() end end
    end

    local function NormalizeChronicleNav()
        if ns.mainPageSpecs and ns.mainPageSpecs.CHRONICLES then
            for _, item in ipairs(ns.mainPageSpecs.CHRONICLES) do
                if item.key == "RECENT" then
                    item.key = "KUDOS"
                    item.label = "Kudos"
                end
            end
        end
        if ns.currentFilter == "RECENT" then ns.currentFilter = "KUDOS" end
    end

    local function ApplyCalendarLayout(panel)
        if not panel then return end
        if panel.SetBackdrop then
            panel:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1
            })
            panel:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
            panel:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
        end
    end

    local function NormalizeBankPanel(frame)
        RedBookDB = RedBookDB or {}
        RedBookDB.bank = RedBookDB.bank or { tabs = {}, log = {}, requests = {}, gold = 0 }
        local panel = frame and frame.bankPanel
        if not panel or not panel.mainCard or not panel.rightCard then return end

        local mainCard = panel.mainCard
        local rightCard = panel.rightCard

        if not ns._redBookBankPagesWrapped then
            ns._redBookBankPagesWrapped = true
            local originalRefresh = ns.RefreshBankView
            if originalRefresh then
                ns.RefreshBankView = function(refreshFrame)
                    RedBookDB = RedBookDB or {}
                    RedBookDB.bank = RedBookDB.bank or { tabs = {}, log = {}, requests = {}, gold = 0 }
                    local result = originalRefresh(refreshFrame)
                    NormalizeBankPanel(refreshFrame or ns.bookFrame)
                    return result
                end
            end

            local originalSizeChanged = panel:GetScript("OnSizeChanged")
            panel:SetScript("OnSizeChanged", function(self, width, height)
                if originalSizeChanged then originalSizeChanged(self, width, height) end
                NormalizeBankPanel(frame)
            end)
        end

        panel:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
        mainCard:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
        rightCard:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
        panel:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
        mainCard:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
        rightCard:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)

        if not panel.bankStatus then
            panel.bankStatus = rightCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            panel.bankStatus:SetJustifyH("LEFT")
        end
        panel.bankStatus:ClearAllPoints()
        panel.bankStatus:SetPoint("RIGHT", panel.goldHeader or rightCard, panel.goldHeader and "RIGHT" or "TOPRIGHT", -12, panel.goldHeader and 0 or -40)
        panel.bankStatus:SetJustifyH("RIGHT")
        panel.bankStatus:SetText(panel.activeTab == 0
            and "|cffaaa38fViewing: All Tabs|r"
            or ("|cffaaa38fViewing: Tab " .. tostring(panel.activeTab) .. "|r"))

        if panel.goldValue then
            panel.goldValue:ClearAllPoints()
            panel.goldValue:SetPoint("TOPRIGHT", rightCard, "TOPRIGHT", -12, -12)
            panel.goldValue:SetFontObject(GameFontHighlight)
            panel.goldValue:SetWordWrap(false)
            panel.goldValue:SetJustifyH("RIGHT")
            local snap = ns.GetBankSnapshot and ns.GetBankSnapshot() or (RedBookDB and RedBookDB.bankSnapshot)
            local copper = tonumber(snap and snap.gold)
                or tonumber(RedBookDB and RedBookDB.bankGold)
                or 0
            copper = math.max(0, math.floor(copper))
            local gold = math.floor(copper / 10000)
            local silver = math.floor((copper % 10000) / 100)
            local cents = copper % 100
            panel.goldValue:SetText(string.format("|cffffffff%dg %ds %dc|r", gold, silver, cents))
        end

        if not panel.bankItemsEmpty then
            panel.bankItemsEmpty = mainCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            panel.bankItemsEmpty:SetJustifyH("CENTER")
            panel.bankItemsEmpty:SetJustifyV("MIDDLE")
            panel.bankItemsEmpty:SetText("|cffaaa38fNo guild bank snapshot cached yet. Open a Guild Bank in-game to sync tabs.|r")
        end
        panel.bankItemsEmpty:ClearAllPoints()
        panel.bankItemsEmpty:SetPoint("TOP", mainCard, "TOP", 0, -250)
        panel.bankItemsEmpty:SetWidth(math.max(180, mainCard:GetWidth() - 28))
        panel.bankItemsEmpty:SetWordWrap(true)

        if not panel.bankLogEmpty then
            panel.bankLogEmpty = rightCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            panel.bankLogEmpty:SetJustifyH("CENTER")
            panel.bankLogEmpty:SetJustifyV("MIDDLE")
            panel.bankLogEmpty:SetText("|cffaaa38fNo bank transactions recorded yet.|r")
        end
        panel.bankLogEmpty:ClearAllPoints()
        panel.bankLogEmpty:SetPoint("TOP", panel.logHeader, "BOTTOM", 0, -34)
        panel.bankLogEmpty:SetWidth(math.max(180, rightCard:GetWidth() - 28))
        panel.bankLogEmpty:SetWordWrap(true)

        local rightInner = math.max(180, rightCard:GetWidth() - 28)
        panel.bankStatus:SetWidth(math.floor(rightInner * 0.48))
        if panel.goldValue then
            panel.goldValue:SetWidth(math.max(120, rightInner - 150))
        end

        if panel.requestInput and panel.requestQty and panel.requestButton then
            panel.requestButton:ClearAllPoints()
            panel.requestButton:SetPoint("BOTTOMRIGHT", rightCard, "BOTTOMRIGHT", -14, 14)

            panel.requestQty:ClearAllPoints()
            panel.requestQty:SetPoint("RIGHT", panel.requestButton, "LEFT", -6, 0)
            panel.requestQty:SetWidth(50)

            panel.requestInput:ClearAllPoints()
            panel.requestInput:SetPoint("RIGHT", panel.requestQty, "LEFT", -6, 0)
            panel.requestInput:SetWidth(math.max(80, rightCard:GetWidth() - 178))
        end

        local requestMode = ns.mainPage == "BANK" and ns.currentFilter == "BANK_REQUESTS"
        panel.bankItemsEmpty:SetShown(false)

        local bankLog = ns.GetBankLog and ns.GetBankLog() or (RedBookDB and RedBookDB.bankLog)
        local hasLog = bankLog and #bankLog > 0
        panel.bankLogEmpty:SetShown(not requestMode and not hasLog)
    end

    local function HideRaidsEventsPanels()
        if f.raidPanel then f.raidPanel:Hide() end
        if f.calendarPanel then f.calendarPanel:Hide() end
        if f.dungeonPanel then f.dungeonPanel:Hide() end
        if f.pollPanel then f.pollPanel:Hide() end
        if ns.pollPopup then ns.pollPopup:Hide() end
        if ns.HideRaidPanels then ns.HideRaidPanels(f) end
        if ns.HideDungeonPanels then ns.HideDungeonPanels(f) end
    end

    local function ApplyRaidSignupLayout(p)
        if not p or not p.rosterCard then return end
        p.rosterCard:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1
        })
        p.rosterCard:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
        p.rosterCard:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)

        if p.rosterHeader then
            p.rosterHeader:ClearAllPoints()
            p.rosterHeader:SetPoint("TOPLEFT", 12, -10)
        end

        if p.rosterColumnHeaders then
            local rosterWidth = math.max(240, p.rosterCard:GetWidth() or 0)
            local rosterInnerWidth = rosterWidth - 20
            local columnWidth = math.floor((rosterInnerWidth - 30) / 4)
            for i, header in ipairs(p.rosterColumnHeaders) do
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", p.rosterCard, "TOPLEFT", 10 + ((i - 1) * (columnWidth + 6)), -36)
                header:SetWidth(columnWidth)
                header:SetJustifyH("CENTER")
            end
        end

        if p.rosterScroll then
            p.rosterScroll:ClearAllPoints()
            p.rosterScroll:SetPoint("TOPLEFT", 10, -56)
            p.rosterScroll:SetPoint("BOTTOMRIGHT", -10, 8)
            p.rosterScroll:SetClipsChildren(true)
            p.rosterScroll:EnableMouseWheel(true)
        end
    end

    local function RenderRaidEventView()
        HideRaidsEventsPanels()
        if ns.RenderRaidTab then ns.RenderRaidTab(f) end
        ApplyRaidSignupLayout(f.raidPanel)
    end

    if ns.RefreshRaidView and not ns.__redBookPagesRaidRefreshWrapped then
        local refreshRaidView = ns.RefreshRaidView
        ns.RefreshRaidView = function(viewFrame)
            refreshRaidView(viewFrame)
            if viewFrame and viewFrame.raidPanel then
                ApplyRaidSignupLayout(viewFrame.raidPanel)
            end
        end
        ns.__redBookPagesRaidRefreshWrapped = true
    end

    function ns.RenderDashboard(f)
        ns.SetSectionTitle(f, "|cffd4af37Hearth|r |cffaaa38fGuild overview|r")
        ClearDashboard()
        local p = f.mainPanel
        p:Show()

        local card_w, card_h = 310, 160
        local card_x1, card_x2 = 14, 334
        local card_y = -16

        local function MakeCard(x, y, w, h, title)
            local c = ns.CreateCard(p, title, w, h)
            c:SetPoint("TOPLEFT", x, y)
            c.rows = {}
            return c
        end

        f.dashboardCards[1] = MakeCard(card_x1, card_y, card_w, card_h, "By The Hearth (Online)")
        local onlineCard = f.dashboardCards[1]
        local onlineCount = 0
        for i = 1, GetNumGuildMembers() do
            local name, rank, rankIdx, level, exp, zone, note, offNote, online, status, class = GetGuildRosterInfo(i)
            if online and name then
                onlineCount = onlineCount + 1
                local row = onlineCard.rows[onlineCount] or onlineCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row:SetPoint("TOPLEFT", 10, -28 - (onlineCount - 1) * 18)
                row:SetWidth(285); row:SetJustifyH("LEFT")
                local classColor = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] or { r = 1, g = 1, b = 1 }
                local zoneTxt = zone ~= "" and (" in " .. zone) or ""
                row:SetText(string.format("|cff%02x%02x%02x%s|r %s%s", classColor.r * 255, classColor.g * 255, classColor.b * 255, name, rank, zoneTxt))
                row:Show(); onlineCard.rows[onlineCount] = row
                if onlineCount >= 7 then break end
            end
        end
        if onlineCount == 0 then
            local row = onlineCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row:SetPoint("TOPLEFT", 10, -40); row:SetText("|cffaaa38fNo members online|r")
            row:Show(); onlineCard.rows[1] = row
        end
        onlineCard:Show()

        f.dashboardCards[2] = MakeCard(card_x2, card_y, card_w, card_h, "Notice Board & Polls")
        local noticeCard = f.dashboardCards[2]
        local noticeIdx = 1
        for i = #RedBookDB.entries, 1, -1 do
            local e = RedBookDB.entries[i]
            if e and (e.cat == "Memory" or e.cat == "Note") then
                local row = noticeCard.rows[noticeIdx] or noticeCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row:SetPoint("TOPLEFT", 10, -28 - (noticeIdx - 1) * 18)
                row:SetWidth(285); row:SetJustifyH("LEFT"); row:SetWordWrap(false)
                local text = tostring(e.text or ""):sub(1, 36)
                if #(e.text or "") > 36 then text = text .. "..." end
                row:SetText(string.format("|cff888888%s|r  %s", e.ts or "", text))
                row:Show(); noticeCard.rows[noticeIdx] = row
                noticeIdx = noticeIdx + 1
                if noticeIdx > 7 then break end
            end
        end
        if noticeIdx == 1 then
            local row = noticeCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row:SetPoint("TOPLEFT", 10, -40); row:SetText("|cffaaa38fNo notices|r")
            row:Show(); noticeCard.rows[1] = row
        end
        if ns.activePoll then
            local pollRow = noticeCard.rows[8] or noticeCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            pollRow:SetPoint("TOPLEFT", 10, -28 - 7 * 18)
            pollRow:SetWidth(285); pollRow:SetJustifyH("LEFT")
            pollRow:SetText("|cffe5b84bPoll:|r " .. (ns.activePoll.q or "?"):sub(1, 32))
            pollRow:Show(); noticeCard.rows[8] = pollRow
        end
        noticeCard:Show()

        card_y = card_y - card_h - 14

        f.dashboardCards[3] = MakeCard(card_x1, card_y, card_w, card_h, "Groups & Dungeons")
        local groupCard = f.dashboardCards[3]
        local grpIdx = 1
        for i = #RedBookDB.entries, 1, -1 do
            local e = RedBookDB.entries[i]
            if e and e.cat and (e.cat:find("Dungeon") or e.cat:find("Boss")) then
                local row = groupCard.rows[grpIdx] or groupCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row:SetPoint("TOPLEFT", 10, -28 - (grpIdx - 1) * 18)
                row:SetWidth(285); row:SetJustifyH("LEFT"); row:SetWordWrap(false)
                local text = tostring(e.text or ""):sub(1, 32)
                if #(e.text or "") > 32 then text = text .. "..." end
                row:SetText(string.format("|cff88ccff%s|r  %s", e.cat, text))
                row:Show(); groupCard.rows[grpIdx] = row
                grpIdx = grpIdx + 1
                if grpIdx > 7 then break end
            end
        end
        if grpIdx == 1 then
            local row = groupCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row:SetPoint("TOPLEFT", 10, -40); row:SetText("|cffaaa38fNo active groups|r")
            row:Show(); groupCard.rows[1] = row
        end
        groupCard:Show()

        f.dashboardCards[4] = MakeCard(card_x2, card_y, card_w, card_h, "Recent Chronicles")
        local recentCard = f.dashboardCards[4]
        local recIdx = 1
        for i = #RedBookDB.entries, 1, -1 do
            if recIdx > 7 then break end
            local e = RedBookDB.entries[i]
            if e then
                local row = recentCard.rows[recIdx] or recentCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row:SetPoint("TOPLEFT", 10, -28 - (recIdx - 1) * 18)
                row:SetWidth(285); row:SetJustifyH("LEFT"); row:SetWordWrap(false)
                local text = tostring(e.text or ""):sub(1, 28)
                if #(e.text or "") > 28 then text = text .. "..." end
                row:SetText(string.format("|cff888888[%s]|r %s", e.ts or "", text))
                row:Show(); recentCard.rows[recIdx] = row
                recIdx = recIdx + 1
            end
        end
        recentCard:Show()
    end

    function ns.RenderChroniclesTab(f)
        NormalizeChronicleNav()
        ns.SetSectionTitle(f, "|cffe5b84bChronicles|r |cff8e887e(Guild memories and milestones)|r")
        if f.copyBtn and f.delBtn then
            f.copyBtn:ClearAllPoints()
            f.copyBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 24)
            f.delBtn:ClearAllPoints()
            f.delBtn:SetPoint("RIGHT", f.copyBtn, "LEFT", -8, 0)
        end
        if not f.chroniclePanel then
            local p = ns.MakeFlatBox(f, 0.055, 0.060, 0.070, 0.98, 0.42, 0.36, 0.24, 1)
            ns.ApplySubpanelGeometry(p, f)

            p.highlights = {}
            for i = 1, 3 do
                local card = ns.CreateCard(p, "", 0, 82)
                card:ClearAllPoints()
                if i == 1 then card:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -10)
                else card:SetPoint("TOPLEFT", p.highlights[i - 1], "TOPRIGHT", 6, 0) end
                card:SetHeight(82)
                card.title:SetPoint("TOPLEFT", 10, -8)
                card.body = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                card.body:SetPoint("TOPLEFT", 10, -34)
                card.body:SetPoint("TOPRIGHT", -10, -34)
                card.body:SetJustifyH("LEFT")
                card.body:SetWordWrap(true)
                p.highlights[i] = card
            end
            -- Thirds follow the panel's real width whenever it changes (never a width read at build time).
            p:SetScript("OnSizeChanged", function(_, width)
                local each = math.max(40, math.floor((width - 32) / 3))
                for _, card in ipairs(p.highlights) do card:SetWidth(each) end
            end)
            p.highlights[1]:SetWidth(math.max(40, math.floor(((p:GetWidth() or 0) - 32) / 3)))
            p.highlights[2]:SetWidth(p.highlights[1]:GetWidth()); p.highlights[3]:SetWidth(p.highlights[1]:GetWidth())

            p.postBar = ns.MakeFlatBox(p, 0.075, 0.080, 0.095, 0.98, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            p.postBar:SetPoint("TOPLEFT", 10, -100)
            p.postBar:SetPoint("TOPRIGHT", -10, -100)
            p.postBar:SetHeight(34)
            p.postInput = CreateFrame("EditBox", "RedBookChroniclePostInput", p.postBar, "BackdropTemplate")
            p.postInput:SetPoint("LEFT", 8, 0)
            p.postInput:SetSize(390, 24)
            p.postInput:SetAutoFocus(false)
            p.postInput:SetMaxLetters(220)
            p.postInput:SetFontObject(GameFontHighlightSmall)
            p.postInput:SetTextInsets(7, 7, 0, 0)
            p.postInput:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            p.postInput:SetBackdropColor(0.10, 0.10, 0.13, 1)
            p.postInput:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            p.postInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            p.postInput:SetScript("OnEnterPressed", function(self)
                local text = strtrim(self:GetText() or "")
                if text ~= "" then ns.AddEntry(ns.chroniclePostType or "Note", text, true, true, ns.selectedMember or nil); self:SetText(""); self:ClearFocus() end
            end)
            p.noteType = ns.CreatePillButton(p.postBar, 72, 24, "Note")
            p.noteType:SetPoint("LEFT", p.postInput, "RIGHT", 8, 0)
            p.adventureType = ns.CreatePillButton(p.postBar, 92, 24, "Adventure")
            p.adventureType:SetPoint("LEFT", p.noteType, "RIGHT", 6, 0)
            p.postButton = ns.MakeFlatBtn(p.postBar, 132, 24, "+ Add Chronicle Entry", "|cff44ff88")
            p.postButton:SetPoint("RIGHT", -8, 0)
            ns.chroniclePostType = ns.chroniclePostType or "Note"
            p.noteType:SetScript("OnClick", function() ns.chroniclePostType = "Note"; p.noteType:SetActive(true); p.adventureType:SetActive(false) end)
            p.adventureType:SetScript("OnClick", function() ns.chroniclePostType = "Adventure"; p.noteType:SetActive(false); p.adventureType:SetActive(true) end)
            p.postButton:SetScript("OnClick", function()
                local text = strtrim(p.postInput:GetText() or "")
                if text ~= "" then ns.AddEntry(ns.chroniclePostType or "Note", text, true, true, ns.selectedMember or nil); p.postInput:SetText(""); p.postInput:ClearFocus() end
            end)

            p.controls = ns.MakeFlatBox(p, 0.075, 0.078, 0.090, 0.99, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            p.controls:SetPoint("TOPLEFT", 10, -142)
            p.controls:SetPoint("TOPRIGHT", -10, -142)
            p.controls:SetHeight(34)
            p.hideDiscoveries = ns.MakeFlatBtn(p.controls, 22, 22, "", "|cfff0e2c6")
            p.hideDiscoveries:SetPoint("LEFT", 8, 0)
            p.hideDiscoveries.mark = p.hideDiscoveries:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            p.hideDiscoveries.mark:SetPoint("CENTER")
            p.hideDiscoveries.SetChecked = function(self, checked) self.checked = checked and true or false; self.mark:SetText(self.checked and "|cff44ff88X|r" or "") end
            p.hideDiscoveries.GetChecked = function(self) return self.checked and true or false end
            p.hideDiscoveries:SetChecked(RedBookDB.hideZoneDiscoveries or ns.chronicleHideZone == true)
            p.hideLabel = p.controls:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            p.hideLabel:SetPoint("LEFT", p.hideDiscoveries, "RIGHT", 6, 0)
            p.hideLabel:SetText("|cffaaa38fHide Zone Discoveries|r")
            p.search = CreateFrame("EditBox", "RedBookChronicleSearch", p.controls, "BackdropTemplate")
            p.search:SetPoint("RIGHT", -8, 0)
            p.search:SetSize(260, 24)
            p.search:SetAutoFocus(false)
            p.search:SetMaxLetters(100)
            p.search:SetFontObject(GameFontHighlightSmall)
            p.search:SetTextInsets(7, 7, 0, 0)
            p.search:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            p.search:SetBackdropColor(0.10, 0.10, 0.13, 1)
            p.search:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            p.memberHeader = p.controls:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            p.memberHeader:SetPoint("LEFT", p.hideLabel, "RIGHT", 14, 0)
            p.memberHeader:SetPoint("RIGHT", p.search, "LEFT", -12, 0)
            p.memberHeader:SetJustifyH("LEFT")
            p.memberHeader:SetMaxLines(1)
            p.memberHeader:SetWordWrap(false)
            p.memberPortrait = p.controls:CreateTexture(nil, "ARTWORK")
            p.memberPortrait:SetSize(26, 26)
            p.memberPortrait:SetPoint("LEFT", p.hideLabel, "RIGHT", 14, 0)
            p.memberHeader:ClearAllPoints()
            p.memberHeader:SetPoint("LEFT", p.memberPortrait, "RIGHT", 6, 0)
            p.memberHeader:SetPoint("RIGHT", p.search, "LEFT", -12, 0)

            local scroller = CreateFrame("ScrollFrame", nil, p)
            scroller:SetPoint("TOPLEFT", 10, -184)
            scroller:SetPoint("BOTTOMRIGHT", -10, 24)
            scroller:SetClipsChildren(true)
            scroller:EnableMouseWheel(true)
            scroller:SetScript("OnMouseWheel", function(self, delta)
                local maxScroll = math.max(0, p.child:GetHeight() - scroller:GetHeight())
                scroller:SetVerticalScroll(math.max(0, math.min(maxScroll, (scroller:GetVerticalScroll() or 0) - delta * 24)))
            end)

            p.child = CreateFrame("Frame", nil, scroller)
            p.child:SetWidth(1)
            p.child:SetClipsChildren(true)
            scroller:SetScrollChild(p.child)
            ns.StyleScrollFrame(scroller)
            scroller:SetClipsChildren(true)
            scroller:GetScrollChild():SetClipsChildren(true)
            p.scroller = scroller
            p.rows = {}
            f.chroniclePanel = p
        end

        local p = f.chroniclePanel
        p:Show()
        if ns.selectedMember then
            local headerName = ns.CleanName(ns.selectedMember)
            local rankName, level, zone, classFile = "", nil, "", nil
            if GetGuildRosterInfo then
                for memberIndex = 1, (GetNumGuildMembers() or 0) do
                    local fullName, memberRank, _, memberLevel, _, memberZone, _, _, _, _, memberClass = GetGuildRosterInfo(memberIndex)
                    if fullName and ns.CleanName(fullName):lower() == headerName:lower() then
                        rankName, level, zone, classFile = memberRank or "", memberLevel, memberZone or "", memberClass
                        break
                    end
                end
            end
            local classIcon = classFile and ("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            if classIcon then
                p.memberPortrait:SetTexture(classIcon)
            else
                p.memberPortrait:SetTexture("Interface\\Icons\\INV_Misc_Head_Human_01")
            end
            p.memberPortrait:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            p.memberHeader:SetText(string.format("|cffd4af37%s|r  |cffaaa38f%s|r  |cffaaa38fLevel %s|r  |cffaaa38f%s|r%s",
                headerName, rankName ~= "" and rankName or "Member", tostring(level or "?"), zone ~= "" and zone or "Unknown zone",
                ns.IsFoundingMember(headerName) and "  |cffd4af37[Founding Member]|r" or ""))
            p.memberHeader:Show()
            p.memberPortrait:Show()
        else
            p.memberHeader:SetText("|cffaaa38fGuild Chronicle Timeline|r")
            p.memberPortrait:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
            p.memberPortrait:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        for i, row in ipairs(p.rows) do
            if row then
                row:Hide()
                if row.HasScript and row:HasScript("OnClick") then row:SetScript("OnClick", nil) end
                if row.badge then row.badge:SetText("") end
                if row.name then row.name:SetText("") end
                if row.time then row.time:SetText("") end
                if row.body then row.body:SetText("") end
                if row.kudos then
                    if row.kudos.HasScript and row.kudos:HasScript("OnClick") then row.kudos:SetScript("OnClick", nil) end
                    row.kudos:Hide()
                end
            end
            p.rows[i] = row
        end
        p.child:Hide()
        p.scroller:SetVerticalScroll(0)
        p.child:Show()
        p.child:ClearAllPoints()
        p.child:SetPoint("TOPLEFT", 0, 0)
        p.child:SetWidth(p:GetWidth() - 20)

        local filt = ns.currentFilter or "ALL"
        local entries = {}
        local query = tostring(ns.chronicleSearch or ""):lower()
        local hideZone = RedBookDB.hideZoneDiscoveries == true
        for i = #RedBookDB.entries, 1, -1 do
            local e = RedBookDB.entries[i]
            if e then
                local cat = e.cat or ""
                if hideZone and (cat:find("Discover") or tostring(e.text or ""):match("^Discovered ")) then
                    e = nil
                end
            end
            if e then
                local cat = e.cat or ""
                if ns.selectedMember and ns.CleanName(e.char or ""):lower() ~= ns.CleanName(ns.selectedMember):lower() then
                    e = nil
                end
            end
            if e then
                local cat = e.cat or ""
                local ok = filt == "ALL" or filt == "RECENT"
                    or (filt == "KUDOS" and cat:find("Kudos"))
                    or (filt == "LOOT" and cat:find("Loot"))
                    or (filt == "BOSS" and cat:find("Boss"))
                    or (filt == "DUNGEON" and (cat:find("Dungeon") or cat:find("Boss")))
                    or (filt == "NOTES" and (cat:find("Memory") or cat:find("Kudos") or cat:find("Note") or cat:find("Roster") or cat:find("Adventure")))
                if ok and query ~= "" then
                    local haystack = tostring(e.char or "") .. " " .. tostring(e.cat or "") .. " " .. tostring(e.text or "") .. " " .. tostring(e.ts or "")
                    ok = haystack:lower():find(query, 1, true) ~= nil
                end
                if ok then table.insert(entries, e) end
            end
            if filt ~= "RECENT" and filt ~= "KUDOS" and #entries >= 60 then break end
            if (filt == "RECENT" or filt == "KUDOS") and #entries >= 15 then break end
        end

        p.hideDiscoveries:SetChecked(RedBookDB.hideZoneDiscoveries or ns.chronicleHideZone == true)
        p.hideDiscoveries:SetScript("OnClick", function()
            p.hideDiscoveries:SetChecked(not p.hideDiscoveries:GetChecked())
            ns.chronicleHideZone = p.hideDiscoveries:GetChecked()
            RedBookDB.hideZoneDiscoveries = p.hideDiscoveries:GetChecked()
            f:RefreshPages()
        end)
        p.search:SetText(ns.chronicleSearch or "")
        p.search:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                ns.chronicleSearch = strtrim(self:GetText() or "")
                f:RefreshPages()
            end
        end)
        p.noteType:SetActive((ns.chroniclePostType or "Note") == "Note")
        p.adventureType:SetActive((ns.chroniclePostType or "Note") == "Adventure")

        local latestDungeon, latestKudos
        for i = #RedBookDB.entries, 1, -1 do
            local e = RedBookDB.entries[i]
            if e then
                local cat = tostring(e.cat or "")
                if not latestDungeon and (cat:find("Dungeon") or cat:find("Boss")) then latestDungeon = e end
                if not latestKudos and cat:find("Kudos") then latestKudos = e end
            end
            if latestDungeon and latestKudos then break end
        end
        local newestGuildMember = nil
        if IsInGuild and IsInGuild() then
            for i = 1, GetNumGuildMembers() do
                local name, _, rankIndex, _, _, _, _, _, online = GetGuildRosterInfo(i)
                if name and (tonumber(rankIndex) or 99) >= 0 then newestGuildMember = { name = name, online = online } end
            end
        end
        p.highlights[1].title:SetText("|cffe5b84bLatest Dungeon/Boss Clear|r")
        p.highlights[1].body:SetText(latestDungeon and ("|cff88ccff" .. tostring(latestDungeon.text or "") .. "|r\n|cff888888" .. tostring(latestDungeon.ts or "") .. "|r") or "|cffaaa38fNo clears recorded|r")
        p.highlights[2].title:SetText("|cffe5b84bMost Recent Kudos|r")
        p.highlights[2].body:SetText(latestKudos and ("|cff44ff88" .. tostring(latestKudos.char or "?") .. "|r\n" .. tostring(latestKudos.text or "")) or "|cffaaa38fNo Kudos yet|r")
        p.highlights[3].title:SetText("|cffe5b84bNewest Guild Member|r")
        p.highlights[3].body:SetText(newestGuildMember and ("|cff88ccff" .. ns.CleanName(newestGuildMember.name) .. "|r  " .. (newestGuildMember.online and "|cff44ff88Online|r" or "|cff888888Offline|r")) or "|cffaaa38fNo guild roster|r")

        p.child:SetWidth(p:GetWidth() - 20)
        local cardHeight = 94
        p.child:SetHeight(math.max(p.scroller:GetHeight(), #entries * (cardHeight + 8)))
        if p.scroller then p.scroller:SetVerticalScroll(0) end
        for i = #p.rows, 1, -1 do
            if p.rows[i] then p.rows[i]:Hide() end
        end
        for i, e in ipairs(entries) do
            local card = p.rows[i]
            if not card or not card.badge then
                card = ns.MakeFlatBox(p.child, 28 / 255, 30 / 255, 36 / 255, 1, 46 / 255, 50 / 255, 60 / 255, 1)
                card.badge = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                card.badge:SetPoint("TOPLEFT", 12, -10)
                card.name = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                card.name:SetPoint("LEFT", card.badge, "RIGHT", 8, 0)
                card.time = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                card.time:SetPoint("TOPRIGHT", -12, -10)
                card.body = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                card.body:SetPoint("TOPLEFT", 12, -38)
                card.body:SetPoint("RIGHT", -88, 0)
                card.body:SetJustifyH("LEFT")
                card.body:SetWordWrap(true)
                card.kudos = ns.MakeFlatBtn(card, 74, 22, "+1 Kudos", "|cff44ff88")
                card.kudos:SetPoint("BOTTOMRIGHT", -10, 10)
                p.rows[i] = card
            end
            card:SetPoint("TOPLEFT", 0, -((i - 1) * (cardHeight + 8)))
            card:SetWidth(p.child:GetWidth())
            card:SetHeight(cardHeight)
            local cat = tostring(e.cat or "Note")
            local badge = "Note"
            if cat:find("Dungeon") then badge = "Dungeon Clear"
            elseif cat:find("Boss") then badge = "Boss Kill"
            elseif cat:find("Loot") then badge = "Loot"
            elseif cat:find("Kudos") then badge = "Kudos"
            elseif cat:find("Roster") or cat:find("Guild") then badge = "Guild Roster"
            elseif cat:find("Adventure") then badge = "Adventure"
            elseif cat:find("Memory") or cat:find("Note") then badge = "Note" end
            card.badge:SetText("|cffe5b84b[" .. badge .. "]|r")
            local cleanName = ns.CleanName(e.char or "?")
            local classColor
            if GetGuildRosterInfo then
                for memberIndex = 1, GetNumGuildMembers() do
                    local fullName, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(memberIndex)
                    if fullName and ns.CleanName(fullName):lower() == cleanName:lower() then
                        classColor = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
                        break
                    end
                end
            end
            if classColor then card.name:SetTextColor(classColor.r, classColor.g, classColor.b)
            else card.name:SetTextColor(0.88, 0.82, 0.66) end
            card.name:SetText(cleanName)
            card.time:SetText("|cff888888" .. tostring(e.ts or "") .. "|r")
            card.body:SetText(tostring(e.text or ""))
            card.kudos:SetScript("OnClick", function()
                e.kudos = (tonumber(e.kudos) or 0) + 1
                card.kudos.txt:SetText("|cff44ff88+1 Kudos (" .. e.kudos .. ")|r")
                ns.AddEntry("Kudos", "Kudos +1 for " .. cleanName .. ": " .. tostring(e.text or ""), true, true, cleanName)
            end)
            card.kudos:Show()
            card.kudos.txt:SetText("|cff44ff88+1 Kudos|r")
            if tonumber(e.kudos) and e.kudos > 0 then card.kudos.txt:SetText("|cff44ff88+1 Kudos (" .. e.kudos .. ")|r") end
            card:Show()
        end
    end

    local function GetBtn(idx, w, h, label, pref)
        local b = f.dynBtns[idx] or ns.MakeFlatBtn(p, w, h, label, pref)
        b:SetSize(w, h); b.txt:SetText((pref or "|cfff0e2c6") .. label .. "|r")
        f.dynBtns[idx] = b; return b
    end

    local function ApplyWorkshopLayout(f, subview)
        -- The Crafters panel lays itself out; this patcher only serves the old panel.
        if subview == "CRAFTERS" and f.crafterPanel and f.crafterPanel.isWorkshopHall then return end
        if subview == "CRAFTERS" then
            local panel = f.crafterPanel
            if panel then
                panel:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
                panel:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)

                if ns.selectedCrafter == nil then ns.selectedCrafter = "ALL" end
                for idx, row in ipairs(panel.mBtns or {}) do
                    local isAllRow = (idx == 1)
                    if isAllRow then
                        row.txt:SetText("|cffe5b84b*|r All Crafters")
                        row:SetScript("OnClick", function()
                            ns.selectedCrafter = "ALL"
                            ns.RenderCraftersTab(f)
                            ApplyWorkshopLayout(f, "CRAFTERS")
                        end)
                    end
                    local selected = isAllRow and ns.selectedCrafter == "ALL"
                    if not isAllRow then
                        local cleanName = tostring(row.txt and row.txt:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^[-+*] ", "")
                        cleanName = strtrim(cleanName)
                        selected = (cleanName == ns.selectedCrafter)
                    end
                    row:SetBackdropColor(selected and 0.19 or 0.09, selected and 0.145 or 0.09, selected and 0.075 or 0.10, 1)
                    row:SetBackdropBorderColor(selected and (212 / 255) or (46 / 255),
                        selected and (175 / 255) or (50 / 255),
                        selected and (55 / 255) or (60 / 255), 1)
                end

                if panel.rScroll then
                    panel.rScroll:SetClipsChildren(true)
                    ns.StyleScrollFrame(panel.rScroll)

                    if not panel.recipeSearch then
                        panel.recipeSearch = CreateFrame("EditBox", "RedBookCrafterRecipeSearch", panel, "BackdropTemplate")
                        panel.recipeSearch:SetSize(260, 24)
                        panel.recipeSearch:SetPoint("BOTTOMLEFT", panel.rScroll, "TOPLEFT", 0, 6)
                        panel.recipeSearch:SetAutoFocus(false)
                        panel.recipeSearch:SetMaxLetters(100)
                        panel.recipeSearch:SetFontObject(GameFontHighlightSmall)
                        panel.recipeSearch:SetTextInsets(7, 7, 0, 0)
                        panel.recipeSearch:SetBackdrop({
                            bgFile = "Interface\\Buttons\\WHITE8x8",
                            edgeFile = "Interface\\Buttons\\WHITE8x8",
                            edgeSize = 1
                        })
                        panel.recipeSearch:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
                        panel.recipeSearch:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                        panel.recipeSearch.inset = panel.recipeSearch:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        panel.recipeSearch.inset:SetPoint("LEFT", 7, 0)
                        panel.recipeSearch.inset:SetText("|cffaaa38fSearch recipe or profession|r")

                        panel.recipeSearch:SetScript("OnEditFocusGained", function(self)
                            if self.inset then self.inset:Hide() end
                            self:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
                        end)
                        panel.recipeSearch:SetScript("OnEditFocusLost", function(self)
                            if self:GetText() == "" and self.inset then self.inset:Show() end
                            self:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                        end)
                        panel.recipeSearch:SetScript("OnEscapePressed", function(self)
                            self:SetText("")
                            self:ClearFocus()
                        end)
                        panel.recipeSearch:SetScript("OnTextChanged", function(self)
                            local query = strtrim(self:GetText() or ""):lower()
                            if query == "" then
                                if self.inset then self.inset:Show() end
                            else
                                if self.inset then self.inset:Hide() end
                            end
                            if ns.RenderCraftersTab then
                                ns.RenderCraftersTab(f)
                                ApplyWorkshopLayout(f, "CRAFTERS")
                            end
                        end)
                    end
                    panel.recipeSearch:Show()

                    local query = strtrim(panel.recipeSearch:GetText() or ""):lower()
                    local allowedNames = {}
                    local selectedProfMap = (ns.selectedCrafter ~= "ALL") and RedBookDB.crafters[ns.selectedCrafter] or nil
                    if selectedProfMap then
                        for prof, recipes in pairs(selectedProfMap) do
                            if ns.craftFilterProf == "All" or ns.craftFilterProf == prof then
                                if type(recipes) == "table" then
                                    for rName, _ in pairs(recipes) do
                                        if not rName:match("^__") then allowedNames[rName:lower()] = true end
                                    end
                                end
                                allowedNames[prof:lower()] = true
                            end
                        end
                    end
                    local shownRows = 0
                    for _, row in ipairs(panel.rows or {}) do
                        if row:IsShown() then
                            local text = row.txt and row.txt:GetText() or ""
                            local haystack = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
                            local allowed = (ns.selectedCrafter == "ALL")
                            if not allowed and selectedProfMap then
                                for name, _ in pairs(allowedNames) do
                                    if haystack:find(name, 1, true) then allowed = true; break end
                                end
                            end
                            if query ~= "" then
                                row:SetShown(allowed and haystack:find(query, 1, true) ~= nil)
                            else
                                row:SetShown(allowed)
                            end
                        end
                        if row:IsShown() then
                            shownRows = shownRows + 1
                            row:ClearAllPoints()
                            row:SetPoint("TOPLEFT", 0, -(shownRows - 1) * 29)
                        end
                        row:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
                        row:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                        if not row.recipeSeparator then
                            row.recipeSeparator = row:CreateTexture(nil, "BORDER")
                            row.recipeSeparator:SetPoint("BOTTOMLEFT", 6, 0)
                            row.recipeSeparator:SetPoint("BOTTOMRIGHT", -6, 0)
                            row.recipeSeparator:SetHeight(1)
                            row.recipeSeparator:SetColorTexture(46 / 255, 50 / 255, 60 / 255, 1)
                        end
                        row.recipeSeparator:Show()
                    end
                    if panel.child then panel.child:SetHeight(math.max(200, shownRows * 29)) end
                end
            end
        elseif subview == "CRAFT_REQUESTS" then
            local panel = f.craftRequestsPanel
            if panel then
                panel:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
                panel:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                if panel.recipeChild then
                    ns.StyleScrollFrame(panel.recipeScroll)
                    panel.recipeChild:SetClipsChildren(true)
                end

                local candidates = {}
                for _, row in ipairs(panel.recipeRows or {}) do
                    if row:IsShown() then table.insert(candidates, row) end
                end
                if panel.recipeChild then panel.recipeChild:SetHeight(#candidates * 40) end

                for idx, row in ipairs(panel.recipeRows or {}) do
                    row:SetHeight(36)
                    row:SetPoint("TOPLEFT", 0, -(idx - 1) * 40)
                    row:SetWidth(math.max(1, panel.recipeChild:GetParent():GetWidth() - 12))
                    row:SetBackdropColor(row.active and 0.19 or (28 / 255),
                        row.active and 0.145 or (30 / 255),
                        row.active and 0.075 or (36 / 255), 1)
                    row:SetBackdropBorderColor(row.active and (212 / 255) or (46 / 255),
                        row.active and (175 / 255) or (50 / 255),
                        row.active and (55 / 255) or (60 / 255), 1)
                    if not row.profText then
                        row.txt:Hide()
                        row.profText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        row.profText:SetPoint("TOPLEFT", 8, -4)
                        row.profText:SetJustifyH("LEFT")
                        row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                        row.nameText:SetPoint("BOTTOMLEFT", 8, 4)
                        row.nameText:SetJustifyH("LEFT")
                    end
                    if row.profText and row.nameText then
                        local prof = ns.craftRequestRecipe and tostring(ns.craftRequestRecipe.prof or "")
                        local name = tostring(row.txt and row.txt:GetText() or "")
                        local candidateText = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                        local candidateProf, candidateName = candidateText:match("^([^\n]+)\n(.+)$")
                        if not candidateName then
                            candidateProf, candidateName = candidateProf or "", candidateText
                        end
                        row.profText:SetText("|cffaaa38f" .. candidateProf .. "|r")
                        row.nameText:SetText("|cfff0e2c6" .. candidateName .. "|r")
                        row.profText:Show()
                        row.nameText:Show()
                    end
                end
            end
        end
    end

    if ns.RenderCraftersTab and not ns._redBookWorkshopCraftersWrapped then
        ns._redBookWorkshopCraftersWrapped = true
        local renderCraftersTab = ns.RenderCraftersTab
        ns.RenderCraftersTab = function(workshopFrame)
            if ns.selectedCrafter == nil then ns.selectedCrafter = "ALL" end
            local result = renderCraftersTab(workshopFrame)
            ApplyWorkshopLayout(workshopFrame, "CRAFTERS")
            return result
        end
    end

    if ns.RefreshCraftRequestView and not ns._redBookWorkshopCraftRequestWrapped then
        ns._redBookWorkshopCraftRequestWrapped = true
        local refreshCraftRequestView = ns.RefreshCraftRequestView
        ns.RefreshCraftRequestView = function(requestPanel)
            local result = refreshCraftRequestView(requestPanel)
            ApplyWorkshopLayout(ns.bookFrame or f, "CRAFT_REQUESTS")
            return result
        end
    end

    function f:RefreshPages()
        if ns.HideInternalPopovers then ns.HideInternalPopovers() end
        self:RenderPagesBody()
        if ns.BindWindowRaise then ns.BindWindowRaise(f) end
        -- The chat window steps aside on the book's Chat page and comes back on any other page.
        if ns.SyncChatWindow then ns.SyncChatWindow() end
    end

    function f:RenderPagesBody()
        -- Teardown every primary and Hearth subpanel before rendering one active view.
        for _, sub in pairs({
            p,
            f.mainPanel,
            f.chroniclePanel,
            f.guildRosterPanel,
            f.guildInfoPanel,
            f.guildFolderPanel,
            f.guildActivityPanel,
            f.guildRulesPanel,
            f.guildHallPanel,
            f.callPanel,
            f.treasurePanel,
            f.crafterPanel,
            f.craftRequestsPanel,
            f.pollPanel,
            f.chatPanel,
            f.bankPanel,
            f.raidPanel,
            f.calendarPanel,
            f.dungeonPanel,
            f.hallChatWidget,
            f.guildPulseMenu,
            ns.pollPopup,
            ns.troopFilterPopover,
            ns.callBanner
        }) do
            if sub then sub:Hide() end
        end
        if f.chatPanel then
            if f.chatPanel.popover then f.chatPanel.popover:Hide() end
            if f.chatPanel.toolbar then f.chatPanel.toolbar:Hide() end
            if f.chatPanel.presenceMenu then f.chatPanel.presenceMenu:Hide() end
        end
        if ns.HideTreasurePanels then ns.HideTreasurePanels() end
        if ns.HideCrafterPanels then ns.HideCrafterPanels(f) end
        if ns.HideDungeonPanels then ns.HideDungeonPanels(f) end
        if ns.HideGuildPanels then ns.HideGuildPanels(f) end
        if ns.HideRaidPanels then ns.HideRaidPanels(f) end
        if ns.HideBankPanels then ns.HideBankPanels(f) end
        if ns.HideGivingPanels then ns.HideGivingPanels(f) end
        if ns.HideStandingPanels then ns.HideStandingPanels(f) end
        if ns.HideRecruitPanels then ns.HideRecruitPanels(f) end
        if ns.HideLeaderboardPanels then ns.HideLeaderboardPanels(f) end
        if ns.HideChatPanels then ns.HideChatPanels(f) end

        -- Minimized: only the header bar is shown (see the window kit); no page is rendered.
        if f.compact then
            ClearDynamic()
            ClearDashboard()
            for _, card in ipairs(f.quickCards or {}) do card:Hide() end
            if f.copyBtn then f.copyBtn:Hide() end
            if f.delBtn then f.delBtn:Hide() end
            f.title:SetText("|cffe5b84bThe Red Book - " .. ns.GetPlayerFullName() .. " (Lv." .. tostring(UnitLevel("player") or "?") .. ")|r")
            f.sub:SetText(ns.BuildStatusLine("book", true))
            return
        end
        ns.InitDB()
        local filt = ns.currentFilter or "ALL"
        ns.mainPage = ns.mainPage or "CAMP_FIRE"
        if ns.mainPage == "ROSTER" and ns.selectedRosterMember then
            ns.currentFilter = "GUILD_ROSTER"
            filt = ns.currentFilter
        end
        local isChronicles = ns.mainPage == "CHRONICLES"
        if f.copyBtn then f.copyBtn:SetShown(isChronicles) end
        if f.delBtn then f.delBtn:SetShown(isChronicles) end
        NormalizeChronicleNav()
        if ns.RefreshSidebarNav then ns.RefreshSidebarNav(f) end
        f.title:SetText("|cffe5b84bThe Red Book - " .. ns.GetPlayerFullName() .. " (Lv." .. tostring(UnitLevel("player") or "?") .. ")|r")
        f.sub:SetText(ns.BuildStatusLine("book"))
        for _, b in pairs(f.navBtns) do
            local isRoom = b.navItem and b.navItem.room
            local active = (isRoom and b.navItem.room == ns.activeChatChannel) or (not isRoom and b.key == filt)
            b.active = active
            if b.navMark then b.navMark:SetShown(active) end
            b:SetBackdropColor(active and 0.19 or 0.075, active and 0.145 or 0.080, active and 0.075 or 0.095, 1)
            b:SetBackdropBorderColor(active and ns.Palette.gold.r or ns.Palette.border.r,
                active and ns.Palette.gold.g or ns.Palette.border.g,
                active and ns.Palette.gold.b or ns.Palette.border.b, 1)
            b.txt:SetText((active and "|cfff6d06a" or "|cfff0e2c6") .. b.keyLabel .. "|r")
        end
        if f.topTabs then
            for _, tab in ipairs(f.topTabs) do
                local active = (ns.mainPage or "CHRONICLES") == tab.mainKey
                tab:Show()
                if tab.SetActive then tab:SetActive(active) else
                    tab:SetBackdropColor(active and 0.24 or 0.095, active and 0.17 or 0.105, active and 0.095 or 0.125, 1)
                    tab:SetBackdropBorderColor(active and ns.Palette.gold.r or ns.Palette.border.r,
                        active and ns.Palette.gold.g or ns.Palette.border.g,
                        active and ns.Palette.gold.b or ns.Palette.border.b, 1)
                end
            end
        end
        ClearDynamic()
        ClearDashboard()
        for _, card in ipairs(f.quickCards or {}) do card:Hide() end
        if (ns.mainPage == "CAMP_FIRE" or ns.mainPage == "HALL") and (filt == "HOME" or filt == "ALL") then
            if ns.RefreshHallView then ns.RefreshHallView(f); return end
            if ns.RenderDashboard then ns.RenderDashboard(f); return end
        end
        if (ns.mainPage == "CAMP_FIRE" or ns.mainPage == "HALL") and filt == "NOTICES" and ns.RenderPollsTab then ns.RenderPollsTab(f); return end
        if (ns.mainPage == "CAMP_FIRE" or ns.mainPage == "HALL") and filt == "RULES" and ns.RenderGuildRulesTab then ns.RenderGuildRulesTab(f); return end
        if (ns.mainPage == "CAMP_FIRE" or ns.mainPage == "HALL") and filt == "CALLS" then
            if ns.RenderTroopDeploymentTab then ns.RenderTroopDeploymentTab(f)
            elseif ns.RenderCallToArmsTab then ns.RenderCallToArmsTab(f) end
            return
        end
        if (ns.mainPage == "CAMP_FIRE" or ns.mainPage == "HALL") and filt == "CHAT" and ns.RenderChatTab then ns.chatFilter = "ALL"; ns.RenderChatTab(f); return end
        if ns.mainPage == "CHRONICLES" and ns.RenderChroniclesTab then ns.RenderChroniclesTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "GUILD_ROSTER" and ns.RenderGuildRosterTab then ns.RenderGuildRosterTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "GUILD_INFO" and ns.RenderGuildInfoTab then ns.RenderGuildInfoTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "FOLDERS" and ns.RenderMemberFoldersTab then ns.RenderMemberFoldersTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "NOTES" and ns.RenderActivityLogTab then ns.RenderActivityLogTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "DESK" and ns.RenderOfficerDeskTab then ns.RenderOfficerDeskTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "STANDING" and ns.RenderStandingTab then ns.RenderStandingTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "RECRUIT" and ns.RenderRecruitTab then ns.RenderRecruitTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "LEADERBOARD" and ns.RenderLeaderboardTab then ns.RenderLeaderboardTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "CRAFT_REQUESTS" and ns.BuildCraftRequestsView then ns.BuildCraftRequestsView(f); return end
        if ns.mainPage == "RAIDS" and filt == "RAID" then RenderRaidEventView(); return end
        if ns.mainPage == "RAIDS" and filt == "CALENDAR" and ns.RenderCalendarTab then ns.RenderCalendarTab(f); ApplyCalendarLayout(f.calendarPanel); return end
        if ns.mainPage == "RAIDS" and filt == "POLLS" and ns.RenderPollsTab then ns.RenderPollsTab(f); return end
        if ns.mainPage == "WORKSHOP" and filt == "CRAFTERS" and ns.RenderCraftersTab then
            if ns.selectedCrafter == nil then ns.selectedCrafter = "ALL" end
            ns.RenderCraftersTab(f)
            ApplyWorkshopLayout(f, "CRAFTERS")
            return
        end
        if ns.mainPage == "WORKSHOP" and filt == "CRAFT_REQUESTS" and ns.BuildCraftRequestsView then
            ns.BuildCraftRequestsView(f)
            ApplyWorkshopLayout(f, "CRAFT_REQUESTS")
            return
        end
        if ns.mainPage == "CAMPFIRE" and filt == "POLLS" and ns.RenderPollsTab then ns.RenderPollsTab(f); return end
        if ns.mainPage == "CAMPFIRE" and (filt == "CHAT" or filt == "GUILD" or filt == "OFFICER" or filt == "PARTY") and ns.RenderChatTab then
            if filt == "CHAT" then ns.chatFilter = "ALL"
            elseif filt == "GUILD" then ns.chatFilter = "GUILD"; ns.activeChatChannel = "general"
            elseif filt == "OFFICER" then ns.chatFilter = "OFFICER"; ns.activeChatChannel = "officers"
            elseif filt == "PARTY" then ns.chatFilter = "PARTY"; ns.activeChatChannel = IsInRaid and IsInRaid() and "raid" or "party" end
            ns.RenderChatTab(f); return
        end
        if ns.mainPage == "ROSTER" and filt == "CRAFTERS" and ns.RenderCraftersTab then ns.RenderCraftersTab(f); return end
        if ns.mainPage == "ROSTER" and filt == "CALENDAR" and ns.RenderCalendarTab then ns.RenderCalendarTab(f); ApplyCalendarLayout(f.calendarPanel); return end
        if ns.mainPage == "TREASURE" and ns.RenderTreasureTab then
            if filt == "DKP" or filt == "DKP_AUDIT" or filt == "LOOT" or filt == "AUCTIONS" then
                ns.RenderTreasureTab(f, filt); return
            end
        end
        if ns.mainPage == "BANK" and ns.givingFilters and ns.givingFilters[filt] and ns.RenderGivingTab then ns.RenderGivingTab(f, filt); return end
        if ns.mainPage == "BANK" and (filt == "BANK" or filt == "BANK_REQUESTS") and ns.RenderBankTab then
            RedBookDB = RedBookDB or {}
            RedBookDB.bank = RedBookDB.bank or { tabs = {}, log = {}, requests = {}, gold = 0 }
            ns.RenderBankTab(f)
            NormalizeBankPanel(f)
            return
        end
        if ns.mainPage == "OFFICERS" and filt == "RAID" then RenderRaidEventView(); return end
        if ns.mainPage == "OFFICERS" and filt == "POLLS" and ns.RenderPollsTab then ns.RenderPollsTab(f); return end
        if filt == "CRAFTERS" and ns.RenderCraftersTab then ns.RenderCraftersTab(f); return end
        if filt == "POLLS" and ns.RenderPollsTab then ns.RenderPollsTab(f); return end
        if filt == "CHAT" and ns.RenderChatTab then ns.RenderChatTab(f); return end
        if (filt == "BANK" or filt == "BANK_REQUESTS") and ns.RenderBankTab then
            RedBookDB = RedBookDB or {}
            RedBookDB.bank = RedBookDB.bank or { tabs = {}, log = {}, requests = {}, gold = 0 }
            ns.RenderBankTab(f)
            NormalizeBankPanel(f)
            return
        end
        if filt == "RAID" then RenderRaidEventView(); return end
        if filt == "CALENDAR" and ns.RenderCalendarTab then ns.RenderCalendarTab(f); ApplyCalendarLayout(f.calendarPanel); return end
        if filt == "OFFICERS" then
            ns.SetSectionTitle(f, "|cffe5b84bOfficer Notes|r |cff8e887e(Rank-gated guild planning and officer records)|r")
            p:Show()
            local fs = f.lines[1] or p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            fs:SetPoint("TOPLEFT", 16, -16); fs:SetWidth(650); fs:SetJustifyH("LEFT")
            fs:SetText("|cffe5b84bOfficer workspace|r\n|cffaaa38fUse Raid Planner, Guild Polls, DKP and Bank tools from this main page.|r")
            fs:Show(); f.lines[1] = fs
            return
        end

        p:Show()
        if filt == "DKP" then
            ns.SetSectionTitle(f, "|cffe5b84bDKP Standings & Silent Auction|r |cff8e887e(Click a member to adjust DKP or launch an item auction)|r")
            local bi = 0
            if ns.IsDKPOfficer() then
                local gBtn = GetBtn(1, 130, 24, "+ Group Raid DKP", "|cff44ff88"); gBtn:SetPoint("TOPLEFT", 12, -10); gBtn:SetScript("OnClick", function() ns.ShowForm("GROUP_DKP") end); gBtn:Show()
                local aBtn = GetBtn(2, 120, 24, "Start Auction", "|cffe5b84b"); aBtn:SetPoint("LEFT", gBtn, "RIGHT", 8, 0); aBtn:SetScript("OnClick", function() if ns.ShowStartAuctionWindow then ns.ShowStartAuctionWindow() end end); aBtn:Show()
                local dBtn = GetBtn(3, 110, 24, "Apply Decay %", "|cffff8866"); dBtn:SetPoint("LEFT", aBtn, "RIGHT", 8, 0); dBtn:SetScript("OnClick", function() ns.ShowForm("DKP_DECAY") end); dBtn:Show()
                local cBtn = GetBtn(4, 118, 24, "Close Auction", "|cffd8cfc0"); cBtn:SetPoint("LEFT", dBtn, "RIGHT", 8, 0); cBtn:SetScript("OnClick", function() if ns.AwardActiveAuction then ns.AwardActiveAuction() end end); cBtn:Show()
                bi = 4
            end
            local roster = {}
            for name, bal in pairs(RedBookDB.dkp) do table.insert(roster, { name = name, bal = tonumber(bal) or 0 }) end
            table.sort(roster, function(a, b) if a.bal ~= b.bal then return a.bal > b.bal end return a.name < b.name end)
            for idx, r in ipairs(roster) do
                if idx > 13 then break end
                local fs = f.lines[idx] or p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                fs:SetPoint("TOPLEFT", 14, -44 - (idx - 1) * 24); fs:SetWidth(420); fs:SetJustifyH("LEFT")
                local st = RedBookDB.dkpStats[r.name] or {}
                fs:SetText(string.format("|cffe5b84b%d. %s|r  -  |cff44ff88%d DKP|r  |cff888888(%s)|r", idx, r.name, r.bal, st.last or "Active"))
                fs:Show(); f.lines[idx] = fs
                if ns.IsDKPOfficer() then
                    bi = bi + 1
                    local adj = GetBtn(bi, 86, 20, "+/- DKP", "|cfff0e2c6"); adj:SetPoint("TOPLEFT", 460, -42 - (idx - 1) * 24)
                    adj:SetScript("OnClick", function() ns.ShowForm("DKP_CHANGE", r.name, {}) end); adj:Show()
                end
            end
            return
        end

        if filt == "FOLDERS" then
            ns.SetSectionTitle(f, "|cffe5b84bGuild Member Folders|r |cff8e887e(Select a guildmate to view their chronicle or send Kudos)|r")
            local seen, names = {}, {}
            for _, e in ipairs(RedBookDB.entries) do if e.char and not seen[e.char] then seen[e.char] = true; table.insert(names, e.char) end end
            table.sort(names)
            for i, mName in ipairs(names) do
                if i > 14 then break end
                local b = GetBtn(i, 160, 22, mName, ns.selectedMember == mName and "|cff44ff88" or "|cfff0e2c6")
                b:SetPoint("TOPLEFT", 10, -10 - (i - 1) * 25)
                b:SetScript("OnClick", function() ns.selectedMember = mName; f:RefreshPages() end); b:Show()
            end
            local who = ns.selectedMember or names[1] or ns.GetPlayerFullName()
            local kBtn = GetBtn(20, 140, 24, "+ Give Kudos to " .. who, "|cff44ff88"); kBtn:SetPoint("TOPRIGHT", -14, -10)
            kBtn:SetScript("OnClick", function() ns.ShowForm("GIVE_KUDOS", who) end); kBtn:Show()
            local idx = 0
            for i = #RedBookDB.entries, 1, -1 do
                local e = RedBookDB.entries[i]
                if e and e.char == who then
                    idx = idx + 1
                    local fs = f.lines[idx] or p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    fs:SetPoint("TOPLEFT", 185, -42 - (idx - 1) * 22); fs:SetWidth(510); fs:SetJustifyH("LEFT")
                    fs:SetText(string.format("|cff888888[%s]|r |cff88ccff%s|r: %s", e.ts or "", e.cat or "Note", e.text or ""))
                    fs:Show(); f.lines[idx] = fs; if idx >= 14 then break end
                end
            end
            return
        end

        ns.SetSectionTitle(f, "|cffe5b84bChronicle & Guild Ledger|r |cff8e887e(Filter: " .. filt .. ")|r")
        local idx = 0
        for i = #RedBookDB.entries, 1, -1 do
            local e = RedBookDB.entries[i]
            local cat = e and (e.cat or "") or ""
            local ok = e and (filt == "ALL" or filt == "RECENT"
                or (filt == "DUNGEON" and (cat:find("Dungeon") or cat:find("Boss")))
                or (filt == "BOSS" and cat:find("Boss"))
                or (filt == "LOOT" and cat:find("Loot"))
                or (filt == "DISCOVER" and cat:find("Discover"))
                or (filt == "NOTES" and (cat:find("Memory") or cat:find("Kudos") or cat:find("Note") or cat:find("Roster") or cat:find("Adventure"))))
            if ok then
                idx = idx + 1
                local fs = f.lines[idx] or p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                fs:SetPoint("TOPLEFT", 12, -12 - (idx - 1) * 22); fs:SetWidth(680); fs:SetJustifyH("LEFT")
                fs:SetText(string.format("|cff888888[%s]|r |cffe5b84b%s|r (|cff88ccff%s|r): %s", e.ts or "", e.char or "?", cat, e.text or ""))
                fs:Show(); f.lines[idx] = fs; if idx >= 16 then break end
            end
        end
    end
    if ns.BindWindowRaise then ns.BindWindowRaise(f) end
end
