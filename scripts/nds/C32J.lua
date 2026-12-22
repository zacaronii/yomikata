-- reader: title 逆転検事 (Gyakuten Kenji)
-- reader: reads the message window's page as it begins
-- reader: version C32J
-- reader: build dc12e9e0
-- reader: no hooks

-- How the game keeps what it shows.
--
-- A message's pages are copied into main memory, each a run of bytes: a kanji is its Shift-JIS pair, a kana or
-- a sign is one byte of the game's own (the table beside this script), 0xFE starts a new row, and 0xFF and a
-- byte are a command, followed by the bytes it takes (TAKES): 0xFF 0x05 n a pause, 0xFF 0x03 n and 0xFF 0x04 n a
-- page's end. Pages come one after another, or each as a block of its own. A word in main memory (AT) points
-- into the page as it types, and is 0 once in a while between. The page is found around it (start_of) and read
-- on to its own end. It is said once, as it begins.
--
-- Where it shows: each character of the window is a sprite of its own, 16 by 16, its glyph drawn in the
-- sprite's tile (a character met twice shares one tile), the next 14 dots on; rows 18 dots apart. The game keeps
-- the sprites of the top screen in a list in main memory before it hands them to the video chip: a count at SPRITES
-- and, from SPRITES + 0x2C, 16 bytes a sprite whose first three halfwords are its attributes. The window's are the
-- 16 by 16 ones of the first colour table; a date's caption is drawn the same way. The page is laid out once its
-- rows' sprites are all there: as many rows of them, top to bottom, as the page has, each with as many sprites as
-- its row has characters (a full-width blank too), and the page's ▶ shown (a sprite whose third attribute is
-- ARROW: it comes once the page is typed; a row's last sprite is there a moment before its glyph), standing STILL
-- frames. Each box is the font's 14 by 14 cell:
-- from 1 dot right and 2 down of the sprite's corner (the ink seen lies 1 to 13 across and 3 to 15 down). A blank
-- gets no box. Closed when the page goes or a sprite moves.
--
-- Not covered: who speaks (the window's name tab), the choices, the investigation's menus, the court record.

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
local AT = 0x021E6144
local SPRITES, MOST = 0x0211D060, 128 -- the top screen's list of sprites; the most read
local STILL = 4
local ARROW = 0x1030 -- the third attribute of the page's ▶
local LOW, HIGH = 0x02000000, 0x02400000
local BACK, AHEAD = 0x100, 0x200
local END, WAIT, ROW, CMD = 0x04, 0x03, 0xFE, 0xFF
-- The bytes each command takes after its own two (those met; any other is taken to take none).
local TAKES = { [0x02] = 1, [0x03] = 1, [0x04] = 1, [0x05] = 1, [0x07] = 1, [0x08] = 2, [0x09] = 2, [0x0A] = 1,
                [0x0B] = 1, [0x0E] = 4, [0x16] = 1 }

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "GYAKUKEN\0\0\0\0C32J" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("C32J.tbl is missing: the game's table of kana and signs", 0)
end
local characters = tbl.parse(source).chars

local function lead(b)
    return (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
end

--- Where the page around `at` begins. The bytes before it are read forward, the commands stepped over with
--- what they take, and the page starts again after each page's end (0xFF 0x03 or 0x04 and its byte) and after
--- each zero outside a command: a page that is a block of its own has zeros just before it, in the block's head;
--- pages one after another are parted by their ends. Read forward, so that a command's bytes aren't taken for
--- characters.
local function start_of(at)
    local from = math.max(LOW, at - BACK)
    local bytes = mem.read(from, at - from)
    if not bytes then
        return nil
    end
    local i, start = 1, nil
    while i <= #bytes do
        local b = bytes:byte(i)
        if b == CMD and i < #bytes then
            local op = bytes:byte(i + 1)
            i = i + 2 + (TAKES[op] or 0)
            if op == END or op == WAIT then
                start = i
            end
        elseif b == 0 then
            i = i + 1
            start = i
        elseif lead(b) then
            i = i + 2
        else
            i = i + 1
        end
    end
    return start and from + start - 1 or nil
end

--- The page from `first` to its end, as text and the count of characters known.
local function page_text(first)
    local bytes = mem.read(first, AHEAD)
    if not bytes then
        return nil, 0
    end
    local rows, row, i, known = {}, {}, 1, 0
    while i <= #bytes do
        local b = bytes:byte(i)
        if b == CMD then
            local op = bytes:byte(i + 1)
            if op == END or op == WAIT then
                break
            end
            i = i + 2 + (TAKES[op] or 0)
        elseif b == ROW then
            rows[#rows + 1] = table.concat(row)
            row = {}
            i = i + 1
        elseif b == 0 then
            i = i + 1
        elseif lead(b) and i < #bytes then
            row[#row + 1] = text.sjis(bytes:sub(i, i + 1))
            known = known + 1
            i = i + 2
        else
            local ch = characters[string.char(b)]
            if ch then
                known = known + 1
            end
            row[#row + 1] = ch or "\u{FFFD}"
            i = i + 1
        end
    end
    rows[#rows + 1] = table.concat(row)
    local out = {}
    for _, r in ipairs(rows) do
        if r ~= "" then
            out[#out + 1] = r
        end
    end
    return table.concat(out, "\n"), known
end

--- The window's sprites, as rows top to bottom, each its sprites' corners left to right; and whether the ▶ shows.
local function sprite_rows()
    local count = mem.u32(SPRITES)
    if not count then
        return nil
    end
    local bytes = count > 0 and mem.read(SPRITES + 0x2C, 16 * math.min(count, MOST)) or ""
    if not bytes then
        return nil
    end
    local by_y, ys, arrow = {}, {}, false
    for k = 0, #bytes // 16 - 1 do
        local a0, a1, a2 = string.unpack("<I2I2I2", bytes, 16 * k + 1)
        -- a square sprite of 16 colours, not turned or doubled; 16 by 16; the first colour table
        if a0 >> 8 == 0 and a1 >> 9 == 0x20 and a2 >> 12 == 0 then
            local y, x = a0 & 0xFF, a1 & 0x1FF
            if not by_y[y] then
                by_y[y] = {}
                ys[#ys + 1] = y
            end
            local row = by_y[y]
            row[#row + 1] = x
        elseif a2 == ARROW then
            arrow = true
        end
    end
    table.sort(ys)
    local rows = {}
    for _, y in ipairs(ys) do
        table.sort(by_y[y])
        rows[#rows + 1] = { y = y, xs = by_y[y] }
    end
    return rows, arrow
end

local said, at_start = nil, nil
local page_rows, placed, last, still = nil, false, nil, 0

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed, last, still = false, nil, 0
end

--- The said page's boxes from the sprites, or nil while they don't match it.
local function boxes()
    local rows, arrow = sprite_rows()
    if not rows or not arrow or #rows ~= #page_rows then
        return nil
    end
    local glyphs, key = {}, {}
    for r, line in ipairs(page_rows) do
        local row = rows[r]
        if #row.xs ~= utf8.len(line) then
            return nil
        end
        local k = 0
        for _, code in utf8.codes(line) do
            k = k + 1
            local x = row.xs[k]
            glyphs[#glyphs + 1] = code ~= 0x3000 and code ~= 0x20 and { x + 1, row.y + 2, 14, 14 }
            key[#key + 1] = x .. "," .. row.y
        end
        if r < #page_rows then
            glyphs[#glyphs + 1] = false -- the row's end
        end
    end
    return glyphs, table.concat(key, " ")
end

local function lay_out()
    if not page_rows then
        return
    end
    local glyphs, key = boxes()
    local w, h = reader.picture()
    if not glyphs or w ~= 256 or h ~= 384 then
        unplace()
        return
    end
    if key ~= last then
        unplace()
        last = key
    end
    still = still + 1
    if not placed and still >= STILL then
        local left, top, right, bottom = math.huge, math.huge, 0, 0
        for _, g in ipairs(glyphs) do
            if g then
                left, top = math.min(left, g[1]), math.min(top, g[2])
                right, bottom = math.max(right, g[1] + g[3]), math.max(bottom, g[2] + g[4])
            end
        end
        if right > 0 then
            reader.layout("message", { space = { w, h }, box = { left, top, right - left, bottom - top },
                                       glyphs = glyphs })
            placed = true
        end
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, at_start = nil, nil
    page_rows, placed, last, still = nil, false, nil, 0
end)

reader.on_frame(function()
    lay_out()
    local at = mem.u32(AT)
    if not at or at < LOW or at >= HIGH then
        return
    end
    local first = start_of(at)
    if not first or first == at_start then
        return
    end
    at_start = first
    local page, known = page_text(first)
    if not page or known == 0 or page == said then
        return
    end
    said = page
    unplace()
    page_rows = {}
    for line in (page .. "\n"):gmatch("(.-)\n") do
        page_rows[#page_rows + 1] = line
    end
    reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
end)
