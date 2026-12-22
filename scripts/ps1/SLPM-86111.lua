-- reader: title メタルギアソリッド (Metal Gear Solid)
-- reader: reads the captions of scenes and films and the lines of radio calls as shown, with furigana; where it's drawn
-- reader: version SLPM-86111 and SLPM-86112 (the two discs share one program)
-- reader: build 7831444653135263415259495f3976fb45ead923
-- reader: no hooks

-- How the game keeps what it shows.
--
-- A scene, a film or a tape of the briefing brings a list of its lines with its sound: for each, when it
-- starts and how long it stays (in frames), then its text, ended by a zero byte. While a line is shown, LINE
-- points at its text; between lines it is zero. Nothing is typed out: a line is there whole, for its time.
--
-- A radio call has such a list too, and LINE follows it, but it isn't what the radio's screen shows: the call
-- has lines of its own (the same words with their commas and full stops, broken into rows another way), and
-- RADIO points at the one shown, or is zero. So while the radio is up (RADIO_UP), RADIO is read and LINE is not.
--
-- A character is two bytes, the high one first, or one byte below 0x80 for ASCII as it is. Of the two bytes
-- the low 13 bits say which character; 0x4000 is set for one drawn narrow (small kana, signs):
--   0x00xx  ASCII. The game's own marks are written with it: "|" starts a new row (in a radio call "#N"
--           does), "#{" … "}#" is a word with a reading over it, the two parted by "、", and "#ー" is a
--           long dash; 0x7F is "・"
--   0x01xx  hiragana, 0x02xx katakana: the character's place in its Unicode row
--   0x10xx  signs and the kanji of the game's fixed font, numbered as that font has them: the table
--   0x16xx  and on: kanji that a radio call brings itself; 0x1Cxx and on: those a list brings. After a list's
--           last line come the pictures of its own kanji, 36 bytes each (12 by 12, two bits a pixel), numbered
--           from 1 in the order the list first uses them, and GLYPHS points at them (RADIO_GLYPHS at a
--           call's). So one code is another kanji in every list, and nothing in memory says which. A picture
--           is known here by a hash of its 36 bytes, and the file of glyphs beside this script says which
--           kanji each hash is: they were read off the pictures, in lines found on the discs. A picture that
--           file hasn't got comes out as U+FFFD: it has the most used, some four uses in five.
--
-- Where it is drawn. A line isn't typed: the game draws it whole into a texture and puts that on the screen as
-- one sprite (its packet, code 0x64, at one of two fixed places, one for each frame buffer), so no place of a
-- character is kept anywhere. The pen is walked again from the line's codes (lib/konami_pen.lua, the renderer
-- at 0x80046AD8): kana and kanji 12 wide, ASCII as wide as the game's table says (its address at WIDTHS), each
-- plus the window's spacing; rows wrapped at the window's limit (a new row right after that is the same one)
-- and the gap plus 12 apart; a reading over its word taking no room. The window's record (WINDOW for a caption,
-- the one RADIO_WINDOW points at for the radio) keeps the width the renderer drew, and a line is laid out only
-- when the walk comes to that same width and the sprite is at x = (320 - width) / 2: a caption's where its
-- record (CAPTION) says, a radio line's 252 by 76 at y 132. A character's box is its pen step wide and 12 high,
-- the gap below the sprite's top, moved down by the display's offset (SCREEN_Y). Spaces get no box, readings
-- none. The picture follows the layout two frames later. Checked frame by frame from power-on (the opening film,
-- and a route into the first radio call): 129 captions (with ASCII, readings and two rows) and 16 radio lines,
-- some 21,400 frames with a layout up; every box has the line's ink and none of it is outside a box. A line with
-- a long dash, a colour or a tab code, a "#" command the walk doesn't know or a character that hangs at a wrap
-- gets no layout, and so does one the game is not drawing.
--
-- Not covered: who speaks (a radio call shows faces and a frequency, a scene nothing); the menus, the item
-- window and the radio's own screen; the memory card's messages; names and cards drawn over a scene as
-- pictures (the staff in the opening, a place's name).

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
__module["lib.konami_pen"] = function()
-- The pen of the text renderer Konami's PlayStation games share (Policenauts, Metal Gear Solid): where each
-- character of a page lands, worked out again from the page's codes, since the game keeps no list of places.
-- The page is drawn whole into a texture and the texture put on the screen as one sprite.
--
-- Codes are the renderer's own: two bytes, the high one first, read as one number. Bits 0x6000 are how a
-- character is set, not which it is; 0x4000 on a character that may not begin a row (、。 small kana and the
-- like). What the walk knows, as the game's routine does it (Policenauts' at 0x80057E0C):
--   a kana, kanji or sign (from 0x8100)    one cell: the pen steps `step`
--   "#{" base "、" reading "}" ["#"], also with "R" after "#": a word with a reading over it; the base
--       characters each take a cell, the reading takes none (it is drawn over them, smaller)
--   "#N" and the code 0x800A                a new row
--   "#W"                                    the end of a page (the caller gives one page)
-- A row is full at `per` cells; a character with 0x4000 or 0x2000 that would begin the next row hangs on as
-- one more cell instead (seen with 、 and 。). Rows are `pitch` apart.
-- Anything else gives no places at all: ASCII and digits (drawn narrower, each by its own width), the long
-- dash, the wide space, the codes 0x9009-0x900E and 0x9015 (the measuring pass treats them apart), and the
-- other "#" commands. A page with more rows than the window has gives none either. Pages missing places,
-- never wrong ones.

