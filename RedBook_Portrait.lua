local addonName, ns = ...

-- The live headshot: your own character as a small 3D model where the logo sits in the chat window's banner. The game draws the
-- model, so it follows your gear and needs no art. Everything touching the model is wrapped in pcall, and when the game cannot
-- make a model frame a class icon is shown instead. Saved per character in RedBookCharDB.portrait; /rbportrait tunes the framing.

local P = {}
ns.Portrait = P

local DEFAULTS = { headZoom = 1, headUp = 0, headSide = 0, headTurn = 0, showChat = true }

function P.Cfg()
    RedBookCharDB = RedBookCharDB or {}
    local cfg = RedBookCharDB.portrait
    if type(cfg) ~= "table" then cfg = {}; RedBookCharDB.portrait = cfg end
    for key, value in pairs(DEFAULTS) do
        if cfg[key] == nil then cfg[key] = value end
    end
    return cfg
end

-- Calls a method if the model has it; a client that lacks it (or rejects the arguments) never breaks the portrait.
local function Try(object, method, ...)
    local fn = object and object[method]
    if type(fn) ~= "function" then return false end
    return (pcall(fn, object, ...))
end

function P.Apply()
    local view = P.view
    if not view then return end
    local model = view.model
    if not model then
        if view.fallback and SetPortraitTexture then pcall(SetPortraitTexture, view.fallback, "player") end
        return
    end
    local cfg = P.Cfg()
    Try(model, "SetUnit", "player")
    Try(model, "SetPortraitZoom", cfg.headZoom)
    Try(model, "SetCamDistanceScale", 1)
    Try(model, "SetPosition", 0, cfg.headSide, cfg.headUp)
    Try(model, "SetFacing", cfg.headTurn)
    Try(model, "SetAnimation", 0, 0)
end

function P.UpdateVisibility()
    local view = P.view
    if not view then return end
    local show = P.Cfg().showChat ~= false
    view.box:SetShown(show)
    -- the logo comes back when the headshot is switched off
    if P.banner and P.banner.logo then P.banner.logo:SetAlpha(show and 0 or 1) end
end

function P.AttachChat(win, banner)
    if win.portraitView then return win.portraitView end
    local box = CreateFrame("Frame", nil, banner, "BackdropTemplate")
    box:SetSize(42, 42)
    box:SetPoint("CENTER", banner.logo, "CENTER", 0, 0)
    box:SetFrameLevel(banner:GetFrameLevel() + 5)
    box:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    box:SetBackdropBorderColor(ns.Palette.gold.r, ns.Palette.gold.g, ns.Palette.gold.b, 1)
    local back = box:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", 1, -1); back:SetPoint("BOTTOMRIGHT", -1, 1)
    back:SetColorTexture(0.24, 0.05, 0.06, 1)
    local view = { box = box }

    local ok, model = pcall(CreateFrame, "PlayerModel", nil, box)
    if ok and model then
        view.model = model
        model:SetFrameLevel(banner:GetFrameLevel() + 8)
        model:SetPoint("TOPLEFT", 1, -1); model:SetPoint("BOTTOMRIGHT", -1, 1)
    else
        view.fallback = box:CreateTexture(nil, "ARTWORK")
        view.fallback:SetPoint("CENTER"); view.fallback:SetSize(34, 34)
    end
    box:SetScript("OnShow", P.Apply)
    win.portraitView, P.view, P.banner = view, view, banner
    P.Apply()
    P.UpdateVisibility()
    return view
end

-- keep the model in step with your character
local events = CreateFrame("Frame")
for _, name in ipairs({ "UNIT_MODEL_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED" }) do
    pcall(events.RegisterEvent, events, name)
end
events:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_MODEL_CHANGED" and unit ~= "player" then return end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, P.Apply) else P.Apply() end
end)

function P.Describe()
    local cfg = P.Cfg()
    local view = P.view
    return string.format("headshot=%s model=%s zoom=%s up=%s side=%s turn=%s",
        tostring(cfg.showChat ~= false), tostring(view and view.model ~= nil), tostring(cfg.headZoom), tostring(cfg.headUp), tostring(cfg.headSide), tostring(cfg.headTurn))
end

local TUNE = { zoom = "headZoom", up = "headUp", side = "headSide", turn = "headTurn" }

SLASH_REDBOOKPORTRAIT1 = "/rbportrait"
SlashCmdList["REDBOOKPORTRAIT"] = function(msg)
    local arg, value = strtrim(tostring(msg or "")):lower():match("^(%S*)%s*(.-)$")
    local function say(text) print("|cffd9383a[The Red Book]|r " .. text) end
    if arg == "reset" then
        RedBookCharDB.portrait = nil
        P.Cfg(); P.Apply(); P.UpdateVisibility()
        say("Headshot reset.")
    elseif arg == "off" or arg == "on" then
        P.Cfg().showChat = (arg == "on")
        P.UpdateVisibility()
        say("Headshot " .. (arg == "on" and "shown." or "hidden."))
    elseif TUNE[arg] and tonumber(value) then
        P.Cfg()[TUNE[arg]] = tonumber(value)
        P.Apply()
        say(arg .. " set to " .. value .. ".")
    else
        say("Headshot: /rbportrait on | off | reset | zoom 0-1 (1 = face) | up N | side N | turn N (radians). " .. P.Describe())
    end
end
