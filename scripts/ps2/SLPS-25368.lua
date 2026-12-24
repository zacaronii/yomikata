-- reader: title ゼノサーガ エピソードII 善悪の彼岸 (Xenosaga Episode II: Jenseits von Gut und Böse)
-- reader: reads the subtitles of the event movies, each line as it comes up
-- reader: version SLPS-25368 (disc 1; disc 2, SLPS-25369, runs the same program)
-- reader: build SLPS-25368-36487ccf
-- reader: no hooks
-- reader: no layout where a subtitle is drawn isn't looked into

-- How the game keeps what it shows.
--
-- An event movie's subtitles are a track of their own, loaded whole into memory with the movie: records one after
-- another, each a 16-bit time, the byte 0x01, a byte of its own, then a line in EUC-JP ending with a zero. A record
-- with an empty line clears the subtitle; a line of "$…;" marks only is a setting, not shown. CUE is a word that
-- points at the 0x01 of the record in effect: the line it names is the one on screen. Found in snaps of the opening
-- every 30 frames: 16 records in turn, each line on screen while CUE named it, none while it named a clear.
--
-- The scenes played in the engine, and the field, keep their lines elsewhere (the event scripts: lines of the same
-- kind, "[who]text", rows broken by a backslash and n); they aren't read here yet.
--
-- Not covered: the event scripts' talk, menus, fights. Not checked on disc 2.

local CUE = 0x0011F9E0 -- word: the record in effect, at its 0x01
local LOW, HIGH = 0x00100000, 0x02000000
local MOST = 0x100 -- bytes of a line looked at: more than one has
local STILL = 2 -- frames a record stands before its line is said

-- The build: two words of the game's code.
if mem.u32(0x00220000) ~= 0x0C0858CC or mem.u32(0x00140000) ~= 0x72725389 then
    error("this script is for another build of the game", 0)
end

--- The line of the record at `at`: its bytes without the "$…;" marks and with rows broken, "" for a clear or a
--- setting, nil if no record is there (the track written over, or not loaded).
local function line(at)
    if mem.u8(at) ~= 0x01 then
        return nil
    end
    local raw = mem.read(at + 2, MOST)
    if not raw then
        return nil
    end
    local out, i = {}, 1
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0 then
            break
        elseif b >= 0xA1 and b <= 0xFE then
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
        elseif b == 0x5C and raw:byte(i + 1) == 0x6E then -- a backslash and n: a new row
            out[#out + 1] = "\n"
            i = i + 2
        elseif b >= 0x20 and b < 0x7F then
            out[#out + 1] = string.char(b)
            i = i + 1
        else
            return nil
        end
    end
    if i > #raw then
        return nil -- no end within MOST: no line
    end
    return table.concat(out)
end

local last, stood, said = nil, 0, nil

reader.on_state_loaded(function()
    reader.forget()
    last, stood, said = nil, 0, nil
end)

reader.on_frame(function()
    local at = (mem.u32(CUE) or 0) & 0x01FFFFFF
    if at < LOW or at >= HIGH then
        last, stood = nil, 0
        return
    end
    stood = at == last and stood + 1 or 0
    last = at
    if stood ~= STILL or at == said then
        return
    end
    local bytes = line(at)
    if not bytes then
        return
    end
    said = at
    local shown = text.eucjp(bytes):gsub("^%s+", ""):gsub("%s+$", "")
    if shown ~= "" then
        reader.emit{ text = shown, channel = "dialogue", id = text.hash(at .. ":" .. bytes) }
    end
end)
