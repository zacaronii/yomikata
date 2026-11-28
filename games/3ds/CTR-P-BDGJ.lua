-- reader: title 大逆転裁判 -成歩堂龍ノ介の冒險- (Dai Gyakuten Saiban: Naruhodou Ryuunosuke no Bouken)
-- reader: reads the message window's page once it has typed out
-- reader: version CTR-P-BDGJ
-- reader: build 8d8ae444
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows: as Gyakuten Saiban 5 and 6 do (lib/gyakuten3ds.lua). Where the core shows
-- the FCRAM, the page's buffer is at 0x1AEFA7AC and the count of its characters shown 0x164 before it, at
-- 0x1AEFA648. The buffer holds the page's characters alone: the furigana the window shows over some words are
-- not in it.
--
-- Not covered: who speaks (the window's name tab), the furigana, the rows' breaks, choices and the court
-- record's screens, the episode select and other menus, the opening film's narration.

local gyakuten3ds = require("lib.gyakuten3ds")

-- The build: the game's own name for itself, which it keeps in memory from the title on.
if mem.read(0x1B794474, 6) ~= "GO_jpn" then
    error("this script is for another build of the game", 0)
end

gyakuten3ds.read(0x1AEFA7AC, 0x1AEFA648)
