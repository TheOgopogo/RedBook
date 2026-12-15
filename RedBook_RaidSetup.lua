local addonName, ns = ...

-- Raid Setup board: a roster pool on the left, up to 8 groups of 5 on the right. Click a member (or a placed
-- slot) to pick them up, click a slot to put them down (an occupied slot swaps), right-click a slot to empty it,
-- click the role badge to cycle Tank / Healer / DPS. Plans are stored on this client in RedBookDB.raidSetup.
local RS = {}
ns.RS = RS

local TARGETS = { [5] = { 1, 1 }, [10] = { 2, 2 }, [20] = { 2, 4 }, [40] = { 4, 8 } }
local SIZES = { 5, 10, 20, 40 }
local ROLES = { "Tank", "Healer", "DPS" }
local ROLE_COLOR = { Tank = "ff5599ff", Healer = "ff44dd88", DPS = "ffff6655" }
local ROLE_SHORT = { Tank = "T", Healer = "H", DPS = "D" }
local POOL_LIMIT = 150

-- ---------------------------------------------------------------------------
-- Plan logic (no UI)
-- ---------------------------------------------------------------------------
function RS.NormalizeRole(text)
    local s = tostring(text or ""):lower()
    if s:find("tank") then return "Tank" end
    if s:find("heal") then return "Healer" end
    return "DPS"
end

function RS.DefaultRole(classFile)
    return classFile == "PRIEST" and "Healer" or "DPS"
end

function RS.GroupCount(size) return math.ceil((size or 10) / 5) end

function RS.Get()
    ns.InitDB()
    local plan = RedBookDB.raidSetup
    if type(plan) ~= "table" then plan = {}; RedBookDB.raidSetup = plan end
    plan.size = TARGETS[plan.size] and plan.size or 10
    plan.groups = plan.groups or {}
    for g = 1, 8 do plan.groups[g] = plan.groups[g] or {} end
    return plan
end

function RS.Find(name)
    local plan, want = RS.Get(), ns.CleanName(name):lower()
    for g = 1, RS.GroupCount(plan.size) do
        for slot = 1, 5 do
            local member = plan.groups[g][slot]
            if member and member.name:lower() == want then return g, slot end
        end
    end
end

-- Puts a member into a slot. A member who is already placed moves there, and whoever sat there takes their old slot.
function RS.Place(g, slot, member)
    local plan = RS.Get()
    if g < 1 or g > RS.GroupCount(plan.size) or slot < 1 or slot > 5 or not member or not member.name then return false end
    local oldG, oldSlot = RS.Find(member.name)
    local displaced = plan.groups[g][slot]
    if oldG then plan.groups[oldG][oldSlot] = displaced end
    plan.groups[g][slot] = { name = member.name, classFile = member.classFile or "", role = member.role or RS.DefaultRole(member.classFile) }
    return true
end

function RS.Remove(g, slot)
    RS.Get().groups[g][slot] = nil
end

