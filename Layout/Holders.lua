-- Circlet: Ring holders: one frame per ring for its opacity and combat fading.
local ADDON_NAME, ns = ...

local db = ns.db

-- Each ring and its extras (icons, effects, the "!") live in one holder frame per
-- ring; the holder's alpha is that ring's Opacity setting. Frame alpha multiplies
-- down to children, so it combines with the rings' own fades.
local ringHolders = {}
local function RingHolder(key)
    local holder = ringHolders[key]
    if not holder then
        holder = CreateFrame("Frame", nil, UIParent)
        holder:SetAllPoints(UIParent)
        ringHolders[key] = holder
    end
    return holder
end
ns.RingHolders = function() return ringHolders end -- (for the profiler)

-- Each ring's holder fades to its opacity setting, or out entirely while you're in
-- combat if the ring's "Show in combat" is off (it's hidden once faded, so it can't be
-- clicked, and comes back when combat ends). Rings registered with alwaysInCombat
-- ignore that setting, even one saved earlier or in a profile.
local inCombat = false
local holderFader = CreateFrame("Frame")
holderFader:Hide()

-- A ring can also be dimmed for a while by what it shows (ns.SetRingDim: the target ring while
-- the target's out of range), on top of its opacity; it eases there like any fade.
local dim = {}

local function TargetAlpha(key)
    local def = ns.FindRing and ns.FindRing(key)
    if inCombat and db[key .. "Combat"] == false and not (def and def.alwaysInCombat) then return 0 end
    return math.max(0, math.min(100, db[key .. "Opacity"] or 100)) / 100 * (dim[key] or 1)
end

local function ApplyOpacity(key)
    local holder = RingHolder(key)
    holder.targetAlpha = TargetAlpha(key)
    if holder.targetAlpha > 0 then holder:Show() end
    holderFader:Show()
end

holderFader:SetScript("OnUpdate", function(self, elapsed)
    local busy = false
    for _, holder in pairs(ringHolders) do
        local target = holder.targetAlpha
        if target then
            local a = holder:GetAlpha()
            local step = elapsed / 0.3
            if math.abs(a - target) <= step then
                holder:SetAlpha(target)
                if target == 0 then holder:Hide() end
                holder.targetAlpha = nil
            else
                holder:SetAlpha(a + (target > a and step or -step))
                busy = true
            end
        end
    end
    if not busy then self:Hide() end
end)

holderFader:RegisterEvent("PLAYER_REGEN_DISABLED")
holderFader:RegisterEvent("PLAYER_REGEN_ENABLED")
holderFader:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    if not CircletDB then return end
    for key in pairs(ringHolders) do
        ApplyOpacity(key)
    end
end)

-- Shared with the files loaded after this one.
ns.RingHolder = RingHolder
ns.ApplyOpacity = ApplyOpacity
ns.SetRingDim = function(key, mult)
    mult = mult or 1
    if (dim[key] or 1) == mult then return end
    dim[key] = mult ~= 1 and mult or nil
    ApplyOpacity(key)
end
ns.ApplyAllOpacity = function()
    for key in pairs(ringHolders) do
        ApplyOpacity(key)
    end
end
