from wow_stubs import new_runtime, source_slice

lua = new_runtime()
recap = source_slice("RedBook_Core.lua", "local RECAP_ROWS", "-- One-time officer popup")
disc = source_slice("RedBook_Core.lua", "-- True the first time", "function ns.AddEntry(")
lua.execute(r'''
local function Rich(w) w.CreateFontString = function() return Rich(NW()) end; w.CreateTexture = function() return NW() end; return w end
ns.MakeFlatBox = function() return Rich(NW()) end
ns.MakeFlatBtn = function() local b = Rich(NW()); b.txt = NW(); return b end
ns.GetHeaderBannerPath = function() return "x" end
function ns.CleanName(raw) local s = tostring(raw or ""); return (s:match("^([^%-]+)") or s) end
ns.InitDB = function() end
time = os.time
ns.Palette.card = { r = 0, g = 0, b = 0 }
''')
lua.execute(recap + "\n" + disc + "\n" + r'''
local now = os.time()
RedBookDB = { hideZoneDiscoveries = false, entries = {
    { stamp = now - 5000, char = "Neos", cat = "Discover", text = "Discovered Arathi Highlands - Thoradin's Wall" },
    { stamp = now - 4000, char = "Neos", cat = "Discover", text = "Discovered Hillsbrad Foothills - Thoradin's Wall" },
    { stamp = now - 3000, char = "Neos", cat = "Discover", text = "Discovered Arathi Highlands - Thoradin's Wall" },
    { stamp = now - 2000, char = "Sherry", cat = "Boss Kill", text = "Defeated Onyxia" },
    { stamp = now - 1900, char = "Sherry", cat = "Boss Kill", text = "Defeated Onyxia" },
    { stamp = now - 100,  char = "Neos", cat = "Kudos", text = "From Neos: thanks" },
} }
RedBookCharDB = { lastSeenChronicle = now - 99999 }
ns.GetPlayerFullName = function() return "Neos" end

local rows, updates, fromOthers, me = BuildRecapRows(RedBookCharDB.lastSeenChronicle)
assert(me == "Neos")
assert(#rows == 3, #rows)                       -- kudos, boss kill (deduped), one merged Explored row
assert(rows[1].cat == "Kudos" and rows[2].who == "Sherry" and rows[3].cat == "Explored")
assert(#rows[3].places == 2, "the repeated place is listed once")
assert(updates == 4 and fromOthers == 1, updates .. "/" .. fromOthers)

RedBookDB.hideZoneDiscoveries = true
rows, updates = BuildRecapRows(RedBookCharDB.lastSeenChronicle)
assert(#rows == 2 and updates == 2, "zone discoveries hidden by the setting")
RedBookDB.hideZoneDiscoveries = false

ns.ShowLoginRecap()
local modal = ns.loginRecap
assert(modal._shown and modal.rows[1]._shown and modal.rows[3]._shown and not modal.rows[4]._shown)
assert(modal.bannerSubtitle._text:find("4 updates") and modal.bannerSubtitle._text:find("1 from guildmates"), modal.bannerSubtitle._text)
assert(modal.rows[1].head._text:find("You") and modal.rows[2].head._text:find("Sherry"), "who is named")
assert(modal.rows[3].text._text:find("2 places"), modal.rows[3].text._text)
assert(modal.rows[1].age._text:find("m ago"), modal.rows[1].age._text)
assert(modal.more._text == "")

-- more rows than fit: the rest is counted
for i = 1, 8 do table.insert(RedBookDB.entries, { stamp = now - 50 + i, char = "Neos", cat = "Note", text = "note " .. i }) end
ns.ShowLoginRecap()
assert(modal.more._text:find("more in the book"), modal.more._text)

-- first visit only
RedBookCharDB.discovered = nil
assert(ns.IsNewDiscovery("Arathi Highlands - Thoradin's Wall") == false, "seeded from saved entries")
assert(ns.IsNewDiscovery("Barrens") == true and ns.IsNewDiscovery("Barrens") == false)
''')
import builtins
builtins.print("RECAP OK")
