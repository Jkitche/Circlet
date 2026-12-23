# The name line under a health ring (Rings/Health/NameLine.lua): each end and side, colors, the
# clickable area, the name leaving the ring, offline, and the buffs and debuffs in
# rows over the name instead of round the ring.
src = open('vitals_test.py', encoding='utf-8').read()
# Its set-up: everything up to the addon being loaded and the helpers.
SETUP = src[: src.index('P("you, not full')] + "''')"


def run(body):
    env = {}
    exec(SETUP, env)
    env['lua'].execute(body)
    print(*env['lua'].globals().OUT.values(), sep='\n')


# A party ring: ends, sides, colors.
run(r'''
OUT = {}; SHOTS = {}
IsInRaid = function() return false end
UnitCanAttack = function() return false end; UnitCanAssist = function() return true end
UnitIsUnit = function(a, b) return a == b end; UnitGUID = function(u) return UNITS[u] and u end
RegionMethods.SetWordWrap = RegionMethods.SetWordWrap or function() end
CheckInteractDistance = function() return true end
RAID_CLASS_COLORS.PRIEST = { r = 1, g = 1, b = 1 }
local sp, ss, sv, sw, sj = RegionMethods.SetPoint, RegionMethods.SetSize, RegionMethods.SetVertexColor, RegionMethods.SetWidth
RegionMethods.SetPoint = function(s, p, rel, rp, x, y) s._pt = { p, rp, x, y } end
RegionMethods.SetSize = function(s, w, h) s._sz = { w, h } return ss(s, w, h) end
RegionMethods.SetVertexColor = function(s, r, g, b, a) s._vc = { r, g, b, a or 1 } return sv and sv(s, r, g, b, a) end
RegionMethods.SetHitRectInsets = function(s, l, r) s._hit = l .. "," .. r end
RegionMethods.SetTextColor = function(s, r, g, b) s._tc = { r, g, b } end
RegionMethods.SetWidth = function(s, w) s._w2 = w return sw and sw(s, w) end
RegionMethods.IsVisible = function(s) return s._shown end
UNITS.party1 = { hp = 700, max = 1000, power = 60, pmax = 100, ptype = 0, token = "MANA", name = "Panacea", level = 30, player = true, class = "MAGE" }
Fire("GROUP_ROSTER_UPDATE"); Advance(1)
function Shot(what)
  Advance(0.4)
  local f = Ring("party1"); local n = f.vit.nameLine
  local s = { what = what, R = f.geom.R, T = f.geom.T, bars = {}, text = n.text._text, tc = n.text._tc, tp = n.text._pt, tw = n.text._w2, px = n.px, shown = n.f._shown }
  for _, l in ipairs(n.layers) do for _, k in ipairs({ "body", "cap" }) do local t = l[k]
    if t._shown ~= false and t._pt then table.insert(s.bars, { kind = k, file = l.file or "", p = t._pt[1], x = t._pt[3], y = t._pt[4], w = t._sz[1], h = t._sz[2], c = t._vc }) end end end
  P(what .. ": shown " .. tostring(n.f._shown) .. " text '" .. tostring(n.text._text) .. "' from " .. string.format("%.1f", n.text._pt[3]) .. " wide " .. string.format("%.1f", n.text._w2) .. " hit " .. tostring(CircletParty1Menu._hit) .. " | ring says " .. C("party1"))
  table.insert(SHOTS, s)
end
for _, e in ipairs({ "rounded", "pointed", "flat", "chevron" }) do CircletDB.partyLineEnd = e; Shot(e) end
CircletDB.partyLineSide = "left"; Shot("left, chevron")
CircletDB.partyLineEnd = "rounded"; CircletDB.partyTextColor = "custom"; CircletDB.partyLineThickness = 3; Shot("left, thin, gold name")
CircletDB.partyLineSide = "right"; CircletDB.partyTextColor = "class"; CircletDB.partyLineThickness = 8
CircletDB.partyNameLine = false; Advance(0.4); P("off: " .. C("party1") .. " line shown " .. tostring(Ring("party1").vit.nameLine.f._shown) .. " hit " .. tostring(CircletParty1Menu._hit)); CircletDB.partyNameLine = true
UNITS.party1 = nil; Fire("GROUP_ROSTER_UPDATE"); Advance(3); NS.PreviewPartyRings(); Advance(1); P("preview: " .. tostring(Ring("party2").vit.nameLine.text._text) .. " / " .. C("party2"))
UNITS.party1 = { hp = 700, max = 1000, power = 60, pmax = 100, ptype = 0, token = "MANA", name = "Panacea", level = 30, player = true, class = "MAGE" }
UnitIsConnected = function(u) return u ~= "party1" end
CircletDB.partyLevel = false; Fire("GROUP_ROSTER_UPDATE"); Advance(20); Shot("offline, no level badge")
P("  name color " .. string.format("%.1f %.1f %.1f", unpack(Ring("party1").vit.nameLine.text._tc)))

''')

