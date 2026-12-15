import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
src = open(os.path.join(D, "RedBook_Ledger.lua"), "rb").read().decode("latin-1")

SETUP = r'''
ns = { SYNC_PREFIX = "RB" }
sent = {}
chron = {}
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB()
  RedBookDB = RedBookDB or {}
  RedBookDB.dkp = RedBookDB.dkp or {}
  RedBookDB.dkpStats = RedBookDB.dkpStats or {}
  RedBookDB.alts = RedBookDB.alts or {}
  RedBookDB.dkpRules = RedBookDB.dkpRules or { bidCap = 50, fixedItemCost = 25 }
  RedBookDB.dkpAuditLog = RedBookDB.dkpAuditLog or {}
end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function ns.GetMainOf(name)
  for main, list in pairs(RedBookDB.alts or {}) do for _, a in ipairs(list) do if a == name then return main end end end
end
function ns.AddEntry(kind, text, a, b, who, extra) chron[#chron+1] = text end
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
function IsInGuild() return true end
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
StaticPopupDialogs = {}; SlashCmdList = {}
function print() end
officers = {}
function ns.IsOfficerName(n) return officers[ns.CleanName(n)] or false end
function ns.IsDKPOfficer() return officers[me] or false end
function ns.GetPlayerFullName() return me end
mlName = nil
function GetLootMethod() if mlName then return "master", 0, 0 end return "group" end
function IsInRaid() return false end
function UnitName(u) if u == "player" then return mlName end end
'''

def make(me, officers):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(SETUP)
    lua.execute('me = "%s"' % me)
    for o in officers:
        lua.execute('officers["%s"] = true' % o)
    chunk = lua.eval("loadstring")(src, "Ledger")
    assert not isinstance(chunk, tuple), chunk
    lua.eval("function(c) c('Ledger', ns) end")(chunk)
    return lua

off = make("Neos", ["Neos"])
mem = make("Pat", ["Neos"])
ml = make("Mal", ["Neos"])

def drain(src_rt, dst_rt, sender):
    msgs = [src_rt.eval("sent")[i] for i in range(1, len(src_rt.eval("sent")) + 1)]
    src_rt.execute("sent = {}")
    f = dst_rt.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")
    for m in msgs:
        f(m, sender)
    # flush debounce (no C_Timer stub -> runs immediately)
    return msgs

def bal(rt, name):
    return rt.eval('RedBookDB.dkp["%s"]' % name)

# legacy state on the officer
off.execute('RedBookDB = { dkp = { A = 100, B = 50, Alt1 = 10 }, dkpStats = {}, alts = { A = { "Alt1" } } }')
off.execute('ns.InitDB()')
# refused before ledger start
off.execute('ns.AdjustDKP("B", 5, "x", true, false)')
assert off.eval('#(RedBookDB.dkpLedger or {})') == 0, "adjust must be refused before start"
assert off.eval('ns.StartDKPLedger()') is True
assert bal(off, "A") == 110 and bal(off, "Alt1") == 110 and bal(off, "B") == 50, "pooled alts"
assert off.eval('RedBookDB.dkpLegacyBackup.dkp.A') == 100

# member receives everything from the officer
mem.execute('RedBookDB = { dkp = { A = 999 }, dkpStats = {}, alts = { A = { "Alt1" } } }')
mem.execute('ns.InitDB()')
msgs = drain(off, mem, "Neos-Realm")
assert bal(mem, "A") == 110 and bal(mem, "B") == 50, (bal(mem, "A"), bal(mem, "B"))
assert off.eval("ns.DKPLedgerChecksum()") == mem.eval("ns.DKPLedgerChecksum()")

# duplicate replay is ignored
f = mem.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")
for m in msgs: f(m, "Neos-Realm")
assert mem.eval("#RedBookDB.dkpLedger") == off.eval("#RedBookDB.dkpLedger")

# officer actions
off.execute('ns.AdjustDKP("B", 20, "Raid bonus", true, true)')
off.execute('ns.AdjustDKP("B", -500, "Won Sword", true, false, "|cffa335ee|Hitem:1:::|h[Sword]|h|r")')  # too expensive
assert bal(off, "B") == 70, bal(off, "B")
off.execute('ns.AdjustDKP("B", -30, "Won Sword", true, false, "|cffa335ee|Hitem:1:::|h[Sword]|h|r")')
assert bal(off, "B") == 40
drain(off, mem, "Neos-Realm")
assert bal(mem, "B") == 40
view = off.eval("ns.GetDKPAuditView()")
wins = [view[i] for i in range(1, len(view) + 1) if view[i]["kind"] == "WIN"]
assert len(wins) == 1 and "Sword" in wins[0]["itemLink"] and wins[0]["delta"] == -30

