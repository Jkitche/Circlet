-- Circlet: Health ring effects: drawing them each frame, and the events that start them.
local _, ns = ...

local db, Clean = ns.db, ns.Clean
local FX = ns.HealthFx
local ON = FX.ON
local On = FX.On
local hits = FX.hits
local Mark = FX.Mark
local Pieces = FX.Pieces
local DrawCombo = FX.DrawCombo
local DrawMark = FX.DrawMark
local DrawAggro = FX.DrawAggro
local DrawExecute = FX.DrawExecute
local DrawLowHealth = FX.DrawLowHealth
local DrawDeath = FX.DrawDeath
local DrawFlare = FX.DrawFlare
local DrawHeal = FX.DrawHeal
local Restore = FX.Restore
local DrawJolt = FX.DrawJolt
local DrawAvoid = FX.DrawAvoid
local DrawFall = FX.DrawFall
local DrawFirstAid = FX.DrawFirstAid
local DrawEnergyTick = FX.DrawEnergyTick
local DrawRage = FX.DrawRage
local DrawRageFire = FX.DrawRageFire
local DrawShield = FX.DrawShield
local DrawFullMana = FX.DrawFullMana
local DrawSkin = FX.DrawSkin
local DrawQuest = FX.DrawQuest
local DrawRange = FX.DrawRange
local DrawLoot = FX.DrawLoot
local DrawStance = FX.DrawStance
local DrawFaction = FX.DrawFaction
local DrawThreat = FX.DrawThreat
local DrawCC = FX.DrawCC
local DrawCure = FX.DrawCure
local HideCure = FX.HideCure
local DrawDurability = FX.DrawDurability
local DrawLowMana = FX.DrawLowMana
local DrawLeader = FX.DrawLeader
local DrawPvP = FX.DrawPvP
local DrawPending = FX.DrawPending
local DrawRole = FX.DrawRole

local NONE = {}

---------------------------------------------------------------------------
-- Each frame
---------------------------------------------------------------------------
function ns.DrawVitalsFx(key, v, st, frame, geom, d, now)
    local fx = Pieces(v, frame)
    for _, t in pairs(fx.t) do
        t.used = false
    end
    for _, f in pairs(fx.frames) do
        f.used = false
    end
    for _, fs in pairs(fx.texts or NONE) do
        fs.used = false
    end
    fx.root:Show()
    fx.summoned = nil
    if On(key, "Death") then DrawDeath(key, fx, st, frame, geom, d, now) end
    if not st.dead then
        if On(key, "Combo") then DrawCombo(key, fx, st, frame, geom, d, now) end
        if On(key, "Aggro") then DrawAggro(key, fx, st, frame, geom, d, now) end
        if On(key, "Execute") then DrawExecute(key, fx, st, frame, geom, d, now) end
        if On(key, "LowHealth") then DrawLowHealth(key, fx, st, frame, geom, d, now) end
        if On(key, "Heal") then DrawHeal(key, fx, st, frame, geom, d, now) end
        if On(key, "Avoid") then DrawAvoid(key, fx, st, frame, geom, d, now) end
        if On(key, "Fall") then DrawFall(key, fx, st, frame, geom, d, now) end
        if On(key, "FirstAid") then DrawFirstAid(key, fx, st, frame, geom, d, now) end
        if On(key, "RageFire") then DrawRageFire(key, fx, st, frame, geom, d, now) end
        if On(key, "Shield") then DrawShield(key, fx, st, frame, geom, d, now) end
        if On(key, "Threat") then DrawThreat(key, fx, st, frame, geom, d, now) end
        if On(key, "CC") then DrawCC(key, fx, st, frame, geom, d, now) end
        if v.g2 and v.g2.R and st.power then
            if On(key, "EnergyTick") then DrawEnergyTick(key, fx, st, frame, v.g2, now) end
            if On(key, "Rage") then DrawRage(key, fx, st, frame, v.g2, now) end
            if On(key, "FullMana") then DrawFullMana(key, fx, st, frame, v.g2, now) end
            if On(key, "LowMana") then DrawLowMana(key, fx, st, frame, v.g2, now) end
        end
    end
    if On(key, "Cure") then
        DrawCure(key, fx, st, frame, geom, d, now)
    else
        HideCure(fx)
    end
    if On(key, "Durability") then DrawDurability(key, fx, st, frame, geom, d, now) end
    if On(key, "Leader") then DrawLeader(key, fx, st, frame, geom, d, now) end
    if On(key, "PvP") then DrawPvP(key, fx, st, frame, geom, d, now) end
    if On(key, "Pending") then DrawPending(key, fx, st, frame, geom, d, now) end
    if On(key, "Mark") then DrawMark(key, fx, st, frame, geom, d) end
    if On(key, "Role") then DrawRole(key, fx, st, frame, geom, d) end
    if On(key, "Range") and not fx.summoned then
        DrawRange(key, fx, st, frame, geom, d, now)
    elseif ns.SetRingDim then
        ns.SetRingDim(key, 1)
    end
    if On(key, "Loot") then DrawLoot(key, fx, st, frame, geom, d, now) end
    if On(key, "Stance") then DrawStance(key, fx, st, frame, geom, d, now) end
    if On(key, "Faction") then DrawFaction(key, fx, st, frame, geom, d, now) end
    if On(key, "Skin") then DrawSkin(key, fx, st, frame, geom, d, now) end
    fx.questTextUsed = false
    if On(key, "Quest") then DrawQuest(key, fx, st, frame, geom, d, now) end
    if fx.questText and not fx.questTextUsed then fx.questText:Hide() end
    for _, fs in pairs(fx.texts or NONE) do
        if not fs.used then fs:Hide() end
    end
    if On(key, "Flare") then DrawFlare(key, fx, st, frame, geom, d, now) end
    DrawJolt(key, fx, st, frame, geom, now) -- always called: it puts the ring back after a jolt
    -- Anything not drawn this frame goes.
    for name, t in pairs(fx.t) do
        if not t.used then t:Hide() end
    end
    for _, f in pairs(fx.frames) do
        local any = false
        for _, t in pairs(fx.t) do
            if t.used and t:GetParent() == f then
                any = true
                break
            end
        end
        if not any then f:Hide() end
    end
