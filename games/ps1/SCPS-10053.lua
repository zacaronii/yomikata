-- reader: title やるドラシリーズVol.1 ダブルキャスト (Yarudora Series Vol. 1: Double Cast)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10053 and SCPS-10054 (the two discs share one program)
-- reader: build 9a0ac19e2456f8caa981a151b3c6010ff0886f69
-- reader: no hooks

-- How the game keeps what it shows.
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
-- the script can stop before a press answers it: while the game is in its menu routine, MENU, as in
-- Vol. 2-4 (lib/yarudora_choice.lua says how). A menu shown again after one of its answers (questions asked in turn)
-- is said each time.
--
-- A line on screen can be typed from several strings one after another (as in Vol. 4): they are said joined.
--
-- Where it shows: lib/yarudora_canvas.lua says how the line is drawn into a canvas and boxed, the same canvas and
-- sprite as Vol. 2-4. This game's lists of what the video chip draws lie at LISTS. A choice gets no layout.
--
-- Checked through the opening and the first scene of disc 1.

local halfkana = require("lib.halfkana")
local yarudora_choice = require("lib.yarudora_choice")
local yarudora_canvas = require("lib.yarudora_canvas")

local TOKEN = 0x8011EFE4  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local LISTS, LISTS_END = 0x80079000, 0x8007D000 -- where the game's two lists for the video chip lie

-- Two calls of the program that is there from power-on.
if mem.u32(0x80011EE0) ~= 0x0C016C42 or mem.u32(0x80033708) ~= 0x0C006201 then
    error("this script is for another build of the game", 0)
end

local MENU = 0x80026E60 -- the routine that runs while a menu is up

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

-- A line whose bracket is still open when the game waits for a press runs on after it in the same canvas: what is
-- said next (unless it opens a bracket of its own) is boxed where it follows on. `open` holds that line's strings.
local open = nil

local function say_pending()
    if #pending > 0 then
        local pieces = {}
        for _, piece in ipairs(pending) do
            pieces[#pieces + 1] = piece.text
        end
        local line = table.concat(pieces)
        local first = pending[1].text
        local all = {}
        if open and not OPENS[first:sub(1, 3)] then
            table.move(open, 1, #open, 1, all)
        end
        local before = #all
        table.move(pending, 1, #pending, before + 1, all)
        local every = yarudora_canvas.slots(all)
        local slots = table.move(every, #every - utf8.len(line) + 1, #every, 1, {})
        pending = {}
        if CLOSES[line:sub(-3)] then
            open = nil
        elseif before > 0 or OPENS[first:sub(1, 3)] then
            open = all
        else
            open = nil
        end
        reader.emit{ text = line, id = text.hash(line), window = "message" }
        canvas.show(slots)
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, pending, quiet, open = nil, {}, 0, nil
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
        open = nil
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
    while piece:sub(1, 3) == "\u{3000}" do -- every leading full-width blank (a pattern's + repeats a byte)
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
