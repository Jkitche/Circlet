-- Circlet: Ride sway: the camera rocks gently while a zeppelin or boat carries you.
local _, ns = ...

local db, SafeCall, Clean, CleanNumber = ns.db, ns.SafeCall, ns.Clean, ns.CleanNumber

---------------------------------------------------------------------------
-- Ride sway
---------------------------------------------------------------------------
-- The game doesn't say when you're on a transport, but it shows: you're standing still
-- (GetUnitSpeed is 0) and your place in the world (UnitPosition) keeps changing. The two are
-- compared every POLL seconds; steady for CONFIRM seconds, it's a ride.
--
-- The camera is turned with the same functions the camera keys use (MoveViewLeftStart and
-- so on), at tiny speeds, a few degrees each way: no camera setting is changed, and it ends
-- up back where it was. It can't be rolled, only turned and tilted. It holds off while you
-- hold a mouse button (yours to aim; with the right one it would turn your character) and
-- eases out while you walk.
local POLL = 0.2
local CONFIRM, AGAIN = 1.4, 0.5 -- seconds of being carried: the first time, and after a walk on deck
local SLOWEST, FASTEST = 1.5, 80 -- yards per second: less is jitter, more is a teleport
local EASE = 2.5 -- seconds to reach the full sway (it dies down in half that)

---------------------------------------------------------------- are you being carried?
-- carried: seconds so far; known: it has been a ride since you last stood on solid ground.
local ride = { carried = 0, still = 0, known = false, on = false }

local function Place()
    local x, y, _, map = SafeCall(UnitPosition, "player")
    return CleanNumber(x), CleanNumber(y), Clean(map)
end

local function Forget()
    ride.x, ride.y, ride.map, ride.at = nil, nil, nil, nil
    ride.carried, ride.on, ride.speed = 0, false, nil
end

local function Yes(fn, ...) return fn and Clean(SafeCall(fn, ...)) and true or false end

