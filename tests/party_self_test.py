# "Show self" among the party rings, healing on its way (readable and hidden amounts), and a
# resurrect flag the game leaves set on someone alive.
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


COMMON = r'''
OUT = {}
RAID, GROUP = false, false
IsInRaid = function() return RAID end; IsInGroup = function() return GROUP end
UnitGUID = function(u) return UNITS[u] and u end
UnitCanAttack = function() return false end; UnitCanAssist = function() return true end
UnitIsUnit = function(a, b) return a == b end; CheckInteractDistance = function() return true end
RegionMethods.SetPoint = function(s, p, rel, rp, x, y) s._pt = { p, rp, x, y, rel } end
function M(name, class, hp) return { hp = hp, max = 1000, power = 50, pmax = 100, ptype = 0, token = "MANA", name = name, level = 20, player = true, class = class } end
function Pt(k) local f = Ring(k); return f and f._pt and string.format("%.0f,%.0f", f._pt[3], f._pt[4]) or "-" end
'''

# Show self: your ring takes the first spot in a party, and only there.
run(COMMON + r'''
local function S(w) P(w .. ": you " .. Pt("party0") .. " | " .. C("party0")); P("  Ann " .. Pt("party1") .. ", Bo " .. Pt("party2")) end
CircletDB.partyShowSelf = true; Advance(1); S("solo")
GROUP = true; UNITS.party1 = M("Ann", "WARRIOR", 800); UNITS.party2 = M("Bo", "MAGE", 500); Fire("GROUP_ROSTER_UPDATE"); Advance(2); S("party")
local b = CircletParty0Menu; P("  button unit " .. tostring(b._attr_unit) .. " L=" .. tostring(b._attr_type1) .. " driver=" .. tostring(DRIVERS[b]))
COMBAT = true; SECRET = true; Fire("PLAYER_REGEN_DISABLED"); Advance(1); S("combat, hidden values")
COMBAT = false; SECRET = false; Fire("PLAYER_REGEN_ENABLED"); Advance(1)
RAID = true; Advance(3); S("raid"); RAID = false; Advance(1)
CircletDB.partyShowSelf = false; Advance(3); S("off")
''')

# Incoming heals.
run_eased(COMMON + r'''
HEAL = {}
UnitGetIncomingHeals = function(u) local h = HEAL[u] or 0 if SECRET then return { secret = true, v = h } end return h end
C_StringUtil = {
  TruncateWhenZero = function(v) return { secret = true, v = v.v == 0 and "" or tostring(v.v) } end,
  WrapString = function(s, pre) return { secret = true, v = s.v == "" and "" or pre .. s.v } end }
local function V(x) if type(x) == "table" then return "hidden " .. tostring(x.v) end return tostring(x) end
local function One(k)
  local f = Ring(k); if not f then return "-" end
  local v, arc = f.vit, 0
  for _, l in ipairs(v.healArc or {}) do if l._shown then arc = arc + 1 end end
  local s = "arc " .. (arc > 0 and "yes" or "no") .. ", text '" .. V(v.heal and v.heal._text or "") .. "'"
  local p = v.healPool
  if p and p.layoutKey then local e = p[1]
    s = s .. ", " .. p.n .. " pieces: " .. V(e.more._val) .. " of " .. V(e.more._max) .. ", from the health's end " .. tostring(e.more._pt[5] == e.fill)
  end
  return s
end
local function S(w) P(w .. ": you " .. One("playerHp") .. " | Ann " .. One("party1")) end
local function Heal(u, n) HEAL[u] = n; Fire("UNIT_HEAL_PREDICTION", u); Advance(0.5) end
CircletDB.playerHpShow = "always"
GROUP = true; UNITS.player.hp = 500; UNITS.party1 = M("Ann", "WARRIOR", 900); Fire("GROUP_ROSTER_UPDATE"); Advance(2); S("nothing coming")
Heal("player", 200); Heal("party1", 450); S("+200, and more than Ann is missing")
UNITS.party1.dead = true; Advance(0.5); S("Ann dead"); UNITS.party1.dead = nil; Advance(0.5)
CircletDB.partyFxIncoming = false; Advance(0.5); S("off for the party"); CircletDB.partyFxIncoming = true
COMBAT = true; SECRET = true; Heal("player", 200); Heal("party1", 450); S("hidden values")
Heal("party1", 0); S("Ann's landed")
CircletDB.playerHpStyle = "segmented"; Advance(0.5); S("segmented"); CircletDB.playerHpStyle = "smooth"; Advance(0.5)
Advance(16); S("16 s later")
''')

# The resurrect glow: only for the dead, and not for a flag left over from while they lived.
run(COMMON + r'''
REZ = nil; UnitHasIncomingResurrection = function(u) return u == REZ end
local function S(w) local fx = Ring("party1").vit.fx; local g = fx and fx.t.pendingGlow; P(w .. ": glow " .. tostring(g and g._shown or false)) end
local function Dead(d) UNITS.party1.dead = d or nil; UNITS.party1.hp = d and 0 or 500; Advance(1) end
GROUP = true; UNITS.party1 = M("Ann", "MAGE", 500); Fire("GROUP_ROSTER_UPDATE"); Advance(1); S("alive")
Dead(true); S("dead"); REZ = "party1"; Advance(1); S("being resurrected")
Dead(false); S("back up, flag still set"); Dead(true); S("dead again, same old flag")
REZ = nil; Advance(1); S("flag cleared"); REZ = "party1"; Advance(1); S("a new resurrect")
''')
