-- Circlet: Nonsense: rings nobody asked for. All off until you turn them on.
local ADDON_NAME, ns = ...

local db, IsSecret, CreateLiveRing = ns.db, ns.IsSecret, ns.CreateLiveRing
local SafeCall, Clean, CleanNumber, Print = ns.SafeCall, ns.Clean, ns.CleanNumber, ns.Print

---------------------------------------------------------------------------
-- Shared
---------------------------------------------------------------------------
-- What they count is kept for the whole account (CircletDB.nonsenseStats, a "learned" table:
-- profiles and resets leave it alone): jumps, falls survived, dance time, gold on repairs.
local function Stats()
    CircletDB.nonsenseStats = CircletDB.nonsenseStats or {}
    return CircletDB.nonsenseStats
end

local function Sound(id)
    if db.nonsenseSounds and id then pcall(PlaySound, id, "SFX") end
end
local FANFARE = 888 -- the level-up sound
local SAD = 847 -- the quest-failed sound (as near to a sad trombone as the game has)

-- The rank a count has reached, and how far it is to the next: ranks = { { at, name }, ... }.
local function Rank(ranks, n)
    local i = 1
    while ranks[i + 1] and n >= ranks[i + 1][1] do i = i + 1 end
    local at, nextAt = ranks[i][1], ranks[i + 1] and ranks[i + 1][1]
    local frac = nextAt and (n - at) / (nextAt - at) or 1
    return i, ranks[i][2], math.max(0, math.min(1, frac))
end

local Color, Fresh = ns.RGB, ns.Fresh -- (shared colors; one state table per ring, refilled each frame)

local function Comma(n)
    local s = tostring(math.floor(n))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end

---------------------------------------------------------------------------
-- The Jump ring: every jump you make, for life. It levels up.
---------------------------------------------------------------------------
local JUMP_RANKS = {
    { 0, "Grounded" }, { 10, "Hopper" }, { 100, "Bunny" }, { 500, "Kangaroo Apprentice" },
    { 1000, "Spring-Loaded" }, { 2500, "Low-Gravity Enthusiast" }, { 5000, "Professional Hopper" },
    { 10000, "Moon Walker" }, { 25000, "Orbital" }, { 50000, "Has Left the Planet" },
}
local jumpAt, jumpRankAt = -math.huge, -math.huge

local function JumpState(n, rankUp)
    local i, name, frac = Rank(JUMP_RANKS, n)
    local st = Fresh("jump")
    st.title, st.value, st.label = "Jumps", Comma(n), rankUp and "Rank up!" or name
    st.frac, st.color, st.hold = frac, Color(0.55, 0.85, 1.0), 2
    st.labelColor, st.doneAt = rankUp and Color(1, 0.85, 0.2) or nil, rankUp and jumpRankAt or nil
    st.icon = "Interface\\Icons\\Ability_Rogue_Sprint"
    return st
end

local jumpRing = CreateLiveRing({
    key = "jump",
    read = function(now)
        if now - jumpAt > 0.1 then return nil end
        return JumpState(Stats().jumps or 0, now - jumpRankAt < 2)
    end,
    sample = function(t) return JumpState(480 + math.floor(t * 3) % 40, (t % 6) > 4.5) end,
})

-- A jump is the game's jump key while you're on your feet: not swimming up, not flying, not
-- pressing it again mid-air.
local function OnJump()
    if not db.jumpEnabled then return end
    if SafeCall(IsSwimming) or SafeCall(IsFlying) or SafeCall(IsFalling) then return end
    local s = Stats()
    local before = Rank(JUMP_RANKS, s.jumps or 0)
    s.jumps = (s.jumps or 0) + 1
    local now = GetTime()
    jumpAt = now
    local after, name = Rank(JUMP_RANKS, s.jumps)
    if after > before then
        jumpRankAt = now
        Sound(FANFARE)
        Print(string.format("Jump rank up: |cffffd100%s|r (%s jumps).", name, Comma(s.jumps)))
    end
end
if hooksecurefunc and type(JumpOrAscendStart) == "function" then hooksecurefunc("JumpOrAscendStart", OnJump) end

---------------------------------------------------------------------------
-- The Murloc ring: fills quietly while you swim. Then: fins. It never explains itself.
---------------------------------------------------------------------------
local SWIM_TO_FULL = 45 -- seconds of swimming
local swum, swimLast, mrglAt = 0, nil, -math.huge
local MRGL = { "Mrgllglglgl!", "Mrrrggk!", "Mglrmglmglmgl!", "Rwlrwlrwlrwl!" }
local mrglWord = MRGL[1]

