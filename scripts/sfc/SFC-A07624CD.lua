-- reader: title ライブ・ア・ライブ (Live A Live)
-- reader: reads a message window's text as the game draws it, a text for each wait
-- reader: version SFC-A07624CD
-- reader: build a07624cd
-- reader: no hooks

-- How the game keeps what it shows.
--
-- No message is ever in work RAM. The story's script is in the cartridge, and the game draws a message a
-- character a frame straight from it: AT is where in the script it has got to (16 bits; BANK says which bank
-- of the cartridge), and PEN and PEN_LINE where it draws next. So what a window gained is the script's bytes
-- that AT has passed, and it is said when AT stands: the game is waiting for a button.
--
-- The codes are the game's own, a byte each but for kanji:
--   0xB1 on      hiragana: あ to わ, ん, the small ones, the voiced (が to ど, ぱ to ぽ, ば to ぼ); を is 0xB0
--   0x61-0xAF    katakana, the same less 0x50
--   0x1D-0x1F    begin a kanji of two bytes: the table beside this script (the font has its 768 kanji there)
--   0x30-0x39, 0x41-0x5A  digits and capitals, as ASCII has them
--   0x01         a new row; 0x20 a space; 0x00 and 0x02 wait for a button; 0x05 comes before a question's
--                answers (they are given as rows of the text, not as a choice)
--   others below 0x61: signs, and a sign with a wait after it, by the table (0x5B opens a speech, 0x0F is a
--   full stop and a wait); 0x14 and 0x19 stand for a name the chapter gives them
--
-- Some codes draw a word kept outside the script, in work RAM: a name the player gave (0x1A), or who speaks
-- with the 「 after it (0x10). AT then points into the word as it is drawn, and comes back to the script just
-- after the code. A code the table hasn't got is said as the word it drew.
--
-- This script reads the cartridge, at the addresses the game itself uses for it (0xC00000 on). A host that
-- gives a script work RAM only can't run it: it says so, and reads nothing.
--
-- The build: the cartridge's own header (its title's start, and its checksum with its complement), where a host
-- gives the cartridge. Where it doesn't, a table in work RAM, which isn't the same in every chapter.
--
-- Where the text is drawn. The game draws the window's text as a picture into tiles, kept whole in work RAM
-- (CANVAS: 24 by 6 tiles of 2 bits a pixel, the ink colour 3) and sent to video memory as they are; the map of the
-- layer the window is on is kept beside it (MAP). Each character goes in a cell of a fixed grid, WIDE across and
-- LINE down, where the pen stands (PEN is its column after the character, PEN_LINE its line). The window is
-- where the map shows the picture's tiles, at the top of the screen or the bottom as who speaks is above or
-- below, while SHOWN isn't 0. A message's boxes are the cells its characters were drawn in, laid out when it is
-- said, if the picture's ink is in those cells and no other; else it has none. Checked in play on windows at the
-- top and the bottom, a page of two lines, and words drawn from work RAM.
--
-- Not covered: who speaks (the window's shape and tail show it, no name); menus, fights, the chapter select.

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
local AT = 0x7E01C6 -- u16: where in the script the game has got to
local BANK = 0x7E01C3 -- u8: the bank of the cartridge the script is in
local SHOWN = 0x7E01C1 -- u8: not 0 while a message window is up
local PEN = 0x7E01D0 -- u8: the column of the window the pen goes to next
local PEN_LINE = 0x7E01D1 -- u8: the line of the window the pen is on
local STILL = 4 -- ticks AT stands before what was gathered is said
local MOST = 512 -- bytes of script in one text
local WAITS = { [0x00] = true, [0x02] = true } -- codes that wait for a button and show nothing
local WORDS = 0x7E0000 -- the bank of work RAM a word kept outside the script is drawn from
local CANVAS = 0x7EC800 -- the window's picture: ACROSS by DOWN tiles, 16 bytes a tile
local MAP = 0x7EC000 -- the window's layer: 32 by 32 tiles, 2 bytes each
local ACROSS, DOWN = 24, 6
local FIRST = 0x100 -- the tile the picture begins with
local COLUMN = 4 -- the map's column the picture begins in
local WIDE, LINE = 12, 16 -- the pen's cell, across and down
local LINES = 3 -- lines a window holds

local title, sums = mem.read(0xC0FFC0, 8), mem.read(0xC0FFDC, 4)
local other = mem.read(0x7F7618, 16) ~= "\x11\x01\x29\x01\x2F\x01\x35\x01\x3B\x01\x50\x01\x62\x01\x77\x01"
if title and #title == 8 then
    other = title ~= "LIVE A L" or sums ~= "\x27\x5C\xD8\xA3"
end
if other then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("SFC-A07624CD.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

local HIRAGANA = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわん"
    .. "ゃゅょっぁぃぅぇぉ" .. "がぎぐげござじずぜぞだぢづでど" .. "ぱぴぷぺぽ" .. "ばびぶべぼ"

--- A hiragana (0xB1 on) or a katakana (the same less 0x50) by its code, or nil.
local function kana(code)
    local katakana = code < 0xB1
    local at = code - (katakana and 0x61 or 0xB1)
    local from = at >= 0 and utf8.offset(HIRAGANA, at + 1)
    local to = from and utf8.offset(HIRAGANA, at + 2)
    if not to then
        return nil
    end
    local ch = HIRAGANA:sub(from, to - 1)
    return katakana and utf8.char(utf8.codepoint(ch) + 0x60) or ch
end

local UNKNOWN = "\u{FFFD}"

local function lead(b)
    return b >= 0x1D and b <= 0x1F
end

--- A stretch of the script as its codes' texts, each with where it ends. A code the table has is what the table
--- says (it may be nothing: a wait); 0x1D to 0x1F begin a kanji of two bytes; letters and digits are as ASCII has
--- them; the rest are kana, or the word a code drew from outside the script (`words`, by where the code ends).
local function pieces_of(bytes, from, words)
    local out, i = {}, 1
    while i <= #bytes do
        local b = bytes:byte(i)
        local one = bytes:sub(i, i)
        local size, text = 1, nil
        if lead(b) and i < #bytes then
            size = 2
            text = characters[bytes:sub(i, i + 1)] or UNKNOWN
        elseif characters[one] then
            text = characters[one]
        elseif WAITS[b] then
            text = ""
        elseif b == 0x01 or b == 0x05 then
            text = "\n"
        elseif b == 0x20 then
            text = "\u{3000}"
        elseif (b >= 0x30 and b <= 0x39) or (b >= 0x41 and b <= 0x5A) then
            text = utf8.char(0xFF00 + b - 0x20)
        else
            local word = words and words[from + i]
            text = (b >= 0x61 and kana(b)) or nil
            if not text and word then
                local parts = {}
                for _, piece in ipairs(pieces_of(word, 0)) do
                    parts[#parts + 1] = piece.text
                end
                text = table.concat(parts)
            end
            text = text or UNKNOWN
        end
        out[#out + 1] = { text = text, at = from + i - 1 + size }
        i = i + size
    end
    return out
end

--- The text of a stretch of the script as it shows, with the pen's cell for each of its code points (`steps`, the
--- cells in the order the pen stepped through them: nil, or too few or too many, and there are none). The spaces
--- a window's rows begin with are its margin, and those at a text's end are nothing.
local function shown_of(pieces, steps)
    local items, k = {}, 0
    for _, piece in ipairs(pieces) do
        for _, point in utf8.codes(piece.text) do
            local ch = utf8.char(point)
            if ch == "\n" then
                items[#items + 1] = { ch = ch }
            else
                k = k + 1
                items[#items + 1] = { ch = ch, cell = steps and steps[k] }
            end
        end
    end
    local cells = steps ~= nil and k == #steps
    local kept, row_start = {}, true
    for _, item in ipairs(items) do
        if item.ch == "\n" then
            kept[#kept + 1] = item
            row_start = true
        elseif not (row_start and item.ch == "\u{3000}") then
            kept[#kept + 1] = item
            row_start = false
        end
    end
    while #kept > 0 and (kept[#kept].ch == "\u{3000}" or kept[#kept].ch == "\n") do
        kept[#kept] = nil
    end
    local text = {}
    for _, item in ipairs(kept) do
        text[#text + 1] = item.ch
    end
    return table.concat(text), cells and kept or nil
end

--- Whether the canvas has ink at x, y.
local function ink(canvas, x, y)
    local o = ((y // 8) * ACROSS + x // 8) * 16 + (y % 8) * 2 + 1
    local bit = 0x80 >> (x % 8)
    return canvas:byte(o) & bit ~= 0 and canvas:byte(o + 1) & bit ~= 0
end

--- The cells of a shown text as boxes on the canvas, or nil where the canvas's ink isn't in its characters' cells
--- and only there (a space has none).
local function cells_of(kept, canvas)
    if not canvas or #canvas < ACROSS * DOWN * 16 then
        return nil
    end
    local inked = {}
    for y = 0, DOWN * 8 - 1 do
        for x = 0, ACROSS * 8 - 1 do
            if ink(canvas, x, y) then
                inked[(y // LINE) * 64 + x // WIDE] = true
            end
        end
    end
    local glyphs, used = {}, {}
    for j, item in ipairs(kept) do
        if item.ch == "\n" then
            glyphs[j] = false
        else
            local col, line = item.cell[1], item.cell[2]
            local key = line * 64 + col
            if line >= LINES or col * WIDE >= ACROSS * 8 or used[key] then
                return nil
            end
            used[key] = true
            if (item.ch ~= "\u{3000}") ~= (inked[key] == true) then
                return nil
            end
            glyphs[j] = { col * WIDE, line * LINE, WIDE, LINE }
        end
    end
    for key in pairs(inked) do
        if not used[key] then
            return nil
        end
    end
    return glyphs
end

--- The map's row the window's picture begins on, where it shows: else nil.
local function window_row()
    local shown = mem.u8(SHOWN)
    local map = mem.read(MAP, 32 * 32 * 2)
    if not shown or shown == 0 or not map or #map < 32 * 32 * 2 then
        return nil
    end
    for row = 0, 32 - DOWN do
        local ok = true
        for r = 0, DOWN - 1 do
            for c = 0, ACROSS - 1 do
                local tile = string.unpack("<I2", map, 2 * ((row + r) * 32 + COLUMN + c) + 1) & 0x3FF
                if tile ~= FIRST + r * ACROSS + c then
                    ok = false
                    break
                end
            end
            if not ok then
                break
            end
        end
        if ok then
            return row
        end
    end
end

local from, before, stood, sp = nil, nil, 0, nil -- where the text being gathered began; AT a tick ago; the script
local pen, pen_line                               -- the pen a tick ago
local steps, words = {}, {}                       -- since `from`: the cells the pen stepped through, the words drawn
local word, word_at                               -- the word being drawn outside the script, and where in it
local standing, stood_with, placed, last_row      -- the said text's cells, its picture, where laid out, the window

reader.on_state_loaded(function()
    reader.forget()
    from, before, stood, sp, pen, pen_line = nil, nil, 0, nil, nil, nil
    steps, words, word, word_at = {}, {}, nil, nil
    standing, stood_with, placed, last_row = nil, nil, nil, nil
end)

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

--- A character of a word in work RAM, by where it ends (two bytes where a kanji begins before it) or, with
--- `starts`, where it begins.
local function word_char(at, starts)
    local two = mem.read(WORDS + (starts and at or at - 2), 2) or ""
    if #two == 2 and lead(two:byte(1)) then
        return two
    end
    return mem.read(WORDS + (starts and at or at - 1), 1) or ""
end

reader.on_frame(function()
    local at, bank, column, line = mem.u16(AT), mem.u8(BANK), mem.u8(PEN), mem.u8(PEN_LINE)
    if not at or not bank or bank < 0xC0 then
        return
    end
    local row = window_row()
    local canvas = mem.read(CANVAS, ACROSS * DOWN * 16)
    if placed and (row ~= placed or canvas ~= stood_with) then
        unplace() -- the window moved, closed, or shows another picture
    end
    if before == nil then
        before, sp, pen, pen_line, last_row = at, at, column, line, row
        return
    end
    -- The cells the pen stepped through since a tick ago: along its line, or from a new line's start.
    local moved, fresh = column ~= pen or line ~= pen_line, {}
    if moved and column and line then
        local start = (line == pen_line and column > pen) and pen or (line == (pen_line or 0) + 1 and 0) or nil
        for c = start or column, column - 1 do
            fresh[#fresh + 1] = { c, line }
            steps[#steps + 1] = { c, line }
        end
    end
    pen, pen_line = column, line
    if at == before then
        stood = stood + 1
        if stood == STILL then
            if from and at > from and at - from <= MOST then
                local bytes = mem.read(bank * 0x10000 + from, at - from)
                if #bytes == 0 then
                    reader.warn("this host gives a script no cartridge to read: nothing can be read of this game")
                    from = nil
                    return
                end
                local shown, kept = shown_of(pieces_of(bytes, from, words), steps)
                if shown:find("[^%s\u{3000}]") then
                    unplace()
                    reader.emit{ text = shown, channel = "dialogue", id = text.hash(bank .. ":" .. from .. bytes),
                                 meta = { bank = bank, at = from }, window = "message" }
                    standing = kept and cells_of(kept, canvas)
                    stood_with = canvas
                end
            end
            from, steps, words, word = nil, {}, {}, nil
        end
    else
        -- AT moved: forward by a little while characters are drawn, the text goes on (or begins); into a word
        -- kept outside the script while the pen steps, the word is gathered, and AT comes back just after the
        -- code that drew it. Anywhere else (a jump in the script), what was gathered is let go.
        if word then
            if at > sp and at - sp <= 4 then
                if moved then
                    word = word .. word_char(word_at, true) -- its last character, drawn as AT came back
                end
                words[at] = word
                word, sp = nil, at
            else
                word = word .. (mem.read(WORDS + word_at, at - word_at) or "")
                word_at = at
            end
        elseif at > sp and at - sp <= 8 then
            if not from and moved then
                from, steps, words = sp, fresh, {}
            end
            sp = at
        elseif moved and at < 0x2000 then
            word, word_at = word_char(at), at
            if not from then
                from, steps, words = sp, fresh, {}
            end
        else
            from, steps, words, sp = nil, {}, {}, at
        end
        if from then
            standing = nil
        end
    end
    before, stood = at, at == before and stood or 0
    -- A said text whose picture shows, and stood a tick where it shows, is laid out there.
    if not placed and standing and row and row == last_row and canvas == stood_with then
        local glyphs = {}
        for j, box in ipairs(standing) do
            glyphs[j] = box and { 8 * COLUMN + box[1], 8 * row + box[2], box[3], box[4] }
        end
        reader.layout("message", { space = { 256, 224 }, box = { 8 * COLUMN, 8 * row, 8 * ACROSS, 8 * DOWN },
                                   glyphs = glyphs })
        placed = row
    end
    last_row = row
end)
