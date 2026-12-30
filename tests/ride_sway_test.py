# Zeppelin and boat sway: when a ride is noticed, and that the camera always comes back.
src = open('party_self_test.py', encoding='utf-8').read()
exec(src[: src.index('COMMON = r')])

EASED += r'''
PX, VX, OWN, MB, YAW, PIT, MAXY, MAXP = 0, 0, 0, false, 0, 0, 0, 0
UnitPosition = function() return PX, 5, 0, 1 end
GetUnitSpeed = function() return OWN, 7, 7 end
IsMouseButtonDown = function() return MB end
UnitIsDeadOrGhost = function() return false end
CAM = {}
for _, d in ipairs({"Left","Right","Up","Down"}) do _G["MoveView"..d.."Start"] = function(s) CAM[d] = s end; _G["MoveView"..d.."Stop"] = function() CAM[d] = nil end end
'''
run_eased(r'''
local function Go(s) for i = 1, math.floor(s / 0.02 + 0.5) do
  PX = PX + VX * 0.02; YAW = YAW + 0.02 * 180 * ((CAM.Right or 0) - (CAM.Left or 0)); PIT = PIT + 0.02 * 90 * ((CAM.Up or 0) - (CAM.Down or 0))
  MAXY = math.max(MAXY, math.abs(YAW)); MAXP = math.max(MAXP, math.abs(PIT)); Advance(0.0201, 50) end end
local function S(w) P(string.format("%s: ride %s, camera %s, yaw %.2f pitch %.2f (most %.2f / %.2f)", w, tostring(NS.RideState.on), next(CAM) and "moving" or "at rest", YAW, PIT, MAXY, MAXP)); MAXY, MAXP = 0, 0 end
VX = 12; Go(3); S("setting off"); CircletDB.rideSway = true; Go(1); S("a second"); Go(30); S("30 s"); 
OWN = 7; Go(3); S("walking"); OWN = 0; Go(4); S("still again"); MB = true; Go(1); S("mouse held"); MB = false; Go(10); S("let go"); VX = 0; Go(3); S("docked"); Go(5); S("docked a while")
YAW, PIT = 0, 0; OWN = 7; VX = 7; Go(10); S("running on land"); OWN = 0; VX = 0; Go(5); S("stopped"); VX = 500; Go(0.4); VX = 0; Go(2); S("teleported")
SlashCmdList.CIRCLET("sway"); Go(10); S("try it"); Go(15); S("over"); VX = 12; Go(2); SlashCmdList.CIRCLET("ride"); Go(3); CircletDB.rideSway = false; Go(20); S("turned off")
''')
