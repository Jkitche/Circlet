from lupa import LuaRuntime

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(open('mock.lua').read())
lua.execute('''
local cf = CreateFrame; CreateFrame = function(k, n, p, t) local f = cf(k, n, p, t); f._parent = p; if n then _G[n] = f end
  if k == "ModelScene" and not NO_SCENE then
    SCENE = f
    f.CreateActor = function() local a = { _shown = true }
      function a:SetModelByFileID(id) self.id = id return true end
      function a:IsLoaded() return true end
      function a:GetActiveBoundingBox() return { x = -1, y = -1, z = 0 }, { x = 1, y = 1, z = 1.5 } end
      function a:SetUseCenterForOrigin() end function a:SetPosition() end function a:SetYaw() end
      f._actor = a return a end
    f.SetCameraPosition = function(me, x, y, z) me._cam = { x, y, z } end
    f.SetCameraOrientationByYawPitchRoll = function() end
  end
  return f end
function Scene() if not SCENE or SCENE._shown == false then return "no model" end return "model " .. tostring(SCENE._actor and SCENE._actor.id) end
-- Loss of control: LOC[unit] = { { locType, displayText, iconTexture, timeRemaining, duration } ... }; HIDE hides the entries.
LOC, HIDE = {}, false
local function Secret(v) return { secret = true, v = v } end
C_LossOfControl = {
  GetActiveLossOfControlDataCountByUnit = function(u) return #(LOC[u] or {}) end,
  GetActiveLossOfControlDataByUnit = function(u, i) local d = (LOC[u] or {})[i]; if not d then return nil end
    if HIDE then return { locType = Secret(d[1]), displayText = Secret(d[2]), iconTexture = Secret(d[3]),
      timeRemaining = Secret(d[4]), duration = Secret(d[5]), priority = 5, displayType = 2 } end
    return { locType = d[1], displayText = d[2], iconTexture = d[3], timeRemaining = d[4], duration = d[5], priority = 5, displayType = 2 } end,
  GetActiveLossOfControlDuration = function(u, i) return (LOC[u] or {})[i] and { dur = true } or nil end,
}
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
function C() local f = Ring("cc") return f and T(f) or "(hidden)" end
function FxOn() local f = Ring("cc"); if not (f and f.ccFx) then return "-" end local t = {} for k, x in pairs(f.ccFx.t) do if x._shown ~= false then t[#t + 1] = (k:gsub("%d+$", "")) end end
  table.sort(t); local seen, out = {}, {} for _, k in ipairs(t) do if not seen[k] then seen[k] = true; out[#out + 1] = k end end return table.concat(out, ",") end

P("on by default: " .. tostring(CircletDB.ccEnabled) .. ", watching " .. tostring(CircletDB.ccWatch))
P("nothing on anyone: " .. C())
LOC.player = { { "STUN", "Stunned", 132298, 3, 4 } }; Advance(0.5); P("you, stunned: " .. C() .. " | fx " .. FxOn())
LOC.player = { { "CONFUSE", "Polymorphed", 136071, 6, 8 } }; Advance(0.5); P("you, polymorphed: " .. C() .. " | fx " .. FxOn())
LOC.player = { { "SILENCE", "Silenced", 136164, 2, 3 } }; Advance(0.5); P("you, silenced: " .. C() .. " | fx " .. FxOn())
LOC.player = { { "FEAR", "Feared", 136183, 5, 8 }, { "ROOT", "Rooted", 1, 2, 3 } }; Advance(0.5); P("you, feared and rooted: " .. C() .. " | fx " .. FxOn())
LOC.player = { { "ROOT", "Rooted", 136100, 4, 8 } }; Advance(0.5); P("you, rooted: " .. C() .. " | fx " .. FxOn() .. " | " .. Scene())
local cam = SCENE and SCENE._cam; P("camera above and behind: " .. tostring(cam and cam[1] > 0 and cam[3] > 0))
LOC.player = { { "DISARM", "Disarmed", 132343, 5, 10 } }; Advance(0.5); P("you, disarmed: " .. C() .. " | fx " .. FxOn() .. " | " .. Scene())
LOC.player = { { "PACIFY", "Pacified", 1, 5, 10 } }; Advance(0.5); P("you, pacified (other): " .. C() .. " | fx " .. FxOn())
local f0 = Ring("cc"); f0.ccFx.scene:Hide(); f0.ccFx.scene = nil; f0.ccFx.sceneFailed = true
LOC.player = { { "ROOT", "Rooted", 136100, 4, 8 } }; Advance(1); P("rooted, no model scenes: " .. C() .. " | fx " .. FxOn())
f0.ccFx.sceneFailed = nil
-- Hidden (combat): "Controlled", full, the game's own countdown.
HIDE = true; LOC.player = { { "STUN", "Stunned", 132298, 3, 4 } }; Advance(0.5)
local f = Ring("cc"); P("hidden: " .. C() .. " | fx " .. FxOn() .. " | countdown " .. tostring(f and f.ccCd and f.ccCd._shown ~= false))
HIDE = false; LOC.player = {}; Advance(2); P("free: " .. C())
-- Your target: both (the default) shows it while you're free; you come first.
UNITS.target = { hp = 600, max = 1200, name = "Defias Bandit", level = 18, reaction = 2 }
LOC.target = { { "CONFUSE", "Sapped", 132310, 20, 30 } }; Advance(0.5); P("target sapped: " .. C())
LOC.player = { { "STUN", "Stunned", 132298, 3, 4 } }; Advance(0.5); P("both, you stunned too: " .. C())
CircletDB.ccWatch = "target"; Advance(0.5); P("watch target only: " .. C())
CircletDB.ccWatch = "player"; LOC.player = {}; Advance(2); P("watch you only, you free: " .. C())
CircletDB.ccWatch = "both"; LOC.target = {}; Advance(2)
-- Effects off: just the color.
CircletDB.ccEffects = false; LOC.player = { { "STUN", "Stunned", 132298, 3, 4 } }; Advance(0.5); P("effects off: " .. C() .. " | fx " .. FxOn())
CircletDB.ccEffects = true; LOC.player = {}; Advance(2)
Slash("cc"); Advance(1); P("preview: " .. C() .. " | fx " .. FxOn()); Advance(3); P("preview, 3s on: " .. C() .. " | fx " .. FxOn()); Advance(25)
Slash("ccdebug")
''')
print("\n".join(lua.eval("OUT").values()))
print("ERRORS:", dict(lua.eval("ERRORS")))
