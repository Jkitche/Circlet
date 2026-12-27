-- Circlet: Health rings: healing on its way (<key>FxIncoming): a pale stretch past the end of the health band, and its amount.
local _, ns = ...

local db, SafeCall, Clean, IsSecret = ns.db, ns.SafeCall, ns.Clean, ns.IsSecret
local NewRingLayer, DrawArc = ns.NewRingLayer, ns.DrawArc
local H = ns.HealthRings
local Readable = H.Readable
local EasedOK = H.EasedOK
local DrawEased = H.DrawEased
local HideEased = H.HideEased
local HideLayer = H.HideLayer

-- UnitGetIncomingHeals: what the heals being cast on a unit are expected to do, yours and (as far
-- as the game knows) everyone's.
--
-- Readable values: an arc from where the health is to where it will be. Hidden ones (combat)
-- can't be added to the health, so the game does the adding: the eased band's pieces
-- (Rings/Health/Bands.lua) laid out once more underneath the health band, in the heal's color, each
-- with a second invisible status bar that starts where the health one ends and is filled to
-- incoming / max health; the piece is cut at that one's end. With nothing incoming the two ends
-- meet and the health band covers it all. Those pieces are only made, and only shown, for a
-- while after the game says a unit's incoming heals changed. The segmented style with hidden
-- values has no band (its gaps would fill in), just the amount.
local LINGER = 15 -- seconds the hidden kind stays laid out after the last word from the game
local GREEN = { r = 0.55, g = 1, b = 0.65 }

local healAt = {} -- unit -> when the game last said its incoming heals changed
ns.Listen({ "UNIT_HEAL_PREDICTION" }, function(_, unit)
    unit = Clean(unit)
    if unit then healAt[unit] = GetTime() end
end)

-- The end of a bar's fill, for what's pinned to it.
local function Lead(horizontal, back)
    if horizontal then return back and "LEFT" or "RIGHT" end
    return back and "BOTTOM" or "TOP"
end

