import os
from lupa.lua51 import LuaRuntime

D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = { Palette = { border = {r=0,g=0,b=0}, gold = {r=1,g=1,b=1}, card = {r=0,g=0,b=0} }, SYNC_PREFIX = "RB" }
sent = {}
function ns.QueueGuildSync(p) sent[#sent+1] = p end
function ns.InitDB() RedBookDB = rawget(_G, "RedBookDB") or {}; RedBookDB.rules = RedBookDB.rules or {} end
function ns.CleanName(r) local s = tostring(r or ""); s = s:match("^([^%-]+)") or s; return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
date = os.date; time = os.time
function ns.GetPlayerFullName() return "Neos" end
imOfficer = true
function ns.IsOfficer() return imOfficer end
officers = { Neos = true }
function ns.IsOfficerName(n) return officers[ns.CleanName(n)] or false end
forms = {}
function ns.RegisterForm(k, spec) forms[k] = spec end
StaticPopupDialogs = {}
SlashCmdList = {}
local W = {}
W.__index = function(t, k) return function(self) return self end end
function CreateFrame() return setmetatable({}, W) end
setmetatable(_G, { __index = function(t, k) return function() return setmetatable({}, W) end end })
''')
src = open(os.path.join(D, "RedBook_Guild.lua"), "rb").read().decode("latin-1")
chunk = lua.eval("loadstring")(src, "Guild")
assert not isinstance(chunk, tuple), chunk
lua.eval("function(c) c('RedBook', ns) end")(chunk)
lua.execute(r'''
ns.InitDB()
-- defaults fit one addon message when edited and synced
local function maxlen(s) return #s end
assert(ns.SaveGuildRule("1. Be Kind & Respectful", string.rep("T", 40), string.rep("x", 150)))
assert(#sent[1] < 255, #sent[1])
-- first edit customises: all six defaults are now stored, edited rule changed in place
assert(RedBookDB.rulesCustomized and #RedBookDB.rules == 6)
assert(RedBookDB.rules[2].title == string.rep("T", 40) and RedBookDB.rules[1].title == "Welcome to Social Justice")
-- over-length input is trimmed, '|' and newlines are neutralised
assert(ns.SaveGuildRule(nil, "A|B\nC", string.rep("y", 400)))
local last = RedBookDB.rules[7]
assert(last.title == "A B C" and #last.text == 150, last.title)
assert(#sent[2] < 255)
-- duplicate title refused, empty refused
local ok, err = ns.SaveGuildRule(nil, "A B C", "again"); assert(ok == false and err:find("already"))
ok, err = ns.SaveGuildRule(nil, "", "text"); assert(ok == false)
-- rename in place keeps position and sends the old title
assert(ns.SaveGuildRule("A B C", "Renamed", "new text"))
assert(RedBookDB.rules[7].title == "Renamed" and sent[#sent]:find("|A B C|$"), sent[#sent])
-- non-officers cannot change anything
imOfficer = false
ok = ns.SaveGuildRule(nil, "Nope", "no"); assert(ok == false)
assert(ns.DeleteGuildRule("Renamed") == false and #RedBookDB.rules == 7)
imOfficer = true
-- delete the lot: stays empty instead of bringing the defaults back
for i = #RedBookDB.rules, 1, -1 do ns.DeleteGuildRule(RedBookDB.rules[i].title) end
assert(#RedBookDB.rules == 0 and RedBookDB.rulesCustomized)
-- reset returns to live defaults
assert(ns.ResetGuildRules() and not RedBookDB.rulesCustomized and #RedBookDB.rules == 0)
assert(sent[#sent] == "RULE_RESET|||")
-- sync: officer edit accepted (rename in place), non-officer ignored
ns.OnGuildRuleSync("Neos-R", "RULE_SET", "Be Nice", "Always", "")
assert(RedBookDB.rules[7] and RedBookDB.rules[7].title == "Be Nice")
ns.OnGuildRuleSync("Neos-R", "RULE_SET", "Be Nicer", "Always!", "Be Nice")
assert(RedBookDB.rules[7].title == "Be Nicer" and #RedBookDB.rules == 7)
ns.OnGuildRuleSync("Mallory-R", "RULE_SET", "Hacked", "x", "")
assert(#RedBookDB.rules == 7)
ns.OnGuildRuleSync("Neos-R", "RULE_DELETE", "Be Nicer")
assert(#RedBookDB.rules == 6)
ns.OnGuildRuleSync("Neos-R", "RULE_RESET")
assert(#RedBookDB.rules == 0 and not RedBookDB.rulesCustomized)
-- form spec is registered and prefills from the rule being edited
local spec = forms.RULE_EDIT
assert(spec and spec.title(nil, nil) == "Add a rule" and spec.title(nil, {}) == "Edit rule")
assert(spec.fields[1].default(nil, { title = "T", text = "X" }) == "T")
print("RULES OK")
''')
