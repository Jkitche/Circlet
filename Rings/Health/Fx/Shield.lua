-- Circlet: Health ring effect on your own ring: a shaman's Lightning, Water and Earth Shield.
local _, ns = ...

local SafeCall, Clean, CleanNumber = ns.SafeCall, ns.Clean, ns.CleanNumber
local FX = ns.HealthFx
local GLOW = FX.GLOW
local SOFT = FX.SOFT
local DISC = FX.DISC
local Tex = FX.Tex
local At = FX.At
local Polar = FX.Polar
local GlowOn = FX.GlowOn

-- Each shield's orbs circle your ring the way they circle you in the game: one per charge
-- left, a burst as one is used up, a faint glow round the ring while it's on. Lightning
-- Shield: crackling violet orbs. Water Shield: blue bubbles drifting round. Earth Shield
-- (yours, or another shaman's on you): amber stones going the other way. More than one on:
-- each a little further out. Shields this client doesn't have just never turn up.
--
-- In combat the game hides your buffs from addons. Then the last thing read stands: the
-- shield stays up with its charges as they were, until combat ends and it's read again (or
-- you cast it again, which is seen: back to full).
local KINDS = {
    {
        key = "lightning",
        spell = 324, -- Lightning Shield (rank 1)
        ids = { [324] = true, [325] = true, [905] = true, [945] = true, [8134] = true, [10431] = true,
            [10432] = true, [25469] = true, [25472] = true, [49280] = true, [49281] = true },
        max = 3,
        spin = 40,
        color = { 0.55, 0.50, 1 },
        core = { 0.90, 0.90, 1 },
    },
    {
        key = "water",
        spell = 24398, -- Water Shield (rank 1): its name finds the others
        ids = { [24398] = true, [33736] = true, [52127] = true, [52129] = true, [52131] = true,
            [52134] = true, [52136] = true, [52138] = true, [57960] = true, [408510] = true },
        max = 3,
        spin = 28, -- degrees a second, counter-clockwise
        color = { 0.30, 0.65, 1 },
        core = { 0.70, 0.88, 1 },
    },
    {
        key = "earth",
        spell = 974, -- Earth Shield (rank 1)
        ids = { [974] = true, [32593] = true, [32594] = true, [49283] = true, [49284] = true },
        max = 6,
        spin = -18,
        color = { 0.72, 0.50, 0.22 },
        core = { 0.95, 0.80, 0.50 },
    },
}
local BY_ID = {}
for _, k in ipairs(KINDS) do
    for id in pairs(k.ids) do
        BY_ID[id] = k
    end
end

-- What's on you: shields[key] = charges (a number; the most it holds when they can't be read),
-- or nil when it's off. nil for the whole table until it's been read.
local shields = {}
local names -- spell name -> kind, filled once the names can be looked up

local function Names()
    if names then return names end
    local n, all = {}, true
    for _, k in ipairs(KINDS) do
        local name = ns.SpellName and ns.SpellName(k.spell)
        if name then
            n[name] = k
        else
            all = false
        end
    end
    if all then names = n end
    return n
end

local inst = {} -- inst[key] = the shield's aura instance ID, when known
local castAt = {} -- castAt[key] = GetTime() you last cast it

local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end

-- Reads your buffs. Out of combat, with everything readable, what's found is what's on you.
-- In combat the game hides some or all of them, so a shield not seen isn't taken as gone (its
-- removal comes from the aura events, below); one that is seen updates. Returns true when the
-- read was the whole truth.
local function Scan()
    local found, ids, byName, hidden = {}, {}, Names(), false
    for i = 1, 40 do
        local id, name, stacks, iid
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local a = SafeCall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if a == nil then
                if i == 1 and InCombat() then hidden = true end -- none at all: likely withheld
                break
            end
            id, name, stacks, iid = a.spellId, a.name, a.applications, a.auraInstanceID
        elseif UnitBuff then
            local n, _, count, _, _, _, _, _, _, sid = SafeCall(UnitBuff, "player", i)
            if n == nil then break end
            id, name, stacks = sid, n, count
        else
            return false
        end
        id, name = Clean(id), Clean(name)
        if id == nil and name == nil then
            hidden = true
        else
            local k = (id and BY_ID[id]) or (name and byName[name])
            if k then
                stacks = CleanNumber(stacks)
                found[k.key] = (stacks and stacks > 0) and stacks or k.max
                ids[k.key] = CleanNumber(iid)
            end
        end
    end
    local whole = not hidden and not InCombat()
    for _, k in ipairs(KINDS) do
        if found[k.key] then
            shields[k.key], inst[k.key] = found[k.key], ids[k.key] or inst[k.key]
        elseif whole then
            shields[k.key], inst[k.key] = nil, nil
        end
    end
    return whole
