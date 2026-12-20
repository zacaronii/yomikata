-- reader: title ファイアーエムブレム 聖魔の光石 (Fire Emblem: Seima no Kouseki, Game Boy Advance)
-- reader: reads the message window's or speech bubble's page once it has typed out
-- reader: version AGB-BE8J
-- reader: build 105761d9
-- reader: no hooks

-- How the game keeps what it shows. As in Fire Emblem: Rekka no Ken (games/gba/AGB-AE7J.lua), whose script this
-- is, but for where the unpacked message lies, the build, and the tactician's name (this game has none).
--
-- The game's messages lie compressed in the cartridge. One being shown is unpacked whole into buffers in work
-- RAM (three copies, 0x400 apart), Shift-JIS with the game's own codes between: 0x00 ends it, 0x01 starts a new
-- row, 0x02 starts a new bubble, 0x03 waits for the button (a page's end), 0x08-0x0F say which face speaks, 0x10
-- and two bytes load a face, 0x80 and a byte is another command, and the other codes below 0x20 are one byte each.
-- A word points at the character being typed: in the story's talk one in the CPU's memory, into the first copy;
-- in other windows one the game places in work RAM, into the third. A page that types out stands that word on the
-- 0x03 that ends it for a few frames, then just past it, where it waits for the button; a press while it types
-- puts it past the 0x03 at once. So a page is said when it stands on a 0x03 or just past one: the characters from
-- the 0x03 before (or the message's start) up to it.
--
-- Where it shows: as in Fire Emblem: Fuuin no Tsurugi (games/gba/AGB-AFEJ.lua), whose way this is. Each row is
-- drawn whole into tiles of its own, in the talk font (FONT): a character at the row's start plus the widths of
-- those before it (a font record's width; the full-width space steps 6, not its record's 7), 16 high. Where a
-- row's tiles show is in the game's state:
--   a speech bubble's, and the talk window's along the screen's foot: in BG0's map (32 by 32, no scroll), a run of
--     tile ids stepping 2 a column with id + 1 in the row below, from tile BUBBLE_TILES[1] or [2];
--   the opening's narration over the map: a sprite of 64 by 32 from tile NARRATION_TILE, the first of the
--     window's row of them, its two rows 16 apart and their tiles 64 apart, the row's pen starting NARRATION_PEN
--     dots in.
-- Which of the two runs or the narration's two rows holds a row is read off the tiles: the one whose tiles hold
-- the row's first CHECKED inked characters (their font dots, in the tiles' own ink and shadow colours); the turn a
-- count of rows would give (from a 0x02 or a face's 0x10) is only used where both do.
-- The picture is the console's 240 by 160; another size gets no layout. A page is laid out while it is waited on,
-- each of its rows is found drawn so, and its rows have stood still STILL frames; closed when it moves on, when a
-- row's place isn't found or its tiles no longer hold it (a bubble still fading in, its text not yet drawn), when
-- the screen is blanked or fades the layer the page is on, and where the host gives no I/O registers. A page with
-- an empty row between rows, or with more rows than the narration's sprite holds, gets no layout (where such a
-- row goes isn't seen).
--
-- Not covered: who speaks but the name a talk's first page begins with, menus, the map's windows (their word in
-- work RAM is read, their place isn't looked into), a choice's answers, fights' and the map's numbers. The
-- opening's narration that scrolls up over the title hasn't been looked at. Lines said before that still show
-- above the page in a bubble are not given (`earlier`).

-- The character being typed: in the story's talk a word in the CPU's memory, AT, into the first copy; in the
-- windows of the map, the tutorial and the screens before the story, a word that the game keeps in work RAM among
-- PROCS, at a place of its own each time, into the third copy. A word there counts while it moves (typing), for
-- MOVED frames after it last did; and the word that last gave a page counts on while it holds still on that page
-- and its layout stays (a page may wait for the button much longer than MOVED), but not over one that has moved.
local AT = 0x03000040
local PROCS, PROCS_SIZE = 0x02024E00, 0x700
local COPIES, COPIES_END = 0x0202A600, 0x0202B600
local MOVED = 240
local LOW, HIGH = 0x02000000, 0x02040000 -- work RAM, where messages are unpacked
local MOST = 2048 -- bytes looked back for the message's start
local END, ROW, WAIT, FACE, COMMAND, BUBBLE = 0x00, 0x01, 0x03, 0x10, 0x80, 0x02

-- Where it shows (above). The talk font: a table of words, one a second byte, each the first of a chain of
-- records {next, first byte, width, 2 unused, 16 rows of 16 2-bit dots}.
local FONT = 0x08593E74
local SPACE, SPACE_STEP, LINE = "\x81\x40", 6, 16
local OAM, SPRITES, TILES, TILE = 0x07000000, 128, 0x06010000, 32
local NARRATION_TILE, NARRATION_PEN, NARRATION_ROWS, ROW_TILES, SPRITE_ROW = 512, 4, 2, 64, 32
local BUBBLE_TILES = { 128, 188 }
local DISPCNT, BG0CNT, BLDCNT, BLDY = 0x04000000, 0x04000008, 0x04000050, 0x04000054
local VRAM = 0x06000000
local STILL = 4
local CHECKED = 3 -- a row's inked characters looked for in its tiles

-- The build: a table of four of the program's own addresses that the game keeps in the CPU's memory (seen the
-- same from the title through the opening's narration); and the cartridge's header (its title and code), where the host
-- gives the cartridge to read.
local header = mem.read(0x080000A0, 16)
if mem.read(0x03006470, 16) ~= "\x21\x46\x0D\x08\x91\x46\x0D\x08\xB1\x46\x0D\x08\xCD\x46\x0D\x08"
    or (header and #header == 16 and header ~= "FIREEMBLEM8\0BE8J") then
    error("this script is for another build of the game", 0)
end

-- How many bytes a code takes, a character or a command.
local function length(b)
    if (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC) then
        return 2
    elseif b == FACE then
        return 3
    elseif b == COMMAND then
        return 2
    end
    return 1
end

-- The message AT is in: its start, found as the zero byte before it.
local function start_of(at)
    local bytes = mem.read(at - MOST, MOST)
    if not bytes then
        return nil
    end
    for i = #bytes, 1, -1 do
        if bytes:byte(i) == END then
            return at - MOST + i
        end
    end
    return nil
end

--- The page that ends at `at`: the message read forward from its start, a code at a time, the page's text
--- begun anew after each wait. Also a slot for each of its characters, in order (false for a row's end): its
--- two bytes, its row on the page (rows with characters) and the talk's count of rows drawn in the bubble so far;
--- nil for the slots where a row between is empty.
local function page_ending(at)
    local first = start_of(at)
    if not first then
        return nil
    end
    local bytes = mem.read(first, at - first)
    if not bytes then
        return nil
    end
    local page, slots, i = {}, {}, 1
    local drawn, row, line = 0, 0, nil
    while i <= #bytes do
        local b = bytes:byte(i)
        local n = length(b)
        if n == 2 and b ~= COMMAND then
            if not line then
                line = { row = row, drawn = drawn }
                row, drawn = row + 1, drawn + 1
            end
            page[#page + 1] = bytes:sub(i, i + 1)
            slots[#page] = { pair = page[#page], row = line.row, drawn = line.drawn }
        elseif b == ROW then
            page[#page + 1] = "\n"
            slots[#page] = false
            line = nil
        elseif b == WAIT then
            page, slots, line, row = {}, {}, nil, 0
        elseif b == BUBBLE or b == FACE then
            drawn, line = 0, nil
        end
        i = i + n
    end
    -- the rows' ends the page begins and ends with are left out, of the text and of the slots
    local from, to = 1, #page
    while from <= to and page[from] == "\n" do
        from = from + 1
    end
    while to >= from and page[to] == "\n" do
        to = to - 1
    end
    local kept, kept_slots = {}, {}
    for k = from, to do
        kept[#kept + 1], kept_slots[#kept + 1] = page[k], slots[k]
    end
    local text_ = text.sjis(table.concat(kept))
    if table.concat(kept):find("\n\n") or utf8.len(text_) ~= #kept_slots then
        kept_slots = nil
    end
    return text_, kept_slots
end

-- Where it shows -------------------------------------------------------------------------------------------------

local glyphs_cache = {}

--- A character's record in a font: its width and the address of its rows; nil where the font hasn't it.
local function glyph(font, first, pair)
    if #pair ~= 2 then
        return nil
    end
    local key = font .. pair
    if glyphs_cache[key] ~= nil then
        return glyphs_cache[key][1], glyphs_cache[key][2]
    end
    local lead, second = pair:byte(1), pair:byte(2)
    local at, found = second >= first and mem.u32(font + 4 * (second - first)) or nil, false
    for _ = 1, 64 do
        if not at or at < 0x08000000 or at >= 0x0A000000 then
            break
        end
        local head = mem.read(at, 6)
        if not head or #head < 6 then
            break
        end
        local next_, l, w = string.unpack("<I4BB", head)
        if l == lead then
            found = { w, at + 8 }
            break
        end
        at = next_
    end
    glyphs_cache[key] = found
    if found then
        return found[1], found[2]
    end
    return nil
end

--- The sprites drawn, not affine: {x, y, tile, palette, wide} of those 64 by 32 (wide) or 32 by 16.
local function sprites()
    local bytes = mem.read(OAM, 8 * SPRITES)
    if not bytes or #bytes < 8 * SPRITES then
        return nil
    end
    local out = {}
    for n = 0, SPRITES - 1 do
        local a0, a1, a2 = string.unpack("<I2I2I2", bytes, 8 * n + 1)
        if (a0 >> 8) & 3 == 0 and a0 >> 14 == 1 and a1 >> 14 == 3 then
            local y, x = a0 & 0xFF, a1 & 0x1FF
            if y < 160 and x < 240 then
                out[#out + 1] = { x = x, y = y, tile = a2 & 0x3FF, palette = a2 >> 12 }
            end
        end
    end
    return out
end

local function sprite_at(list, tile, palette)
    for _, s in ipairs(list) do
        if s.tile == tile and (not palette or s.palette == palette) then
            return s
        end
    end
    return nil
end

--- Where a bubble's row of tiles from `tile` is in BG0's map: its x and y; nil where it isn't.
local function strip_at(map, tile)
    local function at(x, y)
        return string.unpack("<I2", map, 2 * (32 * y + x) + 1) & 0x3FF
    end
    for y = 0, 30 do
        for x = 0, 30 do
            if at(x, y) == tile and at(x, y + 1) == tile + 1 and at(x + 1, y) == tile + 2 then
                return 8 * x, 8 * y
            end
        end
    end
    return nil
end

--- Whether the console shows the layer as it is: drawn (DISPCNT's layer on, not blanked), not darkened or
--- brightened (BLDCNT's layer a first target of a fade, by BLDY's amount). Nil where the host gives no registers.
local function shown_plain(layer_on, layer_target)
    local display, blend, amount = mem.u16(DISPCNT), mem.u16(BLDCNT), mem.u8(BLDY)
    if not display or not blend or not amount then
        return nil
    end
    if display & layer_on == 0 or display & 0x80 ~= 0 then
        return false
    end
    local mode = (blend >> 6) & 3
    return not ((mode == 2 or mode == 3) and blend & layer_target ~= 0 and amount & 0x1F ~= 0)
end

--- Whether a character is drawn in a row's tiles (`tiles`: where the row's first tile is; a column of 8 dots on is
--- `across` tiles on, its lower half `down` tiles on) at `offset` dots from the row's start: in its own width, each
--- of its dots in the font is drawn as one colour for the ink and one for the shadow, and the ground as neither
--- (the colours are the tiles' own: a window's text draws its ground too). Nil for a character with no ink.
local function drawn_as(tiles, offset, font, pair, width)
    local _, rows = glyph(font, 0, pair)
    local dots = rows and mem.read(rows, 4 * 16)
    if not dots or #dots < 64 then
        return false
    end
    local seen, ground = {}, {}
    for r = 0, 15 do
        local line = string.unpack("<I4", dots, 4 * r + 1)
        for i = 0, width - 1 do
            local c = offset + i
            local tile = tiles.at + ((c // 8) * tiles.across + (r >= 8 and tiles.down or 0)) * TILE
            local byte = mem.u8(tile + (r % 8) * 4 + (c % 8) // 2)
            if not byte then
                return false
            end
            local colour, dot = (byte >> (4 * (c % 2))) & 0xF, (line >> (2 * i)) & 3
            if dot == 0 then
                ground[colour] = true
            elseif seen[dot] == nil then
                seen[dot] = colour
            elseif seen[dot] ~= colour then
                return false
            end
        end
    end
    if not seen[3] then
        return nil
    end
    return not (ground[seen[3]] or (seen[2] and (ground[seen[2]] or seen[2] == seen[3])) or seen[1] and ground[seen[1]])
end

--- The cells of a page's characters (`slots`); nil where a row's place isn't found. A row's place is the one of
--- its candidates (the bubble's two runs of tiles, the narration's two rows) whose tiles hold its first CHECKED
--- inked characters; where both do, the one its count gives.
local function cells_of(slots)
    local list = sprites()
    if not list then
        return nil
    end
    local map, chars
    local control = mem.u16(BG0CNT)
    if control and control >> 14 == 0 then
        chars = (control >> 2) & 3
        map = mem.read(VRAM + ((control >> 8) & 0x1F) * 0x800, 0x800)
        map = map and #map == 0x800 and map or nil
    end
    local narration = sprite_at(list, NARRATION_TILE)
    local function candidates()
        local out = {}
        if map then
            for k, first in ipairs(BUBBLE_TILES) do
                local x, y = strip_at(map, first)
                if x then
                    out[#out + 1] = { x = x, y = y, pen = 0, layer = "bg", turn = k - 1,
                                      tiles = { at = VRAM + chars * 0x4000 + first * TILE, across = 2, down = 1 } }
                end
            end
        end
        if narration then
            for r = 0, NARRATION_ROWS - 1 do
                out[#out + 1] = { x = narration.x + NARRATION_PEN, y = narration.y + LINE * r, pen = NARRATION_PEN,
                                  layer = "sprites", turn = r,
                                  tiles = { at = TILES + (NARRATION_TILE + ROW_TILES * r) * TILE, across = 1,
                                            down = SPRITE_ROW } }
            end
        end
        return out
    end
    -- each row's characters, and the first inked one with the pen's way to it
    local rows, order = {}, {}
    for i, slot in ipairs(slots) do
        if slot then
            local row = rows[slot.row]
            if not row then
                row = { slots = {}, inked = {}, drawn = slot.drawn, row = slot.row, pen = 0 }
                rows[slot.row], order[#order + 1] = row, row
            end
            local w = glyph(FONT, 0, slot.pair)
            if not w then
                return nil
            end
            local step = slot.pair == SPACE and SPACE_STEP or w
            row.slots[#row.slots + 1] = { i = i, step = step }
            if slot.pair ~= SPACE and #row.inked < CHECKED then
                row.inked[#row.inked + 1] = { pair = slot.pair, width = w, pen = row.pen }
            end
            row.pen = row.pen + step
        end
    end
    local cells, layers, places = {}, {}, candidates()
    for i, slot in ipairs(slots) do
        cells[i] = slot and true or false
    end
    for _, row in ipairs(order) do
        if #row.inked == 0 then
            return nil
        end
        local found = {}
        for _, c in ipairs(places) do
            local holds = true
            for _, k in ipairs(row.inked) do
                if drawn_as(c.tiles, c.pen + k.pen, FONT, k.pair, k.width) == false then
                    holds = false
                    break
                end
            end
            if holds then
                found[#found + 1] = c
            end
        end
        local place = found[1]
        if #found > 1 then
            place = nil
            for _, c in ipairs(found) do
                if c.turn == (c.layer == "bg" and row.drawn % 2 or row.row) then
                    place = c
                end
            end
        end
        if not place then
            return nil
        end
        layers[place.layer] = true
        local x = place.x
        for _, s in ipairs(row.slots) do
            cells[s.i] = { x, place.y, s.step, LINE }
            x = x + s.step
        end
    end
    if layers.bg and shown_plain(0x100, 0x01) ~= true then
        return nil
    end
    if layers.sprites and shown_plain(0x1000, 0x10) ~= true then
        return nil
    end
    return cells
end

--- The box round a page's cells.
local function box_of(cells)
    local x0, y0, x1, y1
    for _, b in ipairs(cells) do
        if b then
            x0, y0 = math.min(x0 or b[1], b[1]), math.min(y0 or b[2], b[2])
            x1, y1 = math.max(x1 or b[1] + b[3], b[1] + b[3]), math.max(y1 or b[2] + b[4], b[2] + b[4])
        end
    end
    return x0 and { x0, y0, x1 - x0, y1 - y0 } or nil
end

-- Reading --------------------------------------------------------------------------------------------------------

local said_at, said_text = nil, nil
local last_values, last_moved, frame_no = {}, {}, 0
local held, held_value = nil, nil -- the PROCS word that last gave a page, and where it stood
local shown = nil            -- the page said and waited on: where it ends, its slots
local placed, last, still = false, nil, 0

local function unplace()
    if placed then
        reader.layout("message", nil)
        held = nil   -- a page's word counts on only while its layout stays
    end
    placed, last, still = false, nil, 0
end

reader.on_state_loaded(function()
    reader.forget()
    said_at, said_text, shown = nil, nil, nil
    placed, last, still = false, nil, 0
    last_values, last_moved, held, held_value = {}, {}, nil, nil
end)

--- Lays the page out while it is waited on and its rows have stood STILL frames where they are.
local function lay_out(wait)
    if not shown or shown.at ~= wait or not shown.slots then
        unplace()
        return
    end
    local cells = cells_of(shown.slots)
    local width, height = reader.picture()
    if not cells or width ~= 240 or height ~= 160 then
        unplace()
        return
    end
    local key = {}
    for _, c in ipairs(cells) do
        key[#key + 1] = c and (c[1] .. "," .. c[2]) or "-"
    end
    key = table.concat(key, ";")
    if key ~= last then
        unplace()
        last = key
    end
    still = still + 1
    if not placed and still >= STILL then
        reader.layout("message", { space = { width, height }, box = box_of(cells), glyphs = cells })
        placed = true
    end
end

local function waiting_at(at)
    if not at or at < LOW + 1 or at >= HIGH then
        return nil
    end
    if mem.u8(at) == WAIT then
        return at
    elseif mem.u8(at - 1) == WAIT then
        return at - 1
    end
    return nil
end

reader.on_frame(function()
    frame_no = frame_no + 1
    local wait = waiting_at(mem.u32(AT))
    local words = mem.read(PROCS, PROCS_SIZE)
    if words and #words == PROCS_SIZE then
        local recent, recent_word, kept
        for i = 0, PROCS_SIZE - 4, 4 do
            local v = string.unpack("<I4", words, i + 1)
            if v >= COPIES and v < COPIES_END then
                if last_values[i] ~= v then
                    last_values[i], last_moved[i] = v, frame_no
                end
                if frame_no - last_moved[i] <= MOVED then
                    if not recent then
                        recent = waiting_at(v)
                        recent_word = recent and i
                    end
                elseif i == held and v == held_value then
                    kept = waiting_at(v)
                end
            else
                last_values[i] = nil
            end
        end
        if not wait and recent then
            wait, held, held_value = recent, recent_word, last_values[recent_word]
        elseif not wait then
            wait = kept
        end
    end
    if wait and wait ~= said_at then
        said_at = wait
        local page, slots = page_ending(wait)
        if page and page:find("%S") and page ~= said_text then
            said_text = page
            reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
        end
        shown = (page and page == said_text) and { at = wait, slots = slots } or nil
        unplace()
    end
    lay_out(wait)
end)