-- Gives each of the pool's pieces its second bar, and cuts the piece at that one's end.
local function AddBars(pool, frame)
    for i = 1, pool.n or 0 do
        local e = pool[i]
        local b = e.more
        if not b then
            b = CreateFrame("StatusBar", nil, e.bar)
            b:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            b:SetStatusBarColor(1, 1, 1, 0)
            e.more = b
        end
        local horizontal, back = e.horizontal, e.back
        b:SetOrientation(horizontal and "HORIZONTAL" or "VERTICAL")
        b:SetReverseFill(back)
        b:ClearAllPoints()
        if horizontal then
            b:SetPoint(back and "RIGHT" or "LEFT", e.fill, Lead(true, back), 0, 0)
            b:SetSize(e.len, 2)
        else
            b:SetPoint(back and "TOP" or "BOTTOM", e.fill, Lead(false, back), 0, 0)
            b:SetSize(2, e.len)
        end
        local edge = e.masks.edge
        edge:ClearAllPoints()
        edge:SetPoint("CENTER", b:GetStatusBarTexture(), Lead(horizontal, back), 0, 0)
        -- (It can end up a whole bar further along than the health's: see LayoutEased.)
        local reach = 2 * (2 * e.len + frame:GetWidth() + 4)
        edge:SetSize(reach, reach)
    end
end

local function HideHidden(v)
    local pool = v.healPool
    if pool and pool.layoutKey then
        HideEased(pool)
        pool.barsFor = nil
    end
end

local function DrawHidden(key, v, st, frame, geom, c, amount, now)
    local pool = v.healPool
    if not pool then
        pool = { sub = -2 } -- under the health band and its trail
        v.healPool = pool
    end
    local smooth = db[key .. "Smooth"] and true or false
    DrawEased(pool, frame, geom, c, SafeCall(UnitHealthPercent, st.unit), st.hpChanged, not smooth)
    local fresh = pool.barsFor ~= pool.layoutKey
    if fresh then
        pool.barsFor = pool.layoutKey
        AddBars(pool, frame)
    end
    local at = healAt[st.unit]
    if not fresh and pool.moreFor == at and now - (pool.moreAt or 0) < 0.25 then return end
    pool.moreFor, pool.moreAt = at, now
    local E = Enum.StatusBarInterpolation
    local how = (fresh or not smooth) and E.Immediate or E.ExponentialEaseOut
    local max = SafeCall(UnitHealthMax, st.unit)
    for i = 1, pool.n or 0 do
        local b = pool[i].more
        pcall(b.SetMinMaxValues, b, 0, max)
        pcall(b.SetValue, b, amount, how)
    end
end

-- "+450", over the health, or under everything when the name's there.
local function Amount(key, v, st, frame, room, amount)
    local fs = v.heal
    if amount == nil then
        if fs then fs:SetText("") end
        return
    end
    if not fs then
        fs = frame:CreateFontString(nil, "OVERLAY")
        fs:SetShadowOffset(1, -1)
        v.heal = fs
    end
    local px = math.max(6, math.floor(room * 0.15 * (tonumber(db[key .. "HealthTextSize"]) or 100) / 100 + 0.5))
    local under = st.name ~= nil and not db[key .. "NameLine"]
    local k = px .. tostring(under)
    if v.healKey ~= k then
        v.healKey = k
        fs:SetFont(STANDARD_TEXT_FONT, px, "OUTLINE")
        fs:ClearAllPoints()
        if under then
            fs:SetPoint("TOP", v.pw, "BOTTOM", 0, -1)
        else
            fs:SetPoint("BOTTOM", v.hp, "TOP", 0, 1)
        end
    end
    fs:SetTextColor(GREEN.r, GREEN.g, GREEN.b)
    if not IsSecret(amount) then
        fs:SetText("+" .. H.Short(math.floor(amount + 0.5)))
        return
    end
    -- Hidden: the game writes it, and writes nothing for 0.
    local S = C_StringUtil
    local ok = S
        and S.TruncateWhenZero
        and S.WrapString
        and pcall(function() fs:SetText(S.WrapString(S.TruncateWhenZero(amount), "+")) end)
    if not ok then fs:SetText("") end
end

local shade = {} -- (refilled, not made each frame)
function ns.DrawIncomingHeal(key, v, st, frame, geom, room, now)
    local amount, frac, to
    if db[key .. "FxIncoming"] and not st.dead and not st.offline then
        if st.unit then
            amount = SafeCall(UnitGetIncomingHeals, st.unit)
            local max = SafeCall(UnitHealthMax, st.unit)
            if Readable(amount) and amount <= 0 then
                amount = nil
            elseif st.hpFrac and Readable(amount, max) and max > 0 then
                frac, to = st.frac, math.min(1, st.hpFrac + amount / max)
            elseif now - (healAt[st.unit] or -math.huge) > LINGER then
                amount = nil
            end
        elseif st.sampleHeal then
            amount, frac, to = st.sampleHeal * 2480, st.frac, math.min(1, st.hpFrac + st.sampleHeal)
        end
    end
    Amount(key, v, st, frame, room, amount)
    if amount == nil then
        if v.healArc then HideLayer(v.healArc) end
        HideHidden(v)
        return
    end
    -- Breathing gently between dim and bright, so it doesn't pass for health.
    local c = db[key .. "Colors"].Incoming or GREEN
    local k = 0.55 + 0.15 * math.sin(now * 4)
    shade.r, shade.g, shade.b = c.r * k, c.g * k, c.b * k
    if frac then
        HideHidden(v)
        if not v.healArc then v.healArc = NewRingLayer("ARTWORK", -2, GREEN, 1, frame) end
        if to > frac + 0.002 then
            for _, l in ipairs(v.healArc) do
                l:SetColorTexture(shade.r, shade.g, shade.b, 1)
            end
            DrawArc(v.healArc, frac, to, frame, geom)
        else
            HideLayer(v.healArc)
        end
        return
    end
    if v.healArc then HideLayer(v.healArc) end
    if EasedOK() and db[key .. "Style"] ~= "segmented" and type(UnitHealthPercent) == "function" then
        DrawHidden(key, v, st, frame, geom, shade, amount, now)
    else
        HideHidden(v)
    end
end

function ns.HideIncomingHeal(v)
    if v.healArc then HideLayer(v.healArc) end
    if v.heal then v.heal:SetText("") end
    HideHidden(v)
end
