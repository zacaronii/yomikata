-- reader: title どうぶつの森e+ (Doubutsu no Mori e+)
-- reader: reads a speech bubble's page once the game has typed it whole
-- reader: version GAEJ01
-- reader: build GAEJ01-01
-- reader: no hooks
-- reader: no layout the bubble's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The game's code is a module loaded after the program starts (foresta.rel), and its variables come with it, at
-- the same places on each start of this build. A message is copied whole from the disc's file of messages
-- (forest_msg.arc, msg.bin) into mMsg_data (DATA): a word 1 while it holds one, the message's number and its
-- length in bytes, then its text 0x20 bytes on. The talk's state is mMsg_window (WINDOW), whose word at +0x0C
-- points at DATA, and whose halfwords at +0xAF2 and +0xAC2 are where the page on screen begins and the last
-- character typed so far, counted from the text. Found in snaps of the opening's pages, typed and typing.
--
-- A character is a byte: the table beside this script says which (the game's own codes). Other bytes:
--   0xCD        a new row
--   0x7F 0x50 r g b n  where the game has put a name in (the player's): the colour of the n characters after
--               it, which are the name; the six bytes are left out and the name kept
--   0x80 n ...  a tag of n bytes in all, which draws nothing, but for one: 0x80 n 0xFF 0x00 0x02 k and n - 6
--               characters puts those characters (a reading) where the k bytes after the tag are (a word
--               the game writes in kanji where it shows them; the opening shows the reading), so the reading
--               is kept and the k bytes are left out.
-- A tag's third byte is its kind: 5 waits for the button, 2 puts a choice up, 1 is a pause and the like inside a
-- page. A page is whole when the typing has reached its end: no character is left before a tag of kind 5 or 2,
-- or before the message's end (a last page is followed by a row and a tag of kind 1). It is said once it has stood so STAND frames, and not again while the
-- same page of the same message stays (a pause inside a page doesn't end it).
--
-- Not covered: who speaks (the name on the bubble's tab), names put in another way than the player's seen here, a
-- choice's answers, the keyboard, letters and signs.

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
local WINDOW, DATA, TEXT = 0x812C3998, 0x812C4500, 0x20
local FIRST, LAST = 0xAF2, 0xAC2 -- halfwords in WINDOW: the page's first byte and the last character typed
local HELD, NUMBER, LENGTH = 0x00, 0x04, 0x08 -- words in DATA: 1 while a message is in it; its number; its bytes
local ROW, TAG = 0xCD, 0x80
local ENDS_PAGE, CHOICE = 0x05, 0x02 -- kinds of tag that a page ends at
local NAME, NAME_COLOUR = 0x7F, 0x50 -- 0x7F 0x50, a colour (three bytes) and a count: a name put in follows
local MOST = 0x740 -- the bytes of DATA
local STAND = 20

-- The build: the disc's id and version, which the console puts at the start of main memory.
if mem.read(0x80000000, 6) ~= "GAEJ01" or mem.u8(0x80000007) ~= 0x01 then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("GAEJ01.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- A page's bytes as text: its rows, without the blanks they end with.
local function decode(bytes)
    local rows, row, i = {}, {}, 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c == TAG then
            local n = bytes:byte(i + 1) or 2
            if n < 2 then
                n = 2
            end
            if bytes:byte(i + 2) == 0xFF and bytes:byte(i + 3) == 0x00 and bytes:byte(i + 4) == 0x02 and n > 6 then
                for k = i + 6, i + n - 1 do
                    row[#row + 1] = characters[string.char(bytes:byte(k))] or "\u{FFFD}"
                end
                i = i + n + (bytes:byte(i + 5) or 0)
            else
                i = i + n
            end
        elseif c == ROW then
            rows[#rows + 1] = table.concat(row)
            row, i = {}, i + 1
        elseif c == NAME and bytes:byte(i + 1) == NAME_COLOUR then
            i = i + 6 -- the colour a name put in is drawn in, before the name's characters
        else
            row[#row + 1] = characters[string.char(c)] or "\u{FFFD}"
            i = i + 1
        end
    end
    rows[#rows + 1] = table.concat(row)
    for k, r in ipairs(rows) do
        while r:sub(-3) == "\u{3000}" do
            r = r:sub(1, -4)
        end
        rows[k] = r
    end
    while #rows > 0 and rows[#rows] == "" do
        rows[#rows] = nil
    end
    while #rows > 0 and rows[1] == "" do
        table.remove(rows, 1)
    end
    return table.concat(rows, "\n")
end

--- The page on screen as (its bytes, a key of the message and the page) once it is typed whole, or nil.
local function page()
    if mem.u32be(WINDOW + 0x0C) ~= DATA or mem.u32be(DATA + HELD) ~= 1 then
        return nil
    end
    local length = mem.u32be(DATA + LENGTH)
    local first, last = mem.u16be(WINDOW + FIRST), mem.u16be(WINDOW + LAST)
    if not length or not first or not last or last < first or last >= length or TEXT + length > MOST then
        return nil
    end
    -- What follows the last character typed: rows and tags up to a page's end, or up to the message's.
    local rest = mem.read(DATA + TEXT + last + 1, length - last - 1) or ""
    local j = 1
    while j <= #rest do
        local c = rest:byte(j)
        if c == ROW then
            j = j + 1
        elseif c == TAG then
            local kind = rest:byte(j + 2)
            if kind == ENDS_PAGE or kind == CHOICE then
                break
            end
            j = j + math.max(rest:byte(j + 1) or 2, 2)
        else
            return nil -- a character still to type: still typing, or a pause inside the page
        end
    end
    local bytes = mem.read(DATA + TEXT + first, last - first + 1)
    return bytes, string.format("%d:%d:%d", mem.u32be(DATA + NUMBER) or 0, first, last)
end

local last_said, waiting, stood = nil, nil, 0 -- keys: the page said last, the page standing

reader.on_state_loaded(function()
    last_said, waiting, stood = nil, nil, 0
end)

reader.on_frame(function()
    local bytes, key = page()
    if not bytes or key == last_said then
        waiting, stood = nil, 0
        return
    end
    if key ~= waiting then
        waiting, stood = key, 0
    end
    stood = stood + 1
    if stood >= STAND then
        last_said = key
        local text = decode(bytes)
        if text ~= "" then
            reader.emit({ text = text })
        end
    end
end)
