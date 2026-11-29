-- reader: title かまいたちの夜2 監獄島のわらべ唄 (Kamaitachi no Yoru 2: Kangoku-jima no Warabe-uta)
-- reader: reads the story's text as it is typed, a sentence at a time, with its furigana
-- reader: version SLPS-25135
-- reader: build SLPS-25135-30690da2
-- reader: no hooks
-- reader: no layout the text is drawn over the whole picture, and where isn't looked into

-- How the game keeps what it shows: lib/kamaitachi2.lua.

local kamaitachi2 = require("lib.kamaitachi2")

if mem.u32(0x00100084) ~= 0x0C074E50 or mem.u32(0x00175CF4) ~= 0x0C05D048 then
    error("this script is for another build of the game", 0)
end

kamaitachi2.read(0x01F575C8, 0x01000000, 0x02000000)