end

-- The aura event's list of instance IDs, readable ones only.
local function IDs(info, field)
    local out = {}
    local ok = pcall(function()
        local list = info[field]
        if type(list) ~= "table" then return end
        for _, v in ipairs(list) do
            local n = CleanNumber(v)
            if n then out[#out + 1] = n end
        end
    end)
    return ok and out or {}
end

local function KindOf(id)
    for _, k in ipairs(KINDS) do
        if inst[k.key] == id then return k end
    end
end

ns.Listen({ "UNIT_AURA:player" }, function(_, _, info)
    if type(info) == "table" and not Clean(info.isFullUpdate) then
        local now = GetTime()
        for _, id in ipairs(IDs(info, "removedAuraInstanceIDs")) do
            local k = KindOf(id)
            if k then shields[k.key], inst[k.key] = nil, nil end
        end
        for _, id in ipairs(IDs(info, "updatedAuraInstanceIDs")) do
            local k = KindOf(id)
            if k and shields[k.key] then
                -- Its charges, if they can be read; else one used (what changes it in a fight).
                local a = C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID
                    and SafeCall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", id)
                local n = a and CleanNumber(a.applications)
                if n and n > 0 then
                    shields[k.key] = n
                elseif not (castAt[k.key] and now - castAt[k.key] < 1) then
                    shields[k.key] = math.max(1, shields[k.key] - 1)
                end
            end
        end
        -- A shield just cast: the new aura is it, even when it can't be read.
        for _, id in ipairs(IDs(info, "addedAuraInstanceIDs")) do
            for _, k in ipairs(KINDS) do
                if castAt[k.key] and now - castAt[k.key] < 1 then
                    inst[k.key], castAt[k.key] = id, nil
                    break
                end
            end
        end
    end
    Scan()
end)
ns.Listen({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }, function() Scan() end)
-- Casting Lightning or Water Shield: seen even in combat, so it's on, full, at once. (Not
-- Earth Shield: you may have put it on someone else.)
ns.Listen({ "UNIT_SPELLCAST_SUCCEEDED:player" }, function(_, _, _, spellID)
    spellID = Clean(spellID)
    local k = spellID and BY_ID[spellID]
    if k and k.key ~= "earth" then
        castAt[k.key] = GetTime()
        if not Scan() then shields[k.key] = k.max end
    end
end)

