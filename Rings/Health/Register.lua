-- Circlet: Health rings: their settings, options pages and registration.
local _, ns = ...

local db = ns.db
local H = ns.HealthRings
local Badges = H.Badges
local playerRing = H.playerRing
local targetRing = H.targetRing
local totRing = H.totRing
local petRing = H.petRing
local partyRings = H.partyRings

---------------------------------------------------------------------------
-- Registration (see Core/Registry.lua)
---------------------------------------------------------------------------
local SHOW_NAMES = { always = "Always", combat = "In combat, or when not full", combatOnly = "Only in combat" }
local SHOW_ORDER = { "always", "combat", "combatOnly" }
local TEXT_NAMES = { percent = "Percent", value = "Value", both = "Value and percent", none = "None" }
local TEXT_ORDER = { "percent", "value", "both", "none" }
local COLOR_MODES = { health = "Health color", class = "Class / reaction color" }
local COLOR_ORDER = { "health", "class" }

local function Colors()
    return {
        health = { r = 0.25, g = 0.85, b = 0.30 },
        mana = { r = 0.25, g = 0.50, b = 1.00 },
        rage = { r = 0.90, g = 0.20, b = 0.20 },
        energy = { r = 1.00, g = 0.85, b = 0.20 },
        focus = { r = 1.00, g = 0.55, b = 0.25 },
    }
end

-- The effects (Rings/Health/Fx/): name, label, what it does, by the ring it's on.
local FX_ORDER = {
    "Combo",
    "Mark",
    "Aggro",
    "Execute",
    "LowHealth",
    "Death",
    "Flare",
    "Heal",
    "Incoming",
    "Jolt",
    "Avoid",
    "Fall",
    "FirstAid",
    "EnergyTick",
    "Rage",
    "RageFire",
    "Shield",
    "FullMana",
    "Skin",
    "Quest",
    "Range",
    "Tapped",
    "Loot",
    "Stance",
    "Faction",
    "Threat",
    "CC",
    "Cure",
    "Durability",
    "LowMana",
    "Leader",
    "PvP",
    "Pending",
    "Role",
}
local FX_TEXT = {
    Combo = {
        "Combo points",
        "Five pips over the ring for your combo points, popping as they light and pulsing gold at five (rogues and druids).",
    },
    Mark = { "Raid marker", "The unit's raid marker (skull, cross, star...) at the top left of the ring." },
    Aggro = { "Aggro warning", "A red glare round the ring while your target is targeting you." },
    Execute = { "Execute range", "The ring throbs red-orange while your target is below 20% health." },
    LowHealth = { "Low health heartbeat", "A red heartbeat round your ring while you're below 30% health." },
    Death = {
        "Death",
        "Dead: the ring cracks and darkens, with a faded skull filling its middle (over the portrait, under the text). Your ghost: a pale glow with wisps drifting up.",
    },
    Flare = { "Combat start", "A gold ring bursts outward from yours as combat starts." },
    Heal = { "Heal shimmer", "Green sparkles race up both sides of the ring when a heal lands." },
    Incoming = {
        "Incoming heals",
        "While someone is casting a heal on you, the part of the band it should fill shows ahead of your health, with the expected amount (+450) in the middle. Its color is under Colors.",
    },
    Jolt = { "Jolt on crits", "The ring jolts when a critical or crushing hit lands." },
    Avoid = {
        "Block, dodge, parry",
        "A shield on a block, a whoosh round the ring on a dodge, crossed blades on a parry.",
    },
    Fall = {
        "Fall damage",
        "Your ring hits the ground when you take fall damage: an impact at its bottom, cracks splintering across it, dust and pebbles kicked up. The longer the fall, the bigger the splat.",
    },
    FirstAid = {
        "First Aid",
        "While you bandage, green + signs rise off your ring all the way round, fading as they drift up.",
    },
    EnergyTick = {
        "Energy tick",
        "A spark runs round the energy band once per energy tick (every two seconds), so you can time abilities to it.",
    },
    Rage = { "Rage embers", "Embers fly off the rage band as rage comes in." },
    RageFire = {
        "Rage fire",
        "Flames lick up off your ring as you build rage: a few at first, more, bigger and hotter at a quarter, half and three quarters, with sparks flying near full. Warriors (and druids in bear form).",
    },
    Shield = {
        "Shaman shields",
        "While Lightning, Water or Earth Shield is on you, its orbs circle your ring, one per charge left: crackling orbs throwing off bolts for lightning, blue bubbles for water, amber stones for earth. A used charge bursts off. (In combat the game hides your buffs: then each change to the shield counts as a charge used.)",
    },
    FullMana = { "Full mana shine", "A soft shine on the mana band while it's full." },
    Range = {
        "Out of range",
        "The ring dims while your target is out of range: of your class's main attacks for an enemy (a hunter's Auto Shot or Raptor Strike), of your heals and buffs for a friend (or 28 yards, out of combat only, for classes with none).",
    },
    Tapped = {
        "Tagged by others",
        "A mob someone else tagged first (no XP or loot for you) goes grey, whatever the color mode, and so does its portrait.",
    },
    Loot = {
        "Lootable",
        "The whole ring sparkles gold, glints twinkling all over it, while your dead target still has loot for you.",
    },
    Stance = {
        "Stance or form",
        "Your stance, form, aura or stealth as a small badge at the bottom right of your ring.",
    },
    Faction = {
        "Enemy faction",
        "The Alliance or Horde crest at the left of the ring when your target is a player of the other faction.",
    },
    Quest = {
        "Quest target",
        "A yellow ! at the bottom left when your target is part of one of your active quests, with the objective's progress (3/10) under it when the game shows it.",
    },
    Skin = {
        "Skinnable",
        "A pelt badge at the top right when your target's corpse can be skinned (or herbs, ore or parts gathered), glowing in the tooltip's difficulty color. Creatures seen skinnable before get a faint badge while alive or not yet looted.",
    },
    Threat = {
        "Threat",
        "While someone else is tanking your target, beads fill up both sides of the ring with your share of its threat: yellow, then orange from 70%, then red and pulsing from 90%, when you're about to pull it. (When you're the one it's attacking, the aggro warning shows instead.)",
    },
    CC = {
        "Crowd control",
        "Your crowd control's icon when it works on your target's kind of creature: Polymorph (humanoids, beasts), Shackle Undead, Banish (demons, elementals), Hibernate (beasts, dragonkin), Sap (humanoids out of combat), Scare Beast, Turn Undead.",
    },
    Cure = {
        "Curable debuff",
        "A glow round the ring in the debuff's type color (blue magic, green poison, purple curse, brown disease) while it has a debuff you can remove.",
    },
    Durability = {
        "Durability",
        "An anvil badge when your gear needs repair: yellow when something's badly damaged, red and pulsing when something's broken.",
    },
    LowMana = { "Low mana heartbeat", "A blue heartbeat on the mana band while you're below 20% mana." },
    Leader = {
        "Group leader",
        "The crown while you lead your group (the assistant's icon in a raid you assist), and the loot bag beside it while you're master looter.",
    },
    PvP = {
        "PvP flag",
        "Your faction's crest while you're flagged for PvP, with the time left under it once the flag is wearing off.",
    },
    Pending = {
        "Resurrect or summon waiting",
        "A gold glow round your ring while a resurrect waits for you, or a purple portal swirling round it while a summon does, with the time left to accept.",
    },
    Role = {
        "Role",
        "A badge for the member's role: a shield for the tank, a cross for the healer, a sword for damage. Nothing for a member who hasn't been given one.",
    },
}

