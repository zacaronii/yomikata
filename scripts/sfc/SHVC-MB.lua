-- reader: title MOTHER2 ギーグの逆襲 (Mother 2: Gyiyg no Gyakushuu)
-- reader: reads the message window's rows as they are typed and scroll
-- reader: version SHVC-MB
-- reader: build b343f13a
-- reader: no hooks

-- How the game keeps what it shows.
--
-- Text is kept as the tiles on screen, not as character codes. The game has eight window slots, each with a
-- buffer of 16-bit cells: a tile's number (0x40-0x1FF) and its colour bits (0x0400 the cursor's colour, 0x1800
-- a highlighted line). The table beside this script says which character each is, in all three colours.
-- SLOT_OF + 2 x a window's number is the slot that window is open in, 0xFFFF when it isn't. Until the game has set
-- that up it is 0, a slot like any other: the slot's record must name the window too.
--
-- Only window 1 is read, the message window: three rows of 17 cells, each row of characters followed by a row
-- of their lower halves, which isn't read. It types and scrolls, and no mark for "waiting" is known: what it
-- has gained is said once its rows have stood still.
--
-- Where a character is drawn. A slot in use has a record, 0x4C bytes each: the window's id, its corner (x, y) and
-- its size inside the frame (width, height), all in tiles of 8x8; the game fills them from a table on the cartridge
-- as it opens the window, and draws from them. The text starts one tile in from the corner. Window 1 is (12, 1),
-- 17 x 6 in that table, but the record is what is read here, each frame. The game first draws its windows into a map
-- of the screen in work RAM, 32 tiles a row: a cell of it is the buffer's cell + 0x2000. A character has a box only
-- where the map has its cell, so one that another window covers has none. The picture starts one line into that map:
-- the console's doing, not a crop, as the font's pixels stand there alike in Snes9x and in bsnes, each with a
-- picture of 224 lines; on one with the overscan (239 lines, Snes9x with its crop off) all is 7 lines lower
-- (lib/overscan.lua). The layer's own scroll, 0 in all that was seen, is taken off.
--
-- A text said is followed as the window scrolls: its rows go up with the window's, and one that has left it has no
-- boxes any more. An answer taken or a cursor moved takes away the boxes of the characters that went. A row still
-- being typed has none until it is said. As a window scrolls, memory is a frame ahead of the picture. The game may
-- pause after a row and go on: the texts said before the last one are followed with it, as long as a row of theirs
-- is left, and given as the layout's `earlier`.
--
-- Not read: menus, names, shops, the battle window. A question's answers are a row of the message window, with
-- boxes like any other; lists of choices in windows of their own aren't emitted.
--
-- The build: the cartridge's header, where a host gives the cartridge; where it doesn't, a table of six addresses
-- the game writes into work RAM as it starts, there from the first second on.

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
__module["lib.tiles"] = function()
-- Text a game keeps as the tiles of a window: a buffer of cells, each a tile's number (with its colour bits),
-- row after row, read through a table of cell to character (lib/tbl.lua).

local tbl = require("lib.tbl")

local tiles = {}

