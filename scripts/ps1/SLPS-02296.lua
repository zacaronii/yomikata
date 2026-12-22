-- reader: title メモリーズオフ (Memories Off)
-- reader: reads the message window's three rows and the speaker's name, once the page has typed out; where it's drawn
-- reader: version SLPS-02296
-- reader: build e1db7cdd3b84deab40fe330d4d98451f52faf589
-- reader: no hooks
-- layout-check: bleed 1

-- How the game keeps its text.
--
-- The window has three rows of Shift-JIS, 57 bytes apart (ROWS). They are written over in place and not ended:
-- LENGTHS holds, a byte a row, how many characters of each count. A page is whole there as soon as it starts
-- to type. A row that wraps ends in the game's padding of wide spaces, dropped here. SHOWN is nonzero while
-- the window is up.
--
-- The speaker's name is a string of its own (NAME) that keeps the last speaker through narration; NAMED is
-- nonzero while the name plate is up.
--
-- TYPED counts the cells typed so far, 23 a row: once a page is whole on screen it stands at 23 for each row the
-- page has (found in snaps of pages typed and just begun). A page is said then; before, it was said as soon as
-- it began, and a picture taken soon after showed it half typed.
--
-- Where it is drawn: the routine at 0x80029F5C draws row r's character c as a 16 by 16 sprite at x 16 + 19c,
-- y 160 + 17r, those numbers in its code (the window doesn't move, so no record holds a corner). It draws as many
-- of a row's cells as LENGTHS says, the padding of wide spaces too; a box is the pen's cell, 19 by 17, and a
-- space has none. The glyphs' outline and shadow run a pixel or two past the cell (the bleed line above). A
-- page with a one-byte character isn't laid out (none was seen). Rows from CHOICE_ROWS on are drawn elsewhere
-- when a choice is up: then nothing is laid out.
--
-- Choices weren't reached.

local ROWS, ROW_SIZE, ROW_COUNT = 0x800F6018, 57, 3
local LENGTHS = 0x800F7220 -- a byte for each row: its characters
local SHOWN = 0x80074BA2   -- byte: the window is up
local NAME, NAMED = 0x800F3750, 0x8007253D
local WIDE_SPACE = "\x81\x40" -- Shift-JIS
local TYPED, CELLS = 0x80074C64, 23 -- half word: cells typed so far; cells a row
local LEFT, TOP, STEP, ROW_STEP = 16, 160, 19, 17
local CHOICE_ROWS = 0x80074E4A -- byte: rows before a choice's answers, 0 with none

-- Three calls in the game's code.
if mem.u32(0x800244F4) ~= 0x0C006A04 or mem.u32(0x8003B314) ~= 0x0C00FEB1 or mem.u32(0x8004AC04) ~= 0x0C012CB3 then
    error("this script is for another build of the game", 0)
end

--- The first `count` characters of a row's bytes; one cut off by the row's end is left out.
local function cut(row, count)
    local i = 1
    while count > 0 and i <= #row do
        local byte = row:byte(i)
        local size = ((byte >= 0x81 and byte <= 0x9F) or (byte >= 0xE0 and byte <= 0xFC)) and 2 or 1
        if i + size - 1 > #row then
            break
        end
        i, count = i + size, count - 1
    end
    return row:sub(1, i - 1)
end

--- The characters of a row's bytes, one or two bytes each.
local function characters(row)
    local out, i = {}, 1
    while i <= #row do
        local byte = row:byte(i)
        local size = ((byte >= 0x81 and byte <= 0x9F) or (byte >= 0xE0 and byte <= 0xFC)) and 2 or 1
        out[#out + 1] = row:sub(i, i + size - 1)
        i = i + size
    end
    return out
end

local placed = false

local function unplace()
    if placed then
        reader.layout("dialogue", nil)
        placed = false
    end
end

--- Lays out `rows` (each the said row's Shift-JIS, padding dropped) on the window's grid.
local function place(rows)
    if (mem.u8(CHOICE_ROWS) or 0) ~= 0 then
        unplace()
        return
    end
    local glyphs, widest = {}, 0
    for r, row in ipairs(rows) do
        if r > 1 then
            glyphs[#glyphs + 1] = false
        end
        local chars = characters(row)
        for c, char in ipairs(chars) do
            if #char == 1 then
                unplace() -- how a one-byte character is drawn wasn't seen
                return
            end
            for _ in utf8.codes(text.sjis(char)) do
                glyphs[#glyphs + 1] = char ~= WIDE_SPACE
                    and { LEFT + STEP * (c - 1), TOP + ROW_STEP * (r - 1), STEP, ROW_STEP }
            end
        end
        widest = math.max(widest, #chars)
    end
    reader.layout("dialogue", { space = { 512, 240 }, glyphs = glyphs,
                                box = { LEFT, TOP, STEP * widest, ROW_STEP * #rows } })
    placed = true
end

--- A row's bytes without the padding of wide spaces at its end.
local function without_padding(row)
    local chars = characters(row)
    while chars[#chars] == WIDE_SPACE do
        chars[#chars] = nil
    end
    return table.concat(chars)
end

reader.on_state_loaded(function()
    reader.forget()
    unplace()
end)

reader.on_frame(function()
    if (mem.u8(SHOWN) or 0) == 0 then
        reader.forget("page")
        unplace()
        return
    end
    local used = 0
    for row = 0, ROW_COUNT - 1 do
        if (mem.u8(LENGTHS + row) or 0) > 0 then
            used = row + 1
        end
    end
    if used == 0 or (mem.u16(TYPED) or 0) < CELLS * used then
        unplace() -- still typing: the next page's characters are being drawn
        return
    end
    local rows, raw = {}, {}
    for row = 0, ROW_COUNT - 1 do
        local bytes = cut(mem.read(ROWS + row * ROW_SIZE, ROW_SIZE), mem.u8(LENGTHS + row) or 0)
        raw[#raw + 1] = bytes
        rows[#rows + 1] = without_padding(bytes)
    end
    while #rows > 0 and rows[#rows] == "" do
        rows[#rows] = nil
    end
    local said = {}
    for i, row in ipairs(rows) do
        said[i] = text.sjis(row)
    end
    local page = table.concat(said, "\n")
    local name = (mem.u8(NAMED) or 0) ~= 0 and text.sjis(mem.cstr(NAME, 16)) or ""
    if page ~= "" and reader.changed("page", name .. "\n" .. table.concat(raw, "\n")) then
        reader.emit{ text = page, speaker = name, id = text.hash(table.concat(raw, "\n")), window = "dialogue" }
        place(rows)
    end
end)
