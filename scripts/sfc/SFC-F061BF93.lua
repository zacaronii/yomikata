-- reader: title ドラゴンクエストV 天空の花嫁 (Dragon Quest V: Tenkuu no Hanayome)
-- reader: reads each message of the window as the game starts to draw it, a wait at a time, with who speaks
-- reader: version SFC-F061BF93
-- reader: build f061bf93
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game keeps no line of text: its messages are packed in the cartridge, and each character is drawn as a
-- picture into the window's tiles. But it unpacks ahead of what it draws, into a queue of 16-bit codes
-- (QUEUE): the next character to draw is at its front, and the queue moves up by one as each is drawn. The
-- messages still to come lie in it whole: 0x1003 before each, 0x1001 where the game waits for a press,
-- 0x1002 where it waits and the same speaker goes on in a window of their own, 0x1000 a new line, 0 a space. So a message is said when its first character leaves the queue, from what
-- has left and what is still in it up to the next wait.
--
-- A code is the character's number in the dialogue's own font (the table beside this script); the naming
-- screen and the menus use other codes and aren't read here. Who speaks is in the message itself: a name,
-- then 「. Where there is no name the game draws ＊「 itself, which isn't in the queue, unless the message
-- begins with 0x1006: then nobody speaks. 0x1011 and 0x1012 stand for the hero's name.
--
-- A queue just unpacked comes into sight a character late where a named speaker begins it (the game draws
-- the first as it unpacks): the name is then mended from the speaker's next message in the queue, and stays
-- a character short where there is none.
--
-- Where it is drawn: the game draws each character into a picture of the window it keeps in work RAM (CANVAS, 26
-- tiles across and 9 down, a bit a pixel: the text's ink), which it copies into video memory as the first plane of
-- the window's tiles, shown by a tile map. The ink a character adds to that picture as its code leaves the queue is
-- where it stands; the 「 the game draws itself is the ink drawn before a message's first code. Where several codes
-- leave in one frame, each has its own run of columns, in reading order, if the runs are as many. Its box is the
-- cell the pen steps by: from its ink to the next character's, or GAP past its ink before a space or at a line's
-- end (a space fills the rest), LINE apart line from line and CELL tall. When a new message pushes the window's
-- lines up, the picture moves up a few pixels a frame: the boxes move with it, by as much as all the ink before is
-- found moved. Where the window shows is found from the map: the place of the window's first tile (WINDOW_TILE),
-- the rows whose tiles hold the picture the script read, and the layer scrolled up by LIFT pixels; in a picture
-- that shows the console's overscan (this game turns it on), all of it is 7 lines lower (lib/overscan.lua). The boxes
-- are laid out once the message has been drawn and the picture stands STILL frames, and go when the picture changes or
-- the map stops showing the window; they come back when the picture the message stood with does. The hero's name, drawn
-- for one code, can be parted into its characters by its runs of ink; that waits on HERO_LAYOUT, until it is seen in
-- play. Where several codes leave in one frame, … counts as three runs (its dots). A message with no layout: one begun
-- before the script, one with the hero's name (or, with HERO_LAYOUT, whose name doesn't part into a run for each of its
-- characters), one with characters said that were drawn together in one frame whose ink doesn't part into a run each,
-- or one whose picture was wiped while it was drawn. Where the host gives no video memory, there is no layout.
--
-- Not covered: menus, battle messages, names and shops (other codes, drawn as tiles); a voiced kana in the
-- hero's name; a character the table hasn't got comes out as U+FFFD, and the
-- table has only those met in play so far. Checked from the opening to the pier of the first port: 48 screens
-- over 9 scenes. A question's answers (yes, no) are in a box of their own and aren't read.
--
-- Offset evidence unavailable (2026-12-22 review): whether the boxes sit a part of a cell off their glyphs
-- can't be measured again: its pull request's snaps are gone and none are kept for the regression check.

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
local tbl = require("lib.tbl")
local overscan = require("lib.overscan")

