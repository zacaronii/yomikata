-- reader: title 逆転裁判5 (Gyakuten Saiban 5)
-- reader: reads the message window's page once it has typed out
-- reader: version CTR-P-AGKJ
-- reader: build 947386f8
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The scene's script is in the heap as UTF-8 markup (the RomFS's GMD files): pages between <PAGE> marks, with
-- waits, places and speakers as tags. The page in the window is copied, as it types, into a buffer of its own:
-- UTF-32 (little-endian), a code point to four bytes, with no end mark and no rows' breaks; a shorter page leaves
-- the tail of the one before it behind. How many of its characters are shown is a word of its own (SHOWN), which
-- rises as the page types and stands once it has. A page is the first SHOWN characters of the buffer, said once
-- SHOWN has stood the same for STILL frames and the page differs from the last said.
--
-- Both are read where the core shows the FCRAM (azahar_fcram_libretro.so, docs/harness.md): the application's
-- heap starts at FCRAM 0x6A00000 here, so its 0x08579D3C is 0x1AF79D3C. A snap keeps the FCRAM, so the same
-- addresses read over snaps.
--
-- Not covered: who speaks (the window's name tab), the rows' breaks, choices and the court record's screens, the
-- case select and other menus. A name's reading the game shows in parentheses is said as the game shows it.

local PAGE, SHOWN = 0x1AF79D3C, 0x1AF79C24
local MOST = 64
local STILL = 90 -- longer than the waits within a page (the count stands still while the script pauses)

-- The build: the game's own name for itself, which it keeps in memory from the title on.
if mem.read(0x1B7ECE20, 7) ~= "GS5_jpn" then
    error("this script is for another build of the game", 0)
end

local said, last, stood = nil, nil, 0

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
end)

local function page()
    local n = mem.u32(SHOWN)
    if not n or n <= 0 or n > MOST then
        return nil
    end
    local raw = mem.read(PAGE, 4 * n)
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

reader.on_frame(function()
    local now = page()
    if not now then
        last, stood = nil, 0
        return
    end
    stood = now == last and stood + 1 or 0
    last = now
    if stood ~= STILL or now == said or not now:find("%S") then
        return
    end
    said = now
    reader.emit{ text = now, channel = "dialogue", id = text.hash(now) }
end)
