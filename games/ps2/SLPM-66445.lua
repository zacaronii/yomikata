-- reader: title ペルソナ3 (Persona 3)
-- reader: reads the message window's page and its speaker, and a choice's answers
-- reader: version SLPM-66445
-- reader: build SLPM-66445-05c3d28f
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps what it shows. As Persona 4 (games/ps2/SLPM-66978.lua, docs/engines/atlus-p3p4.md): an
-- event's messages come as an MSG1 section, loaded whole, a table of messages, each a dialogue (a name, a count
-- of pages, a speaker's number, a pointer to each page) or a choice (a count of answers, a pointer to each).
--
-- The message window is an object the game makes where memory is free, kept in its list of objects: nodes 0x34
-- bytes apart from NODES (a node: the one before, the one after, its number, then four places for an object). Its
-- fields are Persona 4's laid out further on (found in snaps of the difficulty's question and its pages, and of
-- the dormitory's first scene, the window then in another node): +4 the section, +0x2C the message shown, +0x3C
-- the page shown and +0x3E the count of pages (halfwords); +0x34 0x101 while a page is up, 0x1FF while the
-- choice after the message waits; the low byte of +0 is 4 while the window shows its page.
--
-- Text is the game's own code: two bytes a character, glyph = (first - 0x80) * 128 + (second - 0x80) in its
-- font (FONT0.FNT, laid out as Persona 4's: games/ps2/SLPM-66445.tbl), 0x0A a new row, a byte 0xF0-0xFF a
-- function with (low four bits) * 2 - 1 bytes after it, left out. A page is said once it has stood STAND frames
-- with the window up.
--
-- A choice's answers are said with the page they are drawn over, and that page's speaker.
--
-- Not covered: the help pop-ups, the menus, the player's name where a
-- function puts it in.

local tbl = require("lib.tbl")

local NODES, NODE, COUNT = 0x0084C810, 0x34, 64 -- the game's list of objects: where, a node's size, how many
local MOST = 600 -- bytes of a page
local STAND = 20 -- frames a page stands before it is said
local codes = tbl.parse(reader.data("tbl") or "")

if mem.u32(0x00100200) ~= 0x2442EBC0 or mem.u32(0x00140000) ~= 0xFFA20000 then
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

--- What a window shows, as (key, kind, ...): "page", text, speaker; or "choice", the answers; or nil.
local function shown(WINDOW)
    local section, message = mem.u32(WINDOW + 4), mem.u32(WINDOW + 0x2C)
    if not section or not is_section(section) or not message or message == 0 then
        return nil
    end
    local k, count = place(section, message)
    if not k or mem.u32(section + 0x20 + 8 * k) ~= 0 then
        return nil
    end
    local pages, page = mem.u16(message + 24), mem.u16(WINDOW + 0x3C)
    if pages == 0 or pages > 64 then
        return nil
    end
    if page < pages then
        if (mem.u32(WINDOW) or 0) & 0xFF ~= 4 then
            return nil -- the window is still coming in
        end
        local from = mem.u32(message + 28 + 4 * page)
        local to = page + 1 < pages and mem.u32(message + 28 + 4 * (page + 1)) or from + MOST
        local bytes = mem.read(from, math.min(MOST, math.max(0, to - from))) or ""
        return string.format("%x:%d", message, page), "page", decode(bytes), speaker(section, count, mem.u16(message + 26))
    end
    -- Past the last page: the choice after the message in the table, while the window waits on one.
    if mem.u32(WINDOW + 0x34) ~= 0x1FF or k + 1 >= count or mem.u32(section + 0x20 + 8 * (k + 1)) ~= 1 then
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
    -- The answers are drawn over the message's last page, dimmed: it is said with them, as the screen shows both.
    local last_page = mem.u32(message + 28 + 4 * (pages - 1))
    local under = decode(mem.read(last_page, MOST) or "")
    return string.format("%x:choice", choice), "choice", table.concat(rows, "\n") .. (under ~= "" and "\n" .. under or ""),
        speaker(section, count, mem.u16(message + 26))
end

local last -- what was said last
local waiting, stood -- what was seen last, and for how many frames

reader.on_state_loaded(function()
    last, waiting, stood = nil, nil, 0
end)

--- What the first window in the list of objects shows (as shown()), or nil.
local function any_window()
    for k = 0, COUNT - 1 do
        for slot = 0, 3 do
            local object = mem.u32(NODES + NODE * k + 0x0C + 4 * slot)
            if object and object >= 0x00100000 and object < 0x02000000 then
                local key, kind, said, who = shown(object)
                if key then
                    return key, kind, said, who
                end
            end
        end
    end
    return nil
end

reader.on_frame(function()
    local key, kind, said, who = any_window()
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
            reader.emit({ text = said, speaker = who, channel = "choice" })
        else
            reader.emit({ text = said, speaker = who })
        end
    end
end)
