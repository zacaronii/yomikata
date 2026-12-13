-- reader: title DIGITAL DEVIL SAGA アバタール・チューナー (Digital Devil Saga: Avatar Tuner)
-- reader: reads the message windows' pages with who speaks, and a choice's answers
-- reader: version SLPM-65597
-- reader: build SLPM-65597-44865ce1
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps its windows, messages and text is in lib/dds3msg.lua; this is where its list of windows is (the
-- first record's window), read off the program: the code that walks the list in Nocturne is here too, in one place.
-- Not covered: what the game draws outside message windows (menus, battles, the pictures of the opening).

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
__module["lib.dds3msg"] = function()
-- The message windows of Atlus's Digital Devil Saga games (PlayStation 2): the engine of Shin Megami Tensei III:
-- Nocturne (games/ps2/SLPM-65242.lua, docs/engines/atlus-p3p4.md), in the form both games share. Everything below was
-- read off the two boot programs, whose code for it is Nocturne's nearly word for word.
--
-- An event's or a field's script is loaded whole with its messages, an MSG1 section: "MSG1" at +8, the count of
-- messages at +0x18, from +0x20 a pair for each, its kind (0 a dialogue, 1 a choice) and its record; after them the
-- speakers' names (an address, a count). A dialogue's record is a name (24 bytes), the count of its pages, the
-- speaker's number (0xFFFF none) and the pages' addresses from +28; a choice's the count of its answers at +26 and
-- their addresses from +32. Addresses are absolute once loaded.
--
-- The game keeps its windows in a list of 64 records 0x14 bytes apart, a record's window at +0xC. A window holds its
-- section at +4, 0x00FFFFF0 at +0xC, the message it shows at +0x2C, the page at +0x3C (a halfword; their count after
-- it), the message 0 again once the window has closed. The low byte of +0 is 4 while it is up with a page that waits
-- for the button, 2 and 3 while that comes in; a page with a time of its own (a film's subtitle: it ends with the
-- function 0xF2 0x14 or 0xF2 0x15) stays at 3 for as long as it shows. While a choice waits the byte is 0x24, the page
-- past the last one, the cursor at +0x54 and the count of answers at +0x56 (halfwords); the choice is the record after
-- the message's in the section. The answers are said with the last page, which stays up over them.
-- A film asks with no page up: no message, 0x20 in the byte, and nothing that names the choice. Its answers are read as
-- drawn: +0x48 is the last one's row, a row's glyphs a chain from +0x1C, the row before it at +0x24; a glyph has its two
-- bytes in the low half of its first word (the first byte the higher) and the next glyph at +0x28.
--
-- Text: two bytes a character, (first - 0x80) * 128 + (second - 0x80) the glyph's number in font0.fnt; 0x0A a new
-- row; a byte 0xF1, 0xF2 or 0xF4 a function of 2, 4 or 6 bytes in all (the voice to play is 0xF4 0x13), left out.

local tbl = require("lib.tbl")

local dds3msg = {}

local NODES, MOST = 64, 600 -- records; bytes of a page
local STAND, TIMED = 20, 5 -- frames a page stands before it is said; a subtitle, which may be up for a moment only
local ARGUMENTS = { [0xF1] = 1, [0xF2] = 3, [0xF4] = 5 } -- bytes after a function's first

--- Whether a page goes by itself after its time, instead of waiting for the button.
local function timed(bytes)
    local i = 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c == 0 then
            return false
        elseif c == 0xF2 and (bytes:byte(i + 1) == 0x14 or bytes:byte(i + 1) == 0x15) then
            return true
        elseif c >= 0xF0 then
            i = i + 1 + (ARGUMENTS[c] or math.max(0, 2 * (c & 0x0F) - 1))
        else
            i = i + (c >= 0x80 and 2 or 1)
        end
    end
    return false
end

--- Text from a page's bytes, with a parsed table.
function dds3msg.decode(bytes, chars)
    local out, i = {}, 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c >= 0xF0 then
            i = i + 1 + (ARGUMENTS[c] or math.max(0, 2 * (c & 0x0F) - 1))
        elseif c >= 0x80 and i < #bytes then
            out[#out + 1] = chars[bytes:sub(i, i + 1)] or "\u{FFFD}"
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

--- Reads the windows of the list whose first record's window is at `windows`, with the table's text `source`.
function dds3msg.start(windows, source)
    local chars = tbl.parse(source).chars
    local function decode(bytes)
        return dds3msg.decode(bytes or "", chars)
    end
    local function ram(address)
        return address and address >= 0x00100000 and address < 0x02000000
    end

    -- A section's messages: their count and, by record, their place in it. Nil for what is no section.
    local function messages(section)
        local count = ram(section) and mem.read(section + 8, 4) == "MSG1" and mem.u32(section + 0x18)
        return count and count > 0 and count <= 2000 and count or nil
    end

    -- A message's place in its section and its kind. A window keeps its message for many frames, so the last place found
    -- for each record is tried first: the section is walked only when another message is there.
    local places = {}
    local function place(n, section, count, message)
        local k = places[n]
        if k and k < count and mem.u32(section + 0x24 + 8 * k) == message then
            return k, mem.u32(section + 0x20 + 8 * k)
        end
        for at = 0, count - 1 do
            if mem.u32(section + 0x24 + 8 * at) == message then
                places[n] = at
                return at, mem.u32(section + 0x20 + 8 * at)
            end
        end
    end

    local function speaker(section, count, n)
        local names, many = mem.u32(section + 0x20 + 8 * count), mem.u32(section + 0x24 + 8 * count)
        if n == 0xFFFF or not ram(names) or not many or many > 500 or n >= many then
            return nil
        end
        local at = mem.u32(names + 4 * n)
        local name = ram(at) and decode(mem.read(at, 64)):gsub("\n", "") or ""
        return name:find("%S") and name or nil
    end

    --- The answers a window draws, off their rows' glyphs, as many as it says it has; nil if there aren't.
    local function drawn(window)
        local many, row, answers = mem.u16(window + 0x56), mem.u32(window + 0x48), {}
        if many == 0 or many > 16 then
            return nil
        end
        for _ = 1, many do
            local codes, glyph = {}, ram(row) and mem.u32(row + 0x1C)
            while ram(glyph) and #codes < 64 do
                codes[#codes + 1] = string.pack(">I2", mem.u16(glyph))
                glyph = mem.u32(glyph + 0x28)
            end
            if #codes == 0 then
                return nil
            end
            table.insert(answers, 1, decode(table.concat(codes)))
            row = mem.u32(row + 0x24)
        end
        return row == 0 and answers or nil
    end

    --- What the window of record n shows, as (key, page's bytes, speaker, answers, frames it has to stand), or nil.
    local function shown(n, window)
        local section, message = mem.u32(window + 4), mem.u32(window + 0x2C)
        local count = messages(section)
        if message == 0 and count and mem.u8(window) & 0x20 ~= 0 then
            local answers = drawn(window)
            return answers and "drawn:" .. table.concat(answers, "\n"), "", nil, answers, STAND
        end
        if not count or not ram(message) then
            return nil
        end
        local k, kind = place(n, section, count, message)
        if kind ~= 0 then
            return nil
        end
        local pages, who, page = mem.u16(message + 24), mem.u16(message + 26), mem.u16(window + 0x3C)
        if pages == 0 or pages > 64 then
            return nil
        end
        local function bytes(n)
            local from, to = mem.u32(message + 28 + 4 * n), n + 1 < pages and mem.u32(message + 32 + 4 * n)
            local size = to and to > from and math.min(MOST, to - from) or MOST
            return ram(from) and mem.read(from, size) or ""
        end
        if page < pages then
            local text, state = bytes(page), mem.u8(window)
            local passing = state == 3 and timed(text)
            if state ~= 4 and not passing then
                return nil -- still coming in
            end
            return string.format("%x:%d", message, page), text, speaker(section, count, who), nil, passing and TIMED or STAND
        end
        if mem.u8(window) ~= 0x24 or k + 1 >= count or mem.u32(section + 0x28 + 8 * k) ~= 1 then
            return nil
        end
        local choice = mem.u32(section + 0x2C + 8 * k)
        local many = ram(choice) and mem.u16(choice + 26) or 0
        if many == 0 or many > 16 or many ~= mem.u16(window + 0x56) then
            return nil
        end
        local answers = {}
        for a = 0, many - 1 do
            local from = mem.u32(choice + 32 + 4 * a)
            answers[#answers + 1] = ram(from) and decode(mem.read(from, 128)) or ""
        end
        return string.format("%x:choice", choice), bytes(pages - 1), speaker(section, count, who), answers, STAND
    end

    local last, waiting, stood = {}, {}, {} -- for each record: what was said last, what it shows, for how long
    reader.on_state_loaded(function()
        last, waiting, stood = {}, {}, {}
    end)

    reader.on_frame(function()
        for n = 0, NODES - 1 do
            local window = mem.u32(windows + 0x14 * n)
            local key, page, who, answers, stand
            if ram(window) and mem.u32(window + 0xC) == 0x00FFFFF0 then
                key, page, who, answers, stand = shown(n, window)
            end
            if not key then
                waiting[n] = nil
            elseif key ~= last[n] then
                -- The page's number turns at the press and its text comes in over the next frames.
                if key ~= waiting[n] then
                    waiting[n], stood[n] = key, 0
                end
                stood[n] = stood[n] + 1
                if stood[n] >= stand then
                    last[n] = key
                    local text = decode(page)
                    if answers then
                        local rows = table.concat(answers, "\n")
                        reader.emit({ text = text ~= "" and rows .. "\n" .. text or rows, speaker = who, channel = "choice" })
                    elseif text:find("%S") then
                        reader.emit({ text = text, speaker = who })
                    end
                end
            end
            if not ram(window) or not key and mem.u32(window + 0x2C) == 0 then
                last[n] = nil -- closed: the same page may come up, and be said, again
            end
        end
    end)
end

return dds3msg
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
local dds3msg = require("lib.dds3msg")

local WINDOWS = 0x003D71AC

if mem.u32(0x00120000) ~= 0xA7A00632 or mem.u32(0x0019B63C) ~= 0x0C0676AC then
    error("this script is for another build of the game", 0)
end

dds3msg.start(WINDOWS, reader.data("tbl") or error("SLPM-65597.tbl is missing: the game's table of characters", 0))
