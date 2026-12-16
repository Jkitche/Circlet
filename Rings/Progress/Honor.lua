-- Circlet: Honor ring: your progress to the next PvP rank, and honor as you earn it.
local _, ns = ...
local Fresh = ns.Fresh

local CreateProgressRing, IsSecret, Clean, SafeCall, db = ns.CreateProgressRing, ns.IsSecret, ns.Clean, ns.SafeCall, ns.db

---------------------------------------------------------------------------
-- Honor ring
---------------------------------------------------------------------------
-- The classic honor system: UnitPVPRank gives your rank (0 = none, 5-18 = ranks 1-14),
-- GetPVPRankProgress how far you are through it toward the next (0-1), and
-- GetPVPThisWeekStats the kills and honor you've earned this week. Rank progress only moves
-- at the weekly reset, so the ring:
--   * pops up when you earn honor, showing "+N honor" over your rank progress, with the
--     week's total under it;
--   * after a reset (seen at login), fills from where your progress was to where it is now,
--     "Now Sergeant!" when you ranked up, or drains when you lost ground.
-- Progress is remembered per character in db.honorLast.

local RANK_ICON = "Interface\\PvPRankBadges\\PvPRank%02d"
local GAIN_COLOR = { r = 1, g = 0.82, b = 0.25 }
local LOSS_COLOR = { r = 0.90, g = 0.25, b = 0.20 }

local function Num(v)
    v = Clean(v)
    return type(v) == "number" and v or nil
end

-- Rank number 0-14 (0: no rank yet), or nil if this client can't tell.
local function Rank()
    local id = Num(SafeCall(UnitPVPRank, "player"))
    if not id then return nil end
    return id >= 5 and id - 4 or 0
end

-- Each faction's rank titles, for when the game won't say (and for previews).
local RANK_NAMES = {
    Alliance = { "Private", "Corporal", "Sergeant", "Master Sergeant", "Sergeant Major", "Knight",
        "Knight-Lieutenant", "Knight-Captain", "Knight-Champion", "Lieutenant Commander", "Commander",
        "Marshal", "Field Marshal", "Grand Marshal" },
    Horde = { "Scout", "Grunt", "Sergeant", "Senior Sergeant", "First Sergeant", "Stone Guard",
        "Blood Guard", "Legionnaire", "Centurion", "Champion", "Lieutenant General", "General",
        "Warlord", "High Warlord" },
}

local function RankName(rank)
    if rank and rank >= 1 and GetPVPRankInfo then
        local name = Clean(SafeCall(GetPVPRankInfo, rank + 4, "player"))
        if type(name) == "string" and name ~= "" then return name end
    end
    if rank == 0 then return "No rank" end
    local faction = Clean(SafeCall(UnitFactionGroup, "player"))
    local names = RANK_NAMES[faction] or RANK_NAMES.Alliance
    return rank and (names[rank] or ("Rank " .. rank)) or "?"
end

-- Progress through the current rank, as a whole percent, or nil.
local function Progress()
    local p = Num(GetPVPRankProgress and SafeCall(GetPVPRankProgress))
    if not p then return nil end
    return math.floor(math.max(0, math.min(1, p)) * 100 + 0.5)
end

-- This week's honorable kills and honor.
local function Week()
    if not GetPVPThisWeekStats then return nil end
    local hk, honor = SafeCall(GetPVPThisWeekStats)
    return Num(hk), Num(honor)
end

-- Horde red, Alliance blue (or the one color picked in the options).
local FACTION_COLORS = {
    Horde = { r = 0.85, g = 0.20, b = 0.15 },
    Alliance = { r = 0.25, g = 0.50, b = 1.00 },
}
local function Color()
    if db.honorFaction then
        local faction = Clean(SafeCall(UnitFactionGroup, "player"))
        if FACTION_COLORS[faction] then return FACTION_COLORS[faction] end
    end
    return db.honorColors.fill
end

