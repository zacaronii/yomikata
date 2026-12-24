-- reader: title ファイナルファンタジーVII インターナショナル (Final Fantasy VII International)
-- reader: reads the text a field window shows, as it opens
-- reader: version SLPS-01057 (disc 1; discs 2 and 3, SLPS-01058 and SLPS-01059, run the same program)
-- reader: build 7b2043c1427820810f4993ea2d258cef2f1eb235
-- reader: no hooks
-- reader: no layout where a window is drawn isn't looked into

-- How the game keeps what it shows.
--
-- A field's strings are loaded with the field (its script section at 0x80115000, the strings after a count and
-- an offset for each), each ending with 0xFF. When a window opens, its string is copied whole to one place
-- (WINDOW), and stays there after the window closes. So a window's text is read from there once it has stood a
-- few frames and differs from the last one said, while a byte (OPEN) says a window is open. A fight overwrites
-- that place with its own data, and leaves OPEN at zero (as every closed moment does, in the 47 snaps looked at).
--
-- A character is one byte (0x00 to 0xE6), or two when the first is 0xFA to 0xFE (the kanji, by pages). Which
-- character a code is, is the table's to say (SLPS-01057.tbl): the game has its own font and order.
-- Other bytes:
--   0xE7        a new row
--   0xFF        the string's end
--   0xFE xx     with xx 0xD2 or more, a command (names and values put in, colours, waits): left out here
--   0xE8-0xF9   other commands: left out here
--
-- Not covered: names and values the game puts in (left out); more than one window at a time; menus, fights; the
-- movies. OPEN is one of three bytes that agreed on one window's opening and closing and on a fight; more windows
-- may single out another.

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
local WINDOW = 0x800D6DA8 -- where an opening window's string is copied
local OPEN = 0x80071C94 -- byte: not zero while a window is open
local MOST = 512 -- bytes of a string
local STILL = 2 -- frames a string stands before it is said
local ROW, STOP = 0xE7, 0xFF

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

--- The string at WINDOW up to its end, or nil when there is none.
local function current()
    local raw = mem.read(WINDOW, MOST)
    local stop = raw and raw:find("\xFF", 1, true)
    if not stop or stop == 1 then
        return nil
    end
    return raw:sub(1, stop - 1)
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

local seen, since, said = nil, 0, nil

reader.on_state_loaded(function()
    reader.forget()
    seen, since, said = nil, 0, nil
end)

reader.on_frame(function()
    if (mem.u8(OPEN) or 0) == 0 then
        seen, since, said = nil, 0, nil -- closed: the next window is said, even with the same string
        return
    end
    local bytes = current()
    if bytes ~= seen then
        seen, since = bytes, 0
        return
    end
    since = since + 1
    if not bytes or since < STILL or bytes == said then
        return
    end
    said = bytes
    local shown = decode(bytes)
    if shown ~= "" then
        reader.emit{ text = shown, channel = "dialogue", id = text.hash(bytes) }
    end
end)
