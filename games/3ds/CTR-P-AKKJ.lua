-- reader: title レイトン教授と奇跡の仮面 (Layton Kyouju to Kiseki no Kamen)
-- reader: reads the talk window's page once it has typed out
-- reader: version CTR-P-AKKJ
-- reader: build ce03b409
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows: lib/layton3ds.lua. Where the core shows the FCRAM, the window's array starts
-- at 0x14D62888 and the count of what has typed is at 0x1B32DCFA; the scene's script is looked for from
-- 0x1B000000 to 0x1BC00000.
--
-- Not covered: who speaks (the window's name tab), the furigana, the rows' breaks, the puzzles, the
-- investigation's screens and other menus, the films' subtitles.

local layton3ds = require("lib.layton3ds")

-- The build: the game's English title, which it keeps in memory in play.
if mem.read(0x1B153270, 32) ~= "Professor Layton and the Mask of" then
    error("this script is for another build of the game", 0)
end

layton3ds.read(0x14D62888, 0x1B32DCFA, 0x1B000000, 0x1BC00000)
