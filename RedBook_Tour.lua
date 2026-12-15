local addonName, ns = ...

-- /rbtour: in-game self-test. Steps through every main tab and subtab at the default
-- window size, runs a layout linter over the visible frames, and prints a text report.

local TOL = 2
local STEP_WAIT = 0.35
local CHAT_CAP_PER_KIND = 6
local REPORT_CAP_PER_PAGE = 60

local tour = ns.tour or {}
ns.tour = tour
ns.tourExtras = ns.tourExtras or {}

local function Say(msg)
    local line = "|cffd4af37[RB Tour]|r " .. tostring(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line) else print(line) end
end

local function Clean(text, max)
    text = tostring(text or "")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|H.-|h", ""):gsub("|h", "")
    text = text:gsub("%s+", " "):gsub("[\128-\255]", "?")
    if max and #text > max then text = text:sub(1, max) .. "..." end
    return text
end

local function ScaleOf(obj)
    local s = obj and obj.GetEffectiveScale and obj:GetEffectiveScale()
    if type(s) == "number" and s > 0 then return s end
    return 1
end

-- Rect in root-frame units. Regions are scaled through their parent frame.
local function RectOf(obj, owner, rootScale)
    local l, r, t, b = obj:GetLeft(), obj:GetRight(), obj:GetTop(), obj:GetBottom()
    if not (l and r and t and b) then return nil end
    local k = ScaleOf(owner) / rootScale
    return { l = l * k, r = r * k, t = t * k, b = b * k }
end

local function TextRectOf(fs, rootScale)
    local parent = fs:GetParent()
    local rc = RectOf(fs, parent, rootScale)
    if not rc then return nil end
    local k = ScaleOf(parent) / rootScale
    local sw = (fs:GetStringWidth() or 0) * k
    local sh = (fs:GetStringHeight() or 0) * k
    local w, h = rc.r - rc.l, rc.t - rc.b
    if sw > 0 and sw < w then
        local j = fs:GetJustifyH()
        if j == "RIGHT" then
            rc.l = rc.r - sw
        elseif j == "CENTER" then
            rc.l = rc.l + (w - sw) / 2
            rc.r = rc.l + sw
        else
            rc.r = rc.l + sw
        end
    end
    if sh > 0 and sh < h then
        local jv = fs:GetJustifyV()
        if jv == "TOP" then
            rc.b = rc.t - sh
        elseif jv == "BOTTOM" then
            rc.t = rc.b + sh
        else
            local mid = (rc.t + rc.b) / 2
            rc.t = mid + sh / 2
            rc.b = mid - sh / 2
        end
    end
    return rc
end

local function Overlap(a, b)
    return math.min(a.r, b.r) - math.max(a.l, b.l), math.min(a.t, b.t) - math.max(a.b, b.b)
end

local function Contains(a, b, tol)
    return a.l <= b.l + tol and a.r >= b.r - tol and a.t >= b.t - tol and a.b <= b.b + tol
end

local function KeyIn(parent, child, ctx)
    local map = ctx.keyMaps[parent]
    if not map then
        map = {}
        for k, v in pairs(parent) do
            if type(k) == "string" and type(v) == "table" and not map[v] then map[v] = k end
        end
        ctx.keyMaps[parent] = map
    end
    return map[child]
end

local function Describe(obj, ctx)
    local cached = ctx.desc[obj]
    if cached then return cached end
    local out
    if obj == ctx.root then
        out = ctx.rootName
    else
        local info = ctx.info[obj]
        local parent = info and info.parent
        local key = parent and KeyIn(parent, obj, ctx)
        local oname = obj.GetName and obj:GetName()
        out = key or oname or ((obj:GetObjectType() or "?") .. "#" .. tostring(info and info.idx or "?"))
        local label = type(obj.txt) == "table" and obj.txt.GetText and obj.txt:GetText()
        if type(label) == "string" then
            label = Clean(label, 16)
            if label ~= "" then out = out .. "[" .. label .. "]" end
        end
        if parent and parent ~= ctx.root then out = Describe(parent, ctx) .. "." .. out end
    end
    ctx.desc[obj] = out
    return out
