-- reader: title カエルの為に鐘は鳴る (Kaeru no Tame ni Kane wa Naru, Game Boy)
-- reader: reads a page of the message window or a speech bubble once it has typed out
-- reader: version GB-7F805941
-- reader: build 7f805941
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game's text lies packed in the cartridge. A page is unpacked whole into work RAM before it types: PAGE
-- holds its two rows of 18 cells, each a number of the page's own (0, 1, 2, ... in the order the page's
-- characters first come, 0x54 a blank), and LIST holds, for each of those numbers in turn, the character's code
-- in the game's font (two bytes, big-endian, 0xFFFF after the last). The table beside this script says which
-- character a code is. The page is then drawn a character at a time into fresh tiles, its font proportional;
-- WHERE is the tile map's place the next character goes (two bytes, big-endian), and stands once it has typed.
--
-- So a page is said once it has begun to type (WHERE moved after the page changed) and the page, its list and
-- WHERE have stood the same for STILL frames: the rows read through the list, blanks at a row's end left out.
-- A list without its end, or a cell number it hasn't got, isn't a page. The byte after WHERE is 1 while a
-- page's characters are drawn; a page of big letters (a laugh in the opening) is drawn otherwise (0x40) and
-- from other cells, and isn't read. Each page is said once, until another comes.
--
-- Where it shows. The message box is a band of the screen the game sets apart line by line, not the LCD's window
-- (that holds the status rows): while MODE's byte is 0, a handler of the LCD's STAT interrupt (from 0x0365, run
-- each line's HBlank) shows the background's map at 0x9800 scrolled down by DOWN_BY's byte, across from 0, on the
-- lines after BAND_TOP's byte up to BAND_END's (its write lands on the next line). The band shows the map's rows 18
-- to 22: the box, its page's first row on row 19 and its second on row 21, a character in each of 18 cells from
-- column 1, the 20th row blank between. A page said is laid out there when the cells' ink, read from the host's
-- video memory, agrees with the page's cells (a character inked, a blank not). A box is the tile, 8 by 8: the pen
-- steps 16 down, but below the second row is row 22, the framed box's bottom. Laid out once the band has stood a
-- frame; closed when it moves or changes, or goes. The picture is the console's 160 by 144; another size gets no
-- layout.
--
-- Not covered: who speaks (a bubble's place, not a name), pages of big letters, the naming screen, menus and
-- the status rows, the screens before the story. A character the table hasn't got comes out as U+FFFD.

local __loaded, __module = {}, {}
local function require(name)
    local value = __loaded[name]
    if value == nil then
        local make = __module[name] or error("module " .. name .. " isn't in this script", 2)
        value = make()
        if value == nil then value = true end
        __loaded[name] = value
    end
    return value
end
__module["lib.tbl"] = function()
-- A character table in the Thingy form the catalog keeps (docs/format.md): "0100=学" for a code and its
-- character, the code as hex in the order its bytes lie in memory; "/FFFF" for a code that ends a text and
-- "*FFFE" for one that breaks a line; "#" or ";" for a comment.

local tbl = {}

local function bytes(hex)
    return (hex:gsub("%x%x", function(pair)
        return string.char(tonumber(pair, 16))
    end))
end

--- Reads a table's text (the file a script asks reader.data for). Gives { chars = code -> character,
--- ends = code -> true, newlines = code -> true }, each code a string of its bytes.
function tbl.parse(source)
    local out = { chars = {}, ends = {}, newlines = {} }
    for line in source:gmatch("[^\r\n]+") do
        local first = line:sub(1, 1)
        if first == "/" or first == "*" then
            local code = line:match("^.(%x+)")
            if code and #code % 2 == 0 then
                out[first == "/" and "ends" or "newlines"][bytes(code)] = true
            end
        elseif first ~= "#" and first ~= ";" then
            local code, character = line:match("^(%x+)=(.*)$")
            if code and #code % 2 == 0 and character ~= "" then
                out.chars[bytes(code)] = character
            end
        end
    end
    return out
end

--- Text from `bytes`, `unit` bytes a code, with a parsed table: a code the table ends a text with is a blank
--- line, one it breaks a line with a line break, and one it hasn't got is U+FFFD.
function tbl.decode(bytes, parsed, unit)
    local out = {}
    for i = 1, #bytes - unit + 1, unit do
        local code = bytes:sub(i, i + unit - 1)
        if parsed.ends[code] then
            out[#out + 1] = "\n\n"
        elseif parsed.newlines[code] then
            out[#out + 1] = "\n"
        else
            out[#out + 1] = parsed.chars[code] or "\u{FFFD}"
        end
    end
    return table.concat(out)
end

--- A line without the wide spaces at its end, as a game pads a window's rows.
function tbl.trim_end(line)
    while line:sub(-3) == "\u{3000}" do
        line = line:sub(1, -4)
    end
    return line
end

--- A line without the wide spaces at its start and its end, as a game pads a window's rows.
function tbl.trim_wide(line)
    local space = "\u{3000}"
    local first, last = 1, #line
    while line:sub(first, first + 2) == space do
        first = first + 3
    end
    while last - 2 >= first and line:sub(last - 2, last) == space do
        last = last - 3
    end
    return line:sub(first, last)
end

return tbl
end
local PAGE, WIDTH, ROWS = 0xCAC2, 18, 2 -- the page's cells: two rows of 18
local LIST, MOST = 0xC4EE, 64             -- each cell number's code, big-endian; numbers at most
local BLANK, ENDS = 0x54, 0xFFFF
local WHERE = 0xC280                      -- the tile map's place the next character goes, big-endian
local KIND, TYPING = 0xC282, 0x01         -- 1 while a page's characters are drawn (0x40 for big letters)
local STILL = 8                           -- frames all of it stands before a page is said
local MODE, BAND_TOP, BAND_END, DOWN_BY = 0xFFBC, 0xFFBE, 0xFFBF, 0xFFC0 -- the STAT handler's bytes (HRAM)
local STAT, IE = 0xFF41, 0xFFFF
local TEXT_ROWS, MAP = { 19, 21 }, 0x1800 -- the page's rows in the map, and the map

-- The build: the cartridge's header, from its title to its checksum.
if mem.read(0x0134, 26) ~= "KAERUNOTAMENI\0\0\0\0\0\0\x03\x04\x02\x00\x01\x00\x0A" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("GB-7F805941.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- The page's text: each row's cells through the list, blanks as wide spaces, those at a row's end left out.
local function page_text()
    local cells, list = mem.read(PAGE, WIDTH * ROWS), mem.read(LIST, 2 * MOST)
    if not cells or #cells < WIDTH * ROWS or not list or #list < 2 * MOST then
        return nil
    end
    local codes, count = {}, nil
    for k = 0, MOST - 1 do
        local code = list:sub(2 * k + 1, 2 * k + 2)
        if code == "\xFF\xFF" then
            count = k
            break
        end
        codes[k] = code
    end
    if not count then
        return nil -- no list's end: not a page (the screens before the story leave other bytes here)
    end
    for i = 1, #cells do
        local n = cells:byte(i)
        if n ~= BLANK and n >= count then
            return nil -- a number the list hasn't got: not a page
        end
    end
    local rows = {}
    for row = 0, ROWS - 1 do
        local out = {}
        for col = 1, WIDTH do
            local n = cells:byte(row * WIDTH + col)
            if n == BLANK then
                out[#out + 1] = "　"
            else
                local code = codes[n]
                out[#out + 1] = code and characters[code] or "\u{FFFD}"
            end
        end
        while #out > 0 and out[#out] == "　" do
            out[#out] = nil
        end
        rows[#rows + 1] = table.concat(out)
    end
    while #rows > 0 and rows[#rows] == "" do
        rows[#rows] = nil
    end
    return table.concat(rows, "\n")
end

local said, last, stood = nil, nil, 0
local page_was, where_was, typed = nil, nil, false
local standing, placed, last_key -- the said page and its cells' ink, whether it is laid out, the band a frame ago

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    page_was, where_was, typed = nil, nil, false
    standing, placed, last_key = nil, nil, nil
end)

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

--- The page's cells as ink: "1" for a character, "0" for a blank, a row of 18 each.
local function ink_of_cells(cells)
    local marks = {}
    for i = 1, #cells do
        marks[i] = cells:byte(i) == BLANK and "0" or "1"
    end
    return table.concat(marks)
end

--- The band as it shows: its first line and how many, the map's scroll, and the page's cells' ink in the map;
--- nil when no band shows.
local function band()
    local vram = mem.region and mem.region("vram")
    local mode, top, stop, down = mem.u8(MODE), mem.u8(BAND_TOP), mem.u8(BAND_END), mem.u8(DOWN_BY)
    local stat, enabled = mem.u8(STAT), mem.u8(IE)
    if not vram or not mode or not top or not stop or not down or not stat or not enabled then
        return nil
    end
    if mode ~= 0 or top >= stop or stop > 143 or stat & 0x08 == 0 or enabled & 0x02 == 0 then
        return nil
    end
    local map = vram.read(MAP, 0x400) or ""
    if #map < 0x400 then
        return nil
    end
    -- A cell's tile's picture, from 0x9000 (signed) as the handler's LCDC has it.
    local function picture(tile)
        return vram.read(0x1000 + (tile < 128 and tile or tile - 256) * 16, 16) or ""
    end
    local counts, rows = {}, {}
    for j, row in ipairs(TEXT_ROWS) do
        rows[j] = {}
        for col = 1, WIDTH do
            local bytes = picture(map:byte(32 * row + col + 1))
            rows[j][col] = bytes
            counts[bytes] = (counts[bytes] or 0) + 1
        end
    end
    -- The ground: the picture most cells have (a blank cell); a cell with another is inked.
    local ground, most = nil, -1
    for bytes, n in pairs(counts) do
        if n > most then
            ground, most = bytes, n
        end
    end
    local ink = {}
    for j = 1, #TEXT_ROWS do
        for col = 1, WIDTH do
            ink[#ink + 1] = rows[j][col] ~= ground and "1" or "0"
        end
    end
    return { top = top + 1, lines = stop - top, down = down, ink = table.concat(ink) }
end

--- Lays the said page out over the band, if the band shows its cells.
local function place(shown)
    local width, height = reader.picture()
    if width ~= 160 or height ~= 144 or shown.ink ~= standing.ink then
        return
    end
    local ys = {}
    for j, row in ipairs(TEXT_ROWS) do
        local y = (8 * row - shown.down) % 256
        if y < shown.top or y + 8 > shown.top + shown.lines then
            return -- a row of the page outside the band
        end
        ys[j] = y
    end
    local glyphs, r = {}, 1
    for row in (standing.text .. "\n"):gmatch("(.-)\n") do
        if r > 1 then
            glyphs[#glyphs + 1] = false
        end
        local col = 0
        for _ in row:gmatch(utf8.charpattern) do
            col = col + 1
            glyphs[#glyphs + 1] = { 8 * col, ys[r], 8, 8 }
        end
        r = r + 1
    end
    reader.layout("message", { space = { width, height }, box = { 0, shown.top, 160, shown.lines },
                               glyphs = glyphs })
    placed = true
end

--- Each frame: the band as it shows, laid out over once it has stood a frame with the said page in it.
local function follow()
    local shown = band()
    local width, height = reader.picture()
    local key = shown and table.concat({ shown.top, shown.lines, shown.down, shown.ink, width or 0, height or 0 },
                                       ",")
    if key ~= last_key then
        unplace() -- the band moved, changed or went
    end
    if standing and not placed and shown and key == last_key then
        place(shown)
    end
    last_key = key
end

local read_page

reader.on_frame(function()
    read_page()
    follow()
end)

read_page = function()
    local cells, list, where = mem.read(PAGE, WIDTH * ROWS), mem.read(LIST, 2 * MOST), mem.read(WHERE, 2)
    if not cells or not list or not where then
        return
    end
    -- A page counts once it has begun to type: WHERE moves after the page changed.
    local page_now = cells .. list
    if page_now ~= page_was then
        typed = false
    elseif where ~= where_was then
        typed = true
    end
    page_was, where_was = page_now, where
    local now = cells .. list .. where
    stood = now == last and stood + 1 or 0
    last = now
    if stood < STILL or not typed or mem.u8(KIND) ~= TYPING then
        return
    end
    local page = page_text()
    if page and page:find("%S") and page ~= said then
        said = page
        unplace()
        reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
        standing = { text = page, ink = ink_of_cells(cells) }
    end
end
