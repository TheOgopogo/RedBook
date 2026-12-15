local addonName, ns = ...

-- Welcome tutorial: shown on a character's first login, and at every login when the owner turns that toggle on
-- (Settings, the checkbox in the tutorial itself, or /rbtutorial on|off). Replay any time with /rbtutorial or the ? button.

local WIDTH, HEIGHT, BANNER_H = 580, 470, 56
local frame, stepIndex = nil, 1

local GOLD = "|cffe5b84b"
local STEPS = {
    { title = "Welcome to The Red Book", icon = "Interface\\AddOns\\RedBook\\RedBook_Logo.tga", target = "button",
      text = "The Red Book is your guild's home inside the game: a shared journal, chat, raid planner, DKP, bank, crafters and more, all kept in sync between guildmates who run it.\n\n"
        .. "- Click the round " .. GOLD .. "Red Book button|r to open or close " .. GOLD .. "Red Book chat|r, your front door. Drag it anywhere. Open the book itself from the book button inside the chat window, with " .. GOLD .. "Shift-click|r on the Red Book button, or with /redbook.\n"
        .. "- " .. GOLD .. "Right-click|r the button to open the button ring: your other addon buttons, plus hubs for bars like the game's Menu Bar that open rings of their own. " .. GOLD .. "Shift-right-click|r adds any bar you like.\n"
        .. "- " .. GOLD .. "Escape|r steps down one level: the book closes to the chat window, the chat window closes to the button.\n"
        .. "- Cannot see the buttons or the book? Type " .. GOLD .. "/redbook reset|r and they move back into view.\n\n"
        .. "This quick tour covers each part. You can leave at any time and replay it with /rbtutorial." },
    { title = "The header buttons", icon = "Interface\\Icons\\Spell_ChargePositive", target = "settings",
      text = "Along the top right of the book:\n\n"
        .. "- " .. GOLD .. "?|r replays this tutorial.\n"
        .. "- " .. GOLD .. "Chat|r is gone from this row: Red Book chat is the Red Book button, and it appears beside the book on every page except the book's own Chat page.\n"
        .. "- The " .. GOLD .. "headshot|r in the chat window banner is your character, live. /rbportrait off hides it.\n"
        .. "- " .. GOLD .. "Settings|r holds all the toggles: chat, button ring, announcements and this tutorial.\n"
        .. "- " .. GOLD .. "Sync Guild History|r asks the officers who are online to send you their saved data (DKP, bank, history). It is safe: nothing is deleted. Press it if your book looks out of date.\n"
        .. "- " .. GOLD .. "-|r minimizes the book to its title bar; click it again to restore." },
    { title = "Hearth: your guild at a glance", icon = "Interface\\Icons\\INV_Misc_Rune_01", go = { "CAMP_FIRE", "HOME" }, target = "tab:CAMP_FIRE",
      text = "Hearth is the front page.\n\n"
        .. "- " .. GOLD .. "Home|r shows what changed since your last login, pinned notices, the guild wall, who is online and the next raid.\n"
        .. "- " .. GOLD .. "Notices|r are announcements from officers. " .. GOLD .. "Rules|r is the guild charter.\n"
        .. "- " .. GOLD .. "Troop Deployment|r builds raid groups, lists groups looking for members and sends calls to arms." },
    { title = "Chat", icon = "Interface\\Icons\\INV_Letter_15", go = { "CAMP_FIRE", "CHAT" }, target = "chatwin",
      text = "Guild, officer, group, whispers and public channels all live in one place.\n\n"
        .. "- The " .. GOLD .. "chat window|r floats over the game and works like the book's Chat page; it steps aside while the book shows its Chat page and returns when you leave it. Minimize it to a small banner.\n"
        .. "- The " .. GOLD .. "Red Book button|r switches between the two chats: open Red Book chat and the default chat hides, close it and the default one returns. Turn the swap off in Settings if you want both.\n"
        .. "- Rooms are grouped as guild channels, public feeds and direct messages. A count shows what is unread, and a waiting whisper pulses pink like a heartbeat on the sender's row and on the Red Book button.\n"
        .. "- Enter and / start typing in the Red Book window while it is open.\n"
        .. "- Another chat addon may fight over the default chat frames; the " .. GOLD .. "Other Addons|r button in Settings can switch those modules off." },
    { title = "Roster", icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend", go = { "ROSTER", "GUILD_ROSTER" }, target = "tab:ROSTER",
      text = "Everyone in the guild, with what they do.\n\n"
        .. "- " .. GOLD .. "Right-click|r a member for the player menu: invite to group, whisper, target, add friend, inspect, give kudos and more. The menu opens at your mouse and closes when you move away.\n"
        .. "- Click a member to see their activity and professions.\n"
        .. "- " .. GOLD .. "Member Folders|r keep private notes. Officers also get the " .. GOLD .. "Officer Desk|r for marks, birthdays and former members." },
    { title = "Raids & Events", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", go = { "RAIDS", "RAID" }, target = "tab:RAIDS",
      text = "Plan and join guild events.\n\n"
        .. "- Officers post events; everyone answers " .. GOLD .. "YES, NO or MAYBE|r.\n"
        .. "- Red Book keeps attendance and shows who turns up, with each member's popularity and reliability.\n"
        .. "- Events can mirror to the in-game calendar when the client allows it.\n"
        .. "- " .. GOLD .. "Guild Polls|r let the guild vote on anything." },
    { title = "Treasure & DKP", icon = "Interface\\Icons\\INV_Misc_Coin_01", go = { "TREASURE", "DKP" }, target = "tab:TREASURE",
      text = "Fair loot, fully recorded.\n\n"
        .. "- " .. GOLD .. "DKP Standings|r is the leaderboard. Every change is written to the " .. GOLD .. "Audit Log|r and can be undone by an officer.\n"
        .. "- " .. GOLD .. "Auctions|r: with master loot, the Auction button in the loot window starts a DKP auction and the winner gets the item.\n"
        .. "- " .. GOLD .. "Loot History|r lists who got what and what it cost." },
    { title = "Workshop", icon = "Interface\\Icons\\Trade_BlackSmithing", go = { "WORKSHOP", "CRAFTERS" }, target = "tab:WORKSHOP",
      text = "Find a crafter in the guild.\n\n"
        .. "- Open each of your profession windows once so Red Book can learn your recipes and share them.\n"
        .. "- Pick a profession, pick a crafter and send a " .. GOLD .. "Craft Request|r.\n"
        .. "- Item tooltips show where an item is used as a reagent. Hold " .. GOLD .. "Shift|r to see the recipes and who in the guild can make them." },
    { title = "Bank", icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", go = { "BANK", "BANK" }, target = "tab:BANK",
      text = "The guild stash and what people need from it.\n\n"
        .. "- " .. GOLD .. "Guild Stash|r lists the bank's items and gold.\n"
        .. "- " .. GOLD .. "Requests|r is where members ask for items and officers hand them out.\n"
        .. "- " .. GOLD .. "Gifts, Hand-outs, Drives|r and " .. GOLD .. "Welcome Packs|r thank givers, match needs fairly, run shared goals and help new recruits.\n"
        .. "- The guild bank is still being set up, so you may see sample data for now." },
    { title = "Chronicles", icon = "Interface\\Icons\\INV_Misc_Book_09", go = { "CHRONICLES", "ALL" }, target = "tab:CHRONICLES",
      text = "The guild's journal.\n\n"
        .. "- Boss kills, dungeon clears, loot and kudos are recorded automatically.\n"
        .. "- Add your own notes and memories. Everyone running Red Book shares the same history.\n"
        .. "- Use the filters on the left to jump to bosses, dungeons, loot or notes." },
    { title = "Little things to find", icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
      text = "The Red Book has more tucked away than this tour shows. Poke around:\n\n"
        .. "- Your " .. GOLD .. "login recap|r tells you what changed in the guild while you were away, including places you were the first to explore.\n"
        .. "- Give a guildmate " .. GOLD .. "kudos|r from the Roster right-click menu, post on the Hearth wall, or answer a guild poll.\n"
        .. "- If a city guard flags you for PvP, a red badge by the Red Book button counts the flag down; click it to switch PvP off.\n"
        .. "- In Gifts, thank a giver on the " .. GOLD .. "Thank-you wall|r, or give anonymously.\n"
        .. "- Every window has a minimize button, and a minimized bar can be narrowed by dragging its right edge." },
    { title = "Make it yours", icon = "Interface\\Icons\\Trade_Engineering", go = "SETTINGS", target = "settings",
      text = "Almost everything has a toggle.\n\n"
        .. "- Open " .. GOLD .. "Settings|r for chat, button ring, announcements and timestamps.\n"
        .. "- Show this tutorial at every login with the checkbox below, or with /rbtutorial on and /rbtutorial off.\n"
        .. "- Replay it any time with the " .. GOLD .. "?|r button or /rbtutorial.\n\n"
        .. "That is the tour. Have fun, and welcome to the guild." },
}
ns.TutorialSteps = STEPS

