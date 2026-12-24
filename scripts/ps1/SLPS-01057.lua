-- reader: title ファイナルファンタジーVII インターナショナル (Final Fantasy VII International)
-- reader: reads the text a field window shows, as it opens
-- reader: version SLPS-01057 (disc 1; discs 2 and 3, SLPS-01058 and SLPS-01059, run the same program)
-- reader: build 7b2043c1427820810f4993ea2d258cef2f1eb235
-- reader: no hooks
-- reader: no layout where a window is drawn isn't looked into

-- How the game keeps what it shows.
--
-- A field's strings are loaded with the field: its script section at 0x80115000 holds at +4 where they start (from
-- the section), and there a count, an offset for each (from there) and the strings, each ending with 0xFF. A string
-- is one or more pages, cut at 0xE8.
--
-- Each of the four windows has its own place (WINDOWS, 0x100 apart). As a window opens on a page, it clears its
-- place (0xFF first) and types the page into it a character at a time, a name code typed as the name it stands for;
-- the place keeps the page after the window closes, until it is used again. So a page is said when a place that was
-- cleared holds, standing a few frames, one of the field's own pages with its names put in; then not again until
-- that place is cleared. A part typed, what a fight leaves there (its own data), and a page left in a place since an
-- earlier window aren't the field's page newly typed, so aren't said. A byte (OPEN) is not zero while a window is
-- open (one of three bytes that agreed on that in the first 47 snaps looked at); nothing is said while it is zero.
--
-- A character is one byte (0x00 to 0xE6), or two when the first is 0xFA to 0xFE (the kanji, by pages). Which
-- character a code is, is the table's to say (SLPS-01057.tbl): the game has its own font and order.
-- Other bytes:
--   0xE7        a new row
--   0xE8        a new page
--   0xEA-0xF2   the name of one of the nine characters, from the save (NAMES, 0x84 apart, 12 bytes, 0xFF after)
--   0xFF        the string's end
--   0xFE xx     with xx 0xD2 or more, a command (values put in, colours, waits): a page with one isn't said
--   0xE9, 0xF3-0xF9  other commands: a page with one isn't said
--
-- Not covered: a page with values the game puts in, or another command but a name (not said); a window already
-- open when the script starts or a state is loaded (not said); menus, fights; the movies.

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
local WINDOWS = { 0x800D6AA8, 0x800D6BA8, 0x800D6CA8, 0x800D6DA8 } -- each window's place
local PLACE = 0x100 -- bytes of a place
local OPEN = 0x80071C94 -- byte: not zero while a window is open
local SECTION = 0x80115000 -- the field's script section
local NAMES = 0x8009BD98 -- the first character's name in the save
local STILL = 2 -- frames a page stands before it is said
local ROW, PAGE, STOP = 0xE7, 0xE8, 0xFF

-- Two words of the program's code, as the disc has it: the build's mark.
if mem.u32(0x80011000) ~= 0x30253D6D or mem.u32(0x80030000) ~= 0x26109620 then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("SLPS-01057.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- What a place holds up to its end: "" when it was cleared, nil when no end is in it.
local function held(place)
    local raw = mem.read(place, PLACE)
    local stop = raw and raw:find("\xFF", 1, true)
    if not stop then
        return nil
    end
    return raw:sub(1, stop - 1)
end

--- The names the save holds now, by their codes.
local function names()
    local out = {}
    for i = 0, 8 do
        local raw = mem.read(NAMES + i * 0x84, 12) or ""
        local stop = raw:find("\xFF", 1, true)
        out[0xEA + i] = stop and raw:sub(1, stop - 1) or raw
    end
    return out
end

--- Whether bytes are one of the field's own pages, its names put in.
local function fields_page(bytes)
    local start = mem.u16(SECTION + 4)
    local count = start and mem.u16(SECTION + start)
    if not count or count == 0 or count > 1024 then
        return false
    end
    local put = names()
    for n = 0, count - 1 do
        local at = SECTION + start + mem.u16(SECTION + start + 2 + n * 2)
        local raw = mem.read(at, 1024) or ""
        local page, i = {}, 1
        while i <= #raw do
            local b = raw:byte(i)
            if b == STOP or b == PAGE then
                if table.concat(page) == bytes then
                    return true
                end
                if b == STOP then
                    break
                end
                page, i = {}, i + 1
            elseif b >= 0xFA and b <= 0xFE then
                page[#page + 1] = raw:sub(i, i + 1)
                i = i + 2
            else
                page[#page + 1] = put[b] or raw:sub(i, i)
                i = i + 1
            end
        end
    end
    return false
end

--- Text by the table: rows broken, commands left out, a code it hasn't got as U+FFFD.
local function decode(bytes)
    local out, i = {}, 1
    while i <= #bytes do
        local b = bytes:byte(i)
        if b == ROW then
            out[#out + 1] = "\n"
            i = i + 1
        elseif b >= 0xFA and b <= 0xFE then
            local second = bytes:byte(i + 1)
            if not second then
                break
            end
            if b ~= 0xFE or second < 0xD2 then
                out[#out + 1] = characters[bytes:sub(i, i + 1)] or "\u{FFFD}"
            end
            i = i + 2
        elseif b >= 0xE8 then
            i = i + 1
        else
            out[#out + 1] = characters[bytes:sub(i, i)] or "\u{FFFD}"
            i = i + 1
        end
    end
    return table.concat(out)
end

local places = {} -- for each window: what its place held, how long, whether it was cleared since a page was said

local function forget_all()
    for k = 1, #WINDOWS do
        places[k] = { seen = nil, since = 0, cleared = false, tried = nil }
    end
end
forget_all()

reader.on_state_loaded(function()
    reader.forget()
    forget_all()
end)

reader.on_frame(function()
    local open = (mem.u8(OPEN) or 0) ~= 0
    for k, place in ipairs(WINDOWS) do
        local p = places[k]
        local bytes = held(place)
        if bytes == "" then
            p.cleared = true
        end
        if bytes ~= p.seen then
            p.seen, p.since = bytes, 0
        else
            p.since = p.since + 1
            if open and p.cleared and bytes and bytes ~= "" and p.since >= STILL and bytes ~= p.tried then
                p.tried = bytes
                if fields_page(bytes) then
                    p.cleared, p.tried = false, nil
                    local shown = decode(bytes)
                    if shown ~= "" then
                        reader.emit{ text = shown, channel = "dialogue", id = text.hash(bytes) }
                    end
                end
            end
        end
    end
end)
