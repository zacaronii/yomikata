-- reader: title メモリーズオフ セカンド (Memories Off 2nd)
-- reader: reads the message window's three rows, the speaker's name, and a choice's answers with its cursor
-- reader: version SLPS-03292 (disc 1) and SLPS-03293 (disc 2): the same program
-- reader: build 8ff227df40eccefd0a9e772f4930d693b89fc117
-- reader: no hooks

-- How the game keeps its text.
--
-- The window has three rows of Shift-JIS as the game wraps them, 44 bytes apart (ROWS); a full row has 22
-- characters and no ending zero. The speaker's name (NAME) is empty for narration. Rows and name are cleared
-- while the window is away, and a line is whole there as soon as it starts to type.
--
-- At a choice CHOOSING is nonzero. The answers are rows of their own (ANSWERS) that keep older answers, so
-- COUNT says how many are this choice's; CURSOR is the answer the cursor is on, -1 until a direction is pressed.
--
-- Movies write over all of this, and it stays dirty on the title screen: MODE is 1 only in the game itself.
--
-- Where it is drawn: the window is a record (WINDOW after the pointer at WINDOWS): +4 a byte, 1 while its text
-- is drawn (2 for a few frames as a page changes, when none is); +5 a byte, 0 for the window with a name plate;
-- +0x14 and +0x16 its corner, half words. The routine at 0x80028F08 draws a row's characters 26 apart from the
-- corner (x moved by twice the byte SHAKE, y by the byte after it), each a 24 by 12 sprite drawn twice, the
-- second 2 right and 1 down; a row is 14 below the last. Each character has a cell of 6 bytes in the record
-- (+0x26, 22 to a row, the name's row first): +2 counts down the frames until it appears, and the byte +5 is
-- its effect, 0 or 1 plain, the others drawn bigger or moving (then nothing is laid out). A box is the pen's
-- cell, 26 by 14, laid out for the whole page once the window draws text, as its characters still appear; a
-- space has none, and a page with a one-byte character isn't laid out (none was seen). The answers of a choice
-- are drawn elsewhere and aren't laid out.
--
-- Auto and skip weren't checked.

local MODE = 0x8009115C -- word: 1 in game (2 boot, 3 title, 4 movie)
local ROWS, ROW_SIZE, ROW_COUNT = 0x8010B5EE, 44, 3
local NAME = 0x8010B5C2
local CHOOSING, COUNT, CURSOR = 0x8010BC22, 0x8010BCA0, 0x8010BC23
local ANSWERS, MOST_ANSWERS = 0x8010BCAC, 10
local WINDOWS, WINDOW = 0x80091130, 0x11240 -- word: a pointer; the window's record is that far after it
local HIDDEN = 0x1144 -- byte after the pointer: nonzero while the player has hidden the window (nothing drawn)
local SHAKE = 0x800BFF51 -- signed bytes: x (counted twice), y
local STEP, ROW_STEP, CELL, CELLS = 26, 14, 6, 22
local WIDE_SPACE = "\x81\x40"

-- Three calls in the game's code.
if mem.u32(0x80024D20) ~= 0x0C006FE2 or mem.u32(0x80036470) ~= 0x0C010F1E or mem.u32(0x80044B50) ~= 0x0C0102C9 then
    error("this script is for another build of the game", 0)
end

--- Rows of text `ROW_SIZE` apart: each up to its zero or its end, without the empty ones at the end.
local function rows_at(address, count)
    local rows, raw = {}, {}
    for row = 0, count - 1 do
        raw[#raw + 1] = mem.cstr(address + row * ROW_SIZE, ROW_SIZE)
        rows[#rows + 1] = text.sjis(raw[#raw])
    end
    while #rows > 0 and rows[#rows] == "" do
        rows[#rows] = nil
    end
    return rows, table.concat(raw, "\n")
end

local placed = false

local function unplace()
    if placed then
        reader.layout("dialogue", nil)
        placed = false
    end
end

--- The characters of a row's Shift-JIS, two bytes each; nil when it has a one-byte character.
local function characters(row)
    local out, i = {}, 1
    while i <= #row do
        local lead = row:byte(i)
        if not (lead >= 0x81 and lead <= 0x9F or lead >= 0xE0 and lead <= 0xFC) or i == #row then
            return nil
        end
        out[#out + 1] = row:sub(i, i + 1)
        i = i + 2
    end
    return out
end

--- The window's record when its text is drawn plainly (+4 is 1, +5 is 0), else nil.
local function window()
    local base = mem.u32(WINDOWS)
    local at = base and base + WINDOW
    if at and mem.u8(base + HIDDEN) == 0 and mem.u8(at + 4) == 1 and mem.u8(at + 5) == 0 then
        return at
    end
end

--- Lays out `rows` (Shift-JIS, as said) on the grid of the window at `at`; nothing when a row has a one-byte
--- character or a character is drawn with an effect.
local function place(rows, at)
    local corner = mem.read(at + 0x14, 4) or ""
    if #corner < 4 then
        return
    end
    local x, y = string.unpack("<i2i2", corner)
    x, y = x + 2 * (mem.s8(SHAKE) or 0), y + (mem.s8(SHAKE + 1) or 0)
    local glyphs, widest = {}, 0
    for r, row in ipairs(rows) do
        local chars = characters(row)
        local cells = mem.read(at + 0x26 + r * CELLS * CELL, CELLS * CELL) or ""
        if not chars or #chars > CELLS or #cells < CELLS * CELL then
            return
        end
        for c = 1, CELLS do
            if cells:byte((c - 1) * CELL + 6) > 1 then
                return -- drawn bigger or moving
            end
        end
        if r > 1 then
            glyphs[#glyphs + 1] = false
        end
        for c, char in ipairs(chars) do
            for _ in utf8.codes(text.sjis(char)) do
                glyphs[#glyphs + 1] = char ~= WIDE_SPACE
                    and { x + STEP * (c - 1), y + ROW_STEP * (r - 1), STEP, ROW_STEP }
            end
        end
        widest = math.max(widest, #chars)
    end
    reader.layout("dialogue", { space = { 640, 240 }, glyphs = glyphs,
                                box = { x, y, STEP * widest, ROW_STEP * #rows } })
    placed = true
end

local shown = nil -- the page's rows, Shift-JIS
local settle = 0 -- frames the window has drawn text since the page changed: the picture trails by about 5

reader.on_state_loaded(function()
    reader.forget()
    unplace()
    shown = nil
    settle = 0
end)

reader.on_frame(function()
    if mem.u32(MODE) ~= 1 then
        reader.forget()
        reader.cursor(nil)
        unplace()
        shown = nil
        return
    end
    local rows, raw = rows_at(ROWS, ROW_COUNT)
    local name = mem.cstr(NAME, ROW_SIZE)
    if #rows == 0 then
        reader.forget("page")
        unplace()
        shown = nil
    elseif reader.changed("page", name .. "\n" .. raw) then
        reader.emit{ text = table.concat(rows, "\n"), speaker = text.sjis(name), id = text.hash(raw),
                     window = "dialogue" }
        local lines = {}
        for line in (raw .. "\n"):gmatch("(.-)\n") do
            lines[#lines + 1] = line
        end
        shown = { table.unpack(lines, 1, #rows) }
        unplace()
        settle = 0
    end
    local at = window()
    if not at then
        unplace()
        settle = 0
    elseif shown and not placed then
        settle = settle + 1
        if settle > 6 then
            place(shown, at)
        end
    end
    if (mem.u8(CHOOSING) or 0) == 0 then
        reader.forget("answers")
        reader.cursor(nil)
        return
    end
    local answers, answers_raw = rows_at(ANSWERS, MOST_ANSWERS)
    for i = (mem.u8(COUNT) or 0) + 1, #answers do
        answers[i] = nil
    end
    if #answers > 0 and reader.changed("answers", answers_raw) then
        reader.emit{ text = table.concat(answers, "\n"), channel = "choice", id = text.hash(answers_raw) }
    end
    reader.cursor(mem.s8(CURSOR) or -1)
end)
