local addonName, ns = ...

-- Giving: the social side of the guild bank. Gifts and the generosity record, needs and the fair-share matching engine,
-- the hand-out queue, drives, thank-you notes and welcome packs. Pure logic and sync live here; the views are in
-- RedBook_GivingUI.lua. While /rbbank sample is on everything reads and writes an in-memory sample store that is never
-- saved or synced. Real bank-log reads are isolated in G.ReadBankLog (unverified until the bank is unlocked).

local G = {}
ns.Giving = G

local DAY = 86400
local FRESH_DAYS = 14

local function Say(text) print("|cffe5b84b[The Red Book]|r " .. text) end
local function Clean(text) return (strtrim(tostring(text or "")):gsub("|", "-"):gsub("[\r\n]+", " ")) end
local function Me() return ns.CleanName(ns.GetPlayerFullName()) end
local function IsOfficer() return ns.IsOfficer and ns.IsOfficer() and true or false end
local function NewId() return string.format("%x%03x", time(), math.random(0, 4095)) end
local function Hash(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 4294967296 end
    return string.format("%x", h)
end

-- ---------------------------------------------------------------------------
-- Stores
-- ---------------------------------------------------------------------------
local sample

local function Real()
    ns.InitDB()
    local g = RedBookDB.giving
    if not g then g = {}; RedBookDB.giving = g end
    g.donations = g.donations or {}
    g.drives = g.drives or {}
    g.handouts = g.handouts or {}
    g.thanks = g.thanks or {}
    g.rate = g.rate or {}
    g.packed = g.packed or {}
    RedBookDB.bankRequests = RedBookDB.bankRequests or {}
    return g
end

function G.IsSample()
    ns.InitDB()
    return RedBookDB.bankSample == true
end

function G.ResetSample() sample = nil end

-- Returns the active store and whether it is the sample. Both have the same shape.
function G.Store()
    if G.IsSample() then
        sample = sample or G.BuildSample()
        return sample, true
    end
    local g = Real()
    return { donations = g.donations, drives = g.drives, handouts = g.handouts, thanks = g.thanks,
        requests = RedBookDB.bankRequests, packed = g.packed }, false
end

function G.Setting(key, default)
    ns.InitDB()
    local value = RedBookDB[key]
    if value == nil then return default end
    return value
end

-- ---------------------------------------------------------------------------
-- Sample data (never saved, never synced)
-- ---------------------------------------------------------------------------
function G.BuildSample()
    local now = time()
    local s = { donations = {}, drives = {}, handouts = {}, thanks = {}, requests = {}, packed = {}, joins = {}, roster = {}, crafters = {} }
    local function Don(ago, donor, kind, item, qty, copper, drive)
        s.donations[#s.donations + 1] = { id = "sd" .. (#s.donations + 1), kind = kind, donor = donor or "", anon = donor == nil,
            item = item or "", qty = qty or 1, copper = copper or 0, drive = drive or "", stamp = now - ago, confirmed = true }
    end
    Don(1800, "Pat", "ITEM", "Runecloth", 40)
    Don(7200, nil, "GOLD", "", 1, 250000, "d1")
    Don(20000, "Mira", "GOLD", "", 1, 500000, "d1")
    Don(40000, "Thor", "ITEM", "Arcanite Bar", 12)
    Don(90000, "Pat", "GOLD", "", 1, 100000, "d2")
    Don(150000, "Sherry", "ITEM", "Major Healing Potion", 10)
    Don(400000, "Mira", "ITEM", "Flask of the Titans", 3)
    Don(900000, "Ben", "GOLD", "", 1, 150000, "d1")
    s.drives[1] = { id = "d1", title = "Raid repair fund", goal = 1500000, by = "Big Cahouna", stamp = now - 5 * DAY, closed = false }
    s.drives[2] = { id = "d2", title = "Flask fund for Molten Core", goal = 600000, by = "Big Cahouna", stamp = now - 3 * DAY, closed = false }
    s.drives[3] = { id = "d3", title = "New bag tab", goal = 1000000, by = "Big Cahouna", stamp = now - 30 * DAY, closed = true }
    s.joins = { Sherry = now - 3 * DAY, Ben = now - 1 * DAY, Lia = now - 5 * DAY }
    s.roster = { Sherry = { level = 14, classFile = "MAGE" }, Ben = { level = 22, classFile = "WARRIOR" }, Lia = { level = 60, classFile = "PRIEST" } }
    s.crafters = { Pat = { Alchemy = { ["Elixir of the Mongoose"] = true, ["Major Healing Potion"] = true } },
        Mira = { Tailoring = { ["Runecloth Bag"] = true } } }
    s.requests = {
        { id = "sr1", name = "Sherry", item = "Major Healing Potion", qty = 5, stamp = now - 2 * DAY, urgency = 2, why = "First raid tomorrow", ts = "Sample" },
        { id = "sr2", name = "Pat", item = "Arcanite Bar", qty = 4, stamp = now - 9 * DAY, urgency = 1, why = "Leveling blacksmithing", ts = "Sample" },
        { id = "sr3", name = "Ozzy", item = "Runecloth", qty = 20, stamp = now - 1 * DAY, urgency = 1, why = "", anon = true, ts = "Sample" },
        { id = "sr4", name = "Mira", item = "Flask of the Titans", qty = 2, stamp = now - 6 * 3600, urgency = 3, why = "Tanking Molten Core", ts = "Sample" },
        { id = "sr5", name = "Thor", item = "Elixir of the Mongoose", qty = 3, stamp = now - 4 * DAY, urgency = 1, why = "", ts = "Sample" },
    }
    s.handouts = {
        { id = "sh1", to = "Pat", item = "Runecloth", qty = 10, req = "", status = "CONTACTED", by = "Big Cahouna", stamp = now - 5000, why = "" },
        { id = "sh2", to = "Ben", item = "Heavy Linen Bandage", qty = 10, req = "", status = "QUEUED", by = "Big Cahouna", stamp = now - 600, why = "Welcome pack" },
    }
    s.thanks = {
        { id = "st1", from = "Sherry", to = "Pat", text = "Thanks for the Runecloth, my bags thank you too!", stamp = now - 3000 },
        { id = "st2", from = "Thor", to = "", text = "Best guild on the server. Thank you all for the Arcanite.", stamp = now - 70000 },
        { id = "st3", from = "Ben", to = "Mira", text = "That repair gold saved my night.", stamp = now - 200000 },
    }
    return s
end

-- ---------------------------------------------------------------------------
-- Gifts and the generosity record
-- ---------------------------------------------------------------------------
local function ClampInt(value, low, high, default)
    value = math.floor(tonumber(value) or default or 0)
    return math.max(low, math.min(high, value))
end

function G.AddDonation(d)
    local store = G.Store()
    for _, existing in ipairs(store.donations) do
        if existing.id == d.id then return false end
    end
    table.insert(store.donations, 1, d)
    table.sort(store.donations, function(a, b) return (a.stamp or 0) > (b.stamp or 0) end)
    while #store.donations > 300 do table.remove(store.donations) end
    return true
end

local function SendDonation(d)
    if not ns.QueueGuildSync then return end
    ns.QueueGuildSync(string.format("GIVE_DON|%s|%s|%s|%d|%d|%s|%s", d.id, d.kind == "GOLD" and "G" or "I", d.donor or "",
        d.qty or 1, d.copper or 0, d.drive or "", d.item or ""))
end

-- spec = { kind = "ITEM" | "GOLD", item, qty, copper, drive, anon, donor }. Returns the gift, or nil and a reason.
function G.LogGift(spec)
    local store, isSample = G.Store()
    local me = Me()
    local donor = Clean(spec.donor or me)
    if donor == "" then donor = me end
    if donor ~= me and not isSample and not IsOfficer() then return nil, "Only officers can log a gift for someone else." end
    local d = { id = NewId(), kind = spec.kind == "GOLD" and "GOLD" or "ITEM", item = Clean(spec.item):sub(1, 40),
        qty = ClampInt(spec.qty, 1, 9999, 1), copper = ClampInt(spec.copper, 0, 2000000000, 0), drive = Clean(spec.drive or ""):sub(1, 16),
        anon = spec.anon and true or false, stamp = time(), confirmed = false }
    d.donor = d.anon and "" or donor
    d.mine = (donor == me)
    if d.kind == "GOLD" and d.copper <= 0 then return nil, "Enter an amount of gold above zero." end
    if d.kind == "ITEM" and d.item == "" then return nil, "Enter the item that was given." end
    G.AddDonation(d)
    if not isSample then SendDonation(d) end
    return d
end

-- Rows for the generosity board, best first. Anonymous gifts from others pool into one "Anonymous" row; your own
-- anonymous gifts count on your row (only you see that). sinceStamp limits the period.
function G.Generosity(sinceStamp)
    local store = G.Store()
    local me = Me()
    local by, order = {}, {}
    for _, d in ipairs(store.donations) do
        if (d.stamp or 0) >= (sinceStamp or 0) then
            local key = d.donor ~= "" and d.donor or (d.mine and me or "Anonymous")
            local row = by[key]
            if not row then
                row = { name = key, gifts = 0, copper = 0, items = 0, last = 0, hidden = 0, anonymous = key == "Anonymous" }
                by[key] = row
                order[#order + 1] = row
            end
            row.gifts = row.gifts + 1
            row.copper = row.copper + (d.kind == "GOLD" and (d.copper or 0) or 0)
            row.items = row.items + (d.kind == "ITEM" and (d.qty or 1) or 0)
            row.last = math.max(row.last, d.stamp or 0)
            if d.anon and d.mine then row.hidden = row.hidden + 1 end
        end
    end
    table.sort(order, function(a, b)
        if a.anonymous ~= b.anonymous then return not a.anonymous end
        if a.gifts ~= b.gifts then return a.gifts > b.gifts end
        if a.copper ~= b.copper then return a.copper > b.copper end
        return a.name < b.name
    end)
    return order
end

function G.GenerosityFor(name)
    local wanted = ns.CleanName(name):lower()
    for _, row in ipairs(G.Generosity(0)) do
        if not row.anonymous and row.name:lower() == wanted then return row end
    end
end

local function MoneyText(copper)
    copper = math.floor(tonumber(copper) or 0)
    return string.format("%dg", math.floor(copper / 10000)) .. ((copper % 10000) >= 100 and string.format(" %ds", math.floor((copper % 10000) / 100)) or "")
end
G.MoneyText = MoneyText

-- One line for the member detail pane.
function ns.GenerosityLine(name)
    local row = G.GenerosityFor(name)
    if not row then return "No gifts logged yet" end
    local parts = { row.gifts .. (row.gifts == 1 and " gift" or " gifts") }
    if row.copper > 0 then parts[#parts + 1] = MoneyText(row.copper) end
    if row.items > 0 then parts[#parts + 1] = row.items .. " items" end
    return table.concat(parts, ", ")
end

-- ---------------------------------------------------------------------------
-- Drives
-- ---------------------------------------------------------------------------
function G.DriveRaised(id)
    local store = G.Store()
    local total = 0
    for _, d in ipairs(store.donations) do
        if d.drive == id and d.kind == "GOLD" then total = total + (d.copper or 0) end
    end
    return total
end

local function SendDrive(drive)
    if ns.QueueGuildSync then
        ns.QueueGuildSync(string.format("GIVE_DRIVE|%s|%d|%d|%s", drive.id, drive.goal or 0, drive.closed and 1 or 0, drive.title or ""))
    end
end

function G.CreateDrive(title, goalCopper)
    local store, isSample = G.Store()
    if not isSample and not IsOfficer() then return nil, "Only officers can start a drive." end
    title = Clean(title):sub(1, 40)
    goalCopper = ClampInt(goalCopper, 0, 2000000000, 0)
    if title == "" then return nil, "Give the drive a name." end
    if goalCopper <= 0 then return nil, "The goal must be above zero." end
    local drive = { id = "d" .. NewId(), title = title, goal = goalCopper, by = Me(), stamp = time(), closed = false }
    table.insert(store.drives, 1, drive)
    if not isSample then SendDrive(drive) end
    return drive
end

function G.SetDriveClosed(drive, closed)
    local _, isSample = G.Store()
    if not isSample and not IsOfficer() then return false end
    drive.closed = closed and true or false
    if not isSample then SendDrive(drive) end
    return true
end

-- ---------------------------------------------------------------------------
-- Needs (requests with urgency / why / anonymity) and the matching engine
-- ---------------------------------------------------------------------------
local function ReqStamp(req)
    return tonumber(req.stamp) or tonumber(tostring(req.id or ""):match("^(%d+)-")) or time()
end
G.RequestStamp = ReqStamp

-- Name shown for a request: anonymous requests hide the name from other members (officers always see it).
function G.RequesterLabel(req)
    if req.anon and req.name ~= Me() and not IsOfficer() then return "A guildmate" end
    return tostring(req.name or "?") .. (req.anon and " (anonymous)" or "")
end

function G.CreateNeed(item, qty, urgency, why, anon)
    local store, isSample = G.Store()
    item = Clean(item):sub(1, 40)
    if item == "" then return nil, "Say what you need." end
    local me = Me()
    local req = { id = string.format("%d-%s-%d", time(), (me:gsub("%W", "")), math.random(100, 999)), name = me, item = item,
        qty = ClampInt(qty, 1, 9999, 1), ts = date("%b %d, %H:%M"), stamp = time(), urgency = ClampInt(urgency, 1, 3, 1),
        why = Clean(why):sub(1, 60), anon = anon and true or false }
    table.insert(store.requests, 1, req)
    while #store.requests > 40 do table.remove(store.requests) end
    if not isSample and ns.QueueGuildSync then
        ns.QueueGuildSync(string.format("BANK_REQ|%s|%d|%s|%s", req.item, req.qty, req.name, req.id))
        ns.QueueGuildSync(string.format("BANK_REQX|%s|%d|%d|%s", req.id, req.urgency, req.anon and 1 or 0, req.why))
    end
    return req
end

function G.SetPriority(req, on)
    local _, isSample = G.Store()
    if not isSample and not IsOfficer() then return false end
    req.priority = on and true or nil
    if not isSample and ns.QueueGuildSync then ns.QueueGuildSync(string.format("BANK_REQP|%s|%d", req.id or "", on and 1 or 0)) end
    return true
end

-- Stock by lower-case item name, from the bank snapshot (sample-aware), falling back to the synced stash list.
function G.Stock()
    local stock = {}
    local snapshot, isSample = ns.GetBankSnapshot()
    for _, item in ipairs(snapshot and snapshot.items or {}) do
        local name = tostring(item.name or "")
        if name ~= "" then
            local key = name:lower()
            stock[key] = stock[key] or { name = name, qty = 0 }
            stock[key].qty = stock[key].qty + (tonumber(item.count) or 1)
        end
    end
    if next(stock) == nil and not isSample then
        ns.InitDB()
        for _, item in ipairs(RedBookDB.bankStash or {}) do
            local name = tostring(item.name or "")
            if name ~= "" then stock[name:lower()] = { name = name, qty = tonumber(item.qty) or 1 } end
        end
    end
    return stock
end

-- Exact name first, then (unless exact is set) a name that contains the request (3+ letters).
function G.FindStock(stock, itemName, exact)
    local wanted = tostring(itemName or ""):lower()
    if wanted == "" then return nil end
    if stock[wanted] then return stock[wanted] end
    if not exact and #wanted >= 3 then
        local best
        for key, entry in pairs(stock) do
            if key:find(wanted, 1, true) and (not best or key < best.key) then best = { key = key, entry = entry } end
        end
        if best then return best.entry end
    end
end

function G.CraftersFor(itemName)
    local wanted = tostring(itemName or ""):lower()
    if #wanted < 3 then return {} end
    local store, isSample = G.Store()
    local source = isSample and store.crafters or (RedBookDB and RedBookDB.crafters) or {}
    local out = {}
    for name, professions in pairs(source) do
        for _, recipes in pairs(professions) do
            if type(recipes) == "table" then
                for recipe in pairs(recipes) do
                    if type(recipe) == "string" and recipe:sub(1, 2) ~= "__" and recipe:lower():find(wanted, 1, true) then
                        out[#out + 1] = name
                        break
                    end
                end
            end
        end
    end
    table.sort(out)
    while #out > 3 do table.remove(out) end
    return out
end

-- Members who joined in the last two weeks: name -> join time.
function G.Joins()
    local store, isSample = G.Store()
    if isSample then return store.joins end
    ns.InitDB()
    local out, since = {}, time() - FRESH_DAYS * DAY
    for _, entry in ipairs(RedBookDB.entries or {}) do
        if entry and entry.cat == "Guild Roster" and (tonumber(entry.stamp) or 0) >= since then
            local name = tostring(entry.text or ""):match("^(.-) joined ")
            if name then out[ns.CleanName(name)] = tonumber(entry.stamp) end
        end
    end
    return out
end

function G.RosterInfo(name)
    local store, isSample = G.Store()
    if isSample then return store.roster[name] end
    local wanted = ns.CleanName(name):lower()
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local full, _, _, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
        if full and ns.CleanName(full):lower() == wanted then return { level = tonumber(level) or 1, classFile = classFile } end
    end
end

function G.ReceivedRecently(name)
    local store = G.Store()
    local count, since = 0, time() - FRESH_DAYS * DAY
    for _, h in ipairs(store.handouts) do
        if h.status == "DONE" and h.to == name and (h.doneAt or h.stamp or 0) >= since then count = count + 1 end
    end
    return count
end

-- Explainable fair-share score. ctx = { now, joins = {name = stamp}, received = function(name) }.
-- Returns the score and the list of reasons so nobody feels cheated.
function G.Score(req, ctx)
    local score, why = 10, {}
    local waited = math.floor((ctx.now - ReqStamp(req)) / DAY)
    if waited >= 1 then
        local points = math.min(waited, 14) * 2
        score = score + points
        why[#why + 1] = string.format("waiting %d day%s (+%d)", waited, waited == 1 and "" or "s", points)
    end
    local joined = ctx.joins[req.name]
    if joined then
        local days = math.max(0, math.floor((ctx.now - joined) / DAY))
        score = score + 15
        why[#why + 1] = string.format("new member, joined %s (+15)", days == 0 and "today" or (days .. " day" .. (days == 1 and "" or "s") .. " ago"))
    end
    local urgency = tonumber(req.urgency) or 1
    if urgency >= 3 then score = score + 20; why[#why + 1] = "marked urgent (+20)"
    elseif urgency == 2 then score = score + 10; why[#why + 1] = "marked soon (+10)" end
    if req.priority then score = score + 20; why[#why + 1] = "officer priority (+20)" end
    local got = ctx.received(req.name) or 0
    if got > 0 then
        local penalty = math.min(got, 3) * 8
        score = score - penalty
        why[#why + 1] = string.format("received %d hand-out%s lately (-%d)", got, got == 1 and "" or "s", penalty)
    end
    return math.max(0, score), why
end

local function HasActiveHandout(store, reqId)
    if not reqId or reqId == "" then return false end
    for _, h in ipairs(store.handouts) do
        if h.req == reqId and h.status ~= "DONE" then return true end
    end
    return false
end

-- Open needs ranked by fair-share score, each with what the stash can cover and who could craft it.
function G.Suggest()
    local store = G.Store()
    local ctx = { now = time(), joins = G.Joins(), received = G.ReceivedRecently }
    local stock = G.Stock()
    local out = {}
    for _, req in ipairs(store.requests) do
        if req.status ~= "Fulfilled" and req.status ~= "Denied" and not HasActiveHandout(store, req.id) then
            local score, why = G.Score(req, ctx)
            local entry = G.FindStock(stock, req.item)
            out[#out + 1] = { req = req, score = score, why = why, available = entry and entry.qty or 0,
                stockName = entry and entry.name or nil }
            if not entry then out[#out].crafters = G.CraftersFor(req.item) end
        end
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return ReqStamp(a.req) < ReqStamp(b.req)
    end)
    return out
end

-- ---------------------------------------------------------------------------
-- Hand-out queue (Red Book prepares and tracks; mail and trade are done by hand)
-- ---------------------------------------------------------------------------
local function SendHandout(h, status)
    if ns.QueueGuildSync then
        ns.QueueGuildSync(string.format("GIVE_HAND|%s|%s|%s|%d|%s|%s", h.id, status or h.status, h.to or "", h.qty or 1, h.req or "", h.item or ""))
    end
end

function G.QueueHandout(spec)
    local store, isSample = G.Store()
    if not isSample and not IsOfficer() then return nil, "Only officers and bankers can queue hand-outs." end
    local to, item = Clean(spec.to), Clean(spec.item):sub(1, 40)
    if to == "" or item == "" then return nil, "A hand-out needs a recipient and an item." end
    if spec.req and HasActiveHandout(store, spec.req) then return nil, "That need already has a hand-out in the queue." end
    local h = { id = "h" .. NewId(), to = to, item = item, qty = ClampInt(spec.qty, 1, 9999, 1), req = spec.req or "",
        status = "QUEUED", by = Me(), stamp = time(), why = Clean(spec.why or ""):sub(1, 60) }
    table.insert(store.handouts, 1, h)
    while #store.handouts > 80 do table.remove(store.handouts) end
    if not isSample then SendHandout(h) end
    return h
end

function G.HandoutMessage(h)
    return string.format("[Red Book] Hi %s! Your guild bank gift of x%d %s is ready. I will mail it or meet you in town - reply here when you are online.", h.to, h.qty or 1, h.item)
end

function G.WhisperHandout(h)
    local _, isSample = G.Store()
    if isSample then
        Say("Sample mode: would whisper " .. h.to .. ": " .. G.HandoutMessage(h))
    elseif SendChatMessage then
        SendChatMessage(G.HandoutMessage(h), "WHISPER", nil, h.to)
    end
    h.status = h.status == "DONE" and "DONE" or "CONTACTED"
    if not isSample then SendHandout(h) end
end

function G.CompleteHandout(h)
    local store, isSample = G.Store()
    h.status = "DONE"
    h.doneAt = time()
    if not isSample then SendHandout(h) end
    for _, req in ipairs(store.requests) do
        if h.req ~= "" and req.id == h.req and req.status ~= "Fulfilled" then
            req.status = "Fulfilled"
            if not isSample and ns.QueueGuildSync then ns.QueueGuildSync(string.format("BANK_REQS|%s|%s|", req.id, "Fulfilled")) end
        end
    end
end

function G.RemoveHandout(h)
    local store, isSample = G.Store()
    for i, existing in ipairs(store.handouts) do
        if existing == h then table.remove(store.handouts, i); break end
    end
    if not isSample then SendHandout(h, "X") end
end

-- ---------------------------------------------------------------------------
-- Thank-you notes
-- ---------------------------------------------------------------------------
function G.PostThanks(to, text)
    local store, isSample = G.Store()
    to, text = Clean(to), Clean(text):sub(1, 120)
    if text == "" then return nil, "Write a few words of thanks." end
    local note = { id = "t" .. NewId(), from = Me(), to = to, text = text, stamp = time() }
    table.insert(store.thanks, 1, note)
    while #store.thanks > 60 do table.remove(store.thanks) end
    if not isSample then
        if ns.QueueGuildSync then ns.QueueGuildSync(string.format("GIVE_THANKS|%s|%s|%s", note.id, to, text)) end
        if to ~= "" and G.Setting("giveThanksKudos", true) and ns.AddEntry then
            ns.AddEntry("Kudos", "From " .. note.from .. ": Thank you - " .. text, false, true, to, "*")
        end
    end
    return note
end

-- ---------------------------------------------------------------------------
-- Welcome packs
-- ---------------------------------------------------------------------------
local BRACKETS = {
    { min = 1, max = 19, title = "Fresh start", heal = "Minor Healing Potion", mana = "Minor Mana Potion", bandage = "Linen Bandage", bag = "Linen Bag" },
    { min = 20, max = 39, title = "Getting going", heal = "Lesser Healing Potion", mana = "Lesser Mana Potion", bandage = "Heavy Linen Bandage", bag = "Wool Bag" },
    { min = 40, max = 59, title = "Mid-level boost", heal = "Greater Healing Potion", mana = "Greater Mana Potion", bandage = "Heavy Silk Bandage", bag = "Mageweave Bag" },
    { min = 60, max = 99, title = "Raid ready", heal = "Major Healing Potion", mana = "Major Mana Potion", bandage = "Runecloth Bandage", bag = "Runecloth Bag" },
}
local USES_MANA = { MAGE = true, WARLOCK = true, PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true, HUNTER = true }

function G.PackFor(level, classFile)
    level = tonumber(level) or 1
    local bracket = BRACKETS[1]
    for _, b in ipairs(BRACKETS) do if level >= b.min and level <= b.max then bracket = b end end
    local items = { { bracket.bag, 1 }, { bracket.bandage, 10 }, { bracket.heal, 5 } }
    if USES_MANA[classFile or ""] then items[#items + 1] = { bracket.mana, 5 } end
    return { title = bracket.title, items = items }
end

-- Recent recruits that do not have a pack queued yet: { name, joined, level, classFile }.
function G.Recruits()
    local store = G.Store()
    local out = {}
    for name, joined in pairs(G.Joins()) do
        if not store.packed[name] then
            local info = G.RosterInfo(name) or {}
            out[#out + 1] = { name = name, joined = joined, level = info.level or 1, classFile = info.classFile }
        end
    end
    table.sort(out, function(a, b) return a.joined > b.joined end)
    return out
end

-- Queues every pack item the stash can cover. Returns how many hand-outs were queued.
function G.QueuePack(recruit)
    local store = G.Store()
    local stock = G.Stock()
    local pack = G.PackFor(recruit.level, recruit.classFile)
    local queued = 0
    for _, item in ipairs(pack.items) do
        local entry = G.FindStock(stock, item[1], true)
        if entry and entry.qty > 0 then
            local h = G.QueueHandout({ to = recruit.name, item = entry.name, qty = math.min(item[2], entry.qty), why = "Welcome pack: " .. pack.title })
            if h then queued = queued + 1 end
        end
    end
    if queued > 0 then store.packed[recruit.name] = true end
    return queued
end

function G.OnMemberJoined(name)
    if IsOfficer() and G.Setting("givePackReminder", true) then
        Say("New recruit " .. tostring(name) .. ". Open Bank > Welcome Packs to queue a starter pack from the guild bank.")
    end
end

-- ---------------------------------------------------------------------------
-- Real bank log (adapter, unverified until the bank is unlocked)
-- ---------------------------------------------------------------------------
function G.ReadBankLog()
    local out = {}
    if not (GetNumGuildBankTransactions and GetGuildBankTransaction) then return out end
    local now = time()
    local function Ago(year, month, day, hour)
        return ((((tonumber(year) or 0) * 365 + (tonumber(month) or 0) * 30 + (tonumber(day) or 0)) * 24) + (tonumber(hour) or 0)) * 3600
    end
    local tabs = math.min(8, tonumber(GetNumGuildBankTabs and GetNumGuildBankTabs()) or 0)
    for tab = 1, tabs do
        local okCount, count = pcall(GetNumGuildBankTransactions, tab)
        for i = 1, (okCount and tonumber(count) or 0) do
            local ok, kind, name, link, qty, _, _, year, month, day, hour = pcall(GetGuildBankTransaction, tab, i)
            if ok and kind == "deposit" and name then
                local item = tostring(link or ""):match("%[(.-)%]") or tostring(link or "")
                out[#out + 1] = { kind = "ITEM", donor = ns.CleanName(name), item = item, qty = tonumber(qty) or 1, stamp = now - Ago(year, month, day, hour) }
            end
        end
    end
    if GetNumGuildBankMoneyTransactions and GetGuildBankMoneyTransaction then
        local okCount, count = pcall(GetNumGuildBankMoneyTransactions)
        for i = 1, (okCount and tonumber(count) or 0) do
            local ok, kind, name, amount, year, month, day, hour = pcall(GetGuildBankMoneyTransaction, i)
            if ok and kind == "deposit" and name then
                out[#out + 1] = { kind = "GOLD", donor = ns.CleanName(name), copper = tonumber(amount) or 0, qty = 1, stamp = now - Ago(year, month, day, hour) }
            end
        end
    end
    return out
end

-- Turns bank-log deposits into confirmed gifts. A deposit already recorded (same giver, item and amount within two hours,
-- which covers the log's hour rounding) is matched once, so two identical deposits in one scan still count twice.
function G.IngestBankLog(entries)
    local g = Real()
    local claimed, seenBase, added = {}, {}, 0
    for _, e in ipairs(entries or {}) do
        local match
        for _, d in ipairs(g.donations) do
            if not claimed[d] and d.confirmed and d.donor == e.donor and d.kind == e.kind and (d.item or "") == (e.item or "")
                and (d.qty or 1) == (e.qty or 1) and (d.copper or 0) == (e.copper or 0) and math.abs((d.stamp or 0) - e.stamp) <= 7200 then
                match = d
                break
            end
        end
        if match then
            claimed[match] = true
        else
            local base = table.concat({ e.donor, e.kind, e.item or "", e.qty or 1, e.copper or 0, math.floor(e.stamp / 3600) }, "|")
            seenBase[base] = (seenBase[base] or 0) + 1
            local sig = base .. "|" .. seenBase[base]
            local d = { id = "L" .. Hash(sig), kind = e.kind, donor = e.donor, anon = false, item = Clean(e.item):sub(1, 40), qty = ClampInt(e.qty, 1, 9999, 1),
                copper = ClampInt(e.copper, 0, 2000000000, 0), drive = "", stamp = e.stamp, confirmed = true }
            d.mine = d.donor == Me()
            local fresh = true
            for _, existing in ipairs(g.donations) do if existing.id == d.id then fresh = false; break end end
            if fresh then
                table.insert(g.donations, 1, d)
                claimed[d] = true
                SendDonation(d)
                added = added + 1
            end
        end
    end
    table.sort(g.donations, function(a, b) return (a.stamp or 0) > (b.stamp or 0) end)
    while #g.donations > 300 do table.remove(g.donations) end
    return added
end

-- ---------------------------------------------------------------------------
-- Guild sync
-- ---------------------------------------------------------------------------
local function RateLimited(g, who)
    local today = math.floor(time() / DAY)
    local slot = g.rate[who]
    if not slot or slot.day ~= today then slot = { day = today, n = 0 }; g.rate[who] = slot end
    slot.n = slot.n + 1
    return slot.n > 25
end

local function FindById(list, id)
    for _, item in ipairs(list) do if item.id == id then return item end end
end

function ns.OnGivingSync(msg, sender)
    local who = ns.CleanName(sender)
    if who == Me() then return end
    local g = Real()
    local kind, a, b, c, d, e, f, rest = strsplit("|", tostring(msg or ""), 8)
    local isOfficer = ns.IsOfficerName and ns.IsOfficerName(sender)
    if kind == "GIVE_DON" then
        -- a=id b=kind c=donor d=qty e=copper f=drive rest=item
        local donor = Clean(c)
        if not a or a == "" then return end
        if not isOfficer and ((donor ~= "" and donor ~= who) or RateLimited(g, who)) then return end
        if FindById(g.donations, a) then return end
        table.insert(g.donations, 1, { id = a, kind = b == "G" and "GOLD" or "ITEM", donor = donor, anon = donor == "", item = Clean(rest):sub(1, 40),
            qty = ClampInt(d, 1, 9999, 1), copper = ClampInt(e, 0, 2000000000, 0), drive = Clean(f):sub(1, 16), stamp = time(), confirmed = isOfficer and true or false })
        table.sort(g.donations, function(x, y) return (x.stamp or 0) > (y.stamp or 0) end)
        while #g.donations > 300 do table.remove(g.donations) end
    elseif kind == "GIVE_DRIVE" and isOfficer then
        -- a=id b=goal c=closed d=title
        if not a or a == "" then return end
        local drive = FindById(g.drives, a)
        if not drive then
            drive = { id = a, by = who, stamp = time() }
            table.insert(g.drives, 1, drive)
        end
        drive.goal = ClampInt(b, 0, 2000000000, 0)
        drive.closed = c == "1"
        drive.title = Clean(d):sub(1, 40)
    elseif kind == "GIVE_HAND" and isOfficer then
        -- a=id b=status c=to d=qty e=req f=item
        if not a or a == "" then return end
        local h = FindById(g.handouts, a)
        if b == "X" then
            for i, existing in ipairs(g.handouts) do if existing == h then table.remove(g.handouts, i); break end end
        else
            if not h then
                h = { id = a, by = who, stamp = time() }
                table.insert(g.handouts, 1, h)
            end
            h.status = (b == "DONE" or b == "CONTACTED") and b or "QUEUED"
            h.to, h.qty, h.req, h.item = Clean(c), ClampInt(d, 1, 9999, 1), Clean(e), Clean(f):sub(1, 40)
            if h.status == "DONE" then h.doneAt = h.doneAt or time() end
            if h.to == Me() and h.status == "QUEUED" then Say(who .. " queued " .. h.qty .. "x " .. h.item .. " for you from the guild bank.") end
        end
    elseif kind == "GIVE_THANKS" then
        if not a or a == "" or FindById(g.thanks, a) or RateLimited(g, who) then return end
        table.insert(g.thanks, 1, { id = a, from = who, to = Clean(b), text = Clean(c):sub(1, 120), stamp = time() })
        while #g.thanks > 60 do table.remove(g.thanks) end
        if Clean(b) == Me() then Say(who .. " thanked you: " .. Clean(c)) end
    elseif kind == "BANK_REQX" then
        -- a=id b=urgency c=anon d=why
        local req = FindById(RedBookDB.bankRequests, a)
        if req and (req.name == who or isOfficer) then
            req.urgency = ClampInt(b, 1, 3, 1)
            req.anon = c == "1"
            req.why = Clean(d):sub(1, 60)
        end
    elseif kind == "BANK_REQP" and isOfficer then
        local req = FindById(RedBookDB.bankRequests, a)
        if req then req.priority = b == "1" or nil end
    else
        return
    end
    if ns.RefreshGivingView then ns.RefreshGivingView() end
end

-- Officers replay the shared state when someone asks to sync.
function G.Broadcast()
    if not ns.QueueGuildSync then return end
    local g = Real()
    for i = math.min(#g.donations, 30), 1, -1 do SendDonation(g.donations[i]) end
    for _, drive in ipairs(g.drives) do SendDrive(drive) end
    for _, h in ipairs(g.handouts) do SendHandout(h) end
    for _, req in ipairs(RedBookDB.bankRequests) do
        if req.id and (req.urgency or req.why or req.anon) then
            ns.QueueGuildSync(string.format("BANK_REQX|%s|%d|%d|%s", req.id, tonumber(req.urgency) or 1, req.anon and 1 or 0, Clean(req.why)))
        end
        if req.id and req.priority then ns.QueueGuildSync(string.format("BANK_REQP|%s|1", req.id)) end
    end
end
ns.BroadcastGiving = G.Broadcast

-- Wiring: the bank-log read happens when the bank window opens (unverified API names are all pcall'd).
local events = CreateFrame("Frame")
for _, name in ipairs({ "GUILDBANKFRAME_OPENED", "GUILDBANKLOG_UPDATE" }) do pcall(events.RegisterEvent, events, name) end
events:SetScript("OnEvent", function(_, event)
    if G.IsSample() then return end
    if event == "GUILDBANKFRAME_OPENED" then
        local tabs = tonumber(GetNumGuildBankTabs and GetNumGuildBankTabs()) or 0
        if QueryGuildBankLog then
            for tab = 1, math.min(8, tabs + 1) do pcall(QueryGuildBankLog, tab) end
        end
    else
        local added = G.IngestBankLog(G.ReadBankLog())
        if added > 0 then
            Say("Recorded " .. added .. (added == 1 and " gift" or " gifts") .. " from the guild bank log.")
            if ns.RefreshGivingView then ns.RefreshGivingView() end
        end
    end
end)

-- The sample store resets whenever /rbbank sample changes.
if ns.SetBankSample then
    local original = ns.SetBankSample
    ns.SetBankSample = function(on)
        G.ResetSample()
        original(on)
        if ns.RefreshGivingView then ns.RefreshGivingView() end
    end
end
