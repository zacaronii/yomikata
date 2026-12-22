-- reader: title 幻想水滸伝 (Gensou Suikoden)
-- reader: reads the message window's four rows; a portrait speaker's name is the first row
-- reader: version SLPS-00097
-- reader: build f01bf2b47a59a4cda2efdbe2c001af518f01f2ae
-- reader: no hooks

-- How the game keeps its text.
--
-- WINDOW points at the window last used (0 before the first). In it, the byte at +0x08 is 1 while the window
-- is open, and the word at +0x18 points at its text: four rows of twenty 16-bit cells, each cell a glyph's
-- place in the game's font (the table beside this script), filled in as the line is typed. The text stays
-- after the window closes.
--
-- A line is emitted when it is whole: when the game draws its wait mark (MARK), or when the rows have stood
-- still for half a second, for a line the game moves on from by itself.
--
-- Where it shows. The halfwords at +0x00 and +0x02 of the window are its top left (X and Y) in the GPU's
-- coordinates, which count from the middle of the screen (ORIGIN: 160, 120). Row r's cell c is drawn 12 dots in and
-- 12 down from there, a cell 12 wide and a row 14 high: at X + 12 + 12 * c, Y + 12 + 14 * r. A character's box is
-- its cell. The picture is 320 by 240; another size gets no layout. Laid out with the line it boxes; closed when the
-- rows change or the window closes.
--
-- Answers to a question come as the message, one a row; no flag for them was found. Talking to townspeople,
-- shops, battles, the war and duel screens weren't reached. Cursor marks, wait marks and item icons aren't in
-- the table and read as U+FFFD.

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
local tbl = require("lib.tbl")

local WINDOW = 0x8017DBC0 -- word: the window last used
local OPEN, TEXT = 0x08, 0x18
local ROW_SIZE, ROW_COUNT = 40, 4
local MARK, WAITING = 0x801BA436, 24 -- byte: the wait mark's entry in the draw list
local STILL = 30                     -- frames
local X, Y = 0x00, 0x02              -- halfwords: the window's top left
local INSET, CELL_W, CELL_H = 12, 12, 14
local ORIGIN_X, ORIGIN_Y, WIDTH, HEIGHT = 160, 120, 320, 240

-- The game runs one program for its title and name entry and another for the game itself, so no code is the
-- same throughout. Three words of the tables it keeps in memory from power-on are.
if mem.u32(0x8009A000) ~= 0x0B2D0B6F or mem.u32(0x8009C000) ~= 0xF4D3F491 or mem.u32(0x80095000) ~= 0x040107FF then
    error("this script is for another build of the game", 0)
end

local source = reader.data("tbl")
if not source then
    error(reader.game_id .. ".tbl is missing: the game's character table", 0)
end
local glyphs = tbl.parse(source)

local last, since = nil, 0
local placed = nil -- the rows laid out

local function unplace()
    if placed then
        reader.layout("dialogue", nil)
    end
    placed = nil
end

--- Lays out the rows of `raw` (the text `said`) from the window's place, once for the same rows.
local function lay_out(window, raw, said)
    if placed == raw then
        return
    end
    unplace()
    local width, height = reader.picture()
    local x, y = mem.s16(window + X), mem.s16(window + Y)
    if width ~= WIDTH or height ~= HEIGHT or not x or not y then
        return
    end
    local rows = {}
    for row = 0, ROW_COUNT - 1 do
        local cells = {}
        for cell = 0, ROW_SIZE // 2 - 1 do
            local at = row * ROW_SIZE + 2 * cell
            cells[#cells + 1] = { text = tbl.decode(raw:sub(at + 1, at + 2), glyphs, 2),
                                  box = { ORIGIN_X + x + INSET + cell * CELL_W, ORIGIN_Y + y + INSET + row * CELL_H,
                                          CELL_W, CELL_H } }
        end
        while #cells > 0 and cells[#cells].text == "\u{3000}" do
            cells[#cells] = nil
        end
        rows[#rows + 1] = cells
    end
    while #rows > 0 and #rows[#rows] == 0 do
        rows[#rows] = nil
    end
    local boxes, x0, y0, x1, y1 = {}, nil, nil, nil, nil
    for n, cells in ipairs(rows) do
        for _, cell in ipairs(cells) do
            local b = cell.box
            for _, code in utf8.codes(cell.text) do
                boxes[#boxes + 1] = code ~= 10 and b
            end
            x0, y0 = math.min(x0 or b[1], b[1]), math.min(y0 or b[2], b[2])
            x1, y1 = math.max(x1 or b[1] + b[3], b[1] + b[3]), math.max(y1 or b[2] + b[4], b[2] + b[4])
        end
        if n < #rows then
            boxes[#boxes + 1] = false
        end
    end
    if not x0 or #boxes ~= utf8.len(said) or x0 < 0 or y0 < 0 or x1 > width or y1 > height then
        return
    end
    reader.layout("dialogue", { space = { width, height }, box = { x0, y0, x1 - x0, y1 - y0 }, glyphs = boxes })
    placed = raw
end

reader.on_state_loaded(function()
    reader.forget()
    unplace()
    last, since = nil, 0
end)

reader.on_frame(function()
    local window = mem.u32(WINDOW)
    local rows_at = window and window ~= 0 and mem.u8(window + OPEN) == 1 and mem.u32(window + TEXT)
    if not rows_at then
        reader.forget("line")
        unplace()
        last, since = nil, 0
        return
    end
    local raw = mem.read(rows_at, ROW_SIZE * ROW_COUNT)
    if raw ~= last then
        last, since = raw, 0
        unplace()
    else
        since = since + 1
    end
    if mem.u8(MARK) ~= WAITING and since < STILL then
        return
    end
    local rows = {}
    for row = 0, ROW_COUNT - 1 do
        rows[#rows + 1] = tbl.trim_end(tbl.decode(raw:sub(row * ROW_SIZE + 1, (row + 1) * ROW_SIZE), glyphs, 2))
    end
    while #rows > 0 and rows[#rows] == "" do
        rows[#rows] = nil
    end
    if #rows == 0 then
        return
    end
    local said = table.concat(rows, "\n")
    if reader.changed("line", raw) then
        reader.emit{ text = said, id = text.hash(raw), window = "dialogue" }
    end
    lay_out(window, raw, said)
end)
