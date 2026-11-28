-- reader: title 大逆転裁判2 -成歩堂龍ノ介の覺悟- (Dai Gyakuten Saiban 2: Naruhodou Ryuunosuke no Kakugo)
-- reader: reads the message window's page once it has typed out
-- reader: version CTR-P-AJ2J
-- reader: build 3f8125b0
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows: as Gyakuten Saiban 5 and 6 and Dai Gyakuten Saiban do (lib/gyakuten3ds.lua).
-- Where the core shows the FCRAM, the page's buffer is at 0x1AFF0198 and the count of its characters shown 0x214
-- before it, at 0x1AFEFF84. The buffer holds the page's characters alone: the furigana the window shows over
-- some words are not in it.
--
-- Not covered: who speaks (the window's name tab), the furigana, the rows' breaks, choices and the court
-- record's screens, the episode select and other menus, the system guide's pages, the opening film's subtitles.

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
__module["lib.gyakuten3ds"] = function()
-- The message window of Gyakuten Saiban 5 and 6 on the 3DS (one engine, each game at its own addresses).
--
-- A scene's script is in the application's heap as UTF-8 markup (the RomFS's GMD files): pages between <PAGE>
-- marks, with waits, places and speakers as tags. The page in the window is copied, as it types, into a buffer of
-- its own: UTF-32 (little-endian), a code point to four bytes, with no end mark and no rows' breaks (a second row
-- the game indents begins with a full-width space); a shorter page leaves the tail of the one before it behind.
-- How many of its characters are shown is a word of its own, which rises as the page types and stands once it
-- has. A page is the first that many characters of the buffer, said once the count has stood the same for STILL
-- frames and the page differs from the last said; or, when a page gives way to another before then (pressed on
-- quickly) or the window closes, the page that was there, if it stood QUICK frames and wasn't said. A page that
-- only goes on (typing again after a pause within it) begins with what stood, and isn't one that gave way.
--
-- Both are read where the core shows the FCRAM (azahar_fcram_libretro.so, docs/harness.md), so the same
-- addresses read over snaps.

local gyakuten3ds = {}

local MOST = 64
local STILL = 90 -- longer than the waits within a page (the count stands still while the script pauses)
local QUICK = 8 -- a page pressed on before STILL: what stood this long when another took its place

--- The page shown: the first `mem.u32(shown)` code points of the buffer at `page`, or nil when there is none.
local function read_page(page, shown)
    local n = mem.u32(shown)
    if not n or n <= 0 or n > MOST then
        return nil
    end
    local raw = mem.read(page, 4 * n)
    if not raw or #raw < 4 * n then
        return nil
    end
    local out = {}
    for i = 1, n do
        local c = string.unpack("<I4", raw, 4 * i - 3)
        if c < 0x20 or c > 0x10FFFF or (c >= 0xD800 and c <= 0xDFFF) then
            return nil
        end
        out[i] = utf8.char(c)
    end
    return table.concat(out)
end

--- Reads the window of a game at its addresses: `page` (the buffer) and `shown` (the count).
function gyakuten3ds.read(page, shown)
    local said, last, stood = nil, nil, 0

    reader.on_state_loaded(function()
        reader.forget()
        said, last, stood = nil, nil, 0
    end)

    local function say(text)
        said = text
        reader.emit{ text = text, channel = "dialogue", id = _G.text.hash(text) }
    end

    reader.on_frame(function()
        local now = read_page(page, shown)
        if now ~= last and last and stood >= QUICK and last ~= said and last:find("%S")
            and not (now and now:sub(1, #last) == last) then
            say(last)              -- it gave way before STILL: pressed on quickly, or the window closed
        end
        if not now then
            last, stood = nil, 0
            return
        end
        stood = now == last and stood + 1 or 0
        last = now
        if stood ~= STILL or now == said or not now:find("%S") then
            return
        end
        say(now)
    end)
end

return gyakuten3ds
end
local gyakuten3ds = require("lib.gyakuten3ds")

-- The build: the game's own name for itself, which it keeps in memory from the title on.
if mem.read(0x1BB85224, 6) ~= "BB_jpn" then
    error("this script is for another build of the game", 0)
end

gyakuten3ds.read(0x1AFF0198, 0x1AFEFF84)
