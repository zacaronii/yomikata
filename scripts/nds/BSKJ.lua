-- reader: title 極限脱出 9時間9人9の扉 (Kyokugen Dasshutsu: 9-jikan, 9-nin, 9 no Tobira)
-- reader: reads each segment of text as it is shown
-- reader: version BSKJ
-- reader: build dfdaa191
-- reader: no hooks

-- How the game keeps what it shows.
--
-- The scene's text is a table of segments in main memory, each ended by 0x00: kanji, katakana and signs are
-- Shift-JIS pairs; hiragana are single bytes, the half-width kana's codes (0xA1-0xDF) read as hiragana, a voicing
-- mark (0xDE, 0xDF) after its kana; 0x81A5 (▼) waits for the button, and 0x8753 (a circled 20), met once at a
-- segment's end before the page was cleared, is left out. 0x8752 (a circled 19) is a wait inside a segment: the
-- windows show a segment a piece at a time, a press each, the next piece going on where the last stopped. Each
-- window, the narration below and the talk window above, has a word pointing at its segment and, 0x60 on, a word
-- counting the pieces of it on screen (1, 2, 3 ... in snaps of every press of the opening; 0 for a moment as a
-- segment begins). So each piece is said as it is shown, in either window.
--
-- What it doesn't know: when the narration's page is cleared (it keeps several segments on one page).
--
-- Where it shows: each window keeps its own pen and its place, 0x2B0 bytes before the word pointing at its segment
-- (TABLE below): there the x the pen has reached on its row and then the x after each character drawn on that row
-- (a table the game writes as it draws, so a character's cell runs from the x before it to its own; the font is
-- proportional), the pen's x and y 0x14 before it (y in dots from the window's first row), the window's own x
-- and y 0x48 and 0x44 before it, and the height of a row 0x38 before it. The narration is on the bottom screen
-- (its y 8, x 8), the talk window on the top one (y 152). In the snaps (all in the opening) the ink of each
-- character of a row lies in its cell: 1585 of 1585 in the narration, 584 of 602 in the talk window (the rest
-- blanks). The table holds only the row the pen is on: once a piece stands, the script takes the cells of its
-- characters on that row from it, and places those before it on the rows above one after another, each as wide
-- as the game's font moves the pen for it (FONT below: the font's own index, read as it plays, by the character's
-- Shift-JIS code). A segment begins a row; a later piece of it goes on from where the pen stood before it moved.
-- Rows above end where the next character would take the pen past WRAP (216, measured: in the snaps of a replay
-- of the opening every row above ends so, 18 characters of 12 dots filling one), except the last row above, which
-- ends where the game broke it (the pen's row). In those snaps: 23 pieces said, 18 laid out, 10 of them over two
-- or three rows, each character in its place on the pictures; the 5 not laid out were said where the game's table
-- wasn't the pen's (being cleared) and the next piece came before it was. A piece gets no layout where a cell
-- can't be had: the table not the pen's, the font not found, or a character it hasn't; and none where the rows
-- above would begin above the window's first row (a row the game filled past WRAP: once in a live run, a row of 19
-- characters and 221 dots; where the rule for it lies isn't known).
-- The narration is up while the word 0x250 before its segment's word is 3; the talk window keeps its last piece
-- when it is put away, and is up while the byte at TALK_UP is 0x2C (0x63 when away: every snap of the opening,
-- 44 up and 89 away, though what the byte is isn't known).
-- A known limit: during a scene's cross-fade the narration is hidden while the game types it. A piece said then
-- is laid out where it will show, though nothing shows yet. Nothing found in memory tells the hidden narration
-- from the shown one (the screens' brightness and blending, its up word and the bytes about it are the same).
--
-- Not covered: who speaks (the name tab), the choices, the puzzles' screens and menus.

-- The windows: the word pointing at each one's segment; the pieces of it shown are counted 0x60 on.
local WINDOWS = { 0x02209790, 0x0227B670 } -- the narration, the talk window
local SHOWN = 0x60
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 0x200 -- bytes looked at: more than a segment has
local TABLE = -0x2B0 -- from a window's word: the pen's row (the x reached, then the x after each character)
local SCREEN = { 192, 0 } -- where each window's screen begins on the 256 by 384 picture: bottom, top
local NARRATION_UP, TALK_UP = -0x250, 0x020D4E80
local STILL = 2 -- frames the pen stands before a piece is laid out
-- The font the game draws with: a word pointing at its header ("SIRO"), whose second word points at an index:
-- how many characters, at +12 where they begin, and at +16 a 16-bit offset (in twos of bytes) for each, in the
-- order of their codes. Each character there is its Shift-JIS code (16 bits) and, 6 on, how far it moves the pen.
local FONT = 0x021304A4
local WRAP = 216 -- a row ends before a character that would take the pen past this (measured on the row breaks)

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "KYOKUGEN999\0BSKJ" then
    error("this script is for another build of the game", 0)
end

-- The half-width kana 0xA1-0xDD as the game means them: signs, then hiragana in the half-width kana's order.
local HALF = { "。", "「", "」", "、", "…", "を", "ぁ", "ぃ", "ぅ", "ぇ", "ぉ", "ゃ", "ゅ", "ょ", "っ", "ー",
               "あ", "い", "う", "え", "お", "か", "き", "く", "け", "こ", "さ", "し", "す", "せ", "そ",
               "た", "ち", "つ", "て", "と", "な", "に", "ぬ", "ね", "の", "は", "ひ", "ふ", "へ", "ほ",
               "ま", "み", "む", "め", "も", "や", "ゆ", "よ", "ら", "り", "る", "れ", "ろ", "わ", "ん" }

-- The Shift-JIS codes of the signs among them (the hiragana are 0x829F on, in Unicode's order).
local SIGNS = { ["。"] = 0x8142, ["「"] = 0x8175, ["」"] = 0x8176, ["、"] = 0x8141, ["…"] = 0x8163, ["ー"] = 0x815B,
                ["ゔ"] = 0x8394 }

--- The Shift-JIS code the font keeps a half-width kana's character under.
local function code_of(ch)
    local cp = utf8.codepoint(ch)
    if cp >= 0x3041 and cp <= 0x3093 then
        return 0x829F + cp - 0x3041
    end
    return SIGNS[ch]
end

--- A kana with a voicing mark: the next code point (か→が), or two on (は→ぱ); う becomes ゔ.
local function voiced(ch, mark)
    local code = utf8.codepoint(ch)
    if ch == "う" and mark == 0xDE then
        return "ゔ"
    end
    if code >= 0x304B and code <= 0x307B then
        return utf8.char(code + (mark == 0xDE and 1 or 2))
    end
    return ch
end

local function lead(b)
    return (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
end

--- The segment at `at`, as its pieces of text: split at 0x8752, the wait left out. With each piece, its characters
--- and their Shift-JIS codes.
local function pieces(at)
    local raw = mem.read(at, MOST)
    if not raw then
        return nil
    end
    local all, out, i = {}, {}, 1
    local drawn, codes, cs = {}, {}, {}
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0 then
            break
        elseif lead(b) and i < #raw then
            local pair = raw:sub(i, i + 1)
            if pair == "\x87\x52" then
                all[#all + 1], drawn[#drawn + 1], codes[#codes + 1] = table.concat(out), out, cs
                out, cs = {}, {}
            elseif pair ~= "\x81\xA5" and pair ~= "\x87\x53" then
                out[#out + 1], cs[#cs + 1] = text.sjis(pair), b * 256 + raw:byte(i + 1)
            end
            i = i + 2
        elseif b >= 0xA1 and b <= 0xDD then
            out[#out + 1] = HALF[b - 0xA0]
            cs[#cs + 1] = code_of(out[#out])
            i = i + 1
        elseif (b == 0xDE or b == 0xDF) and #out > 0 then
            out[#out] = voiced(out[#out], b)
            cs[#cs] = code_of(out[#out]) or cs[#cs]
            i = i + 1
        else
            i = i + 1 -- a mark of the game's own
        end
    end
    all[#all + 1], drawn[#drawn + 1], codes[#codes + 1] = table.concat(out), out, cs
    return all, drawn, codes
end

local advances = {} -- what the font says of each code met: how far it moves the pen

--- How far the font's character with this Shift-JIS code moves the pen; nil if the font isn't there or hasn't it.
local function advance(code)
    if not code then
        return nil
    end
    if advances[code] then
        return advances[code]
    end
    local head = mem.u32(FONT)
    if not head or mem.read(head, 4) ~= "SIRO" then
        return nil
    end
    local index = mem.u32(head + 4)
    local n, base = index and mem.u32(index), index and mem.u32(index + 12)
    if not n or not base or n > 0x4000 then
        return nil
    end
    local lo, hi = 0, n - 1
    while lo <= hi do
        local mid = (lo + hi) // 2
        local off = mem.u16(index + 16 + 2 * mid)
        local c = off and mem.u16(base + 2 * off)
        if not c then
            return nil
        elseif c == code then
            advances[code] = mem.u8(base + 2 * off + 6)
            return advances[code]
        elseif c < code then
            lo = mid + 1
        else
            hi = mid - 1
        end
    end
    return nil
end

--- The row the window's pen is on: its y and the x after each character drawn on it; nil if the table isn't the
--- pen's.
local function pen_row(window)
    local t = window + TABLE
    local x, y = mem.u16(t - 0x14), mem.u16(t - 0x12)
    if not x or not y or mem.u16(t) ~= x then
        return nil
    end
    local row = {}
    if x > 0 then
        for i = 1, 40 do
            local v = mem.u16(t + 2 * i)
            if not v then
                return nil
            end
            row[i] = v
            if v == x then
                return y, row
            end
        end
        return nil
    end
    return y, row
end

local function is_up(k, window)
    if k == 1 then
        return mem.u16(window + NARRATION_UP) == 3
    end
    return mem.u8(TALK_UP) == 0x2C
end

local state = {} -- for each window: its segment, the pieces said of it, and whether its count is its own yet
local names = { "narration", "talk" }

--- The cells of a piece's characters (their codes): those on the pen's row from the game's table of it; those
--- before, on the rows above, one after another by the font's advances from where the piece began (`start`, the
--- pen as the piece was said; nil for a segment's first piece, which begins a row), a row ending as WRAP says
--- (the last row above takes what is left). Nil if a cell can't be had.
local function cells(k, window, codes, start)
    local t = window + TABLE
    local wx, wy, line = mem.s16(t - 0x48), mem.s16(t - 0x44), mem.u16(t - 0x38)
    local y, row = pen_row(window)
    if not y or not wx or not wy or not line or line == 0 then
        return nil
    end
    local n = #codes
    local on = math.min(#row, n)
    local out = {}
    for i = 0, on - 1 do
        local j = #row - i
        out[n - i] = { wx + (row[j - 1] or 0), SCREEN[k] + wy + y, row[j] - (row[j - 1] or 0), line }
    end
    local left = n - on
    if left == 0 then
        return out
    end
    if start and start.y >= y then
        return nil
    end
    -- the rows above: where each begins (its first character and x)
    local rows, x = { { 1, start and start.x or 0 } }, start and start.x or 0
    local moves = {}
    for i = 1, left do
        moves[i] = advance(codes[i])
        if not moves[i] then
            return nil
        end
        if x + moves[i] > WRAP and x > 0 then
            rows[#rows + 1], x = { i, 0 }, 0
        end
        x = x + moves[i]
    end
    local above = start and (y - start.y) // line or #rows
    if #rows < above or y - line * above < 0 then -- rows that would begin above the window's first: a wrong guess
        return nil
    end
    while #rows > above do -- the last row above takes what is left: the game's own row break stands
        table.remove(rows)
    end
    rows[#rows + 1] = { left + 1, 0 }
    for r = 1, above do
        local top, cx = y - line * (above - r + 1), rows[r][2]
        for i = rows[r][1], rows[r + 1][1] - 1 do
            out[i] = { wx + cx, SCREEN[k] + wy + top, moves[i], line }
            cx = cx + moves[i]
        end
    end
    return out
end

reader.on_state_loaded(function()
    reader.forget()
    for k, window in ipairs(WINDOWS) do
        if state[window] and state[window].placed then
            reader.layout(names[k], nil)
        end
    end
    state, advances = {}, {}
end)

local WAITED = 30 -- frames after a piece is said with the pen not moving: then it was drawn before it was counted

local function unplace(k, w)
    if w and w.placed then
        reader.layout(names[k], nil)
        w.placed = false
    end
end

--- The piece's cells, one for each character of the text said (false for a blank), once the pen stands.
local function lay_out(k, window, w)
    local p = w.pending
    local key = w.pen
    p.age = p.age + 1
    if key ~= p.pen then
        p.moved, p.pen = true, key
    end
    if w.still < STILL or not (p.moved or p.age >= WAITED) then
        return
    end
    w.pending = nil
    local all = cells(k, window, p.codes, p.start)
    if not all then
        return
    end
    local glyphs, left, top, right, bottom = {}, math.huge, math.huge, 0, 0
    for i = p.first, p.last do
        local c = all[i]
        if p.drawn[i] == "\u{3000}" then
            c = false
        end
        glyphs[#glyphs + 1] = c
        if c then
            left, top = math.min(left, c[1]), math.min(top, c[2])
            right, bottom = math.max(right, c[1] + c[3]), math.max(bottom, c[2] + c[4])
        end
    end
    local wd, ht = reader.picture()
    if right > 0 and wd == 256 and ht == 384 then
        reader.layout(names[k], { space = { wd, ht }, box = { left, top, right - left, bottom - top },
                                  glyphs = glyphs })
        w.placed = true
    end
end

local function blank(c)
    return c == " " or c == "\t" or c == "\n" or c == "\r"
end

local function look(k, window)
    local at = mem.u32(window)
    local w = state[window]
    if not at or at < LOW or at >= HIGH then
        unplace(k, w)
        return
    end
    local up = is_up(k, window)
    if not up then
        unplace(k, w)
    end
    local shown = mem.u32(window + SHOWN) or 0
    if not w or w.at ~= at then
        -- a new segment: the count may still be the last one's for a moment, so wait for it to start over
        unplace(k, w)
        w = { at = at, said = 0, fresh = false, still = 0, placed = false }
        state[window] = w
    end
    -- the pen: where it stands now, and where it stood the frame before (where a piece said now begins)
    local y, row = pen_row(window)
    local key = y and (y .. ":" .. (row[#row] or 0)) or nil
    local before = w.xy
    w.still = (key and key == w.pen) and w.still + 1 or 0
    w.pen, w.xy = key, y and { x = row[#row] or 0, y = y } or nil
    if not w.fresh then
        if shown > 1 then
            return
        end
        w.fresh = true
    end
    local parts, drawn, codes = pieces(at)
    if not parts then
        return
    end
    while w.said < shown and w.said < #parts do
        w.said = w.said + 1
        local piece = parts[w.said]:gsub("^%s+", ""):gsub("%s+$", "")
        while piece:sub(1, 3) == "\u{3000}" do -- the full-width space a piece may start with
            piece = piece:sub(4)
        end
        if piece ~= "" then
            unplace(k, w)
            reader.emit{ text = piece, channel = "dialogue", id = text.hash(at .. ":" .. w.said .. ":" .. piece),
                         window = names[k] }
            -- which of the piece's characters are said: as above, without the blanks it begins and ends with
            local d = drawn[w.said]
            local first, last = 1, #d
            while first <= last and blank(d[first]) do
                first = first + 1
            end
            while first <= last and d[first] == "\u{3000}" do
                first = first + 1
            end
            while last >= first and blank(d[last]) do
                last = last - 1
            end
            -- a segment's first piece begins a row; a later one where the last stopped (the pen before it moved)
            local start = w.said > 1 and (before or false) or nil
            w.pending = up and start ~= false and { drawn = d, codes = codes[w.said], start = start, first = first,
                                                    last = last, pen = key, moved = false, age = 0 } or nil
        end
    end
    if w.pending and up then
        lay_out(k, window, w)
    end
end

reader.on_frame(function()
    for k, window in ipairs(WINDOWS) do
        look(k, window)
    end
end)
