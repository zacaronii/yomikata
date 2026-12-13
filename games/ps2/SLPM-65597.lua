-- reader: title DIGITAL DEVIL SAGA アバタール・チューナー (Digital Devil Saga: Avatar Tuner)
-- reader: reads the message windows' pages with who speaks, and a choice's answers
-- reader: version SLPM-65597
-- reader: build SLPM-65597-44865ce1
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps its windows, messages and text is in lib/dds3msg.lua; this is where its list of windows is (the
-- first record's window), read off the program: the code that walks the list in Nocturne is here too, in one place.
-- Not covered: what the game draws outside message windows (menus, battles, the pictures of the opening).

local dds3msg = require("lib.dds3msg")

local WINDOWS = 0x003D71AC

if mem.u32(0x00120000) ~= 0xA7A00632 or mem.u32(0x0019B63C) ~= 0x0C0676AC then
    error("this script is for another build of the game", 0)
end

dds3msg.start(WINDOWS, reader.data("tbl") or error("SLPM-65597.tbl is missing: the game's table of characters", 0))
