from wow_stubs import new_runtime, load_addon_file

lua = new_runtime()
lua.execute(r'''
RedBookCharDB = {}
ns.Palette.gold = { r = 1, g = 0.8, b = 0.2 }
unpack = unpack or table.unpack

-- a fake PlayerModel that records what the headshot asks of it
models = {}
failModels = false
local realCreateFrame = CreateFrame
function CreateFrame(kind, name, parent, template)
    if kind == "PlayerModel" then
        if failModels then error("no model frames here") end
        local m = realCreateFrame("Frame")
        m.calls = {}
        for _, method in ipairs({ "SetUnit", "SetPortraitZoom", "SetCamDistanceScale", "SetPosition", "SetFacing", "SetAnimation" }) do
            m[method] = function(self, ...) self.calls[#self.calls + 1] = { method, self, ... } end
        end
        models[#models + 1] = m
        return m
    end
    return realCreateFrame(kind, name, parent, template)
end
''')
load_addon_file(lua, "RedBook_Portrait.lua")
lua.execute(r'''
local P = ns.Portrait
local function last(model, method)
    for i = #model.calls, 1, -1 do if model.calls[i][1] == method then return model.calls[i] end end
end

local cfg = P.Cfg()
assert(cfg.headZoom == 1 and cfg.headUp == 0 and cfg.showChat == true)

-- the headshot replaces the logo and frames the face from the saved numbers
local banner = NW(); banner.logo = NW(); banner.logo.SetAlpha = function(self, a) self.a = a end
local win = NW()
local view = P.AttachChat(win, banner)
local model = view.model
assert(model == models[1] and win.portraitView == view)
assert(last(model, "SetUnit")[3] == "player" and last(model, "SetPortraitZoom")[3] == 1)

SlashCmdList.REDBOOKPORTRAIT("zoom 0.7")
SlashCmdList.REDBOOKPORTRAIT("up 0.2")
assert(last(model, "SetPortraitZoom")[3] == 0.7 and last(model, "SetPosition")[5] == 0.2)
SlashCmdList.REDBOOKPORTRAIT("zoom nonsense")
assert(P.Cfg().headZoom == 0.7, "a bad number changes nothing")

-- off brings the logo back, on hides it again
SlashCmdList.REDBOOKPORTRAIT("off")
assert(view.box._shown == false and banner.logo.a == 1)
SlashCmdList.REDBOOKPORTRAIT("on")
assert(view.box._shown == true and banner.logo.a == 0)
SlashCmdList.REDBOOKPORTRAIT("reset")
assert(P.Cfg().headZoom == 1 and last(model, "SetPortraitZoom")[3] == 1)
assert(P.Describe():find("model=true"), P.Describe())

-- no model frames on this client: a class icon fallback, no error
failModels = true
local plain = P.AttachChat(NW(), banner)
assert(plain.model == nil and plain.fallback ~= nil)
print("PORTRAIT OK")
''')
print("PORTRAIT OK")
