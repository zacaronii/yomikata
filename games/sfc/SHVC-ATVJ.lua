-- reader: title テイルズ オブ ファンタジア (Tales of Phantasia, Super Famicom)
-- reader: reads the message window's rows off video memory once the page stands, each character by its picture
-- reader: version SHVC-ATVJ
-- reader: build 8fc7e4e3
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The script lies packed in the cartridge, and no page of it stands anywhere in memory as codes: the game draws
-- each character's picture into tiles of video memory (TILES on, 2 bits a pixel) and lays those tiles out in a
-- tile map it keeps in work RAM (MAP on, a 16-bit word a cell, 32 cells a row, the tile's number in its low 10
-- bits). The window holds ROWS rows of text, the speaker's name on the first where there is one; each row is a
-- map row of top tiles over one of bottom tiles, COLUMNS tiles from the map's third column, the tiles numbered
-- down each column. A row's picture is 16 pixels high; the font is fixed, CELLS characters a row, each CELL pixels
-- wide. Its ink is the pictures' first plane (values 1 and 3; 2 is the outline drawn around each stroke). Narration
-- shown without a window is drawn the same way.
--
-- So each cell is cut out of the row's picture (lib/cells.lua) and known by its picture, in the dictionary beside
-- this script (a hash to a character): read in play, each page's cells beside its picture, since the font in the
-- cartridge is packed too. A picture it hasn't got comes out as U+FFFD and is logged for `yomikata unread`.
--
-- SHOWN is 5 while text is shown (a window, or narration), 0 while none is: the map and the tiles keep the last
-- page after it closes. A page is said once its rows have stood the same for STILL frames while text is shown,
-- rows with nothing in them left out; each page once, until another comes. A page that types out in two parts
-- (the game waits for the button halfway) is said at each part.
--
-- It reads video memory (the region `vram`): where the host doesn't give it, it reads nothing.
--
-- Where a character is drawn. The layer the map goes to is scrolled so that the text's first row stands at PLACE
-- + 8 on the picture (PLACE is beside SHOWN: 144 for words spoken in the scenes seen, 64 for narration); the rows
-- are HEIGHT apart and a row's cells CELL wide from x = LEFT. Measured off the frames of the game's sessions, not
-- worked out from its program. The box given for the window is the text's own rows: the game draws no frame
-- around them in the scenes seen. A cell's box is given only where its picture has ink, and the boxes go as soon
-- as the map or the tiles change (the next part of a page typing out, or the next page).
--
-- Not covered: menus, fights' messages, the screens before the story. A place's name is centred on the grid by
-- blank cells, which are kept; the double rule drawn under it is left out.

local MAP, MAP_ROW = 0x7E59C0, 0x40
local ROWS, COLUMNS, FIRST_COLUMN = 3, 28, 2
local TILES, TILE, COUNT, BLANK = 0xE000, 16, 0x200, 0x2540   -- the tiles to the end of video memory
local CELL, CELLS, HEIGHT = 14, 16, 16
local SHOWN, ON = 0x7E20A0, 5
local INK = 1   -- the first plane: values 1 and 3
-- Pictures drawn on the grid that are no character: the double rule under a place's name.
local DECORATION = { ["3DAAF875D91178F5"] = true }
local STILL = 20
local PLACE, LEFT = 0x7E20A3, 16
local SPACE = { 256, 224 }

-- The build: the cartridge's title, in its first bank.
if mem.read(0xC0FFC0, 18) ~= "TALES OF PHANTASIA" then
    error("this script is for another build of the game", 0)
end

local cells = require("lib.cells")
local glyphs = require("lib.glyphs")
local source = reader.data("glyphs")
if not source then
    error("SHVC-ATVJ.glyphs is missing: the pictures of the game's font", 0)
end
local dictionary = glyphs.open(source)
local vram = mem.region("vram")

