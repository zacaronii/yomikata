-- reader: title やるドラシリーズVol.3 サンパギータ (Yarudora Series Vol. 3: Sampaguita)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10067
-- reader: build SCPS-10067
-- reader: no hooks
-- reader: no layout where the lines are drawn isn't looked into

-- The engine of Vol. 2 (games/ps1/SCPS-10056.lua), whose notes say how a scene is kept and why a line is read
-- while it is typed. Here TOKEN was found in snaps of the first line of the story, typing and then typed: the
-- one word pointing at the line while it typed, with TYPING (at Vol. 2's own place) inside it; once it was typed,
-- TOKEN pointed at the string after it, the wait for a press, as in Vol. 2. The two calls checked are Vol. 2's,
-- found here by the code around them.
--
-- A choice is known by the game's mode word (MODE), as in Vol. 2, with Vol. 2's values (a line typing, a film, a
-- choice) and the same words around it. Found in a snap with the first choice of the first scene up, against
-- snaps of lines typed, lines only spoken, films and the screens before the story, of which none held the choice
-- value. Two more copies of it, 0x60 further on each, changed with it in every snap.
--
-- Disc 1 only.

local halfkana = require("lib.halfkana")

local TOKEN = 0x80128E18  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local MODE, CHOOSING = 0x8009C350, 0x00010010 -- word: the game's mode; this value while a choice is up

-- Two calls of the program that is there from power-on.
if mem.u32(0x800139B8) ~= 0x0C004C02 or mem.u32(0x80039BCC) ~= 0x0C00D571 then
    error("this script is for another build of the game", 0)
end

local said -- the line last said, by where it is
local choosing = false -- a choice is up, and has been said
local choices = 0

reader.on_state_loaded(function()
    reader.forget()
    said, choosing = nil, false
end)

reader.on_frame(function()
    -- A choice: said once as it comes up, so that a run paced on the script can stop before a press answers it.
    -- Its answers aren't read (they turn round on screen, and nothing found yet points at them).
    -- The lines are looked at all the same: the mode word still says choice for a moment after one is answered,
    -- while the next line may type (and while a choice is up, no line is being typed). That catches some lines
    -- typed straight after an answer, not all (in Vol. 2 a line typed after one answer was on screen and not said,
    -- TOKEN and TYPING being elsewhere for it).
    if mem.u32(MODE) == CHOOSING then
        if not choosing then
            choosing, choices = true, choices + 1
            reader.emit{ text = "[choice]", channel = "choice", id = "choice-" .. choices }
        end
    else
        choosing = false
    end
    local at = mem.u32(TOKEN)
    if not at or at < RAM or at >= RAM_END then
        said = nil
        return
    end
    if at == said then
        return
    end
    local bytes = mem.cstr(at, LONGEST)
    if not bytes or bytes == "" or bytes:byte(1) < 0x80 then
        said = nil
        return
    end
    -- Only a line the game is typing: the scene also passes over the lines that are only spoken.
    local typed = mem.u32(TYPING)
    if not typed or typed <= at or typed > at + #bytes then
        return
    end
    said = at
    local line = halfkana.fold(text.sjis(bytes)):gsub("^\u{3000}+", "")
    if line ~= "" then
        reader.emit{ text = line, id = text.hash(line) }
    end
end)
