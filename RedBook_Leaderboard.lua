local addonName, ns = ...

-- Guild leaderboards (logic). Every character that runs the Red Book shares the numbers from its own Statistics page (kills, deaths,
-- quests, gold ...) and the guild can be ranked on any one of them. Rules:
--   * each client sends only its own numbers, never anyone else's, and nothing is relayed;
--   * sharing can be switched off (RedBookDB.lead.share = false), which also tells the guild to drop your row;
--   * only positive numbers travel, a character without a number for a statistic has no row (never a zero);
--   * a set is sent in numbered pieces (an addon message holds about 240 bytes) and only a complete set is kept.
-- The views are in RedBook_LeaderboardUI.lua.

local L = { version = 0, partial = {}, lastAccept = {}, names = {} }
ns.Lead = L

local CHUNK = 200            -- bytes of statistics in one message (prefix and header take the rest of the 255)
local MAX_PARTS = 40
local MAX_VALUES = 600
local MAX_MEMBERS = 500
local MAX_ID = 2147483647
local MAX_VALUE = 2 ^ 53     -- past this a double stops counting in ones
local SEND_EVERY = 600       -- own set re-read (and sent if it changed) this often
local ACCEPT_GAP = 20        -- seconds between two complete sets from the same player
local PARTIAL_TTL = 120
L.CHUNK = CHUNK

function L.Now() return GetTime and GetTime() or 0 end
function L.After(seconds, fn) if C_Timer and C_Timer.After then C_Timer.After(seconds, fn) else fn() end end

local function Secret(value) return issecretvalue ~= nil and issecretvalue(value) == true end
local function Clean(name) return ns.CleanName(name) end
local function Me() return ns.CleanName(ns.GetPlayerFullName()) end

local function DB()
    RedBookDB = RedBookDB or {}
    local db = RedBookDB.lead
    if type(db) ~= "table" then db = {}; RedBookDB.lead = db end
    if type(db.sets) ~= "table" then db.sets = {} end
    return db
end
L.DB = DB

local function GuildKey()
    local name = GetGuildInfo and GetGuildInfo("player")
    return type(name) == "string" and name or ""
end

local function Store()
    local db = DB()
    local key = GuildKey()
    if type(db.sets[key]) ~= "table" then db.sets[key] = {} end
    return db.sets[key]
end
L.Store = Store

function L.Sharing() return DB().share ~= false end
function L.HearthOn() return DB().hearth ~= false end

local function ValidID(v) return type(v) == "number" and v >= 1 and v <= MAX_ID and v % 1 == 0 end
local function ValidValue(v) return type(v) == "number" and v > 0 and v < MAX_VALUE end

-- ---------------------------------------------------------------------------
-- Reading this character's statistics
-- ---------------------------------------------------------------------------
-- Every statistic with a positive number, read as the game's own Statistics page reads them (each category, each row by index, a row
-- flagged skip left out). Returns the set and its size, or nil when the client gave no list or a value was secret.
local function ReadOwn()
    if not (GetStatisticsCategoryList and GetCategoryNumAchievements and GetStatistic) then return nil end
    local list = GetStatisticsCategoryList()
    if Secret(list) or type(list) ~= "table" then return nil end
    local values, count = {}, 0
    for _, categoryID in pairs(list) do
        if Secret(categoryID) then return nil end
        if type(categoryID) == "number" then
            local rows = GetCategoryNumAchievements(categoryID)
            if Secret(rows) then return nil end
            if type(rows) == "number" then
                for i = 1, math.min(rows, MAX_VALUES) do
                    local quantity, skip, statID = GetStatistic(categoryID, i)
                    if Secret(quantity) or Secret(skip) or Secret(statID) then return nil end
                    local value = tonumber(quantity)
                    if value then value = math.floor(value) end
                    if not skip and ValidID(statID) and ValidValue(value) then
                        if values[statID] == nil then
                            if count >= MAX_VALUES then return values, count end
                            count = count + 1
                        end
                        values[statID] = value
                    end
                end
            end
        end
    end
    return values, count
end

function L.ReadOwn()
    local ok, values, count = pcall(ReadOwn)
    if ok and values then return values, count end
    return nil
end

