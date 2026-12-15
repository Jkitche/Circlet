-- Circlet: Sharing profiles: a profile's settings as a string you can paste to someone.
local ADDON_NAME, ns = ...

local DEFAULTS, LEARNED, Print, Copy = ns.DEFAULTS, ns.LEARNED, ns.Print, ns.Copy

---------------------------------------------------------------------------
-- The string
---------------------------------------------------------------------------
-- Export keeps only the settings that differ from the defaults (so a fresh profile is a
-- short string), packs them into a tiny typed format and encodes that as base64 behind a
-- "!CIRC1!" tag. Import reads it back without ever running it as code, keeps only keys
-- Circlet knows (of the right type), and saves them as a new profile, which it switches to:
-- importing never overwrites a profile you already have.
--
-- Format, one value at a time: T<pairs>} a table (key then value, repeated), S<len>:<bytes>
-- a string, N<number>; a number, B1 / B0 a boolean.

local TAG = "!CIRC1!"
local MAX_DEPTH = 12
local MAX_LEN = 400000

local function Same(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do
        if not Same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

local function Num(n)
    if n == math.floor(n) and math.abs(n) < 2 ^ 53 then return string.format("%d", n) end
    return string.format("%.10g", n)
end

local function Pack(v, out, depth)
    local t = type(v)
    if t == "string" then
        out[#out + 1] = "S" .. #v .. ":" .. v
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then v = 0 end
        out[#out + 1] = "N" .. Num(v) .. ";"
    elseif t == "boolean" then
        out[#out + 1] = v and "B1" or "B0"
    elseif t == "table" and depth < MAX_DEPTH then
        out[#out + 1] = "T"
        -- Sorted keys, so the same settings always give the same string.
        local keys = {}
        for k in pairs(v) do
            local kt = type(k)
            if (kt == "string" or kt == "number") and type(v[k]) ~= "function" then keys[#keys + 1] = k end
        end
        table.sort(keys, function(a, b)
            if type(a) ~= type(b) then return type(a) == "number" end
            return a < b
        end)
        for _, k in ipairs(keys) do
            Pack(k, out, depth + 1)
            Pack(v[k], out, depth + 1)
        end
        out[#out + 1] = "}"
    else
        out[#out + 1] = "B0" -- something that can't be shared (a function, too deep): false
    end
end

-- Returns value, next position; or nil on anything malformed.
local function Unpack(s, i, depth)
    local c = s:sub(i, i)
    if c == "S" then
        local len, at = s:match("^(%d+):()", i + 1)
        len = tonumber(len)
        if not len or at + len - 1 > #s then return nil end
        return s:sub(at, at + len - 1), at + len
    elseif c == "N" then
        local num, at = s:match("^([%-%d%.eE+]+);()", i + 1)
        num = tonumber(num)
        if not num then return nil end
        return num, at
    elseif c == "B" then
        local b = s:sub(i + 1, i + 1)
        if b ~= "1" and b ~= "0" then return nil end
        return b == "1", i + 2
    elseif c == "T" then
        if depth >= MAX_DEPTH then return nil end
        local t = {}
        i = i + 1
        while s:sub(i, i) ~= "}" do
            if i > #s then return nil end
            local k, v
            k, i = Unpack(s, i, depth + 1)
            if k == nil or (type(k) ~= "string" and type(k) ~= "number") then return nil end
            v, i = Unpack(s, i, depth + 1)
            if v == nil then return nil end
            t[k] = v
        end
        return t, i + 1
    end
    return nil
end

---------------------------------------------------------------- base64
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_INDEX = {}
for i = 1, 64 do
    B64_INDEX[B64:byte(i)] = i - 1
end

local function ToBase64(s)
    local out = {}
    for i = 1, #s, 3 do
        local a, b, c = s:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1 = math.floor(n / 262144) % 64
        local c2 = math.floor(n / 4096) % 64
        local c3 = math.floor(n / 64) % 64
        local c4 = n % 64
        out[#out + 1] = B64:sub(c1 + 1, c1 + 1)
            .. B64:sub(c2 + 1, c2 + 1)
            .. (b and B64:sub(c3 + 1, c3 + 1) or "=")
            .. (c and B64:sub(c4 + 1, c4 + 1) or "=")
    end
    return table.concat(out)
end

local function FromBase64(s)
    s = s:gsub("[^%w%+/]", "") -- whitespace, line breaks and padding a paste picks up
    local out = {}
    for i = 1, #s, 4 do
        local n, got = 0, 0
        for j = 0, 3 do
            local v = B64_INDEX[s:byte(i + j) or -1]
            if v then got = got + 1 end
            n = n * 64 + (v or 0)
        end
        if got < 2 then break end
        local a = math.floor(n / 65536) % 256
        local b = math.floor(n / 256) % 256
        local c = n % 256
        out[#out + 1] = string.char(a)
        if got > 2 then out[#out + 1] = string.char(b) end
        if got > 3 then out[#out + 1] = string.char(c) end
    end
    return table.concat(out)
end

---------------------------------------------------------------- settings in and out
-- Saved settings that belong to one character, not to a look you'd share.
local function Shareable(k) return DEFAULTS[k] ~= nil and not LEARNED[k] end

-- The current profile's settings that differ from the defaults, as a string.
local function ExportString()
    if ns.SaveProfile then ns.SaveProfile() end
    local name = ns.CurrentProfile and ns.CurrentProfile() or "Default"
    local settings = {}
    for k in pairs(DEFAULTS) do
        if Shareable(k) and CircletDB[k] ~= nil and not Same(CircletDB[k], DEFAULTS[k]) then
            settings[k] = CircletDB[k]
        end
    end
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")
    local out = {}
    Pack({ name = name, version = version or "?", s = settings }, out, 0)
    return TAG .. ToBase64(table.concat(out))
end

-- Reads a string back: the table of settings and the name it was exported under; or nil
-- and why not.
local function ReadString(text)
    if type(text) ~= "string" then return nil, "There's nothing to import." end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, "Paste a Circlet string first." end
    if #text > MAX_LEN then return nil, "That string is too long to be a Circlet profile." end
    local body = text:match("^" .. TAG:gsub("%p", "%%%0") .. "(.+)$")
    if not body then return nil, "That isn't a Circlet profile string (they start with " .. TAG .. ")." end
    local raw = FromBase64(body)
    local data, at = Unpack(raw, 1, 0)
    if type(data) ~= "table" or at ~= #raw + 1 or type(data.s) ~= "table" then
        return nil, "That string is damaged: copy the whole of it and try again."
    end
    local settings, count, skipped = {}, 0, 0
    for k, v in pairs(data.s) do
        local default = DEFAULTS[k]
        if type(k) == "string" and Shareable(k) and type(v) == type(default) then
            settings[k] = v
            count = count + 1
        else
            skipped = skipped + 1 -- from a newer or older Circlet, or not a setting
        end
    end
    local name = type(data.name) == "string" and data.name or "Imported"
    return { settings = settings, name = name, count = count, skipped = skipped, version = data.version }
end

-- A profile name not taken yet: "Name", then "Name 2", "Name 3"...
local function FreeName(name)
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then name = "Imported" end
    name = name:sub(1, 48)
    local profiles = ns.ProfileStore().profiles
    if not profiles[name] then return name end
    local n = 2
    while profiles[name .. " " .. n] do
        n = n + 1
    end
    return name .. " " .. n
end

-- Imports a string as a new profile (named `name`, or what it was exported as) and
-- switches to it. Returns the new profile's name, or nil and why not.
local function ImportString(text, name)
    local got, err = ReadString(text)
    if not got then return nil, err end
    name = FreeName((name and name:match("%S")) and name or got.name)
    -- Settings the string leaves out are the defaults: fill them in so the new profile is whole.
    local profile = {}
    for k, v in pairs(DEFAULTS) do
        if Shareable(k) then profile[k] = Copy(got.settings[k] ~= nil and got.settings[k] or v) end
    end
    ns.ProfileStore().profiles[name] = profile
    ns.SwitchProfile(name)
    if got.skipped > 0 then
        Print(got.skipped .. " setting" .. (got.skipped == 1 and "" or "s") .. " in it didn't apply to this version of Circlet.")
    end
    if ns.RefreshOptions then ns.RefreshOptions() end
    return name
end

---------------------------------------------------------------------------
-- The share window
---------------------------------------------------------------------------
local W = ns.W
local HEADER, FOOTER = 52, 50
local frame

local function TextOf(box)
    local t = box:GetText()
    return type(t) == "string" and t or ""
end

local function Build()
    frame = CreateFrame("Frame", "CircletShareFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate")
    frame:SetSize(520, 380)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame:Hide()
    local skin = ns.SkinPanel(frame, { header = HEADER, footer = FOOTER })
    W.ThemePanel(frame, skin, HEADER, FOOTER)
    table.insert(UISpecialFrames, "CircletShareFrame") -- Esc closes it

    frame.title = W.Text(frame, 20, 1, 1, 1, "OVERLAY", W.TITLE_FONT)
    frame.title:SetPoint("TOPLEFT", skin.logo or frame, skin.logo and "TOPRIGHT" or "TOPLEFT", 12, skin.logo and 0 or -14)
    frame.subtitle = W.Text(frame, 12, W.MUTED[1], W.MUTED[2], W.MUTED[3])
    frame.subtitle:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 1, -4)
    frame.close = W.CloseButton(frame, function() frame:Hide() end)
    frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -11, -11)

    -- The string: a scrolling, multi-line box.
    local box = CreateFrame("Frame", nil, frame)
    box:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -(HEADER + 16))
    box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, FOOTER + 12)
    box.bg = W.Solid(box, "BACKGROUND", 0.045, 0.035, 0.04, 1)
    box.bg:SetAllPoints()
    box.border = W.Border(box, 0.28, 0.22, 0.21, 1)
    local sf = W.ScrollArea(box)
    sf:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    sf:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    local edit = CreateFrame("EditBox", nil, sf.child)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(0)
    pcall(edit.SetFont, edit, W.FONT, 11, "")
    edit:SetTextColor(0.88, 0.88, 0.88)
    edit:SetTextInsets(8, 14, 6, 6)
    edit:SetPoint("TOPLEFT", sf.child, "TOPLEFT", 0, 0)
    edit:SetWidth(488 - 2)
    sf.child:SetWidth(488 - 2)
    local function Fit()
        local h = math.max(sf:GetHeight() or 0, (edit:GetHeight() or 0))
        sf.child:SetHeight(h)
        sf:Update()
    end
    edit:SetScript("OnTextChanged", function(self, user)
        Fit()
        if frame.mode == "export" and user then
            self:SetText(frame.exported or "") -- the export is read-only
            self:HighlightText()
        end
        if frame.mode == "import" then frame.Check() end
    end)
    edit:SetScript("OnEscapePressed", function() frame:Hide() end)
    edit:SetScript("OnEditFocusGained", function(self)
        if frame.mode == "export" then self:HighlightText() end
    end)
    -- Clicking anywhere in the box puts the cursor in the text.
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    frame.edit, frame.box, frame.sf = edit, box, sf

    -- Footer: a note, the name for an import, and the buttons.
    frame.note = W.Text(frame, 11, 0.6, 0.58, 0.6)
    frame.note:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 19)
    frame.note:SetWordWrap(false)
    frame.name = W.EditBox(frame, 170, "LEFT", function() frame.Import() end)
    frame.name:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 13)
    frame.nameHint = W.Text(frame.name, 11, 0.45, 0.43, 0.45)
    frame.nameHint:SetPoint("LEFT", frame.name, "LEFT", 8, 0)
    frame.nameHint:SetText("Profile name")
    frame.name:HookScript("OnTextChanged", function(self) frame.nameHint:SetShown(TextOf(self) == "") end)
    frame.action = W.Button(frame, 130, 28, "")
    frame.action:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 11)
    frame.action:SetAccent()
    frame.note:SetPoint("RIGHT", frame.action, "LEFT", -12, 0)

    function frame.Check()
        local text = TextOf(edit)
        local got, err = ReadString(text)
        frame.action:SetEnabled(got ~= nil)
        if text:match("%S") then
            if got then
                frame.note:SetText(
                    "|cff7fd07f"
                        .. got.count
                        .. " setting"
                        .. (got.count == 1 and "" or "s")
                        .. "|r from |cffffd100"
                        .. got.name
                        .. "|r"
                )
            else
                frame.note:SetText("|cffff7060" .. err .. "|r")
            end
        else
            frame.note:SetText("")
        end
    end

    function frame.Import()
        local name, err = ImportString(TextOf(edit), TextOf(frame.name))
        if name then
            frame:Hide()
        else
            Print(err)
        end
    end
end

local function ShowExport()
    if not frame then Build() end
    frame.mode = "export"
    frame.exported = ExportString()
    frame.title:SetText("Export profile")
    frame.subtitle:SetText("Copy this string (Ctrl+C) and share it. Anyone can import it into Circlet.")
    frame.name:Hide()
    frame.note:ClearAllPoints()
    frame.note:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 19)
    frame.note:SetPoint("RIGHT", frame.action, "LEFT", -12, 0)
    frame.note:SetText("Profile |cffffd100" .. (ns.CurrentProfile() or "Default") .. "|r  ·  " .. #frame.exported .. " characters")
    frame.action:SetText("Select all")
    frame.action:SetEnabled(true)
    frame.action.onClick = function()
        frame.edit:SetFocus()
        frame.edit:HighlightText()
    end
    frame:Show()
    frame.edit:SetText(frame.exported)
    frame.edit:SetFocus()
    frame.edit:HighlightText()
end

local function ShowImport(text)
    if not frame then Build() end
    frame.mode = "import"
    frame.title:SetText("Import profile")
    frame.subtitle:SetText("Paste a Circlet string (Ctrl+V). It's saved as a new profile and switched to.")
    frame.name:Show()
    frame.name:SetText("")
    frame.nameHint:Show()
    frame.note:ClearAllPoints()
    frame.note:SetPoint("LEFT", frame.name, "RIGHT", 12, 0)
    frame.note:SetPoint("RIGHT", frame.action, "LEFT", -12, 0)
    frame.action:SetText("Import")
    frame.action.onClick = frame.Import
    frame:Show()
    frame.edit:SetText(text or "")
    frame.Check()
    frame.edit:SetFocus()
end

-- /circ export, /circ import [string]
ns.RegisterCommand({ "export" }, function() ShowExport() end, "share this profile as a string", "export")
-- (Chat lines stop at 255 characters, so most strings need the window.)
ns.RegisterCommand({ "import" }, function(_, raw)
    if raw and raw:match("%S") then
        local name, err = ImportString(raw)
        if not name then Print(err) end
    else
        ShowImport()
    end
end, "import a shared profile string", "import [string]")

-- Shared with the files loaded after this one (and the tests).
ns.ExportString = ExportString
ns.ReadProfileString = ReadString
ns.ImportString = ImportString
ns.ShowExport = ShowExport
ns.ShowImport = ShowImport
