-- reader: title CLANNAD (Clannad, disc 1)
-- reader: reads the message window's line once it is up
-- reader: version ULJM05338
-- reader: build 0511468cbface2907de30c23e0fcfbf96c7e5d6c
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The scene's script (a .scr file of the disc's X4SCR, UTF-16) is loaded whole; the line in the window is
-- copied out of it, as it comes up, into a buffer of its own at a fixed place in user memory (LINE): UTF-16, the
-- low byte first, its length in characters the word before it. The buffer grows a character at a time as the
-- line types, so a line is said once it has stood the same for STILL frames. The window shows one line at a
-- time. Found by
-- structure in snaps of the opening: the one copy of the line on screen that changed with each press, at a fixed
-- address, its length beside it.
--
-- Not covered: who speaks, choices, menus.

local LINE, LENGTH = 0x08900214, 0x08900210
local MOST = 256 -- characters of a line, at most
local STILL = 30 -- frames a line stands before it is said: longer than a pause while it types

if mem.u32(0x08804100) ~= 0x2484111C or mem.u32(0x08810000) ~= 0xAC620208 then
    error("this script is for another build of the game", 0)
end

local said, last, stood = nil, nil, 0

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, nil, 0
end)

reader.on_frame(function()
    local n = mem.u32(LENGTH)
    if not n or n == 0 or n > MOST then
        return
    end
    local raw = mem.read(LINE, 2 * n)
    if not raw or #raw < 2 * n then
        return
    end
    if raw ~= last then
        last, stood = raw, 0
        return
    end
    stood = stood + 1
    if stood ~= STILL or raw == said then
        return
    end
    said = raw
    local line = text.utf16le(raw)
    if line:find("%S") then
        reader.emit{ text = line, channel = "dialogue", id = text.hash(line) }
    end
end)
