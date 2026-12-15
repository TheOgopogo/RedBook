from wow_stubs import new_runtime, load_addon_file

lua = new_runtime()
lua.execute(r'''
ns.CreateModalCheckbox = function(parent, label, checked) local b = NW(); b.checked = checked and true or false; b.label = label; return b end
ns.BuildBanner = function() local b = NW(); b.sub = NW(); b.title = NW(); return b end
ns.GetGuildLabel = function() return "Social Justice" end
ns.GetGuildRank = function() return "Big Cahouna", 2 end
ns.IsDKPOfficer = function() return true end
    ns.Vortex = {
    Options = function() RedBookDB.vortex = RedBookDB.vortex or {}; return RedBookDB.vortex end,
    AddonHubEnabled = function() return true end,
    Builtins = function() return { { key = "MENU", name = "Menu Bar" }, { key = "BAGS", name = "Bag Bar" } } end,
    CustomList = function() return {} end, GetCfg = function() return { hub = true } end, SetOption = function() end,
    StartPick = function() end, RemoveCustom = function() end,
}
isOfficer = true
ns.IsOfficer = function() return isOfficer end
IsInGuild = function() return true end
''')
load_addon_file(lua, "RedBook_Settings.lua")
load_addon_file(lua, "RedBook_Tutorial.lua")
lua.execute(r'''
RedBookDB = { chatWindow = {}, entries = {1, 2}, dkp = { a = 1 } }
RedBookCharDB = {}
local m = ns.CreateSettingsModal()
assert(m._shown and m.current == "GENERAL")
for _, key in ipairs({ "CHAT", "VORTEX", "GUILD", "LOOK", "ABOUT", "GENERAL" }) do ns.CreateSettingsModal(key); assert(m.current == key) end
assert(ns.TutorialShouldShow() == true)
ns.ShowTutorial(1)
assert(RedBookCharDB.tutorialSeen == true and ns.TutorialShouldShow() == false)
ns.SetTutorialEveryLogin(true)
assert(ns.TutorialShouldShow() == true)
SlashCmdList.REDBOOKTUTORIAL("off")
assert(ns.TutorialEveryLogin() == false)
SlashCmdList.REDBOOKTUTORIAL("reset")
assert(ns.TutorialShouldShow() == true)
assert(#ns.TutorialSteps == 12)
-- officer tour: shows once on promotion, re-arms after losing the rank; only after the welcome tour
local frame = _G.RedBookTutorialFrame
frame:Hide()
RedBookCharDB.tutorialSeen = nil
ns.CheckOfficerTour(); assert(frame._shown ~= true, "no officer tour before the welcome tour")
RedBookCharDB.tutorialSeen = true
ns.CheckOfficerTour()
assert(frame._shown == true and RedBookCharDB.officerTourSeen == true, "officer tour opens on promotion")
frame:Hide(); ns.CheckOfficerTour(); assert(frame._shown ~= true, "only once")
isOfficer = false; ns.CheckOfficerTour(); assert(RedBookCharDB.officerTourSeen == nil, "demotion re-arms it")
isOfficer = true; ns.CheckOfficerTour(); assert(frame._shown == true, "shows again after a new promotion")
frame:Hide()
-- replays and slash options do not count as seen; what's new is empty until announced
RedBookCharDB.officerTourSeen = nil
SlashCmdList.REDBOOKTUTORIAL("officer"); assert(frame._shown == true and RedBookCharDB.officerTourSeen == nil)
SlashCmdList.REDBOOKTUTORIAL("new"); assert(#ns.WhatsNew.steps == 0)
print("SETTINGS+TUTORIAL OK")
''')
