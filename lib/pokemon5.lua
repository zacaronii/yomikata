-- The message window of Pocket Monsters Black and White on the DS (one engine; each game checks its own build).
--
-- A message is kept whole in main memory, in UTF-16 (the low byte first), behind a header: its length in
-- words, then the word pair 0xD2EC 0xB6F8; it ends with 0xFFFF. 0xFFFE ends a row; 0xF000 starts a command,
-- followed by the command's word, the number of words it takes, and those words. The command 0xBE01 waits for
-- the button and then clears the window; 0xBE00 waits and then scrolls a row up. A word of the window's printer
-- (AT) points into the message as it types: once a page has typed out, it stands just past that page's wait.
-- The printer is made anew in the heap by each kind of scene (in White, the opening's at 0x022DFC80, a town's elsewhere);
-- the heap marks it with the bytes "tcbl.c" 0x2C before AT, so it is looked for by them every LOOK_EVERY frames.
-- An old printer may stay in memory, its mark and AT intact, after a new one is made (after the name is typed):
-- of those whose AT points into a message, the one whose AT has moved since the last look is followed. The window
-- shows two rows, so the reader says the last two rows (or one) since the window was last cleared. A message's
-- last page may have no wait after it: AT then stands on the 0xFFFF once it has typed.
--
-- Not covered: other commands (a name put into the message, colours) are left out; the choices, the menus,
-- the fights' own messages unless they use the same window.

local widths = require("lib.pokemon5_widths")

local pokemon5 = {}

local MARK, AFTER = "tcbl.c", 0x2C -- the heap's mark, and where AT stands after it
local LOOK_EVERY = 30 -- frames between looks for the printers
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 0x800 -- bytes looked back for the message's header: more than a message has
local CMD, ROW, ENDS = 0xF000, 0xFFFE, 0xFFFF
local CLEAR, SCROLL = 0xBE01, 0xBE00
local TAG = "\xEC\xD2\xF8\xB6"
local BMP, START, PITCH = -0x0C, 0x24, 0x26 -- from AT: the window's bitmap, the pen's first x, the rows' step
local SPACES = { [0x20] = true, [0x3000] = true }


local function word(s, i)
    return s:byte(i) + 256 * s:byte(i + 1)
end

--- The start of the message that `at` points into: just past its header, the length's end matching an 0xFFFF.
local function start_of(at)
    local from = math.max(LOW, at - MOST)
    local bytes = mem.read(from, at - from)
    if not bytes or #bytes < at - from then
        return nil
    end
    local i = #bytes - 3
    while i >= 3 do
        if bytes:sub(i, i + 3) == TAG and (from + i - 1) % 2 == 0 then
            local first = from + i + 3 -- the text's first byte, as an address
            local length = word(bytes, i - 2)
            local last = mem.read(first + 2 * length, 2)
            if last and word(last, 1) == ENDS and first + 2 * length >= at then
                return first
            end
        end
        i = i - 1
    end
    return nil
end

