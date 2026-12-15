import os
from lupa.lua51 import LuaRuntime

# Guild leaderboards: reading the character's statistics, sending them in numbered pieces, taking a guildmate's set only when it is
# whole, newer and sane, and ranking it.
D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = {}
function ns.CleanName(r) local s = tostring(r or ""); return (s:match("^([^%-]+)") or s) end
function ns.GetPlayerFullName() return "Neos Trinity" end
sent = {}
function ns.QueueGuildSync(m) sent[#sent + 1] = m; return true end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function IsInGuild() return true end
function GetGuildInfo() return "Social Justice" end
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
SECRET = {}
function issecretvalue(v) return v == SECRET end
now = 1000
function GetTime() return now end
function time() return 5000000 end
timers = {}
C_Timer = { After = function(s, fn) timers[#timers + 1] = { s, fn } end }
function runTimers() local t = timers; timers = {}; for _, x in ipairs(t) do x[2]() end end

-- the game's Statistics page: categories 10 (Kills, parent -1) and 20 (Quests, parent -1), 30 (Child of 10)
local cats = {
    [10] = { name = "Kills", parent = -1, rows = { { 5, false, 101 }, { 7, false, 102 }, { 0, false, 103 }, { 9, true, 104 } } },
    [20] = { name = "Quests", parent = -1, rows = { { 284, false, 201 }, { "55", false, 202 } } },
    [30] = { name = "Creatures", parent = 10, rows = { { 12, false, 301 } } },
}
statNames = { [101] = "Creatures killed", [102] = "Players killed", [103] = "Never", [201] = "Quests completed", [202] = "Total deaths",
    [301] = "Raid bosses killed" }
function GetStatisticsCategoryList() return { 10, 20, 30 } end
function GetCategoryInfo(id) return cats[id].name, cats[id].parent end
function GetCategoryNumAchievements(id) return #cats[id].rows end
function GetStatistic(id, i) local r = cats[id].rows[i]; return r[1], r[2], r[3] end
function GetAchievementInfo(id) return id, statNames[id] end
''')
src = open(os.path.join(D, "RedBook_Leaderboard.lua"), "rb").read().decode("latin-1")
assert all(ord(c) < 128 for c in src), "ASCII only"
chunk = lua.eval("loadstring")(src, "Leaderboard")
assert not isinstance(chunk, tuple), chunk
lua.execute("RedBookDB = {}")
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
local L = ns.Lead

-- strsplit("|", msg, 5)
local function split5(msg)
    local t, rest = {}, msg
    for i = 1, 4 do
        local a, b = rest:find("|", 1, true)
        if not a then t[#t + 1] = rest; rest = nil; break end
        t[#t + 1] = rest:sub(1, a - 1); rest = rest:sub(b + 1)
    end
    if rest then t[#t + 1] = rest end
    return unpack(t)
end
local function feed(msg, sender, dist)
    local kind, p1, p2, p3, p4 = split5(msg)
    return ns.OnLeaderSync(kind, sender, dist or "GUILD", p1, p2, p3, p4)
end

-- reading: zero and skip rows are left out, a numeric string counts, categories are all walked
local values, count = L.ReadOwn()
assert(count == 5 and values[101] == 5 and values[102] == 7 and values[201] == 284 and values[202] == 55 and values[301] == 12, "read")
assert(values[103] == nil and values[104] == nil, "zero and skip rows have no number")
GetStatistic = (function(orig) return function(id, i) if id == 20 and i == 1 then return SECRET, false, 201 end return orig(id, i) end end)(GetStatistic)
assert(L.ReadOwn() == nil, "a secret value voids the whole read: a set missing one number would read as a drop")
GetStatistic = (function() local c = { [10] = { { 5, false, 101 }, { 7, false, 102 }, { 0, false, 103 }, { 9, true, 104 } }, [20] = { { 284, false, 201 }, { "55", false, 202 } }, [30] = { { 12, false, 301 } } }
    return function(id, i) local r = c[id][i]; return r[1], r[2], r[3] end end)()

-- own set: stored once, unchanged read changes nothing, an empty read over a full set is ignored
assert(L.RefreshOwn() == true and L.Store()["Neos Trinity"].v[201] == 284)
local stamp = L.Store()["Neos Trinity"].t
assert(L.RefreshOwn() == false and L.Store()["Neos Trinity"].t == stamp, "same numbers keep their stamp")
local realCount = GetCategoryNumAchievements
GetCategoryNumAchievements = function() return 0 end
assert(L.RefreshOwn() == false and L.Store()["Neos Trinity"].v[201] == 284, "an early empty read does not wipe the set")
GetCategoryNumAchievements = realCount

-- sending: numbered pieces that each fit one message
local big = {}
for i = 1, 300 do big[1000 + i] = 100000 + i end
local chunks = L.Encode(big)
assert(#chunks > 5)
for _, c in ipairs(chunks) do assert(#c <= L.CHUNK, "piece too long: " .. #c) end
sent = {}
assert(L.SendOwn())
assert(#sent == 1 and sent[1]:match("^LB_SET|%d+|1|1|"), sent[1])
assert(#("REDBOOK_SYNC") + #sent[1] <= 255)
L.own.v = big; sent = {}
assert(L.SendOwn() and #sent == #chunks)
for _, m in ipairs(sent) do assert(#("REDBOOK_SYNC") + #m <= 255, "message too long: " .. #m) end
L.own = nil; L.RefreshOwn()   -- put the real set back
L.Store()["Neos Trinity"] = { t = stamp, v = { [201] = 284, [101] = 5 } }; L.own = L.Store()["Neos Trinity"]

-- receiving a whole set, pieces out of order and duplicated
local function setMessages(vals, t)
    local out = {}
    local ch = L.Encode(vals)
    for i, body in ipairs(ch) do out[#out + 1] = string.format("LB_SET|%d|%d|%d|%s", t, i, #ch, body) end
    return out
end
local freda = {}
for i = 1, 60 do freda[2000 + i] = 10 * i end
freda[201] = 235; freda[202] = 27
local msgs = setMessages(freda, 6000000)
assert(#msgs >= 3)
for i = #msgs, 2, -1 do feed(msgs[i], "Freda Nobelle-Realm") end
assert(L.Store()["Freda Nobelle"] == nil, "incomplete: nothing kept")
feed(msgs[2], "Freda Nobelle-Realm")   -- a repeat does not count twice
feed(msgs[1], "Freda Nobelle-Realm")
assert(L.Store()["Freda Nobelle"] and L.Store()["Freda Nobelle"].v[201] == 235 and L.Store()["Freda Nobelle"].t == 6000000, "complete set kept")

-- ignored: not the guild channel, from myself, an older set, too soon after the last
local before = L.version
assert(feed(msgs[1], "Someone", "WHISPER") == nil and L.Store()["Someone"] == nil)
feed(setMessages({ [201] = 1 }, 6000001)[1], "Neos Trinity")
assert(L.Store()["Neos Trinity"].v[201] == 284, "never takes a set from myself")
now = now + 5
feed(setMessages({ [201] = 999 }, 5999999)[1], "Freda Nobelle")
assert(L.Store()["Freda Nobelle"].v[201] == 235, "an older set does not replace a newer one")
feed(setMessages({ [201] = 240 }, 6000100)[1], "Freda Nobelle")
assert(L.Store()["Freda Nobelle"].v[201] == 235, "a second complete set within the gap is dropped")
now = now + 60
feed(setMessages({ [201] = 240 }, 6000100)[1], "Freda Nobelle")
assert(L.Store()["Freda Nobelle"].v[201] == 240, "a newer set later is taken")

-- bad data: malformed ids, zero, huge, negative, a part past the total, too many pieces
feed("LB_SET|7000000|1|1|201:100,abc:5,0:5,202:0,203:-4,204:99999999999999999999,205:7,-3:4,206:3.5", "Uber Storm")
local u = L.Store()["Uber Storm"]
assert(u and u.v[201] == 100 and u.v[205] == 7 and u.v[202] == nil and u.v[203] == nil and u.v[204] == nil and u.v[206] == nil, "only clean pairs survive")
assert(not feed("LB_SET|7000001|3|2|201:1", "Pat Bad") and not feed("LB_SET|7000001|1|41|201:1", "Pat Bad") and not feed("LB_SET|x|1|1|201:1", "Pat Bad"))
assert(L.Store()["Pat Bad"] == nil)

-- boards: highest first, equal numbers in name order, one row per character, mine marked
L.Store()["Annice Brightmantle"] = { t = 1, v = { [201] = 43 } }
L.Store()["Aaron Tie"] = { t = 1, v = { [201] = 43 } }
local board = L.Board(201)
assert(board[1].name == "Neos Trinity" and board[1].isMe and board[2].name == "Freda Nobelle" and board[2].value == 240, "order")
assert(board[#board].name == "Annice Brightmantle" and board[#board - 1].name == "Aaron Tie", "ties by name")
assert(#L.Board(999) == 0, "nobody with a number: no rows, never zeros")

-- sharing off: the guild is told, others drop the row, a newer set brings it back
feed("LB_OFF|6000200", "Freda Nobelle")
assert(L.Store()["Freda Nobelle"].off and L.Board(201)[1].name ~= "Freda Nobelle")
assert(not L.Available()[2001] and L.Sharers() >= 2)
now = now + 60
feed(setMessages({ [201] = 250 }, 6000300)[1], "Freda Nobelle")
assert(L.Board(201)[2].name == "Freda Nobelle" and L.Board(201)[2].value == 250, "sharing again")
sent = {}
L.SetSharing(false)
assert(sent[1]:match("^LB_OFF|%d+$") and not L.Sharing())
sent = {}
assert(L.SendOwn() == false, "nothing is sent while sharing is off")
L.SetSharing(true)
assert(L.Sharing() and #sent >= 1 and sent[#sent]:match("^LB_SET|"), "switching it on sends the set again")

-- asking: one reply after a pause, not more than once in a while
sent = {}; timers = {}; now = now + 200
assert(L.OnAsk() == true and L.OnAsk() == false and #sent == 0, "the reply waits")
runTimers()
assert(#sent >= 1, "then it is sent")
assert(L.OnAsk() == false, "not again within two minutes")

-- names, categories, search, defaults, formatting
assert(L.StatName(201) == "Quests completed" and L.StatName(99999) == "Statistic 99999")
local tree = L.Tree()
assert(tree.byStat[101].name == "Kills" and tree.byStat[301].name == "Creatures" and #tree.children[-1] == 2 and tree.children[10][1].id == 30)
L.Store()["Freda Nobelle"].v[101] = 9
local found = L.Search("killed")
local by = {}
for _, f in ipairs(found) do by[f.id] = f end
assert(by[101] and by[101].name == "Creatures killed" and by[101].category == "Kills" and by[101].count >= 1 and by[301].category == "Creatures", "search names and categories")
assert(#found == 3 and found[1].name <= found[2].name and found[2].name <= found[3].name, "by name")
assert(#L.Search("") >= 2 and #L.Search("", 1) == 1)
assert(L.BoardStat(1) == 201, "default: quests completed")
statNames[401] = "Average quests completed per day"; L.names[401] = nil
L.Store()["Freda Nobelle"].v[401] = 130; L.Store()["Uber Storm"].v[401] = 120; L.Store()["Aaron Tie"].v[401] = 110; L.Changed()
assert(L.BoardStat(1) == 201, "an exact name beats a longer name that merely contains it, even when more people have it")
L.Store()["Freda Nobelle"].v[202] = 27; L.Changed()
assert(L.BoardStat(2) == 202, "default: deaths")
L.SetBoardStat(2, 101); assert(L.BoardStat(2) == 101 and not L.SetBoardStat(2, -1) and not L.SetBoardStat(2, "x"))
statNames[301] = "Total gold acquired"; L.names[301] = nil
assert(L.Format(301, 1234567890) == "123,456g", L.Format(301, 1234567890))
assert(L.Format(201, 1234567) == "1,234,567" and L.Format(201, 12) == "12")
print("LEADERBOARD OK")
''')