end

function ns.HideVitalsFx(v, frame)
    local fx = v.fx
    if not fx then return end
    fx.root:Hide()
    -- The halos live under the ring (on the ring frame or frames of their own), not on fx.root.
    for _, t in pairs(fx.t) do
        if t:GetParent() ~= fx.root then t:Hide() end
    end
    HideCure(fx)
    Restore(fx, frame)
end

-- Jolt only when the setting is on (DrawJolt runs regardless, to undo one).
local function JoltOn(key) return ON.Jolt[key] and db[key .. "FxJolt"] end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local UNIT_KEY = {
    player = "playerHp",
    target = "targetHp",
    party1 = "party1",
    party2 = "party2",
    party3 = "party3",
    party4 = "party4",
}

-- Fall damage. The game doesn't say a hit was from falling, so: watch for a fall (IsFalling,
-- not flying or swimming) of FALL_MIN seconds or more, and a wound on you within a moment of
-- landing is the ground. (The wound can come a frame before or after IsFalling clears.)
local FALL_MIN = 0.4
local fallStart, landedAt, woundAt, fallFired = nil, -math.huge, -math.huge, true
local function Splat(secs)
    fallFired = true
    FX.fallSecs = secs
    if On("playerHp", "Fall") then
        Mark("playerHp", "fall")
        if JoltOn("playerHp") then Mark("playerHp", "jolt") end
    end
end
local fallWatch = CreateFrame("Frame")
fallWatch:SetScript("OnUpdate", function()
    local SafeCall = ns.SafeCall
    local falling = Clean(SafeCall(IsFalling)) and not Clean(SafeCall(IsFlying)) and not Clean(SafeCall(IsSwimming))
    local now = GetTime()
    if falling then
        fallStart = fallStart or now
    elseif fallStart then
        local secs = now - fallStart
        fallStart = nil
        if secs >= FALL_MIN then
            landedAt, fallFired, FX.fallSecs = now, false, secs
            if now - woundAt < 0.3 then Splat(secs) end -- the wound came first
        end
    end
end)

