-- reader: title ポケットモンスター ホワイト (Pocket Monsters White)
-- reader: reads the message window's rows once a page has typed out
-- reader: version IRAJ
-- reader: build 1b1a44c9
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows: lib/pokemon5.lua.

local pokemon5 = require("lib.pokemon5")

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "POKEMON W\0\0\0IRAJ" then
    error("this script is for another build of the game", 0)
end

pokemon5.read()
