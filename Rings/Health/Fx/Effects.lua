-- Circlet: Health ring effects on the ring itself: combo points, raid marker, aggro, low health, death, heals, jolts, dodges, energy, rage, mana.
local _, ns = ...

local SafeCall, Clean, CleanNumber, IsSecret = ns.SafeCall, ns.Clean, ns.CleanNumber, ns.IsSecret
local FX = ns.HealthFx
local TEX = FX.TEX
local GLOW = FX.GLOW
local STAR = FX.STAR
local SOFT = FX.SOFT
local DISC = FX.DISC
local SKULL = FX.SKULL
local SWORDS = FX.SWORDS
local BadgeAngle = FX.BadgeAngle
local Since = FX.Since
local Tex = FX.Tex
local At = FX.At
local Polar = FX.Polar
local GlowOn = FX.GlowOn
local Curve = FX.Curve
local HealthUnder = FX.HealthUnder
local Gate = FX.Gate

---------------------------------------------------------------------------
-- The effects
---------------------------------------------------------------------------
local function ComboPoints()
    local _, class = SafeCall(UnitClass, "player")
    if class ~= "ROGUE" and class ~= "DRUID" then return nil end
    local cp = CleanNumber(SafeCall(GetComboPoints, "player", "target"))
    if cp == nil and UnitPower and Enum and Enum.PowerType and Enum.PowerType.ComboPoints then
        cp = CleanNumber(SafeCall(UnitPower, "player", Enum.PowerType.ComboPoints))
    end
    return cp
end

local function DrawCombo(key, fx, st, frame, geom, d, now)
    local cp = st.unit and ComboPoints() or (not st.unit and 3) -- previews: three
    if not cp or cp <= 0 then
        fx.cpLast = 0
        return
    end -- like the game: only once you have some
    fx.cpLast = fx.cpLast or 0
    if cp > fx.cpLast then fx.cpPop = now end
    fx.cpLast = cp
    local pd = math.max(6, math.floor(geom.T * 1.15 + 0.5))
    local r = geom.R + geom.T / 2 + pd * 0.75
    local full = cp >= 5
    local pulse = full and (0.75 + 0.25 * math.sin(now * 8)) or 1
    for i = 1, 5 do
        local x, y = Polar(90 + (3 - i) * 12, r)
        local edge = Tex(fx, "cpE" .. i, DISC, "ARTWORK", 1)
        At(edge, frame, x, y, pd)
        edge:SetVertexColor(0, 0, 0, 0.85)
        local pip = Tex(fx, "cpP" .. i, DISC, "ARTWORK", 2)
        local lit = i <= cp
        local pop = (lit and i == cp and fx.cpPop) and math.max(0, 1 - (now - fx.cpPop) / 0.25) or 0
        At(pip, frame, x, y, (pd - 3) * (1 + 0.5 * pop))
        if not lit then
            pip:SetVertexColor(0.22, 0.12, 0.10, 1)
        elseif full then
            pip:SetVertexColor(1, 0.80, 0.25, 1)
        else
            pip:SetVertexColor(1, 0.30, 0.12, 1)
        end
        pip:SetAlpha(lit and pulse or 1)
        local glow = Tex(fx, "cpG" .. i, SOFT, "ARTWORK", 3, true)
        if lit then
            At(glow, frame, x, y, pd * (1.8 + pop))
            if full then
                glow:SetVertexColor(1, 0.75, 0.2)
            else
                glow:SetVertexColor(1, 0.35, 0.1)
            end
            glow:SetAlpha(0.6 * pulse)
        else
            glow:Hide()
        end
    end
end

