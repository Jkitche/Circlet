# Sharing profiles (Features/Share.lua): export strings, reading them back, importing as new profiles.
exec(open('profile_test.py').read().split("lua.execute('''\n-- existing install")[0])
lua.execute('''
CircletDB = {}
Fire("ADDON_LOADED", "Circlet"); Fire("PLAYER_ENTERING_WORLD", true, false); Advance(1)
local ns = NS
local s0 = ns.ExportString(); P("fresh export: " .. s0 .. " len=" .. #s0)
CircletDB.xpSize = 150; CircletDB.repColors.custom = { r = 0, g = 0.25, b = 1 }; CircletDB.castTimes = { a = 1 }
CircletDB.honorLast = { x = { rank = 3 } }
local s = ns.ExportString(); P("export len=" .. #s)
local got = ns.ReadProfileString(s); P("read: name=" .. got.name .. " count=" .. got.count .. " skipped=" .. got.skipped .. " xpSize=" .. tostring(got.settings.xpSize) .. " castTimes=" .. tostring(got.settings.castTimes) .. " honorLast=" .. tostring(got.settings.honorLast))
-- wrapped in spaces/line breaks, as a paste might be
local wrapped = "  " .. s:sub(1, 40) .. "\\n" .. s:sub(41) .. "\\n"
P("wrapped ok=" .. tostring(ns.ReadProfileString(wrapped) ~= nil))
for _, bad in ipairs({ "", "hello", "!CIRC1!", "!CIRC1!" .. s:sub(8, 30), "!CIRC1!@@@@" }) do
  local r, err = ns.ReadProfileString(bad); P("bad -> " .. tostring(r) .. " / " .. tostring(err))
end
-- import back after resetting the live settings
ns.SwitchProfile("Default")
CircletDB.xpSize = 999
local name = ns.ImportString(s); P("imported as " .. tostring(name) .. " current=" .. ns.CurrentProfile() .. " xpSize=" .. CircletDB.xpSize .. " custom.g=" .. CircletDB.repColors.custom.g .. " castTimes.a=" .. tostring(CircletDB.castTimes and CircletDB.castTimes.a))
local name2 = ns.ImportString(s); P("again: " .. tostring(name2))
local name3 = ns.ImportString(s, "Friend's"); P("named: " .. tostring(name3) .. " profiles=" .. table.concat(select(2, ns.ProfileList()), ","))
P("Default xpSize kept=" .. CircletProfiles.profiles.Default.xpSize)
-- wrong types and unknown keys are dropped: export a doctored profile through the real encoder
CircletDB.xpSize = "big"; CircletDB.xpEnabled = 1
P("type check: count/skipped=" .. (function() local g = ns.ReadProfileString(ns.ExportString()); return g.count .. "/" .. g.skipped end)())
CircletDB.xpSize = 150; CircletDB.xpEnabled = true
ns.ShowExport(); P("export window shown")
ns.ShowImport(); P("import window shown")
Slash("export"); Slash("import " .. s); P("slash import current=" .. ns.CurrentProfile())
''')
print("\n".join(lua.eval("OUT").values()))
print("ERRORS:", dict(lua.eval("ERRORS")))
