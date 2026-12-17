-- reader: title ドラゴンクエストIII そして伝説へ… (Dragon Quest III, Game Boy Color)
-- reader: reads a message window's text from the cartridge, a page for each wait
-- reader: version CGB-BD3J
-- reader: build b70423cf
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game's text lies in the cartridge as it is and is drawn from there, a character a frame: nothing is
-- copied into work RAM. Two bytes there say where: BANK, the cartridge's bank, and AT, the address in it
-- (0x4000-0x7FFF, little-endian). When a page has typed, AT stands just past the code that ends it (it also
-- stands a moment at a row's end, which isn't a page's). So a page is the cartridge's bytes from the code that
-- ended the page before up to AT, said once AT has stood a moment just past an end or a wait.
-- A core shows a script only the banks the game has switched in now, so the cartridge is read whole where the
-- host gives it (0x01000000 on, docs/script-api.md).
--
-- The codes are the game's own, a byte each but for kanji (0xE5 and a byte: the table beside this script):
--   0x24-0x51    hiragana, あ to ん in the order of the fifty sounds (small ones by the table)
--   0x5B-0x88    katakana, ア to ン the same; 0xA7-0xBA が to ぼ, 0xBB-0xCE ガ to ボ
--   0xF7 and 0xFF the end of a message, 0xFA a wait, 0xF0 and 0xF1 a new row, 0xDB a space; 0xF9 n a name kept
--   in work RAM (0x40 the hero's, 0x00 the true name given in the opening), 0xFC n; the signs and kanji by the table
--
-- The yes/no box after a question is read off its tiles (lib/gbtiles.lua) through a dictionary of their pictures
-- beside this script, with its cursor; it is at one place on the screen. Needs the host's `vram` for that.
--
-- Where it shows. The message window is a band of the screen the game sets apart line by line: a handler of the
-- LCD's STAT interrupt (from 0x03FA) points the background at the map at 0x9C00 from line TOP_AT's byte down, and
-- scrolls it so the band shows that map's row 18 (the frame's top) for 7 lines, then the text's rows from 20 on,
-- scrolled up by SCROLL's byte, for 23 lines or 31 (TALL's bit 3), then row 19 (the frame's bottom) for 7. The
-- text's lines are two map rows each, a character 8 by 16 in two tiles stacked, 18 cells from column 1, at x 8 a
-- column. The window shows while TOP_AT's byte is on the screen (0xFF when there's none). A page said is laid out
-- where the band shows its lines whole when the tiles' ink agrees with it, read from the host's video memory: its
-- last rows on the band's last inked lines, characters inked, spaces and the cells after a row's end blank; a row
-- of the page before still showing above it is laid out as earlier. A box is the pen's cell, 8 by 16, less its
-- 16th row, 8 by 15: the band ends a line short of the second line's cell, its 16th row under the frame's bottom,
-- and that row is always blank (the ink is in rows 1 to 11), so every line's box is the same. Laid out once the
-- window has stood a frame; closed when it moves, scrolls or changes, or goes. The picture is the console's 160 by
-- 144 (the game is for the Color alone); another size gets no layout.
--
-- Not covered: who speaks, other menus,
-- fights, the names of companions (0xF9 with other numbers comes out as U+FFFD); a sign or kanji the table hasn't
-- got comes out as U+FFFD. A page the game types while no window shows (a byte says so, at a place's entrance)
-- is said once one shows, if it still stands; one passed by before that isn't said.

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
__module["lib.glyphs"] = function()
-- A dictionary of glyph pictures (docs/script-api.md, "Files"): for a game that brings its characters as
-- pictures and numbers them anew in every scene, so that a code says nothing. A picture is known by
-- text.hash of its bytes, and the file `<id>.glyphs` beside the script says which character each hash is.
--
-- A picture the file hasn't got is logged once, as
--     glyph <HASH> <width>x<height>x<bits> <the picture's bytes in hex>
-- which is all `yomikata unread` needs to draw it for reading (docs/harness.md, "A game's own font"). For
-- that the bytes hashed are the picture's rows from the top, each a whole number of bytes, a pixel `bits`
-- bits, the leftmost in a byte's high bits. A game that keeps its pictures otherwise has them repacked by
-- its script first.
--
-- A glyph is read surest in its sentence. So a script may also say which pictures made up a row of text
-- that had one without a reading, and that is logged once too, as
--     glyph-line <HASH> <HASH> _ =<characters> <HASH> …
-- a hash for each picture in order, "_" for a space, and "=" before characters the script knows by code:
-- `yomikata unread` then draws the row whole.
--
-- Some pictures a game draws where its glyphs go aren't text: a menu's cursor, a prompt's arrow, a decoration.
-- The file names those on lines of their own,
--     # not text: <HASH> <HASH> …
-- (a comment to anything else that reads the file), and `dictionary:text(picture)` says false for them, so a
-- script leaves them out of a page; a page of nothing else is no page.

local glyphs = {}

--- Reads a dictionary's text (the file a script asks reader.data for): a picture's hash -> its character.
function glyphs.parse(source)
    local known = {}
    for line in (source or ""):gmatch("[^\r\n]+") do
        local hash, character = line:match("^(%x+)=(.+)$")
        if hash then
            known[hash:upper()] = character
        end
    end
    return known
end

--- The hashes the file says aren't text (`# not text:` lines), as a set.
function glyphs.not_text(source)
    local out = {}
    for line in (source or ""):gmatch("[^\r\n]+") do
        local list = line:match("^#%s*not text:%s*(.+)$")
        for word in (list or ""):gmatch("%S+") do
            if word:find("^%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x$") then      -- a hash; anything after it is a note
                out[word:upper()] = true
            end
        end
    end
    return out
end

--- A dictionary to ask: `dictionary:read(picture, width, height, bits)` gives the picture's character, or nil
--- (and logs the picture, the first time it is asked for), and its hash; `dictionary:text(picture)` whether the
--- picture may be text at all (false for one the file says isn't).
function glyphs.open(source)
    local dictionary = { known = glyphs.parse(source), not_text = glyphs.not_text(source), logged = {} }

    function dictionary:text(picture)
        return not self.not_text[text.hash(picture):upper()]
    end

    function dictionary:read(picture, width, height, bits)
        local hash = text.hash(picture):upper()
        local character = self.known[hash]
        if not character and not self.logged[hash] then
            self.logged[hash] = true
            reader.log(string.format("glyph %s %dx%dx%d %s", hash, width, height, bits,
                (picture:gsub(".", function(c)
                    return string.format("%02x", c:byte())
                end))))
        end
        return character, hash
    end

    --- A row of text the script has read, as the hashes `read` gave for its pictures in order; false for a
    --- space, and for what the script knows by code, not by picture, the characters themselves (without
    --- spaces). Logged once, if the dictionary lacks one of the pictures.
    function dictionary:line(hashes)
        local marks, lacking = {}, false
        for i, hash in ipairs(hashes) do
            if hash and not hash:find("^%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x$") then
                marks[i] = "=" .. hash
            else
                marks[i] = hash or "_"
                lacking = lacking or (hash and not self.known[hash])
            end
        end
        local row = table.concat(marks, " ")
        if lacking and not self.logged[row] then
            self.logged[row] = true
            reader.log("glyph-line " .. row)
        end
    end

    return dictionary
end

return glyphs
end
__module["lib.gbtiles"] = function()
-- A Game Boy's (or Game Boy Color's) picture as its tile maps lay it out, read from video memory (the script's
-- `vram` region: bank 0 from 0x0000, a Color's bank 1 from 0x2000): what a script reads where a game draws a
-- menu or a box from tiles and no text of it is anywhere else. A cell's picture comes out in the form
-- lib/glyphs.lua hashes, so that a dictionary says which character it is.

local gbtiles = {}

--- The picture of the cell at column `x`, row `y` (from 0, 32 a row) of the tile map at `map` (0x1800 or
--- 0x1C00 in video memory): its 8 rows from the top, 2 bits a pixel, the leftmost pixel in a byte's high bits
--- (16 bytes), with the cell's flips done. `signed` for a game whose tile numbers count from 0x1000 as signed
--- bytes (0x8800 addressing), else from 0. On a Game Boy Color the cell's attributes (at map + 0x2000) choose
--- the tile's bank. Nil when the region can't be read there. The second result is true for a blank cell: every
--- pixel the same.
function gbtiles.cell(vram, map, x, y, signed)
    local at = map + y * 32 + x
    local number, attributes = vram.u8(at), vram.u8(0x2000 + at) or 0
    if not number then
        return nil
    end
    local index = signed and (number < 128 and number or number - 256) or number
    local bytes = vram.read(0x2000 * ((attributes >> 3) & 1) + (signed and 0x1000 or 0) + 16 * index, 16)
    if not bytes or #bytes < 16 then
        return nil
    end
    local rows, blank, first = {}, true, nil
    for row = 0, 7 do
        local source = (attributes & 0x40 ~= 0) and 7 - row or row  -- flipped top to bottom
        local low, high = bytes:byte(2 * source + 1), bytes:byte(2 * source + 2)
        local value = 0
        for px = 0, 7 do
            local bit = (attributes & 0x20 ~= 0) and px or 7 - px      -- flipped left to right
            local pixel = (((high >> bit) & 1) << 1) | ((low >> bit) & 1)
            first = first or pixel
            blank = blank and pixel == first
            value = value << 2 | pixel
        end
        rows[#rows + 1] = string.char(value >> 8, value & 0xFF)
    end
    return table.concat(rows), blank
end

return gbtiles
end
local BANK, AT = 0xC206, 0xC207
local CART = 0x01000000                 -- the cartridge, whole, where the host gives it
local NAMES = { [0x40] = { 0xC55A, 4 },  -- a name by its number: where it is, how long at most (it ends at 0 or 0xF0)
                [0x00] = { 0xC301, 10 } } -- the hero's (four characters); the true name given in the opening
local STILL = 4                         -- frames AT stands before a page is said
local HIDDEN = 0xCDBA                   -- byte: 1 while a page may be typed with no window shown (a place's entrance)
local MOST = 400                        -- bytes of a page looked back through
local END, END2, WAIT, ROW, ROW2, SPACE, NAME, KANJI = 0xF7, 0xFF, 0xFA, 0xF1, 0xF0, 0xDB, 0xF9, 0xE5
local ENDS = { [END] = true, [END2] = true, [WAIT] = true }
local ARGS = { [0xF9] = 1, [0xFC] = 1, [0xE5] = 1 }
local TOP_AT, SCROLL, TALL = 0xC217, 0xC216, 0xC205 -- bytes: the band's top line, its text's scroll, its height
local TEXT_MAP, FIRST_ROW, ACROSS = 0x1C00, 20, 18    -- the text's map, its first row, the cells of a line
local CELL = 15                                       -- a box's height: the pen's 16 less the last row
local HIRAGANA = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
local VOICED = "がぎぐげござじずぜぞだぢづでどばびぶべぼ"

if mem.read(0x0134, 16) ~= "GBDQ3\0\0\0\0\0\0BD3J\xC0" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local glyphs = require("lib.glyphs")
local gbtiles = require("lib.gbtiles")
local source = reader.data("tbl")
if not source then
    error("CGB-BD3J.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars
local dictionary = glyphs.open(reader.data("glyphs"))

-- The yes/no box after a question: its words aren't in the text, the game draws them from tiles of their own.
-- A byte says it is up; it stands at one place of the tile map at 0x1C00, its answers on these rows, with the
-- cursor (a picture the dictionary calls ▶) before the one it is on.
local BOX_UP = 0xC219
local BOX_MAP, BOX_ROWS, BOX_LEFT, BOX_RIGHT = 0x1C00, { 7, 8, 9 }, 27, 30
-- The byte is up for other menus too (a name, a birthday): the box is told by its frame's corners standing
-- there, known by their pictures' hashes (the top left at 26,6, the bottom right at 31,10).
local CORNERS = { { 26, 6, "BEC2F11F82E16D12" }, { 31, 10, "0F55CEA9D92A4BBD" } }
local vram = mem.region("vram")

--- The box's answers as text (a row each) and the cursor's answer from 0; nil when they can't be read.
local function box()
    if not vram then
        return nil
    end
    for _, corner in ipairs(CORNERS) do
        local picture = gbtiles.cell(vram, BOX_MAP, corner[1], corner[2], true)
        if not picture or text.hash(picture):upper() ~= corner[3] then
            return nil
        end
    end
    local answers, cursor = {}, nil
    for _, row in ipairs(BOX_ROWS) do
        local cells = {}
        for x = BOX_LEFT, BOX_RIGHT do
            local picture, blank = gbtiles.cell(vram, BOX_MAP, x, row, true)
            if not picture then
                return nil
            end
            if not blank then
                local character = dictionary:read(picture, 8, 8, 2)
                if not character then
                    return nil -- a picture not known: the box is still being drawn, or holds a word not read yet
                elseif character == "▶" then
                    cursor = #answers
                else
                    cells[#cells + 1] = character
                end
            end
        end
        if #cells > 0 then
            answers[#answers + 1] = table.concat(cells)
        elseif cursor == #answers then
            cursor = nil -- a cursor on a row of nothing isn't on an answer
        end
    end
    return #answers > 0 and table.concat(answers, "\n") or nil, cursor
end

local function nth(list, n) -- the nth character (from 0) of a UTF-8 string, or nil
    local from = utf8.offset(list, n + 1)
    local to = from and utf8.offset(list, n + 2)
    return to and list:sub(from, to - 1) or nil
end

--- A one-byte code's character, by the order of the kana or by the table; nil for one neither has.
local function character(code)
    local ch = characters[string.char(code)]
    if ch then
        return ch
    elseif code >= 0x24 and code <= 0x51 then
        return nth(HIRAGANA, code - 0x24)
    elseif code >= 0x5B and code <= 0x88 then
        local h = nth(HIRAGANA, code - 0x5B)
        return h and utf8.char(utf8.codepoint(h) + 0x60)
    elseif code >= 0xA7 and code <= 0xBA then
        return nth(VOICED, code - 0xA7)
    elseif code >= 0xBB and code <= 0xCE then
        local h = nth(VOICED, code - 0xBB)
        return h and utf8.char(utf8.codepoint(h) + 0x60)
    end
    return nil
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
        elseif b == NAME and i < #bytes then
            local where = NAMES[bytes:byte(i + 1)]
            out[#out + 1] = where and name(mem.read(where[1], where[2]) or "") or "\u{FFFD}"
        elseif b == ROW or b == ROW2 then
            if #out > 0 then
                out[#out + 1] = "\n"
            end
        elseif b == SPACE then
            out[#out + 1] = "\u{3000}"
        elseif b < 0xE0 then
            out[#out + 1] = character(b) or "\u{FFFD}"
        end
        i = i + 1 + (ARGS[b] or 0)
    end
    local shown = table.concat(out):gsub("\n+$", "")
    return shown
end

local before, stood, said, warned, offered = nil, 0, nil, false, nil
local page
local standing, placed, last_key -- the said page, whether it is laid out, the window a frame ago
local before_page, before_seq     -- the page said before it, and what reader.emit gave it
local last_seq                    -- what reader.emit gave the said page

reader.on_state_loaded(function()
    reader.forget()
    before, stood, said, offered = nil, 0, nil, nil
    standing, placed, last_key = nil, nil, nil
    before_page, before_seq, last_seq = nil, nil, nil
end)

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

--- A map cell's 64 colours (0-3): its tile from 0x9000 on (signed, as the band's LCDC has it), bank and flips by
--- its attributes.
local function pixels(tile, attributes)
    local at = 0x1000 + (tile < 128 and tile or tile - 256) * 16 + (attributes & 0x08 ~= 0 and 0x2000 or 0)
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

--- The band as it shows: its top and bottom lines, and its text's lines shown whole, top to bottom, each with its
--- screen line and whether each cell is inked ("1") or not ("0"); nil when there is no window.
local function window()
    local top, scroll, tall = mem.u8(TOP_AT), mem.u8(SCROLL), mem.u8(TALL)
    if not vram or not top or not scroll or not tall or top >= 144 then
        return nil
    end
    local map, attributes = vram.read(TEXT_MAP, 0x400) or "", vram.read(0x2000 + TEXT_MAP, 0x400) or ""
    if #map < 0x400 or #attributes < 0x400 then
        return nil
    end
    local from, to = top + 7, top + 7 + 0x17 + (tall & 0x08) -- the text's lines: from, up to (not with) to
    local lines = {}
    for k = 0, 5 do
        local row = FIRST_ROW + 2 * k
        local y = from + (8 * row - 8 * FIRST_ROW - scroll) % 256
        if y >= from and y + CELL <= math.min(to, 144) then -- whole but for its last row (always blank)
            lines[#lines + 1] = { row = row, y = y, height = CELL }
        end
    end
    local cells, counts = {}, {}
    for j, line in ipairs(lines) do
        cells[j] = {}
        for col = 1, ACROSS do
            local colours = {}
            for half = 0, 1 do
                local at = 32 * ((line.row + half) % 32) + col + 1
                for _, c in ipairs(pixels(map:byte(at), attributes:byte(at))) do
                    colours[#colours + 1] = c
                    counts[c] = (counts[c] or 0) + 1
                end
            end
            cells[j][col] = colours
        end
    end
    local ground, most = 0, -1
    for c, n in pairs(counts) do
        if n > most then
            ground, most = c, n
        end
    end
    for j, line in ipairs(lines) do
        local marks = {}
        for col = 1, ACROSS do
            local inked = false
            for _, c in ipairs(cells[j][col]) do
                if c ~= ground then
                    inked = true
                    break
                end
            end
            marks[col] = inked and "1" or "0"
        end
        line.ink = table.concat(marks)
    end
    return { top = top, bottom = math.min(144, to + 7), scroll = scroll, lines = lines }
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

local function rows_of(page_text)
    local out = {}
    for row in (page_text .. "\n"):gmatch("(.-)\n") do
        out[#out + 1] = row
    end
    return out
end

--- Each row's boxes, a false between rows and for a row not shown; `on` gives a row's line.
local function glyphs_of(rows, on)
    local glyphs = {}
    for r, row in ipairs(rows) do
        if r > 1 then
            glyphs[#glyphs + 1] = false
        end
        local col = 0
        for _ in row:gmatch(utf8.charpattern) do
            col = col + 1
            local line = on[r]
            glyphs[#glyphs + 1] = line and { 8 * col, line.y, 8, line.height } or false
        end
    end
    return glyphs
end

--- Lays the said page out over the band, if its lines show it: the page's last row on a line with only blank
--- lines below it, the rows before it on the lines above as far as the page and the band go.
local function place(shown)
    local width, height = reader.picture()
    if width ~= 160 or height ~= 144 then
        return
    end
    local rows, lines = rows_of(standing), shown.lines
    local n, blank = #rows, string.rep("0", ACROSS)
    for j = #lines, 1, -1 do
        local fits = ink_of(rows[n]) == lines[j].ink and lines[j].ink ~= blank
        for below = j + 1, #lines do
            fits = fits and lines[below].ink == blank
        end
        if fits then
            local on, first = {}, j
            for k = 0, j - 1 do
                local r = n - k
                if r < 1 or ink_of(rows[r]) ~= lines[j - k].ink then
                    break
                end
                on[r], first = lines[j - k], j - k
            end
            local layout = { space = { width, height }, box = { 0, shown.top, 160, shown.bottom - shown.top },
                             glyphs = glyphs_of(rows, on) }
            -- Lines above the page's: the last rows of the page said before it, if they show there.
            if first > 1 and before_page and before_seq then
                local earlier, at, any = rows_of(before_page), {}, false
                local m = #earlier
                for k = 1, first - 1 do
                    local r = m - k + 1
                    if r < 1 or ink_of(earlier[r]) ~= lines[first - k].ink then
                        break
                    end
                    at[r], any = lines[first - k], true
                end
                if any then
                    layout.earlier = { { seq = before_seq, glyphs = glyphs_of(earlier, at) } }
                end
            end
            reader.layout("message", layout)
            placed = true
            return
        end
    end
end

--- Each frame: the band as it shows, laid out over once it has stood a frame with the said page in it.
local function follow()
    local shown = window()
    local key
    if shown then
        local width, height = reader.picture()
        local parts = { shown.top, shown.bottom, shown.scroll, width or 0, height or 0 }
        for _, line in ipairs(shown.lines) do
            parts[#parts + 1] = line.row .. ":" .. line.ink
        end
        key = table.concat(parts, ",")
    end
    if key ~= last_key then
        unplace() -- the window moved, scrolled, changed or went
    end
    if standing and not placed and shown and key == last_key then
        place(shown)
    end
    last_key = key
end

--- The yes/no box: its answers said once it is up and the question's page has been said.
local function choices()
    if mem.u8(BOX_UP) == 1 and stood >= STILL and said == before then
        local answers, cursor = box()
        if answers and answers ~= offered then
            offered = answers
            reader.emit{ text = answers, channel = "choice", id = text.hash("box" .. answers) }
        end
        reader.cursor(answers and cursor or nil)
    elseif offered and mem.u8(BOX_UP) ~= 1 then
        offered = nil
        reader.cursor(nil)
    end
end

reader.on_frame(function()
    page()
    choices()
    follow()
end)

page = function()
    local bank, at = mem.u8(BANK), mem.u16(AT)
    if not bank or not at or at < 0x4000 or at > 0x7FFF or bank == 0 then
        return
    end
    local place = bank * 0x4000 + (at - 0x4000)
    stood = place == before and stood + 1 or 0
    before = place
    if stood < STILL or said == place or mem.u8(HIDDEN) == 1 then
        return -- not standing yet, said, or typed while no window shows (said once one does, if it still stands)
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
    -- From AT back over the codes that end this page, then back to the code that ended the page before. The
    -- look back stops on any byte that could be the second of a kanji or an argument: a page starts after an
    -- end or a wait.
    local last = #bytes
    if not ENDS[bytes:byte(last)] then
        return -- AT stands at a row's end or a pause: the page isn't whole
    end
    while last > 0 and ENDS[bytes:byte(last)] do
        last = last - 1
    end
    local first = last
    while first > 1 and not ENDS[bytes:byte(first - 1)] do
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
