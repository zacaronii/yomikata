-- reader: title 逆転検事 (Gyakuten Kenji)
-- reader: reads the message window's page as it begins
-- reader: version C32J
-- reader: build dc12e9e0
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- A message's pages are copied into main memory, each a run of bytes: a kanji is its Shift-JIS pair, a kana or
-- a sign is one byte of the game's own (the table beside this script), 0xFE starts a new row, and 0xFF and a
-- byte are a command, followed by the bytes it takes (TAKES): 0xFF 0x05 n a pause, 0xFF 0x03 n and 0xFF 0x04 n a
-- page's end. Pages come one after another, or each as a block of its own. A word in main memory (AT) points
-- into the page as it types, and is 0 once in a while between. The page is found around it (start_of) and read
-- on to its own end. It is said once, as it begins.
--
-- Not covered: who speaks (the window's name tab), the choices, the investigation's menus, the court record.

local AT = 0x021E6144
local LOW, HIGH = 0x02000000, 0x02400000
local BACK, AHEAD = 0x100, 0x200
local END, WAIT, ROW, CMD = 0x04, 0x03, 0xFE, 0xFF
-- The bytes each command takes after its own two (those met; any other is taken to take none).
local TAKES = { [0x02] = 1, [0x03] = 1, [0x04] = 1, [0x05] = 1, [0x07] = 1, [0x08] = 2, [0x09] = 2, [0x0A] = 1,
                [0x0B] = 1, [0x0E] = 4, [0x16] = 1 }

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "GYAKUKEN\0\0\0\0C32J" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("C32J.tbl is missing: the game's table of kana and signs", 0)
end
local characters = tbl.parse(source).chars

local function lead(b)
    return (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
end

--- Where the page around `at` begins. The bytes before it are read forward, the commands stepped over with
--- what they take, and the page starts again after each page's end (0xFF 0x03 or 0x04 and its byte) and after
--- each zero outside a command: a page that is a block of its own has zeros just before it, in the block's head;
--- pages one after another are parted by their ends. Read forward, so that a command's bytes aren't taken for
--- characters.
local function start_of(at)
    local from = math.max(LOW, at - BACK)
    local bytes = mem.read(from, at - from)
    if not bytes then
        return nil
    end
    local i, start = 1, nil
    while i <= #bytes do
        local b = bytes:byte(i)
        if b == CMD and i < #bytes then
            local op = bytes:byte(i + 1)
            i = i + 2 + (TAKES[op] or 0)
            if op == END or op == WAIT then
                start = i
            end
        elseif b == 0 then
            i = i + 1
            start = i
        elseif lead(b) then
            i = i + 2
        else
            i = i + 1
        end
    end
    return start and from + start - 1 or nil
end

--- The page from `first` to its end, as text and the count of characters known.
local function page_text(first)
    local bytes = mem.read(first, AHEAD)
    if not bytes then
        return nil, 0
    end
    local rows, row, i, known = {}, {}, 1, 0
    while i <= #bytes do
        local b = bytes:byte(i)
        if b == CMD then
            local op = bytes:byte(i + 1)
            if op == END or op == WAIT then
                break
            end
            i = i + 2 + (TAKES[op] or 0)
        elseif b == ROW then
            rows[#rows + 1] = table.concat(row)
            row = {}
            i = i + 1
        elseif b == 0 then
            i = i + 1
        elseif lead(b) and i < #bytes then
            row[#row + 1] = text.sjis(bytes:sub(i, i + 1))
            known = known + 1
            i = i + 2
        else
            local ch = characters[string.char(b)]
            if ch then
                known = known + 1
            end
            row[#row + 1] = ch or "\u{FFFD}"
            i = i + 1
        end
    end
    rows[#rows + 1] = table.concat(row)
    local out = {}
    for _, r in ipairs(rows) do
        if r ~= "" then
            out[#out + 1] = r
        end
    end
    return table.concat(out, "\n"), known
end

local said, at_start = nil, nil

reader.on_state_loaded(function()
    reader.forget()
    said, at_start = nil, nil
end)

reader.on_frame(function()
    local at = mem.u32(AT)
    if not at or at < LOW or at >= HIGH then
        return
    end
    local first = start_of(at)
    if not first or first == at_start then
        return
    end
    at_start = first
    local page, known = page_text(first)
    if not page or known == 0 or page == said then
        return
    end
    said = page
    reader.emit{ text = page, channel = "dialogue", id = text.hash(page) }
end)
