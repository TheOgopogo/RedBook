from wow_stubs import new_runtime, load_addon_file

lua = new_runtime()
lua.execute(r'''
function ns.CleanName(raw) local s = tostring(raw or ""); return (s:match("^([^%-]+)") or s) end
ns.GetPlayerFullName = function() return "Neos" end
officer = true
ns.IsOfficer = function() return officer end
officers = { Boss = true }
ns.IsOfficerName = function(name) return officers[ns.CleanName(name)] == true end
sent, kudos, said = {}, {}, {}
ns.QueueGuildSync = function(p) sent[#sent + 1] = p; return true end
ns.AddEntry = function(cat, text, a, b, who) kudos[#kudos + 1] = { cat = cat, text = text, who = who } end
function print(...) said[#said + 1] = table.concat({...}, " ") end
function strsplit(sep, str, n)
    local out, pos = {}, 1
    while (not n) or #out < n - 1 do
        local i = str:find(sep, pos, true)
        if not i then break end
        out[#out + 1] = str:sub(pos, i - 1); pos = i + 1
    end
    out[#out + 1] = str:sub(pos)
    return unpack(out)
end
time = os.time; date = os.date
snapshot = { items = {
    { name = "Major Healing Potion", count = 40 }, { name = "Runecloth", count = 200 }, { name = "Arcanite Bar", count = 22 },
    { name = "Heavy Linen Bandage", count = 30 } } }
ns.GetBankSnapshot = function() return snapshot, false end
ns.InitDB()
RedBookDB.entries = {}
RedBookDB.bankRequests = {}
RedBookDB.crafters = { Pat = { Alchemy = { ["Elixir of the Mongoose"] = true } } }
''')
load_addon_file(lua, "RedBook_Giving.lua")
lua.execute(r'''
local G = ns.Giving
local now = time()

-- gifts and the generosity record (anonymous gifts stay anonymous to others)
assert(G.LogGift({ kind = "GOLD", copper = 250000 }))
assert(G.LogGift({ kind = "ITEM", item = "Runecloth", qty = 20, anon = true }))
assert(not G.LogGift({ kind = "GOLD", copper = 0 }), "empty gold refused")
officer = false
local refused, why = G.LogGift({ kind = "ITEM", item = "Ore", donor = "Pat" })
assert(refused == nil and why:find("officers"), "non-officers cannot log for others")
officer = true
assert(G.LogGift({ kind = "ITEM", item = "Ore", donor = "Pat", qty = 3 }).donor == "Pat")
local rows = G.Generosity(0)
assert(rows[1].name == "Neos" and rows[1].gifts == 2 and rows[1].hidden == 1 and rows[1].copper == 250000, rows[1].name)
assert(ns.GenerosityLine("Neos"):find("2 gifts") and ns.GenerosityLine("Nobody") == "No gifts logged yet")
assert(#sent == 3 and sent[1]:find("^GIVE_DON|") and sent[2]:find("|I||20|0||Runecloth", 1, true), "anonymous gifts send no donor name")
assert(G.Setting("nothing", 7) == 7)

-- incoming gifts: self-report ok, claiming someone else's name is not, officers may log for others
sent = {}
ns.OnGivingSync("GIVE_DON|z1|G|Mira|1|100000||", "Mira-Realm")
ns.OnGivingSync("GIVE_DON|z2|G|Pat|1|100000||", "Mira-Realm")
ns.OnGivingSync("GIVE_DON|z3|I|Pat|5|0||Flask", "Boss-Realm")
ns.OnGivingSync("GIVE_DON|z1|G|Mira|1|100000||", "Mira-Realm")
local ids = {}
for _, d in ipairs(RedBookDB.giving.donations) do ids[d.id] = d end
assert(ids.z1 and not ids.z2 and ids.z3 and ids.z3.confirmed and not ids.z1.confirmed, "sync trust")
ns.OnGivingSync("GIVE_DON|z9|I|Neos|1|0||x", "Neos-Realm")
assert(not (function() for _, d in ipairs(RedBookDB.giving.donations) do if d.id == "z9" then return true end end end)(), "own echo ignored")

-- drives
local drive = G.CreateDrive("Repair fund", 1000000)
assert(drive and sent[#sent]:find("^GIVE_DRIVE|") )
G.LogGift({ kind = "GOLD", copper = 400000, drive = drive.id })
assert(G.DriveRaised(drive.id) == 400000)
ns.OnGivingSync("GIVE_DRIVE|dx|50000|0|Bag fund", "Boss-Realm")
ns.OnGivingSync("GIVE_DRIVE|dy|50000|0|Fake fund", "Mira-Realm")
assert(#RedBookDB.giving.drives == 2, "only officers can create drives")
G.SetDriveClosed(drive, true)
assert(drive.closed and sent[#sent]:find("|1|Repair fund"))

-- needs and the matching engine
local older = { id = (now - 9 * 86400) .. "-Pat-1", name = "Pat", item = "Arcanite Bar", qty = 4, urgency = 1 }
RedBookDB.bankRequests = { older }
local mine = G.CreateNeed("Major Healing Potion", 5, 3, "Tanking tonight", false)
assert(mine.urgency == 3 and sent[#sent - 1]:find("BANK_REQ|", 1, true) == 1 and sent[#sent]:find("BANK_REQX|" .. mine.id .. "|3|0|Tanking", 1, true) == 1)
local anon = G.CreateNeed("Runecloth", 20, 1, "", true)
officer = false
assert(G.RequesterLabel(anon) == "Neos (anonymous)" or G.RequesterLabel(anon) == "Neos", "you see your own name")
anon.name = "Ozzy"
assert(G.RequesterLabel(anon) == "A guildmate", "members do not see anonymous names")
officer = true
assert(G.RequesterLabel(anon) == "Ozzy (anonymous)", "officers do")
ns.OnGivingSync("BANK_REQX|" .. older.id .. "|2|0|Leveling smithing", "Pat-Realm")
assert(older.urgency == 2 and older.why == "Leveling smithing")
ns.OnGivingSync("BANK_REQX|" .. older.id .. "|3|0|hijack", "Mira-Realm")
assert(older.urgency == 2, "only the requester or an officer can change it")
ns.OnGivingSync("BANK_REQP|" .. older.id .. "|1", "Mira-Realm")
assert(not older.priority)
ns.OnGivingSync("BANK_REQP|" .. older.id .. "|1", "Boss-Realm")
assert(older.priority)

local score, reasons = G.Score(older, { now = now, joins = {}, received = function() return 0 end })
assert(score == 10 + 18 + 10 + 20 and #reasons == 3, score)   -- waited 9 days, soon, priority
score = G.Score(older, { now = now, joins = { Pat = now - 86400 }, received = function() return 2 end })
assert(score == 10 + 18 + 15 + 10 + 20 - 16, score)
assert(G.Score({ id = "1-a-1", name = "A", stamp = now, urgency = 1 }, { now = now, joins = {}, received = function() return 9 end }) == 0, "never below zero")

local list = G.Suggest()
assert(#list == 3 and list[1].req == older, "highest fair-share score first")
assert(list[2].req == mine and list[2].available == 40 and list[2].stockName == "Major Healing Potion")
local none = G.CreateNeed("Elixir of the Mongoose", 2, 1, "", false)
local found
for _, entry in ipairs(G.Suggest()) do if entry.req == none then found = entry end end
assert(found.available == 0 and found.crafters[1] == "Pat", "no stock: suggests a crafter")

-- hand-out queue
sent = {}
local h = G.QueueHandout({ to = "Pat", item = "Arcanite Bar", qty = 4, req = older.id, why = "x" })
assert(h.status == "QUEUED" and sent[1]:find("GIVE_HAND|" .. h.id .. "|QUEUED|Pat|4|" .. older.id .. "|Arcanite Bar", 1, true) == 1)
assert(select(2, G.QueueHandout({ to = "Pat", item = "Arcanite Bar", req = older.id })):find("already"), "no double queue")
for _, entry in ipairs(G.Suggest()) do assert(entry.req ~= older, "queued needs leave the open list") end
G.WhisperHandout(h)
assert(h.status == "CONTACTED")
G.CompleteHandout(h)
assert(h.status == "DONE" and older.status == "Fulfilled" and sent[#sent]:find("BANK_REQS|" .. older.id .. "|Fulfilled", 1, true) == 1)
assert(G.ReceivedRecently("Pat") == 1)
ns.OnGivingSync("GIVE_HAND|hh1|QUEUED|Neos|2|r1|Flask", "Mira-Realm")
assert(not (function() for _, x in ipairs(RedBookDB.giving.handouts) do if x.id == "hh1" then return true end end end)(), "officers only")
ns.OnGivingSync("GIVE_HAND|hh1|QUEUED|Neos|2|r1|Flask", "Boss-Realm")
assert(said[#said]:find("queued 2x Flask"))
ns.OnGivingSync("GIVE_HAND|hh1|X|Neos|2|r1|Flask", "Boss-Realm")
G.RemoveHandout(h)
assert(sent[#sent]:find("^GIVE_HAND|" .. h.id .. "|X"))

-- thanks give kudos
sent, kudos = {}, {}
local note = G.PostThanks("Pat", "Thanks for the bars")
assert(note and sent[1]:find("^GIVE_THANKS|") and kudos[1].cat == "Kudos" and kudos[1].who == "Pat")
RedBookDB.giveThanksKudos = false
kudos = {}
G.PostThanks("Pat", "again")
assert(#kudos == 0)
ns.OnGivingSync("GIVE_THANKS|tt1|Neos|You rock", "Mira-Realm")
assert(said[#said]:find("Mira thanked you"))

-- welcome packs
RedBookDB.entries = { { cat = "Guild Roster", text = "Sherry joined Social Justice", stamp = now - 86400 },
    { cat = "Guild Roster", text = "Old joined Social Justice", stamp = now - 40 * 86400 } }
local recruits = G.Recruits()
assert(#recruits == 1 and recruits[1].name == "Sherry")
local pack = G.PackFor(14, "MAGE")
assert(pack.title == "Fresh start" and #pack.items == 4 and G.PackFor(60, "WARRIOR").items[3][1] == "Major Healing Potion" and #G.PackFor(60, "WARRIOR").items == 3)
sent = {}
snapshot.items[#snapshot.items + 1] = { name = "Minor Healing Potion", count = 2 }
local queued = G.QueuePack({ name = "Sherry", level = 14, classFile = "MAGE" })
assert(queued == 1 and RedBookDB.giving.handouts[1].qty == 2 and RedBookDB.giving.packed.Sherry, "queues what the stash can cover")
assert(#G.Recruits() == 0)
said = {}
G.OnMemberJoined("Ben")
assert(said[1]:find("Welcome Packs"))
RedBookDB.givePackReminder = false
said = {}
G.OnMemberJoined("Ben")
assert(#said == 0)

-- bank log ingest: identical deposits count twice, rescans do not duplicate
RedBookDB.giving.donations = {}
sent = {}
local log = { { kind = "ITEM", donor = "Mira", item = "Runecloth", qty = 20, stamp = now - 3600 },
    { kind = "ITEM", donor = "Mira", item = "Runecloth", qty = 20, stamp = now - 3700 },
    { kind = "GOLD", donor = "Pat", copper = 50000, qty = 1, stamp = now - 7200 } }
assert(G.IngestBankLog(log) == 3)
assert(G.IngestBankLog(log) == 0, "a rescan adds nothing")
for _, e in ipairs(log) do e.stamp = e.stamp + 1800 end
assert(G.IngestBankLog(log) == 0, "hour rounding drift is tolerated")
assert(#sent == 3)

-- sample mode: separate store, nothing synced or saved
RedBookDB.bankSample = true
sent = {}
local sampleRows = G.Generosity(0)
assert(#sampleRows >= 4 and sampleRows[1].name == "Mira" or sampleRows[1].name == "Pat")
assert(G.LogGift({ kind = "GOLD", copper = 10000 }) and #sent == 0 and #RedBookDB.giving.donations == 3)
assert(#G.Suggest() >= 4 and G.Recruits()[1].name == "Ben")
G.ResetSample()
RedBookDB.bankSample = false
print = nil
''')
import builtins
builtins.print("GIVING OK")