-- The same string for the same numbers in whatever order pairs() walks them, so a read can tell whether anything changed.
local function Signature(values)
    local ids = {}
    for id in pairs(values) do ids[#ids + 1] = id end
    table.sort(ids)
    local parts = {}
    for i, id in ipairs(ids) do parts[i] = id .. "=" .. string.format("%.0f", values[id]) end
    return table.concat(parts, ",")
end
L.Signature = Signature

function L.NextStamp()
    local db = DB()
    local stamp = math.max(time(), (tonumber(db.lastStamp) or 0) + 1)
    db.lastStamp = stamp
    return stamp
end

function L.Changed()
    L.version = L.version + 1
    L.available = nil
    if ns.RefreshLeaderboardView and not L.refreshPending then
        L.refreshPending = true
        L.After(1.0, function() L.refreshPending = false; ns.RefreshLeaderboardView() end)
    end
end

-- Reads this character's numbers into the guild store under its own name. Returns true when they changed.
function L.RefreshOwn()
    local values, count = L.ReadOwn()
    if not values then return false end
    local store = Store()
    local me = Me()
    local held = store[me]
    -- a character's numbers never fall back to nothing: an empty read over a full set is the client's data not being there yet
    if count == 0 and held and type(held.v) == "table" and next(held.v) ~= nil then return false end
    if held and type(held.v) == "table" and not held.off and Signature(held.v) == Signature(values) then
        L.own = held
        return false
    end
    local rec = { t = L.NextStamp(), v = values }
    store[me] = rec
    L.own = rec
    L.Changed()
    return true
end

-- ---------------------------------------------------------------------------
-- Sync
-- ---------------------------------------------------------------------------
-- The set as pieces of "id:value,id:value" that each fit in one message.
function L.Encode(values)
    local ids = {}
    for id in pairs(values) do ids[#ids + 1] = id end
    table.sort(ids)
    local chunks, current = {}, ""
    for _, id in ipairs(ids) do
        local token = id .. ":" .. string.format("%.0f", values[id])
        if current == "" then
            current = token
        elseif #current + 1 + #token > CHUNK then
            chunks[#chunks + 1] = current
            current = token
        else
            current = current .. "," .. token
        end
    end
    if current ~= "" then chunks[#chunks + 1] = current end
    return chunks
end

function L.SendOwn()
    if not L.Sharing() or not IsInGuild() then return false end
    local rec = L.own or Store()[Me()]
    if not (rec and type(rec.v) == "table") or rec.off then return false end
    local chunks = L.Encode(rec.v)
    if #chunks == 0 or #chunks > MAX_PARTS then return false end
    for i, body in ipairs(chunks) do
        ns.QueueGuildSync(string.format("LB_SET|%d|%d|%d|%s", rec.t, i, #chunks, body))
    end
    L.lastSent = L.Now()
    return true
end

function L.SetSharing(on)
    local db = DB()
    on = on and true or false
    if (db.share ~= false) == on then return end
    db.share = on
    if on then
        L.RefreshOwn()
        local rec = L.own or Store()[Me()]
        if rec and not rec.off then rec.t = L.NextStamp() end   -- dated after the "off" the guild holds
        L.SendOwn()
    elseif IsInGuild() then
        ns.QueueGuildSync("LB_OFF|" .. L.NextStamp())
    end
    L.Changed()
end

-- One piece of someone's set. A set is kept only when every piece arrived, and only if it is newer than the one held.
function L.OnPart(name, stamp, part, total, body)
    stamp, part, total = tonumber(stamp), tonumber(part), tonumber(total)
    if not (stamp and part and total) then return false end
    if stamp < 1 or part < 1 or total < 1 or total > MAX_PARTS or part > total or part % 1 ~= 0 or total % 1 ~= 0 or stamp % 1 ~= 0 then return false end
    if type(body) ~= "string" or #body > CHUNK + 20 then return false end
    local store = Store()
    local held = store[name]
    if held and (tonumber(held.t) or 0) >= stamp then return false end
    local now = L.Now()
    local partial = L.partial[name]
    if partial and now - partial.at > PARTIAL_TTL then partial = nil end
    if not partial or partial.stamp ~= stamp or partial.total ~= total then
        if partial and partial.stamp > stamp then return false end   -- an older set cannot replace the one being put together
        if now - (L.lastAccept[name] or -1e9) < ACCEPT_GAP then return false end
        partial = { stamp = stamp, total = total, parts = {}, got = 0, at = now }
        L.partial[name] = partial
    end
    if partial.parts[part] == nil then
        partial.parts[part] = body
        partial.got = partial.got + 1
    end
    if partial.got < partial.total then return true end

    local values, count = {}, 0
    for i = 1, total do
        for token in tostring(partial.parts[i]):gmatch("[^,]+") do
            local idText, valueText = token:match("^(%d+):(%d+)$")
            local id, value = tonumber(idText), tonumber(valueText)
            if ValidID(id) and ValidValue(value) then
                if values[id] == nil then
                    if count >= MAX_VALUES then break end
                    count = count + 1
                end
                values[id] = value
            end
        end
    end
    L.partial[name] = nil
    if count == 0 then return false end
    if not held then
        local members = 0
        for _ in pairs(store) do members = members + 1 end
        if members >= MAX_MEMBERS then return false end
    end
    L.lastAccept[name] = now
    store[name] = { t = stamp, v = values }
    L.Changed()
    return true
end

function L.OnOff(name, stamp)
    stamp = tonumber(stamp)
    if not stamp or stamp < 1 then return false end
    local store = Store()
    local held = store[name]
    if held and (tonumber(held.t) or 0) >= stamp then return false end
    if not held then
        local members = 0
        for _ in pairs(store) do members = members + 1 end
        if members >= MAX_MEMBERS then return false end
    end
    store[name] = { t = stamp, off = true }
    L.Changed()
    return true
end

-- Someone just logged in and asks for the numbers: answer once in a while, after a random pause so the guild does not all talk at once.
function L.OnAsk()
    if not L.Sharing() or L.replyPending then return false end
    if L.Now() - (L.lastSent or -1e9) < 120 then return false end
    L.replyPending = true
    L.After(3 + math.random() * 22, function()
        L.replyPending = false
        L.RefreshOwn()
        L.SendOwn()
    end)
    return true
end

function ns.OnLeaderSync(kind, sender, dist, p1, p2, p3, p4)
    if dist ~= "GUILD" then return end
    local name = Clean(sender)
    if name == "" or name == Me() then return end
    if kind == "LB_SET" then L.OnPart(name, p1, p2, p3, p4)
    elseif kind == "LB_OFF" then L.OnOff(name, p1)
    elseif kind == "LB_ASK" then L.OnAsk()
    elseif kind == "LB_LVL" and ns.LevelUp and ns.LevelUp.OnAnnounce then ns.LevelUp.OnAnnounce(name, p1) end
end

-- ---------------------------------------------------------------------------
-- Names and categories (from the game's own Statistics page)
-- ---------------------------------------------------------------------------
function L.StatName(id)
    local cached = L.names[id]
    if cached then return cached end
    local name
    if GetAchievementInfo then
        local ok, _, n = pcall(GetAchievementInfo, id)
        if ok and type(n) == "string" and not Secret(n) and n ~= "" then name = n end
    end
    if name then L.names[id] = name end
    return name or ("Statistic " .. tostring(id))
end

-- { cats = { {id, name, parent, stats = {ids}} }, byStat = { [id] = cat }, children = { [parentId] = { cats } } }
function L.Tree()
    if L.tree then return L.tree end
    local tree = { cats = {}, byStat = {}, children = {}, byId = {} }
    pcall(function()
        local list = GetStatisticsCategoryList()
        if type(list) ~= "table" or Secret(list) then return end
        for _, categoryID in pairs(list) do
            if type(categoryID) == "number" and not Secret(categoryID) then
                local name, parent = GetCategoryInfo(categoryID)
                local cat = { id = categoryID, name = type(name) == "string" and name or tostring(categoryID),
                    parent = type(parent) == "number" and parent or -1, stats = {} }
                local rows = GetCategoryNumAchievements(categoryID)
                if type(rows) == "number" then
                    for i = 1, math.min(rows, MAX_VALUES) do
                        local _, skip, statID = GetStatistic(categoryID, i)
                        if not skip and ValidID(statID) then
                            cat.stats[#cat.stats + 1] = statID
                            tree.byStat[statID] = cat
                        end
                    end
                end
                tree.cats[#tree.cats + 1] = cat
                tree.byId[categoryID] = cat
            end
        end
    end)
    for _, cat in ipairs(tree.cats) do
        local parent = tree.byId[cat.parent] and cat.parent or -1
        tree.children[parent] = tree.children[parent] or {}
        table.insert(tree.children[parent], cat)
    end
    if #tree.cats > 0 then L.tree = tree end
    return tree
end

-- ---------------------------------------------------------------------------
-- Boards
-- ---------------------------------------------------------------------------
-- statID -> how many characters have a number for it (characters that stopped sharing are left out)
function L.Available()
    if L.available and L.availableVersion == L.version then return L.available end
    local counts = {}
    for _, rec in pairs(Store()) do
        if type(rec) == "table" and not rec.off and type(rec.v) == "table" then
            for id in pairs(rec.v) do counts[id] = (counts[id] or 0) + 1 end
        end
    end
    L.available, L.availableVersion = counts, L.version
    return counts
end

function L.Sharers()
    local n = 0
    for _, rec in pairs(Store()) do if type(rec) == "table" and not rec.off and type(rec.v) == "table" then n = n + 1 end end
    return n
end

-- Everyone with a number for the statistic, highest first (one row per character, equal numbers in name order).
function L.Board(statID)
    local rows = {}
    local me = Me()
    for name, rec in pairs(Store()) do
        if type(rec) == "table" and not rec.off and type(rec.v) == "table" and rec.v[statID] then
            rows[#rows + 1] = { name = name, value = rec.v[statID], isMe = name == me }
        end
    end
    table.sort(rows, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.name < b.name
    end)
    return rows
end

-- Statistics someone has a number for whose name holds the text (all of them for an empty text), by name.
function L.Search(query, limit)
    query = strtrim(tostring(query or "")):lower()
    local out = {}
    local tree = L.Tree()
    for id, count in pairs(L.Available()) do
        local name = L.StatName(id)
        if query == "" or name:lower():find(query, 1, true) then
            local cat = tree.byStat[id]
            out[#out + 1] = { id = id, name = name, count = count, category = cat and cat.name or "" }
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    if limit and #out > limit then for i = #out, limit + 1, -1 do out[i] = nil end end
    return out
end

local DEFAULT_PATTERNS = { "quests completed", "deaths" }

-- The statistic a board shows: the one picked, else a sensible default among what the guild shares.
function L.BoardStat(index)
    local db = DB()
    local picked = type(db.boards) == "table" and db.boards[index]
    if ValidID(picked) then return picked end
    local pattern = DEFAULT_PATTERNS[index] or ""
    local best, bestCount, bestRank
    for id, count in pairs(L.Available()) do
        local name = L.StatName(id):lower()
        local rank = (pattern ~= "" and name == pattern) and 2 or ((pattern ~= "" and name:find(pattern, 1, true)) and 1 or 0)
        if rank > 0 and (not best or rank > bestRank or (rank == bestRank and (count > bestCount or (count == bestCount and id < best)))) then
            best, bestCount, bestRank = id, count, rank
        end
    end
    if best then return best end
    bestCount = nil
    for id, count in pairs(L.Available()) do
        if not bestCount or count > bestCount or (count == bestCount and id < best) then best, bestCount = id, count end
    end
    return best
end

function L.SetBoardStat(index, statID)
    if not ValidID(statID) then return false end
    local db = DB()
    if type(db.boards) ~= "table" then db.boards = {} end
    db.boards[index] = statID
    return true
end

local function Commas(n)
    local s = string.format("%.0f", n)
    while true do
        local replaced, count = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        s = replaced
        if count == 0 then break end
    end
    return s
end

-- Money statistics are in copper; show gold.
function L.Format(statID, value)
    value = tonumber(value) or 0
    local name = L.StatName(statID):lower()
    if (name:find("gold", 1, true) or name:find("money", 1, true)) and not name:find("number", 1, true) and not name:find("times", 1, true) then
        return Commas(math.floor(value / 10000)) .. "g"
    end
    return Commas(value)
end

-- ---------------------------------------------------------------------------
-- Timers
-- ---------------------------------------------------------------------------
local function Tick()
    if IsInGuild() and L.RefreshOwn() and L.Sharing() then L.SendOwn() end
    L.After(SEND_EVERY, Tick)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self)
    if L.started then return end
    L.started = true
    -- the Statistics page needs a moment after login; then read, say hello and ask for the guild's numbers
    L.After(15, function()
        if not IsInGuild() then return end
        L.RefreshOwn()
        L.After(5 + math.random() * 25, function() L.SendOwn() end)
        ns.QueueGuildSync("LB_ASK")
        L.After(SEND_EVERY, Tick)
    end)
end)
