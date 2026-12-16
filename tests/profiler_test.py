# The profiler (Features/Profiler.lua): timing rings' scripts and event handlers while its
# window is open, and putting every script back when it closes.
# The mock has no GetChildren / HasScript: frames note their children as they're made.
CHILDREN = '''
local cf = CreateFrame
CreateFrame = function(k, n, p, t)
  local f = cf(k, n, p, t)
  if p then p._kids = p._kids or {}; table.insert(p._kids, f) end
  return f
end
RegionMethods.GetChildren = function(s) return table.unpack(s._kids or {}) end
RegionMethods.HasScript = function() return true end
RegionMethods.IsProtected = function() return false end
'''
exec(
    open('profile_test.py')
    .read()
    .split("lua.execute('''\n-- existing install")[0]
    .replace('"PRE = 1; lua.eval', '"PRE = 1; lua.execute(CHILDREN); lua.eval')
)
lua.execute('''
CircletDB = {}
Fire("ADDON_LOADED", "Circlet"); Fire("PLAYER_ENTERING_WORLD", true, false); Advance(1)
local ns = NS
P("summary: " .. ns.ProfilerSummary():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%d%.]+ [KM]B", "N"))
-- A ring that's drawing: the clock.
local clock = ns.RingHolders().clock
local before = {}
local function Scripts(f, out, d)
  if f.HasScript and f:HasScript("OnUpdate") then out[f] = f:GetScript("OnUpdate") end
  for _, c in ipairs({ f:GetChildren() }) do Scripts(c, out, d + 1) end
  return out
end
local holders, origs = ns.RingHolders(), {}
for k, h in pairs(holders) do Scripts(h, origs, 0) end
local n = 0; for _ in pairs(origs) do n = n + 1 end
P("ring scripts before: " .. n)
Slash("profiler"); P("on: " .. tostring(ns.Profiler.on))
ns.ShowXPPreview = ns.ShowXPPreview
Slash("xp"); Advance(2)
Fire("PLAYER_TARGET_CHANGED"); Fire("UNIT_HEALTH", "player"); Advance(1)
local rows = ns.ProfilerRows("cpu")
P("rows: " .. #rows)
local names = {}
for _, r in ipairs(rows) do names[#names + 1] = r.name .. "(" .. r.kind .. ")" end
table.sort(names); P("parts: " .. table.concat(names, " "))
local same = 0; local now = {}
for k, h in pairs(holders) do Scripts(h, now, 0) end
for f, s in pairs(now) do if origs[f] and origs[f] ~= s then same = same + 1 end end
P("wrapped while on: " .. same)
Slash("profiler"); P("off: " .. tostring(ns.Profiler.on) .. " prof=" .. tostring(ns.prof))
now = {}
for k, h in pairs(holders) do Scripts(h, now, 0) end
local changed = 0
for f, s in pairs(now) do if origs[f] and origs[f] ~= s then changed = changed + 1 end end
P("scripts not put back: " .. changed)
local b, a = ns.ProfilerCollect(); P("collect: " .. type(b) .. " " .. type(a))
P("source: " .. ns.Profiler.SourceOf("Interface/AddOns/Circlet/Rings/Combat/Swing.lua:12: in main chunk") .. " / " .. ns.Profiler.SourceOf(nil))
-- The options page: its figures, and the window from its button.
Slash(""); local UI = ns.OptionsUI; UI.SelectPage("profiler"); P("page: " .. UI.current)
local found = {}
UI.EachCell(function(c) if c.opt and c.opt.type == "execute" then found[#found + 1] = tostring(UI.Eval(c.opt.name, c.info)) end end)
table.sort(found); P("buttons: " .. table.concat(found, ", "))
Advance(1.2)
''')
print("\n".join(lua.eval("OUT").values()))
print("ERRORS:", dict(lua.eval("ERRORS")))
