-- reader: title やるドラシリーズVol.1 ダブルキャスト (Yarudora Series Vol. 1: Double Cast)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10053 and SCPS-10054 (the two discs share one program)
-- reader: build 9a0ac19e2456f8caa981a151b3c6010ff0886f69
-- reader: no hooks
-- reader: no layout where the lines are drawn isn't looked into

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
-- A choice is said, once, on the choice channel as "[choice]" (its answers are not read), so that a run paced on
-- the script can stop before a press answers it. It is known as in Vol. 2-4 (games/ps1/SCPS-10056.lua and on) by
-- the game's mode, which here is kept in a ring of 64 records 0x60 apart (found in states of this game in Vol. 2's
-- layout: a return address, a pointer to the word before the mode, two words, the mode). Each record takes the mode
-- of its moment: a line typing 0x000C0003, a film 0x00A00010, a choice up 0x00010010. All 64 held the choice in snaps
-- at each of three choices, none in snaps of lines or films; just after an answer most still hold it (63 or 64)
-- and they turn over the next frames, a few at a time. So a choice is said when all 64 hold it, and again only once
-- fewer have: a menu shown again after one of its answers (questions asked in turn) is said each time.
--
-- A line on screen can be typed from several strings one after another (as in Vol. 4): they are said joined.
--
-- Checked through the opening and the first scene of disc 1.

local halfkana = require("lib.halfkana")

local TOKEN = 0x8011EFE4  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line

-- Two calls of the program that is there from power-on.
if mem.u32(0x80011EE0) ~= 0x0C016C42 or mem.u32(0x80033708) ~= 0x0C006201 then
    error("this script is for another build of the game", 0)
end

local RING, RECORDS, STRIDE, CHOOSING = 0x80091DE8, 64, 0x60, 0x00010010 -- the mode's records; a choice up

local function choice_up()
    for i = 0, RECORDS - 1 do
        if mem.u32(RING + i * STRIDE) ~= CHOOSING then
            return false
        end
    end
    return true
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
    if choice_up() then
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
