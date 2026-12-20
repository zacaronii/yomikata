-- reader: title やるドラシリーズVol.3 サンパギータ (Yarudora Series Vol. 3: Sampaguita)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10067
-- reader: build 446bc14e2618c2c6c88d0a7dfe52e04813adacb4
-- reader: no hooks

-- The engine of Vol. 2 (games/ps1/SCPS-10056.lua), whose notes say how a scene is kept and why a line is read
-- while it is typed. Here TOKEN was found in snaps of the first line of the story, typing and then typed: the
-- one word pointing at the line while it typed, with TYPING (at Vol. 2's own place) inside it; once it was typed,
-- TOKEN pointed at the string after it, the wait for a press, as in Vol. 2. The two calls checked are Vol. 2's,
-- found here by the code around them.
--
-- A choice is said, once, on the choice channel with its answers a row each, so that a run paced on
-- the script can stop before a press answers it: while the game is in its menu routine, MENU
-- (lib/yarudora_choice.lua says how). The prompt to rename the hero, before the story, is a menu too.
--
-- Where it shows: lib/yarudora_canvas.lua says how a line is drawn into a canvas and boxed; here each line is one
-- string, typed into a canvas of its own (as seen in snaps of a line half typed: only that string's characters
-- drawn). This game's lists of what the video chip draws lie at LISTS. A choice gets no layout.
--
-- Disc 1 only.

local halfkana = require("lib.halfkana")
local yarudora_choice = require("lib.yarudora_choice")
local yarudora_canvas = require("lib.yarudora_canvas")

local TOKEN = 0x80128E18  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local MENU = 0x80027C14 -- the routine that runs while a menu is up
local LISTS, LISTS_END = 0x80080000, 0x80084000 -- where the game's two lists for the video chip lie

-- Two calls of the program that is there from power-on.
if mem.u32(0x800139B8) ~= 0x0C004C02 or mem.u32(0x80039BCC) ~= 0x0C00D571 then
    error("this script is for another build of the game", 0)
end

--- A choice's answer as text.
local function answer(bytes)
    return halfkana.fold(text.sjis(bytes))
end

local said -- the line last said, by where it is
local choice = yarudora_choice.watch(MENU, answer)
local canvas = yarudora_canvas.new(LISTS, LISTS_END)
local choices = 0

reader.on_state_loaded(function()
    reader.forget()
    said = nil
    choice.loaded()
    canvas.loaded()
end)

reader.on_frame(function()
    -- A choice: said once as it comes up, so that a run paced on the script can stop before a press answers it.
    -- The lines are looked at all the same: one can begin to type as soon as an answer is pressed.
    local answers = choice.frame()
    if answers then
        choices = choices + 1
        canvas.clear()
        reader.emit{ text = answers, channel = "choice", id = "choice-" .. choices }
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
    canvas.clear() -- a new line: the canvas is being drawn again
    local folded = halfkana.fold(text.sjis(bytes))
    local line = folded
    while line:sub(1, 3) == "\u{3000}" do -- every leading full-width blank (a pattern's + repeats a byte)
        line = line:sub(4)
    end
    if line ~= "" then
        reader.emit{ text = line, id = text.hash(line), window = "message" }
        canvas.show(yarudora_canvas.slots({ { text = line, lead = (#folded - #line) // 3 } }))
    end
end)
