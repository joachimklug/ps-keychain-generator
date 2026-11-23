-- Plans the keychain shape as plain numbers. This module uses no PrusaSlicer API.
--
-- Coordinates are in mm in the keychain's own space: the raised text's bounding box spans
-- [0, text_width] x [0, text_height_mm], and z = 0 is the bottom of the base.
-- A body is a list of pieces: { kind = "box", x, y, width, depth } or
-- { kind = "disc", x, y, radius }, where a disc's x and y are its center.

local MAX_MODEL_SIZE = 1000
-- Pieces thinner than this are left out, so no zero-size meshes reach PrusaSlicer.
local MIN_PIECE_SIZE = 0.01

-- The outline is the text copied around circles of the border radius. Neighboring copies
-- are at most this far apart, so strokes at least this wide leave no gaps between them.
local OUTLINE_MAX_STEP = 1.0
local OUTLINE_MIN_COPIES = 12

-- Keychain ring. The ring around the hole is at least this wide, or the hole radius for
-- larger holes, matching the QR Code Generator's keychain tab.
local MIN_RING_WALL = 2.5
-- How far the ring reaches into the body, so the two always fuse.
local RING_OVERLAP = 1

-- The rounded rectangle never has corners tighter than this.
local MIN_CORNER_RADIUS = 1.5

local function ring_copies(radius)
    return math.max(OUTLINE_MIN_COPIES, math.ceil(2 * math.pi * radius / OUTLINE_MAX_STEP))
end

-- Returns the offsets at which to copy the text to build the outline body: the text itself,
-- a ring at half the border, and a ring at the full border. The inner ring fills what the
-- outer one leaves open inside small letters and around thin strokes.
local function outline_offsets(border)
    local offsets = { { x = 0, y = 0 } }
    for _, radius in ipairs({ border / 2, border }) do
        local count = ring_copies(radius)
        for index = 0, count - 1 do
            local angle = 2 * math.pi * index / count
            offsets[#offsets + 1] = { x = radius * math.cos(angle), y = radius * math.sin(angle) }
        end
    end
    return offsets
end

local function add_box(pieces, x, y, width, depth)
    if width >= MIN_PIECE_SIZE and depth >= MIN_PIECE_SIZE then
        pieces[#pieces + 1] = { kind = "box", x = x, y = y, width = width, depth = depth }
    end
end

-- A rectangle with rounded corners: two overlapping bars in a cross plus four corner discs.
local function rounded_rectangle_pieces(x, y, width, depth, radius)
    local pieces = {}
    if radius < MIN_PIECE_SIZE then
        add_box(pieces, x, y, width, depth)
        return pieces
    end
    add_box(pieces, x, y + radius, width, depth - 2 * radius)
    add_box(pieces, x + radius, y, width - 2 * radius, depth)
    for _, corner in ipairs({
        { x + radius, y + radius }, { x + width - radius, y + radius },
        { x + radius, y + depth - radius }, { x + width - radius, y + depth - radius }
    }) do
        pieces[#pieces + 1] = { kind = "disc", x = corner[1], y = corner[2], radius = radius }
    end
    return pieces
end

-- Returns the body pieces and the body's bounding box for the rounded and pill shapes.
-- The outline shape is built from text copies instead, so it has no pieces here.
local function plan_body(shape, text_width, text_depth, border)
    local depth = text_depth + 2 * border
    if shape == "outline" then
        return {
            pieces = {},
            min_x = -border, max_x = text_width + border,
            min_y = -border, max_y = text_depth + border
        }
    end

    if shape == "rounded" then
        local width = text_width + 2 * border
        local radius = math.min(math.max(border, MIN_CORNER_RADIUS), width / 2, depth / 2)
        return {
            pieces = rounded_rectangle_pieces(-border, -border, width, depth, radius),
            min_x = -border, max_x = text_width + border,
            min_y = -border, max_y = text_depth + border
        }
    end

    -- Pill: a bar with half-disc ends as tall as the body. Each end's center sits far enough
    -- inside the text that the text's corners stay within the end, even with no border.
    local radius = depth / 2
    local center_y = text_depth / 2
    local inset = math.sqrt(math.max(0, radius * radius - center_y * center_y)) - border
    local left = inset
    local right = math.max(text_width - inset, left)
    local pieces = {}
    add_box(pieces, left, -border, right - left, depth)
    pieces[#pieces + 1] = { kind = "disc", x = left, y = center_y, radius = radius }
    pieces[#pieces + 1] = { kind = "disc", x = right, y = center_y, radius = radius }
    return {
        pieces = pieces,
        min_x = left - radius, max_x = right + radius,
        min_y = -border, max_y = text_depth + border
    }
end

-- Returns the ring for side "left" or "top", or nil for "none": a disc with the hole in its
-- center, and a neck that joins it to the body. The neck reaches under the text, where the
-- body always has material, so the ring holds even when the first letter leaves a gap.
local function plan_ring(side, hole_diameter, body, text_width, text_depth)
    if side == "none" then
        return nil
    end
    local hole_radius = hole_diameter / 2
    local outer_radius = hole_radius + math.max(MIN_RING_WALL, hole_radius)
    local center, neck

    if side == "left" then
        center = { x = body.min_x - outer_radius + RING_OVERLAP, y = text_depth / 2 }
        local neck_end = math.min(text_width / 2, text_depth * 0.4)
        neck = {
            kind = "box",
            x = center.x,
            y = center.y - outer_radius,
            width = neck_end - center.x,
            depth = 2 * outer_radius
        }
    else
        center = { x = text_width / 2, y = body.max_y + outer_radius - RING_OVERLAP }
        local neck_start = text_depth / 2
        neck = {
            kind = "box",
            x = center.x - outer_radius,
            y = neck_start,
            width = 2 * outer_radius,
            depth = center.y - neck_start
        }
    end

    return {
        center = center,
        outer_radius = outer_radius,
        hole_radius = hole_radius,
        pieces = { neck, { kind = "disc", x = center.x, y = center.y, radius = outer_radius } }
    }
end

-- Returns the bounding box of the whole keychain and checks it fits PrusaSlicer's limits.
local function keychain_bounds(name, body, ring)
    local bounds = { min_x = body.min_x, max_x = body.max_x, min_y = body.min_y, max_y = body.max_y }
    if ring then
        bounds.min_x = math.min(bounds.min_x, ring.center.x - ring.outer_radius)
        bounds.max_y = math.max(bounds.max_y, ring.center.y + ring.outer_radius)
    end
    if bounds.max_x - bounds.min_x > MAX_MODEL_SIZE or bounds.max_y - bounds.min_y > MAX_MODEL_SIZE then
        error(("The keychain for \"%s\" would be larger than %g mm. Use a smaller text size."):format(
            name, MAX_MODEL_SIZE), 0)
    end
    return bounds
end

-- Returns the top Z of the first layer that prints only raised text. PrusaSlicer slices each
-- layer at its middle, so this is the first layer whose middle lies above the base.
local function first_text_layer_z(base_height, text_height, layer_height, first_layer_height)
    local top = first_layer_height
    local height = first_layer_height
    while top - height / 2 <= base_height + 1e-6 do
        top = top + layer_height
        height = layer_height
    end
    if top - height / 2 >= base_height + text_height - 1e-6 then
        error(("The raised text is too thin for %g mm layers. Increase the raised text height to at least %g mm."):format(
            layer_height, layer_height), 0)
    end
    return top
end

return {
    outline_offsets = outline_offsets,
    plan_body = plan_body,
    plan_ring = plan_ring,
    keychain_bounds = keychain_bounds,
    first_text_layer_z = first_text_layer_z
}
