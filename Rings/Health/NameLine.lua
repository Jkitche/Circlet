-- Circlet: Health rings: the name line (yours, your target's and the party's): a line running off
-- the bottom of the ring with the unit's name on it, and optionally its buffs and debuffs over that.
local ADDON_NAME, ns = ...

local db, SafeCall, Clean = ns.db, ns.SafeCall, ns.Clean
local H = ns.HealthRings

-- The line touches the ring at its very bottom (a tangent) and runs level to the left or right
-- (<key>LineSide), out past the ring's edge by <key>LineLength. It sits behind the ring, so the
-- ring's band stays whole, with the ring's black border round it. The name stands on it,
-- starting where it clears the ring's curve. The far end (<key>LineEnd):
--   flat      cut off square
--   rounded   a half circle
--   pointed   a triangle
--   chevron   a point, then a ">" past a small gap
-- The point and the half circle are textures (tools/make_cap_textures.py); a chevron is points
-- laid over each other, each a little shorter than the one behind.
local TEX = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Textures\\"
local CAPS = { rounded = TEX .. "CapRound", pointed = TEX .. "CapPoint", chevron = TEX .. "CapPoint" }
local OFFLINE = { r = 0.5, g = 0.5, b = 0.5 }
local PARTY = { party0 = true, party1 = true, party2 = true, party3 = true, party4 = true }
local BLACK = { r = 0, g = 0, b = 0 }
local WHITE = { r = 1, g = 1, b = 1 }

local function Parts(v, frame)
    local n = v.nameLine
    if n then return n end
    local f = CreateFrame("Frame", nil, frame)
    f:SetAllPoints(frame)
    n = { f = f, layers = {} }
    -- Back to front: the outline, the chevron, its gap, the line.
    for i = 1, 4 do
        local l = {
            f = f, layer = "ARTWORK", sub = i,
            body = f:CreateTexture(nil, "ARTWORK", nil, i),
            cap = f:CreateTexture(nil, "ARTWORK", nil, i),
        }
        l.body:SetColorTexture(1, 1, 1, 1)
        n.layers[i] = l
    end
    n.text = f:CreateFontString(nil, "OVERLAY")
    n.text:SetShadowOffset(1, -1)
    n.text:SetWordWrap(false)
    v.nameLine = n
    return n
end

-- One layer: a bar h tall from the tangent point out to x, then its cap (if it has one).
-- dir: 1 to the right, -1 to the left. y: the line's middle. It's behind the ring; how far out
-- of the ring's middle its full height starts (ring: { inner, mid }, the band's inner edge and
-- middle): a bar taller than the band would show inside the ring, so there only its lower part,
-- the foot, reaches back to the tangent point.
local function Bar(l, frame, dir, x, y, h, cap, c, a, ring)
    local start, top = 0, -(y + h / 2) -- (how far below the middle its top is)
    if top < ring.inner then
        start = math.min(x - 1, math.sqrt(ring.inner * ring.inner - math.max(0, top) ^ 2) + 1)
    end
    if start > 0 then
        if not l.foot then
            l.foot = l.f:CreateTexture(nil, l.layer, nil, l.sub)
            l.foot:SetColorTexture(1, 1, 1, 1)
        end
        l.foot:ClearAllPoints()
        l.foot:SetPoint(dir > 0 and "BOTTOMLEFT" or "BOTTOMRIGHT", frame, "CENTER", 0, y - h / 2)
        l.foot:SetSize(start, math.max(1, h / 2 - y - ring.mid))
        l.foot:SetVertexColor(c.r, c.g, c.b, a or 1)
        l.foot:Show()
    elseif l.foot then
        l.foot:Hide()
    end
    local over = cap and 0.5 or 0 -- under the cap a hair, so no seam shows
    l.body:ClearAllPoints()
    l.body:SetPoint(dir > 0 and "LEFT" or "RIGHT", frame, "CENTER", dir * start, y)
    l.body:SetSize(math.max(1, x + over - start), h)
    l.body:SetVertexColor(c.r, c.g, c.b, a or 1)
    l.body:Show()
    if not cap then
        l.cap:Hide()
        return
    end
    if l.file ~= cap then
        l.file = cap
        l.cap:SetTexture(cap)
    end
    l.cap:SetTexCoord(dir > 0 and 0 or 1, dir > 0 and 1 or 0, 0, 1)
    l.cap:ClearAllPoints()
    l.cap:SetPoint(dir > 0 and "LEFT" or "RIGHT", frame, "CENTER", dir * x, y)
    l.cap:SetSize(h / 2, h)
    l.cap:SetVertexColor(c.r, c.g, c.b, a or 1)
    l.cap:Show()
