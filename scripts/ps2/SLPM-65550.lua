-- reader: title Remember11 -the age of infinity- (Remember11: The Age of Infinity)
-- reader: reads the message window's line and its speaker
-- reader: version SLPM-65550
-- reader: build SLPM-65550-b33522cd
-- reader: no hooks
-- reader: no layout where the window's rows are drawn isn't looked into

-- How the game keeps what it shows: as Ever17 on the same engine (games/ps2/SLPS-25149.lua). A scene's script
-- (MAC.AFS, packed on the disc as Ever17's is) is loaded whole, Shift-JIS strings each ended by a zero byte,
-- and the line being shown is copied out of it to LINE as it starts to type: whole from its first frame,
-- without the marks it ends with ("%K" waits for a button, "%P" ends the page). The word before LINE points
-- into the script, past that line. Found by structure in snaps of the prologue: the one copy of the line on
-- screen with no marks after it and a pointer into the script before it, at Ever17's place in its own program.
--
-- Marks inside a line: "%N" starts a new row; "%p", "%O" and "%T" with a number are pauses and the like. A
-- spoken line has its speaker's name before its opening bracket, shown in a box of its own: the name is given
-- as the speaker. (Ever17 keeps the name's length in a word of its own; here it is taken from the bracket.)
--
-- The line types slowly, whatever the text speed set in the options (the prologue's, at least). The word 16
-- bytes before LINE (SHOWN) is 0 while it types and 1 once it is all drawn: found in snaps of the prologue, 0 in
-- every snap of a line half typed and 1 in every one of a line whole. A line is said then.
--
-- LINE keeps a line after the window has gone: a line is said once, as it comes.
--
-- Checked in the harness from the prologue's first line through its first choice and the next scene. Not
-- covered: choices; the backlog, the menus and the memory card's messages.

local LINE = 0x00AFCF80 -- the line shown, a Shift-JIS string
local SHOWN = LINE - 16 -- word: 1 once the line is all drawn, 0 while it types
local MOST = 512 -- bytes of a line
local NAMED = 12 -- characters a speaker's name has at most

if mem.u32(0x001001E8) ~= 0x0C0774AA or mem.u32(0x001391FC) ~= 0x0C06DB54 then
    error("this script is for another build of the game", 0)
end

--- A line without the engine's marks: its text, and the speaker's name before an opening bracket apart.
local function parts(line)
    line = line:gsub("%%N", "\n"):gsub("%%[A-Za-z]+%d*", "")
    -- The name runs to the first opening bracket (found plainly: a bracket is several bytes, not a class).
    local at = line:find("「", 1, true)
    if at and at > 1 then
        local name = line:sub(1, at - 1)
        if not name:find("%s") and not name:find("『", 1, true) and text.len(name) <= NAMED then
            return line:sub(at), name
        end
    end
    return line, nil
end

local waiting -- the line of the tick before

reader.on_state_loaded(function()
    reader.forget()
    waiting = nil
end)

reader.on_frame(function()
    local bytes = mem.cstr(LINE, MOST)
    if not bytes or bytes == "" then
        reader.forget("line")
        waiting = nil
        return
    end
    -- A line is taken on the second tick it is there: a look may fall mid-copy.
    if bytes ~= waiting then
        waiting = bytes
        return
    end
    -- The line is whole in LINE from its first frame but types slowly: it is said once it is all drawn.
    if mem.u32(SHOWN) ~= 1 then
        return
    end
    if reader.changed("line", bytes) then
        local shown, speaker = parts(text.sjis(bytes))
        if shown:find("%S") and not shown:find("\u{FFFD}", 1, true) then
            reader.emit{ text = shown, speaker = speaker, channel = "dialogue", id = text.hash(bytes) }
        end
    end
end)
