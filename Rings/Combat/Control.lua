-- Circlet: Crowd control ring: stuns, silences, polymorphs, fears, roots... on you or your target.
local ADDON_NAME, ns = ...

local db, IsSecret, CreateLiveRing = ns.db, ns.IsSecret, ns.CreateLiveRing
local SafeCall, Clean, CleanNumber = ns.SafeCall, ns.Clean, ns.CleanNumber

---------------------------------------------------------------------------
-- Crowd control ring
---------------------------------------------------------------------------
-- Comes up while you (or your target: ccWatch = player / target / both) are under the
-- game's "loss of control" (C_LossOfControl, what its own alert and nameplates use): drains
-- over the control's time, with its spell icon and label, and an effect for its kind:
--   stun       stars circling over the ring
--   confuse    (polymorph, sap, incapacitate) a pink swirl
--   silence    a muted "shh" badge, the ring violet
--   fear       the ring shivering, shadowy wisps rising
--   root       vines round the ring
--   disarm     a broken-sword badge
--   others     (charm, pacify, school lockout...) a red pulse
-- With both, it follows you while you're controlled and your target otherwise.
--
-- How many controls a unit has is always readable. In combat the game may hide the rest
-- (the kind, icon, label and times): then the ring shows "Controlled" with the red pulse,
-- stays full, and the game's own countdown numbers (its duration object, on a cooldown)
-- say how long is left. Nothing hidden is ever compared or tested.

local GENERIC_ICON = "Interface\\Icons\\Spell_Frost_Stun"
local STAR = "Interface\\Cooldown\\star4"
local SOFT = "Interface\\GLUES\\Models\\UI_Draenei\\GenericGlow64"
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- The game's loss-of-control types, by kind.
local KIND_OF = {
    STUN = "stun", STUN_MECHANIC = "stun",
    CONFUSE = "confuse", CHARM = "confuse", POSSESS = "confuse",
    SILENCE = "silence", PACIFYSILENCE = "silence", SCHOOL_INTERRUPT = "silence",
    FEAR = "fear", FEAR_MECHANIC = "fear",
    ROOT = "root",
    DISARM = "disarm",
}
local KINDS = {
    stun = { label = "Stunned", color = { r = 1.00, g = 0.82, b = 0.25 }, icon = "Interface\\Icons\\Spell_Frost_Stun" },
    confuse = { label = "Incapacitated", color = { r = 1.00, g = 0.50, b = 0.85 }, icon = "Interface\\Icons\\Spell_Nature_Polymorph" },
    silence = { label = "Silenced", color = { r = 0.70, g = 0.45, b = 1.00 }, icon = "Interface\\Icons\\Spell_Shadow_ImpPhaseShift" },
    fear = { label = "Feared", color = { r = 0.55, g = 0.30, b = 0.75 }, icon = "Interface\\Icons\\Spell_Shadow_Possession" },
    root = { label = "Rooted", color = { r = 0.40, g = 0.80, b = 0.35 }, icon = "Interface\\Icons\\Spell_Nature_StrangleVines" },
    disarm = { label = "Disarmed", color = { r = 0.85, g = 0.65, b = 0.45 }, icon = "Interface\\Icons\\Ability_Warrior_Disarm" },
    generic = { label = "Controlled", color = { r = 1.00, g = 0.25, b = 0.20 }, icon = GENERIC_ICON },
}
ns.ControlKinds = KINDS

local function Readable(v)
    if v == nil or IsSecret(v) then return nil end
    return Clean(v)
end

-- What's on a unit right now: nil, or { kind, label, icon, frac, left, count, hidden, unit }.
local seen = {} -- unit -> GetTime() a control was first seen (for the pulse when times are hidden)
local function Read(unit)
    local L = C_LossOfControl
    if not (L and L.GetActiveLossOfControlDataCountByUnit) then return nil end
    if unit ~= "player" and not SafeCall(UnitExists, unit) then
        seen[unit] = nil
        return nil
    end
    local count = CleanNumber(SafeCall(L.GetActiveLossOfControlDataCountByUnit, unit)) or 0
    if count <= 0 then
        seen[unit] = nil
        return nil
    end
    seen[unit] = seen[unit] or GetTime()
    local c = { count = count, unit = unit, kind = "generic", hidden = true }
    local d = L.GetActiveLossOfControlDataByUnit and SafeCall(L.GetActiveLossOfControlDataByUnit, unit, 1)
    if type(d) == "table" and not IsSecret(d) then
        local locType = Readable(d.locType)
        if type(locType) == "string" then c.kind = KIND_OF[locType] or "generic" end
        local text = Readable(d.displayText)
        if type(text) == "string" and text ~= "" then c.label = text end
        local icon = Readable(d.iconTexture)
        if icon then c.icon = icon end
        local left, total = Readable(d.timeRemaining), Readable(d.duration)
        if type(left) == "number" and type(total) == "number" and total > 0 then
            c.frac, c.left, c.hidden = math.max(0, math.min(1, left / total)), math.max(0, left), false
        end
    end
    return c
