-- reader: title ぼくのなつやすみ (Boku no Natsuyasumi)
-- reader: reads the text panel's page; the speaker's name is part of the text
-- reader: version SCPS-10088
-- reader: build 959ddf98806648a689eeafaaabbff2a4ec0bfbbb
-- reader: no hooks

-- How the game keeps its text.
--
-- PAGE points at the page shown in the text panel (at the right of the screen, written downwards), inside
-- the scene's script, and is 0 while no text is up. The text is 16-bit codes numbering the glyphs of the
-- game's own font (the table beside this script). 0x8001 is a new line; a page runs to 0x8000, which ends the
-- text, or to 0x8002, which ends the page. Rows after the first start with a wide space, dropped here.
--
-- Where it shows. The page is drawn from a record of the game's beside PAGE: where its first character goes
-- (FIRST_X and FIRST_Y, halfwords, in the picture's dots) and how it is written (FLAGS: 0x10 set, downwards). The
-- game's own routine walks the page the same way each frame: a character is a 12 by 12 cell drawn three times,
-- at its place and one dot right and one dot down (a shadow), so it covers 13 by 13. Written downwards, the next
-- character is 13 below and a new line starts at FIRST_Y 14 dots left; written across, the next is 14 right and
-- a new line starts at FIRST_X 13 below. So a character's box is the pen's cell, 14 wide and 13 high. Other codes
-- of 0x8000 and up are passed over and draw nothing. The routine draws the whole page at once and then sets END
-- just past the page's end code (and past the word after an 0x8002); a page is laid out once END is there and
-- has stayed STILL frames, when the picture shows it (seen frame by frame: a new message's panel fades in, a next
-- page shows the last one's text, until then). The picture is 320 by 240 (the panel's coordinates are the
-- screen's); another size gets no layout.
--
-- Talk while walking around, choices and menus weren't checked. Menus, lists and the few Shift-JIS system
-- messages aren't read. Six glyphs aren't in the table and read as U+FFFD.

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

local PAGE = 0x800359EC -- word: the page shown, or 0
local FLAGS, FIRST_X, FIRST_Y = 0x800359E4, 0x800359E8, 0x800359EA -- how and where the page is drawn
local DOWNWARDS = 0x10
local END = 0x800359F0 -- word: where the routine stopped walking the page, just past its end
local STILL = 4 -- frames from the routine walking a page to the picture showing it
local DOWN, ACROSS = 13, 14 -- the pen's steps: a character's cell is ACROSS wide and DOWN high
local WIDTH, HEIGHT = 320, 240
local LONGEST = 512
local END_OF_TEXT, END_OF_PAGE, NEW_LINE = "\x00\x80", "\x02\x80", "\x01\x80"
local RAM, RAM_END = 0x80000000, 0x80200000
local WIDE_SPACE = "\u{3000}"

-- Three calls in the game's code.
if mem.u32(0x8001E6B8) ~= 0x0C014DA1 or mem.u32(0x8003AF74) ~= 0x0C005779 or mem.u32(0x8004E718) ~= 0x0C0138C7 then
    error("this script is for another build of the game", 0)
end

local source = reader.data("tbl")
if not source then
    error(reader.game_id .. ".tbl is missing: the game's character table", 0)
end
local glyphs = tbl.parse(source)

--- The codes from the pointer to the page's end, and the code that ends it (nil where none is found).
local function page_of(bytes)
    for i = 1, #bytes - 1, 2 do
        local code = bytes:sub(i, i + 1)
        if code == END_OF_TEXT or code == END_OF_PAGE then
            return bytes:sub(1, i - 1), code
        end
    end
    return bytes:sub(1, #bytes - #bytes % 2), nil
end

local placed = nil -- the page laid out, as a key
local walked, stood = nil, 0 -- the page the routine has walked, and the frames since

local function unplace()
    if placed then
        reader.layout("panel", nil)
    end
    placed = nil
end

reader.on_state_loaded(function()
    reader.forget()
    placed, walked, stood = nil, nil, 0
end)

--- The page's lines, each a list of { text, box } for its codes, a box where the game draws the code, as its
--- routine walks the page from (x, y).
local function lines_of(page, x, y, downwards)
    local lines, line = {}, {}
    local pen_x, pen_y = x, y
    for i = 1, #page - 1, 2 do
        local code = page:sub(i, i + 1)
        if code == NEW_LINE then
            lines[#lines + 1] = line
            line = {}
            if downwards then
                pen_x, pen_y = pen_x - ACROSS, y
            else
                pen_x, pen_y = x, pen_y + DOWN
            end
        else
            local drawn = code:byte(2) < 0x80
            local box = drawn and { pen_x, pen_y, ACROSS, DOWN } or false
            line[#line + 1] = { text = tbl.decode(code, glyphs, 2), box = box }
            if drawn then
                if downwards then
                    pen_y = pen_y + DOWN
                else
                    pen_x = pen_x + ACROSS
                end
            end
        end
    end
    lines[#lines + 1] = line
    return lines
end

reader.on_frame(function()
    local at = mem.u32(PAGE)
    if not at or at < RAM or at >= RAM_END then
        reader.forget("page")
        unplace()
        return
    end
    local page, ending = page_of(mem.read(at, LONGEST))
    if page == "" then
        unplace()
        return
    end
    local x, y, flags = mem.s16(FIRST_X), mem.s16(FIRST_Y), mem.u32(FLAGS)
    local lines = lines_of(page, x or 0, y or 0, flags and flags & DOWNWARDS ~= 0)
    -- The text: each line without the wide space it starts with, and no empty lines at the end.
    while #lines > 0 and #lines[#lines] == 0 do
        lines[#lines] = nil
    end
    local texts, boxes = {}, {}
    for n, line in ipairs(lines) do
        local first = (#line > 0 and line[1].text == WIDE_SPACE) and 2 or 1
        local parts = {}
        for k = first, #line do
            parts[#parts + 1] = line[k].text
            for _ in utf8.codes(line[k].text) do
                boxes[#boxes + 1] = line[k].box
            end
        end
        texts[#texts + 1] = table.concat(parts)
        if n < #lines then
            boxes[#boxes + 1] = false
        end
    end
    local shown = table.concat(texts, "\n")
    if shown == "" then
        unplace()
        return
    end
    if reader.changed("page", at .. ":" .. page) then
        reader.emit{ text = shown, id = text.hash(page), window = "panel" }
    end
    local width, height = reader.picture()
    if width ~= WIDTH or height ~= HEIGHT or not x or not y or not flags then
        unplace()
        return
    end
    local key = table.concat({ at, page, x, y, flags & DOWNWARDS }, ":")
    if key == placed then
        return
    end
    unplace()
    -- Drawn: the routine has walked the page (END is just past its end code, and the word after an 0x8002), and
    -- the picture shows it STILL frames later.
    local past = ending and at + #page + (ending == END_OF_PAGE and 4 or 2)
    if not past or mem.u32(END) ~= past then
        walked, stood = nil, 0
        return
    end
    stood = walked == key and stood + 1 or 0
    walked = key
    if stood < STILL then
        return
    end
    local x0, y0, x1, y1
    for _, b in ipairs(boxes) do
        if b then
            x0, y0 = math.min(x0 or b[1], b[1]), math.min(y0 or b[2], b[2])
            x1, y1 = math.max(x1 or b[1] + b[3], b[1] + b[3]), math.max(y1 or b[2] + b[4], b[2] + b[4])
        end
    end
    if not x0 or x0 < 0 or y0 < 0 or x1 > width or y1 > height then
        return
    end
    reader.layout("panel", { space = { width, height }, box = { x0, y0, x1 - x0, y1 - y0 }, glyphs = boxes })
    placed = key
end)
