local addonName, ns = ...

ns.activeChatChannel = ns.activeChatChannel or "general"
ns.chatView = ns.chatView or "Chat"

local function EnsureChatDB()
    ns.InitDB()
    RedBookDB.chatHistory = RedBookDB.chatHistory or {}
    RedBookDB.chatPinned = RedBookDB.chatPinned or {}
    RedBookDB.chatUnread = RedBookDB.chatUnread or {}
    RedBookDB.chatDMs = RedBookDB.chatDMs or {}
    RedBookDB.chatReactions = RedBookDB.chatReactions or {}
    RedBookDB.customChannels = RedBookDB.customChannels or {}
    if RedBookDB.chatSoundEnabled == nil then
        RedBookDB.chatSoundEnabled = RedBookCharDB and RedBookCharDB.chatAlertSound ~= false
    end
    RedBookCharDB = RedBookCharDB or {}
    RedBookCharDB.chatStatus = RedBookCharDB.chatStatus or "Online"
    RedBookDB.memberPresence = RedBookDB.memberPresence or {}
    RedBookDB.playerPresence = ns.NormalizePresence and ns.NormalizePresence(RedBookDB.playerPresence or "ONLINE") or "ONLINE"
    if RedBookDB.playerPresence == "BUSY" then
        RedBookCharDB.chatStatus = "DND"
    elseif RedBookDB.playerPresence == "AFK" then
        RedBookCharDB.chatStatus = "Away"
    elseif RedBookDB.playerPresence == "HIDDEN" then
        RedBookCharDB.chatStatus = "Hidden"
    else
        RedBookCharDB.chatStatus = "Online"
    end
    if RedBookCharDB.chatAlertSound == nil then RedBookCharDB.chatAlertSound = true end
    if not RedBookDB.bnKstringFixed then
        RedBookDB.bnKstringFixed = true
        -- Older builds saved session-bound "|Ks..|k" sender tokens; turn them into stable "bn:<id>" tokens.
        local function Fix(list, id)
            for _, m in ipairs(list or {}) do
                if type(m.sender) == "string" and m.sender:find("|K", 1, true) then m.sender = "bn:" .. id end
            end
        end
        for channel, list in pairs(RedBookDB.chatHistory) do
            local id = tostring(channel):match("^dm:bn:(%d+)$")
            if id then Fix(list, id) end
        end
        for _, thread in pairs(RedBookDB.chatDMs) do
            if thread.isBNet and thread.bnAccountID then Fix(thread.messages, tostring(thread.bnAccountID)) end
        end
    end
end

-- RealID names in chat events are "|Ks12|k" tokens that only mean something in the session that received them; saved to
-- disk they later show up as a different friend. BNet history therefore stores "bn:<accountID>" and resolves it live.
local function LiveBNetName(accountID)
    local id = tonumber(accountID)
    if not id then return nil end
    local function Pick(info)
        if type(info) ~= "table" then return nil end
        local game = info.gameAccountInfo or {}
        local name = (game.characterName and game.characterName ~= "" and game.characterName)
            or (info.accountName and info.accountName ~= "" and info.accountName)
            or (info.battleTag and info.battleTag ~= "" and info.battleTag) or nil
        return name
    end
    if C_BattleNet and C_BattleNet.GetAccountInfoByID then
        local ok, info = pcall(C_BattleNet.GetAccountInfoByID, id)
        local name = ok and Pick(info)
        if name then return name end
    end
    if C_BattleNet and C_BattleNet.GetNumFriends and C_BattleNet.GetFriendAccountInfo then
        for i = 1, C_BattleNet.GetNumFriends() do
            local info = C_BattleNet.GetFriendAccountInfo(i)
            if info and tonumber(info.bnetAccountID or info.accountID or info.id) == id then
                local name = Pick(info)
                if name then return name end
            end
        end
    end
    if BNGetFriendInfoByID then
        local ok, _, accountName, battleTag, _, characterName = pcall(BNGetFriendInfoByID, id)
        if ok then
            if characterName and characterName ~= "" then return characterName end
            if accountName and accountName ~= "" then return accountName end
            if battleTag and battleTag ~= "" then return battleTag end
        end
    end
    return nil
end

-- Item links contain "|", which is the sync field separator. The sync copy sends it as a control character and the receiver
-- turns it back, so links survive (old builds show the character, never a garbled "/" in place of the pipe).
local function EncodePipes(text) return (tostring(text or ""):gsub("|", "\1")) end
local function DecodePipes(text) return (tostring(text or ""):gsub("\1", "|")) end

local function CleanName(name)
    local token = tostring(name or ""):match("^bn:(%d+)$")
    if token then return LiveBNetName(token) or "RealID Friend" end
    if Ambiguate then
        local clean = Ambiguate(tostring(name or ""), "none")
        if clean and clean ~= "" then return clean end
    end
    if ns.CleanName then return ns.CleanName(name) end
    return tostring(name or ""):gsub("%-[^%-]+$", "")
end

-- Chat events carry the sender's GUID, which is the only way to learn the class of a
-- stranger in a public channel. Remembered per name so older messages keep their colour.
function ns.RememberSenderClass(sender, guid)
    if not guid or guid == "" or not GetPlayerInfoByGUID then return end
    local ok, _, classFile = pcall(GetPlayerInfoByGUID, guid)
    if not ok or type(classFile) ~= "string" or classFile == "" then return end
    local name = CleanName(sender)
    if name == "" then return end
    RedBookDB.classCache = RedBookDB.classCache or {}
    if RedBookDB.classCache[name] ~= classFile then
        RedBookDB.classCacheCount = (RedBookDB.classCacheCount or 0) + 1
        if RedBookDB.classCacheCount > 2000 then
            RedBookDB.classCache = {}
            RedBookDB.classCacheCount = 1
        end
        RedBookDB.classCache[name] = classFile
    end
end

local function BNetKey(accountID)
    local id = tonumber(accountID)
    if id and id ~= 0 then return "bn:" .. tostring(id) end
    return nil
end

local function ActiveBNetAccountID(channel)
    channel = tostring(channel or "")
    local id = channel:match("^dm:bn:(%d+)$")
    if id then return tonumber(id) end
    return nil
end

local function ResolveBNetDisplayName(senderName, accountID)
    local clean = CleanName(senderName)
    local id = tonumber(accountID)
    if C_BattleNet and C_BattleNet.GetNumFriends and C_BattleNet.GetFriendAccountInfo then
        for i = 1, C_BattleNet.GetNumFriends() do
            local info = C_BattleNet.GetFriendAccountInfo(i)
            if info then
                local infoID = tonumber(info.accountID or info.bnetAccountID or info.id)
                if id and infoID == id then
                    local game = info.gameAccountInfo or {}
                    return (game.characterName and game.characterName ~= "" and game.characterName)
                        or (info.accountName and info.accountName ~= "" and info.accountName)
                        or (info.battleTag and info.battleTag ~= "" and info.battleTag)
                        or clean
                end
            end
        end
    end
    if clean ~= "" then return clean end
    return "RealID Friend"
end

-- Name to show for a whisper thread; RealID threads always resolve live (see LiveBNetName).
function ns.ThreadDisplayName(thread)
    if not thread then return "" end
    if thread.isBNet then
        local live = LiveBNetName(thread.bnAccountID)
        if live then return live end
        local saved = tostring(thread.name or "")
        if saved == "" or saved:find("|K", 1, true) then return "RealID Friend" end
        return saved
    end
    return tostring(thread.name or "")
end

local function GetOnlineBNetFriends()
    local friends = {}
    if not (C_BattleNet and C_BattleNet.GetNumFriends and C_BattleNet.GetFriendAccountInfo) then
        return friends
    end
    for i = 1, C_BattleNet.GetNumFriends() do
        local info = C_BattleNet.GetFriendAccountInfo(i)
        if info then
            local game = info.gameAccountInfo or {}
            local accountID = tonumber(info.accountID or info.bnetAccountID or info.id)
            local characterName = game.characterName
            local accountName = info.accountName or info.battleTag or "RealID Friend"
            local displayName = characterName and characterName ~= "" and characterName or accountName
            local isOnline = info.isOnline == true or game.isOnline == true
            local isWoW = not game.clientProgram or game.clientProgram == "" or game.clientProgram == "WoW"
            if isOnline and isWoW and accountID then
                friends[#friends + 1] = {
                    accountID = accountID,
                    name = CleanName(displayName),
                    accountName = accountName,
                    zone = game.areaName or "",
                    classFile = "",
                    online = true,
                    isAFK = game.isAFK == true,
                    isDND = game.isDND == true,
                    isBNet = true
                }
            end
        end
    end
    table.sort(friends, function(a, b) return a.name:lower() < b.name:lower() end)
    return friends
end

local function GuildMembers()
    local members = {}
    if not IsInGuild or not IsInGuild() then return members end
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local name, rank, rankIndex, level, _, zone, note, offNote, online, status, classFile =
            GetGuildRosterInfo(i)
        if name then
            members[#members + 1] = {
                name = CleanName(name),
                rank = rank or "",
                rankIndex = tonumber(rankIndex) or 99,
                level = tonumber(level) or 0,
                zone = zone or "",
                online = online and true or false,
                status = status,
                classFile = classFile or ""
            }
        end
    end
    table.sort(members, function(a, b)
        if a.online ~= b.online then return a.online end
        return a.name < b.name
    end)
    return members
end

local function GetMember(name)
    local target = CleanName(name):lower()
    for _, member in ipairs(GuildMembers()) do
        if member.name:lower() == target then return member end
    end
    return nil
end

local function StatusText(member)
    if not member then return "Offline" end
    local state
    if member.isBNet then
        state = ns.GetMemberPresenceState(member.name, member.online, member.isAFK, member.isDND, member.isAFK, member.isDND)
    else
        local status = tonumber(member.status) or 0
        state = ns.GetMemberPresenceState(member.name, member.online, status == 1, status == 2)
    end
    return state
end

local function StatusColor(member)
    if not member then return 0.48, 0.52, 0.56 end
    local _, r, g, b, a
    if member.isBNet then
        _, r, g, b, a = ns.GetMemberPresenceState(member.name, member.online, member.isAFK, member.isDND, member.isAFK, member.isDND)
    else
        local status = tonumber(member.status) or 0
        _, r, g, b, a = ns.GetMemberPresenceState(member.name, member.online, status == 1, status == 2)
    end
    return r, g, b
end

local function SetClassIcon(texture, classFile)
    if classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile] then
        texture:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        texture:SetTexCoord(unpack(CLASS_ICON_TCOORDS[classFile]))
    else
        texture:SetTexture("Interface\\Icons\\INV_Misc_Head_Human_01")
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

local function GetChatClass(sender)
    local clean = CleanName(sender)
    local classFile
    if clean == CleanName(UnitName("player") or "") then
        classFile = select(2, UnitClass("player"))
    end
    if not classFile then
        local member = GetMember(clean)
        if member and member.classFile ~= "" then classFile = member.classFile end
    end
    if not classFile and RedBookDB.classCache then classFile = RedBookDB.classCache[clean] end
    if not classFile then classFile = select(2, UnitClass(clean)) end
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    return classFile, color
end

local function FormatClassColor(name, classFile)
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if not color then color = { r = 0.80, g = 0.78, b = 0.72 } end
    return string.format("|cff%02x%02x%02x%s|r",
        math.floor(color.r * 255 + 0.5),
        math.floor(color.g * 255 + 0.5),
        math.floor(color.b * 255 + 0.5),
        CleanName(name))
end

-- Guild names of players you meet in public chat. The game only tells you a player's guild for units you can target, mouse
-- over, group with or find with /who, so every name learned that way is remembered (and kept between sessions, newest 600).
local GUILD_CACHE_MAX = 600
local function GuildCache()
    ns.InitDB()
    RedBookDB.playerGuilds = RedBookDB.playerGuilds or {}
    return RedBookDB.playerGuilds
end

