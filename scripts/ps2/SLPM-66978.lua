-- reader: title ペルソナ4 (Persona 4)
-- reader: reads the message window's page and its speaker, and a choice's answers
-- reader: version SLPM-66978
-- reader: build SLPM-66978-4e63e63c
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps what it shows. As in Shin Megami Tensei III (games/ps2/SLPM-65242.lua), whose engine this is
-- not but whose messages these are: an event's messages come as an MSG1 section (inside the event's .PM1 file on
-- the disc), loaded whole: a table of messages, each a dialogue (a name, a count of pages, a speaker's number, a
-- pointer to each page) or a choice (a count of answers, a pointer to each), with the pointers made absolute.
--
-- The message window is a fixed object at WINDOW, found in snaps of the opening (the difficulty's question and
-- its pages): +4 the section it reads from, +0x1C the message it shows, +0x2C the page shown (a halfword) and
-- +0x2E the message's count of pages. Past the last page (the page number equal to the count) the window is
-- waiting on the choice that follows the message in the section's table, and +0x24 then reads 0x1FF (0x101
-- while a page is up). +0x34 is 2 once the window is up with its page and 0 while it comes in (after a cut in a
-- scene the page's number is set well before the window shows): a page is taken only while it is 2.
--
-- Text is the game's own code: two bytes a character, the glyph's number in its font (games/ps2/SLPM-66978.tbl),
-- 0x0A a new row, and a byte 0xF0-0xFF a function with (low four bits) * 2 - 1 bytes after it, left out. A page
-- types in over a few dozen frames: it is said once it has stood STAND frames.
--
-- Not covered: the player's name where a function puts it in (not yet seen); the backlog, the menus, the
-- calendar's and the field's other windows.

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

local WINDOW = 0x00F9E2A0 -- the message window
local MOST = 600 -- bytes of a page
local STAND = 20 -- frames a page stands before it is said
local codes = tbl.parse(reader.data("tbl") or "")

if mem.u32(0x00110000) ~= 0x3C04005F or mem.u32(0x00120000) ~= 0x8E02000C then
    error("this script is for another build of the game", 0)
end

--- Bytes of the game's code as text: characters by the table, rows by 0x0A, functions left out.
local function decode(bytes)
    local out, i = {}, 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c >= 0xF0 then
            i = i + 1 + math.max(0, 2 * (c & 0x0F) - 1)
        elseif c >= 0x80 and i < #bytes then
            out[#out + 1] = codes.chars[bytes:sub(i, i + 1)] or "\u{FFFD}"
            i = i + 2
        elseif c == 0x0A then
            out[#out + 1] = "\n"
            i = i + 1
        elseif c == 0 then
            break
        else
            i = i + 1
        end
    end
    return (table.concat(out):gsub("^\n+", ""):gsub("\n+$", ""))
end

--- Whether `section` is a loaded MSG1 section.
local function is_section(section)
    return section >= 0x00100000 and section < 0x02000000 and mem.u32(section + 8) == 0x3147534D
end

--- The message `message`'s place in `section`'s table (counted from 0) and the table's count, or nil.
local function place(section, message)
    local count = mem.u32(section + 0x18)
    if not count or count == 0 or count > 2000 then
        return nil
    end
    for k = 0, count - 1 do
        if mem.u32(section + 0x24 + 8 * k) == message then
            return k, count
        end
    end
    return nil
end

--- The speaker numbered `n` in the section's table of names, or nil.
local function speaker(section, count, n)
    if n == 0xFFFF then
        return nil
    end
    local names = section + 0x20 + 8 * count
    local table_at, many = mem.u32(names), mem.u32(names + 4)
    if not table_at or not many or n >= many or many > 500 then
        return nil
    end
    local at = table_at >= 0x00100000 and table_at or section + 0x20 + table_at
    local name_at = mem.u32(at + 4 * n)
    if not name_at then
        return nil
    end
    name_at = name_at >= 0x00100000 and name_at or section + 0x20 + name_at
    local name = decode(mem.read(name_at, 64) or "")
    return name ~= "" and name or nil
end

--- What the window shows, as (key, kind, ...): "page", text, speaker; or "choice", the answers; or nil.
local function shown()
    local section, message = mem.u32(WINDOW + 4), mem.u32(WINDOW + 0x1C)
    if not section or not is_section(section) or not message or message == 0 then
        return nil
    end
    local k, count = place(section, message)
    if not k or mem.u32(section + 0x20 + 8 * k) ~= 0 then
        return nil
    end
    local pages, page = mem.u16(message + 24), mem.u16(WINDOW + 0x2C)
    if pages == 0 or pages > 64 then
        return nil
    end
    if page < pages then
        if mem.u32(WINDOW + 0x34) ~= 2 then
            return nil -- the window is still coming in
        end
        local from = mem.u32(message + 28 + 4 * page)
        local to = page + 1 < pages and mem.u32(message + 28 + 4 * (page + 1)) or from + MOST
        local bytes = mem.read(from, math.min(MOST, math.max(0, to - from))) or ""
        return string.format("%x:%d", message, page), "page", decode(bytes), speaker(section, count, mem.u16(message + 26))
    end
    -- Past the last page: the choice after the message in the table, while the window waits on one.
    if mem.u32(WINDOW + 0x24) ~= 0x1FF or k + 1 >= count or mem.u32(section + 0x20 + 8 * (k + 1)) ~= 1 then
        return nil
    end
    local choice = mem.u32(section + 0x24 + 8 * (k + 1))
    local answers = mem.u16(choice + 26)
    if answers == 0 or answers > 16 then
        return nil
    end
    local rows = {}
    for a = 0, answers - 1 do
        local from = mem.u32(choice + 32 + 4 * a)
        local to = a + 1 < answers and mem.u32(choice + 32 + 4 * (a + 1)) or from + 128
        rows[#rows + 1] = decode(mem.read(from, math.min(128, math.max(0, to - from))) or "")
    end
    return string.format("%x:choice", choice), "choice", table.concat(rows, "\n")
end

local last -- what was said last
local waiting, stood -- what was seen last, and for how many frames

reader.on_state_loaded(function()
    last, waiting, stood = nil, nil, 0
end)

reader.on_frame(function()
    local key, kind, said, who = shown()
    if not key or key == last then
        return
    end
    -- A page's number turns at the press and its text types in over the next frames: it is said once the same
    -- page has stood STAND frames.
    if key ~= waiting then
        waiting, stood = key, 0
    end
    stood = stood + 1
    if stood < STAND then
        return
    end
    last = key
    if said ~= "" then
        if kind == "choice" then
            reader.emit({ text = said, channel = "choice" })
        else
            reader.emit({ text = said, speaker = who })
        end
    end
end)
