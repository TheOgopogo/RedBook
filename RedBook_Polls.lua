local addonName, ns = ...
ns.activePoll = nil
ns.pollPopup = nil

local NOTICE_CATS = {
    { key = "INFO", label = "Info", color = "ff55bbff", icon = "Interface\\Icons\\INV_Misc_Note_01" },
    { key = "RAID", label = "Raid", color = "ffff8040", icon = "Interface\\Icons\\Achievement_Boss_KelThuzad_01" },
    { key = "EVENT", label = "Event", color = "ff44dd88", icon = "Interface\\Icons\\INV_Misc_Map_01" },
    { key = "URGENT", label = "Urgent", color = "ffff5555", icon = "Interface\\Icons\\INV_Misc_Horn_02" },
}
local NOTICE_CAT_BY_KEY = {}
for _, cat in ipairs(NOTICE_CATS) do NOTICE_CAT_BY_KEY[cat.key] = cat end
local NOTICE_EXPIRY = {
    { secs = 86400, label = "24 hours" }, { secs = 259200, label = "3 days" },
    { secs = 604800, label = "7 days" }, { secs = 0, label = "No expiry" },
}
local NOTICE_TEXT_MAX, NOTICE_TITLE_MAX = 160, 40
-- Kept across re-renders so a sync or roster refresh never wipes a half-written notice.
ns.noticeDraft = ns.noticeDraft or { cat = "INFO", title = "", text = "", expiry = 1, pin = false }

-- Payload: NOTICE_POST|text|expires|id|CAT|title (older clients ignore the extra fields).
function ns.OnNoticeSync(sender, text, expires, noticeId, extra)
    text = strtrim(tostring(text or ""):gsub("~7C", "|"))
    if text == "" then return end
    ns.InitDB()
    noticeId = tostring(noticeId or "")
    local catKey, title = tostring(extra or ""):match("^(%u+)|(.*)$")
    title = strtrim(tostring(title or ""):gsub("~7C", "|"))
    for _, notice in ipairs(RedBookDB.notices) do
        if (noticeId ~= "" and notice.id == noticeId) or (notice.text == text and notice.by == ns.CleanName(sender)) then return end
    end
    table.insert(RedBookDB.notices, 1, {
        id = noticeId ~= "" and noticeId or tostring(time()),
        text = text,
        title = title ~= "" and title or nil,
        cat = NOTICE_CAT_BY_KEY[catKey] and catKey or "INFO",
        expires = tonumber(expires) or 0,
        by = ns.CleanName(sender),
        stamp = time()
    })
    if ns.bookFrame and ns.bookFrame:IsShown() then ns.bookFrame:RefreshPages() end
end

local PRESET_POLLS = {
    { label = "Dungeon Run", cat = "Dungeon", q = "Next Guild Dungeon Run?", opts = { "Gnomeregan / RFK", "Scarlet Monastery", "Questing & Help" } },
    { label = "Group Night", cat = "Event", q = "Best Time for Guild Group Night?", opts = { "Weeknights 7 PM", "Friday Night", "Weekend Afternoon" } },
    { label = "Ready Check", cat = "Social", q = "Who is down for a dungeon run right now?", opts = { "Count me in!", "Ready in 15 mins", "Just chilling today" } }
}

function ns.StartGuildPoll(question, options, category)
    if not question or question == "" or not options or #options < 2 then return end
    local id = tostring(time())
    local cat = (category and category ~= "") and category or "Guild"
    local me = ns.GetPlayerFullName()
    ns.activePoll = { id = id, cat = cat, host = me, q = question, opts = options, votes = {} }
    if IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage then
        local payload = string.format("POLL_START|%s|%s|%s|%s", id, question:gsub("|", "-"), table.concat(options, ";"):gsub("|", "-"), cat:gsub("|", "-"))
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, payload, "GUILD")
    end
    ns.ShowPollPopup(ns.activePoll)
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "POLLS" then ns.bookFrame:RefreshPages() end
end

function ns.CastPollVote(pollId, optIdx)
    if not ns.activePoll or ns.activePoll.id ~= pollId then return end
    local me = ns.GetPlayerFullName()
    ns.activePoll.votes[me] = optIdx
    if IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage then
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, string.format("POLL_VOTE|%s|%d||", pollId, optIdx), "GUILD")
    end
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "POLLS" then ns.bookFrame:RefreshPages() end
end

