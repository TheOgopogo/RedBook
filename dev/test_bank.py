import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = { border = {r=0,g=0,b=0}, gold = {r=1,g=1,b=1} }, SYNC_PREFIX = "RB" }
sent = {}
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB() RedBookDB = RedBookDB or {} end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
date = os.date; time = os.time
function IsInGuild() return true end
function GetNumGuildMembers() return 0 end
officers = { Neos = true }
function ns.IsOfficerName(n) return officers[ns.CleanName(n)] or false end
function ns.IsDKPOfficer() return true end
me = "Pat"
function ns.GetPlayerFullName() return me end
StaticPopupDialogs = {}; SlashCmdList = {}
function print(...) log = (log or "") .. table.concat({...}, " ") .. "\n" end
''')
src = open(os.path.join(D, "RedBook_Bank.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Bank")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
ns.InitDB()
-- real, empty
local snap, sample = ns.GetBankSnapshot()
assert(not sample and #snap.items == 0)
-- sample on/off
SlashCmdList.REDBOOKBANK("sample")
snap, sample = ns.GetBankSnapshot()
assert(sample and #snap.items == 34 and snap.gold == 1534200 and #ns.GetBankLog() == 5)
assert(#RedBookDB.bankSnapshot.items == 0, "real snapshot untouched")
assert(ns.FormatBankMoney(1534200):find("153") and ns.FormatBankMoney(1534200):find("42"))
SlashCmdList.REDBOOKBANK("sample")
assert(not select(2, ns.GetBankSnapshot()))
-- requests: dedupe by id, officer-only status, notify requester
ns.OnBankSync("BANK_REQ", "Pat-R", "Potion", "5", "Pat", "id-1")
ns.OnBankSync("BANK_REQ", "Pat-R", "Potion", "5", "Pat", "id-1")
assert(#RedBookDB.bankRequests == 1)
ns.OnBankSync("BANK_REQS", "Mallory-R", "id-1", "Approved")
assert(RedBookDB.bankRequests[1].status == nil, "non-officer status ignored")
ns.OnBankSync("BANK_REQS", "Neos-R", "id-1", "Approved")
assert(RedBookDB.bankRequests[1].status == "Approved")
assert(log:find("was approved"), log)
ns.OnBankSync("BANK_REQS", "Neos-R", "id-1", "Bogus")
assert(RedBookDB.bankRequests[1].status == "Approved")
print("BANK OK")
''')
print(lua.eval("log"))