function ns.NoteGuildName(name, guild)
    if type(name) ~= "string" or name == "" then return end
    local cache = GuildCache()
    local key = CleanName(name):lower()
    guild = type(guild) == "string" and guild or ""
    local entry = cache[key]
    if entry and entry.g == guild then entry.t = time(); return end
    cache[key] = { g = guild, t = time() }
    ns.guildCacheCount = (ns.guildCacheCount or 0) + 1
    if ns.guildCacheCount > GUILD_CACHE_MAX + 100 then
        local list = {}
        for k, v in pairs(cache) do list[#list + 1] = { k = k, t = v.t or 0 } end
        table.sort(list, function(a, b) return a.t > b.t end)
        for i = GUILD_CACHE_MAX + 1, #list do cache[list[i].k] = nil end
        ns.guildCacheCount = math.min(#list, GUILD_CACHE_MAX)
    end
end

function ns.NoteUnitGuild(unit)
    local ok = pcall(function()
        if not (unit and UnitExists(unit) and UnitIsPlayer(unit)) then return end
        local name = UnitName(unit)
        if not name then return end
        local guild = GetGuildInfo(unit)
        -- A missing guild right after a target change can just mean the data has not arrived yet; only remember real guilds.
        if guild and guild ~= "" then ns.NoteGuildName(name, guild) end
    end)
    return ok
end

function ns.GetKnownGuild(name)
    if type(name) ~= "string" or name == "" then return nil end
    local clean = CleanName(name)
    local member = GetMember(clean)
    if member then
        local own = ns.GetGuildLabel and ns.GetGuildLabel()
        if own and own ~= "" and own ~= "Solo Adventurer" then return own end
    end
    local entry = GuildCache()[clean:lower()]
    if entry and entry.g ~= "" then return entry.g end
    return nil
end

-- " <Guild>" in grey after a sender's name in public chat, whispers and group chat (not in guild rooms, where it would be noise).
function ns.FormatChatGuildTag(sender, channel)
    if channel == "general" or channel == "officers" then return "" end
    local guild = ns.GetKnownGuild(sender)
    if not guild then return "" end
    return " |cff8e887e<" .. guild .. ">|r"
end

local function ChannelTitle(channel)
    if not channel then return "# guild" end
    if channel:match("^dm:") then
        local accountID = ActiveBNetAccountID(channel)
        if accountID then
            local thread = RedBookDB.chatDMs and RedBookDB.chatDMs[BNetKey(accountID)]
            return "@ " .. CleanName(thread and ns.ThreadDisplayName(thread) or ResolveBNetDisplayName("", accountID))
        end
        return "@ " .. CleanName(channel:gsub("^dm:", ""))
    end
    local names = {
        general = "# guild",
        officers = "# officer",
        raid = "# raid-strategy",
        lfg = "# dungeon-lfg",
        log = "# war-room-log",
        ["public:general"] = "# 1. General",
        ["public:trade"] = "# 2. Trade",
        ["public:localdefense"] = "# 3. LocalDefense",
        ["public:lfg"] = "# 4. LookingForGroup",
        ["public:say"] = "# Say Wha?",
        ["public:yell"] = "# Screamers"
    }
    if channel:match("^custom:") then
        return "# " .. tostring(channel:gsub("^custom:", ""):gsub("-", " "))
    end
    if channel:match("^club:") then
        local room = ns.chatRoomByKey and ns.chatRoomByKey[channel]
        return room and room.label or "# channel"
    end
    return names[channel] or "# " .. tostring(channel):gsub("_", "-")
end

-- One plain-language line under the room title so every room says what it is and who sees it.
local function ChannelDescription(channel)
    channel = channel or "general"
    if channel:match("^dm:bn:") then return "RealID whisper - only you and this friend" end
    if channel:match("^dm:") then return "Direct message - sent as a whisper, only you and this person" end
    if channel == "general" then return "Guild chat - the same as /g, everyone in the guild sees it" end
    if channel == "officers" then return "Officer chat - the same as /o, officers only" end
    if channel == "log" then return "War Room Log - what you post here is saved to the guild Chronicle" end
    if channel == "public:say" then return "Say - nearby players only (same as /s)" end
    if channel == "public:yell" then return "Yell - a wider area than Say (same as /y)" end
    if channel:match("^public:") then return "Public WoW channel - open to everyone on the server" end
    if channel:match("^custom:") then return "Red Book channel - only guildies running Red Book can see this" end
    if channel:match("^club:") then return "Guild Communities channel - live messages only" end
    return ""
end

-- Same message gives the same id on every client, so pins and reactions line up between players.
local function MessageId(channel, message)
    local text = tostring(channel) .. "\1" .. tostring(message.sender or "") .. "\1" .. tostring(message.msg or "")
    local hash = 5381
    for i = 1, #text do hash = (hash * 33 + text:byte(i)) % 4294967291 end
    return string.format("%x", hash)
end

local function ChannelHistoryKey(channel)
    if channel == "officers" then return "officers" end
    if channel == "group" or channel == "raid" then return "group" end
    if channel == "system" then return "system" end
    if channel == "lfg" then return "lfg" end
    if channel == "log" then return "log" end
    if type(channel) == "string" and (
        channel == "public:general" or channel == "public:trade" or
        channel == "public:localdefense" or channel == "public:lfg" or
        channel == "public:say" or channel == "public:yell" or
        channel:match("^custom:") or channel:match("^club:")
    ) then return channel end
    if channel and channel:match("^dm:") then return channel end
    return "general"
end

-- The chat type that reaches your current group: instance group first, then raid, then party.
function ns.GetGroupChatType()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

function ns.GetGuildChatRooms()
    EnsureChatDB()
    local rooms = {}
    if IsInGuild and IsInGuild() then
        rooms[#rooms + 1] = { key = "general", label = "# guild", chatType = "GUILD" }
        if ns.IsOfficer and ns.IsOfficer() then
            rooms[#rooms + 1] = { key = "officers", label = "# officer", chatType = "OFFICER" }
        end
    end
    local inGroup = ns.GetGroupChatType() ~= nil
    if inGroup or #(RedBookDB.chatHistory and RedBookDB.chatHistory.group or {}) > 0 then
        rooms[#rooms + 1] = { key = "group", label = "# group", group = true }
    end
    rooms[#rooms + 1] = { key = "log", label = "# war-room-log" }
    rooms[#rooms + 1] = { key = "system", label = "# system" }
    if C_Club and C_Club.GetGuildClubId and C_Club.GetStreams then
        local okClub, clubId = pcall(C_Club.GetGuildClubId)
        local okStreams, streams = false, nil
        if okClub and clubId then okStreams, streams = pcall(C_Club.GetStreams, clubId) end
        if okStreams and type(streams) == "table" then
            local streamTypes = Enum and Enum.ClubStreamType
            for _, stream in ipairs(streams) do
                local builtIn = streamTypes and (stream.streamType == streamTypes.Guild or stream.streamType == streamTypes.Officer)
                if not builtIn and stream.streamId and stream.name then
                    local label = strtrim(tostring(stream.name)):lower():gsub("%s+", "-")
                    rooms[#rooms + 1] = {
                        key = "club:" .. tostring(clubId) .. ":" .. tostring(stream.streamId),
                        label = "# " .. label, club = true,
                    }
                    if C_Club.FocusStream then pcall(C_Club.FocusStream, clubId, stream.streamId) end
                end
            end
        end
    end
    for _, name in ipairs(RedBookDB.customChannels) do
        local clean = tostring(name or ""):lower():gsub("^%s*#", "")
        clean = strtrim(clean)
        if clean ~= "" then
            rooms[#rooms + 1] = { key = "custom:" .. clean, label = "# " .. clean, custom = true }
        end
    end
    rooms[#rooms + 1] = { key = "public:general", label = "# 1. General", public = true }
    rooms[#rooms + 1] = { key = "public:trade", label = "# 2. Trade", public = true }
    rooms[#rooms + 1] = { key = "public:localdefense", label = "# 3. LocalDefense", public = true }
    rooms[#rooms + 1] = { key = "public:lfg", label = "# 4. LookingForGroup", public = true }
    rooms[#rooms + 1] = { key = "public:say", label = "# Say Wha?", public = true }
    rooms[#rooms + 1] = { key = "public:yell", label = "# Screamers", public = true }
    ns.chatRoomByKey = {}
    for _, room in ipairs(rooms) do ns.chatRoomByKey[room.key] = room end
    return rooms
end

function ns.RecordChatMessage(channel, sender, message, stamp, skipBroadcast)
    EnsureChatDB()
    channel = ChannelHistoryKey(channel or "general")
    RedBookDB.chatHistory[channel] = RedBookDB.chatHistory[channel] or {}
    local senderName = CleanName(sender or ns.GetPlayerFullName())
    local bnID = ActiveBNetAccountID(channel)
    if bnID and senderName ~= CleanName(ns.GetPlayerFullName()) then senderName = "bn:" .. bnID end
    local stampText = stamp or date("%H:%M")
    local list = RedBookDB.chatHistory[channel]
    for i = #list, math.max(1, #list - 8), -1 do
        local prev = list[i]
        if prev and prev.ts == stampText and prev.sender == senderName and prev.msg == message then return end
    end
    local entry = {
        id = tostring(time()) .. "-" .. tostring(#list + 1),
        ts = stampText,
        sender = senderName,
        msg = tostring(message or ""),
        order = time()
    }
    list[#list + 1] = entry
    while #list > 80 do table.remove(list, 1) end

    if channel:match("^dm:") then
        local accountID = ActiveBNetAccountID(channel)
        local threadKey
        local shortName
        if accountID then
            threadKey = BNetKey(accountID)
            shortName = threadKey
        else
            shortName = CleanName(channel:gsub("^dm:", ""))
            threadKey = shortName
        end
        if threadKey ~= "" and threadKey then
            RedBookDB.chatDMs[threadKey] = RedBookDB.chatDMs[threadKey] or {
                messages = {},
                unreadCount = 0,
                lastUpdate = 0
            }
            local thread = RedBookDB.chatDMs[threadKey]
            thread.messages = thread.messages or {}
            thread.unreadCount = tonumber(thread.unreadCount) or 0
            thread.lastUpdate = time()
            if accountID then
                thread.isBNet = true
                thread.bnAccountID = accountID
                if senderName ~= CleanName(ns.GetPlayerFullName()) then
                    thread.name = ResolveBNetDisplayName(senderName, accountID)
                elseif thread.name == nil or thread.name == "" then
                    thread.name = ResolveBNetDisplayName("", accountID)
                end
            else
                thread.name = shortName
            end
            local member = GetMember(shortName)
            if member then
                thread.classFile = member.classFile
                thread.online = member.online
                thread.level = member.level
                thread.zone = member.online and member.zone or ""
                thread.status = member.status
            elseif thread.classFile == nil then
                thread.classFile = ""
            end
            thread.messages[#thread.messages + 1] = {
                timestamp = stampText,
                sender = senderName,
                text = tostring(message or ""),
                order = time()
            }
            while #thread.messages > 80 do table.remove(thread.messages, 1) end
            if senderName ~= CleanName(ns.GetPlayerFullName()) and ns.activeChatChannel ~= channel then
                thread.unreadCount = thread.unreadCount + 1
            end
        end
    end

    if not skipBroadcast then
        if channel == "general" and SendChatMessage then SendChatMessage(tostring(message), "GUILD")
        elseif channel == "officers" and SendChatMessage then SendChatMessage(tostring(message), "OFFICER")
        elseif channel:match("^club:") and C_Club and C_Club.SendMessage then
            local clubId, streamId = channel:match("^club:(%d+):(%d+)")
            if clubId then pcall(C_Club.SendMessage, tonumber(clubId), tonumber(streamId), tostring(message)) end
        elseif channel == "group" and SendChatMessage then
            local chatType = ns.GetGroupChatType()
            if chatType then SendChatMessage(tostring(message), chatType)
            else print("|cffd9383a[The Red Book]|r You are not in a group, so nobody saw that.") end
        elseif channel == "lfg" and C_ChatInfo and C_ChatInfo.SendAddonMessage then
            C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, "CHAT|lfg|" .. senderName .. "|" .. stampText .. "|" .. EncodePipes(message), "GUILD")
        elseif channel == "log" then
            ns.AddEntry("Guild Memory", tostring(message), true, true)
        elseif channel:match("^custom:") and C_ChatInfo and C_ChatInfo.SendAddonMessage then
            C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX,
                "CHAT|" .. channel .. "|" .. senderName .. "|" .. stampText .. "|" .. EncodePipes(message),
                "GUILD")
        elseif channel:match("^dm:") then
            local accountID = ActiveBNetAccountID(channel)
            if accountID then
                if BNSendWhisper then
                    BNSendWhisper(accountID, tostring(message))
                end
            elseif SendChatMessage then
                SendChatMessage(tostring(message), "WHISPER", nil, CleanName(channel:gsub("^dm:", "")))
            end
        end
        if channel ~= "group" and IsInGuild and IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage then
            C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX,
                "CHAT|" .. channel .. "|" .. senderName .. "|" .. stampText .. "|" .. EncodePipes(message),
                "GUILD")
        end
    end
    if senderName ~= ns.GetPlayerFullName() and channel ~= "system" then
        RedBookDB.chatUnread[channel] = (tonumber(RedBookDB.chatUnread[channel]) or 0) + 1
        if RedBookDB.chatSoundEnabled ~= false and RedBookCharDB.chatAlertSound and PlaySound
            and not channel:match("^public:") and channel ~= "log" and channel ~= "system" then
            PlaySound(SOUNDKIT.UI_BATTLEGROUND_DENY_PLACEMENT or 1, "Master")
        end
    end
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "CHAT" and ns.RefreshChatView then
        ns.RefreshChatView(ns.bookFrame)
    end
    if ns.RefreshChatWindow then ns.RefreshChatWindow(channel, entry) end
end

function ns.OnChannelChatMessage(text, sender, channelName, channelIndex)
    EnsureChatDB()
    local name = tostring(channelName or "")
    local key = nil
    if tonumber(channelIndex) == 1 or name:lower():find("general", 1, true) then key = "public:general"
    elseif tonumber(channelIndex) == 2 or name:lower():find("trade", 1, true) then key = "public:trade"
    elseif tonumber(channelIndex) == 3 or name:lower():find("localdefense", 1, true) then key = "public:localdefense"
    elseif tonumber(channelIndex) == 4 or name:lower():find("lookingforgroup", 1, true) then key = "public:lfg"
    end
    if key then ns.RecordChatMessage(key, sender, text, nil, true) end
end

function ns.OnNativeGuildChat(kind, text, sender)
    if kind == "officers" then
        local rankName = ns.RankKey(ns.GetGuildRank and ns.GetGuildRank() or "")
        if rankName ~= "big kahuna" and rankName ~= "little kahuna" then return end
    end
    ns.RecordChatMessage(kind == "officers" and "officers" or "general", sender, text, nil, true)
end

function ns.OnClubMessage(clubId, streamId, messageId)
    if not (C_Club and C_Club.GetMessageInfo) then return end
    local ok, info = pcall(C_Club.GetMessageInfo, clubId, streamId, messageId)
    if not ok or type(info) ~= "table" or not info.content then return end
    local author = info.author and info.author.name or "Unknown"
    ns.RecordChatMessage("club:" .. tostring(clubId) .. ":" .. tostring(streamId), author, info.content, nil, true)
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
end

SLASH_REDBOOKCHANNELS1 = "/rbchannels"
SlashCmdList["REDBOOKCHANNELS"] = function()
    local function say(text) print("|cffd9383a[Red Book channels]|r " .. text) end
    if not (C_Club and C_Club.GetGuildClubId) then say("Communities API (C_Club) is not available in this client.") return end
    local okClub, clubId = pcall(C_Club.GetGuildClubId)
    if not okClub or not clubId then say("No guild community found (GetGuildClubId returned nothing).") return end
    local okStreams, streams = pcall(C_Club.GetStreams, clubId)
    if not okStreams or type(streams) ~= "table" then say("GetStreams failed for club " .. tostring(clubId)) return end
    say("Guild club " .. tostring(clubId) .. " has " .. #streams .. " stream(s):")
    for _, stream in ipairs(streams) do
        say(tostring(stream.name) .. "  (id " .. tostring(stream.streamId) .. ", type " .. tostring(stream.streamType) .. ")")
    end
end

function ns.OnNativePartyChat(kind, text, sender)
    ns.RecordChatMessage("group", sender, text, nil, true)
end

-- Emotes appear in every room, but only from you, guildmates and your group so a busy city cannot flood the history.
function ns.OnEmoteMessage(kind, text, sender)
    local name = CleanName(sender or "")
    if name == "" then return end
    local relevant = name == CleanName(ns.GetPlayerFullName())
        or GetMember(name)
        or (UnitInParty and UnitInParty(name))
        or (UnitInRaid and UnitInRaid(name))
    if not relevant then return end
    local line = kind == "text" and tostring(text or "") or (name .. " " .. tostring(text or ""))
    line = "|cffff8040* " .. line .. "|r"
    for _, room in ipairs(ns.GetGuildChatRooms()) do
        if room.key ~= "log" then ns.RecordChatMessage(room.key, name, line, nil, true) end
    end
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
end

function ns.HandleAddonSync(message, sender)
    EnsureChatDB()
    local kind, a, b, c, d, e, f = strsplit("|", tostring(message or ""), 7)
    if kind == "PRESENCE" and a then
        local presence = ns.NormalizePresence and ns.NormalizePresence(a) or "ONLINE"
        RedBookDB.memberPresence[ns.CleanName(sender)] = presence
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshChatView then
            ns.RefreshChatView(ns.bookFrame)
        end
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshSidebarNav then
            ns.RefreshSidebarNav(ns.bookFrame)
        end
    elseif kind == "VER" and a then
        if ns.OnPeerVersion then ns.OnPeerVersion(sender, a, b) end
    elseif kind == "CHAT" and a and b and d then
        -- Group chat is private to the group; a guildmate must never be able to write into it.
        if ChannelHistoryKey(a) == "group" then return end
        ns.RecordChatMessage(a, b, DecodePipes(d), c, true)
    elseif kind == "CHATPIN" and a and b then
        RedBookDB.chatPinned[a] = RedBookDB.chatPinned[a] or {}
        local found = false
        for _, pin in ipairs(RedBookDB.chatPinned[a]) do if pin.id == b then found = true end end
        if not found then table.insert(RedBookDB.chatPinned[a], { id = b, sender = c or sender, msg = DecodePipes(d or ""), ts = e or "" }) end
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
    elseif kind == "CHATUNPIN" and a and b then
        RedBookDB.chatPinned[a] = RedBookDB.chatPinned[a] or {}
        for i = #RedBookDB.chatPinned[a], 1, -1 do
            if RedBookDB.chatPinned[a][i].id == b then table.remove(RedBookDB.chatPinned[a], i) end
        end
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
    elseif kind == "CHATREACTION" and a and b and c then
        RedBookDB.chatReactions[a] = RedBookDB.chatReactions[a] or {}
        RedBookDB.chatReactions[a][b] = RedBookDB.chatReactions[a][b] or {}
        local reactions = RedBookDB.chatReactions[a][b]
        if c:sub(1, 1) == "-" then
            local reaction = c:sub(2)
            reactions[reaction] = math.max(0, (tonumber(reactions[reaction]) or 0) - 1)
        else
            reactions[c] = (tonumber(reactions[c]) or 0) + 1
        end
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
    elseif kind == "ENTRY" and a and c and d then
        ns.AddEntry(c, d, false, false, a, b)
    elseif kind == "DKPL" and ns.OnDKPLedgerSync then
        ns.OnDKPLedgerSync(message, sender)
    elseif kind == "DKPL_REQ" and ns.OnDKPLedgerRequest then
        ns.OnDKPLedgerRequest(message, sender)
    elseif kind == "SYNC_REQ" then
        if ns.BroadcastPresence then ns.BroadcastPresence(RedBookDB.playerPresence or "ONLINE") end
        if ns.BroadcastVersion then ns.BroadcastVersion() end
        if ns.IsDKPOfficer() then
        if ns.BroadcastDKPRules then ns.BroadcastDKPRules() end
        C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX,
            string.format("BANK_GOLD|%d|||", tonumber(RedBookDB.bankGold) or 0), "GUILD")
        for _, item in ipairs(RedBookDB.bankStash) do
            C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX,
                string.format("BANK_ITEM|ADD|%s|%d|", item.name or "", tonumber(item.qty) or 1), "GUILD")
        end
        for _, request in ipairs(RedBookDB.bankRequests) do
            C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX,
                string.format("BANK_REQ|%s|%d|%s|%s", request.item or "", tonumber(request.qty) or 1, request.name or "", request.id or ""),
                "GUILD")
            if request.id and request.status then
                C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, string.format("BANK_REQS|%s|%s|", request.id, request.status), "GUILD")
            end
        end
        if ns.BroadcastRaidState then ns.BroadcastRaidState() end
        if ns.BroadcastBirthdays then ns.BroadcastBirthdays() end
        if ns.BroadcastFinder then ns.BroadcastFinder() end
        if ns.BroadcastGiving then ns.BroadcastGiving() end
        if ns.BroadcastStanding then ns.BroadcastStanding() end
        end
    end
end

local function CollectChannel(channel)
    EnsureChatDB()
    local key = ChannelHistoryKey(channel)
    local list = RedBookDB.chatHistory[key] or {}
    local out = {}
    if channel and tostring(channel):match("^dm:") then
        local accountID = ActiveBNetAccountID(channel)
        local threadKey = accountID and BNetKey(accountID) or CleanName(tostring(channel):gsub("^dm:", ""))
        local thread = RedBookDB.chatDMs and RedBookDB.chatDMs[threadKey]
        if thread and thread.messages then
            for i = math.max(1, #thread.messages - 79), #thread.messages do
                local message = thread.messages[i]
                if message then
                    out[#out + 1] = {
                        id = tostring(thread.lastUpdate or "") .. "-" .. tostring(i),
                        ts = message.timestamp or "",
                        sender = message.sender or shortName,
                        msg = message.text or "",
                        order = message.order or i
                    }
                end
            end
        end
        return out
    end
    for i = math.max(1, #list - 79), #list do
        if list[i] then out[#out + 1] = list[i] end
    end
    return out
end

local function MakeEditBox(parent, name, height)
    local edit = CreateFrame("EditBox", name, parent, "BackdropTemplate")
    edit:SetHeight(height or 26)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(220)
    edit:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1
    })
    edit:SetBackdropColor(0.09, 0.10, 0.13, 1)
    edit:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
    edit:SetFontObject(GameFontHighlightSmall)
    edit:SetTextInsets(8, 8, 0, 0)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return edit
end

local function MakeIconButton(parent, size, text)
    local button = ns.MakeFlatBtn(parent, size, size, text, "|cfff0e2c6")
    button:SetSize(size, size)
    return button
end

local function MakeScroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local child = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(child)
    ns.StyleScrollFrame(scroll)
    child.rows = {}
    scroll.child = child
    return scroll
end

local function ClearRows(scroll)
    if not scroll or not scroll.child then return end
    for _, row in pairs(scroll.child.rows or {}) do
        if row.beat then row.beat:Stop() end
        row:Hide()
    end
end

local function ExecuteSlashCommand(text)
    text = strtrim(tostring(text or ""))
    if text == "" or text:sub(1, 1) ~= "/" then return false end

    local token, args = text:match("^(/[^%s]+)%s*(.*)$")
    if not token then return false end
    token = token:lower()

    -- The game runs invites, removals and the like only from its own secure code; sending them from here is blocked
    -- ("Red Book blocked this function"). Hand them to a one-click secure button instead.
    if ns.IsProtectedSlash and ns.IsProtectedSlash(token) then
        return ns.ShowSecureCommand(text) and true or false
    end

    local chatEdit = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox

    if SlashCmdList then
        -- Red Book's own commands win when another addon registered the same word (ForeverBuffs also uses /rb), instead of
        -- whichever one pairs() happens to reach first.
        local keys = {}
        for key, handler in pairs(SlashCmdList) do
            if type(handler) == "function" then keys[#keys + 1] = key end
        end
        table.sort(keys, function(a, b)
            local ra, rb = tostring(a):find("^REDBOOK") and 0 or 1, tostring(b):find("^REDBOOK") and 0 or 1
            if ra ~= rb then return ra < rb end
            return tostring(a) < tostring(b)
        end)
        for _, key in ipairs(keys) do
            local handler = SlashCmdList[key]
            for i = 1, 20 do
                local alias = _G["SLASH_" .. tostring(key) .. i]
                if type(alias) == "string" and alias:lower() == token then
                    handler(args or "", chatEdit)
                    return true
                end
            end
        end
    end
    -- A command the game registers as SECURE (cast, target, invite, guild leave and so on) is refused when Red Book runs it: one
    -- click through a secure button instead.
    if type(SecureCmdList) == "table" and ns.ShowSecureCommand then
        for key in pairs(SecureCmdList) do
            for i = 1, 20 do
                local alias = _G["SLASH_" .. tostring(key) .. i]
                if type(alias) == "string" and alias:lower() == token then return ns.ShowSecureCommand(text) and true or false end
            end
        end
    end
    if chatEdit and chatEdit.SetText then
        chatEdit:SetText(text)
        if ChatEdit_SendText then
            ChatEdit_SendText(chatEdit, 0)
            return true
        elseif ChatEdit_ParseText then
            ChatEdit_ParseText(chatEdit, 0)
            return true
        end
    end

    if ChatFrame_OpenChat then
        ChatFrame_OpenChat(text)
        return true
    end
    return false
end

-- Sends typed text to a room. Returns false when nothing was sent (so callers keep the typed text).
function ns.SendChatToChannel(channel, text)
    if channel == "public:say" or channel == "public:yell" then
        if SendChatMessage then SendChatMessage(text, channel == "public:say" and "SAY" or "YELL") end
    elseif channel == "group" then
        -- The game echoes your own group message back as a chat event, which records it once.
        local chatType = ns.GetGroupChatType()
        if not chatType then
            print("|cffe5b84b[The Red Book]|r You are not in a group, so that was not sent.")
            return false
        end
        if SendChatMessage then SendChatMessage(text, chatType) end
    elseif channel == "public:general" or channel == "public:trade" or channel == "public:localdefense" or channel == "public:lfg" then
        local channelName = channel == "public:general" and "General"
            or channel == "public:trade" and "Trade"
            or channel == "public:localdefense" and "LocalDefense"
            or "LookingForGroup"
        local channelID = GetChannelName and GetChannelName(channelName)
        if tonumber(channelID) and tonumber(channelID) > 0 and SendChatMessage then
            SendChatMessage(text, "CHANNEL", nil, tonumber(channelID))
            ns.RecordChatMessage(channel, ns.GetPlayerFullName(), text, nil, true)
        else
            print("|cffe5b84b[The Red Book]|r You are not in the " .. channelName .. " channel, so that was not sent. Join it from the Blizzard chat window first.")
            return false
        end
    else
        ns.RecordChatMessage(channel, ns.GetPlayerFullName(), text)
    end
    return true
end

ns.CollectChatChannel = CollectChannel
ns.RunChatSlash = ExecuteSlashCommand
ns.SetChatClassIcon = SetClassIcon
ns.GetChatGuildMembers = GuildMembers

-- Character friends (online and offline) plus Battle.net friends who are online in WoW, shaped like guild members, for the
-- member list beside the chat. This is the whole list when you are not in a guild.
function ns.GetChatFriends()
    local out, seen = {}, {}
    local count = tonumber(C_FriendList and C_FriendList.GetNumFriends and (C_FriendList.GetNumFriends() or 0)) or 0
    for i = 1, count do
        pcall(function()
            local info = C_FriendList.GetFriendInfoByIndex and C_FriendList.GetFriendInfoByIndex(i)
            if type(info) ~= "table" or type(info.name) ~= "string" or info.name == "" then return end
            local name = CleanName(info.name)
            local classFile = ""
            if info.guid and GetPlayerInfoByGUID then
                local _, file = GetPlayerInfoByGUID(info.guid)
                classFile = file or ""
            end
            seen[name:lower()] = true
            out[#out + 1] = { name = name, rank = "Friend", level = tonumber(info.level) or 0, zone = tostring(info.area or ""),
                online = info.connected and true or false, classFile = classFile, status = info.dnd and 2 or (info.afk and 1 or 0), isFriend = true }
        end)
    end
    for _, friend in ipairs(GetOnlineBNetFriends()) do
        if not seen[friend.name:lower()] then
            seen[friend.name:lower()] = true
            friend.rank, friend.isFriend, friend.level = "Battle.net friend", true, 0
            out[#out + 1] = friend
        end
    end
    table.sort(out, function(a, b)
        if a.online ~= b.online then return a.online end
        return a.name:lower() < b.name:lower()
    end)
    return out
end
ns.GetChatPresenceColor = StatusColor
ns.GetChatPresenceText = StatusText
function ns.GetChatSenderClass(sender)
    local classFile = GetChatClass(sender)
    return classFile
end
function ns.FormatChatSender(sender)
    local classFile = GetChatClass(sender)
    return FormatClassColor(sender, classFile)
end

local function SendFromComposer(panel)
    local edit = panel.composer
    local text = strtrim(edit:GetText() or "")
    if text == "" then return end
    if edit.history then
        edit.history[#edit.history + 1] = text
        while #edit.history > 50 do table.remove(edit.history, 1) end
        edit.historyIndex = 0
    end
    if text:sub(1, 1) == "/" then
        ExecuteSlashCommand(text)
        edit:SetText("")
        return
    end
    local channel = ns.activeChatChannel or "general"
    if not ns.SendChatToChannel(channel, text) then return end
    edit:SetText("")
    if C_Timer and C_Timer.After then
        C_Timer.After(0.05, function()
            if ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
        end)
    end
end

local function FormatMentionText(text)
    local out = tostring(text or "")
    local player = CleanName(UnitName("player") or "")
    if player ~= "" then
        out = out:gsub("@?" .. player:gsub("([^%w])", "%%%1"), "|cffd4af37@" .. player .. "|r")
    end
    return out
end

-- Makes sure a whisper thread exists for a guild member (so it shows in the direct message lists) and returns its room key.
function ns.StartDirectMessage(name)
    EnsureChatDB()
    local shortName = CleanName(name)
    if shortName == "" then return nil end
    RedBookDB.chatDMs[shortName] = RedBookDB.chatDMs[shortName] or { messages = {}, unreadCount = 0, lastUpdate = time(), name = shortName }
    local thread = RedBookDB.chatDMs[shortName]
    thread.name = thread.name or shortName
    thread.lastUpdate = time()
    thread.unreadCount = 0
    local member = GetMember(shortName)
    if member then thread.classFile = member.classFile; thread.level = member.level; thread.online = member.online end
    RedBookDB.chatUnread["dm:" .. shortName] = 0
    return "dm:" .. shortName
end

local function OpenDM(name)
    local shortName = CleanName(name)
    ns.mainPage = "CAMP_FIRE"
    ns.currentFilter = "CHAT"
    ns.activeChatChannel = "dm:" .. shortName
    ns.chatView = "Chat"
    RedBookDB.chatUnread[ns.activeChatChannel] = 0
    if RedBookDB.chatDMs and RedBookDB.chatDMs[shortName] then
        RedBookDB.chatDMs[shortName].unreadCount = 0
    end
    if ns.bookFrame then
        if ns.bookFrame.RefreshPages then ns.bookFrame:RefreshPages()
        elseif ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
    end
end

local function OpenBNetDM(accountID, name)
    local id = tonumber(accountID)
    if not id then return end
    EnsureChatDB()
    local key = BNetKey(id)
    local displayName = ResolveBNetDisplayName(name, id)
    RedBookDB.chatDMs[key] = RedBookDB.chatDMs[key] or {
        messages = {},
        unreadCount = 0,
        lastUpdate = 0
    }
    local thread = RedBookDB.chatDMs[key]
    thread.isBNet = true
    thread.bnAccountID = id
    thread.name = displayName
    thread.unreadCount = 0
    thread.classFile = ""
    thread.online = true
    ns.mainPage = "CAMP_FIRE"
    ns.currentFilter = "CHAT"
    ns.activeChatChannel = "dm:bn:" .. tostring(id)
    ns.chatView = "Chat"
    RedBookDB.chatUnread[ns.activeChatChannel] = 0
    if ns.bookFrame then
        if ns.bookFrame.RefreshPages then ns.bookFrame:RefreshPages()
        elseif ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
    end
end

-- One scrolling list of rooms in the book's left rail. Returns the unread total of the rooms listed.
local function RenderRooms(panel, scroll, channelRows)
    ClearRows(scroll)
    local channelChild = scroll.child
    channelChild:SetWidth(scroll:GetWidth())
    local listUnread = 0

    local y = -4
    local lastRowTop = nil
    for i, room in ipairs(channelRows) do
        local filter = strtrim(panel.search:GetText() or "")
        if filter == "" or room.label:lower():find(filter:lower(), 1, true) then
            if filter ~= "" and not panel.searchPick then panel.searchPick = { room = room.key } end
            local row = channelChild.rows[i]
            row = row or CreateFrame("Button", nil, channelChild, "BackdropTemplate")
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", channelChild, "TOPLEFT", 0, y)
            row:SetPoint("TOPRIGHT", channelChild, "TOPRIGHT", 0, y)
            row:SetHeight(20)
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            local active = (ns.activeChatChannel or "general") == room.key
            row:SetBackdropColor(active and 38 / 255 or 0.075, active and 43 / 255 or 0.080, active and 54 / 255 or 0.095, 1)
            row:SetBackdropBorderColor(active and 212 / 255 or 46 / 255, active and 175 / 255 or 50 / 255, active and 55 / 255 or 60 / 255, 1)
            if not row.txt then
                row.txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.txt:SetPoint("LEFT", 28, 0)
                row.badge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.badge:SetPoint("RIGHT", -6, 0)
                row.remove = MakeIconButton(row, 16, "x")
                row.remove:SetPoint("RIGHT", -6, 0)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(14, 14)
                row.icon:SetPoint("LEFT", 8, 0)
                row.accent = row:CreateTexture(nil, "OVERLAY")
                row.accent:SetSize(3, 21)
                row.accent:SetPoint("LEFT", 0, 0)
                row.accent:SetColorTexture(212 / 255, 175 / 255, 55 / 255, 1)
                -- soft glow while the room has unread messages
                row.glow = row:CreateTexture(nil, "BORDER")
                row.glow:SetPoint("TOPLEFT", 1, -1); row.glow:SetPoint("BOTTOMRIGHT", -1, 1)
                row.glow:SetColorTexture(0.95, 0.75, 0.25, 0.4); row.glow:SetBlendMode("ADD"); row.glow:SetAlpha(0)
                row.beat = ns.MakeBeat(row.glow, "slow")
            end
            local iconPath = "Interface\\Icons\\INV_Misc_Note_01"
            if room.key == "general" then iconPath = "Interface\\Icons\\Spell_Fire_Fire"
            elseif room.key == "officers" then iconPath = "Interface\\Icons\\INV_Misc_Key_03"
            elseif room.key == "group" then iconPath = "Interface\\Icons\\INV_Misc_GroupNeedMore"
            elseif room.key == "log" then iconPath = "Interface\\Icons\\INV_Misc_Book_09"
            elseif room.key == "public:general" then iconPath = "Interface\\Icons\\INV_Misc_Horn_02"
            elseif room.key == "public:trade" then iconPath = "Interface\\Icons\\INV_Misc_Coin_01"
            elseif room.key == "public:localdefense" then iconPath = "Interface\\Icons\\Ability_Defend"
            elseif room.key == "public:lfg" then iconPath = "Interface\\Icons\\INV_Misc_GroupNeedMore"
            elseif room.key == "public:say" then iconPath = "Interface\\Icons\\INV_Misc_Note_06"
            elseif room.key == "public:yell" then iconPath = "Interface\\Icons\\Ability_Warrior_BattleShout"
            elseif room.custom then iconPath = "Interface\\Icons\\INV_Misc_Note_01" end
            row.icon:SetTexture(iconPath)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.accent:SetShown(active)
            row.txt:SetText((active and "|cfff6d06a" or "|cfff0e2c6") .. room.label .. "|r")
            local unread = tonumber(RedBookDB.chatUnread[room.key]) or 0
            local activeRoom = (ns.activeChatChannel or "general") == room.key
            if not activeRoom then listUnread = listUnread + unread end
            row.badge:SetText(unread > 0 and "|cffd4af37" .. (unread > 99 and "99+" or tostring(unread)) .. "|r" or "")
            if unread > 0 and not activeRoom and ns.PulseOn("chatPulseRooms") then row.beat:Start() else row.beat:Stop() end
            row.remove:SetShown(false)
            if room.custom and ns.IsOfficer and ns.IsOfficer() then
                row.remove:SetShown(false)
                row.remove:SetScript("OnClick", function()
                    local name = room.key:gsub("^custom:", "")
                    for i = #RedBookDB.customChannels, 1, -1 do
                        if tostring(RedBookDB.customChannels[i]):lower():gsub("^%s*#", "") == name then table.remove(RedBookDB.customChannels, i) end
                    end
                    if ns.activeChatChannel == room.key then ns.activeChatChannel = "general" end
                    ns.RefreshChatView(ns.bookFrame)
                end)
                row.remove:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText("Remove this channel")
                    GameTooltip:AddLine("Takes it out of your list. Saved messages stay.", 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                row.remove:SetScript("OnLeave", function() GameTooltip:Hide() end)
                -- Hovering the x counts as hovering the row, so it does not vanish before it can be clicked.
                local function HideRemoveLater()
                    C_Timer.After(0.05, function()
                        if not row:IsMouseOver() then row.remove:Hide() end
                    end)
                end
                if not row.removeHooked then
                    row.removeHooked = true
                    row.remove:HookScript("OnLeave", HideRemoveLater)
                end
                row:SetScript("OnEnter", function() row.remove:Show(); row.badge:SetText("") end)
                row:SetScript("OnLeave", HideRemoveLater)
            else
                row:SetScript("OnEnter", nil)
                row:SetScript("OnLeave", nil)
            end
            row:SetScript("OnClick", function()
                ns.activeChatChannel = room.key
                RedBookDB.chatUnread[room.key] = 0
                ns.chatView = "Chat"
                ns.RefreshChatView(ns.bookFrame)
            end)
            row:Show()
            channelChild.rows[i] = row
            lastRowTop = y
            y = y - 22
        end
    end
    channelChild:SetHeight(math.max(1, math.abs(y)))
    return listUnread
end

-- A rail box title carries its unread count, and its header pulses while something is waiting.
local function SetRailTitle(container, title, unread, dm)
    local color = dm and "|cffff7fe0" or "|cffd4af37"
    container.titleText:SetText("|cff888888" .. title .. "|r" .. (unread > 0 and ("  " .. color .. unread .. "|r") or ""))
    local on = unread > 0 and ns.PulseOn(dm and "chatHeartbeatDM" or "chatPulseRooms")
    if on then container.headBeat:Start() else container.headBeat:Stop() end
end

local function RefreshLeftRail(panel)
    ClearRows(panel.dmScroll)
    panel.searchPick = nil

    -- Guild rooms, and the game's own feeds (public channels, say / yell, system) in a box of their own, as in the chat window.
    local guildRows, publicRows = {}, {}
    for _, room in ipairs(ns.GetGuildChatRooms()) do
        local key = tostring(room.key)
        table.insert((key:match("^public:") or key == "system") and publicRows or guildRows, room)
    end
    local chUnread = RenderRooms(panel, panel.channelScroll, guildRows)
    local pubUnread = RenderRooms(panel, panel.pubScroll, publicRows)
    SetRailTitle(panel.channelsContainer, "GUILD CHANNELS", chUnread, false)
    SetRailTitle(panel.pubContainer, "PUBLIC FEEDS", pubUnread, false)
    local dmUnread = 0

    local dmChild = panel.dmScroll.child
    dmChild:SetWidth(panel.dmScroll:GetWidth())
    local query = strtrim(panel.search:GetText() or "")
    local dy = 0
    local rowIndex = 0
    local dmEntries = {}
    local dmSeen = {}
    local threads = {}
    for name, thread in pairs(RedBookDB.chatDMs or {}) do
        threads[#threads + 1] = {
            name = CleanName(name),
            thread = thread
        }
    end
    -- Conversations with unread messages first, then the most recent.
    table.sort(threads, function(a, b)
        local ua, ub = (tonumber(a.thread.unreadCount) or 0) > 0, (tonumber(b.thread.unreadCount) or 0) > 0
        if ua ~= ub then return ua end
        return (tonumber(a.thread.lastUpdate) or 0) > (tonumber(b.thread.lastUpdate) or 0)
    end)
    for _, entry in ipairs(threads) do
        local displayName = entry.thread.name or entry.name
        if entry.thread.isBNet then displayName = ns.ThreadDisplayName(entry.thread) end
        if displayName ~= "" and displayName ~= CleanName(ns.GetPlayerFullName()) then
            local key = entry.thread.isBNet and ("bn:" .. tostring(entry.thread.bnAccountID)) or CleanName(displayName):lower()
            if not dmSeen[key] and not dmSeen[CleanName(displayName):lower()] then
                dmSeen[key] = true
                dmSeen[CleanName(displayName):lower()] = true
                dmEntries[#dmEntries + 1] = {
                    name = CleanName(displayName),
                    rank = "",
                    zone = "",
                    online = false,
                    status = nil,
                    classFile = "",
                    thread = entry.thread,
                    isBNet = entry.thread.isBNet and true or nil
                }
            end
        end
    end
    for _, member in ipairs(GuildMembers()) do
        if member.online and member.name ~= CleanName(ns.GetPlayerFullName()) and not dmSeen[member.name:lower()] then
            dmSeen[member.name:lower()] = true
            dmEntries[#dmEntries + 1] = member
        end
    end
    for _, friend in ipairs(GetOnlineBNetFriends()) do
        local key = "bn:" .. tostring(friend.accountID)
        if not dmSeen[key] and not dmSeen[tostring(friend.name or ""):lower()] then
            dmSeen[key] = true
            friend.thread = RedBookDB.chatDMs[key]
            dmEntries[#dmEntries + 1] = friend
        end
    end
    for _, member in ipairs(dmEntries) do
        local liveMember = GetMember(member.name)
        if liveMember then
            member.rank = liveMember.rank
            member.zone = liveMember.zone
            member.online = liveMember.online
            member.status = liveMember.status
            member.classFile = liveMember.classFile
            member.level = liveMember.level
        end
        if member.name ~= ns.GetPlayerFullName() and
            (query == "" or member.name:lower():find(query:lower(), 1, true) or member.rank:lower():find(query:lower(), 1, true)) then
            rowIndex = rowIndex + 1
            if query ~= "" and not panel.searchPick then panel.searchPick = { member = member } end
            local row = dmChild.rows[rowIndex] or CreateFrame("Button", nil, dmChild, "BackdropTemplate")
            row:SetHeight(38)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", dmChild, "TOPLEFT", 8, -dy)
            row:SetPoint("TOPRIGHT", dmChild, "TOPRIGHT", -8, -dy)
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            local active = member.isBNet
                and ns.activeChatChannel == "dm:bn:" .. tostring(member.thread and member.thread.bnAccountID or member.accountID)
                or (not member.isBNet and ns.activeChatChannel == "dm:" .. member.name)
            row:SetBackdropColor(active and 38 / 255 or 0.075, active and 42 / 255 or 0.080, active and 52 / 255 or 0.095, 1)
            row:SetBackdropBorderColor(active and 212 / 255 or 46 / 255, active and 175 / 255 or 50 / 255, active and 55 / 255 or 60 / 255, 1)
            if not row.icon then
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(16, 16)
                row.icon:SetPoint("LEFT", 6, 0)
                row.dot = row:CreateTexture(nil, "OVERLAY")
                row.dot:SetSize(7, 7)
                row.dot:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -1)
                row.accent = row:CreateTexture(nil, "OVERLAY")
                row.accent:SetSize(3, 36)
                row.accent:SetPoint("LEFT", 0, 0)
                row.accent:SetColorTexture(212 / 255, 175 / 255, 55 / 255, 1)
            end
            if not row.name then
                row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.name:SetPoint("TOPLEFT", 30, -6)
            end
            if not row.zone then
                row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                row.zone:SetPoint("TOPLEFT", 30, -21)
            end
            if not row.badge then
                row.badge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.badge:SetPoint("RIGHT", -4, 0)
            end
            if not row.glow then
                -- heartbeat glow while this person has messages waiting
                row.glow = row:CreateTexture(nil, "BORDER")
                row.glow:SetPoint("TOPLEFT", 1, -1); row.glow:SetPoint("BOTTOMRIGHT", -1, 1)
                row.glow:SetColorTexture(1, 0.35, 0.85, 0.42); row.glow:SetBlendMode("ADD"); row.glow:SetAlpha(0)
                row.beat = ns.MakeBeat(row.glow, "heart")
            end
            if not row.wave then
                row.wave = MakeIconButton(row, 18, "")
                row.wave:SetPoint("TOPRIGHT", -6, -3)
                row.wave.txt:Hide()
                row.wave.icon = row.wave:CreateTexture(nil, "ARTWORK")
                row.wave.icon:SetAllPoints(row.wave)
                row.wave.icon:SetTexture("Interface\\Icons\\INV_Gauntlets_04")
                row.wave.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            row.wave:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
            row.wave:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
            row.wave:SetScript("OnEnter", function(self)
                self:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if member.isBNet then
                    GameTooltip:SetText("Open RealID chat with " .. member.name)
                else
                    GameTooltip:SetText("Wave at " .. member.name)
                    GameTooltip:AddLine("Sends them the whisper \"Waves at you!\" and opens your conversation.", 1, 1, 1, true)
                    GameTooltip:AddLine("Click the row instead to open the chat without sending anything.", 0.7, 0.7, 0.7, true)
                end
                GameTooltip:Show()
            end)
            row.wave:SetScript("OnLeave", function(self)
                self:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                GameTooltip:Hide()
            end)
            if member.isBNet then
                row.icon:SetTexture("Interface\\FriendsFrame\\Battlenet-Battleneticon")
                row.icon:SetTexCoord(0.10, 0.90, 0.10, 0.90)
            else
                SetClassIcon(row.icon, member.classFile)
            end
            row.accent:SetShown(active)
            local r, g, b = StatusColor(member)
            row.dot:SetColorTexture(r, g, b, 1)
            row.dot:EnableMouse(true)
            row.dot:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(StatusText(member))
                GameTooltip:Show()
            end)
            row.dot:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.name:SetText(FormatClassColor(member.name, member.classFile))
            row.name:SetWordWrap(false)
            row.name:SetMaxLines(1)
            row.name:SetJustifyH("LEFT")
            row.name:ClearAllPoints()
            if member.online then
                row.name:SetPoint("TOPLEFT", 30, -6)
                row.name:SetPoint("RIGHT", row.wave, "LEFT", -4, 0)
            elseif member.isBNet then
                row.name:SetPoint("TOPLEFT", 30, -6)
                row.name:SetPoint("RIGHT", row.badge, "LEFT", -6, 0)
            else
                row.name:SetPoint("TOPLEFT", 30, -6)
                row.name:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            end
            row.zone:SetWordWrap(false)
            row.zone:SetMaxLines(1)
            row.zone:SetJustifyH("LEFT")
            row.zone:ClearAllPoints()
            row.zone:SetPoint("TOPLEFT", 30, -21)
            -- The wave button now sits on the first line only, so the zone line can use the full row width.
            row.zone:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            if liveMember then
                row.zone:SetText(member.online and (member.zone ~= "" and member.zone or "Online") or "Offline")
            elseif member.isBNet then
                row.zone:SetText(member.zone ~= "" and member.zone or "RealID - Online")
            else
                row.zone:SetText(member.thread and "Recent whisper" or "In guild")
            end
            local unread = member.thread and tonumber(member.thread.unreadCount) or 0
            if not active then dmUnread = dmUnread + unread end
            row.badge:SetText(unread > 0 and "|cffff7fe0" .. (unread > 99 and "99+" or tostring(unread)) .. "|r" or "")
            if unread > 0 and not active then
                row:SetBackdropBorderColor(1, 0.5, 0.9, 1)
                if ns.PulseOn("chatHeartbeatDM") then row.beat:Start() else row.beat:Stop() end
            else
                row.beat:Stop()
            end
            row.wave:SetShown(member.online)
            row.wave:SetScript("OnClick", function()
                if member.isBNet then
                    local id = member.accountID or member.thread and member.thread.bnAccountID
                    if id then OpenBNetDM(id, member.name) end
                else
                    if SendChatMessage then SendChatMessage("Waves at you!", "WHISPER", nil, member.name) end
                    OpenDM(member.name)
                end
            end)
            row:EnableMouse(true)
            row:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" then
                    if member.isBNet then
                        local id = member.accountID or member.thread and member.thread.bnAccountID
                        if id then OpenBNetDM(id, member.name) end
                    else
                        OpenDM(member.name)
                    end
                end
            end)
            row:Show()
            dmChild.rows[rowIndex] = row
            dy = dy + 39
        end
    end
    dmChild:SetHeight(math.max(1, dy))
    SetRailTitle(panel.dmContainer, "DIRECT MESSAGES", dmUnread, true)
end

local VIEW_PILL_HELP = {
    Chat = "The live conversation in the room selected on the left.",
    Online = "Guild members who are online right now, with message / invite / chronicle buttons.",
    All = "Every guild member, online or not.",
    Mentions = "Messages from any room that mention you or your watch words.",
    Pinned = "Messages pinned in the room selected on the left. Pins are shared with the guild.",
}

local function RefreshHeader(panel)
    local activeTitle = ChannelTitle(ns.activeChatChannel)
    local view = ns.chatView or "Chat"
    local title, sub = activeTitle, ChannelDescription(ns.activeChatChannel)
    if view == "Online" then
        title, sub = "Online members", "Guild members who are online right now"
    elseif view == "All" then
        title, sub = "All members", "Everyone in the guild, online or not"
    elseif view == "Mentions" then
        title, sub = "Mentions", "Messages that mention you or your watch words, from every room"
    elseif view == "Pinned" then
        title, sub = "Pinned in " .. activeTitle, "Pinned messages are shared with other Red Book users in the guild"
    end
    panel.headerTitle:SetText("|cffd4af37" .. title .. "|r")
    panel.headerSub:SetText("|cff8e887e" .. sub .. "|r")
    for _, pill in ipairs(panel.viewPills) do
        local active = pill.label == ns.chatView
        pill.active = active
        pill:SetBackdropColor(active and 0.20 or 0.075, active and 0.16 or 0.080, active and 0.09 or 0.095, 1)
        pill:SetBackdropBorderColor(active and ns.Palette.gold.r or ns.Palette.border.r,
            active and ns.Palette.gold.g or ns.Palette.border.g,
            active and ns.Palette.gold.b or ns.Palette.border.b, 1)
        pill.txt:SetText((active and "|cfff6d06a" or "|cfff0e2c6") .. pill.label .. "|r")
    end
end

local function RefreshChatStream(panel)
    local scroll = panel.chatScroll
    ClearRows(scroll)
    local child = scroll.child
    child:SetWidth(math.max(1, scroll:GetWidth() - 14))
    local messages = CollectChannel(ns.activeChatChannel)
    if not panel.emptyBanner then
        panel.emptyBanner = panel.center:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        panel.emptyBanner:SetPoint("TOP", panel.chatScroll, "TOP", 0, -18)
        panel.emptyBanner:SetJustifyH("CENTER")
    end
    if #messages == 0 then
        if ns.activeChatChannel and ns.activeChatChannel:match("^dm:") then
            local name = ChannelTitle(ns.activeChatChannel):gsub("^@ ", "")
            panel.emptyBanner:SetText("|cffaaa38fBeginning of your conversation with @" .. name .. "|r")
        else
            local channelName = tostring(ChannelTitle(ns.activeChatChannel)):gsub("^# ", "")
            panel.emptyBanner:SetText("|cffaaa38fWelcome to #" .. channelName .. " - type below to start chatting|r")
        end
        panel.emptyBanner:Show()
    else
        panel.emptyBanner:Hide()
    end
    local y = 0
    for i, message in ipairs(messages) do
        local row = child.rows[i] or CreateFrame("Frame", nil, child, "BackdropTemplate")
        row:SetSize(child:GetWidth(), 54)
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        row:SetBackdropColor(0.075, 0.080, 0.095, 0.92)
        row:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0.55)
        if not row.icon then
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(32, 32)
            row.icon:SetPoint("TOPLEFT", 10, -8)
            row.initial = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            row.initial:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
            row.accent = row:CreateTexture(nil, "OVERLAY")
            row.accent:SetWidth(3)
            row.accent:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -1)
            row.accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 1, 1)
            row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.name:SetPoint("TOPLEFT", 50, -7)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.name:SetMaxLines(1)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -20)
            row.text:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -28)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(true)
            row.time = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.time:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -6)
            row.time:SetWidth(54)
            row.time:SetJustifyH("RIGHT")
            row.name:SetPoint("TOPRIGHT", row.time, "TOPLEFT", -6, 0)
            row.toolbar = CreateFrame("Frame", nil, row, "BackdropTemplate")
            row.toolbar:SetSize(176, 22)
            row.toolbar:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -3)
            row.toolbar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            row.toolbar:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
            row.toolbar:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
            row.toolbar.buttons = {}
            row:EnableMouse(true)
            -- Keep the toolbar up while the mouse is over the row or any of its buttons.
            row.HideToolbarLater = function()
                C_Timer.After(0.05, function()
                    if not (row:IsMouseOver() or row.toolbar:IsMouseOver()) then row.toolbar:Hide() end
                end)
            end
            local icons = {
                "Interface\\Icons\\Ability_Warrior_CommandingShout",
                "Interface\\Icons\\INV_Misc_Note_01",
                "Interface\\Icons\\Spell_ChargePositive",
                "Interface\\Icons\\Spell_Holy_FlashHeal",
                "Interface\\Icons\\INV_Sword_04",
            }
            local tooltips = {
                { "Reply", "Puts @name and a quote of this message in the box below." },
                { "Pin", "Pins this message to the room so everyone can find it under Pinned. Click again to unpin." },
                { "+1 (agree)", "Adds your +1 to this message. Click again to take it back." },
                { "Heart", "Adds your heart to this message. Click again to take it back." },
                { "Hype", "Adds your sword (\"For the Alliance!\") to this message. Click again to take it back." },
            }
            local previous = nil
            for j, iconPath in ipairs(icons) do
                local button = CreateFrame("Button", nil, row.toolbar, "BackdropTemplate")
                button:SetSize(18, 18)
                button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                button:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
                button:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                button.icon = button:CreateTexture(nil, "ARTWORK")
                button.icon:SetAllPoints(button)
                button.icon:SetTexture(iconPath)
                button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                if previous then
                    button:SetPoint("LEFT", previous, "RIGHT", 3, 0)
                else
                    button:SetPoint("LEFT", 2, 0)
                end
                row.toolbar.buttons[j] = button
                previous = button
                button:SetScript("OnEnter", function(self)
                    self:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    local title, text = tooltips[j][1], tooltips[j][2]
                    if j == 2 and row.pinned then
                        title, text = "Unpin", "Removes this message from the room's pins."
                    end
                    GameTooltip:SetText(title)
                    GameTooltip:AddLine(text, 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                button:SetScript("OnLeave", function(self)
                    self:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                    GameTooltip:Hide()
                    row.HideToolbarLater()
                end)
            end
            row.toolbar:SetWidth(106)
            row.reactions = CreateFrame("Frame", nil, row)
            row.reactions:SetPoint("BOTTOMLEFT", 50, 4)
            row.reactions:SetHeight(18)
            row.reactionItems = {}
        end

        local member = GetMember(message.sender)
        local classFile = select(1, GetChatClass(message.sender))
        if member and member.classFile and member.classFile ~= "" then classFile = member.classFile end
        local classColor = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
        if classColor then
            SetClassIcon(row.icon, classFile)
            row.initial:SetText("")
            row.accent:SetColorTexture(classColor.r, classColor.g, classColor.b, 0.9)
        else
            -- Class not known (no GUID seen yet): a quiet initial badge, never a head silhouette.
            row.icon:SetColorTexture(0.13, 0.14, 0.17, 1)
            row.initial:SetText("|cff9a968a" .. CleanName(message.sender):sub(1, 1):upper() .. "|r")
            row.accent:SetColorTexture(0.30, 0.32, 0.38, 0.9)
        end
        local rank = member and member.rank or ""
        row.name:SetText(FormatClassColor(message.sender, classFile) .. (rank ~= "" and " |cff888888[" .. rank .. "]|r" or "")
            .. ns.FormatChatGuildTag(message.sender, ns.activeChatChannel))
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        if not row.text then
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -20)
            row.text:SetPoint("RIGHT", row, "RIGHT", -12, 0)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(true)
        end
        row.time:SetText("|cff888888" .. tostring(message.ts or "") .. "|r")
        row.text:SetText(FormatMentionText(message.msg))
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(true)
        ns.LayoutLinkText(row, row.text, FormatMentionText(message.msg), "GameFontHighlightSmall")
        local cardHeight = math.max(48, row.text:GetStringHeight() + 42)
        row:SetHeight(cardHeight)

        row:SetScript("OnEnter", function() row.toolbar:Show() end)
        row:SetScript("OnLeave", function() row.HideToolbarLater() end)
        row.toolbar:Hide()
        local mid = MessageId(ns.activeChatChannel, message)
        local pinKey = ChannelHistoryKey(ns.activeChatChannel)
        local function PinIndex()
            for pinIdx, pin in ipairs(RedBookDB.chatPinned[pinKey] or {}) do
                if pin.id == mid or (pin.sender == message.sender and pin.msg == message.msg) then return pinIdx end
            end
            return nil
        end
        row.pinned = PinIndex() ~= nil
        row.toolbar.buttons[1]:SetScript("OnClick", function()
            local sender = CleanName(message.sender)
            local snippet = tostring(message.msg or "")
            if string.len(snippet) > 48 then snippet = snippet:sub(1, 48) end
            panel.composer:SetText("@" .. sender .. " > " .. snippet .. " ")
            panel.composer:SetFocus()
            panel.composer:SetCursorPosition(#panel.composer:GetText())
        end)
        row.toolbar.buttons[2]:SetScript("OnClick", function()
            EnsureChatDB()
            RedBookDB.chatPinned[pinKey] = RedBookDB.chatPinned[pinKey] or {}
            local foundIndex = PinIndex()
            if not foundIndex then
                table.insert(RedBookDB.chatPinned[pinKey], { id = mid, sender = message.sender, msg = message.msg, ts = message.ts })
                if C_ChatInfo and C_ChatInfo.SendAddonMessage then
                    C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX,
                        "CHATPIN|" .. pinKey .. "|" .. mid .. "|" .. CleanName(message.sender) .. "|" .. EncodePipes(message.msg) .. "|" .. tostring(message.ts),
                        "GUILD")
                end
            else
                table.remove(RedBookDB.chatPinned[pinKey], foundIndex)
                if C_ChatInfo and C_ChatInfo.SendAddonMessage then
                    C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, "CHATUNPIN|" .. pinKey .. "|" .. mid, "GUILD")
                end
            end
            ns.RefreshChatView(ns.bookFrame)
        end)
        RedBookCharDB.myReactions = RedBookCharDB.myReactions or {}
        local function MineKey(reaction) return tostring(ns.activeChatChannel) .. "\1" .. mid .. "\1" .. reaction end
        for j = 3, 5 do
            row.toolbar.buttons[j]:SetScript("OnClick", function()
                EnsureChatDB()
                local reaction = j == 3 and "+1" or j == 4 and "Heart" or "Sword"
                RedBookDB.chatReactions[ns.activeChatChannel] = RedBookDB.chatReactions[ns.activeChatChannel] or {}
                RedBookDB.chatReactions[ns.activeChatChannel][mid] = RedBookDB.chatReactions[ns.activeChatChannel][mid] or {}
                local reactions = RedBookDB.chatReactions[ns.activeChatChannel][mid]
                local count = tonumber(reactions[reaction]) or 0
                local payload = reaction
                -- Your own reaction toggles; you can never remove someone else's.
                if RedBookCharDB.myReactions[MineKey(reaction)] then
                    RedBookCharDB.myReactions[MineKey(reaction)] = nil
                    reactions[reaction] = math.max(0, count - 1)
                    payload = "-" .. reaction
                else
                    RedBookCharDB.myReactions[MineKey(reaction)] = true
                    reactions[reaction] = count + 1
                end
                if C_ChatInfo and C_ChatInfo.SendAddonMessage then
                    C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX,
                        "CHATREACTION|" .. ns.activeChatChannel .. "|" .. mid .. "|" .. payload,
                        "GUILD")
                end
                ns.RefreshChatView(ns.bookFrame)
            end)
        end
        for _, item in ipairs(row.reactionItems) do item:Hide() end
        local reactionInfo = {
            { "+1", "Interface\\Icons\\Spell_ChargePositive" },
            { "Heart", "Interface\\Icons\\Spell_Holy_FlashHeal" },
            { "Sword", "Interface\\Icons\\INV_Sword_04" },
        }
        local reactions = RedBookDB.chatReactions[ns.activeChatChannel]
            and RedBookDB.chatReactions[ns.activeChatChannel][mid] or nil
        local previousReaction = nil
        local reactionIndex = 0
        for _, reaction in ipairs(reactionInfo) do
            local count = reactions and tonumber(reactions[reaction[1]]) or 0
            if count > 0 then
                reactionIndex = reactionIndex + 1
                local pill = row.reactionItems[reactionIndex]
                if not pill then
                    pill = CreateFrame("Frame", nil, row.reactions, "BackdropTemplate")
                    pill:SetSize(38, 18)
                    pill:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                    pill:SetBackdropColor(28 / 255, 30 / 255, 36 / 255, 1)
                    pill.icon = pill:CreateTexture(nil, "ARTWORK")
                    pill.icon:SetSize(16, 16)
                    pill.icon:SetPoint("LEFT", 1, 0)
                    pill.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    pill.count = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    pill.count:SetPoint("RIGHT", -4, 0)
                    row.reactionItems[reactionIndex] = pill
                end
                local mine = RedBookCharDB.myReactions[MineKey(reaction[1])]
                if mine then
                    pill:SetBackdropBorderColor(212 / 255, 175 / 255, 55 / 255, 1)
                else
                    pill:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
                end
                pill.icon:SetTexture(reaction[2])
                pill.count:SetText(tostring(count))
                pill:ClearAllPoints()
                if previousReaction then
                    pill:SetPoint("LEFT", previousReaction, "RIGHT", 3, 0)
                else
                    pill:SetPoint("LEFT", 0, 0)
                end
                pill:Show()
                previousReaction = pill
            end
        end
        row.reactions:SetWidth(reactionIndex * 38 + math.max(0, reactionIndex - 1) * 3)
        row.reactions:SetShown(reactionIndex > 0)
        if reactionIndex > 0 then
            cardHeight = cardHeight + 22
            row:SetHeight(cardHeight)
        end
        row:Show()
        child.rows[i] = row
        y = y + cardHeight + 4
    end
    child:SetHeight(math.max(scroll:GetHeight(), y))
    local maxScroll = scroll:GetVerticalScrollRange()
    scroll:SetVerticalScroll(maxScroll)
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if scroll and scroll.SetVerticalScroll then
                local bottom = scroll:GetVerticalScrollRange()
                scroll:SetVerticalScroll(bottom)
            end
        end)
    end
end

local function RefreshDirectory(panel)
    ClearRows(panel.directoryScroll)
    local child = panel.directoryScroll.child
    child:SetWidth(panel.directoryScroll:GetWidth())
    local query = strtrim(panel.directorySearch:GetText() or "")
    local y = 0
    local index = 0
    for _, member in ipairs(GuildMembers()) do
        local onlineOnly = ns.chatView == "Online"
        local matches = (not onlineOnly or member.online)
        matches = matches and (query == "" or member.name:lower():find(query:lower(), 1, true) or member.zone:lower():find(query:lower(), 1, true))
        if matches then
            index = index + 1
            local row = child.rows[index] or CreateFrame("Frame", nil, child, "BackdropTemplate")
            row:SetSize(child:GetWidth(), 48)
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            row:SetBackdropColor(0.075, 0.080, 0.095, 0.92)
            row:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0.75)
            if not row.icon then
                row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(30, 30); row.icon:SetPoint("LEFT", 8, 0)
                row.dot = row:CreateTexture(nil, "OVERLAY"); row.dot:SetSize(8, 8); row.dot:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -1)
                row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.name:SetPoint("TOPLEFT", 46, -8)
                row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); row.zone:SetPoint("TOPLEFT", 46, -24)
                row.chronicle = MakeIconButton(row, 22, "")
                row.chronicle:SetPoint("RIGHT", -20, 0)
                row.chronicle.txt:Hide()
                row.chronicle.icon = row.chronicle:CreateTexture(nil, "ARTWORK")
                row.chronicle.icon:SetAllPoints(row.chronicle)
                row.chronicle.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
                row.chronicle.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                row.message = MakeIconButton(row, 22, "")
                row.message:SetPoint("RIGHT", row.chronicle, "LEFT", -4, 0)
                row.message.txt:Hide()
                row.message.icon = row.message:CreateTexture(nil, "ARTWORK")
                row.message.icon:SetAllPoints(row.message)
                row.message.icon:SetTexture("Interface\\Icons\\INV_Letter_15")
                row.message.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                row.invite = MakeIconButton(row, 22, "")
                row.invite:SetPoint("RIGHT", row.message, "LEFT", -4, 0)
                row.invite.txt:Hide()
                row.invite.icon = row.invite:CreateTexture(nil, "ARTWORK")
                row.invite.icon:SetAllPoints(row.invite)
                row.invite.icon:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore")
                row.invite.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            SetClassIcon(row.icon, member.classFile)
            local r, g, b = StatusColor(member)
            row.dot:SetColorTexture(r, g, b, 1)
            row.dot:EnableMouse(true)
            row.dot:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(StatusText(member))
                GameTooltip:Show()
            end)
            row.dot:SetScript("OnLeave", function() GameTooltip:Hide() end)
            if not row.name then
                row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.name:SetPoint("TOPLEFT", 46, -8)
            end
            if not row.zone then
                row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                row.zone:SetPoint("TOPLEFT", 46, -24)
            end
            row.name:SetText(FormatClassColor(member.name, member.classFile) .. " |cff888888[" .. member.rank .. "]|r")
            row.zone:SetText(StatusText(member) .. (member.zone ~= "" and " - " .. member.zone or ""))
            row.name:SetWordWrap(false)
            row.name:SetMaxLines(1)
            row.name:SetJustifyH("LEFT")
            row.zone:SetWordWrap(false)
            row.zone:SetMaxLines(1)
            row.zone:SetJustifyH("LEFT")
            -- Room for the buttons on the right: 3 when you can invite them, otherwise 2.
            local textInset = member.online and -102 or -76
            row.name:ClearAllPoints()
            row.name:SetPoint("TOPLEFT", 46, -8)
            row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", textInset, -8)
            row.zone:ClearAllPoints()
            row.zone:SetPoint("TOPLEFT", 46, -24)
            row.zone:SetPoint("TOPRIGHT", row, "TOPRIGHT", textInset, -24)
            row.invite:SetShown(member.online)
            row.message:SetScript("OnClick", function()
                ns.mainPage = "CAMP_FIRE"
                ns.currentFilter = "CHAT"
                OpenDM(member.name)
            end)
            row.message:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Direct Message")
                GameTooltip:Show()
            end)
            row.message:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.inviteName, row.inviteOnline = member.name, member.online
            ns.AttachSecureMacro(row.invite, function()
                return row.inviteOnline and row.inviteName and ("/invite " .. row.inviteName) or ""
            end)
            row.invite:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Invite to Group")
                GameTooltip:Show()
            end)
            row.invite:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.invite:SetShown(member.online)
            row.chronicle:SetScript("OnClick", function()
                ns.selectedMember = member.name
                ns.selectedRosterMember = member.name
                ns.mainPage = "CHRONICLES"
                ns.currentFilter = "ALL"
                if ns.bookFrame then ns.bookFrame:RefreshPages() end
            end)
            row.chronicle:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Open Chronicle")
                GameTooltip:Show()
            end)
            row.chronicle:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row:Show()
            child.rows[index] = row
            y = y + 52
        end
    end
    child:SetHeight(math.max(panel.directoryScroll:GetHeight(), y))
    if index == 0 then
        local empty = child.empty or child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        empty:SetPoint("TOP", 0, -16); empty:SetText("|cffaaa38fNo guildies found|r"); empty:Show(); child.empty = empty
    elseif child.empty then child.empty:Hide() end
