import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
def load(lua, name):
    src = open(os.path.join(D, name), "rb").read().decode("latin-1")
    chunk = lua.eval("loadstring")(src, name)
    assert not isinstance(chunk, tuple), chunk
    lua.eval("function(c) c('RedBook', ns) end")(chunk)

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { SYNC_PREFIX = "RB", Palette = { border = {r=0,g=0,b=0} } }
sent, chat, said = {}, {}, {}
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB()
  RedBookDB = RedBookDB or {}
  RedBookDB.dkp = RedBookDB.dkp or {}; RedBookDB.dkpStats = RedBookDB.dkpStats or {}; RedBookDB.alts = RedBookDB.alts or {}
  RedBookDB.dkpRules = RedBookDB.dkpRules or { bidCap = 50, fixedItemCost = 25, offSpecPct = 50, pricingMode = "BID_CAP" }
end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function ns.GetMainOf(name) end
function ns.AddEntry() end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(d, s, n)
  local out, pos = {}, 1
  while true do
    if n and #out == n - 1 then out[#out+1] = s:sub(pos); break end
    local i = s:find(d, pos, true)
    if not i then out[#out+1] = s:sub(pos); break end
    out[#out+1] = s:sub(pos, i-1); pos = i + 1
  end
  return unpack(out)
end
date = os.date; time = os.time
function GetServerTime() return os.time() end
function GetTime() return 1000 end
function IsInGuild() return true end
function IsInGroup() return true end
function IsInRaid() return true end
function UnitInRaid(n) return members[n] and 1 or nil end
function UnitInParty() return false end
members = {}
local mt = { __index = function(t, k) return function() return t end end }
function CreateFrame() return setmetatable({}, mt) end
ns.MakeFlatBox = function() return CreateFrame() end
ns.MakeFlatBtn = function() return CreateFrame() end
UIParent = CreateFrame()
StaticPopupDialogs = {}; SlashCmdList = {}
function print(...) log = (log or "") .. table.concat({...}, " ") .. "\n" end
C_ChatInfo = { SendAddonMessage = function(p, m, c) chat[#chat+1] = m end }
C_Timer = { After = function() end }
function SendChatMessage(m) said[#said+1] = m end
officers = { Neos = true }
function ns.IsOfficerName(n) return officers[ns.CleanName(n)] or false end
function ns.IsDKPOfficer() return officers[me] or false end
me = "Neos"
function ns.GetPlayerFullName() return me end
function GetLootMethod() return "group" end
function C_Item_dummy() end
C_Item = { GetItemInfo = function() return "Sword", "l", 4, 0,0,0,0,0, "INVTYPE_WEAPON" end, GetItemIconByID = function() return 1 end }
-- loot window stubs
lootOpen = true
slots = { { link = "|cffa335ee|Hitem:111:::|h[Sword]|h|r" } }
function GetNumLootItems() return #slots end
function GetLootSlotLink(i) return slots[i] and slots[i].link end
cands = { "Alice-Realm", "Bob-Realm", "Neos-Realm" }
function GetMasterLootCandidate(slot, i) return cands[i] end
given = nil
function GiveMasterLoot(slot, idx) given = { slot, idx } end
''')
load(lua, "RedBook_Ledger.lua")
load(lua, "RedBook_Auction.lua")
lua.execute('ns.lootOpen = true')

lua.execute(r'''
RedBookDB = { dkp = { Alice = 100, Bob = 100, Cy = 5 }, dkpStats = {}, alts = {} }
ns.InitDB()
assert(ns.StartDKPLedger())
LINK = "|cffa335ee|Hitem:111:::|h[Sword]|h|r"
members = { Alice = true, Bob = true, Cy = true, Neos = true }
assert(ns.StartAuction(LINK))
assert(ns.activeAuction)
-- second start refused
assert(not ns.StartAuction(LINK))
-- bids (sender = bidder)
ns.OnAuctionSync("BID", "Alice-Realm", "SPOOF", "40", "MAIN")
ns.OnAuctionSync("BID", "Bob-Realm", "x", "40", "MAIN")
ns.OnAuctionSync("BID", "Cy-Realm", "x", "40", "MAIN")       -- not enough dkp
ns.OnAuctionSync("BID", "Mallory-Realm", "x", "40", "MAIN")   -- not in group
ns.OnAuctionSync("BID", "Alice-Realm", "x", "999", "MAIN")    -- over cap/balance, rejected, keeps old
local n = 0; for _ in pairs(ns.activeAuction.bids) do n = n + 1 end
assert(n == 2, n)
assert(ns.activeAuction.bids.Alice.amount == 40)
ns.AwardActiveAuction()
-- tie 30 vs 30 -> price 30 (min(30, 31)); winner random between Alice/Bob; item given
local winner
if ns.GetDKP("Alice") == 60 then winner = "Alice" elseif ns.GetDKP("Bob") == 60 then winner = "Bob" end
assert(winner, "someone paid 30")
assert(ns.GetDKP("Alice") + ns.GetDKP("Bob") == 160)
assert(given ~= nil and given[2] == (winner == "Alice" and 1 or 2), tostring(given and given[2]))
assert(#ns.pendingGives == 0)
assert(ns.activeAuction == nil)
local view = ns.GetDKPAuditView()
local won = view[#view]
assert(won.kind == "WIN" and won.delta == -40 and won.reason:find("roll"), won.reason)

ns.AdjustDKP("Alice", 200, "top up", true, false); ns.AdjustDKP("Bob", 200, "top up", true, false)
ns.activeAuction = nil
assert(ns.StartAuction(LINK))
ns.OnAuctionSync("BID", "Alice-Realm", "x", "50", "MAIN")
ns.OnAuctionSync("BID", "Bob-Realm", "x", "40", "MAIN")
local aBefore, bBefore = ns.GetDKP("Alice"), ns.GetDKP("Bob")
given = nil
ns.AwardActiveAuction()
-- Alice balance may be < 50 now so her 50 bid may have been rejected; compute expectations from balances
assert(aBefore - ns.GetDKP("Alice") == 41, aBefore - ns.GetDKP("Alice")); assert(bBefore == ns.GetDKP("Bob"))
print("alice", aBefore, "bob", bBefore, "alice now", ns.GetDKP("Alice"), "bob now", ns.GetDKP("Bob"))

-- loot window closed -> pending give, auto-run later
ns.lootOpen = false
ns.activeAuction = nil
assert(ns.StartAuction(LINK))
ns.OnAuctionSync("BID", "Bob-Realm", "x", "40", "MAIN")
given = nil
ns.AwardActiveAuction()
assert(given == nil and #ns.pendingGives == 1)
ns.lootOpen = true
ns.RunPendingGives()
assert(given ~= nil and #ns.pendingGives == 0)

-- start broadcast format and auth of incoming starts
local last = chat[#chat]
assert(last:find("^AUCTION_START|Neos|"), last)
ns.OnAuctionSync("AUCTION_START", "Mallory-Realm", "x", "10", "|cffa335ee~Hitem:111:::~h[Sword]~h~r", "BID_CAP^120")
-- Mallory is not officer/ML: no popup path (ShowBidPopup would call stub; check no error)
-- no-bid auction
ns.activeAuction = nil
assert(ns.StartAuction(LINK)); ns.AwardActiveAuction()
assert(ns.activeAuction == nil)
-- non-officer cannot start
me = "Pat"
assert(not ns.StartAuction(LINK))
print("done")
''')
print(lua.eval("log"))
print("ALL OK")


