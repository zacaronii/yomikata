-- reader: title 逆転裁判5 (Gyakuten Saiban 5)
-- reader: reads the message window's page once it has typed out; where it's drawn
-- reader: version CTR-P-AGKJ
-- reader: build 947386f8
-- reader: no hooks

-- How the game keeps what it shows: lib/gyakuten3ds.lua. The application's heap starts at FCRAM 0x6A00000 here:
-- the page's buffer is at heap 0x08579D3C and the count of its characters shown at 0x08579C24, 0x1AF79D3C and
-- 0x1AF79C24 where the core shows the FCRAM.
--
-- Where it's drawn (lib/gyakuten3ds.lua's layout): the page's <E800> number is the word at 0x1AF79C2C and the
-- heap address of the scene's markup the word at 0x1AF79BFC (a heap address is 0x12A00000 below the FCRAM's).
-- The frame is the top screen (400 by 240) over the bottom one: the window's first cell is at (48, 188) on it, each
-- character steps 17 (kana, kanji and the narrow dots alike), a row is 27 below the last, 18 columns fit before the
-- page's arrow and 2 rows above the top screen's foot; a row the markup centres (a place and time's card) has its
-- middle at 201, its half width rounded up to the left of it. A box is the pen's cell, 17 by 18 (the glyphs' ink, its
-- faint edge too, lies in its columns 1 to 16 and rows 1 to 17). Read off the bar's pictures.
--
-- Not covered: who speaks (the window's name tab), the rows' breaks in what is said, choices and the court
-- record's screens, the case select and other menus. A name's reading the game shows in parentheses is said as the
-- game shows it.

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
__module["lib.gyakuten3ds"] = function()
-- The message window of Gyakuten Saiban 5 and 6 on the 3DS (one engine, each game at its own addresses).
--
-- A scene's script is in the application's heap as UTF-8 markup (the RomFS's GMD files): pages between <PAGE>
-- marks, with waits, places and speakers as tags. The page in the window is copied, as it types, into a buffer of
-- its own: UTF-32 (little-endian), a code point to four bytes, with no end mark and no rows' breaks (a second row
-- the game indents begins with a full-width space); a shorter page leaves the tail of the one before it behind.
-- How many of its characters are shown is a word of its own, which rises as the page types and stands once it
-- has. A page is the first that many characters of the buffer, said once the count has stood the same for STILL
-- frames and the page differs from the last said; or, when a page gives way to another before then (pressed on
-- quickly) or the window closes, the page that was there, if it stood QUICK frames and wasn't said. A page that
-- only goes on (typing again after a pause within it) begins with what stood, and isn't one that gave way.
--
-- Both are read where the core shows the FCRAM (azahar_fcram_libretro.so, docs/harness.md), so the same
-- addresses read over snaps.
--
-- Where it's drawn (a game that gives `layout`): the buffer has no rows' breaks, but the scene's markup has, and the
-- page in the window is known: a word holds the number of its <E800 n> mark, and another the heap address of the
-- scene's markup. The page's markup, its tags taken out, is the page's text with "\r\n" where each row ends; it is used
-- only when it gives the said page exactly (else no layout). The font is drawn on a fixed grid: each character, kana,
-- kanji, punctuation and the narrow dots alike, steps the same, from the window's first cell (a row with a <CNTR> mark
-- from where it is centred: a place card's); a row is a fixed step below the last. A box is the pen's cell; a space
-- gets none. A row past the window's columns, or more rows than it has, gives no layout. The layout is up from the
-- page's saying until the window's page changes or empties.

local gyakuten3ds = {}

local MOST = 64
local STILL = 90 -- longer than the waits within a page (the count stands still while the script pauses)
local QUICK = 8 -- a page pressed on before STILL: what stood this long when another took its place

--- The page shown: the first `mem.u32(shown)` code points of the buffer at `page`, or nil when there is none.
local function read_page(page, shown)
    local n = mem.u32(shown)
    if not n or n <= 0 or n > MOST then
        return nil
    end
    local raw = mem.read(page, 4 * n)
    if not raw or #raw < 4 * n then
        return nil
    end
    local out = {}
    for i = 1, n do
        local c = string.unpack("<I4", raw, 4 * i - 3)
        if c < 0x20 or c > 0x10FFFF or (c >= 0xD800 and c <= 0xDFFF) then
            return nil
        end
        out[i] = utf8.char(c)
    end
    return table.concat(out)
end

local SCENE = 0x10000 -- the most of a scene's markup read to find the page in it

--- The rows of the page with the mark <E800 `number`> in the markup at `at`, tags taken out, and in `centred` the
--- numbers of those with a <CNTR> mark; nil without one.
local function markup_rows(at, number, text)
    local raw = mem.read(at, SCENE)
    if not raw then
        return nil
    end
    local mark, from = "<E800 " .. number .. ">", 1
    while true do
        local first = raw:find(mark, from, true)
        if not first then
            return nil
        end
        local stop = raw:find("<PAGE>", first, true)
        if not stop then
            return nil
        end
        local rows = { centred = {} }
        for row in (raw:sub(first, stop - 1) .. "\r\n"):gmatch("(.-)\r\n") do
            rows[#rows + 1] = row:gsub("<[^>]*>", "")
            rows.centred[#rows] = row:find("<CNTR>", 1, true) ~= nil
        end
        if table.concat(rows) == text then
            return rows
        end
        from = first + #mark
    end
end

--- The layout of the said `text` from its page's rows, by `layout` (see read); nil when the rows aren't it.
function gyakuten3ds.place(text, rows, layout)
    if not rows or table.concat(rows) ~= text then
        return nil
    end
    local glyphs, box = {}, nil
    for r, row in ipairs(rows) do
        local column, left = 0, layout.origin[1]
        if rows.centred and rows.centred[r] then
            if not layout.centre then
                return nil
            end
            left = layout.centre - math.ceil(layout.step * utf8.len(row) / 2)
        end
        for _, c in utf8.codes(row) do
            if column >= layout.columns or r > layout.rows then
                return nil
            end
            if c == 0x20 or c == 0x3000 then
                glyphs[#glyphs + 1] = false
            else
                local x = left + layout.step * column
                local y = layout.origin[2] + layout.pitch * (r - 1)
                glyphs[#glyphs + 1] = { x, y, layout.cell[1], layout.cell[2] }
                box = box or { x, y, x, y }
                box[1], box[2] = math.min(box[1], x), math.min(box[2], y)
                box[3] = math.max(box[3], x + layout.cell[1])
                box[4] = math.max(box[4], y + layout.cell[2])
            end
            column = column + 1
        end
    end
    if not box then
        return nil
    end
    return { space = layout.space, glyphs = glyphs, box = { box[1], box[2], box[3] - box[1], box[4] - box[2] } }
end

--- Reads the window of a game at its addresses: `page` (the buffer) and `shown` (the count). With `layout`, where
--- the page is drawn: { number = the word with the page's <E800> number, markup = the word with the heap address
--- of the scene's markup, heap = what makes a heap address one in the core's memory, origin = the first cell's
--- corner, step = a character's, pitch = a row's, cell = a box's width and height, columns = a row's most, rows =
--- the most rows, centre = where a centred row's middle is (a row the markup centres, its half width rounded up
--- to the left of it; without it such a page has no layout), space = the frame's size the places are in }.
function gyakuten3ds.read(page, shown, layout)
    local said, last, stood, placed = nil, nil, 0, nil

    local function unplace()
        if placed then
            reader.layout("dialogue", nil)
            placed = nil
        end
    end

    reader.on_state_loaded(function()
        reader.forget()
        said, last, stood = nil, nil, 0
        unplace()
    end)

    local function say(text, shown_now)
        said = text
        reader.emit{ text = text, channel = "dialogue", window = "dialogue", id = _G.text.hash(text) }
        unplace()
        if layout and shown_now then
            local markup, number = mem.u32(layout.markup), mem.u32(layout.number)
            local where = markup and number
                and gyakuten3ds.place(text, markup_rows(markup + layout.heap, number, text), layout)
            if where then
                reader.layout("dialogue", where)
                placed = text
            end
        end
    end

    reader.on_frame(function()
        local now = read_page(page, shown)
        if placed and now ~= placed then
            unplace()
        end
        if now ~= last and last and stood >= QUICK and last ~= said and last:find("%S")
            and not (now and now:sub(1, #last) == last) then
            say(last)              -- it gave way before STILL: pressed on quickly, or the window closed
        end
        if not now then
            last, stood = nil, 0
            return
        end
        stood = now == last and stood + 1 or 0
        last = now
        if stood ~= STILL or now == said or not now:find("%S") then
            return
        end
        say(now, true)
    end)
end

return gyakuten3ds
end
local gyakuten3ds = require("lib.gyakuten3ds")

-- The build: the game's own name for itself, which it keeps in memory from the title on.
if mem.read(0x1B7ECE20, 7) ~= "GS5_jpn" then
    error("this script is for another build of the game", 0)
end

gyakuten3ds.read(0x1AF79D3C, 0x1AF79C24, {
    number = 0x1AF79C2C, markup = 0x1AF79BFC, heap = 0x12A00000, origin = { 48, 188 }, step = 17, pitch = 27,
    cell = { 17, 18 }, columns = 18, rows = 2, centre = 201, space = { 400, 480 },
})
