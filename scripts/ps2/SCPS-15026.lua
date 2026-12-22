-- reader: title ぼくのなつやすみ2 海の冒険篇 (Boku no Natsuyasumi 2: Umi no Bouken-hen)
-- reader: reads the text panel's page; the speaker's name is part of the text
-- reader: version SCPS-15026
-- reader: build SCPS-15026-2e9e5315
-- reader: no hooks
-- reader: no layout where the panel's characters are drawn isn't looked into

-- How the game keeps its text (seen in harness memory over the harbour and the room at the start of a new game).
--
-- The scene's script is in memory as 16-bit codes numbering the glyphs of the game's own font (the table beside
-- this script): 0x8001 a new line, 0x8002 the end of a page (one more word follows it, a time, not text), 0x8000
-- the end of a message. A message starts with the speaker's name. MESSAGE points at the message up in the text
-- panel (at the right of the screen, written downwards) and ON is how many codes into it the page shown starts:
-- 0 for its first page, the code after an 0x8002 for a later one. STATE is 3 while a page is up and waits (9
-- between messages, 5 and then 0 as one ends), and ALPHA is the panel's opacity, 0x80 when it is whole: the panel
-- fades in empty, MESSAGE is set two frames after it is whole, and the picture shows the page a frame or two
-- later; a page turn shows two or three frames after ON changes. So a page is said once it has stood STILL frames.
-- The pointer stays after the panel has gone, so STATE and ALPHA say whether anything is up.
--
-- Rows after the first, and a later page's first row, start with a wide space, dropped here. Talk while walking
-- around, choices and menus weren't seen: the start of a new game was played as far as the room, where the boy
-- turned but could not be walked anywhere.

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

local MESSAGE, ON = 0x0027BBC0, 0x0027BBC8 -- words: the message up, and the code its page shown starts at
local STATE, UP = 0x0027DA90, 3 -- word: 3 while a page is up
local ALPHA, WHOLE = 0x002615D4, 0x80 -- word: the panel's opacity
local STILL = 3 -- frames a page stands before the picture shows it
local LONGEST = 512
local END_OF_TEXT, END_OF_PAGE, NEW_LINE = "\x00\x80", "\x02\x80", "\x01\x80"
local RAM_END = 0x02000000
local WIDE_SPACE = "\u{3000}"

-- Words of the game's program (its first instructions, and one further in).
if mem.u32(0x00100008) ~= 0x3C02002A or mem.u32(0x0010000C) ~= 0x3C030042 or mem.u32(0x00200000) ~= 0x24020001 then
    error("this script is for another build of the game", 0)
end

local source = reader.data("tbl")
if not source then
    error(reader.game_id .. ".tbl is missing: the game's character table", 0)
end
local glyphs = tbl.parse(source)

--- The codes from the start of `bytes` to the page's end (an 0x8002 or 0x8000), or nil where none is found.
local function page_of(bytes)
    for i = 1, #bytes - 1, 2 do
        local code = bytes:sub(i, i + 1)
        if code == END_OF_TEXT or code == END_OF_PAGE then
            return bytes:sub(1, i - 1)
        end
    end
    return nil
end

--- A page's codes as text: a line a row, each without the wide space it starts with, no empty rows at the end.
local function text_of(page)
    local lines, line = {}, {}
    for i = 1, #page - 1, 2 do
        local code = page:sub(i, i + 1)
        if code == NEW_LINE then
            lines[#lines + 1] = table.concat(line)
            line = {}
        elseif code:byte(2) < 0x80 then
            line[#line + 1] = tbl.decode(code, glyphs, 2)
        end
    end
    lines[#lines + 1] = table.concat(line)
    for n, row in ipairs(lines) do
        if row:sub(1, #WIDE_SPACE) == WIDE_SPACE then
            lines[n] = row:sub(#WIDE_SPACE + 1)
        end
    end
    while #lines > 0 and lines[#lines] == "" do
        lines[#lines] = nil
    end
    return table.concat(lines, "\n")
end

local seen, stood = nil, 0 -- the page up, and the frames it has stood

reader.on_state_loaded(function()
    reader.forget()
    seen, stood = nil, 0
end)

reader.on_frame(function()
    local at, on = mem.u32(MESSAGE), mem.u32(ON)
    if mem.u32(STATE) ~= UP or mem.u32(ALPHA) ~= WHOLE or not at or at == 0 or at >= RAM_END
            or not on or on >= LONGEST then
        seen, stood = nil, 0
        reader.forget("page")
        return
    end
    local page = page_of(mem.read(at + 2 * on, LONGEST))
    if not page or page == "" then
        return
    end
    local key = at .. ":" .. on .. ":" .. page
    stood = key == seen and stood + 1 or 0
    seen = key
    if stood < STILL then
        return
    end
    local shown = text_of(page)
    if shown ~= "" and reader.changed("page", key) then
        reader.emit{ text = shown, id = text.hash(page), window = "panel" }
    end
end)
