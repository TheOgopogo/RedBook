local addonName, ns = ...

-- Roster > Standing: the officers' private ban list, discipline record and trials (logic and sync in RedBook_Standing.lua).
-- One panel with three modes. Uses the shared list helpers exported by RedBook_GivingUI.lua (ns.ListKit).

local S = ns.Standing
local Kit = ns.ListKit
local GOLD, GREY, GREEN, RED, BLUE, ORANGE = "|cffd4af37", "|cff8e887e", "|cff44ff88", "|cffff5555", "|cff55bbff", "|cffffa030"

local function IsOfficer() return ns.IsOfficer and ns.IsOfficer() and true or false end
local function Refresh() if ns.RefreshStandingView then ns.RefreshStandingView() end end
local function Fail(err) print("|cffd9383a[The Red Book]|r " .. tostring(err)) end

-- ---------------------------------------------------------------------------
-- Forms
-- ---------------------------------------------------------------------------
ns.RegisterForm("STAND_BAN", {
    icon = "Interface\\Icons\\Ability_Rogue_Disguise", color = "ffff5555",
    title = "Add to the ban list",
    desc = "Officers only. A banned name is flagged when it joins the guild. List known alts too, and give a number of days for a timed ban or leave it empty for a permanent one.",
    accept = "Add Ban",
    fields = {
        { key = "name", label = "Character name", hint = "e.g. Griefer", max = 20, default = function(arg) return arg end },
        { key = "reason", label = "Reason", hint = "e.g. Scammed a member in trade", max = 100 },
        { key = "days", label = "Days (empty = permanent)", hint = "e.g. 30", max = 4, numeric = true, optional = true },
        { key = "alts", label = "Known alts", hint = "names separated by commas", max = 60, optional = true },
    },
    onAccept = function(v)
        local rec, err = S.Ban(v.name, v.reason, v.days, v.alts)
        if not rec then return false, err end
    end,
})

ns.RegisterForm("STAND_ACT", {
    icon = "Interface\\Icons\\INV_Misc_Note_05", color = "ffffa030",
    title = "Record discipline",
    desc = "Written for the officers only, so the next officer sees the history. The strike count and the suggested next step come from the unresolved warnings of the last 90 days.",
    accept = "Record",
    fields = {
        { key = "name", label = "Character name", hint = "e.g. Pat", max = 20, default = function(arg) return arg end },
        { key = "level", label = "Level (1-4)", hint = "1 note, 2 verbal warning, 3 written warning, 4 suspension", max = 1, numeric = true, default = 2 },
        { key = "reason", label = "What happened", hint = "e.g. Ninja-looted in Scholomance", max = 100 },
        { key = "days", label = "Suspension days", hint = "only for level 4", max = 3, numeric = true, optional = true },
    },
    onAccept = function(v)
        local level = S.LEVELS[tonumber(v.level) or 0]
        if not level then return false, "Level must be 1, 2, 3 or 4." end
        local rec, err = S.AddAction(v.name, level.key, v.reason, v.days)
        if not rec then return false, err end
    end,
})

ns.RegisterForm("STAND_TRIAL", {
    icon = "Interface\\Icons\\INV_Misc_Note_01", color = "ff55bbff",
    title = "Start a trial",
    desc = "A trial period for a new member. You are reminded when it is about to end, so nobody is forgotten.",
    accept = "Start Trial",
    fields = {
        { key = "name", label = "Character name", hint = "e.g. Sherry", max = 20, default = function(arg) return arg end },
        { key = "days", label = "Days", hint = "e.g. 14", max = 3, numeric = true, default = 14 },
        { key = "note", label = "Note", hint = "e.g. Mage, wants raiding", max = 100, optional = true },
    },
    onAccept = function(v)
        local rec, err = S.StartTrial(v.name, v.days, v.note)
        if not rec then return false, err end
    end,
})

ns.RegisterForm("STAND_EXTEND", {
    icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", color = "ff55bbff",
    title = "Extend %s's trial",
    desc = "Adds days to the trial and keeps it active.",
    accept = "Extend",
    fields = { { key = "days", label = "Extra days", hint = "e.g. 7", max = 3, numeric = true, default = 7 } },
    onAccept = function(v, name)
        if not S.SetTrial(name, "EXTEND", v.days) then return false, "That trial could not be extended." end
    end,
})

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
local MODES = {
    { key = "BANS", label = "Ban list" },
    { key = "DISCIPLINE", label = "Discipline" },
    { key = "TRIALS", label = "Trials" },
}

local function DateText(stamp) return date("%b %d", stamp) end

