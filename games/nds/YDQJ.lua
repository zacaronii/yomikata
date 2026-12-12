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
-- typed out, the readings left out: a talk's page (it has a 「) or the narration (<CEN>) 30 frames and one a byte;
-- any other line, as a battle's messages, which type fast and go on by themselves after about 60 frames, 20.
-- The speaker's name on the window's tab is in the page before its 「, and comes out with it.
--
-- Not covered: choices, menus.

local PAGE = 0x02118F44
local MOST = 600 -- bytes of a page read at most
local SHORT = 20 -- frames a line that isn't a talk's page stands before it is said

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
    local wait = (raw:find("\x81\x75", 1, true) or raw:find("<CEN>", 1, true)) and 30 + #raw or SHORT
    if said == raw or stood < wait then
        return
    end
    said = raw
    local page = shown(raw)
    if page:find("%S") then
        reader.emit{ text = page, channel = "dialogue", id = text.hash(raw) }
    end
end)
