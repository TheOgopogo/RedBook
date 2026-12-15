from wow_stubs import new_runtime, load_addon_file

lua = new_runtime()
lua.execute(r'''
msgs = {}
function print(...) msgs[#msgs + 1] = table.concat({...}, " ") end
flagged, desired, timerMs, toggled = false, true, 301000, 0
function UnitIsPVP() return flagged end
function UnitIsPVPFreeForAll() return false end
function GetPVPDesired() return desired end
function GetPVPTimer() return timerMs end
function TogglePVP() toggled = toggled + 1; desired = not desired end
function UnitFactionGroup() return "Horde" end
GameTooltip = NW()
C_Timer.After = function(_, fn) fn() end
tickers = 0
C_Timer.NewTicker = function() tickers = tickers + 1; return { Cancel = function() tickers = tickers - 1 end } end
local realCreate = CreateFrame
frames = {}
function CreateFrame(kind, name, ...) local f = realCreate(kind, name, ...); frames[#frames + 1] = f; return f end
RedBookMinimapButton = NW()
ns.InitDB()
''')
load_addon_file(lua, "RedBook_PvP.lua")
lua.execute(r'''
local events = frames[#frames]
local function Fire(event, unit) events._s.OnEvent(events, event, unit) end

-- starting state is recorded silently
Fire("PLAYER_ENTERING_WORLD")
assert(#msgs == 0 and not RedBookPvPBadge, "nothing yet")
assert(ns.PvPStatusText() == nil)
assert(SlashCmdList.REDBOOKPVP("") == nil and msgs[1]:find("not flagged"), msgs[1])
msgs = {}

-- a guard flags you: badge, timer, one chat line, status line
flagged, timerMs = true, 272000
Fire("PLAYER_FLAGS_CHANGED", "target")
assert(not RedBookPvPBadge, "other units are ignored")
Fire("PLAYER_FLAGS_CHANGED", "player")
assert(RedBookPvPBadge._shown == true, "badge shown")
assert(RedBookPvPBadge.time._text == "4:32", RedBookPvPBadge.time._text)
assert(#msgs == 1 and msgs[1]:find("now flagged") and msgs[1]:find("/rbpvp off"), msgs[1])
assert(tickers == 1 and ns.PvPStatusText():find("PvP flagged"))
Fire("UNIT_FACTION", "player")
assert(#msgs == 1, "no repeat message while flagged")

-- clicking the badge switches the PvP switch off
msgs = {}
RedBookPvPBadge._s.OnClick()
assert(toggled == 1 and desired == false and msgs[1]:find("switched off"), msgs[1])
-- still flagged, but the switch is already off: no second toggle, explained
msgs = {}
ns.TurnPvPOff()
assert(toggled == 1 and msgs[1]:find("already switched off") and msgs[1]:find("4:32"), msgs[1])

-- the flag ends
msgs = {}
flagged, timerMs = false, 301000
Fire("PLAYER_FLAGS_CHANGED", "player")
assert(RedBookPvPBadge._shown == false and tickers == 0 and #msgs == 1 and msgs[1]:find("off again"), msgs[1])
msgs = {}
assert(ns.TurnPvPOff() == false and msgs[1]:find("not flagged"))

-- settings: no badge, no chat line
RedBookDB.pvpBadge, RedBookDB.pvpChat = false, false
msgs = {}
flagged, desired = true, true
Fire("PLAYER_FLAGS_CHANGED", "player")
assert(RedBookPvPBadge._shown == false and #msgs == 0, "silent when both are off")
assert(ns.PvPStatusText() ~= nil, "status line still says it")
RedBookDB.pvpBadge = true
ns.UpdatePvPBadge()
assert(RedBookPvPBadge._shown == true)

-- a client without the toggle function says so instead of erroring
TogglePVP = nil
msgs = {}
assert(ns.TurnPvPOff() == false and msgs[1]:find("does not let addons"), msgs[1])
-- a client with only the explicit setter (this client has no TogglePVP): SetPVP(false) is used
setCalls = {}
function SetPVP(value) setCalls[#setCalls + 1] = value end
desired, flagged = true, true
msgs = {}
assert(ns.TurnPvPOff() == true and setCalls[1] == false and msgs[1]:find("switched off"), msgs[1])
SetPVP = nil
C_PvP = { SetPVP = function(value) setCalls[#setCalls + 1] = value end }
assert(ns.TurnPvPOff() == true and #setCalls == 2 and setCalls[2] == false)
print = nil
''')
import builtins
builtins.print("PVP OK")
