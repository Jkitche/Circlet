-- Circlet: Kill streak ring: kills in a row, with the time left to land the next one.
local _, ns = ...

local db, SafeCall, Clean, IsSecret, Fresh = ns.db, ns.SafeCall, ns.Clean, ns.IsSecret, ns.Fresh

---------------------------------------------------------------------------
-- Kill streak ring
---------------------------------------------------------------------------
-- Every kill adds one to the combo and refills the ring, which drains over streakWindow
-- seconds; run out (or die) and the streak is over. With streakPause it only drains out of
-- combat, so a long fight doesn't cost you the streak.
--
-- Kills come from PARTY_KILL (attacker, target): your group's killing blows. In places where
-- the game hides who did it (dungeons), a kill can't be told to be yours, so in a group
-- everyone's count there.
local CRITTER = 8 -- creature type id
local POP_TIME, SPARK_TIME, SPARKS = 0.35, 0.8, 14
local GOLD = { r = 1, g = 0.82, b = 0 }
local GREY = { r = 0.7, g = 0.7, b = 0.7 }

-- A streak's names, and its color as it heats up.
local TIERS = {
    { at = 1, name = "Combo", color = { r = 1.00, g = 0.90, b = 0.55 } },
    { at = 2, name = "Double Kill", color = { r = 1.00, g = 0.82, b = 0.25 } },
    { at = 3, name = "Triple Kill", color = { r = 1.00, g = 0.66, b = 0.15 } },
    { at = 5, name = "Killing Spree", color = { r = 1.00, g = 0.46, b = 0.10 } },
    { at = 8, name = "Rampage", color = { r = 1.00, g = 0.26, b = 0.12 } },
    { at = 12, name = "Dominating", color = { r = 0.95, g = 0.12, b = 0.30 } },
    { at = 18, name = "Unstoppable", color = { r = 0.90, g = 0.20, b = 0.75 } },
    { at = 25, name = "Massacre", color = { r = 0.62, g = 0.32, b = 1.00 } },
    { at = 40, name = "Legendary", color = { r = 0.30, g = 0.70, b = 1.00 } },
    { at = 60, name = "Godlike", color = { r = 0.75, g = 0.97, b = 1.00 } },
}

local function TierOf(n)
    local t = 1
    for i = 2, #TIERS do
        if n >= TIERS[i].at then t = i end
    end
    return t
end

---------------------------------------------------------------- the record
local function CharKey()
    local name, realm = Clean(UnitName("player")), GetRealmName and GetRealmName() or ""
    return name and (name .. "-" .. (realm or "")) or nil
end

local function Best()
    local key = CharKey()
    return key and db.streakBest and db.streakBest[key] or nil
end

---------------------------------------------------------------- the streak
-- count kills, `left` seconds as of `at`; killAt / tierAt: the last kill, and the last one
-- that earned a new name; toBeat: your record as it began; newBest: it's past that.
local run = { count = 0, left = 0, at = 0 }
local over -- the last streak, for a moment after it ends: { count, at, newBest }
local fighting = false

local function Window() return math.max(1, tonumber(db.streakWindow) or 20) end

local function End(now)
    if run.count >= (tonumber(db.streakMin) or 2) then
        over = { count = run.count, at = now, newBest = run.newBest }
    end
    run.count, run.left, run.newBest, run.killAt, run.tierAt = 0, 0, nil, nil, nil
end

-- Brings the time left up to now.
local function Tick(now)
    if run.count > 0 then
        if not (fighting and db.streakPause) then run.left = run.left - (now - run.at) end
        if run.left <= 0 then End(now) end
    end
    run.at = now
end

local function AddKill()
    local now = GetTime()
    Tick(now)
    over = nil
    local tier = TierOf(run.count)
    if run.count == 0 then run.toBeat = Best() end
    run.count, run.left, run.killAt = run.count + 1, Window(), now
    if run.count > 1 and TierOf(run.count) > tier then
        run.tierAt = now
        if db.streakEnabled and db.streakSound and PlaySound then
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST) or 31578, "SFX")
        end
    end
    local key, best = CharKey(), Best()
    if key and run.count > (best or 0) then
        db.streakBest[key] = run.count
        -- (Not news while there was no record to beat.)
        run.newBest = run.toBeat ~= nil and run.toBeat >= 2
    end
