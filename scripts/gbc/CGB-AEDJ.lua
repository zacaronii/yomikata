-- reader: title ドラゴンクエストI・II (Dragon Quest I & II, Game Boy Color)
-- reader: reads a message window's text from the cartridge, a page for each wait
-- reader: version CGB-AEDJ
-- reader: build 4fa1dc98
-- reader: no hooks

-- How the game keeps what it shows. As in Dragon Quest III on the same console (games/gbc/CGB-BD3J.lua), whose
-- way of reading this is, with this game's places in memory and some codes of its own.
--
-- The game's text lies in the cartridge as it is and is drawn from there: nothing is copied into work RAM. A
-- byte there says the cartridge's bank (BANK) and a word where in it (AT, 0x4000-0x7FFF, little-endian). When a
-- page has typed, AT stands just past the code that ends it. So a page is the cartridge's bytes from the code
-- that ended the page before up to AT, said once AT has stood a moment just past an end or a wait. A core shows
-- a script only the banks switched in now, so the cartridge is read whole where the host gives it (0x01000000).
--
-- The codes are the game's own, a byte each but for kanji (0xE5 and a byte: the table beside this script):
--   0x24-0x51 hiragana, あ to ん in the order of the fifty sounds; 0x5B-0x88 katakana the same
--   0x92 after a kana voices it (゛), 0x93 half-voices it (゜)
--   0xEA a message's start, 0xF7 its end, 0xFA a wait, 0xEF a new row (0xEE after it is stepped over), 0xB0 a
--   space; 0xF9 n a name kept in work RAM (0x00 the hero's), 0xF6 the hero's name alone; 0xFC n a pause of n frames:
--   a long one (0x80 or more) ends a page that goes on by itself (the narration's two rows, or a talk's page
--   that turns without the button), and 0xF0 after it clears the window; a short one is within the page
--   the signs and kanji by the table (read off this game's screens; Dragon Quest III numbers its kanji otherwise)
--
-- Where it shows. The message window is drawn into the background layer's map, where the screen is scrolled to:
-- a frame of tiles (FRAME: its corners and top row; its bottom row 4 below), and inside it two lines of 18 cells
-- on its 2nd and 4th rows, a tile a character, the 3rd row blank between. A cell is on the screen at its place in
-- the map less the scroll (SCX, SCY). A page said is laid out where the window shows when the tiles' ink agrees
-- with it, read from the host's video memory: its last row on the second line and the row before on the first,
-- or its last row alone on either line; characters inked, spaces and the cells after a row's end blank. A cell
-- is the tile, 8 by 8: the pen steps 16 down, but below the second line is the frame's bottom row. Laid out once
-- the window has stood a frame; closed when it moves or changes, or goes. The picture is the console's 160 by
-- 144, or the Super Game Boy's 256 by 224 with the game's screen from 48, 40; another size gets no layout.
--
-- Not covered: who speaks but where the text says it, the yes/no box, menus, fights' messages (not looked at),
-- names other than the hero's; a sign or kanji the table hasn't got comes out as U+FFFD.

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
local BANK, AT = 0xC806, 0xC80F
local CART = 0x01000000                 -- the cartridge, whole, where the host gives it
local STILL = 4                         -- frames AT stands before a page is said
local MOST = 400                        -- bytes of a page looked back through
local END, WAIT, START, ROW, SPACE, KANJI, NAME, VOICE, HALF = 0xF7, 0xFA, 0xEA, 0xEF, 0xB0, 0xE5, 0xF9, 0x92, 0x93
local PAUSE, LONG, PAGE = 0xFC, 0x80, 0xE1
local ENDS = { [END] = true, [WAIT] = true }
local HERO = 0xF6
local NAMES = { [0x00] = { 0xC200, 4 } } -- a name by its number: where it is, how long at most (it ends at 0xF0)
-- the window's frame in the map: corners, top row, bottom corners
local CORNER, TOP_ROW, CORNER_RIGHT, BOTTOM_LEFT = 0x64, 0x6A, 0x65, 0x66
local ACROSS, LINES = 18, { 1, 3 }      -- the cells of a line; the lines' rows below the frame's top
local LCDC, SCY, SCX = 0xFF40, 0xFF42, 0xFF43
local HIRAGANA = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"

-- The build: the cartridge's header, read from the whole cartridge where the host gives it (from power-on), or
-- else where the console has it (which holds it only once the game runs).
local header = mem.read(CART + 0x0134, 16) or mem.read(0x0134, 16)
if header ~= "DQ1&2\0\0\0\0\0\0AEDJ\x80" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("CGB-AEDJ.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

local function nth(list, n) -- the nth character (from 0) of a UTF-8 string, or nil
    local from = utf8.offset(list, n + 1)
    local to = from and utf8.offset(list, n + 2)
    return to and list:sub(from, to - 1) or nil
end

--- A one-byte code's character, by the table or by the order of the kana; nil for one neither has.
local function character(code)
    local ch = characters[string.char(code)]
    if ch then
        return ch
    elseif code >= 0x24 and code <= 0x51 then
        return nth(HIRAGANA, code - 0x24)
    elseif code >= 0x5B and code <= 0x88 then
        local h = nth(HIRAGANA, code - 0x5B)
        return h and utf8.char(utf8.codepoint(h) + 0x60)
    end
    return nil
end

-- A kana and its mark (゛ or ゜) as one character: the next code point for ゛ (か→が), two on for ゜ (は→ぱ).
local function marked(ch, mark)
    if not ch then
        return nil
    end
    local c = utf8.codepoint(ch)
    local base = c >= 0x30A0 and c - 0x60 or c
    local voiceable = (base >= 0x304B and base <= 0x3062) or (base >= 0x3064 and base <= 0x3069)
        or (base >= 0x306F and base <= 0x307D)
    if mark == VOICE and voiceable then
        return utf8.char(c + 1)
    elseif mark == HALF and base >= 0x306F and base <= 0x307D then
        return utf8.char(c + 2)
    elseif mark == VOICE and c == 0x30A6 then
        return "ヴ"
    end
    return ch
end

local function name(bytes)
    local out = {}
    for i = 1, #bytes do
        local b = bytes:byte(i)
        if b == 0 or b == 0xF0 then
            break
        end
        out[#out + 1] = character(b) or "\u{FFFD}"
    end
    return table.concat(out)
end

--- The text of the codes in `bytes`: commands stepped over, rows kept.
local function decode(bytes)
    local out, i = {}, 1
    while i <= #bytes do
        local b = bytes:byte(i)
        if b == KANJI and i < #bytes then
            out[#out + 1] = characters[bytes:sub(i, i + 1)] or "\u{FFFD}"
            i = i + 1
        elseif b == HERO then
            out[#out + 1] = name(mem.read(NAMES[0x00][1], NAMES[0x00][2]) or "")
        elseif b == 0xFC and i < #bytes then
            i = i + 1 -- a pause and its length
        elseif b == NAME and i < #bytes then
            local where = NAMES[bytes:byte(i + 1)]
            out[#out + 1] = where and name(mem.read(where[1], where[2]) or "") or "\u{FFFD}"
            i = i + 1
        elseif b == ROW then
            if #out > 0 then
                out[#out + 1] = "\n"
            end
        elseif b == SPACE then
            out[#out + 1] = "\u{3000}"
        elseif (b == VOICE or b == HALF) and #out > 0 then
            out[#out] = marked(out[#out], b)
        elseif b < 0xE0 then
            out[#out + 1] = character(b) or "\u{FFFD}"
        end
        i = i + 1
    end
    local shown = table.concat(out):gsub("\n+$", "")
    return shown
end

local before, stood, said, warned = nil, 0, nil, false
local standing, placed, last_key -- the said page's rows, its layout's window, the window a frame ago
local before_page, before_seq     -- the page said before it, and what reader.emit gave it
local last_seq                    -- what reader.emit gave the said page

reader.on_state_loaded(function()
    reader.forget()
    before, stood, said = nil, 0, nil
    standing, placed, last_key = nil, nil, nil
    before_page, before_seq = nil, nil
end)

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

--- A tile's 64 colours (0-3), as the map's cell and its attributes give it.
local function pixels(vram, control, tile, attributes)
    local at = control & 0x10 ~= 0 and tile * 16 or 0x1000 + (tile < 128 and tile or tile - 256) * 16
    at = at + (attributes & 0x08 ~= 0 and 0x2000 or 0)
    local bytes = vram.read(at, 16) or ""
    local out = {}
    for y = 0, 7 do
        local row = attributes & 0x40 ~= 0 and 7 - y or y
        local lo, hi = bytes:byte(2 * row + 1) or 0, bytes:byte(2 * row + 2) or 0
        for x = 0, 7 do
            local bit = attributes & 0x20 ~= 0 and x or 7 - x
            out[#out + 1] = ((lo >> bit) & 1) | (((hi >> bit) & 1) << 1)
        end
    end
    return out
end

--- The window in the map: its frame's top row and left column, or nil.
local function find_window(map)
    for row = 0, 31 do
        for col = 0, 31 do
            local at = 32 * row + col
            if map:byte(at + 1) == CORNER and map:byte(32 * row + (col + ACROSS + 1) % 32 + 1) == CORNER_RIGHT
                    and map:byte(32 * ((row + 4) % 32) + col + 1) == BOTTOM_LEFT then
                local whole = true
                for k = 1, ACROSS do
                    if map:byte(32 * row + (col + k) % 32 + 1) ~= TOP_ROW then
                        whole = false
                        break
                    end
                end
                if whole then
                    return row, col
                end
            end
        end
    end
end

--- What the window shows: where it is, and for each line, whether each cell is inked ("1") or not ("0").
local function window()
    local vram = mem.region and mem.region("vram")
    local control = mem.u8(LCDC)
    if not vram or not control then
        return nil
    end
    local base = control & 0x08 ~= 0 and 0x1C00 or 0x1800
    local map, attributes = vram.read(base, 0x400) or "", vram.read(0x2000 + base, 0x400) or ""
    if #map < 0x400 or #attributes < 0x400 then
        return nil
    end
    local top, left = find_window(map)
    if not top then
        return nil
    end
    local function cell(row, col)
        local at = 32 * (row % 32) + col % 32 + 1
        return pixels(vram, control, map:byte(at), attributes:byte(at))
    end
    local counts = {}
    for _, line in ipairs(LINES) do
        for k = 1, ACROSS do
            for _, c in ipairs(cell(top + line, left + k)) do
                counts[c] = (counts[c] or 0) + 1
            end
        end
    end
    local ground, most = 0, -1
    for c, n in pairs(counts) do
        if n > most then
            ground, most = c, n
        end
    end
    local lines = {}
    for j, line in ipairs(LINES) do
        local marks = {}
        for k = 1, ACROSS do
            local inked = false
            for _, c in ipairs(cell(top + line, left + k)) do
                if c ~= ground then
                    inked = true
                    break
                end
            end
            marks[k] = inked and "1" or "0"
        end
        lines[j] = table.concat(marks)
    end
    return { top = top, left = left, lines = lines, sx = mem.u8(SCX) or 0, sy = mem.u8(SCY) or 0 }
end

--- A row's characters as ink: "1" for a character, "0" for a space; nil if it is longer than a line.
local function ink_of(row)
    local marks = {}
    for ch in row:gmatch(utf8.charpattern) do
        marks[#marks + 1] = (ch == "\u{3000}" or ch == " ") and "0" or "1"
    end
    if #marks > ACROSS then
        return nil
    end
    return table.concat(marks) .. string.rep("0", ACROSS - #marks)
end

--- Where the picture has the game's screen, and the picture's size; nil for another size.
local function screen()
    local width, height = reader.picture()
    if width == 160 and height == 144 then
        return 0, 0, width, height
    elseif width == 256 and height == 224 then
        return 48, 40, width, height
    end
end

--- Lays the said page out over the window, if the window shows it.
local function place(shown)
    local left, down, width, height = screen()
    if not left then
        return
    end
    local function rows_of(page)
        local out = {}
        for row in (page .. "\n"):gmatch("(.-)\n") do
            out[#out + 1] = row
        end
        return out
    end
    local rows = rows_of(standing)
    local n = #rows
    local blank = string.rep("0", ACROSS)
    local candidates = {}                    -- for each line, the page's row it shows (or none)
    if n >= 2 then
        candidates[#candidates + 1] = { n - 1, n }
    end
    candidates[#candidates + 1] = { n, false }
    candidates[#candidates + 1] = { false, n }
    local lines
    for _, c in ipairs(candidates) do
        local fits = true
        for j = 1, 2 do
            local want = c[j] and ink_of(rows[c[j]]) or (j == 2 and blank or nil)
            if want and want ~= shown.lines[j] then
                fits = false
            end
            if c[j] and not want then
                fits = false
            end
        end
        if fits then
            lines = c
            break
        end
    end
    if not lines then
        return
    end
    local function at(row, col)
        local x = (8 * col - shown.sx) % 256
        local y = (8 * row - shown.sy) % 256
        if x > 160 - 8 or y > 144 - 8 then
            return nil
        end
        return left + x, down + y
    end
    local wx, wy = at(shown.top, shown.left)
    local ex, ey = at(shown.top + 4, shown.left + ACROSS + 1)
    if not wx or not ex or ex < wx or ey < wy then
        return -- the window runs off the screen, or round it
    end
    local on = {}
    for j = 1, 2 do
        if lines[j] then
            on[lines[j]] = LINES[j]
        end
    end
    local function glyphs_of(page_rows, lines_of)
        local glyphs = {}
        for r, row in ipairs(page_rows) do
            if r > 1 then
                glyphs[#glyphs + 1] = false
            end
            local k = 0
            for _ in row:gmatch(utf8.charpattern) do
                k = k + 1
                local x, y
                if lines_of[r] then
                    x, y = at(shown.top + lines_of[r], shown.left + k)
                end
                glyphs[#glyphs + 1] = x and { x, y, 8, 8 } or false
            end
        end
        return glyphs
    end
    local layout = { space = { width, height }, box = { wx, wy, ex + 8 - wx, ey + 8 - wy },
                     glyphs = glyphs_of(rows, on) }
    -- The page alone on the second line: the first may show the last row of the page said before it.
    if not lines[1] and before_page and before_seq then
        local earlier = rows_of(before_page)
        if ink_of(earlier[#earlier]) == shown.lines[1] then
            layout.earlier = { { seq = before_seq, glyphs = glyphs_of(earlier, { [#earlier] = LINES[1] }) } }
        end
    end
    reader.layout("message", layout)
    placed = true
end

--- Each frame: the window as it shows, laid out over once it has stood a frame with the said page in it.
local function follow()
    local shown = window()
    local key = shown and table.concat({ shown.top, shown.left, shown.sx, shown.sy, shown.lines[1],
                                         shown.lines[2], (select(3, screen())) or 0 }, ",")
    if key ~= last_key then
        unplace() -- the window moved, changed or went
    end
    if standing and not placed and shown and key == last_key then
        place(shown)
    end
    last_key = key
end

local read_page

reader.on_frame(function()
    read_page()
    follow()
end)

read_page = function()
    local bank, at = mem.u8(BANK), mem.u16(AT)
    if not bank or not at or at < 0x4000 or at > 0x7FFF or bank == 0 then
        return
    end
    local place = bank * 0x4000 + (at - 0x4000)
    stood = place == before and stood + 1 or 0
    before = place
    if stood < STILL or said == place then
        return
    end
    local back = math.min(MOST, place)
    local bytes = mem.read(CART + place - back, back)
    if not bytes or #bytes < back then
        if not warned then
            reader.log("the cartridge can't be read here (it is wanted at 0x01000000): nothing is read")
            warned = true
        end
        return
    end
    -- From AT back over the codes that end this page, then back to the code that ended the page before.
    -- A page ends at an end or a wait, or (one that goes on by itself) just past a long pause.
    local function long_pause(k) -- the pause whose length is at k
        return k >= 2 and bytes:byte(k - 1) == PAUSE and bytes:byte(k) >= LONG
            and (k < 3 or bytes:byte(k - 2) ~= KANJI)
    end
    local last = back
    if ENDS[bytes:byte(last)] then
        while last > 0 and ENDS[bytes:byte(last)] do
            last = last - 1
        end
    elseif long_pause(last) then
        last = last - 2
    else
        return -- AT stands at a row's end or a pause within the page: the page isn't whole
    end
    -- Back to where the page began: past an end, a wait, a long pause, or a message's or a page's start.
    local first = last
    while first > 1 do
        local b = bytes:byte(first - 1)
        if ENDS[b] or b == START or b == PAGE or long_pause(first - 1) then
            break
        end
        first = first - 1
    end
    if first <= 1 then
        return -- no page's start within reach
    end
    local shown = decode(bytes:sub(first, last))
    said = place
    if shown:find("%S") then
        unplace()
        if standing then
            before_page, before_seq = standing, last_seq
        end
        last_seq = reader.emit{ text = shown, channel = "dialogue", window = "message",
                                id = text.hash(string.format("%X", place) .. shown) }
        standing = shown
    end
end
