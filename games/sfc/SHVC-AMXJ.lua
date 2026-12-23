-- reader: title 真・女神転生if... (Shin Megami Tensei if..., Super Famicom)
-- reader: reads the message window's rows off its pixels once the page stands, each glyph by its picture
-- reader: version SHVC-AMXJ
-- reader: build 91ae6c0b
-- reader: no hooks

-- How the game keeps what it shows.
--
-- Unlike Shin Megami Tensei II (games/sfc/SFC-819B137D.lua), this game keeps no number of a character it draws:
-- the script lies packed in the cartridge, and each character is drawn straight into the message window's
-- picture in work RAM, WINDOW on: 24 tiles across (192 pixels), tiles of 2 bits a pixel (as the Super Famicom
-- keeps them), the window's colour 1 and the text's 2 and 3. A row of text is 16 pixels, its glyphs the top 12,
-- three rows to a page. The font is proportional (each glyph as wide as its ink), and a kana's voicing mark is a
-- glyph of its own drawn over it (゛ on the kana's last column, ゜ a little after it): where the mark stands apart
-- from its kana, the two are joined into one character.
--
-- So the rows are read off the picture (lib/cells.lua): from each glyph's first column with ink, the widest
-- picture the dictionary beside this script has. The dictionary is the game's own font, out of the cartridge
-- (`yomikata rom-font --glyphs`), with the characters of tables/sfc/SHVC-AMXJ.tbl: digits, letters and kana by the
-- font's order (Shin Megami Tensei's: kana in the order of the fifty sounds), the voiced ones with their mark, and
-- signs and kanji read in play. A glyph it hasn't got comes out as U+FFFD and is logged for `yomikata unread`. A gap of SPACE
-- blank columns or more is a space.
--
-- A page is said once the window's picture has stood the same for STILL frames, with some text in it; each page
-- once, until another comes. The prompt's arrow is drawn into the window's last tile column, at the first row's
-- end, and blinks: that column is left out, of the text and of what has to stand.
--
-- Where it is drawn: the window's tiles lie together in video memory (the region `vram`), the first of them FIRST,
-- and the screen's tile map at MAP shows them 24 a row; where the map holds FIRST is the window's place, looked
-- for each time a page stands, and the map's rows that hold the window's tiles, with those tiles (at TILES) the
-- picture the script read, say which of its rows show (a question shows the first alone; a menu leaves the
-- picture in work RAM without copying it, and shows none). A glyph's box is where the script cut it out of the picture, 12 pixels high; a
-- space's, its share of the gap. The game scrolls that layer up by LIFT pixels, the same on every screen seen, and
-- no memory was found keeping it: that much is fixed here. The window shows only while the game's copy of the
-- screen's mode (MODE) is 9, as on every story screen seen; the notice before the title, drawn in another mode
-- through the same map, has no layout. The boxes go when the picture changes or the map stops
-- showing the window. Where the host gives no video memory, there is no layout.
--
-- Not covered: who speaks but where the game writes it into the text, menus and choices (drawn elsewhere), the
-- name entry, fights' messages, the screens before the story.
--
-- Offset evidence unavailable (2026-12-22 review): whether the boxes sit a part of a cell off their glyphs
-- can't be measured again: its pull request's snaps are gone, and the script lays nothing out on the kept
-- regression snaps.

local WINDOW, ACROSS, TILE_ROWS = 0x7E2900, 24, 6
local TEXT = 23 * 8   -- the text's columns: the last tile column holds the prompt's arrow, which blinks
local ROWS, ROW_HEIGHT, GLYPH_HEIGHT = 3, 16, 12
local STILL = 20
local SPACE = 6
local MAP, FIRST = 0x6000, 0x170 -- the tile map (a byte offset in video memory) and the window's first tile there
local TILES = 0xB700 -- where in video memory the window's tiles are copied (a byte offset): FIRST's
local LIFT = 5 -- pixels the window's layer is scrolled up
local MODE, WINDOWED = 0x7E0945, 0x09 -- the game's copy of the screen's mode: 9 on every screen with the window
local SPACE_PX = { 256, 224 }
local vram = mem.region("vram")