-- The options box for a ring's name line (NameLine.lua). colorsName: what "class color" is called
-- for it (a target can be a creature).
local LINE_ENDS = { rounded = "Rounded", pointed = "Pointed", flat = "Flat", chevron = "Chevron" }
local LINE_END_ORDER = { "rounded", "pointed", "flat", "chevron" }
local LINE_COLOR_ORDER = { "class", "custom" }
local function NameLineBox(O, key, colorsName)
    local modes = { class = colorsName or "Class color", custom = "Custom" }
    local function Off() return not db[key .. "NameLine"] end
    local args = {
        on = O.Toggle(
            1,
            key .. "NameLine",
            "Name line",
            "A line running off the bottom of the ring with the name on it. It's part of the ring for clicks and "
                .. "tooltips. The name then leaves the middle of the ring."
        ),
        side = O.Select(
            2,
            key .. "LineSide",
            "Side",
            { left = "Left", right = "Right" },
            { "left", "right" },
            "Which way the line runs from the bottom of the ring."
        ),
        ending = O.Select(3, key .. "LineEnd", "End", LINE_ENDS, LINE_END_ORDER, "The shape of the line's far end."),
        textMode = O.Select(
            4,
            key .. "TextColor",
            "Name color",
            modes,
            LINE_COLOR_ORDER,
            "The name in its " .. modes.class:lower() .. ", or in one you pick."
        ),
        text = O.Color(5, key .. "Colors", "Text", "Custom name color", "The name's color, with Name color on Custom."),
        lineMode = O.Select(
            6,
            key .. "LineColor",
            "Line color",
            modes,
            LINE_COLOR_ORDER,
            "The line in the " .. modes.class:lower() .. ", or in one you pick."
        ),
        line = O.Color(7, key .. "Colors", "Line", "Custom line color", "The line's color, with Line color on Custom."),
        length = O.Range(8, key .. "LineLength", "Length", 20, 250, 5, "How far the line runs past the ring's edge."),
        thickness = O.Range(9, key .. "LineThickness", "Thickness", 2, 24, 1, "How thick the line is."),
        join = O.Toggle(
            10,
            key .. "LineJoin",
            "Join to the ring",
            "Leave out the black edge between the ring and the line, so the line runs straight into the ring."
        ),
    }
    for name, o in pairs(args) do
        if name ~= "on" then o.disabled = Off end
    end
    args.text.disabled = function() return Off() or db[key .. "TextColor"] ~= "custom" end
    args.line.disabled = function() return Off() or db[key .. "LineColor"] ~= "custom" end
    return O.Box(2.06, "Name line", args)
end

-- The target outline's switch and color.
local function OutlineOptions(O, key, order, name, desc)
    local on = O.Toggle(order, key .. "TargetOutline", name, desc)
    local color = O.Color(order + 1, key .. "Colors", "Outline", "Outline color", "The color of that outline.")
    color.disabled = function() return not db[key .. "TargetOutline"] end
    return on, color
end

