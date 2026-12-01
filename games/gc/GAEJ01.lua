-- reader: title どうぶつの森e+ (Doubutsu no Mori e+)
-- reader: reads a speech bubble's page once it has stood
-- reader: version GAEJ01
-- reader: build GAEJ01-01
-- reader: no hooks
-- reader: no layout the bubble's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The game's code is a module loaded after the program starts (foresta.rel), and its variables come with it, at
-- the same places on each start of this build. A message is copied whole from the disc's file of messages
-- (forest_msg.arc, msg.bin) into mMsg_data (DATA), its text 0x20 bytes on; the talk's state is mMsg_window
-- (WINDOW), whose word at +0x0C points at DATA, and whose halfwords at +0xAF2 and +0xAC2 are where the page on
-- screen begins and where its last character is, counted from the text. Found in snaps of the opening's first
-- two pages.
--
-- A character is a byte: the table beside this script says which (the game's own codes). Other bytes:
--   0xCD        a new row
--   0x80 n ...  a tag of n bytes in all, which draws nothing, but for one: 0x80 n 0xFF 0x00 0x02 k and n - 6
--               characters puts those characters (a reading) where the k bytes after the tag are (a word
--               the game writes in kanji where it shows them; the opening shows the reading), so the reading
--               is kept and the k bytes are left out.
-- A page is said once where it begins and ends has stood STAND frames and its bytes aren't the page said last.
--
-- Not covered: who speaks (the name on the bubble's tab), names put into a page (the player's, the town's), a
-- choice's answers, the keyboard, letters and signs.

local WINDOW, DATA, TEXT = 0x812C3998, 0x812C4500, 0x20
local FIRST, LAST = 0xAF2, 0xAC2 -- halfwords in WINDOW: the page's first byte and its last character
local ROW, TAG = 0xCD, 0x80
local MOST = 0x740 -- the bytes of DATA
local STAND = 20

-- The build: the disc's id and version, which the console puts at the start of main memory.
if mem.read(0x80000000, 6) ~= "GAEJ01" or mem.u8(0x80000007) ~= 0x01 then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("GAEJ01.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- A page's bytes as text: its rows, without the blanks they end with.
local function decode(bytes)
    local rows, row, i = {}, {}, 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c == TAG then
            local n = bytes:byte(i + 1) or 2
            if n < 2 then
                n = 2
            end
            if bytes:byte(i + 2) == 0xFF and bytes:byte(i + 3) == 0x00 and bytes:byte(i + 4) == 0x02 and n > 6 then
                for k = i + 6, i + n - 1 do
                    row[#row + 1] = characters[string.char(bytes:byte(k))] or "\u{FFFD}"
                end
                i = i + n + (bytes:byte(i + 5) or 0)
            else
                i = i + n
            end
        elseif c == ROW then
            rows[#rows + 1] = table.concat(row)
            row, i = {}, i + 1
        else
            row[#row + 1] = characters[string.char(c)] or "\u{FFFD}"
            i = i + 1
        end
    end
    rows[#rows + 1] = table.concat(row)
    for k, r in ipairs(rows) do
        while r:sub(-3) == "\u{3000}" do
            r = r:sub(1, -4)
        end
        rows[k] = r
    end
    while #rows > 0 and rows[#rows] == "" do
        rows[#rows] = nil
    end
    while #rows > 0 and rows[1] == "" do
        table.remove(rows, 1)
    end
    return table.concat(rows, "\n")
end

--- The page on screen now as its bytes, or nil.
local function page()
    if mem.u32be(WINDOW + 0x0C) ~= DATA then
        return nil
    end
    local first, last = mem.u16be(WINDOW + FIRST), mem.u16be(WINDOW + LAST)
    if not first or not last or last < first or TEXT + last >= MOST then
        return nil
    end
    return mem.read(DATA + TEXT + first, last - first + 1)
end

local last_said, waiting, stood = nil, nil, 0

reader.on_state_loaded(function()
    last_said, waiting, stood = nil, nil, 0
end)

reader.on_frame(function()
    local bytes = page()
    if not bytes or bytes == last_said then
        waiting, stood = nil, 0
        return
    end
    if bytes ~= waiting then
        waiting, stood = bytes, 0
    end
    stood = stood + 1
    if stood >= STAND then
        last_said = bytes
        local text = decode(bytes)
        if text ~= "" then
            reader.emit({ text = text })
        end
    end
end)