local function FillBans(card)
    card.title:SetText(GOLD .. "Ban list (do not invite)|r")
    card.blurb:SetText(GREY .. "Banned names are flagged the moment they join the guild, and the scanner and invite buttons will warn about them. Listed alts are covered too. This list is shared with officers only.|r")
    local list = S.ListBans()
    card.list:Fill(list, function(row, rec)
        row.title:SetText(RED .. rec.name .. "|r" .. (rec.expires and rec.expires > 0 and (GREY .. "  until " .. DateText(rec.expires) .. "|r") or (GREY .. "  permanent|r")))
        row.sub:SetText(GREY .. tostring(rec.reason) .. "  -  " .. tostring(rec.by) .. ", " .. Kit.Age(rec.stamp) .. ((rec.alts and rec.alts ~= "") and ("  -  alts: " .. rec.alts) or "") .. "|r")
        row.tip = rec.name .. ": " .. tostring(rec.reason) .. "\nListed by " .. tostring(rec.by) .. " " .. Kit.Age(rec.stamp) .. ((rec.alts and rec.alts ~= "") and ("\nAlts: " .. rec.alts) or "")
        row:SetButtons({ { text = "Lift", color = "|cff44ff88", width = 50, fn = function() S.Lift(rec.name) end } })
    end, "Nobody is banned. Add a name when someone should never be invited.")
    return #list .. " ban" .. (#list == 1 and "" or "s")
end

local function FillDiscipline(card)
    card.title:SetText(GOLD .. "Discipline record|r")
    card.blurb:SetText(GREY .. "Notes, warnings and suspensions, newest first. Three unresolved warnings in 90 days suggests removal. Resolve an entry when the matter is settled; it stays on record.|r")
    local list = S.ListActions()
    local strikes = 0
    card.list:Fill(list, function(row, rec)
        local level = S.LEVEL_BY_KEY[rec.level] or S.LEVELS[1]
        row.title:SetText((rec.resolved and GREY or "|cfff0e2c6") .. rec.name .. "|r  " .. (rec.resolved and GREY or level.color) .. level.label .. "|r"
            .. (rec.resolved and (GREY .. " (resolved)|r") or ""))
        local active = S.ActiveStrikes(rec.name)
        row.sub:SetText(GREY .. tostring(rec.reason) .. "  -  " .. tostring(rec.by) .. ", " .. Kit.Age(rec.stamp)
            .. (rec.level == "SUSPEND" and (rec.untilStamp or 0) > 0 and ("  -  until " .. DateText(rec.untilStamp)) or "") .. "|r")
        row.tip = rec.name .. " - " .. level.label .. "\n" .. tostring(rec.reason) .. "\nRecorded by " .. tostring(rec.by) .. " " .. Kit.Age(rec.stamp)
            .. "\n\nActive warnings: " .. active .. "\nSuggested next step: " .. S.NextStep(rec.name)
        row:SetButtons({ { text = rec.resolved and "Reopen" or "Resolve", color = "|cffe5b84b", width = 62, fn = function() S.ResolveAction(rec, not rec.resolved) end } })
        if not rec.resolved and rec.level ~= "NOTE" then strikes = strikes + 1 end
    end, "No discipline recorded. That is a good sign.")
    return strikes .. " open warning" .. (strikes == 1 and "" or "s")
end

