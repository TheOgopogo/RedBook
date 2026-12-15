local addonName, ns = ...

-- DKP ledger. Every change is an immutable entry { id, ts, kind, who, delta, by, item, reason }.
-- RedBookDB.dkp / dkpStats are caches derived from it (alts pooled onto their main), so older screens keep working.
-- Authority: officers may author any entry; the current master looter may author auction WINs (spend only).

local KIND_OK = { ADJUST = true, ATTEND = true, WIN = true, DECAY = true, OPEN = true, START = true, REVERSE = true }
local MAX_DELTA = 100000
local REPLAY_CAP = 400

local ledgerIndex
local lastReplyAt = 0

local function Now()
    return GetServerTime and GetServerTime() or time()
end

local function GetLedger()
    ns.InitDB()
    if type(RedBookDB.dkpLedger) ~= "table" then RedBookDB.dkpLedger = {} end
    return RedBookDB.dkpLedger
end

local function Index()
    local L = GetLedger()
    if not ledgerIndex or ledgerIndex.src ~= L or ledgerIndex.n ~= #L then
        ledgerIndex = { src = L, n = #L, map = {} }
        for _, e in ipairs(L) do ledgerIndex.map[e.id] = e end
    end
    return ledgerIndex.map
end

local function Insert(e)
    local map = Index()
    local L = GetLedger()
    L[#L + 1] = e
    map[e.id] = e
    ledgerIndex.n = #L
end

local function CleanReason(text)
    local s = tostring(text or ""):gsub("[|~]", "-"):gsub("[\r\n]", " ")
    return strtrim(s):sub(1, 60)
end

local function ClearTable(t)
    for k in pairs(t) do t[k] = nil end
end

function ns.DKPLedgerActive()
    return #GetLedger() > 0
end

function ns.DKPKey(name)
    local clean = ns.CleanName(name)
    return ns.GetMainOf(clean) or clean
end

function ns.GetDKP(name)
    ns.InitDB()
    local clean = ns.CleanName(name)
    return tonumber(RedBookDB.dkp[clean]) or tonumber(RedBookDB.dkp[ns.DKPKey(clean)]) or 0
end

-- ---------------------------------------------------------------------------
-- Authority
-- ---------------------------------------------------------------------------
local function MasterLooterName()
    local method, partyIdx, raidIdx
    if GetLootMethod then
        local ok, a, b, c = pcall(GetLootMethod)
        if ok then method, partyIdx, raidIdx = a, b, c end
    end
    if method == nil and C_PartyInfo and C_PartyInfo.GetLootMethod then
        local ok, a, b = pcall(C_PartyInfo.GetLootMethod)
        if ok then method, partyIdx = a, b end
    end
    if method ~= "master" and method ~= 2 then return nil end
    local unit
    if raidIdx and raidIdx > 0 and IsInRaid and IsInRaid() then unit = "raid" .. raidIdx
    elseif partyIdx == 0 then unit = "player"
    elseif partyIdx then unit = "party" .. partyIdx end
    local name = unit and UnitName(unit)
    return name and ns.CleanName(name) or nil
end
ns.MasterLooterName = MasterLooterName

function ns.CanAuthorDKP(name, kind)
    local clean = ns.CleanName(name)
    local me = ns.CleanName(ns.GetPlayerFullName())
    local officer
    if clean == me then officer = ns.IsDKPOfficer() and true or false
    else officer = ns.IsOfficerName(clean) and true or false end
    if officer then return true end
    if kind == "WIN" then
        local ml = MasterLooterName()
        return ml ~= nil and ml == clean
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Derived balances
-- ---------------------------------------------------------------------------
function ns.RecomputeDKP()
    local L = GetLedger()
    if #L == 0 then return false end
    table.sort(L, function(a, b)
        if a.ts ~= b.ts then return a.ts < b.ts end
        return a.id < b.id
    end)
    local bal, stats, view, reversed = {}, {}, {}, {}
    for _, e in ipairs(L) do
        if e.kind == "REVERSE" and e.item and e.item ~= "" then reversed[e.item] = true end
    end
    for _, e in ipairs(L) do
        local key = ns.DKPKey(e.who)
        if e.kind ~= "START" then
            bal[key] = (bal[key] or 0) + e.delta
            local st = stats[key]
            if not st then st = { earned = 0, spent = 0, raids = 0, last = "" }; stats[key] = st end
            if e.kind == "REVERSE" then
                -- undoing a spend (+) lowers spent; undoing a gain (-) lowers earned
                if e.delta >= 0 then st.spent = math.max(0, st.spent - e.delta) else st.earned = math.max(0, st.earned + e.delta) end
            else
                if e.delta >= 0 then st.earned = st.earned + e.delta else st.spent = st.spent - e.delta end
                if e.kind == "ATTEND" then st.raids = st.raids + 1 end
            end
            st.last = e.reason
            e.bal = bal[key]
            view[#view + 1] = {
                id = e.id, kind = e.kind, timestamp = date("%Y-%m-%d %H:%M:%S", e.ts), targetPlayer = e.who,
                delta = e.delta, newBalance = e.bal, reason = e.reason, officer = e.by,
                itemLink = e.kind ~= "REVERSE" and e.item or "", reversed = reversed[e.id] and true or false,
            }
        end
    end
    ClearTable(RedBookDB.dkp)
    ClearTable(RedBookDB.dkpStats)
    for key, value in pairs(bal) do
        RedBookDB.dkp[key] = value
        RedBookDB.dkpStats[key] = stats[key]
    end
    for main, list in pairs(RedBookDB.alts or {}) do
        if bal[main] ~= nil then
            for _, alt in ipairs(list) do
                RedBookDB.dkp[alt] = bal[main]
                RedBookDB.dkpStats[alt] = stats[main]
            end
        end
    end
    ns.dkpAuditView = view
    return true
end

function ns.GetDKPAuditView()
    if ns.DKPLedgerActive() then
        if not ns.dkpAuditView then ns.RecomputeDKP() end
        return ns.dkpAuditView or {}
    end
    return RedBookDB.dkpAuditLog or {}
end

-- ---------------------------------------------------------------------------
-- Sync
-- ---------------------------------------------------------------------------
local function SendEntry(e, live)
    ns.QueueGuildSync(table.concat({ "DKPL", live and "1" or "0", e.id, tostring(e.ts), e.kind, e.who, tostring(e.delta),
        e.by, (tostring(e.item or ""):gsub("|", "~")), e.reason }, "|"))
end

local function HashId(id)
    local h = 5381
    for i = 1, #id do h = (h * 33 + id:byte(i)) % 2147483629 end
    return h
end

function ns.DKPLedgerChecksum()
    local sum = 0
    for _, e in ipairs(GetLedger()) do sum = (sum + HashId(e.id)) % 2147483629 end
    return sum
end

local function ChronicleLine(e)
    local line = string.format("%s%d DKP (%s) - Balance: %d DKP", e.delta >= 0 and "+" or "", e.delta, e.reason, e.bal or 0)
    if e.item and e.item ~= "" then line = line .. " - " .. e.item end
    return line
end

local pendingRecompute, pendingChronicle = false, {}
local function ScheduleRecompute()
    if pendingRecompute then return end
    pendingRecompute = true
    local function Run()
        pendingRecompute = false
        ns.RecomputeDKP()
        for _, e in ipairs(pendingChronicle) do
            ns.AddEntry("DKP Ledger", ChronicleLine(e), false, false, e.who, tostring(e.bal or 0) .. " DKP")
        end
        pendingChronicle = {}
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.bookFrame.RefreshPages then ns.bookFrame:RefreshPages() end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, Run) else Run() end
end

function ns.OnDKPLedgerSync(msg, sender)
    ns.InitDB()
    local _, live, id, ts, kind, who, delta, by, item, reason = strsplit("|", tostring(msg or ""), 10)
    ts, delta = tonumber(ts), tonumber(delta)
    if not id or id == "" or not ts or not delta or not KIND_OK[kind] then return end
    who, by = ns.CleanName(who), ns.CleanName(by)
    if who == "" or by == "" or delta ~= math.floor(delta) or math.abs(delta) > MAX_DELTA then return end
    if Index()[id] then return end

    local from = ns.CleanName(sender)
    if not ns.IsOfficerName(from) then
        -- not relayed by an officer: only the author themselves, and only a master looter's auction win
        if from ~= by or kind ~= "WIN" or live ~= "1" or delta >= 0 then return end
        local rules = RedBookDB.dkpRules or {}
        if -delta > math.max(tonumber(rules.bidCap) or 0, tonumber(rules.fixedItemCost) or 0, 1) then return end
        if not ns.CanAuthorDKP(from, "WIN") then return end
    end

    local e = { id = id, ts = ts, kind = kind, who = who, delta = delta, by = by,
        item = (tostring(item or ""):gsub("~", "|")), reason = CleanReason(reason) }
    Insert(e)
    if live == "1" and kind ~= "DECAY" and kind ~= "START" and kind ~= "OPEN" and kind ~= "ATTEND" then
        pendingChronicle[#pendingChronicle + 1] = e
    end
    ScheduleRecompute()
end

function ns.RequestDKPLedger(full)
    if not IsInGuild() then return end
    local L = GetLedger()
    local last = 0
    if not full then for _, e in ipairs(L) do if e.ts > last then last = e.ts end end end
    ns.QueueGuildSync(string.format("DKPL_REQ|%d|%d|%d", #L, ns.DKPLedgerChecksum(), last))
end

function ns.OnDKPLedgerRequest(msg, sender)
    if not ns.IsDKPOfficer() then return end
    if ns.CleanName(sender) == ns.CleanName(ns.GetPlayerFullName()) then return end
    local L = GetLedger()
    if #L == 0 then return end
    local _, count, sum, lastTs = strsplit("|", tostring(msg or ""), 4)
    if tonumber(count) == #L and tonumber(sum) == ns.DKPLedgerChecksum() then return end
    if Now() - lastReplyAt < 60 then return end
    lastReplyAt = Now()
    local since = tonumber(lastTs) or 0
    if since > 0 then since = since - 7 * 86400 end
    local function Replay()
        local sent = 0
        for _, e in ipairs(L) do
            if e.ts >= since and sent < REPLAY_CAP then
                SendEntry(e, false)
                sent = sent + 1
            end
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(math.random() * 4, Replay) else Replay() end
end

-- ---------------------------------------------------------------------------
-- Authoring
-- ---------------------------------------------------------------------------
function ns.AddDKPLedgerEntry(kind, who, delta, reason, item, fixedId)
    local me = ns.CleanName(ns.GetPlayerFullName())
    if fixedId and Index()[fixedId] then return nil end
    local e = {
        id = fixedId or string.format("%d-%s-%04d", Now(), (tostring(me):gsub("%W", "")):sub(1, 8), math.random(0, 9999)),
        ts = Now(), kind = kind, who = ns.CleanName(who), delta = delta, by = me,
        item = tostring(item or ""), reason = CleanReason(reason),
    }
    Insert(e)
    ns.RecomputeDKP()
    SendEntry(e, true)
    return e
end

-- Officer-only. Writes an opposite entry (id 'rev-<id>', so it can only be done once) and leaves the original visible.
function ns.ReverseDKPEntry(id)
    if not (ns.IsDKPOfficer and ns.IsDKPOfficer()) then return false end
    local orig = Index()[id]
    if not orig or orig.kind == "REVERSE" or orig.kind == "START" or orig.kind == "OPEN" or orig.delta == 0 then return false end
    local e = ns.AddDKPLedgerEntry("REVERSE", orig.who, -orig.delta, "Undo: " .. orig.reason, orig.id, "rev-" .. orig.id)
    if not e then return false end
    ns.AddEntry("DKP Ledger", ChronicleLine(e), true, false, e.who, tostring(e.bal or 0) .. " DKP")
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.bookFrame.RefreshPages then ns.bookFrame:RefreshPages() end
    return true
end

-- Awards attendance DKP to everyone recorded as present at a raid event, once per main. Ids are per event + main, so a
-- second award (or a second officer) can never double-pay.
function ns.AwardEventAttendance(event, amount)
    amount = math.floor(tonumber(amount) or 0)
    if not (ns.IsDKPOfficer and ns.IsDKPOfficer()) then return 0 end
    if not ns.DKPLedgerActive() then
        print("|cffd9383a[The Red Book]|r Start the DKP ledger first (Treasure tab).")
        return 0
    end
    if not event or not event.attended or amount < 1 or amount > 1000 then return 0 end
    local names, seen = {}, {}
    for name in pairs(event.attended) do
        local key = ns.DKPKey(name)
        if not seen[key] then seen[key] = true; names[#names + 1] = key end
    end
    table.sort(names)
    local paid = 0
    for _, key in ipairs(names) do
        local id = "att-" .. tostring(event.id):gsub("%W", "") .. "-" .. key:gsub("%W", "")
        if ns.AddDKPLedgerEntry("ATTEND", key, amount, "Raid: " .. tostring(event.title), "", id) then paid = paid + 1 end
    end
    if paid > 0 then
        ns.AddEntry("DKP Ledger", string.format("Attendance: +%d DKP to %d members for %s.", amount, paid, tostring(event.title)), true, true)
    end
    return paid
end

function ns.AdjustDKP(targetName, delta, reason, broadcast, addRaid, itemLink, skipChronicle)
    ns.InitDB()
    local clean = ns.CleanName(targetName)
    delta = math.floor(tonumber(delta) or 0)
    if clean == "" or delta == 0 then return end
    if not ns.DKPLedgerActive() then
        print("|cffd9383a[The Red Book]|r The DKP ledger has not been started. An officer must press Start DKP Ledger on the Treasure tab.")
        return
    end
    local text = tostring(reason or "")
    local kind = "ADJUST"
    if text:match("^Weekly Decay") then kind = "DECAY"
    elseif itemLink and itemLink ~= "" and delta < 0 then kind = "WIN"
    elseif addRaid then kind = "ATTEND" end
    if not ns.CanAuthorDKP(ns.GetPlayerFullName(), kind) then
        print("|cffd9383a[The Red Book]|r Only officers (or the master looter for auction wins) can change DKP.")
        return
    end
    if kind == "WIN" and ns.GetDKP(clean) + delta < 0 then
        print("|cffd9383a[The Red Book]|r " .. clean .. " does not have enough DKP for that.")
        return
    end
    local e = ns.AddDKPLedgerEntry(kind, clean, delta, text ~= "" and text or (delta >= 0 and "Awarded" or "Spent"), itemLink)
    if kind ~= "DECAY" and not skipChronicle then
        ns.AddEntry("DKP Ledger", ChronicleLine(e), true, false, e.who, tostring(e.bal or 0) .. " DKP")
    end
    return e
end

function ns.StartDKPLedger()
    ns.InitDB()
    if not ns.IsDKPOfficer() then return false end
    if ns.DKPLedgerActive() then return false end
    local backup, names = {}, {}
    for name, bal in pairs(RedBookDB.dkp) do
        backup[name] = bal
        if math.floor(tonumber(bal) or 0) ~= 0 then names[#names + 1] = name end
    end
    RedBookDB.dkpLegacyBackup = { stamp = Now(), dkp = backup }
    table.sort(names)
    ns.AddDKPLedgerEntry("START", "Ledger", 0, "DKP ledger started")
    for _, name in ipairs(names) do
        local e = {
            id = "0open-" .. (name:gsub("%W", "")), ts = Now(), kind = "OPEN", who = name,
            delta = math.floor(tonumber(backup[name]) or 0), by = ns.CleanName(ns.GetPlayerFullName()),
            item = "", reason = "Opening balance",
        }
        if not Index()[e.id] then
            Insert(e)
            SendEntry(e, true)
        end
    end
    ns.RecomputeDKP()
    ns.AddEntry("DKP Ledger", string.format("DKP ledger started with %d opening balances.", #names), true, false)
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.bookFrame.RefreshPages then ns.bookFrame:RefreshPages() end
    return true
end

StaticPopupDialogs["REDBOOK_DKP_LEDGER_START"] = {
    text = "Start the DKP ledger? The current balances of %s members (%s DKP in total) become opening entries visible to the whole guild. Do this once, from the officer whose balances are correct.",
    button1 = "Start Ledger", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function() ns.StartDKPLedger() end,
}

function ns.ConfirmStartDKPLedger()
    local count, total = 0, 0
    for name, bal in pairs(RedBookDB.dkp or {}) do
        if math.floor(tonumber(bal) or 0) ~= 0 then
            count = count + 1
            total = total + math.floor(tonumber(bal) or 0)
        end
    end
    StaticPopup_Show("REDBOOK_DKP_LEDGER_START", tostring(count), tostring(total))
end

-- ---------------------------------------------------------------------------
-- Startup and slash command
-- ---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
local requested = false
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        ns.InitDB()
        if ns.DKPLedgerActive() then ns.RecomputeDKP() end
    elseif event == "PLAYER_ENTERING_WORLD" and not requested then
        requested = true
        if C_Timer and C_Timer.After then
            C_Timer.After(6, function() ns.RequestDKPLedger(false) end)
            C_Timer.After(40, function() ns.RequestDKPLedger(false) end)
        end
    end
end)

SLASH_REDBOOKDKP1 = "/rbdkp"
SlashCmdList["REDBOOKDKP"] = function(msg)
    msg = strtrim(tostring(msg or "")):lower()
    if msg == "resync" then
        ns.RequestDKPLedger(true)
        print("|cffe5b84b[The Red Book]|r Asked online officers for the full DKP ledger.")
        return
    end
    local L = GetLedger()
    print(string.format("|cffe5b84b[The Red Book]|r DKP ledger: %s, %d entries, checksum %d, master looter: %s.",
        #L > 0 and "active" or "not started", #L, ns.DKPLedgerChecksum(), MasterLooterName() or "none"))
end
