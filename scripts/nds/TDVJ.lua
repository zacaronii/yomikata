-- reader: title デビルサバイバー2 (Devil Survivor 2)
-- reader: reads the talk window's line and its speaker once the page has typed out
-- reader: version TDVJ
-- reader: build a03bf74a
-- reader: no hooks

-- How the game keeps what it shows: as Megami Ibunroku Devil Survivor does (games/nds/CVIJ.lua), the same
-- engine, the window's object at a word of its own here (found in snaps of the opening's first pages, 0 before
-- the first window opens, with the object's state, speaker and line at the same places).
--
-- A scene's lines are loaded whole into main memory as Shift-JIS, each ending in a zero byte, rows split by
-- "<br>" and colours by "<c=XX>" tags. While a talk window is up, a word at WINDOW points at its object (0 once
-- it closes); in the object, the byte at +0x94 is 9 or 10 once a page has typed out (10 in the opening's
-- scenes, 9 in the first day's; 4 or 7 while it types, 8 while a choice waits), the word at +0xA8 points at the
-- speaker's name (Shift-JIS, ending in a zero) and the word at +0xAC at the line. A line of several pages has
-- "<p>" between them and the pointer stays at the line's start: the page shown is counted, one more each time
-- the window comes back to typed out on the same line.
-- In the first game the state was seen at 10 with a new line's pointer before its text was drawn, so a page is
-- said once it has stood typed, on the same line, for STAND frames.
--
-- A choice (the state 8) shows the line's last page with its answers under it: the byte at +0xA0 is how many,
-- and the words from +0xB0 point at each (Shift-JIS, ending in a zero, just after the line). It is said as the
-- page with the answers as rows under it.
--
-- "！？" in one cell is a code of the game's own, 0x8240, which Shift-JIS leaves empty (MARK).
--
-- Where it shows (a fixed layout, the fallback: the game's state doesn't confirm where the page is drawn): the
-- talk window is on the bottom screen, its rows on a grid.
--   Measured on the pictures: a character takes 13 dots across, a row 14 down, from CORNER on the 256 by 384
--   picture. In the snaps of talk pages that are one page (35, 567 characters) the ink of a character lies in the
--   first 11 dots across and down of its cell; 98% of characters have ink in their cell, and the misses are all
--   on one screen.
--   From the line in memory: which cells, and where rows break: the script walks the said page, a box for each
--   character, the whole cell; a blank gets none, and the game's "！？" (one cell) gives both its characters
--   that cell.
--   Not found: a pen, or any word in memory saying where the window is. The screens that ask a question with
--   answers (naming, confirming) show their line elsewhere; the word at +0x0C of the window's object is 13 on
--   talk pages and 26 on those (seen in every snap), so a page is laid out only at 13, and never a choice. A page
--   with a name put in ("<cn=XXXX>", drawn but not read) gets no layout either: the cells after it aren't known.
--   Nor does a page while its object counts answers (ANSWERS not 0): the confirming after the names asks with the
--   word at 13 and the state typed (9), its question box up and no talk window drawn (every snap of a live run's
--   41 there, against none of the talk pages' 41). Its kind word turns 26 only a frame or two after the page is
--   typed, so the kind alone let a layout through at the frame it stood.
-- Closed when the page changes or the window closes.
--
-- Not read: the opening's narration (drawn without a line in memory), "<cn=XXXX>" names put in (left out),
-- which answer the cursor is on, menus and battles.

local WINDOW = 0x021B272C
local STATE, NAME, LINE = 0x94, 0xA8, 0xAC
local CHOOSING, ANSWERS, ANSWER = 8, 0xA0, 0xB0 -- the state while a choice waits; its answers' count; their pointers
local TYPED = { [9] = true, [10] = true }
local STAND = 10 -- frames a typed page stands on the same line before it is said
local LONGEST = 512
local KIND, TALK = 0x0C, 13 -- the word that is 13 on talk pages
local STEP, DOWN = 13, 14 -- dots a character takes across, and a row down
local CORNER = { 18, 336 } -- the first character's cell, on the 256 by 384 picture
local MARK, MARK_IS = "\x82\x40", "\x81\x49\x81\x48" -- the game's own "！？", and the two characters in Shift-JIS

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "D_SURVIVOR2\0TDVJ" then
    error("this script is for another build of the game", 0)
end

local function in_ram(at)
    return at and at >= 0x02000000 and at < 0x02400000
end

--- The pages of a line, split at "<p>".
local function pages_of(raw)
    local out, from = {}, 1
    while true do
        local at = raw:find("<p>", from, true)
        out[#out + 1] = raw:sub(from, (at or #raw + 1) - 1)
        if not at then
            return out
        end
        from = at + 3
    end
end

--- A page's text: rows at "<br>", other tags left out, the game's own code as its characters (looked for a whole
--- character at a time, as its bytes may also be the end of one and the start of the next).
local function shown(raw)
    local s = raw:gsub("<br>", "\n"):gsub("<[^>]*>", ""):gsub("[\x81-\x9F\xE0-\xFC].", { [MARK] = MARK_IS })
    return s
end

local waiting, stood, page, typed_before = nil, 0, 0, false -- the line, frames typed, its page, last frame's state
local choosing_before = false
local placed = false

local function unplace()
    if placed then
        reader.layout("talk", nil)
    end
    placed = false
end

--- The cells of a page's characters as the text said has them (false for a blank and between rows).
local function cells(raw)
    local glyphs, col, row, i = {}, 0, 0, 1
    while i <= #raw do
        local b = raw:byte(i)
        if raw:sub(i, i + 3) == "<br>" then
            glyphs[#glyphs + 1] = false
            col, row, i = 0, row + 1, i + 4
        elseif b == 0x3C and raw:find(">", i, true) then
            i = raw:find(">", i, true) + 1
        else
            local size = (b >= 0x81 and b <= 0x9F or b >= 0xE0 and b <= 0xFC) and 2 or 1
            local ch = raw:sub(i, i + size - 1)
            local cell = { CORNER[1] + STEP * col, CORNER[2] + DOWN * row, STEP, DOWN }
            if ch == "\x81\x40" or ch == " " then
                cell = false
            end
            glyphs[#glyphs + 1] = cell
            if ch == MARK then
                glyphs[#glyphs + 1] = cell
            end
            col, i = col + 1, i + size
        end
    end
    return glyphs
end

local function lay_out(raw, window)
    local w, h = reader.picture()
    if w ~= 256 or h ~= 384 or mem.u16(window + KIND) ~= TALK or (mem.u8(window + ANSWERS) or 0) ~= 0
            or raw:find("<cn=", 1, true) then
        return
    end
    local glyphs = cells(raw)
    local left, top, right, bottom = math.huge, math.huge, 0, 0
    for _, g in ipairs(glyphs) do
        if g then
            left, top = math.min(left, g[1]), math.min(top, g[2])
            right, bottom = math.max(right, g[1] + g[3]), math.max(bottom, g[2] + g[4])
        end
    end
    if right > 0 then
        reader.layout("talk", { space = { w, h }, box = { left, top, right - left, bottom - top }, glyphs = glyphs })
        placed = true
    end
end

reader.on_state_loaded(function()
    reader.forget()
    waiting, stood, page, typed_before = nil, 0, 0, false
    placed = false
end)

reader.on_frame(function()
    local window = mem.u32(WINDOW)
    if not in_ram(window) then
        reader.forget("line")
        waiting, stood, page, typed_before = nil, 0, 0, false
        unplace()
        return
    end
    local line, name = mem.u32(window + LINE), mem.u32(window + NAME)
    if not in_ram(line) then
        return
    end
    if line ~= waiting then
        waiting, stood, page, typed_before = line, 0, 0, false
        unplace()
    end
    local state = mem.u8(window + STATE)
    local typed = TYPED[state] == true or state == CHOOSING
    if state == CHOOSING and not choosing_before then
        stood = 0 -- the answers come up on a page already typed: let them stand too
    end
    choosing_before = state == CHOOSING
    if typed and not typed_before then
        page, stood = page + 1, 0 -- typed out again on the same line: its next page
        unplace()
    end
    typed_before = typed
    if not typed then
        stood = 0
        return
    end
    stood = stood + 1
    if stood < STAND then
        return
    end
    local raw = mem.cstr(line, LONGEST) or ""
    local pages = pages_of(raw)
    local at = math.min(page, #pages)
    local text_of = pages[at] or ""
    if state == CHOOSING then
        at, text_of = #pages .. "?", pages[#pages] or ""
        for k = 0, math.min(mem.u8(window + ANSWERS) or 0, 8) - 1 do
            local answer = mem.u32(window + ANSWER + 4 * k)
            if in_ram(answer) then
                text_of = text_of .. "<br>" .. (mem.cstr(answer, 64) or "")
            end
        end
    end
    local speaker = in_ram(name) and (mem.cstr(name, 32) or "") or ""
    if text_of ~= "" and reader.changed("line", string.format("%08X:%s", line, at) .. raw) then
        unplace()
        local said = text.sjis(shown(text_of))
        reader.emit{ text = said, speaker = text.sjis(speaker), id = text.hash(raw .. at), window = "talk" }
        if state ~= CHOOSING then
            lay_out(text_of, window)
        end
    end
end)
