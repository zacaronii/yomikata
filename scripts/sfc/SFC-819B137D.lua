-- reader: title 真・女神転生II (Shin Megami Tensei II)
-- reader: reads a page of the message window as the game types it, a character at a time
-- reader: version SFC-819B137D
-- reader: build 819b137d
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The script lies packed in the cartridge, and the game draws each character into the window's tiles as it unpacks
-- it: no page stands anywhere. What does stand, for the character just drawn: CODE, its number in the font (the low
-- ten bits; 0x2000 voices a kana, 0x1000 half-voices it, 0 is a blank), AT, where in the window it was drawn (it
-- moves on by the character's width, and by a row's worth at a new row; 0x8000 in CODE colours a name), and ROW,
-- the window's row it is on (1, 3, 5, ...). So this script follows the typing: each new character is added to its
-- row; the page is said once nothing has been added to it for STILL frames (the page waits for the button), and a
-- character drawn at a row or place before the last one begins a new page. A page whose start came before the
-- script began isn't said, nor one said already.
--
-- The numbers are those of Shin Megami Tensei's font (games/sfc/SFC-56A9AAB6.lua), whose rules this script keeps:
-- hiragana in the order of the fifty sounds from 0x25, katakana likewise from 0x5C (0x5D there), the digits from
-- 0x01 and capitals from 0x0B; the rest (signs, kanji) are in the table beside this script, read in play.
--
-- Only the message window is read: its characters are drawn at places from FIRST to LAST, a step of 0x10 apart;
-- menus and status boxes draw elsewhere.
--
-- Where it is drawn: the game draws each character into a picture of the window it keeps in work RAM (WINDOW, 24 tiles
-- across and 6 down, two bits a pixel, the text in the second plane), and copies it into video memory, where a tile map
-- shows it. As each character is drawn, the ink it adds to that picture (in the frame its number is written, or the
-- next) is where it stands. Its box is the cell the pen steps by, 12 pixels high on its row: from its ink to the next
-- character's, or GAP past its ink before a space or at a row's end; a space's box fills the rest of the way. Shin
-- Megami Tensei if... draws its window the same way, and where the window shows is found as that script finds it: the
-- map's place for the window's first tile (WINDOW_TILE), the rows whose tiles there hold the picture the script read (a
-- menu leaves the picture in work RAM without copying it), the layer scrolled up by LIFT pixels, and only while the
-- game's copy of the screen's mode (MODE) is 9. The boxes are laid out once the page stands and has been said, and go
-- when a character is drawn, the picture changes or the map stops showing the window; they come back when the picture
-- the page stood with does. A page with a character that added no ink has none. Where the host gives no video memory,
-- there is no layout.
--
-- Not covered: menus, choices' answers, fights' messages, the screens before the story. A character the table
-- hasn't got comes out as U+FFFD.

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
local CODE, AT, ROW = 0x7E0504, 0x7E0808, 0x7E0818
local STILL = 30   -- frames with nothing added before the page is said
local SPACE = 0x00
local FIRST, LAST = 0x180, 0x900 -- the message window's places; menus and status boxes draw elsewhere
local VOICES, HALF = 0x2000, 0x1000
local WINDOW, ACROSS, TILE_ROWS = 0x7E2900, 24, 6 -- the window's picture in work RAM: tiles across and down
local LINES, LINE_HEIGHT, GLYPH_HEIGHT = 3, 16, 12
local SPACE_W = 6  -- a space's box where it has no character on one side
local GAP = 2      -- pixels the pen steps past a character's ink
local MAP, WINDOW_TILE = 0x6000, 0x170 -- the tile map (a byte offset in video memory) and the window's first tile there
local TILES = 0xB700 -- where in video memory the window's tiles are copied (a byte offset): WINDOW_TILE's
local LIFT = 5 -- pixels the window's layer is scrolled up
local MODE, WINDOWED = 0x7E0945, 0x09 -- the game's copy of the screen's mode: 9 on every screen with the window
local SPACE_PX = { 256, 224 }
local vram = mem.region("vram")

