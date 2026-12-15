from wow_stubs import new_runtime, source_slice

lua = new_runtime()
code = source_slice("RedBook_Chat.lua", "-- Guild names of players you meet in public chat.", "local function ChannelTitle")
lua.globals().code = code
lua.execute(r'''
RedBookDB = {}
local clock = 1000
function time() clock = clock + 1; return clock end
local function CleanName(n) return (tostring(n):gsub("%-.*$", "")) end
local members = { Maeve = true }
local function GetMember(n) return members[n] and { name = n } or nil end
ns.GetGuildLabel = function() return "Social Justice" end
units = {}
function UnitExists(u) return units[u] ~= nil end
function UnitIsPlayer(u) return units[u] and units[u].player end
function UnitName(u) return units[u].name end
function GetGuildInfo(u) return units[u].guild end
local chunk = assert(loadstring(code))
-- the slice uses the file's local helpers, so give it the same upvalue names through a wrapper
local wrapped = assert(loadstring("local CleanName, GetMember = ...; " .. code))
wrapped(CleanName, GetMember)

-- learned from a unit, shown in public chat, hidden in guild rooms
units.mouseover = { name = "Ann-Realm", guild = "Moon Guard", player = true }
ns.NoteUnitGuild("mouseover")
assert(ns.GetKnownGuild("Ann") == "Moon Guard")
assert(ns.FormatChatGuildTag("Ann-Realm", "public:general") == " |cff8e887e<Moon Guard>|r")
assert(ns.FormatChatGuildTag("Ann", "general") == "" and ns.FormatChatGuildTag("Ann", "officers") == "")
-- unknown players and unguilded players show nothing
assert(ns.FormatChatGuildTag("Bob", "public:general") == "")
units.target = { name = "Cat", guild = nil, player = true }
ns.NoteUnitGuild("target")
assert(ns.GetKnownGuild("Cat") == nil)
-- non-players are ignored
units.mouseover = { name = "Boar", guild = "X", player = false }
ns.NoteUnitGuild("mouseover")
assert(ns.GetKnownGuild("Boar") == nil)
-- your own guildmates show your guild
assert(ns.GetKnownGuild("Maeve") == "Social Justice")
-- the cache stays bounded and keeps the newest names
for i = 1, 800 do ns.NoteGuildName("Player" .. i, "G" .. i) end
local count = 0
for _ in pairs(RedBookDB.playerGuilds) do count = count + 1 end
assert(count <= 700, "cache is pruned: " .. count)
assert(ns.GetKnownGuild("Player800") == "G800", "newest name survives")
assert(ns.GetKnownGuild("Player1") == nil, "oldest name is dropped")
print("GUILDTAG OK")
''')
print("GUILDTAG OK")