local QUEUE = 0x7E0E4B -- 16-bit codes still to be drawn, the next one first
local LENGTH = 192     -- codes of it that are read
local LOOK = 24        -- codes compared to tell how far it has moved
local NEW_LINE, WAIT, NEXT, START = 0x1000, 0x1001, 0x1002, 0x1003
local PLAIN = 0x1006   -- before a message nobody speaks: no ＊「 is drawn
local PAGE = 0x1010    -- a wait within such a message
local HERO, HERO_TOO = 0x1011, 0x1012 -- the hero's name
local NAME = 0x7E2001  -- where it is kept: 4 codes of the menus' font, 0x01 where it is shorter
local NAME_MOST = 8    -- characters of a speaker's name
local CANVAS = 0x7E5800 -- the window's picture: its text's ink, 8 bytes a tile (a row of 8 pixels each)
local ACROSS, DOWN = 26, 9
local MAP, WINDOW_TILE = 0x3800, 0x096 -- the tile map (a byte offset in video memory) and the window's first tile
local TILES = 0x2000   -- where in video memory tile 0 is (a byte offset), 16 bytes a tile
local LIFT = 8         -- pixels the window's layer is scrolled up
local STILL = 30       -- frames the picture stands before a drawn message is laid out
local MOST_LIFT = 18   -- pixels the picture may move up in a frame
local LINE, CELL = 18, 13 -- pixels from a line to the next, and a line's cell's height
local GAP = 2          -- pixels the pen steps past a character's ink
local RUNS = { [0x366] = 3 } -- characters whose ink is more than one run of columns: … is three dots
-- Whether a message with the hero's name is laid out, its name parted by its runs of ink: not yet, until that is
-- seen in play.
local HERO_LAYOUT = false
local vram = mem.region("vram")

-- The cartridge's own header, where a host gives the cartridge; else a table the game writes into work RAM.
local title, sums = mem.read(0x00FFC0, 8), mem.read(0x00FFDC, 4)
local other = mem.read(0x7EB7D1, 16) ~= "\xB1\x05\xB1\x0A\xB1\x0F\xB1\x14\xB1\x1B\xB1\x22\xB1\x29\xB1\x30"
if title and #title == 8 then
    other = title ~= "DRAGONQU" or sums ~= "\x06\x45\xF9\xBA"
end
if other then
    error("this script is for another build of the game", 0)
end

local source = reader.data("tbl")
if not source then
    error("SFC-F061BF93.tbl is missing: the game's table of characters", 0)
end
local characters = {}
for code, character in pairs(tbl.parse(source).chars) do
    characters[string.unpack(">I2", code)] = character
end

-- The menus' font, which names are kept in: the plain kana in the order of the fifty sounds, あ at 0x10 and
-- ア at 0x42. A voiced kana's code isn't known yet.
local KANA = {}
do
    local rows = { [0x10] = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんっゃゅょ",
                   [0x42] = "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲンッャュョ" }
    for first, row in pairs(rows) do
        local code = first
        for _, point in utf8.codes(row) do
            KANA[code] = utf8.char(point)
            code = code + 1
        end
    end
end

