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
-- A choice is said, once, on the choice channel with its answers a row each, so that a run paced on the script can
-- stop before a press answers it. The answers are records ANSWERS_STRIDE bytes apart from ANSWERS (found offline in
-- snaps of four choices): a byte 1, two bytes, then the answer's string; the records end at a byte other than 1. They
-- may still hold the last choice's answers as it comes up, so the script waits up to WAIT frames for others (and says
-- "[choice]" if none come). When it is said comes from the game's mode, kept in a ring of 64 records from RING, as in
-- Vol. 1-3 (lib/yarudora_choice.lua says how). The ring was found at the first line, in Vol. 3's layout, holding
-- Vol. 3's values for a line and for films. The system's prompt to rename the hero turns one record: it is said too.
--
-- Disc 1 only.

local halfkana = require("lib.halfkana")
local yarudora_choice = require("lib.yarudora_choice")

local TOKEN = 0x8013224C  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local RING = 0x800A4FE8 -- the first of the mode's 64 records

-- Two calls of the program that is there from power-on.
if mem.u32(0x80013808) ~= 0x0C004B96 or mem.u32(0x800395C4) ~= 0x0C00D396 then
    error("this script is for another build of the game", 0)
end

local said -- the string last taken, by where it is
local pending = {} -- the strings of a line typed so far, one after another
local quiet = 0 -- frames since the last of them began to type
local QUIET = 20 -- frames with no new string before the line is said (its strings began 5 or 6 frames apart)
local choice = yarudora_choice.watch(RING)
local choices = 0
local ANSWERS, ANSWERS_STRIDE, MOST_ANSWERS = 0x80169319, 0x29, 4 -- the choice's answers (see above)
local WAIT = 30 -- frames to wait for a new choice's answers
local asked, waited, last_answers = false, 0, nil

--- `s` without the spaces (full-width or not) at its ends.
local function trim(s)
    local again = true
    while again do
        again = false
        for _, blank in ipairs({ "\u{3000}", " " }) do
            if s:sub(1, #blank) == blank then
                s, again = s:sub(#blank + 1), true
            end
            if #s >= #blank and s:sub(-#blank) == blank then
                s, again = s:sub(1, -#blank - 1), true
            end
        end
    end
    return s
end

--- The choice's answers as rows, or nil when there are none.
local function answers()
    local rows = {}
    for i = 0, MOST_ANSWERS - 1 do
        local at = ANSWERS + i * ANSWERS_STRIDE
        if mem.u8(at) ~= 1 then
            break
        end
        local bytes = mem.cstr(at + 3, ANSWERS_STRIDE - 3) or ""
        local row = trim(halfkana.fold(text.sjis(bytes)))
        if row ~= "" then
            rows[#rows + 1] = row
        end
    end
    if #rows == 0 then
        return nil
    end
    return table.concat(rows, "\n")
end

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
    said, pending, quiet = nil, {}, 0
    asked, waited, last_answers = false, 0, nil
    choice.loaded()
end)

reader.on_frame(function()
    -- A choice: said once as it comes up, so that a run paced on the script can stop before a press answers it.
    -- Its answers are said with it, once they are the new choice's (see above).
    -- The lines are looked at all the same: the mode still says choice for a moment after one is answered,
    -- while the next line may type (and while a choice is up, no line is being typed). In Vol. 2 a line typed
    -- after one answer was on screen and not said, TOKEN and TYPING being elsewhere for it.
    if choice.frame() then
        say_pending()
        asked, waited = true, 0
    end
    if asked then
        local rows = answers()
        waited = waited + 1
        if (rows and rows ~= last_answers) or waited >= WAIT then
            asked, last_answers = false, rows
            choices = choices + 1
            reader.emit{ text = rows or "[choice]", channel = "choice", id = "choice-" .. choices }
        end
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
