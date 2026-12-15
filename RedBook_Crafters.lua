local addonName, ns = ...

local PROFS = {
    { key = "All", icon = "Interface\\Icons\\INV_Misc_Bag_08" },
    { key = "Blacksmithing", icon = "Interface\\Icons\\Trade_BlackSmithing" },
    { key = "Tailoring", icon = "Interface\\Icons\\Trade_Tailoring" },
    { key = "Leatherworking", icon = "Interface\\Icons\\INV_Misc_ArmorKit_17" },
    { key = "Alchemy", icon = "Interface\\Icons\\Trade_Alchemy" },
    { key = "Engineering", icon = "Interface\\Icons\\Trade_Engineering" },
    { key = "Enchanting", icon = "Interface\\Icons\\Trade_Engraving" },
    { key = "Herbalism", icon = "Interface\\Icons\\INV_Misc_Flower_02" },
    { key = "Mining", icon = "Interface\\Icons\\Trade_Mining" },
    { key = "Skinning", icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
    { key = "First Aid", icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice" },
    { key = "Cooking", icon = "Interface\\Icons\\INV_Misc_Food_15" },
    { key = "Fishing", icon = "Interface\\Icons\\Trade_Fishing" }
}
local PROF_ICON_MAP = {}
for _, pr in ipairs(PROFS) do PROF_ICON_MAP[pr.key] = pr.icon end

ns.craftFilterProf = "All"
ns.craftSearchText = ""
ns.selectedCrafter = "ALL"

function ns.ScanKnownProfessions()
    ns.InitDB()
    local me = ns.GetPlayerFullName()
    if not me or not GetProfessions then return end
    RedBookDB.crafters[me] = RedBookDB.crafters[me] or {}
    local p1, p2 = GetProfessions()
    for _, idx in ipairs({ p1, p2 }) do
        if idx and GetProfessionInfo then
            local pName, _, skillLevel, maxSkillLevel = GetProfessionInfo(idx)
            if pName and PROF_ICON_MAP[pName] then
                local profData = RedBookDB.crafters[me][pName] or {}
                local skill, maxSkill = tonumber(skillLevel) or 0, tonumber(maxSkillLevel) or 0
                local changed = profData.__SKILL__ ~= skill or profData.__MAX__ ~= maxSkill
                profData.__SKILL__, profData.__MAX__ = skill, maxSkill
                RedBookDB.crafters[me][pName] = profData
                if changed and IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage then
                    C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, string.format("CRAFT_PROF|%s|%s|%d|%d", me, pName, skill, maxSkill), "GUILD")
                end
            end
        end
    end
end

local function ResolveActiveProfName()
    local function CanonicalName(name)
        name = tostring(name or "")
        for _, prof in ipairs(PROFS) do
            if prof.key ~= "All" and name:lower() == prof.key:lower() then return prof.key end
        end
        return nil
    end
    if C_TradeSkillUI then
        if C_TradeSkillUI.GetBaseProfessionInfo then
            local info = C_TradeSkillUI.GetBaseProfessionInfo()
            if type(info) == "table" then
                local name = CanonicalName(info.professionName)
                if name then return name end
            end
        end
        if C_TradeSkillUI.GetChildProfessionInfo then
            local info = C_TradeSkillUI.GetChildProfessionInfo()
            if type(info) == "table" then
                local name = CanonicalName(info.professionName)
                if name then return name end
            end
        end
        if C_TradeSkillUI.GetTradeSkillLine then
            local a, b = C_TradeSkillUI.GetTradeSkillLine()
            if type(a) == "table" then
                local name = CanonicalName(a.professionName)
                if name then return name end
            end
            local name = CanonicalName(b)
            if name then return name end
            name = CanonicalName(a)
            if name then return name end
        end
    end
    if GetTradeSkillLine then
        local legacy = GetTradeSkillLine()
        local name = CanonicalName(legacy)
        if name then return name end
    end
    local cached = CanonicalName(ns.activeCraftProfName)
    if cached then return cached end
    return nil
end

local function DoScanNow(manualClick)
    ns.ScanKnownProfessions()
    local me = ns.GetPlayerFullName()
    if not me then return end
    local profName = ResolveActiveProfName()
    if not profName then profName = ns.activeCraftProfName end
    local listLink = (C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillListLink and C_TradeSkillUI.GetTradeSkillListLink())
        or (GetTradeSkillListLink and GetTradeSkillListLink()) or nil
    local found = {}

    if profName and C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
        local ids = C_TradeSkillUI.GetAllRecipeIDs() or {}
        RedBookDB.crafters[me][profName] = RedBookDB.crafters[me][profName] or {}
        if listLink then RedBookDB.crafters[me][profName]["__LINK__"] = listLink end
        for _, rID in ipairs(ids) do
            local info = C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(rID)
            if info and info.learned and info.name then
                local link = C_TradeSkillUI.GetRecipeItemLink and C_TradeSkillUI.GetRecipeItemLink(rID) or info.name
                RedBookDB.crafters[me][profName][info.name] = link or true
                local cleanR = info.name:gsub("|", "-")
                table.insert(found, cleanR)
            end
        end
    end

    if #found == 0 and profName and GetNumTradeSkills then
        RedBookDB.crafters[me][profName] = RedBookDB.crafters[me][profName] or {}
        if listLink then RedBookDB.crafters[me][profName]["__LINK__"] = listLink end
        for i = 1, GetNumTradeSkills() do
            local name, skillType = GetTradeSkillInfo(i)
            if name and skillType ~= "header" and skillType ~= "subheader" then
                local link = GetTradeSkillItemLink and GetTradeSkillItemLink(i) or name
                RedBookDB.crafters[me][profName][name] = link or true
                local cleanR = name:gsub("|", "-")
                table.insert(found, cleanR)
            end
        end
    end

    if ns.ScanReagents then ns.ScanReagents(profName) end

    if manualClick then
        if profName then
            print(string.format("|cffe5b84b[The Red Book]|r Scanned %d learned recipes for %s!", #found, profName))
        else
            print("|cffe5b84b[The Red Book]|r Open your Blacksmithing/Tailoring recipe window first, then click Scan!")
        end
    end

    if IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage and profName and (#found > 0 or listLink) then
        if listLink then
            C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, string.format("CRAFTLINK|%s|%s|%s|", me, profName, listLink), "GUILD")
        end
        local batch = {}
        for _, rName in ipairs(found) do
            table.insert(batch, rName)
            if #batch >= 8 then
                C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, string.format("CRAFT|%s|%s|%s|", me, profName, table.concat(batch, ";")), "GUILD")
                batch = {}
            end
        end
        if #batch > 0 then
            C_ChatInfo.SendAddonMessage(ns.SYNC_PREFIX, string.format("CRAFT|%s|%s|%s|", me, profName, table.concat(batch, ";")), "GUILD")
        end
    end
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "CRAFTERS" then ns.bookFrame:RefreshPages() end
end

function ns.ScanMyProfessions(manualClick)
    DoScanNow(manualClick)
    if not manualClick and C_Timer and C_Timer.After then C_Timer.After(0.45, function() DoScanNow(false) end) end
end

-- Reagent index: which tradeskills and recipes use an item. The client only exposes recipe
-- reagents while that profession window is open, so it is rebuilt on every scan.
-- RedBookDB.reagentIndex[itemID][profession] = { n = recipe count, names = { sorted, capped } }
local REAGENT_NAME_CAP = 80
local REAGENT_SHOW_CAP = 14

local function ItemIDFromLink(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end

-- Calls fn(recipeName, itemID) for every required reagent of every recipe in the open
-- profession. Returns the number of recipes seen. Supports the three recipe APIs.
local function ForEachRecipeReagent(fn)
    local api = C_TradeSkillUI
    local seen = 0
    if api and api.GetAllRecipeIDs and api.GetRecipeInfo then
        for _, rID in ipairs(api.GetAllRecipeIDs() or {}) do
            local info = api.GetRecipeInfo(rID)
            local name = type(info) == "table" and info.name
            if name then
                seen = seen + 1
                local usedSchematic = false
                if api.GetRecipeSchematic then
                    local ok, schematic = pcall(api.GetRecipeSchematic, rID, false)
                    if ok and type(schematic) == "table" and type(schematic.reagentSlotSchematics) == "table" then
                        usedSchematic = true
                        for _, slot in ipairs(schematic.reagentSlotSchematics) do
                            if type(slot) == "table" and slot.required ~= false then
                                for _, reagent in ipairs(slot.reagents or {}) do
                                    if reagent.itemID then fn(name, reagent.itemID) end
                                end
                            end
                        end
                    end
                end
                if not usedSchematic and api.GetRecipeNumReagents and api.GetRecipeReagentItemLink then
                    for i = 1, (api.GetRecipeNumReagents(rID) or 0) do
                        fn(name, ItemIDFromLink(api.GetRecipeReagentItemLink(rID, i)))
                    end
                end
            end
        end
    end
    if seen == 0 and GetNumTradeSkills and GetTradeSkillNumReagents and GetTradeSkillReagentItemLink then
        for i = 1, GetNumTradeSkills() do
            local name, skillType = GetTradeSkillInfo(i)
            if name and skillType ~= "header" and skillType ~= "subheader" then
                seen = seen + 1
                for j = 1, (GetTradeSkillNumReagents(i) or 0) do
                    fn(name, ItemIDFromLink(GetTradeSkillReagentItemLink(i, j)))
                end
            end
        end
    end
    return seen
end

function ns.ScanReagents(profName, force)
    if not profName then return 0 end
    ns.InitDB()
    ns._reagentScanAt = ns._reagentScanAt or {}
    local now = GetTime and GetTime() or 0
    if not force and now - (ns._reagentScanAt[profName] or -100) < 3 then return 0 end
    ns._reagentScanAt[profName] = now

    local fresh = {}
    local ok, recipes = pcall(ForEachRecipeReagent, function(recipeName, itemID)
        if not itemID or not recipeName then return end
        local entry = fresh[itemID]
        if not entry then entry = { n = 0, names = {}, set = {} }; fresh[itemID] = entry end
        if not entry.set[recipeName] then
            entry.set[recipeName] = true
            entry.n = entry.n + 1
            if #entry.names < REAGENT_NAME_CAP then entry.names[#entry.names + 1] = recipeName end
        end
    end)
    -- Never wipe good data because a scan came back empty (window still loading).
    if not ok or recipes == 0 then return 0 end

    RedBookDB.reagentIndex = RedBookDB.reagentIndex or {}
    local index = RedBookDB.reagentIndex
    for itemID, byProf in pairs(index) do
        byProf[profName] = nil
        if next(byProf) == nil then index[itemID] = nil end
    end
    for itemID, entry in pairs(fresh) do
        table.sort(entry.names)
        entry.set = nil
        index[itemID] = index[itemID] or {}
        index[itemID][profName] = entry
    end
    RedBookDB.reagentScanned = RedBookDB.reagentScanned or {}
    RedBookDB.reagentScanned[profName] = { time = time(), recipes = recipes }
    return recipes
end

-- Who can make a recipe: you (from your own scan) and guildmates (from the Workshop crafter data).
local function RecipeKnowers(prof, recipeName)
    local me = ns.GetPlayerFullName()
    local mine, others = false, {}
    for who, profMap in pairs(RedBookDB.crafters or {}) do
        local data = type(profMap) == "table" and profMap[prof]
        if type(data) == "table" and data[recipeName] then
            if who == me then mine = true else others[#others + 1] = who end
        end
    end
    table.sort(others)
    return mine, others
end

local function AddReagentUsage(tt, itemID)
    local byProf = RedBookDB and RedBookDB.reagentIndex and RedBookDB.reagentIndex[itemID]
    if not byProf then return end
    local profs = {}
    for prof in pairs(byProf) do profs[#profs + 1] = prof end
    if #profs == 0 then return end
    table.sort(profs)
    local expanded = (IsShiftKeyDown and IsShiftKeyDown()) or ns._forceReagentExpanded
    tt:AddLine(" ")
    tt:AddLine("Used in tradeskills", 0.83, 0.69, 0.22)
    for _, prof in ipairs(profs) do
        local entry = byProf[prof]
        local icon = PROF_ICON_MAP[prof]
        local label = (icon and ("|T" .. icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or "") .. prof
        local rows, mineCount = {}, 0
        for _, name in ipairs(entry.names) do
            local mine, others = RecipeKnowers(prof, name)
            if mine then mineCount = mineCount + 1 end
            rows[#rows + 1] = { name = name, mine = mine, others = others }
        end
        local more = entry.n > #entry.names and "+" or ""
        local right = entry.n .. (entry.n == 1 and " recipe" or " recipes")
            .. (mineCount > 0 and (" |cff55cc55- you know " .. mineCount .. more .. "|r") or " |cff8e887e- you know none|r")
        tt:AddDoubleLine(label, right, 0.94, 0.89, 0.78, 0.62, 0.62, 0.62)
        if expanded then
            -- yours first, then ones a guildmate can make, then ones nobody in the guild has
            table.sort(rows, function(a, b)
                local ra = a.mine and 0 or (#a.others > 0 and 1 or 2)
                local rb = b.mine and 0 or (#b.others > 0 and 1 or 2)
                if ra ~= rb then return ra < rb end
                return a.name < b.name
            end)
            for i, row in ipairs(rows) do
                if i > REAGENT_SHOW_CAP then
                    tt:AddLine("   +" .. (entry.n - REAGENT_SHOW_CAP) .. " more", 0.5, 0.5, 0.5)
                    break
                end
                if row.mine then
                    tt:AddLine("   " .. row.name .. "  (you)", 0.33, 0.8, 0.33)
                elseif #row.others > 0 then
                    local who = row.others[1] .. (#row.others > 1 and (" +" .. (#row.others - 1)) or "")
                    tt:AddLine("   " .. row.name .. "  - " .. who, 0.9, 0.75, 0.35)
                else
                    tt:AddLine("   " .. row.name .. "  - no one in the guild yet", 0.55, 0.55, 0.55)
                end
            end
        end
    end
    if not expanded then tt:AddLine("Hold Shift to list recipes and who can make them", 0.5, 0.5, 0.5) end
end

local function InstallReagentTooltip()
    if ns._reagentTipHooked then return end
    ns._reagentTipHooked = true
    local function Handle(tt, data, legacy)
        if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
        local itemID
        local rawID = data and data.id
        if rawID and not (issecretvalue and issecretvalue(rawID)) then itemID = tonumber(rawID) end
        if not itemID and tt.GetItem then
            local okItem, _, link = pcall(tt.GetItem, tt)
            if okItem then itemID = ItemIDFromLink(link) end
        end
        if itemID and pcall(AddReagentUsage, tt, itemID) and legacy then tt:Show() end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data) Handle(tt, data, false) end)
    else
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt and tt.HookScript then tt:HookScript("OnTooltipSetItem", function(self) Handle(self, nil, true) end) end
        end
    end
    -- Shift expands the recipe list, so redraw the open tooltip when it is pressed or released.
    local mods = CreateFrame("Frame")
    mods:RegisterEvent("MODIFIER_STATE_CHANGED")
    mods:SetScript("OnEvent", function(_, _, key)
        if (key == "LSHIFT" or key == "RSHIFT") and GameTooltip:IsShown() and GameTooltip.RefreshData then
            pcall(GameTooltip.RefreshData, GameTooltip)
        end
    end)
end
InstallReagentTooltip()

SLASH_REDBOOKREAGENT1 = "/rbreagent"
SlashCmdList["REDBOOKREAGENT"] = function(msg)
    ns.InitDB()
    local function say(text) print("|cffe5b84b[Red Book reagents]|r " .. text) end
    local arg = strtrim(msg or "")
    if arg == "scan" then
        local prof = ResolveActiveProfName()
        if not prof then say("Open a profession window first."); return end
        say(string.format("%s: %d recipes scanned.", prof, ns.ScanReagents(prof, true)))
        return
    end
    local showID, showFull = arg:match("^show%s+(%S+)%s*(%S*)")
    if showID then
        local id = tonumber(showID) or ItemIDFromLink(showID)
        if not id then say("Usage: /rbreagent show <itemID or item link> [full]"); return end
        ns._forceReagentExpanded = showFull == "full"
        GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
        GameTooltip:SetItemByID(id)
        GameTooltip:Show()
        if C_Timer and C_Timer.After then
            C_Timer.After(8, function() ns._forceReagentExpanded = nil; GameTooltip:Hide() end)
        end
        return
    end
    local itemID = tonumber(arg) or ItemIDFromLink(arg)
    if itemID then
        local byProf = RedBookDB.reagentIndex and RedBookDB.reagentIndex[itemID]
        if not byProf then say("Item " .. itemID .. " is not in the index.") return end
        for prof, entry in pairs(byProf) do say(prof .. ": " .. entry.n .. " recipes - " .. table.concat(entry.names, ", ", 1, math.min(#entry.names, 6))) end
        return
    end
    local items, profs = 0, {}
    for _, byProf in pairs(RedBookDB.reagentIndex or {}) do
        items = items + 1
        for prof in pairs(byProf) do profs[prof] = true end
    end
    local names = {}
    for prof in pairs(profs) do names[#names + 1] = prof end
    table.sort(names)
    say(string.format("%d reagents indexed from: %s", items, #names > 0 and table.concat(names, ", ") or "nothing yet (open a profession window)"))
    say(string.format("APIs: schematic=%s numReagents=%s legacy=%s tooltipProcessor=%s",
        tostring(C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic ~= nil),
        tostring(C_TradeSkillUI and C_TradeSkillUI.GetRecipeNumReagents ~= nil),
        tostring(GetTradeSkillNumReagents ~= nil),
        tostring(TooltipDataProcessor ~= nil)))
end

function ns.OnCrafterSync(who, prof, blob, isLink)
    ns.InitDB()
    local clean = ns.CleanName(who)
    if clean == "" or not prof or not blob or blob == "" then return end
    RedBookDB.crafters[clean] = RedBookDB.crafters[clean] or {}
    RedBookDB.crafters[clean][prof] = RedBookDB.crafters[clean][prof] or {}
    if isLink then
        RedBookDB.crafters[clean][prof]["__LINK__"] = blob
    else
        for item in blob:gmatch("([^;]+)") do
            if item ~= "" and not RedBookDB.crafters[clean][prof][item] then RedBookDB.crafters[clean][prof][item] = true end
        end
    end
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "CRAFTERS" then ns.bookFrame:RefreshPages() end
end

function ns.OnCrafterProfessionSync(who, prof, skill, maxSkill)
    ns.InitDB()
    local clean = ns.CleanName(who)
    if clean == "" or not prof then return end
    RedBookDB.crafters[clean] = RedBookDB.crafters[clean] or {}
    local info = RedBookDB.crafters[clean][prof] or {}
    info.__SKILL__ = tonumber(skill) or 0
    info.__MAX__ = tonumber(maxSkill) or 0
    RedBookDB.crafters[clean][prof] = info
    if ns.bookFrame and ns.bookFrame:IsShown() and ns.mainPage == "ROSTER" and ns.currentFilter == "GUILD_ROSTER" then ns.bookFrame:RefreshPages() end
end

-- Workshop: profession tiles -> guild members with that profession -> their recipes -> request.
local WORKSHOP_PROFS = {}
for _, pr in ipairs(PROFS) do
    if pr.key ~= "All" then WORKSHOP_PROFS[#WORKSHOP_PROFS + 1] = pr end
end
ns.workshopMats = ns.workshopMats or "NEED"
ns.workshopSearch = ns.workshopSearch or ""

local function GuildInfoMap()
    local map = {}
    if IsInGuild and IsInGuild() then
        for i = 1, (GetNumGuildMembers() or 0) do
            local full, _, _, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
            if full then map[ns.CleanName(full)] = { online = online and true or false, level = level, classFile = classFile } end
        end
    end
    return map
end

local function ClassColored(name, classFile)
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if not color then return "|cfff0e2c6" .. name .. "|r" end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5), name)
end

local function ProfessionMembers(prof, info)
    local list = {}
    local rosterKnown = next(info) ~= nil
    local me = ns.GetPlayerFullName()
    for name, profMap in pairs(RedBookDB.crafters) do
        local data = type(profMap) == "table" and profMap[prof]
        if type(data) == "table" and (not rosterKnown or info[name] or name == me) then
            local count = 0
            for key in pairs(data) do
                if type(key) == "string" and key:sub(1, 2) ~= "__" then count = count + 1 end
            end
            local g = info[name] or {}
            list[#list + 1] = {
                name = name, skill = tonumber(data.__SKILL__) or 0, max = tonumber(data.__MAX__) or 0,
                recipes = count, online = (name == me) or g.online or false, classFile = g.classFile, link = data.__LINK__,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.online ~= b.online then return a.online end
        if a.skill ~= b.skill then return a.skill > b.skill end
        return a.name < b.name
    end)
    return list
end

local function MemberRecipes(name, prof, query)
    local data = RedBookDB.crafters[name] and RedBookDB.crafters[name][prof]
    local list = {}
    if type(data) == "table" then
        for key, val in pairs(data) do
            if type(key) == "string" and key:sub(1, 2) ~= "__" and (query == "" or key:lower():find(query, 1, true)) then
                list[#list + 1] = { name = key, link = type(val) == "string" and val or nil }
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- Whispers the crafter (when online) and posts the request to the guild board so they
-- still see it later. The board entry is targeted at that crafter.
local function SendCraftRequest(crafter, prof, recipe, link)
    ns.InitDB()
    local me = ns.GetPlayerFullName()
    if not crafter or crafter == me then return false, "That is you - pick another crafter." end
    local mats = ns.workshopMats
    local matsText = mats == "HAVE" and "I have the materials." or "I would need you to supply the materials."
    local info = GuildInfoMap()
    local online = info[crafter] and info[crafter].online
    if online and SendChatMessage then
        SendChatMessage(string.format("Hi %s! Could you craft %s for me? %s (via The Red Book)", crafter, link or recipe, matsText), "WHISPER", nil, crafter)
    end
    RedBookDB.craftRequests = RedBookDB.craftRequests or {}
    local id = string.format("%d-%s", time(), me or "Unknown"):gsub(" ", "")
    local function clean(text) return tostring(text or ""):gsub("|", "-"):gsub("[%z\1-\31]", "") end
    local req = { who = me, prof = prof, recipe = recipe, mats = mats, time = time(), target = crafter }
    RedBookDB.craftRequests[id] = req
    ns.QueueGuildSync(string.format("CRAFT_REQ|%s|%s|%s|%s|%s|%d|%s", id, clean(me), clean(prof), clean(recipe), mats, req.time, clean(crafter)))
    if online then return true, "Request whispered to " .. crafter .. " and posted to the board." end
    return true, crafter .. " is offline, so it was posted to the board only."
end

local function MakeHallBox(parent, r, g, b)
    return ns.MakeFlatBox(parent, r, g, b, 1, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
end

local function MakeHallScroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(200, 200)
    scroll:SetScrollChild(child)
    ns.StyleScrollFrame(scroll)
    scroll.child = child
    return scroll
end

local function EnsureWorkshopHall(f)
    if f.crafterPanel and f.crafterPanel.isWorkshopHall then return f.crafterPanel end
    local p = ns.MakeFlatBox(f, 0.06, 0.06, 0.08, 0.98, 0.24, 0.22, 0.19, 1)
    ns.ApplySubpanelGeometry(p, f)
    p.isWorkshopHall = true

    -- Profession tiles
    p.strip = MakeHallBox(p, ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b)
    p.strip:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    p.strip:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    p.strip:SetHeight(66)
    p.tiles = {}
    local previous
    for i, prof in ipairs(WORKSHOP_PROFS) do
        local tile = CreateFrame("Button", nil, p.strip, "BackdropTemplate")
        tile:SetSize(58, 52)
        tile:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        if previous then tile:SetPoint("TOPLEFT", previous, "TOPRIGHT", 4, 0) else tile:SetPoint("TOPLEFT", p.strip, "TOPLEFT", 8, -7) end
        tile.key = prof.key
        tile.icon = tile:CreateTexture(nil, "ARTWORK")
        tile.icon:SetSize(30, 30)
        tile.icon:SetPoint("TOP", tile, "TOP", 0, -5)
        tile.icon:SetTexture(prof.icon)
        tile.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tile.count = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tile.count:SetPoint("BOTTOM", tile, "BOTTOM", 0, 5)
        tile:SetScript("OnClick", function()
            ns.workshopProf = prof.key
            ns.workshopMember = nil
            ns.workshopRecipe = nil
            ns.RenderCraftersTab(f)
        end)
        tile:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(ns.Palette.goldHover.r, ns.Palette.goldHover.g, ns.Palette.goldHover.b, 1)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(prof.key)
            GameTooltip:AddLine((self.crafters or 0) .. " guild crafter" .. ((self.crafters or 0) == 1 and "" or "s"), 1, 1, 1)
            GameTooltip:Show()
        end)
        tile:SetScript("OnLeave", function(self)
            GameTooltip:Hide()
            local selected = ns.workshopProf == prof.key
            self:SetBackdropBorderColor(selected and ns.Palette.gold.r or ns.Palette.border.r, selected and ns.Palette.gold.g or ns.Palette.border.g, selected and ns.Palette.gold.b or ns.Palette.border.b, 1)
        end)
        p.tiles[i] = tile
        previous = tile
    end

    -- Members
    p.left = MakeHallBox(p, 0.075, 0.078, 0.090)
    p.left:SetPoint("TOPLEFT", p.strip, "BOTTOMLEFT", 0, -8)
    p.left:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
    p.left.title = p.left:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.left.title:SetPoint("TOPLEFT", p.left, "TOPLEFT", 10, -10)
    p.left.title:SetPoint("TOPRIGHT", p.left, "TOPRIGHT", -10, -10)
    p.left.title:SetJustifyH("LEFT")
    p.left.title:SetWordWrap(false)
    p.left.scroll = MakeHallScroll(p.left)
    p.left.scroll:SetPoint("TOPLEFT", p.left, "TOPLEFT", 6, -34)
    p.left.scroll:SetPoint("BOTTOMRIGHT", p.left, "BOTTOMRIGHT", -6, 6)
    p.left.empty = p.left:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.left.empty:SetPoint("TOPLEFT", p.left, "TOPLEFT", 14, -46)
    p.left.empty:SetPoint("TOPRIGHT", p.left, "TOPRIGHT", -14, -46)
    p.left.empty:SetJustifyH("LEFT")
    p.left.empty:SetJustifyV("TOP")
    p.left.empty:SetWordWrap(true)
    p.memberRows = {}

    -- Recipes + request bar
    p.right = MakeHallBox(p, 0.075, 0.078, 0.090)
    p.right:SetPoint("TOPLEFT", p.left, "TOPRIGHT", 8, 0)
    p.right:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    p.right.title = p.right:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.right.title:SetPoint("TOPLEFT", p.right, "TOPLEFT", 10, -10)
    p.right.title:SetJustifyH("LEFT")
    p.right.title:SetWordWrap(false)
    p.right.open = ns.MakeFlatBtn(p.right, 116, 20, "Open Profession", "|cffd4af37")
    p.right.open:SetPoint("TOPRIGHT", p.right, "TOPRIGHT", -8, -7)
    p.right.title:SetPoint("TOPRIGHT", p.right.open, "TOPLEFT", -8, 3)
    p.right.search = CreateFrame("EditBox", nil, p.right, "BackdropTemplate")
    p.right.search:SetPoint("TOPLEFT", p.right, "TOPLEFT", 8, -34)
    p.right.search:SetPoint("TOPRIGHT", p.right, "TOPRIGHT", -8, -34)
    p.right.search:SetHeight(24)
    p.right.search:SetAutoFocus(false)
    p.right.search:SetFontObject(GameFontHighlightSmall)
    p.right.search:SetTextInsets(8, 8, 0, 0)
    p.right.search:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    p.right.search:SetBackdropColor(0.09, 0.10, 0.13, 1)
    p.right.search:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    p.right.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    p.right.search:SetScript("OnTextChanged", function(self, userInput)
        if userInput then ns.workshopSearch = strtrim(self:GetText() or ""):lower(); ns.RenderCraftersTab(f) end
    end)
    ns.AddEditHint(p.right.search, "Search this crafter's recipes...")

    p.action = MakeHallBox(p.right, ns.Palette.card.r, ns.Palette.card.g, ns.Palette.card.b)
    p.action:SetPoint("BOTTOMLEFT", p.right, "BOTTOMLEFT", 8, 8)
    p.action:SetPoint("BOTTOMRIGHT", p.right, "BOTTOMRIGHT", -8, 8)
    p.action:SetHeight(58)
    p.action.text = p.action:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.action.text:SetPoint("TOPLEFT", p.action, "TOPLEFT", 10, -8)
    p.action.text:SetPoint("TOPRIGHT", p.action, "TOPRIGHT", -10, -8)
    p.action.text:SetJustifyH("LEFT")
    p.action.text:SetWordWrap(false)
    p.action.have = ns.MakeFlatBtn(p.action, 96, 22, "I have mats", "|cff66ccff")
    p.action.have:SetPoint("BOTTOMLEFT", p.action, "BOTTOMLEFT", 10, 8)
    p.action.need = ns.MakeFlatBtn(p.action, 118, 22, "Need crafter mats", "|cff66ccff")
    p.action.need:SetPoint("BOTTOMLEFT", p.action.have, "BOTTOMRIGHT", 6, 0)
    p.action.send = ns.MakeFlatBtn(p.action, 130, 22, "Send Request", "|cff55cc55")
    p.action.send:SetPoint("BOTTOMRIGHT", p.action, "BOTTOMRIGHT", -10, 8)
    p.action.have:SetScript("OnClick", function() ns.workshopMats = "HAVE"; ns.RenderCraftersTab(f) end)
    p.action.need:SetScript("OnClick", function() ns.workshopMats = "NEED"; ns.RenderCraftersTab(f) end)

    p.right.scroll = MakeHallScroll(p.right)
    p.right.scroll:SetPoint("TOPLEFT", p.right, "TOPLEFT", 6, -64)
    p.right.scroll:SetPoint("BOTTOMRIGHT", p.action, "TOPRIGHT", 0, 6)
    p.right.empty = p.right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.right.empty:SetPoint("TOPLEFT", p.right, "TOPLEFT", 14, -76)
    p.right.empty:SetPoint("TOPRIGHT", p.right, "TOPRIGHT", -14, -76)
    p.right.empty:SetJustifyH("LEFT")
    p.right.empty:SetJustifyV("TOP")
    p.right.empty:SetWordWrap(true)
    p.recipeRows = {}

    p:HookScript("OnSizeChanged", function(self, width)
        p.left:SetWidth(math.max(220, math.floor((width or 700) * 0.36)))
    end)
    p.left:SetWidth(math.max(220, math.floor((p:GetWidth() or 700) * 0.36)))
    f.crafterPanel = p
    return p
end

function ns.RenderCraftersTab(f)
    ns.InitDB()
    ns.ScanKnownProfessions()
    local p = EnsureWorkshopHall(f)
    p:Show()
    ns.SetSectionTitle(f, "|cffe5b84bWorkshop|r |cff8e887eGuild crafters|r")

    -- Other tabs (Roster > View Professions) preselect through the old fields.
    if ns.craftFilterProf and ns.craftFilterProf ~= "All" then ns.workshopProf = ns.craftFilterProf; ns.craftFilterProf = "All" end
    if ns.selectedCrafter and ns.selectedCrafter ~= "ALL" then ns.workshopMember = ns.selectedCrafter; ns.selectedCrafter = "ALL" end

    local info = GuildInfoMap()
    local counts, lists = {}, {}
    for _, prof in ipairs(WORKSHOP_PROFS) do
        lists[prof.key] = ProfessionMembers(prof.key, info)
        counts[prof.key] = #lists[prof.key]
    end
    if ns.workshopMember and not (ns.workshopProf and lists[ns.workshopProf] and (function()
        for _, m in ipairs(lists[ns.workshopProf]) do if m.name == ns.workshopMember then return true end end
    end)()) then
        for _, prof in ipairs(WORKSHOP_PROFS) do
            for _, m in ipairs(lists[prof.key]) do
                if m.name == ns.workshopMember then ns.workshopProf = prof.key; break end
            end
        end
    end
    if not ns.workshopProf or not lists[ns.workshopProf] then
        ns.workshopProf = WORKSHOP_PROFS[1].key
        for _, prof in ipairs(WORKSHOP_PROFS) do
            if counts[prof.key] > 0 then ns.workshopProf = prof.key; break end
        end
    end
    local profKey = ns.workshopProf

    for _, tile in ipairs(p.tiles) do
        local selected = tile.key == profKey
        local n = counts[tile.key] or 0
        tile.crafters = n
        tile:SetBackdropColor(selected and 0.19 or 0.085, selected and 0.145 or 0.088, selected and 0.075 or 0.105, 1)
        tile:SetBackdropBorderColor(selected and ns.Palette.gold.r or ns.Palette.border.r, selected and ns.Palette.gold.g or ns.Palette.border.g, selected and ns.Palette.gold.b or ns.Palette.border.b, 1)
        tile.icon:SetDesaturated(n == 0)
        tile.icon:SetAlpha(n == 0 and 0.55 or 1)
        tile.count:SetText(n > 0 and ("|cffd4af37" .. n .. "|r") or "|cff6f6b62-|r")
    end

    -- Members of the selected profession
    local members = lists[profKey]
    local selectedMember
    for _, m in ipairs(members) do
        if m.name == ns.workshopMember then selectedMember = m end
    end
    if not selectedMember and members[1] then selectedMember = members[1]; ns.workshopMember = members[1].name end
    if not selectedMember then ns.workshopMember = nil end

    p.left.title:SetText("|cffd4af37" .. profKey .. "|r  |cff8e887e" .. #members .. " crafter" .. (#members == 1 and "" or "s") .. "|r")
    p.left.empty:SetShown(#members == 0)
    p.left.empty:SetText("|cffaaa38fNobody in the guild has " .. profKey .. " recorded yet. Members show up after they log in with Red Book or open their profession window.|r")
    for _, row in ipairs(p.memberRows) do row:Hide() end
    for i, m in ipairs(members) do
        local row = p.memberRows[i]
        if not row then
            row = CreateFrame("Button", nil, p.left.scroll.child, "BackdropTemplate")
            row:SetHeight(30)
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            row.dot = row:CreateTexture(nil, "OVERLAY")
            row.dot:SetSize(7, 7)
            row.dot:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -12)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(16, 16)
            row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 20, -7)
            row.skill = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.skill:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -8)
            row.skill:SetWidth(64)
            row.skill:SetJustifyH("RIGHT")
            row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 42, -8)
            row.name:SetPoint("TOPRIGHT", row.skill, "TOPLEFT", -6, 0)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            p.memberRows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", p.left.scroll.child, "TOPLEFT", 0, -(i - 1) * 32)
        row:SetPoint("TOPRIGHT", p.left.scroll.child, "TOPRIGHT", 0, -(i - 1) * 32)
        local selected = selectedMember and selectedMember.name == m.name
        row:SetBackdropColor(selected and 0.19 or 0.065, selected and 0.145 or 0.070, selected and 0.075 or 0.085, 1)
        row:SetBackdropBorderColor(selected and ns.Palette.gold.r or ns.Palette.border.r, selected and ns.Palette.gold.g or ns.Palette.border.g, selected and ns.Palette.gold.b or ns.Palette.border.b, 1)
        row.dot:SetColorTexture(m.online and 0.22 or 0.40, m.online and 0.78 or 0.42, m.online and 0.42 or 0.45, 1)
        local coords = m.classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.classFile]
        if coords then
            row.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            row.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            row.icon:Show()
        else
            row.icon:Hide()
        end
        row.name:SetText(ClassColored(m.name, m.classFile))
        row.skill:SetText(m.max > 0 and ("|cffaaa38f" .. m.skill .. "/" .. m.max .. "|r") or "")
        row:SetScript("OnClick", function()
            ns.workshopMember = m.name
            ns.workshopRecipe = nil
            ns.RenderCraftersTab(f)
        end)
        row:Show()
    end
    p.left.scroll.child:SetHeight(math.max(1, #members * 32))

    -- Recipes of the selected member
    local recipes = selectedMember and MemberRecipes(selectedMember.name, profKey, ns.workshopSearch or "") or {}
    local right = p.right
    if selectedMember then
        right.title:SetText(ClassColored(selectedMember.name, selectedMember.classFile) .. "  |cff8e887e" .. profKey ..
            (selectedMember.max > 0 and (" " .. selectedMember.skill .. "/" .. selectedMember.max) or "") .. "  -  " .. selectedMember.recipes .. " recipes|r")
    else
        right.title:SetText("|cffaaa38fPick a crafter|r")
    end
    local link = selectedMember and selectedMember.link
    right.open:SetShown(type(link) == "string")
    right.open:SetScript("OnClick", function()
        if type(link) == "string" and SetItemRef then SetItemRef(link:match("|H(.-)|h") or "", link, "LeftButton") end
    end)
    right.search:SetShown(selectedMember ~= nil)
    right.empty:SetShown(#recipes == 0)
    if not selectedMember then
        right.empty:SetText("|cffaaa38fSelect a crafter on the left to see what they can make.|r")
    elseif selectedMember.recipes == 0 then
        right.empty:SetText("|cffaaa38fNo recipes recorded for " .. selectedMember.name .. " yet. They appear once " .. selectedMember.name .. " opens their " .. profKey .. " window with Red Book running.|r")
    else
        right.empty:SetText("|cffaaa38fNo recipe matches your search.|r")
    end

    local chosen
    for _, rec in ipairs(recipes) do
        if rec.name == ns.workshopRecipe then chosen = rec end
    end
    if not chosen then ns.workshopRecipe = nil end
    for _, row in ipairs(p.recipeRows) do row:Hide() end
    for i, rec in ipairs(recipes) do
        local row = p.recipeRows[i]
        if not row then
            row = CreateFrame("Button", nil, right.scroll.child, "BackdropTemplate")
            row:SetHeight(26)
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -7)
            row.text:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -7)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(false)
            p.recipeRows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", right.scroll.child, "TOPLEFT", 0, -(i - 1) * 28)
        row:SetPoint("TOPRIGHT", right.scroll.child, "TOPRIGHT", 0, -(i - 1) * 28)
        local selected = chosen and chosen.name == rec.name
        row:SetBackdropColor(selected and 0.19 or 0.065, selected and 0.145 or 0.070, selected and 0.075 or 0.085, 1)
        row:SetBackdropBorderColor(selected and ns.Palette.gold.r or ns.Palette.border.r, selected and ns.Palette.gold.g or ns.Palette.border.g, selected and ns.Palette.gold.b or ns.Palette.border.b, 1)
        row.text:SetText(rec.link or ("|cfff0e2c6" .. rec.name .. "|r"))
        row:SetScript("OnClick", function()
            ns.workshopRecipe = rec.name
            ns.RenderCraftersTab(f)
        end)
        row:SetScript("OnEnter", function(self)
            if rec.link then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, rec.link)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:Show()
    end
    right.scroll.child:SetHeight(math.max(1, #recipes * 28))

    -- Request bar
    local act = p.action
    local function Dim(btn, on)
        btn:SetAlpha(on and 1 or 0.4)
        btn:EnableMouse(on)
    end
    local mats = ns.workshopMats
    act.have:SetBackdropColor(mats == "HAVE" and 0.19 or 0.105, mats == "HAVE" and 0.145 or 0.115, mats == "HAVE" and 0.075 or 0.135, 1)
    act.need:SetBackdropColor(mats == "NEED" and 0.19 or 0.105, mats == "NEED" and 0.145 or 0.115, mats == "NEED" and 0.075 or 0.135, 1)
    local canSend = chosen and selectedMember and selectedMember.name ~= ns.GetPlayerFullName()
    if chosen and selectedMember then
        act.text:SetText(canSend and ("Request |cffe5b84b" .. chosen.name .. "|r from " .. ClassColored(selectedMember.name, selectedMember.classFile))
            or "|cffaaa38fThat is you - pick another crafter to send a request.|r")
    else
        act.text:SetText("|cffaaa38fClick a recipe to request it from this crafter.|r")
    end
    Dim(act.send, canSend and true or false)
    act.send:SetScript("OnClick", function()
        if not (chosen and selectedMember) then return end
        local ok, message = SendCraftRequest(selectedMember.name, profKey, chosen.name, chosen.link)
        act.text:SetText((ok and "|cff55cc55" or "|cffff7766") .. message .. "|r")
    end)

    for _, scroll in ipairs({ p.left.scroll, right.scroll }) do
        if scroll.redBookRefreshScrollbar then scroll.redBookRefreshScrollbar() end
    end
end

ns.craftRequestRecipe = ns.craftRequestRecipe or nil
ns.craftRequestMats = ns.craftRequestMats or "NEED"

local function CleanCraftMessageText(text)
    return tostring(text or ""):gsub("|", "-"):gsub("[%z\1-\31]", "")
end

local function GetCraftReagents(recipeName)
    local reagents = {}
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
        local ids = C_TradeSkillUI.GetAllRecipeIDs() or {}
        for _, rID in ipairs(ids) do
            local info = C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(rID)
            if info and info.name == recipeName then
                if C_TradeSkillUI.GetRecipeSchematic then
                    local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, rID, false)
                    if ok and type(schematic) == "table" then
                        for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
                            if type(slot) == "table" then
                                local name = slot.reagentName or slot.name
                                local quantity = tonumber(slot.quantityRequired or slot.quantity) or 0
                                if name and name ~= "" and quantity > 0 then
                                    table.insert(reagents, { name = name, quantity = quantity })
                                end
                            end
                        end
                    end
                end
                break
            end
        end
    end
    if #reagents == 0 and GetTradeSkillReagents and GetTradeSkillNumReagents then
        for i = 1, GetNumTradeSkills() do
            local name = GetTradeSkillInfo(i)
            if name == recipeName then
                for j = 1, GetTradeSkillNumReagents(i) do
                    local reagentName, _, quantity = GetTradeSkillReagents(i, j)
                    if reagentName and quantity and quantity > 0 then
                        table.insert(reagents, { name = reagentName, quantity = quantity })
                    end
                end
                break
            end
        end
    end
    return reagents
end

local function GetCraftRecipeCandidates()
    ns.InitDB()
    local candidates, seen = {}, {}
    local me = ns.GetPlayerFullName()
    if me then
        local profMap = RedBookDB.crafters[me]
        if profMap then
            for prof, recipes in pairs(profMap) do
                for rName, _ in pairs(recipes) do
                    if not rName:match("^__") then
                        local key = prof .. "\31" .. rName
                        if not seen[key] then seen[key] = true; table.insert(candidates, { prof = prof, name = rName }) end
                    end
                end
            end
        end
    end
    table.sort(candidates, function(a, b)
        if a.prof ~= b.prof then return a.prof < b.prof end
        return a.name < b.name
    end)
    if ns.craftRequestRecipe and not seen[ns.craftRequestRecipe.prof .. "\31" .. ns.craftRequestRecipe.name] then
        ns.craftRequestRecipe = nil
    end
    if not ns.craftRequestRecipe and candidates[1] then ns.craftRequestRecipe = candidates[1] end
    return candidates
end

local function RefreshCraftRequestRows(p)
    ns.InitDB()
    RedBookDB.craftRequests = RedBookDB.craftRequests or {}
    local now = time()
    for id, req in pairs(RedBookDB.craftRequests) do
        if now - (tonumber(req.time) or 0) > 86400 then RedBookDB.craftRequests[id] = nil end
    end
    for _, row in ipairs(p.requestRows or {}) do row:Hide() end
    local requests = {}
    for id, req in pairs(RedBookDB.craftRequests) do
        req.id = id
        table.insert(requests, req)
    end
    table.sort(requests, function(a, b) return (tonumber(a.time) or 0) > (tonumber(b.time) or 0) end)
    p.requestRows = p.requestRows or {}
    local width = math.max(100, p.requestScroll:GetWidth() - 12)
    p.requestChild:SetWidth(width)
    for idx, req in ipairs(requests) do
        if idx > 40 then break end
        local row = p.requestRows[idx]
        if not row then
            row = ns.MakeFlatBox(p.requestChild, 0.10, 0.10, 0.13, 0.95, 0.22, 0.19, 0.16, 1)
            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.label:SetPoint("LEFT", 8, 0)
            row.label:SetJustifyH("LEFT")
            row.btn = ns.MakeFlatBtn(row, 118, 20, "Whisper / Fulfill", "|cff66ccff")
            row.btn:SetPoint("RIGHT", -6, 0)
            p.requestRows[idx] = row
        end
        row:SetSize(width, 42)
        row:SetPoint("TOPLEFT", 0, -(idx - 1) * 46)
        row.label:SetWidth(width - 132)
        local mats = (req.mats == "HAVE") and "I Have Mats" or "Need Crafter Mats"
        local fulfilled = req.fulfilledBy and (" |cff55cc55[Fulfilled: " .. req.fulfilledBy .. "]|r") or ""
        local forWho = req.target and (req.target == ns.GetPlayerFullName() and " |cffd4af37-> for you|r" or (" |cff8e887e-> " .. req.target .. "|r")) or ""
        row.label:SetText(string.format("|cfff0e2c6%s|r - |cffe5b84b%s|r\n|cffaaa38f%s | %s%s|r%s", req.recipe or "Recipe", req.prof or "Profession", req.who or "Unknown", mats, forWho, fulfilled))
        row.btn:SetScript("OnClick", function()
            if req.who and req.who ~= ns.GetPlayerFullName() then
                if ChatFrame_OpenChat then
                    ChatFrame_OpenChat(string.format("/w %s Hi! I can craft %s for you.", req.who, req.recipe or "that recipe"))
                end
                req.fulfilledBy = ns.GetPlayerFullName()
                req.fulfilledTime = time()
                RedBookDB.craftRequests[req.id] = req
                ns.QueueGuildSync(string.format("CRAFT_FULFILL|%s|%s|%s|%d|", req.id, req.fulfilledBy, req.recipe or "", req.fulfilledTime or 0))
                RefreshCraftRequestRows(p)
            end
        end)
        row:Show()
    end
    p.requestChild:SetHeight(math.max(200, #requests * 46))
end

function ns.EnsureCraftRequestsView(f)
    if f.craftRequestsPanel then return f.craftRequestsPanel end
    ns.InitDB()
    local p = ns.MakeFlatBox(f, 0.055, 0.060, 0.072, 0.99, 0.36, 0.30, 0.20, 1)
    ns.ApplySubpanelGeometry(p, f)

    local left = ns.MakeFlatBox(p, 0.075, 0.075, 0.090, 1, 0.28, 0.23, 0.16, 1)
    left:SetPoint("TOPLEFT", 8, -8); left:SetPoint("BOTTOMLEFT", 8, 24); left:SetWidth(290)

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 318, -14); title:SetText("|cffe5b84bCraft Request|r")

    local recipeScroll = CreateFrame("ScrollFrame", "RedBookCraftRequestRecipeScroll", left, "UIPanelScrollFrameTemplate")
    recipeScroll:SetPoint("TOPLEFT", 8, -8); recipeScroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local recipeChild = CreateFrame("Frame", nil, recipeScroll); recipeChild:SetSize(260, 260); recipeScroll:SetScrollChild(recipeChild)
    ns.StyleScrollFrame(recipeScroll)
    p.recipeChild = recipeChild
    p.recipeScroll = recipeScroll
    p.recipeRows = {}

    local details = ns.MakeFlatBox(p, 0.085, 0.085, 0.100, 1, 0.28, 0.23, 0.16, 1)
    details:SetPoint("TOPLEFT", 306, -38); details:SetPoint("TOPRIGHT", -8, -38); details:SetHeight(220)
    p.details = details

    details.recipeLabel = details:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    details.recipeLabel:SetPoint("TOPLEFT", 10, -10); details.recipeLabel:SetJustifyH("LEFT"); details.recipeLabel:SetWidth(360)

    details.matsLabel = details:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    details.matsLabel:SetPoint("TOPLEFT", 10, -38); details.matsLabel:SetJustifyH("LEFT"); details.matsLabel:SetWidth(420)

    local matsHave = ns.MakeFlatBtn(details, 110, 24, "I Have Mats", "|cff66ccff")
    matsHave:SetPoint("BOTTOMLEFT", 10, 10)
    matsHave:SetScript("OnClick", function()
        ns.craftRequestMats = "HAVE"
        matsHave.active = true; matsNeed.active = false
        ns.RefreshCraftRequestView(p)
    end)
    local matsNeed = ns.MakeFlatBtn(details, 150, 24, "Need Crafter Mats", "|cff66ccff")
    matsNeed:SetPoint("LEFT", matsHave, "RIGHT", 8, 0)
    matsNeed:SetScript("OnClick", function()
        ns.craftRequestMats = "NEED"
        matsHave.active = false; matsNeed.active = true
        ns.RefreshCraftRequestView(p)
    end)
    p.matsHave = matsHave; p.matsNeed = matsNeed

    local postBtn = ns.MakeFlatBtn(details, 128, 24, "Post Request", "|cff55cc55")
    postBtn:SetPoint("BOTTOMRIGHT", -10, 10)
    postBtn:SetScript("OnClick", function()
        local selected = ns.craftRequestRecipe
        if not selected then
            print("|cffe5b84b[The Red Book]|r Select a scanned recipe first.")
            return
        end
        ns.InitDB()
        RedBookDB.craftRequests = RedBookDB.craftRequests or {}
        local id = string.format("%d-%s", time(), ns.GetPlayerFullName() or "Unknown"):gsub(" ", "")
        local req = { who = ns.GetPlayerFullName(), prof = selected.prof, recipe = selected.name, mats = ns.craftRequestMats, time = time() }
        RedBookDB.craftRequests[id] = req
        ns.QueueGuildSync(string.format("CRAFT_REQ|%s|%s|%s|%s|%s|%d|", id, CleanCraftMessageText(req.who), CleanCraftMessageText(req.prof), CleanCraftMessageText(req.recipe), req.mats, req.time))
        RefreshCraftRequestRows(p)
    end)

    local boardTitle = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    boardTitle:SetPoint("TOPLEFT", 318, -270); boardTitle:SetText("|cffe5b84bGuild Craft Requests|r")

    local requestScroll = CreateFrame("ScrollFrame", "RedBookCraftRequestScroll", p, "UIPanelScrollFrameTemplate")
    requestScroll:SetPoint("TOPLEFT", 306, -290); requestScroll:SetPoint("BOTTOMRIGHT", -28, 24)
    local requestChild = CreateFrame("Frame", nil, requestScroll); requestChild:SetSize(400, 200); requestScroll:SetScrollChild(requestChild)
    ns.StyleScrollFrame(requestScroll)
    p.requestScroll = requestScroll; p.requestChild = requestChild

    f.craftRequestsPanel = p
    return p
end

function ns.RefreshCraftRequestView(p)
    local candidates = GetCraftRecipeCandidates()
    p = p or ns.EnsureCraftRequestsView(ns.bookFrame)
    p.matsHave.active = ns.craftRequestMats == "HAVE"
    p.matsNeed.active = ns.craftRequestMats == "NEED"
    p.matsHave:SetBackdropColor(p.matsHave.active and 0.19 or 0.075, p.matsHave.active and 0.145 or 0.080, p.matsHave.active and 0.075 or 0.095, 1)
    p.matsNeed:SetBackdropColor(p.matsNeed.active and 0.19 or 0.075, p.matsNeed.active and 0.145 or 0.080, p.matsNeed.active and 0.075 or 0.095, 1)

    for _, row in ipairs(p.recipeRows) do row:Hide() end
    p.recipeChild:SetWidth(math.max(250, p.recipeChild:GetWidth()))
    p.recipeChild:SetHeight(math.max(200, #candidates * 28))
    for idx, candidate in ipairs(candidates) do
        local row = p.recipeRows[idx]
        if not row then
            row = ns.MakeFlatBtn(p.recipeChild, 252, 24, candidate.name, "|cff9f9a8f")
            p.recipeRows[idx] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(idx - 1) * 28)
        row:SetWidth(math.max(1, p.recipeChild:GetParent():GetWidth() - 12))
        row.txt:SetText("|cff9f9a8f" .. candidate.prof .. "|r\n" .. candidate.name)
        row:SetHeight(24)
        row.active = (ns.craftRequestRecipe and ns.craftRequestRecipe.name == candidate.name and ns.craftRequestRecipe.prof == candidate.prof)
        row:SetBackdropColor(row.active and 0.19 or 0.075, row.active and 0.145 or 0.080, row.active and 0.075 or 0.095, 1)
        row:SetScript("OnClick", function()
            ns.craftRequestRecipe = candidate
            ns.RefreshCraftRequestView(p)
        end)
        row:Show()
    end
    if ns.craftRequestRecipe then
        p.details.recipeLabel:SetText("|cfff0e2c6" .. ns.craftRequestRecipe.prof .. "|r - |cffe5b84b" .. ns.craftRequestRecipe.name .. "|r")
        local reagents = GetCraftReagents(ns.craftRequestRecipe.name)
        if #reagents == 0 then
            p.details.matsLabel:SetText("|cffaaa38fRequired reagents are not exposed by this client while this recipe is selected.|r")
        else
            local parts = {}
            for _, reagent in ipairs(reagents) do table.insert(parts, reagent.quantity .. "x " .. reagent.name) end
            p.details.matsLabel:SetText("Reagents: " .. table.concat(parts, ", "))
        end
    else
        p.details.recipeLabel:SetText("|cffaaa38fNo scanned recipes available.|r")
        p.details.matsLabel:SetText("|cffaaa38fOpen a profession window and rescan learned recipes.|r")
    end
    RefreshCraftRequestRows(p)
end

function ns.BuildCraftRequestsView(f)
    ns.InitDB()
    local p = ns.EnsureCraftRequestsView(f)
    p:Show()
    ns.RefreshCraftRequestView(p)
    ns.SetSectionTitle(f, "|cffe5b84bCrafting: Requests|r")
end

function ns.HideCrafterPanels(f)
    if f and f.craftRequestsPanel then f.craftRequestsPanel:Hide() end
    if f and f.crafterPanel then f.crafterPanel:Hide() end
end

do
    local previousHandleAddonSync = ns.HandleAddonSync
    ns.HandleAddonSync = function(msg, sender)
        local kind, p1, p2, p3, p4, p5, p6 = strsplit("|", tostring(msg or ""), 7)
        if kind == "CRAFT_REQ" then
            ns.InitDB()
            RedBookDB.craftRequests = RedBookDB.craftRequests or {}
            if p1 and p1 ~= "" then
                local stamp, target = tostring(p6 or ""):match("^(%d*)|?(.*)$")
                RedBookDB.craftRequests[p1] = {
                    who = ns.CleanName(p2 or sender),
                    prof = p3,
                    recipe = p4,
                    mats = p5,
                    time = tonumber(stamp) or time(),
                    target = (target and target ~= "") and ns.CleanName(target) or nil
                }
                if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "CRAFTERS" then ns.bookFrame:RefreshPages() end
            end
        elseif kind == "CRAFT_FULFILL" then
            ns.InitDB()
            RedBookDB.craftRequests = RedBookDB.craftRequests or {}
            local req = p1 and RedBookDB.craftRequests[p1]
            if req then
                req.fulfilledBy = ns.CleanName(p2 or sender)
                req.fulfilledTime = tonumber(p5) or time()
                if ns.bookFrame and ns.bookFrame:IsShown() and ns.currentFilter == "CRAFTERS" then ns.bookFrame:RefreshPages() end
            end
        elseif previousHandleAddonSync then
            return previousHandleAddonSync(msg, sender)
        end
    end
end

