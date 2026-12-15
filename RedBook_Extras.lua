local addonName, ns = ...

-- A few small secrets. Nothing here sends anything to the guild or changes any data except a note of which ones you found
-- (RedBookDB.eggs). /rbsecrets says how many you have found, never how.

local E = {}
ns.Eggs = E

local PI = math.pi
local ALL = { "flip", "credit", "dizzy", "hole", "plugh" }

local function Db()
    ns.InitDB()
    RedBookDB.eggs = RedBookDB.eggs or {}
    return RedBookDB.eggs
end

local function Say(text) print("|cffd9383a[The Red Book]|r " .. text) end

local function Sound(kit)
    if not PlaySound then return end
    local id = SOUNDKIT and SOUNDKIT[kit]
    if id then pcall(PlaySound, id) end
end

local function Found(key)
    local d = Db()
    local first = not d[key]
    d[key] = true
    return first
end

function E.Count()
    local d, n = Db(), 0
    for _, key in ipairs(ALL) do if d[key] then n = n + 1 end end
    return n, #ALL
end

-- A short burst of gold stars around a frame.
function E.Burst(anchor, count, radius, color)
    if not anchor then return end
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(1, 1)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    local stars = {}
    for i = 1, count do
        local tex = frame:CreateTexture(nil, "OVERLAY")
        tex:SetTexture("Interface\\Cooldown\\star4")
        tex:SetBlendMode("ADD")
        tex:SetSize(14, 14)
        local c = color or { 1, 0.88, 0.45 }
        tex:SetVertexColor(c[1], c[2], c[3])
        stars[i] = { tex = tex, angle = (i / count) * 2 * PI + math.random() * 0.4 }
    end
    local age = 0
    frame:SetScript("OnUpdate", function(self, elapsed)
        age = age + (elapsed or 0)
        local u = age / 1.2
        if u >= 1 then
            self:SetScript("OnUpdate", nil)
            self:Hide()
            return
        end
        for _, star in ipairs(stars) do
            local r = radius * (1 - (1 - u) ^ 2)
            star.tex:ClearAllPoints()
            star.tex:SetPoint("CENTER", self, "CENTER", math.cos(star.angle) * r, math.sin(star.angle) * r)
            star.tex:SetAlpha(1 - u)
        end
    end)
end

-- 1. Page flip: roll the mouse wheel over the Red Book button.
local flips = { count = 0, last = 0 }
function E.AttachButton(button)
    if not button or button.rbFlipAttached then return end
    button.rbFlipAttached = true
    button:EnableMouseWheel(true)
    button:SetScript("OnMouseWheel", function(self)
        local now = GetTime and GetTime() or 0
        if now - flips.last > 6 then flips.count = 0 end
        flips.last = now
        flips.count = flips.count + 1
        Sound("IG_ABILITY_PAGE_TURN")
        if flips.count == 5 then
            E.Burst(self, 10, 34)
            if Found("flip") then
                Say("Flip, flip, flip... the Red Book has no more pages to turn. (Yet.)")
            end
        end
    end)
end

-- 2. The credit line: click it three times.
function E.AttachCredit(book, line)
    if not (book and line) or line.rbEgg then return end
    line.rbEgg = true
    local hit = CreateFrame("Button", nil, book)
    hit:SetPoint("TOPLEFT", line, "TOPLEFT", -2, 2)
    hit:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", 2, -2)
    hit:SetFrameLevel((book:GetFrameLevel() or 1) + 5)
    local clicks, last, original = 0, 0, nil
    hit:SetScript("OnClick", function()
        local now = GetTime and GetTime() or 0
        if now - last > 2 then clicks = 0 end
        last = now
        clicks = clicks + 1
        if clicks < 3 then return end
        clicks = 0
        original = original or line:GetText()
        line:SetText("|cffffd36eMade with love, caffeine and far too many /reload|r")
        Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        E.Burst(line, 8, 50)
        if Found("credit") then Say("You read the small print. Thank you for playing.") end
        if C_Timer and C_Timer.After then
            C_Timer.After(5, function() if original then line:SetText(original) end end)
        end
    end)
