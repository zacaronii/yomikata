-- reader: title 天外魔境II 卍MARU (Tengai Makyou II: Manji Maru)
-- reader: reads a message window's page once the game has typed it out and waits for the button
-- reader: version PCECD-92261ECE
-- reader: build 92261ece
-- reader: no hooks

-- How the game keeps what it shows.
--
-- A message is unpacked whole into the card's RAM before the window types it, and stays there while it is
-- shown. A word in the console's own 8 KB (AT) is where the window has got to: an address as the program
-- sees it, 0xE000 and up, the card's RAM from 0xD0000 being what it sees there (BUFFER). As a page types, AT
-- walks through it, and it stands on the code that waits for the button until the button comes.
--
-- A message is Shift-JIS for kanji and signs (two bytes, the first 0x81-0x9F or 0xE0-0xEF), and one byte
-- for the rest: 0xA0-0xDF (the half-width katakana codes, standing for hiragana) and 0x20-0x7F (voiced kana,
-- digits and the commonest kanji). The game turns each one-byte code into Shift-JIS with a table of its own
-- (TABLE: two bytes for each code, 0xA0-0xDF first and 0x20-0x7F after), and the script uses that table as
-- the game has it in memory. Other bytes:
--   0x0D        a new row
--   0x0E, 0x0F  the kana between are katakana
--   0x12        wait for the button; the next page, if any, follows
--   0x0C        a new page begins (after 0x12)
--   0x00        the message's end (after its last 0x12)
-- The table has a bar for 0x21, which the game's font draws as a double exclamation mark.
--
-- So a page is the bytes from the last 0x00, 0x0C or 0x12 before its 0x12, and it is said once AT stands on
-- that 0x12. AT stands there a few frames once the page has typed out, then just past it for as long as the page
-- waits for the button (seen frame by frame in play); the press moves it further on. So the page is waited on
-- while AT is on its 0x12 or just past it.
--
-- Where it shows. The window is drawn into the video chip's map of the screen's cells (BAT: 64 by 32 cells at the
-- video memory's start, a word each, its low 12 bits the tile), at the cells the screen shows: its top left
-- corner is the tile CORNER, with TOP right of it and SIDE below. The screen shows the map scrolled: the game keeps
-- the scroll it gives the chip in its own RAM (SCROLL_X and SCROLL_Y, words), and a cell is on the screen at 8 a
-- column less the one and 8 a row less the other, round the map. A page's row r (its rows counted as the message
-- has them, empty ones too) starts two cells right of the corner and 1 + 2r cells below it; its characters are 12
-- dots apart, each 12 wide in a row 16 high (the font is the System Card's 12 by 12, which isn't in the memory the
-- core gives, so it isn't read). The picture is the chip's 256 by 240; another size gets no layout. A page said
-- is laid out once the window has stood STILL frames with each character's cells drawn (not the window's blank
-- tile, BLANK), the same corner and scroll; closed when the page moves on, the window goes or moves, or the screen
-- scrolls. A fade is in the chip's palette, which isn't read: the boxes stay while it fades. It reads video memory
-- (the region `vram`): where the host doesn't give it, no layout.
--
-- Not covered: who speaks (the game shows no name), menus and fights' texts, choices; a page the player cuts
-- short is still said whole (it is read from the message, not the screen). That the program's 0xE000 is the
-- card's RAM at 0xD0000 is as it was in every scene played (the house, the village, the shrine), not known
-- to hold everywhere: where it doesn't, AT points at no 0x12 there and nothing is said.

local AT = 0x1F0095 -- word: where the window has got to, as the program sees it
local SEEN, BUFFER = 0xE000, 0xD0000 -- the program's 0xE000 is the card's RAM at 0xD0000
local TABLE = 0xD4E8E -- two bytes (Shift-JIS) for each one-byte code: 0xA0-0xDF, then 0x20-0x7F
local WAIT, PAGE, FINISH, ROW, KATAKANA, HIRAGANA = 0x12, 0x0C, 0x00, 0x0D, 0x0E, 0x0F
local MOST = 0x200 -- bytes looked back through for a page's start
-- The table's first entries as the game has them (a full-width space, 。, 「 and 」): a check that it is there.
local TABLE_START = "\x81\x40\x81\x42\x81\x75\x81\x76"
-- Where it shows (above).
local MAP_ACROSS, MAP_ROWS = 64, 32
local CORNER, TOP, SIDE, BLANK = 0x0C9, 0x0CA, 0x0D1, 0x0C8
local SCROLL_X, SCROLL_Y = 0x1F020C, 0x1F0210 -- $220C, $2210: the scroll the game gives the chip
local PEN, LINE, ACROSS = 12, 16, 256
local STILL = 4
local vram = mem.region("vram")

