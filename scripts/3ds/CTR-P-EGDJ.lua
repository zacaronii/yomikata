-- reader: title とびだせ どうぶつの森 (Tobidase Doubutsu no Mori)
-- reader: reads the talk window's page once it has stood
-- reader: version CTR-P-EGDJ
-- reader: build 6c975a16
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows. Its talk is Nintendo's message text (the RomFS's .umsbt files: MSBT, UTF-16).
-- The page in the talk window is copied whole, as it opens, into a buffer of its own (lib/lms.lua: UTF-16 with
-- the tags inline, ended by a zero) of 0x200 bytes. Each talk's window is made anew, so the buffer moves: it is
-- found by its header, 0x18 bytes before the text: two floats of 1.0, a pointer 0x64 bytes before the text, one
-- to the buffer's end (0x264 past it), and 0x200. The header is looked for from 0x16000000 to 0x18000000 where
-- the core shows the FCRAM, again only once the one found no longer holds. The page is written before it types,
-- so it is said once the buffer has stood the same for STILL frames (longer than a page takes to type) and
-- differs from the last said.
--
-- Not covered: who speaks (the name tab), the furigana, the rows' breaks, choices, the keyboard and the menus.
-- A page that reads the console's clock back says the clock's date as the game wrote it.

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

local MOST = 0x100
local STILL = 150
local LO, HI, CHUNK = 0x16000000, 0x18000000, 0xFFF00 -- a read is at most 1 MB: a chunk and the 32 bytes that overlap the next
local MARK = "\0\0\x80\x3F\0\0\x80\x3F"
local AGAIN = 30 -- frames between two looks for the header while there is none

-- The header at `at` (the first float's address) holds, and gives the text's address.
local function header(at, raw)
    raw = raw or mem.read(at, 20)
    if not raw or #raw < 20 or raw:sub(1, 8) ~= MARK then
        return nil
    end
    local first, last, size = string.unpack("<I4I4I4", raw, 9)
    if last - first ~= 0x264 or size ~= 0x200 or first + 0x64 ~= at + 0x18 then
        return nil
    end
    return at + 0x18
end

local function find()
    for base = LO, HI - 1, CHUNK do
        local chunk = mem.read(base, CHUNK + 32)
        if chunk then
            local from = 1
            while true do
                local i = chunk:find(MARK, from, true)
                if not i then
                    break
                end
                if i + 19 <= #chunk then
                    local text = header(base + i - 1, chunk:sub(i, i + 19))
                    if text then
                        return base + i - 1, text
                    end
                end
                from = i + 1
            end
        end
    end
    return nil
end

-- The build: a name from the game's own program, which the console loads at FCRAM 0x7452000 (0x1B452000 here).
if mem.read(0x1B457F64, 14) ~= "RealEstateHeap" then
    error("this script is for another build of the game", 0)
end

local said, last, stood = nil, nil, 0
local at, page, wait = nil, nil, 0

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
    at, page, wait = nil, nil, 0
end)

reader.on_frame(function()
    if not (at and header(at)) then
        at, page = nil, nil
        if wait > 0 then
            wait = wait - 1
            last, stood = nil, 0
            return
        end
        at, page = find()
        if not at then
            wait = AGAIN
            last, stood = nil, 0
            return
        end
    end
    local now = lms.page(page, MOST)
    if not now or not now:find("%S") then
        last, stood = nil, 0
        return
    end
    stood = now == last and stood + 1 or 0
    last = now
    if stood ~= STILL or now == said then
        return
    end
    said = now
    reader.emit{ text = now, channel = "dialogue", id = text.hash(now) }
end)
