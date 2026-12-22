-- reader: title トワイライトシンドローム 究明編 (Twilight Syndrome: Kyuumei-hen)
-- reader: reads the message window as it fills, a part at a time, a choice's answers and cursor, and where it's drawn
-- reader: version SLPS-00405
-- reader: build 70ea5b39b714061de93240c882d594c50879863a
-- reader: no hooks

-- lib/twilight.lua says how the game keeps its text; here are this game's seven chapters. Each is a program of
-- its own (CAP5.EXE and so on), told apart by a word of its code at WORD, with its own cells and its own
-- table of kanji: codes up to 0x00DB are the same throughout (the table beside this script), kanji from
-- 0x00DC are numbered anew by each chapter. The codes aren't Tansaku-hen's. The game stands up to five words
-- past a text's end code while it draws a choice's letters, and an answer's colon may have wide spaces before it.
--
-- Checked in the first chapter only (CAP5.EXE). The other chapters' cells are from the disc's programs.
-- Where the characters are drawn is from lib/twilight.lua's list, at the same place before the shown cell in all.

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
__module["lib.twilight"] = function()
-- The message window of Twilight Syndrome (Tansaku-hen and Kyuumei-hen share the way of it, with other codes
-- and other addresses).
--
-- Each chapter is a program of its own, with its cells at other addresses and its kanji numbered anew: a word
-- of the loaded program's code says which chapter it is. The script is read in place, one record at a time
-- (lib/inplace.lua), from a buffer at a fixed address; a text starts after the code 0x8900. The message is the
-- page so far. A choice's answers are its last rows, each after a colon, and the game may stand a few words past
-- the end code while it draws their letters and waits.

local inplace = require("lib.inplace")
local tbl = require("lib.tbl")

local twilight = {}

local TEXT, MOST = 0x801FE800, 2048
local MARK = "\x00\x89"
local WAITING, CHOOSING = 0xFFFE, 0xFFFF
local STILL = 30 -- frames
local COLON = "：" -- U+FF1A
local RECORDS, RECORD = 0xF1E, 14 -- the list of characters drawn: before the shown cell, and each record's size
local GLYPH, PEN = 16, 14 -- a character's width and height, and the step after a row's last one
local SPACE = { 320, 240 }

--- Reads the codes file: what each control is ("0281 newline") and the bytes of those with arguments
--- ("00C8 4"). Gives what lib/inplace.lua wants, with the unit and `rest`.
function twilight.codes(source, rest)
    local game = { unit = 2, rest = rest, ends = {}, breaks = {}, newlines = {}, silent = {}, sizes = {} }
    for hex, what in source:gmatch("%f[^\n%z](%x%x%x%x) (%w+)") do
        local code = string.char(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16))
        if tonumber(what) then
            game.sizes[code] = tonumber(what)
        elseif what == "end" then
            game.ends[code] = true
        elseif what == "page" or what == "clear" then
            game.breaks[code] = true
        elseif what == "newline" then
            game.newlines[code] = true
        else
            game.silent[code] = true
        end
    end
    return game
end