local function FillTrials(card)
    card.title:SetText(GOLD .. "Trials|r")
    card.blurb:SetText(GREY .. "New members on trial. Officers are reminded at login when a trial has two days or less left. Pass, extend or fail it when the time comes.|r")
    local list = S.ListTrials()
    local due = #S.TrialsDue()
    card.list:Fill(list, function(row, rec)
        local active = rec.status == "ACTIVE"
        local day, left = S.TrialDay(rec), S.TrialDaysLeft(rec)
        if active then
            row.title:SetText("|cfff0e2c6" .. rec.name .. "|r  " .. BLUE .. "day " .. math.min(day, rec.days) .. " of " .. rec.days .. "|r"
                .. (left < 0 and (RED .. "  overdue|r") or (left <= 2 and (ORANGE .. "  ends " .. (left == 0 and "today" or ("in " .. left .. "d")) .. "|r") or "")))
        else
            row.title:SetText(GREY .. rec.name .. "|r  " .. (rec.status == "PASSED" and (GREEN .. "passed|r") or (RED .. "failed|r")))
        end
        row.sub:SetText(GREY .. (rec.note ~= "" and (tostring(rec.note) .. "  -  ") or "") .. "started " .. Kit.Age(rec.start) .. " by " .. tostring(rec.by) .. "|r")
        local bar = row:EnsureBar()
        bar:SetValue(math.max(0, math.min(1, day / math.max(1, rec.days))))
        bar:SetStatusBarColor(left < 0 and 1 or 0.33, left < 0 and 0.33 or 0.73, 1 * (left < 0 and 0.33 or 1), 1)
        bar:SetShown(active)
        local buttons = {}
        if active then
            buttons[#buttons + 1] = { text = "Pass", color = "|cff44ff88", width = 46, fn = function() S.SetTrial(rec.name, "PASSED") end }
            buttons[#buttons + 1] = { text = "Extend", color = "|cffe5b84b", width = 58, fn = function() ns.ShowForm("STAND_EXTEND", rec.name) end }
            buttons[#buttons + 1] = { text = "Fail", color = "|cffff7766", width = 46, fn = function() S.SetTrial(rec.name, "FAILED") end }
        end
        row:SetButtons(buttons)
    end, "Nobody is on trial. Start one when a new member joins.")
    return due > 0 and (due .. " ending soon") or (#S.ListTrials(true) .. " active")
end

local function EnsurePanel(f)
    if f.standingPanel then return f.standingPanel end
    local p = ns.CreateCard(f, "Roster - Standing", 0, 0)
    ns.ApplySubpanelGeometry(p, f)
    p:SetBackdropColor(0.055, 0.058, 0.070, 1)
    p.mode = "BANS"
    p.pills = {}
    local previous
    for _, mode in ipairs(MODES) do
        local pill = ns.CreatePillButton(p, 96, 22, mode.label)
        pill.mode = mode.key
        if previous then pill:SetPoint("LEFT", previous, "RIGHT", 4, 0) else pill:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -36) end
        pill:SetScript("OnClick", function() p.mode = mode.key; Refresh() end)
        p.pills[#p.pills + 1] = pill
        previous = pill
    end
    p.summary = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.summary:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -14)
    p.summary:SetJustifyH("RIGHT")
    p.card = Kit.NewCard(p, "", "")
    p.card:ClearAllPoints()
    p.card:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -66)
    p.card:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 12)
    p.card.list = Kit.NewList(p.card, 84)
    local function Action(text, color, width, anchor, fn)
        local button = ns.MakeFlatBtn(p.card, width, 22, text, color)
        if anchor then button:SetPoint("RIGHT", anchor, "LEFT", -4, 0) else button:SetPoint("TOPRIGHT", p.card, "TOPRIGHT", -10, -8) end
        button:SetScript("OnClick", fn)
        return button
    end
    p.card.addBan = Action("Add ban", "|cffff7766", 80, nil, function() ns.ShowForm("STAND_BAN") end)
    p.card.importMarks = Action("Import marks", "|cff88ccff", 100, p.card.addBan, function()
        local counts = S.ImportMarks()
        print("|cffd9383a[The Red Book]|r Imported " .. counts.bans .. " ban(s), " .. counts.trials .. " trial(s) and " .. counts.warnings .. " warning(s) from your older marks.")
        Refresh()
    end)
    p.card.addAct = Action("Record", "|cffffa030", 70, nil, function() ns.ShowForm("STAND_ACT") end)
    p.card.addTrial = Action("Start trial", "|cff55bbff", 90, nil, function() ns.ShowForm("STAND_TRIAL") end)
    f.standingPanel = p
    return p
end

function ns.RenderStandingTab(f)
    local p = EnsurePanel(f)
    p:Show()
    p.title:SetText(GOLD .. "Roster - Standing|r")
    local officer = IsOfficer()
    for _, pill in ipairs(p.pills) do pill:SetActive(pill.mode == p.mode) end
    p.card.addBan:SetShown(officer and p.mode == "BANS")
    p.card.importMarks:SetShown(officer and p.mode == "BANS")
    p.card.addAct:SetShown(officer and p.mode == "DISCIPLINE")
    p.card.addTrial:SetShown(officer and p.mode == "TRIALS")
    if not officer then
        p.card.title:SetText(GOLD .. "Officers only|r")
        p.card.blurb:SetText(GREY .. "The ban list, discipline record and trials are private to the officers and are never sent to other members.|r")
        p.card.list:Fill({}, function() end, "Nothing to show.")
        p.summary:SetText("")
        return
    end
    local summary
    if p.mode == "BANS" then summary = FillBans(p.card)
    elseif p.mode == "DISCIPLINE" then summary = FillDiscipline(p.card)
    else summary = FillTrials(p.card) end
    p.summary:SetText(GREY .. summary .. "|r")
end

function ns.RefreshStandingView()
    local f = ns.bookFrame
    if f and f.standingPanel and f.standingPanel:IsShown() and not f.compact and ns.mainPage == "ROSTER" and ns.currentFilter == "STANDING" then
        ns.RenderStandingTab(f)
    end
end

function ns.HideStandingPanels(f)
    if f and f.standingPanel then f.standingPanel:Hide() end
end

SLASH_REDBOOKSTAND1 = "/rbstand"
SlashCmdList["REDBOOKSTAND"] = function(arg)
    arg = strtrim(arg or ""):lower()
    if ns.CreateBookUI then ns.CreateBookUI() end
    ns.mainPage, ns.currentFilter = "ROSTER", "STANDING"
    local f = ns.bookFrame
    if f then
        if f.standingPanel then f.standingPanel.mode = (arg == "discipline" or arg == "trials") and arg:upper() or "BANS" end
        f:Show(); f:RefreshPages()
    end
end
