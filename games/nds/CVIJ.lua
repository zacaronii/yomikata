-- reader: title 女神異聞録デビルサバイバー (Megami Ibunroku Devil Survivor)
-- reader: reads the talk window's line and its speaker once the page has typed out
-- reader: version CVIJ
-- reader: build 98d36fbf
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- A scene's lines are loaded whole into main memory as Shift-JIS, each ending in a zero byte, rows split by
-- "<br>" and colours by "<c=XX>" tags. While a talk window is up, a word at WINDOW points at its object (0 once
-- it closes); in the object, the byte at +0x94 is 10 once the page has typed out (4 or 7 while it types), the
-- word at +0xA8 points at the speaker's name (Shift-JIS, ending in a zero) and the word at +0xAC at the line.
-- Found in snaps of two pages of the opening's talk, typing and typed, and after the window closed. In play the
-- state was seen at 10 with a new line's pointer before its text was drawn, so a page is said once it has stood
-- typed, on the same line, for STAND frames.
--
-- Not read: the opening's narration (drawn without a line in memory), "<cn=XXXX>" names put in (left out),
-- choices, menus and battles.

local WINDOW = 0x02198040
local STATE, NAME, LINE = 0x94, 0xA8, 0xAC
local TYPED = 10
local STAND = 10 -- frames a typed page stands on the same line before it is said
local LONGEST = 512

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "D_SURVIVOR\0\0CVIJ" then
    error("this script is for another build of the game", 0)
end

local function in_ram(at)
    return at and at >= 0x02000000 and at < 0x02400000
end

--- A line's text: rows at "<br>", other tags left out.
local function shown(raw)
    local s = raw:gsub("<br>", "\n"):gsub("<[^>]*>", "")
    return s
end

local waiting, stood = nil, 0

reader.on_state_loaded(function()
    reader.forget()
    waiting, stood = nil, 0
end)

reader.on_frame(function()
    local window = mem.u32(WINDOW)
    if not in_ram(window) then
        reader.forget("line")
        waiting, stood = nil, 0
        return
    end
    local line, name = mem.u32(window + LINE), mem.u32(window + NAME)
    if mem.u8(window + STATE) ~= TYPED or not in_ram(line) then
        waiting, stood = nil, 0
        return
    end
    if line ~= waiting then
        waiting, stood = line, 0
    end
    stood = stood + 1
    if stood < STAND then
        return
    end
    local raw = mem.cstr(line, LONGEST) or ""
    local speaker = in_ram(name) and (mem.cstr(name, 32) or "") or ""
    if raw ~= "" and reader.changed("line", string.format("%08X", line) .. raw) then
        reader.emit{ text = text.sjis(shown(raw)), speaker = text.sjis(speaker), id = text.hash(raw) }
    end
end)
