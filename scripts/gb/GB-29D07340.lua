-- reader: title ポケットモンスター 赤 (Pocket Monsters Aka, Game Boy)
-- reader: reads the message window's two rows once they have typed out and stand
-- reader: version GB-29D07340
-- reader: build 29d07340
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game keeps a copy of the screen's tiles in work RAM, 20 a row from SCREEN, and draws its message window
-- there: a frame on rows 12 to 17, the text on rows 14 and 16, columns 1 to 17 (column 18 of row 16 holds the
-- prompt's arrow, which blinks). The codes are the game's own, a byte each (the table beside this script, read
-- off the game's font in the cartridge). A kana's voicing marks are drawn over it, on the row above (13 or 15):
-- 0xE5 is ゛ and 0xE4 ゜. Katakana ヘ and リ share hiragana へ and り's glyphs and codes: one among katakana is
-- given as katakana.
--
-- The copy keeps a window's rows after the game has stopped showing it, so the rows count only while the
-- window shows: the game draws it as the LCD's window layer, on (LCDC, 0xFF40, bits 7 and 5) and on the screen
-- (WY, 0xFF4A, below 0x90; the game moves it to 0x90 to hide it). While it shows, its two rows are said when
-- the prompt's arrow (PROMPT, at row 16, column 18) shows that the page waits for the button, or, for a page
-- that ends without it, once they have stood the same for STILL frames; and when it is hidden, the rows it
-- showed are said if they had stood a moment (typed out; a character types every 3 frames). Each pair is said
-- once. A row scrolling up stands a moment with no arrow, shorter than STILL, and isn't said.
--
-- Where it shows. The LCD's window shows the copy's tiles from its top left, at WX - 7 across and WY down, once
-- the game has sent them to the window's map in video memory (0x9C00, or 0x9800 by LCDC bit 6; it sends a third
-- of the screen a frame). The cartridge is for the Super Game Boy too (its header's 0x146 is 3), and a host may
-- draw that border, as the harness's core does: the picture is then 256 by 224, the game's 160 by 144 in the
-- middle of it, from LEFT, DOWN. Without it the picture is the game's 160 by 144; a picture of any other size
-- gets no layout (reader.picture() says which). A character's cell is the 8 across its column steps by and the 16 down its row does, its marks' row above it.
-- A page said is laid out where the window shows once the map in video memory holds its rows (where a host gives
-- no video memory, once they have stood SETTLE frames), and closed when the window moves, changes or hides. The
-- prompt's arrow, which blinks, is no part of what the page shows. Rows said once the window is hidden are said
-- without a place.
--
-- Not covered: who speaks (the game doesn't show it), menus and other boxes (a choice, the start menu), the
-- screens before the story, and battles' text has not been looked at.
--
-- Offset evidence unavailable (2026-12-22 review): whether the boxes sit a part of a cell off their glyphs
-- can't be measured again: its pull request's snaps are gone, and the script lays nothing out on the kept
-- regression snaps.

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
local SCREEN = 0xC3A0 -- the copy of the screen's tiles, 20 a row
local WIDTH = 20
local TOP, BOTTOM = 12, 17 -- the window's frame
local ROWS = { 14, 16 } -- its text, each with its marks on the row above
local FIRST, LAST = 1, 17 -- the text's columns
local CORNER_TOP, CORNER_BOTTOM = 0x79, 0x7D -- the frame's left corners
local DAKUTEN, HANDAKUTEN = 0xE5, 0xE4
local STILL = 30 -- frames rows with no arrow stand before they are said (a row scrolling up stands about 26)
local PROMPT, ARROW = 0xC3A0 + 20 * 16 + 18, 0xEE -- the arrow that says a page waits
local LCDC, WY = 0xFF40, 0xFF4A -- the LCD's control and the window's row: whether the window shows
local TYPED = 4 -- frames rows stand before a window hidden is taken to have shown them whole
local WX = 0xFF4B -- the window's column, plus 7
local LEFT, DOWN = 48, 40 -- where the game's screen is in a 256 by 224 picture, inside the Super Game Boy's border
local SETTLE = 3 -- frames the game takes to send the window's tiles to video memory

-- The build: the cartridge's header, from its title to its checksum.
if mem.read(0x0134, 26) ~= "POKEMON RED\0\0\0\0\0" .. "01\x03\x03\x04\x03\x00\x33\x00\x32" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("GB-29D07340.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

local function pairs_of(from, to)
    local out = {}
    local a, b = {}, {}
    for ch in from:gmatch(utf8.charpattern) do a[#a + 1] = ch end
    for ch in to:gmatch(utf8.charpattern) do b[#b + 1] = ch end
    for k = 1, #a do out[a[k]] = b[k] end
    return out
end
local VOICED = pairs_of("かきくけこさしすせそたちつてとはひふへほカキクケコサシスセソタチツテトハヒフヘホウ",
                        "がぎぐげござじずぜぞだぢづでどばびぶべぼガギグゲゴザジズゼゾダヂヅデドバビブベボヴ")
local SEMI = pairs_of("はひふへほハヒフヘホ", "ぱぴぷぺぽパピプペポ")
local KATA = pairs_of("へべぺり", "ヘベペリ")

local function katakana(ch)
    return ch and ch >= "ァ" and ch <= "ヺ" or ch == "ー"
end

--- A row's text, and the column each of its characters is in.
local function row_text(row)
    local cells = {}
    for col = FIRST, LAST do
        local code = mem.u8(SCREEN + WIDTH * row + col)
        local mark = mem.u8(SCREEN + WIDTH * (row - 1) + col)
        local ch = code and characters[string.char(code)] or nil
        if ch and mark == DAKUTEN then
            ch = VOICED[ch] or ch
        elseif ch and mark == HANDAKUTEN then
            ch = SEMI[ch] or ch
        end
        cells[#cells + 1] = ch or ""
    end
    -- へ and り (and their voiced forms) among katakana are katakana.
    for k, ch in ipairs(cells) do
        if KATA[ch] then
            local before, after
            for m = k - 1, 1, -1 do if cells[m] ~= "" and cells[m] ~= "　" then before = cells[m] break end end
            for m = k + 1, #cells do if cells[m] ~= "" and cells[m] ~= "　" then after = cells[m] break end end
            if katakana(before) or katakana(after) then
                cells[k] = KATA[ch]
            end
        end
    end
    -- Spaces at the row's end aren't text (a row of nothing but spaces is empty).
    while #cells > 0 and (cells[#cells] == "" or cells[#cells] == "　") do
        cells[#cells] = nil
    end
    local columns = {}
    for k, ch in ipairs(cells) do
        for _ in ch:gmatch(utf8.charpattern) do
            columns[#columns + 1] = FIRST + k - 1
        end
    end
    return table.concat(cells), columns
end

local said, last, stood = nil, nil, 0
local standing, stood_with, settled, placed -- the said page's cells, the picture it was said with, frames since

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    standing, stood_with, settled, placed = nil, nil, 0, nil
end)

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

local function say(page, cells, picture)
    unplace()
    said = page
    reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
    standing, stood_with, settled = cells, picture, 0
end

--- What the window shows: its rows of text and marks, and where it is.
local function picture()
    local top = ROWS[1] - 1
    local rows = mem.read(SCREEN + WIDTH * top, WIDTH * (ROWS[#ROWS] - top + 1)) or ""
    return rows:sub(1, WIDTH * (ROWS[#ROWS] - top) + LAST + 1) .. string.char(mem.u8(WY) or 0, mem.u8(WX) or 0)
end

--- Whether the window's map in video memory holds what the copy has for its text (nil: no video memory).
local function sent()
    local vram = mem.region and mem.region("vram")
    if not vram then
        return nil
    end
    local map = (mem.u8(LCDC) or 0) & 0x40 ~= 0 and 0x1C00 or 0x1800
    for row = ROWS[1] - 1, ROWS[#ROWS] do
        local across = LAST - FIRST + 1
        if vram.read(map + 32 * row + FIRST, across) ~= mem.read(SCREEN + WIDTH * row + FIRST, across) then
            return false
        end
    end
    return true
end

--- Where the game's screen is in the picture, and the picture's size: nil for a picture of another size.
local function screen()
    local width, height = reader.picture()
    if width == 256 and height == 224 then
        return LEFT, DOWN, width, height
    elseif width == 160 and height == 144 then
        return 0, 0, width, height
    end
end

local function place()
    local left, down, width, height = screen()
    if not left then
        return
    end
    local x, y = left + (mem.u8(WX) or 7) - 7, down + (mem.u8(WY) or 0)
    local glyphs = {}
    for _, at in ipairs(standing) do
        glyphs[#glyphs + 1] = at and { x + 8 * at[1], y + 8 * (at[2] - 1), 8, 16 } or false
    end
    reader.layout("message", { space = { width, height }, box = { x, y + 8 * TOP, 8 * WIDTH, 8 * (BOTTOM - TOP + 1) },
                               glyphs = glyphs })
    placed = width .. "x" .. height
end

local function shown()
    local control, row = mem.u8(LCDC), mem.u8(WY)
    if not control or not row then
        return true -- a host without the registers: as before them
    end
    return control & 0xA0 == 0xA0 and row < 0x90
end

reader.on_frame(function()
    if not shown() then
        -- Hidden now: the rows it showed last, if they were typed out and not said yet.
        unplace()
        if last and last ~= "" and last ~= said and stood >= TYPED then
            say(last, nil, nil)
        end
        last, stood, standing = nil, 0, nil
        return
    end
    if mem.u8(SCREEN + WIDTH * TOP) ~= CORNER_TOP or mem.u8(SCREEN + WIDTH * BOTTOM) ~= CORNER_BOTTOM then
        unplace()
        last, stood, standing = nil, 0, nil
        return
    end
    local now = picture()
    if now ~= stood_with then
        unplace() -- the window moved or shows something else
        standing = nil
    elseif placed and placed ~= table.concat({ reader.picture() }, "x") then
        unplace() -- the picture's size changed: laid out again below, where it is now
    end
    local rows, cells = {}, {}
    for _, row in ipairs(ROWS) do
        local line, columns = row_text(row)
        if line ~= "" then
            if #rows > 0 then
                cells[#cells + 1] = false
            end
            rows[#rows + 1] = line
            for _, column in ipairs(columns) do
                cells[#cells + 1] = { column, row }
            end
        end
    end
    local page = table.concat(rows, "\n")
    stood = page == last and stood + 1 or 0
    last = page
    local waits = mem.u8(PROMPT) == ARROW
    if page ~= "" and (stood >= STILL or waits) and page ~= said then
        say(page, cells, now)
    end
    if standing and not placed then
        settled = settled + 1
        local video = sent()
        if video or (video == nil and settled > SETTLE) then
            place()
        end
    end
end)
