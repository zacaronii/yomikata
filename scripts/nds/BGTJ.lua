-- reader: title ゴースト トリック (Ghost Trick)
-- reader: reads a page of the story's text once the game has turned to it
-- reader: version BGTJ
-- reader: build 15bb98db
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The scene's script lies unpacked in main memory: 16-bit words (the low byte first), a character (below
-- 0xFF00: the table beside this script) or a command (0xFF00 and up) followed by the words it takes. A word
-- in main memory (AT) says where the script has got to, a page at a time: from a page's first frame it holds
-- the place just past that page's end (0xFF15 and the word it takes), and the page is the script from where AT
-- stood before up to it: one step of AT may pass more than one end (a speech bubble, then narration). After a
-- load, it runs from the last end before AT: a page's end, a talk box's (0xFF02, which takes no word: in talk each
-- box is a page) or the scene's start. Within a page, 0xFF01 starts a new row and 0xFF16 waits for the button
-- before the next line appears (a page of narration comes a line at a time); the page is said whole when it begins.
-- The commands met, and the words they take, are in ARGS; any other is taken to take none.
--
-- Where it shows (the talk box, laid out from the game's state): the box is a canvas of sprites on the lower
-- screen, 8 of 32 by 16 across and 3 down, the first at the top of the game's copy of the sprite table (OAM)
-- in main memory; the box is up while that sprite isn't hidden. The words that type the box's page lie in WIN:
-- where the canvas stands (x, y: (24, 0) for the box at the top, (0, 144) for the one at the bottom), the left
-- margin of its text (8 and 13), the rows typed, and where the page in the box starts in the scene's script
-- (FROM). PEN is the cell of the last character typed (x, y on the canvas): a character takes 14 dots across,
-- a row 21 down (both from the pen's steps), and the first row stands as far above the pen's row as the rows
-- typed before it (a one-row page is set lower, in the middle of the box).
--   Measured on the pictures (114 pages at the top, 12 at the bottom, 1,955 characters): a character's ink
--   lies in the 16 rows from 7 dots below its pen cell's y, and in its first 13 across: a cell of 14 by 16.
--   The page is laid out once it has typed out (the pen at its last character, as many rows typed as it has):
--   while it types, which rows the pen has passed is all the state says.
--   Known limit: the layout comes a little before its ink. By then the page is drawn whole in the canvas's copy
--   in main memory (0x0217F9D4), but the copy reaches video memory, and the sprite table its OAM, a frame or more
--   later, and nothing in main memory says when: in play, boxes snapped at the layout's frame were still blank.
-- Closed when the box's sprite is hidden or the box shows another page.
--
-- Not covered: who speaks, the choices, the menus and the notebook; a speech bubble and the narration after it
-- on one page are said as one page. Not laid out: the narration on a black screen, the shouts in speech
-- bubbles (no talk box), and labels drawn over the scene. Wrong: 0x0117 before a row draws nothing and sets the
-- row further in (seen once, 60 dots), but is laid out as a character at the margin. Not in the table yet:
-- 0x0144 and 0x00FF (said as U+FFFD; those pages had no talk box to read them from).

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
local AT = 0x020D9F48
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 0x1000 -- bytes looked back for the page's start
local END, ROW, LINE, SCENE = 0xFF15, 0xFF01, 0xFF16, 0xFF2D
local BOX = 0xFF02 -- a talk box's end: the button, then the next box (it takes no word)
-- Words AT stands on once a box is typed out: a box's end, a wait for the button, the page's last word
local RESTS = { [BOX] = true, [0xFF21] = true, [0xFFFE] = true }
local SPRITES = 0x023CA120 -- the game's copy of the lower screen's sprite table: the talk box's canvas first
local WIN = { x = 0x0217BBD0, y = 0x0217BBD2, rows = 0x0217BBD8, margin = 0x0217BBE0, from = 0x0217BC10 }
local PEN = { x = 0x020D9FEC, y = 0x020D9FEE }
local STEP, DOWN = 14, 21 -- dots a character takes across, and a row down
local INK_TOP, INK_HIGH = 7, 16 -- a character's ink: from this far below its pen cell's y, this many rows
local ARGS = { [0xFF15] = 1, [0xFF0C] = 1, [0xFF05] = 1, [0xFF08] = 1, [0xFF1B] = 1, [0xFF20] = 1, [0xFF24] = 1,
               [0xFFF0] = 1, [0xFF2D] = 2, [0xFF99] = 1, [0xFF04] = 1, [0xFF0D] = 1, [0xFF19] = 1, [0xFF22] = 1,
               [0xFF3D] = 1, [0xFF3E] = 1, [0xFF3F] = 1, [0xFFF5] = 1, [0xFF10] = 2 }

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "GHOSTTRICK-JBGTJ" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("BGTJ.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- Where the page that ends at `at` begins: just past the last page's end (0xFF15 and its word), or a scene's
--- start (0xFF2D and its two), looked for backwards.
local function start_of(at)
    local from = math.max(LOW, at - MOST)
    local bytes = mem.read(from, at - from)
    if not bytes or #bytes < at - from then
        return nil
    end
    local stop = #bytes - 4 -- this page's own end and its word
    for i = stop - 1, 1, -2 do
        local word = bytes:byte(i) + 256 * bytes:byte(i + 1)
        if word == END then
            return from + i + 3
        elseif word == BOX then
            return from + i + 1
        elseif word == SCENE then
            return from + i + 5
        end
    end
    return nil
end

--- The page from `first` up to `at`, as text: the commands stepped over, rows, lines and what follows an end
--- within it (narration after a speech bubble) on rows of their own.
local function page_text(first, at)
    local bytes = mem.read(first, at - first)
    if not bytes or #bytes < at - first then
        return nil
    end
    local rows, row, i, known = {}, {}, 1, 0
    while i + 1 <= #bytes do
        local word = bytes:byte(i) + 256 * bytes:byte(i + 1)
        if word >= 0xFF00 then
            if (word == ROW or word == LINE or word == END) and #row > 0 then
                rows[#rows + 1] = table.concat(row)
                row = {}
            end
            i = i + 2 + 2 * (ARGS[word] or 0)
        else
            local ch = characters[bytes:sub(i, i + 1)]
            if ch then
                known = known + 1
            end
            row[#row + 1] = ch or "\u{FFFD}"
            i = i + 2
        end
    end
    if #row > 0 then
        rows[#rows + 1] = table.concat(row)
    end
    return table.concat(rows, "\n"), known
end

local said, before, held = nil, nil, nil
local shown -- the page said last and where it runs: { text, first, at }
local placed = false

local function unplace()
    if placed then
        reader.layout("talk", nil)
    end
    placed = false
end

reader.on_state_loaded(function()
    reader.forget()
    said, before, held, shown, placed = nil, nil, nil, nil, false
end)

--- Whether the talk box is up: its canvas's first sprite not hidden, where WIN says the canvas is.
local function box_up()
    local attr0, attr1 = mem.u16(SPRITES), mem.u16(SPRITES + 2)
    if not attr0 or not attr1 or attr0 & 0x0300 == 0x0200 then
        return false
    end
    return attr0 & 0xFF == mem.s16(WIN.y) and attr1 & 0x1FF == mem.s16(WIN.x)
end

--- The said page laid out in the box, once the box shows it whole: its page starts where the said one does
--- and the pen stands at its last character. Nil while it types, or when the box shows something else.
local function cells(page)
    local from = mem.u32(WIN.from)
    if not from or from < LOW or from > shown.at or page_text(from, shown.at) ~= page then
        return nil
    end
    local rows = {}
    for row in (page .. "\n"):gmatch("(.-)\n") do
        rows[#rows + 1] = utf8.len(row)
    end
    local margin, pen_x, pen_y = mem.s16(WIN.margin), mem.s16(PEN.x), mem.s16(PEN.y)
    if mem.s16(WIN.rows) ~= #rows or pen_x ~= margin + STEP * (rows[#rows] - 1) then
        return nil
    end
    -- On the 256 by 384 picture: the lower screen is its bottom half.
    local left, top = mem.s16(WIN.x) + margin, 192 + mem.s16(WIN.y) + pen_y - DOWN * (#rows - 1) + INK_TOP
    local glyphs, col, row = {}, 0, 0
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, code in utf8.codes(page) do
        if code == 0x0A then
            glyphs[#glyphs + 1] = false
            col, row = 0, row + 1
        else
            local cell = { left + STEP * col, top + DOWN * row, STEP, INK_HIGH }
            if code == 0x20 or code == 0x3000 then
                cell = false
            else
                x0, y0 = math.min(x0, cell[1]), math.min(y0, cell[2])
                x1, y1 = math.max(x1, cell[1] + STEP), math.max(y1, cell[2] + INK_HIGH)
            end
            glyphs[#glyphs + 1] = cell
            col = col + 1
        end
    end
    if x1 < x0 then
        return nil
    end
    return { space = { 256, 384 }, box = { x0, y0, x1 - x0, y1 - y0 }, glyphs = glyphs }
end

--- Each frame after the saying: the layout closed when the box goes or shows another page, and laid out once
--- the box shows the said page typed out.
local function look()
    if placed and (not box_up() or mem.u32(WIN.from) ~= shown.from) then
        unplace()
    end
    local w, h = reader.picture()
    if placed or not shown or w ~= 256 or h ~= 384 or not box_up() then
        return
    end
    local layout = cells(shown.text)
    if layout then
        reader.layout("talk", layout)
        placed, shown.from = true, mem.u32(WIN.from)
    end
end

--- The saying: a page said as the game turns to it.
local function say()
    local at = mem.u32(AT)
    if not at or at < LOW or at >= HIGH or at % 2 ~= 0 then
        before = nil
        return
    end
    if at == before then
        return
    end
    -- The page runs from where AT stood before, when that is just behind it (a page may hold more than one end:
    -- a speech bubble, then narration); after a load, from the last end before it.
    local first = (before and before < at and at - before <= MOST) and before or start_of(at)
    before = at
    if not first or first >= at then
        held = nil
        return
    end
    -- Typed out, AT stands on the word that stops it, or just past a page's end and its word; while the box
    -- types it also stops on a change of colour (0xFF05) and the like: what it has passed is held, the box said
    -- whole.
    first = held or first
    if not RESTS[mem.u16(at)] and mem.u16(at - 4) ~= END then
        held = first
        return
    end
    held = nil
    local page, known = page_text(first, at)
    if not page or known == 0 or page == said then
        return
    end
    said = page
    unplace()
    shown = { text = page, at = at }
    reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "talk" }
end

reader.on_frame(function()
    say()
    look()
end)