--- The rows shown once the page up to `at` has typed: the last two since the window was last cleared, as text,
--- and as { codes = the row's code points, at = its row in the window from 0, plain = no other command in it }.
local function shown(first, at)
    local bytes = mem.read(first, at - first)
    if not bytes or #bytes < at - first then
        return nil
    end
    local rows, row, plain, i = {}, {}, true, 1
    local function close()
        rows[#rows + 1] = { codes = row, plain = plain }
        row, plain = {}, true
    end
    while i + 1 <= #bytes do
        local w = word(bytes, i)
        if w == CMD and i + 5 <= #bytes then
            local command, count = word(bytes, i + 2), word(bytes, i + 4)
            if command == CLEAR then
                if i + 6 + 2 * count <= #bytes - 1 then -- a wait before this page: the window was cleared
                    rows, row, plain = {}, {}, true
                end
            elseif command == SCROLL then
                close()
            else
                plain = false
            end
            i = i + 6 + 2 * count
        elseif w == ROW then
            close()
            i = i + 2
        else
            row[#row + 1] = w
            i = i + 2
        end
    end
    if #row > 0 then
        close()
    end
    local kept, texts = {}, {}
    local top = math.max(1, #rows - 1)
    for k = top, #rows do
        if #rows[k].codes > 0 then
            rows[k].at = k - top
            kept[#kept + 1] = rows[k]
            texts[#texts + 1] = utf8.char(table.unpack(rows[k].codes))
        end
    end
    return table.concat(texts, "\n"), kept
end

--- The printers: each "tcbl.c" mark in main memory whose word 0x2C on points into a message, as {where AT is = AT}.
local function find_printers()
    local found, CHUNK = {}, 0x100000
    for from = LOW, HIGH - 1, CHUNK - 8 do
        local bytes = mem.read(from, CHUNK)
        if not bytes then
            break
        end
        local i = bytes:find(MARK, 1, true)
        while i do
            local at_word = from + i - 1 + AFTER
            local at = mem.u32(at_word)
            if at and at >= LOW + 6 and at < HIGH and at % 2 == 0 and start_of(at) then
                found[at_word] = at
            end
            i = bytes:find(MARK, i + 1, true)
        end
    end
    return found
end

--- Where the rows `kept` (from shown) are drawn, for the printer whose AT is at `printer`: { box, glyphs } in the
--- pixels of the picture with the top screen above the bottom one (256 by 384), or nil when it can't be told.
local function place(printer, kept)
    local w, h = reader.picture()
    if w ~= 256 or h ~= 384 then
        return nil
    end
    local bmp = mem.u32(printer + BMP)
    if not bmp or bmp < LOW or bmp >= HIGH then
        return nil
    end
    local head = mem.read(bmp, 7)
    local start, pitch = mem.u16(printer + START), mem.u8(printer + PITCH)
    if not head or #head < 7 or not start or not pitch or pitch == 0 or head:byte(3) >= 4 then
        return nil -- a frame from 4 on is the bottom screen's: not seen
    end
    local left, top = 8 * head:byte(4), 8 * head:byte(5)
    local glyphs = {}
    for k, row in ipairs(kept) do
        if not row.plain then
            return nil
        end
        if k > 1 then
            glyphs[#glyphs + 1] = false -- the line break
        end
        local x, y = left + start, top + pitch * row.at
        for _, code in ipairs(row.codes) do
            local step = widths.step(code)
            if not step then
                return nil
            end
            glyphs[#glyphs + 1] = not SPACES[code] and { x, y, step, pitch } or false
            x = x + step
        end
    end
    return { space = { w, h }, box = { left, top, 8 * head:byte(6), 8 * head:byte(7) }, glyphs = glyphs }
end

--- Follows the window and says its rows; a game script calls it once, after its build check. With `layout`
--- (options.layout true), where they are drawn too: each character's cell from the pen, which starts START into the
--- window's bitmap (its corner at +3 and +4, in tiles, its size at +5 and +6) and steps by the font's widths, a row
--- PITCH below the last. A page with a command inside (a colour) isn't laid out.
function pokemon5.read(options)
    local laying = options and options.layout
    local printer, looked, seen = nil, -LOOK_EVERY, {}
    -- Where the last page said stood, and the message's bytes up to there (with its header): a new message in
    -- the same place may stop at the same address, so the address alone doesn't tell a page from the one before.
    local said_at, said_first, said_raw = nil, nil, nil
    local placed = false

    local function unplace()
        if placed then
            reader.layout("dialogue", nil)
            placed = false
        end
    end

    reader.on_state_loaded(function()
        reader.forget()
        unplace()
        said_at, said_first, said_raw = nil, nil, nil
        printer, looked, seen = nil, -LOOK_EVERY, {}
    end)

    local frame = 0

    reader.on_frame(function()
        frame = frame + 1
        if printer and mem.read(printer - AFTER, #MARK) ~= MARK then
            printer = nil
        end
        if frame - looked >= LOOK_EVERY then
            looked = frame
            local found = find_printers()
            if printer and not found[printer] then
                printer = nil
            end
            for where, at in pairs(found) do
                if (seen[where] and seen[where] ~= at) or not printer then
                    printer = where -- one that has moved since the last look, else any while none is followed
                end
            end
            seen = found
        end
        local at = printer and mem.u32(printer)
        if placed and (at ~= said_at or mem.u32(printer - 4) == 0) then
            unplace() -- the next page types, the printer is gone, or its message is done and the window shut
        end
        if not at or at < LOW + 6 or at >= HIGH or at % 2 ~= 0 then
            return
        end
        if at == said_at and mem.read(said_first - 6, at - said_first + 6) == said_raw then
            return
        end
        -- Only once the page has typed: just past a wait, or at the message's end (a last page with no wait after it).
        local tail = mem.read(at - 6, 8)
        if not tail or #tail < 8 then
            return
        end
        local waited = word(tail, 1) == CMD and (word(tail, 3) == CLEAR or word(tail, 3) == SCROLL)
        if not waited and word(tail, 7) ~= ENDS then
            return
        end
        local first = start_of(at)
        if not first then
            return
        end
        said_at, said_first, said_raw = at, first, mem.read(first - 6, at - first + 6)
        local page, kept = shown(first, at)
        if page and page ~= "" then
            reader.emit{ text = page, channel = "dialogue", window = "dialogue", id = text.hash(page) }
            unplace()
            local where = laying and place(printer, kept)
            if where then
                placed = reader.layout("dialogue", where)
            end
        end
    end)
end

return pokemon5
