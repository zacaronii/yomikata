-- reader: title DIGITAL DEVIL SAGA アバタール・チューナー2 (Digital Devil Saga 2)
-- reader: reads the message windows' pages with who speaks, and a choice's answers
-- reader: version SLPM-65795
-- reader: build SLPM-65795-e47c1a9c
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps its windows, messages and text is in lib/dds3msg.lua; this is where its list of windows is (the
-- first record's window), read off the program: the code that walks the list in Nocturne is here too, in one place.
-- Not covered: what the game draws outside message windows (menus, battles, the pictures of the opening).

local dds3msg = require("lib.dds3msg")

local WINDOWS = 0x004523CC

if mem.u32(0x00120000) ~= 0x26F70001 or mem.u32(0x001A28C0) ~= 0x26020024 then
    error("this script is for another build of the game", 0)
end

dds3msg.start(WINDOWS, reader.data("tbl") or error("SLPM-65795.tbl is missing: the game's table of characters", 0))
