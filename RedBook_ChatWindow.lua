local addonName, ns = ...

-- Floating Red Book chat: a movable, resizable window that shows the same rooms as the book's Chat tab and can
-- optionally stand in for Blizzard's chat (hidden only while this window is open; /rbchat blizzard on|off).
local MIN_W, MIN_H, MAX_W, MAX_H = 560, 340, 1320, 800
local LEFT_W, HEAD_H, BANNER_H = 196, 46, 46
local MEMBERS_W, MEMBERS_GAP = 212, 8
local SYSTEM_EVENTS = {
    "CHAT_MSG_SYSTEM", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_COMBAT_FACTION_CHANGE",
    "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_SKILL", "CHAT_MSG_TRADESKILLS", "CHAT_MSG_ACHIEVEMENT", "CHAT_MSG_CHANNEL_NOTICE",
}

local win
local function Cfg()
    ns.InitDB()
    RedBookDB.chatWindow = RedBookDB.chatWindow or {}
    return RedBookDB.chatWindow
end

-- The Red Book chat window and Blizzard's chat swap: open one and the other is hidden (turn it off in Settings > Chat to see both).
local function Swapping() return Cfg().hideBlizzard ~= false end
local function PulseOn(key) return ns.PulseOn(key) end
local function MakeBeat(region, kind) return ns.MakeBeat(region, kind) end

-- Unread whispers across every thread (the room list only shows the most recent ones).
function ns.GetDMUnreadTotal()
    local total = 0
    for _, thread in pairs(RedBookDB and RedBookDB.chatDMs or {}) do total = total + (tonumber(thread.unreadCount) or 0) end
    return total
end

local function SaveGeometry()
    if not win then return end
    local cfg = Cfg()
    if not win.minimized then cfg.width = win:GetWidth(); cfg.height = win:GetHeight() end
    local left, top = win:GetLeft(), win:GetTop()
    if left and top then cfg.left, cfg.top = left, top end
end

-- Recent whisper threads, listed after the regular rooms.
local function DmRooms()
    local out = {}
    for _, thread in pairs(RedBookDB.chatDMs or {}) do
        local name = tostring(ns.ThreadDisplayName and ns.ThreadDisplayName(thread) or thread.name or "")
        local key = thread.isBNet and thread.bnAccountID and ("dm:bn:" .. tostring(thread.bnAccountID))
            or (name ~= "" and ("dm:" .. name) or nil)
        if key and name ~= "" then
            out[#out + 1] = { key = key, label = "@ " .. name, unread = tonumber(thread.unreadCount) or 0,
                thread = thread, stamp = tonumber(thread.lastUpdate) or 0 }
        end
    end
    -- Whispers waiting come first, then the most recent; never push an unread conversation out of the list.
    table.sort(out, function(a, b)
        if (a.unread > 0) ~= (b.unread > 0) then return a.unread > 0 end
        return a.stamp > b.stamp
    end)
    while #out > 12 do table.remove(out) end
    return out
end

local function AllRooms()
    local rooms = {}
    for _, room in ipairs(ns.GetGuildChatRooms()) do rooms[#rooms + 1] = room end
    for _, room in ipairs(DmRooms()) do rooms[#rooms + 1] = room end
    return rooms
end

local function CurrentRoom()
    ns.chatWindowRoom = ns.chatWindowRoom or "general"
    return ns.chatWindowRoom
end

local function RosterRanks()
    local ranks = {}
    for i = 1, (IsInGuild() and GetNumGuildMembers() or 0) do
        local name, rank = GetGuildRosterInfo(i)
        if name and rank then ranks[ns.CleanName(name):lower()] = rank end
    end
    return ranks
end

local SUBTITLES = {
    general = "Guild chat - the same as /g, everyone in the guild sees it",
    officers = "Officer chat - only officers see this",
    group = "Your party, raid or instance group",
    system = "Server messages, loot, experience and other game notices",
    log = "The guild war-room log",
}
local function RoomSubtitle(key)
    if SUBTITLES[key] then return SUBTITLES[key] end
    if tostring(key):match("^dm:") then return "Private conversation" end
    if tostring(key):match("^public:") then return "Public channel feed" end
    return "Red Book channel"
end

local SelectRoom

local ROOM_ICONS = {
    general = "Interface\\Icons\\Spell_Fire_Fire", officers = "Interface\\Icons\\INV_Misc_Key_03",
    group = "Interface\\Icons\\INV_Misc_GroupNeedMore", log = "Interface\\Icons\\INV_Misc_Book_09",
    system = "Interface\\Icons\\INV_Misc_Note_01", ["public:general"] = "Interface\\Icons\\INV_Misc_Horn_02",
    ["public:trade"] = "Interface\\Icons\\INV_Misc_Coin_01", ["public:localdefense"] = "Interface\\Icons\\Ability_Defend",
    ["public:lfg"] = "Interface\\Icons\\INV_Misc_GroupNeedMore", ["public:say"] = "Interface\\Icons\\INV_Misc_Note_06",
    ["public:yell"] = "Interface\\Icons\\Ability_Warrior_BattleShout",
}
local function RoomIcon(key)
    if ROOM_ICONS[key] then return ROOM_ICONS[key] end
    if tostring(key):match("^dm:") then return "Interface\\Icons\\INV_Letter_15" end
    return "Interface\\Icons\\INV_Misc_Note_01"
end

local function RailHeader(rail, index, text, y)
    local header = rail.headers[index]
    if not header then
        header = rail.child:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        rail.headers[index] = header
    end
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", rail.child, "TOPLEFT", 6, -y)
    header:SetText("|cff888888" .. text .. "|r")
    header:Show()
    return y + 18
end

-- Fills one boxed room list (sections of rooms with optional headers) the way the book's left side does. `kind` is "dm" for
-- direct messages (pink, heartbeat) or "channel" (gold, slow glow). Returns the unread total of the list.
local function FillRoomList(list, sections, current, kind)
    local y, rowIndex, headerIndex, listUnread = 0, 0, 0, 0
    local dm = kind == "dm"
    local glowR, glowG, glowB = 1, 0.35, 0.85
    if not dm then glowR, glowG, glowB = 0.95, 0.75, 0.25 end
    for _, section in ipairs(sections) do
        if #section.rooms > 0 then
            if section.title then
                headerIndex = headerIndex + 1
                y = RailHeader(list, headerIndex, section.title, y)
            end
            for _, room in ipairs(section.rooms) do
                rowIndex = rowIndex + 1
                local row = list.rows[rowIndex]
                if not row then
                    row = ns.MakeFlatBtn(list.child, 0, 22, "", "|cfff0e2c6")
                    row.icon = row:CreateTexture(nil, "ARTWORK")
                    row.icon:SetSize(16, 16); row.icon:SetPoint("TOPLEFT", 4, -3)
                    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    row.txt:ClearAllPoints(); row.txt:SetPoint("TOPLEFT", 26, -5)
                    row.txt:SetJustifyH("LEFT")
                    row.badge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.badge:SetPoint("TOPRIGHT", -6, -5)
                    row.glow = row:CreateTexture(nil, "BORDER")
                    row.glow:SetPoint("TOPLEFT", 1, -1); row.glow:SetPoint("BOTTOMRIGHT", -1, 1)
                    row.glow:SetColorTexture(glowR, glowG, glowB, 0.42)
                    row.glow:SetBlendMode("ADD")
                    row.glow:SetAlpha(0)
                    row.beat = MakeBeat(row.glow, dm and "heart" or "slow")
                    list.rows[rowIndex] = row
                end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", list.child, "TOPLEFT", 2, -y)
                row:SetPoint("TOPRIGHT", list.child, "TOPRIGHT", -2, -y)
                local unread = room.unread or tonumber(RedBookDB.chatUnread[room.key]) or 0
                local selected = room.key == current
                if not selected then listUnread = listUnread + unread end
                row.icon:SetTexture(RoomIcon(room.key))
                local nameColor = selected and "|cffd4af37" or ((dm and unread > 0) and "|cffff9ee8" or "|cfff0e2c6")
                row.txt:SetText(nameColor .. tostring(room.label or room.key) .. "|r")
                row.badge:SetText(unread > 0 and ((dm and "|cffff7fe0" or "|cffffd100") .. (unread > 99 and "99+" or unread) .. "|r") or "")
                row.roomKey = room.key
                if selected then row:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
                elseif dm and unread > 0 then row:SetBackdropBorderColor(1, 0.5, 0.9, 1)
                else row:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1) end
                local glowOn = unread > 0 and not selected and (dm and PulseOn("chatHeartbeatDM") or (not dm and PulseOn("chatPulseRooms")))
                if glowOn then row.beat:Start() else row.beat:Stop() end
                row:SetScript("OnClick", function() SelectRoom(room.key) end)
                row:SetScript("OnLeave", function(self)
                    if self.roomKey == CurrentRoom() then self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
                    elseif dm and self.beat and self.beat.playing then self:SetBackdropBorderColor(1, 0.5, 0.9, 1)
                    else self:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1) end
                end)
                row:Show()
                y = y + 24
            end
            y = y + 6
        end
    end
    for i = rowIndex + 1, #list.rows do list.rows[i].beat:Stop(); list.rows[i]:Hide() end
    for i = headerIndex + 1, #list.headers do list.headers[i]:Hide() end
    list.child:SetWidth(math.max(1, list.scroll:GetWidth()))
    list.child:SetHeight(math.max(1, y))
    return listUnread
end

-- A box's title carries its unread count and a pulse along the header, so a conversation scrolled out of sight still shows.
local BOX_TITLES = { channels = "GUILD CHANNELS", publics = "PUBLIC FEEDS", dms = "DIRECT MESSAGES" }
local function SetBoxState(box, name, unread, dm)
    local color = dm and "|cffff7fe0" or "|cffffd100"
    box.title:SetText("|cffd4af37" .. BOX_TITLES[name] .. "|r" .. (unread > 0 and ("  " .. color .. unread .. "|r") or ""))
    local on = unread > 0 and (dm and PulseOn("chatHeartbeatDM") or (not dm and PulseOn("chatPulseRooms")))
    if on then box.headBeat:Start() else box.headBeat:Stop() end