function ns.OnPollSync(kind, sender, p1, p2, p3, p4)
    local who = ns.CleanName(sender)
    local me = ns.GetPlayerFullName()
    local myShort = ns.CleanName(UnitName("player"))
    if who == "" or who == me or who == myShort then return end
    if kind == "POLL_START" and p1 and p2 and p3 then
        local opts = {}
        for o in p3:gmatch("([^;]+)") do table.insert(opts, o) end
        if #opts >= 2 then
            local cat = (p4 and p4 ~= "") and p4 or "Guild"
            ns.activePoll = { id = p1, cat = cat, host = who, q = p2, opts = opts, votes = {} }
            ns.ShowPollPopup(ns.activePoll)
            if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "POLLS" then ns.bookFrame:RefreshPages() end
        end
    elseif kind == "POLL_VOTE" and ns.activePoll and ns.activePoll.id == p1 then
        ns.activePoll.votes[who] = tonumber(p2) or 1
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "POLLS" then ns.bookFrame:RefreshPages() end
    end
end
function ns.ShowPollPopup(poll)
    if not ns.pollPopup then
        local f = ns.MakeFlatBox(UIParent, 0.08, 0.08, 0.11, 0.98, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        f:SetSize(330, 200); f:SetPoint("CENTER", 0, 110); f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)

        local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetPoint("TOP", 0, -12); f.hdr = hdr

        local qTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        qTxt:SetPoint("TOP", 0, -34); qTxt:SetWidth(295); f.qTxt = qTxt

        f.optBtns = {}
        for i = 1, 3 do
            local b = ns.MakeFlatBtn(f, 280, 26, "", "|cfff0e2c6")
            b:SetPoint("TOP", 0, -64 - (i - 1) * 32)
            f.optBtns[i] = b
        end
        local close = ns.MakeFlatBtn(f, 90, 22, "Dismiss", "|cff9a9488")
        close:SetPoint("BOTTOM", 0, 12); close:SetScript("OnClick", function() f:Hide() end)
        ns.pollPopup = f
    end

    local f = ns.pollPopup
    f.hdr:SetText(string.format("|cffe5b84b%s - %s Poll|r", ns.GetGuildLabel(), poll.cat or "Guild"))
    f.qTxt:SetText("|cffffffff" .. poll.q .. "|r")
    for i = 1, 3 do
        local b = f.optBtns[i]
        if poll.opts[i] then
            b.txt:SetText("|cffe5b84b" .. i .. ".|r |cffffffff" .. poll.opts[i] .. "|r")
            b:SetScript("OnClick", function() ns.CastPollVote(poll.id, i); f:Hide() end)
            b:Show()
        else b:Hide() end
    end
    f:Show()
end

local function EnsurePollPanel(f)
    if f.pollPanel then return f.pollPanel end
    local p = ns.MakeFlatBox(f, 0.06, 0.06, 0.08, 0.98, 0.24, 0.22, 0.19, 1)
    ns.ApplySubpanelGeometry(p, f)
    f.pollPanel = p
    return p
end

local function StyleInput(eb, multiline)
    ns.Form.StyleInput(eb, multiline)
end