local konami_pen = {}

local PLAIN = 0xFFFF & ~0x6000
local HASH, OPEN, CLOSE, COMMA, R, N = 0x8023, 0x807B, 0x807D, 0x9002, 0x8052, 0x804E
local NEWLINE = 0x800A

--- Whether `code` (flags taken off) is one cell the walk knows.
local function cell(code)
    return code >= 0x8100 and not (code >= 0x9009 and code <= 0x900E) and code ~= 0x9015 and code ~= 0x9001
end

--- The page's drawn characters in text order: a list of codes (with their flags), and false for a new row;
--- nil when the page has something the walk doesn't know.
local function tokens(codes)
    local out, i = {}, 1
    while i <= #codes do
        local code = codes[i] & PLAIN
        if code == HASH then
            local nxt = codes[i + 1] and codes[i + 1] & PLAIN
            if nxt == R and codes[i + 2] and codes[i + 2] & PLAIN == OPEN then
                i, nxt = i + 1, OPEN
            end
            if nxt == OPEN then
                local j, reading = i + 2, false
                while codes[j] and codes[j] & PLAIN ~= CLOSE do
                    local one = codes[j] & PLAIN
                    if one == COMMA and not reading then
                        reading = true
                    elseif not reading then
                        if not cell(one) then
                            return nil
                        end
                        out[#out + 1] = codes[j]
                    end
                    j = j + 1
                end
                if not codes[j] then
                    return nil -- the group isn't closed on this page
                end
                i = j + 1
                if codes[i] and codes[i] & PLAIN == HASH then
                    i = i + 1
                end
            elseif nxt == N then
                out[#out + 1] = false
                i = i + 2
            else
                return nil
            end
        elseif code == NEWLINE then
            out[#out + 1] = false
            i = i + 1
        elseif cell(code) then
            out[#out + 1] = codes[i]
            i = i + 1
        else
            return nil
        end
    end
    return out
end

--- Where each character of a page is drawn. `codes`: the page's codes, the renderer's own. `at`: { per = cells
--- in a full row, step = a cell's width and the pen's step, high = a cell's height, pitch = from one row to the
--- next, rows = the most rows, x, y = the first cell's corner }. Gives a list with one {x, y, w, h} for each
--- character of the page's text (the base of a word with a reading; nothing for the reading, the commands or
--- the new rows), in order, or nil when the page has something the walk doesn't know.
function konami_pen.places(codes, at)
    local drawn = tokens(codes)
    if not drawn then
        return nil
    end
    local out, column, row = {}, 0, 0
    for _, code in ipairs(drawn) do
        if code == false then
            column, row = 0, row + 1
        else
            if column >= at.per and not (column == at.per and code & 0x6000 ~= 0) then
                column, row = 0, row + 1
            end
            out[#out + 1] = { at.x + at.step * column, at.y + at.pitch * row, at.step, at.high }
            column = column + 1
        end
    end
    if row >= at.rows then
        return nil
    end
    return out
end

-- Metal Gear Solid's renderer (0x80046AD8) is the same walk with proportional ASCII, a spacing, row wrapping
-- at a width limit, and readings that take no room. konami_pen.proportional follows it; places above is
-- Policenauts' and is left as it was.
--   a code above 0x80FF                     12 wide, plus the spacing
--   ASCII (0x8020-0x80FF)                   its own width (the game's table), plus the spacing; "!" and "?"
--       take 2 more before ( ) and 0x9009-0x900E, 0x9015, 8 more before anything else but another "!" or "?"
--   "#{" or "#R{" base (0x9002 or 0x9004) reading "}" ["#"]   the base drawn, the reading over it, no room
--   0x800A, "|" (outside a reading), "#N"    a new row, but none right after a row ended by itself
-- A row ends by itself when the next character wouldn't fit: x + advance + its width + spacing - 1 reaching
-- the limit. The colour and tab codes, "#" with anything else (the dash, "#W" and the rest), a character of
-- width 0, the hanging rules (0x2000 or 0x4000 at a wrap) give nil.

local BANG, QUESTION, BAR, OPEN_ALT = 0x8021, 0x803F, 0x807C, 0x9004

--- The width the game's table gives ASCII `code` (flags off); `width` reads its entry `index`.
local function ascii(code, width)
    local c = code & 0xFF
    if c >= 0xFF then
        return 0
    end
    return width(c <= 0x80 and c - 0x20 or c - 0x42)
end

--- The width the wrap test gives the next code (flags off): 0 at the end (0x800464FC).
local function next_width(code, width)
    if not code or code == 0x8000 then
        return 0
    elseif code > 0x80FF or code == HASH or (code >= 0x8010 and code < 0x8020) then
        return 12
    end
    return ascii(code, width)
end

--- Where each code of a line lands with Metal Gear Solid's renderer. `codes`: the line's codes, the renderer's
--- own (a byte below 0x80 as 0x8000 and it). `at`: { spacing, limit = the window's width limit, fixed = the
--- window's flag 2 (no hanging, the limit as it is; else 12 less), width = a function giving the table's entry
--- for an index }. Gives, by the code's index: {x, row, advance} for a character drawn, "row" for a code that
--- starts a new row, nothing for the codes of a command or a reading; then the widest row (as the game keeps
--- it) and the last row's number. nil when the line has something the walk doesn't know.
function konami_pen.proportional(codes, at)
    local spacing, width = at.spacing, at.width
    local limit = at.fixed and at.limit or at.limit - 12
    local out, x, row, widest, reading = {}, 0, 0, 0, false
    local wrapped = false -- the row has just ended by itself: the game takes the next new row as that one
    local function peek(j)
        return codes[j] and codes[j] & PLAIN or 0x8000
    end
    local function new_row()
        if wrapped then
            wrapped = false
            return
        end
        widest = math.max(widest, x)
        x, row = 0, row + 1
    end
    local i = 1
    while i <= #codes do
        local raw = codes[i]
        local code = raw & PLAIN
        if code <= 0x801F then
            if code == NEWLINE then
                out[i] = "row"
                new_row()
            elseif code == 0x8009 or code == 0x800C then
                return nil
            end
            i = i + 1
        elseif code == HASH then
            local nxt = peek(i + 1)
            if nxt == N then
                out[i] = "row"
                new_row()
                i = i + 2
            elseif nxt == OPEN or (nxt == R and peek(i + 2) == OPEN) then
                i = i + (nxt == OPEN and 2 or 3)
                if peek(i) == BANG then
                    return nil
                end
                reading = true
            else
                return nil
            end
        elseif reading and (code == COMMA or code == OPEN_ALT or code == CLOSE) then
            local parting = raw
            while codes[i] and codes[i] & PLAIN ~= CLOSE do
                i = i + 1
            end
            if not codes[i] then
                return nil
            end
            i = i + 1
            if peek(i) == HASH then
                i = i + 1
            end
            reading = false
            -- The game's wrap test again, with nothing drawn to add.
            local coming = next_width(peek(i), width)
            if coming > 0 and x + coming + spacing - 1 >= limit then
                if not at.fixed and (parting & 0x2000 ~= 0 or (codes[i] or 0) & 0x4000 ~= 0) then
                    return nil
                end
                widest = math.max(widest, x)
                x, row, wrapped = 0, row + 1, true
            else
                wrapped = false
            end
        elseif code == BAR and not reading then
            out[i] = "row"
            new_row()
            i = i + 1
        else
            local advance
            if code <= 0x80FF then
                local w = ascii(code, width)
                if w == 0 then
                    return nil
                end
                advance = w + spacing
                if code == BANG or code == QUESTION then
                    local nxt = peek(i + 1)
                    if nxt ~= BANG and nxt ~= QUESTION then
                        local tight = nxt == 0x8028 or nxt == 0x8029 or (nxt >= 0x9009 and nxt <= 0x900E)
                            or nxt == 0x9015
                        advance = advance + (tight and 2 or 8)
                    end
                end
            else
                advance = 12 + spacing
            end
            out[i] = { x, row, advance }
            i = i + 1
            local coming = next_width(peek(i), width)
            if coming > 0 and x + advance + coming + spacing - 1 >= limit then
                if not at.fixed and (raw & 0x2000 ~= 0 or (codes[i] or 0) & 0x4000 ~= 0) then
                    return nil -- the hanging rules: not followed
                end
                widest = math.max(widest, x + advance)
                x, row, wrapped = 0, row + 1, true
            else
                x = x + advance
                widest = math.max(widest, x)
                wrapped = false
            end
        end
    end
    return out, math.max(widest, x), row
end

return konami_pen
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
local LINE = 0x8009EC4C -- word: the text of the line shown now, or 0
local GLYPHS = 0x8009F0F0 -- word: the pictures of the list's own kanji
local RADIO = 0x800AC3EC -- word: the text of the radio's line shown now, or 0
local RADIO_UP = 0x800ABCB0 -- word: 1 while the radio's screen is up, else 0 (0x800AC218 goes the same way)
local RADIO_GLYPHS = 0x8009F0E8 -- word: the pictures of the call's own kanji
local CAPTION = 0x800BE438 -- the caption: byte +0 1 while up, then its sprite's x, y, width and height (halfwords)
local WINDOW = 0x800BE444 -- the caption's window record: +2 spacing, +3 gap, +6 flags, +7 width drawn, +0x1A limit
local RADIO_WINDOW = 0x800ADC08 -- word: the radio's window record, the same form, while the radio is up
local PACKETS = { 0x800B9D2C, 0x800BBD2C } -- the line's sprite packet, one for each frame buffer
local SCREEN_Y = 0x800B0EF2 -- halfword: how far down the display shows the drawing area
local WIDTHS = 0x800ABFB8 -- word: the ASCII widths, a word each, the width in bits 24-27
local GLYPH = 36 -- bytes of one picture
local MOST = 512 -- bytes of one line

if mem.u32(0x80012568) ~= 0x0C010101 or mem.u32(0x80057888) ~= 0x0C013C30 then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local konami_pen = require("lib.konami_pen")

local source = reader.data("tbl")
if not source then
    error("SLPM-86111.tbl is missing: the game's table of characters", 0)
end
-- By a code's low 13 bits: 0x4000 says how the character is set, not which it is.
local characters = {}
for code, character in pairs(tbl.parse(source).chars) do
    characters[string.unpack(">I2", code) & 0x1FFF] = character
end

-- A picture's hash -> its kanji. One the file hasn't got is logged, for `yomikata unread` (lib/glyphs.lua).
local dictionary = require("lib.glyphs").open(reader.data("glyphs"))

local HASH, OPEN, CLOSE, BAR, COMMA, LETTER_N, DASH = 0x23, 0x7B, 0x7D, 0x7C, 0x1002, 0x4E, 0x1006
local OWN, CALLS = 0x1C00, 0x1600 -- codes above them are a list's own kanji, and a radio call's

--- The character of one code's low 13 bits.
local function character(code)
    if code > CALLS then
        local own = code > OWN
        local glyphs = mem.u32(own and GLYPHS or RADIO_GLYPHS)
        local picture = glyphs and mem.read(glyphs + GLYPH * (code - (own and OWN or CALLS) - 1), GLYPH)
        return picture and #picture == GLYPH and dictionary:read(picture, 12, 12, 2) or "\u{FFFD}"
    elseif code >= 0x1000 then
        return characters[code] or "\u{FFFD}"
    elseif code >= 0x200 then
        return utf8.char(0x30A0 + code - 0x200)
    elseif code >= 0x100 then
        return utf8.char(0x3040 + code - 0x100)
    end
    return characters[code] or (code >= 0x20 and code < 0x7F and string.char(code)) or "\u{FFFD}"
end

--- The codes of the text at `address`, low 13 bits each, its bytes, and the codes as the renderer has them (a
--- byte below 0x80 as 0x8000 and it); nil when it doesn't end.
local function codes_at(address)
    local bytes = mem.read(address, MOST)
    local codes, raw, i = {}, {}, 1
    while bytes and i <= #bytes do
        local first = bytes:byte(i)
        if first == 0 then
            return codes, bytes:sub(1, i - 1), raw
        elseif first < 0x80 then
            codes[#codes + 1] = { first, plain = true }
            raw[#raw + 1] = 0x8000 | first
            i = i + 1
        elseif i < #bytes then
            local code = string.unpack(">I2", bytes, i)
            codes[#codes + 1] = { code & 0x1FFF }
            raw[#raw + 1] = code
            i = i + 2
        else
            break
        end
    end
end

--- Codes as text and furigana. With `places` (konami_pen.proportional's, by the code's index) and `cell` (a
--- place to a box), also a box for each character of the text, or false where nothing is drawn; that list is
--- nil when the text and the walk don't go together.
local function decode(codes, places, cell)
    local out = reader.builder()
    local glyphs = places and {}
    local function one(code)
        return code.plain and string.char(code[1]) or character(code[1])
    end
    local function put(i)
        if not glyphs then
            return
        end
        local place = places[i]
        if type(place) == "table" then
            glyphs[#glyphs + 1] = cell(place, i)
        elseif place == "row" then
            glyphs[#glyphs + 1] = false
        else
            glyphs = nil
        end
    end
    local i = 1
    while i <= #codes do
        local code = codes[i]
        if not code.plain and code[1] == HASH and codes[i + 1] and codes[i + 1][1] == OPEN then
            local base, reading, into = {}, {}, nil
            local at = i + 2
            while at <= #codes and not (codes[at][1] == CLOSE and not codes[at].plain) do
                if codes[at][1] == COMMA and not into then
                    into = reading
                else
                    local part = into or base
                    part[#part + 1] = one(codes[at])
                    if not into then
                        put(at)
                    end
                end
                at = at + 1
            end
            if into then
                out:add_ruby(table.concat(base), table.concat(reading))
            else
                out:add(table.concat(base))
            end
            i = at + ((codes[at + 1] and codes[at + 1][1] == HASH) and 2 or 1)
        elseif not code.plain and code[1] == BAR then
            out:add("\n")
            put(i)
            i = i + 1
        elseif not code.plain and code[1] == HASH and codes[i + 1] and codes[i + 1][1] == LETTER_N then
            out:add("\n")
            put(i)
            i = i + 2
        elseif not code.plain and code[1] == HASH and codes[i + 1] and codes[i + 1][1] == DASH then
            out:add("――")
            i = i + 2
        else
            out:add(one(code))
            put(i)
            i = i + 1
        end
    end
    if glyphs and #glyphs ~= text.len(out:text()) then
        glyphs = nil
    end
    return out, glyphs
end

--- Where the line `codes` (`raw` the renderer's codes) is drawn: its boxes and the sprite's rectangle, or nil
--- unless the walk and the game agree on it (see above).
local function where(codes, raw, radio)
    local window = radio and mem.u32(RADIO_WINDOW) or WINDOW
    local record = window and window >= 0x80010000 and window < 0x80200000 and mem.read(window, 0x1C)
    local widths_at = mem.u32(WIDTHS)
    local widths = widths_at and widths_at >= 0x80010000 and mem.read(widths_at - 0x80, 4 * 0xE0)
    if not record or #record < 0x1C or not widths or #widths < 4 * 0xE0 then
        return nil
    end
    local spacing, gap, flags, drawn = record:byte(3), record:byte(4), record:byte(7), record:byte(8)
    local places, widest, last = konami_pen.proportional(raw, {
        spacing = spacing, limit = string.unpack("<i2", record, 0x1B), fixed = flags & 2 ~= 0,
        width = function(index)
            local at = 4 * (index + 0x20)
            return (at >= 0 and at + 4 <= #widths) and (string.unpack("<I4", widths, at + 1) >> 24) & 0xF or 0
        end })
    if not places or widest ~= drawn then
        return nil
    end
    -- The sprite: the same in both packets, where the width puts it.
    local sprite
    for _, at in ipairs(PACKETS) do
        local packet = mem.read(at, 16)
        if not packet or #packet < 16 or packet:byte(4) ~= 0x64 then
            return nil
        end
        local one = table.pack(string.unpack("<i2i2", packet, 5))
        one[3], one[4] = string.unpack("<i2i2", packet, 13)
        if sprite and (sprite[1] ~= one[1] or sprite[2] ~= one[2] or sprite[3] ~= one[3] or sprite[4] ~= one[4]) then
            return nil
        end
        sprite = one
    end
    local x, y, w, h = sprite[1], sprite[2], sprite[3], sprite[4]
    if x ~= (320 - widest) // 2 then
        return nil
    end
    if radio then
        if y ~= 132 or w ~= 252 or h ~= 76 then
            return nil
        end
    else
        local caption = mem.read(CAPTION, 12)
        if not caption or #caption < 12 or caption:byte(1) ~= 1
                or string.pack("<i2i2i2i2", x, y, w, h) ~= caption:sub(5, 12) then
            return nil
        end
    end
    if last >= record:byte(2) or gap + last * (gap + 12) + 12 > h then -- more rows than the window has
        return nil
    end
    local top = y + (mem.u16(SCREEN_Y) or 0) + gap
    local function cell(place, i)
        if raw[i] & 0x9FFF == 0x8020 then
            return false -- a space
        end
        return { x + place[1], top + place[2] * (gap + 12), place[3], 12 }
    end
    local _, glyphs = decode(codes, places, cell)
    if not glyphs then
        return nil
    end
    return glyphs, { x, y + (mem.u16(SCREEN_Y) or 0), w, h }
end

local shown -- the line last said: { window, codes, raw, key }, and the layout it has up (placed: its key)

local function unplace()
    if shown and shown.placed then
        reader.layout(shown.window, nil)
        shown.placed = nil
    end
end

reader.on_state_loaded(function()
    reader.forget()
    unplace()
    shown = nil
end)

reader.on_frame(function()
    -- While the radio's screen is up its own line is what is shown; the list that comes with the voice is
    -- followed all the same, and isn't shown.
    local radio = mem.u32(RADIO_UP) == 1
    local line = mem.u32(radio and RADIO or LINE)
    if not line or line < 0x80010000 or line >= 0x80200000 then
        reader.forget("line")
        unplace()
        return
    end
    local codes, bytes, raw = codes_at(line)
    if not codes or #codes == 0 then
        unplace()
        return
    end
    if reader.changed("line", line .. bytes) then
        unplace()
        shown = nil
        local built = decode(codes)
        if built:text() ~= "" then
            local window = radio and "radio" or "caption"
            reader.emit{ text = built:text(), ruby = built:ruby(), channel = "dialogue", window = window,
                         id = text.hash(bytes .. built:text()), meta = { radio = radio } }
            shown = { window = window, codes = codes, raw = raw }
        end
    end
    if not shown then
        return
    end
    -- The layout is up while the game's record, window and sprite agree with the walk; looked at again when
    -- any of them changes.
    local window = radio and mem.u32(RADIO_WINDOW)
    local key = table.concat({ mem.read(CAPTION, 12) or "", mem.read(radio and window or WINDOW, 0x1C) or "",
                               mem.read(PACKETS[1], 16) or "", mem.read(PACKETS[2], 16) or "",
                               mem.read(SCREEN_Y, 2) or "" })
    if key == shown.key then
        return
    end
    shown.key = key
    local glyphs, box = where(shown.codes, shown.raw, radio)
    if glyphs then
        reader.layout(shown.window, { space = { 320, 240 }, glyphs = glyphs, box = box })
        shown.placed = true
    else
        unplace()
    end
end)
