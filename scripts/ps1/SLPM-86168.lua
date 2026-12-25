-- reader: title 幻想水滸伝II (Gensou Suikoden II)
-- reader: reads the dialogue window's four rows and the speaker's name; a question's answers with their cursor
-- reader: version SLPM-86168
-- reader: build 9a8d96efa3ccbfe51510274f33bca6e5a2bc4997
-- reader: no hooks

-- How the game keeps its text.
--
-- WINDOW points at the dialogue window, or is 0 without one (and holds something that is no address on the
-- title screen); the window's own address moves. In the window: the word at +0x64 points at its text, four
-- rows of twenty-three 16-bit cells, each a glyph's place in the game's font (the table beside this script),
-- filled in as the line is typed; the word at +0x80 points at the speaker's name, cells up to a zero one.
-- The byte at +0x21 is 0 while typing, 8 in a timed pause, 1 waiting for a press inside a speech, 2 at its
-- last page.
--
-- A question's answers are typed into the same rows: the byte at +0x0C is nonzero then, and the byte at +0x9F
-- is the row the cursor is on. They are emitted as a choice, not as a line.
--
-- A line is emitted when it is whole: when the window waits for a press, or when the rows have stood still
-- for half a second.
--
-- Where it shows. The window's rows start at the halfwords at +0x54 and +0x56 (X and Y), a cell being the bytes
-- at +0x11 wide and +0x12 high (12 and 14): row r's cell c is drawn at X + c * width, Y + r * height (the game's
-- code at 0x8008A304). They are the GPU's coordinates, which it offsets by the middle of the screen (ORIGIN: 160,
-- 120) to draw. A character's box is its cell, but on a question the answer under the cursor is drawn a pixel
-- higher (measured on both rows), and its boxes with it: its sprites stand at the cell + 1, not + 2 (GPU packets,
-- y 49 against 64). Such a box takes in the highlight bar's top pixel, so layout-check finds it "differs" on a
-- question screen, by design. The picture is 320 by 240; another size gets no layout.
-- Laid out with the line (or the answers) it boxes, again when the cursor moves; closed when the rows change or
-- the window goes, and when the window takes a press: the byte at +0x01 then counts down from 13 as the window
-- closes, the text leaving the picture at 11, or (going on to more of the speech) the bits that say it waits
-- clear with the rows still up.
--
-- Notices in their own window aren't read. Towns, shops, battles, the war and duel screens weren't reached.
-- Window frame pieces, cursor marks and item icons aren't in the table and read as U+FFFD.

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

local WINDOW = 0x8002590C -- word: the dialogue window
local TEXT, NAME, STATE, CHOOSING, CURSOR = 0x64, 0x80, 0x21, 0x0C, 0x9F
local WAITING = 3         -- the bits of STATE that say the window waits for a press
local CLOSING, GONE = 0x01, 11 -- byte: counts down as the window closes; the text is gone from the picture at 11
local ROW_SIZE, ROW_COUNT = 46, 4
local RAM, RAM_END = 0x80000000, 0x80200000
local STILL = 30          -- frames
local X, Y, CELL_W, CELL_H = 0x54, 0x56, 0x11, 0x12
local ORIGIN_X, ORIGIN_Y, WIDTH, HEIGHT = 160, 120, 320, 240
local CELLS = 23

-- Three calls in the game's code.
if mem.u32(0x8007F764) ~= 0x0C023835 or mem.u32(0x8008FE00) ~= 0x0C024047 or mem.u32(0x800BBE5C) ~= 0x0C01D278 then
    error("this script is for another build of the game", 0)
end

local source = reader.data("tbl")
if not source then
    error(reader.game_id .. ".tbl is missing: the game's character table", 0)
end
local glyphs = tbl.parse(source)

local function pointer(address)
    local value = mem.u32(address)
    if value and value >= RAM and value < RAM_END then
        return value
    end
end

local last, since = nil, 0
local placed = nil -- the rows laid out
local waited, shut = nil, nil -- the rows seen waiting for a press, and the rows whose press was taken

local function unplace()
    if placed then
        reader.layout("dialogue", nil)
    end
    placed = nil
end

local function nothing()
    reader.forget()
    reader.cursor(nil)
    unplace()
    last, since = nil, 0
    waited, shut = nil, nil
end