--- The hero's name, as the player entered it.
local function hero()
    local out = {}
    for i = 1, 4 do
        local code = mem.u8(NAME + i - 1)
        if code and code ~= 0x01 then
            out[#out + 1] = KANA[code] or "\u{FFFD}"
        end
    end
    return table.concat(out)
end

--- Codes as text: what a message shows.
local function decode(codes)
    local out = {}
    for _, code in ipairs(codes) do
        if code == 0 then
            out[#out + 1] = "　"
        elseif code == NEW_LINE then
            out[#out + 1] = "\n"
        elseif code == HERO or code == HERO_TOO then
            out[#out + 1] = hero()
        elseif code < 0x1000 then
            out[#out + 1] = characters[code] or "\u{FFFD}"
        end
    end
    return table.concat(out)
end

--- The queue's codes now.
local function queue()
    local bytes = mem.read(QUEUE, 2 * LENGTH)
    local codes = {}
    for i = 1, #bytes - 1, 2 do
        codes[#codes + 1] = string.unpack("<I2", bytes, i)
    end
    return codes
end

--- How many codes have left the front since `before`: 0 when it stands, nil when it isn't the same queue.
--- Only the message at the front is compared: what lies after its wait may be unpacked anew at any time.
local function moved(before, now)
    local length = LOOK
    for i = 1, LOOK do
        if now[i] == WAIT or now[i] == NEXT or now[i] == PAGE then
            length = i
            break
        end
    end
    for k = 0, LOOK do
        local same = true
        for i = 1, length do
            if now[i] ~= before[i + k] then
                same = false
                break
            end
        end
        if same then
            return k
        end
    end
    -- A queue just unpacked may still be filling behind its front: a few codes gone, by the front alone.
    for k = 1, 3 do
        if now[1] == before[1 + k] and now[2] == before[2 + k] and now[3] == before[3 + k] and now[1] ~= 0 then
            return k
        end
    end
end

local before         -- the queue a frame ago
local drawn = {}     -- the codes of the message being drawn that have left the queue
local said = false   -- whether it has been said
local whole = false  -- whether its start was seen to leave the queue

-- Where the message being drawn was drawn: a cell for each code of `drawn` ({ code, box = { x, y, x2, y2 } on the
-- picture once ink comes }), and the ink drawn before its first code (`lead`). `begun`: its start was seen.
local cells, lead, begun, broken = {}, {}, false, false
local latest           -- the cell of the code that left last, which ink drawn now belongs to
local finished         -- a message whose wait has left the queue: its cells and lead, as drawn
local last_said        -- the text said last
local picture, rows    -- the picture a frame ago, and its rows of ink
local quiet = 0        -- frames the picture has stood
local fresh = {}       -- the cells of characters drawn this frame
local placed, shown_now, standing, stood_with -- the layout's place, its picture, its glyphs, the picture it stood with

--- The name before the next message of the queue that begins with a start mark, a name and 「.
local function next_name(now)
    for i = 1, #now - 1 do
        if now[i] == START then
            local name = {}
            for k = i + 1, math.min(i + NAME_MOST + 1, #now) do
                if characters[now[k]] == "「" then
                    return decode(name)
                elseif now[k] == 0 or now[k] >= 0x1000 then
                    break
                end
                name[#name + 1] = now[k]
            end
        end
    end
end

reader.on_state_loaded(function()
    reader.forget()
    before, drawn, said, whole = nil, {}, false, false
    cells, lead, begun, broken, latest, finished, last_said = {}, {}, false, false, nil, nil, nil
    picture, rows, quiet, placed, shown_now, standing, stood_with = nil, nil, 0, nil, nil, nil, nil
end)

--- Splits a message into who speaks and what is said, as the game shows them. Gives the speaker, where what is
--- said begins (the index of 「 in `pieces`, or 0 where the game draws ＊「 itself) and whether it does.
local function speaker_of(line, pieces)
    local at = line:find("「", 1, true)
    if at and at > 1 and utf8.len(line:sub(1, at - 1)) <= NAME_MOST and not line:sub(1, at - 1):find("\n") then
        return line:sub(1, at - 1), line:sub(at)
    end
    return nil, line
end

--- Says the message being drawn: what has left the queue of it, then `more` (codes that left after those,
--- this frame), then the queue as it is now, as far as the next wait.
local function say(more, now)
    said = true
    local codes = { table.unpack(drawn) }
    local plain = false
    for _, rest in ipairs{ more, now } do
        for _, code in ipairs(rest) do
            if code == WAIT or code == NEXT or code == PAGE or code == START then
                goto done
            end
            codes[#codes + 1] = code
        end
    end
    ::done::
    for _, code in ipairs(codes) do
        plain = plain or code == PLAIN
    end
    -- What ends a message is cut code by code: a pattern would cut by bytes, and into a character.
    while #codes > 0 and (codes[#codes] == 0 or (codes[#codes] >= 0x1000 and codes[#codes] ~= HERO
                                                  and codes[#codes] ~= HERO_TOO)) do
        codes[#codes] = nil
    end
    local line = decode(codes)
    local speaker
    -- A queue just unpacked comes into sight with the first character of a named speaker's message already
    -- drawn and gone. The same speaker's next message, further down the queue, has the name whole.
    if not whole then
        local name = next_name(now)
        local at = line:find("「", 1, true)
        local short = at and line:sub(1, at - 1)
        if name and short and utf8.len(short) and utf8.len(name) == utf8.len(short) + 1
            and name:sub(#name - #short + 1) == short then
            line = name .. line:sub(at)
        end
    end
    speaker, line = speaker_of(line)
    if not speaker and not plain and line ~= "" then
        speaker, line = "＊", "「" .. line -- the game draws these itself where a speaker has no name
    end
    if line ~= "" then
        last_said = line
        reader.emit{ text = line, speaker = speaker, channel = "dialogue", id = text.hash(line), window = "message" }
    end
end

--- The picture's rows of ink, each a list of its bytes across.
local function rows_of(bytes)
    local out = {}
    for y = 0, DOWN * 8 - 1 do
        local row, base = {}, (y // 8) * ACROSS * 8 + y % 8 + 1
        for tx = 0, ACROSS - 1 do
            row[tx + 1] = bytes:byte(base + tx * 8)
        end
        out[y + 1] = row
    end
    return out
end

--- Whether `now` holds all the ink of `was` moved up `d` rows, and whether there was any to move.
local function holds(now, was, d)
    local any = false
    for y = 1, #now - d do
        local from, to = was[y + d], now[y]
        for i = 1, ACROSS do
            local b = from[i]
            if b ~= 0 then
                any = true
                if to[i] & b ~= b then
                    return false
                end
            end
        end
    end
    return true, any
end

--- The ink in `now` that isn't `was` moved up `d` rows: its box { x, y, x2, y2 } on the picture, or nil; and the
--- same for each run of columns with ink, the runs GAP or more columns apart, left to right.
local function added(now, was, d)
    local box
    local columns = {}
    for y = 1, #now do
        local from = was[y + d]
        for i = 1, ACROSS do
            local b = now[y][i] & ~(from and from[i] or 0) & 0xFF
            if b ~= 0 then
                for bit = 0, 7 do
                    if b & (0x80 >> bit) ~= 0 then
                        local x = (i - 1) * 8 + bit
                        local c = columns[x]
                        if c then
                            c[1], c[2] = math.min(c[1], y - 1), math.max(c[2], y - 1)
                        else
                            columns[x] = { y - 1, y - 1 }
                        end
                        if box then
                            box[1], box[2] = math.min(box[1], x), math.min(box[2], y - 1)
                            box[3], box[4] = math.max(box[3], x), math.max(box[4], y - 1)
                        else
                            box = { x, y - 1, x, y - 1 }
                        end
                    end
                end
            end
        end
    end
    local runs = {}
    if box then
        local run, empty = nil, 0
        for x = box[1], box[3] do
            local c = columns[x]
            if c then
                if run and empty < GAP then
                    run[2], run[3], run[4] = math.min(run[2], c[1]), x, math.max(run[4], c[2])
                else
                    run = { x, c[1], x, c[2] }
                    runs[#runs + 1] = run
                end
                empty = 0
            else
                empty = empty + 1
            end
        end
    end
    return box, runs
end

local function grow(cell, box)
    if cell.box then
        local b = cell.box
        b[1], b[2] = math.min(b[1], box[1]), math.min(b[2], box[2])
        b[3], b[4] = math.max(b[3], box[3]), math.max(b[4], box[4])
    else
        cell.box = box
    end
end

--- Moves every box kept up by `d` rows.
local function lift(d)
    local function move(cell)
        if cell.box then
            cell.box[2], cell.box[4] = cell.box[2] - d, cell.box[4] - d
        end
        for _, part in ipairs(cell.parts or {}) do
            part[2], part[4] = part[2] - d, part[4] - d
        end
    end
    for _, list in ipairs{ cells, lead, finished and finished.cells or {}, finished and finished.lead or {} } do
        for _, cell in ipairs(list) do
            move(cell)
        end
    end
end

--- Where the map shows the window: its left and top on screen, the tile rows that show the picture read, and
--- what the map holds there (to tell when that changes); nil where it shows none of it.
local function window_place(bytes)
    local map = vram and vram.read(MAP, 2048)
    if not map or #map < 2048 then
        return nil
    end
    for i = 0, 1023 do
        if string.unpack("<I2", map, 2 * i + 1) & 0x3FF == WINDOW_TILE then
            local column, line = i % 32, i // 32
            local shown, held, any = {}, {}, false
            for r = 0, DOWN - 1 do
                local ok = true
                for c = 0, ACROSS - 1 do
                    local at = (line + r) % 32 * 32 + (column + c) % 32
                    local tile = string.unpack("<I2", map, 2 * at + 1) & 0x3FF
                    held[#held + 1] = tile
                    ok = ok and tile == WINDOW_TILE + r * ACROSS + c
                end
                if ok then
                    local tiles = vram.read(TILES + 16 * (WINDOW_TILE + r * ACROSS), 16 * ACROSS)
                    local ink = {}
                    for k = 1, 16 * ACROSS, 2 do
                        ink[#ink + 1] = tiles:sub(k, k)
                    end
                    ok = table.concat(ink) == bytes:sub(r * ACROSS * 8 + 1, (r + 1) * ACROSS * 8)
                end
                shown[r] = ok
                any = any or ok
            end
            if not any then
                return nil
            end
            local key = table.concat(held, ",")
            for r = 0, DOWN - 1 do
                key = key .. (shown[r] and "+" or "-")
            end
            return { x = 8 * column, y = 8 * line - LIFT, shown = shown, key = key }
        end
    end
end

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed, shown_now = nil, nil
end

--- Runs of ink kept over several frames as one row's runs: those less than GAP apart are one, left to right.
local function merged(parts)
    local sorted = {}
    for _, part in ipairs(parts) do
        sorted[#sorted + 1] = { part[1], part[2], part[3], part[4] }
    end
    table.sort(sorted, function(a, b) return a[1] < b[1] end)
    local out = {}
    for _, part in ipairs(sorted) do
        local last = out[#out]
        if last and part[1] - last[3] - 1 < GAP then
            last[2], last[3] = math.min(last[2], part[2]), math.max(last[3], part[3])
            last[4] = math.max(last[4], part[4])
        else
            out[#out + 1] = part
        end
    end
    return out
end

--- The said text of a drawn message and a box for each of its code points (false for a line break), or nil where
--- they can't be told.
local function glyphs_of(message)
    if message.broken or not message.begun then
        return nil
    end
    local pieces = {}
    for _, cell in ipairs(message.cells) do
        if cell.code == HERO or cell.code == HERO_TOO then
            -- The hero's name: a run of ink for each of its characters, else no layout.
            if not HERO_LAYOUT then
                return nil
            end
            local runs = merged(cell.parts or {})
            local name = hero()
            if #runs ~= utf8.len(name) then
                return nil
            end
            local k = 0
            for _, point in utf8.codes(name) do
                k = k + 1
                pieces[#pieces + 1] = { text = utf8.char(point), cell = { code = cell.code, box = runs[k] } }
            end
        else
            pieces[#pieces + 1] = { text = decode{ cell.code }, cell = cell }
        end
    end
    while #pieces > 0 and (pieces[#pieces].text == "" or pieces[#pieces].text == "　") do
        pieces[#pieces] = nil
    end
    local parts, plain = {}, false
    for _, piece in ipairs(pieces) do
        parts[#parts + 1] = piece.text
        plain = plain or piece.cell.code == PLAIN
    end
    local speaker = speaker_of(table.concat(parts))
    local from = 1
    if speaker then
        while pieces[from].text ~= "「" do
            from = from + 1
        end
    elseif not plain then
        local quote = message.lead[#message.lead]
        if not quote then
            return nil
        end
        from = 0
        pieces[0] = { text = "「", cell = quote }
    end
    local text, out = {}, {}
    for k = from, #pieces do
        local piece = pieces[k]
        if piece.cell.unknown then
            return nil
        end
        text[#text + 1] = piece.text
        local box = piece.cell.box
        if piece.text == "　" then
            -- A space's box is the gap it leaves on its line.
            local left, right = pieces[k - 1], pieces[k + 1]
            local l, r = left and left.cell.box, right and right.cell.box
            if not l or not r or left.text == "\n" or right.text == "\n" then
                return nil
            end
            box = { l[3] + 1 + GAP, l[2], r[1] - 1, l[4], space = true }
        end
        for _ in utf8.codes(piece.text) do
            if piece.text == "\n" then
                out[#out + 1] = false
            elseif not box then
                return nil
            else
                out[#out + 1] = box
            end
        end
    end
    -- Each box the cell the game steps its pen by: from its ink's left to the next character's on the line (GAP
    -- past its own ink before a space or at the line's end; a space fills the rest), as tall as a line's cell,
    -- LINE apart from the first line's top (where its 「 stands, or its tallest ink).
    local top = math.huge
    for _, b in ipairs(out) do
        if not b then
            break
        end
        top = math.min(top, b[2])
    end
    local line, cells_out = 0, {}
    for j, b in ipairs(out) do
        if not b then
            line = line + 1
            cells_out[j] = false
        else
            local after = out[j + 1]
            local right = (b.space or (after and not after.space)) and after and after[1] - 1 or b[3] + GAP
            local y = top + LINE * line
            cells_out[j] = { b[1], y, right, y + CELL - 1 }
        end
    end
    out = cells_out
    return table.concat(text), out
end

--- Lays the standing message out where the map shows the picture.
local function lay_out(bytes)
    local place = window_place(bytes)
    if not place or not standing then
        return unplace()
    end
    -- The coordinates are the picture's: 256 by 224, or where the host gives the console's overscan too (this game
    -- turns it on), 256 by 239 with the rest of the picture 7 lines down.
    local lines, down = overscan.picture()
    local glyphs = {}
    for k, box in ipairs(standing) do
        local shows = box and box[2] >= 0
        if shows then
            for r = box[2] // 8, box[4] // 8 do
                shows = shows and place.shown[r]
            end
        end
        glyphs[k] = shows and { place.x + box[1], place.y + down + box[2], box[3] - box[1] + 1, box[4] - box[2] + 1 }
            or false
    end
    placed, shown_now = place.key, bytes
    reader.layout("message", { space = { 256, lines }, glyphs = glyphs,
                               box = { place.x, place.y + down, 8 * ACROSS, 8 * DOWN } })
end

--- Follows the picture: where it moved up, the boxes move with it; ink added belongs to the code that left last,
--- or before a message's first code, to what the game draws itself.
local function follow(bytes)
    local now = rows_of(bytes)
    local was = rows
    rows = now
    if not was then
        return
    end
    local d = 0
    if not holds(now, was, 0) then
        d = nil
        for k = 1, MOST_LIFT do
            local ok, any = holds(now, was, k)
            if ok and any then
                d = k
                break
            end
        end
        if not d then
            broken = true -- wiped, or drawn over: what was kept of this message is gone
            return
        end
        lift(d)
    end
    local box, runs = added(now, was, d)
    if box and #fresh > 1 then
        -- Characters drawn together in one frame: each its own run of ink, in reading order (a line's before the
        -- next's), where the runs are as many as they are; else they can't be told apart, and a message that says
        -- any of them has no layout (a speaker's name, drawn at once, isn't said).
        table.sort(runs, function(a, b) -- by line (their ink's bottoms, which a line's characters share), then across
            if math.abs(a[4] - b[4]) < LINE // 2 then
                return a[1] < b[1]
            end
            return a[4] < b[4]
        end)
        local wanted, named = 0, false
        for _, cell in ipairs(fresh) do
            wanted = wanted + (RUNS[cell.code] or 1)
            named = named or cell.code == HERO or cell.code == HERO_TOO
        end
        if wanted ~= #runs or named then
            for _, cell in ipairs(fresh) do
                cell.unknown = true
            end
        else
            local k = 1
            for _, cell in ipairs(fresh) do
                for _ = 1, RUNS[cell.code] or 1 do
                    grow(cell, runs[k])
                    k = k + 1
                end
            end
        end
    elseif box then
        -- The character drawn this frame, though its message's wait left after it; else the one drawn last.
        local latest = fresh[1] or latest
        if latest and (latest.code == HERO or latest.code == HERO_TOO) then
            -- The hero's name, drawn for one code: its runs kept, to be parted into its characters.
            latest.parts = latest.parts or {}
            for _, run in ipairs(runs) do
                latest.parts[#latest.parts + 1] = run
            end
            grow(latest, box)
        elseif latest then
            grow(latest, box)
        elseif begun then
            lead[#lead + 1] = { box = box }
        end
    end
end

reader.on_frame(function()
    local bytes = mem.read(CANVAS, ACROSS * DOWN * 8)
    if bytes and #bytes < ACROSS * DOWN * 8 then
        bytes = nil -- no picture: the text is read all the same, with no layout
    end
    local changed = picture ~= nil and bytes ~= picture
    if changed then
        unplace() -- the picture changed: closed before anything new is said
        quiet = 0
    else
        quiet = quiet + 1
    end
    local now = queue()
    if #now < LENGTH then
        return
    end
    local gone = before and moved(before, now)
    if not gone then
        drawn, said, whole = {}, false, false -- another queue: what is being drawn of it isn't known
        cells, lead, begun, latest = {}, {}, false, nil
    end
    fresh = {}
    for i = 1, gone or 0 do
        local code = before[i]
        standing = nil
        if code == WAIT or code == NEXT or code == PAGE or code == START then
            finished = begun and #cells > 0 and { cells = cells, lead = lead, begun = begun, broken = broken } or nil
            drawn, said, whole = {}, false, code == START
            cells, lead, begun, broken, latest = {}, {}, true, false, nil
        else
            drawn[#drawn + 1] = code
            local cell = { code = code }
            cells[#cells + 1] = cell
            if (code ~= 0 and code < 0x1000) or code == HERO or code == HERO_TOO then
                latest, finished = cell, nil
                fresh[#fresh + 1] = cell
            end
            if not said and code ~= 0 and code < 0x1000 then
                say({ table.unpack(before, i + 1, gone) }, now)
            end
        end
    end
    before = now
    if not bytes then
        return
    end
    if changed or not rows then
        follow(bytes)
    end
    if #cells == 0 and not bytes:find("[^\0]") then
        begun, broken, lead, latest = true, false, {}, nil -- a blank window, nothing of the message drawn yet
    end
    picture = bytes
    -- A drawn message stands: laid out.
    if finished and quiet == STILL and not placed then
        local text, glyphs = glyphs_of(finished)
        if text and text == last_said then
            standing, stood_with = glyphs, bytes
            lay_out(bytes)
        end
        finished = nil
    elseif not placed and standing and bytes == stood_with then
        lay_out(bytes) -- the message's picture is back
    elseif placed then
        local place = window_place(bytes)
        if not place or place.key ~= placed then
            lay_out(bytes)
        end
    end
end)