local function MurlocState(frac, mrgl)
    local st = Fresh("murloc")
    st.title, st.value, st.label, st.frac = "???", "", mrgl and mrglWord or "", frac
    st.color, st.hold = mrgl and Color(0.35, 0.85, 0.55) or Color(0.25, 0.55, 0.65), mrgl and 3 or 0.5
    st.labelColor, st.doneAt = Color(0.45, 1, 0.6), mrgl and mrglAt or nil
    st.icon = "Interface\\Icons\\INV_Misc_Head_Murloc_01"
    return st
end

local murlocRing = CreateLiveRing({
    key = "murloc",
    read = function(now)
        if now - mrglAt < 3 then return MurlocState(1, true) end
        if not SafeCall(IsSwimming) then
            swimLast = nil
            return nil
        end
        if swimLast then swum = swum + (now - swimLast) end
        swimLast = now
        if swum >= SWIM_TO_FULL then
            swum = 0
            mrglAt = now
            mrglWord = MRGL[math.random(#MRGL)]
            return MurlocState(1, true)
        end
        return MurlocState(swum / SWIM_TO_FULL, false)
    end,
    sample = function(t)
        local c = t % 8
        if c > 6 then return MurlocState(1, true) end
        return MurlocState(c / 6, false)
    end,
    -- Fins: two flat green ovals tilted out from the sides while it mrgls.
    decorate = function(st, frame, geom)
        if not frame.fins then
            frame.fins = {}
            for i, side in ipairs({ -1, 1 }) do
                local f = frame:CreateTexture(nil, "BACKGROUND", nil, -2)
                f:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
                f.side = side
                frame.fins[i] = f
            end
        end
        local on = st and st.label ~= "" and st.label ~= nil
        for _, f in ipairs(frame.fins) do
            if on and geom then
                local r = geom.R or 40
                f:ClearAllPoints()
                f:SetPoint("CENTER", frame, "CENTER", f.side * r * 1.05, r * 0.15)
                f:SetSize(r * 0.45, r * 0.9)
                if f.SetRotation then f:SetRotation(f.side * -0.5) end
                f:SetVertexColor(0.3, 0.75, 0.5, 0.9)
                f:Show()
            else
                f:Hide()
            end
        end
    end,
})

---------------------------------------------------------------------------
-- Fall-Damage Anxiety: fills the longer you fall, going red near the lethal end.
---------------------------------------------------------------------------
local FALL_LETHAL = 4.2 -- seconds of falling that's usually the end of you
local fallStart, landedAt, landedLabel, landedColor, landedSecs = nil, -math.huge, nil, nil, nil

local function FallState(secs)
    local frac = math.min(1, secs / FALL_LETHAL)
    local color = frac < 0.35 and Color(0.4, 0.85, 0.4) or (frac < 0.7 and Color(1, 0.8, 0.2) or Color(1, 0.2, 0.15))
    local label = frac < 0.25 and "Falling..." or (frac < 0.5 and "This is fine" or (frac < 0.8 and "Uh oh" or "Brace!"))
    local st = Fresh("fall")
    st.title, st.value, st.label, st.frac, st.color = "Falling", string.format("%.1fs", secs), label, frac, color
    st.icon = "Interface\\Icons\\Spell_Magic_FeatherFall"
    return st
end

local fallRing = CreateLiveRing({
    key = "fall",
    watchEvery = 0.05,
    read = function(now)
        local falling = SafeCall(IsFalling) and not SafeCall(IsFlying) and not SafeCall(IsSwimming)
        if falling then
            fallStart = fallStart or now
            local secs = now - fallStart
            if secs >= 1 then return FallState(secs) end -- (only a real fall: a second or more)
            return nil
        end
        if fallStart then
            local secs = now - fallStart
            fallStart = nil
            if secs >= 1.2 then
                landedAt = now
                if SafeCall(UnitIsDeadOrGhost, "player") then
                    landedLabel, landedColor = "Splat.", Color(1, 0.2, 0.15)
                    Print("Fall-Damage Anxiety: should've had a parachute cloak.")
                else
                    local s = Stats()
                    s.courage = (s.courage or 0) + 1
                    landedLabel, landedColor = "+1 courage", Color(0.5, 1, 0.5)
                end
                landedSecs = secs
            end
        end
        if now - landedAt < 2.5 then
            local st = FallState(landedSecs or 0)
            st.label, st.labelColor, st.hold = landedLabel, landedColor, 0.5
            st.title = "Landed"
            return st
        end
    end,
    sample = function(t)
        local c = t % 6
        if c < 4.5 then return FallState(c) end
        local st = FallState(4.5)
        st.title, st.label, st.labelColor = "Landed", "+1 courage", Color(0.5, 1, 0.5)
        return st
    end,
})

---------------------------------------------------------------------------
-- Hearthstone Regret: shows up when you hearth, filling toward when the stone's ready again,
-- and plays a sad trombone if you hearthed out with a finished quest still in your log.
---------------------------------------------------------------------------
local HEARTH_SPELLS = { [8690] = true, [556] = true } -- Hearthstone, Astral Recall
local HEARTH_COOLDOWN = 3600
local regretAt, regretQuests = -math.huge, 0

-- Finished quests in your log (ready to turn in).
local function DoneQuests()
    local n = 0
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.IsComplete then
        for i = 1, (CleanNumber(SafeCall(C_QuestLog.GetNumQuestLogEntries)) or 0) do
            local info = SafeCall(C_QuestLog.GetInfo, i)
            if type(info) == "table" and not info.isHeader and info.questID
                and Clean(SafeCall(C_QuestLog.IsComplete, info.questID)) then
                n = n + 1
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        for i = 1, (CleanNumber(SafeCall(GetNumQuestLogEntries)) or 0) do
            local _, _, _, isHeader, _, isComplete = SafeCall(GetQuestLogTitle, i)
            if not isHeader and (isComplete == 1 or isComplete == true) then n = n + 1 end
        end
    end
    return n
end

local function RegretState(sinceHearth, quests)
    local frac = math.min(1, sinceHearth / HEARTH_COOLDOWN)
    local left = math.max(0, HEARTH_COOLDOWN - sinceHearth)
    local st = Fresh("regret")
    st.title, st.value = "Regret", string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60))
    st.label = quests > 0 and "wah wah wahhh" or "Regret loading..."
    st.labelColor = quests > 0 and Color(1, 0.45, 0.35) or nil
    st.frac, st.color, st.hold = frac, Color(0.55, 0.45, 0.85), 1
    st.icon = "Interface\\Icons\\INV_Misc_Rune_01"
    return st