--- The rows of a window as lines of text. `read` gives the bytes of one row (its number from 0); a row is
--- `cells` cells of `unit` bytes. Wide spaces at a row's end are left out, and empty rows at the window's end.
--- A cell the table hasn't got is U+FFFD.
function tiles.rows(read, count, parsed, unit)
    local lines = {}
    for row = 0, count - 1 do
        local bytes = read(row)
        lines[#lines + 1] = bytes and tbl.trim_end(tbl.decode(bytes, parsed, unit)) or ""
    end
    while #lines > 0 and lines[#lines] == "" do
        lines[#lines] = nil
    end
    return lines
end

--- What a window that types and scrolls has gained: `now` and `before` are its lines at two moments. The
--- lines of `now` after those it shares with the end of `before`, the last shared line carried on from where
--- it stood; all of `now` when they share nothing.
function tiles.gained(before, now)
    for skip = 0, #before - 1 do
        local kept = #before - skip
        local fits = kept <= #now
        for i = 1, fits and kept or 0 do
            local old, new = before[skip + i], now[i]
            if i < kept and old ~= new or i == kept and new:sub(1, #old) ~= old then
                fits = false
                break
            end
        end
        if fits then
            local out = {}
            local rest = now[kept]:sub(#before[#before] + 1)
            if rest ~= "" then
                out[1] = rest
            end
            for i = kept + 1, #now do
                out[#out + 1] = now[i]
            end
            return out
        end
    end
    return now
end

return tiles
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
__module["lib.overscan"] = function()
-- A Super Famicom picture with or without the console's overscan. Most hosts give 224 lines; one that shows the
-- overscan (bsnes-mercury when the game turns it on, Snes9x with its crop off) gives 239, the rest of the picture
-- drawn 7 lines lower. A layout follows the picture the host gives (reader.picture()), measured by its shape so a
-- hi-res picture (512 by 448) counts as 224 lines: taller than 232 lines at 256 across is the overscan.

local overscan = {}

overscan.LINES, overscan.TALL, overscan.BELOW = 224, 239, 7

--- The layout space's height and how many lines lower the boxes go: 239 and 7 on a picture with the overscan,
--- else 224 and 0 (also before a picture has been given).
function overscan.picture()
    local width, height = reader.picture()
    if width and height and width > 0 and height * 256 / width > 232 then
        return overscan.TALL, overscan.BELOW
    end
    return overscan.LINES, 0
end

return overscan
end
local tiles = require("lib.tiles")
local tbl = require("lib.tbl")
local overscan = require("lib.overscan")

local SLOT_OF, MESSAGE_WINDOW = 0x7E8C26, 1 -- u16 each
local BUFFERS, BUFFER_SIZE, SLOTS = 0x7E61F6, 0x3F0, 8
local ROWS, CELLS, ROW_STEP = 3, 17, 68 -- bytes from a row of characters to the next
local STILL = 20 -- frames
-- A slot's record, from its corner on: x, y, width, height, u16 each.
local CORNERS, RECORD_SIZE = 0x7E89C8, 0x4C
local OWNERS = 0x7E89C6 -- in a slot's record, the number of the window it holds
local SCREEN, SCREEN_ROW, DRAWN = 0x7E8176, 64, 0x2000 -- the map of the screen, its bytes a row, what it adds to a cell
local SCROLL = 0x7E0039 -- s16 each: the text layer's, across and down
local TILE, TILE_NUMBER, BLANK = 8, 0x3FF, 0x40
local FIRST_LINE = 1 -- the line of the map that the picture starts with

-- The cartridge's own header, where a host gives the cartridge; else a table the game writes into work RAM.
local title, sums = mem.read(0xC0FFC0, 8), mem.read(0xC0FFDC, 4)
local other = mem.read(0x7E514E, 12) ~= "\x7F\x9C\xDD\x9C\x3B\x9D\x99\x9D\xF7\x9D\x55\x9E"
if title and #title == 8 then
    other = title ~= "MOTHER-2" or sums ~= "\x3C\x5D\xC3\xA2"
end
if other then
    error("this script is for another build of the game", 0)
end

local source = reader.data("tbl")
if not source then
    error("SHVC-MB.tbl is missing: the game's table of tiles", 0)
end
local parsed = tbl.parse(source)

local last, since, said = "", 0, {}

--- What the window has gained since `before`. A question's answers are a row of their own under it, with a
--- cursor; once one is taken that row is gone and the question's row stands where it stood, so the rows
--- before it are also tried without it: else the question would be said a second time.
local function gained(before, now)
    local out = tiles.gained(before, now)
    if #before > 1 and before[#before]:find("\u{25B6}", 1, true) then
        local without = tiles.gained({ table.unpack(before, 1, #before - 1) }, now)
        if #without < #out then
            out = without
        end
    end
    return out
end

-- The texts said that still stand in the window, the last one last: the number the host knows each by, and its lines,
-- for each its row in the window, and for each character its column and its tile. Then what their boxes were worked
-- out from, and the boxes as reported.
local placed, seen, reported = nil, nil, nil

--- Whether a text has no line left in the window.
local function is_gone(said_before)
    for _, line in ipairs(said_before.lines) do
        if not line.gone then
            return false
        end
    end
    return true
end

--- Where `new`, just said, stands: its lines are the last of the window's `lines`, the first of them perhaps the
--- end of a row. A cell is one character. `seq` is nil on a host that can't take earlier texts: none are kept then.
local function place(new, lines, buffer, seq)
    local still = {}
    for _, before in ipairs(seq and placed or {}) do
        if not is_gone(before) then
            still[#still + 1] = before
        end
    end
    local said_now = { seq = seq, lines = {} }
    still[#still + 1] = said_now
    placed, seen, reported = still, nil, nil
    for i, words in ipairs(new) do
        local row = #lines - #new + i
        local length = utf8.len(words)
        local line = { row = row - 1, tiles = {}, column = utf8.len(lines[row]) - length }
        local bytes = mem.read(buffer + line.row * ROW_STEP, 2 * CELLS)
        for n = 1, length do
            line.tiles[n] = string.unpack("<I2", bytes, 2 * (line.column + n) - 1) & TILE_NUMBER
        end
        said_now.lines[i] = line
    end
end

--- Closes the layout: nothing that was said is shown any more.
local function unplace()
    if reported then
        reader.layout("message", nil)
    end
    placed, seen, reported = nil, nil, nil
end

--- How many of a line's characters stand `up` rows above where they stood, and how many it has; spaces don't count.
local function standing(line, up, cells)
    local same, all = 0, 0
    for n, tile in ipairs(line.tiles) do
        if tile ~= BLANK then
            all = all + 1
            local row = cells[line.row - up]
            if row and row[line.column + n] & TILE_NUMBER == tile then
                same = same + 1
            end
        end
    end
    return same, all
end

--- Follows the lines of the texts said to the rows they have now: all up alike, by what leaves the most of their
--- characters standing; where rows are the same words, by what leaves the fewest missing from a row they should be in.
--- A line that isn't there any more is let go for good.
local function follow(cells)
    local best, missing, up = 0, 0, 0
    for by = 0, ROWS - 1 do
        local count, lost = 0, 0
        for _, one in ipairs(placed) do
            for _, line in ipairs(one.lines) do
                if not line.gone and line.row >= by then
                    local same, all = standing(line, by, cells)
                    count, lost = count + same, lost + all - same
                end
            end
        end
        if count > best or count == best and count > 0 and lost < missing then
            best, missing, up = count, lost, by
        end
    end
    local left = false
    for _, one in ipairs(placed) do
        for _, line in ipairs(one.lines) do
            local same, all = standing(line, up, cells)
            line.gone = line.gone or line.row < up or 2 * same < all
            line.row = line.row - up
            left = left or not line.gone
        end
    end
    return best > 0 and left
end

--- Reports where the text said last is drawn, and the earlier ones that still are, when that has changed.
local function lay_out(slot, buffer)
    local record = mem.read(CORNERS + slot * RECORD_SIZE, 8)
    local scroll = mem.read(SCROLL, 4)
    local held = mem.read(buffer, ROWS * ROW_STEP)
    if #record < 8 or #scroll < 4 or #held < ROWS * ROW_STEP then
        return
    end
    local x, y, width, height = string.unpack("<I2 I2 I2 I2", record)
    if x >= SCREEN_ROW // 2 or y + 2 * ROWS > 32 then
        unplace()
        return
    end
    local drawn = mem.read(SCREEN + (y + 1) * SCREEN_ROW, (2 * ROWS - 1) * SCREEN_ROW)
    local now = record .. scroll .. held .. drawn
    if now == seen then
        return
    end
    seen = now
    local cells = {}
    for row = 0, ROWS - 1 do
        cells[row] = { string.unpack("<" .. ("I2"):rep(CELLS), held, row * ROW_STEP + 1) }
    end
    if not follow(cells) then
        unplace()
        return
    end
    local across, down = string.unpack("<i2 i2", scroll)
    local lines, below = overscan.picture() -- 239 lines, all 7 lower, where the host shows the overscan
    local left, top = (x + 1) * TILE - across, (y + 1) * TILE - FIRST_LINE - down + below
    local taken, key = {}, {}
    -- A text's boxes, and whether any character has one. A cell is the last text's that was said there.
    local function boxes_of(one)
        local glyphs, shows = {}, false
        for i, line in ipairs(one.lines) do
            if i > 1 then
                glyphs[#glyphs + 1] = false -- the line break
            end
            for n, tile in ipairs(line.tiles) do
                local column, box = line.column + n, false
                local cell = not line.gone and cells[line.row][column]
                local at = line.row * CELLS + column
                if cell and cell & TILE_NUMBER == tile and x + column < SCREEN_ROW // 2 and not taken[at]
                    and string.unpack("<I2", drawn, line.row * 2 * SCREEN_ROW + 2 * (x + column) + 1) == cell + DRAWN then
                    box = { left + (column - 1) * TILE, top + line.row * 2 * TILE, TILE, 2 * TILE }
                    taken[at], shows = true, shows or tile ~= BLANK
                end
                glyphs[#glyphs + 1] = box
                key[#key + 1] = box and box[1] .. "," .. box[2] or "-"
            end
        end
        key[#key + 1] = ";"
        return glyphs, shows
    end
    local glyphs, earlier = boxes_of(placed[#placed]), {}
    for i = #placed - 1, 1, -1 do
        local theirs, shows = boxes_of(placed[i])
        if shows then
            table.insert(earlier, 1, { seq = placed[i].seq, glyphs = theirs })
        end
    end
    local box = { left - TILE, top - TILE, (width + 2) * TILE, (height + 2) * TILE }
    key = table.concat(box, ",") .. ":" .. table.concat(key, " ")
    if key ~= reported then
        reported = key
        reader.layout("message", { space = { 256, lines }, box = box, glyphs = glyphs, earlier = earlier })
    end
end

reader.on_state_loaded(function()
    reader.forget()
    last, since, said = "", 0, {}
    placed, seen, reported = nil, nil, nil
end)

reader.on_frame(function()
    local slot = mem.u16(SLOT_OF + 2 * MESSAGE_WINDOW)
    local lines, buffer = {}, nil
    if slot and slot < SLOTS and mem.u16(OWNERS + slot * RECORD_SIZE) == MESSAGE_WINDOW then
        buffer = BUFFERS + slot * BUFFER_SIZE
        lines = tiles.rows(function(row)
            return mem.read(buffer + row * ROW_STEP, 2 * CELLS)
        end, ROWS, parsed, 2)
    end
    local shown = table.concat(lines, "\n")
    if shown ~= last then
        last, since = shown, 0
    else
        since = since + 1
        if shown == "" then
            said = {}
        elseif since == STILL then
            local new = gained(said, lines)
            local words = table.concat(new, "\n")
            said = lines
            if words:find("%S") then
                local seq = reader.emit{ text = words, id = text.hash(words), window = "message" }
                place(new, lines, buffer, seq)
            end
        end
    end
    if placed and shown == "" then
        unplace()
    elseif placed then
        lay_out(slot, buffer)
    end
end)
