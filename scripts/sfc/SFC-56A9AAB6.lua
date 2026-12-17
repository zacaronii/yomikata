-- reader: title 真・女神転生 (Shin Megami Tensei)
-- reader: reads text a row at a time as it is put on screen
-- reader: version SFC-56A9AAB6
-- reader: build 56a9aab6
-- reader: no hooks

-- How the game keeps what it shows.
--
-- Text is put on screen a row at a time, through a list of writes to video memory that the game keeps at
-- LIST: for each write, where on the screen's tile map it goes (a 16-bit word address), how many cells, and
-- the cells, 16 bits each with a character's number in the low ten bits. A row of text is two writes: the
-- row itself, then a write of the same length one tile row above it (0x20 words less), which holds the marks
-- of voiced kana over the cells they belong to. The list keeps the last row written until the next takes
-- its place, so each row is said once, when it has been written.
--
-- The numbers are the font's own. Hiragana stand in the order of the fifty sounds from 0x25 on (あ to ん),
-- katakana likewise from 0x5D, the digits from 0x01 and capitals from 0x0B; the rest are in the table beside this script, read in play. A voiced kana is the plain one with its mark
-- (0x9E, or 0x9F for the half-voiced) in the cell over it. 0xCF is a space, 0xAB the mark that waits for a
-- button, and 0x97 the mark a speech begins with.
--
-- Where a row is drawn: the list's address is a place in a tile map, which the script holds against video memory
-- (the region `vram`) each frame, so a row has boxes for as long as its cells stand there; the rows said before
-- it that still stand are its layout's `earlier`. The message window's map is at MAP, its rows of text on the
-- map's rows 14, 16, 18 and on, each under its row of marks; how many rows the window has is at ROWS (its box
-- grows by 14 pixels a row). The game splits the screen as it draws it, so that the rows show 14 pixels apart
-- rather than 16: the map's row R of text shows from 7R + 17 down (the window's first row 3 pixels below the
-- map's place, its second 1 pixel, its third 1 pixel above). No memory keeps that split (it is the same each
-- frame), so the step is fixed here. A cell is 8 pixels wide and 13 high: what shows of its marks' row (the
-- window's top border covers the first row's upper lines) and the row itself, the same in every row. A row
-- written anywhere else (the name entry's letters, other maps) has no layout: the layout is closed while it is
-- the latest. Where the host gives no video memory, there is no layout.
--
-- Not covered: who speaks; a window's rows as one text (each row is a text of its own, a question's answers
-- too); menus, fights, the map's names.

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
local LIST = 0x7E0102 -- the list of writes: where (u16), cells (u16), the cells; then the next
local MOST = 32 -- cells of a row at most
local SPACE, WAIT, PROMPT = 0xCF, 0xAB, 0x97
local VOICED, HALF_VOICED = 0x9E, 0x9F
local DRAWN = 0x98 -- from here on: cursors, gauges and frames, which aren't text
local MAP = 0x3C00 -- the message window's tile map, in video memory's words
local ROWS = 0x7E0A2A -- how many rows of text the message window has
local FIRST_ROW = 14 -- the map's row of the window's first row of text; the next are 2 apart
local SPACE_PX = { 256, 224 }
local vram = mem.region("vram")

-- The build: this game writes nothing into work RAM that is its own from the first second on, so the
-- cartridge's own header is checked, in its first bank (its title's start, and its checksum with its
-- complement). A host that gives a script no cartridge can't run this script.
if mem.read(0x00FFC0, 8) ~= "DIGITAL " or mem.read(0x00FFDC, 4) ~= "\x8B\x52\x74\xAD" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("SFC-56A9AAB6.tbl is missing: the game's table of characters", 0)
end
local characters = {}
for code, character in pairs(tbl.parse(source).chars) do
    characters[string.unpack(">I2", code)] = character
end

local GOJUON = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"

local function UNKNOWN(code)
    return "\u{FFFD}"
end

--- The character of one cell's number.
local function character(code)
    if characters[code] then
        return characters[code]
    elseif code == SPACE then
        return "\u{3000}"
    elseif code >= 0x25 and code <= 0x52 then
        local from = utf8.offset(GOJUON, code - 0x25 + 1)
        return GOJUON:sub(from, utf8.offset(GOJUON, code - 0x25 + 2) - 1)
    elseif code >= 0x5D and code <= 0x8A then -- katakana, in the same order
        local from = utf8.offset(GOJUON, code - 0x5D + 1)
        return utf8.char(utf8.codepoint(GOJUON, from) + 0x60)
    elseif code >= 0x01 and code <= 0x0A then
        return utf8.char(0xFF10 + code - 1)
    elseif code >= 0x0B and code <= 0x24 then
        return utf8.char(0xFF21 + code - 0x0B)
    elseif code >= DRAWN then
        return ""
    end
    return UNKNOWN(code)
end

local waiting -- the write of the tick before
local said = {} -- the row last said at each place on screen
local shown = {} -- rows said in the window, oldest first: { where, cells, columns, glyphs, box, seq, seen }
local latest -- the row said last, placed or not
local reported -- what the layout last reported holds