end

local regretRing = CreateLiveRing({
    key = "regret",
    read = function(now)
        local since = now - regretAt
        if since > 8 then return nil end
        return RegretState(since, regretQuests)
    end,
    sample = function(t) return RegretState(1200 + t * 30, (t % 8) > 4 and 2 or 0) end,
})

ns.Listen({ "UNIT_SPELLCAST_SUCCEEDED" }, function(_, unit, _, spellID)
    if unit ~= "player" or not db.regretEnabled then return end
    spellID = CleanNumber(spellID)
    if not (spellID and HEARTH_SPELLS[spellID]) then return end
    regretAt = GetTime()
    regretQuests = DoneQuests()
    if regretQuests > 0 then
        Sound(SAD)
        Print(string.format("Hearthstone Regret: you had %d quest%s to turn in. Wah wah wahhh.",
            regretQuests, regretQuests == 1 and "" or "s"))
    end
end)

---------------------------------------------------------------------------
-- The /dance ring: there while you dance, ranking you up by lifetime dance time.
---------------------------------------------------------------------------
local DANCE_RANKS = {
    { 0, "Shuffling" }, { 30, "Toe-Tapping" }, { 120, "Grooving" }, { 300, "Busting Moves" },
    { 900, "Dance Floor Regular" }, { 3600, "Main Character" },
}
local dancing, danceLast, partnerAt = false, nil, -math.huge

local function DanceState(secs, partner)
    local _, name, frac = Rank(DANCE_RANKS, secs)
    local m = math.floor(secs / 60)
    local st = Fresh("dance")
    st.title = "Dancing"
    st.value = m > 0 and string.format("%dm %02ds", m, math.floor(secs % 60)) or string.format("%ds", math.floor(secs))
    st.label, st.labelColor = partner and "Dance partner!" or name, partner and Color(1, 0.6, 0.9) or nil
    st.frac, st.color, st.hold, st.doneAt = frac, Color(1, 0.4, 0.8), 1.5, partner and partnerAt or nil
    st.icon = "Interface\\Icons\\Spell_Holy_Rapture"
    return st
end

