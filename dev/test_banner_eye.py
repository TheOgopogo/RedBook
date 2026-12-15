from wow_stubs import new_runtime, source_slice

# Tests the real banner crop and blind-eye placement from RedBook_Forms.lua with stubbed regions.
lua = new_runtime()
lua.execute(r'''
function Widget(w, h)
    local o = { w = w, h = h, tc = { 0, 0, 0, 1, 1, 0, 1, 1 } }
    return setmetatable(o, { __index = function(t, k)
        if type(k) == "string" and k:sub(1, 1) == "_" then return nil end
        if k == "GetWidth" then return function(s) return s.w end end
        if k == "GetHeight" then return function(s) return s.h end end
        if k == "SetTexCoord" then return function(s, l, r, tp, bt) s.tc = { l, tp, l, bt, r, tp, r, bt } end end
        if k == "GetTexCoord" then return function(s) return unpack(s.tc) end end
        if k == "SetPoint" then return function(s, ...) s.pt = { ... } end end
        if k == "IsShown" then return function(s) return s._shown end end
        if k == "Show" then return function(s) s._shown = true end end
        if k == "Hide" then return function(s) s._shown = false end end
        return function(s) return s end
    end })
end
CreateFrame = function() return Widget(14, 14) end
C_Timer = nil
''')
lua.execute(source_slice("RedBook_Forms.lua", "local BANNER_EYE_U", "-- Title banner used by"))
lua.execute(r'''
local function check(name, w, h, expectShown)
    local frame, art = Widget(w, h), Widget(w, h)
    ns.CropBannerArt(art, w, h)
    local top, bot = art.tc[2], art.tc[4]
    assert(top >= 0 and bot <= 1.0001 and bot > top, name .. " crop out of range")
    local eye = ns.AttachBannerEye(frame, art)
    assert(eye._shown == expectShown, name .. " eye visibility")
    if expectShown then
        local x, y = eye.pt[4], -eye.pt[5]
        assert(math.abs(x - w * 766.5 / 1024) < 1, name .. " eye x")
        assert(y > 0 and y < h, name .. " eye y inside banner")
    end
end
check("book", 1038, 151, true)
check("chat", 768, 46, true)
check("settings", 668, 52, true)
-- a custom banner has no eye
ns.GetHeaderBannerPath = function() return "Interface\\Custom\\Thing" end
local frame, art = Widget(1038, 151), Widget(1038, 151)
ns.CropBannerArt(art, 1038, 151)
local eye = ns.AttachBannerEye(frame, art)
assert(eye._shown == false)
print("BANNER EYE OK")
''')
