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
