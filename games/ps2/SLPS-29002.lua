-- reader: title ゼノサーガ エピソードI 力への意志 (Xenosaga Episode I: Der Wille zur Macht)
-- reader: reads the talk windows, with the speaker's name, and the subtitles of the scenes played in the engine
-- reader: version SLPS-29002
-- reader: build SLPS-29002-a3d63039
-- reader: no hooks
-- reader: no layout where a window or a subtitle is drawn isn't looked into

-- How the game keeps what it shows.
--
-- One object, WINDOW, in the program's own data, holds what a talk window or a scene's subtitle shows. Three
-- words in it point at the rows, top first (they turn round as a window scrolls); a row is EUC-JP text ending with
-- a zero, a new line closing a row that's done. A colour is the byte 0x19 and one more (0x19 0x01 to start it,
-- 0x19 0x00 to end it), so a zero after 0x19 doesn't end the row; the byte 0x01 and one more is a mark of the
-- message's left in a row, showing nothing. Another word points at the speaker's name, empty
-- when no one is named.
--
-- The byte STATE has its lowest bit set while something is up, and the next bit once a talk window's page is
-- whole. The half word KIND tells the two apart: 3 for a talk window, whose page is typed a character every two
-- frames; 4 for a scene's subtitle, written whole in one frame and cleared before the next
-- line (its last frame adds a colour's end, which doesn't change what is shown). The rows are left as they were
-- when a window closes.
--
-- A talk window waits for a press with the half word PHASE at 0x08 (where the message breaks, or ends) or 0x11
-- (when its rows are full and the message goes on). After a press at 0x11 it scrolls up a row at a time, typing
-- the rest beneath; while it scrolls the rows are half one screen, half the next, and the next bit stays set, so
-- only what stands while it waits is said.
--
-- Found in snaps of the opening from power-on (the training in VR, its fight, the first scenes after it), every 2
-- frames while a page was typed, and by a script that wrote out the object every frame it changed, each set
-- against the pictures.
--
-- Not covered: the opening's movies (their subtitles are in the pictures), the fights' messages (kept elsewhere),
-- menus and choices.

local WINDOW = 0x004D7B90 -- the object
local STATE = WINDOW + 0x10 -- lowest bit: something is up; next bit: a talk window's page is whole
local PHASE = WINDOW + 0x14 -- a talk window's: 0x08 or 0x11 while it waits for a press
local KIND = WINDOW + 0x16 -- 3: a talk window; 4: a scene's subtitle
local NAME = WINDOW + 0xA8 -- points at the speaker's name
local ROWS = WINDOW + 0x184 -- three words pointing at the rows, top first
local ROW_MOST = 0x90 -- bytes a row may take
local STILL = 2 -- frames a page stands before it is said

-- The build: two words of the game's code.
if mem.u32(0x00240000) ~= 0x2404001B or mem.u32(0x00300000) ~= 0x0040282D then
    error("this script is for another build of the game", 0)
end

--- A pointer's address in main memory, or nil if it isn't one into the object's rows.
local function aimed(word)
    local address = (word or 0) & 0x1FFFFFFF
    if address < WINDOW or address >= WINDOW + 0x1000 then
        return nil
    end
    return address
end

--- What a row's bytes show, colours left out and a closing new line dropped; nil if a byte isn't understood.
local function row_at(address)
    local raw = mem.read(address, ROW_MOST) or ""
    local out, i = {}, 1
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0 then
            break
        elseif b == 0x19 or b == 0x01 then -- a colour, or a mark the message had, and its byte
            i = i + 2
        elseif b == 0x0A then
            i = i + 1
        elseif b >= 0xA1 and b <= 0xFE then -- an EUC-JP pair
            out[#out + 1] = raw:sub(i, i + 1)
            i = i + 2
        elseif b == 0x8E then -- a half-width kana
            out[#out + 1] = raw:sub(i, i + 1)
            i = i + 2
        elseif b >= 0x20 and b < 0x7F then
            out[#out + 1] = raw:sub(i, i)
            i = i + 1
        else
            return nil
        end
    end
    return table.concat(out)
end

--- What is up now: its text (rows broken) and its speaker; nil if nothing whole is up.
local function current()
    local state = mem.u8(STATE) or 0
    if state & 1 == 0 then
        return nil
    end
    local kind = mem.u16(KIND)
    if kind == 3 then
        local phase = mem.u16(PHASE)
        if state & 2 == 0 or (phase ~= 0x08 and phase ~= 0x11) then -- being typed, or scrolling
            return nil
        end
    elseif kind ~= 4 then
        return nil
    end
    local rows = {}
    for k = 0, 2 do
        local address = aimed(mem.u32(ROWS + 4 * k))
        if not address then
            return nil
        end
        local row = row_at(address)
        if not row then
            return nil
        end
        if row ~= "" then
            rows[#rows + 1] = row
        end
    end
    if #rows == 0 then
        return nil
    end
    local speaker = nil
    if kind == 3 then
        local address = aimed(mem.u32(NAME))
        speaker = address and row_at(address) or nil
    end
    return table.concat(rows, "\n"), speaker
end

local last, stood = nil, 0

reader.on_state_loaded(function()
    reader.forget()
    last, stood = nil, 0
end)

reader.on_frame(function()
    local line, speaker = current()
    if not line then
        last, stood = nil, 0
        return
    end
    local key = (speaker or "") .. "\0" .. line
    stood = key == last and stood + 1 or 0
    last = key
    if stood ~= STILL then -- said once, when it has stood
        return
    end
    local shown = text.eucjp(line):gsub("^%s+", ""):gsub("%s+$", "")
    if shown ~= "" then
        local who = speaker and text.eucjp(speaker):gsub("^%s+", ""):gsub("%s+$", "") or nil
        reader.emit{ text = shown, speaker = who ~= "" and who or nil, channel = "dialogue", id = text.hash(key) }
    end
end)
