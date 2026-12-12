-- reader: title トモダチコレクション 新生活 (Tomodachi Collection: Shin Seikatsu)
-- reader: reads a talk window's page, and what a Mii says along the bottom, once it has stood
-- reader: version CTR-P-EC6J
-- reader: build ebb31c35
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- Its text is Nintendo's message text (the RomFS's message/*_JP_Japanese_LZ.bin: LZ11, then darc archives of MSBT,
-- UTF-16). Every box of text on screen has its text whole, in a buffer of its own (lib/lms.lua: UTF-16 with the tags
-- inline, the furigana among them, ended by a zero), 0x14 bytes past a header: a float of 0.8, 0x5544, the buffer's
-- size in characters and 4, and two pointers into the game's heap. Two sizes are read: 0x404, the four talk windows,
-- and 0x204, the four boxes for what a Mii says along the bottom of the screen; the smaller ones are buttons and
-- labels. The headers are looked for from 0x19000000 to 0x1B000000 where the core shows the FCRAM, again only once
-- one found no longer holds.
--
-- A box keeps its text after it has closed, and may be given it before it opens. It is up while its opacity
-- (OPACITY before the header) isn't zero and bit 0 of its flags (FLAGS before it) is set: so in 13 snaps against
-- their pictures, three of them of a closed talk window still holding its page, and five of a Mii's box hidden or
-- not yet open. A page is said once it has stood the same for STILL frames with its box up, and not again until
-- it changes or the box has closed.
--
-- Not finished (docs/parked.md): names the player gave (a Mii's, the island's) are tags in the buffer, filled in only
-- as the game draws them, and are left out of what is said.
--
-- Not covered: who speaks, the furigana, choices, the keyboard, the menus; a box made after the others were found.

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
__module["lib.lms"] = function()
-- Nintendo's message text (LMS: the MSBT files of the 3DS and later), as a game keeps a page of it in memory:
-- UTF-16 (little-endian), ended by a zero, with tags inline. A tag is 0x0E, then its group, its type and the
-- bytes of its parameters (16-bit numbers each), then the parameters; 0x0F, a group and a type close one. A row
-- ends with a line feed. What a tag stands for (a pause, a colour, a name filled in) is the game's own.

local lms = {}

--- The page at `at`, at most `most` characters, as UTF-8: its tags left out, its rows joined. Nil when what is
--- there isn't text (a character a page can't hold, or no end within `most`).
function lms.page(at, most)
    local raw = mem.read(at, 2 * most)
    if not raw or #raw < 2 then
        return nil
    end
    local out, i, n = {}, 1, #raw // 2
    while i <= n do
        local c = string.unpack("<I2", raw, 2 * i - 1)
        if c == 0 then
            return table.concat(out)
        elseif c == 0x0E then
            if i + 3 > n then
                return nil
            end
            local size = string.unpack("<I2", raw, 2 * (i + 3) - 1)
            i = i + 4 + (size + 1) // 2
        elseif c == 0x0F then
            i = i + 3
        elseif c == 0x0A then
            i = i + 1
        elseif c < 0x20 or (c >= 0xD800 and c <= 0xDFFF) then
            return nil
        else
            out[#out + 1] = utf8.char(c)
            i = i + 1
        end
    end
    return nil
end

return lms
end
local lms = require("lib.lms")
local MOST = 0x200
local STILL = 120
local LO, HI, CHUNK = 0x19000000, 0x1B000000, 0xFFF00 -- a read is at most 1 MB: a chunk and the bytes that overlap the next
local MARK = "\xCD\xCC\x4C\x3F\x44\x55\0\0"
local MARKS = { MARK .. "\x04\x04\0\0", MARK .. "\x04\x02\0\0" } -- a talk window's, a Mii's line's
local OPACITY, FLAGS = 0x77, 0x75
local AGAIN = 30 -- frames between two looks for the headers while there is none

-- The header at `at` holds, and gives the text's address.
local function header(at, raw)
    raw = raw or mem.read(at, 20)
    if not raw or #raw < 20 or (raw:sub(1, 12) ~= MARKS[1] and raw:sub(1, 12) ~= MARKS[2]) then
        return nil
    end
    local one, two = string.unpack("<I4I4", raw, 13)
    if one < 0x08000000 or one >= 0x10000000 or two < 0x08000000 or two >= 0x10000000 then
        return nil
    end
    return at + 0x14
end

-- The box whose header is at `at` is on screen.
local function up(at)
    local opacity, flags = mem.u8(at - OPACITY), mem.u8(at - FLAGS)
    return opacity ~= nil and flags ~= nil and opacity ~= 0 and flags & 1 == 1
end

local function find(known)
    local found = {}
    for base = LO, HI - 1, CHUNK do
        local chunk = mem.read(base, CHUNK + 32)
        for _, mark in ipairs(chunk and MARKS or {}) do
            local i = chunk:find(mark, 1, true)
            while i do
                local at = base + i - 1
                local page = i <= CHUNK and i + 19 <= #chunk and header(at, chunk:sub(i, i + 19))
                if page then
                    found[#found + 1] = known[at] or { at = at, page = page }
                end
                i = chunk:find(mark, i + 1, true)
            end
        end
    end
    return found
end

-- The build: a name from the game's own program, at a fixed place in the FCRAM.
if mem.read(0x1B46C400, 17) ~= "affinityTesterScn" then
    error("this script is for another build of the game", 0)
end

local windows, wait = {}, 0

reader.on_state_loaded(function()
    reader.forget()
    windows, wait = {}, 0
end)

reader.on_frame(function()
    local holding = #windows > 0
    for _, w in ipairs(windows) do
        if not header(w.at) then
            holding = false
        end
    end
    if not holding then
        if wait > 0 then
            wait = wait - 1
            return
        end
        local known = {}
        for _, w in ipairs(windows) do
            known[w.at] = w
        end
        windows = find(known)
        if #windows == 0 then
            wait = AGAIN
            return
        end
    end
    for _, w in ipairs(windows) do
        local now = up(w.at) and lms.page(w.page, MOST)
        if not now or not now:find("%S") then
            w.last, w.stood, w.said = nil, 0, nil
        else
            w.stood = now == w.last and w.stood + 1 or 0
            w.last = now
            if w.stood == STILL and now ~= w.said then
                w.said = now
                reader.emit{ text = now, channel = "dialogue", id = text.hash(now) }
            end
        end
    end
end)
