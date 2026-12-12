-- reader: title トモダチコレクション 新生活 (Tomodachi Collection: Shin Seikatsu)
-- reader: reads a talk window's page once it has stood
-- reader: version CTR-P-EC6J
-- reader: build ebb31c35
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- Its text is Nintendo's message text (the RomFS's message/*_JP_Japanese_LZ.bin: LZ11, then darc archives of MSBT,
-- UTF-16). The page in a talk window is copied whole, as it opens, into a buffer of the window's own (lib/lms.lua:
-- UTF-16 with the tags inline, the furigana among them, ended by a zero), the next page into the same buffer. The
-- game keeps four such windows in the FCRAM, 0x3F800 bytes apart; each is found by its header, 0x14 bytes before
-- the text: a float of 0.8, 0x5544, 0x0404, and two pointers into the game's heap. The headers are looked for from
-- 0x19000000 to 0x1B000000 where the core shows the FCRAM, again only once the ones found no longer hold. Found in
-- snaps of the opening's first two pages (the island's narration). The page is written before it types, so it is
-- said once a window has stood the same for STILL frames and differs from what that window said last.
--
-- Not covered: who speaks, the furigana, the rows' breaks, choices, the keyboard and the menus.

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
local MARK = "\xCD\xCC\x4C\x3F\x44\x55\0\0\x04\x04\0\0"
local AGAIN = 30 -- frames between two looks for the headers while there is none

-- The header at `at` holds, and gives the text's address.
local function header(at, raw)
    raw = raw or mem.read(at, 20)
    if not raw or #raw < 20 or raw:sub(1, 12) ~= MARK then
        return nil
    end
    local one, two = string.unpack("<I4I4", raw, 13)
    if one < 0x08000000 or one >= 0x10000000 or two < 0x08000000 or two >= 0x10000000 then
        return nil
    end
    return at + 0x14
end

local function find()
    local found = {}
    for base = LO, HI - 1, CHUNK do
        local chunk = mem.read(base, CHUNK + 32)
        if chunk then
            local from = 1
            while true do
                local i = chunk:find(MARK, from, true)
                if not i then
                    break
                end
                if i + 19 <= #chunk and i - 1 < CHUNK then
                    local text = header(base + i - 1, chunk:sub(i, i + 19))
                    if text then
                        found[#found + 1] = { at = base + i - 1, page = text }
                    end
                end
                from = i + 1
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
        windows = {}
        if wait > 0 then
            wait = wait - 1
            return
        end
        windows = find()
        if #windows == 0 then
            wait = AGAIN
            return
        end
    end
    for _, w in ipairs(windows) do
        local now = lms.page(w.page, MOST)
        if not now or not now:find("%S") then
            w.last, w.stood = nil, 0
        else
            w.stood = now == w.last and (w.stood or 0) + 1 or 0
            w.last = now
            if w.stood == STILL and now ~= w.said then
                w.said = now
                reader.emit{ text = now, channel = "dialogue", id = text.hash(now) }
            end
        end
    end
end)
