-- reader: title 桃太郎伝説II (Momotarou Densetsu II, PC Engine)
-- reader: reads the message window's rows off the screen's tile map once they have typed out and stand
-- reader: version PCE-D9E1549A
-- reader: build d9e1549a
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game draws its text into the background's tile map (the BAT at the start of video memory: a 16-bit word a
-- cell, the tile's number in its low 11 bits, the map 64 cells across), each character two cells tall: its top
-- half on one row and its bottom half on the next. The font's tiles lie in pages of 64 characters, each page
-- rows of 16 tops then 16 bottoms (a character's bottom tile 0x10 after its top): from 0x100 the signs, digits
-- and capitals in the order of ASCII from 0x20; from 0x180 hiragana and from 0x200 katakana, each in the order
-- of the half-width katakana codes (JIS X 0201) from 0xA0 (a space, 。「」、・を, the small kana, ー, あ to ん). A
-- kana with its voicing mark has its top half drawn from tiles of their own (0x0A0 on), its bottom half the
-- kana's own, so a character is known by its bottom half, and voiced where its top half isn't its own. From 0x0E0
-- a few characters of their own (a kanji, "…"), each read in play.
--
-- The message window is a frame of tiles (the party's status and the command menu have the same frame, their
-- text in other tiles: of the framed windows, the one with the most characters these rules give is read): its top row a corner (0x081), a run of 0x088 and a corner (0x082),
-- its sides 0x085 and 0x086, its bottom row beginning 0x083. Its text is on pairs of rows from the second row
-- below the top to the bottom. The window is looked for on the map each frame; its rows are said once they have
-- stood the same for STILL frames, rows of nothing but spaces left out, each page once until another comes.
--
-- It reads video memory (the region `vram`): where the host doesn't give it, it reads nothing.
--
-- Where it shows. The screen shows the map scrolled: the game keeps the scroll it gives the video chip in RAM
-- (SCROLL_X and SCROLL_Y, words, copied there from what it asked for and written to the chip's BXR and BYR in its
-- vblank, but while HOLD's byte isn't 0: then no layout). A cell is on the screen at 8 a column less BXR, and 8 a
-- row less BYR less LINE_ONE, round the map (64 by 32 cells: the chip's MWR is 0x10 in every state seen). The
-- picture is the chip's 256 across from SCREENS' left, its lines from SCREENS' top, by the picture's size; another
-- size gets no layout. A character is two tiles stacked, so its box is 8 by 16: the pen steps 8 across and two rows
-- down, and the frame's bottom row is below its last pair. A page said is laid out over the window it was read from
-- once that has stood a frame showing it; closed when the window moves, changes or goes, or the screen scrolls. A
-- fade to black is in the chip's palette, which isn't read: the boxes stay while it fades.
--
-- Not covered: who speaks (the game doesn't show it but in the text), menus and other windows, fights' numbers.
-- A character the rules here don't give comes out as U+FFFD.

local MAP_ACROSS, MAP_ROWS = 64, 32
local TOP_LEFT, TOP, TOP_RIGHT, LEFT, BOTTOM_LEFT = 0x081, 0x088, 0x082, 0x085, 0x083
local MARKED_FIRST, MARKED_LAST = 0x0A0, 0x0DF     -- top halves of voiced kana
local BLANK = 0x080                                -- the window's own blank cell
-- Characters of their own from 0x0E0, a top tile over its bottom 0x10 after, read in play.
local OWN = { [0x0E3] = "両", [0x0E6] = "王", [0x0ED] = "…" }
local STILL = 20
local SCROLL_X, SCROLL_Y = 0x1F022F, 0x1F0231 -- $222F, $2231: the scroll the vblank writes to BXR and BYR
local HOLD = 0x1F0091   -- $2091, a byte: while not 0 the vblank leaves BXR and BYR as they were
local LINE_ONE = 0                          -- the map's line the screen's first shows, less BYR (from frames)
local SCREENS = { ["256x240"] = { 0, 0 } }  -- a picture's size: where the chip's screen is in it (from frames)

-- The build: a routine the game copies into the console's RAM and keeps there (seen the same from the title
-- through the opening).
if mem.read(0x1F1370, 15) ~= "\x88\xC0\xFF\xD0\xF5\xEE\x6C\x33\xEE\x6F\x33\xCA\xD0\xEC\x60" then
    error("this script is for another build of the game", 0)
end

local vram = mem.region("vram")

local function chars(s)
    local out = {}
    for ch in s:gmatch(utf8.charpattern) do out[#out + 1] = ch end
    return out
end
-- The half-width katakana codes from 0xA0, as hiragana and as katakana; ゛ and ゜ at their codes' places.
local HIRAGANA = chars("　。「」、・をぁぃぅぇぉゃゅょっーあいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわん゛゜")
local KATAKANA = chars("　。「」、・ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン゛゜")
local function pairs_of(from, to)
    local out, a, b = {}, chars(from), chars(to)
    for k = 1, #a do out[a[k]] = b[k] end
    return out
end
local VOICED = pairs_of("かきくけこさしすせそたちつてとはひふへほカキクケコサシスセソタチツテトハヒフヘホウ",
                        "がぎぐげござじずぜぞだぢづでどばびぶべぼガギグゲゴザジズゼゾダヂヅデドバビブベボヴ")

local function cell(row, col)
    row, col = row % MAP_ROWS, col % MAP_ACROSS
    local word = vram.u16(2 * (row * MAP_ACROSS + col))
    return word and word & 0x7FF or nil
end

--- The character a cell pair shows: the bottom half says which, the top half whether it is voiced.
local function character(top, bottom)
    if top == BLANK and bottom == BLANK then
        return "　"
    end
    if OWN[top] and bottom == top + 0x10 then
        return OWN[top]
    end
    for _, page in ipairs({ { 0x100, nil }, { 0x180, HIRAGANA }, { 0x200, KATAKANA } }) do
        local base, set = page[1], page[2]
        if bottom >= base and bottom < base + 0x80 and (bottom - base) & 0x10 ~= 0 then
            local index = ((bottom - base) >> 5) * 16 + (bottom & 0x0F)
            local ch
            if set then
                ch = set[index + 1]
            else
                local code = 0x20 + index
                ch = code == 0x20 and "　" or utf8.char(0xFF00 + code - 0x20)
            end
            if top ~= bottom - 0x10 then
                if top >= MARKED_FIRST and top <= MARKED_LAST then
                    ch = VOICED[ch] or "\u{FFFD}"
                else
                    ch = "\u{FFFD}"
                end
            end
            return ch
        end
    end
    return "\u{FFFD}"
end

local logged = {}   -- cells logged once, unknown to these rules

--- The framed windows on the map: each { top, left, right, bottom }.
local function find_windows()
    local found = {}
    for row = 0, MAP_ROWS - 1 do
        for col = 0, MAP_ACROSS - 2 do
            if cell(row, col) == TOP_LEFT and cell(row, col + 1) == TOP then
                local right = col + 1
                while right < col + MAP_ACROSS and cell(row, right) == TOP do
                    right = right + 1
                end
                if cell(row, right) == TOP_RIGHT then
                    for down = 3, MAP_ROWS - 1 do
                        local c = cell(row + down, col)
                        if c == BOTTOM_LEFT then
                            found[#found + 1] = { row, col, right, row + down }
                            break
                        elseif c ~= LEFT then
                            break
                        end
                    end
                end
            end
        end
    end
    return found
end

--- A window's rows as text, and how many of its characters are known and unknown.
local function text_of(w, log)
    local top, left, right, bottom = w[1], w[2], w[3], w[4]
    local rows, known, unknown = {}, 0, 0
    for row = top + 2, bottom - 2, 2 do
        local line = {}
        for col = left + 1, right - 1 do
            local t, b = cell(row, col), cell(row + 1, col)
            local ch = (t and b) and character(t, b) or "\u{FFFD}"
            if ch == "\u{FFFD}" then
                unknown = unknown + 1
                local mark = string.format("%03X/%03X", t or 0, b or 0)
                if log and t and b and not logged[mark] then
                    logged[mark] = true
                    reader.warn("unknown cell " .. mark .. " (top/bottom tile)")
                end
            elseif ch ~= "\u{3000}" then
                known = known + 1
            end
            line[#line + 1] = ch
        end
        while #line > 0 and line[#line] == "\u{3000}" do
            line[#line] = nil
        end
        rows[#rows + 1] = table.concat(line)
    end
    while #rows > 0 and rows[#rows] == "" do
        rows[#rows] = nil
    end
    return table.concat(rows, "\n"), known, unknown
end

--- The message window's text: of the framed windows, the one with the most characters these rules give, if
--- they outnumber those they don't (the party's status and the command menu are framed the same way, in other
--- tiles); and the window.
local function window_text()
    local best, most = nil, 0
    for _, w in ipairs(find_windows()) do
        local _, known, unknown = text_of(w, false)
        if known > unknown and known > most then
            best, most = w, known
        end
    end
    if best then
        return (text_of(best, true)), best     -- the cells it doesn't know logged once
    end
end

local said, last, stood = nil, nil, 0
local placed, last_key -- whether the said page is laid out, and the window and scroll a frame ago

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    placed, last_key = nil, nil
end)

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

--- Lays the said page out over window w, at the scroll the game has given the chip.
local function place(w, sx, sy)
    local width, height = reader.picture()
    local screen = SCREENS[string.format("%dx%d", width or 0, height or 0)]
    if not screen then
        return
    end
    local function at(row, col)
        local x = (8 * col - sx) % (8 * MAP_ACROSS)
        local y = (8 * row - sy - LINE_ONE) % (8 * MAP_ROWS)
        if x > 256 - 8 then
            return nil
        end
        return screen[1] + x, screen[2] + y
    end
    local top, left, right, bottom = w[1], w[2], w[3], w[4]
    local wx, wy = at(top, left)
    local ex, ey = at(bottom, right)
    if not wx or not ex or ex < wx or ey < wy or ey + 8 > screen[2] + height then
        return -- the window runs off the screen, or round it
    end
    local glyphs, r = {}, 0
    for row in (said .. "\n"):gmatch("(.-)\n") do
        if r > 0 then
            glyphs[#glyphs + 1] = false
        end
        local col = 0
        for _ in row:gmatch(utf8.charpattern) do
            col = col + 1
            local x, y = at(top + 2 + 2 * r, left + col)
            glyphs[#glyphs + 1] = x and { x, y, 8, 16 } or false
        end
        r = r + 1
    end
    reader.layout("message", { space = { width, height }, box = { wx, wy, ex + 8 - wx, ey + 8 - wy },
                               glyphs = glyphs })
    placed = true
end

reader.on_frame(function()
    if not vram then
        return
    end
    local page, w = window_text()
    stood = page == last and stood + 1 or 0
    last = page
    if page and page ~= "" and stood == STILL and page ~= said then
        unplace()
        said = page
        reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
    end
    -- The window as it shows: laid out over once it has stood a frame showing the page said.
    local sx, sy = mem.u16(SCROLL_X), mem.u16(SCROLL_Y)
    if mem.u8(HOLD) ~= 0 then
        sx = nil -- the chip's scroll may not be the copy's: no layout
    end
    local width, height = reader.picture()
    local key = w and sx and sy and table.concat({ w[1], w[2], w[3], w[4], sx, sy, width or 0, height or 0, page },
                                                 ",")
    if key ~= last_key then
        unplace() -- the window moved, changed or went, or the screen scrolled
    end
    if key and key == last_key and not placed and page == said then
        place(w, sx, sy)
    end
    last_key = key
end)
