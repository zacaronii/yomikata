-- reader: title ドラゴンクエストIX 星空の守り人 (Dragon Quest IX: Hoshizora no Mamoribito)
-- reader: reads the message window's page once it has had time to type out
-- reader: version YDQJ
-- reader: build 4891ace3
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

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
-- typed out (30 frames and one a byte), the readings left out. Only a talk's page (it has a 「) and the narration
-- (<CEN>) are said: a battle's lines and the game's own messages (found treasure, gold) go through the same
-- buffer, but they go on by themselves, some faster than they can be waited for (a beaten monster's line can be
-- gone from the screen in under 20 frames while the buffer keeps it), and two pages can stand in it at once.
-- The speaker's name on the window's tab is in the page before its 「, and comes out with it.
-- A talk of several pages stands in the buffer whole, its pages parted by <PAGE>, and nothing found in memory
-- says which of them is on screen (snaps of a page and the next differ in no pointer or offset into it): so only
-- a message's first page is said, when the message comes.
--
-- Not covered: a message's later pages (above), battles and the game's own messages (above), choices, menus.

local PAGE = 0x02118F44
local MOST = 600 -- bytes of a page read at most

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "DRAGONQUEST9YDQJ" then
    error("this script is for another build of the game", 0)
end

local said, before, stood = nil, nil, 0

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood = nil, nil, 0
end)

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
    stood = raw == before and stood + 1 or 0
    before = raw
    if not (raw:find("\x81\x75", 1, true) or raw:find("<CEN>", 1, true)) then
        return -- a battle's line or the game's own message: not read (above)
    end
    if said == raw or stood < 30 + #raw then
        return
    end
    said = raw
    local first = raw:find("<PAGE>", 1, true)
    local page = shown(first and raw:sub(1, first - 1) or raw)
    if page:find("%S") then
        reader.emit{ text = page, channel = "dialogue", id = text.hash(raw) }
    end
end)
