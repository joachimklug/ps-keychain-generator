-- Reads and checks the dialog values. This module uses no PrusaSlicer API, so every check
-- runs before the plugin builds geometry or changes the bed.

local MAX_NAMES = 20
local MAX_NAME_CHARS = 32
local MAX_NAMES_FIELD_BYTES = 1024

-- The dialog's combobox labels. lib_spec.lua and the command file must use the same text.
local SHAPE_OUTLINE = "Shape: outline (follows the letters)"
local SHAPE_ROUNDED = "Shape: rounded rectangle"
local SHAPE_PILL = "Shape: pill"

local RING_LEFT = "Ring: left"
local RING_TOP = "Ring: top"
local RING_NONE = "Ring: none"

local TWO_COLOR_OFF = "Two colors: off"
local TWO_COLOR_CHANGE = "Two colors: color change (one nozzle)"
local TWO_COLOR_TOOL = "Two colors: second tool (multi-tool)"

local SHAPES = {
    [SHAPE_OUTLINE] = "outline",
    [SHAPE_ROUNDED] = "rounded",
    [SHAPE_PILL] = "pill"
}
local RINGS = {
    [RING_LEFT] = "left",
    [RING_TOP] = "top",
    [RING_NONE] = "none"
}
local TWO_COLORS = {
    [TWO_COLOR_OFF] = "off",
    [TWO_COLOR_CHANGE] = "color_change",
    [TWO_COLOR_TOOL] = "tool"
}

-- PrusaSlicer may run plugins without the utf8 library; fall back to bytes then.
local function char_count(text)
    return (utf8 and utf8.len(text)) or #text
end

local function trim(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function check_range(value, label, min, max)
    if type(value) ~= "number" or not (value >= min and value <= max) then
        error(("%s must be between %g and %g mm."):format(label, min, max), 0)
    end
    return value + 0.0
end

-- Splits the names field at commas. Empty entries, such as from a trailing comma, are skipped.
local function parse_names(field)
    if type(field) ~= "string" then
        error("Enter a name, or several names separated by commas.", 0)
    end
    if #field > MAX_NAMES_FIELD_BYTES then
        error("The names field must be at most " .. MAX_NAMES_FIELD_BYTES .. " bytes.", 0)
    end
    if field:find("%c") then
        error("Names can't contain control characters such as line breaks.", 0)
    end

    local names = {}
    for entry in (field .. ","):gmatch("([^,]*),") do
        local name = trim(entry)
        if name ~= "" then
            if #names == MAX_NAMES then
                error(("Enter at most %d names at a time."):format(MAX_NAMES), 0)
            end
            -- utf8.len returns nil for invalid UTF-8.
            if utf8 and utf8.len(name) == nil then
                error("A name contains characters PrusaSlicer can't read. Retype it.", 0)
            end
            if char_count(name) > MAX_NAME_CHARS then
                error(("\"%s\" is longer than %d characters. Shorten it."):format(name, MAX_NAME_CHARS), 0)
            end
            names[#names + 1] = name
        end
    end
    if #names == 0 then
        error("Enter a name, or several names separated by commas.", 0)
    end
    return names
end

local function parse_choice(value, choices, default, label)
    -- PrusaSlicer may pass nothing for an untouched combobox; use its first entry then.
    if value == nil or value == "" then
        return choices[default]
    end
    local choice = choices[value]
    if choice == nil then
        error(("Unknown %s: %s"):format(label, tostring(value)), 0)
    end
    return choice
end

-- Returns the checked dialog values. Sizes are in mm.
local function parse(opts)
    local spec = {
        names = parse_names(opts.names),
        text_size = check_range(opts.text_size, "Text size", 3, 100),
        text_height = check_range(opts.text_height, "Raised text height", 0.2, 10),
        base_height = check_range(opts.base_height, "Base thickness", 0.4, 20),
        shape = parse_choice(opts.shape, SHAPES, SHAPE_PILL, "shape"),
        ring = parse_choice(opts.ring, RINGS, RING_LEFT, "ring position"),
        two_color = parse_choice(opts.two_color, TWO_COLORS, TWO_COLOR_OFF, "two-color mode")
    }

    -- The outline needs some border to join the letters; the other shapes can hug the text.
    if spec.shape == "outline" then
        spec.border = check_range(opts.border, "Border around the text for the outline shape", 1, 10)
    else
        spec.border = check_range(opts.border, "Border around the text", 0, 30)
    end

    if spec.ring ~= "none" then
        spec.hole_diameter = check_range(opts.hole_diameter, "Ring hole diameter", 2, 15)
    end
    return spec
end

return {
    parse = parse,
    char_count = char_count
}