end

-- Was it you (or your pet)? On your own it always was.
local function IsMine(attacker)
    if db.streakWho == "group" or IsSecret(attacker) then return true end
    if not (IsInGroup and Clean(SafeCall(IsInGroup))) then return true end
    return attacker == Clean(SafeCall(UnitGUID, "player")) or attacker == Clean(SafeCall(UnitGUID, "pet"))
end

-- A critter, as far as the game will say (it has to be a unit you can see: your target, a nameplate).
local function IsCritter(guid)
    if guid == nil or not UnitTokenFromGUID then return false end
    local unit = Clean(SafeCall(UnitTokenFromGUID, guid))
    if not unit then return false end
    local name, id = SafeCall(UnitCreatureType, unit)
    return Clean(id) == CRITTER or Clean(name) == "Critter"
end

ns.Listen({ "PARTY_KILL" }, function(_, attacker, target)
    if not IsMine(attacker) then return end
    if not db.streakCritters and IsCritter(target) then return end
    AddKill()
end)
ns.Listen({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }, function(event)
    Tick(GetTime()) -- (by the old state, up to now)
    if event == "PLAYER_ENTERING_WORLD" then
        fighting = Clean(SafeCall(UnitAffectingCombat, "player")) and true or false
    else
        fighting = event == "PLAYER_REGEN_DISABLED"
    end
end)
ns.Listen({ "PLAYER_DEAD" }, function()
    local now = GetTime()
    Tick(now)
    if run.count > 0 then End(now) end
end)

---------------------------------------------------------------- drawing
local function State(id, count, frac, best)
    local st = Fresh(id) -- (refilled each frame: see ns.Fresh)
    local tier = TIERS[TierOf(count)]
    st.title, st.value, st.frac = tier.name, "x" .. count, math.max(0, math.min(1, frac))
    st.color = db.streakColorMode == "fixed" and db.streakColors.fill or tier.color
    if best then st.label = "best " .. best end
    return st
end

local function MarkBest(st) st.label, st.labelColor = "New best!", GOLD end

-- Almost out: the ring pulses toward white.
local function Hurry(st, left)
    if left > math.min(4, Window() * 0.3) then return end
    local c, p = st.color, 0.3 + 0.3 * math.sin(GetTime() * 4 * math.pi)
    local pc = Fresh("streak:pulse")
    pc.r, pc.g, pc.b = c.r + (1 - c.r) * p, c.g + (1 - c.g) * p, c.b + (1 - c.b) * p
    st.color = pc
end

local function Read(now)
    Tick(now)
    if run.count > 0 then
        if run.count < (tonumber(db.streakMin) or 2) then return nil end
        local st = State("streak", run.count, run.left / Window(), Best())
        if run.newBest then MarkBest(st) end
        st.killAt, st.tierAt = run.killAt, run.tierAt
        if not (fighting and db.streakPause) then Hurry(st, run.left) end
        return st
    end
    if over and now - over.at < (tonumber(db.streakHold) or 4) then
        local st = State("streak", over.count, 0, Best())
        st.title = "Streak over"
        if over.newBest then
            MarkBest(st)
        else
            st.labelColor = GREY
        end
        return st
    end
end

-- Previews: a kill every 0.8 s, up through the names, then the time runs out.
local KILLS, EVERY = 13, 0.8
local function Sample(t)
    t = t % (KILLS * EVERY + 5)
    local now, n = GetTime(), math.min(KILLS, math.floor(t / EVERY) + 1)
    local since = t - (n - 1) * EVERY
    if since > 4 then
        local st = State("streak:sample", n, 0, 10)
        st.title = "Streak over"
        MarkBest(st)
        return st
    end
    local st = State("streak:sample", n, 1 - since / 4, 10)
    if n > 10 then MarkBest(st) end
    st.killAt = now - since
    if n > 1 and TierOf(n) > TierOf(n - 1) then st.tierAt = st.killAt end
    return st