end

local function RefreshMentionsPinned(panel)
    ClearRows(panel.directoryScroll)
    local child = panel.directoryScroll.child
    child:SetWidth(panel.directoryScroll:GetWidth())
    local query = strtrim(panel.directorySearch:GetText() or "")
    EnsureChatDB()
    local source = {}
    if ns.chatView == "Mentions" then
        local player = CleanName(UnitName("player") or "")
        RedBookCharDB.watchWords = RedBookCharDB.watchWords or {}
        for channel, messages in pairs(RedBookDB.chatHistory or {}) do
            if type(messages) == "table" then
                for _, message in ipairs(messages) do
                    local text = tostring(message.msg or "")
                    local lower = text:lower()
                    local matched = player ~= "" and lower:find("@" .. player:lower(), 1, true)
                    if not matched then matched = lower:find(player:lower(), 1, true) end
                    for _, word in ipairs(RedBookCharDB.watchWords) do
                        if word ~= "" and lower:find(tostring(word):lower(), 1, true) then matched = true end
                    end
                    if matched and CleanName(message.sender) ~= player then
                        source[#source + 1] = { sender = message.sender, msg = message.msg, ts = message.ts, order = message.order, channel = channel }
                    end
                end
            end
        end
    else
        local pins = RedBookDB.chatPinned[ChannelHistoryKey(ns.activeChatChannel)] or {}
        for _, pin in ipairs(pins) do source[#source + 1] = pin end
    end
    table.sort(source, function(a, b) return (tonumber(a.order) or 0) > (tonumber(b.order) or 0) end)
    local y = 0
    local count = 0
    for _, item in ipairs(source) do
        local text = tostring(item.msg or "")
        if query == "" or text:lower():find(query:lower(), 1, true) or tostring(item.sender or ""):lower():find(query:lower(), 1, true) then
            count = count + 1
            local row = child.rows[count] or CreateFrame("Frame", nil, child, "BackdropTemplate")
            row:SetWidth(child:GetWidth())
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            row:SetBackdropColor(0.075, 0.080, 0.095, 0.92)
            row:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 0.55)
            if not row.name then
                row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.name:SetPoint("TOPLEFT", 10, -8)
                row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -8)
                row.name:SetJustifyH("LEFT")
                row.name:SetWordWrap(false)
            end
            if not row.text then
                row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.text:SetPoint("TOPLEFT", 10, -26)
                row.text:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -26)
                row.text:SetJustifyH("LEFT")
                row.text:SetWordWrap(true)
            end
            local senderClass = select(1, GetChatClass(item.sender or ""))
            row.name:SetText(FormatClassColor(item.sender or "?", senderClass) .. " |cff888888" ..
                (item.channel and (ChannelTitle(item.channel) .. "  ") or "") .. tostring(item.ts or "") .. "|r")
            row.text:SetText(FormatMentionText(text))
            local rowHeight = math.max(50, row.text:GetStringHeight() + 36)
            row:SetHeight(rowHeight)
            row:Show()
            child.rows[count] = row
            y = y + rowHeight + 4
        end
    end
    child:SetHeight(math.max(panel.directoryScroll:GetHeight(), y))
    if count == 0 then
        local empty = child.empty or child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        empty:SetPoint("TOP", 0, -16)
        empty:SetWidth(math.max(120, child:GetWidth() - 40))
        empty:SetWordWrap(true)
        empty:SetJustifyH("CENTER")
        empty:SetText(ns.chatView == "Mentions"
            and "|cffaaa38fNo mentions yet. Anyone saying your name, or one of your watch words below, shows up here.|r"
            or "|cffaaa38fNothing pinned in this room yet. Hover a message and click the note icon to pin it.|r")
        empty:Show()
        child.empty = empty
    elseif child.empty then child.empty:Hide() end
