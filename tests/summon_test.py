# The summon portal on your ring and the party's: waiting, accepted, declined, the previews.
src = open('party_self_test.py', encoding='utf-8').read()
common = src[src.index('COMMON = r') :]
exec(src[: src.index('COMMON = r')])
exec(common[: common.index("\n'''") + 4])

run(COMMON + r'''
ST = {}; LEFT = 0; REZ = nil; UnitHasIncomingResurrection = function(u) return u == REZ end
C_IncomingSummon = { HasIncomingSummon = function(u) return (ST[u] or 0) > 0 end, IncomingSummonStatus = function(u) return ST[u] or 0 end }
C_SummonInfo = { GetSummonConfirmTimeLeft = function() return LEFT end }
CircletDB.playerHpShow = "always"
local function One(k) local f = Ring(k); local fx = f and f.vit.fx; if not fx then return k .. " -" end
  local n, fl = {arm=0,mote=0,glint=0}, false
  for name, t in pairs(fx.t) do if t._shown then if name:find("summonArm") then n.arm = n.arm + 1 elseif name:find("summonMote") then n.mote = n.mote + 1 elseif name:find("pendingGlint") then n.glint = n.glint + 1 elseif name == "summonFlash" then fl = true end end end
  local tx = fx.texts and fx.texts.pending
  return string.format("%s arms %d motes %d glints %d flash %s text %s", k, n.arm, n.mote, n.glint, tostring(fl), tostring(tx and tx._shown and tx._text)) end
local function S(w) P(w .. ": " .. One("playerHp") .. " | " .. One("party1")) end
GROUP = true; UNITS.party1 = M("Ann", "MAGE", 500); Fire("GROUP_ROSTER_UPDATE"); Advance(1); S("nothing")
ST.party1 = 1; Advance(1); S("Ann has a summon"); ST.party1 = 2; Advance(0.2); S("accepts"); Advance(1); S("a second on"); ST.party1 = 0; Advance(1)
ST.party1 = 1; Advance(1); ST.party1 = 3; Advance(0.2); S("declines"); ST.party1 = 0
ST.player = 1; LEFT = 90; Advance(1); S("yours"); ST.player = 2; LEFT = 0; Advance(0.2); S("you accept"); ST.player = 0; Advance(1); S("over")
CircletDB.partyFxPending = false; ST.party1 = 1; Advance(1); S("off for the party"); CircletDB.partyFxPending = true; ST.party1 = 0; Advance(1)
UNITS.party1.dead = true; REZ = "party1"; Advance(1); S("Ann's being raised"); UNITS.party1.dead = nil; REZ = nil; Advance(1)
SlashCmdList.CIRCLET("summon"); Advance(4); S("preview"); Advance(5.3); S("preview, accepted"); Advance(1); S("preview, over")
NS.PreviewSummonFx(false); Advance(4); S("your preview")
''')
