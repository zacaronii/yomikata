-- reader: title 真・女神転生III-NOCTURNE (Shin Megami Tensei III: Nocturne)
-- reader: reads the message window's page and its speaker, and a choice's answers
-- reader: version SLPM-65242
-- reader: build SLPM-65242-d60da6d4
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps what it shows. An event's script (a FLW0 file, packed in DDS3.IMG) is loaded whole, its
-- messages (an MSG1 section) with it: a table of messages, each a dialogue (a name, a count of pages, a speaker's
-- number, a pointer to each page) or a choice (a count of answers at +26, a pointer to each from +32), with the
-- pointers made absolute once loaded. The
-- message window keeps the section it reads from at WINDOW + 4 and the message it shows at WINDOW + 0x2C (0
-- until the first is shown), found in snaps of the opening: the one word that turned from 0 to the first
-- message as its page came up. The page is taken from WINDOW + 0x3C (a halfword; the count of pages is the
-- halfword after it): it turned from 0 to 1 at a press in play, the second page then shown. The window's words
-- are laid out as Persona 3's (games/ps2/SLPM-66445.lua, docs/engines/atlus-p3p4.md): the low byte of +0 is 4
-- while the window is up with its page (a page is taken only then). While the choice that follows the message in
-- the table waits, the page is past the last one, that byte is 0x24 and the count of answers is at +0x56 (a
-- halfword), not Persona 3's 0x1FF at +0x34: read in a state saved at the station attendant's choice, and the
-- same in Digital Devil Saga (lib/dds3msg.lua). The answers are said with the page they go with, and its speaker.
--
-- Text is the game's own code: two bytes a character, the glyph's number in its font (games/ps2/SLPM-65242.tbl),
-- 0x0A a new row, and a byte 0xF0-0xFF a function with (low four bits) * 2 - 1 bytes after it. Functions 0xF2
-- 0x0A-0x0D <n> 0xFF put person n's name in: 0x0B the family name and 0x0C the given name (read off a picture of
-- the opening, "0B 0C" drawn as the player's family name and given name entered as 4 and 1 kana), 0x0A the whole
-- name with a space between (a picture of "0A 02", the default name kept), 0x0D taken as the whole name, not seen.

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

