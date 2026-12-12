-- reader: title おいでよ どうぶつの森 (Oide yo Doubutsu no Mori)
-- reader: reads the talk window's page once it has had time to type out
-- reader: version ADMJ
-- reader: build 20a59b76
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The game's messages are Shift-JIS in the card's files (script/JPN/*.bmg, packed). The page on screen is copied
-- (Shift-JIS, a new row a 0x0A byte, ending in a zero) into memory the game takes as it needs it, and the word at
-- THERE points at it: found in snaps of the title's greeting and of the taxi's talk, where the page stood at
-- different places and the word pointed at each. A talk's page has the word MARK just before it; the same word at
-- THERE also points, for a moment, at other short texts (a name's tab, a keyboard's labels), which don't. Inside a
-- page, 0x1A and a length start a command of that many bytes (a colour, a name put in, with zeros among them),
-- stepped over; the page ends at the first zero outside one.
--
-- The page is copied whole when it begins to type, so it is said once it has stood long enough to have typed out
-- (30 frames and one a byte).
--
-- Not covered: the choices drawn beside a page, menus, the letters' and the board's texts.

local THERE, MARK = 0x0230ED40, 0x0230EC9C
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
    if mem.u32(at - 4) ~= MARK then
        before = nil
        return -- not a talk's page (a name's tab, a keyboard's label)
    end
    local bytes = mem.read(at, MOST)
    if not bytes then
        before = nil
        return
    end
    local plain, i, ended = {}, 1, false
    while i <= #bytes do
        local b = bytes:byte(i)
        if b == 0 then
            ended = true
            break
        elseif b == 0x1A then
            i = i + math.max(2, bytes:byte(i + 1) or 2)
        elseif b >= 0x81 and b <= 0x9F or b >= 0xE0 and b <= 0xFC then
            plain[#plain + 1] = bytes:sub(i, i + 1)
            i = i + 2
        else
            plain[#plain + 1] = bytes:sub(i, i)
            i = i + 1
        end
    end
    local raw = bytes:sub(1, i - 1)
    if not ended or #raw < 2 then
        before = nil
        return
    end
    local key = string.format("%08X:", at) .. raw
    stood = key == before and stood + 1 or 0
    before = key
    if said == key or stood < 30 + #raw then
        return
    end
    said = key
    local page = text.sjis(table.concat(plain)):gsub("^%s+", ""):gsub("%s+$", "")
    if page:find("%S") then
        reader.emit{ text = page, channel = "dialogue", id = text.hash(key) }
    end
end)