local function lines_of(s)
    local out = {}
    for line in (s .. "\n"):gmatch("(.-)\n") do
        out[#out + 1] = line
    end
    return out
end

--- A row without the colon an answer starts with (and the wide spaces before it, where `spaces`); nil when
--- it doesn't start with one.
local function answer(row, spaces)
    local at = 1
    while spaces and row:sub(at, at + 2) == "\u{3000}" do
        at = at + 3
    end
    if row:sub(at, at + #COLON - 1) == COLON then
        return row:sub(at + #COLON)
    end
end

--- The cell of each character of the page's rows (`rows`: each a list of code points' cells to fill, false where
--- nothing is drawn), from the list of the `count` characters drawn at `at`: its rows, from the last, are the
--- page's last rows that aren't empty. Gives the box round them all, or nil when they don't agree.
local function cells(lines, at, count)
    local raw = mem.read(at, count * RECORD)
    if count <= 0 or #raw < count * RECORD then
        return nil
    end
    local groups, y = {}, nil
    for i = 0, count - 1 do
        local cx, cy = string.unpack("<i2i2", raw, i * RECORD + 9)
        if cy ~= y then
            groups[#groups + 1], y = {}, cy
        end
        local group = groups[#groups]
        group[#group + 1] = { cx, cy, PEN, GLYPH }
    end
    for _, group in ipairs(groups) do
        for i, cell in ipairs(group) do
            local step = group[i + 1] and group[i + 1][1] - cell[1]
            if step and step > 0 and step <= GLYPH then
                cell[3] = step
            end
        end
    end
    local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
    local out, g = {}, #groups
    for r = #lines, 1, -1 do
        local n = utf8.len(lines[r]) or 0
        local row = {}
        for i = 1, n do
            row[i] = false
        end
        if n > 0 and g > 0 then
            -- A code that sets where a row starts (a speaker's name, right-aligned) draws a blank first.
            local skip = #groups[g] - n
            if skip ~= 0 and skip ~= 1 then
                return nil
            end
            for i = 1, n do
                local cell = groups[g][i + skip]
                row[i] = cell
                left, top = math.min(left, cell[1]), math.min(top, cell[2])
                right, bottom = math.max(right, cell[1] + cell[3]), math.max(bottom, cell[2] + cell[4])
            end
            g = g - 1
        end
        out[r] = row
    end
    if g > 0 or left == math.huge then
        return nil
    end
    return out, { left, top, right - left, bottom - top }
end

--- The cells of code points `from` + 1 to `from` + `n` of the rows joined by line breaks.
local function span(rows, from, n)
    local all = {}
    for r, row in ipairs(rows) do
        if r > 1 then
            all[#all + 1] = false
        end
        for _, cell in ipairs(row) do
            all[#all + 1] = cell
        end
    end
    local out = {}
    for i = from + 1, from + n do
        out[#out + 1] = all[i] or false
    end
    return out
end

local function key_of(glyphs, box)
    local parts = { table.concat(box, ",") }
    for _, cell in ipairs(glyphs) do
        parts[#parts + 1] = cell and table.concat(cell, ",") or "-"
    end
    return table.concat(parts, " ")
end

--- Reads the window each frame. `game` has: word (the address of the word that tells the chapters apart),
--- chapters (that word's value -> { table = a function giving the chapter's table, offset, shown, state,
---- cursor: the chapter's cells }), rest, spaces (whether an answer's colon may have wide spaces before it) and
--- tight (whether a line break before a row's colon is left out: a line starts at its colon).
function twilight.read(game)
    local codes = reader.data("codes")
    local shared = reader.data("tbl")
    if not codes or not shared then
        error(reader.game_id .. ".codes or .tbl is missing: the game's codes and its character table", 0)
    end
    local rules = twilight.codes(codes, game.rest)
    local parsed = tbl.parse(shared)
    for code in pairs(parsed.ends) do
        rules.ends[code] = true
    end
    for code in pairs(parsed.newlines) do
        rules.newlines[code] = true
    end

    local loaded, characters = nil, nil
    local last, since, said = nil, 0, ""
    local from, count = 0, 0 -- the code points of the page that were said last
    local placed = {}

    local function place(window, glyphs, box)
        local key = glyphs and key_of(glyphs, box)
        if key ~= placed[window] then
            placed[window] = key
            if key then
                reader.layout(window, { space = SPACE, box = box, glyphs = glyphs })
            else
                reader.layout(window, nil)
            end
        end
    end

    local function nothing()
        reader.forget()
        reader.cursor(nil)
        last, since, said = nil, 0, ""
        place("dialogue", nil)
        place("choice", nil)
    end

    reader.on_state_loaded(nothing)

    reader.on_frame(function()
        local word = mem.u32(game.word)
        local chapter = word and game.chapters[word]
        if not chapter then
            nothing()
            return
        end
        if word ~= loaded then
            loaded = word
            local source = chapter.table()
            characters = source and setmetatable(tbl.parse(source).chars, { __index = parsed.chars })
        end
        if not characters then
            nothing()
            return
        end

        -- The page so far.
        local page = ""
        local at = (mem.u16(chapter.offset) or 0) * rules.unit
        local size = math.min(MOST, at)
        if size > 0 then
            local both = mem.read(TEXT + at - size, size + #MARK)
            if #both >= size then
                local pieces = inplace.page(both, size, rules, MARK, false)
                for i, piece in ipairs(pieces) do
                    pieces[i] = inplace.decode(piece, rules, characters)
                end
                page = table.concat(pieces, "\n")
                if game.tight then
                    page = page:gsub("^\n" .. COLON, COLON):gsub("\n\n" .. COLON, "\n" .. COLON)
                end
            end
        end

        local state = mem.u16(chapter.state)
        local rows = lines_of(page)
        local index = mem.u16(chapter.shown) or 0
        -- While the window waits, the last record is its mark, not a character. No choice was seen drawn: one is
        -- taken to have a mark as well, or else none.
        local drawn, box
        if index > 0 then
            local waits = state == WAITING or state == CHOOSING
            drawn, box = cells(rows, chapter.shown - RECORDS, waits and index or index + 1)
            if state == CHOOSING and not drawn then
                drawn, box = cells(rows, chapter.shown - RECORDS, index + 1)
            end
        end
        -- A choice: its answers are the rows from the first that starts with a colon.
        local answers, chosen = {}, {}
        if state == CHOOSING then
            local first = 1
            while first <= #rows and not answer(rows[first], game.spaces) do
                first = first + 1
            end
            for r = first, #rows do
                local row = table.remove(rows, first)
                if row ~= "" then
                    local text = answer(row, game.spaces) or row
                    answers[#answers + 1] = text
                    if drawn then
                        local skip = utf8.len(row) - utf8.len(text)
                        chosen[#chosen + 1] = { table.unpack(drawn[r], skip + 1) }
                    end
                end
            end
        end

        -- The rows above them, or the page: what it has gained since it was last said (the whole of it when
        -- it isn't the same page), once the window waits or has stood still.
        local shown = (mem.u16(chapter.shown) or 0) ~= 0 and table.concat(rows, "\n"):gsub("\n+$", "") or ""
        if shown ~= last then
            last, since = shown, 0
        else
            since = since + 1
        end
        if shown == "" then
            said = ""
        elseif shown ~= said and (state == WAITING or state == CHOOSING or since >= STILL) then
            local new = shown
            if said ~= "" and shown:sub(1, #said) == said then
                new = shown:sub(#said + 1):gsub("^\n+", "")
            end
            said = shown
            if new ~= "" then
                count = utf8.len(new)
                from = utf8.len(shown) - count
                placed.dialogue = nil
                reader.emit{ text = new, id = text.hash(new), window = "dialogue" }
            end
        end

        -- Where the text said last is drawn, while the page still starts with it, and only while the window has
        -- settled: as it scrolls the game makes its list anew over a few frames, and an old one may seem to agree.
        local settled = state == WAITING or state == CHOOSING or since >= STILL
        if not settled then
            drawn = nil
        end
        if said ~= "" and drawn and page:sub(1, #said) == said then
            place("dialogue", span(drawn, from, count), box)
        else
            place("dialogue", nil)
        end

        if #answers > 0 then
            if reader.changed("answers", table.concat(answers, "\n")) then
                placed.choice = nil
                reader.emit{ text = table.concat(answers, "\n"), channel = "choice", window = "choice" }
            end
            if drawn and #chosen == #answers then
                place("choice", span(chosen, 0, utf8.len(table.concat(answers, "\n"))), box)
            else
                place("choice", nil)
            end
            reader.cursor(mem.u16(chapter.cursor) or -1)
        else
            reader.forget("answers")
            reader.cursor(nil)
            place("choice", nil)
        end
    end)
end

return twilight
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
local twilight = require("lib.twilight")

-- Three words of the small program that stays in memory under every chapter.
if mem.u32(0x80010634) ~= 0x0C0042F5 or mem.u32(0x8001065C) ~= 0x0C0050A7 or mem.u32(0x80010664) ~= 0x0C004DCD then
    error("this script is for another build of the game", 0)
end

twilight.read{
    word = 0x80041C78,
    rest = 5,
    spaces = true,
    tight = false,
    chapters = {
        [0xAFB200B8] = { table = function() return reader.data("ch5") end,
                         offset = 0x800AAABE, shown = 0x800AAAC2, state = 0x800AAAB8, cursor = 0x800973D4 },
        [0x8CA20004] = { table = function() return reader.data("ch6") end,
                         offset = 0x800A80E2, shown = 0x800A80E6, state = 0x800A80DC, cursor = 0x80094608 },
        [0xAFB10014] = { table = function() return reader.data("ch7") end,
                         offset = 0x800A5B02, shown = 0x800A5B06, state = 0x800A5AFC, cursor = 0x80093BBC },
        [0x10400013] = { table = function() return reader.data("ch8") end,
                         offset = 0x800AF726, shown = 0x800AF72A, state = 0x800AF720, cursor = 0x8009B210 },
        [0x30E200FF] = { table = function() return reader.data("ch9") end,
                         offset = 0x800A5D96, shown = 0x800A5D9A, state = 0x800A5D90, cursor = 0x80091EF4 },
        [0x8FB1001C] = { table = function() return reader.data("cha") end,
                         offset = 0x800A86A2, shown = 0x800A86A6, state = 0x800A869C, cursor = 0x80093FAC },
        [0x2402FFFE] = { table = function() return reader.data("chh") end,
                         offset = 0x80096742, shown = 0x80096746, state = 0x8009673C, cursor = 0x80084618 },
    },
}
