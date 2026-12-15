from wow_stubs import new_runtime, source_slice

lua = new_runtime()
code = source_slice("RedBook_UI.lua", "-- Inlaid-plate tab skin", "function ns.CreateIconButton")
lua.globals().code = code
lua.execute(r'''
local chunk = assert(loadstring(code))
local fn = chunk
setfenv(fn, setmetatable({ ns = ns }, { __index = _G }))
fn()

local function Tex()
    local t = NW()
    t.SetColorTexture = function(s, r, g, b, a) s.rgba = { r, g, b, a } end
    t.SetVertexColor = function(s, r, g, b) s.tint = { r, g, b } end
    t.SetPoint = function(s, ...) s.pts = { ... } end
    return t
end
local function Tab(active)
    local tab = NW()
    tab.CreateTexture = function() return Tex() end
    tab.CreateFontString = function() local f = NW(); f.SetTextColor = function(s, ...) s.color = { ... } end; return f end
    tab.txt = NW(); tab.txt.GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "OUTLINE" end
    tab.icon = NW(); tab.icon.GetPoint = function() return "LEFT", nil, "LEFT", 11, 0 end
    tab.GetHeight = function() return 30 end
    tab.active = active
    tab.SetActive = function(self, a) self.active = a and true or false end
    return tab
end

local tab = Tab(false)
ns.ApplyBrickSkin(tab)
tab.txt:SetText("|cffd4af37Hearth|r")
assert(tab.txt._text:find("Hearth") and not tab.txt._text:find("d4af37"), "the label is recoloured: " .. tab.txt._text)
assert(tab.txt._text:find("|cffdbd1b8", 1, true), "light lettering when idle: " .. tab.txt._text)
assert(tab.brickPieces.C.tint[1] < 0.15, "dark plate when idle")
tab:SetActive(true)
assert(tab.brickPieces.C.tint[1] > 0.2 and tab.brickPieces.T.tint[1] > 0.9, "gold plate with a bright edge when active")
tab._s.OnEnter(tab); assert(tab.brickPieces.C.tint[1] > 0.12 and tab.brickPieces.C.tint[1] < 0.2 or tab.active, "lighter on hover")
tab._s.OnLeave(tab)

-- pressing: the face goes down into its side while the mouse is held and springs back on release
assert(tab.brickPieces.B.pts[5] == 3, "rest: the plate sits 3px above the bottom")
tab._s.OnMouseDown(tab)
assert(tab._s.OnUpdate, "animating")
tab._s.OnUpdate(tab, 0.06)
assert(tab.brickPieces.B.pts[5] == 1, "pressed all the way down: " .. tostring(tab.brickPieces.B.pts[5]))
tab._s.OnUpdate(tab, 0.5)
assert(tab.brickPieces.B.pts[5] == 1, "stays down while the mouse is held")
tab._s.OnMouseUp(tab)
tab._s.OnUpdate(tab, 0.3)
assert(tab.brickPieces.B.pts[5] == 3 and tab._s.OnUpdate == nil, "back up, animation stops")

-- a click so quick that down and up land in the same frame still goes all the way down and back
tab._s.OnMouseDown(tab); tab._s.OnMouseUp(tab)
tab._s.OnUpdate(tab, 0.01)
assert(tab.brickPieces.B.pts[5] > 1 and tab.brickPieces.B.pts[5] < 3, "on its way down")
tab._s.OnUpdate(tab, 0.06)
assert(tab.brickPieces.B.pts[5] == 1, "reached the bottom")
tab._s.OnUpdate(tab, 0.3)
assert(tab.brickPieces.B.pts[5] == 3 and tab._s.OnUpdate == nil)

-- a scripted click (no mouse) still gives the quick press
tab._s.OnClick(tab)
assert(tab._s.OnUpdate, "scripted click animates")
print("BRICK OK")
''')
print("BRICK OK")
