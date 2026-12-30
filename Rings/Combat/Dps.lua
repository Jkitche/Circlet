-- Circlet: DPS ring: your damage per second this fight, against its peak, your record, or a set amount per lap.
local _, ns = ...

local db, SafeCall, Clean, CleanNumber, IsSecret, Fresh =
    ns.db, ns.SafeCall, ns.Clean, ns.CleanNumber, ns.IsSecret, ns.Fresh
local H = ns.HealthRings

---------------------------------------------------------------------------
-- DPS ring
---------------------------------------------------------------------------
-- The numbers are the game's own damage meter's (C_DamageMeter: your entry in the current
-- fight; amountPerSecond is the fight's average so far). In combat they're hidden from addons:
-- they can be handed to a status bar or a text, never compared or divided. So the ring is
-- the eased band of the health rings (Rings/Health/Bands.lua), whose bars take a hidden value
-- AND a hidden range, and the game does all the arithmetic:
--
--   * the bigger of two hidden numbers (the peak): a status bar never goes under its minimum,
--     so one that runs from `a` up, given `b`, hands back whichever is bigger (Bigger, below).
--   * laps (Fixed): one band per lap over the last, lap k running from (k - 1) to k times the
--     set amount: each stays empty until the one under it is full.
--   * the dots that count finished laps: tiny bars that go from empty to full in one step.
--
-- dpsMode: "live"   the ring's full mark is the most this fight has reached
--          "total"  it's your record (dpsBest, per character), or more if you're past it
--          "fixed"  it's dpsFixedMax, and the ring goes round again for every one of those
-- The record is the final number of a fight, read once it's over and readable.
local POLL = 0.3 -- seconds between reads of the meter
local SETTLE = 3 -- the peak isn't kept for the first seconds: one opening hit is a huge "per second"
local HUGE = 1e9
local MAX_LAPS = 10
local GOLD = { r = 1, g = 0.82, b = 0 }

---------------------------------------------------------------- hidden numbers
local function Known(v) return type(v) == "number" and not IsSecret(v) end

-- Does a bar given less than its minimum hand back the minimum? (Tried once, on plain numbers.)
local clamps
local function Clamps()
    if clamps == nil then
        local ok, v = pcall(function()
            local b = CreateFrame("StatusBar")
            b:SetMinMaxValues(5, 10)
            b:SetValue(3)
            return b:GetValue()
        end)
        clamps = ok and CleanNumber(v) == 5
    end
    return clamps
end

-- The bigger of two numbers, either of them maybe hidden; nil if this client can't tell.
local scratch
local function Bigger(a, b)
    if Known(a) and Known(b) then return math.max(a, b) end
    if not Clamps() then return nil end
    scratch = scratch or CreateFrame("StatusBar")
    local ok, v = pcall(function()
        scratch:SetMinMaxValues(a, HUGE)
        scratch:SetValue(b)
        return scratch:GetValue()
    end)
    if ok then return v end
end

-- Writes a number, maybe hidden, on a font string, after a prefix: "/ 123".
local function Write(fs, v, prefix)
    if Known(v) then
        fs:SetText((prefix or "") .. (BreakUpLargeNumbers and BreakUpLargeNumbers(math.floor(v + 0.5)) or math.floor(v + 0.5)))
        return
    end
    local ok = pcall(function()
        local S = C_StringUtil
        local text = S.RoundToNearestString(v)
        fs:SetText(prefix and S.WrapString(text, prefix) or text)
    end)
    if not ok then ok = pcall(function() fs:SetText(string.format((prefix or "") .. "%.0f", v)) end) end
    if not ok then fs:SetText("") end
end

---------------------------------------------------------------- the record
local function CharKey()
    local name, realm = Clean(UnitName("player")), GetRealmName and GetRealmName() or ""
    return name and (name .. "-" .. (realm or "")) or nil
end

local function Best()
    local key = CharKey()
    local b = key and db.dpsBest and db.dpsBest[key]
    return b and b.dps or nil, b
end

---------------------------------------------------------------- the fight
-- v: your DPS; peak: the most this fight; serial goes up with every read; newBest: this
-- fight set the record. (The last fight stays until the next one starts.)
local fight = { v = 0, peak = nil, serial = 0, on = false, heard = false, at = 0, id = 0, untilAt = 0 }

local function MeterEnum(kind, name, default)
    local e = Enum and Enum[kind]
    return e and e[name] or default
end

-- Your entry in the current fight, or nil.
local function Mine()
    local M = C_DamageMeter
    if not M then return nil end
    local s = SafeCall(
        M.GetCombatSessionFromType,
        MeterEnum("DamageMeterSessionType", "Current", 1),
        MeterEnum("DamageMeterType", "DamageDone", 0)
    )
    local list = type(s) == "table" and s.combatSources
    if type(list) ~= "table" then return nil end
    for i = 1, #list do
        local src = list[i]
        if type(src) == "table" and Clean(src.isLocalPlayer) == true then return src end
    end
end

local function Read(now)
    fight.readAt = now
    if not fight.heard then return end -- still the last fight's numbers
    local src = Mine()
    local v = src and src.amountPerSecond
    if type(v) ~= "number" then return end
    fight.v, fight.serial = v, fight.serial + 1
    if fight.peak == nil or (fight.on and now - fight.at < SETTLE) then
        fight.peak = v
    else
        fight.peak = Bigger(fight.peak, v)
    end
end

-- The fight's final number, once: the record, if it's one.
local function Settle()
    local final, long = fight.final, fight.long
    fight.final = nil
    if not final or long < (tonumber(db.dpsMinFight) or 0) then return end
    local best, key = Best(), CharKey()
    if key and final > (best or 0) then
        db.dpsBest[key] = { dps = final, secs = math.floor(long + 0.5), at = time and time() or nil }
        fight.newBest = true
        fight.serial = fight.serial + 1
        ns.RefreshOptions()
    end
end

local function Start()
    Settle() -- the last one, if it was still being read
    local now = GetTime()
    fight.id = fight.id + 1
    fight.on, fight.heard, fight.newBest = true, false, nil
    fight.v, fight.peak, fight.at, fight.serial = 0, nil, now, fight.serial + 1
end

-- After a fight: the game finishes its numbers, and shows them to addons, a moment later.
local function After(id, n)
    if fight.id ~= id or fight.on then return end
    Read(GetTime())
    if fight.heard and Known(fight.v) and fight.v > 0 then fight.final = fight.v end
    if fight.final and n >= 3 then return Settle() end
    if n < 20 then C_Timer.After(0.5, function() After(id, n + 1) end) end
end

ns.Listen({ "PLAYER_REGEN_DISABLED" }, Start)
ns.Listen({ "PLAYER_REGEN_ENABLED" }, function()
    if not fight.on then return end
    local now = GetTime()
    fight.on, fight.long, fight.untilAt = false, now - fight.at, now + (tonumber(db.dpsHold) or 5)
    local id = fight.id
    C_Timer.After(0.1, function() After(id, 1) end)
end)
ns.Listen({ "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED" }, function()
    if fight.on then fight.heard = true end
end)
ns.Listen({ "PLAYER_ENTERING_WORLD" }, function()
    if not fight.on and Clean(SafeCall(UnitAffectingCombat, "player")) then
        Start()
        fight.heard = true -- (a /reload mid-fight: the game's numbers are this fight's)
    end
end)

---------------------------------------------------------------- colors
-- dpsColorMode: "fixed" (one color), "gradient" (from the first to the second round the ring)
-- or "rainbow". Every other lap is paler, so its edge shows over the lap under it.
local function Hue(h)
    h = (h % 1) * 6
    local x = 1 - math.abs(h % 2 - 1)
    if h < 1 then return 1, x, 0 end
    if h < 2 then return x, 1, 0 end
    if h < 3 then return 0, 1, x end
    if h < 4 then return 0, x, 1 end
    if h < 5 then return x, 0, 1 end
    return 1, 0, x
end

local function ColorAt(pos, lap)
    local c, mode, r, g, b = db.dpsColors, db.dpsColorMode, nil, nil, nil
    if mode == "rainbow" then
        r, g, b = Hue(pos * 0.85)
        r, g, b = 0.1 + r * 0.9, 0.1 + g * 0.9, 0.1 + b * 0.9
    elseif mode == "gradient" then
        local a, z = c.main, c.to
        r, g, b = a.r + (z.r - a.r) * pos, a.g + (z.g - a.g) * pos, a.b + (z.b - a.b) * pos
    else
        r, g, b = c.main.r, c.main.g, c.main.b
    end
    if lap % 2 == 0 then
        r, g, b = r + (1 - r) * 0.55, g + (1 - g) * 0.55, b + (1 - b) * 0.55
    end
    return r, g, b
end

---------------------------------------------------------------- drawing
-- Segmented style: the bands are solid, so the gaps are drawn over them.
local function DrawGaps(frame, geom)
    local want = db.dpsStyle == "segmented"
    local lines = frame.dpsGaps
    if not want then
        for _, l in ipairs(lines or {}) do
            l:Hide()
        end
        return
    end
    if not lines then
        lines = {}
        frame.dpsGaps = lines
    end
    local n, sweep = 24, geom.sweep or 1
    local r1, r2 = geom.R - geom.T / 2 - 0.5, geom.R + geom.T / 2 + 0.5
    for i = 1, n do
        local l = lines[i]
        if not l then
            l = frame:CreateLine(nil, "ARTWORK", nil, 6)
            l:SetColorTexture(ns.TRACK.r, ns.TRACK.g, ns.TRACK.b, 1)
            lines[i] = l
        end
        local a = 2 * math.pi * ((geom.start or 0) + (i - 1) / n * sweep)
        local x, y = math.sin(a), math.cos(a)
        l:SetStartPoint("CENTER", frame, x * r1, y * r1)
        l:SetEndPoint("CENTER", frame, x * r2, y * r2)
        l:SetThickness(math.max(1.5, geom.T * 0.3))
        l:SetShown(i > 1 or sweep >= 1)
    end
end

-- Finished laps, as dots under the text (Fixed only): faint until that lap is done.
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function DrawDots(frame, geom, st, laps)
    local dots = frame.dpsDots
    if not dots then
        if laps < 2 then return end
        dots = {}
        frame.dpsDots = dots
    end
    local size = math.max(3, math.floor(geom.R * 0.1 + 0.5))
    for i = 1, math.max(laps, #dots) do
        local d = dots[i]
        if i > laps or laps < 2 then
            if d then
                d:Hide()
                d.back:Hide()
            end
        else
            if not d then
                d = CreateFrame("StatusBar", nil, frame)
                d:SetStatusBarTexture(DISC)
                d.back = frame:CreateTexture(nil, "ARTWORK", nil, 0)
                d.back:SetTexture(DISC)
                d.back:SetVertexColor(1, 1, 1, 0.18)
                dots[i] = d
            end
            local x = (i - (laps + 1) / 2) * (size + 2)
            for _, t in ipairs({ d, d.back }) do
                t:ClearAllPoints()
                t:SetPoint("CENTER", frame, "CENTER", x, -(geom.R - geom.T / 2) * 0.68)
                t:SetSize(size, size)
                t:Show()
            end
            d:SetStatusBarColor(ColorAt(0.5, i))
            pcall(d.SetMinMaxValues, d, i * st.max * 0.9999, i * st.max)
            pcall(d.SetValue, d, st.v)
        end
    end
end

local function DrawBands(st, frame, geom)
    local pools = frame.dpsPools or {}
    frame.dpsPools = pools
    for lap = 1, math.max(st.laps, #pools) do
        local pool = pools[lap]
        if lap > st.laps then
            H.HideEased(pool)
        else
            if not pool then
                pool = { sub = lap - 5, colorAt = function(pos) return ColorAt(pos, lap) end }
                pools[lap] = pool
            end
            pool.ranged, pool.lo, pool.hi = true, 0, st.max
            if lap > 1 then -- (only with a set amount, which isn't hidden)
                pool.lo, pool.hi = (lap - 1) * st.max, lap * st.max
            end
            H.DrawEased(pool, frame, geom, db.dpsColors.main, st.v, st.serial)
        end
    end
    DrawGaps(frame, geom)
    DrawDots(frame, geom, st, st.laps)
end

-- The state to draw. v, peak and max may be hidden.
local function State(id, v, peak, best, serial)
    local st = Fresh(id)
    local mode = db.dpsMode
    st.title, st.color, st.v, st.serial, st.laps = "DPS", db.dpsColors.main, v, serial, 1
    if mode == "fixed" then
        st.max = math.max(1, tonumber(db.dpsFixedMax) or 100)
        st.laps = math.max(1, math.min(MAX_LAPS, math.floor(tonumber(db.dpsLaps) or 5)))
        st.note = st.laps > 1 and "" or "max" -- (the lap dots go there)
    elseif mode == "total" and best then
        st.max = Bigger(best, v)
        if st.max == nil then st.max = best end
        st.note = "record"
    else
        -- (No way to keep a hidden peak on this client: your record, or just what it is now.)
        -- (Checked against nil, not with `or`: hidden numbers don't take that.)
        st.max = peak
        if st.max == nil then st.max = Known(v) and v or best end
        if st.max == nil then st.max = v end
        st.note = "peak"
    end
    st.top = st.max -- the number to write: what a full ring is
    if Known(st.max) and st.max <= 0 then
        st.max, st.top, st.note = 1, nil, nil
    end
    if not H.EasedOK() then
        -- No eased bands here: a plain fill, for numbers that can be read.
        st.frac = Known(v) and Known(st.max) and math.min(1, v / st.max) or 0
        st.plain = true
    end
    return st
end

local dpsRing = ns.CreateLiveRing({
    key = "dps",
    textRoles = {
        { id = "Title", name = "Title", desc = "The line above the number." },
        { id = "Value", name = "DPS", desc = "Your damage per second." },
        { id = "Max", name = "Max", desc = "What a full ring is: the peak, the record or the amount per lap." },
        { id = "Label", name = "Bottom line", desc = "Which of those the max is." },
    },
    read = function(now)
        if fight.on and now - (fight.readAt or 0) >= POLL then Read(now) end
        if not (fight.on or now < fight.untilAt or db.dpsAlways) then return nil end
        local st = State("dps:st", fight.v, fight.peak, (Best()), fight.serial)
        st.newBest = fight.newBest
        return st
    end,
    -- Previews: a fight warming up, easing off and picking up again.
    sample = function(t)
        local fixed = db.dpsMode == "fixed"
        local top = fixed and math.max(1, tonumber(db.dpsFixedMax) or 100) * math.min(3, tonumber(db.dpsLaps) or 5)
            or 148
        local u = math.min(1, (t % 12) / 4)
        local v = top * u * (0.82 + 0.14 * math.sin(t * 1.1))
        return State("dps:sample", v, top * 0.96 * u, 172, math.floor(t * 5))
    end,
    decorate = function(st, frame, geom)
        if not st or st.plain then return end
        -- Only when something changed (the game does the moving in between).
        local now = GetTime()
        local same = frame.dpsSerial == st.serial and frame.dpsR == geom.R and frame.dpsT == geom.T
        if same and now - (frame.dpsAt or 0) < 0.25 then return end
        frame.dpsSerial, frame.dpsR, frame.dpsT, frame.dpsAt = st.serial, geom.R, geom.T, now
        DrawBands(st, frame, geom)
    end,
    -- The numbers may be hidden, so they go straight to the font strings.
    write = function(st, frame)
        Write(frame.value, st.v)
        if st.top == nil then
            frame.max:SetText("")
        else
            Write(frame.max, st.top, "/ ")
        end
        frame.label:SetText(st.note or "")
        if st.newBest then
            frame.title:SetText("New best!")
            frame.title:SetTextColor(GOLD.r, GOLD.g, GOLD.b)
        end
    end,
    -- The max gets a line of its own under the number, so everything moves up a little.
    layout = function(frame, inner)
        local fs = frame.max
        if not fs then
            fs = frame:CreateFontString(nil, "OVERLAY")
            fs:SetShadowOffset(1, -1)
            frame.max = fs
        end
        fs:SetFont(STANDARD_TEXT_FONT, ns.FontSize("dps", "Max", inner * 0.17, 8), "OUTLINE")
        fs:SetTextColor(0.85, 0.85, 0.85)
        fs:ClearAllPoints()
        fs:SetPoint("TOP", frame.value, "BOTTOM", 0, -1)
        frame.value:ClearAllPoints()
        frame.value:SetPoint("CENTER", frame, "CENTER", 0, math.floor(inner * 0.07))
        frame.label:ClearAllPoints()
        frame.label:SetPoint("TOP", fs, "BOTTOM", 0, -1)
    end,
})
ns.dpsRing = dpsRing

local function Preview() dpsRing.Preview(12) end

local function ClearBest()
    local key = CharKey()
    if key and db.dpsBest then db.dpsBest[key] = nil end
    fight.newBest = nil
    fight.serial = fight.serial + 1
    ns.RefreshOptions()
    ns.Print("DPS record cleared.")
end
ns.RegisterCommand({ "dpsclear", "dpsreset" }, ClearBest, "clear this character's DPS record")

-- /circ dpsdebug: what the game's damage meter says right now.
ns.RegisterCommand({ "dpsdebug" }, function()
    local function Show(v) return IsSecret(v) and "hidden" or tostring(v) end
    local M = C_DamageMeter
    local ok, why = nil, nil
    if M then
        ok, why = SafeCall(M.IsDamageMeterAvailable)
    end
    local src = Mine()
    ns.Print(string.format(
        "damage meter: %s, available %s %s; your entry: %s, per second %s, total %s",
        M and "yes" or "no",
        Show(ok),
        Show(why),
        src and "yes" or "no",
        Show(src and src.amountPerSecond),
        Show(src and src.totalAmount)
    ))
    ns.Print(string.format(
        "ring: fighting %s, heard from the meter %s, reads %d, peak %s, record %s; bars keep a minimum: %s, eased bands: %s",
        tostring(fight.on),
        tostring(fight.heard),
        fight.serial,
        Show(fight.peak),
        Show((Best())),
        tostring(Clamps()),
        tostring(H.EasedOK())
    ))
end, "what the game's damage meter says (for bug reports)")

---------------------------------------------------------------------------
-- Registration (see Core/Registry.lua)
---------------------------------------------------------------------------
ns.RegisterRing({
    key = "dps",
    name = "DPS",
    order = 13.7,
    since = "1.6.0",
    alwaysInCombat = true,
    ring = dpsRing,
    preview = Preview,
    slash = { "dps" },
    help = "preview the DPS ring",
    toggle = { "DPS ring", "Your damage per second in a fight, against its peak, your record or an amount you set." },
    defaults = {
        dpsEnabled = true,
        dpsMode = "live", -- live / total / fixed
        dpsFixedMax = 100, -- fixed: DPS per lap
        dpsLaps = 5, -- fixed: laps drawn at most
        dpsMinFight = 5, -- fights shorter than this (seconds) can't set the record
        dpsAlways = false, -- stay on screen between fights, with the last one's number
        dpsColorMode = "gradient", -- fixed / gradient / rainbow
        dpsColors = {
            main = { r = 1.00, g = 0.75, b = 0.15 },
            to = { r = 0.95, g = 0.15, b = 0.10 },
        },
        dpsBest = {}, -- per character: { dps, secs, at } of the best fight
        dpsSize = 110,
        dpsThickness = 11,
        dpsOpacity = 100,
        dpsX = 170,
        dpsFromTop = 385,
        dpsHold = 5,
        dpsStyle = "smooth",
        dpsBorder = 2,
    },
    page = {
        folder = "combat",
        order = 8,
        build = function(O)
            local Toggle, Range, Select, Color, Execute, Box = O.Toggle, O.Range, O.Select, O.Color, O.Execute, O.Box
            local function Not(mode) return function() return db.dpsMode ~= mode end end
            local clear = Execute(
                2,
                "Clear record",
                ClearBest,
                "Forget this character's best DPS and start over. Also /circ dpsclear."
            )
            clear.confirm, clear.confirmText = true, "Clear this character's DPS record?"
            clear.disabled = function() return Best() == nil end
            local size = O.SizeBox(5, "dps", "DPS ring", "Offset from the center of the screen.")
            -- It has colors of its own (below) in place of the usual fill.
            size.args.fill, size.args.gradient = nil, nil
            return O.RingTab(
                8,
                "DPS",
                "DPS Ring",
                "Your damage per second in the current fight, from the game's own damage meter. It's the fight's "
                    .. "average so far, so it settles as the fight goes on. Pick what a full ring means: the most "
                    .. "this fight has reached, your record, or an amount you set.",
                O.MergeTop(
                    O.TopRow("dps", "DPS ring", Preview, "Show a sample fight in the mode you've picked. Also /circ dps."),
                    {
                        general = Box(2, "General", {
                            enabled = Toggle(1, "dpsEnabled", "Show DPS ring", "Show your DPS while you fight."),
                            always = Toggle(
                                2,
                                "dpsAlways",
                                "Keep between fights",
                                "Leave the ring up out of combat, showing your last fight."
                            ),
                            mode = Select(
                                3,
                                "dpsMode",
                                "Full ring is",
                                { live = "Live: this fight's peak", total = "Total: your record", fixed = "Fixed: a set amount" },
                                { "live", "total", "fixed" },
                                "Live: the highest your DPS has been this fight (after the first few seconds). "
                                    .. "Total: the best fight you've recorded on this character. "
                                    .. "Fixed: an amount you set; go past it and the ring starts another lap over the last."
                            ),
                            fixedMax = Range(
                                4,
                                "dpsFixedMax",
                                "DPS per lap",
                                10,
                                5000,
                                10,
                                "How much DPS fills the ring once.",
                                { hidden = Not("fixed") }
                            ),
                            laps = Range(
                                5,
                                "dpsLaps",
                                "Most laps",
                                1,
                                MAX_LAPS,
                                1,
                                "How many times the ring can go round. Dots under the number light up for each lap "
                                    .. "you finish. Every lap takes a little memory.",
                                { hidden = Not("fixed") }
                            ),
                        }),
                        record = Box(3, "Record", {
                            now = {
                                type = "description",
                                order = 1,
                                width = "full",
                                fontSize = "medium",
                                name = function()
                                    local best, b = Best()
                                    if not best then return "No fight recorded on this character yet." end
                                    return string.format(
                                        "Best on this character: |cffffd100%d DPS|r over %s%s.",
                                        math.floor(best + 0.5),
                                        ns.FormatTime(b.secs or 0),
                                        b.at and date and (", " .. date("%d %b %Y", b.at)) or ""
                                    )
                                end,
                            },
                            clear = clear,
                            minFight = Range(
                                3,
                                "dpsMinFight",
                                "Shortest fight (seconds)",
                                0,
                                60,
                                1,
                                "Fights shorter than this can't set the record: killing something in one hit is a huge "
                                    .. "DPS for a moment."
                            ),
                        }),
                        colors = Box(4, "Colors", {
                            mode = Select(
                                1,
                                "dpsColorMode",
                                "Ring color",
                                { fixed = "One color", gradient = "Gradient", rainbow = "Rainbow" },
                                { "fixed", "gradient", "rainbow" },
                                "One color all the way round, a blend from the first color to the second, or a rainbow. "
                                    .. "When the ring laps, every other lap is paler."
                            ),
                            main = Color(2, "dpsColors", "main", "Color", "The ring's color, or where the gradient starts.", {
                                hidden = function() return db.dpsColorMode == "rainbow" end,
                            }),
                            to = Color(3, "dpsColors", "to", "Gradient end", "Where the gradient ends.", {
                                hidden = function() return db.dpsColorMode ~= "gradient" end,
                            }),
                        }),
                        size = size,
                    }
                )
            )
        end,
    },
})
