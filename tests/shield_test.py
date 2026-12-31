# Water Shield and Earth Shield on your ring: an orb per charge, a burst as one's used, hidden
# buffs in combat keep what was read, the preview.
src = open('party_self_test.py', encoding='utf-8').read()
common = src[src.index('COMMON = r') :]
exec(src[: src.index('COMMON = r')])
exec(common[: common.index("\n'''") + 4])

run(COMMON + r'''
BUFFS = {}; HIDDEN = false
local NAMES = { [24398] = "Water Shield", [974] = "Earth Shield", [324] = "Lightning Shield" }
C_Spell = C_Spell or {}; C_Spell.GetSpellName = function(id) return NAMES[id] end
C_UnitAuras = C_UnitAuras or {}
C_UnitAuras.GetAuraDataByIndex = function(u, i, f)
  if u ~= "player" or f ~= "HELPFUL" then return nil end
  local b = BUFFS[i]; if not b then return nil end
  if HIDDEN then return { secret = true } end
  if WITHHELD and b[2] ~= "Arcane Intellect" then return C_UnitAuras.GetAuraDataByIndex(u, i + 1, f) end
  return { spellId = b[1], name = b[2], applications = b[3], auraInstanceID = b[4] } end
C_UnitAuras.GetAuraDataByAuraInstanceID = function(u, id) return nil end
INCOMBAT = false; InCombatLockdown = function() return INCOMBAT end
CircletDB.playerHpShow = "always"
local function One() local f = Ring("playerHp"); local fx = f and f.vit.fx; if not fx then return "-" end
  local n = { water = 0, earth = 0, lightning = 0 }; local halo, pop = {}, {}
  for name, t in pairs(fx.t) do if t._shown then
    local k, part = name:match("^shd(%a-)([BCHGRP]%a*)%d*$"); if part == "C" then part = "B" end
    if name:match("^shd%a-Z") then BOLTS = (BOLTS or 0) + 1 end
    if k and part == "B" then n[k] = n[k] + 1 elseif k and part == "Halo" then halo[#halo + 1] = k elseif k and part == "Pop" then pop[#pop + 1] = k end end end
  table.sort(halo); table.sort(pop)
  return string.format("lightning %d, water %d, earth %d | glow %s | burst %s", n.lightning, n.water, n.earth, table.concat(halo, "+"), table.concat(pop, "+")) end
local function S(w) BOLTS = 0; local o = One(); P(string.format("%-34s %s%s", w, o, BOLTS > 0 and " | bolts" or "")) end
Advance(1); S("nothing on")
BUFFS = { { 10432, "Lightning Shield", 3 } }; Fire("UNIT_AURA", "player"); Advance(0.2); S("lightning shield, 3 charges")
BUFFS[1][3] = 1; Fire("UNIT_AURA", "player"); Advance(0.1); S("two used"); BUFFS = {}; Fire("UNIT_AURA", "player"); Advance(0.6); S("gone")
BUFFS = { { 1, "Arcane Intellect" }, { 33736, "Water Shield", 3 } }; Fire("UNIT_AURA", "player"); Advance(0.2); S("water shield, 3 charges")
BUFFS[2][3] = 2; Fire("UNIT_AURA", "player"); Advance(0.1); S("one used"); Advance(0.6); S("burst over")
BUFFS[3] = { 32594, "Earth Shield", 6 }; Fire("UNIT_AURA", "player"); Advance(0.2); S("earth shield on too")
BUFFS[3] = { 99999, "Earth Shield", 0 }; Fire("UNIT_AURA", "player"); Advance(0.2); S("another rank, charges unread")
-- In combat: hidden, so the last read stands; recasting water is seen.
INCOMBAT = true; HIDDEN = true; BUFFS = { { 1, "Arcane Intellect" } }; Fire("UNIT_AURA", "player"); Advance(0.2); S("hidden: as it was")
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c", 52127); Advance(0.2); S("water recast in combat: full")
HIDDEN = false; INCOMBAT = false; Fire("PLAYER_REGEN_ENABLED"); Advance(0.2); S("combat over: read again")
-- In combat with only some buffs shown (the shield withheld): charges go by the aura events.
BUFFS = { { 1, "Arcane Intellect", 0, 50 }, { 10432, "Lightning Shield", 3, 77 } }; Fire("UNIT_AURA", "player"); Advance(0.2); S("lightning, out of combat")
INCOMBAT = true; WITHHELD = true; Fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 50 } }); Advance(0.2); S("combat, shield withheld: stays")
Fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 77 } }); Advance(0.1); S("a charge used (its aura updates)")
Fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 77 } }); Advance(0.6); S("another")
Fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 77 } }); Advance(0.6); S("the last: it's gone")
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c", 10432); Fire("UNIT_AURA", "player", { addedAuraInstanceIDs = { 78 } }); Advance(0.2); S("recast in combat: full")
Advance(1.2); Fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 78 } }); Advance(0.6); S("a charge off the new one")
WITHHELD = false; INCOMBAT = false; BUFFS = {}; Fire("PLAYER_REGEN_ENABLED"); Advance(0.2); S("combat over, it had gone")
CircletDB.playerHpFxShield = false; BUFFS = { { 24398, "Water Shield", 3 } }; Fire("UNIT_AURA", "player"); Advance(0.2); S("effect off")
CircletDB.playerHpFxShield = true; Advance(0.2); S("effect on"); BUFFS = {}; Fire("UNIT_AURA", "player"); Advance(0.2)
NS.PreviewShieldFx(); Advance(0.5); S("preview: lightning"); Advance(1); S("preview: a charge used"); Advance(2); S("preview: water")
Advance(4); S("preview: earth"); Advance(3); S("preview: all three"); Advance(2); S("preview over")
''')
