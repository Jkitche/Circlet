# Party rings: who shows (solo, a party, a raid), the four layouts, dragging one moving them all,
# their secure buttons in and out of combat, offline / dead / out of range, and hiding the
# game's party frames.
src = open('vitals_test.py', encoding='utf-8').read()
# Its set-up: everything up to the addon being loaded and the helpers.
SETUP = src[: src.index('P("you, not full')] + "''')"


def run(body):
    env = {}
    exec(SETUP, env)
    env['lua'].execute(body)
    print(*env['lua'].globals().OUT.values(), sep='\n')


# The rings and their buttons.
run(r'''
CONNECTED, RAID, WOUND = {}, false, nil
UnitIsConnected = function(u) return CONNECTED[u] ~= false end
IsInRaid = function() return RAID end
UnitGUID = function(u) return UNITS[u] and "g-" .. UNITS[u].name end
UnitIsUnit = function(a, b) return a == b end
UnitCanAttack = function() return false end
UnitCanAssist = function() return true end
CheckInteractDistance = function(u) return not (UNITS[u] and UNITS[u].far) end
RegionMethods.IsVisible = function(s) return s._shown end
RegionMethods.SetPoint = function(s, p, rel, rp, x, y) s._pt = { p, rp, x, y } end
OUT = {}
local function M(name, class, hp) return { hp = hp, max = 1000, power = 50, pmax = 100, ptype = 0, token = "MANA", name = name, level = 20, player = true, class = class } end
local function Pt(f) return f and f._pt and string.format("%s,%s", tostring(f._pt[3]), tostring(f._pt[4])) or "-" end
local function B(i) return _G["CircletParty" .. i .. "Menu"] end
local function Row(what)
  P("== " .. what)
  for i = 1, 4 do local f, b = Ring("party" .. i), B(i)
    P("  " .. i .. ": " .. C("party" .. i) .. " | ring at " .. Pt(f) .. " | button " .. (b and ("shown " .. tostring(b:IsShown()) .. " at " .. Pt(b) .. " size " .. tostring(b:GetWidth()) .. " unit " .. tostring(b._attr_unit) .. " L=" .. tostring(b._attr_type1) .. " R=" .. tostring(b._attr_type2) .. " pass=" .. tostring(b._pass) .. " driver=" .. tostring(DRIVERS[b])) or "none"))
  end
end
UNITS.target = nil
Fire("GROUP_ROSTER_UPDATE"); Advance(2); Row("solo")
UNITS.party1 = M("Ann", "WARRIOR", 800); UNITS.party2 = M("Bo", "MAGE", 500); Fire("GROUP_ROSTER_UPDATE"); Advance(1.5); Row("two members")
Fire("PLAYER_REGEN_DISABLED"); COMBAT = true; SECRET = true; Advance(0.5)
UNITS.party3 = M("Cy", "MAGE", 300); Fire("GROUP_ROSTER_UPDATE"); Advance(1); Row("combat, hidden values, Cy joins mid-fight")
COMBAT = false; SECRET = false; Fire("PLAYER_REGEN_ENABLED"); Advance(1)
CONNECTED.party1 = false; UNITS.party2.dead = true; UNITS.party3.far = true; Advance(1); Row("Ann offline, Bo dead, Cy far")
P("  Cy holder alpha " .. string.format("%.2f", NS.RingHolders().party3:GetAlpha()) .. ", Ann " .. string.format("%.2f", NS.RingHolders().party1:GetAlpha()))
CONNECTED.party1 = nil; UNITS.party2.dead = nil; UNITS.party3.far = nil
RAID = true; Advance(3); Row("raid"); CircletDB.partyInRaid = true; Advance(1); P("in raid, allowed: " .. C("party1")); CircletDB.partyInRaid = false; RAID = false
for _, l in ipairs({ "up", "right", "left", "down" }) do CircletDB.partyLayout = l; Advance(1); P(l .. ": " .. Pt(Ring("party1")) .. "  " .. Pt(Ring("party2")) .. "  " .. Pt(Ring("party3")) .. " | buttons " .. Pt(B(1)) .. "  " .. Pt(B(3))) end
CircletDB.partyLayout = "right"; NS.SetPosition("party3", 100, 300); P("drag 3rd to 100,300 (right): shared " .. CircletDB.partyX .. "," .. CircletDB.partyFromTop .. " third " .. NS.db.party3X); NS.ResetPosition("party2", true); P("reset: " .. CircletDB.partyX .. "," .. CircletDB.partyFromTop); CircletDB.partyLayout = "down"
CircletDB.partyClickTarget = false; Advance(0.5); P("click off: L=" .. tostring(B(1)._attr_type1) .. " pass=" .. tostring(B(1)._pass)); CircletDB.partyClickTarget = true
UNITS.party1, UNITS.party2, UNITS.party3 = nil, nil, nil; Fire("GROUP_ROSTER_UPDATE"); Advance(3)
NS.SetRingEditing("party", true, true); Advance(1); Row("edit mode, solo"); NS.SetRingEditing("party", false, true); Advance(3)
NS.PreviewPartyRings(); Advance(1); P("preview: " .. C("party4")); Advance(16); P("after: " .. C("party4"))
''')