--- The cells of a row written at `where`, column by column, and the window's box; nil where it isn't one of the
--- window's rows.
local function cells_at(where, columns)
    local offset = where - MAP
    if offset < 0 or offset >= 0x400 then
        return nil
    end
    local row, rows = offset >> 5, mem.u8(ROWS) or 0
    if row < FIRST_ROW or (row - FIRST_ROW) % 2 ~= 0 or (row - FIRST_ROW) // 2 >= rows then
        return nil
    end
    local out = {}
    for i, column in ipairs(columns) do
        out[i] = { 8 * ((offset & 0x1F) + column), 7 * row + 12, 8, 13 }
    end
    return out, { 24, 107, 208, 7 + 14 * rows }
end

--- Reports the rows that stand in video memory, the one said last with those before it, when that has changed.
local function lay_out()
    if not vram then
        return
    end
    local kept = {}
    for _, row in ipairs(shown) do
        local standing = true -- the cells of its characters, not the mark that blinks
        for _, column in ipairs(row.columns) do
            local at = 2 * column + 1
            standing = standing and vram.read(2 * (row.where + column), 2) == row.cells:sub(at, at + 1)
        end
        row.seen = row.seen or standing
        if standing or not row.seen then
            kept[#kept + 1] = row
        end
    end
    shown = kept
    local key, earlier = nil, {}
    if latest and latest.glyphs and latest.seen and shown[#shown] == latest then
        key = ""
        for i, row in ipairs(shown) do
            if row.seen then
                key = key .. row.where .. ":" .. tostring(row.seq) .. ";"
                if i < #shown and row.seq then
                    earlier[#earlier + 1] = { seq = row.seq, glyphs = row.glyphs }
                end
            end
        end
    end
    if key == reported then
        return
    end
    reported = key
    if key then
        reader.layout("message", { space = SPACE_PX, box = latest.box, glyphs = latest.glyphs, earlier = earlier })
    else
        reader.layout("message", nil)
    end
end

reader.on_state_loaded(function()
    reader.forget()
    waiting, said = nil, {}
    shown, latest, reported = {}, nil, nil
end)

reader.on_frame(function()
    lay_out()
    local where, cells = mem.u16(LIST), mem.u16(LIST + 2)
    if not where or not cells or cells == 0 or cells > MOST then
        return
    end
    local bytes = mem.read(LIST + 4, 2 * cells)
    local over = mem.read(LIST + 4 + 2 * cells, 4 + 2 * cells)
    if #bytes < 2 * cells or #over < 4 + 2 * cells then
        return
    end
    -- The write after it is the marks' row when it goes one tile row above, to as many cells.
    local marks = nil
    if string.unpack("<I2", over, 1) == where - 0x20 and string.unpack("<I2", over, 3) == cells then
        marks = over:sub(5)
    end
    -- A row of text has its cells' attributes set (in front, a palette): the publisher's logo at power-on goes
    -- through the same list with none, and a core that leaves other bytes in memory at power-on (snes9x) shows it.
    for i = 1, #bytes, 2 do
        if string.unpack("<I2", bytes, i) >> 10 == 0 then
            return
        end
    end
    local key = where .. ":" .. bytes .. (marks or "")
    if key ~= waiting then -- taken on the second tick it is there, so that a row half put down isn't said
        waiting = key
        return
    end
    local out, columns = {}, {} -- the row's characters, a code point each, and the column each is drawn in
    for i = 1, #bytes, 2 do
        local code = string.unpack("<I2", bytes, i) & 0x3FF
        if code ~= PROMPT and code ~= WAIT and code ~= 0 then
            local ch = character(code)
            local mark = marks and string.unpack("<I2", marks, i) & 0x3FF
            if (mark == VOICED or mark == HALF_VOICED) and #ch == 3 then
                ch = utf8.char(utf8.codepoint(ch) + (mark == VOICED and 1 or 2))
            end
            for _, point in utf8.codes(ch) do
                out[#out + 1], columns[#columns + 1] = utf8.char(point), (i - 1) // 2
            end
        end
    end
    while out[#out] == "\u{3000}" do
        out[#out], columns[#columns] = nil, nil
    end
    while out[1] == "\u{3000}" do
        table.remove(out, 1)
        table.remove(columns, 1)
    end
    local row = table.concat(out)
    -- A row is said when it is put where another stood, or where none did: the mark that waits for a button
    -- blinks in its cell, which writes the row again and again.
    if row ~= "" and said[where] ~= row then
        said[where] = row
        local glyphs, box = cells_at(where, columns)
        if not glyphs and reported then -- a row with no place: the boxes of the rows before it go first
            reader.layout("message", nil)
            reported = nil
        end
        local seq = reader.emit{ text = row, channel = "dialogue", id = text.hash(where .. row), window = "message" }
        latest = { where = where, cells = bytes, columns = columns, glyphs = glyphs, box = box, seq = seq,
                   seen = false }
        for i = #shown, 1, -1 do
            if shown[i].where == where then
                table.remove(shown, i)
            end
        end
        if latest.glyphs then
            shown[#shown + 1] = latest
        end
        lay_out()
    end
end)
