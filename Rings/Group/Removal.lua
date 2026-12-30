-- Circlet: Dungeon removal ring: time left before you're teleported out of a dungeon you're no longer in the group for.
local _, ns = ...

local db, SafeCall, Clean, CleanNumber, Fresh = ns.db, ns.SafeCall, ns.Clean, ns.CleanNumber, ns.Fresh

---------------------------------------------------------------------------
-- Dungeon removal ring
---------------------------------------------------------------------------
-- Leave (or get kicked from) the group inside its dungeon and the game gives you a minute or
-- so before it throws you out: INSTANCE_BOOT_START, then INSTANCE_BOOT_STOP if you're back in
-- a group in time (or once you're out). GetInstanceBootTimeRemaining says how long is left.
-- The ring drains over that time, pulses near the end, and turns green if you get to stay.
local ICON = "Interface\\Icons\\Spell_Arcane_Blink"
local USUAL = 60 -- seconds, if the game won't say

local boot -- { endsAt, total, place, savedAt }

local function InInstance() return Clean((SafeCall(IsInInstance))) and true or false end

local function Left()
    local left = GetInstanceBootTimeRemaining and CleanNumber(SafeCall(GetInstanceBootTimeRemaining))
    return left and left > 0 and left or nil
end

local function Start(now, left)
    local place = Clean((SafeCall(GetInstanceInfo)))
    boot = {
        endsAt = now + left,
        total = math.max(1, left),
        place = type(place) == "string" and place ~= "" and place or nil,
    }
end

ns.Listen({ "INSTANCE_BOOT_START" }, function() Start(GetTime(), Left() or USUAL) end)
ns.Listen({ "INSTANCE_BOOT_STOP" }, function()
    if not boot then return end
    -- Time to spare and still inside: you're staying.
    if boot.endsAt - GetTime() > 1.5 and InInstance() then
        boot.savedAt = boot.savedAt or GetTime()
    else
        boot = nil
    end
end)
ns.Listen({ "PLAYER_LEAVING_WORLD" }, function() boot = nil end)
ns.Listen({ "PLAYER_ENTERING_WORLD" }, function()
    local left = InInstance() and Left() -- (a /reload while it runs)
    if left then Start(GetTime(), left) end
end)

local function State(left, total, place, saved)
    local c = db.bootColors
    local st = Fresh("boot") -- (refilled each frame: see ns.Fresh)
    st.icon, st.label = db.bootIcon and ICON or nil, place
    if saved then
        st.title, st.value, st.frac = "Removal", "Safe", 1
        st.color, st.labelColor, st.label = c.safe, c.safe, "You can stay"
        st.iconColor = c.safe
        return st
    end
    local col = c.fill
    if left <= (tonumber(db.bootWarn) or 15) then
        -- Pulse twice a second, brightening toward white.
        local p = 0.25 + 0.25 * math.sin(GetTime() * 4 * math.pi)
        col = Fresh("boot:pulse")
        col.r, col.g, col.b = c.warn.r + (1 - c.warn.r) * p, c.warn.g + (1 - c.warn.g) * p, c.warn.b + (1 - c.warn.b) * p
        st.labelColor = c.warn
    end
    st.title = "Removed in"
    st.value = left >= 60 and ns.FormatTime(math.ceil(left)) or tostring(math.max(0, math.ceil(left)))
    st.frac = math.max(0, math.min(1, left / total))
    st.color, st.iconColor = col, col
    return st
end

local bootRing = ns.CreateLiveRing({
    key = "boot",
    textRoles = {
        { id = "Title", name = "Title", desc = 'The line above the time: "Removed in".' },
        { id = "Value", name = "Time", desc = "The time left." },
        { id = "Label", name = "Bottom line", desc = "The dungeon's name." },
    },
    read = function(now)
        if not boot then return nil end
        if boot.savedAt then
            if now - boot.savedAt < (tonumber(db.bootHold) or 4) then return State(0, 1, boot.place, true) end
            boot = nil
            return nil
        end
        local left = Left()
        if left then
            boot.endsAt = now + left
            boot.total = math.max(boot.total, left)
        end
        left = boot.endsAt - now
        if left < -5 then -- (the game never said it was over)
            boot = nil
            return nil
        end
        return State(math.max(0, left), boot.total, boot.place)
    end,
    -- Previews: a minute, sped up, then back in the group in time.
    sample = function(t)
        t = t % 14
        if t > 11 then return State(0, 1, "The Deadmines", true) end
        return State(60 - t * 5, 60, "The Deadmines")
    end,
})
ns.bootRing = bootRing

local function Preview() bootRing.Preview(14) end

---------------------------------------------------------------------------
-- Registration (see Core/Registry.lua)
---------------------------------------------------------------------------
ns.RegisterRing({
    key = "boot",
    name = "Dungeon removal",
    order = 14.85,
    since = "1.6.0",
    alwaysInCombat = true,
    iconBg = true,
    ring = bootRing,
    preview = Preview,
    slash = { "removal", "boot" },
    help = "preview the dungeon removal ring",
    toggle = { "Dungeon removal ring", "Time left before you're teleported out of a dungeon after leaving its group." },
    defaults = {
        bootEnabled = true,
        bootIcon = true,
        bootWarn = 15, -- seconds left when it starts pulsing
        bootSize = 110,
        bootThickness = 11,
        bootOpacity = 100,
        bootX = -510,
        bootFromTop = 385,
        bootHold = 4, -- seconds "You can stay" stays
        bootStyle = "smooth",
        bootBorder = 2,
        bootColors = {
            fill = { r = 1.00, g = 0.60, b = 0.20 },
            warn = { r = 1.00, g = 0.25, b = 0.20 },
            safe = { r = 0.35, g = 0.90, b = 0.35 },
        },
    },
    page = {
        folder = "group",
        order = 3,
        build = function(O)
            local Toggle, Range, Color, Box = O.Toggle, O.Range, O.Color, O.Box
            local tab = O.RingTab(
                10.96,
                "Dungeon removal",
                "Dungeon Removal Ring",
                "Leave a group inside its dungeon, or get removed from it, and the game teleports you out about a minute "
                    .. "later. The ring counts that down with the dungeon's name, and turns green if you're back in a "
                    .. "group in time.",
                O.MergeTop(
                    O.TopRow("boot", "dungeon removal ring", Preview, "Show a sample countdown. Also /circ removal."),
                    {
                        general = Box(2, "General", {
                            enabled = Toggle(
                                1,
                                "bootEnabled",
                                "Show dungeon removal ring",
                                "Count down to being teleported out of the dungeon."
                            ),
                            icon = Toggle(2, "bootIcon", "Show icon", "The teleport icon on the ring."),
                            warn = Range(
                                3,
                                "bootWarn",
                                "Warn at (seconds)",
                                0,
                                60,
                                1,
                                "The ring changes color and pulses when this much time is left."
                            ),
                        }),
                        colors = Box(3, "Colors", {
                            fill = Color(1, "bootColors", "fill", "Counting down", "The ring's color."),
                            warn = Color(2, "bootColors", "warn", "Almost out", "Its color when time is nearly up."),
                            safe = Color(3, "bootColors", "safe", "You can stay", "Its color when the removal is called off."),
                        }),
                        size = O.SizeBox(4, "boot", "dungeon removal ring", "Offset from the center of the screen."),
                    }
                )
            )
            tab.args.size.args.hold.desc = 'How long "You can stay" stays up.'
            return tab
        end,
    },
})
