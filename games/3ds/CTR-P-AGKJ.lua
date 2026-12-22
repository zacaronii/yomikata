-- reader: title 逆転裁判5 (Gyakuten Saiban 5)
-- reader: reads the message window's page once it has typed out; where it's drawn
-- reader: version CTR-P-AGKJ
-- reader: build 947386f8
-- reader: no hooks

-- How the game keeps what it shows: lib/gyakuten3ds.lua. The application's heap starts at FCRAM 0x6A00000 here:
-- the page's buffer is at heap 0x08579D3C and the count of its characters shown at 0x08579C24, 0x1AF79D3C and
-- 0x1AF79C24 where the core shows the FCRAM.
--
-- Where it's drawn (lib/gyakuten3ds.lua's layout): the page's <E800> number is the word at 0x1AF79C2C and the
-- heap address of the scene's markup the word at 0x1AF79BFC (a heap address is 0x12A00000 below the FCRAM's).
-- The frame is the top screen (400 by 240) over the bottom one: the window's first cell is at (48, 188) on it, each
-- character steps 17 (kana, kanji and the narrow dots alike), a row is 27 below the last, 18 columns fit before the
-- page's arrow and 2 rows above the top screen's foot; a row the markup centres (a place and time's card) has its
-- middle at 201, its half width rounded up to the left of it. A box is the pen's cell, 17 by 18 (the glyphs' ink, its
-- faint edge too, lies in its columns 1 to 16 and rows 1 to 17). Read off the bar's pictures.
--
-- Not covered: who speaks (the window's name tab), the rows' breaks in what is said, choices and the court
-- record's screens, the case select and other menus. A name's reading the game shows in parentheses is said as the
-- game shows it.

local gyakuten3ds = require("lib.gyakuten3ds")

-- The build: the game's own name for itself, which it keeps in memory from the title on.
if mem.read(0x1B7ECE20, 7) ~= "GS5_jpn" then
    error("this script is for another build of the game", 0)
end

gyakuten3ds.read(0x1AF79D3C, 0x1AF79C24, {
    number = 0x1AF79C2C, markup = 0x1AF79BFC, heap = 0x12A00000, origin = { 48, 188 }, step = 17, pitch = 27,
    cell = { 17, 18 }, columns = 18, rows = 2, centre = 201, space = { 400, 480 },
})
