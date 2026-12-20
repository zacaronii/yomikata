-- reader: title ファイアーエムブレム 烈火の剣 (Fire Emblem: Rekka no Ken, Game Boy Advance)
-- reader: reads the message window's or speech bubble's page once it has typed out
-- reader: version AGB-AE7J
-- reader: build 9dc30368
-- reader: no hooks

-- How the game keeps what it shows. As in Fire Emblem: Fuuin no Tsurugi (games/gba/AGB-AFEJ.lua), whose script
-- this is, but for where the unpacked message and its pointer are, and the build.
--
-- The game's messages lie compressed in the cartridge. One being shown is unpacked whole into buffers in work
-- RAM (three copies, 0x400 apart), Shift-JIS with the game's own codes between: 0x00 ends it, 0x01 starts a new
-- row, 0x03 waits for the button (a page's end), 0x08-0x0F say which face speaks, 0x10 and two bytes load a face,
-- 0x80 and a byte is another command (0x80 0x20 the tactician's name, put in from where the game keeps it; 0x80
-- 0x23 the speaker's name, the row it begins), and the other codes below 0x20 are one byte each. A word points at
-- the character being typed: in the story's talk one in the CPU's memory, into the first copy; in other windows
-- one the game places in work RAM, into the third. A page that types out stands that word on the 0x03 that ends
-- it for a few frames, then just past it, where it waits for the button; a press while it types puts it past the
-- 0x03 at once. So a page is said when it stands on a 0x03 or just past one: the characters from the 0x03 before
-- (or the message's start) up to it.
--
-- Where it shows. Each row is drawn whole into tiles of its own, in the talk font (FONT): a character at the
-- row's start plus the widths of those before it (a font record's width; the full-width space steps 6, not its
-- record's 7, as the frames show), 16 high. Where a row's tiles show is in the game's state:
--   a speech bubble's: in BG0's map (32 by 32, no scroll), a run of tile ids stepping 2 a column with id + 1 in
--     the row below, from tile BUBBLE_TILES[1] or [2]: the talk's rows take them in turn (counted from a 0x02 or
--     a face's 0x10, which start a bubble afresh; rows with characters only), so a row is where its tile is;
--   the story's talk window over a picture: sprites of 32 by 16, palette 5, the page's row r from tile 128 + 64r,
--     the first at the row's start; the speaker's name, in a smaller font (NAME_FONT), on the tab above, sprites
--     from tile 960 (two of them, 64 across): its first character where the tab's tiles have their first inked
--     column, less the blank columns of the character's own picture;
--   the windows of the map and the tutorial: sprites as above, the page's row r from tile 384 + 64r.
-- The picture is the console's 240 by 160; another size gets no layout. A page is laid out while it is waited on,
-- each row's first inked character is seen drawn in the row's tiles (its font dots there, in the tiles' own ink
-- and shadow colours) and its rows have stood still STILL frames; closed when it moves on, when a row's place
-- isn't found or its tiles no longer hold it (a window is wiped for the next page a few frames before the word
-- leaves the wait), when the screen is blanked or fades the layer the page is on, and where the host gives no I/O
-- registers. A page with an
-- empty row between rows gets no layout (where such a row goes isn't seen).
--
-- Not covered: who speaks but the name a talk's first page begins with, menus, a choice's answers, fights' and
-- the map's numbers. The opening's narration that scrolls up over the title hasn't been looked at. Lines said
-- before that still show above the page in a bubble are not given (`earlier`).

-- The character being typed: in the story's talk a word in the CPU's memory, AT, into the first copy; in the
-- windows of the map, the tutorial and the screens before the story, a word that the game keeps in work RAM among
-- PROCS, at a place of its own each time, into the third copy. A word there counts while it moves (typing), for
-- MOVED frames after it last did; and the word that last gave a page counts on while it holds still on that page
-- and its layout stays (a page may wait for the button much longer than MOVED), but not over one that has moved.
local AT = 0x03000040
local PROCS, PROCS_SIZE = 0x02024E00, 0x700
local COPIES, COPIES_END, COPY = 0x0202A5B0, 0x0202B1B0, 0x400
local MOVED = 240
local LOW, HIGH = 0x02000000, 0x02040000 -- work RAM, where messages are unpacked
local MOST = 2048 -- bytes looked back for the message's start
local END, ROW, WAIT, FACE, COMMAND, BUBBLE = 0x00, 0x01, 0x03, 0x10, 0x80, 0x02
local NAME_COMMAND, NAME = 0x20, 0x0202BC14 -- 0x80 0x20 puts in the tactician's name, kept there (Shift-JIS)
local SPEAKER_COMMAND = 0x23                -- 0x80 0x23: the row after it is the speaker's name, on the tab

-- Where it shows (above). The fonts: tables of words, one a second byte (the talk font's from 0, the name font's
-- from 0x40), each the first of a chain of records {next, first byte, width, 2 unused, 16 rows of 16 2-bit dots}.
local FONT, NAME_FONT, NAME_FIRST = 0x08BDC0E0, 0x08BC1FEC, 0x40
local SPACE, SPACE_STEP, LINE = "\x81\x40", 6, 16
local OAM, SPRITES, TILES, TILE = 0x07000000, 128, 0x06010000, 32
local TEXT_PALETTE, TALK_TILE, WINDOW_TILE, ROW_TILES = 5, 128, 384, 64
local TAB_TILE, TAB_WIDTH, SPRITE_ROW = 960, 64, 32 -- the tab's sprites' tiles, 32 a row of the sprites' tiles
local BUBBLE_TILES = { 128, 188 }
local DISPCNT, BG0CNT, BLDCNT, BLDY = 0x04000000, 0x04000008, 0x04000050, 0x04000054
local VRAM = 0x06000000
local STILL = 4

-- The build: a table of four of the program's own addresses that the game keeps in the CPU's memory (seen the
-- same from the title through the opening's talk); and the cartridge's header (its title and code), where the host
-- gives the cartridge to read.
local header = mem.read(0x080000A0, 16)
if mem.read(0x03005A70, 16) ~= "\x05\xE8\x0B\x08\x75\xE8\x0B\x08\x95\xE8\x0B\x08\xB1\xE8\x0B\x08"
    or (header and #header == 16 and header ~= "FIREEMBLEM7\0AE7J") then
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
--- two bytes, its row on the page (rows with characters, the tab's not counted), the talk's count of rows drawn
--- in the bubble so far, and whether it is on the tab; nil for the slots where a row between is empty.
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
    local drawn, row, line, tab = 0, 0, nil, false
    local function put(piece)
        if not line then
            line = { row = row, drawn = drawn, tab = tab }
            if not tab then
                row, drawn = row + 1, drawn + 1
            end
        end
        page[#page + 1] = piece
        slots[#page] = { pair = piece, row = line.row, drawn = line.drawn, tab = line.tab }
    end
    while i <= #bytes do
        local b = bytes:byte(i)
        local n = length(b)
        if n == 2 and b ~= COMMAND then
            put(bytes:sub(i, i + 1))
        elseif b == COMMAND and bytes:byte(i + 1) == NAME_COMMAND then
            local name = (mem.read(NAME, 16) or ""):match("^([^%z]*)")      -- the tactician's name, as chosen
            local j = 1
            while j <= #name do
                local m = length(name:byte(j)) == 2 and 2 or 1
                put(name:sub(j, j + m - 1))
                j = j + m
            end
        elseif b == COMMAND and bytes:byte(i + 1) == SPEAKER_COMMAND then
            tab = true
        elseif b == ROW then
            page[#page + 1] = "\n"
            slots[#page] = false
            line, tab = nil, false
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

--- The sprites drawn: {x, y, tile, palette} of those 32 by 16, not affine; and a list of all (for the tab).
local function sprites()
    local bytes = mem.read(OAM, 8 * SPRITES)
    if not bytes or #bytes < 8 * SPRITES then
        return nil
    end
    local out = {}
    for n = 0, SPRITES - 1 do
        local a0, a1, a2 = string.unpack("<I2I2I2", bytes, 8 * n + 1)
        if (a0 >> 8) & 3 == 0 and a0 >> 14 == 1 and a1 >> 14 == 2 then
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

--- The tab's name's first x: the tab's first inked column, less the first character's blank columns.
local function name_x(tab, pair)
    local second = sprite_at(tab.list, TAB_TILE + 4)
    local w, rows = glyph(NAME_FONT, NAME_FIRST, pair)
    if not second or second.x ~= tab.x + 32 or second.y ~= tab.y or not w then
        return nil
    end
    local top, bottom = mem.read(TILES + TAB_TILE * TILE, 8 * TILE),
        mem.read(TILES + (TAB_TILE + SPRITE_ROW) * TILE, 8 * TILE)
    local dots = mem.read(rows, 4 * 16)
    if not top or #top < 8 * TILE or not bottom or #bottom < 8 * TILE or not dots or #dots < 64 then
        return nil
    end
    local inked
    for c = 0, TAB_WIDTH - 1 do
        for r = 0, 15 do
            local tiles = r < 8 and top or bottom
            local byte = tiles:byte((c // 8) * TILE + (r % 8) * 4 + (c % 8) // 2 + 1)
            if (byte >> (4 * (c % 2))) & 0xF ~= 0 then
                inked = c
                break
            end
        end
        if inked then
            break
        end
    end
    local blank
    for c = 0, 15 do
        for r = 0, 15 do
            if (string.unpack("<I4", dots, 4 * r + 1) >> (2 * c)) & 3 ~= 0 then
                blank = c
                break
            end
        end
        if blank then
            break
        end
    end
    if not inked or not blank then
        return nil
    end
    return tab.x + inked - blank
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

--- The cells of a page's characters (`slots`), and whether all were found; `talk` for the story's talk.
local function cells_of(slots, talk)
    local list = sprites()
    if not list then
        return nil
    end
    local map, chars
    if talk then
        local control = mem.u16(BG0CNT)
        if control and control >> 14 == 0 then
            chars = (control >> 2) & 3
            map = mem.read(VRAM + ((control >> 8) & 0x1F) * 0x800, 0x800)
            map = map and #map == 0x800 and map or nil
        end
    end
    local starts, layers = {}, {}
    local function start_of_row(slot)
        local key = slot.tab and "tab" or slot.row
        if starts[key] == nil then
            local x, y
            if slot.tab then
                local tab = sprite_at(list, TAB_TILE)
                if tab then
                    tab.list = list
                    x, y = name_x(tab, slot.pair), tab.y
                end
                layers.sprites = true
            else
                local tiles
                if talk and map then
                    local first = BUBBLE_TILES[slot.drawn % 2 + 1]
                    x, y = strip_at(map, first)
                    if x then
                        layers.bg, tiles = true, { at = VRAM + chars * 0x4000 + first * TILE, across = 2, down = 1 }
                    end
                end
                if not x then
                    local first = (talk and TALK_TILE or WINDOW_TILE) + ROW_TILES * slot.row
                    local s = sprite_at(list, first, TEXT_PALETTE)
                    if s then
                        x, y, layers.sprites = s.x, s.y, true
                        tiles = { at = TILES + first * TILE, across = 1, down = SPRITE_ROW }
                    end
                end
                starts[key] = x and { x = x, y = y, tiles = tiles, drawn = 0 } or false
                return starts[key]
            end
            starts[key] = x and { x = x, y = y } or false
        end
        return starts[key]
    end
    local cells = {}
    for i, slot in ipairs(slots) do
        if not slot then
            cells[i] = false
        else
            local start = start_of_row(slot)
            local w = glyph(slot.tab and NAME_FONT or FONT, slot.tab and NAME_FIRST or 0, slot.pair)
            if not start or not w then
                return nil
            end
            local step = (not slot.tab and slot.pair == SPACE) and SPACE_STEP or w
            if start.tiles and not start.checked then   -- the row's first inked character, checked in its tiles
                local seen = drawn_as(start.tiles, start.drawn, FONT, slot.pair, w)
                if seen == false then
                    return nil
                end
                start.checked = seen
            end
            start.drawn = (start.drawn or 0) + step
            cells[i] = { start.x, start.y, step, LINE }
            start.x = start.x + step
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
local shown = nil            -- the page said and waited on: where it ends, its slots, whether it is the talk's
local placed, last, still = false, nil, 0

local last_values, last_moved, frame_no = {}, {}, 0
local held, held_value = nil, nil -- the PROCS word that last gave a page, and where it stood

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

--- Lays the page out while it is waited on and its rows have stood STILL frames where they are.
local function lay_out(wait)
    if not shown or shown.at ~= wait or not shown.slots then
        unplace()
        return
    end
    local cells = cells_of(shown.slots, shown.talk)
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
        shown = (page and page == said_text) and { at = wait, slots = slots, talk = wait < COPIES + COPY } or nil
        unplace()
    end
    lay_out(wait)
end)