local function MarkHit(key, action, flag)
    if action == "HEAL" then
        Mark(key, "heal")
    elseif action == "WOUND" and (flag == "CRITICAL" or flag == "CRUSHING") then
        if JoltOn(key) then Mark(key, "jolt") end
    elseif action == "BLOCK" then
        Mark(key, "block")
    elseif action == "DODGE" then
        Mark(key, "dodge")
    elseif action == "PARRY" then
        Mark(key, "parry")
    end
end
ns.Listen({ "UNIT_COMBAT" }, function(_, unit, action, flag)
    local key = UNIT_KEY[unit]
    if not key then return end
    action, flag = Clean(action), Clean(flag)
    if unit == "player" and action == "WOUND" then
        local now = GetTime()
        woundAt = now
        if not fallFired and now - landedAt < 0.6 then Splat(FX.fallSecs) end
    end
    MarkHit(key, action, flag)
    if unit == "player" and db.partyShowSelf then MarkHit("party0", action, flag) end -- (your party ring)
end)

ns.Listen({ "PLAYER_REGEN_DISABLED" }, function() Mark("playerHp", "flare") end)

ns.Listen({ "UNIT_SPELLCAST_SUCCEEDED:player" }, function() FX.lastCastAt = GetTime() end)
ns.Listen({ "UNIT_POWER_FREQUENT:player" }, function(_, _, token)
    token = Clean(token)
    local now = GetTime()
    local yours = now - FX.lastCastAt < 0.2 -- spent (or gained) by a cast of yours
    if token == "ENERGY" and not yours then FX.tickAt = now end
    if token == "RAGE" and not yours and On("playerHp", "Rage") then ns.VitalsFxRage() end
end)

ns.VitalsFxState = function() return hits, FX.tickAt end -- tests

-- First Aid: a bandage is a channel named First Aid (every bandage's spell is).
local FIRST_AID_ID = 746 -- Linen Bandage's First Aid
local aidName
local function IsFirstAid(name, spellID)
    if type(spellID) == "number" and not ns.IsSecret(spellID) and spellID == FIRST_AID_ID then return true end
    aidName = aidName or (ns.SpellName and ns.SpellName(FIRST_AID_ID)) or "First Aid"
    return type(name) == "string" and not ns.IsSecret(name) and (name == aidName or name == "First Aid")
end
ns.Listen({ "UNIT_SPELLCAST_CHANNEL_START:player", "UNIT_SPELLCAST_CHANNEL_STOP:player" }, function(event, _, _, spellID)
    local now = GetTime()
    if event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        local b = FX.bandage
        if b and not b.stopAt then b.stopAt, b.early = now, now < b.finish - 0.3 end
        return
    end
    local name, _, _, startMS, endMS = ns.SafeCall(UnitChannelInfo, "player")
    if not IsFirstAid(name, spellID) then return end
    local start, finish = now, now + 8 -- bandages run eight seconds
    startMS, endMS = Clean(startMS), Clean(endMS)
    if type(startMS) == "number" and type(endMS) == "number" and endMS > startMS then
        start, finish = startMS / 1000, endMS / 1000
    end
    FX.bandage = { start = start, finish = finish }
end)

-- Options' preview: your ring, bandaging for eight seconds.
ns.PreviewFirstAidFx = function()
    if ns.PreviewPlayerHpRing then ns.PreviewPlayerHpRing() end
    local now = GetTime()
    FX.bandage = { start = now, finish = now + 8, preview = true }
    C_Timer.After(8, function()
        local b = FX.bandage
        if b and b.preview and not b.stopAt then b.stopAt = GetTime() end
    end)
end

-- Options' preview: your ring, landing a three-second fall.
ns.PreviewFallFx = function()
    if ns.PreviewPlayerHpRing then ns.PreviewPlayerHpRing() end
    FX.fallSecs = 3
    Mark("playerHp", "fall")
    if JoltOn("playerHp") then Mark("playerHp", "jolt") end
end