local danceRing = CreateLiveRing({
    key = "dance",
    read = function(now)
        if not dancing then
            danceLast = nil
            return nil
        end
        local s = Stats()
        if danceLast then s.dance = (s.dance or 0) + (now - danceLast) end
        danceLast = now
        return DanceState(s.dance or 0, now - partnerAt < 1.5)
    end,
    sample = function(t) return DanceState(100 + t, (t % 7) > 5.5) end,
})

local function StopDancing() dancing = false end
if hooksecurefunc and type(DoEmote) == "function" then
    hooksecurefunc("DoEmote", function(token)
        if not db.danceEnabled then return end
        dancing = type(token) == "string" and token:upper() == "DANCE"
    end)
end
ns.Listen({ "PLAYER_STARTED_MOVING", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD" }, StopDancing)
-- Someone dancing nearby (their emote in chat): the ring pulses along.
ns.Listen({ "CHAT_MSG_TEXT_EMOTE" }, function(_, msg, sender)
    if not dancing or type(msg) ~= "string" or IsSecret(msg) then return end
    local who = type(sender) == "string" and not IsSecret(sender) and sender or nil
    if who and Ambiguate then who = Ambiguate(who, "short") end
    if msg:lower():find("danc") and who ~= UnitName("player") then
        partnerAt = GetTime()
    end
end)

---------------------------------------------------------------------------
-- Gold Spent on Repairs: the lifetime total. The ring never fills: there's always more.
---------------------------------------------------------------------------
local repairAt, repairLastCost, repairLastMoney, atMerchant = -math.huge, nil, nil, false

local function Money(c)
    c = math.floor(c)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return string.format("%sg %ds", Comma(g), s) end
    if s > 0 then return string.format("%ds %dc", s, k) end
    return string.format("%dc", k)
end

local function RepairState(total)
    -- Creeps toward full and never gets there: halfway at 100 gold.
    local frac = 1 - 1 / (1 + total / 1000000)
    local st = Fresh("repair")
    st.title, st.value, st.label = "Repairs", Money(total), "Your wallet weeps"
    st.frac, st.color, st.hold = math.min(0.97, frac), Color(0.85, 0.7, 0.3), 1
    st.icon = "Interface\\Icons\\Trade_BlackSmithing"
    return st
end

local repairRing = CreateLiveRing({
    key = "repair",
    read = function(now)
        if now - repairAt > 6 then return nil end
        return RepairState(Stats().repairs or 0)
    end,
    sample = function(t) return RepairState(1234567 + t * 997) end,
})

-- A repair is money going down while the repair bill goes down too, at a merchant: covers
-- Repair All and repairing one item at a time.
local function ReadRepair()
    local cost = CleanNumber((SafeCall(GetRepairAllCost))) or 0
    local money = CleanNumber(SafeCall(GetMoney)) or 0
    return cost, money
end
ns.Listen({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "PLAYER_MONEY", "UPDATE_INVENTORY_DURABILITY" }, function(event)
    if event == "MERCHANT_SHOW" then
        atMerchant = true
        repairLastCost, repairLastMoney = ReadRepair()
        return
    elseif event == "MERCHANT_CLOSED" then
        atMerchant = false
        return
    end
    if not atMerchant or not repairLastCost then return end
    local cost, money = ReadRepair()
    if cost < repairLastCost and money < repairLastMoney and db.repairEnabled then
        local spent = math.min(repairLastMoney - money, repairLastCost - cost)
        if spent > 0 then
            local s = Stats()
            s.repairs = (s.repairs or 0) + spent
            repairAt = GetTime()
        end
    end
    repairLastCost, repairLastMoney = cost, money
end)

---------------------------------------------------------------------------
-- Registration (see Core/Registry.lua): each in the Nonsense folder, off by default.
---------------------------------------------------------------------------
local function Register(spec)
    local key = spec.key
    local defaults = {
        [key .. "Enabled"] = false,
        [key .. "Size"] = 90,
        [key .. "Thickness"] = 9,
        [key .. "Opacity"] = 100,
        [key .. "X"] = spec.x,
        [key .. "FromTop"] = spec.fromTop,
        [key .. "Hold"] = 1,
        [key .. "Style"] = "smooth",
        [key .. "Border"] = 2,
    }
    -- In combat (the kit's "Show in combat", UI/Options/Kit.lua): the ones that go off mid-fight
    -- (jumping, swimming, falling) keep counting but stay out of the way unless asked.
    if spec.combat == false then defaults[key .. "Combat"] = false end
    if spec.sounds then defaults.nonsenseSounds = true end
    ns.RegisterRing({
        key = key,
        name = spec.name,
        order = 40 + spec.order,
        since = "1.5.0",
        ring = spec.ring,
        -- What it shows can't happen in a fight (no hearthing, combat stops the dance, repairs are
        -- at a merchant): no "Show in combat" switch to puzzle over.
        alwaysInCombat = spec.combat == "never" or nil,
        preview = function() spec.ring.Preview(10) end,
        slash = spec.slash,
        help = "preview the " .. spec.name:lower() .. " ring",
        toggle = { spec.name .. " ring", spec.toggle },
        iconBg = true, -- the icon can be the ring's background (Core/Settings.lua, UI/Options/Kit.lua)
        defaults = defaults,
        page = {
            folder = "nonsense",
            order = spec.order,
            build = function(O)
                local Toggle, Box, RingTab, MergeTop, TopRow, SizeBox =
                    O.Toggle, O.Box, O.RingTab, O.MergeTop, O.TopRow, O.SizeBox
                local general = {
                    enabled = Toggle(1, key .. "Enabled", "Show " .. spec.name:lower() .. " ring", spec.toggle),
                }
                if spec.sounds then
                    general.sounds = Toggle(2, "nonsenseSounds", "Sounds",
                        "The fanfare and the sad trombone (shared by all the Nonsense rings).")
                end
                local tab = RingTab(spec.order, spec.name, spec.name .. " Ring", spec.intro,
                    MergeTop(
                        TopRow(key, spec.name:lower() .. " ring", function() spec.ring.Preview(10) end,
                            "Show a sample. Also /circ " .. spec.slash[1] .. "."),
                        {
                            general = Box(2, "General", general),
                            size = SizeBox(4, key, spec.name:lower() .. " ring", "Offset from the center of the screen."),
                        }
                    )
                )
                return tab
            end,
        },
    })
end

Register({
    key = "jump", name = "Jump", order = 1, ring = jumpRing, combat = false, x = 0, fromTop = 330, sounds = true,
    slash = { "jump", "boing" },
    toggle = "Counts every jump you make, forever, and ranks you up.",
    intro = "Every jump you make, counted for the whole account, forever. Pops up when you jump and ranks you up "
        .. "(Hopper, Bunny, Kangaroo Apprentice... Has Left the Planet), with a fanfare. It is completely useless.",
})
Register({
    key = "murloc", name = "Murloc", order = 2, ring = murlocRing, combat = false, x = -130, fromTop = 330,
    slash = { "murloc", "mrgl" },
    toggle = "Fills while you swim. Then something happens.",
    intro = "Quietly fills while you swim. When it's full, it grows fins and says something. It never explains itself.",
})
Register({
    key = "fall", name = "Fall-damage anxiety", order = 3, ring = fallRing, combat = false, x = 130, fromTop = 330,
    slash = { "fall", "splat" },
    toggle = "Fills while you fall, going red as it gets lethal.",
    intro = "Fills the longer you fall, from green through \"This is fine\" to a red \"Brace!\". Land and it awards "
        .. "you +1 courage. Don't, and it has advice.",
})
Register({
    key = "regret", name = "Hearthstone regret", order = 4, ring = regretRing, combat = "never", x = 0, fromTop = 450, sounds = true,
    slash = { "regret", "wahwah" },
    toggle = "Shows up when you hearth; sad trombone if you left a finished quest behind.",
    intro = "Shows up when you hearth, counting down to when the stone's ready again. Hearth out with a finished "
        .. "quest still in your log and it plays a sad trombone.",
})
Register({
    key = "dance", name = "Dance", order = 5, ring = danceRing, combat = "never", x = -130, fromTop = 450,
    slash = { "dance", "boogie" },
    toggle = "There while you /dance, ranking up your lifetime dance time.",
    intro = "Appears while you /dance and ranks up your lifetime dance time, from Shuffling to Main Character. Dance "
        .. "near someone else dancing and it notices.",
})
Register({
    key = "repair", name = "Gold on repairs", order = 6, ring = repairRing, combat = "never", x = 130, fromTop = 450,
    slash = { "repairs", "wallet" },
    toggle = "Everything you've ever spent on repairs. It never fills.",
    intro = "Everything you've ever paid to have your armor fixed, shown after each repair. The ring creeps toward "
        .. "full and never gets there: there's always more. Your armor thanks you. Your wallet does not.",
})

ns.nonsenseRings = { jump = jumpRing, murloc = murlocRing, fall = fallRing, regret = regretRing,
                     dance = danceRing, repair = repairRing }