-- The raid marker. This client hides it from addons (a secret, even out of combat), and a
-- curve won't take a hidden value from addon code, so it can't be gated that way. But
-- SetSpriteSheetCell takes a hidden cell: the marker sheet is 4x4 with the eight icons as
-- cells 1-8, so the hidden index picks its own icon without Circlet ever knowing which (it's
-- how Blizzard's target frame draws it now). No marker comes back as nil.
local MARK_SHEET = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"

local function DrawMark(key, fx, st, frame, geom, d)
    local raw
    if st.unit then
        raw = SafeCall(GetRaidTargetIndex, st.unit)
    else
        raw = 8
    end -- previews: a skull
    if not IsSecret(raw) then -- (never compare a hidden one, not even to nil)
        local idx = raw ~= nil and CleanNumber(raw)
        if not idx or idx < 1 or idx > 8 then return end
    end
    local t = Tex(fx, "mark", MARK_SHEET, "OVERLAY", 2)
    if not (t.SetSpriteSheetCell and pcall(t.SetSpriteSheetCell, t, raw, 4, 4)) then
        t:Hide()
        return
    end
    local x, y = Polar(BadgeAngle(key, "Mark"), geom.R)
    t:SetAlpha(1)
    At(t, frame, x, y, d * 1.25)
end

-- A party member's role, as the group finder or "Set Role" gave it; nothing for one without.
local ROLE_TEX = {
    TANK = TEX .. "RoleTank",
    HEALER = TEX .. "RoleHealer",
    DAMAGER = TEX .. "RoleDamage",
}
local SAMPLE_ROLE = { party1 = "TANK", party2 = "HEALER" } -- previews (the rest: damage)

local function DrawRole(key, fx, st, frame, geom, d)
    local role
    if st.unit then
        role = Clean(SafeCall(UnitGroupRolesAssigned, st.unit))
    else
        role = SAMPLE_ROLE[key] or "DAMAGER"
    end
    local file = role and ROLE_TEX[role]
    if not file then return end
    local t = Tex(fx, "role", file, "OVERLAY", 2)
    if t.file ~= file then
        t.file = file
        t:SetTexture(file)
    end
    local x, y = Polar(BadgeAngle(key, "Role"), geom.R)
    t:SetAlpha(1)
    At(t, frame, x, y, d)
end

local function DrawAggro(key, fx, st, frame, geom, d, now)
    local on
    if st.unit then
        on = Clean(SafeCall(UnitCanAttack, "player", st.unit))
            and Clean(SafeCall(UnitIsUnit, st.unit .. "target", "player"))
    else
        on = true -- previews
    end
    if not on then return end
    local pulse = 0.55 + 0.45 * math.abs(math.sin(now * 3))
    local glow = Tex(fx, "aggroHalo", GLOW, "BACKGROUND", -8, true, frame)
    GlowOn(glow, frame, geom.R + geom.T * 0.3)
    glow:SetVertexColor(1, 0.12, 0.08)
    glow:SetAlpha(0.5 * pulse)
end

-- A glow gated by a hidden or readable threshold, pulsing. These halos sit under the ring
-- (on a frame of their own a level below the ring's), so they glow round the band without
-- washing it out. The gate goes in the texture's alpha (it may be hidden) and nothing else
-- touches that; the pulse goes in the frame's alpha. (Putting the pulse in the texture's
-- vertex color instead showed the glow whatever the gate said.)
-- The threshold glows' colors (shared: not made each frame).
local EXECUTE_COLOR, LOW_COLOR, FULL_MANA_COLOR = { 1, 0.35, 0.08 }, { 1, 0.08, 0.05 }, { 0.55, 0.75, 1 }

local function DrawThreshold(fx, name, frame, r, gate, color, alpha)
    local f = fx.frames[name]
    if not f then
        f = CreateFrame("Frame", nil, frame)
        f:SetAllPoints(frame)
        fx.frames[name] = f
    end
    local level = math.max(0, frame:GetFrameLevel() - 1)
    if f:GetFrameLevel() ~= level then f:SetFrameLevel(level) end
    local t = Tex(fx, name .. "Halo", GLOW, "BACKGROUND", 0, true, f)
    if not Gate(t, gate) then
        f:Hide()
        return
    end
    GlowOn(t, frame, r)
    t:SetVertexColor(color[1], color[2], color[3])
    f:SetAlpha(alpha)
    f:Show()
end

local function DrawExecute(key, fx, st, frame, geom, d, now)
    local gate = HealthUnder(st, 0.20) -- may be hidden: not tested here, only passed on
    local pulse = 0.5 + 0.5 * math.abs(math.sin(now * 5))
    DrawThreshold(fx, "execute", frame, geom.R + geom.T * 0.3, gate, EXECUTE_COLOR, 0.3 + 0.5 * pulse)
end

local function DrawLowHealth(key, fx, st, frame, geom, d, now)
    local gate = HealthUnder(st, 0.30)
    -- Lub-dub: two beats a second, the second softer.
    local ph = now % 1
    local beat = math.max(
        math.exp(-((ph - 0.0) / 0.07) ^ 2),
        0.6 * math.exp(-((ph - 0.22) / 0.07) ^ 2),
        math.exp(-((ph - 1.0) / 0.07) ^ 2)
    )
    DrawThreshold(fx, "low", frame, geom.R + geom.T * 0.3, gate, LOW_COLOR, 0.25 + 0.6 * beat)
end

-- A ghost's wisps, each on its own: every one rises at its own pace, and each time it starts
-- over it's somewhere new. seed: when they died, so no two ghosts match. Returns how far
-- through its rise wisp i is (0 to 1), where along the stretch it is (0 to 1), and its size
-- (0.7 to 1.2). Worked out from the clock, so there's nothing to keep.
local function Scatter(a, b, c)
    local x = math.sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453
    return x - math.floor(x)
end
function FX.Wisp(i, seed, now)
    seed = seed % 100
    local t = now * (0.25 + 0.25 * Scatter(i, 0, seed)) + Scatter(i, 1, seed)
    local life = math.floor(t)
    local again = life % 997 + 2
    return t - life, Scatter(i, again, seed), 0.7 + 0.5 * Scatter(i + 50, again, seed)
end

local function DrawDeath(key, fx, st, frame, geom, d, now)
    if not st.dead then
        fx.deadAt = nil
        return
    end
    fx.deadAt = fx.deadAt or now
    local a = math.min(1, (now - fx.deadAt) / 0.5)
    if st.dead == "Ghost" then
        local glow = Tex(fx, "ghost", GLOW, "BACKGROUND", 3, true)
        GlowOn(glow, frame, geom.R)
        glow:SetVertexColor(0.6, 0.85, 1)
        glow:SetAlpha(a * (0.45 + 0.2 * math.sin(now * 1.6)))
        for i = 1, 6 do
            local w = Tex(fx, "wisp" .. i, SOFT, "OVERLAY", 1, true)
            local u, spot, big = FX.Wisp(i, fx.deadAt, now)
            local x, y = Polar(45 + spot * 90 + math.sin(now + i) * 8, geom.R)
            At(w, frame, x + math.sin(now * 2 + i) * geom.T * 0.5, y + u * geom.R * 0.8, geom.T * 1.4 * big * (1 - u * 0.5))
            w:SetVertexColor(0.75, 0.9, 1)
            w:SetAlpha(a * math.min(1, u * 5) * (1 - u) * 0.8)
        end
        return
    end
    local veil = Tex(fx, "veil", GLOW, "OVERLAY", 0)
    GlowOn(veil, frame, geom.R)
    veil:SetVertexColor(0, 0, 0)
    veil:SetAlpha(0.55 * a)
    local cracks = Tex(fx, "cracks", TEX .. "Cracks", "OVERLAY", 1)
    GlowOn(cracks, frame, geom.R)
    cracks:SetVertexColor(0.08, 0.06, 0.06)
    cracks:SetAlpha(a)
    -- A big faded skull filling the middle: over the portrait, under the "Dead" text (on the
    -- ring frame's background layer, a level above the portrait), settling in as it fades up.
    local skull = Tex(fx, "skull", SKULL, "BACKGROUND", 3, false, frame)
    local size = math.max(d, (geom.R - geom.T) * 1.55)
    At(skull, frame, 0, 0, size * (1 + 0.25 * (1 - a)))
    skull:SetVertexColor(0.9, 0.88, 0.85)
    skull:SetAlpha(0.38 * a)
end

local function DrawFlare(key, fx, st, frame, geom, d, now)
    local s = Since(key, "flare")
    if s > 0.8 then return end
    local u = s / 0.8
    local t = Tex(fx, "flare", GLOW, "OVERLAY", 4, true)
    GlowOn(t, frame, geom.R * (1 + 0.6 * (1 - (1 - u) ^ 2)))
    t:SetVertexColor(1, 0.78, 0.25)
    t:SetAlpha(1 - u)
end

local function DrawHeal(key, fx, st, frame, geom, d, now)
    local s = Since(key, "heal")
    if s > 0.8 then return end
    local u = s / 0.8
    for i = 1, 8 do
        local side = i % 2 == 0 and 1 or -1
        local lag = math.floor((i - 1) / 2) * 0.06
        local p = math.max(0, math.min(1, (u - lag) / 0.75))
        local t = Tex(fx, "heal" .. i, STAR, "OVERLAY", 5, true)
        if p > 0 and p < 1 then
            local x, y = Polar(270 + side * p * 180, geom.R)
            At(t, frame, x, y, geom.T * (2.2 - p))
            t:SetVertexColor(0.4, 1, 0.45)
            t:SetAlpha(math.sin(p * math.pi))
            if t.SetRotation then t:SetRotation(now * 4 + i) end
        else
            t:Hide()
        end
    end
end

-- Jolt: the ring nudged about for a quarter second. Its one anchor's offset is read, shaken
-- round, and put back exactly (never zeroed: that offset is where the ring lives). If the
-- ring is laid out again mid-jolt, its new spot becomes the one to shake round and restore.
local function Restore(fx, frame)
    local j = fx.jolt
    fx.jolt = nil
    if not j then return end
    local p, rel, rp, x, y = frame:GetPoint(1)
    if p and x == j.sx and y == j.sy then -- still where we put it: back to its own spot
        frame:SetPoint(p, rel, rp, j.bx, j.by)
    end
end

local function DrawJolt(key, fx, st, frame, geom, now)
    local s = Since(key, "jolt")
    if s >= 0.25 or frame:GetNumPoints() ~= 1 then return Restore(fx, frame) end
    local p, rel, rp, x, y = frame:GetPoint(1)
    if not (p and type(x) == "number" and type(y) == "number") then return Restore(fx, frame) end
    local j = fx.jolt
    if not j or x ~= j.sx or y ~= j.sy then -- starting, or moved by its layout: shake round here
        j = { bx = x, by = y }
        fx.jolt = j
    end
    local amp = geom.T * 0.45 * (1 - s / 0.25)
    j.sx, j.sy = j.bx + math.sin(s * 90) * amp, j.by + math.cos(s * 70) * amp * 0.6
    frame:SetPoint(p, rel, rp, j.sx, j.sy)
end

local function DrawAvoid(key, fx, st, frame, geom, d, now)
    -- Block: a shield popping up at the left of the ring.
    local sb = Since(key, "block")
    local t = Tex(fx, "shield", TEX .. "Shield", "OVERLAY", 4)
    if sb < 0.7 then
        local u = sb / 0.7
        local x, y = Polar(180, geom.R + geom.T)
        At(t, frame, x, y, d * (1.1 + 0.5 * math.max(0, 1 - u / 0.2)))
        t:SetVertexColor(0.85, 0.88, 0.95)
        t:SetAlpha(u < 0.7 and 1 or (1 - u) / 0.3)
    else
        t:Hide()
    end
    -- Dodge: streaks whooshing a quarter of the way round the outside.
    local sd = Since(key, "dodge")
    for i = 1, 3 do
        local w = Tex(fx, "whoosh" .. i, SOFT, "OVERLAY", 4, true)
        if sd < 0.45 then
            local u = sd / 0.45
            local deg = 200 - u * 110 - i * 9
            local x, y = Polar(deg, geom.R + geom.T * (0.8 + i * 0.25))
            At(w, frame, x, y, geom.T * 3.2, geom.T * 1.1)
            if w.SetRotation then w:SetRotation(math.rad(deg - 90)) end
            w:SetVertexColor(0.9, 0.97, 1)
            w:SetAlpha((1 - u) * (1 - i * 0.2))
        else
            w:Hide()
        end
    end
    -- Parry: crossed blades flashing at the right.
    local sp = Since(key, "parry")
    local blades = Tex(fx, "blades", SWORDS, "OVERLAY", 4)
    if sp < 0.6 then
        if not fx.bladesCoord then
            fx.bladesCoord = true
            blades:SetTexCoord(0.5, 1, 0, 0.5)
        end
        local u = sp / 0.6
        local x, y = Polar(0, geom.R + geom.T)
        At(blades, frame, x, y, d * (1.2 + 0.6 * math.max(0, 1 - u / 0.15)))
        blades:SetAlpha(u < 0.6 and 1 or (1 - u) / 0.4)
    else
        blades:Hide()
    end
end

-- Fall damage: the ring hits the ground. A bright impact at its bottom, cracks splintering
-- across it and fading, dust puffing out sideways along the ground and a few pebbles kicked up.
-- The longer the fall (FX.fallSecs, from Fx/Draw.lua), the bigger the splat.
local FALL_TIME = 1.1
local function DrawFall(key, fx, st, frame, geom, d, now)
    local s = Since(key, "fall")
    if s > FALL_TIME then return end
    local u = s / FALL_TIME
    local big = 0.8 + 0.6 * math.min(1, (FX.fallSecs or 1.5) / 3) -- 0.8 to 1.4
    local R, T = geom.R, geom.T
    local bx, by = 0, -(R + T * 0.2) -- the ring's bottom: where it hits
    -- The impact: a hot white-orange flash at the bottom, gone in a third of a second.
    local flash = Tex(fx, "fallFlash", SOFT, "OVERLAY", 6, true)
    if s < 0.35 then
        local p = s / 0.35
        At(flash, frame, bx, by, T * (4 + 5 * p) * big, T * (2.2 + 2 * p) * big)
        flash:SetVertexColor(1, 0.85, 0.6)
        flash:SetAlpha(1 - p)
    else
        flash:Hide()
    end
    -- Cracks: snap in dark red, then fade.
    local cracks = Tex(fx, "fallCracks", TEX .. "Cracks", "OVERLAY", 2)
    GlowOn(cracks, frame, R)
    cracks:SetVertexColor(0.35, 0.05, 0.03)
    cracks:SetAlpha(s < 0.15 and 0.9 or 0.9 * math.max(0, 1 - (s - 0.15) / 0.7))
    -- Dust: puffs rolling out both ways along the ground, swelling and thinning.
    for i = 1, 8 do
        local side = i % 2 == 0 and 1 or -1
        local n = math.floor((i - 1) / 2) -- 0..3: how far out this pair goes
        local p = math.min(1, s / (0.55 + n * 0.12))
        local dust = Tex(fx, "fallDust" .. i, SOFT, "OVERLAY", 5)
        local ease = 1 - (1 - p) ^ 2
        local x = bx + side * (T * 0.5 + ease * (R * (0.35 + n * 0.22)) * big)
        local y = by + T * 0.2 + ease * T * (0.4 + 0.5 * (n % 2)) + math.sin(p * math.pi) * T * 0.3
        At(dust, frame, x, y, T * (1.4 + 2.2 * ease) * big)
        dust:SetVertexColor(0.72, 0.62, 0.48)
        dust:SetAlpha(0.75 * (1 - u) * math.min(1, s / 0.05))
    end
    -- Pebbles: kicked up and falling back.
    for i = 1, 5 do
        local peb = Tex(fx, "fallPebble" .. i, DISC, "OVERLAY", 7)
        local lag = i * 0.02
        local p = (s - lag) / 0.7
        if p > 0 and p < 1 then
            local dir = (i - 3) * 0.55 -- spread left to right
            local x = bx + dir * R * 0.5 * p * big
            local y = by + (T * 3.2 * big) * (4 * p * (1 - p)) * (1 - math.abs(dir) * 0.3)
            At(peb, frame, x, y, math.max(2, T * 0.35))
            peb:SetVertexColor(0.42, 0.34, 0.26)
            peb:SetAlpha(p < 0.8 and 1 or (1 - p) / 0.2)
        else
            peb:Hide()
        end
    end
end

-- First Aid: while you bandage, green + signs rise off the ring all the way round, each
-- popping up from a spot on the band, drifting upward and fading. When the channel ends no new
-- ones start and those in the air fade out (quickly if it was cut short).
-- FX.bandage = { start, finish, stopAt, early } from Fx/Draw.lua.
local WHITE = "Interface\\Buttons\\WHITE8X8"
local PLUSES, PLUS_LIFE = 12, 1.4
local function DrawFirstAid(key, fx, st, frame, geom, d, now)
    local b = FX.bandage
    if not b then return end
    local fade = 1
    if b.stopAt then
        fade = 1 - (now - b.stopAt) / (b.early and 0.35 or 0.7)
        if fade <= 0 then
            FX.bandage = nil
            return
        end
    end
    local R, T = geom.R, geom.T
    local size = math.max(8, T * 1.3)
    local bar = math.max(2, size * 0.3)
    for i = 1, PLUSES do
        -- Each plus lives PLUS_LIFE seconds, staggered, then starts again somewhere new.
        local age = now - b.start - (i - 1) * PLUS_LIFE / PLUSES
        local cycle = math.floor(age / PLUS_LIFE)
        local u = (age % PLUS_LIFE) / PLUS_LIFE
        local born = b.start + (i - 1) * PLUS_LIFE / PLUSES + cycle * PLUS_LIFE
        local parts = {
            Tex(fx, "plusEH" .. i, WHITE, "OVERLAY", 3),
            Tex(fx, "plusEV" .. i, WHITE, "OVERLAY", 3),
            Tex(fx, "plusH" .. i, WHITE, "OVERLAY", 4),
            Tex(fx, "plusV" .. i, WHITE, "OVERLAY", 4),
        }
        if age < 0 or (b.stopAt and born > b.stopAt) then
            for _, t in ipairs(parts) do
                t:Hide()
            end
        else
            -- A spot round the ring, different each time round (a cheap hash of slot and cycle).
            local h = math.sin(i * 12.9898 + cycle * 78.233) * 43758.5453
            local deg = (h - math.floor(h)) * 360
            local x, y = Polar(deg, R)
            x = x + math.sin(u * math.pi * 2 + i) * T * 0.4
            y = y + u * R * 0.55
            local k = (0.7 + 0.3 * math.min(1, u / 0.15)) -- pops up to full size
            local a = math.min(1, u / 0.12) * (1 - u) ^ 1.3 * fade
            local sz, bw = size * k, bar * k
            At(parts[1], frame, x, y, sz + 2, bw + 2)
            At(parts[2], frame, x, y, bw + 2, sz + 2)
            At(parts[3], frame, x, y, sz, bw)
            At(parts[4], frame, x, y, bw, sz)
            for n, t in ipairs(parts) do
                if n <= 2 then
                    t:SetVertexColor(0, 0.15, 0.02)
                    t:SetAlpha(0.7 * a)
                else
                    t:SetVertexColor(0.35, 1, 0.4)
                    t:SetAlpha(a)
                end
            end
        end
    end
end

-- Energy ticks: every two seconds from the last one seen.
FX.tickAt, FX.lastCastAt = nil, 0
local function DrawEnergyTick(key, fx, st, frame, g2, now)
    if not (st.power and st.power.token == "ENERGY") then return end
    local at = FX.tickAt or (not st.unit and now - (now % 2)) -- previews: a made-up beat
    if not at then return end
    local u = ((now - at) % 2) / 2
    local x, y = ns.RingPoint(g2, u)
    local spark = Tex(fx, "tick", STAR, "OVERLAY", 5, true)
    At(spark, frame, x, y, g2.T * 3)
    spark:SetVertexColor(1, 0.95, 0.5)
    if spark.SetRotation then spark:SetRotation(now * 3) end
    local halo = Tex(fx, "tickHalo", SOFT, "OVERLAY", 4, true)
    At(halo, frame, x, y, g2.T * 4)
    halo:SetVertexColor(1, 0.85, 0.3)
    halo:SetAlpha(0.6)
    -- The tick itself: the band flashes.
    local flash = Tex(fx, "tickFlash", GLOW, "OVERLAY", 3, true)
    if u < 0.12 then
        GlowOn(flash, frame, g2.R)
        flash:SetVertexColor(1, 0.9, 0.4)
        flash:SetAlpha((1 - u / 0.12) * 0.7)
    else
        flash:Hide()
    end
end

-- Rage embers: a burst off the rage band with each rage gain.
local embers = {}
local function DrawRage(key, fx, st, frame, g2, now)
    if not (st.power and st.power.token == "RAGE") then return end
    if not st.unit and now - (fx.sampleEmber or 0) > 0.7 then -- previews: a gain now and then
        fx.sampleEmber = now
        ns.VitalsFxRage()
    end
    for i, e in ipairs(embers) do
        local t = Tex(fx, "ember" .. i, STAR, "OVERLAY", 5, true)
        local u = (now - e.at) / 0.9
        if u >= 0 and u < 1 then
            local x, y = Polar(e.deg, g2.R + u * g2.T * 6)
            At(t, frame, x + e.drift * u * g2.T * 2, y + u * u * g2.T * 4, g2.T * 1.8 * (1 - 0.5 * u))
            t:SetVertexColor(1, 0.55 - 0.35 * u, 0.1)
            t:SetAlpha(1 - u)
        else
            t:Hide()
        end
    end
end
local nextEmber = 0
function ns.VitalsFxRage()
    local now = GetTime()
    for _ = 1, 4 do
        nextEmber = nextEmber % 16 + 1
        embers[nextEmber] = { at = now + math.random() * 0.1, deg = math.random() * 360, drift = math.random() - 0.5 }
    end
end

-- Rage fire: a vortex of flame whirling round your ring, growing and spinning faster with your
-- rage. Four steps (any rage, a quarter, half, three quarters), each adding more and bigger
-- flames, hotter in color, with a glow under the ring building up and, at the top step, sparks
-- flung off the spin. Rage can be hidden
-- in combat, so each step is a gate (a step curve's hidden 0/1 on its flames' alpha) and its
-- flicker goes on a frame of its own; when rage can be read, the flames also stretch with it.
-- Previews (FX.rageFirePreview) climb from nothing to full rage and back.
local FLAME = TEX .. "Flame"
local FLAME_FOOT = 0.07 -- the flame's foot is 7% up from the bottom of its image
local Atan2 = math.atan2 or math.atan
local RAGE_STEPS = { 0.01, 0.25, 0.50, 0.75 }
-- Each flame: its step, where it stands round the ring (degrees, 0 = right), its size, and its
-- lick: how long it takes to leap up and die back (each its own, so they never move together).
-- Many short, wide tongues packed close all the way round, so they run together into one fire.
local RAGE_FLAMES = {}
do
    local per = { 12, 11, 10, 10 }
    local n = 0
    for step, count in ipairs(per) do
        for j = 1, count do
            n = n + 1
            local h = math.sin(n * 12.9898) * 43758.5453
            h = h - math.floor(h)
            local h2 = math.sin(n * 78.233) * 43758.5453
            h2 = h2 - math.floor(h2)
            local h3 = math.sin(n * 39.425) * 43758.5453
            h3 = h3 - math.floor(h3)
            -- All the way round, each step filling the gaps between the last's.
            local deg = ((j - 0.5) / count + (step - 1) * 0.27 + (h - 0.5) * 0.06) % 1 * 360
            RAGE_FLAMES[n] = {
                step = step, deg = deg, size = 0.75 + 0.15 * step + h2 * 0.3,
                phase = h * 6.28, lick = 0.55 + h3 * 0.5, tex = n % 3 + 1,
            }
        end
    end
end
local RAGE_COLORS = { { 0.95, 0.22, 0.04 }, { 1, 0.32, 0.05 }, { 1, 0.45, 0.08 }, { 1, 0.6, 0.12 } }

local function RageLevel(st)
    local p = st.power
    if not st.unit then -- previews: up to full over four seconds, held, then back down
        local pv = FX.rageFirePreview
        if not pv then return 0.6 end
        local t = GetTime() - pv.start
        if t > pv.length then
            FX.rageFirePreview = nil
            return 0.6
        end
        return math.min(1, t / 4, (pv.length - t) / 1.5)
    end
    if type(p.real) == "number" and not IsSecret(p.real) then return p.real end
end

-- The step's gate: true/false, or the hidden 0/1 from a curve; nil if this client can't tell.
local function RageGate(st, level, t)
    if level then return level >= t end
    if type(UnitPowerPercent) ~= "function" or not ns.VitalsCurves.Work() then return nil end
    local rage = Enum and Enum.PowerType and Enum.PowerType.Rage or 1
    local ok, v = pcall(UnitPowerPercent, st.unit, rage, false, Curve(t, 0, 1))
    if ok then return v end
end

local function DrawRageFire(key, fx, st, frame, geom, d, now)
    local preview = not st.unit and FX.rageFirePreview
    if not preview and not (st.power and st.power.token == "RAGE") then return end
    local level = RageLevel(st)
    local R, T = geom.R, geom.T
    local base = R + T * 0.35
    -- Readable rage stretches the flames within their step; hidden rage leaves them mid-way.
    local stretch = level and (0.75 + 0.5 * level) or 1
    -- The spin (clockwise), faster with more rage; kept as an angle so a change of speed
    -- doesn't make the flames jump.
    local speed = level and (70 + 150 * level) or 140
    local last = fx.rageSpinAt or now
    local dt = math.min(math.max(now - last, 0), 0.1)
    fx.rageSpinAt = now
    local spin = ((fx.rageSpin or 0) - speed * dt) % 360
    fx.rageSpin = spin
    -- The glow under the ring: one layer per step, so it builds up as rage does.
    local under = fx.frames.rageUnder
    if not under then
        under = CreateFrame("Frame", nil, frame)
        under:SetAllPoints(frame)
        fx.frames.rageUnder = under
    end
    local lvl = math.max(0, frame:GetFrameLevel() - 1)
    if under:GetFrameLevel() ~= lvl then under:SetFrameLevel(lvl) end
    local anyGlow = false
    for step, t in ipairs(RAGE_STEPS) do
        local gate = RageGate(st, level, t)
        local c = RAGE_COLORS[step]
        local glow = Tex(fx, "rageGlow" .. step, GLOW, "BACKGROUND", step, true, under)
        if Gate(glow, gate) then
            anyGlow = true
            GlowOn(glow, frame, R + T * (0.3 + 0.15 * step))
            glow:SetVertexColor(c[1], c[2] * 0.8, c[3])
        end
        -- This step's flames, on a frame of their own: the gate on each flame, the flicker here.
        local f = fx.frames["rageFire" .. step]
        if not f then
            f = CreateFrame("Frame", nil, fx.root)
            f:SetAllPoints(fx.root)
            fx.frames["rageFire" .. step] = f
        end
        local shown = false
        for i, fl in ipairs(RAGE_FLAMES) do
            if fl.step == step then
                local outer = Tex(fx, "rageFlame" .. i, FLAME .. fl.tex, "ARTWORK", 2, true, f)
                local core = Tex(fx, "rageCore" .. i, FLAME .. ((fl.tex % 3) + 1), "ARTWORK", 3, true, f)
                local onOuter, onCore = Gate(outer, gate), Gate(core, gate) -- (both, so neither lingers)
                if onOuter and onCore then
                    shown = true
                    -- The lick: the tongue leaps up quickly, then thins and dies back slowly,
                    -- fading as it goes, with a ripple of flicker on top.
                    local u = (now / fl.lick + fl.phase) % 1
                    local rise = u < 0.3 and math.sin(u / 0.3 * math.pi / 2) or (1 - (u - 0.3) / 0.7) ^ 1.5
                    local flick = 0.92 + 0.08 * math.sin(now * 17 + fl.phase * 3)
                    local grow = (0.45 + 0.55 * rise) * flick
                    -- A slow sway, as if in a draught, and each tongue wavering on its own.
                    local sway = math.sin(now * 1.3 + fl.deg * 0.03) * 5 + math.sin(now * 3.1 + fl.phase) * 4
                    local deg = fl.deg + spin + math.sin(now * 0.9 + fl.phase) * 2
                    -- Flames swept back from the way they whirl, more so the faster they go.
                    local nx, ny = math.cos(math.rad(deg)), math.sin(math.rad(deg))
                    local sweep = speed / 200
                    local dx, dy = nx * 0.6 - ny * sweep, ny * 0.6 + nx * sweep
                    local len = math.sqrt(dx * dx + dy * dy)
                    dx, dy = dx / len, dy / len
                    local rot = Atan2(dy, dx) - math.pi / 2 + math.rad(sway)
                    local h = T * 1.7 * fl.size * grow * stretch
                    local w = h * (0.95 - 0.25 * rise) -- broad when low, drawn up thinner as it leaps
                    -- Feet tucked into the ring's edge, so the fire grows out of it.
                    local bx, by = nx * (base - T * 0.2), ny * (base - T * 0.2)
                    local off = h * (0.5 - FLAME_FOOT)
                    At(outer, frame, bx + dx * off, by + dy * off, w, h)
                    if outer.SetRotation then outer:SetRotation(rot) end
                    local c2 = RAGE_COLORS[step]
                    -- The fade goes in the color, not a vertex alpha: drawn additively, darker is
                    -- fainter, and in game a vertex alpha shows the texture whatever its gate says.
                    local fade = 0.55 + 0.35 * rise
                    outer:SetVertexColor(c2[1] * fade, c2[2] * fade, c2[3] * fade)
                    local ch = h * 0.5
                    local coff = ch * (0.5 - FLAME_FOOT)
                    At(core, frame, bx + dx * coff, by + dy * coff, w * 0.65, ch)
                    if core.SetRotation then core:SetRotation(rot) end
                    local cf = 0.4 + 0.3 * rise
                    core:SetVertexColor(cf, (0.7 + 0.05 * step) * cf, (0.25 + 0.05 * step) * cf)
                end
            end
        end
        if shown then
            f:SetAlpha(0.88 + 0.12 * math.sin(now * (4 + step * 1.3) + step))
            f:Show()
        end
    end
    if anyGlow then
        under:SetAlpha(0.35 + 0.15 * math.sin(now * 4))
        under:Show()
    end
    -- The top step: sparks flung off the spin, drifting out and falling behind it.
    local top = fx.frames.rageFire4
    for i = 1, 10 do
        local s = Tex(fx, "rageSpark" .. i, STAR, "OVERLAY", 5, true, top)
        if Gate(s, RageGate(st, level, RAGE_STEPS[4])) then
            local rate = 0.7 + (i % 4) * 0.15
            local u = (now * rate + i * 0.37) % 1
            local deg = ((i * 0.618) % 1) * 360 + spin + u * 40
            local x, y = Polar(deg, base + T * (1 + u * 4))
            At(s, frame, x, y, T * (1.4 - u))
            s:SetVertexColor(1, 0.7 - 0.4 * u, 0.2)
            if s.SetRotation then s:SetRotation(now * 4 + i) end
        end
    end
end

-- Options' preview: your ring as a warrior's, rage climbing to full and falling away.
ns.PreviewRageFireFx = function()
    if ns.PreviewPlayerHpRing then ns.PreviewPlayerHpRing() end
    FX.rageFirePreview = { start = GetTime(), length = 8 }
end

local function DrawFullMana(key, fx, st, frame, g2, now)
    local p = st.power
    if not (p and p.token == "MANA") then return end
    local gate
    if type(p.real) == "number" and not IsSecret(p.real) then
        gate = p.real >= 0.995
    elseif not st.unit then
        gate = true
    elseif type(UnitPowerPercent) == "function" and ns.VitalsCurves.Work() then
        local ok, v = pcall(UnitPowerPercent, st.unit, 0, false, Curve(0.995, 0, 1))
        if ok then gate = v end
    end
    DrawThreshold(fx, "fullMana", frame, g2.R, gate, FULL_MANA_COLOR, 0.35 + 0.25 * math.sin(now * 1.5))
end

-- For the files loaded after this one.
FX.DrawCombo = DrawCombo
FX.DrawMark = DrawMark
FX.DrawRole = DrawRole
FX.DrawAggro = DrawAggro
FX.DrawExecute = DrawExecute
FX.DrawLowHealth = DrawLowHealth
FX.DrawDeath = DrawDeath
FX.DrawFlare = DrawFlare
FX.DrawHeal = DrawHeal
FX.Restore = Restore
FX.DrawJolt = DrawJolt
FX.DrawAvoid = DrawAvoid
FX.DrawFall = DrawFall
FX.DrawFirstAid = DrawFirstAid
FX.DrawEnergyTick = DrawEnergyTick
FX.DrawRage = DrawRage
FX.DrawRageFire = DrawRageFire
FX.DrawFullMana = DrawFullMana
FX.DrawThreshold = DrawThreshold
