local addonName, ns = ...

-- Level-up Congrats cards. When a guildmate reaches a new level a small card slides in at the top of the screen with a Congrats! button
-- that posts one of your own friendly lines to guild chat. Nothing is ever sent without your click. Detection reads the guild roster
-- (so guildmates without the Red Book count too) and Red Book users also announce their own level-ups so the card comes at once.
-- Switch it off in Settings (RedBookDB.congrats = false).

local U = { levels = {}, shown = {}, active = {}, waiting = {}, lastPick = 0 }
ns.LevelUp = U

local MAX_CARDS = 3
local CARD_SECONDS = 60
local MAX_LINES = 20
local MAX_LINE = 200
local MAX_LEVEL = 100

-- {name} is the first name, {fullname} the whole name, {level} the new level
local DEFAULT_MESSAGES = {
    "Congratulations on level {level}, {name}!",
    "Level {level}! Well done, {name}!",
    "Ding! {name} is level {level} now. Nicely done!",
    "Grats on {level}, {name}! Keep going!",
    "Look at you, {name}, level {level} already! Congrats!",
    "{name} just hit level {level}! The guild is proud of you!",
}
U.DEFAULT_MESSAGES = DEFAULT_MESSAGES

local function DB() RedBookDB = RedBookDB or {}; return RedBookDB end
local function Me() return ns.CleanName(ns.GetPlayerFullName()) end
function U.Now() return GetTime and GetTime() or 0 end
function U.After(seconds, fn) if C_Timer and C_Timer.After then C_Timer.After(seconds, fn) else fn() end end

function U.Enabled() return DB().congrats ~= false end
function U.AnnounceOn() return DB().levelAnnounce ~= false end

-- ---------------------------------------------------------------------------
-- The message pool
-- ---------------------------------------------------------------------------
function U.Messages()
    local list = DB().congratsMessages
    if type(list) == "table" and #list > 0 then return list end
    return DEFAULT_MESSAGES
end

function U.MessagesText() return table.concat(U.Messages(), "\n") end

-- One line each; control characters and a leading slash (a chat command) are removed.
function U.SetMessages(text)
    local list = {}
    for line in (tostring(text or "") .. "\n"):gmatch("(.-)\r?\n") do
        line = strtrim((line:gsub("[%c]", " "))):gsub("^/+", "")
        line = strtrim(line)
        if line ~= "" and #list < MAX_LINES then list[#list + 1] = line:sub(1, MAX_LINE) end
    end
    DB().congratsMessages = #list > 0 and list or nil
    return #list > 0 and #list or #DEFAULT_MESSAGES
end

function U.Format(template, name, level)
    local full = ns.CleanName(name)
    local first = full:match("^(%S+)") or full
    local text = tostring(template or ""):gsub("{fullname}", function() return full end):gsub("{name}", function() return first end)
        :gsub("{level}", function() return tostring(level) end)
    return text:sub(1, 255)
end

