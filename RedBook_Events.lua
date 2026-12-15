local addonName, ns = ...
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("ENCOUNTER_END"); ev:RegisterEvent("CHAT_MSG_ADDON"); ev:RegisterEvent("CHAT_MSG_SYSTEM")
ev:RegisterEvent("CHAT_MSG_LOOT"); ev:RegisterEvent("ZONE_CHANGED_NEW_AREA"); ev:RegisterEvent("CHAT_MSG_CHANNEL")
ev:RegisterEvent("CHAT_MSG_GUILD"); ev:RegisterEvent("CHAT_MSG_OFFICER")
pcall(ev.RegisterEvent, ev, "CLUB_MESSAGE_ADDED")
ev:RegisterEvent("GUILDBANKFRAME_OPENED"); ev:RegisterEvent("GUILDBANKBAGSLOTS_CHANGED")
ev:RegisterEvent("TRADE_SKILL_SHOW")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" and (...) == addonName then
        ns.InitDB()
        if ns.ScanKnownProfessions then ns.ScanKnownProfessions() end
        local f = ns.CreateBookUI(); ns.AttachPageRenderer(f)
        print("|cffd9383a[The Red Book]|r v11.0 loaded! Type |cffe5b84b/rb|r or click the minimap book.")
    elseif event == "PLAYER_LOGIN" then
        if ns.ScanKnownProfessions then ns.ScanKnownProfessions() end
        if ns.BroadcastPresence then
            C_Timer.After(1, function()
                ns.BroadcastPresence(RedBookDB.playerPresence or "ONLINE")
            end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.InitDB()
        if not ns._redBookRecapScheduled then
            ns._redBookRecapScheduled = true
            if C_Timer and C_Timer.After then
                C_Timer.After(1.5, function()
                    if ns.ShowLoginRecap then ns.ShowLoginRecap() end
                end)
            elseif ns.ShowLoginRecap then
                ns.ShowLoginRecap()
            end
        end
        if not ns._foundingPopupScheduled then
            ns._foundingPopupScheduled = true
            if C_Timer and C_Timer.After then
                C_Timer.After(3.0, function()
                    if IsInGuild() and ns.IsOfficer() and not RedBookDB.guildFounding and ns.ShowFoundingPopup then
                        ns.ShowFoundingPopup()
                    end
                end)
                C_Timer.After(4.5, function()
                    if ns.RegisterAccountChar then ns.RegisterAccountChar() end
                    if ns.ShouldPromptAlts and ns.ShouldPromptAlts() and not (ns.foundingPopup and ns.foundingPopup:IsShown()) then
                        ns.ShowAltsPopup(false)
                    end
                end)
            end
        end
    elseif event == "PLAYER_LOGOUT" then
        if ns.RegisterAccountChar then ns.RegisterAccountChar() end
        RedBookCharDB = RedBookCharDB or {}
        RedBookCharDB.lastSeenChronicle = time()
    elseif event == "TRADE_SKILL_SHOW" then
        if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
            local info = C_TradeSkillUI.GetBaseProfessionInfo()
            if type(info) == "table" and info.professionName and info.professionName ~= "" then
                ns.activeCraftProfName = info.professionName
            end
        end
        if not ns.activeCraftProfName and C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillLine then
            local a, b = C_TradeSkillUI.GetTradeSkillLine()
            if type(a) == "table" and a.professionName then ns.activeCraftProfName = a.professionName
            elseif type(b) == "string" and b ~= "" then ns.activeCraftProfName = b
            elseif type(a) == "string" and a ~= "" then ns.activeCraftProfName = a end
        end
        if C_Timer and C_Timer.After and ns.ScanMyProfessions then
            C_Timer.After(0.5, function() ns.ScanMyProfessions(false) end)
        elseif ns.ScanMyProfessions then
            ns.ScanMyProfessions(false)
        end
    elseif event == "ENCOUNTER_END" then
        ns.OnBossKilled(...)
    elseif event == "CHAT_MSG_LOOT" then
        local msg = tostring((...) or "")
        local itemLink = msg:match("(|Hitem.-|h.-|h|r)")
        if itemLink and GetItemInfo then
            local _, _, rarity = GetItemInfo(itemLink)
            if rarity and rarity >= 3 then
                ns.AddEntry("Loot", "Rare+ loot: " .. itemLink, true, true)
            end
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        local zone = GetZoneText and GetZoneText() or ""
        local subzone = GetSubZoneText and GetSubZoneText() or ""
        local place = (subzone ~= "" and subzone ~= zone) and (zone .. " - " .. subzone) or zone
        if place ~= "" and ns.IsNewDiscovery(place) then ns.AddEntry("Discover", "Discovered " .. place, false, true) end
    elseif event == "CHAT_MSG_CHANNEL" then
        local text, sender, _, channelNameString, _, _, _, channelIndex, _, _, _, guid = ...
        if ns.RememberSenderClass then ns.RememberSenderClass(sender, guid) end
        if ns.OnChannelChatMessage then ns.OnChannelChatMessage(text, sender, channelNameString, channelIndex) end
    elseif event == "CHAT_MSG_GUILD" then
        local text, sender = ...
        if ns.OnNativeGuildChat then ns.OnNativeGuildChat("guild", text, sender) end
        if ns.bookFrame and ns.bookFrame:IsShown() then
            if ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
            if ns.bookFrame.hallChatWidget and ns.bookFrame.hallChatWidget.Refresh then ns.bookFrame.hallChatWidget:Refresh() end
            if ns.mainPage == "CAMP_FIRE" and ns.currentFilter == "HOME" and ns.RefreshHallView then ns.RefreshHallView(ns.bookFrame) end
        end
    elseif event == "CLUB_MESSAGE_ADDED" then
        if ns.OnClubMessage then ns.OnClubMessage(...) end
    elseif event == "CHAT_MSG_OFFICER" then
        local text, sender = ...
        if ns.OnNativeGuildChat then ns.OnNativeGuildChat("officers", text, sender) end
        if ns.bookFrame and ns.bookFrame:IsShown() then
            if ns.RefreshChatView then ns.RefreshChatView(ns.bookFrame) end
            if ns.bookFrame.hallChatWidget and ns.bookFrame.hallChatWidget.Refresh then ns.bookFrame.hallChatWidget:Refresh() end
        end
    elseif event == "GUILDBANKFRAME_OPENED" or event == "GUILDBANKBAGSLOTS_CHANGED" then
        if ns.ScanGuildBank then ns.ScanGuildBank(event == "GUILDBANKFRAME_OPENED") end
        if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "BANK" and ns.RefreshBankView then
            ns.RefreshBankView(ns.bookFrame)
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        local msg = tostring((...) or "")
        local joined = msg:match("^(.+) has joined the guild%.$")
        if joined then
            local clean = ns.CleanName(joined)
            ns.AddEntry("Guild Roster", clean .. " joined " .. ns.GetGuildLabel(), false, true, clean)
            if ns.CheckFoundingJoin then ns.CheckFoundingJoin(clean, time()) end
            if ns.Giving and ns.Giving.OnMemberJoined then ns.Giving.OnMemberJoined(clean) end
            if ns.Standing and ns.Standing.OnMemberJoined then ns.Standing.OnMemberJoined(clean) end
            if RedBookDB.autoWelcome and IsInGuild() then SendChatMessage("Welcome to " .. ns.GetGuildLabel() .. ", " .. clean .. "!", "GUILD") end
        end
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, msg, dist, sender = ...
        if prefix == ns.SYNC_PREFIX then
            local kind, p1, p2, p3, p4 = strsplit("|", tostring(msg or ""), 5)
            if kind == "CALL" and ns.OnTroopSync then
                ns.OnTroopSync(kind, sender, p1, p2, p3, p4)
            elseif kind == "ENLIST" and ns.OnTroopSync then
                ns.OnTroopSync(kind, sender, p1, p2, p3, p4)
            elseif (kind == "RULE_SET" or kind == "RULE_DELETE" or kind == "RULE_RESET") and ns.OnGuildRuleSync then
                ns.OnGuildRuleSync(sender, kind, p1, p2, p3)
            elseif kind == "FOUNDING" and ns.OnFoundingSync then
                ns.OnFoundingSync(sender, p1, p2)
            elseif kind == "ALTS" and ns.OnAltsSync then
                ns.OnAltsSync(sender, p1, p2)
            elseif kind == "NOTICE_POST" and ns.OnNoticeSync then
                ns.OnNoticeSync(sender, p1, p2, p3, p4)
            elseif (kind == "POLL_START" or kind == "POLL_VOTE") and ns.OnPollSync then ns.OnPollSync(kind, sender, p1, p2, p3, p4)
            elseif kind == "DKP_RULES" and ns.OnDKPRulesSync then ns.OnDKPRulesSync(msg, sender)
            elseif kind == "CRAFT_PROF" and ns.OnCrafterProfessionSync then ns.OnCrafterProfessionSync(p1, p2, p3, p4)
            elseif (kind == "CRAFT" or kind == "CRAFTLINK") and ns.OnCrafterSync then ns.OnCrafterSync(p1, p2, p3, kind == "CRAFTLINK")
            elseif (kind == "BANK_ITEM" or kind == "BANK_GOLD" or kind == "BANK_REQ" or kind == "BANK_REQS") and ns.OnBankSync then ns.OnBankSync(kind, sender, p1, p2, p3, p4)
            elseif (kind == "GIVE_DON" or kind == "GIVE_DRIVE" or kind == "GIVE_HAND" or kind == "GIVE_THANKS" or kind == "BANK_REQX" or kind == "BANK_REQP") and ns.OnGivingSync then ns.OnGivingSync(msg, sender)
            elseif (kind == "STAND_BAN" or kind == "STAND_ACT" or kind == "STAND_ACTR" or kind == "STAND_TRIAL") and ns.OnStandingSync then ns.OnStandingSync(msg, sender, dist)
            elseif (kind == "RAID_EVT" or kind == "RAID_RSVP" or kind == "RAID_DEL" or kind == "RAID_ATT") and ns.OnRaidSync then ns.OnRaidSync(kind, sender, p1, p2, p3, p4)
            elseif kind == "BDAY" and ns.OnBirthdaySync then ns.OnBirthdaySync(sender, p1, p2)
            elseif (kind == "FIND_POST" or kind == "FIND_REQ" or kind == "FIND_CLOSE" or kind == "FIND_ACK") and ns.OnFinderSync then ns.OnFinderSync(msg, sender)
            elseif (kind == "AUCTION_START" or kind == "BID") and ns.OnAuctionSync then ns.OnAuctionSync(kind, sender, p1, p2, p3, p4)
            elseif (kind == "LB_SET" or kind == "LB_OFF" or kind == "LB_ASK" or kind == "LB_LVL") and ns.OnLeaderSync then ns.OnLeaderSync(kind, sender, dist, p1, p2, p3, p4)
            elseif kind == "BANNER_REQ" or kind == "BANNER_REQ_DONE" then
                -- retired: banner requests were replaced by the Banner Studio (older builds may still send them)
            elseif ns.HandleAddonSync then ns.HandleAddonSync(msg, sender) end
        end
    end
end)
-- The Guild & Communities key (J by default) opens the Red Book instead of Blizzard's guild window. Override bindings cannot be
-- changed in combat, so a change that comes up then waits for the fight to end. Switch it off in Settings > General.
local guildKeyOwner = CreateFrame("Frame")
local guildKeyButton = CreateFrame("Button", "RedBookGuildKey", UIParent)
guildKeyButton:SetScript("OnClick", function() SlashCmdList["REDBOOK"]("") end)
local GUILD_KEY_ACTIONS = { "TOGGLEGUILDTAB", "TOGGLECOMMUNITIESTAB" }
function ns.ApplyGuildKey()
    if InCombatLockdown() then guildKeyOwner.pending = true; return end
    guildKeyOwner.pending = nil
    ClearOverrideBindings(guildKeyOwner)
    if RedBookDB and RedBookDB.guildKeyOpensBook == false then return end
    local bound = false
    for _, action in ipairs(GUILD_KEY_ACTIONS) do
        for _, key in ipairs({ GetBindingKey(action) }) do
            SetOverrideBindingClick(guildKeyOwner, true, key, "RedBookGuildKey")
            bound = true
        end
    end
    -- some clients name the action differently: if J itself goes to a guild / communities action, take it over
    if not bound then
        local action = GetBindingAction and GetBindingAction("J") or ""
        if action:upper():find("GUILD") or action:upper():find("COMMUNIT") then
            SetOverrideBindingClick(guildKeyOwner, true, "J", "RedBookGuildKey")
        end
    end