end

local function Smooth(x) return 1 - (1 - x) ^ 2 end

-- A new name: sparks fly off the ring, each a little different.
local function DrawSparks(frame, geom, st, now)
    local age = st and db.streakFx and st.tierAt and now - st.tierAt
    local fx = frame.streakFx
    if not age or age < 0 or age >= SPARK_TIME then
        if fx and fx.on then
            fx.on = nil
            for _, s in ipairs(fx) do
                s:Hide()
            end
        end
        return
    end
    if not fx then
        fx = {}
        for i = 1, SPARKS do
            local s = frame:CreateTexture(nil, "OVERLAY", nil, 6)
            s:SetTexture("Interface\\Cooldown\\star4")
            s:SetBlendMode("ADD")
            fx[i] = s
        end
        frame.streakFx = fx
    end
    if not fx.on or fx.at ~= st.tierAt then
        for _, s in ipairs(fx) do
            s.turn, s.reach, s.scale = (math.random() - 0.5) * 0.3, 0.6 + math.random() * 0.8, 0.7 + math.random() * 0.6
        end
    end
    fx.on, fx.at = true, st.tierAt
    local t, c = age / SPARK_TIME, st.color
    for i, s in ipairs(fx) do
        local a = 2 * math.pi * i / SPARKS + s.turn
        local d = geom.R + geom.R * 0.45 * s.reach * Smooth(t)
        local size = geom.R * 0.4 * s.scale * (1 - 0.6 * t)
        s:ClearAllPoints()
        s:SetPoint("CENTER", frame, "CENTER", math.sin(a) * d, math.cos(a) * d)
        s:SetSize(size, size)
        s:SetVertexColor(c.r + (1 - c.r) * 0.3, c.g + (1 - c.g) * 0.3, c.b + (1 - c.b) * 0.3)
        s:SetAlpha(1 - t)
        s:Show()
    end
end

local streakRing = ns.CreateLiveRing({
    key = "streak",
    valueScale = 0.34,
    textRoles = {
        { id = "Title", name = "Streak name", desc = "The line above the count: Double Kill, Rampage..." },
        { id = "Value", name = "Count", desc = "How many kills in a row." },
        { id = "Label", name = "Bottom line", desc = "Your best streak." },
    },
    read = Read,
    sample = Sample,
    decorate = function(st, frame, geom)
        local now = GetTime()
        DrawSparks(frame, geom, st, now)
        -- The count jumps with every kill.
        if frame.value.SetTextScale then
            local age = st and db.streakFx and st.killAt and now - st.killAt
            local scale = 1
            if age and age >= 0 and age < POP_TIME then scale = 1 + 0.4 * (1 - age / POP_TIME) ^ 2 end
            if frame.popScale ~= scale then
                frame.popScale = scale
                frame.value:SetTextScale(scale)
            end
        end
    end,
})
ns.streakRing = streakRing

local function Preview() streakRing.Preview(KILLS * EVERY + 5) end

local function ClearBest()
    local key = CharKey()
    if key and db.streakBest then db.streakBest[key] = nil end
    run.newBest, run.toBeat = nil, nil
    if over then over.newBest = nil end
    ns.RefreshOptions()
    ns.Print("Best kill streak cleared.")
end
ns.RegisterCommand({ "streakclear", "streakreset" }, ClearBest, "clear this character's best kill streak")

