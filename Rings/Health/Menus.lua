-- Circlet: Health rings: the right-click unit menu on each ring (secure buttons that follow the rings).
local _, ns = ...

local db, SafeCall, Clean = ns.db, ns.SafeCall, ns.Clean
local H = ns.HealthRings
local playerRing = H.playerRing
local targetRing = H.targetRing
local totRing = H.totRing
local petRing = H.petRing

---------------------------------------------------------------- right-click menus
-- The game's own unit menu on right-click, the way unit frames do it: a secure unit button
-- (right-click = togglemenu) over each ring, so the game opens the menu itself and its
-- protected entries (Set Focus...) keep working, with nothing tainted. Secure buttons can't be
-- moved, shown or hidden by addon code in combat, so they aren't the rings' children (a ring can
-- fade and slide freely): out of combat each button follows its ring where it actually is (auto-
-- arrange included) and shows exactly while the ring does; in combat the game shows and hides it
-- itself (a state driver: while the unit exists), where it was when combat started. Left clicks
-- pass through to the world, except on rings with <key>ClickTarget on (yours and the party's),
-- where a left click targets the unit (type1 = target, as on its frame; with a spell waiting for
-- a target, casts it on them). Someone who joins or comes back in the middle of a fight gets
-- a clickable ring too: each party button is handed to the game whether its spot's filled or not.
-- In edit mode the buttons step
-- aside so the rings can be dragged.
local MENU_RINGS = {
    { key = "playerHp", unit = "player", ring = playerRing, name = "CircletPlayerHpMenu" },
    { key = "targetHp", unit = "target", ring = targetRing, name = "CircletTargetHpMenu" },
    { key = "totHp", unit = "targettarget", ring = totRing, name = "CircletTotHpMenu" },
    { key = "petHp", unit = "pet", ring = petRing, name = "CircletPetHpMenu" },
}
MENU_RINGS[#MENU_RINGS + 1] = {
    key = "party0",
    unit = "player",
    ring = H.partySelfRing,
    name = "CircletParty0Menu",
    party = true,
    own = true, -- (your own spot among them: only with partyShowSelf, and in a group)
}
for i, ring in ipairs(H.partyRings) do
    MENU_RINGS[#MENU_RINGS + 1] =
        { key = "party" .. i, unit = "party" .. i, ring = ring, name = "CircletParty" .. i .. "Menu", party = true }
end
local menuDebug = {}

local function MenuButton(m)
    if m.button then return m.button end
    local ok, b = pcall(CreateFrame, "Button", m.name, UIParent, "SecureUnitButtonTemplate")
    if not ok or not b then
        menuDebug[m.key] = "couldn't make the button: " .. tostring(b)
        return nil
    end
    b:SetAttribute("unit", m.unit)
    b:RegisterForClicks("AnyUp")
    b:SetFrameStrata(ns.RING_STRATA)
    b:SetFrameLevel(50)
    b:EnableMouse(true)
    -- The unit's tooltip on hover (<key>Tooltip), as its frame or nameplate gives, kept up to
    -- date while the mouse stays (health, target changing under it...). Over the health or
    -- power band, that band's values instead (<key>ValueTip, ShowValues below).
    local function Show(self)
        if not db[m.key .. "Tooltip"] or not UnitExists(m.unit) or m.zone then return end
        if GameTooltip_SetDefaultAnchor then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
        else
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        end
        GameTooltip:SetUnit(m.unit)
        GameTooltip:Show()
    end
    m.ShowUnitTip = Show
    b:HookScript("OnEnter", function(self)
        self.UpdateTooltip = db[m.key .. "Tooltip"] and Show or nil
        m.zone = nil
        Show(self)
        ns.VitalsHoverStart(m)
    end)
    b:HookScript("OnLeave", function(self)
        self.UpdateTooltip = nil
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        ns.VitalsHoverStop(m)
    end)
    b:Hide()
    m.button = b
    return b
end

local function Wants(m)
    return db[m.key .. "Enabled"]
        and (not m.own or db.partyShowSelf)
        and (db[m.key .. "Menu"] or db[m.key .. "ClickTarget"] or db[m.key .. "Tooltip"] or db[m.key .. "ValueTip"])
        and not m.ring.IsEditing()
end

-- What its clicks do (out of combat only): right = the menu, left = target the unit; a click
-- that does neither passes through to the world.
local function SetClicks(m, b)
    local menu = db[m.key .. "Menu"] and true or false
    local click = db[m.key .. "ClickTarget"] and true or false
    local k = tostring(menu) .. tostring(click)
    if m.clicks == k then return end
    m.clicks = k
    local menuType = menu and "togglemenu" or nil
    local targetType = click and "target" or nil
    b:SetAttribute("*type2", menuType)
    b:SetAttribute("type2", menuType)
    b:SetAttribute("*type1", targetType)
    b:SetAttribute("type1", targetType)
    if b.SetPassThroughButtons then
        if menu and click then
            pcall(b.SetPassThroughButtons, b)
        elseif click then
            pcall(b.SetPassThroughButtons, b, "RightButton")
        elseif menu then
            pcall(b.SetPassThroughButtons, b, "LeftButton")
        else
            pcall(b.SetPassThroughButtons, b, "LeftButton", "RightButton") -- just the tooltip
        end
    end
end

-- Where the ring is: its real center if it has one, else its saved spot.
local function RingSpot(m)
    local f = m.ring.frame
    -- A party ring that isn't up may never have been drawn, or been moved since: its saved size
    -- and spot, where it'll appear when someone joins.
    local placed = not m.party or f:IsVisible()
    local size = placed and f:GetWidth()
    if not size or size <= 0 then size = tonumber(db[m.key .. "Size"]) or 110 end
    local x, y = f:GetCenter()
    if x and y and placed then
        local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        return "BOTTOMLEFT", x * k, y * k, size * k
    end
    return "TOP", tonumber(db[m.key .. "X"]) or 0, -((tonumber(db[m.key .. "FromTop"]) or 0) + size / 2), size
end

local function PlaceMenu(m, b)
    local rel, x, y, size = RingSpot(m)
    -- The name line and the name on it are part of the button too.
    local left, right = ns.NameLineReach(m.key)
    local k = string.format("%s:%.1f:%.1f:%.1f:%d:%d", rel, x, y, size, left, right)
    if m.spot == k then return end
    m.spot = k
    b:ClearAllPoints()
    b:SetPoint("CENTER", UIParent, rel, x, y)
    b:SetSize(size, size)
    if b.SetHitRectInsets then b:SetHitRectInsets(-left, -right, 0, 0) end
end

-- Out of combat: follow the ring, shown while it is.
local function SyncMenus()
    if InCombatLockdown and InCombatLockdown() then return end
    for _, m in ipairs(MENU_RINGS) do
        local want = Wants(m)
        local b = (want or m.button) and MenuButton(m)
        if b then
            if m.driver then
                pcall(UnregisterStateDriver, b, "visibility")
                m.driver = nil
            end
            local f = m.ring.frame
            local up = want and f:IsVisible() and f:GetAlpha() > 0.05
            if up then
                SetClicks(m, b)
                PlaceMenu(m, b)
                if not b:IsShown() then b:Show() end
            elseif b:IsShown() then
                b:Hide()
            end
        end
    end
end

-- Combat starting (still allowed to set things up): the game takes over showing them.
local function HandOver()
    if InCombatLockdown and InCombatLockdown() then return end
    for _, m in ipairs(MENU_RINGS) do
        local b = m.button
        if b and Wants(m) then
            SetClicks(m, b)
            PlaceMenu(m, b)
            if RegisterStateDriver then
                local when = "[@" .. m.unit .. ",exists] show; hide"
                if m.own then when = "[group] show; hide" end
                if m.party and not db.partyInRaid then when = "[group:raid] hide; " .. when end
                pcall(RegisterStateDriver, b, "visibility", when)
                m.driver = true
            end
        end
    end
end
ns.Listen({ "PLAYER_REGEN_DISABLED" }, HandOver)
ns.Listen({ "PLAYER_REGEN_ENABLED" }, SyncMenus)

local menuWatch = CreateFrame("Frame")
menuWatch.t = 0
menuWatch:SetScript("OnUpdate", function(self, elapsed)
    self.t = self.t + elapsed
    if self.t < 0.1 or not CircletDB then return end
    self.t = 0
    SyncMenus()
end)

---------------------------------------------------------------- values on mouse-over
-- Over a ring's health or power band (<key>ValueTip), a small panel by the cursor with that
-- band's name, current / max and percentage; elsewhere on the ring the unit's tooltip, as
-- before. The ring's button covers the whole ring, so the band under the cursor is found from
-- its distance to the ring's centre (frame.geom: the health band; frame.vit.g2: the power
-- band, while one's drawn). WoW Forever hides the values from addons (even your own, in
-- combat), so hidden ones are handed straight to the panel's text (SetFormattedText takes
-- them), never added up or compared. A panel of our own rather than the game's tooltip, which
-- sizes itself by measuring its text, and hidden text can't be measured.
local IsSecret, CleanNumber = ns.IsSecret, ns.CleanNumber
local HP_COLOR = { r = 0.35, g = 0.95, b = 0.35 }

