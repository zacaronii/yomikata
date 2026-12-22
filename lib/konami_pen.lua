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

return konami_pen
