-- reader: title 黄金の太陽 開かれし封印 (Ougon no Taiyou: Hirakareshi Fuuin, Game Boy Advance)
-- reader: reads the message window's rows off the sprites that draw them once the page stands, each by its picture
-- reader: version AGB-AGSJ
-- reader: build 81fab74a
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The script lies packed in the cartridge, and no page of it stands in memory as codes (page_buffer found none):
-- the game draws each character into a sprite of its own, 16 by 16 pixels, its tiles in the sprites' video memory
-- (TILES on, 4 bits a pixel, a sprite's four tiles one after another), and places the sprites in the window by
-- the sprite table (OAM: 8 bytes a sprite, its y, x, shape, size and first tile). The characters' sprites are the
-- square 16-by-16 ones of palette 0 and priority 0; the rain, the portraits and the cursor are other shapes,
-- palettes or priorities. The font is proportional: a character's sprite stands as far from the last as its
-- width, and a wider gap is a space.
--
-- So the rows are the characters' sprites by their y, each row by x, and each sprite is known by its picture in
-- the dictionary beside this script (a hash to a character): read in play, since the font in the cartridge is
-- packed too. A picture it hasn't got comes out as U+FFFD and is logged for `yomikata unread`.
--
-- A page is said once its sprites and their pictures have stood the same for STILL frames, with some in place;
-- each page once, until another comes. It reads the sprite table and video memory at the console's own
-- addresses: where a host doesn't give them, it reads nothing.
--
-- Where it shows. The sprite table gives each character's place on the screen itself (no scroll, no map): the
-- picture is the console's 240 by 160, another size gets no layout. The font draws a character in its sprite's
-- columns 1 to 10 (column 0 never inked, column 10 its shadow) and rows 0 to 11, so that is its box: from the
-- sprite's x + 1 and y, 10 across and 12 down; a voiced kana's mark is drawn on to column 12, so its box is 12
-- across (known by its picture's ink there). A box is cut where the next character's begins sooner (the pen steps
-- 10 or 11 most of the time, 6 after a few); a space's box is the gap between its neighbours' boxes. A page said
-- is laid out once its sprites have stood STILL frames; closed when they change or go, while the screen fades (the
-- I/O registers' BLDCNT darkening or brightening the sprites by BLDY), while sprites aren't drawn (DISPCNT), and
-- where the host doesn't give the registers.
-- An affine sprite's box isn't given: it may be turned or doubled.
--
-- Not covered: fights' messages, the screens before the story, menus. A menu's text is drawn on the background,
-- not in these sprites; its cursor (a hand) is such a sprite, and the dictionary lists its picture as not text.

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
local OAM, SPRITES = 0x07000000, 128
local TILES, TILE = 0x06010000, 32
local CELL, CELL_BYTES = 16, 4 * 32
local SPACE = 16          -- a gap from one character's x to the next's of this much or more holds a space
local STILL = 20
local DISPCNT, BLDCNT, BLDY = 0x04000000, 0x04000050, 0x04000054
local DRAWN_FROM, DRAWN_ACROSS, DRAWN_DOWN = 1, 10, 12   -- the font's columns and rows in a sprite (from its tiles)
local MARKED_ACROSS = 12  -- a voiced kana's: its mark drawn on to column 12 (its ink in columns 11 and 12)

-- The build: the start of the program the game copies into the CPU's memory (CODE, the same from the opening's
-- first frames to its end and in every snap taken in play), and the cartridge's header (its title and code)
-- where the host gives the cartridge to read. At power-on the copy isn't made yet (the region reads as nothing at
-- frame 0, while work RAM is there, then as zeros): then nothing is decided, and nothing read, until it is there or
-- WAIT frames have passed. A refusal after load is logged once, and the script reads nothing. Memory that can't be
-- read at all is refused at once.
local CODE, CODE_BYTES = 0x03000000, "\x01\x33\xA0\xE3\x00\x22\xB3\xE5\xB8\x10\xD3\xE1\x00\x00\x4F\xE1"
local WAIT = 120
local header = mem.read(0x080000A0, 16)
local code = mem.read(CODE, 16)
local work = mem.read(0x02000000, 16)
local unread = not code or #code < 16
if (header and #header == 16 and header ~= "OugonTaiyo_AAGSJ") or (unread and not (work and #work == 16))
    or (not unread and code ~= string.rep("\0", 16) and code ~= CODE_BYTES) then
    error("this script is for another build of the game", 0)
end
-- nil: not decided yet; true: this build; false: another, and nothing is read.
local build = (header and #header == 16) or code == CODE_BYTES or nil
local waited = 0

--- Whether to read: decides the build once the copy is there or WAIT frames have passed.
local function this_build()
    if build ~= nil then
        return build
    end
    waited = waited + 1
    local now = mem.read(CODE, 16)
    if now == CODE_BYTES then
        build = true
    elseif (now and #now == 16 and now ~= string.rep("\0", 16)) or waited >= WAIT then
        build = false
        reader.warn("this script is for another build of the game: it reads nothing")
    end
    return build == true
end

local glyphs = require("lib.glyphs")
local source = reader.data("glyphs")
if not source then
    error("AGB-AGSJ.glyphs is missing: the pictures of the game's font", 0)
end
local dictionary = glyphs.open(source)

--- The characters' sprites: { x, y, tile } of each square 16-by-16 sprite of palette 0 and priority 0 shown.
local function text_sprites(table_bytes)
    local out = {}
    for i = 0, SPRITES - 1 do
        local a0 = table_bytes:byte(8 * i + 1) | (table_bytes:byte(8 * i + 2) << 8)
        local a1 = table_bytes:byte(8 * i + 3) | (table_bytes:byte(8 * i + 4) << 8)
        local a2 = table_bytes:byte(8 * i + 5) | (table_bytes:byte(8 * i + 6) << 8)
        local hidden = (a0 >> 8) & 3 == 2
        local y, x = a0 & 0xFF, a1 & 0x1FF
        if not hidden and a0 >> 14 == 0 and a1 >> 14 == 1 and a2 >> 12 == 0 and (a2 >> 10) & 3 == 0 and y < 160 then
            out[#out + 1] = { x = x >= 256 and x - 512 or x, y = y, tile = a2 & 0x3FF, affine = (a0 >> 8) & 1 == 1 }
        end
    end
    table.sort(out, function(a, b) return a.y < b.y or (a.y == b.y and a.x < b.x) end)
    return out
end

--- A sprite's picture as lib/glyphs.lua hashes one: 16 rows of 16 pixels, 4 bits a pixel, the leftmost in a
--- byte's high bits (the tiles keep the leftmost in the low bits, a tile's rows 4 bytes each).
local function picture(cell)
    local rows = {}
    for y = 0, CELL - 1 do
        local row = {}
        for half = 0, 1 do
            local tile = (y // 8) * 2 + half
            local at = tile * TILE + (y % 8) * 4
            for k = 1, 4 do
                local b = cell:byte(at + k)
                row[#row + 1] = string.char(((b & 0x0F) << 4) | (b >> 4))
            end
        end
        rows[#rows + 1] = table.concat(row)
    end
    return table.concat(rows)
end

--- How far across a character's picture is drawn: to column 12 where it has ink in columns 11 or 12 (a voiced
--- kana's mark, its shadow), else to column 10. A picture's rows are 8 bytes, two pixels a byte, the left high.
local function drawn_across(cell)
    for y = 0, CELL - 1 do
        local b11, b12 = cell:byte(8 * y + 6), cell:byte(8 * y + 7)
        if b11 & 0x0F ~= 0 or b12 & 0xF0 ~= 0 then
            return MARKED_ACROSS
        end
    end
    return DRAWN_ACROSS
end

--- The page's text, and each code point's box in it ({ x, y, w, h }, or false: a line's end, an affine sprite).
local function page_text(sprites, cells)
    local lines, row, marks, last = {}, {}, {}, nil
    local boxes, last_end = {}, nil
    local function finish()
        if #row > 0 then
            dictionary:line(marks)     -- the row, logged once where a picture in it has no reading
            lines[#lines + 1] = table.concat(row)
        end
        row, marks = {}, {}
    end
    for i, s in ipairs(sprites) do
        if last and s.y ~= last.y then
            finish()
            last = nil
            boxes[#boxes + 1] = false
        end
        local width = drawn_across(cells[i])
        local after = sprites[i + 1]
        if after and after.y == s.y then
            width = math.min(width, after.x - s.x)       -- the next character's box begins sooner
        end
        if last and s.x - last.x >= SPACE then
            row[#row + 1], marks[#marks + 1] = "\u{3000}", false
            local from = last_end
            boxes[#boxes + 1] = { from, s.y, s.x + DRAWN_FROM - from, DRAWN_DOWN }
        end
        local character, hash = dictionary:read(cells[i], CELL, CELL, 4)
        row[#row + 1] = character or "\u{FFFD}"
        marks[#marks + 1] = character or hash
        boxes[#boxes + 1] = not s.affine and { s.x + DRAWN_FROM, s.y, width, DRAWN_DOWN }
        last, last_end = s, s.x + DRAWN_FROM + width
    end
    finish()
    return table.concat(lines, "\n"), boxes
end

--- Whether the console shows its sprites as they are: drawn (DISPCNT's sprites on, not blanked), and not darkened
--- or brightened (BLDCNT's sprites a first target of a fade, by BLDY's amount). Nil where the host doesn't give
--- the registers.
local function shown_plain()
    local display, blend, amount = mem.u16(DISPCNT), mem.u16(BLDCNT), mem.u8(BLDY)
    if not display or not blend or not amount then
        return nil
    end
    if display & 0x1000 == 0 or display & 0x80 ~= 0 then
        return false
    end
    local mode = (blend >> 6) & 3
    return not ((mode == 2 or mode == 3) and blend & 0x10 ~= 0 and amount & 0x1F ~= 0)
end

--- The box round a page's boxes.
local function box_of(boxes)
    local x0, y0, x1, y1
    for _, b in ipairs(boxes) do
        if b then
            x0, y0 = math.min(x0 or b[1], b[1]), math.min(y0 or b[2], b[2])
            x1, y1 = math.max(x1 or b[1] + b[3], b[1] + b[3]), math.max(y1 or b[2] + b[4], b[2] + b[4])
        end
    end
    return x0 and { x0, y0, x1 - x0, y1 - y0 } or nil
end

local said, last, stood = nil, nil, 0
local placed = false

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    placed = false
end)

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = false
end

reader.on_frame(function()
    if not this_build() then
        return
    end
    local table_bytes = mem.read(OAM, 8 * SPRITES)
    if not table_bytes or #table_bytes < 8 * SPRITES then
        return
    end
    local sprites, cells, key = {}, {}, {}
    for _, s in ipairs(text_sprites(table_bytes)) do
        local bytes = mem.read(TILES + s.tile * TILE, CELL_BYTES)
        if not bytes or #bytes < CELL_BYTES then
            return
        end
        local cell = picture(bytes)
        if dictionary:text(cell) then      -- a menu's cursor is such a sprite too: not text, the dictionary says
            sprites[#sprites + 1], cells[#cells + 1] = s, cell
            key[#key + 1] = string.format("%d,%d;", s.x, s.y) .. bytes
        end
    end
    if #sprites == 0 then
        last, stood = nil, 0
        unplace()
        return
    end
    local now = table.concat(key)
    stood = now == last and stood + 1 or 0
    last = now
    if stood == 0 or not shown_plain() then
        unplace() -- the sprites changed, or the screen fades or doesn't show them
    end
    if stood < STILL then
        return
    end
    local page, boxes = page_text(sprites, cells)
    if stood == STILL and page ~= "" and page ~= said then
        unplace()
        said = page
        reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
    end
    local width, height = reader.picture()
    local box = box_of(boxes)
    if not placed and page == said and box and width == 240 and height == 160 and shown_plain() then
        reader.layout("message", { space = { width, height }, box = box, glyphs = boxes })
        placed = true
    end
end)
