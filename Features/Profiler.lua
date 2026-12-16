-- Circlet: The profiler: where Circlet's time and memory go, ring by ring.
local ADDON_NAME, ns = ...

local Print = ns.Print

---------------------------------------------------------------------------
-- Measuring
---------------------------------------------------------------------------
-- While the profiler window is open, each ring's per-frame drawing (every OnUpdate and
-- OnEvent script on the frames in its holder) and each file's event handlers (ns.Listen)
-- are timed and their memory use counted. Closing the window puts everything back as it
-- was, so nothing is measured (or slowed) the rest of the time.
--
-- Memory per part is what it allocates: new tables, strings and closures, which the game's
-- garbage collector frees later. Steady allocation is what makes an addon's memory climb
-- between collections. What Circlet holds right now is the game's own figure for it.

local Clock = debugprofilestop or function() return GetTime() * 1000 end
local function Heap() return collectgarbage("count") end

local P = { on = false } -- the session
local sections = {} -- by name: { name, kind, time, calls, mem, peak, events = { [event] = ms } }

local function Section(name, kind)
    local s = sections[name]
    if not s then
        s = { name = name, kind = kind, time = 0, calls = 0, mem = 0, peak = 0, events = {} }
        sections[name] = s
    end
    return s
end

local function Record(s, dt, dm, event)
    s.time = s.time + dt
    s.calls = s.calls + 1
    if dt > s.peak then s.peak = dt end
    if dm > 0 then s.mem = s.mem + dm end -- (negative: the collector ran mid-way; not counted)
    if event then s.events[event] = (s.events[event] or 0) + dt end
end

-- ns.Listen's handlers come through here while profiling: by the file that listens.
function P.Event(source, event, handler, ...)
    local s = Section(source, "events")
    local m0, t0 = Heap(), Clock()
    handler(event, ...)
    Record(s, Clock() - t0, Heap() - m0, event)
end

-- "Interface/AddOns/Circlet/Rings/Combat/Swing.lua:12: in ..." -> "Rings/Combat/Swing"
function P.SourceOf(stack)
    if type(stack) ~= "string" then return "Other" end
    return stack:match("[Cc]irclet[\\/](.-)%.lua") or "Other"
end

-- The rings' frames: each script wrapped in one that times it, found again every second
-- (rings start and stop their OnUpdate as they need it, which replaces the wrapper).
local SCRIPTS = { "OnUpdate", "OnEvent" }
local wrapped = {} -- frame -> { [script] = { orig, wrap } }

local function Wrap(frame, script, s)
    if frame.IsProtected and frame:IsProtected() then return end
    local ok, cur = pcall(frame.GetScript, frame, script)
    if not ok or not cur then return end
    local w = wrapped[frame] and wrapped[frame][script]
    if w and w.wrap == cur then return end
    local orig = cur
    local function wrap(...)
        local m0, t0 = Heap(), Clock()
        orig(...)
        Record(s, Clock() - t0, Heap() - m0, script == "OnEvent" and select(2, ...) or nil)
    end
    wrapped[frame] = wrapped[frame] or {}
    wrapped[frame][script] = { orig = orig, wrap = wrap }
    frame:SetScript(script, wrap)
end

local function Walk(frame, s, depth)
    for _, script in ipairs(SCRIPTS) do
        if frame.HasScript and frame:HasScript(script) then Wrap(frame, script, s) end
    end
    if depth < 12 and frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            Walk(child, s, depth + 1)
        end
    end
end

local function RingLabel(key)
    local def = ns.FindRing(key)
    return def and def.name or key
end

local function WalkAll()
    for key, holder in pairs(ns.RingHolders and ns.RingHolders() or {}) do
        Walk(holder, Section(RingLabel(key), "ring"), 0)
    end
end

local function Unwrap()
    for frame, scripts in pairs(wrapped) do
        for script, w in pairs(scripts) do
            local ok, cur = pcall(frame.GetScript, frame, script)
            if ok and cur == w.wrap then frame:SetScript(script, w.orig) end
        end
    end
    wrapped = {}
end

local function Reset()
    sections = {}
    P.started, P.frames = GetTime(), 0
end

local function Start()
    if P.on then return end
    Reset()
    P.on = true
    ns.prof = P
    WalkAll()
end