-- The build: the table's entries for 0x20-0x2F (a space, the bar, and the fourteen kanji the game gave codes of
-- one byte first), there from the title on. Not there in the console's first moments, before the game runs.
if mem.read(TABLE + 2 * 0x40, 32) ~= "\x81\x40\x81\x62\x91\xE5\x90\x6C\x8E\x71\x97\x6C\x8C\xA9\x93\x56"
                                    .. "\x90\x5F\x93\x81\x8D\x95\x91\xBA\x8D\x91\x90\x85\x8E\xE8\x88\xEA" then
    error("this script is for another build of the game", 0)
end

--- The two Shift-JIS bytes the game draws for a one-byte code, or nil.
local function from_table(table_bytes, code)
    local k = code >= 0xA0 and code - 0xA0 or 0x40 + code - 0x20
    return table_bytes:sub(2 * k + 1, 2 * k + 2)
end

--- Hiragana as katakana.
local function katakana(s)
    local out = {}
    for _, c in utf8.codes(s) do
        out[#out + 1] = utf8.char((c >= 0x3041 and c <= 0x3096) and c + 0x60 or c)
    end
    return table.concat(out)
end

--- A page's bytes as text.
local function decode(bytes, table_bytes)
    local out, run, kata = {}, {}, false
    local function flush()
        if #run > 0 then
            local s = text.sjis(table.concat(run))
            out[#out + 1] = kata and katakana(s) or s
            run = {}
        end
    end
    local i = 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if (c >= 0x81 and c <= 0x9F) or (c >= 0xE0 and c <= 0xEF) then
            run[#run + 1] = bytes:sub(i, i + 1)
            i = i + 2
        else
            if c == 0x21 then
                flush()
                out[#out + 1] = "\u{203C}"
            elseif c >= 0x20 and c <= 0x7F or c >= 0xA0 and c <= 0xDF then
                run[#run + 1] = from_table(table_bytes, c)
            elseif c == ROW then
                flush()
                out[#out + 1] = "\n"
            elseif c == KATAKANA or c == HIRAGANA then
                flush()
                kata = c == KATAKANA
            end
            i = i + 1
        end
    end
    flush()
    return table.concat(out)
end

--- Each code point of a page's text, in order: its row and its place in the row (false for a row's end).
local function slots_of(shown)
    local out, row, column = {}, 0, 0
    for _, c in utf8.codes(shown) do
        if c == 10 then
            out[#out + 1] = false
            row, column = row + 1, 0
        else
            out[#out + 1] = { row = row, column = column, space = c == 0x3000 }
            column = column + 1
        end
    end
    return out
end

--- The tile at a cell of the chip's map, round it.
local function tile_at(col, row)
    return vram.u16(2 * ((row % MAP_ROWS) * MAP_ACROSS + col % MAP_ACROSS)) & 0xFFF
end

--- The window's corner cell on the map, nil where there is none or more than one.
local function corner()
    local found
    for row = 0, MAP_ROWS - 1 do
        for col = 0, MAP_ACROSS - 1 do
            if tile_at(col, row) == CORNER and tile_at(col + 1, row) == TOP and tile_at(col, row + 1) == SIDE then
                if found then
                    return nil
                end
                found = { col, row }
            end
        end
    end
    return found
end

local said, before, stood = nil, nil, 0
local page = nil              -- the page said: where it waits, its slots
local placed, last, still = false, nil, 0

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed, last, still = false, nil, 0
end

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood = nil, nil, 0
    page, placed, last, still = nil, false, nil, 0
end)

--- Lays the page out while it waits at `where` and its window has stood STILL frames where it is.
local function lay_out(where)
    if not page or page.where ~= where or not vram then
        unplace()
        return
    end
    local width, height = reader.picture()
    local sx, sy = mem.u16(SCROLL_X), mem.u16(SCROLL_Y)
    local at = corner()
    if width ~= ACROSS or height ~= 240 or not sx or not sy or not at then
        unplace()
        return
    end
    local x0, y0 = (at[1] * 8 - sx) % (8 * MAP_ACROSS), (at[2] * 8 - sy) % (8 * MAP_ROWS)
    local glyphs = {}
    for i, slot in ipairs(page.slots) do
        if slot then
            local x, y = x0 + 16 + PEN * slot.column, y0 + 8 + LINE * slot.row
            if x + PEN > width or y + LINE > height then
                unplace()
                return
            end
            if not slot.space then
                -- the character's cells drawn: one of the tiles under it isn't the window's blank
                local col, row = at[1] + 2 + (PEN * slot.column) // 8, at[2] + 1 + 2 * slot.row
                local drawn = false
                for c = col, at[1] + 2 + (PEN * slot.column + PEN - 1) // 8 do
                    drawn = drawn or tile_at(c, row) ~= BLANK or tile_at(c, row + 1) ~= BLANK
                end
                if not drawn then
                    unplace()
                    return
                end
            end
            glyphs[i] = { x, y, PEN, LINE }
        else
            glyphs[i] = false
        end
    end
    local key = table.concat({ at[1], at[2], sx, sy }, ",")
    if key ~= last then
        unplace()
        last = key
    end
    still = still + 1
    if not placed and still >= STILL then
        local x1, y1 = x0, y0
        for _, g in ipairs(glyphs) do
            if g then
                x1, y1 = math.max(x1, g[1] + g[3]), math.max(y1, g[2] + g[4])
            end
        end
        reader.layout("message", { space = { width, height }, box = { x0 + 16, y0 + 8, x1 - x0 - 16, y1 - y0 - 8 },
                                   glyphs = glyphs })
        placed = true
    end
end

reader.on_frame(function()
    local at = mem.u16(AT)
    if not at or at < SEEN then
        before = nil
        unplace()
        return
    end
    local where = BUFFER + at - SEEN
    if mem.u8(where) ~= WAIT and mem.u8(where - 1) == WAIT then
        where = where - 1 -- just past the 0x12: the page waits for the button
    end
    stood = where == before and stood + 1 or 0
    before = where
    if mem.u8(where) ~= WAIT then
        said = nil -- the page was passed: the same one shown again is said again
        page = nil
        unplace()
        return
    end
    if stood < 1 or said == where then
        lay_out(where)
        return
    end
    local table_bytes = mem.read(TABLE, 2 * 160)
    if not table_bytes or #table_bytes < 2 * 160 or table_bytes:sub(1, #TABLE_START) ~= TABLE_START then
        return
    end
    local back = math.min(MOST, where - BUFFER)
    local bytes = mem.read(where - back, back)
    if not bytes or #bytes < back then
        return
    end
    local first = 1
    for i = #bytes, 1, -1 do
        local c = bytes:byte(i)
        if c == WAIT or c == PAGE or c == FINISH then
            first = i + 1
            break
        end
    end
    said = where
    local shown = decode(bytes:sub(first), table_bytes)
    local slots = slots_of(shown)
    -- Without the blanks and empty rows a page begins and ends with (and their slots).
    local from, to = 1, #slots
    for _, edge in ipairs({ "\u{3000}", "\n" }) do
        while shown:sub(1, #edge) == edge do
            shown, from = shown:sub(#edge + 1), from + 1
        end
    end
    local trimmed = true
    while trimmed do
        trimmed = false
        for _, edge in ipairs({ "\u{3000}", "\n" }) do
            if #shown >= #edge and shown:sub(-#edge) == edge then
                shown, to, trimmed = shown:sub(1, -#edge - 1), to - 1, true
            end
        end
    end
    local kept = {}
    for i = from, to do
        kept[#kept + 1] = slots[i]
    end
    page = nil
    unplace()
    if shown:find("%S") then
        reader.emit{ text = shown, channel = "dialogue", id = text.hash(string.format("%05X", where) .. shown),
                     window = "message" }
        page = { where = where, slots = kept }
    end
    lay_out(where)
end)
