-- reader: title かまいたちの夜2 特別篇 (Kamaitachi no Yoru 2 Tokubetsu-hen)
-- reader: reads the story's text as it is typed, a sentence at a time, with its furigana
-- reader: version ULJM05110
-- reader: build 7501692ee178670fea72a80406e397622611dd47
-- reader: no hooks
-- reader: no layout the text is drawn over the whole picture, and where isn't looked into

-- How the game keeps what it shows: lib/kamaitachi2.lua, the PS2 game's story program
-- (PSP_GAME/USRDIR/SCENARIO/scenario.sn4 here), loaded whole into user memory. The word that says where it has
-- got to was found in snaps of the opening's narration: of the words pointing into the program, the one that
-- stood inside the piece being typed, then just past the pieces on screen, then further on, as the story went.
-- The player's names are where the PS2 game keeps them, 12 and 25 bytes after that word.

local kamaitachi2 = require("lib.kamaitachi2")

-- The build: two words of the game's program where it is loaded, once the game has started (not at power-on).
if mem.u32(0x08804100) ~= 0x244466AC or mem.u32(0x08910000) ~= 0x8FA30010 then
    error("this script is for another build of the game", 0)
end

kamaitachi2.read(0x091C6600, 0x08800000, 0x0A000000)