local function Stop()
    if not P.on then return end
    P.on = false
    ns.prof = nil
    Unwrap()
end

---------------------------------------------------------------- the game's own figures
local memKB, memAt = 0, -10
-- Circlet's memory now (KB), asked of the game at most every two seconds (asking walks
-- every addon's memory, so it isn't free).
local function AddonMemory(fresh)
    local now = GetTime()
    if (fresh or now - memAt >= 2) and UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
        local ok, kb = pcall(GetAddOnMemoryUsage, ADDON_NAME)
        if ok and type(kb) == "number" then memKB = kb end
        memAt = now
    end
    return memKB
end

-- The game's add-on profiler (newer clients): Circlet's recent time per frame (ms), and its
-- share of all add-ons'. nil where the game doesn't have it.
local function AddonCPU()
    local AP = C_AddOnProfiler
    local M = Enum and Enum.AddOnProfilerMetric
    if not (AP and M and AP.GetAddOnMetric) then return nil end
    if AP.IsEnabled then
        local ok, on = pcall(AP.IsEnabled)
        if ok and not on then return nil end
    end
    local metric = M.RecentAverageTime or M.SessionAverageTime
    local ok, mine = pcall(AP.GetAddOnMetric, ADDON_NAME, metric)
    if not ok or type(mine) ~= "number" then return nil end
    local all
    if AP.GetOverallMetric then
        local ok2, v = pcall(AP.GetOverallMetric, metric)
        if ok2 and type(v) == "number" and v > 0 then all = v end
    end
    return mine, all and mine / all or nil
end

-- Frees what nothing uses any more; returns Circlet's memory before and after (KB).
local function Collect()
    local before = AddonMemory(true)
    pcall(collectgarbage, "collect")
    return before, AddonMemory(true)
end

local function KB(kb)
    if kb >= 1024 then return string.format("%.1f MB", kb / 1024) end
    return string.format("%.0f KB", kb)
end

-- Two lines for the options page: memory and time, as the game sees them.
local function Summary()
    local mem = AddonMemory()
    local line1 = "Memory: |cffffffff" .. KB(mem) .. "|r held by Circlet  ·  all add-ons and the UI: |cffffffff"
        .. KB(Heap()) .. "|r"
    local ms, share = AddonCPU()
    local line2
    if ms then
        line2 = string.format("Time: |cffffffff%.2f ms|r a frame", ms)
            .. (share and string.format("  ·  |cffffffff%.0f%%|r of all add-ons'", share * 100) or "")
    else
        line2 = "Time: open the profiler to measure it (this game client doesn't report it)."
    end
    return line1 .. "\n" .. line2
end

-- The parts, busiest first: { name, kind, ms a second, peak ms, KB a second, calls a second, busiest event }.
local function Rows(by)
    local secs = math.max(0.5, GetTime() - (P.started or GetTime()))
    local rows = {}
    for _, s in pairs(sections) do
        if s.calls > 0 then
            local top, topT = nil, 0
            for e, t in pairs(s.events) do
                if t > topT then top, topT = e, t end
            end
            rows[#rows + 1] = {
                name = s.name,
                kind = s.kind,
                ms = s.time / secs,
                peak = s.peak,
                kb = s.mem / secs,
                calls = s.calls / secs,
                event = top,
            }
        end
    end
    local key = by == "mem" and "kb" or "ms"
    table.sort(rows, function(a, b)
        if a[key] ~= b[key] then return a[key] > b[key] end
        return a.name < b.name
    end)
    return rows, secs
end

---------------------------------------------------------------------------
-- The profiler window
---------------------------------------------------------------------------
local W = ns.W
local HEADER, FOOTER, ROW = 52, 50, 20
local WIN_W, WIN_H = 700, 470
local COLS = {
    { key = "name", text = "Part", x = 0, w = 210, left = true },
    { key = "ms", text = "Time ms/s", x = 210, w = 80, sort = "cpu" },
    { key = "peak", text = "Peak ms", x = 290, w = 70 },
    { key = "kb", text = "Memory KB/s", x = 360, w = 95, sort = "mem" },
    { key = "calls", text = "Calls/s", x = 455, w = 65 },
    { key = "event", text = "Busiest event", x = 532, w = 130, left = true },
}
local frame

