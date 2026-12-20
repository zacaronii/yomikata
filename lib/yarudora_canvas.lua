-- Where a Yarudora game shows the line it types (Vol. 2-4 seen, one engine): it draws the line into a canvas in video
-- memory, 264 dots by 48 (CANVAS: 4-bit texels in the texture page at 384, 256, from column 64 and row 80, and on into
-- the next page at 448), and puts the canvas on the screen with two sprites. Where they show is read from the list
-- the game hands the video chip: the first of them, found by its texture place, colour table and size (SPRITE), in
-- the game's two lists (a stretch of RAM each game gives). A line runs on from the canvas's top left, 12 dots a
-- character, but a blank inside the line only 6 and draws nothing (it gets no box); a row ends once the pen reaches
-- WRAP characters in (21 characters, or 21 and a blank), and the next begins INDENT in (under the line's opening
-- bracket), 16 dots lower. (Every line seen wrapping opened with a bracket: whether one without is indented too
-- wasn't seen.) A closing bracket that would begin a row hangs at the end of the row before, in its 22nd cell (seen
-- in Vol. 1 with 』). Each character's box is its 12 by 16 cell.
--
-- A line is laid out once every character's cell (blanks aside) has ink in the canvas and has stood STILL frames,
-- the canvas showing at the same place; closed when the line is let go (a new one begins), the canvas goes or moves, or a
-- cell's ink goes. The picture is 320 by 240; another size gets no layout. It reads video memory (the region
-- `vram`): where the host doesn't give it, no layout.

local yarudora_canvas = {}

local SPRITE = "\x40\x50\xE6\x7F\xC0\x00\x30\x00" -- texture column 64, row 80; colour table 0x7FE6; 192 by 48
local CANVAS = { { 0, 192, 384, 64 }, { 192, 264, 448, 0 } } -- canvas columns: from, to, page's x, its first column
local CANVAS_ROW, ACROSS, PEN, LINE, ROWS = 256 + 80, 264, 12, 16, 3
local WRAP, INDENT, BLANK = 21, 1, 6 -- where a row ends and the rows after the first begin, in characters; a blank
local STILL = 4
local HANGS = { [0x300D] = true, [0x300F] = true } -- 」 and 』: kept at a row's end rather than begin the next

--- Each character's row and left edge (in dots) in the canvas, for a line typed from `pieces` one after another:
--- each {text = ..., lead = n}, its text without the n leading blanks that still take whole places. A blank in the
--- text (U+3000 or a space) is marked `blank`.
function yarudora_canvas.slots(pieces)
    local slots, row, x = {}, 0, 0
    local function step(width, code)
        if x >= PEN * WRAP and not (HANGS[code] and x + width <= ACROSS) then
            row, x = row + 1, PEN * INDENT
        end
        x = x + width
        return row, x - width
    end
    for _, piece in ipairs(pieces) do
        for _ = 1, piece.lead do
            step(PEN)
        end
        for _, code in utf8.codes(piece.text) do
            local blank = code == 0x3000 or code == 0x20
            local r, at = step(blank and BLANK or PEN, code)
            slots[#slots + 1] = { row = r, x = at, blank = blank }
        end
    end
    return slots
end

--- A canvas watcher for a game whose lists lie in lists_from .. lists_to.
function yarudora_canvas.new(lists_from, lists_to)
    local vram = mem.region("vram")
    local page, placed, last, still = nil, false, nil, 0
    local self = {}

    local function unplace()
        if placed then
            reader.layout("message", nil)
        end
        placed, last, still = false, nil, 0
    end

    local function texel(x, y)
        for _, part in ipairs(CANVAS) do
            if x >= part[1] and x < part[2] then
                local u = part[4] + x - part[1]
                local word = vram.u16(2 * ((CANVAS_ROW + y) * 1024 + part[3] + u // 4))
                return word and (word >> (4 * (u % 4))) & 15
            end
        end
    end

    local function inked(row, left)
        for y = LINE * row, LINE * row + PEN - 1 do
            for x = left, left + PEN - 1 do
                local t = texel(x, y)
                if t and t ~= 0 then
                    return true
                end
            end
        end
        return false
    end

    local function canvas_at()
        local bytes = mem.read(lists_from, lists_to - lists_from)
        local i = bytes and bytes:find(SPRITE, 1, true)
        if not i or i < 9 or (i - 1) % 4 ~= 0 or bytes:byte(i - 5) ~= 0x65 then
            return nil
        end
        return string.unpack("<i2i2", bytes, i - 4)
    end

    --- The line just said, as yarudora_canvas.slots gives it: laid out once it is drawn.
    function self.show(slots)
        unplace()
        page = slots
    end

    --- The line is let go: a new one begins, a choice comes, a state is loaded.
    function self.clear()
        unplace()
        page = nil
    end

    function self.frame()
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
        local glyphs, any = {}, false
        for i, slot in ipairs(page) do
            local x, y = x0 + slot.x, y0 + LINE * slot.row
            if slot.row >= ROWS or slot.x + PEN > ACROSS or x < 0 or y < 0 or x + PEN > width
                    or y + LINE > height or not (slot.blank or inked(slot.row, slot.x)) then
                unplace()
                return
            end
            glyphs[i] = not slot.blank and { x, y, PEN, LINE }
            any = any or not slot.blank
        end
        if not any then
            unplace()
            return
        end
        local key = x0 .. "," .. y0
        if key ~= last then
            unplace()
            last = key
        end
        still = still + 1
        if not placed and still >= STILL then
            local left, top, right, bottom = math.huge, math.huge, x0, y0
            for _, g in ipairs(glyphs) do
                if g then
                    left, top = math.min(left, g[1]), math.min(top, g[2])
                    right, bottom = math.max(right, g[1] + g[3]), math.max(bottom, g[2] + g[4])
                end
            end
            reader.layout("message", { space = { width, height }, box = { left, top, right - left, bottom - top },
                                       glyphs = glyphs })
            placed = true
        end
    end

    function self.loaded()
        page, placed, last, still = nil, false, nil, 0
    end

    return self
end

return yarudora_canvas
