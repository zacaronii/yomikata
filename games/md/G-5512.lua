-- reader: title シャイニング・フォース 神々の遺産 (Shining Force: Kamigami no Isan, Mega Drive)
-- reader: reads the text window's rows off video memory once the page stands, each glyph by its picture
-- reader: version G-5512
-- reader: build G-5512-00
-- reader: no hooks

-- How the game keeps what it shows.
--
-- No page stands anywhere in work RAM as codes: the game draws each character straight into tiles of the VDP's
-- video memory, TEXT_FIRST on, 4 bits a pixel (the leftmost pixel in a byte's high half); the window's colour is
-- BACK (0 where nothing is drawn), and anything else is ink. A row of text is ROW_HEIGHT pixels. The tiles are
-- shown one of two ways:
-- - In the talk window, on the plane whose map is at PLANE (a 16-bit word a cell, ACROSS cells a row: the tile's
--   number in its low 11 bits, then its flips): the cells whose tiles are text tiles make the window's inside.
-- - In the opening's narration, as sprites (the sprite table at SAT: 8 bytes a sprite, its y, its size and link,
--   its first tile with palette and priority, its x): sprites TILES_HIGH tiles high of palette PALETTE, each a block
--   of tiles numbered down each column, with the window's border drawn by narrower ones around them.
--
-- The font is proportional, and two glyphs may touch. So each row is read off the window's picture (lib/cells.lua):
-- from each glyph's first column with ink, the widest picture the dictionary beside this script has (a hash to a
-- character: the cartridge's whole font). A glyph it hasn't got comes out as U+FFFD and is
-- logged for `yomikata unread`. A gap of SPACE blank columns or more is a space.
--
-- A page is said once the window's cells (or the text sprites) and their tiles have stood the same for STILL
-- frames, with some text in them, and no row cut by the window's scroll (one with ink in fewer than GLYPH_ROWS
-- pixel rows); each page once, until another comes. It reads video memory (the region `vram`,
-- from a core that gives it: genesis_plus_gx built with tools/cores/genesis_plus_gx-video-ram.patch): where the
-- host doesn't give it, it reads nothing.
--
-- Where it shows. The VDP's registers (the region `vdp`), its vertical scroll (`vsram`) and its colours (`cram`) say
-- where and how (from genesis_plus_gx built with tools/cores/genesis_plus_gx-vdp-map.patch as well). The talk window's
-- cells are on plane A: its map where register 2 says (PLANE when the host doesn't give the registers, and then no
-- layout), shown moved across by the horizontal scroll table's first word for plane A (register 13 says where
-- the table is) and down by VSRAM's first word, the plane wrapping at its size (register 16). The narration's
-- sprites are where the sprite table puts them. A glyph's box is its picture as the font draws it: from its first
-- column with ink, as wide as its picture in the dictionary, and its text row's whole ROW_HEIGHT rows down (the
-- font's cell: voiced marks are drawn in its top 4 rows, the rest of a glyph below them); a space's box is the gap
-- it stands in, shared among the spaces there. The screen is 256 or 320 across
-- (register 12) and 224 or 240 down (register 1); a picture of another size gets no layout. A page is laid out once
-- it is said and while it stands, the screen on (register 1), its text's colours standing too and its ink not the
-- window's colour (a fade turns CRAM down to black); closed when any of that changes. Not laid out while a plane
-- scrolls by line or by cell (register 11), nor where the host doesn't give the registers, VSRAM and CRAM.
--
-- Not covered: menus, fights' messages and numbers, the screens before the story but the opening's narration.
-- A row of nothing but short signs (・, ー) is taken for one cut by the scroll.
--
-- The font has one picture for カ and 力, so which one it is comes from what stands beside it: カ where the
-- character just before or after it on the row is katakana or ー, 力 anywhere else. Wrong, then, for 力 right
-- against a katakana word, for カ alone (a stammer's カ・・・), and for カ whose only neighbour is on another row
-- or has no reading in the dictionary.

local TEXT_FIRST, TEXT_TILES = 1664, 2048 - 1664   -- to the end of video memory
local PLANE, ACROSS, DOWN = 0xC000, 64, 32
local SAT, SPRITES = 0xF000, 80
local TILES_HIGH, PALETTE = 4, 2
local BACK = 13
local ROW_HEIGHT, GLYPH_ROWS = 16, 9
local SCREEN_HEIGHT = 224
local STILL = 20
local SPACE = 10
local GLYPH_TOP, GLYPH_ROWS_DRAWN = 0, 16    -- the font's cell: its marks (゛ ゜) in rows 0 to 3, the rest below
local INK, SPRITE_INK = 1, 2      -- the text's colour in its palette: window, narration (BACK the window's)