local function BuildNoticeComposer(f, right)
    local d = ns.noticeDraft
    local card = ns.CreateCard(right, "", 0, 264)
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", 10, -34); card:SetPoint("TOPRIGHT", -10, -34)
    card:SetHeight(264)
    card.title:Hide()

    card.stripe = card:CreateTexture(nil, "ARTWORK")
    card.stripe:SetPoint("TOPLEFT", 1, -1); card.stripe:SetPoint("TOPRIGHT", -1, -1); card.stripe:SetHeight(3)

    local holder = ns.Form.CreateIconHolder(card, 36)
    holder:SetPoint("TOPLEFT", 12, -14)

    card.head = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.head:SetPoint("TOPLEFT", 58, -17); card.head:SetPoint("TOPRIGHT", -12, -17)
    card.head:SetJustifyH("LEFT"); card.head:SetWordWrap(false)
    card.sub = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.sub:SetPoint("TOPLEFT", 58, -35); card.sub:SetPoint("TOPRIGHT", -12, -35)
    card.sub:SetJustifyH("LEFT"); card.sub:SetWordWrap(false)

    card.pills = {}
    for i, cat in ipairs(NOTICE_CATS) do
        local pill = ns.CreatePillButton(card, 60, 22, cat.label)
        pill.txt:SetText("|c" .. cat.color .. cat.label .. "|r")
        if i == 1 then pill:SetPoint("TOPLEFT", 12, -62) else pill:SetPoint("TOPLEFT", card.pills[i - 1], "TOPRIGHT", 4, 0) end
        pill:SetScript("OnClick", function() d.cat = cat.key; card:Update() end)
        card.pills[i] = pill
    end

    card.titleBox = CreateFrame("EditBox", "RedBookNoticeTitle", card, "BackdropTemplate")
    card.titleBox:SetPoint("TOPLEFT", 12, -90); card.titleBox:SetPoint("TOPRIGHT", -12, -90)
    card.titleBox:SetHeight(24); card.titleBox:SetMaxLetters(NOTICE_TITLE_MAX); card.titleBox:SetTextInsets(8, 8, 0, 0)
    StyleInput(card.titleBox)
    ns.AddEditHint(card.titleBox, "Title, e.g. Raid tonight!")

    card.msgBox = CreateFrame("EditBox", "RedBookNoticeMessage", card, "BackdropTemplate")
    card.msgBox:SetPoint("TOPLEFT", 12, -120); card.msgBox:SetPoint("TOPRIGHT", -12, -120)
    card.msgBox:SetHeight(70); card.msgBox:SetMaxLetters(NOTICE_TEXT_MAX); card.msgBox:SetTextInsets(8, 8, 6, 20)
    StyleInput(card.msgBox, true)
    ns.AddEditHint(card.msgBox, "What should the guild know?")
    card.count = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.count:SetPoint("BOTTOMRIGHT", card.msgBox, "BOTTOMRIGHT", -8, 5)

    card.expiryBtn = ns.CreatePillButton(card, 140, 22, "")
    card.expiryBtn:SetPoint("TOPLEFT", 12, -196)
    card.expiryBtn.icon = card.expiryBtn:CreateTexture(nil, "ARTWORK")
    card.expiryBtn.icon:SetSize(14, 14); card.expiryBtn.icon:SetPoint("LEFT", 6, 0)
    card.expiryBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    card.expiryBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.expiryBtn.txt:ClearAllPoints(); card.expiryBtn.txt:SetPoint("LEFT", card.expiryBtn.icon, "RIGHT", 5, 0)
    card.expiryBtn:SetScript("OnClick", function() d.expiry = (d.expiry % #NOTICE_EXPIRY) + 1; card:Update() end)

    card.pinBtn = ns.CreatePillButton(card, 64, 22, "Pin")
    card.pinBtn:SetPoint("TOPLEFT", card.expiryBtn, "TOPRIGHT", 6, 0)
    card.pinBtn:SetScript("OnClick", function() d.pin = not d.pin; card:Update() end)

    card.post = ns.MakeFlatBtn(card, 0, 26, "Post to Guild", "|cff44ff88")
    card.post:SetPoint("BOTTOMLEFT", 12, 12); card.post:SetPoint("BOTTOMRIGHT", -12, 12)

    function card:Update()
        local cat = NOTICE_CAT_BY_KEY[d.cat] or NOTICE_CATS[1]
        local expiry = NOTICE_EXPIRY[d.expiry] or NOTICE_EXPIRY[1]
        local r, g, b = tonumber(cat.color:sub(3, 4), 16) / 255, tonumber(cat.color:sub(5, 6), 16) / 255, tonumber(cat.color:sub(7, 8), 16) / 255
        self.stripe:SetColorTexture(r, g, b, 0.9)
        holder:SetLook(cat.icon, cat.color)
        for i, pill in ipairs(self.pills) do pill:SetActive(NOTICE_CATS[i].key == d.cat) end
        local title = strtrim(d.title or "")
        self.head:SetText("|c" .. cat.color .. (title ~= "" and title or "New notice") .. "|r")
        if ns.noticeJustPosted then
            ns.noticeJustPosted = nil
            self.sub:SetText("|cff44ff88Posted! Everyone can see it on the Notices tab.|r")
        else
            self.sub:SetText("|cffaaa38f" .. cat.label .. " notice - " .. (expiry.secs > 0
                and ("disappears " .. date("%b %d %H:%M", time() + expiry.secs)) or "never expires") .. "|r")
        end
        self.expiryBtn.txt:SetText("|cffd4af37Expires: " .. expiry.label .. "|r")
        self.pinBtn.txt:SetText("|cffd4af37" .. (d.pin and "Pinned" or "Pin") .. "|r")
        self.pinBtn:SetActive(d.pin)
        local len = #(d.text or "")
        self.count:SetText(string.format("|cff%s%d/%d|r", len >= NOTICE_TEXT_MAX and "ff5555" or "888888", len, NOTICE_TEXT_MAX))
        self.post.txt:SetText((strtrim(d.text or "") ~= "" and "|cff44ff88" or "|cff777777") .. "Post to Guild|r")
    end

    card.titleBox:SetText(d.title or "")
    card.msgBox:SetText(d.text or "")
    card.titleBox:SetScript("OnTextChanged", function(self) d.title = self:GetText(); card:Update() end)
    card.msgBox:SetScript("OnTextChanged", function(self) d.text = self:GetText(); card:Update() end)
    card.titleBox:SetScript("OnTabPressed", function() card.msgBox:SetFocus() end)

    card.post:SetScript("OnClick", function()
        local text = strtrim(card.msgBox:GetText() or "")
        if text == "" then
            card.sub:SetText("|cffff5555Write a message first.|r")
            card.msgBox:SetFocus()
            return
        end
        local title = strtrim(card.titleBox:GetText() or "")
        if title == "" then title = "Guild Notice" end
        local expiry = NOTICE_EXPIRY[d.expiry] or NOTICE_EXPIRY[1]
        local expires = expiry.secs > 0 and (time() + expiry.secs) or 0
        local noticeId = tostring(time())
        table.insert(RedBookDB.notices, 1, { id = noticeId, title = title, text = text, cat = d.cat, pinned = d.pin or nil,
            expires = expires, by = ns.GetPlayerFullName(), stamp = time() })
        local function esc(s) return (tostring(s):gsub("|", "~7C"):gsub("\n", " ")) end
        ns.QueueGuildSync(string.format("NOTICE_POST|%s|%d|%s|%s|%s", esc(text), expires, noticeId, d.cat, esc(title)))
        d.title, d.text, d.pin = "", "", false
        ns.noticeJustPosted = true
        ns.RenderPollsTab(f)
    end)
    card:Update()
    return card
end

function ns.RenderPollsTab(f)
    ns.InitDB()
    ns.SetSectionTitle(f, "|cffd4af37Notice Board & Polls|r")
    local p = EnsurePollPanel(f)
    p:Show()
    for _, child in ipairs({ p:GetChildren() }) do child:Hide() end

    local officer = ns.IsDKPOfficer()
    local rightW = 290
    local rightInset = officer and (rightW + 20) or 10
    local pollH = 90
    if ns.activePoll and ns.activePoll.opts then pollH = math.min(300, 76 + #ns.activePoll.opts * 48) end

    local notices = ns.CreateCard(p, "Notice Board", 0, 0)
    notices:ClearAllPoints()
    notices:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -10)
    notices:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -rightInset, pollH + 20)
    local noticeScroll = CreateFrame("ScrollFrame", nil, notices)
    noticeScroll:SetPoint("TOPLEFT", 10, -34)
    noticeScroll:SetPoint("BOTTOMRIGHT", -10, 10)
    noticeScroll:EnableMouseWheel(true)
    local noticeChild = CreateFrame("Frame", nil, noticeScroll)
    noticeScroll:SetScrollChild(noticeChild)
    noticeScroll:SetScript("OnSizeChanged", function(_, width) noticeChild:SetWidth(math.max(1, width)) end)
    ns.StyleScrollFrame(noticeScroll)
    local noticeCount = 0
    for _, notice in ipairs(RedBookDB.notices) do
        if notice.expires == 0 or notice.expires > time() then
            noticeCount = noticeCount + 1
            if noticeCount <= 5 then
                local cat = NOTICE_CAT_BY_KEY[notice.cat] or NOTICE_CAT_BY_KEY.INFO
                local top = -10 - (noticeCount - 1) * 98
                local card = ns.CreateCard(noticeChild, "", 0, 90)
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", noticeChild, "TOPLEFT", 10, top)
                card:SetPoint("TOPRIGHT", noticeChild, "TOPRIGHT", -10, top)
                card:SetHeight(90)
                card.stripe = card:CreateTexture(nil, "ARTWORK")
                card.stripe:SetPoint("TOPLEFT", 1, -1); card.stripe:SetPoint("BOTTOMLEFT", 1, 1); card.stripe:SetWidth(3)
                card.stripe:SetColorTexture(tonumber(cat.color:sub(3, 4), 16) / 255, tonumber(cat.color:sub(5, 6), 16) / 255, tonumber(cat.color:sub(7, 8), 16) / 255, 0.9)
                card.catIcon = card:CreateTexture(nil, "ARTWORK")
                card.catIcon:SetSize(16, 16); card.catIcon:SetPoint("TOPLEFT", 12, -10)
                card.catIcon:SetTexture(cat.icon); card.catIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                card.title:ClearAllPoints()
                card.title:SetPoint("TOPLEFT", 34, -12); card.title:SetPoint("TOPRIGHT", ns.IsDKPOfficer() and -132 or -12, -12)
                card.title:SetWordWrap(false)
                card.title:SetText((notice.pinned and "|cffd4af37[Pinned]|r " or "") .. "|c" .. cat.color .. tostring(notice.title or "Guild Notice") .. "|r")
                card.body = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                card.body:SetPoint("TOPLEFT", 12, -34); card.body:SetPoint("TOPRIGHT", -12, -34)
                card.body:SetHeight(36)
                card.body:SetJustifyH("LEFT"); card.body:SetJustifyV("TOP"); card.body:SetWordWrap(true)
                card.body:SetText(tostring(notice.text or ""))
                card.meta = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                card.meta:SetPoint("BOTTOMLEFT", 12, 7); card.meta:SetPoint("BOTTOMRIGHT", -12, 7)
                card.meta:SetJustifyH("LEFT"); card.meta:SetWordWrap(false)
                card.meta:SetText(string.format("|cff888888%s  %s|r", notice.by or "Unknown", date("%b %d %H:%M", tonumber(notice.stamp) or time())))
                if ns.IsDKPOfficer() then
                    card.pin = ns.MakeFlatBtn(card, 54, 18, notice.pinned and "Unpin" or "Pin", "|cffd4af37")
                    card.pin:SetPoint("TOPRIGHT", -68, -8)
                    card.pin:SetScript("OnClick", function()
                        notice.pinned = not (notice.pinned == true)
                        ns.RenderPollsTab(f)
                    end)
                    card.delete = ns.MakeFlatBtn(card, 54, 18, "Delete", "|cffff6666")
                    card.delete:SetPoint("TOPRIGHT", -10, -8)
                    card.delete:SetScript("OnClick", function()
                        for i = #RedBookDB.notices, 1, -1 do
                            if RedBookDB.notices[i] == notice then table.remove(RedBookDB.notices, i); break end
                        end
                        ns.RenderPollsTab(f)
                    end)
                end
            end
        end
    end
    if noticeCount == 0 then
        local empty = notices:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        empty:SetPoint("TOPLEFT", 14, -36); empty:SetText("|cffaaa38fNo active notices|r")
    end
    noticeChild:SetWidth(math.max(1, noticeScroll:GetWidth()))
    noticeChild:SetHeight(math.max(noticeScroll:GetHeight(), noticeCount * 98))

    local pollCard = ns.CreateCard(p, "Active Polls", 0, 0)
    pollCard:ClearAllPoints()
    pollCard:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 10, 10)
    pollCard:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -rightInset, 10)
    pollCard:SetHeight(pollH)
    if ns.activePoll then
        pollCard.q = pollCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        pollCard.q:SetPoint("TOPLEFT", 12, -34); pollCard.q:SetPoint("TOPRIGHT", -12, -34)
        pollCard.q:SetJustifyH("LEFT"); pollCard.q:SetText("|cffd4af37" .. ns.activePoll.q .. "|r")
        local total = 0
        local counts = {}
        for _, idx in pairs(ns.activePoll.votes) do counts[idx] = (counts[idx] or 0) + 1; total = total + 1 end
        for i, opt in ipairs(ns.activePoll.opts) do
            local count = counts[i] or 0
            local pct = total > 0 and math.floor(count * 100 / total) or 0
            local bar = ns.MakeFlatBox(pollCard, 0.11, 0.12, 0.14, 1, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            bar:SetPoint("TOPLEFT", 12, -64 - (i - 1) * 48)
            bar:SetPoint("TOPRIGHT", -12, -64 - (i - 1) * 48)
            bar:SetHeight(36)
            bar.fill = bar:CreateTexture(nil, "ARTWORK")
            bar.fill:SetPoint("LEFT"); bar.fill:SetHeight(34); bar.fill:SetWidth(1)
            bar:SetScript("OnSizeChanged", function(self, width)
                self.fill:SetWidth(math.max(1, (width - 2) * pct / 100))
            end)
            bar.fill:SetColorTexture(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 0.30)
            bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            bar.text:SetPoint("LEFT", 8, 0); bar.text:SetText(tostring(opt) .. "  " .. pct .. "% (" .. count .. ")")
            local vote = ns.MakeFlatBtn(bar, 54, 22, "Vote", "|cff44ff88")
            vote:SetPoint("RIGHT", -6, 0)
            vote:SetScript("OnClick", function() ns.CastPollVote(ns.activePoll.id, i) end)
        end
    else
        local empty = pollCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        empty:SetPoint("TOPLEFT", 12, -36); empty:SetText("|cffaaa38fNo active poll|r")
    end

    local right = ns.CreateCard(p, "Officer Tools", 0, 0)
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -10)
    right:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 10)
    right:SetWidth(rightW)
    right:SetShown(ns.IsDKPOfficer())
    if ns.IsDKPOfficer() then
        BuildNoticeComposer(f, right)

        local newPoll = ns.CreateCard(right, "New Poll", 0, 0)
        newPoll:ClearAllPoints()
        newPoll:SetPoint("TOPLEFT", 10, -306); newPoll:SetPoint("BOTTOMRIGHT", -10, 10)
        local question = CreateFrame("EditBox", "RedBookPollQuestion", newPoll, "BackdropTemplate")
        question:SetPoint("TOPLEFT", 12, -34); question:SetPoint("TOPRIGHT", -12, -34); question:SetHeight(24)
        question:SetAutoFocus(false); question:SetMaxLetters(180); question:SetFontObject(GameFontHighlightSmall); question:SetTextInsets(8, 8, 0, 0)
        question:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        question:SetBackdropColor(0.11, 0.11, 0.14, 1); question:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        question:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        local options = CreateFrame("EditBox", "RedBookPollOptions", newPoll, "BackdropTemplate")
        options:SetPoint("TOPLEFT", 12, -68); options:SetPoint("BOTTOMRIGHT", -12, 46)
        options:SetAutoFocus(false); options:SetMultiLine(true); options:SetFontObject(GameFontHighlightSmall); options:SetTextInsets(8, 8, 8, 8)
        options:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        options:SetBackdropColor(0.11, 0.11, 0.14, 1); options:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        local create = ns.MakeFlatBtn(newPoll, 110, 24, "Create Poll", "|cff44ff88")
        create:SetPoint("BOTTOMRIGHT", -12, 10)
        create:SetScript("OnClick", function()
            local q = strtrim(question:GetText() or "")
            local opts = {}
            for line in tostring(options:GetText() or ""):gmatch("[^\n]+") do
                line = strtrim(line)
                if line ~= "" then opts[#opts + 1] = line end
            end
            if q ~= "" and #opts >= 2 then ns.StartGuildPoll(q, opts, "Guild"); question:SetText(""); options:SetText("") end
        end)
    end
end