-- Shown automatically once when you are promoted to an officer (and again after a demotion and a new promotion).
local OFFICER_STEPS = {
    { title = "Welcome, officer", icon = "Interface\\AddOns\\RedBook\\RedBook_Logo.tga", target = "button",
      text = "You now have the officer tools. This is a short tour of what is new for you; the member tour still covers the rest.\n\n"
        .. "- The " .. GOLD .. "# officer|r room in Red Book chat is for officers only.\n"
        .. "- Officer data (bans, discipline, trials) travels only over the officer channel, so members never receive it.\n"
        .. "- Reopen this tour any time from Settings or with " .. GOLD .. "/rbtutorial officer|r." },
    { title = "Officer Desk", icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend", go = { "ROSTER", "DESK" }, target = "sub:DESK",
      text = "Your working desk on the Roster.\n\n"
        .. "- " .. GOLD .. "Marks|r, birthdays and a list of former members.\n"
        .. "- Right-click a member in the Roster for invite and more. Invites go through Red Book's safe invite button." },
    { title = "Standing: bans, discipline, trials", icon = "Interface\\Icons\\Ability_Warrior_Challange", go = { "ROSTER", "STANDING" }, target = "sub:STANDING",
      text = "Keep the guild's order in one place.\n\n"
        .. "- " .. GOLD .. "Ban list|r: names that must not be invited. Lifting a ban syncs too.\n"
        .. "- " .. GOLD .. "Discipline|r: record a warning with a reason; three in 90 days suggests removal (you decide).\n"
        .. "- " .. GOLD .. "Trials|r: track new members on trial and get reminders when a trial is due.\n"
        .. "- You get a heads-up when a banned name joins. Both alerts have toggles in Settings." },
    { title = "Recruitment: scanner and guild ad", icon = "Interface\\Icons\\INV_Misc_GroupNeedMore", go = { "ROSTER", "RECRUIT" }, target = "sub:RECRUIT",
      text = "Find new members without spamming anyone.\n\n"
        .. "- " .. GOLD .. "Scanner|r: press Scan to list online players who are not in a guild (set the level range in Filters). Whisper greets them once, Invite sends the guild invite.\n"
        .. "- " .. GOLD .. "Guild ad|r: edit your ad and post it to a public channel. One ad every 30 seconds, and only when you click.\n"
        .. "- Every rank except Baby Kahuna can recruit. Nothing is sent by itself." },
    { title = "Leaderboards and level-up cards", icon = "Interface\\Icons\\Achievement_Quests_Completed_08", go = { "ROSTER", "LEADERBOARD" }, target = "sub:LEADERBOARD",
      text = "Rank the guild on anything the game counts.\n\n"
        .. "- " .. GOLD .. "Two boards|r side by side. Press Pick statistic to choose from every number on the game's Statistics page, or type to search.\n"
        .. "- Guildmates who run the Red Book share their own numbers when they log in. " .. GOLD .. "Sharing|r can be turned off at the top of the tab or in Settings.\n"
        .. "- A " .. GOLD .. "Top 10|r of the first board is on the Hearth page.\n"
        .. "- When a guildmate gains a level a small card appears with a " .. GOLD .. "Congrats!|r button. It posts one of your own friendly lines to guild chat, and only when you click. Turn the cards off or edit the lines in Settings." },
    { title = "Raids, events and calls to arms", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", go = { "RAIDS", "RAID" }, target = "tab:RAIDS",
      text = "You create the events everyone answers.\n\n"
        .. "- " .. GOLD .. "Raid Planner|r and " .. GOLD .. "Guild Calendar|r: post events and watch the YES / NO / MAYBE answers.\n"
        .. "- " .. GOLD .. "Troop Deployment|r (Hearth) builds raid groups, lists groups looking for members and sends calls to arms.\n"
        .. "- " .. GOLD .. "Guild Polls|r put a question to the whole guild." },
    { title = "DKP and loot", icon = "Interface\\Icons\\INV_Misc_Coin_01", go = { "TREASURE", "DKP" }, target = "tab:TREASURE",
      text = "Everything you change is recorded.\n\n"
        .. "- Adjust points from " .. GOLD .. "DKP Standings|r. Every change lands in the " .. GOLD .. "Audit Log|r, where you can undo it.\n"
        .. "- With master loot, start a DKP " .. GOLD .. "auction|r from the loot window; the winner gets the item and the cost is recorded.\n"
        .. "- Members see the same standings; only officers can change them." },
    { title = "Bank: hand-outs and drives", icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", go = { "BANK", "HANDOUTS" }, target = "tab:BANK",
      text = "Help the right people quickly.\n\n"
        .. "- " .. GOLD .. "Requests|r and " .. GOLD .. "Hand-outs|r: pick a recipient from a ranked, explained suggestion list, then whisper them, mail or trade, and mark it done.\n"
        .. "- " .. GOLD .. "Drives|r run shared goals; " .. GOLD .. "Welcome Packs|r remind you what a new recruit should get.\n"
        .. "- The guild bank is still being set up, so you may see sample data." },
    { title = "Notices, rules and sync", icon = "Interface\\Icons\\INV_Misc_Rune_01", go = { "CAMP_FIRE", "NOTICES" }, target = "tab:CAMP_FIRE",
      text = "Keep everyone informed.\n\n"
        .. "- Post " .. GOLD .. "Notices|r (they pin on the Hearth) and keep the " .. GOLD .. "Rules|r up to date.\n"
        .. "- Members who ask for history with " .. GOLD .. "Sync Guild History|r are answered by officers who are online. Stay logged in with Red Book and the guild stays in sync.\n"
        .. "That is the officer tour. Thank you for looking after the guild." },
}

