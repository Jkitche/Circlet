from lupa import LuaRuntime

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(open('mock.lua').read())
lua.execute('''
local cf = CreateFrame; CreateFrame = function(k, n, p, t) local f = cf(k, n, p, t); f._parent = p; if n then _G[n] = f end return f end
math.random = function(n) return n and 1 or 0.5 end -- (the murloc's word: always the first, for the golden)
SWIM, FLY, FALL, DEAD = false, false, false, false
IsSwimming = function() return SWIM end
IsFlying = function() return FLY end
IsFalling = function() return FALL end
UnitIsDeadOrGhost = function() return DEAD end
SOUNDS = {}
PlaySound = function(id) table.insert(SOUNDS, id) end
JumpOrAscendStart = function() end
DoEmote = function() end
QUESTS = {}
C_QuestLog = { GetNumQuestLogEntries = function() return #QUESTS end,
  GetInfo = function(i) return { questID = i, isHeader = false } end,
  IsComplete = function(id) return QUESTS[id] end }
REPAIR, MONEY = 0, 0
GetRepairAllCost = function() return REPAIR, REPAIR > 0 end
GetMoney = function() return MONEY end
''')
s = open('liveedit_test.py').read()
exec(s[s.index("lua.execute('''\nUIParent._w") : s.index("chunk = lua.eval")])
lua.execute(
    'OUT = {}; function P(...) local t = {} for i=1,select("#",...) do t[i]=tostring((select(i,...))) end table.insert(OUT, table.concat(t," ")) end'
)
NSX = lua.table()
lua.globals().NS = NSX
lua.eval('function(s) return load(s, "@b") end')(open('bundle.lua').read())("Circlet", NSX)
lua.execute('''
Fire("ADDON_LOADED", "Circlet"); Fire("PLAYER_ENTERING_WORLD", true, false); Advance(1)
function T(f) local t = {} for _, g in ipairs(ALL_FS) do if g._parent == f and g._text and g._text ~= "" and not tostring(g._text):match("Drag") then table.insert(t, tostring(g._text)) end end return table.concat(t, " / ") end
function Ring(key) for _, f in ipairs(allFrames) do if f.sqKey == key and f._shown and f._alpha > 0 then return f end end end
function C(key) local f = Ring(key) return f and T(f) or "(hidden)" end
function Jump() JumpOrAscendStart() end

P("off by default: jump " .. tostring(CircletDB.jumpEnabled) .. ", murloc " .. tostring(CircletDB.murlocEnabled)
  .. ", fall " .. tostring(CircletDB.fallEnabled) .. ", regret " .. tostring(CircletDB.regretEnabled)
  .. ", dance " .. tostring(CircletDB.danceEnabled) .. ", repair " .. tostring(CircletDB.repairEnabled))
Jump(); Advance(0.3); P("a jump, ring off: " .. C("jump") .. ", counted " .. tostring(CircletDB.nonsenseStats and CircletDB.nonsenseStats.jumps))
for _, k in ipairs({ "jump", "murloc", "fall", "regret", "dance", "repair" }) do CircletDB[k .. "Enabled"] = true end

-- Jump: every jump on your feet, ranking up.
for i = 1, 9 do Jump(); Advance(0.05) end
P("nine jumps: " .. C("jump"))
Jump(); Advance(0.05); P("tenth: " .. C("jump") .. "; sounds " .. table.concat(SOUNDS, ","))
SWIM = true; Jump(); Advance(0.05); SWIM = false
FALL = true; Jump(); Advance(0.05); FALL = false
P("swimming up and mid-air don't count: " .. tostring(CircletDB.nonsenseStats.jumps))
Advance(4); P("later: " .. C("jump"))

-- Murloc: fills while you swim.
SWIM = true; Advance(20); P("swimming 20s: " .. C("murloc"))
Advance(26); P("swimming 46s: " .. C("murloc") .. (Ring("murloc") and Ring("murloc").fins and Ring("murloc").fins[1]._shown ~= false and " (fins)" or ""))
SWIM = false; Advance(5); P("ashore: " .. C("murloc"))

-- Fall-damage anxiety.
FALL = true; Advance(0.4); P("a hop: " .. C("fall"))
Advance(0.4); P("falling 0.8s: " .. C("fall"))
Advance(0.5); P("falling 1.3s: " .. C("fall"))
Advance(0.7); P("falling 2s: " .. C("fall"))
Advance(1.5); P("falling 3.5s: " .. C("fall"))
FALL = false; Advance(0.1); P("landed: " .. C("fall") .. ", courage " .. tostring(CircletDB.nonsenseStats.courage))
Advance(4)
FALL = true; Advance(4.4); FALL = false; DEAD = true; Advance(0.1); P("landed dead: " .. C("fall")); DEAD = false; Advance(4)

-- Hearthstone regret.
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 8690); Advance(0.3); P("hearthed: " .. C("regret"))
Advance(9); SOUNDS = {}
QUESTS = { false, true }
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 8690); Advance(0.3); P("hearthed with a quest done: " .. C("regret") .. "; sounds " .. table.concat(SOUNDS, ","))
Advance(9)

-- Dance: while you /dance, until you move.
DoEmote("DANCE"); Advance(35); P("dancing 35s: " .. C("dance"))
Fire("CHAT_MSG_TEXT_EMOTE", "Thrall dances with you.", "Thrall"); Advance(0.3); P("someone joins: " .. C("dance"))
Fire("PLAYER_STARTED_MOVING"); Advance(3); P("walked off: " .. C("dance") .. ", lifetime " .. math.floor(CircletDB.nonsenseStats.dance))

-- Repairs: the bill and your money going down together, at a merchant.
REPAIR, MONEY = 12345, 500000; Fire("MERCHANT_SHOW")
REPAIR, MONEY = 0, 500000 - 12345; Fire("PLAYER_MONEY"); Advance(0.3); P("repaired: " .. C("repair"))
MONEY = 400000; Fire("PLAYER_MONEY"); Advance(0.3); P("bought something (not a repair): total " .. CircletDB.nonsenseStats.repairs)
Fire("MERCHANT_CLOSED"); Advance(8); P("later: " .. C("repair"))

-- Previews, and the Nonsense folder in the options.
Slash("boing"); Advance(1); P("preview: " .. C("jump")); Advance(12)
-- The icon as the ring's background, as on the other rings with an icon.
CircletDB.jumpIconBg = true; Jump(); Advance(0.3)
do local f = Ring("jump"); local b = f and f.iconBg or (f and f.bgIcon)
  P("icon as background: default was " .. tostring(NS.DEFAULTS.jumpIconBg) .. ", alpha default " .. tostring(NS.DEFAULTS.jumpIconBgAlpha)) end
CircletDB.jumpIconBg = false
''')
print("\n".join(lua.eval("OUT").values()))
print("ERRORS:", dict(lua.eval("ERRORS")))
