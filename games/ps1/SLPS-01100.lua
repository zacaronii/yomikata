-- reader: title テイルズ オブ デスティニー (Tales of Destiny)
-- reader: reads the message window, a page at a time once it is typed whole; a page's first row is the speaker's name
-- reader: version SLPS-01100
-- reader: build eba83e945427714cc1a2c0d8728f5821d5f60bea
-- reader: no hooks

-- How the game keeps its text.
--
-- A stretch of script, several pages with a 0x0C byte between them, is copied into one buffer (TEXT) as
-- Shift-JIS up to a zero byte. READING is the address the game is reading the stretch at, about one character
-- ahead of what is drawn, and 0 once the stretch's last page is typed out. STATE is the window's: 0 none,
-- 1 opening, 2 closing, 3 typing or the last page complete, 4 waiting with more pages to come, 6 moving on.
--
-- The page on screen is the last one that begins at or before READING; with READING at 0, the stretch's last.
-- A page is emitted once it is typed whole: when READING has got to the page's end (the 0x0C after it, or the
-- stretch's end), or is 0. Before, it was emitted as the window got to it, and a picture taken soon after
-- showed it half typed (found in a snap 60 frames after a page began: READING at offset 29 of a page ending
-- at 35).
--
-- Where it is drawn: the window's text is one picture the game draws into, shown at the window's place (WINDOW:
-- x, y, width, height, half words). Its characters are on a grid of 16 by 16 from that corner, a row of the page
-- to each row of the grid (the name in the first): read off the pictures, where no ink in the window was outside
-- those cells; a space has none. A page with a one-byte character isn't laid out (how wide one is drawn wasn't seen).
--
-- Battles, shops, menus and choices weren't reached.

local TEXT = 0x801C1870    -- the stretch of script the window is showing
local READING = 0x801BEA34 -- word: where the game is reading it, or 0
local STATE = 0x801BEA3A   -- half word: the window's state, 0 with no window
local LONGEST = 2048
local WINDOW = 0x801BEA20  -- half words: x, y, width, height
local CELL = 16
local SPACE = "\x81\x40" -- drawn empty: no box
local NEXT_PAGE = "\x0C"

-- Three calls in the game's code.
if mem.u32(0x800B0840) ~= 0x0C03DFA3 or mem.u32(0x80161B20) ~= 0x0C0586CF or mem.u32(0x80123B38) ~= 0x0C04A19D then
    error("this script is for another build of the game", 0)
end

--- The page of `stretch` that begins last at or before `at` (an offset into it) and has anything in it, and the
--- offset its end stands at (its 0x0C, or the stretch's end); with `at` outside the stretch, its last page that
--- has. No byte of a Shift-JIS character is 0x0C, so the breaks are found as they stand.
local function page_at(stretch, at)
    local inside = at >= 0 and at <= #stretch
    local found, ends
    local start = 1
    while true do
        local stop = stretch:find(NEXT_PAGE, start, true)
        local last = (stop or #stretch + 1) - 1
        if last >= start and (start - 1 <= at or not inside) then
            found, ends = stretch:sub(start, last), last
        end
        if not stop then
            return found, ends
        end
        start = stop + 1
    end
end

local placed = false
local said = nil -- the page said last, whose layout is up

local function unplace()
    if placed then
        reader.layout("dialogue", nil)
        placed = false
    end
    said = nil
end

--- The characters of a Shift-JIS row, each its two bytes; nil when it has a one-byte character.
local function characters(row)
    local out, i = {}, 1
    while i <= #row do
        local lead = row:byte(i)
        if not (lead >= 0x81 and lead <= 0x9F or lead >= 0xE0 and lead <= 0xFC) or i == #row then
            return nil
        end
        out[#out + 1] = row:sub(i, i + 1)
        i = i + 2
    end
    return out
end

--- Lays out `page` (Shift-JIS, rows split by line breaks) on the window's grid; nothing when a row has a one-byte
--- character or the page doesn't fit the window.
local function place(page)
    local x, y, width, height = string.unpack("<i2i2i2i2", mem.read(WINDOW, 8) or string.rep("\0", 8))
    local glyphs, rows, widest = {}, 0, 0
    for row in (page .. "\n"):gmatch("(.-)\n") do
        local chars = characters(row)
        if not chars or #chars * CELL > width then
            unplace()
            return
        end
        if rows > 0 then
            glyphs[#glyphs + 1] = false
        end
        for column, char in ipairs(chars) do
            for _ in utf8.codes(text.sjis(char)) do
                glyphs[#glyphs + 1] = char ~= SPACE and { x + CELL * (column - 1), y + CELL * rows, CELL, CELL }
            end
        end
        rows, widest = rows + 1, math.max(widest, #chars)
    end
    if rows * CELL > height or widest == 0 then
        unplace()
        return
    end
    reader.layout("dialogue", { space = { 256, 240 }, glyphs = glyphs, box = { x, y, widest * CELL, rows * CELL } })
    placed = true
end

reader.on_state_loaded(function()
    reader.forget()
    unplace()
end)

reader.on_frame(function()
    if (mem.u16(STATE) or 0) == 0 then
        reader.forget("page")
        unplace()
        return
    end
    local reading = mem.u32(READING)
    if not reading then
        return
    end
    local page, ends = page_at(mem.cstr(TEXT, LONGEST), reading - TEXT)
    if not page or (reading ~= 0 and reading - TEXT < ends) then
        if page ~= said then
            unplace() -- the next page types: the boxes of the one before aren't over it
        end
        return -- no page, or still typing
    end
    if reader.changed("page", page) then
        reader.emit{ text = text.sjis(page), id = text.hash(page), window = "dialogue" }
        place(page)
        said = page
    end
end)
