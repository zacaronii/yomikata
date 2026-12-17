-- reader: title ポケットモンスター 銀 (Pocket Monsters Gin, Game Boy Color)
-- reader: reads the message window's two rows once they have typed out and stand
-- reader: version CGB-AAXJ
-- reader: build dc152f29
-- reader: no hooks

-- How the game keeps what it shows. As in its sister cartridge Pocket Monsters Kin (games/gbc/CGB-AAUJ.lua), whose
-- script this is but for the header; that one is Pocket Monsters Aka's (games/gb/GB-29D07340.lua) but for how a
-- window is known to show and the arrow's place.
--
-- The game keeps a copy of the screen's tiles in work RAM, 20 a row from SCREEN, and draws its message window
-- there: a frame on rows 12 to 17, the text on rows 14 and 16, columns 1 to 18 (column 18 of row 17, the frame's
-- bottom, holds the prompt's arrow, which blinks). The codes are the game's own, a byte each (the table beside
-- this script, Aka's: this cartridge's font has the same glyphs under the same codes). A kana's voicing marks
-- are drawn over it, on the row above (13 or 15): 0xE5 is ゛ and 0xE4 ゜. Katakana ヘ and リ share hiragana へ
-- and り's glyphs and codes: one among katakana is given as katakana.
--
-- Unlike Aka's, this game draws the window into the screen's own tiles, not on the LCD's window layer (it keeps
-- that hidden), and puts back what was under it when it closes: so the window shows while its frame's left corners
-- are in the copy, and no other box's corner stands on its top row (a fight's command menu is drawn over the
-- window's right part, and isn't read). While it shows, its two rows are said when the prompt's arrow (PROMPT)
-- shows that the page waits for the button, or, for a page that ends without it, once they have stood the same for
-- STILL frames; and when it closes, the rows it showed are said if they had stood a moment (typed out). Each pair
-- is said once. A row scrolling up stands a moment with no arrow, shorter than STILL, and isn't said.
--
-- Where it shows. The copy is the screen: the game sends it to the background's map at 0x9800 (LCDC bit 3 would
-- say 0x9C00) where the scroll (SCX, SCY) shows it, the copy's top left at the map's row SCY / 8 and column SCX / 8,
-- wrapping round the map's 32. A cell is on the screen at its place in the map less the scroll. A page said is laid
-- out where the window shows once the map there holds the copy's text rows and their marks' rows, and the frame's
-- corners (the prompt's arrow, which blinks, isn't looked at); closed when the window moves, changes or goes. A
-- character's cell is the 8 across its column steps by and the 16 down its row does, its marks' row above it. The
-- cartridge is for the Super Game Boy too: a host that draws its border gives a 256 by 224 picture, the game's 160
-- by 144 from LEFT, DOWN; without it the picture is the game's; another size gets no layout. Needs the host's
-- `vram`: without it, no layout.
--
-- Not covered: who speaks (the game doesn't show it), menus and other boxes (a choice, the start menu), the
-- screens before the story.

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
local FIRST, LAST = 1, 18 -- the text's columns
local CORNER_TOP, CORNER_BOTTOM = 0x79, 0x7D -- the frame's left corners
local DAKUTEN, HANDAKUTEN = 0xE5, 0xE4
local STILL = 30 -- frames rows with no arrow stand before they are said (a row scrolling up stands about 26)
local PROMPT, ARROW = 0xC3A0 + 20 * 17 + 18, 0xEE -- the arrow that says a page waits
local TYPED = 4 -- frames rows stand before a window closed is taken to have shown them whole
local LCDC, SCY, SCX = 0xFF40, 0xFF42, 0xFF43 -- the LCD's control and the background's scroll
local LEFT, DOWN = 48, 40 -- where the game's screen is in a 256 by 224 picture, inside the Super Game Boy's border

-- The build: the cartridge's header, from its title to its checksum.
if mem.read(0x0134, 26) ~= "POKEMON_SLVAAXJ\x80" .. "01\x03\x10\x05\x03\x00\x33\x00\x27" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("CGB-AAXJ.tbl is missing: the game's table of characters", 0)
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
    local columns = {} -- each character's column
    for k, ch in ipairs(cells) do
        if ch ~= "" then
            columns[#columns + 1] = FIRST + k - 1
        end
    end
    return table.concat(cells), columns
end

local said, last, stood = nil, nil, 0
local standing, placed, last_key -- the said page's cells, whether it is laid out, the window a frame ago

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    standing, placed, last_key = nil, nil, nil
end)

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

local function say(page, cells)
    unplace()
    said = page
    reader.emit{ text = page, channel = "dialogue", id = text.hash(page), window = "message" }
    standing = cells
end

--- Where the window's top left is on the screen, when the map in video memory holds what the copy has for it
--- there; nil otherwise (no video memory, or the map not sent yet).
local function where()
    local vram = mem.region and mem.region("vram")
    local control, sy, sx = mem.u8(LCDC), mem.u8(SCY), mem.u8(SCX)
    if not vram or not control or not sy or not sx then
        return nil
    end
    local map = control & 0x08 ~= 0 and 0x1C00 or 0x1800
    local top, left = sy // 8 + TOP, sx // 8
    local function holds(row, from, to)
        local want = mem.read(SCREEN + WIDTH * row + from, to - from + 1) or ""
        local have = {}
        for col = from, to do
            have[#have + 1] = vram.read(map + 32 * ((top + row - TOP) % 32) + (left + col) % 32, 1) or ""
        end
        return #want == to - from + 1 and table.concat(have) == want
    end
    if not holds(TOP, 0, 0) or not holds(BOTTOM, 0, 0) then
        return nil
    end
    for row = ROWS[1] - 1, ROWS[#ROWS] do
        if not holds(row, FIRST, LAST) then
            return nil
        end
    end
    local x, y = (8 * left - sx) % 256, (8 * top - sy) % 256
    if x ~= 0 or y > 144 - 8 * (BOTTOM - TOP + 1) then
        return nil -- the window runs off the screen (the scroll stands between two cells across)
    end
    return x, y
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

local function place(x, y)
    local left, down, width, height = screen()
    if not left then
        return
    end
    x, y = left + x, down + y
    local glyphs = {}
    for _, at in ipairs(standing) do
        glyphs[#glyphs + 1] = at and { x + 8 * at[1], y + 8 * (at[2] - TOP - 1), 8, 16 } or false
    end
    reader.layout("message", { space = { width, height }, box = { x, y, 8 * WIDTH, 8 * (BOTTOM - TOP + 1) },
                               glyphs = glyphs })
    placed = true
end

--- Each frame: laid out once the window has stood a frame where the map holds the said page, and shows it.
local function follow(open)
    local x, y
    if open then
        x, y = where()
    end
    local width, height = reader.picture()
    local key = x and table.concat({ x, y, width or 0, height or 0,
        mem.read(SCREEN + WIDTH * (ROWS[1] - 1), WIDTH * (ROWS[#ROWS] - ROWS[1] + 2)) or "" }, ",")
    if key ~= last_key then
        unplace() -- the window moved, changed or went
    end
    if standing and not placed and key and key == last_key and last == said then
        place(x, y) -- the window shows the page said (not the next one typing)
    end
    last_key = key
end

local function shown()
    if mem.u8(SCREEN + WIDTH * TOP) ~= CORNER_TOP or mem.u8(SCREEN + WIDTH * BOTTOM) ~= CORNER_BOTTOM then
        return false
    end
    -- A menu drawn over the window's right part (a fight's commands) has its own corner on the frame's row.
    for col = 1, WIDTH - 1 do
        if mem.u8(SCREEN + WIDTH * TOP + col) == CORNER_TOP then
            return false
        end
    end
    return true
end

local read_window

reader.on_frame(function()
    local open = shown()
    read_window(open)
    follow(open)
end)

read_window = function(open)
    if not open then
        -- Closed now: the rows it showed last, if they were typed out and not said yet (with no place).
        if last and last ~= "" and last ~= said and stood >= TYPED then
            say(last, nil)
        end
        last, stood, standing = nil, 0, nil
        return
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
    if page == "" or (stood < STILL and not waits) or page == said then
        return
    end
    say(page, cells)
end
