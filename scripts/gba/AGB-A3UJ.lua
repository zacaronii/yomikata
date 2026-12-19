-- reader: title MOTHER3
-- reader: reads the message window's text as it is typed, a stretch for each time it stops
-- reader: version AGB-A3UJ
-- reader: build b44abf0c
-- reader: no hooks

-- How the game keeps what it shows.
--
-- A talk's whole text is put into one buffer in the board's memory before it is shown: 16-bit words, a
-- character's number in the game's own font or a command (0xFF00 and up), ended by 0xFFFF. A word beside it
-- (AT) points at the next character to be typed. The window has two rows and scrolls; when it is full, or
-- at a command that waits, the typing stops until a button.
--
-- So what the window gains is the words from where AT last stood to where it stands now, and it is said
-- each time AT has stood still for a moment, while the window is up (a byte says so: AT stays where it was
-- after the window closes). Commands that matter:
--   0xFF01      a new row
--   0xFF06 n    a question: the row that follows has its n answers
--   0xFFFF      the text's end
-- the others (0xFF00, 0xFF03 and more: waits, the window's clearing) say nothing.
--
-- Characters: the game's font (in the cartridge from 0xCE39FC, 11 rows of 16 bits a character) is in JIS X 0208's
-- order, a number for each cell: rows 1-8, the NEC row 13 at 752, the kanji's rows 16-84 from 846. Hiragana and
-- katakana fall in Unicode's order (hiragana from 0x011A, katakana from 0x0178) and are taken by rule; the signs,
-- letters and kanji are in the table beside this script, made from that order and read through in sentences in
-- the cartridge's own texts.
--
-- Where it shows. The window's characters are drawn into BG0's tiles (4 bits a pixel, on the window's ground),
-- a cell PITCH pixels across each from LEFT, a row ROW_PITCH pixels down each from TOP in BG0's map; a page begins
-- after 0xFF00 (the window cleared), a row after 0xFF01, and marks and commands take no cell. A character is drawn
-- in its cell as the font has it: in the cartridge from FONT, a record of RECORD bytes a number, its Shift-JIS code
-- and then CELL rows of 16 bits (the leftmost pixel the highest bit). The window shows two rows and scrolls, so
-- which of a page's rows stands in the map's first is found, not assumed: the stretch just said is laid out where
-- every one of its cells holds just its character's picture (a space's cell nothing), the first such of the rows it
-- could stand from, a CELL-pixel square a cell. It is shown moved across by BG0's scroll, and down by the scroll
-- of the band of lines it falls in (BANDS: the game changes BG0's scroll twice down the screen while the window is
-- up, so its first row stands 12 lines above its second, not 16); closed where no place holds it (the window
-- scrolling or cleared, a question's answers), where a cell falls across bands, where the interrupt isn't setting
-- the bands (the register isn't what it sets last), where BG0 is off or fading (BLDCNT, BLDY), the picture isn't
-- 240 by 160, or the host gives no video memory or I/O registers.
--
-- Not covered: who speaks (the window's tab takes a name from a list by a number not found yet); menus, the
-- fights' windows, signs and chapter titles drawn over the picture; a number the table hasn't got (an empty
-- JIS cell) comes out as U+FFFD.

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
local AT = 0x020196B8 -- word: the next character to be typed
local TEXT, SIZE = 0x02019ABC, 0x1000 -- the buffer a talk's text is put into
local WINDOW = 0x02005C00 -- byte: 1 while the message window is up
local ROW, CHOICE, END = 0xFF01, 0xFF06, 0xFFFF
-- Words below the characters that draw nothing: met before and after a letter in another colour, and at a
-- pause before a row.
local MARKS = { [0x0000] = true, [0x0003] = true, [0x0010] = true }
local STILL = 12 -- frames AT stands before what was typed is said
local CLEAR = 0xFF00
local FONT, RECORD, CELL = 0x08CE39F8, 22, 10 -- a character's picture: its record from FONT, CELL rows from byte 2
local LEFT, TOP, PITCH, ROW_PITCH = 12, 128, 10, 16 -- the window's cells in BG0's map
local MARGIN = 2 -- the window's ground is read this far left of its cells
local VRAM = 0x06000000
-- BG0's vertical scroll is set three times a frame by the game's line-count interrupt, while the window is up: from
-- line 80 to BASE, from line 131 to BASE + 8 + SLIDE (the window's first row; SLIDE as it scrolls), from line 143
-- to BASE + 12. Each band: its first line, the line after its last, and what is added to BASE.
local BASE, SLIDE = 0x03004B06, 0x03004B08
local BANDS = { { 80, 131, 0, false }, { 131, 143, 8, true }, { 143, 160, 12, false } }
local DISPCNT, BG0CNT, BG0HOFS, BG0VOFS, BLDCNT, BLDY = 0x04000000, 0x04000008, 0x04000010, 0x04000012,
    0x04000050, 0x04000054

-- The build: the cartridge's header (its title and code), where a host gives the cartridge to read.
local header = mem.read(0x080000A0, 16)
if not header or #header < 16 or header ~= "MOTHER3\0\0\0\0\0A3UJ" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("AGB-A3UJ.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- What stands for a number the table hasn't got.
local function unknown(code)
    return "\u{FFFD}"
end

--- Text from the words in `bytes`: kana by their order, the rest by the table; a new row for 0xFF01, nothing
--- for the other commands. Stops at the text's end.
local function decode(bytes)
    local out, skip = {}, false
    for i = 1, #bytes - 1, 2 do
        local word = bytes:byte(i) + 256 * bytes:byte(i + 1)
        if skip then
            skip = false -- a command's own number
        elseif word == END then
            break
        elseif word == ROW then
            out[#out + 1] = "\n"
        elseif word == CHOICE then
            skip = true
        elseif word >= 0xFF00 or MARKS[word] then -- another command, or a mark that draws nothing
        elseif word >= 0x011A and word <= 0x016F then
            out[#out + 1] = utf8.char(word + 0x2F27)
        elseif word >= 0x0178 and word <= 0x01CF then
            out[#out + 1] = utf8.char(word + 0x2F29)
        else
            out[#out + 1] = characters[bytes:sub(i, i + 1)] or unknown(bytes:sub(i, i + 1))
        end
    end
    return table.concat(out)
end

--- The characters a stretch of the buffer from `from` to `to` says, in decode's order, each with its word and its
--- page's row and cell (false for a row's end), trimmed of row ends at both ends as what is said is.
local function cells_of(from, to)
    local bytes = mem.read(TEXT, to - TEXT)
    if not bytes or #bytes < to - TEXT then
        return nil
    end
    local out, row, column, skip = {}, 0, 0, false
    for i = 1, #bytes - 1, 2 do
        local word = bytes:byte(i) + 256 * bytes:byte(i + 1)
        local here = TEXT + i - 1 >= from
        if skip then
            skip = false
        elseif word == END then
            break
        elseif word == CLEAR then
            row, column = 0, 0
        elseif word == ROW then
            row, column = row + 1, 0
            if here then
                out[#out + 1] = false
            end
        elseif word == CHOICE then
            skip = true
        elseif word < 0xFF00 and not MARKS[word] then
            if here then
                out[#out + 1] = { word = word, row = row, column = column }
            end
            column = column + 1
        end
    end
    while out[1] == false do
        table.remove(out, 1)
    end
    while #out > 0 and out[#out] == false do
        out[#out] = nil
    end
    return out
end

--- BG0's pixels as the map has them (x and y in the map's 256 by 256), and its scroll; nil where BG0 isn't shown
--- plainly (off, blanked, or fading), isn't a 4-bit map of 32 by 32 cells, or the host gives no registers or video
--- memory.
local function bg0()
    local display, control, blend, amount = mem.u16(DISPCNT), mem.u16(BG0CNT), mem.u16(BLDCNT), mem.u8(BLDY)
    local across, down = mem.u16(BG0HOFS), mem.u16(BG0VOFS)
    if not display or not control or not blend or not amount or not across or not down then
        return nil
    end
    local mode = (blend >> 6) & 3
    if display & 0x100 == 0 or display & 0x80 ~= 0 or display & 7 > 2 or control & 0xC080 ~= 0
            or (mode >= 2 and blend & 1 ~= 0 and amount & 0x1F ~= 0) then
        return nil
    end
    local map = mem.read(VRAM + ((control >> 8) & 0x1F) * 0x800, 0x800)
    if not map or #map < 0x800 then
        return nil
    end
    local tiles, base = {}, VRAM + ((control >> 2) & 3) * 0x4000
    local function pixel(x, y)
        local entry = string.unpack("<I2", map, 2 * (32 * (y // 8) + x // 8) + 1)
        local n = entry & 0x3FF
        local tile = tiles[n]
        if not tile then
            tile = mem.read(base + 32 * n, 32) or ""
            tiles[n] = tile
        end
        local px, py = x % 8, y % 8
        if entry & 0x400 ~= 0 then px = 7 - px end
        if entry & 0x800 ~= 0 then py = 7 - py end
        local byte = tile:byte(4 * py + px // 2 + 1)
        if not byte then
            return nil
        end
        return px % 2 == 1 and byte >> 4 or byte & 0x0F
    end
    -- The interrupt has run (the register holds what it sets last), and so the bands' scroll is known.
    local base, slide = mem.u16(BASE), mem.u16(SLIDE)
    if not base or not slide or (down - base - 12) % 0x200 ~= 0 then
        return nil
    end
    local bands = {}
    for i, b in ipairs(BANDS) do
        bands[i] = { b[1], b[2], base + b[3] + (b[4] and slide or 0) }
    end
    return pixel, across & 0x1FF, bands
end

local pictures = {}
--- A character's picture as the font draws it: CELL rows of 16 bits, the leftmost pixel the highest.
local function picture(word)
    local rows = pictures[word]
    if rows == nil then
        local bytes = mem.read(FONT + RECORD * word + 2, 2 * CELL)
        rows = bytes and #bytes == 2 * CELL and { string.unpack(">" .. string.rep("I2", CELL), bytes) } or false
        pictures[word] = rows
    end
    return rows
end

--- Whether the cell at x, y of BG0's map holds just `word`'s picture: ink where the picture has it, and elsewhere
--- the window's ground (the colour the map shows at the window's left margin, beside the row).
local function holds(pixel, word, x, y)
    local rows = picture(word)
    if not rows then
        return false
    end
    for r = 0, CELL - 1 do
        local ground = pixel(LEFT - MARGIN, (y + r) % 256)
        for c = 0, PITCH - 1 do
            local v = pixel((x + c) % 256, (y + r) % 256)
            if v == nil or ground == nil or (v ~= ground) ~= ((rows[r + 1] >> (15 - c)) & 1 == 1) then
                return false
            end
        end
    end
    return true
end

--- The line a cell whose top is at y in BG0's map is shown from: in the band whose scroll shows that row of the map
--- there, the cell's CELL lines all inside the band; nil where it falls across bands or off them.
local function on_screen(bands, y)
    for _, b in ipairs(bands) do
        local line = (y - b[3]) % 256
        if line >= b[1] and line + CELL <= b[2] then
            return line
        end
    end
    return nil
end

--- The boxes of a stretch's cells where BG0 shows them: the first of the rows the page could stand from (the
--- stretch's last row in the window's second, or its first, or the page's first row in the map's first) where
--- every cell holds its character; nil where none does or a box would leave the screen.
local function boxes_of(cells)
    local pixel, across, bands = bg0()
    if not pixel or #cells == 0 then
        return nil
    end
    local last = 0
    for _, c in ipairs(cells) do
        if c then last = math.max(last, c.row) end
    end
    local tried = {}
    for _, first in ipairs({ math.max(0, last - 1), last, 0 }) do
        if not tried[first] then
            tried[first] = true
            local boxes = {}
            for i, c in ipairs(cells) do
                if not c then
                    boxes[i] = false
                else
                    local x, y = LEFT + PITCH * c.column, TOP + ROW_PITCH * (c.row - first)
                    local sx, sy = (x - across) % 256, on_screen(bands, y)
                    if c.row < first or sx + PITCH > 240 or not sy or not holds(pixel, c.word, x, y) then
                        boxes = nil
                        break
                    end
                    boxes[i] = { sx, sy, PITCH, CELL }
                end
            end
            if boxes then
                return boxes
            end
        end
    end
    return nil
end

--- The box round a stretch's boxes.
local function box_of(boxes)
    local x0, y0, x1, y1
    for _, b in ipairs(boxes) do
        if b then
            x0, y0 = math.min(x0 or b[1], b[1]), math.min(y0 or b[2], b[2])
            x1, y1 = math.max(x1 or b[1] + b[3], b[1] + b[3]), math.max(y1 or b[2] + b[4], b[2] + b[4])
        end
    end
    return x0 and { x0, y0, x1 - x0, y1 - y0 } or nil
end

local stretch, placed = nil, nil -- the cells of what was said last, and the boxes laid out for them

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

--- Lays the stretch out where BG0 shows it now; moves it when that moves, closes it when nothing holds it.
local function lay_out()
    local width, height = reader.picture()
    local boxes = stretch and width == 240 and height == 160 and boxes_of(stretch) or nil
    if not boxes then
        unplace()
        return
    end
    local key = {}
    for _, b in ipairs(boxes) do
        key[#key + 1] = b and string.format("%d,%d", b[1], b[2]) or "/"
    end
    key = table.concat(key, " ")
    if placed ~= key then
        reader.layout("message", { space = { width, height }, box = box_of(boxes), glyphs = boxes })
        placed = key
    end
end

local said, before, stood, fresh = TEXT, nil, 0, true

local ends = nil -- where the stretch laid out ends in the buffer

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood, fresh = TEXT, nil, 0, true
    stretch, placed, ends = nil, nil, nil
end)

--- Whether the window has been cleared since `from` (AT gone past a 0xFF00).
local function cleared(from, at)
    local bytes = at > from and mem.read(from, at - from) or ""
    for i = 1, #(bytes or "") - 1, 2 do
        if bytes:byte(i) + 256 * bytes:byte(i + 1) == CLEAR then
            return true
        end
    end
    return false
end

--- Where the window's two rows begin, for a text found already on its way (the script begins, or a state is
--- loaded, in the middle of a talk): after the last row break but one before `at`.
local function rows_from(at)
    local bytes = mem.read(TEXT, at - TEXT) or ""
    local breaks = {}
    for i = 1, #bytes - 1, 2 do
        if bytes:byte(i) + 256 * bytes:byte(i + 1) == ROW then
            breaks[#breaks + 1] = TEXT + i + 1
        end
    end
    -- AT stands after a break when the window is full: that one is the end of what is shown, not a row's start.
    if breaks[#breaks] == at then
        breaks[#breaks] = nil
    end
    return breaks[#breaks - 1] or TEXT
end

reader.on_frame(function()
    local at = mem.u32(AT)
    if not at or at < TEXT or at >= TEXT + SIZE or mem.u8(WINDOW) ~= 1 then
        said, before, fresh = TEXT, nil, false
        stretch, ends = nil, nil
        unplace()
        return
    end
    if fresh then
        said, fresh = rows_from(at), false
    end
    if at < said then
        said = TEXT -- another text has been put into the buffer
        stretch, ends = nil, nil
    end
    if ends and cleared(ends, at) then
        stretch, ends = nil, nil
    end
    stood = at == before and stood + 1 or 0
    before = at
    if stood == STILL and at > said then
        local bytes = mem.read(said, at - said)
        local from = said
        said = at
        local shown = bytes and decode(bytes):gsub("^\n+", ""):gsub("\n+$", "") or ""
        if shown:find("%S") then
            reader.emit{ text = shown, channel = "dialogue", window = "message",
                         id = text.hash(string.format("%08X ", from) .. shown) }
            local cells = cells_of(from, at)
            stretch = cells and #cells == utf8.len(shown) and cells or nil
            ends, placed = at, placed and "" -- a new stretch: laid out afresh, or the last one closed
        end
    end
    lay_out()
end)
