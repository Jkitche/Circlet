# DPS ring: the peak, the record, laps, and numbers the game hides.
src = open('party_test.py', encoding='utf-8').read()
exec(src[: src.index('# The rings and their buttons.')])

# The hidden amounts need the bands the game eases, which are looked for as the addon loads.
EASED = r'''
Enum.StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 }
RegionMethods.SetRotation = RegionMethods.SetRotation or function() end
RegionMethods.AddMaskTexture = RegionMethods.AddMaskTexture or function() end
RegionMethods.CreateMaskTexture = function(self) return RegionMethods.CreateTexture(self) end
RegionMethods.SetMinMaxValues = function(s, a, b) s._min, s._max = a, b end
RegionMethods.SetValue = function(s, v) s._val = v end
RegionMethods.GetStatusBarTexture = function(s) s._fillTex = s._fillTex or RegionMethods.CreateTexture(s); return s._fillTex end
'''
assert SETUP.count('NSX = lua.table()') == 1
WITH_EASED = SETUP.replace('NSX = lua.table()', 'lua.execute(EASED)\nNSX = lua.table()')


def run_eased(body):
    env = {'EASED': EASED}
    exec(WITH_EASED, env)
    env['lua'].execute(body)
    print(*env['lua'].globals().OUT.values(), sep='\n')


EASED += r'''
local SM = {}
for _, m in ipairs({"__add","__sub","__mul","__div","__lt","__le","__concat","__unm"}) do SM[m] = function() error("secret math") end end
SECRETS = {}
function Sec(v) return setmetatable({ secret = true, v = v }, SM) end
local ty = type
type = function(x) if ty(x) == "table" and rawget(x, "secret") then return "number" end return ty(x) end
local function V(x) if ty(x) == "table" then return x.v end return x end
RAWV = V
issecretvalue = function(x) return ty(x) == 'table' and rawget(x, 'secret') == true end
RegionMethods.SetMinMaxValues = function(s, a, b) s._min, s._max = a, b; s._sec = s._sec or ty(a) == "table" or ty(b) == "table" end
RegionMethods.SetValue = function(s, v) local x = math.max(V(s._min or 0), math.min(V(s._max or 1), V(v))); s._sec = s._sec or ty(v) == "table"; s._val = x end
RegionMethods.GetValue = function(s) if s._sec then return Sec(s._val) end return s._val end
C_StringUtil = { RoundToNearestString = function(v) return { secret = true, v = tostring(math.floor(V(v) + 0.5)) } end,
  WrapString = function(s, p) return { secret = true, v = (p or "") .. s.v } end }
DPS = nil; HIDE = false
C_DamageMeter = { IsDamageMeterAvailable = function() return true, "" end, GetCombatSessionFromType = function()
  if not DPS then return { combatSources = {} } end
  local v = HIDE and Sec(DPS) or DPS
  return { combatSources = { { isLocalPlayer = false, amountPerSecond = v, totalAmount = v }, { isLocalPlayer = true, amountPerSecond = v, totalAmount = v } } } end }
'''
run_eased(r'''
OUT = {}
local function R() for _, f in ipairs(allFrames) do if f.sqKey == "dps" or f == NS.dpsRing.frame then return f end end end
local function T(fs) local t = fs._text; return t == nil and "" or tostring(RAWV(t)) end
local function S(w)
  local f = NS.dpsRing.frame
  if not f._shown then return P(w .. ": (hidden)") end
  local s = {}
  for k, p in ipairs(f.dpsPools or {}) do if p.layoutKey then local b = p[1].bar; s[#s+1] = string.format("lap%d %.0f%%", k, 100 * (b._val - RAWV(b._min)) / (RAWV(b._max) - RAWV(b._min))) end end
  local d = 0 for _, x in ipairs(f.dpsDots or {}) do if x._shown and x._val >= x._max then d = d + 1 end end
  P(w .. ": [" .. T(f.title) .. " | " .. T(f.value) .. " | " .. T(f.max) .. " | " .. T(f.label) .. "] " .. table.concat(s, ", ") .. " dots " .. d)
end
local function Go(v, t) DPS = v; Fire("DAMAGE_METER_COMBAT_SESSION_UPDATED", 0, 1); Advance(t or 1) end
local function On() COMBAT = true; HIDE = true; Fire("PLAYER_REGEN_DISABLED"); Advance(0.5) end
local function Off() COMBAT = false; Fire("PLAYER_REGEN_ENABLED"); HIDE = false; Advance(2.5) end
DPS = 999; S("idle"); On(); S("fight starts, old numbers around")
Go(400); S("opener"); Go(100, 3); S("settling"); Go(120, 1); S("climbs"); Go(90, 1); S("drops: 75% of the peak")
Off(); S("over"); Advance(4); S("later")
CircletDB.dpsMode = "total"; On(); Go(45, 4); S("total, half the record"); Go(180, 4); S("past it"); Off(); S("over"); Advance(4)
On(); Go(5000, 1); Off(); S("a two-second fight"); Advance(4)
CircletDB.dpsMode = "fixed"; On(); Go(250, 4); S("fixed 100, at 250")
CircletDB.dpsColorMode = "rainbow"; CircletDB.dpsStyle = "segmented"; Go(499, 2); S("499"); CircletDB.dpsLaps = 3; Go(499, 2); S("3 laps at most"); Off(); Advance(4)
SlashCmdList.CIRCLET("dpsdebug"); SlashCmdList.CIRCLET("dpsclear"); CircletDB.dpsMode = "total"
On(); Go(50, 4); S("total after clearing"); Off(); S("over"); Advance(5)
CircletDB.dpsAlways = true; Advance(1); S("keep between fights"); CircletDB.dpsAlways = false; Advance(2)
for _, m in ipairs({"live","total","fixed"}) do CircletDB.dpsMode = m; NS.dpsRing.Preview(12); Advance(5); S("preview " .. m) end
''')
