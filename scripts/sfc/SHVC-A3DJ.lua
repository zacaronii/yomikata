-- reader: title 聖剣伝説3 (Seiken Densetsu 3)
-- reader: reads the message window's characters off their pictures once the page stands, each by its picture
-- reader: version SHVC-A3DJ
-- reader: build 8530b0da
-- reader: needs vram
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The script lies packed in the cartridge, and so does the font: no number of a character stands in work RAM.
-- What stands is the window's text drawn as pictures: each character of a page is drawn into a cell of its own,
-- 16x16 pixels (the screen is in its 512-pixel mode), four tiles in video memory (N and N+1 above, N+2 and N+3
-- below; both bit planes alike), the cells from tile 0x100 on in the page's order. The window's tilemap is kept
-- in work RAM too (MAP on, rows of 32 entries): each character a cell's top-left tile there (with FLAGS), its
-- bottom half on the row below. The map stays behind when the window closes; two bytes (OPEN) say it is up. Found in snaps of the arena's first two lines, the picture matched tile by tile.
--
-- So a page is read off the map, row by row and left to right, each cell's picture known by the dictionary
-- beside this script (lib/glyphs.lua: pictures read in play, each against its page). A picture it hasn't got
-- comes out as U+FFFD and is logged for `yomikata unread`. A page is said once its cells have stood the same
-- STILL frames with no line being loaded (LOADING holds the line the game is loading, blanks when none is). A page
-- that waits for a button partway is said up to the wait, then whole.
--
-- Some katakana and kanji are one picture in this font (ー and 一, カ and 力, ロ and 口, エ and 工, ニ and 二, ハ and
-- 八, タ and 夕, ト and 卜; ヘ and へ, ベ and べ, ペ and ぺ too). The dictionary names the katakana, and the neighbours
-- choose: beside katakana (or another of them) it stays so, otherwise it is the kanji (or the hiragana); ー after
-- any kana stays ー.
--
-- Where a character is drawn. The window is a band of the screen that the game cuts out with HDMA: a table at BAND (a
-- line count and a pointer for each stretch of lines, from the picture's top) gives, for the stretch that repeats,
-- the layer's scroll a line, four bytes a line (across, then down). The band moves (its first line and its scroll
-- down were 38 and 0x59 for a window of one row, 15 and 0x70 for one of three), and a map row r stands on the picture
-- at 8r + ORIGIN_Y less the scroll down, a column c at 16c + ORIGIN_X across a picture of 512: the origins measured
-- off 46 frames with text, both bands, every cell's ink where its tiles put it; measured, not worked out from memory.
-- The scroll across was 0 in all of them: another is taken off as it is, unchecked. A cell has a box while its map
-- entry still holds its tile, the window is open, and its row lies inside the band; on a picture of 256 the boxes are
-- halved across. A page is said whole, so the text said last is all there is to point at: nothing comes as `earlier`.
--
-- Not covered: menus, the ring menu, names entered, the prologue's scrolling text, battle numbers.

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
local MAP, ROWS, ACROSS = 0x7E3C00, 32, 32
local FIRST, LAST = 0x100, 0x300 -- the cells' tiles (a line's 30 cells on from 0x100, 0x178 and 0x1F0)
local FLAGS = 0x3000 -- a text cell's entry: in front, its palette (other pictures use these tiles too)
local OPEN = { 0x7E3146, 0x7E314C } -- both 1 while the message window is up (its map stays behind when it closes)
local LOADING, LOADING_SIZE = 0x7E3082, 0x3E -- the line being loaded: blanks (0x0020) when none is
local STILL = 30
local BAND = 0x7FE710 -- the window band's HDMA table: a count and a pointer a stretch of lines (bank 0x7F)
local ORIGIN_X, ORIGIN_Y, PICTURE = 4, 60, { 512, 224 }

-- The build: the cartridge's own header (its title, and its checksum with its complement), the cartridge being at
-- 0xC00000 on (HiROM).
if mem.read(0xC0FFC0, 16) ~= "SeikenDensetsu3 " or mem.read(0xC0FFDC, 4) ~= "\x10\xE6\xEF\x19" then
    error("this script is for another build of the game", 0)
