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