function RS.CycleRole(g, slot)
    local member = RS.Get().groups[g][slot]
    if not member then return end
    for i, role in ipairs(ROLES) do
        if role == member.role then member.role = ROLES[(i % #ROLES) + 1]; return member.role end
    end
    member.role = "DPS"
end

function RS.Clear()
    local plan = RS.Get()
    for g = 1, 8 do plan.groups[g] = {} end
end

function RS.SetSize(size)
    local plan = RS.Get()
    if not TARGETS[size] then return end
    plan.size = size
    for g = RS.GroupCount(size) + 1, 8 do plan.groups[g] = {} end
end

function RS.Counts()
    local counts = { Tank = 0, Healer = 0, DPS = 0, total = 0, classes = {} }
    local plan = RS.Get()
    for g = 1, RS.GroupCount(plan.size) do
        for slot = 1, 5 do
            local member = plan.groups[g][slot]
            if member then
                counts[member.role] = (counts[member.role] or 0) + 1
                counts.total = counts.total + 1
                if member.classFile ~= "" then counts.classes[member.classFile] = (counts.classes[member.classFile] or 0) + 1 end
            end
        end
    end
    return counts
end

function RS.Targets()
    local plan = RS.Get()
    local target = TARGETS[plan.size]
    return target[1], target[2]
end

-- Tanks go together into the first groups, one healer is spread into each group, DPS fill what is left.
-- Returns how many were placed and how many did not fit.
function RS.AutoBuild(candidates)
    RS.Clear()
    local plan = RS.Get()
    local groups = RS.GroupCount(plan.size)
    local lists = { Tank = {}, Healer = {}, DPS = {} }
    for _, candidate in ipairs(candidates or {}) do
        local role = lists[candidate.role] and candidate.role or RS.DefaultRole(candidate.classFile)
        table.insert(lists[role], candidate)
    end
    local placed, unplaced = 0, 0
    local function Put(candidate, firstGroup)
        for offset = 0, groups - 1 do
            local g = ((firstGroup - 1 + offset) % groups) + 1
            for slot = 1, 5 do
                if not plan.groups[g][slot] then
                    plan.groups[g][slot] = { name = candidate.name, classFile = candidate.classFile or "",
                        role = lists[candidate.role] and candidate.role or RS.DefaultRole(candidate.classFile) }
                    placed = placed + 1
                    return
                end
            end
        end
        unplaced = unplaced + 1
    end
    for _, candidate in ipairs(lists.Tank) do Put(candidate, 1) end
    for i, candidate in ipairs(lists.Healer) do Put(candidate, i) end
    for _, candidate in ipairs(lists.DPS) do Put(candidate, 1) end
    return placed, unplaced
end

function RS.UpcomingEvents()
    ns.InitDB()
    local out, cutoff = {}, time() - 6 * 3600
    for _, event in ipairs(RedBookDB.raidEvents or {}) do
        if (tonumber(event.start) or 0) == 0 or event.start >= cutoff then out[#out + 1] = event end
    end
    table.sort(out, function(a, b) return (tonumber(a.start) or 0) < (tonumber(b.start) or 0) end)
    return out
end

-- YES signups first, then MAYBE, each by signup time. classOf maps lower-case name -> class file.
function RS.EventCandidates(event, classOf)
    local out = {}
    if not event then return out end
    for name, signup in pairs(event.signups or {}) do
        if signup.s == "YES" or signup.s == "MAYBE" then
            local classFile = (classOf and classOf[name:lower()]) or ""
            out[#out + 1] = { name = name, classFile = classFile, status = signup.s, ts = tonumber(signup.ts) or 0,
                role = signup.role and RS.NormalizeRole(signup.role) or RS.DefaultRole(classFile) }
        end
    end
    table.sort(out, function(a, b)
        if a.status ~= b.status then return a.status == "YES" end
        if a.ts ~= b.ts then return a.ts < b.ts end
        return a.name < b.name
    end)
    return out
end

-- ---------------------------------------------------------------------------
-- View
-- ---------------------------------------------------------------------------
local function ClassHex(classFile)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if color then
        return string.format("ff%02x%02x%02x", math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5))
    end
    return "ffcccccc"
end

local function Roster()
    local list, classOf = {}, {}
    for i = 1, (IsInGuild() and GetNumGuildMembers() or 0) do
        local name, _, _, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
        if name then
            local clean = ns.CleanName(name)
            list[#list + 1] = { name = clean, classFile = classFile or "", online = online and true or false, level = tonumber(level) or 0 }
            classOf[clean:lower()] = classFile or ""
        end
    end
    return list, classOf
end

ns.rsFilter = ns.rsFilter or { online = false, signed = false, search = "" }
ns.rsEventIndex = ns.rsEventIndex or 1

local function CurrentEvent()
    local events = RS.UpcomingEvents()
    if #events == 0 then return nil, events end
    if ns.rsEventIndex > #events then ns.rsEventIndex = 1 end
    return events[ns.rsEventIndex], events
end

local function RefreshBoard(f)
    local p = f.raidSetupPanel
    if p then ns.RefreshRaidSetup(f) end
end

local function SlotClick(f, g, slot, button)
    local member = RS.Get().groups[g][slot]
    if button == "RightButton" then
        if member then RS.Remove(g, slot) end
        ns.rsArmed = nil
    elseif ns.rsArmed then
        RS.Place(g, slot, ns.rsArmed)
        ns.rsArmed = nil
    elseif member then
        ns.rsArmed = { name = member.name, classFile = member.classFile, role = member.role }
    end
    RefreshBoard(f)
end

local function MakePill(parent, w, label)
    return ns.CreatePillButton(parent, w, 22, label)
end

local function BuildPool(f, p)
    local c = ns.CreateCard(p, "Roster Pool", 0, 0)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", 10, -10); c:SetPoint("BOTTOMLEFT", 10, 10)
    c:SetWidth(280)
    c.online = MakePill(c, 84, "Online only")
    c.online:SetPoint("TOPLEFT", 10, -34)
    c.online:SetScript("OnClick", function() ns.rsFilter.online = not ns.rsFilter.online; RefreshBoard(f) end)
    c.signed = MakePill(c, 96, "Signed up")
    c.signed:SetPoint("TOPLEFT", c.online, "TOPRIGHT", 6, 0)
    c.signed:SetScript("OnClick", function() ns.rsFilter.signed = not ns.rsFilter.signed; RefreshBoard(f) end)
    c.search = CreateFrame("EditBox", nil, c, "BackdropTemplate")
    c.search:SetPoint("TOPLEFT", 10, -62); c.search:SetPoint("TOPRIGHT", -10, -62)
    c.search:SetHeight(24); c.search:SetMaxLetters(30); c.search:SetTextInsets(8, 8, 0, 0)
    ns.Form.StyleInput(c.search)
    ns.AddEditHint(c.search, "Search members")
    c.search:SetScript("OnTextChanged", function(self, user)
        if user then ns.rsFilter.search = strtrim(self:GetText() or ""); RefreshBoard(f) end
    end)
    c.armed = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.armed:SetPoint("TOPLEFT", 12, -94); c.armed:SetPoint("TOPRIGHT", -12, -94)
    c.armed:SetHeight(28)
    c.armed:SetJustifyH("LEFT"); c.armed:SetJustifyV("TOP"); c.armed:SetWordWrap(true)
    local scroll = CreateFrame("ScrollFrame", nil, c)
    scroll:SetPoint("TOPLEFT", 10, -126); scroll:SetPoint("BOTTOMRIGHT", -10, 10)
    scroll:EnableMouseWheel(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    ns.StyleScrollFrame(scroll)
    c.scroll, c.child, c.rows = scroll, child, {}
    return c
end

local function BuildBoard(f, p, pool)
    local b = ns.CreateCard(p, "Raid Groups", 0, 0)
    b.title:Hide()
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", pool, "TOPRIGHT", 10, 0); b:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 10)

    b.sizePills = {}
    for i, size in ipairs(SIZES) do
        local pill = MakePill(b, 44, tostring(size))
        if i == 1 then pill:SetPoint("TOPLEFT", 76, -8) else pill:SetPoint("TOPLEFT", b.sizePills[i - 1], "TOPRIGHT", 4, 0) end
        pill.size = size
        pill:SetScript("OnClick", function() RS.SetSize(size); ns.rsArmed = nil; RefreshBoard(f) end)
        b.sizePills[i] = pill
    end
    b.clear = MakePill(b, 60, "Clear")
    b.clear.txt:SetText("|cffff6666Clear|r")
    b.clear:SetPoint("TOPRIGHT", -10, -8)
    b.clear:SetScript("OnClick", function() RS.Clear(); ns.rsArmed = nil; RefreshBoard(f) end)
    b.build = MakePill(b, 104, "Auto-build")
    b.build.txt:SetText("|cff44ff88Auto-build|r")
    b.build:SetPoint("TOPRIGHT", -10, -36)
    b.build:SetScript("OnClick", function()
        local event = CurrentEvent()
        local roster, classOf = Roster()
        local candidates = RS.EventCandidates(event, classOf)
        local source = event and ("signups for " .. tostring(event.title)) or "online guildies"
        if #candidates == 0 then
            for _, member in ipairs(roster) do
                if member.online then
                    candidates[#candidates + 1] = { name = member.name, classFile = member.classFile, role = RS.DefaultRole(member.classFile) }
                end
            end
            source = "online guildies"
        end
        local placed, unplaced = RS.AutoBuild(candidates)
        print("|cffd9383a[The Red Book]|r Auto-build placed " .. placed .. " from " .. source .. (unplaced > 0 and (" (" .. unplaced .. " did not fit)") or "") .. ".")
        ns.rsArmed = nil
        RefreshBoard(f)
    end)
    b.sizeLabel = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.sizeLabel:SetPoint("TOPLEFT", 12, -13)
    b.sizeLabel:SetText("|cffd4af37Raid size|r")
    b.event = MakePill(b, 0, "Event")
    b.event:SetPoint("TOPLEFT", 10, -36); b.event:SetPoint("TOPRIGHT", b.build, "TOPLEFT", -6, 0)
    b.event:SetScript("OnClick", function() ns.rsEventIndex = ns.rsEventIndex + 1; RefreshBoard(f) end)
    b.meter = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.meter:SetPoint("TOPLEFT", 14, -66); b.meter:SetPoint("TOPRIGHT", -14, -66)
    b.meter:SetJustifyH("LEFT"); b.meter:SetWordWrap(false)
    b.classes = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.classes:SetPoint("TOPLEFT", 14, -86); b.classes:SetPoint("TOPRIGHT", -14, -86)
    b.classes:SetJustifyH("LEFT"); b.classes:SetWordWrap(false)

    local scroll = CreateFrame("ScrollFrame", nil, b)
    scroll:SetPoint("TOPLEFT", 10, -108); scroll:SetPoint("BOTTOMRIGHT", -10, 10)
    scroll:EnableMouseWheel(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    ns.StyleScrollFrame(scroll)
    b.scroll, b.child, b.boxes = scroll, child, {}
    for g = 1, 8 do
        local box = ns.MakeFlatBox(child, 0.075, 0.08, 0.10, 0.98)
        local column, row = (g - 1) % 2, math.floor((g - 1) / 2)
        local top = -row * 160
        if column == 0 then
            box:SetPoint("TOPLEFT", child, "TOPLEFT", 0, top); box:SetPoint("TOPRIGHT", child, "TOP", -3, top)
        else
            box:SetPoint("TOPLEFT", child, "TOP", 3, top); box:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, top)
        end
        box:SetHeight(154)
        box.head = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        box.head:SetPoint("TOPLEFT", 8, -6)
        box.head:SetText("|cffd4af37Group " .. g .. "|r")
        box.slots = {}
        for slot = 1, 5 do
            local button = ns.MakeFlatBtn(box, 0, 22, "", "|cfff0e2c6")
            button:SetPoint("TOPLEFT", box, "TOPLEFT", 5, -(24 + (slot - 1) * 25))
            button:SetPoint("TOPRIGHT", box, "TOPRIGHT", -5, -(24 + (slot - 1) * 25))
            button.txt:ClearAllPoints(); button.txt:SetPoint("TOPLEFT", 8, -5)
            button.txt:SetJustifyH("LEFT")
            button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            button:SetScript("OnClick", function(_, mouse) SlotClick(f, g, slot, mouse) end)
            button.badge = ns.MakeFlatBtn(button, 24, 16, "D", "|cffff6655")
            button.badge:SetPoint("TOPRIGHT", -3, -3)
            button.badge:SetScript("OnClick", function()
                if RS.Get().groups[g][slot] then RS.CycleRole(g, slot); RefreshBoard(f) end
            end)
            box.slots[slot] = button
        end
        b.boxes[g] = box
    end
    return b
end

function ns.RefreshRaidSetup(f)
    local p = f.raidSetupPanel
    if not p then return end
    local plan, filter, pool, board = RS.Get(), ns.rsFilter, p.pool, p.board
    local roster, classOf = Roster()
    local event, events = CurrentEvent()

    -- pool
    pool.online:SetActive(filter.online)
    pool.signed:SetActive(filter.signed)
    local signupInfo = {}
    for _, candidate in ipairs(RS.EventCandidates(event, classOf)) do signupInfo[candidate.name:lower()] = candidate end
    local entries, query = {}, (filter.search or ""):lower()
    for _, member in ipairs(roster) do
        local info = signupInfo[member.name:lower()]
        if (not filter.online or member.online) and (not filter.signed or info)
            and (query == "" or member.name:lower():find(query, 1, true)) then
            entries[#entries + 1] = { name = member.name, classFile = member.classFile, online = member.online, status = info and info.status,
                role = info and info.role or RS.DefaultRole(member.classFile) }
        end
    end
    table.sort(entries, function(a, c)
        if (a.status ~= nil) ~= (c.status ~= nil) then return a.status ~= nil end
        if a.online ~= c.online then return a.online end
        return a.name:lower() < c.name:lower()
    end)
    local armed = ns.rsArmed
    pool.armed:SetText(armed and ("|cffffd100Placing " .. armed.name .. "|r - click a slot (right-click a slot to empty it)")
        or "|cff9a9488Click a member, then a slot. Click a placed member to move them.|r")
    for i = 1, math.min(#entries, POOL_LIMIT) do
        local entry = entries[i]
        local row = pool.rows[i]
        if not row then
            row = ns.MakeFlatBtn(pool.child, 0, 22, "", "|cfff0e2c6")
            row.txt:ClearAllPoints(); row.txt:SetPoint("TOPLEFT", 8, -5)
            row.txt:SetJustifyH("LEFT")
            pool.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", pool.child, "TOPLEFT", 0, -(i - 1) * 24)
        row:SetPoint("TOPRIGHT", pool.child, "TOPRIGHT", 0, -(i - 1) * 24)
        local placedG = RS.Find(entry.name)
        local tag = (entry.status == "YES" and " |cff44ff88YES|r" or (entry.status == "MAYBE" and " |cffffd100?|r" or ""))
            .. (placedG and (" |cff9a9488G" .. placedG .. "|r") or "")
        row.txt:SetText("|c" .. ClassHex(entry.classFile) .. entry.name .. "|r" .. (entry.online and "" or " |cff666666(off)|r") .. tag)
        row:SetAlpha(placedG and 0.6 or 1)
        row:SetScript("OnClick", function()
            if armed and armed.name == entry.name then ns.rsArmed = nil
            else ns.rsArmed = { name = entry.name, classFile = entry.classFile, role = entry.role } end
            RefreshBoard(f)
        end)
        row:Show()
    end
    for i = math.min(#entries, POOL_LIMIT) + 1, #pool.rows do pool.rows[i]:Hide() end
    pool.child:SetWidth(math.max(1, pool.scroll:GetWidth()))
    pool.child:SetHeight(math.max(1, math.min(#entries, POOL_LIMIT) * 24))

    -- board header
    for _, pill in ipairs(board.sizePills) do pill:SetActive(pill.size == plan.size) end
    if event then
        board.event.txt:SetText("|cffd4af37Event: " .. tostring(event.title) .. "|r |cff9a9488(" .. ns.RaidEventDateText(event) .. ") - click for the next|r")
    else
        board.event.txt:SetText("|cff9a9488No upcoming events - Auto-build will use online guildies|r")
    end
    local counts = RS.Counts()
    local tankTarget, healTarget = RS.Targets()
    local function Chip(label, have, target)
        local color = have >= target and "ff44dd88" or (have > 0 and "ffffd100" or "ffff5555")
        return string.format("|c%s%s %d/%d|r", color, label, have, target)
    end
    board.meter:SetText(Chip("Tanks", counts.Tank, tankTarget) .. "    " .. Chip("Healers", counts.Healer, healTarget)
        .. "    |cffff6655DPS " .. counts.DPS .. "|r    |cffd8cfc0Total " .. counts.total .. "/" .. plan.size .. "|r")
    local classText = {}
    for classFile, n in pairs(counts.classes) do classText[#classText + 1] = { classFile = classFile, n = n } end
    table.sort(classText, function(a, c) return a.n > c.n or (a.n == c.n and a.classFile < c.classFile) end)
    for i, item in ipairs(classText) do classText[i] = string.format("|c%s%s %d|r", ClassHex(item.classFile), item.classFile:sub(1, 1) .. item.classFile:sub(2):lower(), item.n) end
    board.classes:SetText(#classText > 0 and table.concat(classText, "   ") or "|cff9a9488Nobody placed yet.|r")

    -- groups
    local groups = RS.GroupCount(plan.size)
    for g = 1, 8 do
        local box = board.boxes[g]
        box:SetShown(g <= groups)
        if g <= groups then
            for slot = 1, 5 do
                local button, member = box.slots[slot], plan.groups[g][slot]
                local isArmedSource = armed and member and member.name == armed.name
                if member then
                    button.txt:SetText("|c" .. ClassHex(member.classFile) .. member.name .. "|r")
                    button.badge:Show()
                    button.badge.txt:SetText("|c" .. ROLE_COLOR[member.role] .. ROLE_SHORT[member.role] .. "|r")
                else
                    button.txt:SetText("|cff55524b- empty -|r")
                    button.badge:Hide()
                end
                button:SetAlpha(isArmedSource and 0.55 or 1)
            end
        end
    end
    board.child:SetWidth(math.max(1, board.scroll:GetWidth()))
    board.child:SetHeight(math.max(1, math.ceil(groups / 2) * 160))
end

function ns.ShowRaidSetup(f)
    ns.SetSectionTitle(f, "|cffd4af37Raid Setup|r |cff8e887e(Build your raid, group by group)|r")
    if not f.raidSetupPanel then
        local p = ns.CreateCard(f, "", 0, 0)
        ns.ApplySubpanelGeometry(p, f)
        p.title:Hide()
        f.raidSetupPanel = p
        p.pool = BuildPool(f, p)
        p.board = BuildBoard(f, p, p.pool)
    end
    f.raidSetupPanel:Show()
    ns.RefreshRaidSetup(f)
end

function ns.HideRaidSetup(f)
    if f and f.raidSetupPanel then f.raidSetupPanel:Hide() end
end