-- Shown once per character when it is announced: set id and steps when a major update is announced (id above the last one a
-- character saw). Empty until then; /rbtutorial new previews it.
local WHATS_NEW = { id = 0, title = "What's new", steps = {} }
ns.WhatsNew = WHATS_NEW

local TRACKS = {
    MEMBER = { title = "Welcome to The Red Book", steps = STEPS },
    OFFICER = { title = "Officer tools", steps = OFFICER_STEPS },
    NEW = { title = WHATS_NEW.title, steps = WHATS_NEW.steps },
}
local trackKey = "MEMBER"
local function Steps() return TRACKS[trackKey].steps end

-- /rbtour lints every tutorial step (the text length differs a lot between steps).
ns.tourExtras = ns.tourExtras or {}
for _, key in ipairs({ "MEMBER", "OFFICER" }) do
    for i, step in ipairs(TRACKS[key].steps) do
        table.insert(ns.tourExtras, {
            name = "Tutorial (" .. key:lower() .. ") > step " .. i .. " " .. step.title,
            open = function() ns.ShowTutorial(i, true, key) end,
            frame = function() return _G["RedBookTutorialFrame"] end,
        })
    end
end

local function Cfg()
    RedBookCharDB = RedBookCharDB or {}
    return RedBookCharDB