end

-- Small popover for the DIRECT MESSAGES "+" button: pick a guild member or RealID friend.
local function ShowDMPicker(panel, anchor)
    local pop = ns.dmPicker
    if not pop then
        pop = _G.RedBookDMPicker or CreateFrame("Frame", "RedBookDMPicker", UIParent, "BackdropTemplate")
        pop:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1, tile = false })
        pop:SetBackdropColor(ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 1)
        pop:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        pop:SetSize(236, 290)
        pop:SetClampedToScreen(true)
        pop:EnableMouse(true)
        ns.ConfigureInternalPopover(pop)
        if UISpecialFrames then
            local registered = false
            for _, frameName in ipairs(UISpecialFrames) do
                if frameName == "RedBookDMPicker" then registered = true; break end
            end
            if not registered then tinsert(UISpecialFrames, "RedBookDMPicker") end
        end

        pop.title = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        pop.title:SetPoint("TOPLEFT", 10, -9)
        pop.title:SetText("|cffd4af37Start a direct message|r")

        pop.search = MakeEditBox(pop, nil, 24)
        pop.search:SetPoint("TOPLEFT", 8, -30)
        pop.search:SetPoint("TOPRIGHT", -8, -30)

        pop.scroll = MakeScroll(pop)
        pop.scroll:SetPoint("TOPLEFT", 8, -60)
        pop.scroll:SetPoint("BOTTOMRIGHT", -8, 8)

        function pop.Refresh()
            ClearRows(pop.scroll)
            local child = pop.scroll.child
            child:SetWidth(math.max(1, pop.scroll:GetWidth() - 12))
            local query = strtrim(pop.search:GetText() or ""):lower()
            local me = CleanName(ns.GetPlayerFullName())
            local entries = {}
            for _, member in ipairs(GuildMembers()) do
                if member.name ~= me then entries[#entries + 1] = member end
            end
            for _, friend in ipairs(GetOnlineBNetFriends()) do entries[#entries + 1] = friend end
            table.sort(entries, function(a, b)
                if (a.online and true or false) ~= (b.online and true or false) then return a.online and true or false end
                return a.name:lower() < b.name:lower()
            end)
            local y, count = 0, 0
            for _, entry in ipairs(entries) do
                if query == "" or entry.name:lower():find(query, 1, true) then
                    count = count + 1
                    local row = child.rows[count]
                    if not row then
                        row = ns.MakeFlatBtn(child, 100, 22, "", "|cfff0e2c6")
                        row.txt:ClearAllPoints()
                        row.txt:SetPoint("LEFT", 8, 0)
                        row.txt:SetPoint("RIGHT", -8, 0)
                        row.txt:SetJustifyH("LEFT")
                        row.txt:SetWordWrap(false)
                        child.rows[count] = row
                    end
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                    row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y)
                    local state = entry.isBNet and "|cff66ccffRealID|r"
                        or (entry.online and "|cff44dd88Online|r" or "|cff777777Offline|r")
                    row.txt:SetText(FormatClassColor(entry.name, entry.classFile) .. "  " .. state)
                    row:SetScript("OnClick", function()
                        pop:Hide()
                        if entry.isBNet then OpenBNetDM(entry.accountID, entry.name) else OpenDM(entry.name) end
                    end)
                    row:Show()
                    y = y + 24
                end
            end
            child:SetHeight(math.max(1, y))
            if count == 0 then
                pop.empty = pop.empty or pop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                pop.empty:SetPoint("TOP", pop.scroll, "TOP", 0, -12)
                pop.empty:SetText("|cffaaa38fNo one matches|r")
                pop.empty:Show()
            elseif pop.empty then
                pop.empty:Hide()
            end
        end
        pop.search:SetScript("OnTextChanged", function() pop.Refresh() end)
        pop.search:SetScript("OnEscapePressed", function() pop:Hide() end)
        ns.AddEditHint(pop.search, "Search people...")
        ns.dmPicker = pop
    end
    pop:ClearAllPoints()
    pop:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
    pop.search:SetText("")
    pop:Show()
    pop.Refresh()
end

function ns.HideChatPanels(f)
    if f and f.chatPanel then
        f.chatPanel:Hide()
        if f.chatPanel.popover then f.chatPanel.popover:Hide() end
        if f.chatPanel.toolbar then f.chatPanel.toolbar:Hide() end
        if f.chatPanel.presenceMenu then f.chatPanel.presenceMenu:Hide() end
    end
    if f and f.hallChatWidget then f.hallChatWidget:Hide() end
end

function ns.RefreshChatView(f)
    if not f or not f.chatPanel then return end
    if ns.mainPage ~= "CAMP_FIRE" or ns.currentFilter ~= "CHAT" then return end
    if not f.chatPanel:IsShown() then return end
    EnsureChatDB()
    local panel = f.chatPanel
    RedBookDB.chatUnread[ns.activeChatChannel] = 0
    RefreshHeader(panel)
    RefreshLeftRail(panel)

    panel.chatScroll:SetShown(ns.chatView == "Chat")
    panel.composerBar:SetShown(ns.chatView == "Chat")
    panel.directoryScroll:SetShown(ns.chatView ~= "Chat")
    panel.directorySearch:SetShown(ns.chatView == "Online" or ns.chatView == "All" or ns.chatView == "Mentions" or ns.chatView == "Pinned")
    panel.watchBox:SetShown(ns.chatView == "Mentions")
    if ns.chatView == "Mentions" then
        panel.directoryScroll:ClearAllPoints()
        panel.directoryScroll:SetPoint("TOPLEFT", 8, -88)
        panel.directoryScroll:SetPoint("BOTTOMRIGHT", -16, 40)
    else
        panel.directoryScroll:ClearAllPoints()
        panel.directoryScroll:SetPoint("TOPLEFT", 8, -88)
        panel.directoryScroll:SetPoint("BOTTOMRIGHT", -16, 8)
    end

    if ns.chatView == "Chat" then
        RefreshChatStream(panel)
    elseif ns.chatView == "Online" or ns.chatView == "All" then
        RefreshDirectory(panel)
    else
        RefreshMentionsPinned(panel)
    end
end

function ns.BuildChatView(f)
    EnsureChatDB()
    ns.SetSectionTitle(f, "|cffd4af37Hearth Chat|r")
    if f.chatPanel then
        f.chatPanel:Show()
        ns.RefreshChatView(f)
        return
    end

    local panel = ns.MakeFlatBox(f)
    ns.ApplySubpanelGeometry(panel, f)
    panel:SetBackdropColor(ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 0)

    panel.left = ns.MakeFlatBox(panel)
    panel.left:SetPoint("TOPLEFT", 0, 0)
    panel.left:SetPoint("BOTTOMLEFT", 0, 0)
    panel.left:SetWidth(205)
    panel.left:SetBackdropColor(0.055, 0.060, 0.075, 1)

    panel.search = MakeEditBox(panel.left, "RedBookChatSearch", 26)
    panel.search:SetPoint("TOPLEFT", 8, -8)
    panel.search:SetPoint("TOPRIGHT", -8, -8)
    panel.search:SetText("")
    panel.search:SetScript("OnTextChanged", function() RefreshLeftRail(panel) end)
    panel.search:SetScript("OnEnterPressed", function(self)
        local pick = panel.searchPick
        self:SetText("")
        self:ClearFocus()
        if not pick then return end
        if pick.room then
            ns.activeChatChannel = pick.room
            ns.chatView = "Chat"
            ns.RefreshChatView(ns.bookFrame)
        elseif pick.member then
            local member = pick.member
            if member.isBNet then
                local id = member.accountID or (member.thread and member.thread.bnAccountID)
                if id then OpenBNetDM(id, member.name) end
            else
                OpenDM(member.name)
            end
        end
    end)
    panel.search:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Find a channel or person")
        GameTooltip:AddLine("Type to filter the lists below. Press Enter to open the first match.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.search:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.AddEditHint(panel.search, "Find a channel or person...")

    panel.channelsContainer = ns.MakeFlatBox(panel.left)
    panel.channelsContainer:SetPoint("TOPLEFT", 6, -38)
    panel.channelsContainer:SetPoint("TOPRIGHT", -6, -38)
    panel.channelsContainer:SetHeight(200)
    panel.channelsContainer:SetBackdropColor(0.055, 0.060, 0.075, 1)
    panel.channelsContainer:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
    panel.channelsContainer:SetScript("OnMouseDown", function()
        if panel.composer then panel.composer:ClearFocus() end
    end)

    panel.channelTitle = panel.channelsContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.channelTitle:SetPoint("TOPLEFT", 10, -10)
    panel.channelTitle:SetText("|cff888888GUILD CHANNELS|r")
    panel.channelTitle:Show()
    panel.channelAdd = ns.MakeFlatBtn(panel.channelsContainer, 20, 20, "+", "|cffd4af37")
    panel.channelAdd:SetPoint("RIGHT", panel.channelsContainer, "RIGHT", -8, 0)
    panel.channelAdd:SetPoint("TOP", panel.channelTitle, "TOP", 0, 0)
    panel.channelAdd:SetShown(ns.IsOfficer and ns.IsOfficer())
    panel.channelAdd:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Add a Red Book channel")
        GameTooltip:AddLine("Officers only. Only guildies running Red Book see these channels. They are not real WoW channels.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.channelAdd:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        GameTooltip:Hide()
    end)
    panel.channelAdd:SetScript("OnClick", function()
        if not (ns.IsOfficer and ns.IsOfficer()) then return end
        StaticPopupDialogs["REDBOOK_ADD_CHAT_CHANNEL"] = StaticPopupDialogs["REDBOOK_ADD_CHAT_CHANNEL"] or {
            text = "Add a custom guild channel:",
            button1 = "Add",
            button2 = "Cancel",
            hasEditBox = true,
            maxLetters = 40,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            OnAccept = function(self)
                local name = strtrim(ns.GetPopupText and ns.GetPopupText(self) or "")
                name = name:gsub("^%s*#", ""):lower():gsub("[%s]+", "-")
                if name ~= "" then
                    RedBookDB.customChannels = RedBookDB.customChannels or {}
                    local found = false
                    for _, existing in ipairs(RedBookDB.customChannels) do
                        if tostring(existing):lower():gsub("^%s*#", "") == name then found = true end
                    end
                    if not found then table.insert(RedBookDB.customChannels, name) end
                    ns.activeChatChannel = "custom:" .. name
                    ns.chatView = "Chat"
                    if ns.bookFrame then ns.RefreshChatView(ns.bookFrame) end
                end
            end,
            EditBoxOnEnterPressed = function(self)
                local dialog = self:GetParent()
                local popup = dialog.OnAccept
                if popup then popup(dialog) end
                dialog:Hide()
            end
        }
        StaticPopup_Show("REDBOOK_ADD_CHAT_CHANNEL")
    end)
    panel.channelScroll = CreateFrame("ScrollFrame", nil, panel.channelsContainer, "UIPanelScrollFrameTemplate")
    panel.channelScroll:SetPoint("TOPLEFT", 8, -30)
    panel.channelScroll:SetPoint("BOTTOMRIGHT", -8, 8)
    panel.channelScroll.child = CreateFrame("Frame", nil, panel.channelScroll)
    panel.channelScroll:SetScrollChild(panel.channelScroll.child)
    panel.channelScroll.child:SetSize(189, 160)
    panel.channelScroll.child.rows = {}
    panel.channelScroll:SetScript("OnMouseDown", function()
        if panel.composer then panel.composer:ClearFocus() end
    end)
    ns.StyleScrollFrame(panel.channelScroll)

    -- Public feeds get a box of their own (General / Trade / LocalDefense / LFG, Say / Yell and the system feed).
    panel.pubContainer = ns.MakeFlatBox(panel.left)
    panel.pubContainer:SetBackdropColor(0.055, 0.060, 0.075, 1)
    panel.pubContainer:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
    panel.pubContainer:SetScript("OnMouseDown", function()
        if panel.composer then panel.composer:ClearFocus() end
    end)
    panel.pubTitle = panel.pubContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.pubTitle:SetPoint("TOPLEFT", 10, -10)
    panel.pubTitle:SetText("|cff888888PUBLIC FEEDS|r")
    panel.pubScroll = CreateFrame("ScrollFrame", nil, panel.pubContainer, "UIPanelScrollFrameTemplate")
    panel.pubScroll:SetPoint("TOPLEFT", 8, -30)
    panel.pubScroll:SetPoint("BOTTOMRIGHT", -8, 8)
    panel.pubScroll.child = CreateFrame("Frame", nil, panel.pubScroll)
    panel.pubScroll:SetScrollChild(panel.pubScroll.child)
    panel.pubScroll.child:SetSize(189, 120)
    panel.pubScroll.child.rows = {}
    ns.StyleScrollFrame(panel.pubScroll)

    panel.dmContainer = ns.MakeFlatBox(panel.left)
    panel.dmContainer:SetBackdropColor(0.055, 0.060, 0.075, 1)
    panel.dmContainer:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
    panel.dmContainer:SetScript("OnMouseDown", function()
        if panel.composer then panel.composer:ClearFocus() end
    end)

    panel.dmTitle = panel.dmContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.dmTitle:SetPoint("TOPLEFT", 8, -8)
    panel.dmTitle:SetText("|cff888888DIRECT MESSAGES|r")
    panel.dmAdd = ns.MakeFlatBtn(panel.dmContainer, 20, 20, "+", "|cffd4af37")
    panel.dmAdd:SetPoint("RIGHT", panel.dmContainer, "RIGHT", -8, 0)
    panel.dmAdd:SetPoint("TOP", panel.dmContainer, "TOP", 0, -4)
    panel.dmAdd:SetScript("OnClick", function(self)
        if ns.dmPicker and ns.dmPicker:IsShown() then ns.dmPicker:Hide() else ShowDMPicker(panel, self) end
    end)
    panel.dmAdd:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Start a direct message")
        GameTooltip:AddLine("Pick a guild member or RealID friend.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.dmAdd:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        GameTooltip:Hide()
    end)
    panel.dmScroll = CreateFrame("ScrollFrame", nil, panel.dmContainer, "UIPanelScrollFrameTemplate")
    panel.dmScroll:SetPoint("TOPLEFT", 8, -30)
    panel.dmScroll:SetPoint("BOTTOMRIGHT", -8, 8)
    panel.dmScroll.child = CreateFrame("Frame", nil, panel.dmScroll)
    panel.dmScroll:SetScrollChild(panel.dmScroll.child)
    panel.dmScroll.child:SetWidth(189)
    panel.dmScroll.child.rows = {}
    ns.StyleScrollFrame(panel.dmScroll)
    panel.dmScroll:SetClipsChildren(true)
    panel.dmScroll.child:SetClipsChildren(true)

    -- The three boxes share the rail between the search box and your card; direct messages get the most room.
    for _, spec in ipairs({
        { box = panel.channelsContainer, title = panel.channelTitle, dm = false },
        { box = panel.pubContainer, title = panel.pubTitle, dm = false },
        { box = panel.dmContainer, title = panel.dmTitle, dm = true },
    }) do
        spec.box.titleText = spec.title
        spec.box.headGlow = spec.box:CreateTexture(nil, "BORDER")
        spec.box.headGlow:SetPoint("TOPLEFT", 1, -1); spec.box.headGlow:SetPoint("TOPRIGHT", -1, -1); spec.box.headGlow:SetHeight(26)
        if spec.dm then spec.box.headGlow:SetColorTexture(1, 0.35, 0.85, 0.38) else spec.box.headGlow:SetColorTexture(0.95, 0.75, 0.25, 0.3) end
        spec.box.headGlow:SetBlendMode("ADD")
        spec.box.headGlow:SetAlpha(0)
        spec.box.headBeat = ns.MakeBeat(spec.box.headGlow, spec.dm and "heart" or "slow")
    end
    local function LayoutRail()
        local total = (panel.left:GetHeight() or 500) - 38 - 62 - 12
        local dmH = math.max(96, math.min(300, math.floor(total * 0.38)))
        local pubH = math.max(80, math.min(200, math.floor(total * 0.26)))
        local chH = math.max(80, total - dmH - pubH)
        panel.channelsContainer:ClearAllPoints()
        panel.channelsContainer:SetPoint("TOPLEFT", panel.left, "TOPLEFT", 6, -38)
        panel.channelsContainer:SetPoint("TOPRIGHT", panel.left, "TOPRIGHT", -6, -38)
        panel.channelsContainer:SetHeight(chH)
        panel.pubContainer:ClearAllPoints()
        panel.pubContainer:SetPoint("TOPLEFT", panel.channelsContainer, "BOTTOMLEFT", 0, -6)
        panel.pubContainer:SetPoint("TOPRIGHT", panel.channelsContainer, "BOTTOMRIGHT", 0, -6)
        panel.pubContainer:SetHeight(pubH)
        panel.dmContainer:ClearAllPoints()
        panel.dmContainer:SetPoint("TOPLEFT", panel.pubContainer, "BOTTOMLEFT", 0, -6)
        panel.dmContainer:SetPoint("BOTTOMRIGHT", panel.left, "BOTTOMRIGHT", -6, 62)
    end
    panel.LayoutRail = LayoutRail
    panel.left:SetScript("OnSizeChanged", LayoutRail)
    LayoutRail()

    panel.selfBar = ns.MakeFlatBox(panel.left)
    panel.selfBar:SetPoint("BOTTOMLEFT", 6, 6)
    panel.selfBar:SetPoint("BOTTOMRIGHT", -6, 6)
    panel.selfBar:SetHeight(52)
    panel.selfBar:SetBackdropBorderColor(46 / 255, 50 / 255, 60 / 255, 1)
    panel.selfIcon = panel.selfBar:CreateTexture(nil, "ARTWORK")
    panel.selfIcon:SetSize(26, 26)
    panel.selfIcon:SetPoint("LEFT", 8, 0)
    SetClassIcon(panel.selfIcon, select(2, UnitClass("player")))
    panel.selfName = panel.selfBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.selfName:SetPoint("TOPLEFT", panel.selfBar, "TOPLEFT", 44, -7)
    panel.selfName:SetJustifyH("LEFT")
    panel.selfName:SetJustifyV("TOP")
    panel.selfStatus = ns.MakeFlatBtn(panel.selfBar, 44, 18, "Online", "|cff44dd88")
    panel.selfStatus:SetPoint("BOTTOMLEFT", panel.selfBar, "BOTTOMLEFT", 44, 6)
    panel.selfStatus:SetWidth(110)
    panel.selfStatus.dot = panel.selfStatus:CreateTexture(nil, "OVERLAY")
    panel.selfStatus.dot:SetSize(7, 7)
    panel.selfStatus.dot:SetPoint("LEFT", 3, 0)
    panel.selfStatus.txt:ClearAllPoints()
    panel.selfStatus.txt:SetPoint("LEFT", panel.selfStatus.dot, "RIGHT", 5, 0)
    panel.selfStatus.arrow = panel.selfStatus:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.selfStatus.arrow:SetPoint("RIGHT", -7, 0)
    panel.selfStatus.arrow:SetText("|cfff0e2c6v|r")
    panel.selfPresenceDot = panel.selfBar:CreateTexture(nil, "OVERLAY")
    panel.selfPresenceDot:SetSize(7, 7)
    panel.selfPresenceDot:SetPoint("BOTTOMRIGHT", panel.selfIcon, "BOTTOMRIGHT", 1, -1)
    panel.sound = ns.MakeFlatBtn(panel.selfBar, 22, 22, "", "|cffd4af37")
    panel.sound:SetPoint("RIGHT", -8, 0)
    panel.sound.txt:Hide()
    panel.sound.icon = panel.sound:CreateTexture(nil, "ARTWORK")
    panel.sound.icon:SetAllPoints(panel.sound)
    panel.sound.icon:SetTexture("Interface\\Icons\\INV_Misc_Bell_01")
    panel.sound.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    panel.selfName:SetWordWrap(false)
    panel.selfName:SetMaxLines(1)

    panel.center = ns.MakeFlatBox(panel)
    panel.center:SetPoint("TOPLEFT", 205, 0)
    panel.center:SetPoint("BOTTOMRIGHT", -16, 0)
    panel.center:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    panel.center:SetBackdropColor(17 / 255, 18 / 255, 21 / 255, 1)

    panel.header = ns.MakeFlatBox(panel.center)
    panel.header:SetPoint("TOPLEFT", 0, 0)
    panel.header:SetPoint("TOPRIGHT", 0, 0)
    panel.header:SetHeight(48)
    panel.headerTitle = panel.header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel.headerTitle:SetJustifyH("LEFT")
    panel.headerTitle:SetWordWrap(false)
    panel.headerTitle:SetMaxLines(1)
    panel.headerSub = panel.header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.headerSub:SetPoint("TOPLEFT", panel.header, "TOPLEFT", 12, -30)
    panel.headerSub:SetPoint("TOPRIGHT", panel.header, "TOPRIGHT", -12, -30)
    panel.headerSub:SetJustifyH("LEFT")
    panel.headerSub:SetWordWrap(false)
    panel.headerSub:SetMaxLines(1)

    panel.viewPills = {}
    local pills = { "Chat", "Online", "All", "Mentions", "Pinned" }
    for _, label in ipairs(pills) do
        local pill = ns.MakeFlatBtn(panel.header, 48, 20, label, "|cfff0e2c6")
        pill.label = label
        pill.txt:SetText(label)
        local width = (pill.txt:GetStringWidth() or 0) + 14
        pill:SetWidth(width)
        pill:SetHeight(20)
        panel.viewPills[#panel.viewPills + 1] = pill
        pill:SetScript("OnClick", function()
            ns.chatView = pill.label
            ns.RefreshChatView(f)
        end)
        pill:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(label)
            GameTooltip:AddLine(VIEW_PILL_HELP[label] or "", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        pill:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local previousPill = nil
    for i = #panel.viewPills, 1, -1 do
        local pill = panel.viewPills[i]
        pill:ClearAllPoints()
        if previousPill then
            pill:SetPoint("TOPRIGHT", previousPill, "TOPLEFT", -3, 0)
        else
            pill:SetPoint("TOPRIGHT", panel.header, "TOPRIGHT", -8, -8)
        end
        previousPill = pill
    end
    panel.headerTitle:SetPoint("TOPLEFT", panel.header, "TOPLEFT", 12, -7)
    panel.headerTitle:SetPoint("TOPRIGHT", panel.viewPills[1], "TOPLEFT", -10, 0)

    panel.chatScroll = MakeScroll(panel.center)
    panel.chatScroll:SetPoint("TOPLEFT", 8, -56)
    panel.chatScroll:SetPoint("BOTTOMRIGHT", -16, 48)
    panel.chatScroll:SetScript("OnMouseDown", function()
        if panel.composer then panel.composer:ClearFocus() end
    end)

    panel.composerBar = ns.MakeFlatBox(panel.center)
    panel.composerBar:SetPoint("BOTTOMLEFT", 8, 8)
    panel.composerBar:SetPoint("BOTTOMRIGHT", -16, 8)
    panel.composerBar:SetHeight(36)
    panel.composer = MakeEditBox(panel.composerBar, "RedBookChatComposer", 26)
    panel.composer:SetAutoFocus(false)
    ns.RegisterChatComposer(panel.composer)
    panel.composer:SetPoint("LEFT", 6, 0)
    panel.composer:SetPoint("RIGHT", -74, 0)
    panel.composer:SetText("")
    panel.composer:SetScript("OnEnterPressed", function() SendFromComposer(panel) end)
    panel.composer.history = {}
    panel.composer.historyIndex = 0
    if panel.composer.SetAltArrowKeyMode then panel.composer:SetAltArrowKeyMode(false) end
    panel.composer:SetScript("OnArrowPressed", function(self, key)
        local history = self.history
        if not history or #history == 0 then return end
        if key == "UP" then self.historyIndex = math.min(#history, (self.historyIndex or 0) + 1)
        elseif key == "DOWN" then self.historyIndex = math.max(0, (self.historyIndex or 0) - 1)
        else return end
        local entry = self.historyIndex > 0 and history[#history - self.historyIndex + 1] or ""
        self:SetText(entry)
        self:SetCursorPosition(#entry)
    end)
    panel.composer:SetScript("OnEditFocusGained", function() end)

    -- While the Hearth composer is on screen, Enter focuses it instead of opening Blizzard's chat box.
    local enterCatcher = CreateFrame("Button", "RedBookChatEnterCatcher", panel.composerBar)
    enterCatcher:SetSize(1, 1)
    enterCatcher:SetPoint("TOPLEFT", panel.composerBar, "TOPLEFT", 0, 0)
    enterCatcher:SetScript("OnClick", function()
        if panel.composer:IsVisible() and not panel.composer:HasFocus() then panel.composer:SetFocus() end
    end)
    panel.composerBar:SetScript("OnShow", function(self)
        pcall(SetOverrideBindingClick, self, true, "ENTER", "RedBookChatEnterCatcher")
        pcall(SetOverrideBindingClick, self, true, "NUMPADENTER", "RedBookChatEnterCatcher")
    end)
    panel.composerBar:SetScript("OnHide", function(self)
        if ClearOverrideBindings then pcall(ClearOverrideBindings, self) end
    end)
    if panel.composerBar:IsVisible() then panel.composerBar:GetScript("OnShow")(panel.composerBar) end
    panel.send = ns.MakeFlatBtn(panel.composerBar, 62, 24, "Send", "|cff44dd88")
    panel.send:SetPoint("RIGHT", -6, 0)
    panel.send:SetScript("OnClick", function() SendFromComposer(panel) end)

    panel.directorySearch = MakeEditBox(panel.center, "RedBookChatDirectorySearch", 26)
    panel.directorySearch:SetPoint("TOPLEFT", 8, -56)
    panel.directorySearch:SetPoint("TOPRIGHT", -8, -56)
    panel.directorySearch:SetScript("OnTextChanged", function() ns.RefreshChatView(f) end)
    ns.AddEditHint(panel.directorySearch, "Search this list...")
    panel.directoryScroll = MakeScroll(panel.center)
    panel.directoryScroll:SetPoint("TOPLEFT", 8, -88)

    panel.watchBox = MakeEditBox(panel.center, "RedBookChatWatchWords", 24)
    panel.watchBox:SetPoint("BOTTOMLEFT", 8, 8)
    panel.watchBox:SetPoint("BOTTOMRIGHT", -8, 8)
    ns.AddEditHint(panel.watchBox, "Watch words, separated by commas. Press Enter to save.")
    RedBookCharDB.watchWords = RedBookCharDB.watchWords or {}
    panel.watchBox:SetText(table.concat(RedBookCharDB.watchWords, ", "))
    panel.watchBox:SetScript("OnEnterPressed", function(self)
        RedBookCharDB.watchWords = {}
        for matched in tostring(self:GetText() or ""):gmatch("[^,]+") do
            local word = strtrim(matched)
            if word ~= "" then RedBookCharDB.watchWords[#RedBookCharDB.watchWords + 1] = word end
        end
        self:ClearFocus()
        ns.RefreshChatView(f)
    end)
    panel.watchBox:SetScript("OnTextChanged", function() end)

    local playerName = CleanName(ns.GetPlayerFullName())
    local _, playerClass = UnitClass("player")
    local playerColor = playerClass and RAID_CLASS_COLORS and RAID_CLASS_COLORS[playerClass]
    if not playerName or playerName == "" then playerName = "Neos Trinity" end
    if playerColor then
        panel.selfName:SetText(string.format("|cff%02x%02x%02x%s|r",
            math.floor(playerColor.r * 255 + 0.5),
            math.floor(playerColor.g * 255 + 0.5),
            math.floor(playerColor.b * 255 + 0.5),
            playerName))
    else
        panel.selfName:SetText("|cfff0e2c6" .. playerName .. "|r")
    end
    panel.selfName:SetJustifyH("LEFT")
    panel.selfName:SetMaxLines(1)

    local presenceColors = {
        ONLINE = { 0.22, 0.78, 0.42, "Online" },
        HIDDEN = { 0.48, 0.52, 0.56, "Hidden" },
        BUSY = { 0.90, 0.30, 0.24, "Busy" },
        AFK = { 0.95, 0.65, 0.15, "AFK" },
    }

    local function UpdateSelfPresence(presence)
        presence = ns.NormalizePresence and ns.NormalizePresence(presence) or tostring(presence or "ONLINE"):upper()
        RedBookDB.playerPresence = presence
        RedBookCharDB.chatStatus = presence == "BUSY" and "DND" or (presence == "AFK" and "Away" or (presence == "HIDDEN" and "Hidden" or "Online"))
        local color = presenceColors[presence] or presenceColors.ONLINE
        panel.selfStatus.dot:SetColorTexture(color[1], color[2], color[3], 1)
        panel.selfPresenceDot:SetColorTexture(color[1], color[2], color[3], 1)
        panel.selfStatus.txt:SetText("|cfff0e2c6" .. color[4] .. "|r")
    end
    panel.UpdatePresence = UpdateSelfPresence

    local function SetSelfPresence(presence)
        if presence == "ONLINE" then
            if UnitIsAFK and UnitIsAFK("player") and SendChatMessage then SendChatMessage("", "AFK") end
            if UnitIsDND and UnitIsDND("player") and SendChatMessage then SendChatMessage("", "DND") end
        elseif presence == "BUSY" then
            if UnitIsDND and not UnitIsDND("player") and SendChatMessage then SendChatMessage("", "DND") end
        elseif presence == "AFK" then
            if UnitIsAFK and not UnitIsAFK("player") and SendChatMessage then SendChatMessage("", "AFK") end
        end
        ns.BroadcastPresence(presence)
        UpdateSelfPresence(presence)
    end

    panel.presenceMenu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    panel.presenceMenu:SetSize(110, 76)
    ns.ConfigureInternalPopover(panel.presenceMenu)
    panel.presenceMenu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    panel.presenceMenu:SetBackdropColor(ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b, 1)
    panel.presenceMenu:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    panel.presenceMenu:Hide()
    panel.presenceMenu.options = {}
    local presenceOptions = {
        { "ONLINE", "Online", 0.22, 0.78, 0.42 },
        { "HIDDEN", "Hidden", 0.48, 0.52, 0.56 },
        { "BUSY", "Busy", 0.90, 0.30, 0.24 },
        { "AFK", "AFK", 0.95, 0.65, 0.15 },
    }
    for i, option in ipairs(presenceOptions) do
        local choice = ns.MakeFlatBtn(panel.presenceMenu, 104, 18, option[2], "|cfff0e2c6")
        choice:SetPoint("TOPLEFT", 3, -3 - ((i - 1) * 18))
        choice.txt:ClearAllPoints()
        choice.txt:SetPoint("LEFT", 12, 0)
        choice:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
        end)
        choice:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        end)
        choice.dot = choice:CreateTexture(nil, "ARTWORK")
        choice.dot:SetSize(7, 7)
        choice.dot:SetPoint("LEFT", 3, 0)
        choice.dot:SetColorTexture(option[3], option[4], option[5], 1)
        choice:SetScript("OnClick", function()
            SetSelfPresence(option[1])
            panel.presenceMenu:Hide()
        end)
        panel.presenceMenu.options[i] = choice
    end

    panel.selfStatus:SetScript("OnClick", function()
        if panel.presenceMenu:IsShown() then
            panel.presenceMenu:Hide()
        else
            panel.presenceMenu:ClearAllPoints()
            panel.presenceMenu:SetPoint("BOTTOM", panel.selfStatus, "TOP", 0, 4)
            panel.presenceMenu:Show()
        end
    end)
    UpdateSelfPresence(RedBookDB.playerPresence or "ONLINE")
    panel.selfStatus:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Presence")
        GameTooltip:AddLine("Choose Online, Hidden, Busy, or AFK", 1, 1, 1)
        GameTooltip:Show()
    end)
    panel.selfStatus:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.sound:SetScript("OnClick", function()
        RedBookCharDB.chatAlertSound = not RedBookCharDB.chatAlertSound
        RedBookDB.chatSoundEnabled = RedBookCharDB.chatAlertSound
        panel.sound.icon:SetDesaturated(not RedBookCharDB.chatAlertSound)
        panel.sound.icon:SetVertexColor(RedBookCharDB.chatAlertSound and 1 or 0.45,
            RedBookCharDB.chatAlertSound and 1 or 0.45,
            RedBookCharDB.chatAlertSound and 1 or 0.45, 1)
    end)
    panel.sound:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Chat Sounds: " .. (RedBookCharDB.chatAlertSound and "On" or "Off"))
        GameTooltip:AddLine("Click to toggle Red Book chat notification sounds", 1, 1, 1)
        GameTooltip:Show()
    end)
    panel.sound:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if RedBookDB.chatSoundEnabled ~= nil then
        RedBookCharDB.chatAlertSound = RedBookDB.chatSoundEnabled
    end
    panel.sound.icon:SetDesaturated(not RedBookCharDB.chatAlertSound)
    panel.sound.icon:SetVertexColor(RedBookCharDB.chatAlertSound and 1 or 0.45,
        RedBookCharDB.chatAlertSound and 1 or 0.45,
        RedBookCharDB.chatAlertSound and 1 or 0.45, 1)

    f.chatPanel = panel
    if ns.BindWindowRaise then ns.BindWindowRaise(panel) end
    ns.RefreshChatView(f)
end

function ns.RenderChatTab(f)
    ns.BuildChatView(f)
end

local chatEvents = CreateFrame("Frame")
chatEvents:RegisterEvent("CHAT_MSG_GUILD_ACHIEVEMENT")
chatEvents:RegisterEvent("CHAT_MSG_GUILD")
chatEvents:RegisterEvent("CHAT_MSG_OFFICER")
for _, eventName in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE" }) do
    chatEvents:RegisterEvent(eventName)
end
chatEvents:RegisterEvent("CHAT_MSG_PARTY")
chatEvents:RegisterEvent("CHAT_MSG_PARTY_LEADER")
chatEvents:RegisterEvent("CHAT_MSG_RAID")
chatEvents:RegisterEvent("CHAT_MSG_RAID_LEADER")
chatEvents:RegisterEvent("CHAT_MSG_RAID_WARNING")
chatEvents:RegisterEvent("CHAT_MSG_INSTANCE_CHAT")
chatEvents:RegisterEvent("CHAT_MSG_INSTANCE_CHAT_LEADER")
chatEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
chatEvents:RegisterEvent("CHAT_MSG_WHISPER")
chatEvents:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
chatEvents:RegisterEvent("CHAT_MSG_BN_WHISPER")
chatEvents:RegisterEvent("CHAT_MSG_BN_WHISPER_INFORM")
chatEvents:RegisterEvent("BN_FRIEND_INFO_CHANGED")
chatEvents:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE")
chatEvents:RegisterEvent("PLAYER_FLAGS_CHANGED")
chatEvents:RegisterEvent("GUILD_ROSTER_UPDATE")

-- Learn other players' guilds whenever the game shows them: target, mouseover, nameplates, your group, /who results.
local guildWatch = CreateFrame("Frame")
for _, eventName in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "GROUP_ROSTER_UPDATE", "WHO_LIST_UPDATE" }) do
    pcall(guildWatch.RegisterEvent, guildWatch, eventName)
end
guildWatch:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_TARGET_CHANGED" then ns.NoteUnitGuild("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then ns.NoteUnitGuild("mouseover")
    elseif event == "NAME_PLATE_UNIT_ADDED" then ns.NoteUnitGuild(arg1)
    elseif event == "GROUP_ROSTER_UPDATE" then
        local raid = IsInRaid and IsInRaid()
        for i = 1, (raid and 40 or 4) do ns.NoteUnitGuild((raid and "raid" or "party") .. i) end
    elseif event == "WHO_LIST_UPDATE" then
        pcall(function()
            local count = (C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetNumWhoResults()) or (GetNumWhoResults and GetNumWhoResults()) or 0
            for i = 1, math.min(count, 50) do
                local name, guild
                local info = C_FriendList and C_FriendList.GetWhoInfo and C_FriendList.GetWhoInfo(i)
                if type(info) == "table" then
                    name, guild = info.fullName, info.fullGuildName
                elseif GetWhoInfo then
                    name, guild = GetWhoInfo(i)
                end
                if name and guild and guild ~= "" then ns.NoteGuildName(name, guild) end
            end
        end)
    end
end)
chatEvents:SetScript("OnEvent", function(_, event, text, sender, ...)
    local function chatViewIsActive()
        local f = ns.bookFrame
        return f and f:IsShown()
            and ns.mainPage == "CAMP_FIRE"
            and ns.currentFilter == "CHAT"
            and f.chatPanel
            and f.chatPanel:IsShown()
    end

    local isGroupEvent = event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER"
        or event == "CHAT_MSG_RAID" or event == "CHAT_MSG_RAID_LEADER" or event == "CHAT_MSG_RAID_WARNING"
        or event == "CHAT_MSG_INSTANCE_CHAT" or event == "CHAT_MSG_INSTANCE_CHAT_LEADER"
    if event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" or event == "CHAT_MSG_WHISPER" or isGroupEvent then
        EnsureChatDB()
        ns.RememberSenderClass(sender, (select(10, ...)))
    end

    if event == "PLAYER_FLAGS_CHANGED" then
        local presence = "ONLINE"
        if UnitIsDND and UnitIsDND("player") then
            presence = "BUSY"
        elseif UnitIsAFK and UnitIsAFK("player") then
            presence = "AFK"
        end
        ns.BroadcastPresence(presence)
        if chatViewIsActive() and ns.bookFrame.chatPanel.UpdatePresence then
            ns.bookFrame.chatPanel.UpdatePresence(presence)
        end
    elseif event == "GUILD_ROSTER_UPDATE" then
        if chatViewIsActive() then
            if ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
            if ns.RefreshSidebarNav then ns.RefreshSidebarNav(ns.bookFrame) end
        end
    elseif event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" then
        local roomKey = event == "CHAT_MSG_SAY" and "public:say" or "public:yell"
        pcall(ns.RecordChatMessage, roomKey, sender, text, nil, true)
        if chatViewIsActive() and ns.activeChatChannel == roomKey then ns.RefreshChatView(ns.bookFrame) end
    elseif event == "CHAT_MSG_EMOTE" or event == "CHAT_MSG_TEXT_EMOTE" then
        pcall(ns.OnEmoteMessage, event == "CHAT_MSG_TEXT_EMOTE" and "text" or "emote", text, sender)
    elseif event == "CHAT_MSG_GUILD" or event == "CHAT_MSG_OFFICER" then
        -- The game's own guild / officer chat, so the rooms are not limited to Red Book users. Lines that also
        -- arrive through the addon sync are dropped as duplicates (same sender, text and minute).
        ns.RememberSenderClass(sender, (select(10, ...)))
        ns.RecordChatMessage(event == "CHAT_MSG_OFFICER" and "officers" or "general", sender, text, nil, true)
    elseif event == "CHAT_MSG_GUILD_ACHIEVEMENT" then
        ns.RecordChatMessage("general", sender or ns.GetPlayerFullName(), text or "", nil, true)
    elseif isGroupEvent then
        local line = event == "CHAT_MSG_RAID_WARNING" and ("|cffff4040[Raid Warning]|r " .. tostring(text or "")) or text
        ns.OnNativePartyChat("group", line, sender)
    elseif event == "GROUP_ROSTER_UPDATE" then
        if ns.activeChatChannel == "group" and not ns.GetGroupChatType() then ns.activeChatChannel = "general" end
        if chatViewIsActive() and ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.RefreshSidebarNav then ns.RefreshSidebarNav(ns.bookFrame) end
    elseif event == "CHAT_MSG_WHISPER" then
        ns.RecordChatMessage("dm:" .. CleanName(sender), sender, text, nil, true)
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        -- Whispers typed in Blizzard's box land here; ones sent from Red Book were already recorded (duplicates are dropped).
        local target = CleanName(sender)
        if target ~= "" then ns.RecordChatMessage("dm:" .. target, ns.GetPlayerFullName(), text, nil, true) end
    elseif event == "CHAT_MSG_BN_WHISPER" then
        local bnSenderID = select(11, ...)
        local accountID = tonumber(bnSenderID)
        if accountID then
            local displayName = ResolveBNetDisplayName(sender, accountID)
            local channel = "dm:bn:" .. tostring(accountID)
            ns.RecordChatMessage(channel, displayName, text, nil, true)
        else
            local name = CleanName(sender)
            if name ~= "" then
                ns.RecordChatMessage("dm:" .. name, name, text, nil, true)
            end
        end
    elseif event == "CHAT_MSG_BN_WHISPER_INFORM" then
        local accountID = tonumber((select(11, ...)))
        if accountID then
            ns.RecordChatMessage("dm:bn:" .. tostring(accountID), ns.GetPlayerFullName(), text, nil, true)
        end
    elseif event == "BN_FRIEND_INFO_CHANGED" or event == "BN_FRIEND_ACCOUNT_ONLINE" then
        if chatViewIsActive() and ns.RefreshChatView then
            ns.RefreshChatView(ns.bookFrame)
        end
    end
    if chatViewIsActive() then
        if ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
        if ns.bookFrame.hallChatWidget and ns.bookFrame.hallChatWidget.Refresh then ns.bookFrame.hallChatWidget:Refresh() end
    end
end)
