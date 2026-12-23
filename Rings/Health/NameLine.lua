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
-- dir: 1 to the right, -1 to the left. y: the line's middle.
local function Bar(l, frame, dir, x, y, h, cap, c, a)
    local over = cap and 0.5 or 0 -- under the cap a hair, so no seam shows
    l.body:ClearAllPoints()
    l.body:SetPoint(dir > 0 and "LEFT" or "RIGHT", frame, "CENTER", 0, y)
    l.body:SetSize(math.max(1, x + over), h)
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
    if db[key .. what .. "Color"] == "custom" then return db[key .. "Colors"][what] or WHITE end
    return ClassColor(key, st)
end

function ns.HideNameLine(v)
    if v.nameLine then v.nameLine.f:Hide() end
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

-- The buffs and debuffs on the line (<key>AuraOnLine, Auras.lua) instead of round the ring: rows
-- over the name, clear of the ring and its badges, as wide as the line. Returns which way they
-- run, where a row starts and ends, and how high the first one's bottom is; nil if they're not.
function ns.AurasOnLine(key, geom, d)
    if not (db[key .. "NameLine"] and db[key .. "AuraOnLine"]) then return nil end
    local dir, tip, from, px, y = Along(key, geom, d)
    return dir, math.max(from, geom.R + d * 0.7 + 3), tip, y + px + 4
end

function ns.DrawNameLine(key, v, st, frame, geom, d)
    if not db[key .. "NameLine"] then return ns.HideNameLine(v) end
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
    local L = n.layers

    local x = tip - (cap and T / 2 or 0) -- where the last cap starts
    -- The outline: b px bigger all round (a slanted edge has to start a little farther out).
    if b > 0 then
        local out = not cap and b or (style == "rounded" and 0 or 0.41 * b)
        Bar(L[1], frame, dir, x + out, y, T + 2 * b, cap, BLACK, 0.9)
    else
        HideBar(L[1])
    end
    if style == "chevron" then
        local stripe, gap = math.max(3, T * 0.6), math.max(2, T * 0.35)
        Bar(L[2], frame, dir, x, y, T, cap, color)
        Bar(L[3], frame, dir, x - stripe, y, T, cap, BLACK)
        Bar(L[4], frame, dir, x - stripe - gap, y, T, cap, color)
    else
        HideBar(L[2])
        HideBar(L[3])
        Bar(L[4], frame, dir, x, y, T, cap, color)
    end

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
