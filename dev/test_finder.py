import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = {}, SYNC_PREFIX = "RB" }
sent = {}
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB() RedBookDB = rawget(_G, "RedBookDB") or {} end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
time = os.time
function strsplit(delim, s, limit)
    local out, pos = {}, 1
    while true do
        if limit and #out == limit - 1 then out[#out + 1] = s:sub(pos); break end
        local i = s:find(delim, pos, true)
        if not i then out[#out + 1] = s:sub(pos); break end
        out[#out + 1] = s:sub(pos, i - 1); pos = i + 1
    end
    return unpack(out)
end
me = "Neos Trinity"
function ns.GetPlayerFullName() return me end
function print(...) log = (log or "") .. table.concat({...}, " ") .. "\n" end
invited = {}
function InviteUnit(n) invited[#invited+1] = n end
local W = {}
W.__index = function(t, k) return function(self) return self end end
function CreateFrame() return setmetatable({}, W) end
''')
src = open(os.path.join(D, "RedBook_Troops.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Troops")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
ns.InitDB()
local function listings() local n = 0; for _ in pairs(RedBookDB.finderListings or {}) do n = n + 1 end; return n end
-- posting: validation, payload size, replaces my previous listing
local ok, err = ns.PostFinderListing("DUNGEON", "LFM", {}, "  ", "x"); assert(ok == false)
ok = ns.PostFinderListing("DUNGEON", "LFM", { "Tank", "Healer" }, string.rep("A", 80) .. "|x", string.rep("n", 300))
assert(ok and listings() == 1)
assert(#sent[1] < 255, #sent[1])
local first = next(RedBookDB.finderListings)
local l = RedBookDB.finderListings[first]
assert(#l.activity == 40 and #l.note == 100 and l.roles == "Tank/Healer" and not l.activity:find("|"))
ok = ns.PostFinderListing("RAID", "LFG", { "DPS" }, "MC", "")
assert(ok and listings() == 1 and sent[#sent - 1] == "FIND_CLOSE|" .. first, "old listing closed and replaced")
-- sync: leader is the sender; spoofing and stale posts are rejected
local now = os.time()
local post = "FIND_POST|bob-1|DUNGEON|LFM|Tank|" .. now .. "|Stockade|come along"
ns.OnFinderSync(post, "Bob-Realm")
assert(RedBookDB.finderListings["bob-1"].leader == "Bob" and listings() == 2)
ns.OnFinderSync("FIND_POST|bob-1|RAID|LFM||" .. now .. "|Hijack|", "Mallory-Realm")
assert(RedBookDB.finderListings["bob-1"].activity == "Stockade", "other sender cannot overwrite")
ns.OnFinderSync("FIND_POST|bob-2|DUNGEON|LFM||" .. now .. "|Second|", "Bob-Realm")
assert(RedBookDB.finderListings["bob-1"] == nil and RedBookDB.finderListings["bob-2"], "one listing per leader")
ns.OnFinderSync("FIND_POST|old-1|DUNGEON|LFM||" .. (now - 4000) .. "|Stale|", "Cy-Realm")
assert(RedBookDB.finderListings["old-1"] == nil, "stale ignored")
ns.OnFinderSync("FIND_POST|fut-1|BOGUS|LFG||" .. (now + 99999) .. "|Future|", "Di-Realm")
local fut = RedBookDB.finderListings["fut-1"]
assert(fut and fut.time <= os.time() and fut.kind == "FUN" and fut.mode == "LFG")
-- requests reach only the listing's leader
local mine = next(RedBookDB.finderListings, nil)
for id, v in pairs(RedBookDB.finderListings) do if v.leader == me then mine = id end end
ns.OnFinderSync("FIND_REQ|" .. mine, "Eve-Realm")
assert(RedBookDB.finderListings[mine].requests.Eve and log:find("Eve would like to join"))
ns.OnFinderSync("FIND_REQ|bob-2", "Eve-Realm")
assert(next(RedBookDB.finderListings["bob-2"].requests) == nil, "not my listing")
-- requesting someone else's listing sends FIND_REQ once; own listing cannot be requested
ns.RequestFinderInvite("bob-2"); assert(sent[#sent] == "FIND_REQ|bob-2" and ns.finderRequested["bob-2"])
local before = #sent; ns.RequestFinderInvite(mine); assert(#sent == before)
-- leader responds: accept only acks (the invite is sent by the secure Accept button), decline acks too
ns.RespondFinderRequest(mine, "Eve", true)
assert(#invited == 0 and sent[#sent] == "FIND_ACK|" .. mine .. "|Eve|ACCEPT")
assert(RedBookDB.finderListings[mine].requests.Eve == nil)
ns.OnFinderSync("FIND_REQ|" .. mine, "Gus-Realm")
ns.RespondFinderRequest(mine, "Gus", false)
assert(#invited == 0 and sent[#sent]:find("DECLINE"))
-- acks: only the leader may send, and only to the requester
log = ""
ns.OnFinderSync("FIND_ACK|bob-2|" .. me .. "|ACCEPT", "Mallory-Realm"); assert(log == "")
ns.OnFinderSync("FIND_ACK|bob-2|" .. me .. "|ACCEPT", "Bob-Realm"); assert(log:find("Bob invited you"))
assert(ns.finderRequested["bob-2"] == nil)
-- close: only the leader
ns.OnFinderSync("FIND_CLOSE|bob-2", "Mallory-Realm"); assert(RedBookDB.finderListings["bob-2"])
ns.OnFinderSync("FIND_CLOSE|bob-2", "Bob-Realm"); assert(RedBookDB.finderListings["bob-2"] == nil)
-- bump and close own listing
ns.BumpFinderListing(mine); assert(sent[#sent]:find("^FIND_POST|" .. mine:gsub("%-", "%%-")))
ns.CloseFinderListing(mine); assert(RedBookDB.finderListings[mine] == nil and sent[#sent] == "FIND_CLOSE|" .. mine)
print("FINDER OK")
''')
print(lua.eval("log"))