---------------------------------------------------------------------------
-- Previews: Lightning Shield, then Water Shield, using up charges; then Earth Shield.
---------------------------------------------------------------------------
local PREVIEW = { -- (inside the 12 seconds the ring's preview lasts)
    { at = 0, lightning = 3 },
    { at = 1.0, lightning = 2 },
    { at = 2.0, lightning = 1 },
    { at = 3.0, water = 3 },
    { at = 4.2, water = 2 },
    { at = 5.4, water = 1 },
    { at = 6.6, earth = 6 },
    { at = 7.8, earth = 5 },
    { at = 8.8, earth = 4 },
    { at = 9.8, lightning = 3, water = 3, earth = 4 },
}
local PREVIEW_LENGTH = 11.5

local function PreviewState()
    local pv = FX.shieldPreview
    if not pv then return nil end
    local t = GetTime() - pv.start
    if t > PREVIEW_LENGTH then
        FX.shieldPreview = nil
        return nil
    end
    local cur
    for _, step in ipairs(PREVIEW) do
        if t >= step.at then cur = step end
    end
    return cur
end

ns.PreviewShieldFx = function()
    if ns.PreviewPlayerHpRing then ns.PreviewPlayerHpRing() end
    FX.shieldPreview = { start = GetTime() }
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local POP = 0.45 -- seconds a used-up charge's burst lasts

-- A pseudo-random 0..1 from a few numbers (the same numbers, the same answer).
local function Hash(a, b, c)
    local v = math.sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453
    return v - math.floor(v)
end

-- A line from the pool (fx.t, hidden when not asked for in a frame, like the textures).
local function Line(fx, frame, name, x0, y0, x1, y1, w, rr, gg, bb, a)
    local l = fx.t[name]
    if not l then
        l = fx.root:CreateLine(nil, "OVERLAY", nil, 6)
        l:SetColorTexture(1, 1, 1, 1)
        l:SetBlendMode("ADD")
        fx.t[name] = l
    end
    l.used = true
    l:SetThickness(w)
    l:SetStartPoint("CENTER", frame, x0, y0)
    l:SetEndPoint("CENTER", frame, x1, y1)
    l:SetVertexColor(rr, gg, bb, a)
    l:Show()
end

-- A jagged bolt from (x0, y0) to (x1, y1) in SEG pieces, its kinks re-rolled with seed.
local SEG = 3
local function Bolt(fx, frame, name, x0, y0, x1, y1, jag, seed, w, a)
    local dx, dy = x1 - x0, y1 - y0
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then return end
    local nx, ny = -dy / len, dx / len
    local px, py = x0, y0
    for s = 1, SEG do
        local t = s / SEG
        local off = s < SEG and (Hash(seed, s, 1) - 0.5) * 2 * jag or 0
        local qx, qy = x0 + dx * t + nx * off, y0 + dy * t + ny * off
        Line(fx, frame, name .. "o" .. s, px, py, qx, qy, w * 2.2, 0.45, 0.40, 1, a * 0.45) -- its glow
        Line(fx, frame, name .. "c" .. s, px, py, qx, qy, w, 0.88, 0.90, 1, a) -- its white core
        px, py = qx, qy
    end
end

-- Lightning Shield's orb: a violet ball of energy with a bright core and a flickering edge,
-- short sparks crackling just off its surface, now and then a small one striking the ring.
local FLICK = 0.07 -- seconds between re-rolls of the sparks
local function DrawSpark(fx, frame, p, i, deg, r, os, now)
    local x, y = Polar(deg, r)
    local tick = math.floor(now / FLICK)
    local flick = 0.7 + 0.3 * Hash(tick, i, 7)
    local glow = Tex(fx, p .. "G" .. i, SOFT, "OVERLAY", 1, true)
    At(glow, frame, x, y, os * 2.1)
    glow:SetVertexColor(0.45, 0.40, 1)
    glow:SetAlpha(0.45 * flick)
    local body = Tex(fx, p .. "B" .. i, DISC, "OVERLAY", 2)
    At(body, frame, x, y, os)
    body:SetVertexColor(0.28, 0.22, 0.80, 0.7)
    local edge = Tex(fx, p .. "E" .. i, GLOW, "OVERLAY", 3, true)
    GlowOn(edge, frame, os * 0.42, x, y)
    edge:SetVertexColor(0.72, 0.72, 1)
    edge:SetAlpha(0.9 * flick)
    local core = Tex(fx, p .. "C" .. i, SOFT, "OVERLAY", 4, true)
    At(core, frame, x, y, os * 0.75)
    core:SetVertexColor(0.92, 0.92, 1)
    core:SetAlpha(0.7 + 0.3 * flick)
    local w = math.max(1, os * 0.07)
    for b = 1, 2 do
        local a = Hash(tick, i, b) * 360
        local x0, y0 = Polar(a, os * 0.45)
        local x1, y1 = Polar(a + (Hash(tick, i, b + 20) - 0.5) * 50, os * (0.75 + 0.2 * Hash(tick, i, b + 10)))
        Bolt(fx, frame, p .. "Z" .. i .. "_" .. b, x + x0, y + y0, x + x1, y + y1, os * 0.1, tick * 3 + i * 17 + b, w, 0.85)
    end
    -- A small strike down to the ring, now and then.
    if Hash(tick, i, 99) < 0.12 then
        local fx0, fy0 = Polar(deg + 180, os * 0.45)
        local tx, ty = Polar(deg + (Hash(tick, i, 98) - 0.5) * 12, r - os * 0.75)
        Bolt(fx, frame, p .. "Zr" .. i, x + fx0, y + fy0, tx, ty, os * 0.12, tick * 5 + i, w, 0.9)
    end
end

local function DrawOne(fx, frame, k, charges, r, os, now)
    local p = "shd" .. k.key
    fx.shd = fx.shd or {}
    local mem = fx.shd[k.key]
    if not mem then
        mem = { n = charges }
        fx.shd[k.key] = mem
    end
    -- A charge used: a burst where the last orb was.
    if charges < mem.n then mem.pop = { at = now, n = mem.n } end
    mem.n = charges
    local base = (now * k.spin) % 360
    local water = k.key == "water"
    -- The glow round the ring.
    local halo = Tex(fx, p .. "Halo", GLOW, "ARTWORK", 4, true)
    GlowOn(halo, frame, r)
    halo:SetVertexColor(k.color[1], k.color[2], k.color[3])
    halo:SetAlpha(0.16 + 0.06 * math.sin(now * 2))
    for i = 1, charges do
        local deg = base + (i - 1) * 360 / charges
        if k.key == "lightning" then
            DrawSpark(fx, frame, p, i, deg, r, os, now)
        else
            local wob = water and (1 + 0.08 * math.sin(now * 3 + i * 1.7)) or 1
            local rr = r + (water and os * 0.12 * math.sin(now * 2.2 + i) or 0)
            local x, y = Polar(deg, rr)
            local glow = Tex(fx, p .. "G" .. i, SOFT, "OVERLAY", 1, true)
            At(glow, frame, x, y, os * 2.3)
            glow:SetVertexColor(k.color[1], k.color[2], k.color[3])
            glow:SetAlpha(water and 0.55 or 0.4)
            local rim = Tex(fx, p .. "R" .. i, DISC, "OVERLAY", 2)
            At(rim, frame, x, y, os * 1.14 * wob)
            if water then
                rim:SetVertexColor(0.55, 0.82, 1, 0.75)
            else
                rim:SetVertexColor(0.18, 0.11, 0.04, 0.9)
            end
            local body = Tex(fx, p .. "B" .. i, DISC, "OVERLAY", 3)
            At(body, frame, x, y, os * wob)
            if water then
                body:SetVertexColor(0.12, 0.42, 0.85, 0.7)
            else
                body:SetVertexColor(k.color[1], k.color[2], k.color[3], 1)
            end
            local hi = Tex(fx, p .. "H" .. i, DISC, "OVERLAY", 4, true)
            At(hi, frame, x - os * 0.18, y + os * 0.18, os * 0.38)
            hi:SetVertexColor(k.core[1], k.core[2], k.core[3])
            hi:SetAlpha(water and 0.9 or 0.6)
        end
    end
    -- The burst: a flash and a few drops (or chips) flying off.
    local pop = mem.pop
    local u = pop and (now - pop.at) / POP
    if u and u < 1 then
        local deg = base + (pop.n - 1) * 360 / pop.n
        local x, y = Polar(deg, r)
        local flash = Tex(fx, p .. "Pop", SOFT, "OVERLAY", 5, true)
        At(flash, frame, x, y, os * (1.5 + 2.5 * u))
        flash:SetVertexColor(k.core[1], k.core[2], k.core[3])
        flash:SetAlpha(1 - u)
        for j = 1, 5 do
            local a = deg + (j - 3) * 35
            local dx, dy = Polar(a, os * (0.4 + 2.2 * u))
            local bit = Tex(fx, p .. "Bit" .. j, DISC, "OVERLAY", 5)
            At(bit, frame, x + dx, y + dy - (water and 0 or os * 1.5 * u * u), os * 0.28 * (1 - 0.5 * u))
            if k.key == "lightning" then
                bit:SetVertexColor(0.8, 0.8, 1, 1 - u)
            elseif water then
                bit:SetVertexColor(0.6, 0.85, 1, 1 - u)
            else
                bit:SetVertexColor(0.45, 0.30, 0.12, 1 - u)
            end
        end
    else
        mem.pop = nil
    end
end

local function DrawShield(key, fx, st, frame, geom, d, now)
    local on
    if st.unit then
        on = shields
    else
        on = PreviewState() -- previews: only while previewing it
        if not on then return end
    end
    local os = math.max(7, math.floor(geom.T * 1.2 + 0.5))
    local r = geom.R + geom.T / 2 + os * 0.65
    for _, k in ipairs(KINDS) do
        local charges = on[k.key]
        if charges and charges > 0 then
            DrawOne(fx, frame, k, math.min(8, charges), r, os, now)
            r = r + os * 1.15
        elseif fx.shd and fx.shd[k.key] then
            fx.shd[k.key] = nil
        end
    end
end

FX.DrawShield = DrawShield

-- /circ shielddebug: what the game says is on you, and what was made of it.
ns.RegisterCommand({ "shielddebug" }, function()
    local out = {}
    for i = 1, 40 do
        local a = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
            and SafeCall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if a == nil then break end
        local id, name, stacks = Clean(a.spellId), Clean(a.name), Clean(a.applications)
        out[#out + 1] = string.format("%s=%s(%s)#%s", tostring(name or "hidden"), tostring(id or "?"),
            tostring(stacks or "?"), tostring(Clean(a.auraInstanceID) or "?"))
    end
    print("|cff66ccffCirclet|r buffs: " .. (#out > 0 and table.concat(out, ", ") or "none read"))
    local n = Names()
    local known = {}
    for name, k in pairs(n) do
        known[#known + 1] = name .. "->" .. k.key
    end
    print("|cff66ccffCirclet|r looking for: " .. table.concat(known, ", ") .. " | read now: " .. tostring(Scan()))
    print(string.format("|cff66ccffCirclet|r lightning %s#%s, water %s#%s, earth %s#%s | combat %s | effect %s",
        tostring(shields.lightning), tostring(inst.lightning), tostring(shields.water), tostring(inst.water),
        tostring(shields.earth), tostring(inst.earth), tostring(InCombat()), tostring(ns.db.playerHpFxShield)))
end, "what Circlet sees of your Lightning, Water and Earth Shield")
ns.VitalsFxShields = function() return shields end -- tests
