-- reader: title ドラゴンクエストIX 星空の守り人 (Dragon Quest IX: Hoshizora no Mamoribito)
-- reader: reads the message window's page once it has had time to type out
-- reader: version YDQJ
-- reader: build 4891ace3
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The scenario's messages are plain Shift-JIS in the card's files (data/scenario/*.msg, NARC archives), with
-- marks of their own: [base/reading] a word with its reading above it, \n (the two characters) a new row,
-- <ADD> the page's end, <CEN> a centred line (the narration), and others in angle brackets. The page on screen
-- is copied, marks and all, to a buffer at PAGE, ending in a zero; the game lays it out from there (into other
-- buffers, with the readings as codes). Found in snaps of the opening's narration and of the first talk, a page
-- apart: the buffer held each page in turn.
--
-- The buffer is filled when the page begins to type, so a page is said once it has stood long enough to have
-- typed out (30 frames and one a byte of it), the readings left out. Only a talk's page (it has a 「) and the narration
-- (<CEN>) are said: a battle's lines and the game's own messages (found treasure, gold) go through the same
-- buffer, but they go on by themselves, some faster than they can be waited for (a beaten monster's line can be
-- gone from the screen in under 20 frames while the buffer keeps it), and two pages can stand in it at once.
-- The speaker's name on the window's tab is in the page before its 「, and comes out with it.
-- A talk of several pages stands in the buffer whole, its pages parted by <PAGE>. The window types from a copy
-- of the message at COPY (the readings as codes, each page ended by \r and 0xFF), and a word at AT holds where in
-- that copy the page on screen starts: at COPY on the first page, past the first end on the second, and so on.
-- So the page up is the buffer's page numbered by the ends before that place, and it is said once it has stood
-- long enough to type out from when it came up. (Found in snaps of a talk of two pages, taken twice over: the
-- word stood at each page's start in the copy, the same both times, and at COPY in every first page snapped.)
--
-- The buffer also keeps a page once its window has closed: a page that went on before it had stood long enough
-- would be said over a screen with no window. A word at UP is not zero while the window is up (found in snaps of
-- closed windows: zero, and in every snap of a page up: not), so a page is said only while it is.
--
-- Where it shows (a fixed layout, the fallback: the game's state doesn't confirm where the page is drawn): a
-- talk's page is on the bottom screen, on a grid.
--   Measured on the pictures: a character takes 12 dots across, a row 20 down (the readings in the top of it),
--   from CORNER on the 256 by 384 picture, the 「 in the first cell. In the snaps of talk pages (80, 2219
--   characters) the ink of a character lies from 5 to 15 dots down its cell and in its first 11 across.
--   From the page in memory: which cells, and where rows break: the script walks the said page, a box for each
--   character from the 「 on, the whole cell; a blank gets none, nor does the speaker's name before the 「
--   (it is on the window's tab). A blank inside a row moves on 9 dots, not a cell: on the 12-20 run's pictures
--   (22 pages) the characters after one blank stand 3 dots left of a whole cell, after two 6; a row's indent
--   (the blank it starts with) takes a whole cell.
--   Not found: a pen, or any word in memory saying where the window is. Only a page whose first row has the 「 is
--   laid out: the narration (<CEN>) is centred, elsewhere, and a talk's page without one wasn't seen.
-- Closed when the page changes or the window goes.
--
-- Not covered: battles and the game's own messages (above), choices, menus.

local PAGE = 0x02118F44
local COPY, AT = 0x02117CC4, 0x02114FB4 -- the message as the window types it, and where its page on screen starts
local UP = 0x02114FCC -- not zero while the window is up (a count of the page's characters typed)
local PAGE_END = "\r\xFF"
local MOST = 600 -- bytes of a page read at most
local STEP, DOWN = 12, 20 -- dots a character takes across, and a row down
local BLANK = 9 -- dots a blank takes across after a row's first character (its indent takes STEP)
local CORNER = { 3, 314 } -- the 「's cell, on the 256 by 384 picture
local OPEN = "\u{300C}"

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "DRAGONQUEST9YDQJ" then
    error("this script is for another build of the game", 0)
end

local said, before, stood, keyed = nil, nil, 0, nil
local placed = false

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = false
end

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood, keyed = nil, nil, 0, nil
    placed = false
end)

--- Lays out a said talk page: a cell for each character from the 「 on, rows at its line breaks.
local function lay_out(page)
    local w, h = reader.picture()
    local open = page:find(OPEN, 1, true)
    local first_row = page:find("\n", 1, true) or #page + 1
    if w ~= 256 or h ~= 384 or not open or open > first_row then
        return
    end
    local glyphs, across, row, started, inked = {}, 0, 0, false, false
    local left, top, right, bottom = math.huge, math.huge, 0, 0
    for at, code in utf8.codes(page) do
        if at == open then
            started = true
        end
        if code == 0x0A then
            glyphs[#glyphs + 1] = false
            across, row, inked = 0, row + 1, false
        elseif not started then
            glyphs[#glyphs + 1] = false -- the speaker's name: on the tab
        elseif code == 0x20 or code == 0x3000 then
            glyphs[#glyphs + 1] = false
            across = across + (inked and BLANK or STEP) -- a row's indent takes a whole cell, a blank after ink less
        else
            local cell = { CORNER[1] + across, CORNER[2] + DOWN * row, STEP, DOWN }
            left, top = math.min(left, cell[1]), math.min(top, cell[2])
            right, bottom = math.max(right, cell[1] + STEP), math.max(bottom, cell[2] + DOWN)
            glyphs[#glyphs + 1] = cell
            across, inked = across + STEP, true
        end
    end
    if right > 0 then
        reader.layout("message", { space = { w, h }, box = { left, top, right - left, bottom - top },
                                   glyphs = glyphs })
        placed = true
    end
end

--- The page as shown: the marks taken out, a word with a reading kept as the word.
local function shown(raw)
    local s = text.sjis(raw)
    s = s:gsub("%[([^/%]]*)/[^%]]*%]", "%1")
    s = s:gsub("\\n", "\n"):gsub("¥n", "\n")
    s = s:gsub("<[^>]*>", "")
    local blank = "\u{3000}"
    repeat
        local was = s
        s = s:gsub("^%s+", ""):gsub("%s+$", "")
        if s:sub(1, #blank) == blank then s = s:sub(#blank + 1) end
        if #s >= #blank and s:sub(-#blank) == blank then s = s:sub(1, -#blank - 1) end
    until s == was
    return s
end

reader.on_frame(function()
    local bytes = mem.read(PAGE, MOST)
    if not bytes then
        before = nil
        return
    end
    local ends = bytes:find("\0", 1, true)
    if not ends or ends < 3 then
        before = nil
        return
    end
    local raw = bytes:sub(1, ends - 1)
    if placed and (raw ~= before or (mem.u32(UP) or 0) == 0) then
        unplace()
    end
    stood = raw == before and stood + 1 or 0
    before = raw
    if not (raw:find("\x81\x75", 1, true) or raw:find("<CEN>", 1, true)) then
        return -- a battle's line or the game's own message: not read (above)
    end
    -- Which of the message's pages is up: the window types from a copy of the message (pages ended by \r 0xFF)
    -- and a word holds where in it the page on screen starts; the pages before it are the ends passed.
    local n = 0
    local at = mem.u32(AT)
    if at and at > COPY and at < COPY + MOST then
        local passed = mem.read(COPY, at - COPY) or ""
        local from = 1
        while true do
            local i = passed:find(PAGE_END, from, true)
            if not i then break end
            n, from = n + 1, i + #PAGE_END
        end
    end
    local pages, from = {}, 1
    while true do
        local i = raw:find("<PAGE>", from, true)
        pages[#pages + 1] = raw:sub(from, (i or 0) - 1)
        if not i then break end
        from = i + #"<PAGE>"
    end
    local chunk = pages[n + 1]
    if not chunk then
        return
    end
    local key = n .. ":" .. raw
    if placed and key ~= keyed then
        unplace()
    end
    stood = key == keyed and stood or 0
    keyed = key
    if said == key or stood < 30 + #chunk or (mem.u32(UP) or 0) == 0 then
        return
    end
    said = key
    local page = shown(chunk)
    if page:find("%S") then
        unplace()
        reader.emit{ text = page, channel = "dialogue", id = text.hash(key), window = "message" }
        if not chunk:find("<CEN>", 1, true) then
            lay_out(page)
        end
    end
end)
