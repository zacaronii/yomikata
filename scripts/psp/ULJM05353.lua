-- reader: title 英雄伝説 空の軌跡 the 3rd (Eiyuu Densetsu: Sora no Kiseki the 3rd)
-- reader: reads the message window's page as it stands
-- reader: version ULJM05353
-- reader: build 0e7de6ff9e951f75069c12e54f9e9f76af7ae042
-- reader: no hooks
-- reader: no layout where the window and its rows are drawn isn't looked into

-- The same engine as Sora no Kiseki FC and SC (games/psp/ULJM05170.lua, ULJM05277.lua), read the same way at this
-- game's places, found in snaps of the opening's first pages on the airship; the window's object keeps the page
-- 0x18 bytes earlier than SC's (+0x64 the page's start, +0x60 its end). The party's names are the records after
-- the first in t_name._dt, each name at +34.
--
-- How the game keeps what it shows. The story is Falcom's scena programs (packed on the disc in data_3rd),
-- one for each map, loaded whole. A line said in the message window is copied whole, its control codes too, to a
-- buffer of its own, and the window's object holds where the page shown starts and ends in that copy. The words
-- from WINDOWS point to the windows' objects (0 where no window is up; a second speaker's window takes the next
-- word); +0x64 is the page's start and +0x60 its end. Found in snaps of the opening's pages: the only words that
-- moved with the pages through the copy.
--
-- Text is Shift-JIS with codes among it: 0x01 a new row, 0x02 a wait for a press, 0x03 a new page; "#" and a number
-- and a letter set the face, the size, the place and so on (F, S, P, A, W, K, I), left out; "#" a number "R" and a
-- reading up to "#" is ruby over the word before, left out too. A page types in over some frames: it is said once
-- it has stood STAND frames.
--
-- The speaker: the line is found in the map's scena (the word at SCENA points to it, loaded whole) by its first
-- bytes; before it stand the talk command (0x5B) and the character's number. A number from 0x101 is a member of
-- the party, named in t_name._dt (data/text, loaded whole where the word at NAMES points: a table of halfwords,
-- each a record whose name is at +30); a number from 8 is the scena's own character, the number - 8th name after
-- its "@FileName"; a talk command 0x5C carries its name after the number.
--
-- Not covered: choices, the menus, books and notes, the battle's lines.

local WINDOWS, SLOTS = 0x08BD5C14, 4 -- the words that point to the message windows' objects
local SCENA = 0x08BFE138 -- the word that points to the map's scena
local NAMES = 0x08C7334C -- the word that points to the party's names (t_name._dt)
local SCENA_MOST = 0x18000 -- bytes of a scena, at most
local FIRST, NAME_AT = 1, 34 -- the party's first record in t_name._dt, and where in a record its name is
local MOST = 1024 -- bytes of a page
local STAND = 12 -- frames a page stands before it is said

if mem.u32(0x08904000) ~= 0xAFA30120 or mem.u32(0x08944000) ~= 0x0E24E401 then
    error("this script is for another build of the game", 0)
end

--- Whether `a` is an address in the game's memory.
local function inside(a)
    return a and a >= 0x08800000 and a < 0x0A000000
end

--- A page's bytes as text: rows by 0x01, codes left out.
local function decode(bytes)
    bytes = bytes:gsub("#%d+R[^#]*#", "") -- ruby
    bytes = bytes:gsub("#%d+[A-Za-z]", "") -- face, size, place...
    local out, i = {}, 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c == 0x01 then
            out[#out + 1] = "\n"
            i = i + 1
        elseif c < 0x20 then
            i = i + 1
        else
            local j = i
            while j <= #bytes and bytes:byte(j) >= 0x20 do
                j = j + 1
            end
            out[#out + 1] = text.sjis(bytes:sub(i, j - 1))
            i = j
        end
    end
    return (table.concat(out):gsub("^\n+", ""):gsub("\n+$", ""))
end

--- The Shift-JIS name ending at a zero byte in `bytes` from `at` (counted from 1).
local function cname(bytes, at)
    local stop = bytes:find("\0", at, true)
    return stop and stop > at and text.sjis(bytes:sub(at, stop - 1)) or nil
end

local speakers = {} -- a line (its place and first bytes) -> its speaker ("" for none)

--- Who says the line copied at `line`: by its talk command in the map's scena, or nil.
local function speaker(line)
    local scena = mem.u32(SCENA)
    if not inside(scena) then
        return nil
    end
    local first = mem.read(line, 32) or ""
    local zero = first:find("\0", 1, true)
    if zero then
        first = first:sub(1, zero)
    end
    if #first < 2 then
        return nil
    end
    local body = mem.read(scena, SCENA_MOST) or ""
    local at = body:find(first, 4, true)
    if not at then
        return nil
    end
    local op, number = body:byte(at - 3), string.unpack("<I2", body, at - 2)
    if op ~= 0x5B then
        -- 0x5C, the number, the name, its zero byte, then the line
        local start = body:sub(math.max(1, at - 40), at - 1):find("\x5C[^\x5C]*$")
        if start then
            return cname(body, math.max(1, at - 40) + start + 2)
        end
        return nil
    end
    if number >= 0x101 then
        local names = mem.u32(NAMES)
        if not inside(names) then
            return nil
        end
        local count = (mem.u16(names) or 0) // 2
        local k = number - 0x101 + FIRST
        if k >= count then
            return nil
        end
        local record = names + (mem.u16(names + 2 * k) or 0)
        return cname(mem.read(record + NAME_AT, 40) or "", 1)
    elseif number >= 8 then
        local list = body:find("@FileName\0", 1, true)
        if not list then
            return nil
        end
        local at_name, k = list + 10, number - 8
        for _ = 1, k do
            at_name = (body:find("\0", at_name, true) or #body) + 1
        end
        return cname(body, at_name)
    end
    return nil
end

--- The page shown in window `slot`, as (key, text, its line's place), or nil.
local function page(slot)
    local object = mem.u32(WINDOWS + 4 * slot)
    if not inside(object) then
        return nil
    end
    local from, to = mem.u32(object + 0x64), mem.u32(object + 0x60)
    if not inside(from) or not inside(to) or to <= from or to - from > MOST then
        return nil
    end
    local bytes = mem.read(from, to - from) or ""
    -- The line starts after the zero bytes before it in the copy.
    local line = from
    local before = mem.read(from - MOST, MOST) or ""
    for i = #before, 1, -1 do
        if before:byte(i) == 0 then
            break
        end
        line = line - 1
    end
    return string.format("%x:%x", from, to) .. bytes, decode(bytes), line
end

local last, waiting, stood -- for each window: what was said last, what was seen last and for how many frames

reader.on_state_loaded(function()
    last, waiting, stood, speakers = {}, {}, {}, {}
end)
last, waiting, stood = {}, {}, {}

reader.on_frame(function()
    for slot = 0, SLOTS - 1 do
        local key, said, line = page(slot)
        if key and key ~= last[slot] then
            if key ~= waiting[slot] then
                waiting[slot], stood[slot] = key, 0
            end
            stood[slot] = stood[slot] + 1
            if stood[slot] >= STAND then
                last[slot] = key
                if said ~= "" then
                    -- The copy's buffer is used again for the next lines: a speaker is kept by the line's bytes.
                    local which = line .. ":" .. (mem.read(line, 32) or "")
                    if speakers[which] == nil then
                        speakers[which] = speaker(line) or ""
                    end
                    local who = speakers[which]
                    reader.emit({ text = said, speaker = who ~= "" and who or nil })
                end
            end
        end
    end
end)