-- The build: the cartridge's header (its serial and version, and its checksum), where the host gives the
-- cartridge at 0x01000000 on.
if mem.read(0x01000180, 14) ~= "GM G-5512   00" or mem.read(0x0100018E, 2) ~= "\x53\x75" then
    error("this script is for another build of the game", 0)
end

local cells = require("lib.cells")
local glyphs = require("lib.glyphs")
local source = reader.data("glyphs")
if not source then
    error("G-5512.glyphs is missing: the pictures of the game's font", 0)
end
local dictionary = glyphs.open(source)
local widths = cells.widths(source)
local vram = mem.region("vram")
local vdp, vsram, cram = mem.region("vdp"), mem.region("vsram"), mem.region("cram")

--- The VDP's registers, or nil where the host doesn't give them.
local function registers()
    local bytes = vdp and vdp.read(0, 24)
    return bytes and #bytes == 24 and { bytes:byte(1, 24) } or nil
end

local function word(bytes, at)
    return (bytes:byte(at + 1) << 8) | bytes:byte(at + 2)
end

--- The text sprites shown, in the table's order: { x, y, across, tile }, and the box they make.
local function text_sprites()
    local table_bytes = vram.read(SAT, 8 * SPRITES)
    if not table_bytes or #table_bytes < 8 * SPRITES then
        return nil
    end
    local out, seen, i = {}, {}, 0
    repeat
        seen[i] = true
        local y, size, attr, x = word(table_bytes, 8 * i), word(table_bytes, 8 * i + 2),
            word(table_bytes, 8 * i + 4), word(table_bytes, 8 * i + 6)
        local across, high = ((size >> 10) & 3) + 1, ((size >> 8) & 3) + 1
        local top = (y & 0x3FF) - 128
        if high == TILES_HIGH and across >= 2 and (attr >> 13) & 3 == PALETTE and top >= 0 and top < SCREEN_HEIGHT then
            out[#out + 1] = { x = (x & 0x1FF) - 128, y = top, across = across, tile = attr & 0x7FF }
        end
        i = size & 0x7F
    until i == 0 or seen[i]
    if #out == 0 then
        return nil
    end
    local box = { x0 = math.huge, y0 = math.huge, x1 = -math.huge, y1 = -math.huge }
    for _, s in ipairs(out) do
        box.x0, box.y0 = math.min(box.x0, s.x), math.min(box.y0, s.y)
        box.x1, box.y1 = math.max(box.x1, s.x + 8 * s.across), math.max(box.y1, s.y + 8 * TILES_HIGH)
    end
    return out, box
end

--- The picture the text sprites make, as lib/cells.lua takes one: value(x, y) from the box's corner; and the
--- bytes that must stand.
local function sprite_picture(sprites, box)
    local tiles = {}
    for _, s in ipairs(sprites) do
        local bytes = vram.read(32 * s.tile, 32 * s.across * TILES_HIGH)
        if not bytes or #bytes < 32 * s.across * TILES_HIGH then
            return nil
        end
        s.bytes = bytes
        tiles[#tiles + 1] = string.format("%d,%d,%d;", s.x, s.y, s.tile) .. bytes
    end
    local pic = { width = box.x1 - box.x0, height = box.y1 - box.y0, x = box.x0, y = box.y0, palette = PALETTE,
                  ink = SPRITE_INK }
    function pic.value(x, y)
        local sx, sy = x + box.x0, y + box.y0
        for _, s in ipairs(sprites) do
            if sx >= s.x and sx < s.x + 8 * s.across and sy >= s.y and sy < s.y + 8 * TILES_HIGH then
                local column, row = (sx - s.x) // 8, (sy - s.y) // 8
                local at = 32 * (column * TILES_HIGH + row) + 4 * ((sy - s.y) % 8) + ((sx - s.x) % 8) // 2
                local b = s.bytes:byte(at + 1)
                return (sx - s.x) % 2 == 0 and b >> 4 or b & 0x0F
            end
        end
        return nil
    end
    return pic, table.concat(tiles)
end

--- The talk window's picture off the plane: the box of cells whose tiles are text tiles, each cell drawn as the
--- screen draws it (its tile, flipped as its word says); and the bytes that must stand. nil where no cell is one.
local function plane_picture(plane)
    local map = vram.read(plane, 2 * ACROSS * DOWN)
    if not map or #map < 2 * ACROSS * DOWN then
        return nil
    end
    local r0, c0, r1, c1 = math.huge, math.huge, -1, -1
    for k = 0, ACROSS * DOWN - 1 do
        local tile = word(map, 2 * k) & 0x7FF
        if tile >= TEXT_FIRST and tile < TEXT_FIRST + TEXT_TILES then
            local r, c = k // ACROSS, k % ACROSS
            r0, c0, r1, c1 = math.min(r0, r), math.min(c0, c), math.max(r1, r), math.max(c1, c)
        end
    end
    if r1 < 0 then
        return nil
    end
    local cell_tiles, key = {}, {}
    for r = r0, r1 do
        for c = c0, c1 do
            local w = word(map, 2 * (r * ACROSS + c))
            local bytes = vram.read(32 * (w & 0x7FF), 32)
            if not bytes or #bytes < 32 then
                return nil
            end
            cell_tiles[(r - r0) * (c1 - c0 + 1) + (c - c0)] = { bytes = bytes, h = (w >> 11) & 1, v = (w >> 12) & 1 }
            key[#key + 1] = string.format("%04X", w) .. bytes
        end
    end
    local across = c1 - c0 + 1
    local pic = { width = 8 * across, height = 8 * (r1 - r0 + 1), row = r0, column = c0,
                  palette = (word(map, 2 * (r0 * ACROSS + c0)) >> 13) & 3, ink = INK }
    function pic.value(x, y)
        local cell = cell_tiles[(y // 8) * across + x // 8]
        if not cell then
            return nil
        end
        local px, py = x % 8, y % 8
        if cell.h == 1 then px = 7 - px end
        if cell.v == 1 then py = 7 - py end
        local b = cell.bytes:byte(4 * py + px // 2 + 1)
        return px % 2 == 0 and b >> 4 or b & 0x0F
    end
    return pic, table.concat(key)
end

local function ink(value)
    return value ~= nil and value ~= BACK and value ~= 0
end

--- Whether a character is katakana (ー and the small ones too, ・ not).
local function katakana(character)
    local code = character and utf8.codepoint(character)
    return code ~= nil and (code >= 0x30A1 and code <= 0x30FA or code == 0x30FC)
end

local function row_text(found, top)
    local out, marks, boxes, last_end = {}, {}, {}, nil
    local y = top + GLYPH_TOP
    for _, c in ipairs(found) do
        if last_end and c.x - last_end >= SPACE then
            local n = (c.x - last_end) // SPACE
            for k = 0, n - 1 do     -- the gap shared among its spaces
                local from, to = last_end + (c.x - last_end) * k // n, last_end + (c.x - last_end) * (k + 1) // n
                boxes[#boxes + 1] = { from, y, to - from, GLYPH_ROWS_DRAWN }
            end
            out[#out + 1] = string.rep("\u{3000}", n)
            marks[#marks + 1] = false
        end
        out[#out + 1] = c.character or "\u{FFFD}"
        marks[#marks + 1] = c.character or c.hash
        boxes[#boxes + 1] = { c.x, y, c.w, GLYPH_ROWS_DRAWN }
        last_end = c.x + c.w
    end
    if #out > 0 then
        dictionary:line(marks)     -- the row, logged once where a picture in it has no reading (for yomikata unread)
    end
    for i, character in ipairs(out) do
        if character == "カ" and not katakana(out[i - 1]) and not katakana(out[i + 1]) then
            out[i] = "力"
        end
    end
    return table.concat(out), boxes
end

--- Where the picture's corner shows on the screen, the screen's size, and the colours its text stands in: nil
--- where it can't be known (no registers, VSRAM or CRAM; a plane scrolled by line or cell; the screen off).
local function placing(pic, regs)
    if not regs or not vsram or not cram then
        return nil
    end
    local width, height = regs[13] & 1 ~= 0 and 320 or 256, regs[2] & 0x08 ~= 0 and 240 or 224
    if regs[2] & 0x40 == 0 then
        return nil                                          -- the screen is off
    end
    local x, y = pic.x, pic.y
    if not x then
        if regs[12] & 0x07 ~= 0 then
            return nil                                      -- scrolled by line or by cell
        end
        local hs, vs = vram.read((regs[14] & 0x3F) << 10, 2), vsram.read(0, 2)
        if not hs or #hs < 2 or not vs or #vs < 2 then
            return nil
        end
        local size = { [0] = 256, [1] = 512, [3] = 1024 }
        local wide, tall = size[regs[17] & 3], size[(regs[17] >> 4) & 3]
        if not wide or not tall then
            return nil
        end
        x = (8 * pic.column + (word(hs, 0) & 0x3FF)) % wide
        y = (8 * pic.row - (word(vs, 0) & 0x3FF)) % tall
    end
    local colours = cram.read(32 * pic.palette, 32)
    if not colours or #colours < 32 then
        return nil
    end
    return { x = x, y = y, width = width, height = height, colours = colours,
             plain = word(colours, 2 * pic.ink) ~= word(colours, 2 * BACK) }
end

local said, last, stood = nil, nil, 0
local placed = false

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = false
end

local shown = nil          -- the page standing now, with its boxes: { page, boxes }
local where, still = nil, 0

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    shown, where, still = nil, nil, 0
    unplace()
end)

--- Lays the page standing out once where it shows and its colours have stood STILL frames.
local function lay_out(pic, regs)
    local at = shown and placing(pic, regs)
    local key = at and string.format("%d,%d,%d,%d;", at.x, at.y, at.width, at.height) .. at.colours
    if not at or key ~= where then
        unplace()
        where, still = key, 0
    end
    if not at then
        return
    end
    still = still + 1
    local width, height = reader.picture()
    if placed or still < STILL or not at.plain or width ~= at.width or height ~= at.height then
        return
    end
    local glyphs, x0, y0, x1, y1 = {}, math.huge, math.huge, -math.huge, -math.huge
    for i, b in ipairs(shown.boxes) do
        if b then
            local g = { at.x + b[1], at.y + b[2], b[3], b[4] }
            glyphs[i] = g
            x0, y0 = math.min(x0, g[1]), math.min(y0, g[2])
            x1, y1 = math.max(x1, g[1] + g[3]), math.max(y1, g[2] + g[4])
        else
            glyphs[i] = false
        end
    end
    if x0 == math.huge then
        return
    end
    reader.layout("message", { space = { at.width, at.height }, box = { x0, y0, x1 - x0, y1 - y0 }, glyphs = glyphs })
    placed = true
end

reader.on_frame(function()
    if not vram then
        return
    end
    local regs = registers()
    local plane = regs and (regs[3] & 0x38) << 10 or PLANE
    local pic, now = plane_picture(plane)
    if not pic then
        local sprites, box = text_sprites()
        if sprites then
            pic, now = sprite_picture(sprites, box)
        end
    end
    if not pic then
        last, stood, shown = nil, 0, nil
        unplace()
        return
    end
    stood = now == last and stood + 1 or 0
    last = now
    if stood == 0 then
        shown = nil
    end
    if stood > STILL then
        lay_out(pic, regs)
    end
    if stood ~= STILL then
        if stood < STILL then
            unplace()
        end
        return
    end
    local lines, boxes = {}, {}
    for top = 0, pic.height - 1, ROW_HEIGHT do      -- a last row may stand on fewer tile rows
        -- A row whose ink spans fewer than GLYPH_ROWS pixel rows is glyphs cut by the window's scroll: the page is
        -- between two, and nothing is said.
        local rows = 0
        for _, mask in pairs(cells.columns(pic, top, ROW_HEIGHT, 0, pic.width, ink)) do
            rows = rows | mask
        end
        if rows ~= 0 then
            local low, high = 0, ROW_HEIGHT - 1
            while (rows >> low) & 1 == 0 do low = low + 1 end
            while (rows >> high) & 1 == 0 do high = high - 1 end
            if high - low + 1 < GLYPH_ROWS then
                return
            end
        end
        local _, found = cells.proportional(pic, top, ROW_HEIGHT, 0, pic.width, dictionary, widths, nil, ink)
        local line, row_boxes = row_text(found, top)
        if line ~= "" then
            if #lines > 0 then
                boxes[#boxes + 1] = false
            end
            lines[#lines + 1] = line
            for _, b in ipairs(row_boxes) do
                boxes[#boxes + 1] = b
            end
        end
    end
    local page = table.concat(lines, "\n")
    if page ~= "" and page ~= said then
        said = page
        reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
    end
    shown = page ~= "" and page == said and { page = page, boxes = boxes } or nil
    lay_out(pic, regs)
end)
