-- reader: title ポリスノーツ (Policenauts)
-- reader: reads the window under the picture a page at a time, and spoken lines, with furigana; where it's drawn
-- reader: version SLPS-00215 and SLPS-00216 (the two discs share one program)
-- reader: build 87b1ceca7e7c410855e2a63f847a8c2e801d8db2
-- reader: no hooks

-- How the game keeps what it shows.
--
-- A scene is loaded as one block: its program, then its messages one after another, each ended by a zero
-- byte. When a message starts to show, the game copies it to a place of its own (WORK), each code turned
-- round (0x10100 less the code), with a zero byte after it. That copy is what is read here.
--
-- A character is two bytes, the high one first. In a message's own code the low 13 bits say which character;
-- the three above them differ for one character from place to place (how it is set, it seems):
--   kana    0x4420 less the JIS code (hiragana 0x1Fxx, katakana 0x1Exx)
--   ASCII   0x100 less the character: letters, digits and signs, drawn full width
--   signs, kanji    the table beside this script. The kanji are numbered as the game's font has them, and the
--           font is in main memory, so the table was read off its glyphs.
-- The game's own marks are written with those letters: "#" and a letter is a command, "#ー" and "#-" a long
-- dash, "#{" or "#R{" … "}#" a word with a reading over it, the two parted by "、".
--
-- A message may have several pages, parted by #W (wait for a press). The routine that shows a message keeps,
-- on its stack, a word that says how many bytes into the message the page after the one on screen starts,
-- and 0 on the last. The stack isn't at one place: it is found by two words 0x24 bytes apart that both point
-- at the end of the copy, and the page word is 0xDC bytes after the first. A message is said only while
-- they are there: the copy stays after the window has gone, and holds other things between messages.
--
-- A spoken passage shows its lines under the picture without the window, each for a time of its own. Those
-- are a list the game makes of the passage (the same codes turned round, with a plain space where the message
-- has "、" and "|" for a new row), and LINE points at the one on screen, and holds no address between them.
--
-- Where it is drawn. A page isn't typed: the game draws it whole into a texture and puts that on the screen as
-- one sprite, 216 by 60 at (78, 162), so no place of a character is kept anywhere. The pen is walked again from
-- the page's codes (lib/konami_pen.lua, the renderer at 0x80057E0C): cells 12 wide (the window's step) and 12
-- high, rows 20 apart, the first cell's corner at (78, 169), 17 cells to a row and one more for a character
-- that may not begin a row; a reading takes no cell. The layout is up only while the sprite is: its object not
-- hidden and its packet among the frame's; the picture follows up to three frames later. Checked frame by frame
-- on 190 pages (about 12,600 frames with a layout up, from three places on the first disc): every box has the
-- page's ink and no ink of a page's rows is outside a box. A page with ASCII or digits (drawn narrower), the
-- long dash, the wide space or a command the walk doesn't know gets no layout, and neither do the lines of
-- spoken passages (one line, centred, by another routine).
--
-- Not covered: who speaks (the name in the box left of the window isn't kept as text); the commands of the
-- picture (見る and the rest); the title's messages about the memory card; the opening film's lines. Checked in the
-- first room on disc 1.

local tbl = require("lib.tbl")
local konami_pen = require("lib.konami_pen")

local WORK = 0x80086164 -- the game's copy of the message being shown
local MOST = 1024 -- bytes of one message
local STACK, STACK_SIZE = 0x80080800, 0x800 -- where the routine's stack has been seen
local TWIN, NEXT = 0x24, 0xDC -- from the first word that points at the copy's end: its twin, and the page word
local LINE = 0x8006CD74 -- word: the line shown under the picture without the window; not an address when none is
local LINES, LINES_END = 0x80100000, 0x80200000 -- where such lines have been seen
local MOST_LINE = 256
local PAGE = { x = 78, y = 169, step = 12, high = 12, pitch = 20, per = 17, rows = 3 } -- the window's cells
local PACKETS, PACKETS_SIZE = 0x8006A000, 0x4000 -- where the frame's drawing packets have been seen
local SPRITES, SPRITES_SIZE = 0x800C0000, 0x40000 -- where the window's sprite object has been seen
local PEN_OBJECT = 0x80067D10 -- the page's text object, which the window's sprite object points at

if mem.u32(0x80012840) ~= 0x0C00A0B5 or mem.u32(0x800452C8) ~= 0x0C00885D then
    error("this script is for another build of the game", 0)
end

local source = reader.data("tbl")
if not source then
    error("SLPS-00215.tbl is missing: the game's table of characters", 0)
end
-- By a code's low 13 bits: the three above them are how the character is set, not which it is.
local characters = {}
for code, character in pairs(tbl.parse(source).chars) do
    characters[string.unpack(">I2", code) & 0x1FFF] = character
end

local HASH, OPEN, CLOSE, MINUS, LETTER_W = 0x100 - 0x23, 0x100 - 0x7B, 0x100 - 0x7D, 0x100 - 0x2D, 0x100 - 0x57
local COMMA, DASH = 0x10FE, 0x10FA -- 、 ー
local BAR, SPACE = 0x100 - 0x7C, 0x10FF -- | starts a new row in a line under the picture; the wide space

--- The character of one code's low 13 bits.
local function character(code)
    local known = characters[code]
    if known then
        return known
    end
    if code >= 0x1E00 then
        local jis = 0x4420 - code
        if jis >= 0x2421 and jis <= 0x2576 then
            local out = text.eucjp(string.char((jis >> 8) | 0x80, (jis & 0xFF) | 0x80))
            if out ~= "" then
                return out
            end
        end
    elseif code >= 0x82 and code <= 0xDF then
        return utf8.char(0xFEE0 + 0x100 - code) -- the full-width form of an ASCII character
    end
    return "\u{FFFD}"
end

--- Codes (their low 13 bits) as text and furigana.
local function decode(codes)
    local out = reader.builder()
    local i = 1
    while i <= #codes do
        local code = codes[i]
        if code == HASH then
            local at = i + 1
            if codes[at] ~= OPEN and codes[at + 1] == OPEN then
                at = at + 1 -- a letter before the bracket: the kind of group
            end
            if codes[at] == OPEN then
                local base, reading, into = {}, {}, nil
                at = at + 1
                while at <= #codes and codes[at] ~= CLOSE do
                    if codes[at] == COMMA and not into then
                        into = reading
                    else
                        local part = into or base
                        part[#part + 1] = character(codes[at])
                    end
                    at = at + 1
                end
                if into then
                    out:add_ruby(table.concat(base), table.concat(reading))
                else
                    out:add(table.concat(base))
                end
                i = at + (codes[at + 1] == HASH and 2 or 1)
            elseif codes[at] == DASH or codes[at] == MINUS then
                out:add("――")
                i = at + 1
            else
                i = at + 1 -- a command: a letter or a digit
            end
        elseif code == BAR then
            out:add("\n")
            i = i + 1
        else
            out:add(character(code))
            i = i + 1
        end
    end
    return out
end

--- A message's pages: the codes of each (raw: the copy's own, as the renderer reads them), and how many bytes
--- into the message the next one starts.
local function pages_of(codes, raw)
    local pages, page = {}, { raw = {} }
    local i = 1
    while i <= #codes do
        if codes[i] == HASH and codes[i + 1] == LETTER_W then
            page.next = 2 * (i + 1)
            pages[#pages + 1], page = page, { raw = {} }
            i = i + 2
        else
            page[#page + 1] = codes[i]
            page.raw[#page.raw + 1] = raw[i]
            i = i + 1
        end
    end
    if #page > 0 then
        pages[#pages + 1] = page
    end
    return pages
end

local placed, wanted = false, nil -- a layout is up; the page (and its text) to lay out while it is drawn

local sprite -- where the window's sprite object is, once found

--- Whether `at` is the window's sprite object: it points at the text object (+0x10) and its rectangle (+0x22)
--- is 216 by 60 at (78, 162).
local function is_sprite(at)
    local bytes = mem.read(at, 0x2C)
    if not bytes or #bytes < 0x2C or string.unpack("<I4", bytes, 0x11) ~= PEN_OBJECT then
        return false
    end
    local x, _, y, w, h = string.unpack("<i2i2i2i2i2", bytes, 0x23)
    return x == 78 and y == 162 and w == 216 and h == 60
end

--- Whether the page's sprite is drawn this frame. Both must hold: its object isn't hidden (bit 30 of +0x0C;
--- the picture follows it three or four frames later), and a sprite packet (0x65) for it is among the frame's
--- packets, linked (the word after it, the next packet's tag, points back at it; the picture follows two frames
--- later). A linked packet can stay in memory a few frames after the window has gone, and an unlinked copy
--- stays for good.
local function page_drawn()
    if not (sprite and is_sprite(sprite)) then
        sprite = nil
        local block = mem.read(SPRITES, SPRITES_SIZE) or ""
        local pointer = string.pack("<I4", PEN_OBJECT)
        local at = block:find(pointer, 1, true)
        while at do
            local start = SPRITES + at - 1 - 0x10
            if (at - 1) % 4 == 0 and is_sprite(start) then
                sprite = start
                break
            end
            at = block:find(pointer, at + 1, true)
        end
        if not sprite then
            return false
        end
    end
    if mem.u32(sprite + 0x0C) & 0x40000000 ~= 0 then
        return false
    end
    local packets = mem.read(PACKETS, PACKETS_SIZE)
    if not packets then
        return false
    end
    for at = 1, #packets - 23, 4 do
        if packets:byte(at + 7) == 0x65 then
            local x, y = string.unpack("<i2i2", packets, at + 8)
            local w, h = string.unpack("<i2i2", packets, at + 16)
            if x == 78 and y == 162 and w == 216 and h == 60
                    and string.unpack("<I4", packets, at + 20) & 0xFFFFFF == (PACKETS + at - 1) & 0xFFFFFF then
                return true
            end
        end
    end
    return false
end

local function unplace()
    if placed then
        reader.layout("dialogue", nil)
        placed = false
    end
end

--- Lays out page `page` (its text `line`); false when the walk doesn't know the page, or the text and the walk
--- don't agree on how many characters there are.
local function place(page, line)
    local places = konami_pen.places(page.raw, PAGE)
    if not places or #places ~= text.len(line) then
        unplace()
        return false
    end
    local glyphs, box = {}, nil
    for k, one in ipairs(places) do
        local x, y, w, h = one[1], one[2], one[3], one[4]
        glyphs[k] = { x, y, w, h }
        box = box or { x, y, x + w, y + h }
        box[1], box[2] = math.min(box[1], x), math.min(box[2], y)
        box[3], box[4] = math.max(box[3], x + w), math.max(box[4], y + h)
    end
    if not box then
        unplace()
        return false
    end
    reader.layout("dialogue", { space = { 320, 240 }, glyphs = glyphs,
                                box = { box[1], box[2], box[3] - box[1], box[4] - box[2] } })
    placed = true
    return true
end

--- Where on the stack the two words that point at `finish` are, or nil.
local function frame_for(finish)
    local stack = mem.read(STACK, STACK_SIZE)
    for at = 1, #stack - TWIN - 3, 4 do
        if string.unpack("<I4", stack, at) == finish and string.unpack("<I4", stack, at + TWIN) == finish then
            return STACK + at - 1
        end
    end
end

--- The line LINE points at: codes as in the copy, and single bytes below 0x80 for ASCII as it is.
local function line_at(address)
    local bytes = mem.read(address, MOST_LINE)
    local codes, i = {}, 1
    while i <= #bytes do
        local first = bytes:byte(i)
        if first == 0 then
            return codes
        elseif first < 0x80 then
            codes[#codes + 1] = first == 0x20 and SPACE or 0x100 - first
            i = i + 1
        elseif i < #bytes then
            codes[#codes + 1] = (0x100 - string.unpack(">I2", bytes, i)) & 0x1FFF
            i = i + 2
        else
            break
        end
    end
end

local message -- the message in the copy: { key, finish, pages, said, frame }

reader.on_state_loaded(function()
    reader.forget()
    message, wanted, sprite = nil, nil, nil
    unplace()
end)

reader.on_frame(function()
    -- A line under the picture, without the window.
    local line = mem.u32(LINE)
    if line and line >= LINES and line < LINES_END then
        if reader.changed("line", line) then
            local codes = line_at(line)
            local built = codes and #codes > 0 and decode(codes)
            if built and built:text() ~= "" then
                reader.emit{ text = built:text(), ruby = built:ruby(), channel = "dialogue",
                             id = text.hash("line" .. built:text()), meta = { kind = "line" } }
            end
        end
    else
        reader.forget("line")
    end

    local bytes = mem.read(WORK, MOST)
    local codes, raw = {}, {}
    for i = 1, #bytes - 1, 2 do
        local work = string.unpack(">I2", bytes, i)
        if work < 0x100 then -- the zero byte that ends it; what follows is left from longer messages
            break
        end
        codes[#codes + 1] = (0x100 - work) & 0x1FFF
        raw[#raw + 1] = work
    end
    if #codes == 0 then
        unplace()
        wanted = nil
        return
    end
    local key = bytes:sub(1, 2 * #codes)
    if not message or message.key ~= key then
        unplace()
        message = { key = key, finish = WORK + 2 * #codes, pages = pages_of(codes, raw), said = 0 }
        wanted = nil
    end
    -- The layout follows the page's sprite: up while it is drawn (the picture shows it two frames later).
    if wanted then
        if page_drawn() then
            if not placed and not place(wanted.page, wanted.line) then
                wanted = nil -- a page the walk doesn't know: no layout
            end
        else
            -- The window can go and come back on the same message with the copy unchanged (nothing to say
            -- again): it may come back on its first page, so a message of more than one page keeps no layout.
            if placed and message.said >= #message.pages and #message.pages > 1 then
                wanted = nil
            end
            unplace()
        end
    end
    if message.said >= #message.pages then
        return
    end
    -- The routine that shows it must be at it: the copy is also there after, and holds other things between.
    local frame = message.frame
    if not frame or mem.u32(frame) ~= message.finish or mem.u32(frame + TWIN) ~= message.finish then
        frame = frame_for(message.finish)
        message.frame = frame
    end
    if not frame then
        return
    end
    -- Which page is up: the one before the place the page word gives; the last when it gives none of them.
    local page = #message.pages
    local next = mem.u32(frame + NEXT)
    for i, one in ipairs(message.pages) do
        if one.next and one.next == next then
            page = i
            break
        end
    end
    while message.said < page do -- pages only go forward
        message.said = message.said + 1
        local built = decode(message.pages[message.said])
        local line = built:text()
        if line ~= "" then
            reader.emit{ text = line, ruby = built:ruby(), channel = "dialogue", window = "dialogue",
                         id = text.hash(key .. message.said),
                         meta = { page = message.said, pages = #message.pages } }
            unplace()
            wanted = { page = message.pages[message.said], line = line }
        end
    end
end)
