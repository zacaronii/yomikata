-- reader: title 街 ～運命の交差点～ 特別篇 (Machi: Unmei no Kousaten Tokubetsu-hen)
-- reader: reads the story's text a stretch at a time, each stretch once the game waits for a press after it
-- reader: version ULJM05111
-- reader: build 601acebfd3c740546fce3b451c47c8bf9197c392
-- reader: no hooks
-- reader: no layout the text is drawn over the whole picture, and where isn't looked into

-- How the game keeps what it shows. A chapter's story is a program (PSP_GAME/USRDIR/SN3/DATA/<chapter>.SNB) loaded
-- whole at SCRIPT: a table of places to 0x120, then commands and text. The word at AT is how far the game has got
-- in it, from its start. Text is the game's own code: a byte below 0xF0 is a glyph's number, 0xF0-0xF7 and the
-- byte after are the glyph 0xF0 + (the two bytes - 0xF000); 0x0F stands where a voice starts and draws nothing;
-- a byte 0x00, 0xFD or 0xFF starts a command, its number the byte after and then its arguments (ARGS: the bytes
-- each command's handler reads, checked against the game's own table of lengths at 0x164BC in BOOT.BIN; LISTS
-- take halfwords up to 0xFFFF, 0x0C a name up to a zero byte); 0xFE asks the game where to go on, and is left out.
-- Command 0x1B waits for a press and clears the page after it (0x18 and 0x19 too: the same handler), 0x20 waits
-- for a press and goes on writing on the same page; 0x14 is a new row, 0x13 clears the page.
-- The game jumps (0x24, 0xFE): a stretch starts after the wait before it, or at a place of the table, where a
-- jump may have come in, unless the game came straight from that wait (it stood there last), since the table
-- also lists places in the middle of a stretch. The walk from START leaves marks to start from next time, and
-- goes on over a few frames where it is long.
--
-- The glyphs are the chapter's own font (<chapter>.GSF), loaded whole where the word at FONT points: a table of
-- halfwords (big-endian), a glyph's place / 4, and at the place the glyph's width, height and its picture's
-- nibbles (0xF a run: the nibble after it, as many times as the next nibble + 4). A number means another glyph in
-- each chapter after the first few hundred, so a glyph is known by its picture: a hash (FNV-1a, 32 bits) of its
-- bytes, looked up in the table (games/psp/ULJM05111.tbl, the hash in hex). Glyph 0x4E is a new row, 0x4F a wide
-- space; both draw nothing.
--
-- Not covered: the choices, the names the player gives, the TIPS, the menus and the flowchart.

local __loaded, __module = {}, {}
local function require(name)
    local value = __loaded[name]
    if value == nil then
        local make = __module[name] or error("module " .. name .. " isn't in this script", 2)
        value = make()
        if value == nil then value = true end
        __loaded[name] = value
    end
    return value
end
__module["lib.tbl"] = function()
-- A character table in the Thingy form the catalog keeps (docs/format.md): "0100=学" for a code and its
-- character, the code as hex in the order its bytes lie in memory; "/FFFF" for a code that ends a text and
-- "*FFFE" for one that breaks a line; "#" or ";" for a comment.

local tbl = {}

local function bytes(hex)
    return (hex:gsub("%x%x", function(pair)
        return string.char(tonumber(pair, 16))
    end))
end

--- Reads a table's text (the file a script asks reader.data for). Gives { chars = code -> character,
--- ends = code -> true, newlines = code -> true }, each code a string of its bytes.
function tbl.parse(source)
    local out = { chars = {}, ends = {}, newlines = {} }
    for line in source:gmatch("[^\r\n]+") do
        local first = line:sub(1, 1)
        if first == "/" or first == "*" then
            local code = line:match("^.(%x+)")
            if code and #code % 2 == 0 then
                out[first == "/" and "ends" or "newlines"][bytes(code)] = true
            end
        elseif first ~= "#" and first ~= ";" then
            local code, character = line:match("^(%x+)=(.*)$")
            if code and #code % 2 == 0 and character ~= "" then
                out.chars[bytes(code)] = character
            end
        end
    end
    return out
end