local function Fmt(col, r)
    local v = r[col.key]
    if col.key == "name" then
        return (r.kind == "events" and "|cff9fb4d0" or "|cffffffff") .. v .. "|r"
    elseif col.key == "event" then
        return v and ("|cff9a9a9a" .. v .. "|r") or ""
    elseif col.key == "calls" then
        return string.format("%.0f", v)
    elseif col.key == "kb" then
        return string.format(v >= 10 and "%.0f" or "%.1f", v)
    end
    return string.format("%.2f", v)
end

-- Heat: the busier, the warmer (by share of the top row).
local function Heat(v, top)
    local f = top > 0 and math.min(1, v / top) or 0
    return 1, 1 - 0.55 * f, 1 - 0.8 * f
end

local function Render()
    if not frame or not frame:IsShown() then return end
    local rows, secs = Rows(frame.sort)
    local topMs, topKb = 0, 0
    local sumMs, sumKb = 0, 0
    for _, r in ipairs(rows) do
        topMs, topKb = math.max(topMs, r.ms), math.max(topKb, r.kb)
        sumMs, sumKb = sumMs + r.ms, sumKb + r.kb
    end
    for i, r in ipairs(rows) do
        local line = frame.lines[i]
        if not line then
            line = CreateFrame("Frame", nil, frame.list.child)
            line:SetHeight(ROW)
            line:SetPoint("TOPLEFT", frame.list.child, "TOPLEFT", 0, -(i - 1) * ROW)
            line:SetPoint("RIGHT", frame.list.child, "RIGHT")
            line.bg = W.Solid(line, "BACKGROUND", 1, 1, 1, i % 2 == 0 and 0.03 or 0)
            line.bg:SetAllPoints()
            line.cells = {}
            for c, col in ipairs(COLS) do
                local fs = W.Text(line, 11, 0.9, 0.9, 0.9)
                fs:SetWordWrap(false)
                fs:SetWidth(col.w - 8)
                fs:SetJustifyH(col.left and "LEFT" or "RIGHT")
                fs:SetPoint("LEFT", line, "LEFT", 8 + col.x, 0)
                line.cells[c] = fs
            end
            frame.lines[i] = line
        end
        for c, col in ipairs(COLS) do
            local fs = line.cells[c]
            fs:SetText(Fmt(col, r))
            if col.key == "ms" then
                fs:SetTextColor(Heat(r.ms, topMs))
            elseif col.key == "kb" then
                fs:SetTextColor(Heat(r.kb, topKb))
            end
        end
        line:Show()
    end
    for i = #rows + 1, #frame.lines do
        frame.lines[i]:Hide()
    end
    frame.list.child:SetHeight(math.max(1, #rows * ROW))
    frame.list:Update()
    frame.empty:SetShown(#rows == 0)

    local fps = P.frames / math.max(0.5, secs)
    frame.summary:SetText(
        string.format(
            "Circlet holds |cffffffff%s|r  ·  measured: |cffffffff%.2f ms|r a frame, |cffffffff%s|r allocated a second  ·  %ds",
            KB(AddonMemory()),
            fps > 0 and sumMs / fps or 0,
            KB(sumKb),
            math.floor(secs)
        )
    )
    for _, h in ipairs(frame.heads) do
        local on = h.col.sort and h.col.sort == frame.sort
        h.fs:SetTextColor(on and 1 or W.HEADING[1], on and 0.82 or W.HEADING[2], on and 0 or W.HEADING[3])
    end
end

local function Build()
    frame = CreateFrame("Frame", "CircletProfilerFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate")
    frame:SetSize(WIN_W, WIN_H)
    frame:SetFrameStrata("DIALOG")
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame:Hide()
    local skin = ns.SkinPanel(frame, { header = HEADER, footer = FOOTER })
    W.ThemePanel(frame, skin, HEADER, FOOTER)
    table.insert(UISpecialFrames, "CircletProfilerFrame") -- Esc closes it

    frame.title = W.Text(frame, 20, 1, 1, 1, "OVERLAY", W.TITLE_FONT)
    frame.title:SetPoint("TOPLEFT", skin.logo or frame, skin.logo and "TOPRIGHT" or "TOPLEFT", 12, skin.logo and 0 or -14)
    frame.title:SetText("Profiler")
    frame.subtitle = W.Text(frame, 12, W.MUTED[1], W.MUTED[2], W.MUTED[3])
    frame.subtitle:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 1, -4)
    frame.subtitle:SetText("Where Circlet's time and memory go, measured while this window is open.")
    frame.close = W.CloseButton(frame, function() frame:Hide() end)
    frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -11, -11)

    -- Column headings (Time and Memory sort when clicked).
    frame.heads = {}
    local top = -(HEADER + 12)
    for _, col in ipairs(COLS) do
        local h = CreateFrame("Button", nil, frame)
        h:SetSize(col.w, 18)
        h:SetPoint("TOPLEFT", frame, "TOPLEFT", 16 + col.x, top)
        h.fs = W.Text(h, 11, W.HEADING[1], W.HEADING[2], W.HEADING[3])
        h.fs:SetPoint(col.left and "LEFT" or "RIGHT", h, col.left and "LEFT" or "RIGHT", col.left and 8 or 0, 0)
        h.fs:SetText(col.text:upper())
        h.col = col
        if col.sort then
            h:SetScript("OnClick", function()
                frame.sort = col.sort
                Render()
            end)
        end
        frame.heads[#frame.heads + 1] = h
    end

    local box = CreateFrame("Frame", nil, frame)
    box:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, top - 22)
    box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, FOOTER + 34)
    box.bg = W.Solid(box, "BACKGROUND", 0.045, 0.035, 0.04, 1)
    box.bg:SetAllPoints()
    box.border = W.Border(box, 0.28, 0.22, 0.21, 1)
    frame.list = W.ScrollArea(box)
    frame.list:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    frame.list:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    frame.list.child:SetWidth(WIN_W - 34)
    frame.lines = {}
    frame.empty = W.Text(box, 12, 0.6, 0.58, 0.6)
    frame.empty:SetPoint("CENTER")
    frame.empty:SetText("Measuring... (rings that aren't doing anything don't show up)")

    frame.summary = W.Text(frame, 11, 0.8, 0.8, 0.82)
    frame.summary:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, FOOTER + 12)
    frame.summary:SetPoint("RIGHT", frame, "RIGHT", -18, 0)
    frame.summary:SetJustifyH("LEFT")

    frame.note = W.Text(frame, 11, 0.6, 0.58, 0.6)
    frame.note:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 19)
    frame.note:SetWordWrap(false)
    frame.note:SetText("Memory KB/s is garbage made: the game frees it later.")

    frame.collect = W.Button(frame, 120, 28, "Free memory", function()
        local before, after = Collect()
        Print(string.format("Freed %s: Circlet now holds %s (was %s).", KB(math.max(0, before - after)), KB(after), KB(before)))
        Render()
    end)
    frame.collect:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 11)
    frame.reset = W.Button(frame, 90, 28, "Reset", function()
        Reset()
        Render()
    end)
    frame.reset:SetPoint("RIGHT", frame.collect, "LEFT", -8, 0)
    frame.reset:SetAccent()
    frame.note:SetPoint("RIGHT", frame.reset, "LEFT", -12, 0)

    frame.sort = "cpu"
    local acc, walkAcc = 0, 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        P.frames = (P.frames or 0) + 1
        acc, walkAcc = acc + elapsed, walkAcc + elapsed
        if walkAcc >= 1 then
            walkAcc = 0
            WalkAll()
        end
        if acc >= 0.5 then
            acc = 0
            Render()
        end
    end)
    frame:SetScript("OnShow", function()
        Start()
        Render()
    end)
    frame:SetScript("OnHide", Stop)
end

local function ShowProfiler()
    if not frame then Build() end
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

-- The options page's figures, kept current while it's the page shown.
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(1, function()
        local UI = ns.OptionsUI
        if UI and UI.win and UI.win:IsShown() and UI.current == "profiler" and UI.Refresh then UI.Refresh() end
    end)
end

-- /circ profiler (/circ profile is profiles)
ns.RegisterCommand({ "profiler", "perf", "cpu", "mem" }, function() ShowProfiler() end,
    "where Circlet's time and memory go", "profiler")

-- Shared with the options page (and the tests).
ns.ShowProfiler = ShowProfiler
ns.ProfilerSummary = Summary
ns.ProfilerRows = Rows
ns.ProfilerCollect = Collect
ns.Profiler = P
