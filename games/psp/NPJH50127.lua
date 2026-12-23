-- reader: title ときめきメモリアル4 (Tokimeki Memorial 4)
-- reader: reads the message window's page once it has typed out, with the speaker's name
-- reader: version NPJH50127
-- reader: build 84c4d43e3f1a48f57c1c48475a28c3ca63f8df01
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The page being shown is copied whole, as it begins, to a buffer at a fixed place (PAGE): Shift-JIS up to a zero,
-- rows split by line feeds. The speaker's name stands at NAME (Shift-JIS, full-width spaces when no one speaks).
-- A record at TYPING counts the page's characters (+0x10) and how many have been typed (+0x14); the page is whole
-- on screen once the two are equal. The window shows the name, then the page between 「 and 」, or between （ and ）
-- for a thought: THOUGHT is 1 then, and 0 for speech (a match over 49 kept pages, 5 of them thoughts; the code that
-- reads it was not looked at). Found in snaps of
-- the prologue's first pages, each typed and just after the press that began the next. The name is written with a
-- copy of its page just after it (NAMED); on short pages it came after the page was typed, so a page waits for its
-- copy there (up to LATEST frames) before it is said with the name. Later scenes leave that place alone; there the
-- name is taken from the log of pages shown (LOG), where each page stands 0x20 bytes after its speaker's name: the
-- last copy of the page there. Found in snaps of the first day's short pages, said without their names before.
--
-- Where it is drawn: every character of the window is a 16 by 16 sprite on a grid of 16, in the frame's display list
-- (DISPLAY: the game builds each frame's list in one of two buffers there, at fixed places). The name takes the
-- first three cells of the row at (16, 220) (a two-character name has a full-width space in the middle), the
-- opening bracket the fourth, and the page the cells after it, its later rows starting under its first character
-- (x 80), 16 lower each; a space is drawn empty. Read off the lists of 49 kept pages, where each page's sprites
-- stood one after another, in the order of its characters, ending with the closing bracket. So a page is laid out
-- only when both buffers hold that run of sprites, cell for cell where the grid puts them: the run is found by its
-- first sprite (the name's first cell, or the bracket's when no name is said) and walked to the end of its list.
-- A said name not three characters long isn't laid out.
--
-- When the window goes while its page stands: holding L hides it, and the log screen (triangle) fades it out. The game
-- keeps WINDOW_UP at 1 while the window may show (0 from two frames into an L hold until it is let go), and
-- LOG_SCREEN at 1 from the frame the log is asked for until it closes: found by comparing every frame of an L hold
-- and of the log's fade with the page shown. Neither moves the typed count, so the layout closes while either says
-- so. The window fades back in for about six frames after either clears, so the page is laid out again only once
-- both have stood clear for SHOWN_AGAIN frames (and its sprites are drawn).
--
-- Not covered: choices, the calendar and its menus, mails, and the name entry.

local PAGE, NAME, TYPING = 0x0915C3D8, 0x09FBF80C, 0x0919E244
local THOUGHT = 0x0915BE94 -- 1 while the page is a thought
local WINDOW_UP, LOG_SCREEN = 0x09199E24, 0x09199DFC -- 0 while L hides the window; 1 while the log screen is up
local SHOWN_AGAIN = 8 -- frames both stand clear before a page is laid out again
local NAMED = NAME + 0x20 -- the page the name was written for, a copy beside it
local LATEST = 60 -- frames to wait for the name's page before saying without it
local LOG, LOG_SIZE = 0x091A0000, 0x20000 -- the pages shown so far, each with its speaker's name 0x20 bytes before
local LONGEST = 600
local STAND = 6 -- frames a typed page stands before it is said
local DISPLAY, DISPLAY_SIZE = { 0x08B22000, 0x08BA2000 }, 0x80000 -- the two display list buffers
local LEFT, TOP, CELL = 16, 220, 16 -- the window's first cell, and the grid
local NAME_CELLS = 3 -- the name's cells before the opening bracket
local SPRITES = 0x800102 -- vertex type of the window's sprites: through, u16 texture coordinates, s16 places
local LIST_RUN = 0x4000 -- the most bytes a window's run of sprites takes in its list

if mem.u32(0x08804100) ~= 0x03200008 or mem.u32(0x08900000) ~= 0x8C430004 or mem.u32(0x08850270) ~= 0x27BDFE60 then
    error("this script is for another build of the game", 0)
end

local waiting, stood, placed, placed_cells = nil, 0, false, nil
local said, clear = nil, SHOWN_AGAIN -- the said page's parts, to lay it out again; frames the window has stood clear

--- Whether the window is hidden (L) or going to the log, so its page isn't on screen.
local function hidden()
    return mem.u8(WINDOW_UP) == 0 or (mem.u8(LOG_SCREEN) or 0) ~= 0
end

local function unplace()
    if placed then
        reader.layout("dialogue", nil)
        placed = false
    end
end

--- The sprites (x, y, width, height) drawn from the sprite at byte `at` of display list buffer `list` (its bytes from
--- `base`; `at` is where the sprite's first corner, x then y, stands) to the end of that list (its RET); nil when the
--- list doesn't go on as one.
local function run_from(list, base, at)
    local sprites, kind, high, vertices = {}, nil, 0, nil
    local word, last = at + 16, math.min(at + LIST_RUN, #list - 3)
    while word <= last do
        local w = string.unpack("<I4", list, word)
        local command, arg = w >> 24, w & 0xFFFFFF
        word = word + 4
        if command == 0x12 then
            kind = arg
        elseif command == 0x10 then
            high = arg
        elseif command == 0x01 then
            vertices = ((high & 0xF0000) << 8) | arg
        elseif command == 0x08 then -- a jump over the vertices that follow it
            local to = ((high & 0xF0000) << 8 | arg) - base + 1
            if to < word then
                return nil
            end
            word = to
        elseif command == 0x0B then
            return sprites
        elseif command == 0x04 and arg == 0x060002 and kind == SPRITES and vertices then
            local v = vertices - base + 1
            if v < 1 or v + 20 > #list then
                return nil
            end
            local x0, y0 = string.unpack("<i2i2", list, v + 4)
            local x1, y1 = string.unpack("<i2i2", list, v + 14)
            sprites[#sprites + 1] = { x0, y0, x1 - x0, y1 - y0 }
        end
    end
    return nil
end

--- Whether display list buffer `list` (its bytes from `base`) holds a run of sprites that is `cells` exactly: one
--- starting with a sprite at the first cell (its two corners, u, v, x, y, z each, the second 10 bytes on).
local function shows(list, base, cells)
    local first, at = cells[1], 1
    local corner, far = string.pack("<i2i2", first[1], first[2]), string.pack("<i2i2", first[1] + CELL, first[2] + CELL)
    while true do
        local found = list:find(corner, at, true)
        if not found then
            return false
        end
        at = found + 2
        if (found - 1) % 4 == 0 and list:sub(found + 10, found + 13) == far then
            local run = run_from(list, base, found)
            local same = run and #run == #cells
            for k = 1, same and #cells or 0 do
                for n = 1, 4 do
                    same = same and run[k][n] == cells[k][n]
                end
            end
            if same then
                return true
            end
        end
    end
end

local function place(name, opens, page, closes)
    local names = name ~= "" and utf8.len(text.sjis(name)) or 0
    if names ~= 0 and names ~= NAME_CELLS then
        unplace()
        return
    end
    local glyphs, cells, column, row = {}, {}, NAME_CELLS - names, 0
    local all, i = name .. opens .. page .. closes, 1
    while i <= #all do
        local lead = all:byte(i)
        if lead == 0x0A then
            glyphs[#glyphs + 1] = false
            row, column, i = row + 1, NAME_CELLS + 1, i + 1
        elseif (lead >= 0x81 and lead <= 0x9F or lead >= 0xE0 and lead <= 0xFC) and i < #all then
            local char, cell = all:sub(i, i + 1), { LEFT + CELL * column, TOP + CELL * row, CELL, CELL }
            cells[#cells + 1] = cell
            for _ in utf8.codes(text.sjis(char)) do
                glyphs[#glyphs + 1] = char ~= "\129\64" and cell -- a space is drawn empty
            end
            column, i = column + 1, i + 2
        else
            unplace() -- a one-byte character: how wide it's drawn wasn't seen
            return
        end
    end
    for _, base in ipairs(DISPLAY) do
        if not shows(mem.read(base, DISPLAY_SIZE) or "", base, cells) then
            unplace()
            return
        end
    end
    local right, bottom = 0, 0
    for _, cell in ipairs(cells) do
        right, bottom = math.max(right, cell[1] + CELL), math.max(bottom, cell[2] + CELL)
    end
    -- The game draws on 480 by 272; a picture 480 wide is that, its bottom rows cut when it is lower (270 in play).
    local width, height = reader.picture()
    reader.layout("dialogue", { space = { 480, width == 480 and height or 272 }, glyphs = glyphs,
                                box = { cells[1][1], TOP, right - cells[1][1], bottom - TOP } })
    placed, placed_cells = true, cells
end

reader.on_state_loaded(function()
    reader.forget()
    waiting, stood, said, clear = nil, 0, nil, SHOWN_AGAIN
    unplace()
end)

reader.on_frame(function()
    local total, typed = mem.u32(TYPING + 0x10), mem.u32(TYPING + 0x14)
    if not total or total == 0 or total > LONGEST or typed ~= total then
        waiting, stood, said = nil, 0, nil
        unplace()
        return
    end
    if hidden() then
        clear = 0
        unplace()
    elseif clear < SHOWN_AGAIN then
        clear = clear + 1
        if clear == SHOWN_AGAIN and said and said[3] == mem.cstr(PAGE, LONGEST) then
            place(table.unpack(said)) -- the window is back: its page again, if its sprites are drawn
        end
    end
    if placed then -- the window can go while the page stands (the log screen): close with its sprites
        local still = false
        for _, base in ipairs(DISPLAY) do
            still = still or shows(mem.read(base, DISPLAY_SIZE) or "", base, placed_cells)
        end
        if not still then
            unplace()
        end
    end
    local page = mem.cstr(PAGE, LONGEST) or ""
    if page == "" then
        return
    end
    if page ~= waiting then
        waiting, stood = page, 0
        unplace() -- the last page's layout goes with it, before this one is said
    end
    stood = stood + 1
    if stood < STAND or (stood < LATEST and mem.cstr(NAMED, LONGEST) ~= page) then
        return
    end
    local name = mem.cstr(NAME, 32) or ""
    if mem.cstr(NAMED, LONGEST) ~= page then
        local log, at, from = mem.read(LOG, LOG_SIZE) or "", nil, 1
        while true do
            local found = log:find(page, from, true)
            if not found then
                break
            end
            at, from = found, found + 1
        end
        name = at and at > 0x20 and log:sub(at - 0x20, at - 1):match("^[^%z]*") or ""
    end
    if name:gsub("\129\64", "") == "" then
        name = "" -- only full-width spaces: no one speaks (a name keeps the spaces inside it)
    end
    if reader.changed("page", page) then
        local opens, closes = "\129\117", "\129\118" -- 「 」
        if mem.u32(THOUGHT) == 1 then
            opens, closes = "\129\105", "\129\106" -- （ ）
        end
        reader.emit{ text = text.sjis(name .. opens .. page .. closes), speaker = text.sjis(name),
                     id = text.hash(page), window = "dialogue" }
        said = { name, opens, page, closes }
        if clear >= SHOWN_AGAIN then
            place(name, opens, page, closes)
        end
    end
end)
