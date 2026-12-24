-- reader: title 428 ～封鎖された渋谷で～ (428: Fuusa Sareta Shibuya de)
-- reader: reads the page of the story the scene's script has got to
-- reader: version ULJS00219
-- reader: build fdbb4181dd561d0f8abf1a6e69c467e8c66653fb
-- reader: no hooks
-- reader: no layout where the page is drawn isn't looked into

-- How the game keeps what it shows.
--
-- The story (to.sns on the disc, packed) is undone scene by scene into memory: a script of commands with the text
-- among them, in Shift-JIS. Where the script has got to (PC) stands just past the waits after the last line shown,
-- in an object on the heap whose place differs from one way of play to another. The object begins with four words
-- of its own (SIGN: 0, 0x00318280, 0, 1), PC at +0x14; it is found by them, a stretch of memory a frame, and kept
-- while they stay. Found in snaps of the first scene's pages one press apart, and the same object in snaps of a
-- new game, of a game continued from its save, and of the slot's screen, at three different places. The script also
-- checks that what PC points at is a scene's script (a label, "K" and digits, stands in the bytes before it).
--
-- In the script, 0x01 and Shift-JIS begin a line's text, which runs to a code 0x02 and a byte: 0x1C begins a
-- word's reading (left out), 0x1D its kanji (kept), 0x01 goes back to the line; 0x1B ends the row. Any other
-- code begins a chain of commands inside the line (a pause, a timed wait, a TIP's word, a gap) that runs to the
-- text going on (0x01 and a character): 0x43 in it draws "…", 0x2B and a byte "――", and the character 0x8157 after
-- a gap is drawn as a space. A line may begin with such marks: the same commands then stand before its first 0x01
-- ("…" as 43 02 01 00 each and 0F 01 08 after the last, "――" as 2B 01 and a byte), with a wait or another command
-- between at times. The dash's byte may be its length: 2 was seen drawn as ――, others in scripts only, and all
-- are read as ――. A page is the lines since the last "0x1F 0x00"
-- between lines (a page's end).
--
-- When to say it. PC moves on as the text types (a character's bytes a frame or so) and stops at the commands that
-- wait: for a press (0x1E 0x00: after a row's end, "02 1B 00 1E 00", or a line's text, "02 1E 00", the line going
-- on after the press), at a page's end (0x1F 0x00, after a line or after other commands), for a time, for a scene to
-- fade in, or at a label (the title's menu). At a press's wait and a page's end the press's mark is drawn, 2 to 4
-- frames after PC's last step (seen frame by frame on five pages, two of them ended by a fade); over the whole way
-- of play, every page drawn stood at one of them. A timed wait holds a scene's first lines while the window is
-- hidden, and lines that are never drawn. So a page is said once PC has stood STAND frames just past a press's wait
-- or a page's end, and differs from the last said.
--
-- Not covered: who speaks (the story's text names them in the line itself or not at all), choices, the TIPs, the
-- menus and the guide's windows.

local SIGN = string.pack("<I4I4I4I4", 0, 0x00318280, 0, 1)
local PC_AT = 0x14
local LOW, HIGH = 0x08800000, 0x0A000000
local CHUNK = 0x100000 - 16 -- bytes of memory looked through for the object in a frame (and its words over the edge)
local BACK = 0x1000 -- bytes of script read before PC
local STAND = 4 -- frames PC stands at a press's wait before the page is said: its mark is drawn by then
-- The bytes just before PC at a press's wait (after a line's text, after a row's end) and at a page's end.
local PRESS_WAITS = { "\x02\x1E\x00", "\x1B\x00\x1E\x00", "\x1F\x00" }

if mem.u32(0x08844000) ~= 0x46010001 or mem.u32(0x08904000) ~= 0x0E21EB91 then
    error("this script is for another build of the game", 0)
end

local function lead(b)
    return (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
end

--- Whether a line's text begins at `i` of `s`: 0x01, then a Shift-JIS character of two bytes.
local function begins(s, i)
    local a, b = s:byte(i + 1), s:byte(i + 2)
    return s:byte(i) == 0x01 and a and b and lead(a) and b >= 0x40 and b <= 0xFC
end

--- The marks the game draws by command before the text beginning at `i` (no further back than `from`, where the row
--- before ended), as Shift-JIS. Matched as whole commands, back from the text: 0x43 and 0x2B also stand in other
--- commands' numbers.
local function drawn_before(s, i, from)
    local out, j = "", i - 1 -- j: the last byte not yet looked at
    local function ends_with(pattern, length)
        if j - length + 1 < from or not s:sub(j - length + 1, j):find(pattern) then
            return false
        end
        j = j - length
        return true
    end
    while true do
        if ends_with("^\x0F\x01\x08$", 3) then
            while ends_with("^\x43\x02\x01\x00$", 4) do
                out = "\x81\x63" .. out
            end
        elseif ends_with("^\x2B\x01[\x01-\x0F]$", 3) then
            out = "\x81\x5C\x81\x5C" .. out
        elseif not (ends_with("^\x1E\x00$", 2) or ends_with("^\x25\x00$", 2) or ends_with("^\x23\x01.$", 3)
                or ends_with("^\x2D\x04\x00\x00\x00.$", 6)) then -- a gap, a wait: nothing drawn
            return out
        end
    end
end

--- The line beginning at `i`: its text (Shift-JIS) and where it ends, or nil if it isn't text throughout.
local function line_at(s, i)
    local out, mode, j = {}, "text", i + 1
    while j <= #s do
        local c = s:byte(j)
        if c == 0x02 then
            local code = s:byte(j + 1)
            if code == 0x1C or code == 0x1D then
                mode = code == 0x1C and "reading" or "base"
                j = j + ((s:byte(j + 2) == 0x01) and 3 or 2)
            elseif code == 0x01 then
                if mode == "base" then
                    mode = "text"
                end
                j = j + 2
            elseif code == 0x1B or code == 0x1F or not code then
                return table.concat(out), j -- the row (or the page) ends
            else
                -- A chain of commands inside the line (a pause, a timed wait, a TIP's word, a gap, "……"), up to the
                -- text going on: 0x01 and a character. 0x43 draws "…", 0x2B and a byte "――"; 0x2D waits (four bytes),
                -- 0x6C begins a TIP's word (four bytes, then its name to a zero). A row's end or a page's on the way
                -- ends the line, with what the chain drew.
                local k, drawn, goes_on = j + 1, {}, false
                while k <= #s and k <= j + 96 do
                    local b = s:byte(k)
                    if b == 0x01 and s:byte(k + 1) and lead(s:byte(k + 1)) then
                        goes_on = true
                        break
                    elseif (b == 0x02 and s:byte(k + 1) == 0x1B) or (b == 0x1F and s:byte(k + 1) == 0x00) then
                        break
                    elseif b == 0x6C then
                        local zero = s:find("\0", k + 5, true)
                        if not zero then
                            break
                        end
                        k = zero + 1
                    elseif b == 0x2D then
                        k = k + 5
                    elseif b == 0x2B then
                        drawn[#drawn + 1] = "\x81\x5C\x81\x5C"
                        k = k + 2
                    elseif b == 0x43 then
                        drawn[#drawn + 1] = "\x81\x63"
                        k = k + 1
                    else
                        k = k + 1
                    end
                end
                if k > #s and s:sub(j) == "\x02\x1E\x00" then
                    return table.concat(out), k -- PC at a press's wait inside the line: the line so far is drawn
                end
                if k > #s or k > j + 96 then
                    return nil, k -- the chain runs on past what is there: the line isn't all there yet
                end
                for _, d in ipairs(drawn) do
                    out[#out + 1] = d
                end
                if not goes_on then
                    return table.concat(out), k
                end
                if mode == "base" then
                    mode = "text"
                end
                j = k + 1
            end
        elseif lead(c) and j + 1 <= #s then
            if mode ~= "reading" then
                local ch = s:sub(j, j + 1)
                out[#out + 1] = ch == "\x81\x57" and "\x81\x40" or ch -- 0x8157 is drawn as a space
            end
            j = j + 2
        elseif c >= 0x20 and c <= 0x7E then
            if mode ~= "reading" then
                out[#out + 1] = string.char(c)
            end
            j = j + 1
        else
            return nil, j
        end
    end
    return nil, j
end

local holder, sweep = nil, LOW -- the object found, and where the search for it goes on

--- The object holding PC: the one kept while its words stay, else the search goes on a stretch a frame.
local function find_holder()
    if holder and mem.read(holder, #SIGN) == SIGN then
        return holder
    end
    holder = nil
    local s = mem.read(sweep, CHUNK + #SIGN)
    local at = 1
    while s do
        local i = s:find(SIGN, at, true)
        if not i then
            break
        end
        if (sweep + i - 1) % 4 == 0 then
            holder = sweep + i - 1
            break
        end
        at = i + 1
    end
    sweep = sweep + CHUNK
    if sweep >= HIGH then
        sweep = LOW
    end
    return holder
end

--- Whether the script `s`, read up to PC, ends in a press's wait or a page's end.
local function at_press_wait(s)
    for _, w in ipairs(PRESS_WAITS) do
        if s:sub(-#w) == w then
            return true
        end
    end
    return false
end

--- PC and the page on screen as Shift-JIS lines (nil when it isn't at a press's wait), or nil.
local function page()
    local at = find_holder()
    local pc = at and mem.u32(at + PC_AT)
    if not pc or pc < LOW + BACK or pc >= HIGH then
        return nil
    end
    local s = mem.read(pc - BACK, BACK)
    if not s or not s:find("K%d%d%u_%d%d%d%d") then
        return pc
    end
    if not at_press_wait(s) then
        return pc
    end
    local lines, broke, i, from = {}, false, 1, 1 -- from: where the row before, or its page, ended
    while i <= #s do
        if begins(s, i) then
            local text, stop = line_at(s, i)
            if text then
                if broke then
                    lines, broke = {}, false
                end
                lines[#lines + 1] = drawn_before(s, i, from) .. text
                i, from = stop, stop
            else
                i = i + 1
            end
        elseif s:byte(i) == 0x1F and s:byte(i + 1) == 0x00 then
            broke = true
            i, from = i + 2, i + 2
        else
            i = i + 1
        end
    end
    if #lines == 0 then
        return pc
    end
    return pc, lines
end

local last_said, last_pc, stood = nil, nil, 0

reader.on_state_loaded(function()
    last_said, last_pc, stood, holder, sweep = nil, nil, 0, nil, LOW
end)

reader.on_frame(function()
    local pc, lines = page()
    if pc ~= last_pc then
        last_pc, stood = pc, 0
    end
    stood = stood + 1
    local key = lines and table.concat(lines, "\n")
    if key and key ~= last_said and stood >= STAND then
        last_said = key
        reader.emit({ text = text.sjis(key) })
    end
end)
