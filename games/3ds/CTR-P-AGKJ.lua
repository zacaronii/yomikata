-- reader: title 逆転裁判5 (Gyakuten Saiban 5)
-- reader: reads the message window's page once it has typed out
-- reader: version CTR-P-AGKJ
-- reader: build 947386f8
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows: lib/gyakuten3ds.lua. The application's heap starts at FCRAM 0x6A00000 here:
-- the page's buffer is at heap 0x08579D3C and the count of its characters shown at 0x08579C24, 0x1AF79D3C and
-- 0x1AF79C24 where the core shows the FCRAM.
--
-- Not covered: who speaks (the window's name tab), the rows' breaks, choices and the court record's screens, the
-- case select and other menus. A name's reading the game shows in parentheses is said as the game shows it.

local gyakuten3ds = require("lib.gyakuten3ds")

-- The build: the game's own name for itself, which it keeps in memory from the title on.
if mem.read(0x1B7ECE20, 7) ~= "GS5_jpn" then
    error("this script is for another build of the game", 0)
end

gyakuten3ds.read(0x1AF79D3C, 0x1AF79C24)