end

function ns.TutorialEveryLogin()
    return RedBookDB and RedBookDB.tutorialEveryLogin == true
end

function ns.SetTutorialEveryLogin(on)
    ns.InitDB()
    RedBookDB.tutorialEveryLogin = on and true or false
    if frame and frame.everyLogin then frame.everyLogin:SetChecked(RedBookDB.tutorialEveryLogin) end
end

-- First login of a character, or every login when the owner turned that on.
function ns.TutorialShouldShow()
    return ns.TutorialEveryLogin() or not Cfg().tutorialSeen
end

-- A gold glow that pulses on the real button or tab a step is about (child of the target, so it hides with it).
local pointer
local function ResolveTarget(spec)
    if type(spec) ~= "string" then return nil end
    local book = ns.bookFrame
    if spec == "button" then return ns.minimapBtn end
    if spec == "settings" then return book and book.settingsBtn end
    if spec == "chatwin" then return _G.RedBookChatWindow end
    local kind, key = spec:match("^(%a+):(.+)$")
    if kind == "tab" and book then
        for _, tab in ipairs(book.topTabs or {}) do if tab.mainKey == key then return tab end end
    elseif kind == "sub" and book then
        for _, tab in ipairs(book.subTabs or {}) do if tab.subKey == key and tab:IsShown() then return tab end end
    end
    return nil