end

-- Title, subtitle and the three room lists: guild channels, public feeds, direct messages.
local function UpdateRoomButton()
    if not win then return end
    local query = (win.search:GetText() or ""):lower()
    local channels, publics, whispers = {}, {}, {}
    local current, label = CurrentRoom(), "# guild"
    local otherUnread = 0
    for _, room in ipairs(AllRooms()) do
        local key = tostring(room.key)
        local unread = room.unread or tonumber(RedBookDB.chatUnread[room.key]) or 0
        if room.key == current then label = room.label or room.key
        elseif key ~= "system" and not key:match("^public:") then otherUnread = otherUnread + unread end
        if query == "" or tostring(room.label or room.key):lower():find(query, 1, true) then
            -- The game's own feeds (public channels, say / yell, server messages) are one group; guild rooms another.
            local group = key:match("^dm:") and whispers or ((key:match("^public:") or key == "system") and publics or channels)
            table.insert(group, room)
        end
    end
    win.title:SetText("|cffd4af37" .. tostring(label):gsub("^@ ", "") .. "|r")
    win.subtitle:SetText("|cff8e887e" .. RoomSubtitle(current) .. (otherUnread > 0 and ("  -  " .. otherUnread .. " unread elsewhere") or "") .. "|r")
    if win.banner and win.banner.sub and ns.BuildStatusLine then win.banner.sub:SetText(ns.BuildStatusLine("chat", win.minimized)) end
    local chUnread = FillRoomList(win.chList, { { rooms = channels } }, current, "channel")
    local pubUnread = FillRoomList(win.pubList, { { rooms = publics } }, current, "channel")
    local dmUnread = FillRoomList(win.dmList, { { rooms = whispers } }, current, "dm")
    SetBoxState(win.chList, "channels", chUnread, false)
    SetBoxState(win.pubList, "publics", pubUnread, false)
    SetBoxState(win.dmList, "dms", dmUnread, true)
    win.dmEmpty:SetShown(#whispers == 0)
    -- Whispers waiting anywhere (also from conversations not in the list) beat in the banner, so a minimized window still shows them.
    local waiting = ns.GetDMUnreadTotal()
    if waiting > 0 and PulseOn("chatHeartbeatDM") then win.banner.ping:Show(); win.banner.pingBeat:Start()
    else win.banner.pingBeat:Stop(); win.banner.ping:Hide() end
    if ns.RefreshChatMembers then ns.RefreshChatMembers(true) end
end

local function GetCard(index)
    local card = win.cards[index]
    if card then return card end
    card = ns.MakeFlatBox(win.msgChild, 0.075, 0.08, 0.10, 0.98)
    card.stripe = card:CreateTexture(nil, "ARTWORK")
    card.stripe:SetPoint("TOPLEFT", 0, 0); card.stripe:SetPoint("BOTTOMLEFT", 0, 0); card.stripe:SetWidth(3)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(30, 30); card.icon:SetPoint("TOPLEFT", 10, -8)
    card.name = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.name:SetPoint("TOPLEFT", 48, -8)
    card.name:SetJustifyH("LEFT"); card.name:SetWordWrap(false)
    card.time = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.time:SetPoint("TOPRIGHT", -10, -9)
    -- a long name plus guild tag is cut short before it reaches the time
    card.name:SetPoint("TOPRIGHT", card.time, "TOPLEFT", -8, 0)
    card.text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.text:SetJustifyH("LEFT"); card.text:SetJustifyV("TOP"); card.text:SetWordWrap(true)
    -- right-click a message: whisper, invite to group or guild, add friend, copy the name
    card:EnableMouse(true)
    card:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" and self.sender and ns.ShowChatSenderMenu then ns.ShowChatSenderMenu(self.sender, self) end
    end)
    win.cards[index] = card
    return card
end

-- Height of a message wrapped to `width`, from the width of the whole text on one line (a safety net for the measurements above).
local measureText

local function EstimateTextHeight(text, width)
    if not measureText then
        measureText = win.msgChild:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        measureText:SetWordWrap(false)
        measureText:SetPoint("TOPLEFT", win.msgChild, "TOPLEFT", 0, 0)
        measureText:SetAlpha(0)
    end
    measureText:SetText(tostring(text or ""))
    local whole = tonumber(measureText:GetStringWidth()) or 0
    local line = tonumber(measureText:GetStringHeight()) or 14
    if whole <= 0 or width <= 0 then return line end
    return math.ceil(whole / width) * line
end

-- Messages as cards (class icon, name and guild rank, time, wrapped text), like the book's Chat page.
local function RenderMessages(list)
    local child, scroll = win.msgChild, win.msgScroll
    -- Following the newest message is an explicit state (see the scroll setup in Build): wheel up or drag the bar away from the
    -- bottom and the window stops following and keeps your place; wheel back to the bottom, press the jump button or switch
    -- rooms and it follows again.
    local room = CurrentRoom()
    if win.lastRoom ~= room then win.following = true; win.unseen = 0 end
    win.lastRoom = room
    local following = win.following ~= false
    local keepOffset = tonumber(scroll:GetVerticalScroll()) or 0
    local last = list[#list]
    local lastSignature = last and (tostring(last.ts) .. "|" .. tostring(last.sender) .. "|" .. tostring(last.msg)) or ""
    -- ns.StyleScrollFrame keeps the child 12 px narrower than the scroll frame (room for the bar): wrap to that, not to the full width
    local width = math.max(1, scroll:GetWidth() - 12)
    child:SetWidth(width)
    local ranks = RosterRanks()
    local y = 0
    for i, message in ipairs(list) do
        local card = GetCard(i)
        local sender = tostring(message.sender or "")
        local person = sender ~= "" and sender ~= "System"
        local left = person and 48 or 14
        card.sender = person and sender or nil
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y); card:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y)
        card.stripe:SetColorTexture(message.whisper and 1 or 0.2, message.whisper and 0.5 or 0.6, message.whisper and 1 or 0.85, 0.9)
        card.icon:SetShown(person); card.name:SetShown(person)
        if person then
            ns.SetChatClassIcon(card.icon, ns.GetChatSenderClass(sender))
            local rank = ranks[sender:lower()]
            card.name:SetText((message.whisper and "|cffff80ff[Whisper]|r " or "") .. ns.FormatChatSender(sender)
                .. (rank and (" |cff8e887e[" .. rank .. "]|r") or "") .. ns.FormatChatGuildTag(sender, CurrentRoom()))
        end
        card.time:SetText(Cfg().hideTimestamps and "" or ("|cff8e887e" .. tostring(message.ts or "") .. "|r"))
        card.text:ClearAllPoints()
        card.text:SetPoint("TOPLEFT", card, "TOPLEFT", left, person and -28 or -10)
        local textWidth = math.max(60, width - left - 16)
        card.text:SetWidth(textWidth)
        card.text:SetText(tostring(message.msg or ""))
        local _, linkHeight = ns.LayoutLinkText(card, card.text, message.msg, "GameFontHighlight")
        -- Take the tallest of three measurements, so a client that reports one line for wrapped text cannot cut a message off.
        local textHeight = math.max(tonumber(card.text:GetStringHeight()) or 14, tonumber(linkHeight) or 0, EstimateTextHeight(message.msg, textWidth))
        if card._rbLinkText and card._rbLinkText:IsShown() then card._rbLinkText:SetHeight(math.ceil(textHeight + 3)) end
        local height = (person and 34 or 18) + textHeight
        height = math.max(person and 46 or 30, height)
        card:SetHeight(height)
        card:Show()
        y = y + height + 5
    end
    for i = #list + 1, #win.cards do win.cards[i]:Hide() end
    child:SetHeight(math.max(1, y))
    -- Every scroll we do ourselves is marked, so the scroll-position tracking never mistakes it for you scrolling.
    local function SetScroll(target)
        win.programmaticScroll = true
        win.msgScroll:SetVerticalScroll(math.max(0, target))
        win.programmaticScroll = false
    end
    win.SetScrollOffset = SetScroll
    if following then
        win.unseen = 0
        local function ToBottom(useRange)
            if not (win and win.msgScroll) or win.following == false then return end
            SetScroll(useRange and (tonumber(win.msgScroll:GetVerticalScrollRange()) or 0)
                or (y - (win.msgScroll:GetHeight() or 0)))
        end
        ToBottom(false)
        if C_Timer and C_Timer.After then
            -- once the client has laid the wrapped text out
            C_Timer.After(0, function() ToBottom(true) end)
            C_Timer.After(0.15, function() ToBottom(true) end)
            C_Timer.After(0.4, function() ToBottom(true) end)
        end
    else
        -- Reading old messages: count what arrived meanwhile and put the view back exactly where it was.
        if lastSignature ~= (win.lastSignature or "") then win.unseen = (win.unseen or 0) + 1 end
        SetScroll(keepOffset)
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function() if win.following == false then SetScroll(keepOffset) end end)
        end
    end
    win.lastSignature = lastSignature
    if win.UpdateJump then win.UpdateJump() end
end