--- Each row's text, decoded a cell at a time, with each code point's box (its cell); rows trimmed of the wide
--- spaces they end with, and no empty rows at the end. The row `raised` (a question's cursor) stands a pixel higher.
local function rows_of(raw, window, raised)
    local x, y = mem.s16(window + X), mem.s16(window + Y)
    local w, h = mem.u8(window + CELL_W), mem.u8(window + CELL_H)
    local rows = {}
    for row = 0, ROW_COUNT - 1 do
        local cells = {}
        for cell = 0, CELLS - 1 do
            local at = row * ROW_SIZE + 2 * cell
            local character = tbl.decode(raw:sub(at + 1, at + 2), glyphs, 2)
            local lift = row == raised and 1 or 0
            local box = x and y and w and h and { ORIGIN_X + x + cell * w, ORIGIN_Y + y + row * h - lift, w, h }
                or false
            cells[#cells + 1] = { text = character, box = box }
        end
        while #cells > 0 and cells[#cells].text == "\u{3000}" do
            cells[#cells] = nil
        end
        rows[#rows + 1] = cells
    end
    while #rows > 0 and #rows[#rows] == 0 do
        rows[#rows] = nil
    end
    return rows
end

--- Lays the rows out (once for the same rows and cursor).
local function lay_out(rows, raw, key)
    local width, height = reader.picture()
    if width ~= WIDTH or height ~= HEIGHT or shut == raw then
        unplace()
        return
    end
    if placed == key then
        return
    end
    unplace()
    local boxes, x0, y0, x1, y1 = {}, nil, nil, nil, nil
    for n, cells in ipairs(rows) do
        for _, cell in ipairs(cells) do
            for _ in utf8.codes(cell.text) do
                boxes[#boxes + 1] = cell.box
            end
            local b = cell.box
            if b then
                x0, y0 = math.min(x0 or b[1], b[1]), math.min(y0 or b[2], b[2])
                x1, y1 = math.max(x1 or b[1] + b[3], b[1] + b[3]), math.max(y1 or b[2] + b[4], b[2] + b[4])
            end
        end
        if n < #rows then
            boxes[#boxes + 1] = false
        end
    end
    if not x0 or x0 < 0 or y0 < 0 or x1 > width or y1 > height then
        return
    end
    reader.layout("dialogue", { space = { width, height }, box = { x0, y0, x1 - x0, y1 - y0 }, glyphs = boxes })
    placed = key
end

reader.on_state_loaded(nothing)

reader.on_frame(function()
    local window = pointer(WINDOW)
    local rows_at = window and pointer(window + TEXT)
    if not rows_at then
        nothing()
        return
    end
    local raw = mem.read(rows_at, ROW_SIZE * ROW_COUNT)
    if raw ~= last then
        last, since = raw, 0
        waited, shut = nil, nil
        unplace()
    else
        since = since + 1
    end
    local waiting = (mem.u8(window + STATE) or 0) & WAITING ~= 0
    local closing = mem.u8(window + CLOSING) or 0
    if waiting then
        waited = raw
    elseif waited == raw then
        shut = raw
    end
    if closing > 0 and closing <= GONE then
        shut = raw
    end
    local choosing = (mem.u8(window + CHOOSING) or 0) ~= 0
    if not choosing then
        reader.cursor(nil)
    end
    if not waiting and not choosing and since < STILL then
        return
    end
    local cursor = choosing and (mem.u8(window + CURSOR) or -1) or nil
    local rows = rows_of(raw, window, cursor)
    if #rows == 0 then
        return
    end
    local texts = {}
    for _, cells in ipairs(rows) do
        local parts = {}
        for _, cell in ipairs(cells) do
            parts[#parts + 1] = cell.text
        end
        texts[#texts + 1] = table.concat(parts)
    end
    if choosing then
        if reader.changed("answers", raw) then
            reader.emit{ text = table.concat(texts, "\n"), channel = "choice", id = text.hash(raw),
                         window = "dialogue" }
        end
        reader.cursor(cursor)
        lay_out(rows, raw, raw .. "\0" .. cursor)
        return
    end
    local name_at = pointer(window + NAME)
    local name = name_at and tbl.trim_end(tbl.decode(mem.wstr(name_at, 44), glyphs, 2)) or ""
    if reader.changed("line", name .. "\n" .. raw) then
        reader.emit{ text = table.concat(texts, "\n"), speaker = name, id = text.hash(raw), window = "dialogue" }
    end
    lay_out(rows, raw, raw)
end)
