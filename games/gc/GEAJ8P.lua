-- reader: title エターナルアルカディア レジェンド (Eternal Arcadia Legends)
-- reader: reads the message the talk window is showing, from the field's script
-- reader: version GEAJ8P
-- reader: build GEAJ8P-00
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- A field's script (field/*.sct on the disc, AKLZ-packed: Sega's LZSS) is loaded whole and unpacked; its messages
-- are Shift-JIS with escapes: "\h(" a header and ")" (the window's first row: who speaks, or a choice's
-- question; blank, a full-width space, when no one is named), "\n" a new row, and "\e" or "\c" the message's end (the window closing after it, or staying).
-- The scripts run as tasks, and the tasks running now are in a table of records of 16 bytes: a word of the
-- game's own (TABLE) points at it and another (COUNT) says how many are in use; a record's last word points
-- 0x80 bytes into its task. A script's task has MARK at +0x7C, and a word TALK bytes into it points at the
-- message its talk window shows, while it is up (a choice's message is at the word after it, and isn't read).
-- Found in snaps of the setting questions after the title, a page apart (the first script's task), and of the
-- opening scene's first talk (another task's).
--
-- A message is one page. It is said once the word has stood on it long enough to have typed out (30 frames and
-- two a byte: the opening's talk typed at about four frames a character).
--
-- Not covered: choices and their options, menus, battles.

local TABLE, COUNT = 0x80305588, 0x80305594
local TALK, MARK = 0x88, 0x004D5F00
local TASKS = 64 -- records looked through at most
local LOW, HIGH = 0x80000000, 0x81800000
local MOST = 0x200 -- the most bytes a message is read over

-- The build: the disc's id and version, which the console puts at the start of main memory.
if mem.read(0x80000000, 6) ~= "GEAJ8P" or mem.u8(0x80000007) ~= 0x00 then
    error("this script is for another build of the game", 0)
end

local function inside(at)
    return at and at >= LOW and at < HIGH
end

local function lead(b)
    return (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
end

--- The rows of the message at `at` as Shift-JIS, the header (who speaks) the first when it isn't blank; nil if it
--- isn't a talk's message.
local function page(at)
    local raw = mem.read(at, MOST)
    if not raw or raw:sub(1, 3) ~= "\\h(" then
        return nil
    end
    local i = 4
    while i <= #raw and raw:byte(i) ~= 0x29 do -- the header, up to ")"
        i = i + (lead(raw:byte(i)) and 2 or 1)
    end
    local header = raw:sub(4, i - 1)
    i = i + 1
    local out = {}
    if header ~= "" and header ~= "\x81\x40" then
        out[1] = header .. "\n"
    end
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0 then
            return nil
        elseif b == 0x5C then
            local e = raw:sub(i + 1, i + 1)
            if e == "e" or e == "c" then
                return table.concat(out), raw:sub(1, i + 1)
            elseif e == "n" then
                out[#out + 1] = "\n"
            end
            i = i + 2
        elseif lead(b) then
            out[#out + 1] = raw:sub(i, i + 1)
            i = i + 2
        else
            out[#out + 1] = raw:sub(i, i)
            i = i + 1
        end
    end
    return nil
end

local said, before, stood = nil, nil, 0

reader.on_state_loaded(function()
    reader.forget()
    said, before, stood = nil, nil, 0
end)

reader.on_frame(function()
    local records, count = mem.u32be(TABLE), mem.u32be(COUNT)
    local at, rows, raw
    if inside(records) and count then
        for k = 0, math.min(count, TASKS) - 1 do
            local task = mem.u32be(records + 16 * k + 12)
            task = task and task - 0x80
            if inside(task) and mem.u32be(task + 0x7C) == MARK then
                local talk = mem.u32be(task + TALK)
                if inside(talk) then
                    rows, raw = page(talk)
                    if rows then
                        at = talk
                        break
                    end
                end
            end
        end
    end
    if not at then
        before = nil
        return
    end
    local key = string.format("%08X:", at) .. raw
    stood = key == before and stood + 1 or 0
    before = key
    if said == key or stood < 30 + 2 * #raw then
        return
    end
    said = key
    local shown = text.sjis(rows):gsub("^%s+", ""):gsub("%s+$", "")
    if shown:find("%S") then
        reader.emit{ text = shown, channel = "dialogue", id = text.hash(key) }
    end
end)