end

local function Highlight(spec)
    local target = ResolveTarget(spec)
    if not (target and target.IsVisible and target:IsVisible()) then
        if pointer then pointer.beat:Stop(); pointer:Hide() end
        return
    end
    if not pointer then
        pointer = CreateFrame("Frame", nil, target)
        pointer.glow = pointer:CreateTexture(nil, "OVERLAY")
        pointer.glow:SetAllPoints()
        pointer.glow:SetColorTexture(1, 0.82, 0.3, 0.55); pointer.glow:SetBlendMode("ADD"); pointer.glow:SetAlpha(0)
        pointer.beat = ns.MakeBeat(pointer.glow, "slow")
        pointer:EnableMouse(false)
    end
    pointer:SetParent(target)
    pointer:SetFrameLevel((target:GetFrameLevel() or 1) + 30)
    pointer:ClearAllPoints()
    pointer:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
    pointer:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
    pointer:Show()
    pointer.beat:Stop()
    pointer.beat:Start()
end

local function GoToStep(step)
    if type(step.go) == "string" and step.go == "SETTINGS" then
        if ns.CreateSettingsModal then ns.CreateSettingsModal() end
        return
    end
    if type(step.go) ~= "table" then return end
    ns.mainPage, ns.currentFilter = step.go[1], step.go[2]
    if ns.CreateBookUI then ns.CreateBookUI() end
    local book = ns.bookFrame
    if book then
        if book.compact and book.SetCompact then book:SetCompact(false) end
        book:Show()
        book:RefreshPages()
    end
    -- the tabs are laid out a moment later
    Highlight(step.target)
    if C_Timer and C_Timer.After then C_Timer.After(0.2, function() if frame and frame:IsShown() then Highlight(step.target) end end) end
end