local function Check(now)
    local x, y, map = Place()
    local own = CleanNumber((SafeCall(GetUnitSpeed, "player")))
    local lastX, lastY, lastMap, lastAt = ride.x, ride.y, ride.map, ride.at
    ride.x, ride.y, ride.map, ride.at, ride.own, ride.speed = x, y, map, now, own, nil
    if not (x and y and lastX and lastY) or map ~= lastMap or now <= lastAt then
        ride.carried, ride.on = 0, false
        return
    end
    local dt = now - lastAt
    ride.speed = math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2) / dt
    if own ~= 0 then -- walking (or the game won't say): wait until you stand still
        ride.carried, ride.still, ride.on = 0, 0, false
        return
    end
    if
        ride.speed < SLOWEST
        or ride.speed > FASTEST
        or Yes(IsFalling)
        or Yes(UnitOnTaxi, "player")
        or Yes(UnitInVehicle, "player")
        or Yes(UnitIsDeadOrGhost, "player")
    then
        ride.carried, ride.on, ride.still = 0, false, ride.still + dt
        if ride.still > 3 then ride.known = false end
        return
    end
    ride.still, ride.carried = 0, ride.carried + dt
    if ride.carried >= (ride.known and AGAIN or CONFIRM) then
        ride.on, ride.known = true, true
    end
end

---------------------------------------------------------------- the camera
-- One axis: `turned` is how far it has been turned so far (degrees); each frame it's sent
-- toward where the sway should be, so nothing builds up.
local function Axis(plus, minus, cvar, default)
    return { plus = plus, minus = minus, cvar = cvar, default = default, turned = 0, speed = 0, dir = 0 }
end
local yaw = Axis("MoveViewRight", "MoveViewLeft", "cameraYawMoveSpeed", 180)
local pitch = Axis("MoveViewUp", "MoveViewDown", "cameraPitchMoveSpeed", 90)

local function StopAxis(a)
    if a.dir ~= 0 then SafeCall(_G[(a.dir > 0 and a.plus or a.minus) .. "Stop"]) end
    a.dir, a.speed = 0, 0
end

local function MoveAxis(a, want, elapsed)
    a.turned = a.turned + a.speed * elapsed -- (what the last frame's speed came to)
    local speed = (want - a.turned) / math.max(elapsed, 0.005)
    speed = math.max(-15, math.min(15, speed)) -- (a hitch shouldn't fling it)
    local dir = speed > 0 and 1 or speed < 0 and -1 or 0
    if dir ~= a.dir then StopAxis(a) end
    if dir == 0 then return end
    -- The game's speeds are shares of these settings (degrees a second).
    if not a.full then
        a.full = tonumber(Clean(SafeCall(GetCVar, a.cvar))) or a.default
        if a.full <= 0 then a.full = a.default end
    end
    a.dir, a.speed = dir, speed
    SafeCall(_G[(dir > 0 and a.plus or a.minus) .. "Start"], math.abs(speed) / a.full)
end

local sway = { env = 0, t = 0, demoUntil = 0 }

-- Lets go of the camera where it is.
local function Release()
    StopAxis(yaw)
    StopAxis(pitch)
    yaw.turned, pitch.turned, yaw.full, pitch.full = 0, 0, nil, nil
    sway.env, sway.t = 0, 0
end

local function Sin(t, period) return math.sin(2 * math.pi * t / period) end

local function Sway(on, elapsed)
    if sway.env == 0 and not on then return end
    if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
        return Release()
    end
    if on then
        sway.env = math.min(1, sway.env + elapsed / EASE)
    else
        sway.env = math.max(0, sway.env - elapsed / (EASE / 2))
    end
    sway.t = sway.t + elapsed
    local t = sway.t
    local k = sway.env * sway.env * (3 - 2 * sway.env) * (tonumber(db.rideSwayAmount) or 100) / 100
    -- Two slow swings of different lengths on each axis, so it never quite repeats.
    MoveAxis(yaw, k * (1.5 * Sin(t, 9.5) + 0.5 * Sin(t, 5.3)), elapsed)
    MoveAxis(pitch, k * (0.8 * Sin(t, 7.1) + 0.3 * Sin(t, 4.2)), elapsed)
    -- Died down: one more frame has it back where it started, near enough.
    if sway.env == 0 and math.abs(yaw.turned) < 0.05 and math.abs(pitch.turned) < 0.05 then Release() end
end

---------------------------------------------------------------- /circ ride: what it sees
local watch -- { untilAt, nextAt }

local function Report(now)
    if now < watch.nextAt then return end
    watch.nextAt = now + 1
    ns.Print(string.format(
        "ride: your own speed %s, really moving %s, %s",
        ride.own and string.format("%.1f", ride.own) or "hidden",
        ride.speed and string.format("%.1f yd/s", ride.speed) or (ride.x and "?" or "unknown (no position here)"),
        ride.on and "|cff66ff66on a ride|r" or "not on a ride"
    ))
    if now >= watch.untilAt then watch = nil end
end

local frame = CreateFrame("Frame")
frame.t = 0
frame:SetScript("OnUpdate", function(self, elapsed)
    if not CircletDB then return end
    local now = GetTime()
    local demo = now < sway.demoUntil
    if not (db.rideSway or demo or watch) then
        if sway.env > 0 then Sway(false, elapsed) end
        if ride.at then Forget() end
        return
    end
    self.t = self.t + elapsed
    if self.t >= POLL then
        self.t = 0
        Check(now)
        if watch then Report(now) end
    end
    local walking = ride.own ~= nil and ride.own > 0
    Sway((demo and not walking) or (db.rideSway and ride.on), elapsed)
end)

ns.Listen({ "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT" }, function()
    Release()
    Forget() -- (`known` stays: a zeppelin's loading screen is still the same ride)
end)

local function Try() sway.demoUntil = GetTime() + 20 end
ns.TryRideSway = Try
ns.RideState = ride
ns.RegisterCommand({ "sway" }, function()
    Try()
    ns.Print("Swaying for 20 seconds, wherever you are. Stand still and let go of the mouse.")
end, "try the zeppelin and boat camera sway")
ns.RegisterCommand({ "ride" }, function()
    local now = GetTime()
    watch = { untilAt = now + 14.5, nextAt = now + 0.5 }
    ns.Print("Checking whether something is carrying you for 15 seconds. Stand still.")
end, "check whether Circlet can tell you're on a zeppelin or boat")
