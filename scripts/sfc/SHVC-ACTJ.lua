-- reader: title クロノ・トリガー (Chrono Trigger)
-- reader: reads each page of the message window once it has been typed, with who speaks
-- reader: version SHVC-ACTJ
-- reader: build bd8d62db
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The game keeps no line of text in memory: its messages are packed in the cartridge (with a dictionary of
-- common words), and it unpacks a character at a time as it draws. What memory has is the character being
-- drawn: its code (CODE, 16 bits: kana and signs below 0x100, kanji above), and where the next one will go
-- across the window (NEXT_X), which moves on with every character drawn and goes back at a new line. NEXT_X
-- also goes back when a page is cleared, with nothing drawn: a character has been drawn only when the
-- unpacker has moved as well (AT: where in the cartridge it reads the message, and how far into a word of
-- the dictionary it is), and moved on by a code or two, not to another message.
--
-- WINDOW says what the message window is doing: 0 when there is none, 1 to 5 as it opens, 6 while a page is
-- typed, 7 while it waits for a press, 8 to 12 as it clears for the next page, 13 as it closes. So the
-- script gathers the characters drawn while it is 6, and says the page when it is 6 no longer.
--
-- A code is the character's number in the game's font (the table beside this script). Who speaks is in the
-- message itself: a name, then 「.
--
-- Where it is drawn. The window's text is drawn into tiles that the map at VRAM word 0x1C00 lays out in four lines
-- of 16 pixels, one map pixel to a screen pixel across (a character at NEXT_X before it is drawn, as wide as NEXT_X
-- moves; after a line break, where NEXT_X has gone back to the line's start and on past an indent, a cell of CELL
-- before where it stands). The window is at the top of the screen or at the bottom, and the game moves the layer
-- there with HDMA: a table it builds in work RAM (SCROLL, a line count and a pointer an entry) points the window's
-- lines at a pair of scrolls the game keeps at TOP or BOTTOM. The text's scroll in that pair says where the map's
-- first line falls on screen. So while a page stands (WINDOW 7), its characters are boxed from the pair the table
-- points at; with the table pointing at neither, or its two copies not agreeing (the window moving), the layout is
-- closed.
--
-- Not covered: menus, battle messages, names of places and items (drawn another way); a character the
-- table hasn't got comes out as U+FFFD.
--
-- Offset evidence unavailable (2026-12-22 review): whether the boxes sit a part of a cell off their glyphs
-- can't be measured again: only the overlays of one run are left (they show no offset); its snaps' bases are gone.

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
__module["lib.tbl"] = function()
-- A character table in the Thingy form the catalog keeps (docs/format.md): "0100=学" for a code and its
-- character, the code as hex in the order its bytes lie in memory; "/FFFF" for a code that ends a text and
-- "*FFFE" for one that breaks a line; "#" or ";" for a comment.

local tbl = {}

local function bytes(hex)
    return (hex:gsub("%x%x", function(pair)
        return string.char(tonumber(pair, 16))
    end))
end

--- Reads a table's text (the file a script asks reader.data for). Gives { chars = code -> character,
--- ends = code -> true, newlines = code -> true }, each code a string of its bytes.
function tbl.parse(source)
    local out = { chars = {}, ends = {}, newlines = {} }
    for line in source:gmatch("[^\r\n]+") do
        local first = line:sub(1, 1)
        if first == "/" or first == "*" then
            local code = line:match("^.(%x+)")
            if code and #code % 2 == 0 then
                out[first == "/" and "ends" or "newlines"][bytes(code)] = true
            end
        elseif first ~= "#" and first ~= ";" then
            local code, character = line:match("^(%x+)=(.*)$")
            if code and #code % 2 == 0 and character ~= "" then
                out.chars[bytes(code)] = character
            end
        end
    end
    return out
end