local function Readable(...)
    for i = 1, select("#", ...) do
        local x = select(i, ...)
        if type(x) ~= "number" or IsSecret(x) then return false end
    end
    return true
end

local function Comma(n)
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(math.floor(n)) end
    return tostring(math.floor(n))
end

local tip
local function Tip()
    if tip then return tip end
    local ok, f = pcall(CreateFrame, "Frame", nil, UIParent, "BackdropTemplate")
    if not ok then f = CreateFrame("Frame", nil, UIParent) end
    f:SetFrameStrata("TOOLTIP")
    f:SetSize(150, 58)
    f:SetClampedToScreen(true)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        f:SetBackdropColor(0.04, 0.04, 0.06, 0.92)
        f:SetBackdropBorderColor(0.6, 0.6, 0.65, 1)
    end
    local function Line(font, y)
        local fs = f:CreateFontString(nil, "OVERLAY", font)
        fs:SetPoint("TOPLEFT", f, "TOPLEFT", 10, y)
        fs:SetPoint("RIGHT", f, "RIGHT", -10, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    f.title = Line("GameFontNormal", -9)
    f.value = Line("GameFontHighlight", -25)
    f.pct = Line("GameFontHighlightSmall", -40)
    f:Hide()
    tip = f
    return f
end

-- Which band is under the cursor on m's ring: "hp", "pw" or nil.
local function Zone(m)
    local f = m.ring.frame
    local g = f.geom
    if not (g and g.R and g.R > 0 and f:IsVisible()) then return nil end
    local cx, cy = f:GetCenter()
    if not cx then return nil end
    local sc = f:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    local dx, dy = mx / sc - cx, my / sc - cy
    local r = math.sqrt(dx * dx + dy * dy)
    local margin = 2 -- the bands' borders, and a little slack
    if math.abs(r - g.R) <= g.T / 2 + margin then return "hp" end
    local v = f.vit
    local g2 = v and v.layoutKey and v.g2 -- (layoutKey: a power band is drawn)
    if g2 and g2.R and math.abs(r - g2.R) <= g2.T / 2 + margin then return "pw" end
    return nil
end

-- Fills the panel for m's unit and band ("hp" or "pw").
local function FillTip(m, zone)
    local f = Tip()
    local CURVE_100 = CurveConstants and CurveConstants.ScaleTo100 -- the hidden % as 0-100
    local unit = m.unit
    local cur, max, pct, color, title
    if zone == "hp" then
        title, color = "Health", HP_COLOR
        cur, max = SafeCall(UnitHealth, unit), SafeCall(UnitHealthMax, unit)
        if type(UnitHealthPercent) == "function" and CURVE_100 then
            pct = SafeCall(UnitHealthPercent, unit, false, CURVE_100)
        end
    else
        local ptype, token = SafeCall(UnitPowerType, unit)
        ptype, token = CleanNumber(ptype), Clean(token)
        title = (token and _G[token]) or "Power"
        color = (token and PowerBarColor and PowerBarColor[token]) or { r = 0.4, g = 0.6, b = 1 }
        cur, max = SafeCall(UnitPower, unit, ptype), SafeCall(UnitPowerMax, unit, ptype)
        if type(UnitPowerPercent) == "function" and CURVE_100 then
            pct = SafeCall(UnitPowerPercent, unit, ptype, false, CURVE_100)
        end
    end
    f.title:SetText(title)
    f.title:SetTextColor(color.r, color.g, color.b)
    if zone == "hp" and Clean(SafeCall(UnitIsDeadOrGhost, unit)) then
        f.value:SetText(Clean(SafeCall(UnitIsGhost, unit)) and "Ghost" or "Dead")
        f.pct:SetText("")
        return
    end
    if Readable(cur, max) then
        f.value:SetText(Comma(cur) .. " / " .. Comma(max))
        f.pct:SetText(max > 0 and string.format("%d%%", math.floor(cur / max * 100 + 0.5)) or "")
        return
    end
    -- Hidden: straight onto the font strings, as they are.
    if not pcall(f.value.SetFormattedText, f.value, "%s / %s", cur, max) then
        if not pcall(f.value.SetFormattedText, f.value, "%s", cur) then f.value:SetText("?") end
    end
    if pct == nil or not pcall(f.pct.SetFormattedText, f.pct, "%d%%", pct) then f.pct:SetText("") end
end

local hovered -- the menu ring the mouse is on
local hoverWatch = CreateFrame("Frame")
hoverWatch:Hide()
hoverWatch:SetScript("OnUpdate", function(self, elapsed)
    local m = hovered
    if not m or not m.button or not m.button:IsVisible() then
        ns.VitalsHoverStop(m)
        return
    end
    local zone = db[m.key .. "ValueTip"] and Clean(SafeCall(UnitExists, m.unit)) and Zone(m) or nil
    if zone ~= m.zone then
        m.zone = zone
        self.t = 1 -- refresh now
        if zone then
            if GameTooltip:IsOwned(m.button) then GameTooltip:Hide() end
        else
            Tip():Hide()
            if m.ShowUnitTip then m.ShowUnitTip(m.button) end
        end
    end
    if not zone then return end
    local f = Tip()
    local mx, my = GetCursorPosition()
    local sc = UIParent:GetEffectiveScale()
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", mx / sc + 16, my / sc + 12)
    self.t = (self.t or 0) + elapsed
    if self.t >= 0.1 then
        self.t = 0
        FillTip(m, zone)
    end
    f:Show()
end)

function ns.VitalsHoverStart(m)
    hovered = m
    hoverWatch.t = 1
    hoverWatch:Show()
end

function ns.VitalsHoverStop(m)
    if m then m.zone = nil end
    if not m or hovered == m then
        hovered = nil
        hoverWatch:Hide()
        if tip then tip:Hide() end
    end
end

-- /circ menudebug: where the menu buttons are and what they'd do.
ns.RegisterCommand({ "menudebug" }, function()
    for _, m in ipairs(MENU_RINGS) do
        local b = m.button
        if not b then
            ns.Print(m.key .. ": no button (" .. (menuDebug[m.key] or (Wants(m) and "not made yet" or "off")) .. ")")
        else
            local x, y = b:GetCenter()
            local rx, ry = m.ring.frame:GetCenter()
            ns.Print(
                string.format(
                    "%s: shown %s, mouse %s, over %s, at %s,%s (ring at %s,%s), size %d, unit %s, type2 %s, type1 %s, protected %s",
                    m.key,
                    tostring(b:IsVisible()),
                    tostring(b:IsMouseEnabled()),
                    tostring(b:IsMouseOver()),
                    x and math.floor(x) or "?",
                    y and math.floor(y) or "?",
                    rx and math.floor(rx) or "?",
                    ry and math.floor(ry) or "?",
                    b:GetWidth() or 0,
                    tostring(b:GetAttribute("unit")),
                    tostring(b:GetAttribute("*type2")),
                    tostring(b:GetAttribute("*type1")),
                    tostring(b:IsProtected())
                )
            )
        end
    end
    local focus = GetMouseFoci and GetMouseFoci() or (GetMouseFocus and { GetMouseFocus() }) or {}
    local names = {}
    for _, f in ipairs(focus) do
        names[#names + 1] = tostring(f.GetName and f:GetName() or f)
    end
    ns.Print("Under the mouse: " .. (#names > 0 and table.concat(names, ", ") or "nothing"))
end)