# member cannot author, cannot forge
mem.execute('ns.AdjustDKP("Pat", 500, "cheat", true, false)')
assert bal(mem, "Pat") is None
forged = "DKPL|1|zz-1|%d|ADJUST|Pat|500|Pat||cheat" % 1797000000
off.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")(forged, "Pat-Realm")
assert bal(off, "Pat") is None, "non-officer ADJUST must be rejected"
# non-officer cannot relay someone else's entry as officer
forged2 = "DKPL|0|zz-2|%d|ADJUST|Pat|500|Neos||cheat" % 1797000001
off.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")(forged2, "Pat-Realm")
assert bal(off, "Pat") is None

# master looter (non-officer) wins: allowed only when they are the ML, spend only, within cap
ml.execute('RedBookDB = { dkp = {}, dkpStats = {}, alts = {} }; ns.InitDB()')
ml.execute('mlName = "Mal"')
win = "DKPL|1|ml-1|%d|WIN|B|-20|Mal|~cffa335ee~Hitem:1:::~h[Axe]~h~r|Won Axe" % 1797000002
off.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")(win, "Mal-Realm")
assert bal(off, "B") == 40, "ml win rejected when officer client does not see Mal as master looter"
off.execute('mlName = "Mal"')
off.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")(win, "Mal-Realm")
assert bal(off, "B") == 20, bal(off, "B")
bad_pos = "DKPL|1|ml-2|%d|WIN|B|50|Mal||x" % 1797000003
off.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")(bad_pos, "Mal-Realm")
assert bal(off, "B") == 20, "ML may not grant DKP"
bad_big = "DKPL|1|ml-3|%d|WIN|B|-9999|Mal||x" % 1797000004
off.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")(bad_big, "Mal-Realm")
assert bal(off, "B") == 20, "ML over cap rejected"
bad_kind = "DKPL|1|ml-4|%d|ADJUST|B|-5|Mal||x" % 1797000005
off.eval("function(m, s) ns.OnDKPLedgerSync(m, s) end")(bad_kind, "Mal-Realm")
assert bal(off, "B") == 20, "ML may not adjust"
off.execute('mlName = nil')

print("balances A/B:", bal(off, "A"), bal(off, "B"), "entries:", off.eval("#RedBookDB.dkpLedger"))

# --- round 3: attendance award and undo ---
off.execute('RedBookDB.alts = { A = { "Alt1" } }; ns.RecomputeDKP()')
ev = 'ev = { id = "ev-1", title = "Karazhan", attended = { A = true, Alt1 = true, B = true, Walkin = true }, attendanceAt = 1 }'
off.execute(ev)
before_A = bal(off, "A")
assert off.eval('ns.AwardEventAttendance(ev, 10)') == 3, "A+Alt1 pooled count once; B; Walkin"
assert bal(off, "A") == before_A + 10 and bal(off, "Alt1") == before_A + 10 and bal(off, "Walkin") == 10
assert off.eval('ns.AwardEventAttendance(ev, 10)') == 0, "second award is a no-op"
assert bal(off, "A") == before_A + 10
mem.execute('ns.AwardEventAttendance(ev, 10)')
drain(off, mem, "Neos-Realm")
assert bal(mem, "Walkin") == 10
assert off.eval('RedBookDB.dkpStats.A.raids') >= 1
# undo
view = off.eval("ns.GetDKPAuditView()")
walk = [view[i] for i in range(1, len(view) + 1) if view[i]["targetPlayer"] == "Walkin"][0]
assert off.eval('ns.ReverseDKPEntry("%s")' % walk["id"]) is True
assert bal(off, "Walkin") == 0
assert off.eval('ns.ReverseDKPEntry("%s")' % walk["id"]) is False, "only once"
assert off.eval('RedBookDB.dkpStats.Walkin.earned') == 0
drain(off, mem, "Neos-Realm")
assert bal(mem, "Walkin") == 0
mem.execute('assert(not ns.ReverseDKPEntry("%s"))' % walk["id"])
# undo a spend restores balance and spent
off.execute('RedBookDB.dkp.B = RedBookDB.dkp.B')
b0 = bal(off, "B")
off.execute('ns.AdjustDKP("B", -5, "Won Gem", true, false, "|cff0070dd|Hitem:5:::|h[Gem]|h|r")')
view = off.eval("ns.GetDKPAuditView()")
gem = [view[i] for i in range(1, len(view) + 1) if "Gem" in view[i]["reason"]][0]
spent0 = off.eval('RedBookDB.dkpStats.B.spent')
assert off.eval('ns.ReverseDKPEntry("%s")' % gem["id"]) is True
assert bal(off, "B") == b0 and off.eval('RedBookDB.dkpStats.B.spent') == spent0 - 5
print("ROUND3 OK")
print("ALL OK")