---------------------------------------------------------------------------
-- Registration (see Core/Registry.lua)
---------------------------------------------------------------------------
ns.RegisterRing({
    key = "streak",
    name = "Kill streak",
    order = 13.8,
    since = "1.6.0",
    alwaysInCombat = true,
    ring = streakRing,
    preview = Preview,
    slash = { "streak", "combo" },
    help = "preview the kill streak ring",
    toggle = { "Kill streak ring", "Kills in a row, with the time left to land the next one before the streak ends." },
    defaults = {
        streakEnabled = true,
        streakWindow = 20, -- seconds to land the next kill
        streakPause = true, -- the time only runs out of combat
        streakMin = 2, -- kills before the ring shows
        streakWho = "mine", -- mine / group
        streakCritters = false,
        streakFx = true, -- the count jumps, sparks on a new name
        streakSound = false,
        streakColorMode = "heat", -- heat / fixed
        streakColors = { fill = { r = 1.00, g = 0.46, b = 0.10 } },
        streakBest = {}, -- per character: the longest streak
        streakSize = 110,
        streakThickness = 11,
        streakOpacity = 100,
        streakX = 510,
        streakFromTop = 385,
        streakHold = 4,
        streakStyle = "smooth",
        streakBorder = 2,
    },
    page = {
        folder = "combat",
        order = 9,
        build = function(O)
            local Toggle, Range, Select, Color, Execute, Box = O.Toggle, O.Range, O.Select, O.Color, O.Execute, O.Box
            local clear = Execute(
                2,
                "Clear record",
                ClearBest,
                "Forget this character's best streak and start over. Also /circ streakclear."
            )
            clear.confirm, clear.confirmText = true, "Clear this character's best kill streak?"
            clear.disabled = function() return Best() == nil end
            return O.RingTab(
                9,
                "Kill streak",
                "Kill Streak Ring",
                "Each kill adds to your combo and refills the ring. Land the next one before it drains, or the streak "
                    .. "is over; dying ends it too. Longer streaks earn new names and hotter colors.",
                O.MergeTop(
                    O.TopRow("streak", "kill streak ring", Preview, "Show a sample streak. Also /circ streak."),
                    {
                        general = Box(2, "General", {
                            enabled = Toggle(1, "streakEnabled", "Show kill streak ring", "Show the ring while you're on a streak."),
                            pause = Toggle(
                                2,
                                "streakPause",
                                "Pause in combat",
                                "The time only runs between fights, so a tough enemy doesn't cost you the streak. "
                                    .. "Turn it off for a harder race against the clock."
                            ),
                            window = Range(
                                3,
                                "streakWindow",
                                "Time for the next kill (seconds)",
                                3,
                                120,
                                1,
                                "How long the ring takes to drain after a kill."
                            ),
                            min = Range(4, "streakMin", "Show from", 1, 10, 1, "How many kills in a row before the ring shows."),
                            who = Select(
                                5,
                                "streakWho",
                                "Count",
                                { mine = "Your killing blows", group = "Your group's kills" },
                                { "mine", "group" },
                                "Whose kills count when you're in a group (your pet's are yours). Where the game hides who "
                                    .. "landed the blow, as in dungeons, the whole group's count either way."
                            ),
                            critters = Toggle(6, "streakCritters", "Count critters", "Rabbits are kills too."),
                        }),
                        record = Box(3, "Record", {
                            now = {
                                type = "description",
                                order = 1,
                                width = "full",
                                fontSize = "medium",
                                name = function()
                                    local best = Best()
                                    if not best then return "No streak recorded on this character yet." end
                                    return string.format("Best on this character: |cffffd100%d in a row|r.", best)
                                end,
                            },
                            clear = clear,
                        }),
                        effects = Box(4, "Effects", {
                            fx = Toggle(
                                1,
                                "streakFx",
                                "Animations",
                                "The count jumps with every kill, and sparks fly when the streak earns a new name."
                            ),
                            sound = Toggle(2, "streakSound", "Sound on a new name", "Play a sound when the streak earns a new name."),
                        }),
                        colors = Box(5, "Colors", {
                            mode = Select(
                                1,
                                "streakColorMode",
                                "Ring color",
                                { heat = "Heats up", fixed = "One color" },
                                { "heat", "fixed" },
                                "Heats up: gold, orange, red, purple and on as the streak grows."
                            ),
                            fill = Color(2, "streakColors", "fill", "Color", "The ring's color.", {
                                hidden = function() return db.streakColorMode ~= "fixed" end,
                            }),
                        }),
                        size = O.SizeBox(6, "streak", "Kill streak ring", "Offset from the center of the screen."),
                    }
                )
            )
        end,
    },
})
