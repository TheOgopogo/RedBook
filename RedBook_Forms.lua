local addonName, ns = ...

-- Shared form kit: one dialog engine for every "type something in" popup, plus the input
-- styling and animated icon the inline composers use. Specs are registered once with
-- ns.RegisterForm and opened with ns.ShowForm(key, arg, data).
ns.Form = ns.Form or {}
local Form = ns.Form
local FORMS = {}

local DIALOG_W = 410
local DEFAULT_ACCENT = "ffd4af37"

function Form.HexRGB(hex)
    hex = tostring(hex or DEFAULT_ACCENT)
    return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

function Form.StyleInput(eb, multiline)
    eb:SetAutoFocus(false)
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetBackdrop(ns.ButtonBackdrop())
    eb:SetBackdropColor(0.11, 0.11, 0.14, 1)
    eb:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:HookScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
    end)
    eb:HookScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    end)
    if multiline then eb:SetMultiLine(true) end
    return eb
end

-- Grey "n/max" counter in the bottom-right corner of an edit box.
function Form.AddCounter(eb, max)
    local counter = eb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    counter:SetPoint("BOTTOMRIGHT", eb, "BOTTOMRIGHT", -8, 5)
    local function Update()
        local len = #(eb:GetText() or "")
        counter:SetText(string.format("|cff%s%d/%d|r", len >= max and "ff5555" or "888888", len, max))
    end
    eb:HookScript("OnTextChanged", Update)
    Update()
    eb.counter = counter
    return counter
end

-- Icon with a pulsing glow and a slowly turning shine. The animation is skipped quietly if the
-- client's animation API differs.
function Form.CreateIconHolder(parent, size)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(size, size)
    holder.glow = holder:CreateTexture(nil, "BACKGROUND")
    holder.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    holder.glow:SetBlendMode("ADD"); holder.glow:SetSize(size * 2, size * 2); holder.glow:SetPoint("CENTER")
    holder.shine = holder:CreateTexture(nil, "OVERLAY")
    holder.shine:SetTexture("Interface\\Cooldown\\star4")
    holder.shine:SetBlendMode("ADD"); holder.shine:SetSize(size * 1.65, size * 1.65); holder.shine:SetPoint("CENTER"); holder.shine:SetAlpha(0.55)
    holder.icon = holder:CreateTexture(nil, "ARTWORK")
    holder.icon:SetAllPoints(); holder.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    pcall(function()
        local pulse = holder.glow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.25); fade:SetToAlpha(0.95); fade:SetDuration(1.1); fade:SetSmoothing("IN_OUT")
        pulse:Play()
        local spin = holder.shine:CreateAnimationGroup()
        spin:SetLooping("REPEAT")
        local turn = spin:CreateAnimation("Rotation")
        turn:SetDegrees(-360); turn:SetDuration(9)
        spin:Play()
    end)
    function holder:SetLook(iconPath, hex)
        local r, g, b = Form.HexRGB(hex)
        if iconPath then self.icon:SetTexture(iconPath) end
        self.glow:SetVertexColor(r, g, b); self.shine:SetVertexColor(r, g, b)
    end
    return holder
end

-- ---------------------------------------------------------------------------
-- Dialog engine
-- ---------------------------------------------------------------------------
local dialog

local function Resolve(value, arg, data)
    if type(value) == "function" then return value(arg, data) end
    if type(value) == "string" and arg ~= nil and value:find("%%s") then return (value:format(tostring(arg))) end
    return value
end

local function ShowError(d, message)
    d.error:SetText(message and ("|cffff5555" .. message .. "|r") or "")
end

local function Submit(d)
    local spec = d.spec
    if not spec then return end
    local values = {}
    for i, field in ipairs(spec.fields or {}) do
        local box = d.fields[i].box
        local text = strtrim(box:GetText() or "")
        if text == "" and not field.optional then
            ShowError(d, "Please fill in: " .. tostring(field.label))
            box:SetFocus()
            return
        end
        if field.numeric and text ~= "" and not tonumber(text) then
            ShowError(d, tostring(field.label) .. " must be a number.")
            box:SetFocus()
            return
        end
        values[field.key] = field.numeric and tonumber(text) or text
    end
    local ok, err = true, nil
    if spec.onAccept then ok, err = spec.onAccept(values, d.arg, d.data) end
    if ok == false then
        ShowError(d, err or "That did not work.")
        return
    end
    d:Hide()
end

