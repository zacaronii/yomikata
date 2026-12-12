-- reader: title おいでよ どうぶつの森 (Oide yo Doubutsu no Mori)
-- reader: reads the talk window's page once it has had time to type out
-- reader: version ADMJ
-- reader: build 20a59b76
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The game's messages are Shift-JIS in the card's files (script/JPN/*.bmg, packed). The page on screen is copied,
-- plain (Shift-JIS, a new row a 0x0A byte, ending in a zero), into memory the game takes as it needs it, and the
-- word at THERE points at it: found in snaps of the title's greeting and of the taxi's talk, where the page stood
-- at different places and the word pointed at each.
--
-- The page is copied whole when it begins to type, so it is said once it has stood long enough to have typed out
-- (30 frames and one a byte).
--
-- Not covered: the choices drawn beside a page, menus, the letters' and the board's texts.

local THERE = 0x0230ED40
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 400 -- bytes of a page read at most

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE0C, 4) ~= "ADMJ" then
    error("this script is for another build of the game", 0)
end

local said, before, stood = nil, nil, 0

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood = nil, nil, 0
end)

reader.on_frame(function()
    local at = mem.u32(THERE)
    if not at or at < LOW or at >= HIGH then
        before = nil
        return
    end
    local bytes = mem.read(at, MOST)
    local ends = bytes and bytes:find("\0", 1, true)
    if not ends or ends < 3 then
        before = nil
        return
    end
    local raw = bytes:sub(1, ends - 1)
    local key = string.format("%08X:", at) .. raw
    stood = key == before and stood + 1 or 0
    before = key
    if said == key or stood < 30 + #raw then
        return
    end
    said = key
    local page = text.sjis(raw):gsub("^%s+", ""):gsub("%s+$", "")
    if page:find("%S") then
        reader.emit{ text = page, channel = "dialogue", id = text.hash(key) }
    end
end)
