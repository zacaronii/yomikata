-- reader: title やるドラシリーズVol.2 季節を抱きしめて (Yarudora Series Vol. 2: Kisetsu o Dakishimete)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10056
-- reader: build d21d5e9c5779fd15ea58aaf9e1032ac75332d062
-- reader: no hooks

-- How the game keeps what it shows: as Double Cast on the same engine (games/ps1/SCPS-10053.lua). TOKEN was found
-- in snaps of the opening, the one word pointing at the string after the line just typed, as Double Cast's does
-- (0x2E00 further on); TYPING is at Double Cast's own place.
--
--
-- A scene is loaded as a list of strings, one after another with a zero byte between: the names of the films,
-- pictures and sounds to play, one-letter commands ("#" waits for a press), and the lines, in Shift-JIS with
-- their hiragana as single bytes (lib/halfkana.lua). The scene runs on a stack of its own, and one word of
-- that stack (TOKEN) is the string the scene is at: a line while the game types it, then whatever comes next.
-- Nothing in memory says which line is on screen once it is typed: the game draws a line once and keeps the
-- picture. So a line is read while it is being typed, which takes a frame or so for each character.
--
-- A line is a string that doesn't start with a plain letter or sign (those are names of files and commands).
-- The list also has the lines that are only spoken, which the scene passes over without typing them: a line
-- is said here only when a second word (TYPING, on the game's main stack) points into it, as it does from
-- the first character typed. Both words are places on a stack: they held in every scene looked at, and a
-- scene that calls the same things from somewhere deeper would move them.
--
-- Read: the narration and the protagonist's lines, which the game types under the film. Not read: the other
-- characters' lines, which are in the list too but were only ever spoken in what was played, whatever the
-- game's lines setting (各種設定, 表示, 台詞設定).
--
-- A choice is said, once, on the choice channel with its answers a row each, so that a run paced on
-- the script can stop before a press answers it: while the game is in its menu routine, MENU
-- (lib/yarudora_choice.lua says how).
--
-- Where it shows: lib/yarudora_canvas.lua says how a line is drawn into a canvas and boxed; here, as in Vol. 3, each
-- line is one string, typed into a canvas of its own. This game's lists of what the video chip draws lie at LISTS
-- (found in the few snaps with a line up: fewer than for Vol. 3 and 4). A choice gets no layout.
--
-- Disc 1 only.

local halfkana = require("lib.halfkana")
local yarudora_choice = require("lib.yarudora_choice")
local yarudora_canvas = require("lib.yarudora_canvas")

local TOKEN = 0x80121DE4  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local MENU = 0x80026AD8 -- the routine that runs while a menu is up
local LISTS, LISTS_END = 0x8007B000, 0x8007F000 -- where the game's two lists for the video chip lie

-- Two calls of the program that is there from power-on.
if mem.u32(0x80013124) ~= 0x0C0049DD or mem.u32(0x80038250) ~= 0x0C00CE59 then
    error("this script is for another build of the game", 0)
end

-- The game draws a drop of sweat and a heart where its codes are 0x81CB and 0x81B8 (in Shift-JIS an arrow and the
-- sign for "is in"): they are given as it draws them.
local function drawn(bytes)
    return (halfkana.fold(text.sjis(bytes)):gsub("\u{21D2}", "\u{1F4A7}"):gsub("\u{2208}", "\u{2661}"))
end

local said -- the line last said, by where it is
local choice = yarudora_choice.watch(MENU, drawn)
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
    local folded = drawn(bytes)
    local line = folded
    while line:sub(1, 3) == "\u{3000}" do -- every leading full-width blank (a pattern's + repeats a byte)
        line = line:sub(4)
    end
    if line ~= "" then
        reader.emit{ text = line, id = text.hash(line), window = "message" }
        canvas.show(yarudora_canvas.slots({ { text = line, lead = (#folded - #line) // 3 } }))
    end
end)