end

local function HideBar(l)
    l.body:Hide()
    l.cap:Hide()
    if l.foot then l.foot:Hide() end
end

local ringEdges = {} -- (refilled, not made each frame)
local function RingEdges(geom, b)
    ringEdges.inner, ringEdges.mid = geom.R - geom.T / 2 - b, geom.R
    return ringEdges
end

-- The unit's class color (a creature's by how it feels about you). Previews: a party member's
-- made-up class (st.class), a hostile target, or your own.
local function ClassColor(key, st)
    if st.unit then return H.UnitColor(st.unit, WHITE) end
    if key == "targetHp" then return H.REACTION.hostile end
    local class = st.class
    if not class then
        local _, c = SafeCall(UnitClass, "player")
        class = Clean(c)
    end
    return class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] or WHITE
end

local function Pick(key, st, what)
    if st.offline then return OFFLINE end
    if what == "Line" and st.dead and PARTY[key] then return OFFLINE end -- (grey, as their ring is)
    if db[key .. what .. "Color"] == "custom" then return db[key .. "Colors"][what] or WHITE end
    return ClassColor(key, st)
end

local function HideJoin(v)
    local n = v.nameLine
    if n and n.join and n.joinKey then
        n.joinKey = nil
        for _, l in ipairs(n.join) do
            l:Hide()
        end
    end
end

-- <key>LineJoin: no black edge between the ring and the line where they meet. The ring's border is
-- painted over in the line's color, just where the line passes behind it: from the tangent point
-- up to where the ring crosses the line's top. The line's own black edges stay, so near both ends
-- only the part of the border between them is covered (each piece as thick as that is there).
local JOIN_STEPS = 40
local function DrawJoin(key, v, frame, geom, dir, b, T, c)
    local n = v.nameLine
    if not db[key .. "LineJoin"] or b <= 0 then return HideJoin(v) end
    local k = string.format("%.2f:%.2f:%.2f:%.2f:%d:%.3f:%.3f:%.3f", geom.R, geom.T, b, T, dir, c.r, c.g, c.b)
    if n.joinKey == k then return end
    n.joinKey = k
    -- (On the ring's own frame, over its border and under its band.)
    if not n.join then
        n.join = {}
        for i = 1, JOIN_STEPS do
            local l = frame:CreateLine(nil, "BACKGROUND", nil, -7)
            if l.SetSnapToPixelGrid then
                l:SetSnapToPixelGrid(false)
                l:SetTexelSnappingBias(0)
            end
            n.join[i] = l
        end
    end
    local ro = geom.R + geom.T / 2
    local top = ro - T -- how far below the middle the line's top is
    local last = math.acos(math.max(-1, math.min(1, top / (ro + b + 0.7)))) -- (angles from straight down)
    local step = last / JOIN_STEPS
    for i, l in ipairs(n.join) do
        local a = (i - 0.5) * step
        local cos = math.cos(a)
        -- Between the line's lower edge and its top, across the border, and a hair past it both ways.
        local from, to = ro - 0.5, ro + b + 0.7
        if cos > 0 then to = math.min(to, ro / cos) end
        if top > 0 then
            from = math.max(from, top / cos)
        elseif cos < 0 then
            to = math.min(to, top / cos)
        end
        if to - from > 0.05 then
            local r = (from + to) / 2
            local a1, a2 = a - step * 0.6, a + step * 0.6
            l:SetStartPoint("CENTER", frame, dir * r * math.sin(a1), -r * math.cos(a1))
            l:SetEndPoint("CENTER", frame, dir * r * math.sin(a2), -r * math.cos(a2))
            l:SetThickness(to - from)
            l:SetColorTexture(c.r, c.g, c.b, 1)
            l:Show()
        else
            l:Hide()
        end
    end
end

function ns.HideNameLine(v)
    if v.nameLine then v.nameLine.f:Hide() end
    HideJoin(v)
    if v.outline then v.outline.f:Hide() end
end

-- How far the line reaches past the ring's edge, for the clickable area (Menus.lua): left, right.
function ns.NameLineReach(key)
    if not db[key .. "NameLine"] then return 0, 0 end
    local len = tonumber(db[key .. "LineLength"]) or 0
    if db[key .. "LineSide"] == "left" then return len, 0 end
    return 0, len
end

-- Where things go along the line: which way it runs (1 right, -1 left), how far out it ends,
-- where the name starts, the name's font size and the height of its bottom (all from the ring's
-- centre).
local function Along(key, geom, d)
    local dir = db[key .. "LineSide"] == "left" and -1 or 1
    local b = ns.BorderWidthOf(key)
    local T = math.max(2, tonumber(db[key .. "LineThickness"]) or 8)
    local ringOut = geom.R + geom.T / 2 -- the band's outer edge
    local tip = ringOut + b + (tonumber(db[key .. "LineLength"]) or 70)
    local px = ns.FontSize(key, "LineText", math.max(9, geom.R * 0.36), 7)
    local up = T + b + 2 -- from the ring's lowest edge to the text's
    -- Where the ring's curve is at the top of the text (its widest point, if the text's taller).
    local R = ringOut + b
    local drop = math.max(0, R - (up + b + px))
    local from = math.sqrt(math.max(0, R * R - drop * drop)) + 4
    -- A badge on that corner of the ring: past it.
    local corner = dir > 0 and "bottomright" or "bottomleft"
    local B = ns.VitalsBadges
    for _, badge in ipairs(B.order) do
        if B.badges[badge][key] then
            local on = badge == "Level" and "Level" or (badge == "Combat" and "CombatIcon") or ("Fx" .. badge)
            if db[key .. on] and B.Spot(key, badge) == corner then from = math.max(from, geom.R * 0.71 + d * 0.7 + 3) end
        end
    end
    return dir, tip, from, px, -ringOut + up