-- A random line, never the one used just before when there is a choice.
function U.PickMessage(name, level)
    local list = U.Messages()
    local index = math.random(#list)
    if #list > 1 and index == U.lastPick then index = index % #list + 1 end
    U.lastPick = index
    return U.Format(list[index], name, level)
end

-- ---------------------------------------------------------------------------
-- Detecting a level-up
-- ---------------------------------------------------------------------------
local function ClassOf(name)
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, _, _, _, _, _, _, _, className = GetGuildRosterInfo(i)
        if full and ns.CleanName(full) == name then return className end
    end
end

-- Returns true when a card was queued.
function U.Notify(name, level, className)
    level = tonumber(level)
    if not (level and level >= 2 and level <= MAX_LEVEL and level % 1 == 0) then return false end
    name = ns.CleanName(name)
    if name == "" or name == Me() or not U.Enabled() then return false end
    local key = name .. ":" .. level
    if U.shown[key] then return false end
    U.shown[key] = true
    U.waiting[#U.waiting + 1] = { name = name, level = level, class = className or ClassOf(name) }
    if U.ShowNext then U.ShowNext() end
    return true
end

-- Reads the roster: a level is compared only with this session's last reading of the same name, so the first read, a name first seen
-- later and a guildmate who rejoins record a level without a card, and nothing pops for levels gained while you were away.
function U.OnRoster()
    if not (IsInGuild and IsInGuild()) then return end
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    if total == 0 then return end
    local primed = U.primed
    local me = Me()
    for i = 1, total do
        local full, _, _, level, _, _, _, _, _, _, className = GetGuildRosterInfo(i)
        if full then
            local name = ns.CleanName(full)
            level = tonumber(level) or 0
            local before = U.levels[name]
            if primed and before and level > before and name ~= me then U.Notify(name, level, className) end
            if level > 0 then U.levels[name] = level end
        end
    end
    U.primed = true
end

-- A guildmate running the Red Book says their own level-up the moment it happens.
function U.OnAnnounce(name, level)
    level = tonumber(level)
    if not level then return false end
    name = ns.CleanName(name)
    local before = U.levels[name]
    if level >= 2 and level <= MAX_LEVEL then U.levels[name] = math.max(before or 0, level) end
    return U.Notify(name, level)
end

-- ---------------------------------------------------------------------------
-- The cards
-- ---------------------------------------------------------------------------
local GOLD, GREY = "|cffd4af37", "|cff8e887e"

local function ClassColor(className)
    local color = className and RAID_CLASS_COLORS and RAID_CLASS_COLORS[className]
    if color then return string.format("|cff%02x%02x%02x", color.r * 255, color.g * 255, color.b * 255) end
    return "|cfff0e2c6"
end

local function Layout()
    for i, card in ipairs(U.active) do
        card:ClearAllPoints()
        card:SetPoint("TOP", UIParent, "TOP", 0, -150 - (i - 1) * 76)
    end
end

local function Dismiss(card)
    for i, c in ipairs(U.active) do
        if c == card then table.remove(U.active, i); break end
    end
    card:Hide()
    U.free = U.free or {}
    U.free[#U.free + 1] = card
    Layout()
    if U.ShowNext then U.ShowNext() end
end

local function NewCard()
    local card = ns.MakeFlatBox(UIParent, 0.06, 0.06, 0.08, 0.99, ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
    card:SetSize(360, 66)
    card:SetFrameStrata("DIALOG"); card:SetFrameLevel(480); card:EnableMouse(true)
    ns.ConfigureInternalPopover(card)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(34, 34)
    card.icon:SetPoint("TOPLEFT", 12, -12)
    card.line = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.line:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -1)
    card.line:SetPoint("TOPRIGHT", card, "TOPRIGHT", -30, -11)
    card.line:SetJustifyH("LEFT"); card.line:SetWordWrap(false); card.line:SetMaxLines(1)
    card.sub = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.sub:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -22)
    card.sub:SetPoint("TOPRIGHT", card, "TOPRIGHT", -108, -33)
    card.sub:SetJustifyH("LEFT"); card.sub:SetWordWrap(false); card.sub:SetMaxLines(1)
    card.cheer = ns.MakeFlatBtn(card, 92, 24, "Congrats!", "|cff44ff88")
    card.cheer:SetPoint("BOTTOMRIGHT", -10, 8)
    card.close = ns.MakeFlatBtn(card, 18, 18, "x", "|cffaaa38f")
    card.close:SetPoint("TOPRIGHT", -6, -6)
    card.close:SetScript("OnClick", function() Dismiss(card) end)
    card.cheer:SetScript("OnClick", function()
        local data = card.data
        if not data or data.sent then return end
        if data.sample then Dismiss(card); return end
        data.sent = true
        if IsInGuild() then SendChatMessage(U.PickMessage(data.name, data.level), "GUILD") end
        card.cheer.txt:SetText("|cff8e887eSent|r")
        U.After(1.5, function() if card.data == data then Dismiss(card) end end)
    end)
    card:SetScript("OnUpdate", function(self)
        if self.data and U.Now() - self.data.at > CARD_SECONDS then Dismiss(self) end
    end)
    return card
end

local function Fill(card, data)
    card.data = data
    data.at = U.Now()
    local coords = CLASS_ICON_TCOORDS and data.class and CLASS_ICON_TCOORDS[data.class]
    if coords then
        card.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        card.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        card.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
        card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    card.line:SetText(ClassColor(data.class) .. data.name .. "|r " .. GOLD .. "reached level " .. data.level .. "!|r")
    card.sub:SetText(GREY .. (data.sample and "A sample card: nothing is sent." or "Cheer them on in guild chat.") .. "|r")
    card.cheer.txt:SetText("|cff44ff88Congrats!|r")
end

-- Shows waiting cards while there is room for them.
function U.ShowNext()
    while #U.active < MAX_CARDS and #U.waiting > 0 do
        local data = table.remove(U.waiting, 1)
        local card = U.free and table.remove(U.free) or NewCard()
        Fill(card, data)
        U.active[#U.active + 1] = card
        card:Show(); card:Raise()
        Layout()
    end
end

-- A card for the tour and for trying it out; it sends nothing.
function U.ShowSample()
    local data = { name = ns.GetPlayerFullName(), level = (UnitLevel and UnitLevel("player")) or 10, class = select(2, UnitClass("player")), sample = true }
    U.waiting[#U.waiting + 1] = data
    U.ShowNext()
end

function U.HideAll()
    U.waiting = {}
    for i = #U.active, 1, -1 do Dismiss(U.active[i]) end
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_LEVEL_UP")
local rosterPending = false
events:SetScript("OnEvent", function(_, event, level)
    if event == "GUILD_ROSTER_UPDATE" then
        if rosterPending then return end
        rosterPending = true
        U.After(3, function() rosterPending = false; U.OnRoster() end)
    elseif event == "PLAYER_LEVEL_UP" then
        local newLevel = tonumber(level)
        if newLevel and U.AnnounceOn() and IsInGuild() then
            U.After(2, function() ns.QueueGuildSync("LB_LVL|" .. newLevel) end)
        end
    end
end)

ns.RegisterForm("CONGRATS_MESSAGES", {
    icon = "Interface\\Icons\\INV_Misc_Note_01", color = "ff44dd88",
    title = "Congrats messages",
    desc = "One message per line. The Congrats! button on a level-up card posts one of these to guild chat, picked at random. {name} is their first name, {fullname} the whole name and {level} the new level. Leave it empty to go back to the built-in lines.",
    accept = "Save",
    fields = {
        { key = "text", label = "Messages", hint = "Grats on {level}, {name}!", max = 1200, multiline = true, optional = true, height = 180,
            default = function() return U.MessagesText() end },
    },
    onAccept = function(v) U.SetMessages(v.text) end,
})

ns.tourExtras = ns.tourExtras or {}
table.insert(ns.tourExtras, {
    name = "Level-up card",
    open = function() U.ShowSample() end,
    frame = function() return U.active[1] end,
    close = function() U.HideAll() end,
})

SLASH_REDBOOKCONGRATS1 = "/rbcongrats"
SlashCmdList["REDBOOKCONGRATS"] = function() U.ShowSample() end