# CheckInteractDistance is blocked in combat: a class with no friendly spell must not call it there.
run(r'''
OUT = {}; CALLS = 0
IsInRaid = function() return false end
UnitCanAttack = function() return false end; UnitCanAssist = function() return true end
UnitIsUnit = function(a, b) return a == b end; UnitGUID = function(u) return UNITS[u] and u end
CheckInteractDistance = function() CALLS = CALLS + 1 return false end
UNITS.player.class = "WARRIOR"
UNITS.party1 = { hp = 500, max = 1000, power = 5, pmax = 100, ptype = 0, token = "MANA", name = "Ann", level = 20, player = true, class = "MAGE" }
local function A(w) P(w .. ": calls " .. CALLS .. ", alpha " .. string.format("%.2f", NS.RingHolders().party1:GetAlpha())); CALLS = 0 end
Fire("GROUP_ROSTER_UPDATE"); Advance(2); A("warrior, far, out of combat")
COMBAT = true; Fire("PLAYER_REGEN_DISABLED"); CALLS = 0; Advance(2); A("in combat")
COMBAT = false; Fire("PLAYER_REGEN_ENABLED"); Advance(2); A("after")
''')

# Hiding the game's frames: only the parent's alpha, the members' mouse off once out of combat.
run(r'''
OUT = {}
local function F(secret) local f = { a = 1, m = true }
  function f:GetAlpha() if secret then return { secret = true, v = self.a } end return self.a end
  function f:SetAlpha(a) self.a = a end
  function f:IsMouseEnabled() return self.m end
  function f:EnableMouse(m) self.m = m end
  function f:IsProtected() return true end
  return f end
-- The mock can't fail a comparison with a table the way the game does, so make it: any compare errors.
CompactPartyFrame = F(true); PartyFrame = F(false)
for i = 1, 5 do _G["CompactPartyFrameMember" .. i] = F(true) end
-- The target outline ignores its parent's alpha, as a child frame does; the name doesn't.
local M1 = CompactPartyFrameMember1
local function R(ignores) local r = F(true) r.ig = ignores
  function r:IsIgnoringParentAlpha() return self.ig end function r:SetIgnoreParentAlpha(v) self.ig = v end return r end
M1.selectionHighlight, M1.name, M1.kid = R(true), R(false), R(true)
function M1:GetRegions() return self.selectionHighlight, self.name end
function M1:GetChildren() return self.kid end
local function Out(w) P("  outline " .. w .. ": alpha " .. M1.selectionHighlight.a .. ", ignores parent " .. tostring(M1.selectionHighlight.ig) .. "; name " .. tostring(M1.name.ig) .. ", alpha " .. M1.name.a .. "; child " .. tostring(M1.kid.ig)) end
for i = 1, 4 do PartyFrame["MemberFrame" .. i] = F(false) end
local function Show(w) P(w .. ": frame alpha " .. CompactPartyFrame.a .. ", member alpha " .. CompactPartyFrameMember1.a .. " mouse " .. tostring(CompactPartyFrameMember1.m) .. ", classic " .. PartyFrame.a .. " mouse " .. tostring(PartyFrame.MemberFrame2.m)) end
Advance(0.5); Show("off"); COMBAT = true; CircletDB.partyHideDefault = true; Advance(0.5); Show("on, in combat"); Out("in combat")
COMBAT = false; Advance(0.5); Show("after combat"); Out("after combat"); CircletDB.partyHideDefault = false; Advance(0.5); Show("off again"); Out("off again")
''')
