-- reader: title やるドラシリーズVol.4 雪割りの花 (Yarudora Series Vol. 4: Yukiwari no Hana)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10069
-- reader: build 2fda3b9e79b71a727d6d787b43dbb584f49a7752
-- reader: no hooks

-- The engine of Vol. 2 and Vol. 3 (games/ps1/SCPS-10056.lua, SCPS-10067.lua), whose notes say how a scene is kept
-- and why a line is read while it is typed; most of this game's program is Vol. 3's, the two calls checked
-- included (found by the code around them). TYPING is at Vol. 3's place. TOKEN was found in snaps of the first
-- line of the story once it was typed: the one word pointing at the string after the line (the wait for a
-- press), with TYPING inside that string, as in Vol. 3 after a line.
--
-- A choice is said, once, on the choice channel with its answers a row each, so that a run paced on the script can
-- stop before a press answers it: while the game is in its menu routine, MENU, as in Vol. 1-3
-- (lib/yarudora_choice.lua says how). The prompts to rename the hero and to save run in it: they are said too.
--
-- Where it shows: lib/yarudora_canvas.lua says how the line is drawn into a canvas and boxed. This game's lists of
-- what the video chip draws lie at LISTS. A choice gets no layout.
--
-- Disc 1 only.

local halfkana = require("lib.halfkana")
local yarudora_choice = require("lib.yarudora_choice")
local yarudora_canvas = require("lib.yarudora_canvas")

local TOKEN = 0x8013224C  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local MENU = 0x80027BCC -- the routine that runs while a menu is up
local LISTS, LISTS_END = 0x80084000, 0x80088000 -- where the game's two lists for the video chip lie

-- Two calls of the program that is there from power-on.
if mem.u32(0x80013808) ~= 0x0C004B96 or mem.u32(0x800395C4) ~= 0x0C00D396 then
    error("this script is for another build of the game", 0)
end

--- A choice's answer as text.
local function answer(bytes)
    return halfkana.fold(text.sjis(bytes))
end

local said -- the string last taken, by where it is
local pending = {} -- the strings of a line typed so far, one after another
local quiet = 0 -- frames since the last of them began to type
local QUIET = 20 -- frames with no new string before the line is said (its strings began 5 or 6 frames apart)
local choice = yarudora_choice.watch(MENU, answer)
local canvas = yarudora_canvas.new(LISTS, LISTS_END)
local choices = 0

-- A line on screen can be typed from several strings, one after another, with no wait between: the game's own
-- line breaks, the text running on across them. They are said as one line: once one ends with a closing bracket,
-- once no new one has begun for QUIET frames, or before a choice or a line that opens with a bracket.
local OPENS = { ["『"] = true, ["「"] = true }
local CLOSES = { ["』"] = true, ["」"] = true }

local function say_pending()
    if #pending > 0 then
        local pieces = {}
        for _, piece in ipairs(pending) do
            pieces[#pieces + 1] = piece.text
        end
        local line = table.concat(pieces)
        local slots = yarudora_canvas.slots(pending)
        pending = {}
        reader.emit{ text = line, id = text.hash(line), window = "message" }
        canvas.show(slots)
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, pending, quiet = nil, {}, 0
    canvas.loaded()
    choice.loaded()
end)

reader.on_frame(function()
    -- A choice: said once as it comes up, so that a run paced on the script can stop before a press answers it.
    -- The lines are looked at all the same: one can begin to type as soon as an answer is pressed.
    local answers = choice.frame()
    if answers then
        say_pending()
        choices = choices + 1
        canvas.clear()
        reader.emit{ text = answers, channel = "choice", id = "choice-" .. choices }
    end
    quiet = quiet + 1
    if quiet >= QUIET then
        say_pending()
    end
    canvas.frame()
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
    local folded = halfkana.fold(text.sjis(bytes))
    local piece = folded
    while piece:sub(1, 3) == "\u{3000}" do -- leading full-width blanks (a pattern's + would repeat only a byte)
        piece = piece:sub(4)
    end
    if piece == "" then
        return
    end
    if OPENS[piece:sub(1, 3)] then
        say_pending()
    end
    canvas.clear() -- a new string: the canvas is being drawn again
    pending[#pending + 1] = { text = piece, lead = (#folded - #piece) // 3 }
    quiet = 0
    if CLOSES[piece:sub(-3)] then
        say_pending()
    end
end)
