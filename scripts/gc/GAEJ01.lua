-- reader: title どうぶつの森e+ (Doubutsu no Mori e+)
-- reader: reads a speech bubble's page once the game has typed it whole; where it's drawn
-- reader: version GAEJ01
-- reader: build GAEJ01-01
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game's code is a module loaded after the program starts (foresta.rel), and its variables come with it, at
-- the same places on each start of this build. A message is copied whole from the disc's file of messages
-- (forest_msg.arc, msg.bin) into mMsg_data (DATA): a word 1 while it holds one, the message's number and its
-- length in bytes, then its text 0x20 bytes on. The talk's state is mMsg_window (WINDOW), whose word at +0x0C
-- points at DATA, and whose halfwords at +0xAF2 and +0xAC2 are where the page on screen begins and the last
-- character typed so far, counted from the text. Found in snaps of the opening's pages, typed and typing.
--
-- A character is a byte: the table beside this script says which (the game's own codes). Other bytes:
--   0xCD        a new row
--   0x7F 0x50 r g b n  where the game has put a name in (the player's): the colour of the n characters after
--               it, which are the name; the six bytes are left out and the name kept
--   0x80 n ...  a tag of n bytes in all, which draws nothing, but for one: 0x80 n 0xFF 0x00 0x02 k and n - 6
--               characters puts those characters (a reading) where the k bytes after the tag are (a word
--               the game writes in kanji where it shows them; the opening shows the reading), so the reading
--               is kept and the k bytes are left out.
-- A tag's third byte is its kind: 5 waits for the button, 2 puts a choice up, 1 is a pause and the like inside a
-- page. A page is whole when the typing has reached its end: no character is left before a tag of kind 5 or 2,
-- or before the message's end (a last page is followed by a row and a tag of kind 1). It is said once it has stood so STAND frames, and not again while the
-- same page of the same message stays (a pause inside a page doesn't end it).
--
-- Where it shows. The page is drawn by mMsg_draw_font (named in the module's map, read in its code): its rows from
-- the bubble's centre in mMsg_window (CENTRE, two floats) less 96 across and 32 down, each times the bubble's scale
-- (SCALE, a float: 1 once it has opened), a row 16 lower than the last (times the scale). A character steps the pen
-- by 12 less its entry in the font's table of offsets (mFont_Get_FontOffset; every entry is 0 in this build), times
-- the scale and the character's own scale; a row is 16 high. Those are the game's units (320 by 240); the core's
-- picture (640 by 528) shows them at PICTURE, fitted on the kept snaps' pictures (112, the bubble always at the
-- same place): with the script's boxes on the 105 pages it lays out, 394,619 dark pixels fall inside the boxes of
-- characters and 539 in the rows' band outside them, and no box of a character is without ink (but for a name put
-- in, drawn in its colour); moving the boxes by a pixel puts hundreds outside.
--   A reading put in for a word is drawn in the word's place, a cell a character; a blank gets none.
--   A page is not laid out (it is said all the same) when anything in its message up to the page's end moves the
--   pen otherwise: a tag of a line's offset or kind, of pixel spacing or of a character's scale (mFontSentence and
--   mFontChar's tables of tags), or a control (0x7F and a code) other than a name's colour; nor while the bubble is
--   opening or closing (its scale not 1), nor on a picture of another size. The layout is closed as soon as the
--   page types on or gives way, or the bubble stops being drawn whole (DRAWN 0, or its scale not 1: a scene that
--   ends with the last page still in the window hides the bubble first), or a choice's box comes up over it (a
--   page asking a question stands under its answers; the box covers the ends of its longer rows).
--
-- Not covered: who speaks (the name on the bubble's tab), names put in another way than the player's seen here, a
-- choice's answers, the keyboard, letters and signs.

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
local WINDOW, DATA, TEXT = 0x812C3998, 0x812C4500, 0x20
local FIRST, LAST = 0xAF2, 0xAC2 -- halfwords in WINDOW: the page's first byte and the last character typed
local HELD, NUMBER, LENGTH = 0x00, 0x04, 0x08 -- words in DATA: 1 while a message is in it; its number; its bytes
local ROW, TAG = 0xCD, 0x80
local ENDS_PAGE, CHOICE = 0x05, 0x02 -- kinds of tag that a page ends at
local NAME, NAME_COLOUR = 0x7F, 0x50 -- 0x7F 0x50, a colour (three bytes) and a count: a name put in follows
local MOST = 0x740 -- the bytes of DATA
local STAND = 20
local CENTRE, SCALE = 0x10, 0xAFC -- in WINDOW: the bubble's centre (x, y; floats) and its scale (a float)
local DRAWN = 0xB0C -- a word in WINDOW: not 0 while the bubble is drawn (mMsg_Draw_Window draws it only then)
local CHOOSING = 0x858 + 0x248 -- a word in WINDOW's choice (mChoice, at +0x858): not 0 while its box is drawn
local LEFT, TOP, STEP, LINE = 96, 32, 12, 16 -- the game's units: the rows from the centre, a character, a row
local PICTURE = { x = 2.104, dx = -13.7, y = 2.282, dy = -7.2 } -- the game's units on the core's picture (640x528)
local MOVES = { [1] = { [9] = true, [10] = true }, [5] = { [8] = true, [9] = true, [10] = true },
                [0xFF] = { [1] = true } } -- tags (group, id) that move the pen otherwise

-- The build: the disc's id and version, which the console puts at the start of main memory.
if mem.read(0x80000000, 6) ~= "GAEJ01" or mem.u8(0x80000007) ~= 0x01 then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("GAEJ01.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- A page's bytes as text: its rows, without the blanks they end with; and beside it the cells its characters are
--- drawn in (column and row, counted from the page's first; false for a blank and a row's end).
local function decode(bytes)
    local rows, row, cells, i = {}, {}, {}, 1
    local function put(c)
        local ch = characters[string.char(c)] or "\u{FFFD}"
        row[#row + 1] = { ch, ch ~= "\u{3000}" and { #row, #rows } }
    end
    while i <= #bytes do
        local c = bytes:byte(i)
        if c == TAG then
            local n = bytes:byte(i + 1) or 2
            if n < 2 then
                n = 2
            end
            if bytes:byte(i + 2) == 0xFF and bytes:byte(i + 3) == 0x00 and bytes:byte(i + 4) == 0x02 and n > 6 then
                for k = i + 6, i + n - 1 do
                    put(bytes:byte(k))
                end
                i = i + n + (bytes:byte(i + 5) or 0)
            else
                i = i + n
            end
        elseif c == ROW then
            rows[#rows + 1] = row
            row, i = {}, i + 1
        elseif c == NAME and bytes:byte(i + 1) == NAME_COLOUR then
            i = i + 6 -- the colour a name put in is drawn in, before the name's characters
        else
            put(c)
            i = i + 1
        end
    end
    rows[#rows + 1] = row
    for _, r in ipairs(rows) do
        while #r > 0 and r[#r][1] == "\u{3000}" do
            r[#r] = nil
        end
    end
    while #rows > 0 and #rows[#rows] == 0 do
        rows[#rows] = nil
    end
    while #rows > 0 and #rows[1] == 0 do
        table.remove(rows, 1)
    end
    local out = {}
    for k, r in ipairs(rows) do
        if k > 1 then
            out[#out + 1] = "\n"
            cells[#cells + 1] = false
        end
        for _, ch in ipairs(r) do
            out[#out + 1] = ch[1]
            cells[#cells + 1] = ch[2]
        end
    end
    return table.concat(out), cells
end

--- Whether anything in the message's bytes moves the pen other than by a character's step: a tag of MOVES, or a
--- control other than a name's colour. Walked as the game steps through a message: a tag by its length, a control
--- (0x7F and a code) of a name's colour by six bytes, a reading's tag with its word's bytes.
local function moves(bytes)
    local i = 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c == TAG then
            local group, id = bytes:byte(i + 2) or 0, ((bytes:byte(i + 3) or 0) << 8) | (bytes:byte(i + 4) or 0)
            if MOVES[group] and MOVES[group][id] then
                return true
            end
            local n = math.max(bytes:byte(i + 1) or 2, 2)
            if group == 0xFF and id == 2 and n > 6 then
                n = n + (bytes:byte(i + 5) or 0) -- a reading's word: its bytes after the tag
            end
            i = i + n
        elseif c == NAME then
            local code = bytes:byte(i + 1)
            if code == NAME_COLOUR then
                i = i + 6
            elseif code and code < 0x7D then
                return true
            else
                i = i + 1
            end
        else
            i = i + 1
        end
    end
    return false
end

--- Whether the page is drawn whole: mMsg_Draw_Window draws the bubble (and its page) while the window's first word
--- and DRAWN aren't 0, and it stands at its full size once its scale is 1 (it grows from 0 as it opens and shrinks
--- as it closes, a scene's end hiding it); a choice's box (mChoice_Draw draws it while CHOOSING isn't 0) is drawn
--- over the bubble's right side, over the page's longer rows.
local function shown()
    local scale = mem.f32be(WINDOW + SCALE)
    return mem.u32be(WINDOW) ~= 0 and (mem.u32be(WINDOW + DRAWN) or 0) ~= 0 and scale ~= nil
        and math.abs(scale - 1) <= 0.001 and mem.u32be(WINDOW + CHOOSING) == 0
end

--- Where the page is drawn: its glyphs (from decode's cells) and box on the core's picture, or nil.
local function place(cells, upto)
    local width, height = reader.picture()
    if width ~= 640 or height ~= 528 or not shown() then
        return nil
    end
    if moves(mem.read(DATA + TEXT, upto) or "") then
        return nil
    end
    local cx, cy = mem.f32be(WINDOW + CENTRE), mem.f32be(WINDOW + CENTRE + 4)
    if not cx or not cy then
        return nil
    end
    local glyphs, x1, y1, x2, y2 = {}, math.huge, math.huge, -math.huge, -math.huge
    for k, cell in ipairs(cells) do
        if cell then
            local x = cx - LEFT + STEP * cell[1]
            local y = cy - TOP + LINE * cell[2]
            local left, top = PICTURE.x * x + PICTURE.dx, PICTURE.y * y + PICTURE.dy
            local right, bottom = PICTURE.x * (x + STEP) + PICTURE.dx, PICTURE.y * (y + LINE) + PICTURE.dy
            local l, t = math.floor(left + 0.5), math.floor(top + 0.5)
            local g = { l, t, math.floor(right + 0.5) - l, math.floor(bottom + 0.5) - t }
            glyphs[k] = g
            x1, y1 = math.min(x1, g[1]), math.min(y1, g[2])
            x2, y2 = math.max(x2, g[1] + g[3]), math.max(y2, g[2] + g[4])
        else
            glyphs[k] = false
        end
    end
    if x1 == math.huge then
        return nil
    end
    return { space = { 640, 528 }, glyphs = glyphs, box = { x1, y1, x2 - x1, y2 - y1 } }
end

--- The page on screen as (its bytes, a key of the message and the page) once it is typed whole, or nil.
local function page()
    if mem.u32be(WINDOW + 0x0C) ~= DATA or mem.u32be(DATA + HELD) ~= 1 then
        return nil
    end
    local length = mem.u32be(DATA + LENGTH)
    local first, last = mem.u16be(WINDOW + FIRST), mem.u16be(WINDOW + LAST)
    if not length or not first or not last or last < first or last >= length or TEXT + length > MOST then
        return nil
    end
    -- What follows the last character typed: rows and tags up to a page's end, or up to the message's.
    local rest = mem.read(DATA + TEXT + last + 1, length - last - 1) or ""
    local j = 1
    while j <= #rest do
        local c = rest:byte(j)
        if c == ROW then
            j = j + 1
        elseif c == TAG then
            local kind = rest:byte(j + 2)
            if kind == ENDS_PAGE or kind == CHOICE then
                break
            end
            j = j + math.max(rest:byte(j + 1) or 2, 2)
        else
            return nil -- a character still to type: still typing, or a pause inside the page
        end
    end
    local bytes = mem.read(DATA + TEXT + first, last - first + 1)
    return bytes, string.format("%d:%d:%d", mem.u32be(DATA + NUMBER) or 0, first, last)
end

local last_said, waiting, stood = nil, nil, 0 -- keys: the page said last, the page standing
local placed = false -- a layout is open

local function unplace()
    if placed then
        reader.layout("bubble", nil)
        placed = false
    end
end

reader.on_state_loaded(function()
    last_said, waiting, stood = nil, nil, 0
    placed = false
end)

reader.on_frame(function()
    local bytes, key = page()
    if not bytes or key ~= last_said or not shown() then
        unplace() -- the bubble closed or is closing, types on, or shows another page
    end
    if not bytes or key == last_said then
        waiting, stood = nil, 0
        return
    end
    if key ~= waiting then
        waiting, stood = key, 0
    end
    stood = stood + 1
    if stood >= STAND then
        last_said = key
        local text, cells = decode(bytes)
        if text ~= "" then
            reader.emit({ text = text, window = "bubble" })
            local where = place(cells, mem.u16be(WINDOW + LAST) + 1)
            if where then
                placed = reader.layout("bubble", where)
            end
        end
    end
end)