end
guildKeyOwner:RegisterEvent("PLAYER_LOGIN"); guildKeyOwner:RegisterEvent("UPDATE_BINDINGS"); guildKeyOwner:RegisterEvent("PLAYER_REGEN_ENABLED")
guildKeyOwner:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" and not self.pending then return end
    ns.ApplyGuildKey()
end)

SLASH_REDBOOK1 = "/redbook"; SLASH_REDBOOK2 = "/rbook"; SLASH_REDBOOK3 = "/rb"
SlashCmdList["REDBOOK"] = function(msg)
    ns.InitDB()
    local arg = strtrim(tostring(msg or "")):lower()
    -- /redbook reset puts the round buttons and the book window back in view (for when they are lost or hidden).
    if arg == "reset" or arg == "buttons" then
        if ns.CreateMinimapButton then ns.CreateMinimapButton() end
        RedBookDB.minimapEnabled = true
        if ns.ResetLauncherPosition then ns.ResetLauncherPosition() end
        RedBookDB.window = {}
        local book = ns.CreateBookUI and ns.CreateBookUI()
        if book then
            if book.compact and book.SetCompact then book:SetCompact(false) end
            book:ClearAllPoints(); book:SetPoint("CENTER")
            book:SetScale(1); book:SetSize(1040, 690)
            if ns.AttachPageRenderer then ns.AttachPageRenderer(book) end
            book:Show(); book:RefreshPages()
        end
        print("|cffe5b84b[The Red Book]|r Buttons moved next to the minimap and the book re-centered. Drag them wherever you like.")
        return
    end
    local f = ns.CreateBookUI(); ns.AttachPageRenderer(f)
    if f:IsShown() then f:Hide() else f:RefreshPages(); f:Show() end
end