# Your ring and your target's, with their buffs and debuffs (a fake of the game's aura containers).
run(r'''
OUT = {}; SHOTS = {}
IsInRaid = function() return false end
UnitCanAttack = function() return false end; UnitCanAssist = function() return true end
UnitIsUnit = function(a, b) return a == b end; UnitGUID = function(u) return UNITS[u] and u end
RegionMethods.SetWordWrap = RegionMethods.SetWordWrap or function() end
CheckInteractDistance = function() return true end
RAID_CLASS_COLORS.PRIEST = { r = 1, g = 1, b = 1 }
local sp, ss, sv, sw, sj = RegionMethods.SetPoint, RegionMethods.SetSize, RegionMethods.SetVertexColor, RegionMethods.SetWidth
RegionMethods.SetPoint = function(s, p, rel, rp, x, y) s._pt = { p, rp, x, y } end
RegionMethods.SetSize = function(s, w, h) s._sz = { w, h } return ss(s, w, h) end
RegionMethods.SetVertexColor = function(s, r, g, b, a) s._vc = { r, g, b, a or 1 } return sv and sv(s, r, g, b, a) end
RegionMethods.SetHitRectInsets = function(s, l, r) s._hit = l .. "," .. r end
RegionMethods.SetTextColor = function(s, r, g, b) s._tc = { r, g, b } end
RegionMethods.SetWidth = function(s, w) s._w2 = w return sw and sw(s, w) end
RegionMethods.IsVisible = function(s) return s._shown end
AURAS = { target = { HARMFUL = { 11 }, HELPFUL = { 12, 13 } } }
local mockAuras = C_UnitAuras
C_UnitAuras = { GetUnitAuraInstanceIDs = function(u, f, max)
  if f:find("PLAYER") then return {} end -- none of these are yours
  local l = AURAS[u] and AURAS[u][f:find("HARMFUL") and "HARMFUL" or "HELPFUL"] or {}
  local out = {} for i = 1, math.min(#l, max or 99) do out[i] = l[i] end return out end,
  GetAuraDataByIndex = function() error("read an aura (hidden in combat)") end }
local realCF = CreateFrame
CONTAINERS = {}
CreateFrame = function(kind, name, parent, tmpl)
  if kind ~= "AuraContainer" then return realCF(kind, name, parent, tmpl) end
  local c = realCF("Frame", name, parent)
  c.btns = {}
  c.SetUnit = function(self, u) self.unit = u end
  c.AddAuraGroup = function(self, key, filter, o)
    self.filter, self.maxN, self.layout = filter, o.maxFrameCount, o.layout
    for i = 1, 10 do local b = realCF("Frame", nil, self); self.btns[i] = b; o.initializeFrame(b) end
    return true end
  c.SetAuraGroupFilterString = function(self, k, f) self.filter = f end
  c.SetAuraGroupLayout = function(self, k, l) self.layout = l end
  CONTAINERS[#CONTAINERS + 1] = c
  return c
end

UNITS.party1 = nil
UNITS.target = { hp = 700, max = 1000, power = 60, pmax = 100, ptype = 0, token = "MANA", name = "Defias Bandit", level = 30, reaction = 2, class = "WARRIOR" }
AURAS = { target = { HARMFUL = { 1, 2, 3, 4 }, HELPFUL = { 5, 6 } }, player = { HARMFUL = { 1 }, HELPFUL = { 2, 3, 4, 5, 6, 7, 8 } } }
CircletDB.playerHpShow = "always"; CircletDB.targetHpShow = "always"; CircletDB.playerHpAuras = true
Fire("PLAYER_TARGET_CHANGED"); Advance(1)
P("line off, target: " .. C("targetHp") .. " line " .. tostring(Ring("targetHp").vit.nameLine))
for _, k in ipairs({ "playerHp", "targetHp" }) do CircletDB[k .. "NameLine"] = true; local v = Ring(k).vit; if v.auras then v.auras.holder:Hide(); v.auras = nil end end
function Shot(key, what)
  local f = Ring(key); local n = f.vit.nameLine
  local s = { what = what, key = key, R = f.geom.R, T = f.geom.T, bars = {}, icons = {}, text = n.text._text, tc = n.text._tc, tp = n.text._pt, px = n.px }
  for _, l in ipairs(n.layers) do for _, k in ipairs({ "body", "cap" }) do local t = l[k]
    if t._shown ~= false and t._pt then table.insert(s.bars, { kind = k, file = l.file or "", p = t._pt[1], x = t._pt[3], y = t._pt[4], w = t._sz[1], h = t._sz[2], c = t._vc }) end end end
  local A, cnt = f.vit.auras, {}
  for _, kind in ipairs({ "debuffs", "buffs" }) do cnt[kind] = 0; for _, sp in pairs(A.spots[kind]) do if sp.win._shown then cnt[kind] = cnt[kind] + 1; table.insert(s.icons, { kind = kind, x = sp.win._pt[3], y = sp.win._pt[4], s = sp.win._sz[1] }) end end end
  local m = key == "playerHp" and CircletPlayerHpMenu or CircletTargetHpMenu
  P(what .. ": '" .. n.text._text .. "' from " .. string.format("%.1f", n.text._pt[3]) .. ", debuffs " .. cnt.debuffs .. ", buffs " .. cnt.buffs .. ", icons over button " .. tostring(A.holder:GetFrameLevel() > m:GetFrameLevel()) .. ", hit " .. tostring(m._hit) .. " | " .. C(key))
  table.insert(SHOTS, s)
end
Advance(2); Shot("targetHp", "arc, target"); Shot("playerHp", "arc, you")
CircletDB.playerHpAuraOnLine = true; CircletDB.targetHpAuraOnLine = true; Advance(2)
Shot("targetHp", "on line, target"); Shot("playerHp", "on line, you")
COMBAT = true; Fire("PLAYER_REGEN_DISABLED"); AURAS.target.HARMFUL = { 1, 2, 3, 4, 5, 6, 7 }; Advance(2); Shot("targetHp", "combat, 7 debuffs")
CircletDB.playerHpLineSide = "left"; CircletDB.playerHpLineEnd = "chevron"; Advance(3); Shot("playerHp", "you, left")
COMBAT = false; Fire("PLAYER_REGEN_ENABLED"); Advance(1)
CircletDB.playerHpNameLine = false; Advance(2); local w = Ring("playerHp").vit.auras.spots.buffs[1].win._pt; P("line off: back on the arc, first buff at " .. string.format("%.0f,%.0f", w[3], w[4]))
CircletDB.playerHpNameLine = true; NS.SetRingEditing("targetHp", true, true); Advance(2); P("edit: " .. tostring(Ring("targetHp").vit.nameLine.text._text)); local ic = Ring("targetHp").vit.auras.icons[1]; P("  sample icon at " .. string.format("%.0f,%.0f", ic._pt[3], ic._pt[4]))
''')
