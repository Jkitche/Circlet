# Dungeon removal ring: the countdown, being let back in, leaving, reloading, the preview.
src = open('party_self_test.py', encoding='utf-8').read()
exec(src[: src.index('COMMON = r')])

EASED += r'''
ENDS, INSIDE = nil, true
GetInstanceBootTimeRemaining = function() return ENDS and math.max(0, ENDS - GetTime()) or 0 end
IsInInstance = function() return INSIDE, INSIDE and "party" or "none" end
GetInstanceInfo = function() return "The Stockade" end
'''
run_eased(r'''
local f = NS.bootRing.frame
local function S(w) if not f._shown then return P(w .. ": (hidden)") end
  local seg = 0 for _, l in ipairs(f.fill) do if l._shown then seg = seg + 1 end end
  P(string.format("%s: [%s | %s | %s] fill %d", w, tostring(f.title._text), tostring(f.value._text), tostring(f.label._text), seg)) end
S("idle"); ENDS = GetTime() + 60; Fire("INSTANCE_BOOT_START"); Advance(1); S("removed from the group"); Advance(29); S("half way"); Advance(20); S("10 s left")
ENDS = nil; Fire("INSTANCE_BOOT_STOP"); Advance(1); S("back in a group"); Advance(5); S("later")
ENDS = GetTime() + 60; Fire("INSTANCE_BOOT_START"); Advance(59.5); S("last second"); Fire("PLAYER_LEAVING_WORLD"); INSIDE = false; ENDS = nil; Fire("INSTANCE_BOOT_STOP"); Fire("PLAYER_ENTERING_WORLD"); Advance(1); S("teleported out")
INSIDE = true; ENDS = GetTime() + 40; Fire("PLAYER_ENTERING_WORLD"); Advance(1); S("reload with 40 s left"); ENDS = nil; Advance(10); S("the game stops saying"); Advance(40); S("over")
CircletDB.bootEnabled = false; ENDS = GetTime() + 60; Fire("INSTANCE_BOOT_START"); Advance(2); S("turned off"); Fire("INSTANCE_BOOT_STOP"); CircletDB.bootEnabled = true; Advance(6)
SlashCmdList.CIRCLET("removal"); Advance(3); S("preview"); Advance(9); S("preview 12 s")
''')
