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
--   0xEC b          glyph b - 1;  0xED-0xF3 b: a block each, glyph = BLOCK[prefix] + b (the odd prefixes hold
--                   0xA4 codes, the even 256); 0xF4 b and 0xF6 b likewise (0xF6's base read off a kanji in play)
--   0xE8            a new row
--   0xEB, 0xE5, 0xE6  marks of no picture (a page's wait, and others)
--   0xF5, 0xF8, 0xFA, 0xFB, 0xFF and a byte: who speaks, where the bubble goes, waits (no picture)
-- The table beside this script says the character of each glyph by its number.
--
-- The speech bubbles are records 0x30 bytes apart from BUBBLES on: a word pointing at the bubble's string, a byte
-- 0x14 past it that is not zero while the bubble is up (9 or 11), and one 5 before it whose bit 0x40 is set once
-- the string has typed out. Found in snaps of the opening's first pages: two bubbles up at once, one typing.
--
-- A bubble's text is said once it has typed out and stood STAND frames.
--
-- Not covered: menus, the item and help texts, the opening film's credits, battle numbers.

local BUBBLES, STRIDE, COUNT = 0x800F65D0, 0x30, 4
local SHOWN_AT, DONE_AT, DONE = 0x14, -5, 0x40
local LOW, HIGH = 0x80000000, 0x80200000
local MOST = 0x200 -- bytes of a string read at most
local STAND = 6

local BLOCK = { [0xED] = 0x100, [0xEE] = 0x1A4, [0xEF] = 0x2A4, [0xF0] = 0x348, [0xF1] = 0x448, [0xF2] = 0x4EC,
                [0xF3] = 0x5EC, [0xF4] = 0x690, [0xF6] = 0x738 }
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

local function glyph(n)
    return characters[string.pack(">I2", n)] or "\u{FFFD}"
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
            out[#out + 1] = glyph(b)
            i = i + 1
        elseif b == 0xE8 then
            out[#out + 1] = "\n"
            i = i + 1
        elseif b == 0xEC then
            out[#out + 1] = glyph((raw:byte(i + 1) or 1) - 1)
            i = i + 2
        elseif BLOCK[b] then
            out[#out + 1] = glyph(BLOCK[b] + (raw:byte(i + 1) or 0))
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