local function Render()
    if not frame then return end
    local steps = Steps()
    local step = steps[stepIndex]
    frame.banner.title:SetText("|cffe5b84b" .. TRACKS[trackKey].title .. "|r")
    frame.stepTitle:SetText("|cffd4af37" .. step.title .. "|r")
    frame.stepIcon:SetTexture(step.icon)
    frame.body:SetText(step.text)
    frame.bannerSub:SetText("|cff9a9488Step " .. stepIndex .. " of " .. #steps .. "|r")
    frame.back:SetShown(stepIndex > 1)
    frame.show:SetShown(step.go ~= nil)
    frame.show.txt:SetText((step.go == "SETTINGS" and "|cff66ccffOpen Settings|r") or "|cff66ccffShow me|r")
    local last = stepIndex == #steps
    frame.next.txt:SetText(last and "|cff44ff88Finish|r" or "|cff44ff88Next|r")
    if frame.everyLogin then frame.everyLogin:SetShown(trackKey == "MEMBER") end
    -- One dot per step, re-centred for this tour.
    local dotsW = #steps * 14
    for i = 1, math.max(#steps, #frame.dots) do
        local dot = frame.dots[i]
        if not dot and i <= #steps then
            dot = frame:CreateTexture(nil, "OVERLAY")
            dot:SetSize(8, 8)
            frame.dots[i] = dot
        end
        if dot then
            dot:SetShown(i <= #steps)
            dot:ClearAllPoints()
            dot:SetPoint("BOTTOM", frame, "BOTTOM", -dotsW / 2 + (i - 0.5) * 14, 66)
            if i == stepIndex then dot:SetColorTexture(0.83, 0.69, 0.22, 1) else dot:SetColorTexture(0.30, 0.28, 0.24, 1) end
        end
    end
    Highlight(step.target)
end

local function Build()
    ns.InitDB()
    frame = ns.MakeFlatBox(UIParent, ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 0.99,
        ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
    _G["RedBookTutorialFrame"] = frame
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", 0, 60)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    tinsert(UISpecialFrames, "RedBookTutorialFrame")

    -- Title banner in the same style as the book and the chat window (shared helper in RedBook_Forms.lua).
    local banner = ns.BuildBanner(frame, { height = BANNER_H, title = "Welcome to The Red Book", close = function() frame:Hide() end })
    frame.bannerSub = banner.sub
    frame.banner = banner
    -- Step content
    frame.stepIcon = frame:CreateTexture(nil, "ARTWORK")
    frame.stepIcon:SetSize(40, 40); frame.stepIcon:SetPoint("TOPLEFT", 26, -(BANNER_H + 22))
    frame.stepTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.stepTitle:SetPoint("LEFT", frame.stepIcon, "RIGHT", 14, 0)
    frame.stepTitle:SetFont("Fonts\\FRIZQT__.TTF", 17, "OUTLINE")
    frame.body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.body:SetPoint("TOPLEFT", frame.stepIcon, "BOTTOMLEFT", 0, -14)
    frame.body:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -26, -(BANNER_H + 22 + 40 + 14))
    frame.body:SetJustifyH("LEFT"); frame.body:SetJustifyV("TOP")
    frame.body:SetSpacing(2)

    -- Progress dots (created and placed per tour in Render)
    frame.dots = {}

    -- Toggle: show at every login
    local everyLogin = ns.CreateModalCheckbox and ns.CreateModalCheckbox(frame, "Show this tutorial at every login", ns.TutorialEveryLogin())
    if everyLogin then
        everyLogin:SetPoint("BOTTOMLEFT", 26, 50)
        everyLogin:HookScript("OnClick", function(self) ns.SetTutorialEveryLogin(self:GetChecked()) end)
        frame.everyLogin = everyLogin
    end

    -- Buttons
    frame.back = ns.MakeFlatBtn(frame, 90, 28, "Back", "|cffd8cfc0")
    frame.back:SetPoint("BOTTOMLEFT", 26, 14)
    frame.back:SetScript("OnClick", function() if stepIndex > 1 then stepIndex = stepIndex - 1; Render() end end)
    frame.next = ns.MakeFlatBtn(frame, 110, 28, "Next", "|cff44ff88")
    frame.next:SetPoint("BOTTOMRIGHT", -26, 14)
    frame.next:SetScript("OnClick", function()
        if stepIndex >= #Steps() then frame:Hide() else stepIndex = stepIndex + 1; Render() end
    end)
    frame.show = ns.MakeFlatBtn(frame, 120, 28, "Show me", "|cff66ccff")
    frame.show:SetPoint("RIGHT", frame.next, "LEFT", -8, 0)
    frame.show:SetScript("OnClick", function() GoToStep(Steps()[stepIndex]) end)
    frame:SetScript("OnHide", function() Highlight(nil) end)
    frame:Hide()
    return frame
end

-- track: "MEMBER" (default), "OFFICER" or "NEW". silent = opened by /rbtour or a replay: not counted as seen.
function ns.ShowTutorial(startStep, silent, track)
    ns.InitDB()
    if not frame then Build() end
    trackKey = TRACKS[track or "MEMBER"] and (track or "MEMBER") or "MEMBER"
    local steps = Steps()
    stepIndex = math.max(1, math.min(#steps, tonumber(startStep) or 1))
    if not silent then
        local cfg = Cfg()
        if trackKey == "MEMBER" then
            cfg.tutorialSeen = true
            cfg.whatsNewSeen = WHATS_NEW.id
        elseif trackKey == "OFFICER" then
            cfg.officerTourSeen = true
        else
            cfg.whatsNewSeen = WHATS_NEW.id
        end
    end
    if frame.everyLogin then frame.everyLogin:SetChecked(ns.TutorialEveryLogin()) end
    Render()
    frame:Show()
    frame:Raise()
end

-- Offer the tutorial a few seconds after a real login (not after /reload), waiting out combat.
local waiter = CreateFrame("Frame")
waiter:RegisterEvent("PLAYER_ENTERING_WORLD")
waiter:SetScript("OnEvent", function(self, event, isInitialLogin)
    if not isInitialLogin then return end
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    local tries = 0
    local function Try()
        ns.InitDB()
        local welcome = ns.TutorialShouldShow()
        local news = not welcome and #WHATS_NEW.steps > 0 and WHATS_NEW.id > (Cfg().whatsNewSeen or 0)
        if not (welcome or news) then return end
        if InCombatLockdown and InCombatLockdown() and tries < 6 then
            tries = tries + 1
            C_Timer.After(10, Try)
            return
        end
        if welcome then ns.ShowTutorial(1) else ns.ShowTutorial(1, false, "NEW") end
    end
    C_Timer.After(8, Try)
end)

-- Officer tour: once when you become an officer (the roster must be loaded to know your rank), after the welcome tour has
-- been seen. Losing the rank re-arms it for the next promotion.
local officerWatch = CreateFrame("Frame")
officerWatch:RegisterEvent("GUILD_ROSTER_UPDATE")
local officerPending = false
local function CheckOfficerTour()
    officerPending = false
    ns.InitDB()
    if not (IsInGuild and IsInGuild() and ns.GetGuildRank and ns.IsOfficer) then return end
    local _, rankIndex = ns.GetGuildRank()
    if (tonumber(rankIndex) or 99) >= 99 then return end
    local cfg = Cfg()
    if not ns.IsOfficer() then cfg.officerTourSeen = nil; return end
    if cfg.officerTourSeen or not cfg.tutorialSeen then return end
    if frame and frame:IsShown() then return end
    if InCombatLockdown and InCombatLockdown() then
        officerPending = true
        C_Timer.After(10, CheckOfficerTour)
        return
    end
    ns.ShowTutorial(1, false, "OFFICER")
end
officerWatch:SetScript("OnEvent", function()
    if officerPending then return end
    officerPending = true
    C_Timer.After(6, CheckOfficerTour)
end)
ns.CheckOfficerTour = CheckOfficerTour

SLASH_REDBOOKTUTORIAL1 = "/rbtutorial"
SlashCmdList["REDBOOKTUTORIAL"] = function(msg)
    local arg = strtrim(tostring(msg or "")):lower()
    local function say(text) print("|cffe5b84b[Red Book tutorial]|r " .. text) end
    if arg == "on" then
        ns.SetTutorialEveryLogin(true); say("Will show at every login.")
    elseif arg == "off" then
        ns.SetTutorialEveryLogin(false); say("Will not show at login any more (new characters still see it once).")
    elseif arg == "toggle" then
        ns.SetTutorialEveryLogin(not ns.TutorialEveryLogin())
        say(ns.TutorialEveryLogin() and "Will show at every login." or "Will not show at every login.")
    elseif arg == "reset" then
        Cfg().tutorialSeen = nil; Cfg().officerTourSeen = nil; say("This character will see the tutorial (and the officer tour, if an officer) again.")
    elseif arg == "officer" then
        ns.ShowTutorial(1, true, "OFFICER")
    elseif arg == "new" then
        if #WHATS_NEW.steps > 0 then ns.ShowTutorial(1, true, "NEW") else say("Nothing is announced as new right now.") end
    else
        ns.ShowTutorial(1, true)
    end
end
