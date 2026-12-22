-- reader: title おいでよ どうぶつの森 (Oide yo Doubutsu no Mori)
-- reader: reads the talk window's page once it has had time to type out; where it's drawn
-- reader: version ADMJ
-- reader: build 20a59b76
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game's messages are Shift-JIS in the card's files (script/JPN/*.bmg, packed). The page on screen is copied
-- (Shift-JIS, a new row a 0x0A byte, ending in a zero) into memory the game takes as it needs it, and a word
-- points at it: found in snaps of the title's greeting and of the taxi's talk, where the page stood at
-- different places and the word pointed at each. There are two talk windows, objects 0x94 bytes apart (WINDOWS),
-- each with the word pointing at its page 0xA4 bytes in (the second is used indoors, the town hall's talk); a
-- window's page has the window's address just before it. The same word also points, for a moment, at other short
-- texts (a name's tab, a keyboard's labels), which don't have it. Inside a
-- page, 0x1A and a length start a command of that many bytes (a colour, a name put in, with zeros among them),
-- stepped over; the page ends at the first zero outside one.
--
-- The page is copied as it types, so it is said once it has stood long enough to have typed out (30 frames and one
-- a byte). A page may stop partway for a while (a command 0x1A 7 1 0 0 and a length, in the card's messages) and
-- then type on: the copy stands then too. The message itself is kept in an object a word points at (MESSAGE), and
-- a word CURSOR bytes into it points at where the typing has got to in the message: at such a stop for a moment,
-- then just past it while the stop lasts. Then the page isn't whole and isn't said (unless the message ends there).
-- (Found in snaps of four pages taken while they typed on after the stop, against 42 of whole pages, and in play:
-- a stop at the cursor alone held a page back 2 frames. The word holds something else, outside the object, at
-- times, and is let be.)
--
-- Where it shows (a fixed layout, the fallback: the game's state doesn't confirm where the page is drawn): on the
-- bottom screen, in the talk bubble, on a grid.
--   From the card's font (font/fontA, 16 by 16 pictures, one bit a dot): no character has ink past its 9th column
--   or outside rows 3 to 13. Measured on the pictures: a character takes 10 dots across, a row 16 down, from CORNER
--   on the 256 by 384 picture; both talk windows, outdoors and in, draw there. In the bar's 41 snaps the ink of
--   every character lies in its cell, a blank's cell is empty, and the only other dark ink in the bubble is the
--   arrow waiting for a press (right of the rows) and the name plate's edge (above them).
--   From the page in memory: which cells, and where rows break: the script walks the said page's own bytes, a box
--   for each two-byte character, the whole cell (a blank gets none); a row breaks at 0x0A. A page with a one-byte
--   character other than 0x0A isn't laid out (its width isn't known). A name put in is in the page as text.
--   A choice's box is drawn over the page's right side: while it is up the word at CHOICE isn't 0 (in the bar's
--   snaps: the 8 with the box, against 81 without, the same pages before the box came among them, and the
--   indoor ones), and the page isn't laid out.
--   The first talk window's page is laid out as window "talk", the second's (indoors) as "talk2".
--   Not found: a pen, or any word in memory saying where the window or the next character is. So if the game
--   shows a page in another window or place, these boxes are wrong, and nothing warns of it.
-- Closed when the page changes or goes.
--
-- Not covered: the choices drawn beside a page, menus, the letters' and the board's texts.

local WINDOWS, POINTER = { 0x0230EC9C, 0x0230ED30 }, 0xA4
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 400 -- bytes of a page read at most
local MESSAGE, CURSOR, SIZE = 0x0230EBF4, 0x8FC, 0x1000
local STOP = "\x1A\x07\x01"
local CORNER, STEP, DOWN = { 48, 328 }, 10, 16 -- the grid on the 256 by 384 picture
local CHOICE = 0x0230EEE8 -- word: not 0 while a choice's box is up (0x0230EF70 then, in the snaps)
local BLANK = "\x81\x40"

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE0C, 4) ~= "ADMJ" then
    error("this script is for another build of the game", 0)
end

local said, before, stood, placed = {}, {}, {}, {}

local function window_name(n)
    return n == 1 and "talk" or "talk2"
end

local function unplace(n)
    if placed[n] then
        reader.layout(window_name(n), nil)
        placed[n] = nil
    end
end

reader.on_state_loaded(function()
    reader.forget()
    for n in pairs(placed) do
        unplace(n)
    end
    said, before, stood, placed = {}, {}, {}, {}
end)

--- Whether a choice's box is up over the page.
local function choosing()
    return (mem.u32(CHOICE) or 0) ~= 0
end

--- Lays out window `n`'s page `chars` (the page's characters, as said, each with its bytes) as the text said has
--- them: `first` and `last` the characters kept after the said text's ends were trimmed.
local function lay_out(n, chars, first, last)
    local w, h = reader.picture()
    if w ~= 256 or h ~= 384 or choosing() then
        return
    end
    local glyphs, col, row = {}, 0, 0
    local left, top, right, bottom = math.huge, math.huge, 0, 0
    for k, ch in ipairs(chars) do
        local cell = false
        if ch == "\n" then
            col, row = 0, row + 1
        elseif #ch == 2 then
            if ch ~= BLANK then
                cell = { CORNER[1] + STEP * col, CORNER[2] + DOWN * row, STEP, DOWN }
            end
            col = col + 1
        else
            return -- a one-byte character: its width isn't known
        end
        if k >= first and k <= last then
            glyphs[#glyphs + 1] = cell
            if cell then
                left, top = math.min(left, cell[1]), math.min(top, cell[2])
                right, bottom = math.max(right, cell[1] + STEP), math.max(bottom, cell[2] + DOWN)
            end
        end
    end
    if right > 0 then
        reader.layout(window_name(n), { space = { w, h }, glyphs = glyphs,
                                        box = { left, top, right - left, bottom - top } })
        placed[n] = true
    end
end

-- Whether the typing has stopped partway in the page, to go on by itself.
local function stopped()
    local message = mem.u32(MESSAGE)
    if not message or message < LOW or message >= HIGH then
        return false
    end
    local at = mem.u32(message + CURSOR)
    if not at or at < message + 7 or at >= message + SIZE then
        return false
    end
    -- At the stop for a moment, then just past it while it waits (unless the message ends there).
    local near = mem.read(at - 7, 10)
    if not near or #near < 10 then
        return false
    end
    return near:sub(8, 10) == STOP or near:sub(1, 5) == STOP .. "\0\0" and near:byte(7) == 0 and near:byte(8) ~= 0
end

local function look(n, window)
    local at = mem.u32(window + POINTER)
    if not at or at < LOW or at >= HIGH then
        before[n] = nil
        unplace(n)
        return
    end
    if mem.u32(at - 4) ~= window then
        before[n] = nil
        unplace(n)
        return -- not a talk's page (a name's tab, a keyboard's label)
    end
    local bytes = mem.read(at, MOST)
    if not bytes then
        before[n] = nil
        unplace(n)
        return
    end
    local plain, i, ended = {}, 1, false
    while i <= #bytes do
        local b = bytes:byte(i)
        if b == 0 then
            ended = true
            break
        elseif b == 0x1A then
            i = i + math.max(2, bytes:byte(i + 1) or 2)
        elseif b >= 0x81 and b <= 0x9F or b >= 0xE0 and b <= 0xFC then
            plain[#plain + 1] = bytes:sub(i, i + 1)
            i = i + 2
        else
            plain[#plain + 1] = bytes:sub(i, i)
            i = i + 1
        end
    end
    local raw = bytes:sub(1, i - 1)
    if not ended or #raw < 2 then
        before[n] = nil
        unplace(n)
        return
    end
    local key = string.format("%08X:", at) .. raw
    if key ~= before[n] then
        unplace(n)
    end
    stood[n] = key == before[n] and not stopped() and (stood[n] or 0) + 1 or 0
    before[n] = key
    if placed[n] and choosing() then
        unplace(n)
    end
    if said[n] == key or stood[n] < 30 + #raw then
        return
    end
    said[n] = key
    local page = text.sjis(table.concat(plain)):gsub("^%s+", ""):gsub("%s+$", "")
    if page:find("%S") then
        reader.emit{ text = page, channel = "dialogue", window = window_name(n), id = text.hash(key) }
        local first, last = 1, #plain
        while plain[first]:find("^%s$") do
            first = first + 1
        end
        while plain[last]:find("^%s$") do
            last = last - 1
        end
        lay_out(n, plain, first, last)
    end
end

reader.on_frame(function()
    for n, window in ipairs(WINDOWS) do
        look(n, window)
    end
end)
