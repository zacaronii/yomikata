-- reader: title ゼノサーガ エピソードII 善悪の彼岸 (Xenosaga Episode II: Jenseits von Gut und Böse)
-- reader: reads the subtitles of the event movies and of the scenes played in the engine, each line as it comes up
-- reader: version SLPS-25368 (disc 1; disc 2, SLPS-25369, runs the same program)
-- reader: build SLPS-25368-36487ccf
-- reader: no hooks
-- reader: no layout where a subtitle is drawn isn't looked into

-- How the game keeps what it shows.
--
-- Whatever plays, an event movie or a scene in the engine, the subtitle on screen is set out in one place, LINE:
-- a setting of "$…;" marks ending with a zero ("$bg3;$prop1;…"), then records, each a 16-bit time, the byte 0x01,
-- a byte of its own (where the row starts across) and EUC-JP text. A line of two rows is one record whose rows are
-- joined by a new line and the next row's 0x01 and byte; a record ends with a zero. A record of "$…;" marks only
-- is a setting, and one with no text (0x01 0xFF 0x00) clears the subtitle. The movies' lines
-- come from a track loaded with each, the engine's scenes' from the event scripts' lines (as on the disc, in
-- XENOSAGA.01); both are copied here. Found in snaps of the opening's movie and of the first scene in the engine,
-- every 30 frames, against their pictures.
--
-- When a scene ends, its last line is left here while nothing is shown, and no flag that says a subtitle is up was
-- found: a line is said once, as it is set out, and its leaving isn't seen.
--
-- Not covered: talk in the field, menus, fights. Not checked on disc 2.

local LINE = 0x008D4800 -- where the setting and the line are found: the setting starts within HEAD bytes
local HEAD = 0x100
local MOST = 0x200 -- bytes looked at: the setting and a line of two rows
local STILL = 2 -- frames a line stands before it is said

-- The build: two words of the game's code.
if mem.u32(0x00220000) ~= 0x0C0858CC or mem.u32(0x00140000) ~= 0x72725389 then
    error("this script is for another build of the game", 0)
end

--- The text of one record's bytes (after its 0x01 and byte): rows broken, "$…;" marks left out; nil if the bytes
--- aren't a record's.
local function text_of(raw)
    local out, i = {}, 1
    while i <= #raw do
        local b = raw:byte(i)
        if b >= 0xA1 and b <= 0xFE then
            local t = raw:byte(i + 1)
            if not t or t < 0xA1 or t > 0xFE then
                return nil
            end
            out[#out + 1] = raw:sub(i, i + 1)
            i = i + 2
        elseif b == 0x24 then -- "$": a mark, to its ";"
            local e = raw:find(";", i, true)
            if not e then
                return nil
            end
            i = e + 1
        elseif b == 0x0A and raw:byte(i + 1) == 0x01 then -- a new row: its 0x01 and byte
            out[#out + 1] = "\n"
            i = i + 3
        elseif b >= 0x20 and b < 0x7F then
            out[#out + 1] = string.char(b)
            i = i + 1
        else
            return nil
        end
    end
    return table.concat(out)
end

--- The line set out now: its bytes as kept (for telling one from the next) and its text, "" while it is cleared,
--- or nil if no setting is there.
local function current()
    local raw = mem.read(LINE, MOST)
    if not raw then
        return nil
    end
    local at = raw:find("$bg", 1, true)
    if not at or at > HEAD then
        return nil
    end
    local i = raw:find("\0", at, true) -- the setting's end
    local last_bytes, last_text = nil, ""
    while i and i + 4 <= #raw and raw:byte(i + 3) == 0x01 do -- a record: its time, 0x01, its byte, its text
        local e = raw:find("\0", i + 5, true)
        if not e then
            return nil
        end
        local body = raw:sub(i + 5, e - 1)
        local t = text_of(body)
        if t == nil then
            break
        end
        if t ~= "" or body == "" then -- a line, or a clear; a setting is passed over
            last_bytes, last_text = raw:sub(i + 3, e - 1), t
        end
        i = e
    end
    if not last_bytes then
        return nil
    end
    return last_bytes, last_text
end

local last, stood, said = nil, 0, nil

reader.on_state_loaded(function()
    reader.forget()
    last, stood, said = nil, 0, nil
end)

reader.on_frame(function()
    local bytes, line = current()
    if not bytes then
        last, stood = nil, 0
        return
    end
    stood = bytes == last and stood + 1 or 0
    last = bytes
    if stood ~= STILL or bytes == said then
        return
    end
    said = bytes
    local shown = text.eucjp(line):gsub("^%s+", ""):gsub("%s+$", "")
    if shown ~= "" then
        reader.emit{ text = shown, channel = "dialogue", id = text.hash(bytes) }
    end
end)
