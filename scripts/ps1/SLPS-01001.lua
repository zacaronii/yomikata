-- reader: title ムーンライトシンドローム (Moonlight Syndrome)
-- reader: reads the message window as it fills, a part at a time, its speaker, a choice's answers and cursor, and where it's drawn
-- reader: version SLPS-01001 (disc 1) and SLPS-01002 (disc 2): the same program
-- reader: build a8b3924464bf4b2977f03ac14ea8a7e0c09739d7
-- reader: no hooks

-- How the game keeps its text.
--
-- The game reads the chapter's script in place (lib/inplace.lua): SCRIPT points at it and OFFSET is how far it
-- has read, so the message is what has been read so far of the page it is on, and grows while a line types.
-- A text starts after the code 0x8000 and ends at 0xFFFF; 0xFFFD is a new line, 0xFFFC a new page, 0xFFF9 and
-- 0xFFFA take a frame count after them. Codes are 16 bits, high byte first, and a text can start at an odd
-- address.
--
-- Codes below 0x00F0 are the same throughout (the kana table beside this script); kanji, from 0x0100, are
-- numbered anew in each of the twelve chapters, and each has its table. LABELS, the count of labels in the
-- chapter's script, differs between them all and says which chapter is loaded.
--
-- STATE: 1 typing, 2 waiting, 6 a pause in a line, 3 a timed wait, 0 between operations, 4 a choice up,
-- 5 answered. UP is nonzero while the window is up. A choice is one operation holding each answer after the
-- bytes 00 00 01; while it is up OFFSET stands at its end, and CURSOR is the answer the cursor is on.
--
-- What is new of the page is emitted when the window waits for a press (STATE 2), with the rows it gained since
-- (from the start of the row it went on along, when it went on without a line break).
-- Not at a pause inside the page (6) or a timed wait (3): there the rest types on while the last characters are
-- still fading in (some 30 frames), and a picture of the saying would hold more than was said. A page that ends on
-- a timed wait and goes without a press is not said (none was met on the prologue's way, 2026-12-24).
--
-- Where it is drawn: each character the window draws is a sprite the game adds to a list at DRAWN, one 16-byte
-- packet each (x and y at +8 and +10); a space draws none. The list is a ring of 256 (the code at 0x80018b7c
-- counts the slot the next goes in, at NEXT, back to 0 after 255). It isn't emptied between pages (a choice's
-- answers go in it too), so what a page has just gained is the sprites just before NEXT.
-- A character's box is the step to the next in its row (proportional), 14 after a row's last, 16 high. Nothing is
-- laid out when those sprites don't make the rows the text has, nor before the last of them has faded in (its
-- colour at +4 reaches 0x80, some 30 frames after it is said). A choice's answers aren't laid out.
--
-- The speaker: the name over the window is a picture (a quad at 24,142 textured from VRAM), but the script
-- says whose it is. The instruction 00 27 nn stands right before a speaker's text mark, and the texts that
-- follow on (each right after the one before's end code, across page breaks too) are theirs. Only nn = 0 in the
-- prologue is known: ミカ, whose name is drawn over each of the 30 pages of the prologue's way (2026-12-24). Any
-- other nn, or chapter, is said with no speaker: a name missing, never a wrong one.
--
-- Run in the prologue only; the other chapters are checked from the discs' scripts.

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
__module["lib.inplace"] = function()
-- A script the game reads in place: it keeps no copy of the text it shows, only how far into its script it
-- has read, with instructions between the texts. What is on screen is the page that position is on, as far
-- as it has been read (docs/format.md says the same of a layout's `script`).
--
-- A text starts after a mark and stops at an end code. A mark right after an end code that has no page break
-- before it carries the page on. A page break inside a text starts the page anew, unless only end codes
-- follow it: the page it ended is still up.

local inplace = {}

-- Bytes i (from 0) up to j, as Python slices them: nothing before the start, short at the end.
local function cut(s, i, j)
    if i < 0 then
        return ""
    end
    return s:sub(i + 1, j)
end

--- What `data` holds from `start` to its end, less the pages that are off the screen: one piece, or with
--- `rows` a piece for each text.
local function pages(data, start, game, mark, rows)
    local unit = game.unit
    local tail = #data
    while tail - unit >= start and game.ends[cut(data, tail - unit, tail)] do
        tail = tail - unit
    end
    local out, piece, i = {}, {}, start
    while i + unit <= #data do
        local code = cut(data, i, i + unit)
        local size = game.sizes[code]
        if not size and mark and game.ends[code] and cut(data, i + unit, i + unit + #mark) == mark then
            i = i + unit + #mark -- where two texts of the page join
            if rows then
                out[#out + 1] = table.concat(piece)
                piece = {}
            end
        elseif not size and game.breaks[code] and i + unit < tail then
            out, piece, i = {}, {}, i + unit -- a new page: what came before is off the screen
        else
            piece[#piece + 1] = cut(data, i, i + (size or unit))
            i = i + (size or unit)
        end
    end
    out[#out + 1] = table.concat(piece)
    return out
end

--- The page the reading position is on. `both` is `size` bytes of script up to the position, then as many
--- bytes after it as `mark` has. `game` has unit, ends, breaks (sets of codes) and sizes (codes with
--- arguments -> their bytes), and may have rest. Gives a list of pieces; an empty list when the position
--- isn't in a text, or a text is about to start a new page.
function inplace.page(both, size, game, mark, rows)
    local unit = game.unit
    -- A game may stop up to `game.rest` codes past a text's end code while the text stays up: the position
    -- is then read as just past that code.
    for k = 0, game.rest or -1 do
        if size >= (k + 1) * unit and game.ends[cut(both, size - (k + 1) * unit, size - k * unit)] then
            both, size = both:sub(1, size - k * unit + #mark), size - k * unit
            break
        end
    end
    local data, ahead = both:sub(1, size), both:sub(size + 1)
    local function code(i)
        return cut(data, i, i + unit)
    end
    local function joins(q) -- a mark at q carries the page on
        return game.ends[code(q - unit)] and not game.breaks[code(q - 2 * unit)]
    end
    local p, start = #data, nil
    if ahead == mark and not joins(p) then
        return {}
    end
    if game.ends[code(p - unit)] then -- the text has just ended
        p = p - unit
    end
    while true do
        while p >= #mark and cut(data, p - #mark, p) ~= mark and not game.ends[code(p - unit)] do
            p = p - unit
        end
        if p < #mark or cut(data, p - #mark, p) ~= mark then
            break -- out of what was read, or a second end code: not a text
        end
        start = p
        local q = p - #mark
        if not joins(q) then
            break
        end
        p = q - unit -- on through the text before
    end
    if not start then
        return {}
    end
    return pages(data, start, game, mark, rows)
end

--- A piece as text: an end code, a page break or a clear is a blank line, `game.newlines` a line break,
--- `game.silent` nothing, a code with arguments nothing, a code the table hasn't got U+FFFD. Line breaks at
--- the end are dropped. `characters` is code -> character.
function inplace.decode(piece, game, characters)
    local out, i = {}, 1
    while i + game.unit - 1 <= #piece do
        local code = piece:sub(i, i + game.unit - 1)
        local size = game.sizes[code]
        if size then
            i = i + size
        else
            if game.ends[code] or game.breaks[code] then
                out[#out + 1] = "\n\n"
            elseif game.newlines[code] then
                out[#out + 1] = "\n"
            elseif not game.silent[code] then
                out[#out + 1] = characters[code] or "\u{FFFD}"
            end
            i = i + game.unit
        end
    end
    return (table.concat(out):gsub("\n+$", ""))
end

return inplace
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
local inplace = require("lib.inplace")
local tbl = require("lib.tbl")

local SCRIPT, OFFSET, LABELS = 0x8008BEF0, 0x8008BEF4, 0x8008BEF8
local STATE, UP, CURSOR = 0x8008BF00, 0x8008F0E4, 0x8008E33C
local WAITING, CHOICE = 2, 4
local TEXT_MARK, ANSWER_MARK = "\x80\x00", "\x00\x00\x01"
local MOST, MOST_ANSWERS = 600, 128
local DRAWN, PACKET, LAST, HIGH = 0x8008F640, 16, 14, 16
local BLANK = { [10] = true, [0x20] = true, [0x3000] = true } -- no sprite

-- Three calls in the game's code.
if mem.u32(0x80017278) ~= 0x0C005CF9 or mem.u32(0x80021C74) ~= 0x0C009385 or mem.u32(0x8002FD3C) ~= 0x0C00BE00 then
    error("this script is for another build of the game", 0)
end

local game = {
    unit = 2,
    ends = { ["\xFF\xFF"] = true },
    breaks = { ["\xFF\xFC"] = true },
    newlines = { ["\xFF\xFD"] = true },
    silent = { ["\xFF\xF9"] = true, ["\xFF\xFA"] = true },
    sizes = { ["\xFF\xF9"] = 4, ["\xFF\xFA"] = 4 },
}

-- Each chapter's table, by its script's count of labels.
local CHAPTERS = {
    [36] = function() return reader.data("prologue") end,
    [94] = function() return reader.data("henlin") end,
    [88] = function() return reader.data("henshits") end,
    [123] = function() return reader.data("mowdei") end,
    [128] = function() return reader.data("sowguw") end,
    [210] = function() return reader.data("denpow") end,
    [167] = function() return reader.data("dowaku") end,
    [74] = function() return reader.data("epilogue") end,
    [265] = function() return reader.data("fuyou") end,
    [104] = function() return reader.data("hamon") end,
    [53] = function() return reader.data("kaibyo") end,
    [132] = function() return reader.data("shitsow") end,
}

-- Each chapter's known speakers, by its count of labels: the byte after 00 27 to the name drawn.
local SPEAKERS = { [36] = { [0] = "ミカ" } }
local SPEAKER_OP, LOOK, HOPS = "\x00\x27", 2048, 32

local kana = reader.data("kana")
if not kana then
    error(reader.game_id .. ".kana is missing: the game's kana table", 0)
end
kana = tbl.parse(kana).chars

local loaded, characters = nil, nil

--- The characters of the chapter whose script has `labels` labels, or nil when it is none of the twelve.
local function chapter(labels)
    if labels ~= loaded then
        loaded, characters = labels, nil
        local source = CHAPTERS[labels] and CHAPTERS[labels]()
        if source then
            characters = setmetatable(tbl.parse(source).chars, { __index = kana })
        end
    end
    return characters
end

--- The pieces of the page the game is reading, texts opened by `mark`, looking back `most` bytes.
local function reading(mark, most, rows)
    local script, at = mem.u32(SCRIPT), mem.u32(OFFSET)
    if not script or not at or at <= 0 then
        return {}
    end
    local size = math.min(most, at)
    local both = mem.read(script + at - size, size + #mark)
    if #both < size then
        return {}
    end
    return inplace.page(both, size, game, mark, rows)
end

--- The name of whoever says the text the game is reading, or nil when it isn't known: back from the reading
--- position to its text's mark, then, while that mark follows an end code, back through the text before, to
--- the 00 27 nn that opened them.
local function speaker(labels)
    local names = SPEAKERS[labels]
    local script, at = mem.u32(SCRIPT), mem.u32(OFFSET)
    if not names or not script or not at or at <= 0 then
        return nil
    end
    local size = math.min(LOOK, at)
    local data = mem.read(script + at - size, size)
    if #data < size then
        return nil
    end
    local function code(i) -- the 16-bit code ending at byte i (from 0)
        return i >= 2 and data:sub(i - 1, i) or ""
    end
    local p = #data
    if game.ends[code(p)] then -- the text has just ended
        p = p - 2
    end
    for _ = 1, HOPS do
        while p >= 2 and code(p) ~= TEXT_MARK and not game.ends[code(p)] do
            p = p - 2
        end
        if code(p) ~= TEXT_MARK then
            return nil
        end
        local q = p - 2 -- where the mark starts
        if q >= 3 and data:sub(q - 2, q - 1) == SPEAKER_OP then
            return names[data:byte(q)]
        end
        if not game.ends[code(q)] then
            return nil
        end
        p = q - 2 -- on through the text before
    end
    return nil
end

local function text_of(pieces, glyphs)
    local out = {}
    for i, piece in ipairs(pieces) do
        out[i] = inplace.decode(piece, game, glyphs)
    end
    return table.concat(out, "\n")
end

--- Where the last `count` sprites were drawn, oldest first: the list is a ring of 256, NEXT the slot the next goes in.
--- Also whether the last has faded in: its colour (+4) climbs from about 0x08 to FULL over some 30 frames.
local NEXT, SLOTS, FULL = 0x80092F20, 256, 0x80
local function drawn(count)
    local nxt = mem.u32(NEXT)
    local list = mem.read(DRAWN, PACKET * SLOTS) or ""
    if not nxt or nxt >= SLOTS or count > SLOTS or #list < PACKET * SLOTS then
        return nil
    end
    local out = {}
    for i = count, 1, -1 do
        local x, y = string.unpack("<i2i2", list, ((nxt - i) % SLOTS) * PACKET + 9)
        out[#out + 1] = { x, y }
    end
    return out, list:byte(((nxt - 1) % SLOTS) * PACKET + 5) >= FULL
end

local said = ""
local placed = false
local pending = nil -- what was said last, not laid out until its last character has faded in

local function unplace()
    if placed then
        reader.layout("dialogue", nil)
        placed = false
    end
end

--- Lays out `new`, what the page has just gained: its characters are the last sprites in the list, a line break
--- or a space drawing none. Nothing is laid out when those sprites don't make the rows `new` has. False while
--- the last of them is still fading in: try again later.
local function place(new)
    local count = 0
    for _, code in utf8.codes(new) do
        if not BLANK[code] then
            count = count + 1
        end
    end
    local spots, shown, k = nil, false, 1
    if count > 0 then
        spots, shown = drawn(count)
    end
    if not spots then
        unplace()
        return true
    end
    if not shown then
        return false
    end
    local glyphs, box, before, broke = {}, nil, nil, false
    for _, code in utf8.codes(new) do
        if code == 10 then
            glyphs[#glyphs + 1], broke = false, true
        elseif BLANK[code] then
            glyphs[#glyphs + 1] = false
        else
            local x, y = spots[k][1], spots[k][2]
            if before and (broke and y <= before[2] or not broke and (y ~= before[2] or x <= before[1])) then
                unplace()
                return true
            end
            local after = spots[k + 1]
            local step = after and after[2] == y and after[1] - x or 0
            local w = (step > 0 and step <= 16) and step or LAST
            glyphs[#glyphs + 1] = { x, y, w, HIGH }
            box = box or { x, y, x + w, y + HIGH }
            box[1], box[2] = math.min(box[1], x), math.min(box[2], y)
            box[3], box[4] = math.max(box[3], x + w), math.max(box[4], y + HIGH)
            before, broke, k = { x, y }, false, k + 1
        end
    end
    reader.layout("dialogue", { space = { 320, 240 }, glyphs = glyphs,
                                box = { box[1], box[2], box[3] - box[1], box[4] - box[2] } })
    placed = true
    return true
end

local function try()
    if pending and place(pending) then
        pending = nil
    end
end

local function nothing()
    reader.forget()
    reader.cursor(nil)
    said, pending = "", nil
    unplace()
end

reader.on_state_loaded(nothing)

reader.on_frame(function()
    local glyphs = chapter(mem.u32(LABELS))
    if not glyphs then
        nothing()
        return
    end
    local state = mem.s32(STATE)

    if state == CHOICE then
        local answers = text_of(reading(ANSWER_MARK, MOST_ANSWERS, true), glyphs)
        if answers ~= "" and reader.changed("answers", answers) then
            reader.emit{ text = answers, channel = "choice" }
        end
        reader.cursor(mem.u8(CURSOR) or -1)
    else
        reader.forget("answers")
        reader.cursor(nil)
    end

    local shown = (mem.u8(UP) or 0) ~= 0 and text_of(reading(TEXT_MARK, MOST, false), glyphs) or ""
    if shown == "" then
        said, pending = "", nil
        unplace()
        return
    end
    if state ~= WAITING then
        if said ~= "" and shown:sub(1, #said) ~= said then
            pending = nil
            unplace() -- another page types: the boxes of the one before aren't over it
        end
        return
    end
    if shown == said then
        try()
        return
    end
    -- What the page has gained since it was last said, from the start of a row: when it goes on along the row it
    -- was on (after a pause), that whole row. The whole page when it isn't the same page going on.
    local new = shown
    if said ~= "" and shown:sub(1, #said) == said then
        local rest = shown:sub(#said + 1)
        if rest:sub(1, 1) == "\n" then
            new = (rest:gsub("^\n+", ""))
        else
            new = shown:sub(said:match(".*\n()") or 1)
        end
    end
    said = shown
    if new ~= "" then
        reader.emit{ text = new, speaker = speaker(mem.u32(LABELS)), id = text.hash(new), window = "dialogue" }
        placed, pending = false, new -- the new text takes the window: the last one's boxes go with it
        try()
    end
end)