-- The build: the cartridge's own header, in its first bank (its title's start, and its checksum with its
-- complement). A host that gives a script no cartridge can't run this script.
if mem.read(0x00FFC0, 8) ~= "DIGITAL " or mem.read(0x00FFDC, 4) ~= "\xA7\x9D\x58\x62" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("SFC-819B137D.tbl is missing: the game's table of characters", 0)
end
local characters = {}
for code, character in pairs(tbl.parse(source).chars) do
    characters[string.unpack(">I2", code)] = character
end

local GOJUON = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"

local function UNKNOWN(code)
    return "\u{FFFD}"
end

--- The character of one cell's number.
local function character(code)
    if characters[code] then
        return characters[code]
    elseif code == SPACE then
        return "\u{3000}"
    elseif code >= 0x25 and code <= 0x52 then
        local from = utf8.offset(GOJUON, code - 0x25 + 1)
        return GOJUON:sub(from, utf8.offset(GOJUON, code - 0x25 + 2) - 1)
    elseif code >= 0x5C and code <= 0x89 then -- katakana, in the same order (one before Shin Megami Tensei's)
        local from = utf8.offset(GOJUON, code - 0x5C + 1)
        return utf8.char(utf8.codepoint(GOJUON, from) + 0x60)
    elseif code >= 0x01 and code <= 0x0A then
        return utf8.char(0xFF10 + code - 1)
    elseif code >= 0x0B and code <= 0x24 then
        return utf8.char(0xFF21 + code - 0x0B)
    end
    return UNKNOWN(code)
end

--- A character with its voicing marks, as the number's flags say.
local function marked(value)
    local ch = character(value & 0x3FF)
    if ch == "ウ" and value & VOICES ~= 0 then
        return "ヴ"
    elseif #ch == 3 and value & VOICES ~= 0 then
        return utf8.char(utf8.codepoint(ch) + 1)
    elseif #ch == 3 and value & HALF ~= 0 then
        return utf8.char(utf8.codepoint(ch) + 2)
    end
    return ch
end

local rows, last_at, last_row, last_value, stood, said = {}, nil, nil, nil, 0, true
local begun, last_page = false, nil -- whether this page's start was seen; the page said last
local pending = 0                    -- characters drawn whose move of AT is still to come
local picture                        -- the window's picture a frame ago
local latest                         -- the character drawn last: { line, ink columns from, to }
local placed, shown_now, standing    -- the layout's place, the picture it is for, and the page's boxes
local stood_with                     -- the picture the page stood with (its text part)

reader.on_state_loaded(function()
    reader.forget()
    rows, last_at, last_row, last_value, stood, said = {}, nil, nil, nil, 0, true
    begun, last_page, pending = false, nil, 0
    picture, latest, placed, shown_now, standing, stood_with = nil, nil, nil, nil, nil, nil
end)

--- The picture's rows of tiles but each one's last tile (the prompt's arrow, which blinks).
local function text_part(bytes)
    local out = {}
    for row = 0, TILE_ROWS - 1 do
        out[#out + 1] = bytes:sub(row * ACROSS * 16 + 1, row * ACROSS * 16 + (ACROSS - 1) * 16)
    end
    return out
end

--- Where the map shows the window: its left and top on screen, the lines that show, and what the map holds there
--- (to tell when that changes); nil where it shows none of it. As Shin Megami Tensei if... finds it.
local function window_place(part)
    if mem.u8(MODE) ~= WINDOWED then
        return nil
    end
    local map = vram and vram.read(MAP, 2048)
    if not map or #map < 2048 then
        return nil
    end
    for i = 0, 1023 do
        if string.unpack("<I2", map, 2 * i + 1) & 0x3FF == WINDOW_TILE then
            local column, line = i % 32, i // 32
            local shown, held = {}, {}
            for row = 0, LINES - 1 do
                local ok = true
                for half = 0, 1 do
                    local at = (line + 2 * row + half) % 32 * 32 + column
                    local tile = string.unpack("<I2", map, 2 * at + 1) & 0x3FF
                    held[#held + 1] = tile
                    ok = ok and tile == WINDOW_TILE + (2 * row + half) * ACROSS
                    local from = (2 * row + half) * ACROSS * 16
                    ok = ok and vram.read(TILES + from, (ACROSS - 1) * 16) == part[2 * row + half + 1]
                end
                shown[row + 1] = ok
            end
            if not shown[1] then
                return nil
            end
            local key = table.concat(held, ",")
            for row = 1, LINES do
                key = key .. (shown[row] and "+" or "-")
            end
            return { x = 8 * column, y = 8 * line - LIFT, shown = shown, key = key }
        end
    end
    return nil
end

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed, shown_now = nil, nil
end

--- Lays the standing page out where the map shows it.
local function lay_out(bytes)
    local part = text_part(bytes)
    local place = window_place(part)
    if not place or not standing then
        return unplace()
    end
    local glyphs, tall = {}, 0
    for _, g in ipairs(standing) do
        if g == false then
            glyphs[#glyphs + 1] = false
        else
            local line = g[1]
            tall = math.max(tall, place.shown[line + 1] and line + 1 or 0)
            glyphs[#glyphs + 1] = place.shown[line + 1]
                and { place.x + g[2], place.y + line * LINE_HEIGHT, g[3], GLYPH_HEIGHT } or false
        end
    end
    placed, shown_now = place.key, table.concat(part)
    reader.layout("message", { space = SPACE_PX, glyphs = glyphs,
                               box = { place.x, place.y, 8 * ACROSS, tall * LINE_HEIGHT } })
end

--- The page's boxes, a code point at a time as the page is said ({line, x, width}; false between rows), or nil
--- where a character other than a space added no ink.
local function boxes_of(keys)
    local out = {}
    for n, row in ipairs(keys) do
        local cells = rows[row]
        local last = #cells
        while last > 0 and cells[last].ch == "\u{3000}" do
            last = last - 1
        end
        if last > 0 then
            if #out > 0 then
                out[#out + 1] = false
            end
            for i = 1, last do
                local c = cells[i]
                local box
                local before, after = cells[i - 1], cells[i + 1]
                if c.from then
                    -- The cell the pen steps by: to the next character's ink, or GAP past its own before a space
                    -- or at the row's end.
                    local to = after and after.from and after.ch ~= "\u{3000}" and after.from - 1 or c.to + GAP
                    box = { c.line, c.from, to - c.from + 1 }
                elseif c.ch == "\u{3000}" then
                    -- A space fills the rest of the way to the next character.
                    local x = before and before.to and before.to + 1 + GAP
                        or (after and after.from and after.from - SPACE_W) or 0
                    local to = after and after.from or x + SPACE_W
                    box = { c.line, x, math.max(1, to - x) }
                else
                    return nil
                end
                for _ in utf8.codes(c.ch) do
                    out[#out + 1] = box
                end
            end
        end
    end
    return out
end

local function say()
    local keys = {}
    for row in pairs(rows) do
        keys[#keys + 1] = row
    end
    table.sort(keys)
    local out = {}
    for _, row in ipairs(keys) do
        local chars = {}
        for i, c in ipairs(rows[row]) do
            chars[i] = c.ch
        end
        local line = table.concat(chars)
        while line:sub(-3) == "\u{3000}" do -- every trailing full-width blank (a pattern's + repeats a byte)
            line = line:sub(1, -4)
        end
        if line ~= "" then
            out[#out + 1] = line
        end
    end
    said = true
    local page = table.concat(out, "\n")
    -- A page begun before the script was (a state loaded in the middle of one) isn't whole: not said. Nor
    -- one said already (a blank drawn after it).
    local whole = begun and page:find("%S")
    if whole and page ~= last_page then
        last_page = page
        unplace()
        reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
    end
    standing = whole and page == last_page and boxes_of(keys) or nil
    stood_with = standing and picture and table.concat(text_part(picture)) or nil
    if picture and stood >= STILL then
        lay_out(picture)
    end
end

--- The text's ink (the picture's second plane) on a line of the window's picture: for each column that has
--- some, which of the line's 16 pixel rows.
local function inked(bytes, line)
    local out = {}
    for half = 0, 1 do
        local base = (2 * line + half) * ACROSS * 16
        for tile = 0, ACROSS - 2 do
            for y = 0, 7 do
                local bits = bytes:byte(base + tile * 16 + 2 * y + 2)
                for bit = 0, 7 do
                    if bits & (0x80 >> bit) ~= 0 then
                        local x = tile * 8 + bit
                        out[x] = (out[x] or 0) | (1 << (8 * half + y))
                    end
                end
            end
        end
    end
    return out
end

--- Follows the typing: a character drawn, a page begun, a page standing.
local function follow()
    local at, row, value = mem.u16(AT), mem.u16(ROW), mem.u16(CODE)
    if not at or not row or not value then
        return
    end
    if last_at == nil then
        last_at, last_row, last_value = at, row, value -- where things stand when the script begins
        return
    end
    -- A character is drawn when CODE changes. AT usually moves with it, but may follow a frame later, or not at
    -- all for the character after some (it is drawn where AT stands): such a character's move is pending, and
    -- AT moving with CODE the same is that pending move, or else the same character drawn again (いい).
    local new = false
    if value ~= last_value then
        new = true
        pending = at == last_at and pending + 1 or 0
    elseif at ~= last_at then
        if pending > 0 then
            pending = pending - 1
        else
            new = true
        end
    end
    last_value = value
    -- Frames that add nothing to the page (a menu or a status box drawn meanwhile included) count as standing.
    stood = stood + 1
    if not new then
        last_at = at
    end
    if not new or at < FIRST or at >= LAST or at & 0xF ~= 0 or value & 0x4000 ~= 0 or value & 0x3FF == 0xFF then
        -- No character, or a menu's or a status box's (drawn elsewhere, or a status figure): not the message
        -- window's, and not a place the window's next character is held against.
        if stood >= STILL and not said then
            say()
        end
        return
    end
    -- A page's first character is drawn at its first place; one drawn before the last character begins a new
    -- page too.
    if (row == 1 and at == FIRST) or row < last_row or (row == last_row and at < last_at) then
        if not said then
            say()
        end
        rows, begun, latest = {}, true, nil
    end
    rows[row] = rows[row] or {}
    latest = { ch = marked(value & 0x3FFF), line = (row - 1) // 2 }
    table.insert(rows[row], latest)
    standing = nil
    unplace()
    said = false
    last_at, last_row, stood = at, row, 0
end

reader.on_frame(function()
    local size = ACROSS * TILE_ROWS * 16
    local bytes = mem.read(WINDOW, size)
    if not bytes or #bytes < size then
        return
    end
    local before = picture
    picture = bytes
    follow()
    -- The ink a character adds to its line is its box: the columns with pixels inked there since the last frame.
    if latest and before and before ~= bytes and latest.line < LINES then
        local was, now = inked(before, latest.line), inked(bytes, latest.line)
        for x, rows_inked in pairs(now) do
            if rows_inked & ~(was[x] or 0) ~= 0 then
                latest.from = math.min(latest.from or x, x)
                latest.to = math.max(latest.to or x, x)
            end
        end
    end
    if not placed and standing and stood_with == table.concat(text_part(bytes)) then
        lay_out(bytes) -- the page's picture is back (a menu or a status box drawn over it gone)
    elseif placed then
        local part = text_part(bytes)
        if table.concat(part) ~= shown_now then
            unplace() -- the picture changed
        else
            local place = window_place(part)
            if not place or place.key ~= placed then
                lay_out(bytes) -- the map shows the window elsewhere, or less of it
            end
        end
    end
end)