local function Register(spec)
    local key = spec.key
    local defaults = {
        [key .. "Enabled"] = true,
        [key .. "Show"] = spec.show,
        [key .. "Power"] = true,
        [key .. "PowerSize"] = 55, -- the power band's width, % of the health band's
        [key .. "Text"] = "percent",
        [key .. "PowerText"] = true,
        [key .. "SplitText"] = false, -- "Value and percent": the number and % on two lines
        [key .. "Smooth"] = true, -- transitions (see above)
        [key .. "Trail"] = true,
        [key .. "BigHit"] = spec.bigHit and true or false,
        [key .. "Menu"] = true, -- right-click menu
        [key .. "Tooltip"] = (key == "playerHp" or key == "targetHp" or key == "party") and true or nil, -- the unit's tooltip on hover
        [key .. "ValueTip"] = true, -- over the health or power band: its values (Menus.lua)
        -- (and <key>Fx<Name> for each effect it has: added below)
        [key .. "ClickTarget"] = spec.click and true or nil, -- left-click targets the unit (yours, the party's)
        [key .. "BigHitSize"] = 15,
        [key .. "HealthTextSize"] = 100, -- text sizes, % of the usual size for the ring
        [key .. "PowerTextSize"] = 100,
        [key .. "NameTextSize"] = 100,
        [key .. "LevelTextSize"] = 100,
        [key .. "FloatTextSize"] = 100,
        [key .. "Float"] = spec.float and true or nil, -- damage and healing numbers floating off it
        [key .. "FloatDir"] = spec.float and "up" or nil, -- which way they float: up, down, left, right
        -- Buffs and debuffs in an arc round the ring (Rings/Health/Auras.lua).
        [key .. "Auras"] = spec.auras ~= nil and spec.auras or nil,
        [key .. "AuraDir"] = spec.auras ~= nil and "down" or nil,
        [key .. "AuraShow"] = spec.auras ~= nil and "both" or nil,
        [key .. "AuraMine"] = spec.auras ~= nil and false or nil,
        -- An enemy target's buffs: all, only the ones that can be dispelled (Purge...), or none.
        [key .. "AuraEnemyBuffs"] = key == "targetHp" and "all" or nil,
        [key .. "AuraMax"] = spec.auras ~= nil and 8 or nil,
        [key .. "AuraSize"] = spec.auras ~= nil and 100 or nil,
        [key .. "AuraGap"] = spec.auras ~= nil and 2 or nil, -- px between icons in a row
        [key .. "AuraRowGap"] = spec.auras ~= nil and 2 or nil, -- px between the debuff and buff rows
        [key .. "AuraTime"] = spec.auras ~= nil and true or nil,
        [key .. "AuraTextSize"] = spec.auras ~= nil and 100 or nil,
        [key .. "Level"] = spec.level and true or false, -- level badge, bottom left
        [key .. "Elite"] = (spec.level and not spec.noElite) and true or nil, -- wings on it for elites
        [key .. "CombatIcon"] = spec.combat and true or nil, -- in-combat badge (your ring)
        [key .. "Portrait"] = false, -- the unit's portrait filling the middle
        [key .. "PortraitAlpha"] = 70,
        [key .. "Name"] = spec.name,
        [key .. "ColorMode"] = spec.colorMode,
        [key .. "Size"] = spec.size or 110,
        [key .. "Thickness"] = spec.thickness or 12,
        [key .. "Opacity"] = 100,
        [key .. "X"] = spec.x,
        [key .. "FromTop"] = spec.fromTop or 470,
        [key .. "Hold"] = 1,
        [key .. "Style"] = "smooth",
        [key .. "Border"] = 2,
        [key .. "Colors"] = Colors(),
    }
    -- An outline round the ring and name line while it's your target (NameLine.lua).
    if spec.outline then
        defaults[key .. "TargetOutline"] = true
        defaults[key .. "Colors"].Outline = { r = 1, g = 0.9, b = 0.45 }
    end
    -- The name line (NameLine.lua).
    local line = spec.line
    if line then
        defaults[key .. "NameLine"] = line.on
        defaults[key .. "LineSide"] = line.side -- "left" or "right"
        defaults[key .. "LineEnd"] = "rounded" -- or "pointed", "flat", "chevron"
        defaults[key .. "LineLength"] = line.length -- px past the ring's edge
        defaults[key .. "LineThickness"] = line.thickness
        defaults[key .. "LineJoin"] = false -- no black edge between it and the ring
        defaults[key .. "TextColor"] = "class" -- or "custom": <key>Colors.Text
        defaults[key .. "LineColor"] = "class" -- or "custom": <key>Colors.Line
        defaults[key .. "Colors"].Text = { r = 1, g = 0.82, b = 0.25 }
        defaults[key .. "Colors"].Line = { r = 0.6, g = 0.6, b = 0.65 }
        -- The buffs and debuffs over the name on it, not round the ring.
        if spec.auras ~= nil then defaults[key .. "AuraOnLine"] = false end
    end
    for k, v in pairs(spec.extra or {}) do
        defaults[key .. k] = v
    end
    -- Its badges where they've always been.
    for badge, b in pairs(Badges.badges) do
        if b[key] then defaults[key .. "Pos" .. badge] = b[key] end
    end
    -- Its effects, all on.
    local fxOn = ns.VITALS_FX or {}
    for _, name in ipairs(FX_ORDER) do
        if fxOn[name] and fxOn[name][key] then defaults[key .. "Fx" .. name] = true end
    end
    if defaults[key .. "FxIncoming"] then
        defaults[key .. "Colors"].Incoming = { r = 0.55, g = 1, b = 0.65 }
    end
    ns.RegisterRing({
        key = key,
        name = spec.title,
        order = spec.order,
        since = spec.since or "1.5.0",
        class = spec.class,
        ring = spec.ring,
        edit = spec.edit,
        alwaysInCombat = true,
        preview = spec.preview,
        slash = spec.slash,
        help = spec.help,
        toggle = { spec.toggleName, spec.toggleDesc },
        gameBar = spec.gameBar,
        defaults = defaults,
        page = {
            folder = "vitals",
            order = spec.pageOrder,
            build = function(O)
                local Toggle, Range, Select, Color, Box, Execute = O.Toggle, O.Range, O.Select, O.Color, O.Box, O.Execute
                local RingTab, MergeTop, TopRow, SizeBox = O.RingTab, O.MergeTop, O.TopRow, O.SizeBox
                local tab = RingTab(
                    spec.pageOrder,
                    spec.pageName,
                    spec.header,
                    spec.intro,
                    MergeTop(
                        TopRow(
                            key,
                            spec.what,
                            spec.preview,
                            "Show sample health and power. Also /circ " .. spec.slash[1] .. "."
                        ),
                        {
                            general = Box(2, "General", {
                                enabled = Toggle(1, key .. "Enabled", "Show " .. spec.what, spec.toggleDesc),
                                show = Select(2, key .. "Show", "Show", SHOW_NAMES, SHOW_ORDER, spec.showDesc),
                                clickTarget = spec.click
                                        and Toggle(8.4, key .. "ClickTarget", spec.click[1], spec.click[2])
                                    or nil,
                                menu = Toggle(
                                    8.5,
                                    key .. "Menu",
                                    "Right-click menu",
                                    "Right-click the ring for the game's own menu for "
                                        .. spec.menuWho
                                        .. ", as on its "
                                        .. "frame (Set Focus, raid marks, whisper, inspect...). "
                                        .. (spec.click and "" or "Left clicks still go through to the world. ")
                                        .. "In combat it stays where the ring was when the fight started."
                                ),
                                tooltip = Toggle(
                                    8.6,
                                    key .. "Tooltip",
                                    "Tooltip on mouse-over",
                                    "Hover the ring for the game's tooltip for "
                                        .. spec.menuWho
                                        .. ", as on its frame or nameplate. Clicks still go through. In combat it "
                                        .. "stays where the ring was when the fight started."
                                ),
                                valueTip = Toggle(
                                    8.7,
                                    key .. "ValueTip",
                                    "Values on mouse-over",
                                    "Hover the health or power band to see its values: current / max and the "
                                        .. "percentage, in combat too."
                                ),
                            }),
                            bands = Box(2.1, "Bands & text", {
                                power = Toggle(
                                    1,
                                    key .. "Power",
                                    "Power band",
                                    "A thinner band inside the health band for mana, rage, energy or focus."
                                ),
                                powerSize = Range(
                                    2,
                                    key .. "PowerSize",
                                    "Power band width (%)",
                                    25,
                                    100,
                                    5,
                                    "How wide the power band is, compared with the health band.",
                                    { disabled = function() return not db[key .. "Power"] end }
                                ),
                                text = Select(
                                    3,
                                    key .. "Text",
                                    "Health text",
                                    TEXT_NAMES,
                                    TEXT_ORDER,
                                    "What the middle of the ring says: the health as a percentage, the number, both, or "
                                        .. "nothing."
                                ),
                                split = Toggle(
                                    4,
                                    key .. "SplitText",
                                    "Number and % on two lines",
                                    "With Health text on Value and percent: the number on one line and the percentage "
                                        .. "on a second, smaller line under it, instead of side by side."
                                ),
                                powerText = Toggle(
                                    5,
                                    key .. "PowerText",
                                    "Power text",
                                    "Mana as a percentage (rage, energy and focus as the number) under the health."
                                ),
                                name = Toggle(6, key .. "Name", spec.nameLabel, spec.nameDesc),
                            }),
                            portrait = Box(2.2, "Portrait", {
                                portrait = Toggle(1, key .. "Portrait", spec.portraitLabel, spec.portraitDesc),
                                portraitAlpha = Range(
                                    2,
                                    key .. "PortraitAlpha",
                                    "Portrait opacity",
                                    10,
                                    100,
                                    5,
                                    "How strongly the portrait shows. Lower keeps the numbers on it easier to read.",
                                    { disabled = function() return not db[key .. "Portrait"] end }
                                ),
                            }),
                            badges = (function()
                                -- Each badge: its switch, then where it sits (one of eight spots; a spot
                                -- another badge has swaps the two), side by side.
                                local args, n = {}, 0
                                local SWITCH = {
                                    Level = {
                                        key .. "Level",
                                        "Level badge",
                                        "The level on a small disc on the ring"
                                            .. (
                                                spec.noElite and "."
                                                or ", in the game's difficulty "
                                                    .. 'colors ("??" when it\'s too high to tell). The name then leaves its level off.'
                                            ),
                                    },
                                    Combat = {
                                        key .. "CombatIcon",
                                        "In-combat indicator",
                                        "Crossed swords on a small disc while you're in combat. Edit mode and previews show "
                                            .. "it so you can see where it sits.",
                                    },
                                }
                                for i, badge in ipairs(Badges.order) do
                                    local b = Badges.badges[badge]
                                    local has = b[key]
                                        and (
                                            badge == "Level"
                                            or (badge == "Combat" and spec.combat)
                                            or (fxOn[badge] and fxOn[badge][key])
                                        )
                                    if has then
                                        n = n + 1
                                        local sw = SWITCH[badge]
                                        if sw then
                                            args["on" .. badge] = Toggle(i * 2 - 1, sw[1], sw[2], sw[3])
                                        else
                                            args["on" .. badge] = Toggle(
                                                i * 2 - 1,
                                                key .. "Fx" .. badge,
                                                FX_TEXT[badge][1],
                                                FX_TEXT[badge][2]
                                            )
                                        end
                                        local o = Select(
                                            i * 2,
                                            key .. "Pos" .. badge,
                                            "Where",
                                            Badges.spotNames,
                                            Badges.spotOrder,
                                            "Where the "
                                                .. b[1]:lower()
                                                .. " sits on the ring. Picking a spot another "
                                                .. "badge has swaps the two."
                                        )
                                        o.get = function() return Badges.Spot(key, badge) end
                                        o.set = function(_, spot) Badges.Set(key, badge, spot) end
                                        args["pos" .. badge] = o
                                    end
                                end
                                if n == 0 then return nil end
                                if spec.level and not spec.noElite then
                                    local t = Toggle(
                                        90,
                                        key .. "Elite",
                                        "Elite dragon",
                                        "The game's target-frame dragon round the level badge: gold for elites and world "
                                            .. "bosses, silver for rare elites, and the silver frame for rares."
                                    )
                                    t.disabled = function() return not db[key .. "Level"] end
                                    args.elite = t
                                end
                                args.reset = {
                                    type = "execute",
                                    order = 91,
                                    name = "Default positions",
                                    width = 1.2,
                                    desc = "Put every badge back where it started.",
                                    func = function()
                                        for badge, b in pairs(Badges.badges) do
                                            if b[key] then db[key .. "Pos" .. badge] = b[key] end
                                        end
                                    end,
                                }
                                return Box(2.3, "Badges", args)
                            end)(),
                            anim = Box(2.5, "Animations", {
                                smooth = Toggle(
                                    1,
                                    key .. "Smooth",
                                    "Smooth changes",
                                    "The bands ease to a new value instead of jumping, like the XP ring. When the game "
                                        .. "hides the values (WoW Forever always hides your own), it does the easing itself; "
                                        .. "the band is then one solid color, and the Segmented style can't ease."
                                ),
                                bigHit = Toggle(
                                    3,
                                    key .. "BigHit",
                                    "Flash on big hits",
                                    "The health band flashes red for a moment on a big hit. When the game hides the "
                                        .. "values (always for your own, in combat for others) it won't say how big a hit was, "
                                        .. "so then critical and crushing hits count as big."
                                ),
                                bigHitSize = Range(
                                    4,
                                    key .. "BigHitSize",
                                    "Big hit (% of health)",
                                    5,
                                    50,
                                    1,
                                    "How much one hit has to take to count as big, when the values can be read.",
                                    { disabled = function() return not db[key .. "BigHit"] end }
                                ),
                                trail = Toggle(
                                    2,
                                    key .. "Trail",
                                    "Damage trail and heal glow",
                                    "Health you lose stays behind as a red trail for a moment, then drains away after the "
                                        .. "band; health you gain glows softly as it fills in. Power does the same. Only when "
                                        .. "the values can be read (the game must say how much changed)."
                                ),
                            }),
                            floats = spec.float
                                    and Box(2.4, "Damage & healing numbers", {
                                        float = Toggle(
                                            1,
                                            key .. "Float",
                                            "Show",
                                            "Each hit and heal "
                                                .. (key == "playerHp" and "you take" or "your target takes")
                                                .. " floats off the ring: damage, crits bigger and gold, heals in green, and misses "
                                                .. "as words (Dodge, Parry, Block...)."
                                        ),
                                        floatDir = (function()
                                            local o = Select(
                                                2,
                                                key .. "FloatDir",
                                                "Direction",
                                                { up = "Up", down = "Down", left = "Left", right = "Right" },
                                                { "up", "down", "left", "right" },
                                                "Which side of the ring the numbers start on and float away from."
                                            )
                                            o.disabled = function() return not db[key .. "Float"] end
                                            return o
                                        end)(),
                                    })
                                or nil,
                            effects = (function()
                                local args, n = {}, 0
                                for i, name in ipairs(FX_ORDER) do
                                    -- (the badges have their own box)
                                    if fxOn[name] and fxOn[name][key] and not Badges.badges[name] then
                                        n = n + 1
                                        local text = spec.fxText and spec.fxText[name] or FX_TEXT[name][2]
                                        local label = spec.fxLabel and spec.fxLabel[name] or FX_TEXT[name][1]
                                        args["fx" .. name] = Toggle(i, key .. "Fx" .. name, label, text)
                                        if name == "Fall" then
                                            args.fxFallPreview = Execute(
                                                i + 0.5,
                                                "Preview fall damage",
                                                function() ns.PreviewFallFx() end,
                                                "Show your ring landing a long fall."
                                            )
                                            args.fxFallPreview.disabled = function() return not db[key .. "FxFall"] end
                                        elseif name == "Pending" then
                                            args.fxPendingPreview = Execute(
                                                i + 0.5,
                                                "Preview summon",
                                                function() ns.PreviewSummonFx(key == "party") end,
                                                "Show a summon waiting, then accepted."
                                            )
                                            args.fxPendingPreview.disabled = function() return not db[key .. "FxPending"] end
                                        elseif name == "RageFire" then
                                            args.fxRageFirePreview = Execute(
                                                i + 0.5,
                                                "Preview rage fire",
                                                function() ns.PreviewRageFireFx() end,
                                                "Show your ring as rage builds to full and falls away."
                                            )
                                            args.fxRageFirePreview.disabled = function()
                                                return not db[key .. "FxRageFire"]
                                            end
                                        elseif name == "Shield" then
                                            args.fxShieldPreview = Execute(
                                                i + 0.5,
                                                "Preview shields",
                                                function() ns.PreviewShieldFx() end,
                                                "Show Lightning Shield and Water Shield using up their charges, then Earth Shield."
                                            )
                                            args.fxShieldPreview.disabled = function()
                                                return not db[key .. "FxShield"]
                                            end
                                        elseif name == "FirstAid" then
                                            args.fxFirstAidPreview = Execute(
                                                i + 0.5,
                                                "Preview First Aid",
                                                function() ns.PreviewFirstAidFx() end,
                                                "Show your ring while bandaging."
                                            )
                                            args.fxFirstAidPreview.disabled = function()
                                                return not db[key .. "FxFirstAid"]
                                            end
                                        end
                                    end
                                end
                                return n > 0 and Box(2.7, "Effects", args) or nil
                            end)(),
                            auras = spec.auras ~= nil
                                    and (function()
                                        local function Off() return not db[key .. "Auras"] end
                                        local whose = key == "playerHp" and "your" or "your target's"
                                        local args = {
                                            on = Toggle(
                                                1,
                                                key .. "Auras",
                                                "Buffs and debuffs",
                                                "An arc of "
                                                    .. whose
                                                    .. " buffs and debuffs round the ring, with the time left as "
                                                    .. "a sweep and stack counts: debuffs on the inner row (bordered in their type's "
                                                    .. "color), buffs outside them."
                                            ),
                                            onLine = Toggle(
                                                1.5,
                                                key .. "AuraOnLine",
                                                "On the name line",
                                                "Put them in rows over the name on the name line, as wide as the line, instead "
                                                    .. "of round the ring: debuffs nearest the name, buffs above. Needs the name "
                                                    .. "line on."
                                            ),
                                            dir = Select(
                                                2,
                                                key .. "AuraDir",
                                                "Direction",
                                                { up = "Up", down = "Down", left = "Left", right = "Right" },
                                                { "up", "down", "left", "right" },
                                                "Which side of the ring the arc sits on."
                                            ),
                                            show = Select(3, key .. "AuraShow", "Show", {
                                                both = "Buffs and debuffs",
                                                buffs = "Buffs only",
                                                debuffs = "Debuffs only",
                                            }, {
                                                "both",
                                                "buffs",
                                                "debuffs",
                                            }, "Which kinds to show."),
                                            enemyBuffs = key == "targetHp"
                                                    and Select(
                                                        3.5,
                                                        key .. "AuraEnemyBuffs",
                                                        "Enemy buffs",
                                                        {
                                                            all = "All (what it casts on itself too)",
                                                            dispel = "Only ones you can dispel",
                                                            none = "None",
                                                        },
                                                        {
                                                            "all",
                                                            "dispel",
                                                            "none",
                                                        },
                                                        "Which of an enemy target's buffs to show: all of them, including the ones it "
                                                            .. "casts on itself; only the ones that can be dispelled (for Purge, Dispel "
                                                            .. "Magic, Tranquilizing Shot); or none. A buff that can be dispelled is "
                                                            .. "bordered in its type's color (blue for magic) either way. Friendly "
                                                            .. "targets always show all their buffs."
                                                    )
                                                or nil,
                                            mine = Toggle(
                                                4,
                                                key .. "AuraMine",
                                                "Only yours",
                                                "Only the buffs and debuffs you cast (and your pet's)."
                                            ),
                                            time = Toggle(
                                                5,
                                                key .. "AuraTime",
                                                "Time left as numbers",
                                                "The game's countdown numbers on the icons, as well as the sweep. These follow the "
                                                    .. "game's own setting for cooldown numbers."
                                            ),
                                            max = Range(
                                                6,
                                                key .. "AuraMax",
                                                "Most of each kind",
                                                1,
                                                16,
                                                1,
                                                "How many buffs, and how many debuffs, at most. Only as many as fit round half the "
                                                    .. "ring show."
                                            ),
                                            size = Range(
                                                7,
                                                key .. "AuraSize",
                                                "Icon size (%)",
                                                50,
                                                200,
                                                5,
                                                "The icons' size, as a % of the usual size for the ring."
                                            ),
                                            gap = Range(
                                                8,
                                                key .. "AuraGap",
                                                "Icon spacing",
                                                0,
                                                20,
                                                1,
                                                "Space between neighbouring icons, in pixels."
                                            ),
                                            rowGap = Range(
                                                9,
                                                key .. "AuraRowGap",
                                                "Buff / debuff gap",
                                                0,
                                                40,
                                                1,
                                                "Space between the row of debuffs and the row of buffs, in pixels."
                                            ),
                                        }
                                        for name, a in pairs(args) do
                                            if name ~= "on" then a.disabled = Off end
                                        end
                                        args.onLine.disabled = function() return Off() or not db[key .. "NameLine"] end
                                        args.dir.disabled = function() -- (the line has its own side)
                                            return Off() or (db[key .. "NameLine"] and db[key .. "AuraOnLine"])
                                        end
                                        return Box(2.35, "Buffs & debuffs", args)
                                    end)()
                                or nil,
                            colors = Box(3, "Colors", {
                                mode = Select(
                                    0.5,
                                    key .. "ColorMode",
                                    "Health band color",
                                    COLOR_MODES,
                                    COLOR_ORDER,
                                    "Health color: the color below. Class / reaction: players in their class color, "
                                        .. "creatures red, yellow or green by how they feel about you."
                                ),
                                health = Color(
                                    1,
                                    key .. "Colors",
                                    "health",
                                    "Health",
                                    "Health band color.",
                                    { disabled = function() return db[key .. "ColorMode"] == "class" end }
                                ),
                                mana = Color(2, key .. "Colors", "mana", "Mana", "Power band color for mana."),
                                rage = Color(3, key .. "Colors", "rage", "Rage", "Power band color for rage."),
                                energy = Color(4, key .. "Colors", "energy", "Energy", "Power band color for energy."),
                                focus = Color(
                                    5,
                                    key .. "Colors",
                                    "focus",
                                    "Focus",
                                    "Power band color for focus (hunter pets)."
                                ),
                                incoming = fxOn.Incoming
                                        and fxOn.Incoming[key]
                                        and Color(
                                            6,
                                            key .. "Colors",
                                            "Incoming",
                                            "Incoming heals",
                                            "The part of the health band a heal on its way should fill.",
                                            { disabled = function() return not db[key .. "FxIncoming"] end }
                                        )
                                    or nil,
                            }),
                            size = SizeBox(4, key, spec.what, "Offset from the center of the screen."),
                        }
                    )
                )
                if line then tab.args.nameLine = NameLineBox(O, key, spec.colorsName) end
                for name, box in pairs(spec.boxes and spec.boxes(O) or {}) do
                    tab.args[name] = box
                end
                local g = tab.args.bands.args
                g.powerText.disabled = function() return not db[key .. "Power"] end
                g.split.disabled = function() return db[key .. "Text"] ~= "both" end
                g.name.disabled = function() return line and db[key .. "NameLine"] end -- (the name's on the line)

                return tab
            end,
        },
    })
end

Register({
    key = "playerHp",
    ring = playerRing,
    title = "Health",
    order = 12.9,
    pageOrder = 1,
    show = "combat",
    name = false,
    colorMode = "health",
    x = -230,
    bigHit = true,
    level = true,
    noElite = true,
    click = {
        "Click to target yourself",
        "Left-click your ring to target yourself, as on your player frame. Off: left clicks "
            .. "go through to the world. In combat it stays where the ring was when the fight started.",
    },
    combat = true,
    float = true,
    auras = false,
    -- (Toward the middle of the screen, as the target's: outward are the pet and target of target.)
    line = { on = false, side = "right", length = 110, thickness = 10 },
    outline = true,
    boxes = function(O)
        local on, color = OutlineOptions(
            O,
            "playerHp",
            1,
            "Outline when targeted",
            "An outline round your ring and its name line while you're targeting yourself."
        )
        return { targeted = O.Box(2.07, "Targeting yourself", { on = on, color = color }) }
    end,
    menuWho = "yourself",
    preview = ns.PreviewPlayerHpRing,
    slash = { "health", "hp" },
    help = "preview your health and power ring",
    toggleName = "Health ring",
    toggleDesc = "Your health, with your mana, rage or energy inside it.",
    gameBar = "the game's player frame",
    pageName = "Health & power",
    header = "Health & Power Ring",
    what = "health ring",
    intro = "Your health round the ring, and your mana, rage or energy in a thinner band inside it, with both "
        .. "in the middle. In combat the game can hide these from addons; the ring still fills and shows the "
        .. "numbers then, but can't compare them, so it counts hidden values as not full.",
    showDesc = "Always; in combat, or when your health or power isn't full (rage: when you have some); or only in "
        .. "combat.",
    nameLabel = "Show your name",
    nameDesc = "Your name above the health.",
    portraitLabel = "Use player portrait as center frame",
    portraitDesc = "Your character's portrait fills the middle of the ring, behind the numbers.",
})

Register({
    key = "targetHp",
    ring = targetRing,
    title = "Target health",
    order = 12.95,
    pageOrder = 2,
    show = "always",
    name = true,
    colorMode = "class",
    x = 230,
    bigHit = true,
    level = true,
    float = true,
    auras = true,
    line = { on = false, side = "left", length = 110, thickness = 10 },
    colorsName = "Class / reaction color",
    menuWho = "your target",
    preview = ns.PreviewTargetHpRing,
    slash = { "targethealth", "thp" },
    help = "preview the target health ring",
    toggleName = "Target health ring",
    toggleDesc = "Your target's health and power, with its name.",
    gameBar = "the game's target frame",
    pageName = "Target health",
    header = "Target Health Ring",
    what = "target health ring",
    intro = "Your target's health round the ring and its mana, rage or energy in a thinner band inside it, with "
        .. "its name and level. Players show in their class color and creatures by how they feel about you (with "
        .. "Class / reaction color). In combat the game can hide these from addons; the ring still fills and shows "
        .. "the numbers then.",
    showDesc = "Whenever you have a target; when you're in combat or it isn't at full health; or only in combat.",
    nameLabel = "Show name and level",
    nameDesc = "The target's name, and its level, above the health.",
    portraitLabel = "Use target portrait as center frame",
    portraitDesc = "Your target's portrait fills the middle of the ring, behind the numbers, and changes with your "
        .. "target. In edit mode and previews your own portrait stands in.",
})

Register({
    key = "totHp",
    ring = totRing,
    title = "Target of target",
    order = 12.97,
    pageOrder = 3,
    show = "always",
    name = true,
    colorMode = "class",
    x = 330,
    fromTop = 490,
    size = 70,
    thickness = 8,
    menuWho = "it",
    preview = ns.PreviewTotHpRing,
    slash = { "tot", "targettarget" },
    help = "preview the target of target ring",
    toggleName = "Target of target ring",
    toggleDesc = "A small ring for your target's target: who it's after.",
    gameBar = "the game's target of target frame",
    pageName = "Target of target",
    header = "Target of Target Ring",
    what = "target of target ring",
    intro = "A smaller ring beside the target ring for your target's target: who your target is after, so you "
        .. "can see at a glance when it turns on you or a healer. Its health round the ring and its power inside, "
        .. "with its name. The game sends no updates for this unit, so the ring checks it several times a second.",
    showDesc = "Whenever your target has a target; when you're in combat or it isn't at full health; or only in "
        .. "combat.",
    nameLabel = "Show name and level",
    nameDesc = "The name, and level, above the health.",
    portraitLabel = "Use its portrait as center frame",
    portraitDesc = "Its portrait fills the middle of the ring, behind the numbers. In edit mode and previews your "
        .. "own portrait stands in.",
})

Register({
    key = "petHp",
    ring = petRing,
    title = "Pet health",
    order = 12.98,
    pageOrder = 4,
    since = "1.5.0", -- every class: charmed and mind-controlled mobs, and other temporary pets, count too
    show = "always",
    name = true,
    colorMode = "health",
    x = -360,
    fromTop = 490,
    size = 70,
    thickness = 8,
    level = true,
    noElite = true,
    float = true,
    menuWho = "your pet",
    preview = ns.PreviewPetHpRing,
    slash = { "pethp", "pethealth" },
    help = "preview the pet health ring",
    toggleName = "Pet health ring",
    toggleDesc = "A small ring for your pet's health and power.",
    gameBar = "the game's pet frame",
    pageName = "Pet health",
    header = "Pet Health Ring",
    what = "pet health ring",
    intro = "A smaller ring beside yours for your pet: its health round the ring and its focus, energy or mana "
        .. "in a thinner band inside it, with its name. Hidden when you have no pet out. For every class: "
        .. "a mob you've charmed or mind-controlled counts as your pet too.",
    showDesc = "Whenever your pet is out; when you're in combat or it isn't at full health; or only in combat.",
    nameLabel = "Show name and level",
    nameDesc = "Your pet's name, and its level, above the health.",
    portraitLabel = "Use pet portrait as center frame",
    portraitDesc = "Your pet's portrait fills the middle of the ring, behind the numbers, and changes when you "
        .. "summon another. In edit mode and previews your own portrait stands in.",
})

local LAYOUT_NAMES = { down = "Downward", up = "Upward", right = "To the right", left = "To the left" }
local LAYOUT_ORDER = { "down", "up", "right", "left" }

Register({
    key = "party",
    edit = {
        set = function(on)
            for _, ring in ipairs(partyRings) do
                ring.SetEditing(on)
            end
            H.partySelfRing.SetEditing(on and db.partyShowSelf)
        end,
        get = function() return partyRings[1].IsEditing() end,
    },
    title = "Party",
    order = 12.99,
    pageOrder = 5,
    since = "1.6.0",
    show = "always",
    name = true,
    colorMode = "class",
    x = -600,
    fromTop = 200,
    size = 80,
    thickness = 8,
    level = true,
    noElite = true,
    click = {
        "Click to target",
        "Left-click a member's ring to target them, as on their party frame; with a spell waiting for a target, "
            .. "it's cast on them. Off: left clicks go through to the world. In combat the rings stay clickable "
            .. "where they were when the fight started.",
    },
    menuWho = "that party member",
    preview = ns.PreviewPartyRings,
    slash = { "party" },
    help = "preview the party rings",
    toggleName = "Party rings",
    toggleDesc = "A ring for each member of your party: health and power, clickable like their frames.",
    gameBar = "the game's party frames",
    pageName = "Party",
    header = "Party Rings",
    what = "party rings",
    intro = "A ring for each of the other four in your party: health round the ring in their class color, and mana, "
        .. "rage or energy in a thinner band inside it, with the name. Left-click one to target them, right-click "
        .. "for their menu. The four share these settings and move together: drag any of them.",
    showDesc = "Whenever you're in a party; when you're in combat or they aren't at full health; or only in combat.",
    nameLabel = "Show names",
    nameDesc = "The member's name inside the ring, above the health, when the name line is off.",
    portraitLabel = "Use portraits as center frames",
    portraitDesc = "Each member's portrait fills the middle of their ring, behind the numbers. In edit mode and "
        .. "previews your own portrait stands in.",
    fxText = {
        Incoming = "While someone is casting a heal on a member, the part of the band it should fill shows ahead of "
            .. "their health, with the expected amount (+450) in the middle. Its color is under Colors.",
        Range = "A ring dims while that member is out of range of your heals and buffs (or 28 yards, out of combat only, for classes with none).",
        Pending = "A gold glow while someone is resurrecting that member, or a purple portal swirling round the ring while "
            .. "they have a summon waiting. It closes in a flash when they accept.",
        Cure = "A glow round the ring in the debuff's type color (blue magic, green poison, purple curse, brown "
            .. "disease) while that member has a debuff you can remove.",
    },
    extra = {
        Layout = "down", -- which way the rings go from the first: down, up, right, left
        Gap = 22, -- px between them
        ShowSelf = false, -- your own ring first among them
        InRaid = false, -- show them in a raid too (the rest of your own group)
    },
    outline = true,
    line = { on = true, side = "right", length = 70, thickness = 8 },
    boxes = function(O)
        local outline, outlineColor = OutlineOptions(
            O,
            "party",
            4,
            "Outline your target",
            "An outline round the ring and name line of the member you're targeting."
        )
        local party = O.Box(2.05, "Party", {
            layout = O.Select(
                1,
                "partyLayout",
                "Direction",
                LAYOUT_NAMES,
                LAYOUT_ORDER,
                "Which way the rings line up from the first member's."
            ),
            gap = O.Range(2, "partyGap", "Spacing", 0, 120, 2, "Space between the rings, in pixels."),
            raid = O.Toggle(
                3,
                "partyInRaid",
                "Show in raids",
                "In a raid, show the rings for the rest of your own raid group. Off: they hide in a raid."
            ),
            self = O.Toggle(
                3.5,
                "partyShowSelf",
                "Show self",
                "Your own ring with the party's, in the first spot; the others move along one. It shows while "
                    .. "you're in a group, whether or not your own health ring is on.",
                function() H.partySelfRing.SetEditing(partyRings[1].IsEditing() and db.partyShowSelf) end
            ),
            outline = outline,
            outlineColor = outlineColor,
        })
        return { layout = party }
    end,
})
