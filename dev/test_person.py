from wow_stubs import new_runtime, source_slice

lua = new_runtime()
code = source_slice("RedBook_Forms.lua", "-- Runs a slash command (party invite", "-- Banner art helpers")
statusCode = source_slice("RedBook_Forms.lua", "-- The line under a window title", "SLASH_REDBOOKSTYLE1")
lua.execute(r'''
function Rich(w)
    w.CreateFontString = function() return Rich(NW()) end
    w.CreateTexture = function() return Rich(NW()) end
    return w
end
function CreateFrame(kind, name, parent, template)
    local w = Rich(NW())
    if name then _G[name] = w end
    if template == "SecureActionButtonTemplate" then
        w.SetAttribute = function(s, k, v) s._attr = s._attr or {}; s._attr[k] = v end
        w.HookScript = function(s, event, fn) s._hook = s._hook or {}; s._hook[event] = fn end
    end
    return w
end
UIParent = Rich(NW())
UIParent.GetEffectiveScale = function() return 1 end
UISpecialFrames = {}
tinsert = table.insert
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function ns.CleanName(raw) local s = tostring(raw or ""); return (s:match("^([^%-]+)") or s) end
ns.Palette = { border = { r = 0, g = 0, b = 0 } }
ns.ConfigureInternalPopover = function() end
ns.MakeFlatBox = function() return Rich(NW()) end
ns.MakeFlatBtn = function(_, w, h, label)
    local b = Rich(NW()); b.txt = Rich(NW()); b.label = label
    b.SetPoint = function(self, point, x, y) self.y = y end
    return b
end
ns.GetPlayerFullName = function() return "Neos Trinity" end
canInvite = true
ns.Recruit = { CanInvite = function() return canInvite end }
knownGuild = {}
ns.GetKnownGuild = function(name) return knownGuild[ns.CleanName(name):lower()] end
combat = false
function InCombatLockdown() return combat end
function GetCursorPosition() return 100, 100 end
C_FriendList = { AddFriend = function(name) added = name end }
said = ""
function print(...) said = said .. table.concat({...}, " ") .. "\n" end
''' + code + statusCode + r'''
-- a brand new, solo character: the friends list has not loaded, so the friend count call returns NOTHING (this crashed the book
-- and the chat window on a new character: tonumber() with no argument)
function IsInGuild() return false end
C_FriendList = { GetNumOnlineFriends = function() end, AddFriend = function(name) added = name end }
ns.IsDKPOfficer = function() return true end
ns.IsOfficer = function() return true end
RedBookDB = {}
local line = ns.BuildStatusLine("book")
assert(line:find("Solo") and line:find("0") and line:find("friends online") and not line:find("Officer Tools"), line)
C_FriendList.GetNumOnlineFriends = function() return 1 end
assert(ns.BuildStatusLine("chat"):find("1") and ns.BuildStatusLine("chat"):find("friend online"))
C_FriendList = { AddFriend = function(name) added = name end }
assert(ns.BuildStatusLine("book"):find("Solo"), "no friends API at all is fine too")
''' + r'''
-- commands the game only runs from its own buttons
assert(ns.IsProtectedSlash("/ginvite") and ns.IsProtectedSlash("/GuildInvite") and ns.IsProtectedSlash("/invite"))
assert(not ns.IsProtectedSlash("/w") and not ns.IsProtectedSlash("/redbook"))

-- party commands go to the one-click dialog (secure macros may send them)
assert(ns.ShowSecureCommand("/invite Maeve Galestrike"))
local dialog = ns.secureCommandDialog
assert(dialog._shown and dialog.command == "/invite Maeve Galestrike")
assert(dialog.run.secure.macroFn() == "/invite Maeve Galestrike")
dialog.run.secure.afterClick(); assert(dialog._shown == false, "closes after the click")
combat = true
assert(not ns.ShowSecureCommand("/invite Pat") and said:find("combat"), "a secure button cannot be set up in combat")
combat = false

-- guild commands are refused from macros and from Red Book's handling of the chat box: a helper opens the game's own guild window
assert(ns.IsGuildSlash("/ginvite") and ns.IsGuildSlash("/guildinvite") and not ns.IsGuildSlash("/invite"))
assert(ns.ShowSecureCommand("/guildinvite Maeve Galestrike"))
local helper = ns.guildCommandDialog
assert(helper._shown and helper.target == "Maeve Galestrike" and ns.lastGuildCommand == "/guildinvite Maeve Galestrike")
assert(helper.open.secure.macroFn() == "/click GuildMicroButton", "the guild window is opened by a secure click")
assert(helper.copy._shown, "the name can be copied")
copied = nil
ns.ShowCopyTextFrame = function(text, title) copied = text end
helper.copy._s.OnClick(); assert(copied == "Maeve Galestrike")
assert(ns.guildCommandAt ~= nil, "replies are echoed for a while")
dialog._shown = false
combat = true
assert(ns.ShowSecureCommand("/ginvite Pat") and ns.guildCommandDialog._shown and ns.guildCommandDialog.target == "Pat", "works in combat too")
combat = false
assert(ns.ShowSecureCommand("/gquit") and ns.secureCommandDialog._shown and ns.secureCommandDialog.command == "/gquit"
    and ns.secureCommandDialog.note._text:find("leaves the guild"), "leaving the guild is a secure command: one click, with a warning")
assert(ns.secureCommandDialog.run.secure.macroFn() == "/gquit")
assert(ns.IsProtectedSlash("/gquit") and ns.IsProtectedSlash("/gpromote") and ns.IsProtectedSlash("/guninvite") and not ns.IsGuildSlash("/gquit"),
    "only the guild invite needs the guild window; the rest are secure commands a macro may send")
ns.ShowSecureCommand("/gdisband"); assert(ns.secureCommandDialog.note._text:find("disbands"))
ns.secureCommandDialog._shown = false
assert(dialog._shown == false, "guild commands never open the party-command dialog")

-- the one-click invite: step 2 is a secure click on the game's own Invite Member button, and the name goes into its box
C_Timer = { After = function(_, fn) fn() end }
local inviteButton = Rich(NW())
CommunitiesFrame = { InviteButton = inviteButton, IsShown = function() return true end }
ns.guildCommandDialog._shown = false
assert(ns.ShowSecureCommand("/ginvite Fezzek Black"))
local step = ns.guildCommandDialog
assert(step.invite._shown and step.inviteSecure._attr.type == "click" and step.inviteSecure._attr.clickbutton == inviteButton,
    "the secure click is pointed at the game's Invite Member button")
local boxText
local popupBox = { SetText = function(_, t) boxText = t end }
StaticPopup_FindVisible = function(which) if which == "ADD_GUILDMEMBER" then return { GetEditBox = function() return popupBox end } end end
RedBookDB = {}
step.inviteSecure._hook.PostClick()
assert(boxText == "Fezzek Black", tostring(boxText))
boxText = nil
RedBookDB.guildInviteFill = false
step.inviteSecure._hook.PostClick()
assert(boxText == nil, "the toggle turns the name fill off")
RedBookDB.guildInviteFill = nil
StaticPopup_FindVisible = function() return nil end
step.inviteSecure._hook.PostClick()   -- no box (the game said no): nothing breaks
ns.ShowGuildCommand("/gkick Pat")
assert(ns.guildCommandDialog.invite._shown == false, "only invites get the Invite Member step")
-- the message of the day is Blizzard-only too: it goes to the guild window helper with the text ready to copy, never to the game's command
assert(ns.IsGuildSlash("/gmotd") and ns.IsGuildSlash("/guildmotd"))
ns.guildCommandDialog._shown = false
assert(ns.ShowSecureCommand("/gmotd Raid at 8") and ns.guildCommandDialog._shown and ns.guildCommandDialog.target == "Raid at 8"
    and ns.guildCommandDialog.invite._shown == false and ns.lastGuildCommand == "/gmotd Raid at 8", tostring(ns.lastGuildCommand))
-- Guild Control: the second step is a secure click on the game's Guild Control button
local controlButton = Rich(NW())
CommunitiesFrame = { InviteButton = inviteButton, CommunitiesControlFrame = { GuildControlButton = controlButton }, IsShown = function() return true end }
ns.ShowGuildCommand("/rbguildcontrol")
assert(ns.guildCommandDialog.invite._shown and ns.guildCommandDialog.inviteSecure._attr.clickbutton == controlButton, "pointed at Guild Control, not Invite Member")
CommunitiesFrame = nil

-- the right-click menu: Invite to Group (secure) and Invite to Guild (the guild window helper) sit side by side for someone not in a guild
local who = { name = "Pat", online = true }
ns.guildCommandDialog._shown = false
ns.ShowPersonMenu(who, nil, { { label = "Open direct message", run = function() end } })
local menu = ns.personMenu
local b = menu.buttons
assert(b.group.secure.macroFn() == "/invite Pat" and b.guild.secure == nil, "group is a secure macro, guild is not")
b.guild._s.OnClick()
assert(ns.guildCommandDialog._shown and ns.lastGuildCommand == "/ginvite Pat", tostring(ns.lastGuildCommand))
assert(b.guild.y == b.group.y - 29 and b["x:Open direct message"].y == b.group.y + 29, "group and guild invites are neighbours")
assert(b.friend._shown and b.copy._shown)

-- someone already in a guild gets no guild invite
knownGuild["pat"] = "Other Guild"
ns.ShowPersonMenu(who)
assert(menu.buttons.guild._shown == false and menu.buttons.group._shown == true)
knownGuild["pat"] = nil

-- a rank that cannot invite never sees it
canInvite = false
ns.ShowPersonMenu(who)
assert(menu.buttons.guild._shown == false)
canInvite = true

-- yourself: no invites, no add friend
ns.ShowPersonMenu({ name = "Neos Trinity", online = true })
assert(menu.buttons.group._shown == false and menu.buttons.guild._shown == false and menu.buttons.friend._shown == false and menu.buttons.copy._shown)

-- a friend is not offered Add Friend again
ns.ShowPersonMenu({ name = "Ben", online = true, isFriend = true })
assert(menu.buttons.friend._shown == false and menu.buttons.guild._shown == true)

-- add friend runs the game's call
ns.ShowPersonMenu(who)
menu.buttons.friend._s.OnClick(); assert(added == "Pat")
print("PERSON OK")
''')
print("PERSON OK")