end
ns.ReadControl = Read -- tests, /circ ccdebug

-- The game's own countdown for a unit's control, as a duration object (works hidden).
local function DurationOf(unit)
    local L = C_LossOfControl
    return L and L.GetActiveLossOfControlDuration and SafeCall(L.GetActiveLossOfControlDuration, unit, 1)
end

local function State(c, now)
    local k = KINDS[c.kind] or KINDS.generic
    local who = c.unit == "player" and "You" or (Clean(SafeCall(UnitName, c.unit)) or "Target")
    if type(who) ~= "string" then who = "Target" end
    local value = c.left and string.format(c.left < 10 and "%.1f" or "%d", c.left) or ""
    if c.count > 1 then value = (value ~= "" and value .. " " or "") .. "+" .. (c.count - 1) end
    local frac = c.frac
    if not frac then -- hidden: full, breathing
        frac = 1
    end
    return {
        title = who, value = value, label = c.label or k.label, frac = frac,
        color = k.color, labelColor = k.color, icon = c.icon or k.icon, hold = 0.4,
        cc = c.kind, ccHidden = c.hidden, ccUnit = c.unit,
    }
end

-- Which unit to show: ccWatch player / target / both (you first).
local function Pick()
    local watch = db.ccWatch or "both"
    if watch ~= "target" then
        local c = Read("player")
        if c then return c end
    end
    if watch ~= "player" then return Read("target") end
end

---------------------------------------------------------------------------
-- The effects
---------------------------------------------------------------------------
local function Fx(frame)
    if frame.ccFx then return frame.ccFx end
    local fx = { t = {} }
    function fx.Tex(name, file, layer, sub, add)
        local t = fx.t[name]
        if not t then
            t = frame:CreateTexture(nil, layer or "OVERLAY", nil, sub or 3)
            t:SetTexture(file)
            if add and t.SetBlendMode then t:SetBlendMode("ADD") end
            fx.t[name] = t
        end
        t.used = true
        t:Show()
        return t
    end
    function fx.Line(name, layer, sub)
        local l = fx.t[name]
        if not l then
            l = frame:CreateLine(nil, layer or "OVERLAY", nil, sub or 4)
            if l.SetSnapToPixelGrid then
                l:SetSnapToPixelGrid(false)
                l:SetTexelSnappingBias(0)
            end
            l:SetColorTexture(1, 1, 1, 1)
            fx.t[name] = l
        end
        l.used = true
        l:Show()
        return l
    end
    frame.ccFx = fx
    return fx
end

local function At(t, frame, x, y, w, h)
    t:ClearAllPoints()
    t:SetPoint("CENTER", frame, "CENTER", x, y)
    t:SetSize(w, h or w)
end