end

-- The outline of a party member you're targeting, or of your own ring while you target yourself
-- (<key>TargetOutline): OUTLINE px round the ring's
-- outer border and the name line's, as one shape. It lies behind both, so only its edge shows.
local OUTLINE = 2.5
local function DrawOutline(key, v, st, frame, geom, d)
    local o = v.outline
    local on = db[key .. "TargetOutline"]
    local hidden
    if on then
        if st.unit then
            on = SafeCall(UnitIsUnit, "target", st.unit)
            if ns.IsSecret(on) then
                hidden, on = on, true -- the game shows it or not, below
            end
        else
            on = key == "party1" or key == "playerHp" -- previews: the first one, and yours
        end
    end
    if not on then
        if o then o.f:Hide() end
        return
    end
    if not o then
        local f = CreateFrame("Frame", nil, frame)
        f:SetAllPoints(frame)
        o = { f = f, geom = {}, ring = ns.NewRingLayer("BACKGROUND", 0, WHITE, 1, f) }
        o.line = { f = f, layer = "BACKGROUND", sub = 0 }
        o.line.body, o.line.cap = f:CreateTexture(nil, "BACKGROUND"), f:CreateTexture(nil, "BACKGROUND")
        o.line.body:SetColorTexture(1, 1, 1, 1)
        v.outline = o
    end
    if hidden ~= nil then
        if not (o.f.SetAlphaFromBoolean and pcall(o.f.SetAlphaFromBoolean, o.f, hidden, 1, 0)) then
            o.f:Hide()
            return
        end
    else
        o.f:SetAlpha(1)
    end
    -- Room for two levels behind the ring: the outline's, then the name line's.
    if frame:GetFrameLevel() < 2 then frame:SetFrameLevel(2) end
    local level = frame:GetFrameLevel() - 2
    if o.f:GetFrameLevel() ~= level then o.f:SetFrameLevel(level) end
    o.f:Show()

    local c = db[key .. "Colors"].Outline or WHITE
    local dir, tip = Along(key, geom, d)
    local b, w = ns.BorderWidthOf(key), OUTLINE
    local T = math.max(2, tonumber(db[key .. "LineThickness"]) or 8)
    local line, style = db[key .. "NameLine"], db[key .. "LineEnd"]
    -- (72 segments: only laid out again when something changed.)
    local k = string.format(
        "%.2f:%.2f:%.2f:%.2f:%s:%s:%s:%s:%s:%.1f:%s:%s:%.3f:%.3f:%.3f",
        geom.R, geom.T, b, T, tostring(line), tostring(style), dir,
        tostring(geom.start), tostring(geom.sweep), tip, tostring(geom.step), tostring(geom.reverse),
        c.r, c.g, c.b
    )
    if o.k == k then return end
    o.k = k
    local ringOut = geom.R + geom.T / 2
    local g = o.geom
    -- (Half a px under the ring's border, so no gap shows between them.)
    g.R, g.T = ringOut + b + w / 2 - 0.25, w + 0.5
    g.step, g.start, g.sweep, g.reverse = geom.step, geom.start, geom.sweep, geom.reverse
    ns.DrawArc(o.ring, 0, 1, frame, g)
    for _, l in ipairs(o.ring) do
        l:SetColorTexture(c.r, c.g, c.b, 1)
    end
    if not line then
        HideBar(o.line)
        return
    end
    local cap, grow = CAPS[style], b + w
    local out = not cap and grow or (style == "rounded" and 0 or 0.41 * grow)
    local y, h = -ringOut + T / 2, T + 2 * grow
    local x = tip - (cap and T / 2 or 0) + out
    Bar(o.line, frame, dir, x, y, h, cap, c, 1, RingEdges(geom, b))
end

-- The buffs and debuffs on the line (<key>AuraOnLine, Auras.lua) instead of round the ring: rows
-- over the name, clear of the ring and its badges, as wide as the line. Returns which way they
-- run, where a row starts and ends, and how high the first one's bottom is; nil if they're not.
function ns.AurasOnLine(key, geom, d)
    if not (db[key .. "NameLine"] and db[key .. "AuraOnLine"]) then return nil end
    local dir, tip, from, px, y = Along(key, geom, d)
    return dir, math.max(from, geom.R + d * 0.7 + 3), tip, y + px + 4
end

-- Death, on the line as on the ring (Fx/Effects.lua) and with its switch (<key>FxDeath): it
-- darkens and cracks; your ghost's (or theirs) has pale wisps drifting up off it instead.
local WISPS = 6
local function DeathFade(key, n, st, now)
    if not st.dead or st.offline or not db[key .. "FxDeath"] then
        n.deadAt = nil
        return 0
    end
    n.deadAt = n.deadAt or now
    return math.min(1, (now - n.deadAt) / 0.5)
end

-- from, to: the stretch of the line clear of the ring and the end shape. y: its middle.
local function DrawLineDeath(n, st, frame, dir, from, to, y, T, a, now)
    local cracked, ghost = a > 0 and st.dead ~= "Ghost" and to - from > 4, a > 0 and st.dead == "Ghost"
    if cracked then
        local t = n.cracks
        if not t then
            t = n.f:CreateTexture(nil, "ARTWORK", nil, 5)
            t:SetTexture(TEX .. "CrackBar", "REPEAT", "CLAMP")
            t:SetVertexColor(0.08, 0.06, 0.06)
            n.cracks = t
        end
        t:ClearAllPoints()
        t:SetPoint(dir > 0 and "LEFT" or "RIGHT", frame, "CENTER", dir * from, y)
        t:SetSize(to - from, T)
        t:SetTexCoord(0, (to - from) / (8 * T), 0, 1) -- (the strip is 8 times as long as it's tall)
        t:SetAlpha(a)
        t:Show()
    elseif n.cracks then
        n.cracks:Hide()
    end
    if ghost then
        n.wisps = n.wisps or {}
        for i = 1, WISPS do
            local w = n.wisps[i]
            if not w then
                w = n.f:CreateTexture(nil, "OVERLAY", nil, 1)
                w:SetTexture(ns.HealthFx.SOFT)
                w:SetBlendMode("ADD")
                w:SetVertexColor(0.75, 0.9, 1)
                n.wisps[i] = w
            end
            local u, spot, big = ns.HealthFx.Wisp(i + 20, n.deadAt, now) -- (not the ring's own six)
            local x = from + (to - from) * spot + math.sin(now * 2 + i) * T * 0.5
            local s = math.max(8, T * 1.6) * big * (1 - u * 0.5)
            w:ClearAllPoints()
            w:SetPoint("CENTER", frame, "CENTER", dir * x, y + u * math.max(18, T * 2.5))
            w:SetSize(s, s)
            w:SetAlpha(a * math.min(1, u * 5) * (1 - u) * 0.8)
            w:Show()
        end
    elseif n.wisps then
        for _, w in ipairs(n.wisps) do
            w:Hide()
        end
    end
end

function ns.DrawNameLine(key, v, st, frame, geom, d)
    DrawOutline(key, v, st, frame, geom, d)
    if not db[key .. "NameLine"] then
        if v.nameLine then v.nameLine.f:Hide() end
        HideJoin(v)
        return
    end
    local n = Parts(v, frame)
    local level = math.max(0, frame:GetFrameLevel() - 1)
    if n.f:GetFrameLevel() ~= level then n.f:SetFrameLevel(level) end

    local dir, tip, from, px, textY = Along(key, geom, d)
    local b = ns.BorderWidthOf(key)
    local T = math.max(2, tonumber(db[key .. "LineThickness"]) or 8)
    local y = -(geom.R + geom.T / 2) + T / 2 -- the line's lower edge touches the ring's
    local style = db[key .. "LineEnd"]
    local cap = CAPS[style]
    local color = Pick(key, st, "Line")
    local now = GetTime()
    local death = DeathFade(key, n, st, now)
    if death > 0 and st.dead ~= "Ghost" then
        local f, dark = 1 - 0.45 * death, n.dark or {}
        n.dark = dark
        dark.r, dark.g, dark.b = color.r * f, color.g * f, color.b * f
        color = dark
    end
    local L = n.layers
    local ring = RingEdges(geom, b)

    local x = tip - (cap and T / 2 or 0) -- where the last cap starts
    -- The outline: b px bigger all round (a slanted edge has to start a little farther out).
    if b > 0 then
        local out = not cap and b or (style == "rounded" and 0 or 0.41 * b)
        Bar(L[1], frame, dir, x + out, y, T + 2 * b, cap, BLACK, 0.9, ring)
    else
        HideBar(L[1])
    end
    if style == "chevron" then
        local stripe, gap = math.max(3, T * 0.6), math.max(2, T * 0.35)
        Bar(L[2], frame, dir, x, y, T, cap, color, 1, ring)
        Bar(L[3], frame, dir, x - stripe, y, T, cap, BLACK, 1, ring)
        Bar(L[4], frame, dir, x - stripe - gap, y, T, cap, color, 1, ring)
    else
        HideBar(L[2])
        HideBar(L[3])
        Bar(L[4], frame, dir, x, y, T, cap, color, 1, ring)
    end

    DrawJoin(key, v, frame, geom, dir, b, T, color)
    local R = geom.R + geom.T / 2 + b
    local edge = math.sqrt(math.max(0, R * R - math.max(0, R - b - T / 2) ^ 2)) -- the ring's, at the line's middle
    local plain = style == "chevron" and x - math.max(3, T * 0.6) - math.max(2, T * 0.35) or x
    DrawLineDeath(n, st, frame, dir, edge, plain, y, T, death, now)

    -- The name, standing on the line.
    if n.px ~= px then
        n.px = px
        n.text:SetFont(STANDARD_TEXT_FONT, px, "OUTLINE")
    end
    local side = dir > 0 and "LEFT" or "RIGHT"
    n.text:ClearAllPoints()
    n.text:SetPoint("BOTTOM" .. side, frame, "CENTER", dir * from, textY)
    n.text:SetWidth(math.max(10, tip - from))
    n.text:SetJustifyH(side)
    local tc = Pick(key, st, "Text")
    n.text:SetTextColor(tc.r, tc.g, tc.b)
    if st.name == nil then
        n.text:SetText("")
    elseif st.level and not db[key .. "Level"] then
        H.Put(n.text, "%s |cffbbbbbb%d|r", st.name, st.level)
    else
        H.Put(n.text, nil, st.name)
    end
    n.f:Show()
end