-- The build: the cartridge's own header, in its first bank (its title's start, and its checksum with its
-- complement). A host that gives a script no cartridge can't run this script.
if mem.read(0x00FFC0, 8) ~= "DIGITAL " or mem.read(0x00FFDC, 4) ~= "\xDA\x61\x25\x9E" then
    error("this script is for another build of the game", 0)
end

local cells = require("lib.cells")
local glyphs = require("lib.glyphs")
local source = reader.data("glyphs")
if not source then
    error("SHVC-AMXJ.glyphs is missing: the pictures of the game's font", 0)
end
local dictionary = glyphs.open(source)
local widths = cells.widths(source)

local INK = 2   -- the text's values, 2 and 3: the second plane

--- A row's text from its cells: a space for each SPACE blank columns between two.
local function pairs_of(from, to)
    local out, a, b = {}, {}, {}
    for ch in from:gmatch(utf8.charpattern) do a[#a + 1] = ch end
    for ch in to:gmatch(utf8.charpattern) do b[#b + 1] = ch end
    for k = 1, #a do out[a[k]] = b[k] end
    return out
end
local MARKED = {
    ["゛"] = pairs_of("かきくけこさしすせそたちつてとはひふへほカキクケコサシスセソタチツテトハヒフヘホウ",
                      "がぎぐげござじずぜぞだぢづでどばびぶべぼガギグゲゴザジズゼゾダヂヅデドバビブベボヴ"),
    ["゜"] = pairs_of("はひふへほハヒフヘホ", "ぱぴぷぺぽパピプペポ"),
}

--- A row's text, and a box in the picture for each of its code points ({x, width}).
local function row_text(found)
    local out, marks, boxes, last_end = {}, {}, {}, nil
    for _, c in ipairs(found) do
        local joined = MARKED[c.character or ""]
        joined = joined and last_end and c.x - last_end < SPACE and joined[out[#out]]
        if joined then
            -- A voicing mark drawn apart from its kana (゜ always is): the two are one character.
            out[#out], marks[#marks] = joined, joined
            local box = boxes[#boxes]
            box[2] = c.x + c.w - box[1]
        else
            if last_end and c.x - last_end >= SPACE then
                local n = (c.x - last_end) // SPACE
                out[#out + 1] = string.rep("\u{3000}", n)
                marks[#marks + 1] = false
                for k = 0, n - 1 do
                    boxes[#boxes + 1] = { last_end + k * SPACE, SPACE }
                end
            end
            local ch = c.character or "\u{FFFD}"
            out[#out + 1] = ch
            marks[#marks + 1] = c.character or c.hash
            for _ in utf8.codes(ch) do
                boxes[#boxes + 1] = { c.x, c.w }
            end
        end
        last_end = c.x + c.w
    end
    dictionary:line(marks)     -- the row, logged once where a picture in it has no reading (for yomikata unread)
    return table.concat(out), boxes
end

--- The page's text, and each row's boxes in the picture.
local function page_text(bytes)
    local pic = cells.picture(bytes, "snes2", ACROSS)
    local lines, rows = {}, {}
    for row = 0, ROWS - 1 do
        local _, found = cells.proportional(pic, row * ROW_HEIGHT, GLYPH_HEIGHT, 0, TEXT, dictionary, widths,
                                            nil, INK)
        lines[#lines + 1], rows[#rows + 1] = row_text(found)
    end
    while #lines > 0 and lines[#lines] == "" do
        lines[#lines], rows[#rows] = nil, nil
    end
    return table.concat(lines, "\n"), rows
end

--- Where the map shows the window: its left and top on screen, the rows that show, and what the map holds there
--- (to tell when that changes); nil where it shows none of it.
local function window_place(text_part)
    if mem.u8(MODE) ~= WINDOWED then
        return nil -- another mode (the notice before the title is drawn in mode 0): the window isn't shown
    end
    local map = vram and vram.read(MAP, 2048)
    if not map or #map < 2048 then
        return nil
    end
    for i = 0, 1023 do
        if string.unpack("<I2", map, 2 * i + 1) & 0x3FF == FIRST then
            local column, line = i % 32, i // 32
            local shown, held = {}, {}
            for row = 0, ROWS - 1 do
                local ok = true
                for half = 0, 1 do
                    local at = (line + 2 * row + half) % 32 * 32 + column
                    local tile = string.unpack("<I2", map, 2 * at + 1) & 0x3FF
                    held[#held + 1] = tile
                    ok = ok and tile == FIRST + (2 * row + half) * ACROSS
                    -- and the tiles there are the picture the script read (all but the arrow's column): a screen
                    -- that leaves the window's picture in memory without copying it (a menu) shows other text
                    local from = (2 * row + half) * ACROSS * 16
                    ok = ok and vram.read(TILES + from, (ACROSS - 1) * 16) == text_part[2 * row + half + 1]
                end
                shown[row + 1] = ok
            end
            if not shown[1] then
                return nil
            end
            local key = table.concat(held, ",")
            for row = 1, ROWS do
                key = key .. (shown[row] and "+" or "-")
            end
            return { x = 8 * column, y = 8 * line - LIFT, shown = shown, key = key }
        end
    end
    return nil
end

local said, last, stood = nil, nil, 0
local placed, shown_now, reported -- the page's layout, the picture it is for, and whether it was reported

--- Closes the layout.
local function unplace()
    if reported then
        reader.layout("message", nil)
    end
    placed, shown_now, reported = nil, nil, nil
end

--- Lays the page out where the map shows it: a box for each code point in a row that shows, false for the rest.
local function lay_out(rows, text_part)
    local place = window_place(text_part)
    if not place then
        return unplace()
    end
    local glyphs = {}
    for r, boxes in ipairs(rows) do
        if r > 1 then
            glyphs[#glyphs + 1] = false -- the line break
        end
        for _, box in ipairs(boxes) do
            glyphs[#glyphs + 1] = place.shown[r]
                and { place.x + box[1], place.y + (r - 1) * ROW_HEIGHT, box[2], GLYPH_HEIGHT } or false
        end
    end
    local tall = 0
    for r = 1, ROWS do
        if place.shown[r] then
            tall = r
        end
    end
    placed = place.key
    reported = true
    reader.layout("message", { space = SPACE_PX, glyphs = glyphs,
                               box = { place.x, place.y, 8 * ACROSS, tall * ROW_HEIGHT } })
end

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    placed, shown_now, reported = nil, nil, nil
end)

reader.on_frame(function()
    local bytes = mem.read(WINDOW, ACROSS * TILE_ROWS * 16)
    if not bytes or #bytes < ACROSS * TILE_ROWS * 16 then
        return
    end
    local text_part = {}
    for row = 0, TILE_ROWS - 1 do      -- each tile row but its last tile, the arrow's
        text_part[#text_part + 1] = bytes:sub(row * ACROSS * 16 + 1, row * ACROSS * 16 + (ACROSS - 1) * 16)
    end
    local now = table.concat(text_part)
    local place = placed and now == shown_now and window_place(text_part)
    if placed and (not place or place.key ~= placed) then
        unplace() -- the picture changed, or the map stopped showing the window as it did
    end
    stood = now == last and stood + 1 or 0
    last = now
    if stood ~= STILL then
        return
    end
    local page, rows = page_text(bytes)
    if page ~= "" then
        if page ~= said then
            said = page
            reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
        end
        -- Placed whenever a page stands, said before or not: a page shown again gets its boxes again.
        if not placed then
            shown_now = now
            lay_out(rows, text_part)
        end
    end
end)
