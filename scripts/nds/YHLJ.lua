-- reader: title タイムホロウ 奪われた過去を求めて (Time Hollow: Ubawareta Kako o Motomete)
-- reader: reads the message window's page as it opens
-- reader: version YHLJ
-- reader: build d5f4b8c9
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The page a message window shows (the story's, an investigation's, a note's) is copied whole into one place in
-- main memory as the window opens (before it has typed), as the script writes it: Shift-JIS with the game's
-- tags in angle brackets (a colour, a wait for the button), a row ended by 0x0A and the page by 0x00. The tags
-- are left out. A page is said once it has stood the same for a few frames and differs from the last said.
-- A page with a byte no page holds (a control byte, half-width kana, a lead byte without its trail) isn't text:
-- the place holds something else, as for a moment after a state is loaded, and nothing is said.
--
-- Not covered: who speaks (the window's name tab), the choices, the investigation's screens and menus.

local PAGE = 0x0207DBC0
local MOST = 0x100 -- bytes looked at: more than a page has
local STILL = 4 -- frames the page stands before it is said

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "TIMEHOLLOW\0\0YHLJ" then
    error("this script is for another build of the game", 0)
end

local function lead(b)
    return (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
end

--- The page: its Shift-JIS bytes up to its end, the tags left out, rows parted by line feeds.
local function page_bytes()
    local raw = mem.read(PAGE, MOST)
    if not raw then
        return nil
    end
    local out, i, tag = {}, 1, false
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0 then
            break
        elseif tag then
            tag = b ~= 0x3E -- until the tag's '>'
            i = i + 1
        elseif lead(b) and i < #raw then
            local t = raw:byte(i + 1)
            if t < 0x40 or t == 0x7F or t > 0xFC then
                return nil -- not a character: the place holds something else (as while a state loads)
            end
            out[#out + 1] = raw:sub(i, i + 1)
            i = i + 2
        elseif b == 0x3C then -- a tag's '<'
            tag = true
            i = i + 1
        elseif b == 0x0A or (b >= 0x20 and b < 0x7F) then
            out[#out + 1] = string.char(b)
            i = i + 1
        else
            -- A control byte or a lone byte of 0x7F on (half-width kana among them): the game's pages hold none,
            -- so the place holds something else, left over while a state loads.
            return nil
        end
    end
    return table.concat(out)
end

local said, last, stood = nil, nil, 0

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
end)

reader.on_frame(function()
    local bytes = page_bytes()
    if not bytes or bytes:gsub("\n", "") == "" then
        last, stood = nil, 0
        return
    end
    stood = bytes == last and stood + 1 or 0
    last = bytes
    if stood ~= STILL or bytes == said then
        return
    end
    said = bytes
    local shown = text.sjis(bytes):gsub("\n+$", "")
    reader.emit{ text = shown, channel = "dialogue", id = text.hash(bytes) }
end)
