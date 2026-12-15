local addonName, ns = ...

-- Settings window: pages of toggles on the left tabs, applied the moment you click (no Save button), plus an About page
-- with what Red Book is, what it stores and every slash command.

local W, H, BANNER_H, TAB_W = 680, 580, 52, 150
local modal, tabs, pages = nil, {}, {}
local TAB_ORDER = {
    { key = "GENERAL", label = "General", icon = "Interface\\Icons\\Trade_Engineering" },
    { key = "CHAT", label = "Chat", icon = "Interface\\Icons\\INV_Letter_15" },
    { key = "VORTEX", label = "Vortex", icon = "Interface\\Icons\\INV_Misc_Gear_01" },
    { key = "GUILD", label = "Guild", icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend" },
    { key = "LOOK", label = "Appearance", icon = "Interface\\Icons\\INV_Misc_Map_01" },
    { key = "ABOUT", label = "About", icon = "Interface\\Icons\\INV_Misc_Book_09" },
}

local function DB() ns.InitDB(); return RedBookDB end
local function ChatCfg() local db = DB(); db.chatWindow = db.chatWindow or {}; return db.chatWindow end
local function CharDB() RedBookCharDB = RedBookCharDB or {}; return RedBookCharDB end
local function Version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if not get then return "?" end
    local build = get(addonName, "X-Build")
    return tostring(get(addonName, "Version") or "?") .. (build and (" build " .. build) or "")
end

local DESC_WIDTH, DESC_CHARS = 440, 68
local function Lines(text) return math.max(1, math.ceil(#text / DESC_CHARS)) end

-- Row builders. Each page keeps a running y offset and a list of refreshers that re-read the saved values when shown.
local function Heading(page, text)
    if page.y > 6 then page.y = page.y + 8 end
    local fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 4, -page.y)
    fs:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    fs:SetText("|cffd4af37" .. text .. "|r")
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 4, -(page.y + 18)); line:SetPoint("TOPRIGHT", -4, -(page.y + 18)); line:SetHeight(1)
    line:SetColorTexture(0.42, 0.36, 0.24, 0.8)
    page.y = page.y + 28
    return fs, line
end

local function Describe(page, anchor, text, dx)
    local fs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", dx or 29, -3)
    fs:SetWidth(DESC_WIDTH)
    fs:SetJustifyH("LEFT"); fs:SetWordWrap(true)
    fs:SetText("|cff8e887e" .. text .. "|r")
    return fs
end

local function AddToggle(page, label, desc, get, set)
    local box = ns.CreateModalCheckbox(page, label, get() and true or false)
    box:SetPoint("TOPLEFT", 4, -page.y)
    box:SetScript("OnClick", function(self)
        local value = not self:GetChecked()
        self:SetChecked(value)
        set(value)
    end)
    local description = Describe(page, box, desc)
    page.y = page.y + 30 + Lines(desc) * 12 + 8
    page.refreshers[#page.refreshers + 1] = function() box:SetChecked(get() and true or false) end
    return box, description
end

-- A button that steps through a short list of values.
local function AddChoice(page, label, desc, choices, get, set)
    local text = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", 4, -(page.y + 5))
    text:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    text:SetText("|cffcfc7af" .. label .. "|r")
    local button = ns.MakeFlatBtn(page, 90, 24, "", "|cffd4af37")
    button:SetPoint("TOPLEFT", 270, -page.y)
    local function Show()
        local current = get()
        local best, bestDiff = choices[1], math.huge
        for _, choice in ipairs(choices) do
            local diff = math.abs(choice.value - current)
            if diff < bestDiff then best, bestDiff = choice, diff end
        end
        button.choice = best
        button.txt:SetText("|cffd4af37" .. best.text .. "|r")
    end
    button:SetScript("OnClick", function()
        local index = 1
        for i, choice in ipairs(choices) do if choice == button.choice then index = i end end
        local nextChoice = choices[index % #choices + 1]
        set(nextChoice.value)
        Show()
    end)
    Describe(page, button, desc, -266)
    page.y = page.y + 34 + Lines(desc) * 12 + 8
    page.refreshers[#page.refreshers + 1] = Show
    Show()
end

local function AddButtons(page, list)
    local x = 4
    for _, item in ipairs(list) do
        local button = ns.MakeFlatBtn(page, item.width or 150, 26, item.text, item.color or "|cffe5b84b")
        button:SetPoint("TOPLEFT", x, -page.y)
        button:SetScript("OnClick", item.fn)
        x = x + (item.width or 150) + 8
    end
    page.y = page.y + 36
end

local function Note(page, text)
    local fs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", 4, -page.y)
    fs:SetWidth(DESC_WIDTH + 29)
    fs:SetJustifyH("LEFT"); fs:SetWordWrap(true)
    fs:SetText(text)
    page.y = page.y + Lines(text) * 12 + 8
    return fs
end

-- ---------------------------------------------------------------------------
-- Pages
-- ---------------------------------------------------------------------------
local function BuildGeneral(page)
    Heading(page, "The Red Book")
    AddToggle(page, "Show the Red Book button",
        "The round button that opens and closes the book. If you hide it, type /redbook to open the book.",
        function() return DB().minimapEnabled end,
        function(v) DB().minimapEnabled = v; if ns.minimapBtn then ns.minimapBtn:SetShown(v) end end)
    AddToggle(page, "Animate the button ring",
        "Your other addon buttons swirl out of the Red Book button when you right-click it, and swirl back in when you close it.",
        function() return DB().buttonBagAnim ~= false end,
        function(v) DB().buttonBagAnim = v end)
    AddToggle(page, "The J key opens The Red Book instead of Blizzard's guild window",
        "Whatever key you have set for Guild & Communities (J unless you changed it) toggles the Red Book. Turn this off to get Blizzard's guild window back on that key; the guild button on the micro menu always opens Blizzard's window.",
        function() return DB().guildKeyOpensBook ~= false end,
        function(v) DB().guildKeyOpensBook = v; if ns.ApplyGuildKey then ns.ApplyGuildKey() end end)
    AddToggle(page, "Fill in the name when I press Invite Member in the guild invite helper",
        "Invite to Guild opens a small helper. Its second step presses the game's own Invite Member button for you, and Red Book then types the player's name into the game's name box. On (default): the name is filled in. Off: the box opens empty and you use Copy Name and paste. Turn it off if the game ever refuses the invite with 'Action was blocked' after the name was filled in.",
        function() return DB().guildInviteFill ~= false end,
        function(v) DB().guildInviteFill = v end)
    AddButtons(page, {
        { text = "Put the buttons back by the minimap", width = 260, fn = function()
            if ns.CreateMinimapButton then ns.CreateMinimapButton() end
            DB().minimapEnabled = true
            if ns.ResetLauncherPosition then ns.ResetLauncherPosition() end
        end },
    })
    Note(page, "|cff8e887eUse this if you cannot find the round Red Book button. You can also type /redbook reset, which also re-centers the book.|r")
    AddToggle(page, "Hide Zone Discoveries in Chronicles",
        "Keeps the journal for the good stuff: boss kills, loot and memories instead of every new zone.",
        function() return DB().hideZoneDiscoveries end,
        function(v)
            DB().hideZoneDiscoveries = v
            ns.chronicleHideZone = v
            if ns.bookFrame and ns.bookFrame:IsShown() and not ns.bookFrame.compact then ns.bookFrame:RefreshPages() end
        end)
    Heading(page, "PvP flag")
    AddToggle(page, "Show a red badge when I am PvP flagged",
        "A small red badge with your faction emblem appears beside the Red Book button while you are flagged (for example after a city guard attacks you), with the flag timer under it. Click it to switch PvP off.",
        function() return DB().pvpBadge ~= false end,
        function(v) DB().pvpBadge = v; if ns.UpdatePvPBadge then ns.UpdatePvPBadge() end end)
    AddToggle(page, "Tell me in chat when my PvP flag turns on or off",
        "Prints one line when you become flagged and one when the flag ends, so you notice even if the badge is hidden.",
        function() return DB().pvpChat ~= false end,
        function(v) DB().pvpChat = v end)
    AddButtons(page, {
        { text = "Turn PvP off now", width = 160, fn = function() if ns.TurnPvPOff then ns.TurnPvPOff() end end },
    })
    Note(page, "|cff8e887eThe game never drops a flag instantly after PvP combat or a guard attack: switching PvP off starts a short wait, and the badge counts it down. You can also type /rbpvp off.|r")
    Heading(page, "Leaderboards and level-ups")
    AddToggle(page, "Share my statistics with the guild",
        "Your own numbers from the character sheet's Statistics page (kills, deaths, quests, gold and so on) are shared with guildmates who run the Red Book so you appear on their Leaderboards. Only your own numbers are ever sent. Turn it off and your row disappears from their boards; you can still see everyone else's.",
        function() return not ns.Lead or ns.Lead.Sharing() end,
        function(v) if ns.Lead then ns.Lead.SetSharing(v) end; if ns.RefreshLeaderboardView then ns.RefreshLeaderboardView() end end)
    AddToggle(page, "Show the Top 10 on the Hearth page",
        "A small Top 10 of the first Leaderboard board under the online list on the Hearth page. It hides itself on a short window to leave room for the rest.",
        function() return not ns.Lead or ns.Lead.HearthOn() end,
        function(v)
            DB().lead = DB().lead or {}
            DB().lead.hearth = v
            if ns.bookFrame and ns.bookFrame:IsShown() and not ns.bookFrame.compact then ns.bookFrame:RefreshPages() end
        end)
    AddToggle(page, "Show a Congrats card when a guildmate gains a level",
        "A small card appears at the top of the screen with a Congrats! button. It posts one of your own friendly lines to guild chat, and only when you click it. Nothing is ever sent by itself. Off: no cards.",
        function() return not ns.LevelUp or ns.LevelUp.Enabled() end,
        function(v) DB().congrats = v; if not v and ns.LevelUp then ns.LevelUp.HideAll() end end)
    AddToggle(page, "Tell guildmates when I level up",
        "When you gain a level, guildmates who run the Red Book are told straight away so their Congrats card appears at once instead of up to a minute later. Off: they only notice when the guild list updates.",
        function() return not ns.LevelUp or ns.LevelUp.AnnounceOn() end,
        function(v) DB().levelAnnounce = v end)
    AddButtons(page, {
        { text = "Edit Congrats messages", width = 180, fn = function() ns.ShowForm("CONGRATS_MESSAGES") end },
        { text = "Show a sample card", width = 160, fn = function() if ns.LevelUp then ns.LevelUp.ShowSample() end end },
    })
    Heading(page, "Help")
    AddToggle(page, "Show the tutorial at every login",
        "New characters always see the tutorial once. Turn this on to see it at every login, for example while you are learning the addon.",
        function() return ns.TutorialEveryLogin and ns.TutorialEveryLogin() end,
        function(v) if ns.SetTutorialEveryLogin then ns.SetTutorialEveryLogin(v) end end)
    local helpButtons = {
        { text = "Replay tutorial", fn = function() if ns.ShowTutorial then ns.ShowTutorial(1, true) end end },
    }
    if IsInGuild and IsInGuild() and ns.IsOfficer and ns.IsOfficer() then
        helpButtons[#helpButtons + 1] = { text = "Officer tour", fn = function() if ns.ShowTutorial then ns.ShowTutorial(1, true, "OFFICER") end end }
    end
    helpButtons[#helpButtons + 1] = { text = "Sync Guild History", fn = function() if ns.RequestHistorySync then ns.RequestHistorySync() end end }
    AddButtons(page, helpButtons)
    Note(page, "|cff8e887eSync Guild History asks the officers who are online to send you their saved DKP, bank and history. Nothing is deleted.|r")
end

local function BuildChat(page)
    Heading(page, "Red Book chat window")
    AddToggle(page, "Keep Blizzard chat hidden when Red Book chat is minimized / closed",
        "Red Book chat and Blizzard's chat are never shown together: opening Red Book chat (or the book's Chat page) hides Blizzard's. Off (default): when you minimize Red Book chat to its title bar, or close it with Escape or the Red Book button, Blizzard's chat comes back. On: Blizzard's chat stays hidden; Enter or / reopens Red Book chat so you can still type. (/rbchat blizzard off lets both show at once.)",
        function() return ChatCfg().keepBlizzardHidden == true end,
        function(v) ChatCfg().keepBlizzardHidden = v; if ns.ApplyBlizzardChatVisibility then ns.ApplyBlizzardChatVisibility() end end)
    AddToggle(page, "Show the friends and guild member list in the chat window",
        "A pane to the left of the rooms with your friends first, then every guild member (online first). Without a guild it shows just your friends. Click a name to message them, right-click for Invite to Group, Invite to Guild and more. The window widens when it opens and narrows when it closes. You can also hide it with the people button in the window's banner.",
        function() return ChatCfg().showMembers ~= false end,
        function(v) if ns.SetChatMembersShown then ns.SetChatMembersShown(v, true) else ChatCfg().showMembers = v end end)
    AddToggle(page, "Heartbeat glow for direct messages",
        "A pink double-beat glow on the sender's row, the Direct Messages header, the Red Book button and the window banner while a whisper is waiting, so you notice someone is trying to reach you.",
        function() return DB().chatHeartbeatDM ~= false end,
        function(v) DB().chatHeartbeatDM = v; if ns.RefreshChatWindow then ns.RefreshChatWindow() end end)
    AddToggle(page, "Soft glow for channels with new messages",
        "A slow golden glow on guild channels and public feeds that have unread messages. The counts always show; this only adds the glow.",
        function() return DB().chatPulseRooms ~= false end,
        function(v) DB().chatPulseRooms = v; if ns.RefreshChatWindow then ns.RefreshChatWindow() end end)
    AddToggle(page, "Show timestamps",
        "Puts the time on every message card.",
        function() return not ChatCfg().hideTimestamps end,
        function(v) ChatCfg().hideTimestamps = not v; if ns.RefreshChatWindow then ns.RefreshChatWindow() end end)
    AddToggle(page, "Lock the window in place",
        "Stops the window from being moved or resized by accident.",
        function() return ChatCfg().locked end,
        function(v) ChatCfg().locked = v; if ns.ApplyChatWindowLock then ns.ApplyChatWindowLock() end end)
    Heading(page, "Opening, closing and Blizzard's chat")
    AddToggle(page, "Open Red Book chat when you log in",
        "Red Book chat is the front door: the Red Book button opens and closes it, and the book opens from the book button inside it (or Shift-click the Red Book button, /redbook or /rbook). Turn this off to start each session with the chat closed, or as you left it.",
        function() return ChatCfg().openAtLogin ~= false end,
        function(v) ChatCfg().openAtLogin = v end)
    AddToggle(page, "Escape closes the chat window",
        "Escape steps down one level at a time: the book closes to the chat window, then the chat window closes to the Red Book button. Turn this off if you want Escape to open the game menu while the chat window is up.",
        function() return ChatCfg().escapeClosesChat ~= false end,
        function(v) ChatCfg().escapeClosesChat = v; if ns.UpdateEscapeProxy then ns.UpdateEscapeProxy() end end)
    Heading(page, "Messages")
    AddToggle(page, "Show other players' crafting in the # system room",
        "Off (default): the system room keeps your own crafting but leaves out the \"Name creates [Item]\" lines of everyone around you, which flood it in a busy city. On: show them all, like Blizzard's chat.",
        function() return DB().chatSystemCrafting == true end,
        function(v) DB().chatSystemCrafting = v end)
    AddToggle(page, "Hover and click links in chat messages",
        "Item, spell and quest links in the message text show their tooltip when you hover them and open when you click (Shift-click puts them in your chat bar). Turn it off if links ever look wrong; they then show as plain colored text. Takes effect as messages redraw.",
        function() return DB().chatInlineLinks ~= false end,
        function(v) DB().chatInlineLinks = v; ns.linkFramesBroken = nil; if ns.RefreshChatWindow then ns.RefreshChatWindow() end end)
    AddToggle(page, "Play a sound for new messages",
        "A short sound when a new chat message arrives in a room you are not looking at.",
        function() return DB().chatSoundEnabled ~= false and CharDB().chatAlertSound ~= false end,
        function(v) DB().chatSoundEnabled = v; CharDB().chatAlertSound = v end)
    Heading(page, "Window look")
    AddChoice(page, "Background opacity", "How solid the chat window is. Lower lets you see the game behind it.",
        { { text = "60%", value = 0.60 }, { text = "75%", value = 0.75 }, { text = "92%", value = 0.92 }, { text = "100%", value = 1.0 } },
        function() return ChatCfg().alpha or 0.92 end,
        function(v) ChatCfg().alpha = v; if ns.ApplyChatWindowAppearance then ns.ApplyChatWindowAppearance() end end)
    AddChoice(page, "Window size", "Scales the whole chat window up or down.",
        { { text = "85%", value = 0.85 }, { text = "100%", value = 1.0 }, { text = "115%", value = 1.15 }, { text = "130%", value = 1.30 } },
        function() return ChatCfg().scale or 1 end,
        function(v) ChatCfg().scale = v; if ns.ApplyChatWindowAppearance then ns.ApplyChatWindowAppearance() end end)
end

-- The Vortex: bars as hubs in the Red Book button ring (RedBook_Vortex.lua).
local function BuildVortex(page)
    local V = ns.Vortex
    Heading(page, "Button ring")
    if not V then
        Note(page, "|cff8e887eThe Vortex is not loaded. Close the game completely and start it again once so the new file is picked up.|r")
        return
    end
    local function Opt(key) return function() return V.Options()[key] end end
    AddToggle(page, "Put all addon buttons in their own ring (the Addons hub)",
        "On (default): the main ring holds only hubs - Addons, the Menu Bar and any bars you added - and the addon buttons roll out of the Addons hub like any other bar. Off: every addon button sits in the main ring itself, as before.",
        function() return V.AddonHubEnabled() end,
        function(v)
            V.Options().addonHub = v
            if ns.buttonBag and ns.buttonBag:IsShown() and ns.LayoutButtonBag then ns.LayoutButtonBag() end
        end)
    AddToggle(page, "Keep the ring open after I click a button",
        "Off (default): clicking a button in the ring, or in a bar's own ring, does what the real button does and closes the rings. On: the rings stay open so you can click several buttons in a row.",
        function() return V.Options().stayOpen == true end,
        function(v) V.Options().stayOpen = v end)
    AddToggle(page, "Allow the ring to open in combat",
        "Off (default): the ring stays closed in combat and closes if combat starts while it is open, so it never covers your view. Be careful turning it on: the game blocks some buttons in combat (for example some panels), and they will do nothing when clicked.",
        function() return V.Options().ringInCombat == true end,
        function(v) V.Options().ringInCombat = v end)
    AddToggle(page, "Show the + button in the ring",
        "A + at the end of the ring starts adding a bar: hover over any button of a bar on screen and press Enter. You can also Shift-right-click the Red Book button, or type /rbvortex add FrameName.",
        function() return V.Options().showAdd ~= false end,
        function(v) V.Options().showAdd = v; if ns.buttonBag and ns.buttonBag:IsShown() and ns.LayoutButtonBag then ns.LayoutButtonBag() end end)
    AddButtons(page, {
        { text = "Add a bar...", width = 140, fn = function() if modal then modal:Hide() end V.StartPick() end },
    })
    if V.LegacyAvailable and V.LegacyAvailable() then
        AddButtons(page, {
            { text = "Use my old shared settings", width = 230, fn = function()
                if V.UseLegacy() then print("|cffd9383a[The Red Book]|r Your earlier button ring settings are now on this character.") end
            end },
        })
        Note(page, "|cff8e887eThe ring settings are saved per character now. Before this update they were shared by every character; that set is still saved, and this button copies it onto this character (replacing what is here).|r")
    end

    local function BarToggles(prefix, getKey, noun)
        AddToggle(page, "Show " .. prefix .. " as a hub in the ring",
            "A hub icon at the end of the Red Book button ring. Click it and the bar's buttons swirl out into a ring of their own; each one does what the real button does.",
            function() local key = getKey(); return key and V.GetCfg(key).hub end,
            function(v) local key = getKey(); if key then V.SetOption(key, "hub", v) end end)
        AddToggle(page, "Show the original " .. noun .. " out of combat",
            "Off makes the original bar invisible and click-through while you are not in combat; the copies in the ring still work. The bar is only made transparent, never moved or removed.",
            function() local key = getKey(); return key and V.GetCfg(key).showOut ~= false end,
            function(v) local key = getKey(); if key then V.SetOption(key, "showOut", v) end end)
        AddToggle(page, "Show the original " .. noun .. " in combat",
            "Same switch for combat. Turn the bar off here and on above to have it only while you are out of combat, or the other way round.",
            function() local key = getKey(); return key and V.GetCfg(key).showIn ~= false end,
            function(v) local key = getKey(); if key then V.SetOption(key, "showIn", v) end end)
    end

    for _, def in ipairs(V.Builtins()) do
        Heading(page, def.name)
        local key = def.key
        BarToggles("the " .. def.name, function() return key end, def.name)
    end

    Heading(page, "Bars you added")
    Note(page, "|cff8e887eBars you add show up here (up to 8), each with its own switches. Add one with the button above, the + in the ring, or /rbvortex add FrameName.|r")
    local slots = {}
    for i = 1, 8 do
        local slot = { widgets = {} }
        local heading, line = Heading(page, "Added bar " .. i)
        slot.heading = heading
        slot.widgets[#slot.widgets + 1] = heading
        slot.widgets[#slot.widgets + 1] = line
        local function keyOf() local entry = V.CustomList()[i]; return entry and entry.key end
        local function Capture(box, description)
            slot.widgets[#slot.widgets + 1] = box
            slot.widgets[#slot.widgets + 1] = description
        end
        Capture(AddToggle(page, "Show this bar as a hub in the ring",
            "A hub icon in the ring that opens this bar's buttons as a ring of their own.",
            function() local key = keyOf(); return key and V.GetCfg(key).hub end,
            function(v) local key = keyOf(); if key then V.SetOption(key, "hub", v) end end))
        Capture(AddToggle(page, "Show the original bar out of combat",
            "Off makes the original bar invisible and click-through out of combat; the ring copies still work.",
            function() local key = keyOf(); return key and V.GetCfg(key).showOut ~= false end,
            function(v) local key = keyOf(); if key then V.SetOption(key, "showOut", v) end end))
        Capture(AddToggle(page, "Show the original bar in combat",
            "The same switch for combat.",
            function() local key = keyOf(); return key and V.GetCfg(key).showIn ~= false end,
            function(v) local key = keyOf(); if key then V.SetOption(key, "showIn", v) end end))
        local remove = ns.MakeFlatBtn(page, 160, 26, "Remove from the ring", "|cffff6666")
        remove:SetPoint("TOPLEFT", 4, -page.y)
        remove:SetScript("OnClick", function() local key = keyOf(); if key then V.RemoveCustom(key) end end)
        page.y = page.y + 36
        slot.widgets[#slot.widgets + 1] = remove
        slots[i] = slot
    end
    local function RefreshSlots()
        local list = V.CustomList()
        for i, slot in ipairs(slots) do
            local entry = list[i]
            slot.heading:SetText(entry and ("|cffd4af37" .. entry.name .. "|r |cff77736a(" .. entry.frameName .. ")|r") or "")
            for _, widget in ipairs(slot.widgets) do widget:SetShown(entry ~= nil) end
        end
    end
    page.refreshers[#page.refreshers + 1] = RefreshSlots
    ns.RefreshVortexSettings = function()
        if modal and pages.VORTEX and modal:IsShown() then
            for _, refresh in ipairs(pages.VORTEX.refreshers) do refresh() end
        end
    end
end

local function BuildGuild(page)
    Heading(page, "Guild chat announcements")
    AddToggle(page, "Post milestones & DKP in /g",
        "Lets Red Book announce milestones and DKP changes in guild chat so everyone sees them.",
        function() return DB().announceGuild end,
        function(v) DB().announceGuild = v end)
    AddToggle(page, "Auto-welcome new recruits in /g",
        "Posts a friendly welcome in guild chat when someone joins.",
        function() return DB().autoWelcome end,
        function(v) DB().autoWelcome = v end)
    Note(page, "|cff8e887eEveryone in the guild who runs Red Book keeps their own copy of these choices.|r")
    Heading(page, "Guild bank and giving")
    AddToggle(page, "Remind me about welcome packs when someone joins",
        "Officers only: prints a chat line when a new member joins, pointing you to Bank > Welcome Packs where you can queue a starter pack from what the guild bank holds.",
        function() return DB().givePackReminder ~= false end,
        function(v) DB().givePackReminder = v end)
    AddToggle(page, "Thank-you notes also give Kudos",
        "When you name someone on the thank-you wall, they also get a Kudos entry in their folder, which counts toward the Kudos on their member page.",
        function() return DB().giveThanksKudos ~= false end,
        function(v) DB().giveThanksKudos = v end)
    AddToggle(page, "Show the generosity board to members",
        "The ranked list of givers on Bank > Gifts. Turn it off if you would rather not rank people; officers always see it. Anonymous gifts are never shown by name.",
        function() return DB().giveShowBoard ~= false end,
        function(v) DB().giveShowBoard = v; if ns.RefreshGivingView then ns.RefreshGivingView() end end)
    Heading(page, "Officer standing")
    AddToggle(page, "Alert me when a banned player joins",
        "Officers only: prints a red chat line the moment someone on the ban list (or a listed alt of theirs) joins the guild, with the reason it was listed.",
        function() return DB().standingJoinAlert ~= false end,
        function(v) DB().standingJoinAlert = v end)
    AddToggle(page, "Remind me when a trial is ending",
        "Officers only: at login, prints a chat line for every trial with two days or less left, or already overdue, so nobody is forgotten. See Roster > Standing.",
        function() return DB().standingReminders ~= false end,
        function(v) DB().standingReminders = v end)
end

local function BuildLook(page)
    Heading(page, "Style")
    AddToggle(page, "Rounded corners and glossy buttons",
        "Turn off for the flat square look. This one needs a /reload (button below) to fully apply.",
        function() return DB().uiStyle ~= "square" end,
        function(v) DB().uiStyle = v and "round" or "square" end)
    AddButtons(page, { { text = "Reload the UI now", fn = function() ReloadUI() end, color = "|cff44ff88" } })
    Heading(page, "Banner")
    local label = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 4, -page.y)
    label:SetText("|cffcfc7afCustom banner texture path or name|r")
    local edit = CreateFrame("EditBox", nil, page, "BackdropTemplate")
    edit:SetPoint("TOPLEFT", 4, -(page.y + 20)); edit:SetSize(330, 28)
    ns.Form.StyleInput(edit)
    edit:SetAutoFocus(false)
    edit:SetText(strtrim(tostring(CharDB().customBanner or "")))
    local apply = ns.MakeFlatBtn(page, 100, 28, "Apply", "|cff44ff88")
    apply:SetPoint("TOPLEFT", 344, -(page.y + 20))
    apply:SetScript("OnClick", function()
        CharDB().customBanner = strtrim(edit:GetText() or "")
        if ns.bookFrame and ns.bookFrame.banner then
            ns.bookFrame.banner:SetTexture(ns.GetHeaderBannerPath())
            ns.ApplyHeaderBannerCrop(ns.bookFrame.banner)
        end
    end)
    page.refreshers[#page.refreshers + 1] = function() edit:SetText(strtrim(tostring(CharDB().customBanner or ""))) end
    page.y = page.y + 58
    Note(page, "|cff8e887eLeave it empty to use the default banner. The gold banner button in the book header can request a custom one.|r")
end

local COMMANDS = {
    { "/redbook", "open or close the book (also /rbook; /rb works unless another addon such as ForeverBuffs uses it). /redbook reset puts the buttons and the book back in view" },
    { "/rbchat", "the floating chat window (blizzard on|off, lock, reset)" },
    { "/rbtutorial", "replay the tutorial (on, off, reset)" },
    { "/rbpvp", "are you PvP flagged? (/rbpvp off switches PvP off)" },
    { "/rbdiag", "copy a diagnostics report to send to the author (clear empties the error log)" },
    { "/rbstyle", "round or square look" },
    { "/rbaddons", "other addons that fight over the same screen space" },
    { "/rbtour", "check every page for layout problems" },
    { "/rbreagent", "which tradeskills use an item" },
    { "/rbbank", "guild bank tools (/rbbank sample previews the bank and its social tabs with sample data)" },
    { "/rbgive", "open Bank > Gifts: generosity, needs, hand-outs, drives and welcome packs" },
    { "/rbstand", "officers: ban list, discipline and trials (/rbstand discipline, /rbstand trials)" },
    { "/rbdkp", "DKP commands" },
    { "/rbbday", "birthdays" },
    { "/rbalts", "link your alts" },
    { "/rblootprobe", "check that master loot is detected" },
    { "/rbcalprobe", "check the in-game calendar link" },
}

local function CountKeys(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

local function BuildAbout(page)
    Heading(page, "The Red Book")
    AddButtons(page, {
        { text = "Copy diagnostics", width = 140, fn = function()
            if ns.BuildDiagnostics and ns.ShowCopyTextFrame then
                ns.ShowCopyTextFrame(ns.BuildDiagnostics(), "Red Book diagnostics - Ctrl+C to copy and send")
            end
        end },
        { text = "Other Addons...", width = 140, fn = function() if ns.ShowAddonManager then ns.ShowAddonManager() end end },
    })
    page.aboutText = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    page.aboutText:SetPoint("TOPLEFT", 4, -page.y)
    page.aboutText:SetWidth(DESC_WIDTH + 29)
    page.aboutText:SetJustifyH("LEFT"); page.aboutText:SetJustifyV("TOP"); page.aboutText:SetWordWrap(true)
    page.aboutText:SetSpacing(2)
    page.aboutBase = page.y
    page.refreshers[#page.refreshers + 1] = function()
        local db = DB()
        local gold, grey = "|cffe5b84b", "|cff9a9488"
        local out = {}
        local function add(line) out[#out + 1] = line end
        add(gold .. "Version " .. Version() .. "|r  " .. grey .. "by Big Cahouna & AI|r")
        add("A guild home inside the game: a shared journal, chat, raid planner, DKP and loot, crafters, bank and more, kept in sync between guildmates who run it.")
        add("")
        add(gold .. "You|r")
        add((ns.GetPlayerFullName and ns.GetPlayerFullName() or UnitName("player")) .. "  " .. grey .. "-|r  " .. (ns.GetGuildLabel and ns.GetGuildLabel() or "")
            .. "  " .. grey .. "-|r  " .. (ns.GetGuildRank and ns.GetGuildRank() or "")
            .. " [" .. ((ns.IsDKPOfficer and ns.IsDKPOfficer()) and "Officer Tools" or "Member Tools") .. "]")
        add("")
        add(gold .. "What is saved on this account|r")
        local messages = 0
        for _, list in pairs(db.chatHistory or {}) do messages = messages + #list end
        add("- " .. #(db.entries or {}) .. " Chronicle entries")
        add("- " .. CountKeys(db.dkp) .. " members with DKP, " .. #(db.dkpAuditLog or {}) .. " audit log lines")
        add("- " .. CountKeys(db.crafters) .. " crafters and " .. CountKeys(db.reagentIndex) .. " reagents indexed")
        add("- " .. messages .. " chat messages across your rooms")
        add("Everything stays on your computer except what Red Book shares with guildmates through the hidden addon channel.")
        if ns.PeerBuildSummary then
            local total, newer, older = ns.PeerBuildSummary()
            add("- " .. total .. " guildmates seen running Red Book lately (" .. newer .. " on a newer build, " .. older .. " on an older one)")
        end
        add("- " .. #(db.errorLog or {}) .. " Red Book Lua errors logged (/rbdiag shows them)")
        add("")
        add(gold .. "Slash commands|r")
        for _, c in ipairs(COMMANDS) do add(gold .. c[1] .. "|r " .. grey .. "- " .. c[2] .. "|r") end
        page.aboutText:SetText(table.concat(out, "\n"))
        page.height = page.aboutBase + (page.aboutText:GetStringHeight() or 300) + 70
    end
    page.y = page.aboutBase + 400
    page.dynamicHeight = true
end

local BUILDERS = { GENERAL = BuildGeneral, CHAT = BuildChat, VORTEX = BuildVortex, GUILD = BuildGuild, LOOK = BuildLook, ABOUT = BuildAbout }

-- /rbtour lints every Settings page too.
ns.tourExtras = ns.tourExtras or {}
for _, tab in ipairs(TAB_ORDER) do
    table.insert(ns.tourExtras, {
        name = "Settings > " .. tab.label,
        open = function() ns.CreateSettingsModal(tab.key) end,
        frame = function() return modal end,
    })
end

local function SelectTab(key)
    if not modal then return end
    modal.current = key
    for tabKey, button in pairs(tabs) do
        local active = tabKey == key
        button.active = active
        button:SetBackdropColor(active and 0.19 or 0.105, active and 0.145 or 0.115, active and 0.075 or 0.135, 1)
        button:SetBackdropBorderColor(active and ns.Palette.gold.r or ns.Palette.border.r,
            active and ns.Palette.gold.g or ns.Palette.border.g, active and ns.Palette.gold.b or ns.Palette.border.b, 1)
    end
    for pageKey, page in pairs(pages) do page:SetShown(pageKey == key) end
    local page = pages[key]
    for _, refresh in ipairs(page.refreshers) do refresh() end
    local height = page.dynamicHeight and page.height or page.y
    modal.child:SetHeight(math.max(modal.scroll:GetHeight() or 1, height + 20))
    modal.scroll:SetVerticalScroll(0)
    if modal.scroll.redBookRefreshScrollbar then modal.scroll:redBookRefreshScrollbar() end
end

local function Build()
    ns.InitDB()
    modal = ns.MakeFlatBox(UIParent, ns.Palette.canvas.r, ns.Palette.canvas.g, ns.Palette.canvas.b, 1,
        ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
    _G["RedBookSettingsFrame"] = modal
    modal:SetSize(W, H)
    modal:SetPoint("CENTER")
    modal:SetFrameStrata("FULLSCREEN_DIALOG")
    modal:SetClampedToScreen(true)
    modal:SetMovable(true); modal:EnableMouse(true); modal:RegisterForDrag("LeftButton")
    modal:SetScript("OnDragStart", modal.StartMoving)
    modal:SetScript("OnDragStop", modal.StopMovingOrSizing)
    tinsert(UISpecialFrames, "RedBookSettingsFrame")

    modal.banner = ns.BuildBanner(modal, { height = BANNER_H, title = "Red Book Settings", close = function() modal:Hide() end })
    modal:SetScript("OnShow", function()
        modal.banner.sub:SetText("|cff9a9488Version " .. Version() .. "  |  changes apply the moment you click|r")
    end)

    local top = BANNER_H + 18
    for i, tab in ipairs(TAB_ORDER) do
        local button = ns.MakeFlatBtn(modal, TAB_W - 6, 30, "|T" .. tab.icon .. ":14:14:0:0:64:64:5:59:5:59|t  " .. tab.label, "|cfff0e2c6")
        button:SetPoint("TOPLEFT", 12, -(top + (i - 1) * 36))
        button:SetScript("OnClick", function() SelectTab(tab.key) end)
        tabs[tab.key] = button
    end

    local otherAddons = ns.MakeFlatBtn(modal, TAB_W - 6, 28, "Other Addons...", "|cffe5b84b")
    otherAddons:SetPoint("BOTTOMLEFT", 12, 14)
    otherAddons:SetScript("OnClick", function() if ns.ShowAddonManager then ns.ShowAddonManager() end end)

    modal.scroll = CreateFrame("ScrollFrame", nil, modal)
    modal.scroll:SetPoint("TOPLEFT", TAB_W + 18, -top)
    modal.scroll:SetPoint("BOTTOMRIGHT", -14, 52)
    modal.scroll:EnableMouseWheel(true)
    modal.child = CreateFrame("Frame", nil, modal.scroll)
    modal.child:SetSize(W - TAB_W - 60, 600)
    modal.scroll:SetScrollChild(modal.child)
    ns.StyleScrollFrame(modal.scroll)

    for _, tab in ipairs(TAB_ORDER) do
        local page = CreateFrame("Frame", nil, modal.child)
        page:SetPoint("TOPLEFT"); page:SetPoint("TOPRIGHT")
        page:SetHeight(900)
        page.y, page.refreshers = 6, {}
        pages[tab.key] = page
        BUILDERS[tab.key](page)
        page:Hide()
    end

    local close = ns.MakeFlatBtn(modal, 100, 28, "Close", "|cffd8cfc0")
    close:SetPoint("BOTTOMRIGHT", -14, 14)
    close:SetScript("OnClick", function() modal:Hide() end)
    modal:Hide()
end

-- pageKey is optional: GENERAL, CHAT, GUILD, LOOK or ABOUT.
function ns.CreateSettingsModal(pageKey)
    if not modal then Build() end
    modal:Show()
    modal:Raise()
    SelectTab(pageKey or modal.current or "GENERAL")
    return modal
end
