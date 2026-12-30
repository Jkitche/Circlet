# Kill streak ring: counting, running out, whose kills count, the record.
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
local ty = type
issecretvalue = function(x) return ty(x) == "table" and rawget(x, "secret") == true end
GROUP = false; IsInGroup = function() return GROUP end
UnitGUID = function(u) return u == "player" and "Player-1" or u == "pet" and "Pet-1" or nil end
UnitTokenFromGUID = function(g) return g == "bunny" and "target" or nil end
local ct = UnitCreatureType
UnitCreatureType = function(u) return "Kritter", 8 end
'''
run_eased(r'''
local f = NS.streakRing.frame
f.value.SetTextScale = function(s, v) s.ts = v end
local function S(w) if not f._shown then return P(w .. ": (hidden)") end
  local sp = 0 for _, x in ipairs(f.streakFx or {}) do if x._shown then sp = sp + 1 end end
  local seg = 0 for _, l in ipairs(f.fill) do if l._shown then seg = seg + 1 end end
  P(string.format("%s: [%s | %s | %s] fill %d, sparks %d, pop %s", w, tostring(f.title._text), tostring(f.value._text), tostring(f.label._text), seg, sp, tostring(f.value.ts))) end
local function K(a, t) Fire("PARTY_KILL", a or "Player-1", t or "mob") end
S("idle"); K(); Advance(1); S("one kill"); K(); Advance(0.3); S("two"); Advance(10); S("10 s later"); K(); Advance(0.4); S("three")
K(nil, "bunny"); Advance(0.4); S("critter ignored")
COMBAT = true; Fire("PLAYER_REGEN_DISABLED"); Advance(60); S("a minute in combat"); COMBAT = false; Fire("PLAYER_REGEN_ENABLED"); Advance(18); S("18 s after"); Advance(2.5); S("ran out"); Advance(6); S("gone")
GROUP = true; K("Player-2"); K("Player-2"); Advance(0.5); S("someone else's"); K("Pet-1"); K(); Advance(0.5); S("pet and me")
K({ secret = true }); K({ secret = true }); Advance(0.5); S("hidden attacker"); Fire("PLAYER_DEAD"); Advance(0.5); S("died"); Advance(6)
CircletDB.streakWho = "group"; K("Player-2"); K("Player-2"); Advance(0.5); S("group's kills"); for i = 1, 60 do K() end Advance(0.5); S("62"); 
CircletDB.streakPause = false; COMBAT = true; Fire("PLAYER_REGEN_DISABLED"); Advance(21); S("no pause: out in combat")
Advance(5); SlashCmdList.CIRCLET("streakclear"); for k in pairs(CircletDB.streakBest) do P("LEFT " .. k) end
CircletDB.streakEnabled = false; K(); K(); K(); Advance(1); S("turned off"); CircletDB.streakEnabled = true
SlashCmdList.CIRCLET("streak"); for i = 1, 8 do Advance(2); S("preview " .. i * 2) end
''')