--- Text from `bytes`, `unit` bytes a code, with a parsed table: a code the table ends a text with is a blank
--- line, one it breaks a line with a line break, and one it hasn't got is U+FFFD.
function tbl.decode(bytes, parsed, unit)
    local out = {}
    for i = 1, #bytes - unit + 1, unit do
        local code = bytes:sub(i, i + unit - 1)
        if parsed.ends[code] then
            out[#out + 1] = "\n\n"
        elseif parsed.newlines[code] then
            out[#out + 1] = "\n"
        else
            out[#out + 1] = parsed.chars[code] or "\u{FFFD}"
        end
    end
    return table.concat(out)
end

--- A line without the wide spaces at its end, as a game pads a window's rows.
function tbl.trim_end(line)
    while line:sub(-3) == "\u{3000}" do
        line = line:sub(1, -4)
    end
    return line
end

--- A line without the wide spaces at its start and its end, as a game pads a window's rows.
function tbl.trim_wide(line)
    local space = "\u{3000}"
    local first, last = 1, #line
    while line:sub(first, first + 2) == space do
        first = first + 3
    end
    while last - 2 >= first and line:sub(last - 2, last) == space do
        last = last - 3
    end
    return line:sub(first, last)
end

return tbl
end
local tbl = require("lib.tbl")

local AT = 0x7E0230     -- the unpacker: a flag, where it reads (3 bytes), …, a word's place (3) and what is left of it
local NEXT_X = 0x7E0234 -- where the next character will be drawn across the window, in pixels
local CODE = 0x7E0235   -- the code of the character being drawn, 16 bits
local WINDOW = 0x7E0129 -- what the message window is doing
local TYPING = 6
local WAITING = 7
local NAME_MOST = 8     -- characters of a speaker's name
local SCROLL = { 0x7F0FD7, 0x7F128F } -- the HDMA table for the window's scrolls, and the copy the game swaps it with
local TOP, BOTTOM = 0x14F8, 0x1500   -- the pairs of scrolls for a window at the top and at the bottom (bank 0x7F)
local CELL = 12         -- a character's width: the font's cells are all as wide
local LINE = 16         -- a line of the window, in pixels
local INK_TOP, INK_TALL = 4, 12      -- where a character's ink lies in its line
local SPACE_PX = { 256, 224 }

-- The cartridge's own header, where a host gives the cartridge; else a table the game writes into work RAM.
local title, sums = mem.read(0xC0FFC0, 8), mem.read(0xC0FFDC, 4)
local other = mem.read(0x7E27EB, 13) ~= "\x33\x2B\x0C\x32\x14\x21\x48\x25\xF4\x7D\x01\x90\x01"
if title and #title == 8 then
    other = title ~= "CHRONO T" or sums ~= "\x43\x4C\xBC\xB3"
end
if other then
    error("this script is for another build of the game", 0)
end

local source = reader.data("tbl")
if not source then
    error("SHVC-ACTJ.tbl is missing: the game's table of characters", 0)
end
local characters = {}
for code, character in pairs(tbl.parse(source).chars) do
    characters[string.unpack(">I2", code)] = character
end

local last_x          -- NEXT_X a frame ago
local last_at         -- and the unpacker's state
local last_from       -- and where it read the message
local page = {}       -- what has been drawn of the page: characters and line breaks
local boxes = {}      -- and where each was drawn: { x, w, line } (nothing for a line break)
local line = 0        -- the line being drawn
local placed          -- the scroll the layout was placed with, while it stands
local shown           -- the boxes of the page said last, while its window stands

reader.on_state_loaded(function()
    reader.forget()
    last_x, last_at, last_from, page, boxes, line = nil, nil, nil, {}, {}, 0
    placed, shown = nil, nil
end)

local function s16(address)
    local v = mem.u16(address)
    return v and (v >= 0x8000 and v - 0x10000 or v)
end

--- Where the window's text map is on screen: the text's vertical scroll from the pair the HDMA table points the
--- window at, or nil when it points at neither or its two copies don't agree.
local function scroll()
    local found
    for _, table_at in ipairs(SCROLL) do
        local pair
        for k = 0, 7 do
            local count, to = mem.u8(table_at + 3 * k), mem.u16(table_at + 3 * k + 1)
            if not count or count == 0 or not to then
                break
            end
            if to == TOP or to == BOTTOM then
                pair = to
                break
            end
        end
        if not pair or (found and found ~= pair) then
            return nil
        end
        found = pair
    end
    local x, y = s16(0x7F0000 + found + 4), s16(0x7F0000 + found + 6)
    return x and y and { x = -x, y = -y - 2, pair = found }
end

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

local function lay_out()
    local at = scroll()
    if not at or not shown then
        return unplace()
    end
    if placed == at.pair then
        return
    end
    local glyphs, top, bottom = {}, nil, nil
    for _, b in ipairs(shown) do
        if b then
            local y = at.y + LINE * b[3] + INK_TOP
            glyphs[#glyphs + 1] = { at.x + b[1], y, b[2], INK_TALL }
            top, bottom = math.min(top or y, y), math.max(bottom or 0, y + INK_TALL)
        else
            glyphs[#glyphs + 1] = false
        end
    end
    if not top then
        return unplace()
    end
    placed = at.pair
    reader.layout("message", { space = SPACE_PX, glyphs = glyphs, box = { at.x, at.y, 256, 4 * LINE } })
end

local function say(waiting)
    while page[#page] == "\n" or page[#page] == "　" do
        page[#page], boxes[#page] = nil, nil
    end
    while page[1] == "\n" or page[1] == "　" do
        table.remove(page, 1)
        table.remove(boxes, 1)
    end
    local said, where = page, boxes
    page, boxes, line = {}, {}, 0
    if #said == 0 then
        return
    end
    local glyphs = {}
    for i, c in ipairs(said) do
        for _ = 1, utf8.len(c) do
            glyphs[#glyphs + 1] = c ~= "\n" and where[i] or false
        end
    end
    local text_out, speaker = table.concat(said), nil
    local at = text_out:find("「", 1, true)
    local name = at and at > 1 and text_out:sub(1, at - 1)
    if name and utf8.len(name) <= NAME_MOST and not name:find("\n") then
        speaker, text_out = name, text_out:sub(at)
        local n = utf8.len(name)
        table.move(glyphs, n + 1, #glyphs, 1)
        for k = #glyphs - n + 1, #glyphs do
            glyphs[k] = nil
        end
    end
    unplace()
    reader.emit{ text = text_out, speaker = speaker, channel = "dialogue", id = text.hash(text_out),
                 window = "message" }
    shown = waiting and glyphs or nil
    lay_out()
end

reader.on_frame(function()
    local x, code, state, window = mem.u8(NEXT_X), mem.u16(CODE), mem.read(AT, 11), mem.u8(WINDOW)
    if not x or not code or not window or #state < 11 then
        return
    end
    local at = state:sub(1, 4) .. state:sub(8, 11)
    local from = string.unpack("<I3", state, 2)
    local on = last_from and from - last_from
    if window ~= TYPING then
        if #page > 0 then
            say(window == WAITING)
        end
        if window == WAITING then
            lay_out()
        else
            shown = nil
            unplace()
        end
    else
        shown = nil
        unplace()
    end
    if window == TYPING and last_x and x ~= last_x and at ~= last_at and on >= 0 and on <= 3 then
        if x < last_x and #page > 0 then
            page[#page + 1], boxes[#page + 1] = "\n", false
            line = line + 1
        end
        page[#page + 1] = characters[code] or "\u{FFFD}"
        local from_x = x < last_x and x - CELL or last_x
        boxes[#page] = x > from_x and { from_x, x - from_x, line } or false
    end
    last_x, last_at, last_from = x, at, from
end)