local function BuildDialog()
    local d = CreateFrame("Frame", "RedBookFormDialog", UIParent, "BackdropTemplate")
    d:SetSize(DIALOG_W, 220)
    d:SetPoint("CENTER", 0, 70)
    d:SetBackdrop(ns.ButtonBackdrop())
    d:SetBackdropColor(0.07, 0.075, 0.09, 0.99)
    d:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
    d:EnableMouse(true); d:SetMovable(true); d:SetClampedToScreen(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", function(self) self:StartMoving() end)
    d:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    ns.ConfigureInternalPopover(d)
    tinsert(UISpecialFrames, "RedBookFormDialog")

    d.stripe = d:CreateTexture(nil, "ARTWORK")
    d.stripe:SetPoint("TOPLEFT", 1, -1); d.stripe:SetPoint("TOPRIGHT", -1, -1); d.stripe:SetHeight(3)
    d.holder = Form.CreateIconHolder(d, 36)
    d.holder:SetPoint("TOPLEFT", 18, -20)
    d.title = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    d.title:SetPoint("TOPLEFT", 68, -22); d.title:SetPoint("TOPRIGHT", -16, -22)
    d.title:SetJustifyH("LEFT"); d.title:SetWordWrap(false)
    d.title:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
    d.desc = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d.desc:SetPoint("TOPLEFT", 68, -44); d.desc:SetPoint("TOPRIGHT", -16, -44)
    d.desc:SetJustifyH("LEFT"); d.desc:SetJustifyV("TOP"); d.desc:SetWordWrap(true)

    d.fields = {}
    d.error = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d.error:SetJustifyH("LEFT"); d.error:SetWordWrap(false)
    d.cancel = ns.MakeFlatBtn(d, 92, 26, "Cancel", "|cffd8cfc0")
    d.cancel:SetPoint("BOTTOMRIGHT", -16, 14)
    d.cancel:SetScript("OnClick", function() d:Hide() end)
    d.accept = ns.MakeFlatBtn(d, 130, 26, "OK", "|cff44ff88")
    d.accept:SetPoint("RIGHT", d.cancel, "LEFT", -8, 0)
    d.accept:SetScript("OnClick", function() Submit(d) end)
    d:SetScript("OnHide", function(self) self.spec = nil end)
    return d
end

local function EnsureField(d, index)
    local row = d.fields[index]
    if row then return row end
    row = {}
    row.label = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetJustifyH("LEFT")
    row.box = CreateFrame("EditBox", nil, d, "BackdropTemplate")
    Form.StyleInput(row.box)
    row.box:SetTextInsets(8, 8, 4, 4)
    row.box:SetScript("OnEscapePressed", function() d:Hide() end)
    row.box:SetScript("OnTabPressed", function()
        local nextRow = d.fields[index + 1]
        if nextRow and nextRow.box:IsShown() then nextRow.box:SetFocus() else d.fields[1].box:SetFocus() end
    end)
    row.box:SetScript("OnEnterPressed", function(self)
        local nextRow = d.fields[index + 1]
        if nextRow and nextRow.box:IsShown() then nextRow.box:SetFocus() else Submit(d) end
    end)
    row.box:HookScript("OnTextChanged", function() ShowError(d, nil) end)
    d.fields[index] = row
    return row
end

function ns.RegisterForm(key, spec)
    FORMS[key] = spec
end

function ns.HideForm()
    if dialog and dialog:IsShown() then dialog:Hide() end
end

function ns.ShowForm(key, arg, data)
    local spec = FORMS[key]
    if not spec then return end
    dialog = dialog or BuildDialog()
    local d = dialog
    d.spec, d.arg, d.data = spec, arg, data

    local accent = spec.color or DEFAULT_ACCENT
    local r, g, b = Form.HexRGB(accent)
    d.stripe:SetColorTexture(r, g, b, 0.9)
    d.holder:SetLook(spec.icon or "Interface\\Icons\\INV_Misc_Note_01", accent)
    d.title:SetText("|c" .. accent .. tostring(Resolve(spec.title, arg, data) or "") .. "|r")
    d.desc:SetText("|cffd8cfc0" .. tostring(Resolve(spec.desc, arg, data) or "") .. "|r")
    d.accept.txt:SetText("|cff44ff88" .. tostring(spec.accept or "OK") .. "|r")

    local y = 44 + math.max(14, d.desc:GetStringHeight() or 14) + 14
    local count = #(spec.fields or {})
    for i = 1, math.max(count, #d.fields) do
        local row = d.fields[i]
        if i > count then
            if row then row.label:Hide(); row.box:Hide() end
        else
            local field = spec.fields[i]
            row = EnsureField(d, i)
            local height = field.multiline and (field.height or 76) or 26
            row.label:ClearAllPoints()
            row.label:SetPoint("TOPLEFT", d, "TOPLEFT", 18, -y)
            row.label:SetText("|cffd4af37" .. tostring(field.label or "") .. "|r" .. (field.optional and " |cff77736a(optional)|r" or ""))
            row.label:Show()
            row.box:ClearAllPoints()
            row.box:SetPoint("TOPLEFT", d, "TOPLEFT", 18, -(y + 15))
            row.box:SetPoint("TOPRIGHT", d, "TOPRIGHT", -18, -(y + 15))
            row.box:SetHeight(height)
            row.box:SetMultiLine(field.multiline and true or false)
            row.box:SetMaxLetters(field.max or 0)
            row.box:SetText(tostring(Resolve(field.default, arg, data) or ""))
            if field.multiline then row.box:SetTextInsets(8, 8, 6, 20) end
            if not row.hintSet then
                row.hintSet = true
                ns.AddEditHint(row.box, "")
            end
            row.box.hint:SetText("|cff77736a" .. tostring(field.hint or "") .. "|r")
            row.box.hint:ClearAllPoints()
            if field.multiline then
                row.box.hint:SetPoint("TOPLEFT", 9, -7); row.box.hint:SetPoint("TOPRIGHT", -9, -7)
            else
                row.box.hint:SetPoint("LEFT", 9, 0); row.box.hint:SetPoint("RIGHT", -9, 0)
            end
            row.box.hint:SetShown((row.box:GetText() or "") == "")
            if field.max and field.multiline then
                if not row.box.counter then Form.AddCounter(row.box, field.max) end
                row.box.counter:Show()
            elseif row.box.counter then
                row.box.counter:Hide()
            end
            row.box:Show()
            y = y + 15 + height + 10
        end
    end

    d.error:ClearAllPoints()
    d.error:SetPoint("TOPLEFT", d, "TOPLEFT", 18, -(y + 2))
    d.error:SetPoint("TOPRIGHT", d, "TOPRIGHT", -18, -(y + 2))
    ShowError(d, nil)
    d:SetHeight(y + 20 + 26 + 14)
    d:Show()
    if count > 0 then
        d.fields[1].box:SetFocus()
        d.fields[1].box:HighlightText()
    end
end

-- ---------------------------------------------------------------------------
-- Forms that only need core functions. Forms tied to a module's locals are registered in that module.
-- ---------------------------------------------------------------------------
local function Balance(name)
    if ns.GetDKP then return tonumber(ns.GetDKP(name)) or 0 end
    return tonumber(RedBookDB and RedBookDB.dkp and RedBookDB.dkp[name]) or 0
end

ns.RegisterForm("CUSTOM_NOTE", {
    icon = "Interface\\Icons\\INV_Misc_Note_01", color = "ffd4af37",
    title = "Write a memory",
    desc = "A short personal note for your Red Book. It stays on this computer.",
    accept = "Save Memory",
    fields = { { key = "text", label = "Memory", hint = "What do you want to remember?", max = 220, multiline = true } },
    onAccept = function(v) ns.AddEntry("Memory", v.text, false, false) end,
})

ns.RegisterForm("GIVE_KUDOS", {
    icon = "Interface\\Icons\\Spell_ChargePositive", color = "ff44dd88",
    title = "Kudos for %s",
    desc = "Your praise goes into %s's folder and is shared with the guild.",
    accept = "Send Kudos",
    fields = { { key = "text", label = "Message", hint = "What did they do well?", max = 200, multiline = true } },
    onAccept = function(v, who)
        ns.AddEntry("Kudos", "From " .. ns.GetPlayerFullName() .. ": " .. v.text, true, true, who, "*")
    end,
})

ns.RegisterForm("DKP_CHANGE", {
    icon = "Interface\\Icons\\INV_Misc_Coin_01", color = "ffd4af37",
    title = "Adjust DKP - %s",
    desc = function(who)
        return string.format("Current balance: %d DKP. Use a negative number to take DKP away. Every change is written to the audit log.", Balance(who))
    end,
    accept = "Apply DKP",
    fields = {
        { key = "amount", label = "Amount", hint = "e.g. 10 or -25", max = 6, numeric = true,
            default = function(_, data) return data and data.delta end },
        { key = "reason", label = "Reason", hint = "e.g. Boss kill, Won Shield", max = 80, optional = true },
    },
    onAccept = function(v, who, data)
        local amount = v.amount
        if amount == 0 then return false, "Amount cannot be zero." end
        if data and data.mode == "SPEND" and amount > 0 then amount = -amount end
        local entry = ns.AdjustDKP(who, amount, (v.reason and v.reason ~= "") and v.reason or "DKP Update", true, false)
        if not entry then return false, "DKP was not changed - check chat (ledger not started, rank, or balance too low)." end
    end,
})

ns.RegisterForm("GROUP_DKP", {
    icon = "Interface\\Icons\\INV_Misc_Coin_01", color = "ff44dd88",
    title = "Award DKP to the group",
    desc = "Everyone in your party or raid receives it. Each award is recorded in the audit log.",
    accept = "Award Group",
    fields = {
        { key = "amount", label = "DKP each", hint = "e.g. 15", max = 5, numeric = true },
        { key = "reason", label = "Reason", hint = "e.g. Raid attendance", max = 80, optional = true },
    },
    onAccept = function(v)
        if v.amount == 0 then return false, "Amount cannot be zero." end
        ns.AwardGroupDKP(v.amount, (v.reason and v.reason ~= "") and v.reason or "Group Run", true)
    end,
})

ns.RegisterForm("DKP_DECAY", {
    icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", color = "ffff8866",
    title = "Apply DKP decay",
    desc = "Removes this percent from every positive balance (alts follow their main). It is recorded for the whole guild, so use it sparingly.",
    accept = "Apply Decay",
    fields = {
        { key = "pct", label = "Percent (1-90)", hint = "e.g. 10", max = 2, numeric = true,
            default = function() return RedBookDB and RedBookDB.dkpRules and RedBookDB.dkpRules.weeklyDecayPct end },
    },
    onAccept = function(v)
        if v.pct < 1 or v.pct > 90 then return false, "Enter a number from 1 to 90." end
        ns.ApplyDKPDecay(v.pct)
    end,
})

-- Runs a slash command (party invite, target, ...) as a secure macro. A plain addon call to InviteUnit / GuildInvite is
-- blocked as taint on some clients; a click on this overlay is executed by secure code instead. macroFn is called on
-- hover (out of combat) so the text can follow a reused row; afterClick runs after the click.
function ns.AttachSecureMacro(button, macroFn, afterClick)
    if button.secure then
        button.secure.macroFn, button.secure.afterClick = macroFn, afterClick
        return button.secure
    end
    local overlay = CreateFrame("Button", nil, button, "SecureActionButtonTemplate")
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel(button:GetFrameLevel() + 6)
    overlay:RegisterForClicks("AnyUp")
    overlay:SetAttribute("type", "macro")
    overlay:SetAttribute("useOnKeyDown", false)
    overlay.macroFn, overlay.afterClick = macroFn, afterClick
    local function Refresh()
        if InCombatLockdown and InCombatLockdown() then return end
        overlay:SetAttribute("macrotext", tostring(overlay.macroFn and overlay.macroFn() or ""))
    end
    overlay:SetScript("OnEnter", function()
        Refresh()
        local handler = button:GetScript("OnEnter")
        if handler then handler(button) end
    end)
    overlay:SetScript("OnLeave", function()
        local handler = button:GetScript("OnLeave")
        if handler then handler(button) end
    end)
    overlay:HookScript("PostClick", function()
        if overlay.afterClick then overlay.afterClick() end
    end)
    Refresh()
    button.secure = overlay
    return overlay
end

-- Commands the game only runs from its own secure code. Typed into a Red Book box they are blocked ("Red Book blocked this
-- function"), so they are handed to a one-click secure button instead (ns.ShowSecureCommand).
local PROTECTED_SLASH = {}
-- Guild invites are a plain slash command (SlashCmdList.GUILD_INVITE): the game refuses them from addon code AND from secure macros
-- ("A macro script has been blocked from an action only available to the Blizzard UI"), and anything Red Book does to its chat box
-- (prefilling it, moving it) makes the game block the Enter that follows ("Action was blocked"). Only the game's own windows can
-- send them: see ns.ShowGuildCommand. The other guild commands (leave, uninvite, promote, demote, leader, disband) are registered
-- by the game as SECURE slash commands, so a secure macro button may send them: they use the one-click Send dialog.
local GUILD_SLASH = {}
for _, word in ipairs({ "ginvite", "guildinvite", "gmotd", "guildmotd" }) do
    GUILD_SLASH["/" .. word] = true
    PROTECTED_SLASH["/" .. word] = true
end
for _, word in ipairs({ "gquit", "guildquit", "gleave", "guildleave", "guninvite", "guilduninvite", "gkick", "guildkick", "gremove", "guildremove",
    "gpromote", "guildpromote", "gdemote", "guilddemote", "gleader", "guildleader", "gdisband", "guilddisband",
    "invite", "inv", "uninvite", "kick", "promote", "leave" }) do
    PROTECTED_SLASH["/" .. word] = true
end
-- these cannot be undone with one click, so the dialog says what they do
local WARN_SLASH = { ["/gquit"] = "This leaves the guild.", ["/guildquit"] = "This leaves the guild.", ["/gleave"] = "This leaves the guild.",
    ["/guildleave"] = "This leaves the guild.", ["/gdisband"] = "This disbands the whole guild.", ["/guilddisband"] = "This disbands the whole guild.",
    ["/gleader"] = "This hands the guild leadership to that player.", ["/guildleader"] = "This hands the guild leadership to that player." }
function ns.IsProtectedSlash(token) return PROTECTED_SLASH[tostring(token or ""):lower()] == true end
function ns.IsGuildSlash(token) return GUILD_SLASH[tostring(token or ""):lower()] == true end

-- Looks for the game's Invite Member button (it exists once the guild window's code is loaded) and points the secure click at it.
local function ArmInviteButton(overlay, mode)
    if not overlay or (InCombatLockdown and InCombatLockdown()) then return false end
    if not _G.CommunitiesFrame then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "Blizzard_Communities") end
    end
    local frame = _G.CommunitiesFrame
    local button = frame and frame.InviteButton
    if mode == "control" then button = frame and frame.CommunitiesControlFrame and frame.CommunitiesControlFrame.GuildControlButton end
    if not button then return false end
    overlay:SetAttribute("clickbutton", button)
    return true
end

-- After the game's own Invite Member button has opened its name box, put the name in it. The box was opened by a secure click, so
-- only the text goes in; if anything is missing nothing happens and the name is still on the Copy Name button.
local function FillInvitePopup(name)
    if RedBookDB and RedBookDB.guildInviteFill == false then return false end
    local ok, filled = pcall(function()
        local dialog
        if StaticPopup_FindVisible then
            dialog = StaticPopup_FindVisible("ADD_GUILDMEMBER") or StaticPopup_FindVisible("ADD_GUILDMEMBER_WITH_FINDER_LINK")
        end
        if not dialog then return false end
        local edit = (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox
        if not edit then return false end
        edit:SetText(name)
        return true
    end)
    return ok and filled == true
end

-- A small helper for a guild command: it names what to do and opens the game's own guild window with a secure click (nothing is
-- tainted, so the game's Invite Member button works). For an invite a second secure click presses that Invite Member button for you
-- and the name is put in the game's name box; the name is also on a Copy Name button for pasting.
function ns.ShowGuildCommand(text)
    text = strtrim(tostring(text or ""))
    if text == "" then return false end
    ns.guildCommandAt = GetTime and GetTime() or 0   -- the game's replies are echoed into the chat window for a while
    ns.lastGuildCommand = text
    local token = text:match("^(/[^%s]+)") or ""
    local target = strtrim(text:match("^/[^%s]+%s+(.+)$") or "")
    -- the message of the day is also a Blizzard-only command: the game's guild window sets it, the text is offered for pasting
    if token:lower() == "/gmotd" or token:lower() == "/guildmotd" then
        token = "/rbguildwindow"
        text = (token .. " " .. target)
    end
    local isInvite = token:lower() == "/ginvite" or token:lower() == "/guildinvite"
    local isControl = token:lower() == "/rbguildcontrol"
    local isWindow = token:lower() == "/rbguildwindow"
    local dialog = ns.guildCommandDialog
    if not dialog then
        dialog = ns.MakeFlatBox(UIParent, 0.06, 0.06, 0.08, 0.99, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        dialog:SetSize(560, 190); dialog:SetPoint("TOP", UIParent, "TOP", 0, -70)
        dialog:SetFrameStrata("DIALOG"); dialog:SetFrameLevel(500); dialog:EnableMouse(true)
        ns.ConfigureInternalPopover(dialog)
        dialog.title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        dialog.title:SetPoint("TOPLEFT", 14, -12); dialog.title:SetPoint("TOPRIGHT", -14, -12)
        dialog.title:SetJustifyH("LEFT"); dialog.title:SetWordWrap(false)
        dialog.note = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        dialog.note:SetPoint("TOPLEFT", 14, -34); dialog.note:SetPoint("TOPRIGHT", -14, -34)
        dialog.note:SetJustifyH("LEFT"); dialog.note:SetJustifyV("TOP"); dialog.note:SetWordWrap(true)
        dialog.cmd = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        dialog.cmd:SetPoint("TOPLEFT", 14, -122); dialog.cmd:SetPoint("TOPRIGHT", -14, -122)
        dialog.cmd:SetJustifyH("LEFT"); dialog.cmd:SetWordWrap(false); dialog.cmd:SetMaxLines(1)
        dialog.open = ns.MakeFlatBtn(dialog, 160, 26, "1. Open guild window", "|cff44ff88")
        dialog.open:SetPoint("BOTTOMLEFT", 14, 12)
        ns.AttachSecureMacro(dialog.open, function() return "/click GuildMicroButton" end)
        -- step 2: a secure click on the game's own Invite Member button (type "click"), then the name goes into its box
        dialog.invite = ns.MakeFlatBtn(dialog, 160, 26, "2. Invite Member", "|cff44ff88")
        dialog.invite:SetPoint("LEFT", dialog.open, "RIGHT", 6, 0)
        local overlay = CreateFrame("Button", nil, dialog.invite, "SecureActionButtonTemplate")
        overlay:SetAllPoints(dialog.invite); overlay:SetFrameLevel(dialog.invite:GetFrameLevel() + 6)
        overlay:RegisterForClicks("AnyUp")
        overlay:SetAttribute("type", "click"); overlay:SetAttribute("useOnKeyDown", false)
        overlay:SetScript("OnEnter", function()
            ArmInviteButton(overlay, dialog.isControl and "control" or nil)
            local handler = dialog.invite:GetScript("OnEnter")
            if handler then handler(dialog.invite) end
        end)
        overlay:SetScript("OnLeave", function()
            local handler = dialog.invite:GetScript("OnLeave")
            if handler then handler(dialog.invite) end
        end)
        overlay:HookScript("PostClick", function()
            if not (C_Timer and C_Timer.After) then return end
            for _, delay in ipairs({ 0.2, 0.6 }) do
                C_Timer.After(delay, function() if dialog.target and dialog.target ~= "" then FillInvitePopup(dialog.target) end end)
            end
        end)
        dialog.inviteSecure = overlay
        dialog.copy = ns.MakeFlatBtn(dialog, 100, 26, "Copy name", "|cff88ccff")
        dialog.copy:SetPoint("LEFT", dialog.invite, "RIGHT", 6, 0)
        dialog.close = ns.MakeFlatBtn(dialog, 70, 26, "Close", "|cfff0e2c6")
        dialog.close:SetPoint("BOTTOMRIGHT", -14, 12)
        dialog.close:SetScript("OnClick", function() dialog:Hide() end)
        -- keep the buttons in step with the game's window: armed as soon as it exists, labelled by what is possible now
        dialog:SetScript("OnUpdate", function(self, elapsed)
            self.tick = (self.tick or 0) + (elapsed or 0)
            if self.tick < 0.4 then return end
            self.tick = 0
            local frame = _G.CommunitiesFrame
            local isOpen = frame and frame.IsShown and frame:IsShown() and true or false
            self.open.txt:SetText(isOpen and "|cff8e887e1. Guild window is open|r" or "|cff44ff881. Open guild window|r")
            if self.isInvite or self.isControl then
                local armed = ArmInviteButton(self.inviteSecure, self.isControl and "control" or nil)
                local button = frame and (self.isControl and frame.CommunitiesControlFrame and frame.CommunitiesControlFrame.GuildControlButton or frame.InviteButton)
                local usable = armed and isOpen and button and button.IsEnabled and button:IsEnabled()
                local label = self.isControl and "2. Guild Control" or "2. Invite Member"
                self.invite.txt:SetText(usable and ("|cff44ff88" .. label .. "|r") or ("|cff8e887e" .. label .. "|r"))
            end
        end)
        _G.RedBookGuildCommandDialog = dialog
        tinsert(UISpecialFrames, "RedBookGuildCommandDialog")
        ns.guildCommandDialog = dialog
    end
    dialog.target = target
    dialog.isInvite = isInvite
    dialog.isControl = isControl
    dialog.title:SetText(isControl and "|cffe5b84bGuild Control (ranks and permissions)|r" or "|cffe5b84bThe game has to send this one|r")
    if isControl then
        dialog.note:SetText("|cff9a9488Creating, renaming and deleting ranks, and changing what each rank may do, are only allowed from the game's own Guild Control window. 1. Open the guild window and click its Roster tab.  2. Press Guild Control here: the game opens it. If nothing opens, make sure the guild window shows the Roster tab and press again.|r")
    elseif isWindow then
        dialog.note:SetText("|cff9a9488The game does not let addons save this, so it has to be done in the game's own guild window. Open it, then paste your text in the box there (Copy Text, then Ctrl+V). Notes: right-click the member in the game's roster. Message of the day and guild information: the guild window's Guild Info.|r")
    else
        dialog.note:SetText("|cff9a9488The game blocks guild commands from addons, so Red Book cannot send " .. (isInvite and "the invite" or "this command")
            .. ". " .. (isInvite and "1. Open the guild window.  2. Press Invite Member: the game's name box opens and Red Book puts the name in it (check it, then press Accept). If the box is empty, use Copy Name and paste with Ctrl+V. Never type the command into the guild window's chat box: it is posted to guild chat."
                or "Click Open guild window and use its roster: click the member for rank changes and Remove. Do not type the command into its chat box: it would be posted to guild chat.") .. "|r")
    end
    dialog.title:SetText(isWindow and "|cffe5b84bDo this in the game's guild window|r" or dialog.title:GetText())
    dialog.cmd:SetText(isControl and "|cffd4af37Guild Control|r" or isWindow and "|cffd4af37Your text is ready to copy|r" or ("|cffd4af37" .. text .. "|r"))
    dialog.invite:SetShown(isInvite or isControl)
    dialog.copy.txt:SetText("|cff88ccff" .. (isWindow and "Copy text" or "Copy name") .. "|r")
    dialog.copy:SetShown(target ~= "")
    if (isInvite or isControl) and not (InCombatLockdown and InCombatLockdown()) then ArmInviteButton(dialog.inviteSecure, isControl and "control" or nil) end
    dialog.copy:SetScript("OnClick", function()
        if ns.ShowCopyTextFrame then ns.ShowCopyTextFrame(dialog.target, isWindow and "Text" or "Name") end
    end)
    dialog:Show(); dialog:Raise()
    return true
end

function ns.ShowSecureCommand(text)
    text = strtrim(tostring(text or ""))
    if text == "" then return false end
    local token = text:match("^(/[^%s]+)")
    if token and ns.IsGuildSlash(token) then return ns.ShowGuildCommand(text) end
    if InCombatLockdown and InCombatLockdown() then
        print("|cffe5b84b[The Red Book]|r " .. text .. " cannot be run during combat.")
        return false
    end
    local dialog = ns.secureCommandDialog
    if not dialog then
        dialog = ns.MakeFlatBox(UIParent, 0.06, 0.06, 0.08, 0.99, ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        dialog:SetSize(420, 140); dialog:SetPoint("CENTER", 0, 120)
        dialog:SetFrameStrata("DIALOG"); dialog:SetFrameLevel(500); dialog:EnableMouse(true)
        ns.ConfigureInternalPopover(dialog)
        dialog.title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        dialog.title:SetPoint("TOPLEFT", 14, -12); dialog.title:SetText("|cffe5b84bOne click to send this command|r")
        dialog.note = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        dialog.note:SetPoint("TOPLEFT", 14, -32); dialog.note:SetPoint("TOPRIGHT", -14, -32)
        dialog.note:SetJustifyH("LEFT"); dialog.note:SetWordWrap(true)
        dialog.note:SetText("|cff9a9488The game only runs this from its own button, so Red Book cannot send it for you. Click Send to run:|r")
        dialog.cmd = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        dialog.cmd:SetPoint("TOPLEFT", 14, -80); dialog.cmd:SetPoint("TOPRIGHT", -14, -80)
        dialog.cmd:SetJustifyH("LEFT"); dialog.cmd:SetWordWrap(false); dialog.cmd:SetMaxLines(1)
        dialog.run = ns.MakeFlatBtn(dialog, 110, 26, "Send", "|cff44ff88")
        dialog.run:SetPoint("BOTTOMRIGHT", -14, 12)
        dialog.cancel = ns.MakeFlatBtn(dialog, 90, 26, "Cancel", "|cfff0e2c6")
        dialog.cancel:SetPoint("RIGHT", dialog.run, "LEFT", -6, 0)
        dialog.cancel:SetScript("OnClick", function() dialog:Hide() end)
        ns.AttachSecureMacro(dialog.run, function() return dialog.command end, function() dialog:Hide() end)
        _G.RedBookSecureCommandDialog = dialog
        tinsert(UISpecialFrames, "RedBookSecureCommandDialog")
        ns.secureCommandDialog = dialog
    end
    dialog.command = text
    dialog.cmd:SetText("|cffd4af37" .. text .. "|r")
    local warning = token and WARN_SLASH[token:lower()]
    dialog.note:SetText(warning and ("|cffff5555" .. warning .. "|r |cff9a9488Click Send to run it, Cancel to keep things as they are:|r")
        or "|cff9a9488The game only runs this from its own button, so Red Book cannot send it for you. Click Send to run:|r")
    if dialog.run.secure then dialog.run.secure:SetAttribute("macrotext", text) end
    dialog:Show(); dialog:Raise()
    return true
end

-- Whether the Red Book may offer a guild invite for this name: your rank can invite, and they are not you, not in your guild
-- and not known to be in another guild.
function ns.CanInviteToGuild(name)
    if not (ns.Recruit and ns.Recruit.CanInvite and ns.Recruit.CanInvite()) then return false end
    local clean = ns.CleanName(name)
    if clean == "" or clean:lower() == ns.CleanName(ns.GetPlayerFullName()):lower() then return false end
    if ns.GetKnownGuild and ns.GetKnownGuild(clean) then return false end
    return true
end

-- One right-click menu for any person in the Red Book (chat senders, the member and friend list). person = { name, online,
-- isFriend }; extras = { { label, run(person) } } shown first. Invite to Group is a secure button; Invite to Guild sits beside it and
-- types /ginvite into the game's own chat box (the game allows guild invites from nowhere else).
function ns.ShowPersonMenu(person, anchor, extras)
    if not (person and person.name and person.name ~= "") then return end
    local menu = ns.personMenu
    if not menu then
        menu = CreateFrame("Frame", "RedBookPersonMenu", UIParent, "BackdropTemplate")
        menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        menu:SetBackdropColor(0.045, 0.050, 0.060, 0.99)
        menu:SetBackdropBorderColor(ns.Palette.border.r, ns.Palette.border.g, ns.Palette.border.b, 1)
        menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:SetFrameLevel(900); menu:SetClampedToScreen(true)
        menu:SetSize(230, 120); menu:EnableMouse(true)
        menu.title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        menu.title:SetPoint("TOPLEFT", 12, -10); menu.title:SetPoint("TOPRIGHT", -12, -10)
        menu.title:SetJustifyH("LEFT"); menu.title:SetWordWrap(false); menu.title:SetMaxLines(1)
        menu.buttons = {}
        -- closes shortly after the pointer leaves it
        menu.outsideFor = 0
        menu:SetScript("OnShow", function(self) self.outsideFor = 0 end)
        menu:SetScript("OnUpdate", function(self, elapsed)
            if self:IsMouseOver(8, -8, -8, 8) then
                self.outsideFor = 0
            else
                self.outsideFor = self.outsideFor + (elapsed or 0)
                if self.outsideFor > 0.4 then self:Hide() end
            end
        end)
        tinsert(UISpecialFrames, "RedBookPersonMenu")
        ns.personMenu = menu
    end
    menu.person = person
    local name = ns.CleanName(person.name)
    local isMe = name:lower() == ns.CleanName(ns.GetPlayerFullName()):lower()

    local list = {}
    for _, extra in ipairs(extras or {}) do list[#list + 1] = { key = "x:" .. extra.label, label = extra.label, run = extra.run } end
    if not isMe and person.online ~= false then
        list[#list + 1] = { key = "group", label = "Invite to Group", secure = function() return "/invite " .. menu.person.name end }
        if ns.CanInviteToGuild(name) then
            list[#list + 1] = { key = "guild", label = "Invite to Guild", color = "|cff44ff88",
                run = function(p) ns.ShowSecureCommand("/ginvite " .. ns.CleanName(p.name)) end }
        end
    end
    if not isMe and not person.isFriend and C_FriendList and C_FriendList.AddFriend then
        list[#list + 1] = { key = "friend", label = "Add Friend", run = function(p) C_FriendList.AddFriend(ns.CleanName(p.name)) end }
    end
    list[#list + 1] = { key = "copy", label = "Copy Name", run = function(p) if ns.ShowCopyTextFrame then ns.ShowCopyTextFrame(ns.CleanName(p.name), "Name") end end }

    local used, visible = {}, 0
    for _, item in ipairs(list) do
        local button = menu.buttons[item.key]
        if not button and item.secure and InCombatLockdown and InCombatLockdown() then
            button = nil   -- a secure button cannot be created during combat
        else
            if not button then
                button = ns.MakeFlatBtn(menu, 206, 26, item.label, item.color or "|cfff0e2c6")
                menu.buttons[item.key] = button
                if item.secure then ns.AttachSecureMacro(button, item.secure, function() menu:Hide() end) end
            end
            used[item.key] = true
            visible = visible + 1
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 12, -32 - (visible - 1) * 29)
            if not item.secure then
                local run = item.run
                button:SetScript("OnClick", function() menu:Hide(); if run then run(menu.person) end end)
            end
            button:Show()
        end
    end
    for key, button in pairs(menu.buttons) do if not used[key] then button:Hide() end end
    menu.title:SetText("|cffe5b84b" .. name .. "|r")
    menu:SetHeight(42 + visible * 29)
    menu:ClearAllPoints()
    if GetCursorPosition then
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 12, y / scale + 12)
    elseif anchor then
        menu:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    else
        menu:SetPoint("CENTER")
    end
    menu:Show(); menu:Raise()
end

-- Banner art helpers. The default banner shows the owner's warrior, who is blind in her right eye (the one on the left of
-- the picture); clicking that eye makes it glow blue for a moment. The art is 1024x256 and the eye sits at (766, 59).
local BANNER_EYE_U, BANNER_EYE_V = 766.5 / 1024, 59.5 / 256
local EYE_GLOW_SECONDS = 2.0

function ns.IsDefaultBanner()
    return not ns.GetHeaderBannerPath or ns.GetHeaderBannerPath() == "Interface\\AddOns\\RedBook\\RedBook_Banner"
end

-- Crops the 4:1 banner art to a wide strip. With the default art the strip is placed so her face stays in view.
function ns.CropBannerArt(art, w, h)
    if not art or not w or not h or w <= 0 or h <= 0 then return end
    local visible = math.min(1, (1024 / 256) / (w / h))
    local top = 0.22
    if ns.IsDefaultBanner() then top = BANNER_EYE_V - 0.22 * visible end
    top = math.max(0, math.min(top, 1 - visible))
    art:SetTexCoord(0, 1, top, top + visible)
    if art._rbEye then art._rbEye.Place() end
end

-- Adds the hidden blind-eye button over `art` (a banner texture inside `frame`). Create it before the window's buttons so
-- they stay on top of it.
function ns.AttachBannerEye(frame, art)
    if frame._rbEye then return frame._rbEye end
    local eye = CreateFrame("Button", nil, frame)
    eye:SetSize(14, 14)
    eye:RegisterForClicks("LeftButtonUp")
    local glow = eye:CreateTexture(nil, "OVERLAY")
    glow:SetTexture("Interface\\Cooldown\\star4")
    glow:SetBlendMode("ADD"); glow:SetVertexColor(0.35, 0.65, 1)
    glow:SetSize(34, 34); glow:SetPoint("CENTER")
    glow:SetAlpha(0)
    local core = eye:CreateTexture(nil, "OVERLAY")
    core:SetColorTexture(0.45, 0.72, 1, 1)
    core:SetBlendMode("ADD")
    core:SetSize(9, 9); core:SetPoint("CENTER")
    core:SetAlpha(0)
    if eye.CreateMaskTexture then
        local mask = eye:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(core)
        core:AddMaskTexture(mask)
    end
    local elapsed = 0
    local function Stop() eye:SetScript("OnUpdate", nil); glow:SetAlpha(0); core:SetAlpha(0) end
    eye:SetScript("OnClick", function()
        elapsed = 0
        eye:SetScript("OnUpdate", function(_, dt)
            elapsed = elapsed + (dt or 0)
            if elapsed >= EYE_GLOW_SECONDS then Stop() return end
            local a = math.sin(math.pi * elapsed / EYE_GLOW_SECONDS)
            glow:SetAlpha(a); core:SetAlpha(a * 0.9)
        end)
    end)
    eye:SetScript("OnHide", Stop)

    -- Follow the art: place the button over the eye whenever the crop or the size changes.
    local function Place()
        if not ns.IsDefaultBanner() then eye:Hide() return end
        local w, h = art:GetWidth(), art:GetHeight()
        local _, topV, _, botV = art:GetTexCoord()
        if not w or not h or w <= 0 or h <= 0 or not topV or not botV or botV <= topV then eye:Hide() return end
        local y = (BANNER_EYE_V - topV) / (botV - topV) * h
        if y < 0 or y > h then eye:Hide() return end
        eye:ClearAllPoints()
        eye:SetPoint("CENTER", art, "TOPLEFT", BANNER_EYE_U * w, -y)
        eye:Show()
    end
    eye.Place = Place
    art._rbEye = eye
    frame:HookScript("OnSizeChanged", function() if C_Timer and C_Timer.After then C_Timer.After(0, Place) else Place() end end)
    frame:HookScript("OnShow", Place)
    Place()
    frame._rbEye = eye
    return eye
end

-- Clickable links in chat cards: a message with links is drawn by a message frame (see ns.LayoutLinkText), hover shows the real
-- tooltip, click opens it, Shift-click puts it in your composer.
ns.chatComposers = ns.chatComposers or {}
function ns.RegisterChatComposer(edit)
    if edit then ns.chatComposers[#ns.chatComposers + 1] = edit end
end

-- Puts text into the Red Book composer you are typing in, or (when allowFallback) the first visible one.
function ns.InsertIntoComposer(text, requireFocus)
    for _, edit in ipairs(ns.chatComposers) do
        if edit:IsShown() and edit.HasFocus and edit:HasFocus() then edit:Insert(text); return true end
    end
    if not requireFocus then
        for _, edit in ipairs(ns.chatComposers) do
            if edit:IsShown() then edit:SetFocus(); edit:Insert(text); return true end
        end
    end
    return false
end

-- Shift-clicking an item in your bags (or any item link source) while typing in a Red Book composer, or while Red Book chat
-- replaces Blizzard's (then there is no other box to put it in). Blizzard's own box wins when it is open. The client routes
-- these clicks through ChatEdit_InsertLink or ChatFrameUtil.InsertLink depending on its version, so both are hooked.
local lastInsertText, lastInsertAt = nil, 0
-- The click that inserted the link also asks to split the stack (Shift is both), because Blizzard's function reported that
-- nobody took the link; the dialog opens right after our hook runs, so close it again.
local function CancelStackSplit()
    local function Close()
        local split = _G.StackSplitFrame
        if split and split:IsShown() then pcall(split.Hide, split) end
    end
    Close()
    if C_Timer and C_Timer.After then C_Timer.After(0, Close); C_Timer.After(0.1, Close) end
end
local function OnBlizzardInsertLink(text)
    if type(text) ~= "string" or text == "" then return end
    if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return end
    local now = GetTime and GetTime() or 0
    if text == lastInsertText and now - lastInsertAt < 0.3 then return end
    lastInsertText, lastInsertAt = text, now
    if ns.InsertIntoComposer(text, true) then CancelStackSplit(); return end
    local cfg = RedBookDB and RedBookDB.chatWindow
    local win = _G.RedBookChatWindow
    if cfg and cfg.hideBlizzard ~= false and win and win:IsShown() and win.composer then
        if win.minimized and win.SetCompact then win:SetCompact(false) end
        win.composer:SetFocus()
        win.composer:Insert(text)
        CancelStackSplit()
    end
end
if hooksecurefunc then
    if ChatEdit_InsertLink then pcall(hooksecurefunc, "ChatEdit_InsertLink", OnBlizzardInsertLink) end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", OnBlizzardInsertLink) end
end

-- Opens a link the way Blizzard chat does; Shift inserts it into a Red Book composer instead. data = "item:1234:...", text = the
-- full link text (what SetItemRef and the composer want). Blizzard's handler toggles (a second click on the same link closes its
-- tooltip), which feels like clicks "stopped working", so tooltip-type links are shown directly; everything else (players,
-- channels, Ctrl-click dressing room...) goes through SetItemRef.
local TOOLTIP_LINKS = { item = true, spell = true, enchant = true, quest = true, achievement = true, talent = true, currency = true, unit = true, instancelock = true }
function ns.OpenChatLink(data, text, button)
    if not data then return end
    text = text or data
    if IsModifiedClick and IsModifiedClick("CHATLINK") and ns.InsertIntoComposer(text, false) then return end
    local kind = tostring(data):match("^(%a+):")
    local modified = IsModifiedClick and (IsModifiedClick("DRESSUP") or IsModifiedClick("SOCKETITEM")) or false
    if TOOLTIP_LINKS[kind or ""] and not modified and ItemRefTooltip and ShowUIPanel then
        local ok = pcall(function()
            ShowUIPanel(ItemRefTooltip)
            if not ItemRefTooltip:IsShown() then ItemRefTooltip:SetOwner(UIParent, "ANCHOR_PRESERVE") end
            ItemRefTooltip:SetHyperlink(data)
        end)
        if ok then return end
    end
    if SetItemRef then pcall(SetItemRef, data, text, button or "LeftButton") end
end

-- Draws a message that contains links with a SimpleHTML frame (it takes link hover and click events and wraps text itself), so
-- the words themselves react. `fs` is the message's font string: it stays (invisible) as the measuring stick for the wrapped
-- height, so the card heights need no change. Messages without links just show the font string. Returns true when the link
-- frame is used. Any error here switches the feature off for the session and the plain text shows instead.
local function HtmlEscape(text)
    return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

function ns.LayoutLinkText(row, fs, text, fontObject)
    local html = row._rbLinkText
    text = tostring(text or "")
    local function Plain()
        if html then html:Hide() end
        fs:SetAlpha(1)
        return false
    end
    if not text:find("|H", 1, true) or ns.linkFramesBroken or (RedBookDB and RedBookDB.chatInlineLinks == false) then return Plain() end
    local ok, failure = pcall(function()
        if not html then
            local frame = CreateFrame("SimpleHTML", nil, row)
            frame:Hide()
            -- Optional on some frame types: never let a missing method abort the setup.
            if frame.SetHyperlinksEnabled then pcall(frame.SetHyperlinksEnabled, frame, true) end
            if frame.EnableMouse then pcall(frame.EnableMouse, frame, true) end
            frame:SetScript("OnHyperlinkEnter", function(self, data)
                if not (GameTooltip and data) then return end
                -- Only links that really are tooltips: asking the tooltip about a trade skill link (or a player / channel link)
                -- opens that skill window or does something else you did not ask for. Those still work when clicked.
                local kind = tostring(data):match("^(%a+):")
                if not TOOLTIP_LINKS[kind or ""] then return end
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                if pcall(GameTooltip.SetHyperlink, GameTooltip, data) then GameTooltip:Show() else GameTooltip:Hide() end
            end)
            frame:SetScript("OnHyperlinkLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            frame:SetScript("OnHyperlinkClick", function(_, data, linkText, button) ns.OpenChatLink(data, linkText, button) end)
            -- The frame sits over the card's text, so hand the hover to the card (the book's row toolbar relies on it).
            frame:HookScript("OnEnter", function() local h = row:GetScript("OnEnter"); if h then h(row) end end)
            frame:HookScript("OnLeave", function() local h = row:GetScript("OnLeave"); if h then h(row) end end)
            frame:HookScript("OnMouseUp", function(_, button) local h = row:GetScript("OnMouseUp"); if h then h(row, button) end end)
            html = frame
            row._rbLinkText = frame
        end
        local font = fontObject
        if type(font) == "string" then font = _G[font] end
        if type(font) ~= "table" then font = GameFontHighlight end
        if html._rbFont ~= font then
            pcall(html.SetFontObject, html, font)
            pcall(html.SetFontObject, html, "p", font)
            html._rbFont = font
        end
        html:ClearAllPoints()
        html:SetPoint("TOPLEFT", fs, "TOPLEFT", 0, 0)
        -- An explicit width: a frame stretched between two anchors can still be unsized when the text is parsed, and then it never wraps.
        local wide = math.floor(tonumber(fs:GetWidth()) or 0)
        if wide > 1 then html:SetWidth(wide) else html:SetPoint("TOPRIGHT", fs, "TOPRIGHT", 0, 0) end
        html:SetHeight(math.max(14, math.ceil((tonumber(fs:GetStringHeight()) or 14) + 3)))
        html:SetFrameLevel(row:GetFrameLevel() + 3)
        -- Parsing the text is the slow part, and redraws are frequent: only do it when the message or the width changed.
        if html._rbText ~= text or html._rbWide ~= wide then
            html:SetText("<html><body><p>" .. HtmlEscape(text) .. "</p></body></html>")
            html._rbText, html._rbWide = text, wide
            html._rbContent = nil
            if html.GetContentHeight then
                local fine, content = pcall(html.GetContentHeight, html)
                if fine and tonumber(content) then html._rbContent = tonumber(content) end
            end
        end
        fs:SetAlpha(0)
        html:Show()
    end)
    if not ok then
        ns.linkFramesBroken = true
        ns.linkFramesError = tostring(failure)
        if html and html.Hide then html:Hide() end
        return Plain()
    end
    return true, html._rbContent
end

-- A glow that pulses: kind "heart" is a double beat then a rest (direct messages), anything else a slow breathing fade. The
-- region sits at alpha 0 until Start (animations scale the region's alpha) and goes back to 0 on Stop.
function ns.MakeBeat(region, kind)
    local beat = { region = region }
    pcall(function()
        local group = region:CreateAnimationGroup()
        group:SetLooping("REPEAT")
        local function Fade(from, to, seconds, order)
            local fade = group:CreateAnimation("Alpha")
            fade:SetFromAlpha(from); fade:SetToAlpha(to); fade:SetDuration(seconds); fade:SetOrder(order)
        end
        if kind == "heart" then
            Fade(0, 1, 0.12, 1); Fade(1, 0.25, 0.16, 2); Fade(0.25, 0.9, 0.12, 3); Fade(0.9, 0, 0.5, 4); Fade(0, 0, 0.7, 5)
        else
            Fade(0.15, 0.75, 1.2, 1); Fade(0.75, 0.15, 1.2, 2)
        end
        beat.group = group
    end)
    function beat:Start()
        if self.playing then return end
        self.playing = true
        region:SetAlpha(1)
        if self.group then self.group:Play() end
    end
    function beat:Stop()
        if not self.playing then return end
        self.playing = false
        if self.group then self.group:Stop() end
        region:SetAlpha(0)
    end
    return beat
end

-- Settings keys for the chat indicators (on unless set to false).
function ns.PulseOn(key) ns.InitDB(); return RedBookDB[key] ~= false end

-- Title banner used by Red Book windows (banner art, shade, gold line, logo, title, optional status line and close).
-- opts = { height, title, sub, close = function() }. Returns the banner frame with .title, .sub and .close.
function ns.BuildBanner(parent, opts)
    local height = opts.height or 52
    local banner = CreateFrame("Frame", nil, parent)
    banner:SetPoint("TOPLEFT", 6, -6); banner:SetPoint("TOPRIGHT", -6, -6); banner:SetHeight(height)
    banner.art = banner:CreateTexture(nil, "BACKGROUND")
    banner.art:SetAllPoints()
    banner.art:SetTexture(ns.GetHeaderBannerPath and ns.GetHeaderBannerPath() or "Interface\\AddOns\\RedBook\\RedBook_Banner")
    local function Crop() ns.CropBannerArt(banner.art, banner:GetWidth(), banner:GetHeight()) end
    banner:SetScript("OnSizeChanged", Crop)
    Crop()
    ns.AttachBannerEye(banner, banner.art)
    banner.shade = banner:CreateTexture(nil, "BORDER")
    banner.shade:SetAllPoints()
    if banner.shade.SetGradient and CreateColor then
        banner.shade:SetGradient("HORIZONTAL", CreateColor(0.02, 0.02, 0.025, 0.78), CreateColor(0.02, 0.02, 0.025, 0.10))
    else
        banner.shade:SetColorTexture(0.02, 0.02, 0.025, 0.55)
    end
    banner.line = banner:CreateTexture(nil, "ARTWORK")
    banner.line:SetPoint("BOTTOMLEFT"); banner.line:SetPoint("BOTTOMRIGHT"); banner.line:SetHeight(1)
    banner.line:SetColorTexture(0.72, 0.55, 0.25, 0.95)
    banner.logo = banner:CreateTexture(nil, "OVERLAY")
    banner.logo:SetSize(height - 12, height - 12); banner.logo:SetPoint("LEFT", 10, 0)
    banner.logo:SetTexture("Interface\\AddOns\\RedBook\\RedBook_Logo.tga")
    banner.title = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    banner.title:SetPoint("TOPLEFT", height + 6, -9)
    banner.title:SetFont("Fonts\\FRIZQT__.TTF", 17, "OUTLINE")
    banner.title:SetText("|cffe5b84b" .. (opts.title or "The Red Book") .. "|r")
    banner.sub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    banner.sub:SetPoint("TOPLEFT", height + 7, -32)
    banner.sub:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    banner.sub:SetJustifyH("LEFT"); banner.sub:SetWordWrap(false); banner.sub:SetMaxLines(1)
    banner.sub:SetText(opts.sub or "")
    if opts.close then
        banner.close = ns.MakeFlatBtn(banner, 28, 24, "X", "|cffff6666")
        banner.close:SetPoint("RIGHT", -8, 0)
        banner.close:SetScript("OnClick", opts.close)
        banner.sub:SetPoint("TOPRIGHT", banner.close, "TOPLEFT", -10, -8)
    end
    return banner
end

-- Window kit: every Red Book window that has a minimize button uses this so they all behave the same. Minimizing shrinks
-- the window to a title bar (width and height), hides the parts listed by spec.parts(), and restores the old size.
-- spec = { width, height, parts = function() return { frames } end, onChange = function(compact) end }
function ns.MakeCompactable(frame, spec)
    function frame:SetCompact(on)
        on = on and true or false
        if on == (self.compact or false) then return end
        if on then
            self._restoreW, self._restoreH = self:GetWidth(), self:GetHeight()
            self._wasShown = {}
            for _, part in ipairs(spec.parts and spec.parts() or {}) do
                self._wasShown[part] = part:IsShown()
                part:Hide()
            end
            self.compact = true
            local width = self._compactW or (spec.savedWidth and spec.savedWidth()) or spec.width
            self:SetSize(math.max(spec.minWidth or spec.width, math.min(spec.maxWidth or 1600, tonumber(width) or spec.width)), spec.height)
        else
            self.compact = false
            self:SetSize(self._restoreW or spec.width, self._restoreH or spec.height)
            for part, shown in pairs(self._wasShown or {}) do part:SetShown(shown) end
            self._wasShown = nil
        end
        if self.compactGrip then self.compactGrip:SetShown(self.compact) end
        if spec.onChange then spec.onChange(self.compact) end
    end
    function frame:ToggleCompact() self:SetCompact(not self.compact) end

    -- A strip on the right edge, only while minimized: drag it to make the title bar narrower or wider.
    -- spec.minWidth / maxWidth limit it, spec.bounds() returns the normal resize bounds to put back afterwards,
    -- spec.savedWidth() / spec.onWidth(w) remember the width, spec.onResize(frame) re-crops banner art while dragging.
    local grip = CreateFrame("Button", nil, frame)
    grip:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -2); grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 2)
    grip:SetWidth(7); grip:SetFrameLevel(frame:GetFrameLevel() + 30)
    grip.bar = grip:CreateTexture(nil, "OVERLAY")
    grip.bar:SetPoint("TOPRIGHT", -2, -6); grip.bar:SetPoint("BOTTOMRIGHT", -2, 6); grip.bar:SetWidth(2)
    grip.bar:SetColorTexture(0.83, 0.69, 0.22, 0.4)
    grip:Hide()
    frame.compactGrip = grip
    grip:SetScript("OnEnter", function(self)
        self.bar:SetColorTexture(0.95, 0.8, 0.3, 1)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Resize width", 1, 0.95, 0.78)
        GameTooltip:AddLine("Drag to make the minimized bar narrower or wider.", 1, 1, 1)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function(self)
        self.bar:SetColorTexture(0.83, 0.69, 0.22, 0.4)
        GameTooltip:Hide()
    end)
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not frame.compact then return end
        local scale = tonumber(frame:GetScale()) or 1
        frame._compactH = frame:GetHeight()
        local minW, maxW = spec.minWidth or spec.width, spec.maxWidth or 1600
        if frame.SetResizeBounds then frame:SetResizeBounds(minW / scale, 1, maxW / scale, 4000)
        elseif frame.SetMinResize and frame.SetMaxResize then frame:SetMinResize(minW / scale, 1); frame:SetMaxResize(maxW / scale, 4000) end
        frame:StartSizing("RIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        ns.KeepOutOfLayoutCache(frame)
        if frame._compactH then frame:SetHeight(frame._compactH); frame._compactH = nil end
        if spec.bounds then
            local a, b, c, d = spec.bounds()
            if frame.SetResizeBounds then frame:SetResizeBounds(a, b, c, d)
            elseif frame.SetMinResize and frame.SetMaxResize then frame:SetMinResize(a, b); frame:SetMaxResize(c, d) end
        end
        frame._compactW = frame:GetWidth()
        if spec.onWidth then spec.onWidth(frame._compactW) end
        if spec.onResize then spec.onResize(frame) end
    end)
    frame:HookScript("OnSizeChanged", function(self) if self.compact and spec.onResize then spec.onResize(self) end end)
end

-- The line under a window title: real, useful numbers instead of a label. kind = "book" or "chat".
function ns.BuildStatusLine(kind, compact)
    local grey, gold, green = "|cff9a9488", "|cffd7b86a", "|cff55cc55"
    local parts = {}
    if IsInGuild and IsInGuild() then
        parts[#parts + 1] = gold .. ns.GetGuildLabel() .. "|r"
        local total, online = GetNumGuildMembers()
        total, online = tonumber(total) or 0, tonumber(online) or 0
        parts[#parts + 1] = green .. online .. "|r" .. grey .. " of " .. total .. " online|r"
    else
        parts[#parts + 1] = gold .. "Solo|r"
        local friendsOnline = tonumber(C_FriendList and C_FriendList.GetNumOnlineFriends and (C_FriendList.GetNumOnlineFriends() or 0)) or 0
        parts[#parts + 1] = green .. friendsOnline .. "|r" .. grey .. " friend" .. (friendsOnline == 1 and "" or "s") .. " online|r"
    end
    local pvp = ns.PvPStatusText and ns.PvPStatusText()
    if pvp then parts[#parts + 1] = pvp end
    if kind == "chat" then
        local unread = ns.GetChatUnreadTotal and ns.GetChatUnreadTotal() or 0
        parts[#parts + 1] = unread > 0 and ("|cffffd100" .. unread .. " unread|r") or (grey .. "all caught up|r")
        if not compact then
            local groupType = ns.GetGroupChatType and ns.GetGroupChatType()
            if groupType then parts[#parts + 1] = grey .. "in a " .. (groupType == "RAID" and "raid" or "group") .. "|r" end
            local hidden = not (RedBookDB and RedBookDB.chatWindow and RedBookDB.chatWindow.hideBlizzard == false)
            parts[#parts + 1] = grey .. (hidden and "Blizzard chat hidden" or "Blizzard chat shown") .. "|r"
        end
    else
        if IsInGuild and IsInGuild() then
            local rank = ns.GetGuildRank and ns.GetGuildRank() or "Member"
            parts[#parts + 1] = grey .. rank .. "|r " .. gold .. "[" .. (ns.IsDKPOfficer() and "Officer Tools" or "Member Tools") .. "]|r"
        end
        if not compact then
            if ns.GetNextRaidSummary then
                local title, when, signed = ns.GetNextRaidSummary()
                if title then
                    parts[#parts + 1] = "|cffe5b84bNext:|r " .. tostring(title) .. grey .. " " .. tostring(when or "") .. " - " .. tostring(signed or 0) .. " signed|r"
                end
            end
            if ns.IsOfficer() then
                local pending = 0
                for _, request in ipairs(RedBookDB.bankRequests or {}) do
                    if request and not request.fulfilled then pending = pending + 1 end
                end
                if pending > 0 then parts[#parts + 1] = "|cff88ccff" .. pending .. " bank request" .. (pending == 1 and "" or "s") .. "|r" end
            end
        end
    end
    return table.concat(parts, grey .. "  |  |r")
end

SLASH_REDBOOKSTYLE1 = "/rbstyle"
SlashCmdList["REDBOOKSTYLE"] = function(arg)
    ns.InitDB()
    arg = strtrim(arg or ""):lower()
    if arg ~= "round" and arg ~= "square" then
        print("|cffd9383a[The Red Book]|r Style is " .. (RedBookDB.uiStyle == "square" and "square" or "round") .. ". Use /rbstyle round or /rbstyle square, then /reload.")
        return
    end
    RedBookDB.uiStyle = arg
    print("|cffd9383a[The Red Book]|r Style set to " .. arg .. ". Type /reload to apply it.")
end