local function CurrentList()
    local list = {}
    for _, message in ipairs(ns.CollectChatChannel(CurrentRoom())) do list[#list + 1] = message end
    for _, message in ipairs(win.transient or {}) do list[#list + 1] = message end
    return list
end

-- A Red Book message (what print() would have shown in Blizzard's chat). It is kept in the system room and, so it cannot be
-- missed, shown at once in the room you are looking at.
function ns.ChatWindowNotice(text)
    if type(text) ~= "string" or text == "" then return false end
    if ns.RecordChatMessage then pcall(ns.RecordChatMessage, "system", "System", text, nil, true) end
    if not (win and win:IsShown()) or CurrentRoom() == "system" then return false end
    win.transient = win.transient or {}
    win.transient[#win.transient + 1] = { sender = "System", ts = date("%H:%M"), msg = text }
    while #win.transient > 20 do table.remove(win.transient, 1) end
    RenderMessages(CurrentList())
    return true
end

function ns.RefreshChatWindow(channel, entry)
    if RedBookDB and RedBookDB.chatUnread then RedBookDB.chatUnread.system = 0 end
    if ns.UpdateChatLauncher then ns.UpdateChatLauncher() end
    if not win or not win:IsShown() then return end
    if channel and channel ~= CurrentRoom() then
        -- A whisper for another room still shows up here, like it would in Blizzard's chat.
        if entry and tostring(channel):match("^dm:") and entry.sender ~= ns.GetPlayerFullName() then
            win.transient = win.transient or {}
            win.transient[#win.transient + 1] = { sender = entry.sender, msg = entry.msg, ts = entry.ts, whisper = true }
            while #win.transient > 20 do table.remove(win.transient, 1) end
            RenderMessages(CurrentList())
        end
        UpdateRoomButton()
        return
    end
    win.transient = {}
    RenderMessages(CurrentList())
    RedBookDB.chatUnread[CurrentRoom()] = 0
    for _, room in ipairs(DmRooms()) do
        if room.key == CurrentRoom() then room.thread.unreadCount = 0 end
    end
    UpdateRoomButton()
end

SelectRoom = function(key)
    ns.chatWindowRoom = key
    ns.RefreshChatWindow()
end

-- ---------------------------------------------------------------------------
-- Replace-Blizzard mode
-- ---------------------------------------------------------------------------
local blizzardHooked, blizzardHidden, guard = false, false, false

local function BlizzardFrames()
    local list = {}
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        for _, suffix in ipairs({ "", "Tab", "EditBox", "ButtonFrame" }) do
            local frame = _G["ChatFrame" .. i .. suffix]
            if frame then list[#list + 1] = frame end
        end
    end
    for _, name in ipairs({ "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
        "CombatLogQuickButtonFrame_Custom", "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }) do
        if _G[name] then list[#list + 1] = _G[name] end
    end
    return list
end

-- Chat frames sit inside a family of containers (dock, tabs, button frames), so while hidden the top-level pieces are
-- moved under an invisible parent as well as faded; everything is put back exactly where it was.
local stashParent, stashed = nil, {}
local function Stash(frame, hide)
    if not (frame and frame.SetParent) then return end
    if hide then
        stashParent = stashParent or CreateFrame("Frame")
        stashParent:Hide()
        if stashed[frame] == nil then stashed[frame] = frame:GetParent() or false end
        pcall(frame.SetParent, frame, stashParent)
    elseif stashed[frame] ~= nil then
        pcall(frame.SetParent, frame, stashed[frame] or UIParent)
        stashed[frame] = nil
    end
end

local function InstallBlizzardHooks()
    if blizzardHooked then return end
    blizzardHooked = true
    for _, frame in ipairs(BlizzardFrames()) do
        if frame.SetAlpha then
            pcall(hooksecurefunc, frame, "SetAlpha", function(self, alpha)
                if blizzardHidden and not guard and alpha ~= 0 then
                    guard = true
                    self:SetAlpha(0)
                    guard = false
                end
            end)
        end
    end
    -- Red Book's own messages (print) go to Blizzard's chat frame, which is hidden while Red Book chat is up: show them here.
    local mirroring = false
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        pcall(hooksecurefunc, DEFAULT_CHAT_FRAME, "AddMessage", function(_, text)
            if mirroring or not blizzardHidden or type(text) ~= "string" then return end
            if not text:sub(1, 60):find("Red Book", 1, true) then return end
            mirroring = true
            pcall(ns.ChatWindowNotice, text)
            mirroring = false
        end)
    end
    -- Any other way of opening Blizzard's edit box (reply, whisper links) lands in our composer instead.
    if ChatEdit_ActivateChat then
        pcall(hooksecurefunc, "ChatEdit_ActivateChat", function(editBox)
            if not (blizzardHidden and win and win:IsShown()) then return end
            local text = editBox:GetText() or ""
            if ChatEdit_DeactivateChat then ChatEdit_DeactivateChat(editBox) end
            win.composer:SetText(text)
            win.composer:SetFocus()
        end)
    end
end

local function ApplyKeyBindings(on)
    if not win then return end
    if on then
        pcall(SetOverrideBindingClick, win, true, "ENTER", "RedBookChatWinEnter")
        pcall(SetOverrideBindingClick, win, true, "NUMPADENTER", "RedBookChatWinEnter")
        pcall(SetOverrideBindingClick, win, true, "SLASH", "RedBookChatWinSlash")
    elseif ClearOverrideBindings then
        pcall(ClearOverrideBindings, win)
    end
end

-- Skins such as EllesmereUI wrap the chat in their own containers and re-assert them, so those join the set that is hidden.
local thirdPartyCache
local function ThirdPartyChatFrames(refresh)
    if thirdPartyCache and not refresh then return thirdPartyCache end
    local out = {}
    -- Other addons' globals can be odd tables (strict-mode metatables throw on unknown keys), so each one is probed under pcall.
    for name, obj in pairs(_G) do
        if type(name) == "string" and not name:find("^RedBook") and (name:find("Ellesmere") or name:find("EUI"))
            and name:lower():find("chat") and not name:lower():find("option") and not name:lower():find("setting")
            and type(obj) == "table" then
            local ok, kind = pcall(function() return obj.GetObjectType and obj:GetObjectType() end)
            if ok and (kind == "Frame" or kind == "Button" or kind == "ScrollingMessageFrame" or kind == "EditBox") then
                out[#out + 1] = obj
            end
        end
    end
    thirdPartyCache = out
    return out
end

local sweepTicker
local function SweepFrame(frame, hide)
    if frame.SetAlpha then frame:SetAlpha(hide and 0 or 1) end
    local name = frame.GetName and frame:GetName() or ""
    -- Children (edit box, button frame) follow their chat frame; only the top-level pieces are re-parented.
    if not (name:find("EditBox$") or name:find("ButtonFrame$")) then Stash(frame, hide) end
end

-- One misbehaving frame must never stop the rest from being hidden; the first failure is kept for /rbdiag.
local function Sweep(hide)
    guard = true
    for _, frame in ipairs(BlizzardFrames()) do
        local ok, err = pcall(SweepFrame, frame, hide)
        if not ok then ns.chatSweepError = ns.chatSweepError or tostring(err) end
    end
    for _, frame in ipairs(ThirdPartyChatFrames()) do
        if frame.SetAlpha then pcall(frame.SetAlpha, frame, hide and 0 or 1) end
        if hide then
            if frame.Hide and frame.IsShown and frame:IsShown() then pcall(frame.Hide, frame) end
            frame.__rbHid = true
        elseif frame.__rbHid then
            frame.__rbHid = nil
            if frame.Show then pcall(frame.Show, frame) end
        end
    end
    guard = false
end

-- True while the book is open on its Chat page (the chat window steps aside there: the page is the chat).
function ns.BookOnChatPage()
    local f = ns.bookFrame
    return f ~= nil and f:IsShown() and not f.compact and ns.mainPage == "CAMP_FIRE" and ns.currentFilter == "CHAT"
end

-- Red Book chat is "open" when its window is up or the book's Chat page stands in for it; only then is Blizzard's chat hidden.
-- Minimized or closed, Blizzard's chat comes back unless "Keep Blizzard chat hidden when Red Book chat is minimized / closed"
-- (Settings > Chat) is on.
local function ShouldHideBlizzard()
    if not Swapping() then return false end
    local keep = Cfg().keepBlizzardHidden == true
    if win and win:IsShown() then
        return keep or not win.minimized
    end
    if ns.BookOnChatPage() then return true end
    return keep
end

function ns.ApplyBlizzardChatVisibility()
    local hide = ShouldHideBlizzard()
    local okHooks, hookErr = pcall(InstallBlizzardHooks)
    if not okHooks then ns.chatSweepError = ns.chatSweepError or tostring(hookErr) end
    blizzardHidden = hide
    if hide then pcall(ThirdPartyChatFrames, true) end
    Sweep(hide)
    -- Other addons put things back; while hidden, keep re-applying.
    if hide and not sweepTicker and C_Timer and C_Timer.NewTicker then
        sweepTicker = C_Timer.NewTicker(0.5, function()
            if blizzardHidden then Sweep(true) end
        end)
    elseif not hide and sweepTicker then
        sweepTicker:Cancel()
        sweepTicker = nil
    end
    ApplyKeyBindings(hide and win ~= nil and not ns.BookOnChatPage())
    if ns.UpdateChatLauncher then ns.UpdateChatLauncher() end
end

-- ---------------------------------------------------------------------------
-- Guild members pane (the book's Online / Offline list, with a toggle to hide it)
-- ---------------------------------------------------------------------------
local function MembersShown() return win ~= nil and win.membersShown == true end
local function MinWidth() return MIN_W + (MembersShown() and (MEMBERS_W + MEMBERS_GAP) or 0) end

local function MemberThread(name)
    return RedBookDB and RedBookDB.chatDMs and RedBookDB.chatDMs[ns.CleanName(name)]
end

local function OpenMemberDM(name)
    local key = ns.StartDirectMessage and ns.StartDirectMessage(name)
    if not key then return end
    ns.chatWindowRoom = key
    ns.RefreshChatWindow()
end

local function ShowMemberMenu(member, anchor)
    if not member then return end
    local extras = {
        { label = "Open direct message", run = function(p) OpenMemberDM(p.name) end },
        { label = "Put name in the chat bar", run = function(p)
            if win and win.composer then win.composer:SetFocus(); win.composer:Insert(p.name .. " ") end
        end },
    }
    if not member.isFriend and member.inGuild ~= false then
        extras[#extras + 1] = { label = "Show in the Roster", run = function(p)
            ns.mainPage, ns.currentFilter, ns.selectedRosterMember = "ROSTER", "GUILD_ROSTER", p.name
            if ns.CreateBookUI then ns.CreateBookUI() end
            if ns.bookFrame then ns.bookFrame:Show(); ns.bookFrame:RefreshPages() end
        end }
    end
    ns.ShowPersonMenu(member, anchor, extras)
end

-- Right-click on a message's sender (or its card) in any room: whisper, invite to group, invite to guild, add friend, copy name.
function ns.ShowChatSenderMenu(sender, anchor)
    local name = ns.CleanName(sender or "")
    if name == "" or name == "System" then return end
    local own = ns.GetGuildLabel and ns.GetGuildLabel()
    local inGuild = ns.GetKnownGuild and own and ns.GetKnownGuild(name) == own or false
    ShowMemberMenu({ name = name, online = true, inGuild = inGuild }, anchor)
end

local function GetMemberRow(pane, index)
    local row = pane.rows[index]
    if row then return row end
    row = ns.MakeFlatBtn(pane.child, 0, 34, "", "|cfff0e2c6")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22); row.icon:SetPoint("TOPLEFT", 6, -6)
    row.dot = row:CreateTexture(nil, "OVERLAY")
    row.dot:SetSize(7, 7); row.dot:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -1)
    row.txt:ClearAllPoints(); row.txt:SetPoint("TOPLEFT", 34, -5); row.txt:SetPoint("TOPRIGHT", -26, -5)
    row.txt:SetJustifyH("LEFT"); row.txt:SetWordWrap(false); row.txt:SetMaxLines(1)
    row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.sub:SetPoint("TOPLEFT", 34, -19); row.sub:SetPoint("TOPRIGHT", -6, -19)
    row.sub:SetJustifyH("LEFT"); row.sub:SetWordWrap(false); row.sub:SetMaxLines(1)
    row.badge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.badge:SetPoint("TOPRIGHT", -6, -5)
    -- A waiting whisper from this member beats here too.
    row.glow = row:CreateTexture(nil, "BORDER")
    row.glow:SetPoint("TOPLEFT", 1, -1); row.glow:SetPoint("BOTTOMRIGHT", -1, 1)
    row.glow:SetColorTexture(1, 0.35, 0.85, 0.42); row.glow:SetBlendMode("ADD"); row.glow:SetAlpha(0)
    row.beat = MakeBeat(row.glow, "heart")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if not self.member then return end
        if button == "RightButton" then ShowMemberMenu(self.member, self) else OpenMemberDM(self.member.name) end
    end)
    row:SetScript("OnEnter", function(self)
        local m = self.member
        if not m then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(m.name, 1, 0.95, 0.78)
        GameTooltip:AddLine((m.level and m.level > 0 and ("Level " .. m.level .. "  ") or "") .. tostring(m.rank or ""), 1, 1, 1)
        if m.online and m.zone and m.zone ~= "" then GameTooltip:AddLine(m.zone, 0.8, 0.8, 0.8) end
        GameTooltip:AddLine("Click: direct message   Right-click: more", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pane.rows[index] = row
    return row
end

-- Whisper indicators only (cheap), used when a message arrives.
local function UpdateMemberIndicators(pane)
    for _, row in ipairs(pane.rows) do
        if row:IsShown() and row.member then
            local thread = MemberThread(row.member.name)
            local unread = thread and tonumber(thread.unreadCount) or 0
            row.badge:SetText(unread > 0 and ("|cffff7fe0" .. (unread > 99 and "99+" or unread) .. "|r") or "")
            if unread > 0 and ns.PulseOn("chatHeartbeatDM") then row.beat:Start() else row.beat:Stop() end
        end
    end
end

function ns.RefreshChatMembers(light)
    if not (win and win.members and MembersShown()) then return end
    local pane = win.members
    if light then UpdateMemberIndicators(pane); return end
    local members = ns.GetChatGuildMembers and ns.GetChatGuildMembers() or {}
    local query = strtrim(pane.search:GetText() or ""):lower()
    local me = ns.CleanName(ns.GetPlayerFullName())
    local inGuild = (IsInGuild and IsInGuild() and true) or #members > 0
    local onlineTotal, online, offline = 0, {}, {}
    -- friends come first (the only list when you are not in a guild)
    local friends = ns.GetChatFriends and ns.GetChatFriends() or {}
    local friendsOnline, friendsOffline, friendsOnlineTotal = {}, {}, 0
    for _, friend in ipairs(friends) do
        if friend.online then friendsOnlineTotal = friendsOnlineTotal + 1 end
        local match = query == "" or friend.name:lower():find(query, 1, true) or tostring(friend.zone or ""):lower():find(query, 1, true)
        if match then table.insert(friend.online and friendsOnline or friendsOffline, friend) end
    end
    for _, member in ipairs(members) do
        if member.online then onlineTotal = onlineTotal + 1 end
        local match = query == "" or member.name:lower():find(query, 1, true) or tostring(member.rank or ""):lower():find(query, 1, true)
            or tostring(member.zone or ""):lower():find(query, 1, true)
        if match then table.insert(member.online and online or offline, member) end
    end
    local OFFLINE_LIMIT = 60
    local hidden = math.max(0, #offline - OFFLINE_LIMIT)
    for i = #offline, OFFLINE_LIMIT + 1, -1 do offline[i] = nil end
    pane.count:SetText(inGuild and ("|cff44dd88" .. onlineTotal .. "|r|cff8e887e / " .. #members .. "|r")
        or ("|cff44dd88" .. friendsOnlineTotal .. "|r|cff8e887e / " .. #friends .. "|r"))
    pane.title:SetText("|cffd4af37" .. (inGuild and (#friends > 0 and "FRIENDS & GUILD" or "GUILD") or "FRIENDS") .. "|r")
    local guildPrefix = (#friends > 0 and inGuild) and "Guild - " or ""

    local y, index, headers = 0, 0, 0
    local function Header(text)
        headers = headers + 1
        local fs = pane.headers[headers]
        if not fs then fs = pane.child:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); pane.headers[headers] = fs end
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", pane.child, "TOPLEFT", 6, -y)
        fs:SetText(text); fs:Show()
        y = y + 18
    end
    local function Add(member)
        index = index + 1
        local row = GetMemberRow(pane, index)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", pane.child, "TOPLEFT", 2, -y); row:SetPoint("TOPRIGHT", pane.child, "TOPRIGHT", -2, -y)
        row.member = member
        ns.SetChatClassIcon(row.icon, member.classFile)
        local r, g, b = 0.48, 0.52, 0.56
        if ns.GetChatPresenceColor then r, g, b = ns.GetChatPresenceColor(member) end
        row.dot:SetColorTexture(r, g, b, 1)
        local color = member.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[member.classFile]
        local nameText = color and string.format("|cff%02x%02x%02x%s|r", color.r * 255 + 0.5, color.g * 255 + 0.5, color.b * 255 + 0.5, member.name) or member.name
        row.txt:SetText((member.online and "" or "|cff8e887e") .. nameText .. (member.name == me and " |cff8e887e(you)|r" or "") .. (member.online and "" or "|r"))
        row.sub:SetText(member.online and (((tonumber(member.level) or 0) > 0 and ("Lv." .. member.level .. "  ") or "") .. (member.zone ~= "" and member.zone or "Online"))
            or ("Offline - " .. tostring(member.rank or "")))
        row:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        row:Show()
        y = y + 36
    end
    -- friends first, then the guild
    if #friendsOnline + #friendsOffline > 0 then
        Header("|cffe5b84bFriends (" .. friendsOnlineTotal .. " online)|r")
        for _, m in ipairs(friendsOnline) do Add(m) end
        for i, m in ipairs(friendsOffline) do if i <= 40 then Add(m) end end
        y = y + 4
    end
    if #online > 0 then Header("|cff44dd88" .. guildPrefix .. "Online (" .. #online .. ")|r"); for _, m in ipairs(online) do Add(m) end end
    if #offline > 0 then
        y = y + 4
        Header("|cff9a968a" .. guildPrefix .. "Offline (" .. (#offline + hidden) .. ")|r")
        for _, m in ipairs(offline) do Add(m) end
        if hidden > 0 then
            headers = headers + 1
            local fs = pane.headers[headers]
            if not fs then fs = pane.child:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); pane.headers[headers] = fs end
            fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", pane.child, "TOPLEFT", 6, -y)
            fs:SetText("|cff77736a+" .. hidden .. " more - search to find them|r"); fs:Show()
            y = y + 18
        end
    end
    pane.empty:SetText((inGuild or #friends > 0) and "|cff77736aNo one matches|r"
        or "|cff77736aNo friends yet. Right-click a name in any chat room and choose Add Friend.|r")
    pane.empty:SetShown(index == 0)
    for i = index + 1, #pane.rows do pane.rows[i].beat:Stop(); pane.rows[i]:Hide(); pane.rows[i].member = nil end
    for i = headers + 1, #pane.headers do pane.headers[i]:Hide() end
    pane.child:SetWidth(math.max(1, pane.scroll:GetWidth()))
    pane.child:SetHeight(math.max(1, y))
    UpdateMemberIndicators(pane)
end

local function BuildMembersPane()
    local pane = ns.CreateCard(win, "GUILD", MEMBERS_W, 0)
    pane:ClearAllPoints()
    pane:SetPoint("TOPLEFT", win, "TOPLEFT", 6, -(12 + BANNER_H)); pane:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 6, 6)
    pane:SetWidth(MEMBERS_W)
    pane.count = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pane.count:SetPoint("TOPRIGHT", -10, -13)
    pane.search = CreateFrame("EditBox", nil, pane, "BackdropTemplate")
    pane.search:SetPoint("TOPLEFT", 8, -32); pane.search:SetPoint("TOPRIGHT", -8, -32)
    pane.search:SetHeight(24); pane.search:SetMaxLetters(30); pane.search:SetTextInsets(8, 8, 0, 0)
    ns.Form.StyleInput(pane.search)
    ns.AddEditHint(pane.search, "Search members...")
    pane.search:SetScript("OnTextChanged", function() ns.RefreshChatMembers() end)
    pane.scroll = CreateFrame("ScrollFrame", nil, pane)
    pane.scroll:SetPoint("TOPLEFT", 6, -62); pane.scroll:SetPoint("BOTTOMRIGHT", -6, 6)
    pane.scroll:EnableMouseWheel(true)
    pane.child = CreateFrame("Frame", nil, pane.scroll)
    pane.child:SetSize(1, 1)
    pane.scroll:SetScrollChild(pane.child)
    ns.StyleScrollFrame(pane.scroll)
    pane.rows, pane.headers = {}, {}
    pane.empty = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pane.empty:SetPoint("TOPLEFT", 14, -72); pane.empty:SetPoint("TOPRIGHT", -14, -72)
    pane.empty:SetJustifyH("LEFT"); pane.empty:SetJustifyV("TOP"); pane.empty:SetWordWrap(true)
    pane.empty:SetText("|cff77736aNo members match|r")
    pane:Hide()
    win.members = pane
end

-- Shows or hides the pane; the window grows or shrinks by the pane's width so the chat keeps its size.
function ns.SetChatMembersShown(show, userAction)
    if not win or not win.members then Cfg().showMembers = show and true or false; return end
    show = show and true or false
    local changed = win.membersShown ~= show
    win.membersShown = show
    Cfg().showMembers = show
    local left = win.left
    left:ClearAllPoints()
    if show then
        win.members:Show()
        left:SetPoint("TOPLEFT", win.members, "TOPRIGHT", MEMBERS_GAP, 0); left:SetPoint("BOTTOMLEFT", win.members, "BOTTOMRIGHT", MEMBERS_GAP, 0)
    else
        win.members:Hide()
        left:SetPoint("TOPLEFT", win, "TOPLEFT", 6, -(12 + BANNER_H)); left:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 6, 6)
    end
    left:SetWidth(LEFT_W)
    if win.SetResizeBounds then win:SetResizeBounds(MinWidth(), MIN_H, MAX_W, MAX_H)
    elseif win.SetMinResize then win:SetMinResize(MinWidth(), MIN_H) end
    if changed and userAction and not win.minimized and not win.maximized then
        local delta = MEMBERS_W + MEMBERS_GAP
        win:SetWidth(math.max(MinWidth(), math.min(MAX_W, (win:GetWidth() or 780) + (show and delta or -delta))))
        SaveGeometry()
    end
    if win.membersBtn then
        win.membersBtn.active = show
        local gold = ns.Palette.gold
        if show then
            win.membersBtn:SetBackdropColor(0.19, 0.145, 0.075, 1); win.membersBtn:SetBackdropBorderColor(gold.r, gold.g, gold.b, 1)
            if win.membersBtn.icon then win.membersBtn.icon:SetDesaturated(false) end
        else
            win.membersBtn:SetBackdropColor(0.105, 0.115, 0.135, 1)
            win.membersBtn:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
            if win.membersBtn.icon then win.membersBtn.icon:SetDesaturated(true) end
        end
    end
    if show then
        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
        ns.RefreshChatMembers()
    end
    if win.LayoutLeft then win.LayoutLeft() end
end

-- ---------------------------------------------------------------------------
-- Window
-- ---------------------------------------------------------------------------
local function Build()
    local cfg = Cfg()
    -- First time with the members pane: widen the saved window by the pane so the chat keeps its size.
    if cfg.showMembers ~= false and not cfg.membersSized then
        cfg.width = (cfg.width or 780) + MEMBERS_W + MEMBERS_GAP
        cfg.membersSized = true
    end
    win = CreateFrame("Frame", "RedBookChatWindow", UIParent, "BackdropTemplate")
    win:SetSize(math.max(MIN_W, cfg.width or 780), math.max(MIN_H, cfg.height or 480))
    if cfg.left and cfg.top then win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cfg.left, cfg.top)
    else win:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 30, 160) end
    win:SetBackdrop(ns.ButtonBackdrop())
    win:SetBackdropColor(0.055, 0.06, 0.075, cfg.alpha or 0.92)
    win:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    win:SetMovable(true); win:SetResizable(true); win:SetClampedToScreen(true)
    win:EnableMouse(true); win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) if not Cfg().locked then self:StartMoving() end end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); ns.KeepOutOfLayoutCache(self); SaveGeometry() end)
    if win.SetResizeBounds then win:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
    elseif win.SetMinResize then win:SetMinResize(MIN_W, MIN_H) end
    win:SetScale(cfg.scale or 1)
    -- Above the book (DIALOG) and Blizzard panels, below Red Book's own popups (FULLSCREEN_DIALOG); clicking raises it.
    -- One strata below the book (DIALOG): the book is always on top of the chat window.
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win.cards, win.transient = {}, {}

    -- Title banner across the top, in the book's header style (banner art, gold line, logo, title).
    local banner = CreateFrame("Frame", nil, win)
    banner:SetPoint("TOPLEFT", win, "TOPLEFT", 6, -6); banner:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -6)
    banner:SetHeight(BANNER_H)
    win.banner = banner
    banner.art = banner:CreateTexture(nil, "BACKGROUND")
    banner.art:SetAllPoints()
    banner.art:SetTexture(ns.GetHeaderBannerPath and ns.GetHeaderBannerPath() or "Interface\\AddOns\\RedBook\\RedBook_Banner")
    local function CropBanner() ns.CropBannerArt(banner.art, banner:GetWidth(), banner:GetHeight()) end
    banner:SetScript("OnSizeChanged", CropBanner)
    CropBanner()
    ns.AttachBannerEye(banner, banner.art)
    banner.shade = banner:CreateTexture(nil, "BORDER")
    banner.shade:SetAllPoints()
    if banner.shade.SetGradient and CreateColor then
        banner.shade:SetGradient("HORIZONTAL", CreateColor(0.02, 0.02, 0.025, 0.78), CreateColor(0.02, 0.02, 0.025, 0.10))
    else
        banner.shade:SetColorTexture(0.02, 0.02, 0.025, 0.55)
    end
    banner.line = banner:CreateTexture(nil, "ARTWORK")
    banner.line:SetPoint("BOTTOMLEFT", 0, 0); banner.line:SetPoint("BOTTOMRIGHT", 0, 0); banner.line:SetHeight(1)
    banner.line:SetColorTexture(0.72, 0.55, 0.25, 0.95)
    banner.logo = banner:CreateTexture(nil, "OVERLAY")
    banner.logo:SetSize(34, 34); banner.logo:SetPoint("LEFT", 8, 0)
    banner.logo:SetTexture("Interface\\AddOns\\RedBook\\RedBook_Logo.tga")
    banner.title = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    banner.title:SetPoint("TOPLEFT", 50, -8)
    banner.title:SetFont("Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
    banner.title:SetText("|cffe5b84bThe Red Book|r")
    banner.sub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    banner.sub:SetPoint("TOPLEFT", 51, -28)
    banner.sub:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    banner.sub:SetText("|cff9a9488Guild Chat|r")

    -- Left side: search, boxed channel list, boxed direct messages, and your own card (as on the book's Chat page).
    local left = CreateFrame("Frame", nil, win)
    left:SetPoint("TOPLEFT", win, "TOPLEFT", 6, -(12 + BANNER_H)); left:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 6, 6)
    left:SetWidth(LEFT_W)
    win.left = left
    win.search = CreateFrame("EditBox", nil, left, "BackdropTemplate")
    win.search:SetPoint("TOPLEFT", 0, 0); win.search:SetPoint("TOPRIGHT", 0, 0)
    win.search:SetHeight(26); win.search:SetMaxLetters(30); win.search:SetTextInsets(8, 8, 0, 0)
    ns.Form.StyleInput(win.search)
    ns.AddEditHint(win.search, "Find a channel or person...")
    win.search:SetScript("OnTextChanged", function() UpdateRoomButton() end)

    local userCard = ns.CreateCard(left, "", 0, 46)
    userCard:ClearAllPoints()
    userCard:SetPoint("BOTTOMLEFT", 0, 0); userCard:SetPoint("BOTTOMRIGHT", 0, 0)
    userCard:SetHeight(46)
    userCard.title:Hide()
    userCard.icon = userCard:CreateTexture(nil, "ARTWORK")
    userCard.icon:SetSize(30, 30); userCard.icon:SetPoint("TOPLEFT", 8, -8)
    ns.SetChatClassIcon(userCard.icon, select(2, UnitClass("player")))
    userCard.name = userCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    userCard.name:SetPoint("TOPLEFT", 46, -8); userCard.name:SetPoint("TOPRIGHT", -8, -8)
    userCard.name:SetJustifyH("LEFT"); userCard.name:SetWordWrap(false)
    userCard.name:SetText("|cffd4af37" .. ns.GetPlayerFullName() .. "|r")
    userCard.status = userCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    userCard.status:SetPoint("TOPLEFT", 46, -25)
    userCard.status:SetText("|cff44dd88Online|r")
    win.userCard = userCard

    local function MakeRoomBox(parent, title, dm)
        local box = ns.CreateCard(parent, title or "", 0, 0)
        box.scroll = CreateFrame("ScrollFrame", nil, box)
        box.scroll:SetPoint("TOPLEFT", 6, -28); box.scroll:SetPoint("BOTTOMRIGHT", -6, 6)
        box.scroll:EnableMouseWheel(true)
        box.child = CreateFrame("Frame", nil, box.scroll)
        box.child:SetSize(1, 1)
        box.scroll:SetScrollChild(box.child)
        ns.StyleScrollFrame(box.scroll)
        box.rows, box.headers = {}, {}
        -- A glow along the header that pulses while the box holds unread messages (heartbeat for direct messages).
        box.headGlow = box:CreateTexture(nil, "BORDER")
        box.headGlow:SetPoint("TOPLEFT", 1, -1); box.headGlow:SetPoint("TOPRIGHT", -1, -1); box.headGlow:SetHeight(22)
        if dm then box.headGlow:SetColorTexture(1, 0.35, 0.85, 0.38) else box.headGlow:SetColorTexture(0.95, 0.75, 0.25, 0.3) end
        box.headGlow:SetBlendMode("ADD")
        box.headGlow:SetAlpha(0)
        box.headBeat = MakeBeat(box.headGlow, dm and "heart" or "slow")
        return box
    end
    local dmBox = MakeRoomBox(left, "DIRECT MESSAGES", true)
    dmBox.empty = dmBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dmBox.empty:SetPoint("TOPLEFT", 12, -34); dmBox.empty:SetText("|cff77736aNo whispers yet|r")
    win.dmEmpty, win.dmList = dmBox.empty, dmBox
    local pubBox = MakeRoomBox(left, "PUBLIC FEEDS")
    win.pubList = pubBox
    local chBox = MakeRoomBox(left, "GUILD CHANNELS")
    win.chList = chBox
    -- The three boxes share the room between the search box and your card: direct messages get the most, since a waiting
    -- whisper matters most; each has a minimum and scrolls inside.
    local function LayoutLeft()
        local total = (left:GetHeight() or 300) - 26 - 46 - 24
        local dmH = math.max(64, math.min(210, math.floor(total * 0.36)))
        local pubH = math.max(52, math.min(170, math.floor(total * 0.27)))
        local chH = math.max(52, total - dmH - pubH)
        chBox:ClearAllPoints()
        chBox:SetPoint("TOPLEFT", win.search, "BOTTOMLEFT", 0, -6); chBox:SetPoint("TOPRIGHT", win.search, "BOTTOMRIGHT", 0, -6)
        chBox:SetHeight(chH)
        pubBox:ClearAllPoints()
        pubBox:SetPoint("TOPLEFT", chBox, "BOTTOMLEFT", 0, -6); pubBox:SetPoint("TOPRIGHT", chBox, "BOTTOMRIGHT", 0, -6)
        pubBox:SetHeight(pubH)
        dmBox:ClearAllPoints()
        dmBox:SetPoint("TOPLEFT", pubBox, "BOTTOMLEFT", 0, -6); dmBox:SetPoint("TOPRIGHT", pubBox, "BOTTOMRIGHT", 0, -6)
        dmBox:SetHeight(dmH)
    end
    win.LayoutLeft = LayoutLeft
    left:SetScript("OnSizeChanged", LayoutLeft)
    LayoutLeft()

    -- A heartbeat glow over the banner logo while a whisper is waiting, so it shows even when the window is minimized.
    banner.ping = banner:CreateTexture(nil, "OVERLAY", nil, 1)
    banner.ping:SetTexture("Interface\\Cooldown\\star4")
    banner.ping:SetBlendMode("ADD"); banner.ping:SetVertexColor(1, 0.4, 0.9)
    banner.ping:SetSize(58, 58); banner.ping:SetPoint("CENTER", banner.logo, "CENTER", 0, 0)
    banner.ping:SetAlpha(0); banner.ping:Hide()
    banner.pingBeat = MakeBeat(banner.ping, "heart")
    -- your character as a live headshot where the logo is (RedBook_Portrait.lua; /rbportrait off hides it)
    if ns.Portrait then ns.Portrait.AttachChat(win, banner) end
    BuildMembersPane()

    -- Header over the messages: room name and what it is.
    local head = CreateFrame("Frame", nil, win)
    head:SetHeight(HEAD_H)
    head:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -(12 + BANNER_H))
    win.head = head
    local function LayoutHead()
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
        head:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -(12 + BANNER_H))
        head:SetHeight(HEAD_H)
        head:SetShown(not win.minimized)
    end
    win.LayoutHead = LayoutHead
    win.title = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetPoint("TOPLEFT", 10, -7)
    win.title:SetFont("Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
    win.title:SetJustifyH("LEFT")
    win.subtitle = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.subtitle:SetPoint("TOPLEFT", 10, -28)
    win.subtitle:SetJustifyH("LEFT")

    -- Icon buttons in the banner, right to left: close, maximize, minimize, Red Book.
    local function Tip(button, title, line)
        button:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(title, 1, 0.95, 0.78)
            if line then GameTooltip:AddLine(line, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        button:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function IconButton(texture, coords)
        local button = ns.MakeFlatBtn(banner, 28, 24, "", "|cffffffff")
        button.icon = button:CreateTexture(nil, "OVERLAY")
        button.icon:SetSize(16, 16); button.icon:SetPoint("CENTER")
        button.icon:SetTexture(texture)
        if coords then button.icon:SetTexCoord(unpack(coords)) end
        return button
    end
    win.close = ns.MakeFlatBtn(banner, 28, 24, "X", "|cffff6666")
    win.close:SetPoint("RIGHT", banner, "RIGHT", -8, 0)
    win.close:SetScript("OnClick", function() ns.SetChatWindowShown(false) end)
    win.maximize = ns.MakeFlatBtn(banner, 28, 24, "+", "|cffd4af37")
    win.maximize:SetPoint("RIGHT", win.close, "LEFT", -4, 0)
    win.minimize = ns.MakeFlatBtn(banner, 28, 24, "-", "|cffd4af37")
    win.minimize:SetPoint("RIGHT", win.maximize, "LEFT", -4, 0)
    Tip(win.close, "Close"); Tip(win.maximize, "Maximize / restore"); Tip(win.minimize, "Minimize / restore")
    win.book = IconButton("Interface\\AddOns\\RedBook\\RedBook_Logo.tga")
    win.book:SetPoint("RIGHT", win.minimize, "LEFT", -12, 0)
    win.book:SetScript("OnClick", function()
        -- The book's Chat page would only replace this window, so open the Hearth unless you were last on another page.
        if ns.mainPage == nil or (ns.mainPage == "CAMP_FIRE" and ns.currentFilter == "CHAT") then ns.mainPage, ns.currentFilter = "CAMP_FIRE", "HOME" end
        if ns.CreateBookUI then ns.CreateBookUI() end
        if ns.bookFrame then ns.bookFrame:Show(); ns.bookFrame:RefreshPages() end
    end)
    Tip(win.book, "Open The Red Book", "Opens the book. The chat window stays beside it, except on the book's own Chat page.")
    -- Show / hide the guild member list that sits to the left of the rooms.
    win.membersBtn = IconButton("Interface\\Icons\\INV_Misc_GroupLooking", { 0.08, 0.92, 0.08, 0.92 })
    win.membersBtn:SetPoint("RIGHT", win.book, "LEFT", -4, 0)
    win.membersBtn:SetScript("OnClick", function() ns.SetChatMembersShown(not win.membersShown, true) end)
    Tip(win.membersBtn, "Friends and guild members", "Show or hide your friends and the guild member list beside the chat. Click a name to message them, right-click for invites and more.")
    ns.SetChatMembersShown(cfg.showMembers ~= false, false)
    -- The book's own header buttons, so the chat window is a full front door: tutorial, banner request, settings, history sync.
    -- (Left to right they read ? banner settings sync, like the book; hidden while the window is minimized.)
    local function HeaderButton(texture, title, line, onClick, rightOf)
        local button = IconButton(texture, { 0.08, 0.92, 0.08, 0.92 })
        button:SetPoint("RIGHT", rightOf, "LEFT", -4, 0)
        button:SetScript("OnClick", onClick)
        Tip(button, title, line)
        return button
    end
    win.syncBtn = HeaderButton("Interface\\Icons\\Spell_ChargePositive", "Sync Guild History", "Ask the officers who are online for their saved data. Nothing is deleted.",
        function() if ns.RequestHistorySync then ns.RequestHistorySync() end end, win.membersBtn)
    win.settingsBtn = HeaderButton("Interface\\Icons\\Trade_Engineering", "Addon Settings", "Every Red Book toggle, including the chat options.",
        function() if ns.CreateSettingsModal then ns.CreateSettingsModal() end end, win.syncBtn)
    win.helpBtn = HeaderButton("Interface\\Icons\\INV_Misc_QuestionMark", "Tutorial", "How The Red Book works.",
        function() if ns.ShowTutorial then ns.ShowTutorial(1, true) end end, win.settingsBtn)
    -- Keep the status line clear of the buttons (the minimized bar shows only the core buttons).
    local function LayoutBannerSub()
        banner.sub:ClearAllPoints()
        banner.sub:SetPoint("TOPLEFT", 51, -28)
        banner.sub:SetPoint("TOPRIGHT", (win.minimized and win.membersBtn) or win.helpBtn, "TOPLEFT", -10, -17)
    end
    win.LayoutBannerSub = LayoutBannerSub
    LayoutBannerSub()
    banner.sub:SetJustifyH("LEFT"); banner.sub:SetWordWrap(false); banner.sub:SetMaxLines(1)

    -- Messages
    local msgBox = ns.CreateCard(win, "", 0, 0)
    msgBox:ClearAllPoints()
    msgBox:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6); msgBox:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -6, 44)
    msgBox.title:Hide()
    win.msgBox = msgBox
    local scroll = CreateFrame("ScrollFrame", nil, msgBox)
    scroll:SetPoint("TOPLEFT", 6, -6); scroll:SetPoint("BOTTOMRIGHT", -6, 6)
    scroll:EnableMouseWheel(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function() if win:IsShown() then ns.RefreshChatWindow() end end)
    ns.StyleScrollFrame(scroll)
    win.msgScroll, win.msgChild = scroll, child
    win.following, win.unseen = true, 0

    -- Scrolling you can predict: the wheel moves a fixed step per notch (hold Shift for a page), and where you leave it is
    -- where it stays. Reaching the bottom again resumes following new messages.
    local function Range() return tonumber(scroll:GetVerticalScrollRange()) or 0 end
    local function SetFollowing(on)
        win.following = on and true or false
        if on then win.unseen = 0 end
        if win.UpdateJump then win.UpdateJump() end
    end
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = Range()
        local step = IsShiftKeyDown and IsShiftKeyDown() and math.max(60, (self:GetHeight() or 200) - 30) or 66
        local target = math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * step))
        win.programmaticScroll = true
        self:SetVerticalScroll(target)
        win.programmaticScroll = false
        SetFollowing(range - target <= 6)
    end)
    -- Dragging the scroll bar is also you scrolling. The bar reports only real drags (its own refreshes also call
    -- SetVerticalScroll, which used to look like scrolling up and froze the view whenever a message arrived).
    scroll.onUserScroll = function(offset)
        SetFollowing(Range() - (tonumber(offset) or 0) <= 6)
    end

    win.jump = ns.MakeFlatBtn(msgBox, 190, 24, "", "|cff88ccff")
    win.jump:SetPoint("BOTTOMRIGHT", msgBox, "BOTTOMRIGHT", -22, 10)
    win.jump:SetFrameLevel(msgBox:GetFrameLevel() + 20)
    win.jump:Hide()
    win.jump:SetScript("OnClick", function()
        SetFollowing(true)
        win.programmaticScroll = true
        scroll:SetVerticalScroll(Range())
        win.programmaticScroll = false
        ns.RefreshChatWindow()
    end)
    function win.UpdateJump()
        local show = win.following == false
        win.jump:SetShown(show)
        if show then
            local unseen = tonumber(win.unseen) or 0
            win.jump.txt:SetText(unseen > 0 and ("|cff88ccffNew messages (" .. unseen .. ")  v|r") or "|cff88ccffJump to latest  v|r")
        end
    end

    local composer = CreateFrame("EditBox", nil, win, "BackdropTemplate")
    composer:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 8, 0); composer:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -88, 6)
    composer:SetHeight(26); composer:SetMaxLetters(255); composer:SetTextInsets(8, 8, 0, 0)
    ns.Form.StyleInput(composer)
    ns.AddEditHint(composer, "Type to chat. / commands work here too")
    local function SendTyped(self)
        local text = strtrim(self:GetText() or "")
        if text ~= "" then
            if text:sub(1, 1) == "/" then
                if not ns.RunChatSlash(text) and ChatFrame_OpenChat then
                    -- unknown to Red Book: hand it to the game as typed
                    local edit = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox
                    if edit and ChatEdit_SendText then edit:SetText(text); pcall(ChatEdit_SendText, edit) end
                end
                self:SetText("")
            elseif ns.SendChatToChannel(CurrentRoom(), text) then
                self:SetText("")
            else
                -- The refusal message goes to Blizzard's chat, which may be hidden, so say it here too.
                win.transient[#win.transient + 1] = { sender = "System", ts = date("%H:%M"),
                    msg = "|cffff8888That was not sent.|r " .. (CurrentRoom() == "group"
                        and "You are not in a group right now, so there is nobody to hear it. Pick # guild or another room."
                        or "You are not in that channel, or it is not available right now.") }
                RenderMessages(CurrentList())
            end
        end
    end
    composer:SetScript("OnEnterPressed", SendTyped)
    win.composer = composer
    ns.RegisterChatComposer(composer)
    win.send = ns.MakeFlatBtn(win, 60, 26, "Send", "|cff44ff88")
    win.send:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -24, 6)
    win.send:SetScript("OnClick", function() SendTyped(composer); composer:SetFocus() end)

    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(16, 16); grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnMouseDown", function() if not Cfg().locked then win:StartSizing("BOTTOMRIGHT") end end)
    grip:SetScript("OnMouseUp", function() win:StopMovingOrSizing(); ns.KeepOutOfLayoutCache(win); SaveGeometry(); ns.RefreshChatWindow() end)
    win.grip = grip

    win.LayoutHead()
    -- Minimizing shrinks the window to its banner (width as well as height) through the shared window kit.
    ns.MakeCompactable(win, {
        width = 520, height = BANNER_H + 12, minWidth = 400, maxWidth = MAX_W,
        bounds = function() return MinWidth(), MIN_H, MAX_W, MAX_H end,
        savedWidth = function() return Cfg().compactWidth end,
        onWidth = function(width) Cfg().compactWidth = width end,
        parts = function() return { win.members, win.left, win.msgBox, win.composer, win.send, win.grip, win.syncBtn, win.settingsBtn, win.helpBtn } end,
        onChange = function(compact)
            win.minimized = compact
            win.LayoutBannerSub()
            win.LayoutHead()
            ns.ApplyChatWindowLock()
            -- Blizzard's chat stays hidden while minimized (the setting decides); Enter or / on the minimized window restores it.
            ns.ApplyBlizzardChatVisibility()
            SaveGeometry()
            if win.banner and win.banner.sub then win.banner.sub:SetText(ns.BuildStatusLine("chat", compact)) end
            if not compact then ns.RefreshChatWindow() end
        end,
    })
    local function SetMinimized(minimized) win:SetCompact(minimized) end
    local function ToggleMaximize()
        local cfg2 = Cfg()
        if win.minimized then SetMinimized(false) end
        if win.maximized then
            win.maximized = false
            win:SetSize(cfg2.restoreW or 780, cfg2.restoreH or 480)
        else
            win.maximized = true
            cfg2.restoreW, cfg2.restoreH = win:GetWidth(), win:GetHeight()
            win:SetSize(math.min(MAX_W, math.floor((UIParent:GetWidth() or 1200) * 0.8)), math.min(MAX_H, math.floor((UIParent:GetHeight() or 800) * 0.8)))
        end
        SaveGeometry()
        ns.RefreshChatWindow()
    end
    win.minimize:SetScript("OnClick", function() win:ToggleCompact() end)
    win.maximize:SetScript("OnClick", ToggleMaximize)

    local enter = CreateFrame("Button", "RedBookChatWinEnter", win)
    enter:SetScript("OnClick", function()
        -- With the window closed and Blizzard's chat kept hidden, Enter opens the window instead of doing nothing.
        if not win:IsShown() then ns.SetChatWindowShown(true) end
        if win.minimized then win:SetCompact(false) end
        win.composer:SetFocus()
    end)
    local slash = CreateFrame("Button", "RedBookChatWinSlash", win)
    slash:SetScript("OnClick", function()
        if not win:IsShown() then ns.SetChatWindowShown(true) end
        if win.minimized then win:SetCompact(false) end
        win.composer:SetFocus()
        win.composer:SetText("/")
        win.composer:SetCursorPosition(1)
    end)

    -- Same cause as the book: Blizzard's layout cache restores the size of moved or sized frames after login. Keep the
    -- window out of it and put the real size back whenever it opens (a minimized size must never come back as the size).
    ns.KeepOutOfLayoutCache(win)
    win:SetScript("OnShow", function()
        if not win.minimized then
            local cfg3 = Cfg()
            win:SetSize(math.max(MinWidth(), cfg3.width or 780), math.max(MIN_H, cfg3.height or 480))
        end
        win:Raise(); ns.ApplyChatWindowLock(); if win.LayoutLeft then win.LayoutLeft() end
        ns.RefreshChatWindow(); ns.ApplyBlizzardChatVisibility()
    end)
    win:SetScript("OnHide", function() ns.ApplyBlizzardChatVisibility() end)
    return win
end

-- /rbtour lints the floating chat window, expanded and minimized.
ns.tourExtras = ns.tourExtras or {}
table.insert(ns.tourExtras, {
    name = "Chat window",
    open = function() ns.SetChatWindowShown(true) end,
    frame = function() return win end,
    close = function() if win then ns.SetChatWindowShown(false) end end,
})
table.insert(ns.tourExtras, {
    name = "Chat window (minimized)",
    open = function() ns.SetChatWindowShown(true); if win then win:SetCompact(true) end end,
    frame = function() return win end,
    close = function() if win then win:SetCompact(false); ns.SetChatWindowShown(false) end end,
})

function ns.ApplyChatWindowAppearance()
    if not win then return end
    local cfg = Cfg()
    win:SetBackdropColor(0.055, 0.06, 0.075, cfg.alpha or 0.92)
    win:SetScale(cfg.scale or 1)
end

function ns.ApplyChatWindowLock()
    if win and win.grip then win.grip:SetShown(not Cfg().locked and not win.minimized) end
end

-- Unread totals shown on the Red Book button.
local function TotalUnread()
    local total = 0
    for _, room in ipairs(AllRooms()) do
        if room.key ~= "system" and not tostring(room.key):match("^public:") then
            total = total + (room.unread or tonumber(RedBookDB.chatUnread[room.key]) or 0)
        end
    end
    return total
end
ns.GetChatUnreadTotal = TotalUnread

-- The Red Book button is the front door to the chat: it carries the unread count, the heartbeat for waiting whispers and
-- a bright ring while Red Book chat has taken over from Blizzard's. (RedBook_UI.lua builds the badge and ping on it.)
function ns.UpdateChatLauncher()
    local button = ns.minimapBtn
    if not (button and button.chatBadge) then return end
    local unread = TotalUnread()
    button.chatBadge:SetText(unread > 0 and (unread > 99 and "99+" or tostring(unread)) or "")
    button.chatBadgeBack:SetShown(unread > 0)
    if ns.GetDMUnreadTotal() > 0 and PulseOn("chatHeartbeatDM") then button.ping:Show(); button.pingBeat:Start()
    else button.pingBeat:Stop(); button.ping:Hide() end
    -- Gold ring while Red Book chat is open (its window up, or the book on its Chat page).
    local on = Swapping() and ((win ~= nil and win:IsShown()) or ns.BookOnChatPage())
    local teal = ns.Eggs and ns.Eggs.IsTeal()
    if teal then
        button.ring:SetColorTexture(on and 0.45 or 0.2, on and 1 or 0.8, on and 0.9 or 0.7, 0.95)
    else
        button.ring:SetColorTexture(on and 1 or 212 / 255, on and 0.85 or 175 / 255, on and 0.35 or 55 / 255, 0.95)
    end
end

-- Kept so older callers still work; there is no separate chat button any more.
function ns.CreateChatLauncher() ns.UpdateChatLauncher() end

-- The chat window always sits one strata below the book, so the book is on top of it however the book is raised or demoted.
local STRATA_ORDER = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
function ns.SyncChatStrata()
    if not win then return end
    local want = "HIGH"
    local book = ns.bookFrame
    if book and book:IsShown() then
        local current = book:GetFrameStrata()
        for i, name in ipairs(STRATA_ORDER) do
            if name == current and i > 1 then want = STRATA_ORDER[i - 1] end
        end
    end
    if win:GetFrameStrata() ~= want then win:SetFrameStrata(want) end
end

function ns.IsChatWindowMouseOver()
    return win ~= nil and win:IsShown() and win:IsMouseOver()
end

-- The chat window follows what the book is doing: hidden while the book shows its Chat page, back when you leave it.
function ns.SyncChatWindow()
    local cfg = Cfg()
    local want = cfg.shown == true and not ns.BookOnChatPage()
    if want and not win then Build() end
    if win and win:IsShown() ~= want then win:SetShown(want) end
    ns.SyncChatStrata()
    ns.ApplyBlizzardChatVisibility()
    if ns.UpdateEscapeProxy then ns.UpdateEscapeProxy() end
end

function ns.SetChatWindowShown(show)
    Cfg().shown = show and true or false
    ns.SyncChatWindow()
end

-- The Red Book button: opens the chat when it is closed, closes everything chat-related when it is open.
function ns.ToggleChatWindow()
    local open = (win and win:IsShown()) or ns.BookOnChatPage()
    if open then
        Cfg().shown = false
        if ns.BookOnChatPage() then ns.bookFrame:Hide() end
        ns.SyncChatWindow()
    else
        ns.SetChatWindowShown(true)
    end
end

-- Escape steps down one level instead of closing everything: book -> chat window -> the Red Book button.
-- One invisible frame stands in the game's Escape list for both (the game would close them together).
local escapeProxy = CreateFrame("Frame", "RedBookEscapeProxy", UIParent)
escapeProxy:SetSize(1, 1); escapeProxy:SetPoint("CENTER"); escapeProxy:Hide()
if UISpecialFrames then tinsert(UISpecialFrames, "RedBookEscapeProxy") end
local escapeBusy = false
function ns.UpdateEscapeProxy()
    local book = ns.bookFrame and ns.bookFrame:IsShown()
    local chat = win and win:IsShown() and Cfg().escapeClosesChat ~= false
    local want = book or chat
    escapeBusy = true
    if want and not escapeProxy:IsShown() then escapeProxy:Show()
    elseif not want and escapeProxy:IsShown() then escapeProxy:Hide() end
    escapeBusy = false
end
escapeProxy:SetScript("OnHide", function()
    if escapeBusy then return end
    if ns.bookFrame and ns.bookFrame:IsShown() then
        ns.bookFrame:Hide()
        Cfg().shown = true
        ns.SyncChatWindow()
    elseif win and win:IsShown() then
        ns.SetChatWindowShown(false)
    end
    ns.UpdateEscapeProxy()
end)

SLASH_REDBOOKCHAT1 = "/rbchat"
SlashCmdList["REDBOOKCHAT"] = function(arg)
    ns.InitDB()
    arg = strtrim(arg or ""):lower()
    local mode = arg:match("^blizzard%s*(%a*)$")
    if mode then
        local want
        if mode == "on" or mode == "hide" then want = true
        elseif mode == "off" or mode == "show" then want = false
        else want = not Swapping() end
        Cfg().hideBlizzard = want
        if want and not (win and win:IsShown()) then ns.SetChatWindowShown(true) end
        ns.ApplyBlizzardChatVisibility()
        print("|cffd9383a[The Red Book]|r Blizzard chat is now " .. (want and "hidden while the Red Book chat window is open (the Red Book button switches between the two)." or "left visible alongside the Red Book chat window. Type /rbchat blizzard on to swap them again."))
    elseif arg == "lock" then
        Cfg().locked = not Cfg().locked
        ns.ApplyChatWindowLock()
        print("|cffd9383a[The Red Book]|r Chat window " .. (Cfg().locked and "locked." or "unlocked."))
    elseif arg == "reset" then
        local cfg = Cfg()
        cfg.left, cfg.top, cfg.width, cfg.height = nil, nil, nil, nil
        if win then
            win:ClearAllPoints(); win:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 30, 160); win:SetSize(780, 480)
        end
        print("|cffd9383a[The Red Book]|r Chat window reset.")
    else
        ns.ToggleChatWindow()
    end
end

-- Server messages, loot, XP and similar land in a system room so nothing is lost while Blizzard's chat is hidden. NPC speech and
-- boss emotes go there too, since Blizzard's chat shows them and swapping chats must not lose them.
local NPC_EVENTS = {
    CHAT_MSG_MONSTER_SAY = "says", CHAT_MSG_MONSTER_YELL = "yells", CHAT_MSG_MONSTER_WHISPER = "whispers",
    CHAT_MSG_MONSTER_EMOTE = "", CHAT_MSG_RAID_BOSS_EMOTE = "", CHAT_MSG_RAID_BOSS_WHISPER = "whispers",
}
local EXTRA_SYSTEM_EVENTS = {
    "CHAT_MSG_BG_SYSTEM_NEUTRAL", "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_OPENING",
    "CHAT_MSG_IGNORED", "CHAT_MSG_PET_INFO", "CHAT_MSG_COMBAT_GUILD_XP_GAIN", "CHAT_MSG_COMBAT_MISC_INFO",
}
local events = CreateFrame("Frame")
for _, name in ipairs(SYSTEM_EVENTS) do pcall(events.RegisterEvent, events, name) end
for _, name in ipairs(EXTRA_SYSTEM_EVENTS) do pcall(events.RegisterEvent, events, name) end
for name in pairs(NPC_EVENTS) do pcall(events.RegisterEvent, events, name) end
pcall(events.RegisterEvent, events, "UI_ERROR_MESSAGE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
local FRIEND_EVENTS = { FRIENDLIST_UPDATE = true, BN_FRIEND_LIST_SIZE_CHANGED = true, BN_FRIEND_INFO_CHANGED = true,
    BN_FRIEND_ACCOUNT_ONLINE = true, BN_FRIEND_ACCOUNT_OFFLINE = true }
for name in pairs(FRIEND_EVENTS) do pcall(events.RegisterEvent, events, name) end
local rosterPending = false
events:SetScript("OnEvent", function(_, event, text, sender)
    if event == "GUILD_ROSTER_UPDATE" or FRIEND_EVENTS[event] then
        -- The roster updates often; redraw the member list at most every two seconds.
        if win and win.membersShown and not rosterPending then
            rosterPending = true
            C_Timer.After(2, function() rosterPending = false; ns.RefreshChatMembers() end)
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        if not ns._chatWindowRestored then
            ns._chatWindowRestored = true
            C_Timer.After(2, function()
                -- One-time switch to swap mode (the chat button replaces Blizzard's chat while Red Book chat is open).
                local cfg = Cfg()
                if cfg.swapDefault ~= 2 then cfg.hideBlizzard = true; cfg.swapDefault = 2 end
                ns.CreateChatLauncher()
                -- Clear the crafting lines other players left in the system room before they were filtered out.
                local history = RedBookDB.chatHistory and RedBookDB.chatHistory.system
                if history and RedBookDB.chatSystemCrafting ~= true then
                    for i = #history, 1, -1 do
                        local line = type(history[i]) == "table" and history[i].msg
                        if type(line) == "string" and line:find(" creates ", 1, true) and not line:find("^You") then table.remove(history, i) end
                    end
                end
                -- The chat is the front door: it opens at login unless that is switched off in Settings > Chat.
                if cfg.openAtLogin ~= false then cfg.shown = true end
                if cfg.shown then ns.SetChatWindowShown(true) else ns.ApplyBlizzardChatVisibility() end
            end)
        end
        return
    end
    -- A guild command (invite...) was just sent: show the game's answer ("not found", "already in a guild", "no permission") here,
    -- because Blizzard's chat and its red error text are easy to miss while Red Book chat is up.
    local recent = ns.guildCommandAt and GetTime and (GetTime() - ns.guildCommandAt) < 30
    if recent and event == "UI_ERROR_MESSAGE" then
        if type(sender) == "string" and sender ~= "" then ns.ChatWindowNotice("|cffff8888" .. sender .. "|r") end
        return
    end
    if type(text) ~= "string" or text == "" then return end
    if event == "CHAT_MSG_SYSTEM" and (text:find(" has come online", 1, true) or text:find(" has gone offline", 1, true)) then return end
    if recent and event == "CHAT_MSG_SYSTEM" then ns.ChatWindowNotice(text); return end
    -- Other players' crafting floods the system room in a busy city; your own always shows (English wording; other languages keep everything).
    if event == "CHAT_MSG_TRADESKILLS" and not text:find("^You") and RedBookDB and RedBookDB.chatSystemCrafting ~= true
        and (not GetLocale or GetLocale():sub(1, 2) == "en") then return end
    local verb = NPC_EVENTS[event]
    if verb ~= nil then
        local who = type(sender) == "string" and sender ~= "" and sender or "Someone"
        if verb == "" then text = "|cffff8040" .. (text:find("%%s") and text:gsub("%%s", who) or (who .. " " .. text)) .. "|r"
        else text = "|cffffff9f" .. who .. " " .. verb .. ": " .. text .. "|r" end
    end
    ns.RecordChatMessage("system", "System", text, nil, true)
end)
