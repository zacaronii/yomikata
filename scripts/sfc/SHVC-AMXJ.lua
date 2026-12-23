-- reader: title 真・女神転生if... (Shin Megami Tensei if..., Super Famicom)
-- reader: reads the message window's rows off its pixels once the page stands, each glyph by its picture
-- reader: version SHVC-AMXJ
-- reader: build 91ae6c0b
-- reader: no hooks

-- How the game keeps what it shows.
--
-- Unlike Shin Megami Tensei II (games/sfc/SFC-819B137D.lua), this game keeps no number of a character it draws:
-- the script lies packed in the cartridge, and each character is drawn straight into the message window's
-- picture in work RAM, WINDOW on: 24 tiles across (192 pixels), tiles of 2 bits a pixel (as the Super Famicom
-- keeps them), the window's colour 1 and the text's 2 and 3. A row of text is 16 pixels, its glyphs the top 12,
-- three rows to a page. The font is proportional (each glyph as wide as its ink), and a kana's voicing mark is a
-- glyph of its own drawn over it (゛ on the kana's last column, ゜ a little after it): where the mark stands apart
-- from its kana, the two are joined into one character.
--
-- So the rows are read off the picture (lib/cells.lua): from each glyph's first column with ink, the widest
-- picture the dictionary beside this script has. The dictionary is the game's own font, out of the cartridge
-- (`yomikata rom-font --glyphs`), with the characters of tables/sfc/SHVC-AMXJ.tbl: digits, letters and kana by the
-- font's order (Shin Megami Tensei's: kana in the order of the fifty sounds), the voiced ones with their mark, and
-- signs and kanji read in play. A glyph it hasn't got comes out as U+FFFD and is logged for `yomikata unread`. A gap of SPACE
-- blank columns or more is a space.
--
-- A page is said once the window's picture has stood the same for STILL frames, with some text in it; each page
-- once, until another comes. The prompt's arrow is drawn into the window's last tile column, at the first row's
-- end, and blinks: that column is left out, of the text and of what has to stand.
--
-- Where it is drawn: the window's tiles lie together in video memory (the region `vram`), the first of them FIRST,
-- and the screen's tile map at MAP shows them 24 a row; where the map holds FIRST is the window's place, looked
-- for each time a page stands, and the map's rows that hold the window's tiles, with those tiles (at TILES) the
-- picture the script read, say which of its rows show (a question shows the first alone; a menu leaves the
-- picture in work RAM without copying it, and shows none). A glyph's box is where the script cut it out of the picture, 12 pixels high; a
-- space's, its share of the gap. The game scrolls that layer up by LIFT pixels, the same on every screen seen, and
-- no memory was found keeping it: that much is fixed here. The window shows only while the game's copy of the
-- screen's mode (MODE) is 9, as on every story screen seen; the notice before the title, drawn in another mode
-- through the same map, has no layout. The boxes go when the picture changes or the map stops
-- showing the window. Where the host gives no video memory, there is no layout.
--
-- Not covered: who speaks but where the game writes it into the text, menus and choices (drawn elsewhere), the
-- name entry, fights' messages, the screens before the story.
--
-- Offset evidence unavailable (2026-12-22 review): whether the boxes sit a part of a cell off their glyphs
-- can't be measured again: its pull request's snaps are gone, and the script lays nothing out on the kept
-- regression snaps.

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
__module["lib.cells"] = function()
-- Glyph cells out of a picture a game draws its text into: tiles of 1, 2 or 4 bits a pixel (as a Super Famicom or
-- a Game Boy keeps them, or packed rows of a bit a pixel), laid out some tiles a row. For a game that keeps no code
-- of what it shows, only the pixels: each cell is cut out and known by its picture, in the dictionary that
-- lib/glyphs.lua reads (`<id>.glyphs` beside the script, made from the game's own font with `yomikata rom-font
-- --glyphs`, or read off what was logged with `yomikata unread`).
--
-- A cell's picture is what lib/glyphs.lua hashes: its rows from the top, a bit a pixel (ink or not), each row a
-- whole number of bytes, the leftmost pixel in a byte's high bits. Cells are cut on a fixed grid, or, for a
-- proportional font, one after another along a row: from the first column with ink, the widest picture of the
-- dictionary's widths that it has is taken; where none fits, the cell runs to the next blank column and is logged.

local cells = {}

-- Bytes a tile, and how its planes lie: two bits a pixel as a pair of bytes a row (Super Famicom, Game Boy); four
-- as two such halves, planes 0-1 then 2-3; a bit a pixel as a byte a row.
local FORMS = {
    snes2 = { size = 16, bits = 2 }, gb2 = { size = 16, bits = 2 },
    snes4 = { size = 32, bits = 4 }, bits1 = { size = 8, bits = 1 },
}

--- A picture over `bytes`: tiles of `form` (snes2, snes4, gb2 or bits1), `across` tiles a row. Gives an object with
--- width, height and value(x, y), the pixel's value (0 to 3, or 15); nil where `bytes` ends.
function cells.picture(bytes, form, across)
    local f = FORMS[form]
    if not f then
        error("cells.picture: form is snes2, snes4, gb2 or bits1", 2)
    end
    local tiles = #bytes // f.size
    local pic = { width = across * 8, height = (tiles + across - 1) // across * 8 }

    function pic.value(x, y)
        if x < 0 or y < 0 or x >= pic.width or y >= pic.height then
            return nil
        end
        local tile = (y // 8) * across + x // 8
        if tile >= tiles then
            return nil
        end
        local at, row, bit = tile * f.size, y % 8, 7 - x % 8
        if f.bits == 1 then
            return (bytes:byte(at + row + 1) >> bit) & 1
        end
        local value = ((bytes:byte(at + 2 * row + 1) >> bit) & 1) | (((bytes:byte(at + 2 * row + 2) >> bit) & 1) << 1)
        if f.bits == 4 then
            value = value | (((bytes:byte(at + 16 + 2 * row + 1) >> bit) & 1) << 2)
                          | (((bytes:byte(at + 16 + 2 * row + 2) >> bit) & 1) << 3)
        end
        return value
    end

    --- The 8 pixels of tile column `tx` on row `y` as a byte, the leftmost in the high bit: set where any plane in
    --- `planes` (a bit for each, 1 the first) is set. 0 where `bytes` ends.
    function pic.byte(tx, y, planes)
        local tile = (y // 8) * across + tx
        if y < 0 or tx < 0 or tx >= across or tile >= tiles then
            return 0
        end
        local at, row, out = tile * f.size, y % 8, 0
        if f.bits == 1 then
            return planes & 1 ~= 0 and bytes:byte(at + row + 1) or 0
        end
        if planes & 1 ~= 0 then out = out | bytes:byte(at + 2 * row + 1) end
        if planes & 2 ~= 0 then out = out | bytes:byte(at + 2 * row + 2) end
        if f.bits == 4 then
            if planes & 4 ~= 0 then out = out | bytes:byte(at + 16 + 2 * row + 1) end
            if planes & 8 ~= 0 then out = out | bytes:byte(at + 16 + 2 * row + 2) end
        end
        return out
    end

    return pic
end

--- Ink, by default: any value but 0. A game's own (its window's colour, a shadow) is given as a function of the
--- value, e.g. function(v) return v >= 2 end, or, fastest, as the planes that make ink: a number with a bit for each
--- (2 for "values 2 and 3" at 2 bits a pixel).
local function default_ink(value)
    return value ~= nil and value ~= 0
end

--- The ink of columns x0 to x1 - 1 over rows y to y + h - 1 (h at most 62): for each column, a number with bit r set
--- where row y + r has ink. Read once and kept, so that cutting a row costs a pass over its pixels.
function cells.columns(pic, y, h, x0, x1, ink)
    local cols = {}
    for x = x0, x1 - 1 do
        cols[x] = 0
    end
    if type(ink) == "number" then
        for r = 0, h - 1 do
            for tx = x0 // 8, (x1 - 1) // 8 do
                local b = pic.byte(tx, y + r, ink)
                if b ~= 0 then
                    for px = 0, 7 do
                        local x = tx * 8 + px
                        if x >= x0 and x < x1 and (b >> (7 - px)) & 1 ~= 0 then
                            cols[x] = cols[x] | (1 << r)
                        end
                    end
                end
            end
        end
    else
        ink = ink or default_ink
        for x = x0, x1 - 1 do
            local m = 0
            for r = 0, h - 1 do
                if ink(pic.value(x, y + r)) then
                    m = m | (1 << r)
                end
            end
            cols[x] = m
        end
    end
    return cols
end

--- A cell's picture from column masks (cells.columns): w columns from x, h rows; and whether it is blank.
local function packed(cols, x, w, h)
    local rows, blank = {}, true
    for r = 0, h - 1 do
        local bytes = {}
        for from = 0, w - 1, 8 do
            local byte = 0
            for px = 0, 7 do
                local c = from + px < w and cols[x + from + px] or 0
                byte = byte << 1 | ((c >> r) & 1)
            end
            blank = blank and byte == 0
            bytes[#bytes + 1] = string.char(byte)
        end
        rows[#rows + 1] = table.concat(bytes)
    end
    return table.concat(rows), blank
end

--- Whether column `x` has ink in rows y to y + h - 1.
function cells.inked(pic, x, y, h, ink)
    return cells.columns(pic, y, h, x, x + 1, ink)[x] ~= 0
end

--- The picture of the cell at x, y of w by h pixels, as lib/glyphs.lua hashes one (a bit a pixel), and whether it
--- is blank.
function cells.cell(pic, x, y, w, h, ink)
    return packed(cells.columns(pic, y, h, x, x + w, ink), x, w, h)
end

--- `count` cells of w by h on a fixed grid from x, y, one after another along the row: each { picture, blank }.
function cells.fixed(pic, x, y, w, h, count, ink)
    local out = {}
    for k = 0, count - 1 do
        local picture, blank = cells.cell(pic, x + k * w, y, w, h, ink)
        out[#out + 1] = { picture = picture, blank = blank, x = x + k * w, w = w }
    end
    return out
end

--- The widths a dictionary's pictures have, from its `# widths 12 11 7 ...` line, widest first.
function cells.widths(source)
    local out = {}
    local line = (source or ""):match("#%s*widths%s+([%d%s]+)")
    for n in (line or ""):gmatch("%d+") do
        out[#out + 1] = tonumber(n)
    end
    table.sort(out, function(a, b) return a > b end)
    return out
end

--- The characters of one row of a proportional font: the strip of `h` rows from `y`, columns x0 to x1 - 1.
--- `dictionary` is lib/glyphs.lua's (its `known` hashes and `read`, which logs a picture it hasn't got), `widths`
--- the widths to try, widest first. A gap of at least `space` blank columns (default: none are counted) is a
--- wide space. Gives the row's text (a picture the dictionary hasn't got as U+FFFD) and its cells, each
--- { x, w, hash, character }.
function cells.proportional(pic, y, h, x0, x1, dictionary, widths, space, ink)
    local cols = cells.columns(pic, y, h, x0, x1, ink)
    local out, found, x, gap = {}, {}, x0, 0
    while x < x1 do
        if cols[x] == 0 then
            x, gap = x + 1, gap + 1
        else
            if space and #found > 0 and gap >= space then
                for _ = 1, gap // space do
                    out[#out + 1] = "\u{3000}"
                end
            end
            gap = 0
            local taken
            for _, w in ipairs(widths) do
                -- A dictionary's pictures end in a column with ink: a slice that ends in a blank one is the
                -- narrower glyph's picture padded out to the same bytes, and is left for that width.
                if x + w <= x1 and cols[x + w - 1] ~= 0 then
                    local picture = packed(cols, x, w, h)
                    local hash = text.hash(picture):upper()
                    local character = dictionary.known[hash]
                    if character then
                        taken = { x = x, w = w, hash = hash, character = character }
                        break
                    end
                end
            end
            if not taken then
                local w = 1
                while x + w < x1 and cols[x + w] ~= 0 do
                    w = w + 1
                end
                local character, hash = dictionary:read(packed(cols, x, w, h), w, h, 1)
                taken = { x = x, w = w, hash = hash, character = character }
            end
            found[#found + 1] = taken
            out[#out + 1] = taken.character or "\u{FFFD}"
            x = x + taken.w
        end
    end
    return table.concat(out), found
end

return cells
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
local WINDOW, ACROSS, TILE_ROWS = 0x7E2900, 24, 6
local TEXT = 23 * 8   -- the text's columns: the last tile column holds the prompt's arrow, which blinks
local ROWS, ROW_HEIGHT, GLYPH_HEIGHT = 3, 16, 12
local STILL = 20
local SPACE = 6
local MAP, FIRST = 0x6000, 0x170 -- the tile map (a byte offset in video memory) and the window's first tile there
local TILES = 0xB700 -- where in video memory the window's tiles are copied (a byte offset): FIRST's
local LIFT = 5 -- pixels the window's layer is scrolled up
local MODE, WINDOWED = 0x7E0945, 0x09 -- the game's copy of the screen's mode: 9 on every screen with the window
local SPACE_PX = { 256, 224 }
local vram = mem.region("vram")

-- The build: the cartridge's own header, in its first bank (its title's start, and its checksum with its
-- complement). A host that gives a script no cartridge can't run this script.
if mem.read(0x00FFC0, 8) ~= "DIGITAL " or mem.read(0x00FFDC, 4) ~= "\xDA\x61\x25\x9E" then
    error("this script is for another build of the game", 0)
end

local cells = require("lib.cells")
local glyphs = require("lib.glyphs")
local source = reader.data("glyphs")
if not source then
    error("SHVC-AMXJ.glyphs is missing: the pictures of the game's font", 0)
end
local dictionary = glyphs.open(source)
local widths = cells.widths(source)

local INK = 2   -- the text's values, 2 and 3: the second plane

--- A row's text from its cells: a space for each SPACE blank columns between two.
local function pairs_of(from, to)
    local out, a, b = {}, {}, {}
    for ch in from:gmatch(utf8.charpattern) do a[#a + 1] = ch end
    for ch in to:gmatch(utf8.charpattern) do b[#b + 1] = ch end
    for k = 1, #a do out[a[k]] = b[k] end
    return out
end
local MARKED = {
    ["゛"] = pairs_of("かきくけこさしすせそたちつてとはひふへほカキクケコサシスセソタチツテトハヒフヘホウ",
                      "がぎぐげござじずぜぞだぢづでどばびぶべぼガギグゲゴザジズゼゾダヂヅデドバビブベボヴ"),
    ["゜"] = pairs_of("はひふへほハヒフヘホ", "ぱぴぷぺぽパピプペポ"),
}

--- A row's text, and a box in the picture for each of its code points ({x, width}).
local function row_text(found)
    local out, marks, boxes, last_end = {}, {}, {}, nil
    for _, c in ipairs(found) do
        local joined = MARKED[c.character or ""]
        joined = joined and last_end and c.x - last_end < SPACE and joined[out[#out]]
        if joined then
            -- A voicing mark drawn apart from its kana (゜ always is): the two are one character.
            out[#out], marks[#marks] = joined, joined
            local box = boxes[#boxes]
            box[2] = c.x + c.w - box[1]
        else
            if last_end and c.x - last_end >= SPACE then
                local n = (c.x - last_end) // SPACE
                out[#out + 1] = string.rep("\u{3000}", n)
                marks[#marks + 1] = false
                for k = 0, n - 1 do
                    boxes[#boxes + 1] = { last_end + k * SPACE, SPACE }
                end
            end
            local ch = c.character or "\u{FFFD}"
            out[#out + 1] = ch
            marks[#marks + 1] = c.character or c.hash
            for _ in utf8.codes(ch) do
                boxes[#boxes + 1] = { c.x, c.w }
            end
        end
        last_end = c.x + c.w
    end
    dictionary:line(marks)     -- the row, logged once where a picture in it has no reading (for yomikata unread)
    return table.concat(out), boxes
end

--- The page's text, and each row's boxes in the picture.
local function page_text(bytes)
    local pic = cells.picture(bytes, "snes2", ACROSS)
    local lines, rows = {}, {}
    for row = 0, ROWS - 1 do
        local _, found = cells.proportional(pic, row * ROW_HEIGHT, GLYPH_HEIGHT, 0, TEXT, dictionary, widths,
                                            nil, INK)
        lines[#lines + 1], rows[#rows + 1] = row_text(found)
    end
    while #lines > 0 and lines[#lines] == "" do
        lines[#lines], rows[#rows] = nil, nil
    end
    return table.concat(lines, "\n"), rows
end

--- Where the map shows the window: its left and top on screen, the rows that show, and what the map holds there
--- (to tell when that changes); nil where it shows none of it.
local function window_place(text_part)
    if mem.u8(MODE) ~= WINDOWED then
        return nil -- another mode (the notice before the title is drawn in mode 0): the window isn't shown
    end
    local map = vram and vram.read(MAP, 2048)
    if not map or #map < 2048 then
        return nil
    end
    for i = 0, 1023 do
        if string.unpack("<I2", map, 2 * i + 1) & 0x3FF == FIRST then
            local column, line = i % 32, i // 32
            local shown, held = {}, {}
            for row = 0, ROWS - 1 do
                local ok = true
                for half = 0, 1 do
                    local at = (line + 2 * row + half) % 32 * 32 + column
                    local tile = string.unpack("<I2", map, 2 * at + 1) & 0x3FF
                    held[#held + 1] = tile
                    ok = ok and tile == FIRST + (2 * row + half) * ACROSS
                    -- and the tiles there are the picture the script read (all but the arrow's column): a screen
                    -- that leaves the window's picture in memory without copying it (a menu) shows other text
                    local from = (2 * row + half) * ACROSS * 16
                    ok = ok and vram.read(TILES + from, (ACROSS - 1) * 16) == text_part[2 * row + half + 1]
                end
                shown[row + 1] = ok
            end
            if not shown[1] then
                return nil
            end
            local key = table.concat(held, ",")
            for row = 1, ROWS do
                key = key .. (shown[row] and "+" or "-")
            end
            return { x = 8 * column, y = 8 * line - LIFT, shown = shown, key = key }
        end
    end
    return nil
end

local said, last, stood = nil, nil, 0
local placed, shown_now, reported -- the page's layout, the picture it is for, and whether it was reported

--- Closes the layout.
local function unplace()
    if reported then
        reader.layout("message", nil)
    end
    placed, shown_now, reported = nil, nil, nil
end

--- Lays the page out where the map shows it: a box for each code point in a row that shows, false for the rest.
local function lay_out(rows, text_part)
    local place = window_place(text_part)
    if not place then
        return unplace()
    end
    local glyphs = {}
    for r, boxes in ipairs(rows) do
        if r > 1 then
            glyphs[#glyphs + 1] = false -- the line break
        end
        for _, box in ipairs(boxes) do
            glyphs[#glyphs + 1] = place.shown[r]
                and { place.x + box[1], place.y + (r - 1) * ROW_HEIGHT, box[2], GLYPH_HEIGHT } or false
        end
    end
    local tall = 0
    for r = 1, ROWS do
        if place.shown[r] then
            tall = r
        end
    end
    placed = place.key
    reported = true
    reader.layout("message", { space = SPACE_PX, glyphs = glyphs,
                               box = { place.x, place.y, 8 * ACROSS, tall * ROW_HEIGHT } })
end

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    placed, shown_now, reported = nil, nil, nil
end)

reader.on_frame(function()
    local bytes = mem.read(WINDOW, ACROSS * TILE_ROWS * 16)
    if not bytes or #bytes < ACROSS * TILE_ROWS * 16 then
        return
    end
    local text_part = {}
    for row = 0, TILE_ROWS - 1 do      -- each tile row but its last tile, the arrow's
        text_part[#text_part + 1] = bytes:sub(row * ACROSS * 16 + 1, row * ACROSS * 16 + (ACROSS - 1) * 16)
    end
    local now = table.concat(text_part)
    local place = placed and now == shown_now and window_place(text_part)
    if placed and (not place or place.key ~= placed) then
        unplace() -- the picture changed, or the map stopped showing the window as it did
    end
    stood = now == last and stood + 1 or 0
    last = now
    if stood ~= STILL then
        return
    end
    local page, rows = page_text(bytes)
    if page ~= "" then
        if page ~= said then
            said = page
            reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
        end
        -- Placed whenever a page stands, said before or not: a page shown again gets its boxes again.
        if not placed then
            shown_now = now
            lay_out(rows, text_part)
        end
    end
end)