end

local function Add(ctx, kind, obj, detail)
    local label = Describe(obj, ctx)
    local ok, text = pcall(function() return obj.GetText and obj:GetText() end)
    if ok and type(text) == "string" and text ~= "" then label = label .. ' "' .. Clean(text, 28) .. '"' end
    ctx.issues[#ctx.issues + 1] = { kind = kind, text = label .. " - " .. detail }
    ctx.counts[kind] = (ctx.counts[kind] or 0) + 1
end

local function IsChrome(frame, rc, f, contentTop)
    if frame == f.sidebar or frame == f.subTabStrip then return true end
    for _, tab in ipairs(f.topTabs or {}) do
        if tab == frame then return true end
    end
    if rc then
        if rc.b >= contentTop - 1 then return true end
        if rc.r - rc.l < 300 or rc.t - rc.b < 120 then return true end
    end
    return false
end

local CONTROL_TYPES = { Button = true, CheckButton = true, EditBox = true, Slider = true }
local BACKDROP_PARTS = {
    TopLeftCorner = true, TopRightCorner = true, BottomLeftCorner = true, BottomRightCorner = true,
    TopEdge = true, BottomEdge = true, LeftEdge = true, RightEdge = true, Center = true,
}

local function Side(dl, dr, dt, db)
    local worst, side = dl, "left"
    if dr > worst then worst, side = dr, "right" end
    if dt > worst then worst, side = dt, "top" end
    if db > worst then worst, side = db, "bottom" end
    return worst, side
end

local Visit

local function VisitRegions(frame, rc, ctx, kids, inScroll)
    local texts = {}
    for i, region in ipairs({ frame:GetRegions() }) do
        local ot = region:GetObjectType()
        ctx.info[region] = { parent = frame, idx = i }
        local alpha = region:GetAlpha()
        if region:IsShown() and not (alpha and alpha <= 0.01) then
            if ot == "FontString" then
                local text = region:GetText()
                if type(text) == "string" and Clean(text):gsub("%s", "") ~= "" then
                    local trc = TextRectOf(region, ctx.rootScale)
                    if not trc then
                        Add(ctx, "TEXT_NO_ANCHOR", region, "has text but no position")
                    else
                        local boxW = region:GetWidth() or 0
                        local sw, sh = region:GetStringWidth() or 0, region:GetStringHeight() or 0
                        local _, fontSize = region:GetFont()
                        fontSize = fontSize or 12
                        local noWrap = region.CanWordWrap and not region:CanWordWrap()
                        if sw > boxW + 1 and (noWrap or sh <= fontSize * 1.6) then
                            Add(ctx, inScroll and "TEXT_ELLIPSIS" or "TEXT_TRUNC", region, string.format("text %.0f wide, box %.0f", sw, boxW))
                        end
                        -- Check button labels sit beside the box by design.
                        if rc and frame:GetObjectType() ~= "CheckButton" then
                            local d, side = Side(rc.l - trc.l, trc.r - rc.r, trc.t - rc.t, rc.b - trc.b)
                            if d > TOL then
                                Add(ctx, "OUTSIDE_PARENT", region, string.format("text %.0fpx past parent %s", d, side))
                            end
                        end
                        texts[#texts + 1] = { fs = region, rc = trc }
                    end
                end
            elseif ot == "Texture" and not BACKDROP_PARTS[KeyIn(frame, region, ctx) or ""] then
                local tex = region:GetTexture()
                local atlas = region.GetAtlas and region:GetAtlas()
                local hasTex = tex ~= nil or (atlas ~= nil and atlas ~= "")
                local w, h = region:GetWidth() or 0, region:GetHeight() or 0
                if hasTex and (w < 0.5 or h < 0.5) then
                    Add(ctx, "ZERO_SIZE", region, string.format("texture sized %.0fx%.0f", w, h))
                elseif not hasTex then
                    local c = { region:GetTexCoord() }
                    if (c[1] or 0) > 0.001 or (c[2] or 0) > 0.001 then
                        Add(ctx, "NO_TEXTURE", region, "icon-style texcoords but no texture set")
                    end
                end
            end
        end
    end

    local reported = 0
    for i = 1, #texts do
        for j = i + 1, #texts do
            if reported < 4 then
                local w, h = Overlap(texts[i].rc, texts[j].rc)
                if w > TOL and h > TOL then
                    reported = reported + 1
                    Add(ctx, "TEXT_OVERLAP", texts[i].fs, string.format("overlaps %s (%.0fx%.0f)", Describe(texts[j].fs, ctx), w, h))
                end
            end
        end
        for _, kid in ipairs(kids) do
            if reported < 4 and CONTROL_TYPES[kid.ot] then
                local w, h = Overlap(texts[i].rc, kid.rc)
                if w > TOL and h > TOL and not Contains(kid.rc, texts[i].rc, TOL) and not Contains(texts[i].rc, kid.rc, TOL) then
                    reported = reported + 1
                    Add(ctx, "TEXT_OVER_CONTROL", texts[i].fs, string.format("overlaps %s (%.0fx%.0f)", Describe(kid.frame, ctx), w, h))
                end
            end
        end
    end
end

Visit = function(frame, parent, parentRect, idx, ctx, st)
    if not frame:IsShown() or frame._rbTourIgnore then return end
    local alpha = frame:GetAlpha()
    if alpha and alpha <= 0.01 then return end
    ctx.info[frame] = { parent = parent, idx = idx }
    ctx.visited = ctx.visited + 1

    local rc = RectOf(frame, frame, ctx.rootScale)
    local isScrollChild = parent.GetScrollChild and parent:GetScrollChild() == frame
    local inPage, inScroll, panelFlagged = st.inPage, st.inScroll or isScrollChild, st.panelFlagged

    if st.depth == 1 and ctx.f then
        inPage = not IsChrome(frame, rc, ctx.f, ctx.content.t)
        if inPage then
            ctx.pageRoots = ctx.pageRoots + 1
            ctx.pageList[#ctx.pageList + 1] = frame
        end
    end

    if not rc then
        Add(ctx, "UNPOSITIONED", frame, "shown but has no position")
    else
        local w, h = rc.r - rc.l, rc.t - rc.b
        if parentRect and not isScrollChild then
            local d, side = Side(parentRect.l - rc.l, rc.r - parentRect.r, rc.t - parentRect.t, parentRect.b - rc.b)
            if d > TOL then Add(ctx, "OUTSIDE_PARENT", frame, string.format("%.0fpx past parent %s", d, side)) end
        end
        if inPage and not inScroll and not panelFlagged and ctx.content then
            local c = ctx.content
            local d, side = Side(c.l - rc.l, rc.r - c.r, rc.t - c.t, c.b - rc.b)
            if d > TOL then
                panelFlagged = true
                Add(ctx, "OUTSIDE_PANEL", frame, string.format("%.0fpx past content panel %s", d, side))
            end
        end
        if (w < 1 or h < 1) and (#{ frame:GetChildren() } > 0) then
            Add(ctx, "ZERO_SIZE", frame, string.format("frame sized %.0fx%.0f with children", w, h))
        end
    end

    local kids = {}
    local childList = { frame:GetChildren() }
    for i, child in ipairs(childList) do
        local ok, shown = pcall(child.IsShown, child)
        if ok and shown and not child._rbTourIgnore then
            local calpha = child:GetAlpha()
            if not (calpha and calpha <= 0.01) then
                local crc = RectOf(child, child, ctx.rootScale)
                ctx.info[child] = { parent = frame, idx = i }
                kids[#kids + 1] = { frame = child, rc = crc, ot = child:GetObjectType(), idx = i }
            end
        end
    end

    VisitRegions(frame, rc, ctx, kids, inScroll)

    local reported = 0
    for i = 1, #kids do
        local a = kids[i]
        if a.rc and a.rc.r - a.rc.l > 2 and a.rc.t - a.rc.b > 2 then
            for j = i + 1, #kids do
                local b = kids[j]
                if reported < 4 and b.rc and b.rc.r - b.rc.l > 2 and b.rc.t - b.rc.b > 2 then
                    local ow, oh = Overlap(a.rc, b.rc)
                    if ow > TOL and oh > TOL and not Contains(a.rc, b.rc, TOL) and not Contains(b.rc, a.rc, TOL) then
                        reported = reported + 1
                        Add(ctx, "OVERLAP", a.frame, string.format("overlaps %s (%.0fx%.0f)", Describe(b.frame, ctx), ow, oh))
                    end
                end
            end
        end
    end

    local nextState = { depth = st.depth + 1, inPage = inPage, inScroll = inScroll, panelFlagged = panelFlagged }
    for _, kid in ipairs(kids) do
        local ok, err = pcall(Visit, kid.frame, frame, rc, kid.idx, ctx, nextState)
        if not ok then Add(ctx, "LINT_ERROR", frame, Clean(err, 120)) end
    end
end

-- Lints the visible tree under root. When f is given, root is the main window and
-- direct children are classed as chrome or page roots against the content panel.
function ns.TourLint(root, f, rootName)
    local rootScale = ScaleOf(root)
    local ctx = {
        root = root, f = f, rootName = rootName or "root", rootScale = rootScale,
        info = {}, desc = {}, keyMaps = {},
        issues = {}, counts = {}, visited = 0, pageRoots = 0, pageList = {},
    }
    local rootRect = RectOf(root, root, rootScale)
    if not rootRect then
        Add(ctx, "UNPOSITIONED", root, "root has no position")
        return ctx
    end
    if f and f.sidebar then
        local srect = RectOf(f.sidebar, f.sidebar, rootScale)
        if srect then
            ctx.content = { l = srect.r + 12, t = srect.t, r = rootRect.r - 16, b = rootRect.b + 20 }
        end
    end
    if f and not ctx.content then ctx.f = nil end
    ctx.info[root] = {}
    local kids = {}
    for i, child in ipairs({ root:GetChildren() }) do kids[i] = child end
    VisitRegions(root, rootRect, ctx, {})
    for i, child in ipairs(kids) do
        local ok, err = pcall(Visit, child, root, rootRect, i, ctx, { depth = 1, inPage = false })
        if not ok then Add(ctx, "LINT_ERROR", root, Clean(err, 120)) end
    end
    if f and ctx.pageRoots == 0 then Add(ctx, "BLANK_PAGE", root, "no visible page panel") end
    for i = 2, math.min(#ctx.pageList, 4) do
        Add(ctx, "BLEED_THROUGH", ctx.pageList[i], "page panel visible together with " .. Describe(ctx.pageList[1], ctx))
    end
    return ctx
end

local function Trace(err)
    local trace = debugstack and debugstack(2, 4, 0) or ""
    return Clean(err, 240) .. " @ " .. Clean(trace, 200)
end

local function BuildSteps(f)
    local steps = {}
    for _, tab in ipairs(f.topTabs or {}) do
        local specs = ns.mainPageSpecs and ns.mainPageSpecs[tab.mainKey]
        for _, item in ipairs(specs or {}) do
            local label = (tab.label or tab.mainKey) .. " > " .. item.label
            steps[#steps + 1] = { page = tab.mainKey, filter = item.key, name = label }
            if tab.mainKey == "CAMP_FIRE" and item.key == "CALLS" then
                steps[#steps + 1] = { page = tab.mainKey, filter = item.key, troopView = "FINDER", name = label .. " > Group Finder" }
                steps[#steps + 1] = { page = tab.mainKey, filter = item.key, troopView = "CALLS", name = label .. " > Calls to Arms" }
            end
            if tab.mainKey == "ROSTER" and item.key == "GUILD_ROSTER" and ns.GetPlayerFullName then
                steps[#steps + 1] = { page = tab.mainKey, filter = item.key, member = ns.GetPlayerFullName(), name = label .. " (self selected)" }
            end
        end
    end
    for _, extra in ipairs(ns.tourExtras) do
        steps[#steps + 1] = { extra = extra, name = "Popup > " .. extra.name }
    end
    return steps
end

local function BuildReport(results, header)
    local lines = {}
    for _, h in ipairs(header) do lines[#lines + 1] = h end
    for _, res in ipairs(results) do
        local total = #res.issues + #res.errors
        lines[#lines + 1] = string.format("[%s] %d issue(s)", res.name, total)
        for _, e in ipairs(res.errors) do lines[#lines + 1] = "  LUA_ERROR " .. e end
        for i, issue in ipairs(res.issues) do
            if i > REPORT_CAP_PER_PAGE then
                lines[#lines + 1] = string.format("  +%d more", #res.issues - REPORT_CAP_PER_PAGE)
                break
            end
            lines[#lines + 1] = "  " .. issue.kind .. " " .. issue.text
        end
    end
    return lines
end

local function Finish(aborted)
    local f = tour.f
    if tour.oldHandler ~= nil and seterrorhandler then pcall(seterrorhandler, tour.oldHandler) end
    tour.current = nil
    local saved = tour.saved
    if f and saved then
        f:SetSize(saved.w, saved.h)
        f:SetScale(saved.scale)
        if saved.left and saved.top then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.left, saved.top)
        end
        ns.mainPage, ns.currentFilter = saved.page, saved.filter
        ns.selectedRosterMember, ns.selectedMember = saved.member, saved.selected
        if saved.shown then
            f:RefreshPages()
        else
            f:Hide()
        end
    end
    tour.running = false

    local pagesWithIssues, totalIssues, kinds = 0, 0, {}
    for _, res in ipairs(tour.results) do
        local n = #res.issues + #res.errors
        if n > 0 then pagesWithIssues = pagesWithIssues + 1 end
        totalIssues = totalIssues + n
        for kind, count in pairs(res.counts) do kinds[kind] = (kinds[kind] or 0) + count end
        if #res.errors > 0 then kinds.LUA_ERROR = (kinds.LUA_ERROR or 0) + #res.errors end
    end
    local kindList = {}
    for kind, count in pairs(kinds) do kindList[#kindList + 1] = kind .. " " .. count end
    table.sort(kindList)
    local summary = string.format("%s: %d page(s) checked, %d with issues, %d issue(s)%s",
        aborted and "Stopped" or "Done", #tour.results, pagesWithIssues, totalIssues,
        #kindList > 0 and (" [" .. table.concat(kindList, ", ") .. "]") or "")
    Say(summary)

    local header = {
        "Red Book tour " .. date("%Y-%m-%d %H:%M:%S") .. " v" .. tostring(tour.version),
        string.format("Window 1040x690 scale 1, UI scale %.2f, in guild: %s", UIParent:GetEffectiveScale() or 1, IsInGuild() and "yes" or "no"),
        summary,
    }
    local lines = BuildReport(tour.results, header)
    RedBookDB = RedBookDB or {}
    RedBookDB.tourReport = lines
    if ns.ShowCopyTextFrame then
        ns.ShowCopyTextFrame(table.concat(lines, "\n"), "Red Book Tour Report - Ctrl+C to Copy")
    end
    Say("Full report is in the copy window and saved to RedBookDB.tourReport (readable on disk after /reload).")
end

local function ReportStep(res)
    local total = #res.issues + #res.errors
    if total == 0 then
        Say(res.name .. ": OK")
        return
    end
    Say(string.format("%s: %d issue(s)", res.name, total))
    for _, e in ipairs(res.errors) do Say("  LUA_ERROR " .. e) end
    local perKind = {}
    local hidden = 0
    for _, issue in ipairs(res.issues) do
        perKind[issue.kind] = (perKind[issue.kind] or 0) + 1
        if perKind[issue.kind] <= CHAT_CAP_PER_KIND then
            Say("  " .. issue.kind .. " " .. issue.text)
        else
            hidden = hidden + 1
        end
    end
    if hidden > 0 then Say(string.format("  +%d more (see report window)", hidden)) end
end

local function RunStep(i)
    if tour.stop then Finish(true); return end
    local step = tour.steps[i]
    if not step then Finish(false); return end
    local f = tour.f
    local res = { name = step.name, issues = {}, counts = {}, errors = {} }
    tour.current = res
    tour.results[#tour.results + 1] = res

    local ok, err
    if step.extra then
        ok, err = xpcall(function() step.extra.open(f) end, Trace)
    else
        ns.mainPage, ns.currentFilter = step.page, step.filter
        ns.selectedMember = nil
        ns.selectedRosterMember = step.member
        if step.troopView then ns.troopView = step.troopView elseif step.filter == "CALLS" then ns.troopView = "SETUP" end
        ok, err = xpcall(function() f:RefreshPages() end, Trace)
    end
    if not ok then res.errors[#res.errors + 1] = err end

    C_Timer.After(STEP_WAIT, function()
        local lintOk, lintErr = xpcall(function()
            local ctx
            if step.extra then
                local target = step.extra.frame and step.extra.frame()
                if target and target:IsShown() then
                    ctx = ns.TourLint(target, nil, step.extra.name)
                else
                    res.errors[#res.errors + 1] = "popup did not open"
                end
            else
                ctx = ns.TourLint(f, f, "RedBookMainFrame")
            end
            if ctx then
                res.issues, res.counts = ctx.issues, ctx.counts
            end
            if step.extra then
                if step.extra.close then step.extra.close(f) elseif step.extra.frame and step.extra.frame() then step.extra.frame():Hide() end
            end
        end, Trace)
        if not lintOk then res.errors[#res.errors + 1] = "linter: " .. tostring(lintErr) end
        ReportStep(res)
        tour.current = nil
        if tour.shots and Screenshot then pcall(Screenshot) end
        C_Timer.After(tour.shots and 0.3 or 0.05, function() RunStep(i + 1) end)
    end)
end

function ns.RunTour(opts)
    opts = opts or {}
    if tour.running then Say("A tour is already running. Use /rbtour stop to cancel."); return end
    ns.InitDB()
    local f = ns.CreateBookUI()
    if ns.AttachPageRenderer then ns.AttachPageRenderer(f) end

    tour.f = f
    tour.shots = opts.shots and true or false
    tour.stop = false
    tour.results = {}
    tour.steps = BuildSteps(f)
    local getMeta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata or function() return "?" end
    tour.version = tostring(getMeta(addonName, "Version")) .. (getMeta(addonName, "X-Build") and (" build " .. getMeta(addonName, "X-Build")) or "")
    tour.saved = {
        w = f:GetWidth(), h = f:GetHeight(), scale = f:GetScale() or 1,
        left = f:GetLeft(), top = f:GetTop(), shown = f:IsShown(),
        page = ns.mainPage, filter = ns.currentFilter,
        member = ns.selectedRosterMember, selected = ns.selectedMember,
    }
    tour.running = true

    -- Default geometry; the saved size, scale and position are restored when the tour ends.
    f:SetSize(1040, 690)
    f:SetScale(1)
    f:ClearAllPoints()
    local saved = tour.saved
    if saved.left and saved.top then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.left * saved.scale, saved.top * saved.scale)
    else
        f:SetPoint("CENTER")
    end
    f:Show()

    tour.oldHandler = geterrorhandler and geterrorhandler() or nil
    if seterrorhandler then
        pcall(seterrorhandler, function(msg)
            local cur = tour.current
            if cur then cur.errors[#cur.errors + 1] = Clean(msg, 240) end
            if tour.oldHandler then return tour.oldHandler(msg) end
        end)
    end

    Say(string.format("Touring %d page(s) at 1040x690, scale 1%s. Do not touch the window until it finishes.",
        #tour.steps, tour.shots and " (screenshots on)" or ""))
    C_Timer.After(0.2, function() RunStep(1) end)
end

SLASH_REDBOOKTOUR1 = "/rbtour"
SlashCmdList["REDBOOKTOUR"] = function(msg)
    msg = strlower(strtrim(msg or ""))
    if msg == "stop" then
        if tour.running then tour.stop = true; Say("Stopping after the current page.") else Say("No tour is running.") end
    else
        ns.RunTour({ shots = msg == "shots" })
    end
end
