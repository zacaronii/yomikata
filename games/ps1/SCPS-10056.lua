-- reader: title やるドラシリーズVol.2 季節を抱きしめて (Yarudora Series Vol. 2: Kisetsu o Dakishimete)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10056
-- reader: build SCPS-10056
-- reader: no hooks
-- reader: no layout where the lines are drawn isn't looked into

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
-- game's lines setting (各種設定, 表示, 台詞設定); and choices, of which none came up.
--
-- A choice is known by the game's mode word (MODE), which holds one value (CHOOSING) exactly while the answers
-- are up: found in snaps a few frames apart around two choices of the first scene, and held in none of the
-- snaps of lines typed, lines only spoken or films. It is said, once, on the choice channel as "[choice]": its
-- answers are not read.
--
-- Disc 1 only.

local halfkana = require("lib.halfkana")

local TOKEN = 0x80121DE4  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local MODE, CHOOSING = 0x80095170, 0x00010010 -- word: the game's mode; this value while a choice is up

-- Two calls of the program that is there from power-on.
if mem.u32(0x80013124) ~= 0x0C0049DD or mem.u32(0x80038250) ~= 0x0C00CE59 then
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
    -- typed straight after an answer, not all: after one choice of the first scene the line typed is on screen and
    -- not said, TOKEN and TYPING being elsewhere for it (a deeper call, as Double Cast's notes have it).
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
    -- The game draws a note and a heart where its codes are 0x81CB and 0x81B8 (in Shift-JIS an arrow and the
    -- sign for "is in"): they are given as it draws them.
    local line = halfkana.fold(text.sjis(bytes)):gsub("^\u{3000}+", ""):gsub("\u{21D2}", "\u{266A}"):gsub("\u{2208}", "\u{2661}")
    if line ~= "" then
        reader.emit{ text = line, id = text.hash(line) }
    end
end)
