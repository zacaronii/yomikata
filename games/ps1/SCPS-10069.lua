-- reader: title やるドラシリーズVol.4 雪割りの花 (Yarudora Series Vol. 4: Yukiwari no Hana)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10069
-- reader: build 2fda3b9e79b71a727d6d787b43dbb584f49a7752
-- reader: no hooks

-- The engine of Vol. 2 and Vol. 3 (games/ps1/SCPS-10056.lua, SCPS-10067.lua), whose notes say how a scene is kept
-- and why a line is read while it is typed; most of this game's program is Vol. 3's, the two calls checked
-- included (found by the code around them). TYPING is at Vol. 3's place. TOKEN was found in snaps of the first
-- line of the story once it was typed: the one word pointing at the string after the line (the wait for a
-- press), with TYPING inside that string, as in Vol. 3 after a line.
--
-- A choice is said, once, on the choice channel with its answers a row each, so that a run paced on the script can
-- stop before a press answers it: while the game is in its menu routine, MENU, as in Vol. 1-3
-- (lib/yarudora_choice.lua says how). The prompts to rename the hero and to save run in it: they are said too.
--
-- Where it shows. The game draws a line into a canvas in video memory, 264 dots by 48 (CANVAS: 4-bit texels in the
-- texture page at 384, 256, from column 64 and row 80, and on into the next page at 448), and puts the canvas on
-- the screen with two sprites; the place they show at is read from the list the game hands the video chip (the
-- first of them, found by its texture place, colour table and size, in the two lists at LISTS). The line's strings
-- run on one after another (a string's leading blanks taking their places), 12 dots a character, from the canvas's
-- top left; a row holds WRAP characters, and the next begins INDENT in (under the line's opening bracket), 16 dots
-- lower. Each character's box is its 12 by 16 cell. (Every line seen wrapping opened with a bracket: whether a
-- line without one is indented too wasn't seen.) A line said is laid out once
-- every character's cell has ink in the canvas and has stood STILL frames, the canvas showing at the same place;
-- closed when a new string begins, the canvas goes or moves, or a cell's ink goes. The picture is 320 by 240;
-- another size gets no layout. It reads video memory (the region `vram`): where the host doesn't give it, none.
-- A choice gets no layout.
--
-- Disc 1 only.

local halfkana = require("lib.halfkana")
local yarudora_choice = require("lib.yarudora_choice")

local TOKEN = 0x8013224C  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local MENU = 0x80027BCC -- the routine that runs while a menu is up
-- Where it shows (above).
local LISTS, LISTS_END = 0x80084000, 0x80088000
local SPRITE = "\x40\x50\xE6\x7F\xC0\x00\x30\x00" -- texture column 64, row 80; colour table 0x7FE6; 192 by 48
local CANVAS = { { 0, 192, 384, 64 }, { 192, 264, 448, 0 } } -- canvas columns: from, to, page's x, its first column
local CANVAS_ROW, ACROSS, PEN, LINE, ROWS = 256 + 80, 264, 12, 16, 3
local WRAP, INDENT = 21, 1 -- characters a row holds; where the rows after the first begin
local STILL = 4
local vram = mem.region("vram")

-- Two calls of the program that is there from power-on.
if mem.u32(0x80013808) ~= 0x0C004B96 or mem.u32(0x800395C4) ~= 0x0C00D396 then
    error("this script is for another build of the game", 0)
end

--- A choice's answer as text.
local function answer(bytes)
    return halfkana.fold(text.sjis(bytes))
end

local said -- the string last taken, by where it is
local pending = {} -- the strings of a line typed so far, one after another
local quiet = 0 -- frames since the last of them began to type
local QUIET = 20 -- frames with no new string before the line is said (its strings began 5 or 6 frames apart)
local choice = yarudora_choice.watch(MENU, answer)
local choices = 0

-- A line on screen can be typed from several strings, one after another, with no wait between: the game's own
-- line breaks, the text running on across them. They are said as one line: once one ends with a closing bracket,
-- once no new one has begun for QUIET frames, or before a choice or a line that opens with a bracket.
local OPENS = { ["『"] = true, ["「"] = true }
local CLOSES = { ["』"] = true, ["」"] = true }

local page = nil -- the line said: each code point's row and column in the canvas
local placed, last, still = false, nil, 0

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed, last, still = false, nil, 0
end

local function say_pending()
    if #pending > 0 then
        local pieces, slots = {}, {}
        local row, column = 0, 0
        for _, piece in ipairs(pending) do
            pieces[#pieces + 1] = piece.text
            for k = 1, piece.lead + utf8.len(piece.text) do
                if column == WRAP then
                    row, column = row + 1, INDENT
                end
                if k > piece.lead then
                    slots[#slots + 1] = { row = row, column = column }
                end
                column = column + 1
            end
        end
        local line = table.concat(pieces)
        pending = {}
        unplace()
        reader.emit{ text = line, id = text.hash(line), window = "message" }
        page = slots
    end
end

--- A texel of the canvas (0 where nothing is drawn), nil off it.
local function texel(x, y)
    for _, part in ipairs(CANVAS) do
        if x >= part[1] and x < part[2] then
            local u = part[4] + x - part[1]
            local word = vram.u16(2 * ((CANVAS_ROW + y) * 1024 + part[3] + u // 4))
            return word and (word >> (4 * (u % 4))) & 15
        end
    end
end

--- Whether a cell of the canvas has ink.
local function inked(row, column)
    for y = LINE * row, LINE * row + PEN - 1 do
        for x = PEN * column, PEN * column + PEN - 1 do
            local t = texel(x, y)
            if t and t ~= 0 then
                return true
            end
        end
    end
    return false
end

--- Where the canvas shows on the screen: the first sprite showing it in the lists, or nil.
local function canvas_at()
    local bytes = mem.read(LISTS, LISTS_END - LISTS)
    local i = bytes and bytes:find(SPRITE, 1, true)
    if not i or i < 9 or (i - 1) % 4 ~= 0 or bytes:byte(i - 5) ~= 0x65 then
        return nil
    end
    local x, y = string.unpack("<i2i2", bytes, i - 4)
    return x, y
end

--- Lays the line said out once its cells are drawn and it has stood STILL frames.
local function lay_out()
    if not page or not vram then
        unplace()
        return
    end
    local width, height = reader.picture()
    local x0, y0 = canvas_at()
    if width ~= 320 or height ~= 240 or not x0 then
        unplace()
        return
    end
    local glyphs = {}
    for i, slot in ipairs(page) do
        local x, y = x0 + PEN * slot.column, y0 + LINE * slot.row
        if slot.row >= ROWS or PEN * (slot.column + 1) > ACROSS or x < 0 or y < 0 or x + PEN > width
                or y + LINE > height or not inked(slot.row, slot.column) then
            unplace()
            return
        end
        glyphs[i] = { x, y, PEN, LINE }
    end
    local key = x0 .. "," .. y0
    if key ~= last then
        unplace()
        last = key
    end
    still = still + 1
    if not placed and still >= STILL then
        local x1, y1 = x0, y0
        local left, top = math.huge, math.huge
        for _, g in ipairs(glyphs) do
            left, top = math.min(left, g[1]), math.min(top, g[2])
            x1, y1 = math.max(x1, g[1] + g[3]), math.max(y1, g[2] + g[4])
        end
        reader.layout("message", { space = { width, height }, box = { left, top, x1 - left, y1 - top },
                                   glyphs = glyphs })
        placed = true
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, pending, quiet = nil, {}, 0
    page, placed, last, still = nil, false, nil, 0
    choice.loaded()
end)

reader.on_frame(function()
    -- A choice: said once as it comes up, so that a run paced on the script can stop before a press answers it.
    -- The lines are looked at all the same: one can begin to type as soon as an answer is pressed.
    local answers = choice.frame()
    if answers then
        say_pending()
        choices = choices + 1
        page = nil
        unplace()
        reader.emit{ text = answers, channel = "choice", id = "choice-" .. choices }
    end
    quiet = quiet + 1
    if quiet >= QUIET then
        say_pending()
    end
    lay_out()
    local at = mem.u32(TOKEN)
    if not at or at < RAM or at >= RAM_END then
        said = nil
        return
    end
    if at == said then
        return
    end
    local bytes = mem.cstr(at, LONGEST)
    if not bytes or bytes == "" or bytes:byte(1) < 0x80 then
        said = nil
        return
    end
    -- Only a line the game is typing: the scene also passes over the lines that are only spoken.
    local typed = mem.u32(TYPING)
    if not typed or typed <= at or typed > at + #bytes then
        return
    end
    said = at
    local folded = halfkana.fold(text.sjis(bytes))
    local piece = folded
    while piece:sub(1, 3) == "\u{3000}" do -- leading full-width blanks (a pattern's + would repeat only a byte)
        piece = piece:sub(4)
    end
    if piece == "" then
        return
    end
    if OPENS[piece:sub(1, 3)] then
        say_pending()
    end
    page = nil -- a new string: the canvas is being drawn again
    unplace()
    pending[#pending + 1] = { text = piece, lead = (#folded - #piece) // 3 }
    quiet = 0
    if CLOSES[piece:sub(-3)] then
        say_pending()
    end
end)