--- The tiles' bytes of one row of text: its top tiles, then its bottom tiles, as cells.picture takes them.
local function row_bytes(map, tiles, row)
    local out = {}
    for half = 0, 1 do
        local at = (2 * row + half) * MAP_ROW + 2 * FIRST_COLUMN
        for column = 0, COLUMNS - 1 do
            local word = map:byte(at + 2 * column + 1) | (map:byte(at + 2 * column + 2) << 8)
            if word == BLANK then
                out[#out + 1] = string.rep("\0", TILE)
            else
                local from = (word & 0x3FF) * TILE
                local tile = tiles:sub(from + 1, from + TILE)
                out[#out + 1] = #tile == TILE and tile or string.rep("\0", TILE)
            end
        end
    end
    return table.concat(out)
end

--- The page's text, and beside it each of its code points' cell ({ row, column }), false for a line break or a
--- blank cell.
local function page_text(map, tiles)
    local lines, at = {}, {}
    for row = 0, ROWS - 1 do
        local pic = cells.picture(row_bytes(map, tiles, row), "snes2", COLUMNS)
        local out, marks, where = {}, {}, {}
        for column, c in ipairs(cells.fixed(pic, 0, 0, CELL, HEIGHT, CELLS, INK)) do
            if c.blank or DECORATION[text.hash(c.picture):upper()] then
                out[#out + 1], marks[#marks + 1], where[#where + 1] = "\u{3000}", false, false
            else
                local character, hash = dictionary:read(c.picture, CELL, HEIGHT, 1)
                out[#out + 1] = character or "\u{FFFD}"
                marks[#marks + 1] = character or hash
                where[#where + 1] = { row, column - 1 }
            end
        end
        while #out > 0 and out[#out] == "\u{3000}" do       -- the blank cells after the row's last character
            out[#out], marks[#marks], where[#where] = nil, nil, nil
        end
        local line = table.concat(out)
        if line ~= "" then
            dictionary:line(marks)     -- the row, logged once where a picture in it has no reading
            if #lines > 0 then
                at[#at + 1] = false -- the line break
            end
            lines[#lines + 1] = line
            for n, character in ipairs(out) do
                -- A character the dictionary gives as more than one code point has a box for each.
                for _ in utf8.codes(character) do
                    at[#at + 1] = where[n]
                end
            end
        end
    end
    return table.concat(lines, "\n"), at
end

local said, last, stood = nil, nil, 0
local placed, shown, reported = nil, nil, nil

--- Closes the layout: the page said last isn't shown any more.
local function unplace()
    if reported then
        reader.layout("message", nil)
    end
    placed, shown, reported = nil, nil, nil
end

--- Reports where the page said last is drawn, when that has changed.
local function lay_out()
    local place = mem.u8(PLACE)
    if not place then
        unplace()
        return
    end
    local top = place + 8
    local glyphs = {}
    for i, cell in ipairs(placed) do
        glyphs[i] = cell and { LEFT + CELL * cell[2], top + HEIGHT * cell[1], CELL, HEIGHT } or false
    end
    local key = tostring(top)
    if key ~= reported then
        reported = key
        reader.layout("message", { space = SPACE, box = { LEFT, top, COLUMNS * 8, ROWS * HEIGHT }, glyphs = glyphs })
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    placed, shown, reported = nil, nil, nil
end)

reader.on_frame(function()
    if not vram then
        return
    end
    local map = mem.read(MAP, 2 * ROWS * MAP_ROW)
    local tiles = vram.read(TILES, COUNT * TILE)
    local now = map and tiles and map .. tiles
    if placed and (mem.u8(SHOWN) ~= ON or now ~= shown) then
        unplace() -- the text went, or more of it (or another page) is being drawn
    elseif placed then
        lay_out()
    end
    if mem.u8(SHOWN) ~= ON then
        last, stood = nil, 0
        return
    end
    if not map or #map < 2 * ROWS * MAP_ROW or not tiles then
        return
    end
    stood = now == last and stood + 1 or 0
    last = now
    if stood ~= STILL then
        return
    end
    local page, at = page_text(map, tiles)
    if page == "" then
        return
    end
    if page ~= said then
        said = page
        reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
    end
    -- Placed whenever a page stands, said before or not: one shown again (after a menu, or drawn anew) gets its
    -- boxes back.
    placed, shown, reported = at, now, nil
    lay_out()
end)
