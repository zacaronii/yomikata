-- reader: title ポケットモンスター Ｘ (Pocket Monsters X)
-- reader: reads the talk window's page once it has stood
-- reader: version CTR-P-EKJA
-- reader: build 6f562d64
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows: lib/pokemon3ds.lua. Where the core shows the FCRAM, the window's header
-- was at 0x1AAA1560 in play, its page 0x30 bytes on; it is looked for again from 0x18000000 to 0x1C000000. The
-- game is played in Japanese (its first screen asks which language), in kana or kanji as chosen.
--
-- Not covered: who speaks, the rows' breaks, choices, the keyboard and the menus, the battles' own messages.

local pokemon3ds = require("lib.pokemon3ds")

-- The build: a key of 16 characters in the game's own program, which the console loads at FCRAM 0x77C4000
-- (0x1B7C4000 here); Pokémon Y has another there.
if mem.read(0x1B7CC670, 16) ~= "h0VRqB2YEgq39zvO" then
    error("this script is for another build of the game", 0)
end

pokemon3ds.read(0x1AAA1560, 0x18000000, 0x1C000000)