local function NextLabel(rank)
    if not rank then return nil end
    if rank >= 14 then return "Top rank" end
    return "Next: " .. RankName(rank + 1)
end

local honorRing = CreateProgressRing({
    key = "honor",
    samples = function()
        return {
            { id = "edit-h1", name = RankName(3), rank = 3, from = 42, to = 42, max = 100, percent = true,
              gainText = "+45 honor", label = "1,230 this week" },
            { id = "edit-h2", name = RankName(4), rank = 4, from = 0, to = 18, max = 100, percent = true,
              change = "up", editTime = 4 },
            { id = "edit-h3", name = RankName(3), rank = 3, from = 60, to = 52, max = 100, percent = true },
        }
    end,
    icon = function(e)
        if not db.honorIcons or not e.rank or e.rank < 1 then return nil end
        local loss = e.to < e.from
        local icon = Fresh("honor:icon") -- (refilled each frame: see ns.Fresh)
        icon.texture, icon.color, icon.celebrate = string.format(RANK_ICON, e.rank), loss and LOSS_COLOR or Color(), e.change == "up"
        return icon
    end,
    style = function(e, finished)
        local c = Color()
        local label = e.label or NextLabel(e.rank)
        if finished and e.change == "up" then
            label = "Now " .. e.name .. "!"
        elseif finished and e.change == "down" then
            label = "Dropped to " .. e.name
        end
        local lc = (e.change == "up" and GAIN_COLOR) or (e.to < e.from and LOSS_COLOR) or c
        local s = Fresh("honor:style") -- (refilled each frame: see ns.Fresh)
        s.fill, s.rank, s.label, s.labelColor = c, c, label, lc
        return s
    end,
})

-- Who's playing: per-character progress.
local function CharKey()
    local name, realm = UnitName("player"), GetRealmName and GetRealmName() or ""
    if IsSecret(name) or not name then return nil end
    return name .. "-" .. (realm or "")
end

local weekHonor -- this week's honor at the last read, for the gain
local checked = false

-- At login: has the weekly reset moved your rank progress?
local function CheckRank()
    local rank, prog, key = Rank(), Progress(), CharKey()
    if not (rank and prog and key) then return end
    local last = db.honorLast[key]
    db.honorLast[key] = { rank = rank, progress = prog }
    if not last or (last.rank == rank and last.progress == prog) then return end
    local e = { id = "honor-rank", name = RankName(rank), rank = rank, to = prog, max = 100, percent = true }
    if rank > last.rank then
        e.from, e.change = 0, "up"
        e.gainText = "Rank " .. rank
    elseif rank < last.rank then
        e.from, e.change = 100, "down"
        e.gainText = "Rank " .. rank
    else
        e.from = last.progress
    end
    honorRing.Queue(e)
end

-- Honor earned: the gain over your rank progress, the week's total under it.
local function CheckHonor()
    local _, honor = Week()
    if not honor then return end
    local was = weekHonor
    weekHonor = honor
    if not was or honor <= was then return end -- first read, or the weekly reset
    if not db.honorGains then return end
    local rank, prog = Rank(), Progress() or 0
    if ns.SessionAdd then ns.SessionAdd("honor", nil, honor - was) end
    honorRing.Queue({
        id = "honor-gain",
        name = RankName(rank),
        rank = rank,
        from = prog,
        to = prog,
        max = 100,
        percent = true,
        gainText = "+" .. BreakUpLargeNumbers(honor - was) .. " honor",
        label = BreakUpLargeNumbers(honor) .. " this week",
    })
end

local queued = false
local function QueueCheck()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        if not CircletDB then return end
        if not checked then
            checked = true
            CheckRank()
        end
        CheckHonor()
    end)
end

ns.Listen({
    "PLAYER_ENTERING_WORLD",
    "PLAYER_PVP_KILLS_CHANGED",
    "PLAYER_PVP_RANK_CHANGED",
    "CHAT_MSG_COMBAT_HONOR_GAIN",
    "HONOR_CURRENCY_UPDATE",
}, function(event)
    if event == "PLAYER_PVP_RANK_CHANGED" then checked = false end
    QueueCheck()
end)