local WINDOW = 0x0119EE00 -- the event window
-- The game's list of objects: nodes 0x14 bytes apart (a number, then the object). A field's message window is
-- one of them, made where memory is free (0x01448700 at the station after the opening, node 9), with a copy of
-- the field script's messages of its own (pointers made absolute) and the event window's layout.
local NODE_LIST, NODES = 0x0054AC48, 64
local MOST = 600 -- bytes of a page
-- The people's names as entered (the player's, and those the opening asks for): two bytes of length a person
-- (family, given) at LENGTHS, the names 16 bytes a person from NAMES, family and given run together. Found in a
-- snap after the first name entry (the player's nickname, asked for too, is kept apart at 0x0127DC40).
local LENGTHS, NAMES = 0x0127DBF8, 0x0127DC00
local codes = tbl.parse(reader.data("tbl") or "")

if mem.u32(0x00101000) ~= 0x240F0001 or mem.u32(0x00120000) ~= 0x2465E078 then
    error("this script is for another build of the game", 0)
end

--- Person `n`'s name (1 the player) as the game keeps it, two bytes a character: `part` "family", "given" or
--- "full" (the two run together).
local function name(n, part)
    if n < 1 or n > 4 then
        return ""
    end
    local family, given = mem.u8(LENGTHS + 2 * (n - 1)), mem.u8(LENGTHS + 2 * (n - 1) + 1)
    local from, length = 0, family + given
    if part == "family" then
        length = family
    elseif part == "given" then
        from, length = family, given
    end
    return mem.read(NAMES + 16 * (n - 1) + 2 * from, 2 * math.min(8, length))
end

local PARTS = { [0x0A] = "full", [0x0B] = "family", [0x0C] = "given", [0x0D] = "full" }

--- A name's character: names are drawn from the naming screen's font (font/name_ent.fnt), whose glyphs are
--- font0's up to 454 and from 469 on the first level of JIS X 0208's kanji in order (2965 of them: the font's
--- whole count), so a kanji is made from its number. A glyph between is U+FFFD.
local function name_char(code)
    local glyph = (code:byte(1) - 0x80) * 128 + (code:byte(2) - 0x80)
    if glyph < 454 then
        return codes.chars[code] or "\u{FFFD}"
    end
    if glyph < 469 then
        return "\u{FFFD}"
    end
    local row, cell = 0x30 + (glyph - 469) // 94, 0x21 + (glyph - 469) % 94
    local first = (row + 1) // 2 + (row <= 0x5E and 0x70 or 0xB0)
    local second = row % 2 == 1 and cell + (cell >= 0x60 and 0x20 or 0x1F) or cell + 0x7E
    return text.sjis(string.char(first, second))
end

--- Person `n`'s name as text: the whole name has a space between its two parts, as the game draws it.
local function name_text(n, part)
    if part == "full" then
        return name_text(n, "family") .. "\u{3000}" .. name_text(n, "given")
    end
    local bytes, out = name(n, part), {}
    for i = 1, #bytes - 1, 2 do
        out[#out + 1] = name_char(bytes:sub(i, i + 1))
    end
    return table.concat(out)
end

--- A page's bytes as text: characters by the table, rows by 0x0A, names put in, other functions left out.
local function decode(bytes)
    local out, i = {}, 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c >= 0xF0 then
            local after = math.max(0, 2 * (c & 0x0F) - 1)
            local fn, arg = bytes:byte(i + 1), bytes:byte(i + 2)
            if c == 0xF2 and arg and PARTS[fn] then
                out[#out + 1] = name_text(arg, PARTS[fn])
            end
            i = i + 1 + after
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

--- Where an address of the section points: absolute once loaded, else counted from the section's table.
local function at(section, value)
    if value >= 0x00100000 then
        return value
    end
    return section + 0x20 + value
end

-- The place in `section`'s table of the message at `message` (counted from 0), or nil. A window keeps its message for
-- many frames: the last place found for a section is tried first, and the table walked only when another is there.
local places = {}
local function place(section, message, count)
    local k = places[section]
    if k and k < count and at(section, mem.u32(section + 0x24 + 8 * k)) == message then
        return k
    end
    for n = 0, count - 1 do
        if at(section, mem.u32(section + 0x24 + 8 * n)) == message then
            places[section] = n
            return n
        end
    end
    return nil
end

--- The message `message`'s kind in `section` (0 dialogue, 1 choice), or nil when the section doesn't hold it.
local function kind(section, message)
    local count = mem.u32(section + 0x18)
    if count == 0 or count > 2000 then
        return nil
    end
    local k = place(section, message, count)
    if k then
        return mem.u32(section + 0x20 + 8 * k), count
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
    if n >= many or many > 500 then
        return nil
    end
    local name = decode(mem.read(at(section, mem.u32(at(section, table_at) + 4 * n)), 64))
    return name ~= "" and name or nil
end

local STAND = 20 -- frames a page stands before it is said
local last, waiting, stood = {}, {}, {} -- for each window: the page said last, the page seen last and for how
-- many frames (the event window keeps its last page while a field's window shows another)

reader.on_state_loaded(function()
    last, waiting, stood = {}, {}, {}
end)

--- Whether `at` holds a message window: the words every one was seen to keep (both the event window and a field's). Its
--- top, +0x18, is 0xA20, and higher up (0x920 for two answers) while a choice is open; its text's, +0x28, 0xD8 below.
local function is_window(at)
    return at >= 0x00100000 and at < 0x02000000 and mem.u32(at + 0x0C) == 0x00FFFFF0 and mem.u32(at + 0x14) == 0x430
        and mem.u32(at + 0x18) <= 0xA20 and mem.u32(at + 0x24) == 0x4B0 and mem.u32(at + 0x28) == mem.u32(at + 0x18) + 0xD8
end

--- What a window shows, as (key, bytes, section, count, speaker's number, answers), or nil: a page while the window
--- is up with it (the low byte of +0 is 4: 2 or 3 while it comes in), or, past the message's last page while the
--- window waits on a choice (the byte is 0x24), the choice after the message in the table: its answers, and the
--- message's last page, which they are drawn over, dimmed.
local function page_of(window)
    local section, message = mem.u32(window + 4), mem.u32(window + 0x2C)
    if section == 0 or message == 0 then
        return nil
    end
    local what, count = kind(section, message)
    if what ~= 0 then
        return nil
    end
    local pages, page = mem.u16(message + 24), mem.u16(window + 0x3C)
    if pages == 0 or pages > 64 then
        return nil
    end
    if page < pages then
        if (mem.u32(window) or 0) & 0xFF ~= 4 then
            return nil -- the window is still coming in
        end
        local from = mem.u32(message + 28 + 4 * page)
        local to = page + 1 < pages and mem.u32(message + 28 + 4 * (page + 1)) or from + MOST
        return string.format("%x:%d", message, page), mem.read(from, math.min(MOST, math.max(0, to - from))), section,
            count, mem.u16(message + 26)
    end
    local k = place(section, message, count)
    if (mem.u32(window) or 0) & 0xFF ~= 0x24 or not k or k + 1 >= count or mem.u32(section + 0x20 + 8 * (k + 1)) ~= 1 then
        return nil
    end
    local choice = at(section, mem.u32(section + 0x24 + 8 * (k + 1)))
    local answers = mem.u16(choice + 26)
    if answers == 0 or answers > 16 or answers ~= mem.u16(window + 0x56) then
        return nil
    end
    local rows = {}
    for a = 0, answers - 1 do
        local from = at(section, mem.u32(choice + 32 + 4 * a))
        rows[#rows + 1] = mem.read(from, 128)
    end
    local under = mem.read(mem.u32(message + 28 + 4 * (pages - 1)), MOST)
    return string.format("%x:choice", choice), under, section, count, mem.u16(message + 26), rows
end

reader.on_frame(function()
    -- The event window first, then the windows the game's list of objects holds (a field's is made there).
    local found = {}
    if is_window(WINDOW) then
        found[1] = WINDOW
    end
    local open = { [WINDOW] = true }
    for k = 0, NODES - 1 do
        local object = mem.u32(NODE_LIST + 0x14 * k + 4)
        if object and object >= 0x00100000 and object < 0x02000000 and mem.u32(object + 0x2C) ~= 0 then
            open[object] = true
        end
        if object and object ~= WINDOW and is_window(object) then
            found[#found + 1] = object
        end
    end
    -- A field's window that has closed leaves the list: the same page may come up, and be said, again.
    for window in pairs(last) do
        if not open[window] then
            last[window], waiting[window] = nil, nil
        end
    end
    for _, window in ipairs(found) do
        local key, bytes, section, count, who, answers = page_of(window)
        -- A window whose page was said already is passed over: the event window keeps its last page up (by its
        -- words) while a field's window shows its own.
        if key and key ~= last[window] then
            -- The page's number turns at the press, and its text fades in over the next frames: it is said once
            -- the same page has stood STAND frames.
            if key ~= waiting[window] then
                waiting[window], stood[window] = key, 0
            end
            stood[window] = stood[window] + 1
            -- Each window is looked at every frame: one whose page doesn't stand (the event window's, in play,
            -- after its event) mustn't keep the others from being read.
            if stood[window] >= STAND then
                last[window] = key
                local text = decode(bytes)
                if answers then
                    -- A choice: its answers, then the page they are drawn over, with that page's speaker.
                    local rows = {}
                    for _, answer in ipairs(answers) do
                        rows[#rows + 1] = decode(answer)
                    end
                    reader.emit({ text = table.concat(rows, "\n") .. (text ~= "" and "\n" .. text or ""),
                                  speaker = speaker(section, count, who), channel = "choice" })
                elseif text ~= "" then
                    reader.emit({ text = text, speaker = speaker(section, count, who) })
                end
            end
        end
    end
end)