--- Text from `bytes`, `unit` bytes a code, with a parsed table: a code the table ends a text with is a blank
--- line, one it breaks a line with a line break, and one it hasn't got is U+FFFD.
function tbl.decode(bytes, parsed, unit)
    local out = {}
    for i = 1, #bytes - unit + 1, unit do
        local code = bytes:sub(i, i + unit - 1)
        if parsed.ends[code] then
            out[#out + 1] = "\n\n"
        elseif parsed.newlines[code] then
            out[#out + 1] = "\n"
        else
            out[#out + 1] = parsed.chars[code] or "\u{FFFD}"
        end
    end
    return table.concat(out)
end

--- A line without the wide spaces at its end, as a game pads a window's rows.
function tbl.trim_end(line)
    while line:sub(-3) == "\u{3000}" do
        line = line:sub(1, -4)
    end
    return line
end

--- A line without the wide spaces at its start and its end, as a game pads a window's rows.
function tbl.trim_wide(line)
    local space = "\u{3000}"
    local first, last = 1, #line
    while line:sub(first, first + 2) == space do
        first = first + 3
    end
    while last - 2 >= first and line:sub(last - 2, last) == space do
        last = last - 3
    end
    return line:sub(first, last)
end

return tbl
end
local tbl = require("lib.tbl")

local SCRIPT = 0x08ECF7C0 -- where the chapter's program is loaded
local AT = 0x08FF89DC -- how far the game has got in it
local FONT = 0x08879860 -- the word that points to the chapter's font
local START = 0x120 -- where the commands start
local MOST = 0x30000 -- bytes of a chapter's program, at most
local STAND = 12 -- frames the game stands at a press before the stretch is said
local codes = tbl.parse(reader.data("tbl") or "")

if mem.u32(0x0880F000) ~= 0x14A00008 or mem.u32(0x08830000) ~= 0x00621823 then
    error("this script is for another build of the game", 0)
end

-- Each command's count of argument bytes.
local ARGS = {}
for n, ops in pairs({
    [1] = { 0x03, 0x04, 0x1C, 0x1D, 0x22, 0x23, 0x28, 0x29, 0x2D, 0x41, 0x42, 0x44, 0x61, 0x83, 0x85, 0x89,
        0xD0, 0xD1, 0xD2 },
    [2] = { 0x08, 0x0E, 0x1E, 0x1F, 0x51, 0x55, 0x60, 0x80, 0x88, 0x8A, 0x8E, 0x8F, 0x90, 0xC9, 0xCA, 0xCB },
    [3] = { 0x21, 0x82, 0x84, 0x86, 0xC2, 0xC4, 0xCC, 0xCD },
    [4] = { 0x54, 0x56, 0x87, 0x8B, 0xC1, 0xC3, 0xC7 },
    [5] = { 0x05, 0x0A, 0x0B, 0xC0, 0xC5, 0xC8 },
    [6] = { 0x11, 0x8C, 0x8D },
}) do
    for _, op in ipairs(ops) do
        ARGS[op] = n
    end
end

local LISTS = { [0x07] = 1, [0x24] = 0, [0x43] = 1 } -- commands that take halfwords up to 0xFFFF, after so many bytes
local WAITS = { [0x18] = true, [0x19] = true, [0x1B] = true, [0x20] = true }
local NEW_ROW, SPACE = 0x4E, 0x4F

local font, glyphs = nil, {} -- the font the characters below were read from, and glyph number -> character

--- The glyph numbered `n`'s character in the font at `at`, by the hash of its bytes.
local function glyph(at, n)
    local place = mem.read(at + 2 * n, 2)
    if not place or #place < 2 then
        return "\u{FFFD}"
    end
    place = at + 4 * ((place:byte(1) << 8) | place:byte(2))
    local head = mem.read(place, 2)
    if not head or #head < 2 then
        return "\u{FFFD}"
    end
    local cells = head:byte(1) * head:byte(2)
    local body = mem.read(place + 2, cells // 2 + 8) or ""
    -- The picture's nibbles, to know how many bytes it takes.
    local k, got = 0, 0
    local function nibble()
        local b = body:byte(k // 2 + 1) or 0
        k = k + 1
        return (k % 2 == 1) and (b >> 4) or (b & 15)
    end
    while got < cells do
        if nibble() == 15 then
            nibble()
            got = got + nibble() + 4
        else
            got = got + 1
        end
    end
    local bytes = head .. body:sub(1, (k + 1) // 2)
    local h = 0x811C9DC5
    for i = 1, #bytes do
        h = ((h ~ bytes:byte(i)) * 0x01000193) & 0xFFFFFFFF
    end
    return codes.chars[string.pack(">I4", h)] or "\u{FFFD}"
end

local MARK = 0x400 -- the walk leaves a mark every so many bytes
local CHUNK = 0x4000 -- bytes walked in a frame, at most
local program_id, marks, places = nil, {}, {} -- the program the marks are for, its places; marks[k]: {at, from} at the first command on or
-- after k * MARK: where it starts, and where the text after the last wait before it starts

--- The command or glyph at `i` (counted from 0) in `bytes` (which start at `base`): its length, and the wait's
--- number if it is a wait.
local function step(bytes, base, i)
    local c = bytes:byte(i - base + 1)
    if c == 0x00 or c == 0xFD or c == 0xFF then
        local op = bytes:byte(i - base + 2) or 0
        local n = ARGS[op] or 0
        if LISTS[op] then
            -- (a byte, then) halfwords up to 0xFFFF
            n = LISTS[op]
            while i + 2 + n - base < #bytes and bytes:sub(i + 3 + n - base, i + 4 + n - base) ~= "\xFF\xFF" do
                n = n + 2
            end
            n = n + 2
        elseif op == 0x0C then
            -- three bytes, a name up to a zero byte, three more
            n = 3
            while i + 2 + n - base < #bytes and bytes:byte(i + 3 + n - base) ~= 0 do
                n = n + 1
            end
            n = n + 4
        end
        return 2 + n, WAITS[op] and op or nil, op == 0x13
    elseif c and c >= 0xF0 then
        return 2
    end
    return 1
end

--- Where the text since the last wait before `upto` starts, if the game stands just past a wait at `upto`;
--- false if it doesn't; nil if the walk hasn't got there yet (it goes on in the next frame).
local function stretch_start(upto)
    local id = mem.read(SCRIPT, START) or ""
    if id ~= program_id then
        program_id, marks, places = id, {}, {}
        for k = 0, START - 2, 2 do
            local place = (id:byte(k + 1) << 8) | id:byte(k + 2)
            if place ~= 0 then
                places[place] = true
            end
        end
    end
    local k = upto // MARK
    while k > 0 and not marks[k] do
        k = k - 1
    end
    local at, from, straight = START, START, START
    if marks[k] then
        at, from, straight = marks[k][1], marks[k][2], marks[k][3]
    end
    local base = at
    local bytes = mem.read(SCRIPT + base, math.min(upto, base + CHUNK) - base + 256) or ""
    local stop = math.min(upto, base + CHUNK)
    local waited = false
    while at < stop do
        local m = at // MARK
        if places[at] then
            from = at -- the game may have come here by a jump: the text before isn't on screen
        end
        if m > 0 and not marks[m] then
            marks[m] = { at, from, straight }
        end
        local n, wait, clear = step(bytes, base, at)
        at = at + n
        waited = wait ~= nil and at == upto
        if (wait or clear) and at < upto then
            from, straight = at, at
        end
    end
    if at < upto then
        return nil
    end
    if not waited then
        return false
    end
    return from, straight
end

--- The text of the glyphs from `from` to `upto`.
local function text_of(from, upto)
    local bytes = mem.read(SCRIPT + from, upto - from) or ""
    -- Each chapter's font is loaded at the same place: the glyphs read are kept while its table's start stays.
    local at = mem.u32(FONT)
    local which = at and (at .. (mem.read(at, 32) or "")) or ""
    if which ~= font then
        font, glyphs = which, {}
    end
    local text, i = {}, from
    while i < upto do
        local c = bytes:byte(i - from + 1)
        local n = step(bytes, from, i)
        if (c == 0x00 or c == 0xFD or c == 0xFF) and bytes:byte(i - from + 2) == 0x14 then
            text[#text + 1] = "\n"
        elseif not (c == 0x00 or c == 0xFD or c == 0xFF or c == 0x0F or c == 0xFE) then
            local g = c
            if c >= 0xF0 then
                g = 0xF0 + (((c << 8) | (bytes:byte(i - from + 2) or 0)) - 0xF000)
            end
            if g == NEW_ROW then
                text[#text + 1] = "\n"
            elseif g == SPACE then
                text[#text + 1] = "\u{3000}"
            else
                local ch = glyphs[g]
                if not ch then
                    ch = glyph(at, g)
                    glyphs[g] = ch
                end
                text[#text + 1] = ch
            end
        end
        i = i + n
    end
    return (table.concat(text):gsub("^\n+", ""):gsub("\n+$", ""))
end

local last -- the place said last
local stood_at -- the place just past the last wait the game stood at
local waiting, stood -- the place seen last, and for how many frames

reader.on_state_loaded(function()
    last, waiting, stood, stood_at = nil, nil, 0, nil
end)

reader.on_frame(function()
    local upto = mem.u32(AT)
    if not upto or upto == last then
        return
    end
    if upto ~= waiting then
        waiting, stood = upto, 0
    end
    stood = stood + 1
    if stood < STAND then
        return
    end
    if upto <= START or upto > MOST then
        last = upto
        return
    end
    local from, straight = stretch_start(upto)
    if from == nil then
        return -- the walk goes on in the next frame
    end
    last = upto
    if from then
        -- Come straight from the wait it stood at before: the stretch is all the text since, whatever places of
        -- the table stand in it (they aren't all where jumps come in).
        if straight == stood_at then
            from = straight
        end
        stood_at = upto
    end
    local said = from and text_of(from, upto)
    if said and said ~= "" then
        reader.emit({ text = said })
    end
end)
