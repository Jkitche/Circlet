-- Circlet: The /circ slash command (also /circlet).
local ADDON_NAME, ns = ...

local Print = ns.Print

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
-- Built from the ring registry (each ring's preview and its names) and the commands
-- features add with ns.RegisterCommand, so nothing here needs changing for a new ring.

-- Each ring's first slash name, for messages.
local function RingNames()
    local names = {}
    for _, def in ipairs(ns.RINGS) do
        table.insert(names, def.slash and def.slash[1] or def.key)
    end
    return table.concat(names, ", ")
end

-- /circ edit [ring] and /circ resetpos [ring]: one ring by any of its names, or all.
local function ForRing(arg, one, all)
    local def = ns.FindRing(arg)
    if def then
        one(def.key)
    elseif arg == "" or arg == "all" then
        all()
    else
        Print("Unknown ring '" .. arg .. "'. Use " .. RingNames() .. " or all.")
    end
end

local function Help()
    Print("commands:")
    local lines = { { "/circ", "open the options window" } }
    for _, def in ipairs(ns.RINGS) do
        if def.preview and def.slash then table.insert(lines, { "/circ " .. def.slash[1], def.help }) end
    end
    for _, c in ipairs(ns.COMMANDS) do
        if c.help then table.insert(lines, { "/circ " .. (c.usage or c.names[1]), c.help }) end
    end
    table.insert(lines, { "/circ move [ring]", "move one ring, or all of them (also /circ edit)" })
    table.insert(lines, { "/circ resetpos [ring]", "move one ring (or all) back to its default spot" })
    for _, l in ipairs(lines) do
        print(string.format("  %-15s - %s", l[1], l[2]))
    end
end

-- Commands get the rest of the line lower-cased, and as typed (for labels and names).
local function Run(msg)
    local cmd, arg = strtrim(msg or ""):lower():match("^(%S*)%s*(.-)$")
    local _, rawArg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    if cmd == "" or cmd == "config" or cmd == "options" then
        ns.OpenOptions()
    elseif cmd == "edit" or cmd == "move" or cmd == "unlock" or cmd == "lock" then
        ForRing(arg, ns.ToggleRingEditing, ns.ToggleAllEditing)
    elseif cmd == "resetpos" or cmd == "resetpositions" then
        ForRing(arg, ns.ResetPosition, ns.ResetPositions)
    else
        for _, def in ipairs(ns.RINGS) do
            for _, name in ipairs(def.slash or {}) do
                if name == cmd and def.preview then return def.preview() end
            end
        end
        for _, c in ipairs(ns.COMMANDS) do
            for _, name in ipairs(c.names) do
                if name == cmd then return c.fn(arg, rawArg) end
            end
        end
        Help()
    end
end

SLASH_CIRCLET1 = "/circ"
SLASH_CIRCLET2 = "/circlet"
SlashCmdList.CIRCLET = Run
