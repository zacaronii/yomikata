-- reader: title やるドラシリーズVol.4 雪割りの花 (Yarudora Series Vol. 4: Yukiwari no Hana)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10069
-- reader: build SCPS-10069
-- reader: no hooks
-- reader: no layout where the lines are drawn isn't looked into

-- The engine of Vol. 2 and Vol. 3 (games/ps1/SCPS-10056.lua, SCPS-10067.lua), whose notes say how a scene is kept
-- and why a line is read while it is typed; most of this game's program is Vol. 3's, the two calls checked
-- included (found by the code around them). TYPING is at Vol. 3's place. TOKEN was found in snaps of the first
-- line of the story once it was typed: the one word pointing at the string after the line (the wait for a
-- press), with TYPING inside that string, as in Vol. 3 after a line.
--
-- A choice is known by the game's mode word (MODE), as in Vol. 2 and Vol. 3, among the same words: found at the
-- first line, where it held Vol. 3's value for a line, against snaps of films and the opening's other screens,
-- where it held Vol. 3's value for a film. Several copies of it, 0x60 apart, changed with it.
--
-- Disc 1 only.

local halfkana = require("lib.halfkana")

local TOKEN = 0x8013224C  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local MODE, CHOOSING = 0x800A5BE8, 0x00010010 -- word: the game's mode; this value while a choice is up

-- Two calls of the program that is there from power-on.
if mem.u32(0x80013808) ~= 0x0C004B96 or mem.u32(0x800395C4) ~= 0x0C00D396 then
    error("this script is for another build of the game", 0)
end

local said -- the string last taken, by where it is
local pending = {} -- the strings of a line typed so far, one after another
local quiet = 0 -- frames since the last of them began to type
local QUIET = 20 -- frames with no new string before the line is said (its strings began 5 or 6 frames apart)
local choosing = false -- a choice is up, and has been said
local choices = 0

-- A line on screen can be typed from several strings, one after another, with no wait between: the game's own
-- line breaks, the text running on across them. They are said as one line: once one ends with a closing bracket,
-- once no new one has begun for QUIET frames, or before a choice or a line that opens with a bracket.
local OPENS = { ["『"] = true, ["「"] = true }
local CLOSES = { ["』"] = true, ["」"] = true }

local function say_pending()
    if #pending > 0 then
        local line = table.concat(pending)
        pending = {}
        reader.emit{ text = line, id = text.hash(line) }
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, pending, quiet, choosing = nil, {}, 0, false
end)

reader.on_frame(function()
    -- A choice: said once as it comes up, so that a run paced on the script can stop before a press answers it.
    -- Its answers aren't read (they turn round on screen, and nothing found yet points at them).
    -- The lines are looked at all the same: the mode word still says choice for a moment after one is answered,
    -- while the next line may type (and while a choice is up, no line is being typed). In Vol. 2 a line typed
    -- after one answer was on screen and not said, TOKEN and TYPING being elsewhere for it.
    if mem.u32(MODE) == CHOOSING then
        if not choosing then
            say_pending()
            choosing, choices = true, choices + 1
            reader.emit{ text = "[choice]", channel = "choice", id = "choice-" .. choices }
        end
    else
        choosing = false
    end
    quiet = quiet + 1
    if quiet >= QUIET then
        say_pending()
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
    local piece = halfkana.fold(text.sjis(bytes)):gsub("^\u{3000}+", "")
    if piece == "" then
        return
    end
    if OPENS[piece:sub(1, 3)] then
        say_pending()
    end
    pending[#pending + 1] = piece
    quiet = 0
    if CLOSES[piece:sub(-3)] then
        say_pending()
    end
end)
