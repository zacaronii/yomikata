-- reader: title 逆転裁判6 (Gyakuten Saiban 6)
-- reader: reads the message window's page once it has typed out
-- reader: version CTR-P-BG6J
-- reader: build 95f88acd
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows: as Gyakuten Saiban 5 does (lib/gyakuten3ds.lua). Where the core shows the
-- FCRAM, the page's buffer is at 0x1AF3FB74 and the count of its characters shown 0xD8 before it, at 0x1AF3FA9C.
--
-- Not covered: who speaks (the window's name tab), the rows' breaks, choices and the court record's screens, the
-- episode select and other menus, the opening film's subtitles (drawn in the film). A name's reading the game
-- shows in parentheses is said as the game shows it.

local gyakuten3ds = require("lib.gyakuten3ds")

-- The build: the game's own name for itself, which it keeps in memory from the title on.
if mem.read(0x1BB64FC0, 7) ~= "GS6_jpn" then
    error("this script is for another build of the game", 0)
end

gyakuten3ds.read(0x1AF3FB74, 0x1AF3FA9C)
