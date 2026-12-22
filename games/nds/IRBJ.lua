-- reader: title ポケットモンスター ブラック (Pocket Monsters Black)
-- reader: reads the message window's rows once a page has typed out; where they're drawn
-- reader: version IRBJ
-- reader: build 7749dd46
-- reader: no hooks

-- How the game keeps what it shows: lib/pokemon5.lua.

local pokemon5 = require("lib.pokemon5")

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "POKEMON B\0\0\0IRBJ" then
    error("this script is for another build of the game", 0)
end

pokemon5.read{ layout = true } -- the layout checked on Black's pictures only
