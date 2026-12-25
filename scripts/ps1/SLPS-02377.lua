-- reader: title ベイグラントストーリー (Vagrant Story)
-- reader: reads each speech bubble's text once the game has typed it out
-- reader: version SLPS-02377
-- reader: build 9ad16bd401d589d613437d4ce27985b2e89ebaa6
-- reader: no hooks

-- How the game keeps what it shows.
--
-- A room's or a scene's strings are loaded whole, each ending in 0xE7. The game's own codes, a glyph's number in
-- its font (MENU/FONT14.BIN, a 4-bit texture 128 wide holding two 2-bit layers: glyph k in layer k%2, cell k//2,
-- nine to a row of 14x14 cells):
--   0x00-0xE4       the glyph of that number: digits, capitals, signs, a few kanji, the kana
--   0xEC b          glyph b - 1;  0xED-0xF3 b: a block each, glyph = a base for the prefix + b (the odd prefixes hold
--                   0xA4 codes, the even 256); 0xF4 b and 0xF6 b likewise (0xF6's base read off a kanji in play)
--   0xE8            a new row
--   0xEB, 0xE5, 0xE6  marks of no picture (a page's wait, and others)
--   0xF5, 0xF8, 0xFA, 0xFB, 0xFF and a byte: who speaks, where the bubble goes, waits (no picture)
-- The table beside this script says the character of each code (tables/ps1/SLPS-02377.tbl).
--
-- The speech bubbles are records 0x30 bytes apart from BUBBLES on: a word pointing at the bubble's string, a byte
-- 0x14 past it that is not zero while the bubble is up (9 or 11), and one 5 before it whose bit 0x40 is set once
-- the string has typed out. Found in snaps of the opening's first pages: two bubbles up at once, one typing.
--
-- A bubble's text is said once it has typed out and stood STAND frames.
--
-- Where it is drawn. The game draws a bubble's characters afresh each frame from its string, a 12 by 11 sprite each
-- (the font's cell) from a pen that starts at the bubble's text corner (x, y half words at ORIGIN in its record):
-- each character steps it 12 right (0x8F, a space, draws nothing), 0xE8 13 down and back to the corner's x. The
-- string's own codes move it: 0xFA b b right (b from 0xF0 on, 256 - b left), 0xFB b with b from 8 on b / 8 down,
-- 0xFB 04 sets each row from there in the middle of the bubble's COLUMNS (a byte: the pen goes in by
-- (COLUMNS - the row's width / 12, cut) * 6), 0xFB 06 and 05 a narrow step and back (a character then drawn
-- NARROW's bit for it to the left and stepping 11 less twice that), 0xF7 b a picture of its own width (WIDTHS + b,
-- b from 0x50) or 12. Read off the game's typing routine (0x800C7A78, characters drawn by 0x800C7888, a row's width
-- by 0x800C775C) and checked on the pictures: the boxes are the sprites the game drew. The pictures show the 224
-- lines drawn SCREEN_Y lines down (the display's screen rectangle). Not laid out: a string with 0xFD, 0xFE or 0xFF
-- (a number or a name put in, which the text hasn't got) or a second page after 0xE5; a picture not 320 by 240.
-- A layout is closed when its bubble's string or width (SIZE: it shrinks as the bubble closes) changes; not when
-- the typed-out bit drops for a frame, as it does now and then with the text still up.
--
-- Not covered: menus, the item and help texts, the opening film's credits, battle numbers.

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
local BUBBLES, STRIDE, COUNT = 0x800F65D0, 0x30, 4
local SHOWN_AT, DONE_AT, DONE = 0x14, -5, 0x40
local LOW, HIGH = 0x80000000, 0x80200000
local MOST = 0x200 -- bytes of a string read at most
local STAND = 6
local ORIGIN, COLUMNS = 0x08, 0x18 -- in a bubble's record: the text corner (x, y half words), the width in cells
local SIZE = 0x20                -- half word: the bubble's width, which changes as it opens and closes
local SCREEN_Y = 0x8005E18A      -- half word: the display's screen rectangle's y
local NARROW, WIDTHS = 0x800EC028, 0x800EBF84
local STEP, TALL, DOWN = 12, 11, 13
local WIDTH, HEIGHT = 320, 240

local TWO = { [0xEC] = true, [0xED] = true, [0xEE] = true, [0xEF] = true, [0xF0] = true, [0xF1] = true,
              [0xF2] = true, [0xF3] = true, [0xF4] = true, [0xF6] = true } -- a glyph's prefix
local CONTROL2 = { [0xF5] = true, [0xF7] = true, [0xF8] = true, [0xF9] = true, [0xFA] = true, [0xFB] = true,
                   [0xFC] = true, [0xFD] = true, [0xFE] = true, [0xFF] = true }

-- The build: two words of the program, which is in memory from power-on.
if mem.u32(0x80012000) ~= 0x27BD0018 or mem.u32(0x80018000) ~= 0xA4A0FF8E then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("SLPS-02377.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

local function character(code)
    return characters[code] or "\u{FFFD}"
end

--- A string's text, from its codes to its end.
local function decode(at)
    local raw = mem.read(at, MOST)
    if not raw then
        return nil
    end
    local out, i = {}, 1
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0xE7 then
            return table.concat(out), raw:sub(1, i)
        elseif b < 0xE5 then
            out[#out + 1] = character(raw:sub(i, i))
            i = i + 1
        elseif b == 0xE8 then
            out[#out + 1] = "\n"
            i = i + 1
        elseif TWO[b] then
            out[#out + 1] = character(raw:sub(i, i + 1))
            i = i + 2
        elseif CONTROL2[b] then
            i = i + 2
        else
            i = i + 1 -- 0xE5, 0xE6, 0xE9-0xEB: marks of no picture
        end
    end
    return nil
end

--- A row's width in cells from `i` in `raw`, as the game counts it to centre a row.
local function cells(raw, i)
    local w = 0
    while i <= #raw do
        local b, c = raw:byte(i), raw:byte(i + 1) or 0
        if b < 0xE5 then
            w, i = w + STEP, i + 1
        elseif b == 0xE5 or b == 0xE7 or b == 0xE8 then
            break
        elseif b >= 0xEC and b <= 0xF7 then
            w = w + ((b == 0xF7 and c >= 0x50) and (mem.u8(WIDTHS + c) or STEP) or STEP)
            i = i + 2
        elseif b == 0xFA then
            w, i = w + c, i + 2
        elseif b == 0xFE then
            w, i = w + (c >= 10 and c // 10 * STEP or 0), i + 2
        elseif b >= 0xF8 then
            i = i + 2
        else
            i = i + 1
        end
    end
    return w // STEP
end

--- Whether `s` is blank: white space, the full-width space (0x8F) among it.
local function blank(s)
    return s:gsub("\u{3000}", " "):match("^%s*$") ~= nil
end

--- `s` without blank characters at either end, the full-width space among them.
local function trim(s)
    local before
    repeat
        before = s
        s = s:gsub("^%s+", ""):gsub("%s+$", "")
        if s:sub(1, 3) == "\u{3000}" then
            s = s:sub(4)
        end
        if s:sub(-3) == "\u{3000}" then
            s = s:sub(1, -4)
        end
    until s == before
    return s
end

--- The pen's walk over `raw` (a string to its 0xE7) from the corner `x0`, `y0`: each character of the text with
--- its cell, or false where nothing is drawn; nil when the string puts in what the text hasn't got.
local function walk(raw, x0, y0, columns)
    local out, x, y, centred, narrow, i = {}, x0, y0, false, false, 1
    while i <= #raw do
        local b, c = raw:byte(i), raw:byte(i + 1) or 0
        if b == 0xE7 then
            return out
        elseif b < 0xE5 then
            local ch = character(raw:sub(i, i))
            if b == 0x8F then
                out[#out + 1] = { ch, false }
                x = x + STEP
            else
                local bit = narrow and ((mem.u8(NARROW + (b >> 3)) or 0) >> (b & 7)) & 1 or 0
                local step = narrow and 11 - 2 * bit or STEP
                out[#out + 1] = { ch, { x - bit, y, step, TALL } }
                x = x + step
            end
            i = i + 1
        elseif b == 0xE8 then
            out[#out + 1] = { "\n", false }
            y = y + DOWN
            x = x0 + (centred and (columns - cells(raw, i + 1)) * 6 or 0)
            i = i + 1
        elseif b == 0xE5 or b == 0xFD or b == 0xFE or b == 0xFF then
            return nil
        elseif TWO[b] then
            out[#out + 1] = { character(raw:sub(i, i + 1)), { x, y, STEP, TALL } }
            x, i = x + STEP, i + 2
        elseif b == 0xF5 then
            x, i = x + STEP, i + 2
        elseif b == 0xF7 then
            x, i = x + (c >= 0x50 and (mem.u8(WIDTHS + c) or STEP) or STEP), i + 2
        elseif b == 0xFA then
            x, i = x + (c >= 0xF0 and c - 0x100 or c), i + 2
        elseif b == 0xFB then
            if c >= 8 then
                y = y + (c >> 3)
            elseif c == 4 then
                centred = not centred
                if centred then
                    x = x0 + (columns - cells(raw, i + 2)) * 6
                end
            elseif c == 6 or c == 5 then
                narrow = c == 6
            end
            i = i + 2
        elseif CONTROL2[b] then
            i = i + 2
        else
            i = i + 1
        end
    end
    return nil
end

local placed = {}

local function unplace(k)
    if placed[k] then
        reader.layout("bubble" .. k, nil)
        placed[k] = nil
    end
end

--- Lays out bubble `k` (its record at `slot`, its string `raw`) for `shown`, the text said; nothing when the walk
--- doesn't give that text.
local function place(k, slot, raw, shown)
    local width, height = reader.picture()
    local x0, y0 = mem.s16(slot + ORIGIN), mem.s16(slot + ORIGIN + 2)
    local columns, down = mem.u8(slot + COLUMNS), mem.s16(SCREEN_Y)
    local units = (width == WIDTH and height == HEIGHT and x0 and y0 and columns and down)
        and walk(raw, x0, y0 + down, columns)
    if not units then
        unplace(k)
        return
    end
    local first, last = 1, #units
    while first <= last and blank(units[first][1]) do
        first = first + 1
    end
    while last >= first and blank(units[last][1]) do
        last = last - 1
    end
    local parts, glyphs, box = {}, {}, nil
    for n = first, last do
        local ch, cell = units[n][1], units[n][2]
        parts[#parts + 1] = ch
        for _ in utf8.codes(ch) do
            glyphs[#glyphs + 1] = cell
        end
        if cell then
            box = box or { cell[1], cell[2], cell[1] + cell[3], cell[2] + cell[4] }
            box[1], box[2] = math.min(box[1], cell[1]), math.min(box[2], cell[2])
            box[3], box[4] = math.max(box[3], cell[1] + cell[3]), math.max(box[4], cell[2] + cell[4])
        end
    end
    if table.concat(parts) ~= shown or not box then
        unplace(k)
        return
    end
    reader.layout("bubble" .. k, { space = { WIDTH, HEIGHT }, glyphs = glyphs,
                                   box = { box[1], box[2], box[3] - box[1], box[4] - box[2] } })
    placed[k] = string.format("%08X:%d", mem.u32(slot) or 0, mem.u16(slot + SIZE) or 0)
end

local said, before, stood = {}, {}, {}

reader.on_state_loaded(function()
    reader.forget()
    for k = 0, COUNT - 1 do
        unplace(k)
    end
    said, before, stood = {}, {}, {}
end)

reader.on_frame(function()
    for k = 0, COUNT - 1 do
        local slot = BUBBLES + STRIDE * k
        local at = mem.u32(slot)
        local up = (mem.u8(slot + SHOWN_AT) or 0) ~= 0 and (mem.u8(slot + DONE_AT) or 0) & DONE ~= 0
        local page, raw
        if up and at and at >= LOW and at < HIGH then
            page, raw = decode(at)
        end
        if placed[k] and ((mem.u8(slot + SHOWN_AT) or 0) == 0
                          or placed[k] ~= string.format("%08X:%d", at or 0, mem.u16(slot + SIZE) or 0)) then
            unplace(k) -- the bubble has gone, shows another string, or is closing
        end
        if not page then
            before[k], stood[k] = nil, 0
        else
            local key = string.format("%08X:", at) .. raw
            stood[k] = key == before[k] and (stood[k] or 0) + 1 or 0
            before[k] = key
            if stood[k] >= STAND and said[k] ~= key then
                said[k] = key
                local shown = trim(page)
                if shown ~= "" then
                    reader.emit{ text = shown, channel = "dialogue", id = text.hash(key), window = "bubble" .. k }
                    place(k, slot, raw, shown)
                end
            end
        end
    end
end)
