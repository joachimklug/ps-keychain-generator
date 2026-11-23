-- Turns the plan from lib_layout.lua into PrusaSlicer volumes.
--
-- Facts from the PrusaSlicer 3.0.0-alpha14 source (ProjectApi.cpp) this module relies on:
-- - add_object and every volume copy the mesh, so one Mesh can back many volumes.
-- - Each volume's translate is its own offset in object space. The object's translate is
--   the offset of its main mesh, so all volumes share one coordinate system.
-- - add_object moves every new object to the center of the selected bed. Separate
--   keychains therefore land on top of each other until the user arranges the bed.

local layout = require("lib_layout")

-- PrusaSlicer 3.0.0-alpha14 aborts at 1,000 scene listeners. Each part adds a listener,
-- so leave room for listeners already registered by PrusaSlicer, as the QR Code Generator does.
local MAX_VOLUMES = 900
-- Text narrower or lower than this means the font has no glyphs for it.
local MIN_TEXT_SIZE = 0.1
local TEXT_TOOL = 2

-- Returns a volume that moves the mesh so its bounding box starts at (x, y, z).
-- Placing by bounds means no code depends on where a primitive puts its origin.
local function place_min(mesh, x, y, z)
    local bounds = mesh:bounds()
    return {
        mesh = mesh,
        translate = { x = x - bounds.min_x, y = y - bounds.min_y, z = z - bounds.min_z }
    }
end

-- Returns a volume that centers the mesh on (x, y) in plan view, with its bottom at z.
local function place_center(mesh, x, y, z)
    local bounds = mesh:bounds()
    return {
        mesh = mesh,
        translate = {
            x = x - (bounds.min_x + bounds.max_x) / 2,
            y = y - (bounds.min_y + bounds.max_y) / 2,
            z = z - bounds.min_z
        }
    }
end

local function piece_volume(piece, height)
    if piece.kind == "box" then
        return place_min(api.make_cube(piece.width, piece.depth, height), piece.x, piece.y, 0)
    end
    return place_center(api.make_cylinder(piece.radius, height), piece.x, piece.y, 0)
end

local function emboss(font, text, depth, size)
    local mesh = api.emboss_text { font = font, text = text, depth = depth, line_height = size }
    local bounds = mesh:bounds()
    local width = bounds.max_x - bounds.min_x
    local height = bounds.max_y - bounds.min_y
    -- An empty mesh can report infinite or inverted bounds, so compare in this direction.
    if not (width >= MIN_TEXT_SIZE and width < math.huge and height >= MIN_TEXT_SIZE and height < math.huge) then
        error(("The selected font has no letters for \"%s\". Choose another font."):format(text), 0)
    end
    return mesh, width, height
end

-- Returns the volumes of one keychain, solid body first, and the number of parts it adds.
local function build_keychain(name, spec, font)
    local text_mesh, text_width, text_depth = emboss(font, name, spec.text_height, spec.text_size)
    local body = layout.plan_body(spec.shape, text_width, text_depth, spec.border)
    local ring = nil
    if spec.ring ~= "none" then
        ring = layout.plan_ring(spec.ring, spec.hole_diameter, body, text_width, text_depth)
    end
    layout.keychain_bounds(name, body, ring)

    local volumes = {}
    if spec.shape == "outline" then
        -- The same letters as the raised text, as tall as the base, copied around the text.
        local base_mesh = emboss(font, name, spec.base_height, spec.text_size)
        for _, offset in ipairs(layout.outline_offsets(spec.border)) do
            volumes[#volumes + 1] = place_min(base_mesh, offset.x, offset.y, 0)
        end
    else
        for _, piece in ipairs(body.pieces) do
            volumes[#volumes + 1] = piece_volume(piece, spec.base_height)
        end
    end

    if ring then
        for _, piece in ipairs(ring.pieces) do
            volumes[#volumes + 1] = piece_volume(piece, spec.base_height)
        end
    end

    local text = place_min(text_mesh, 0, 0, spec.base_height)
    if spec.two_color == "tool" then
        -- A volume with params defaults to a modifier, so mark it as a solid part explicitly.
        text.type = VolumeType.Solid
        text.params = { extruder = TEXT_TOOL }
    end
    volumes[#volumes + 1] = text

    if ring then
        -- The hole runs the full model height and comes last, so it cuts through everything.
        local hole = place_center(api.make_cylinder(ring.hole_radius, spec.base_height + spec.text_height),
            ring.center.x, ring.center.y, 0)
        hole.type = VolumeType.Negative
        volumes[#volumes + 1] = hole
    end
    return volumes
end

-- Builds every keychain before touching the bed, so a problem leaves the bed unchanged.
local function build_all(spec, font)
    local keychains = {}
    local total = 0
    for _, name in ipairs(spec.names) do
        local volumes = build_keychain(name, spec, font)
        total = total + #volumes
        if total > MAX_VOLUMES then
            local hint = spec.shape == "outline"
                and " Enter fewer names, use a smaller border, or choose the rounded rectangle or pill shape."
                or " Enter fewer names."
            error(("These keychains need more than %d parts, PrusaSlicer's limit.%s"):format(MAX_VOLUMES, hint), 0)
        end
        keychains[#keychains + 1] = volumes
    end
    return keychains
end

-- Adds one object per keychain. The first volume becomes the object's main mesh.
local function add_keychains(keychains)
    for _, volumes in ipairs(keychains) do
        local first = volumes[1]
        local others = {}
        for index = 2, #volumes do
            others[#others + 1] = volumes[index]
        end
        api.project:add_object {
            mesh = first.mesh,
            translate = first.translate,
            other_volumes = others
        }
    end
end

return {
    build_all = build_all,
    add_keychains = add_keychains,
    TEXT_TOOL = TEXT_TOOL
}