-- The game's own spell effects (its .m2 models, by file ID), shown in a model scene behind the
-- ring and framed to fit it, seen from nearly straight above so a ground effect like roots
-- reads as a circle round the ring (a model scene can't be masked, so the view does the job). Returns false where the client can't,
-- so the drawn effect can stand in.
local GAME_MODEL = {
    root = 166042, -- spells/entanglingroots_state.m2, the roots Entangling Roots wraps round you
}
local PITCH, FOV = 1.4, 0.6
local function GameModel(fx, frame, geom, kind, now)
    local id = GAME_MODEL[kind]
    if not id or fx.sceneFailed then return false end
    local scene = fx.scene
    if not scene then
        -- On the ring's parent, one level below the ring, so it draws behind it; it goes when
        -- the ring does.
        local ok, sc = pcall(CreateFrame, "ModelScene", nil, frame:GetParent() or UIParent)
        if not ok or not sc or not sc.CreateActor then
            fx.sceneFailed = true
            return false
        end
        scene = sc
        if scene.SetCameraFieldOfView then scene:SetCameraFieldOfView(FOV) end
        if scene.SetLightVisible then
            scene:SetLightVisible(true)
            scene:SetLightType(0)
            scene:SetLightDirection(0.3, 0.3, -1)
            scene:SetLightAmbientColor(0.75, 0.75, 0.75)
            scene:SetLightDiffuseColor(0.9, 0.9, 0.85)
        end
        local okA, actor = pcall(scene.CreateActor, scene)
        if not okA or not actor then
            scene:Hide()
            fx.sceneFailed = true
            return false
        end
        scene.actor = actor
        fx.scene = scene
        frame:HookScript("OnHide", function() scene:Hide() end)
    end
    local actor = scene.actor
    if scene.model ~= id then
        if actor.SetUseCenterForOrigin then actor:SetUseCenterForOrigin(true, true, false) end
        local ok, done = pcall(actor.SetModelByFileID, actor, id)
        if not ok or done == false then
            scene:Hide()
            fx.sceneFailed = true
            return false
        end
        actor:SetPosition(0, 0, 0)
        scene.model, scene.fitted = id, nil
    end
    local R, T = geom.R or 40, geom.T or 8
    local size = (R + T) * 2.5
    scene:ClearAllPoints()
    scene:SetPoint("CENTER", frame, "CENTER", 0, 0)
    scene:SetSize(size, size)
    if scene.SetFrameStrata then scene:SetFrameStrata(frame:GetFrameStrata()) end
    if frame:GetFrameLevel() < 2 then frame:SetFrameLevel(2) end
    scene:SetFrameLevel(frame:GetFrameLevel() - 1)
    -- Fit the camera to the model once it has loaded: far enough back that its bounding sphere
    -- fills the scene, looking down at it at a slant.
    if not scene.fitted and (not actor.IsLoaded or actor:IsLoaded()) then
        local lo, hi = actor.GetActiveBoundingBox and actor:GetActiveBoundingBox()
        if type(lo) == "table" and type(hi) == "table" and lo.x and hi.x then
            -- Its spread across the ground, seen from above.
            local r = math.max(0.1, 0.5 * math.max(hi.x - lo.x, hi.y - lo.y))
            scene.fitted = { r = r, cz = (lo.z + hi.z) / 2 }
        else
            scene.fitted = { r = 1.2, cz = 0.4 }
        end
    end
    local fit = scene.fitted or { r = 1.2, cz = 0.4 }
    -- The roots' edge just outside the ring's band: the scene is 2.5 (R + T) across, so the
    -- band's outer edge is 0.8 of its half-width.
    local dist = fit.r / math.tan(FOV / 2) / 0.88
    local yaw = math.pi -- looking along +x from behind; a slow turn keeps it alive
    local fx_, fy_, fz_ = math.cos(-PITCH) * math.cos(yaw), math.cos(-PITCH) * math.sin(yaw), math.sin(-PITCH)
    scene:SetCameraPosition(-fx_ * dist, -fy_ * dist, fit.cz - fz_ * dist)
    scene:SetCameraOrientationByYawPitchRoll(yaw, PITCH, 0)
    if actor.SetYaw then actor:SetYaw(now * 0.15) end
    scene.used = true
    scene:Show()
    return true
end
ns.CC_GAME_MODEL = GAME_MODEL -- tests

local function DrawKind(kind, frame, geom, now, hidden)
    local fx = Fx(frame)
    for _, t in pairs(fx.t) do t.used = false end
    local R, T = geom.R or 40, geom.T or 8
    local k = KINDS[kind] or KINDS.generic
    if kind == "stun" then
        -- Stars circling over the top of the ring, like a cartoon knock-out.
        for i = 1, 5 do
            local a = now * 2.4 + i * (2 * math.pi / 5)
            local s = fx.Tex("star" .. i, STAR, "OVERLAY", 4, true)
            local depth = 0.75 + 0.25 * math.sin(a)
            At(s, frame, math.cos(a) * R * 0.75, R * 1.05 + math.sin(a) * R * 0.18, T * 2.6 * depth)
            s:SetVertexColor(1, 0.9, 0.35)
            s:SetAlpha(0.55 + 0.45 * depth)
            if s.SetRotation then s:SetRotation(now * 3 + i) end
        end
    elseif kind == "confuse" then
        -- A pink swirl: motes spiralling in toward the middle, over and over.
        for i = 1, 10 do
            local u = ((now * 0.5) + i / 10) % 1
            local a = u * 4 * math.pi + i
            local r = R * (1 - u) * 0.95
            local m = fx.Tex("swirl" .. i, SOFT, "OVERLAY", 4, true)
            At(m, frame, math.cos(a) * r, math.sin(a) * r, T * (1.8 - u))
            m:SetVertexColor(1, 0.5, 0.85)
            m:SetAlpha(0.8 * math.sin(u * math.pi))
        end
    elseif kind == "silence" then
        -- A muted badge: a dark disc with "shh" at the top, struck through.
        local disc = fx.Tex("shhDisc", DISC, "OVERLAY", 4)
        At(disc, frame, 0, R + T * 0.4, T * 3.4)
        disc:SetVertexColor(0.15, 0.08, 0.25)
        disc:SetAlpha(0.95)
        if not fx.shh then
            fx.shh = frame:CreateFontString(nil, "OVERLAY")
            fx.shh:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        end
        fx.shh:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(T * 1.25)), "OUTLINE")
        fx.shh:ClearAllPoints()
        fx.shh:SetPoint("CENTER", disc, "CENTER", 0, 0)
        fx.shh:SetText("shh")
        fx.shh:SetTextColor(0.85, 0.7, 1)
        fx.shh:Show()
        fx.shhShown = true
        local bar = fx.Tex("shhBar", "Interface\\Buttons\\WHITE8X8", "OVERLAY", 5)
        At(bar, frame, 0, R + T * 0.4, T * 3.4, math.max(2, T * 0.22))
        if bar.SetRotation then bar:SetRotation(-0.6) end
        bar:SetVertexColor(1, 0.3, 0.3)
    elseif kind == "fear" then
        -- Shadowy wisps rising from the ring, quick and shaky.
        for i = 1, 8 do
            local u = ((now * 0.8) + i / 8) % 1
            local a = i * (2 * math.pi / 8) + math.sin(now * 13 + i) * 0.06
            local w = fx.Tex("wisp" .. i, SOFT, "OVERLAY", 4, true)
            local shake = math.sin(now * 40 + i) * T * 0.15
            At(w, frame, math.cos(a) * R + shake, math.sin(a) * R + u * T * 3, T * (2.2 - u))
            w:SetVertexColor(0.5, 0.25, 0.7)
            w:SetAlpha(0.7 * (1 - u))
        end
    elseif kind == "root" and db.ccEffects ~= false and GameModel(fx, frame, geom, "root", now) then
        -- The game's own Entangling Roots, wrapped round the ring.
        fx.rootFrom = nil
    elseif kind == "root" then
        -- Vines: two strands braided round the band, weaving over and under each other, with
        -- thorns. They creep up both sides from the bottom as the root takes hold, then sway.
        if fx.rootFrom == nil then fx.rootFrom = now end
        local grow = math.min(1, (now - fx.rootFrom) / 0.7)
        local SEG, TWISTS = 96, 7
        local amp, sway = T * 0.75, math.sin(now * 1.3) * 0.25
        local thick = math.max(1.5, T * 0.35)
        local function P(strand, u)
            local a = -math.pi / 2 + u * 2 * math.pi
            local w = math.sin(u * TWISTS * 2 * math.pi + sway + strand * math.pi)
            local r = R + amp * w
            return math.cos(a) * r, math.sin(a) * r, w
        end
        for strand = 0, 1 do
            local name = strand == 0 and "vineA" or "vineB"
            -- One woody brown strand, one dark green, so they read against the ring's own green.
            local cr, cg, cb = 0.36, 0.25, 0.12
            if strand == 1 then cr, cg, cb = 0.16, 0.40, 0.10 end
            for i = 1, SEG do
                local u0, u1 = (i - 1) / SEG, i / SEG
                -- How far up from the bottom this piece is (0 at the bottom, 1 at the top).
                local up = math.min(u0, 1 - u1) * 2
                if up <= grow then
                    local x0, y0, w0 = P(strand, u0)
                    local x1, y1, w1 = P(strand, u1)
                    -- In front where this strand swings outward, behind where it swings in.
                    local l = fx.Line(name .. i, "OVERLAY", (w0 + w1) > 0 and 5 or 3)
                    l:SetDrawLayer("OVERLAY", (w0 + w1) > 0 and 5 or 3)
                    l:SetThickness(thick)
                    l:SetStartPoint("CENTER", frame, x0, y0)
                    l:SetEndPoint("CENTER", frame, x1, y1)
                    l:SetVertexColor(cr, cg, cb, 1)
                end
            end
        end
        -- Thorns on each strand's outer crests, pointing outward.
        for i = 1, TWISTS * 2 do
            local strand = i % 2
            local u = (math.ceil(i / 2) - 1 + (strand == 0 and 0.25 or 0.75)) / TWISTS
            local up = math.min(u, 1 - u) * 2
            if up <= grow then
                local x, y = P(strand, u)
                local a = -math.pi / 2 + u * 2 * math.pi + 0.6
                local l = fx.Line("thorn" .. i, "OVERLAY", 6)
                l:SetThickness(math.max(1, thick * 0.55))
                l:SetStartPoint("CENTER", frame, x, y)
                l:SetEndPoint("CENTER", frame, x + math.cos(a) * T * 0.8, y + math.sin(a) * T * 0.8)
                l:SetVertexColor(0.62, 0.52, 0.30, 1)
            end
        end
    elseif kind == "disarm" then
        -- A broken-sword badge at the top.
        local disc = fx.Tex("disarmDisc", DISC, "OVERLAY", 4)
        At(disc, frame, 0, R + T * 0.4, T * 3.4)
        disc:SetVertexColor(0.12, 0.08, 0.05)
        local sword = fx.Tex("disarmSword", "Interface\\Icons\\Ability_Warrior_Disarm", "OVERLAY", 5)
        At(sword, frame, 0, R + T * 0.4, T * 2.6)
        sword:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local bar = fx.Tex("disarmBar", "Interface\\Buttons\\WHITE8X8", "OVERLAY", 6)
        At(bar, frame, 0, R + T * 0.4, T * 3.2, math.max(2, T * 0.22))
        if bar.SetRotation then bar:SetRotation(0.75) end
        bar:SetVertexColor(1, 0.3, 0.3)
    end
    -- Every kind: a glow round the ring in its color; when the times are hidden it breathes
    -- (the ring can't drain), stronger for the generic red.
    local glow = fx.Tex("glow", SOFT, "BACKGROUND", -1, true)
    At(glow, frame, 0, 0, (R + T) * 2.7)
    glow:SetVertexColor(k.color.r, k.color.g, k.color.b)
    local pulse = (hidden or kind == "generic") and (0.35 + 0.25 * math.sin(now * 5)) or 0.3
    glow:SetAlpha(pulse)
    if kind ~= "root" then fx.rootFrom = nil end
    if fx.scene then
        if not fx.scene.used then fx.scene:Hide() end
        fx.scene.used = false
    end
    for _, t in pairs(fx.t) do
        if not t.used then t:Hide() end
    end
    if fx.shh and kind ~= "silence" then
        fx.shh:SetText("")
        fx.shh:Hide()
    end
end

-- The game's countdown numbers, from its duration object, while the times are hidden.
local function Countdown(frame, st)
    if not frame.ccCd then
        local ok, cd = pcall(CreateFrame, "Cooldown", nil, frame, "CooldownFrameTemplate")
        if not ok or not cd then return end
        cd:SetAllPoints(frame)
        if cd.SetDrawSwipe then cd:SetDrawSwipe(false) end
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        if cd.SetDrawBling then cd:SetDrawBling(false) end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(false) end
        frame.ccCd = cd
    end
    local cd = frame.ccCd
    if st and st.ccHidden and cd.SetCooldownFromDurationObject then
        local dur = DurationOf(st.ccUnit)
        if dur and pcall(cd.SetCooldownFromDurationObject, cd, dur) then
            cd:Show()
            return
        end
    end
    cd:Hide()
end

---------------------------------------------------------------------------
-- The ring
---------------------------------------------------------------------------
local SAMPLE_KINDS = { "stun", "confuse", "silence", "fear", "root", "disarm", "generic" }

local ccRing = CreateLiveRing({
    key = "cc",
    watchEvery = 0.1,
    read = function(now)
        local c = Pick()
        return c and State(c, now) or nil
    end,
    -- Previews: each kind in turn, three seconds apiece.
    sample = function(t)
        local i = math.floor(t / 3) % #SAMPLE_KINDS + 1
        local kind = SAMPLE_KINDS[i]
        local u = (t % 3) / 3
        return State({ kind = kind, count = 1, unit = "player", frac = 1 - u, left = 6 * (1 - u), hidden = false }, t)
    end,
    decorate = function(st, frame, geom)
        local now = GetTime()
        if st and st.cc and db.ccEffects ~= false then
            DrawKind(st.cc, frame, geom or {}, now, st.ccHidden)
        elseif frame.ccFx then
            for _, t in pairs(frame.ccFx.t) do t:Hide() end
            if frame.ccFx.scene then frame.ccFx.scene:Hide() end
            if frame.ccFx.shh then
                frame.ccFx.shh:SetText("")
                frame.ccFx.shh:Hide()
            end
        end
        Countdown(frame, st)
    end,
})
ns.ccRing = ccRing

-- /circ ccdebug: what the game says about you and your target right now.
ns.RegisterCommand({ "ccdebug" }, function()
    for _, f in ipairs({ ccRing and ccRing.frame }) do
        local sc = f and f.ccFx and f.ccFx.scene
        if sc and sc.fitted then
            print(string.format("|cff66ccffCirclet|r roots model %s, size %.2f, %s", tostring(sc.model), sc.fitted.r,
                sc:IsShown() and "showing" or "not showing"))
        end
    end
    local L = C_LossOfControl
    for _, unit in ipairs({ "player", "target" }) do
        local n = L and L.GetActiveLossOfControlDataCountByUnit and SafeCall(L.GetActiveLossOfControlDataCountByUnit, unit)
        local d = L and L.GetActiveLossOfControlDataByUnit and SafeCall(L.GetActiveLossOfControlDataByUnit, unit, 1)
        local function Show(v) if IsSecret(v) then return "hidden" end return tostring(v) end
        local fields = "-"
        if type(d) == "table" and not IsSecret(d) then
            fields = string.format("type %s, text %s, icon %s, left %s of %s", Show(d.locType), Show(d.displayText),
                Show(d.iconTexture), Show(d.timeRemaining), Show(d.duration))
        elseif d ~= nil then
            fields = "the whole entry is hidden"
        end
        ns.Print(string.format("%s: %s control(s); %s", unit, Show(n), fields))
    end
end, "what the game says about crowd control on you and your target (for bug reports)")

---------------------------------------------------------------------------
-- Registration (see Core/Registry.lua)
---------------------------------------------------------------------------
ns.RegisterRing({
    key = "cc",
    name = "Crowd control",
    order = 13.5,
    since = "1.6.0",
    ring = ccRing,
    iconBg = true,
    preview = function() ccRing.Preview(21) end,
    slash = { "cc", "control" },
    help = "preview the crowd control ring",
    toggle = { "Crowd control ring", "Stuns, silences, polymorphs, fears and roots on you or your target, with an effect for each." },
    defaults = {
        ccEnabled = true,
        ccWatch = "both", -- player / target / both (you first)
        ccEffects = true, -- the per-kind effects (stars, swirl, vines...)
        ccSize = 100,
        ccThickness = 10,
        ccOpacity = 100,
        ccX = 0,
        ccFromTop = 360,
        ccHold = 0.5,
        ccStyle = "smooth",
        ccBorder = 2,
    },
    page = {
        folder = "combat",
        order = 7,
        build = function(O)
            local Toggle, Select, Box, RingTab, MergeTop, TopRow, SizeBox =
                O.Toggle, O.Select, O.Box, O.RingTab, O.MergeTop, O.TopRow, O.SizeBox
            return RingTab(
                7,
                "Crowd control",
                "Crowd Control Ring",
                "Comes up while you or your target can't act: stunned, polymorphed or sapped, silenced, feared, rooted "
                    .. "or disarmed. It drains over the control's time, shows its spell and what it is, and puts an effect "
                    .. "round the ring for each kind: stars for a stun, a pink swirl for a polymorph, a muted badge for a "
                    .. "silence, shadowy wisps for a fear, braided, thorny vines for a root, a broken sword for a disarm. In combat the game "
                    .. "may hide which kind it is; then it shows \"Controlled\" with a red pulse and the game's own countdown.",
                MergeTop(
                    TopRow("cc", "crowd control ring", function() ccRing.Preview(21) end,
                        "Show each kind of control in turn. Also /circ cc."),
                    {
                        general = Box(2, "General", {
                            enabled = Toggle(1, "ccEnabled", "Show crowd control ring",
                                "Show the ring while you or your target are under crowd control."),
                            watch = Select(2, "ccWatch", "Watch",
                                { player = "You", target = "Your target", both = "Both" }, { "player", "target", "both" },
                                "Whose crowd control it shows. Both: yours while you're controlled, your target's otherwise."),
                            effects = Toggle(3, "ccEffects", "Effects for each kind",
                                "Stars, a swirl, vines... round the ring for the kind of control. Off: just its color."),
                        }),
                        size = SizeBox(4, "cc", "crowd control ring", "Offset from the center of the screen."),
                    }
                )
            )
        end,
    },
})
