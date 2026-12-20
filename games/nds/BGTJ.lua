-- reader: title ゴースト トリック (Ghost Trick)
-- reader: reads a page of the story's text once the game has turned to it
-- reader: version BGTJ
-- reader: build 15bb98db
-- reader: no hooks
-- reader: no layout the page's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The scene's script lies unpacked in main memory: 16-bit words (the low byte first), a character (below
-- 0xFF00: the table beside this script) or a command (0xFF00 and up) followed by the words it takes. A word
-- in main memory (AT) says where the script has got to, a page at a time: from a page's first frame it holds
-- the place just past that page's end (0xFF15 and the word it takes), and the page is the script from where AT
-- stood before up to it: one step of AT may pass more than one end (a speech bubble, then narration). After a
-- load, it runs from the last end before AT: a page's end, a talk box's (0xFF02, which takes no word: in talk each
-- box is a page) or the scene's start. Within a page, 0xFF01 starts a new row and 0xFF16 waits for the button
-- before the next line appears (a page of narration comes a line at a time); the page is said whole when it begins.
-- The commands met, and the words they take, are in ARGS; any other is taken to take none.
--
-- Not covered: who speaks, the choices, the menus and the notebook; a speech bubble and the narration after it
-- on one page are said as one page.

local AT = 0x020D9F48
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 0x1000 -- bytes looked back for the page's start
local END, ROW, LINE, SCENE = 0xFF15, 0xFF01, 0xFF16, 0xFF2D
local BOX = 0xFF02 -- a talk box's end: the button, then the next box (it takes no word)
local ARGS = { [0xFF15] = 1, [0xFF0C] = 1, [0xFF05] = 1, [0xFF08] = 1, [0xFF1B] = 1, [0xFF20] = 1, [0xFF24] = 1,
               [0xFFF0] = 1, [0xFF2D] = 2, [0xFF99] = 1, [0xFF04] = 1, [0xFF0D] = 1, [0xFF19] = 1, [0xFF22] = 1,
               [0xFF3D] = 1, [0xFF3E] = 1, [0xFF3F] = 1, [0xFFF5] = 1, [0xFF10] = 2 }

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "GHOSTTRICK-JBGTJ" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("BGTJ.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- Where the page that ends at `at` begins: just past the last page's end (0xFF15 and its word), or a scene's
--- start (0xFF2D and its two), looked for backwards.
local function start_of(at)
    local from = math.max(LOW, at - MOST)
    local bytes = mem.read(from, at - from)
    if not bytes or #bytes < at - from then
        return nil
    end
    local stop = #bytes - 4 -- this page's own end and its word
    for i = stop - 1, 1, -2 do
        local word = bytes:byte(i) + 256 * bytes:byte(i + 1)
        if word == END then
            return from + i + 3
        elseif word == BOX then
            return from + i + 1
        elseif word == SCENE then
            return from + i + 5
        end
    end
    return nil
end

--- The page from `first` up to `at`, as text: the commands stepped over, rows, lines and what follows an end
--- within it (narration after a speech bubble) on rows of their own.
local function page_text(first, at)
    local bytes = mem.read(first, at - first)
    if not bytes or #bytes < at - first then
        return nil
    end
    local rows, row, i, known = {}, {}, 1, 0
    while i + 1 <= #bytes do
        local word = bytes:byte(i) + 256 * bytes:byte(i + 1)
        if word >= 0xFF00 then
            if (word == ROW or word == LINE or word == END) and #row > 0 then
                rows[#rows + 1] = table.concat(row)
                row = {}
            end
            i = i + 2 + 2 * (ARGS[word] or 0)
        else
            local ch = characters[bytes:sub(i, i + 1)]
            if ch then
                known = known + 1
            end
            row[#row + 1] = ch or "\u{FFFD}"
            i = i + 2
        end
    end
    if #row > 0 then
        rows[#rows + 1] = table.concat(row)
    end
    return table.concat(rows, "\n"), known
end

local said, before = nil, nil

reader.on_state_loaded(function()
    reader.forget()
    said, before = nil, nil
end)

reader.on_frame(function()
    local at = mem.u32(AT)
    if not at or at < LOW or at >= HIGH or at % 2 ~= 0 then
        before = nil
        return
    end
    if at == before then
        return
    end
    -- The page runs from where AT stood before, when that is just behind it (a page may hold more than one end:
    -- a speech bubble, then narration); after a load, from the last end before it.
    local first = (before and before < at and at - before <= MOST) and before or start_of(at)
    before = at
    if not first or first >= at then
        return
    end
    local page, known = page_text(first, at)
    if not page or known == 0 or page == said then
        return
    end
    said = page
    reader.emit{ text = page, channel = "dialogue", id = text.hash(page) }
end)
