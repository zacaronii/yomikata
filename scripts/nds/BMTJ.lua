-- reader: title 真・女神転生 STRANGE JOURNEY (Shin Megami Tensei: Strange Journey)
-- reader: reads a message window's page once the game has typed it out
-- reader: version BMTJ
-- reader: build 2d78dfc4
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game's messages are in the card's files (.mbb, and EventMessage*.bin packed), 16-bit words: a character
-- (below 0x8000: the table beside this script, a glyph's cell in the font plus one) or a command (0x8000 and up)
-- with the words it takes. When a message is shown, it is copied whole into memory the game takes as it needs
-- it, and an object of the game's message window says where: a word in the game's own data (THERE) points at a
-- larger object, and the window's part of it begins PART bytes in. There, +4 is where the message begins, +0x10
-- the word the page on screen begins at, +8 the word the typing has reached (past the command that ends the
-- page once it is whole), +0xC how many words the message has, and +0x14 how far the typing has got. Found in two snaps of the opening's first message,
-- a page apart: the page's start and end moved from 0 and 0x1F to 0x1F and 0x41, and the typing stood at the end.
--
-- So the page is the words from +0x10 up to +8, said once the word before +8 ends the page (or the message) and
-- that has stood.
-- Commands that matter here:
--   0x8001      a new row
--   0x8002      wait for a button, then a new page
--   0x801E n    who speaks: n is the game's number for the speaker
--   0x8003 n    a colour
-- Others are stepped over with no words of their own (their counts aren't known yet).
--
-- Where it shows (a fixed layout, the fallback: the game's state doesn't confirm where the page is drawn): on the
-- top screen, drawn by the 3D engine (in snaps with video memory: engine A shows BG0, the 3D layer, over a still
-- frame on BG1, every sprite parked below the screen; no tile map or sprite holds the characters), on a grid.
--   Measured on the pictures: a character takes 11 dots across, a row 13 down, from CORNER on the 256 by 384
--   picture. In every snap the page was typing in (499, 13087 characters) the ink of a character lies in the
--   first 9 dots across and down of its cell, and only blanks are empty.
--   From the page in memory: which cells, and where rows break: the script walks the said page's own words, a box
--   for each character, the whole cell; a blank gets none.
--   Not found: a pen, or any word in memory saying where the window or the next character is. So if the game
--   shows text in another window or place, these boxes are wrong, and nothing warns of it.
-- Closed when the page changes or the window's object goes.
--
-- Not covered: choices, menus, the demon talks' answers, battle messages, the opening film's captions (pictures).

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
local THERE, PART = 0x02151AAC, 0x110
local LOW, HIGH = 0x02000000, 0x02400000
local ROW, PAGE, SPEAKER, COLOUR = 0x8001, 0x8002, 0x801E, 0x8003
local ARGS = { [SPEAKER] = 1, [COLOUR] = 1 }
local MOST = 0x800 -- words of a message read at most
local STAND = 2
local STEP, LINE = 11, 13 -- dots a character takes across, and a row down
local CORNER = { 22, 147 } -- the first character's cell, on the 256 by 384 picture

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "MGTNDS\0\0\0\0\0\0BMTJ" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("BMTJ.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

local said, before, stood = nil, nil, 0
-- After a state is loaded the game doesn't draw the page that was up again: the window stands empty until the
-- next page. So the page there when the state comes up, or when the script starts, is taken as said.
local fresh = true
local placed = false -- whether a page is laid out

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = false
end

--- Lays out the said page's boxes (one for each character of the text, false for a blank and a row's end).
local function lay_out(glyphs)
    local w, h = reader.picture()
    if w ~= 256 or h ~= 384 then
        return
    end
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

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood = nil, nil, 0
    fresh, placed = true, false
end)

reader.on_frame(function()
    local object = mem.u32(THERE)
    if not object or object < LOW or object >= HIGH then
        before = nil
        unplace()
        return
    end
    local window = object + PART
    local message, ends, length, starts, typed =
        mem.u32(window + 4), mem.u32(window + 8), mem.u32(window + 0xC), mem.u32(window + 0x10), mem.u32(window + 0x14)
    if not message or message < LOW or message >= HIGH or not ends or not starts or not typed or not length
        or starts >= ends or ends > length or length > MOST then
        before = nil
        unplace()
        return
    end
    -- +8 follows the typing; the page is whole when the word before it is the command that ends a page, or the
    -- message's last word has been typed.
    local last = mem.u16(message + 2 * (ends - 1))
    local whole = last == PAGE or ends >= length - 1
    local key = string.format("%08X:%X:%X", message, starts, ends)
    if placed and key ~= said then
        unplace()
    end
    if fresh then
        said, fresh = key, false
    end
    stood = (key == before and whole and typed >= ends) and stood + 1 or 0
    before = key
    if stood < STAND or said == key then
        return
    end
    local bytes = mem.read(message + 2 * starts, 2 * (ends - starts))
    if not bytes or #bytes < 2 * (ends - starts) then
        return
    end
    local out, glyphs, speaker, i = {}, {}, nil, 1
    local x, y = CORNER[1], CORNER[2]
    while i + 1 <= #bytes do
        local word = bytes:byte(i) + 256 * bytes:byte(i + 1)
        if word < 0x8000 then
            if word ~= 0 then
                local c = characters[bytes:sub(i, i + 1)] or "\u{FFFD}"
                out[#out + 1] = c
                glyphs[#glyphs + 1] = c ~= "\u{3000}" and c ~= " " and { x, y, STEP, LINE }
                x = x + STEP
            end
            i = i + 2
        else
            if word == ROW then
                out[#out + 1] = "\n"
                glyphs[#glyphs + 1] = false
                x, y = CORNER[1], y + LINE
            elseif word == SPEAKER and i + 3 <= #bytes then
                speaker = bytes:byte(i + 2) + 256 * bytes:byte(i + 3)
            end
            i = i + 2 + 2 * (ARGS[word] or 0)
        end
    end
    -- Without the blanks and empty rows a page begins and ends with.
    while out[1] == "\u{3000}" or out[1] == "\n" do
        table.remove(out, 1)
        table.remove(glyphs, 1)
    end
    while out[#out] == "\u{3000}" or out[#out] == "\n" do
        out[#out], glyphs[#glyphs] = nil, nil
    end
    said = key
    local shown = table.concat(out)
    if shown:find("%S") then
        reader.emit{ text = shown, channel = "dialogue", meta = speaker and { speaker_number = speaker } or nil,
                     id = text.hash(key .. shown), window = "message" }
        lay_out(glyphs)
    end
end)
