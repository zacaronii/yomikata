-- reader: title 真・女神転生III-NOCTURNE (Shin Megami Tensei III: Nocturne)
-- reader: reads the message window's page, its speaker, and a choice's answers
-- reader: version SLPM-65242
-- reader: build SLPM-65242
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps what it shows. An event's script (a FLW0 file, packed in DDS3.IMG) is loaded whole, its
-- messages (an MSG1 section) with it: a table of messages, each a dialogue (a name, a count of pages, a speaker's
-- number, a pointer to each page) or a choice (its answers), with the pointers made absolute once loaded. The
-- message window keeps the section it reads from at WINDOW + 4 and the message it shows at WINDOW + 0x2C (0
-- until the first is shown), found in snaps of the opening: the one word that turned from 0 to the first
-- message as its page came up. The page is taken from WINDOW + 0x3C (a halfword; the count of pages is the
-- halfword after it): it turned from 0 to 1 at a press in play, the second page then shown.
--
-- Text is the game's own code: two bytes a character, the glyph's number in its font (games/ps2/SLPM-65242.tbl),
-- 0x0A a new row, and a byte 0xF0-0xFF a function with (low four bits) * 2 - 1 bytes after it. Function 0xF2
-- 0x0C <n> 0xFF puts a name in (the player's, a classmate's): those are left out until where the names are kept
-- is found.

local tbl = require("lib.tbl")

local WINDOW = 0x0119EE00
local MOST = 600 -- bytes of a page
local codes = tbl.parse(reader.data("tbl") or "")

if mem.u32(0x00101000) ~= 0x240F0001 or mem.u32(0x00120000) ~= 0x2465E078 then
    error("this script is for another build of the game", 0)
end

--- A page's bytes as text: characters by the table, rows by 0x0A, functions left out.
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

--- Where an address of the section points: absolute once loaded, else counted from the section's table.
local function at(section, value)
    if value >= 0x00100000 then
        return value
    end
    return section + 0x20 + value
end

--- The message `message`'s kind in `section` (0 dialogue, 1 choice), or nil when the section doesn't hold it.
local function kind(section, message)
    local count = mem.u32(section + 0x18)
    if count == 0 or count > 2000 then
        return nil
    end
    for k = 0, count - 1 do
        if at(section, mem.u32(section + 0x24 + 8 * k)) == message then
            return mem.u32(section + 0x20 + 8 * k), count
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
    if n >= many or many > 500 then
        return nil
    end
    local name = decode(mem.read(at(section, mem.u32(at(section, table_at) + 4 * n)), 64))
    return name ~= "" and name or nil
end

local STAND = 20 -- frames a page stands before it is said
local last -- the message and page said last
local waiting, stood -- the page seen last, and for how many frames

reader.on_state_loaded(function()
    last, waiting, stood = nil, nil, 0
end)

reader.on_frame(function()
    local section, message = mem.u32(WINDOW + 4), mem.u32(WINDOW + 0x2C)
    if section == 0 or message == 0 then
        return
    end
    local what, count = kind(section, message)
    if what == nil then
        return
    end
    if what == 0 then
        local pages, page = mem.u16(message + 24), mem.u16(WINDOW + 0x3C)
        if pages == 0 or pages > 64 or page >= pages then
            return
        end
        local key = string.format("%x:%d", message, page)
        if key == last then
            return
        end
        -- The page's number turns at the press, and its text fades in over the next frames: it is said once the
        -- same page has stood STAND frames.
        if key ~= waiting then
            waiting, stood = key, 0
        end
        stood = stood + 1
        if stood < STAND then
            return
        end
        last = key
        local from = mem.u32(message + 28 + 4 * page)
        local to = page + 1 < pages and mem.u32(message + 28 + 4 * (page + 1)) or from + MOST
        local text = decode(mem.read(from, math.min(MOST, math.max(0, to - from))))
        if text ~= "" then
            reader.emit({ text = text, speaker = speaker(section, count, mem.u16(message + 26)) })
        end
    end
end)
