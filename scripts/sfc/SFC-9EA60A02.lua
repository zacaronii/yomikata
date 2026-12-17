-- reader: title ファイナルファンタジーV (Final Fantasy V, Super Famicom)
-- reader: reads the message window's page from the game's own page buffer once it stands
-- reader: version SFC-9EA60A02
-- reader: build 9ea60a02
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The script lies in the cartridge with its own codes (a kanji is 0x1E or 0x1F and a byte, some codes are words of
-- a dictionary, others insert a character's name or indent a row). The game unpacks a page whole into PAGE in work
-- RAM, laid out as the window shows it: ROWS rows of ACROSS cells, a byte a cell, the dictionary's words and the
-- names written out, a kanji as its second byte only, with a byte for each cell at LEADS saying which it was (1 for
-- 0x1E, 2 for 0x1F, 0 for any other code). 0xFF is a blank cell; a row's text ends at 0x01 or 0x00 (the rest of
-- the row is filler), and 0x17 ends the page's text (a wait follows). 0x0C is a pause, shown as a gap. The table
-- beside this script gives the kana and signs by code (Final Fantasy VI's own codes for them, held against this
-- game's pages, and those it hasn't got read in play) and the kanji as their two bytes, read in play.
--
-- The page is in the buffer before its window opens, and stays there after it closes (and through a state's load):
-- WINDOW is OPEN while the message window is up and shows its page (0 with no window, 1 and 2 as it opens or
-- closes; seen over every snap with a window and without one), and a page is held to stand only while it is.
--
-- A page is said once PAGE and LEADS have stood the same for STILL frames with its window open; rows of nothing but
-- spaces are left out, and the spaces a row is indented by. Each page once, until another comes.
--
-- Where a character is drawn. The window's row is at WINDOW_ROW, in rows of 16 pixels on the console's screen (1 at
-- the top, 8 at the bottom: the only two seen); the picture starts a line below the screen's top (the console
-- hides its first line), so the window's frame is at 16 * row - 1, WIDE by TALL from LEFT, and the page's cell r, c
-- at x = TEXT_X + 13 * c, y = 16 * row + 9 + 16 * r, 12 by 12. Measured off the frames of the game's sessions
-- (the 13 pixels a cell, the 9 down), not worked out from its program. The page is typed into the window a
-- character at a time; TYPED is how far into PAGE the game has read, two cells ahead of the last one drawn (both
-- while the page types and once it stands, when it is two past the page's end), so the cells before TYPED - 2 are
-- the ones on screen. A shaking screen moves the whole picture a pixel, the boxes not.
--
-- Not covered: menus, a fight's messages, the screens before the story. A code the table hasn't got comes out as
-- U+FFFD.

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
local PAGE, LEADS = 0x7E19D3, 0x7E1A13
local ROWS, ACROSS = 4, 16
local CELLS = ROWS * ACROSS
local BLANK, ROW_END, PAGE_END, CLOSE, PAUSE = 0xFF, 0x01, 0x00, 0x17, 0x0C
local LEAD_BYTES = { 0x1E, 0x1F }
local WINDOW, OPEN = 0x7E0BB5, 5
local STILL = 6
local WINDOW_ROW, TYPED = 0x7E0BB4, 0x7E0BAB
local LEFT, WIDE, TALL, TEXT_X = 16, 224, 80, 24
local SPACE = { 256, 224 }

-- The build: the cartridge's header (its title), in its first bank.
if mem.read(0xC0FFC0, 21) ~= "FINAL FANTASY 5      " then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("SFC-9EA60A02.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- The page's text, and beside it each of its code points' cell in PAGE (counted from 0), false for a line break or
--- a gap.
local function page_text(cells, leads)
    local kept, at = {}, {}
    for r = 0, ROWS - 1 do
        local row, where, closed = {}, {}, false
        for i = r * ACROSS + 1, (r + 1) * ACROSS do
            local b, lead = cells:byte(i), leads:byte(i)
            if lead == 0 and (b == ROW_END or b == PAGE_END or b == CLOSE) then
                closed = b == CLOSE
                break
            elseif lead == 0 and b == PAUSE then
                -- a pause: the blanks around it already make its gap
            elseif lead == 0 and b == BLANK then
                if #row > 0 and row[#row] ~= "\u{3000}" then
                    row[#row + 1], where[#row + 1] = "\u{3000}", false
                end
            elseif lead ~= 0 then
                row[#row + 1] = characters[string.char(LEAD_BYTES[lead] or 0, b)] or "\u{FFFD}"
                where[#row] = i - 1
            else
                row[#row + 1] = characters[string.char(b)] or "\u{FFFD}"
                where[#row] = i - 1
            end
        end
        while row[#row] == "\u{3000}" do
            row[#row], where[#row] = nil, nil
        end
        if #row > 0 then
            if #kept > 0 then
                at[#at + 1] = false -- the line break
            end
            kept[#kept + 1] = table.concat(row)
            for n, ch in ipairs(row) do
                -- A character the table gives as more than one code point has a box for each.
                for _ in utf8.codes(ch) do
                    at[#at + 1] = where[n]
                end
            end
        end
        if closed then
            break
        end
    end
    return table.concat(kept, "\n"), at
end

local said, last, stood = nil, nil, 0
local placed, shown, reported = nil, nil, nil

--- Closes the layout: the page said last isn't shown any more.
local function unplace()
    if reported then
        reader.layout("message", nil)
    end
    placed, shown, reported = nil, nil, nil
end

--- Reports where the page said last is drawn, as far as it is typed, when that has changed.
local function lay_out()
    local row, typed = mem.u8(WINDOW_ROW), mem.u8(TYPED)
    if not row or not typed then
        unplace()
        return
    end
    local glyphs, key = {}, { row }
    for i, cell in ipairs(placed) do
        local box = false
        if cell and cell < typed - 2 then
            box = { TEXT_X + 13 * (cell % ACROSS), 16 * row + 9 + 16 * (cell // ACROSS), 12, 12 }
        end
        glyphs[i] = box
        key[#key + 1] = box and cell or "-"
    end
    key = table.concat(key, " ")
    if key ~= reported then
        reported = key
        reader.layout("message", { space = SPACE, box = { LEFT, 16 * row - 1, WIDE, TALL }, glyphs = glyphs })
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    placed, shown, reported = nil, nil, nil
end)

reader.on_frame(function()
    local cells, leads = mem.read(PAGE, CELLS), mem.read(LEADS, CELLS)
    if not cells or #cells < CELLS or not leads or #leads < CELLS then
        return
    end
    local now = cells .. leads
    if placed and (mem.u8(WINDOW) ~= OPEN or now ~= shown) then
        unplace() -- the window shut, or the next page is coming into the buffer
    elseif placed then
        lay_out()
    end
    if mem.u8(WINDOW) ~= OPEN then
        -- No window showing its page: what the buffer holds is yet to be shown, was said already, or belongs to
        -- no page on screen.
        last, stood = nil, 0
        return
    end
    stood = now == last and stood + 1 or 0
    last = now
    if stood ~= STILL then
        return
    end
    local page, at = page_text(cells, leads)
    -- Before the story the buffer holds no page (zeros, which the table doesn't give): not a page.
    local unknown = select(2, page:gsub("\u{FFFD}", ""))
    local known = utf8.len((page:gsub("\u{FFFD}", ""):gsub("\u{3000}", ""):gsub("\n", ""))) or 0
    if page ~= "" and known > unknown then
        if page ~= said then
            said = page
            reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
        end
        -- Placed whenever a page stands, said before or not: a window shut and opened on the same page shows it again.
        if not placed then
            placed, shown, reported = at, now, nil
            lay_out()
        end
    end
end)