end

local glyphs = require("lib.glyphs")
local source = reader.data("glyphs")
local dictionary = glyphs.open(source or "")
local vram = mem.region("vram")

--- A cell's picture, rows from the top, two bytes a row (the first plane).
local function picture(tile)
    local out = {}
    for half = 0, 1 do
        local left = vram.read((tile + 2 * half) * 16, 16)
        local right = vram.read((tile + 2 * half + 1) * 16, 16)
        if not left or not right or #left < 16 or #right < 16 then
            return nil
        end
        for y = 0, 7 do
            out[#out + 1] = left:sub(2 * y + 1, 2 * y + 1) .. right:sub(2 * y + 1, 2 * y + 1)
        end
    end
    return table.concat(out)
end

--- The window's rows: for each map row with cells, the cells' tiles in order (false for a blank between two), with
--- the row's number in the map as `row` and each cell's column in `columns`.
local function cells()
    local map = mem.read(MAP, ROWS * ACROSS * 2)
    if not map or #map < ROWS * ACROSS * 2 then
        return nil
    end
    local rows = {}
    for r = 0, ROWS - 1 do
        local row, columns = { row = r }, {}
        for c = 0, ACROSS - 1 do
            local at = 2 * (r * ACROSS + c) + 1
            local entry = map:byte(at) + 256 * map:byte(at + 1)
            local tile = entry & 0x3FF
            if entry & 0xFC00 == FLAGS and tile >= FIRST and tile < LAST and tile % 4 == 0 then
                row[#row + 1], columns[#row + 1] = tile, c
            elseif tile == 0x3F and #row > 0 then
                row[#row + 1], columns[#row + 1] = false, c -- a blank between characters
            end
        end
        while #row > 0 and row[#row] == false do
            row[#row], columns[#row] = nil, nil
        end
        row.columns = columns
        if #row > 0 then
            rows[#rows + 1] = row
        end
    end
    return rows
end

-- The pictures shared by a katakana and another character: the other, where the neighbours aren't katakana.
local SHARED = { ["ー"] = "一", ["カ"] = "力", ["ロ"] = "口", ["エ"] = "工", ["ニ"] = "二", ["ハ"] = "八",
                 ["タ"] = "夕", ["ト"] = "卜", ["ヘ"] = "へ", ["ベ"] = "べ", ["ペ"] = "ぺ" }

local function katakana(ch) -- a look-alike counts too: ロ beside ー
    local c = ch and utf8.codepoint(ch)
    return c and ((c >= 0x30A1 and c <= 0x30FA) or c == 0x30FC)
end

local function kana(ch)
    local c = ch and utf8.codepoint(ch)
    return c and c >= 0x3041 and c <= 0x30FC
end

--- A row's characters with the shared pictures chosen by their neighbours.
local function chosen(chars)
    local out = {}
    for i, ch in ipairs(chars) do
        local other = SHARED[ch]
        if other and not (katakana(chars[i - 1]) or katakana(chars[i + 1])
                          or (ch == "ー" and kana(chars[i - 1]))) then
            ch = other
        end
        out[i] = ch
    end
    return out
end

local said, before, stood = nil, nil, 0
-- The page said last: for each of its characters, the map row and column of its cell and the tile it showed (nil for
-- a line break). Then the boxes as reported.
local placed, reported = nil, nil

--- The window's band: its first line, how many lines, and the layer's scroll across and down there; nil without one.
local function band()
    local table_ = mem.read(BAND, 30)
    if not table_ or #table_ < 30 then
        return nil
    end
    local line, at = 0, 1
    while at + 2 <= #table_ do
        local count = table_:byte(at)
        if count == 0 then
            return nil
        end
        if count & 0x80 ~= 0 then
            local data = mem.read(0x7F0000 + table_:byte(at + 1) + 256 * table_:byte(at + 2), 4)
            if not data or #data < 4 then
                return nil
            end
            local across, down = string.unpack("<i2 i2", data)
            return line, count & 0x7F, across, down
        end
        line, at = line + count, at + 3
    end
    return nil
end

--- Closes the layout: the page said last isn't shown any more.
local function unplace()
    if reported then
        reader.layout("message", nil)
    end
    placed, reported = nil, nil
end

--- Reports where the page said last is drawn, when that has changed.
local function lay_out()
    local first, lines, across, down = band()
    local map = mem.read(MAP, ROWS * ACROSS * 2)
    if not first or not map or #map < ROWS * ACROSS * 2 then
        unplace()
        return
    end
    local width = reader.picture() or PICTURE[1]
    local scale = width / PICTURE[1]
    local glyphs, key = {}, { width }
    for i, cell in ipairs(placed) do
        local box = false
        if cell.tile then
            local at = 2 * (cell.row * ACROSS + cell.column) + 1
            local x = 16 * cell.column + ORIGIN_X - across
            local y = 8 * cell.row + ORIGIN_Y - down
            if (map:byte(at) + 256 * map:byte(at + 1)) == FLAGS | cell.tile and y >= first and y + 16 <= first + lines then
                box = { x * scale, y, 16 * scale, 16 }
            end
        end
        glyphs[i] = box
        key[#key + 1] = box and box[1] .. "," .. box[2] or "-"
    end
    local box = { 0, first, width, lines }
    key = table.concat(box, ",") .. ":" .. table.concat(key, " ")
    if key ~= reported then
        reported = key
        reader.layout("message", { space = { width, PICTURE[2] }, box = box, glyphs = glyphs })
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood = nil, nil, 0
    placed, reported = nil, nil
end)

reader.on_frame(function()
    local open = mem.u8(OPEN[1]) == 1 and mem.u8(OPEN[2]) == 1
    local loading = mem.read(LOADING, LOADING_SIZE)
    local idle = loading and loading == string.rep("\x20\x00", LOADING_SIZE // 2)
    if placed and not idle then
        unplace() -- the next line is loading: the page said is giving way, its cells' tiles to the next one's
    end
    if placed and not open then
        unplace()
    elseif placed then
        lay_out()
    end
    local rows = idle and open and cells()
    if not rows or #rows == 0 then
        before = nil
        return
    end
    local lines, keys, cells_of = {}, {}, {}
    for _, row in ipairs(rows) do
        local chars, hashes = {}, {}
        for _, tile in ipairs(row) do
            if tile then
                local pic = picture(tile)
                if not pic then
                    before = nil
                    return
                end
                local ch, hash = dictionary:read(pic, 16, 16, 1)
                chars[#chars + 1] = ch or "\u{FFFD}"
                hashes[#hashes + 1] = hash
                keys[#keys + 1] = hash
            else
                chars[#chars + 1] = "\u{3000}"
                hashes[#hashes + 1] = false
                keys[#keys + 1] = "_"
            end
        end
        dictionary:line(hashes)
        local kept = chosen(chars)
        local first, last = 1, #kept
        while first <= last and kept[first] == "\u{3000}" do
            first = first + 1
        end
        while last >= first and kept[last] == "\u{3000}" do
            last = last - 1
        end
        if #lines > 0 then
            cells_of[#cells_of + 1] = {} -- the line break
        end
        for n = first, last do
            -- A character the dictionary gives as more than one code point has a box for each.
            for _ in utf8.codes(kept[n]) do
                cells_of[#cells_of + 1] = { row = row.row, column = row.columns[n], tile = row[n] or nil }
            end
        end
        lines[#lines + 1] = table.concat(kept, "", first, last)
    end
    local key = table.concat(keys, " ")
    stood = key == before and stood + 1 or 0
    before = key
    if stood ~= STILL then
        return
    end
    local page = table.concat(lines, "\n")
    if page:find("%S") then
        if said ~= key then
            reader.emit{ text = page, channel = "dialogue", id = text.hash(key), window = "message" }
        end
        -- Placed whenever a page stands, said before or not: one shown again (the window shut and opened on it,
        -- or a line loaded over it and the page drawn anew) gets its boxes back.
        placed, reported = cells_of, nil
        lay_out()
    end
    said = key
end)
