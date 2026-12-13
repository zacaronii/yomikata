-- reader: title ドラゴンクエストVIII 空と海と大地と呪われし姫君 (Dragon Quest VIII)
-- reader: reads the message window's page and its speaker, and a choice's answers
-- reader: version SLPM-65888
-- reader: build SLPM-65888-1f3d5031
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps what it shows. Every window is one kind of object (read off the program, then seen in snaps):
-- +0x1D4 the glyphs laid out in it, 8 bytes each (a code, x, y, a colour), +0x11D4 how many there are (none once
-- the window has closed), +0x1D0 how many are drawn so far, +0x134 the page it is on, +0xAC not 0 when it draws
-- with the small font. A message is laid out whole before its first character is drawn, with the names and numbers
-- it asks for already put in, whether it came as codes (a town's people, event/villager/message) or as Shift-JIS
-- (a story scene, event/eNNN): both end up in the same list, so this reads that and neither source.
--
-- The windows an event opens are kept in a table of nine, 0x3C bytes apart: +0x188 is 9 in those that show a
-- message and 1 in those that list answers (seen with the first yes or no the king asks for). A fight has two
-- windows of its own, one after the other where a word of their own points: what happens, and what came of it
-- below. A shop's windows stand in a list of the menu windows that are up, emptied as it closes (the
-- windows themselves keep their last text): the first of them is the keeper's message. What else a shop or a menu
-- lists (its wares, its commands) isn't read.
--
-- A code below the font's count is a character, the font's own table in memory giving its Shift-JIS; from 0xFD00 on
-- they are drawn marks (0xFD22 the star of someone without a name, 0xFD23 the bracket a speaker's words open with),
-- 0xFF00 ends a row, 0xFF01 the message, 0xFF03 a page.

local SLOTS, SLOT_SIZE, SLOT_COUNT = 0x003D766C, 0x3C, 9
local LARGE, SMALL = 0x00442A80, 0x00441A80 -- the fonts: a count of characters at +4, their Shift-JIS from +8
local FIGHT, WINDOW_SIZE = 0x00411678, 0x2078 -- points to the first of a fight's two windows
local MENU = 0x003F62C4 -- the first of the menu windows that are up, or 0
local GLYPHS, COUNT, PAGE, SMALL_FONT, KIND = 0x1D4, 0x11D4, 0x134, 0xAC, 0x188
local LIST, MESSAGE = 1, 9 -- KIND of a window that lists answers, and of one that shows a message
local MOST = 512 -- glyphs of a window
local NAMED = 12 -- characters a speaker's name has at most
local STAND = 2 -- frames a message stands before it is said

if mem.u32(0x002F74A0) ~= 0x27BDFFD0 or mem.u32(0x002F7C30) ~= 0x0000282D then
    error("this script is for another build of the game", 0)
end

local MARKS = { [0xFD22] = "＊", [0xFD34] = "＊", [0xFD23] = "「", [0xFD35] = "「", [0xFD36] = "「", [0xFF02] = " " }

--- The character `code` draws in the font at `font`, or "" when it draws none.
local function char(font, code)
    if code >= 0xF000 then
        return MARKS[code] or ""
    end
    if code >= mem.u16(font + 4) then
        return "\u{FFFD}"
    end
    local a, b = mem.u8(font + 8 + 2 * code), mem.u8(font + 9 + 2 * code)
    if b == 0 or b == 0x20 then
        return string.char(a)
    end
    return text.sjis(string.char(a, b))
end

--- What `window` shows: the page it is on as text, or nil when it is closed.
local function page_of(window)
    local count = mem.u32(window + COUNT)
    if count == 0 or count > MOST then
        return nil
    end
    local font = mem.u32(window + SMALL_FONT) ~= 0 and SMALL or LARGE
    local page, on, out = mem.u32(window + PAGE), 0, {}
    for i = 0, count - 1 do
        local code = mem.u16(window + GLYPHS + 8 * i)
        if code == 0xFF01 then
            break
        elseif code == 0xFF03 then
            on = on + 1
        elseif on == page then
            out[#out + 1] = code == 0xFF00 and "\n" or char(font, code)
        end
    end
    local rows = {}
    for row in (table.concat(out) .. "\n"):gmatch("(.-)\n") do
        while row:sub(1, 1) == " " or row:sub(1, 3) == "\u{3000}" do
            row = row:sub(row:sub(1, 1) == " " and 2 or 4)
        end
        while row:sub(-1) == " " or row:sub(-3) == "\u{3000}" do
            row = row:sub(1, row:sub(-1) == " " and -2 or -4)
        end
        if row ~= "" then
            rows[#rows + 1] = row
        end
    end
    local shown = table.concat(rows, "\n")
    return shown ~= "" and shown or nil
end

--- A page's speaker, the name before the bracket its first row opens with, and the rest.
local function parts(shown)
    local at = shown:find("「", 1, true)
    if at and at > 1 then
        local name = shown:sub(1, at - 1)
        if name ~= "＊" and not name:find("\n", 1, true) and text.len(name) <= NAMED then
            return name, shown:sub(at)
        end
    end
    return nil, shown
end

local last, stood = {}, {} -- for each window: what it shows, and for how many frames

reader.on_state_loaded(function()
    last, stood = {}, {}
end)

--- Says what the window at `window`, called `n`, shows, once it has stood.
local function look(n, window)
    local shown = window >= 0x00460000 and window < 0x02000000 and page_of(window) or nil
    if shown ~= last[n] then
        last[n], stood[n] = shown, 0
    end
    if not shown then
        return
    end
    stood[n] = stood[n] + 1
    if stood[n] ~= STAND then
        return
    end
    if type(n) == "number" and mem.u32(window + KIND) == LIST then
        reader.emit{ text = shown, channel = "choice", window = n, id = text.hash(shown) }
    else
        local name, words = parts(shown)
        reader.emit{ text = words, speaker = name, channel = "dialogue", window = n, id = text.hash(shown) }
    end
end

reader.on_frame(function()
    for slot = 0, SLOT_COUNT - 1 do
        look(slot, mem.u32(SLOTS + SLOT_SIZE * slot) or 0)
    end
    local fight = mem.u32(FIGHT) or 0
    look("fight", fight)
    look("outcome", fight + WINDOW_SIZE)
    local menu = mem.u32(MENU) or 0
    if menu ~= 0 and mem.u32(menu + KIND) ~= MESSAGE then
        menu = 0
    end
    look("shop", menu)
end)