end

-- 3. Dizzy ring: open and close the button ring five times in five seconds. Returns true when the next swirl should be huge.
local opens = {}
function E.NoteRingOpen()
    local now = GetTime and GetTime() or 0
    opens[#opens + 1] = now
    while #opens > 0 and now - opens[1] > 5 do table.remove(opens, 1) end
    if #opens >= 5 then
        opens = {}
        if Found("dizzy") then Say("Whoa, easy! You will get dizzy.") end
        return true
    end
    return false
end

-- 4. A bar picked in the Vortex that is the Red Book itself folds in on itself.
function E.BlackHole(anchor)
    anchor = anchor or ns.minimapBtn
    if not anchor then return end
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(1, 1)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    local disc = frame:CreateTexture(nil, "OVERLAY")
    disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    disc:SetVertexColor(0, 0, 0, 1)
    local stars = {}
    for i = 1, 12 do
        local tex = frame:CreateTexture(nil, "OVERLAY", nil, 2)
        tex:SetTexture("Interface\\Cooldown\\star4")
        tex:SetBlendMode("ADD")
        tex:SetSize(12, 12)
        tex:SetVertexColor(0.8, 0.5, 1)
        stars[i] = { tex = tex, angle = (i / 12) * 2 * PI }
    end
    local age, total = 0, 3
    frame:SetScript("OnUpdate", function(self, elapsed)
        age = age + (elapsed or 0)
        local u = age / total
        if u >= 1 then
            self:SetScript("OnUpdate", nil)
            self:Hide()
            return
        end
        local size = 64 * math.sin(u * PI)
        disc:ClearAllPoints()
        disc:SetPoint("CENTER", self, "CENTER", 0, 0)
        disc:SetSize(math.max(1, size), math.max(1, size))
        for _, star in ipairs(stars) do
            local angle = star.angle + age * 5
            local radius = 70 * (1 - u)
            star.tex:ClearAllPoints()
            star.tex:SetPoint("CENTER", self, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
            star.tex:SetAlpha(math.min(1, 2 * (1 - u)))
        end
    end)
    if Found("hole") then
        Say("The Red Book folds in on itself... and a tiny black hole winks at you. (You cannot add the Book to itself.)")
    end
end

-- 5. A magic word: /redbook xyzzy, then /redbook plugh.
local waiting = false
function E.Slash(msg)
    local word = tostring(msg or ""):lower():match("^%s*(%S+)%s*$")
    if word == "xyzzy" then
        waiting = true
        Say("A hollow voice says: \"Plugh.\"")
        return true
    elseif word == "plugh" then
        if not waiting then
            Say("Nothing happens.")
            return true
        end
        waiting = false
        local d = Db()
        d.teal = not d.teal
        Found("plugh")
        if d.teal then
            Say("You are in a maze of twisty little buttons, all alike. A teal glow settles over the Red Book button.")
        else
            Say("The teal glow fades. You are back in the main hall.")
        end
        if ns.UpdateChatLauncher then ns.UpdateChatLauncher() end
        if ns.minimapBtn then E.Burst(ns.minimapBtn, 12, 40, { 0.3, 1, 0.85 }) end
        return true
    end
    waiting = false
    return false
end

function E.IsTeal() return Db().teal == true end

-- The book's own slash command also listens for the magic words.
local original = SlashCmdList and SlashCmdList["REDBOOK"]
if original then
    SlashCmdList["REDBOOK"] = function(msg)
        if E.Slash(msg) then return end
        return original(msg)
    end
end

SLASH_REDBOOKSECRETS1 = "/rbsecrets"
SlashCmdList["REDBOOKSECRETS"] = function()
    local found, total = E.Count()
    Say("Secrets found: " .. found .. " of " .. total .. (found == total and ". You found them all." or ". Keep poking around."))
end
