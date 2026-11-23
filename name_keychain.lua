info = {
    id = "name_keychain",
    type = "project.plugin",
    title = "Name Keychain Generator",
    menu = "Name Keychain Generator",
    -- The combobox labels must match lib_spec.lua. The first entry is the default.
    params = {
        { name = "names",       label = "Names, comma-separated (press A to arrange)", type = "string", default = "Alex" },
        { name = "font",        label = "Font",                                        type = "font" },
        { name = "text_size",   label = "Text size (mm)",                              type = "float",  default = 14 },
        { name = "text_height", label = "Raised text height (mm)",                     type = "float",  default = 1.2 },
        { name = "base_height", label = "Base thickness (mm)",                         type = "float",  default = 3 },
        {
            name = "shape",
            label = "Shape",
            type = "combobox",
            allowed_values = { "Shape: pill", "Shape: rounded rectangle", "Shape: outline (follows the letters)" }
        },
        { name = "border", label = "Border around the text (mm)", type = "float", default = 3 },
        {
            name = "ring",
            label = "Ring",
            type = "combobox",
            allowed_values = { "Ring: left", "Ring: top", "Ring: none" }
        },
        { name = "hole_diameter", label = "Ring hole diameter (mm)", type = "float", default = 5 },
        {
            name = "two_color",
            label = "Two colors",
            type = "combobox",
            allowed_values = { "Two colors: off", "Two colors: color change (one nozzle)", "Two colors: second tool (multi-tool)" }
        }
    }
}

-- Reads the layer heights of the current bed's print preset in mm.
local function read_layer_heights(bed)
    local ok, layer, first = pcall(function()
        local presets = bed:print_presets()
        local layer_height = presets:value("layer_height")
        local first_layer_height = presets:value("first_layer_height")
        -- first_layer_height can be a percentage of the layer height.
        if type(first_layer_height) ~= "number" and first_layer_height ~= nil then
            first_layer_height = first_layer_height:get_abs_value(layer_height)
        end
        return layer_height, first_layer_height
    end)
    if not ok or type(layer) ~= "number" or layer <= 0 or type(first) ~= "number" or first <= 0 then
        error("Could not read the layer heights from the print preset, so the color change can't be placed. Choose Two colors: off, or check the print preset.", 0)
    end
    return layer, first
end

local function read_tool_count(bed)
    local ok, count = pcall(function()
        return bed:printer_config().tool_count
    end)
    if ok and type(count) == "number" then
        return count
    end
    return nil
end

-- The font param passes a font descriptor. Fall back to the default font if it is missing.
-- Always pass a font to emboss_text: in PrusaSlicer 3.0.0-alpha14, emboss_text without one
-- can crash the whole app, even though the API marks it as optional.
local function resolve_font(font)
    if type(font) == "userdata" or type(font) == "table" then
        return font
    end
    if type(font) == "string" and font ~= "" then
        local found = api.get_font(font)
        if found ~= nil then
            return found
        end
        error(("PrusaSlicer can't find the font \"%s\". Choose another font."):format(font), 0)
    end
    local default = api.get_default_font()
    if default == nil then
        error("PrusaSlicer has no font available for the text.", 0)
    end
    return default
end

local function generate(opts)
    local spec = require("lib_spec").parse(opts)
    local geometry = require("lib_keychain_geometry")

    local keychains = geometry.build_all(spec, resolve_font(opts.font))

    -- Check the two-color mode before adding anything, so a problem leaves the bed unchanged.
    local bed = api.project:current_bed()
    local color_change_z
    if spec.two_color == "color_change" then
        local layer_height, first_layer_height = read_layer_heights(bed)
        color_change_z = require("lib_layout").first_text_layer_z(
            spec.base_height, spec.text_height, layer_height, first_layer_height)
    elseif spec.two_color == "tool" then
        local tool_count = read_tool_count(bed)
        if tool_count == nil or tool_count < geometry.TEXT_TOOL then
            error("The selected printer has only one tool. Choose the color change (one nozzle) instead.", 0)
        end
    end

    if color_change_z then
        -- Inserted as custom G-code: the printer pauses for the filament change, but PrusaSlicer's
        -- preview stays one color and the print time estimate doesn't include the change.
        -- Insert it before add_object: PrusaSlicer 3.0.0-alpha14 only picks up the G-code at the
        -- next scene change, and adding the keychains is that change.
        api.project:insert_layer_custom_gcode(bed, color_change_z, "M600")
    end
    geometry.add_keychains(keychains)
end

-- PrusaSlicer does not show errors from plugin commands, so lib_error_plate.lua shows them on the bed.
function execute(opts)
    require("lib_error_plate").run(generate, opts)
end
