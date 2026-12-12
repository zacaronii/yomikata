-- reader: title ベイグラントストーリー (Vagrant Story)
-- reader: reads each speech bubble's text once the game has typed it out
-- reader: version SLPS-02377
-- reader: build 9ad16bd401d589d613437d4ce27985b2e89ebaa6
-- reader: no hooks
-- reader: no layout where the bubbles are drawn isn't looked into

-- How the game keeps what it shows.
--
-- A room's or a scene's strings are loaded whole, each ending in 0xE7. The game's own codes, a glyph's number in
-- its font (MENU/FONT14.BIN, a 4-bit texture 128 wide holding two 2-bit layers: glyph k in layer k%2, cell k//2,
-- nine to a row of 14x14 cells):
--   0x00-0xE4       the glyph of that number: digits, capitals, signs, a few kanji, the kana
--   0xEC b          glyph b - 1;  0xED-0xF3 b: a block each, glyph = a base for the prefix + b (the odd prefixes hold
--                   0xA4 codes, the even 256); 0xF4 b and 0xF6 b likewise (0xF6's base read off a kanji in play)
--   0xE8            a new row
--   0xEB, 0xE5, 0xE6  marks of no picture (a page's wait, and others)
--   0xF5, 0xF8, 0xFA, 0xFB, 0xFF and a byte: who speaks, where the bubble goes, waits (no picture)
-- The table beside this script says the character of each code (tables/ps1/SLPS-02377.tbl).
--
-- The speech bubbles are records 0x30 bytes apart from BUBBLES on: a word pointing at the bubble's string, a byte
-- 0x14 past it that is not zero while the bubble is up (9 or 11), and one 5 before it whose bit 0x40 is set once
-- the string has typed out. Found in snaps of the opening's first pages: two bubbles up at once, one typing.
--
-- A bubble's text is said once it has typed out and stood STAND frames.
--
-- Not covered: menus, the item and help texts, the opening film's credits, battle numbers.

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
local BUBBLES, STRIDE, COUNT = 0x800F65D0, 0x30, 4
local SHOWN_AT, DONE_AT, DONE = 0x14, -5, 0x40
local LOW, HIGH = 0x80000000, 0x80200000
local MOST = 0x200 -- bytes of a string read at most
local STAND = 6

local TWO = { [0xEC] = true, [0xED] = true, [0xEE] = true, [0xEF] = true, [0xF0] = true, [0xF1] = true,
              [0xF2] = true, [0xF3] = true, [0xF4] = true, [0xF6] = true } -- a glyph's prefix
local CONTROL2 = { [0xF5] = true, [0xF7] = true, [0xF8] = true, [0xF9] = true, [0xFA] = true, [0xFB] = true,
                   [0xFC] = true, [0xFD] = true, [0xFE] = true, [0xFF] = true }

-- The build: two words of the program, which is in memory from power-on.
if mem.u32(0x80012000) ~= 0x27BD0018 or mem.u32(0x80018000) ~= 0xA4A0FF8E then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("SLPS-02377.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

local function character(code)
    return characters[code] or "\u{FFFD}"
end

--- A string's text, from its codes to its end.
local function decode(at)
    local raw = mem.read(at, MOST)
    if not raw then
        return nil
    end
    local out, i = {}, 1
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0xE7 then
            return table.concat(out), raw:sub(1, i)
        elseif b < 0xE5 then
            out[#out + 1] = character(raw:sub(i, i))
            i = i + 1
        elseif b == 0xE8 then
            out[#out + 1] = "\n"
            i = i + 1
        elseif TWO[b] then
            out[#out + 1] = character(raw:sub(i, i + 1))
            i = i + 2
        elseif CONTROL2[b] then
            i = i + 2
        else
            i = i + 1 -- 0xE5, 0xE6, 0xE9-0xEB: marks of no picture
        end
    end
    return nil
end

local said, before, stood = {}, {}, {}

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood = {}, {}, {}
end)

reader.on_frame(function()
    for k = 0, COUNT - 1 do
        local slot = BUBBLES + STRIDE * k
        local at = mem.u32(slot)
        local up = (mem.u8(slot + SHOWN_AT) or 0) ~= 0 and (mem.u8(slot + DONE_AT) or 0) & DONE ~= 0
        local page, raw
        if up and at and at >= LOW and at < HIGH then
            page, raw = decode(at)
        end
        if not page then
            before[k], stood[k] = nil, 0
        else
            local key = string.format("%08X:", at) .. raw
            stood[k] = key == before[k] and (stood[k] or 0) + 1 or 0
            before[k] = key
            if stood[k] >= STAND and said[k] ~= key then
                said[k] = key
                local shown = page:gsub("^%s+", ""):gsub("%s+$", "")
                if shown ~= "" then
                    reader.emit{ text = shown, channel = "dialogue", id = text.hash(key) }
                end
            end
        end
    end
end)