local function PreviewHonorRing()
    honorRing.Preview({
        { id = -21, name = RankName(3), rank = 3, from = 42, to = 42, max = 100, percent = true,
          gainText = "+45 honor", label = "1,230 this week" },
        { id = -22, name = RankName(4), rank = 4, from = 0, to = 18, max = 100, percent = true,
          change = "up", gainText = "Rank 4" },
        { id = -23, name = RankName(3), rank = 3, from = 60, to = 52, max = 100, percent = true },
    })
end

ns.PreviewHonorRing = PreviewHonorRing
ns.honorRing = honorRing

---------------------------------------------------------------------------
-- Registration (see Core/Registry.lua)
---------------------------------------------------------------------------
ns.RegisterRing({
    key = "honor",
    name = "Honor",
    order = 1.5,
    since = "1.6.0",
    iconBg = true,
    ring = honorRing,
    preview = PreviewHonorRing,
    slash = { "honor", "pvp" },
    help = "preview the honor ring",
    toggle = { "Honor ring", "Shows your progress to the next PvP rank as you earn honor." },
    defaults = {
        honorEnabled = true,
        honorAfterCombat = true,
        honorShowDelta = false,
        honorGains = true, -- pop up as honor comes in (not only when rank progress moves)
        honorIcons = true, -- the rank insignia as a badge on the ring
        honorSize = 120,
        honorThickness = 12,
        honorOpacity = 100, -- percent
        honorX = 340,
        honorFromTop = 50,
        honorHold = 3,
        honorStyle = "smooth",
        honorBorder = 2,
        honorFaction = true, -- Horde red, Alliance blue
        honorColors = { fill = { r = 0.85, g = 0.65, b = 0.20 } },
        honorLast = {}, -- per character: { rank, progress } at the last login
    },
    page = {
        folder = "progress",
        order = 6,
        build = function(O)
            local Toggle, Color, Box = O.Toggle, O.Color, O.Box
            local RingTab, MergeTop, TopRow, SizeBox = O.RingTab, O.MergeTop, O.TopRow, O.SizeBox
            return RingTab(
                6,
                "Honor",
                "Honor Ring",
                "A donut showing how far you are toward your next PvP rank. It pops up as you earn honor, "
                    .. "and after the weekly reset fills to your new standing.",
                MergeTop(
                    TopRow(
                        "honor",
                        "honor ring",
                        PreviewHonorRing,
                        "Show examples: earning honor, ranking up, and losing ground. Also /circ honor."
                    ),
                    {
                        general = Box(2, "General", {
                            enabled = Toggle(
                                1,
                                "honorEnabled",
                                "Show honor ring",
                                "Pop up with your rank progress when you earn honor or it changes."
                            ),
                            gains = Toggle(
                                2,
                                "honorGains",
                                "Show honor gains",
                                "Pop up each time you earn honor, with this week's total. Off: only when your rank "
                                    .. "progress moves at the weekly reset."
                            ),
                            afterCombat = Toggle(
                                3,
                                "honorAfterCombat",
                                "Wait until combat ends",
                                "Hold honor earned in a fight and show it once combat ends."
                            ),
                            icons = Toggle(
                                4,
                                "honorIcons",
                                "Show rank insignia",
                                "Your rank's insignia as a round badge on the ring."
                            ),
                        }),
                        colors = Box(3, "Colors", {
                            faction = Toggle(
                                1,
                                "honorFaction",
                                "Color by faction",
                                "Horde red, Alliance blue. Turn off to pick one color yourself."
                            ),
                            fill = Color(
                                2,
                                "honorColors",
                                "fill",
                                "Ring color",
                                "The fill's color when Color by faction is off.",
                                { disabled = function() return db.honorFaction end }
                            ),
                        }),
                        size = SizeBox(4, "honor", "honor ring", "Offset from the center of the screen."),
                    }
                )
            )
        end,
    },
})
