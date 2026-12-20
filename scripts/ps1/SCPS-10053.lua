-- reader: title やるドラシリーズVol.1 ダブルキャスト (Yarudora Series Vol. 1: Double Cast)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10053 and SCPS-10054 (the two discs share one program)
-- reader: build 9a0ac19e2456f8caa981a151b3c6010ff0886f69
-- reader: no hooks

-- How the game keeps what it shows.
--
-- A scene is loaded as a list of strings, one after another with a zero byte between: the names of the films,
-- pictures and sounds to play, one-letter commands ("#" waits for a press), and the lines, in Shift-JIS with
-- their hiragana as single bytes (lib/halfkana.lua). The scene runs on a stack of its own, and one word of
-- that stack (TOKEN) is the string the scene is at: a line while the game types it, then whatever comes next.
-- Nothing in memory says which line is on screen once it is typed: the game draws a line once and keeps the
-- picture. So a line is read while it is being typed, which takes a frame or so for each character.
--
-- A line is a string that doesn't start with a plain letter or sign (those are names of files and commands).
-- The list also has the lines that are only spoken, which the scene passes over without typing them: a line
-- is said here only when a second word (TYPING, on the game's main stack) points into it, as it does from
-- the first character typed. Both words are places on a stack: they held in every scene looked at, and a
-- scene that calls the same things from somewhere deeper would move them.
--
-- Read: the narration and the protagonist's lines, which the game types under the film. Not read: the other
-- characters' lines, which are in the list too but were only ever spoken in what was played, whatever the
-- game's lines setting (各種設定, 表示, 台詞設定).
--
-- A choice is said, once, on the choice channel with its answers a row each, so that a run paced on
-- the script can stop before a press answers it: while the game is in its menu routine, MENU, as in
-- Vol. 2-4 (lib/yarudora_choice.lua says how). A menu shown again after one of its answers (questions asked in turn)
-- is said each time.
--
-- A line on screen can be typed from several strings one after another (as in Vol. 4): they are said joined.
--
-- Where it shows: lib/yarudora_canvas.lua says how the line is drawn into a canvas and boxed, the same canvas and
-- sprite as Vol. 2-4. This game's lists of what the video chip draws lie at LISTS. A choice gets no layout.
--
-- Checked through the opening and the first scene of disc 1.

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
__module["lib.halfkana"] = function()
-- Hiragana kept as single bytes: a game that writes its script in Shift-JIS with the half-width katakana codes
-- standing for hiragana (one byte each, voiced marks as bytes of their own), and draws them as hiragana.
-- Katakana and kanji are ordinary two-byte Shift-JIS in such a script.

local halfkana = {}

local PLAIN = {
    ["ｦ"] = "を", ["ｧ"] = "ぁ", ["ｨ"] = "ぃ", ["ｩ"] = "ぅ", ["ｪ"] = "ぇ", ["ｫ"] = "ぉ", ["ｬ"] = "ゃ", ["ｭ"] = "ゅ",
    ["ｮ"] = "ょ", ["ｯ"] = "っ", ["ｱ"] = "あ", ["ｲ"] = "い", ["ｳ"] = "う", ["ｴ"] = "え", ["ｵ"] = "お", ["ｶ"] = "か",
    ["ｷ"] = "き", ["ｸ"] = "く", ["ｹ"] = "け", ["ｺ"] = "こ", ["ｻ"] = "さ", ["ｼ"] = "し", ["ｽ"] = "す", ["ｾ"] = "せ",
    ["ｿ"] = "そ", ["ﾀ"] = "た", ["ﾁ"] = "ち", ["ﾂ"] = "つ", ["ﾃ"] = "て", ["ﾄ"] = "と", ["ﾅ"] = "な", ["ﾆ"] = "に",
    ["ﾇ"] = "ぬ", ["ﾈ"] = "ね", ["ﾉ"] = "の", ["ﾊ"] = "は", ["ﾋ"] = "ひ", ["ﾌ"] = "ふ", ["ﾍ"] = "へ", ["ﾎ"] = "ほ",
    ["ﾏ"] = "ま", ["ﾐ"] = "み", ["ﾑ"] = "む", ["ﾒ"] = "め", ["ﾓ"] = "も", ["ﾔ"] = "や", ["ﾕ"] = "ゆ", ["ﾖ"] = "よ",
    ["ﾗ"] = "ら", ["ﾘ"] = "り", ["ﾙ"] = "る", ["ﾚ"] = "れ", ["ﾛ"] = "ろ", ["ﾜ"] = "わ", ["ﾝ"] = "ん",
    ["｡"] = "。", ["｢"] = "「", ["｣"] = "」", ["､"] = "、", ["･"] = "・", ["ｰ"] = "ー",
}
local VOICED = {
    ["う"] = "ゔ", ["か"] = "が", ["き"] = "ぎ", ["く"] = "ぐ", ["け"] = "げ", ["こ"] = "ご", ["さ"] = "ざ",
    ["し"] = "じ", ["す"] = "ず", ["せ"] = "ぜ", ["そ"] = "ぞ", ["た"] = "だ", ["ち"] = "ぢ", ["つ"] = "づ",
    ["て"] = "で", ["と"] = "ど", ["は"] = "ば", ["ひ"] = "び", ["ふ"] = "ぶ", ["へ"] = "べ", ["ほ"] = "ぼ",
}
local HALF_VOICED = { ["は"] = "ぱ", ["ひ"] = "ぴ", ["ふ"] = "ぷ", ["へ"] = "ぺ", ["ほ"] = "ぽ" }

--- Text decoded from such a script (text.sjis of its bytes), with its half-width katakana as the hiragana they
--- stand for and each voiced mark joined to the kana before it. A mark with nothing to join stays, full-width.
function halfkana.fold(decoded)
    local out = {}
    for _, code in utf8.codes(decoded) do
        local ch = utf8.char(code)
        local last = out[#out]
        if ch == "ﾞ" then
            if last and VOICED[last] then
                out[#out] = VOICED[last]
            else
                out[#out + 1] = "゛"
            end
        elseif ch == "ﾟ" then
            if last and HALF_VOICED[last] then
                out[#out] = HALF_VOICED[last]
            else
                out[#out + 1] = "゜"
            end
        else
            out[#out + 1] = PLAIN[ch] or ch
        end
    end
    return table.concat(out)
end

return halfkana
end
__module["lib.yarudora_choice"] = function()
-- A choice in the Yarudora series (PlayStation, Vol. 1-4), known by the routine that runs while a menu is up.
--
-- The game runs each menu in one routine, called from a dozen places (a scene's choices and the prompts to save or
-- to rename the hero from one of them; the others weren't seen in use), and stays in it until it is answered. So
-- while a menu is up, the way back from that call is on the game's stack: a word whose call, two instructions
-- before it, is a call to the routine. A scene's choice has it at 0x801FFD74, the prompts elsewhere, so the stack is
-- looked through. Of 2,700 snaps of the four games it was there in 145, all with a menu up or just coming up, and in
-- none of the others, which show no menu that waits (taken just after an answer, some of them).
--
-- A choice is said when the call comes onto the stack, and again only once it has left it: a menu shown again after
-- an answer is another call. With a savestate loaded while a menu is up, the menu is said.
--
-- The stack is read below its present end too, where the word could outlive the call, and a menu shown again soon
-- would then be missed. It doesn't: played frame by frame in Vol. 3, the word was there on every frame from the one
-- its first menu was said on to the one of the answering press, and gone on the next. It comes while the menu's bars
-- are still empty, 3 or 4 frames before the answers can be read.
--
-- The answers: 8 bytes after the way back, the stack holds where the menu is kept: at +6 the most answers it can have,
-- at +8 the most bytes of one, and from +0x55 a record for each answer, in the order on screen: a byte 1, two bytes
-- (one says which answer of the scene's list it is: they are shuffled), the string and a zero byte. A record that
-- doesn't begin with 1 ends them. They are there before the call is (in Vol. 2 at least 12 frames before). Read so,
-- the answers were those in the picture for every menu looked at in the four games, the prompts among them.
-- Vol. 4's were once thought to be the last menu's still as a choice came up: answers that are the last ones said are
-- waited on for WAIT frames, and said then if no others have come, or as soon as the menu is answered.
--
-- Before this the choice was known by the game's mode, kept in 64 records: said when the count of them holding the
-- choice went up. Over a film that moves, the film's mode goes on being written among them: in Vol. 3's first menu
-- the count went 6, 7, 8, 9, 6, 7 ... until it was answered, and the choice was said every four frames.

local M = {}

local STACK, STACK_END = 0x801FFB00, 0x801FFF80 -- where the game's main stack was seen to reach while a menu is up
local CODE, CODE_END = 0x80010000, 0x80080000 -- the game's program
local WORDS = (STACK_END - STACK) // 4
local RAM, RAM_END = 0x80010000, 0x80200000
local ANSWERS = 0x55 -- from the start of a menu to its first answer
local WAIT = 30 -- frames to wait for other answers than the last ones said

--- `s` without the spaces (full-width or not) at its ends.
local function trim(s)
    local again = true
    while again do
        again = false
        for _, blank in ipairs({ "\u{3000}", " " }) do
            if s:sub(1, #blank) == blank then
                s, again = s:sub(#blank + 1), true
            end
            if #s >= #blank and s:sub(-#blank) == blank then
                s, again = s:sub(1, -#blank - 1), true
            end
        end
    end
    return s
end

--- The answers of the menu kept at `menu` as rows, each read by `read`, or nil when there are none.
local function answers(menu, read)
    if not menu or menu < RAM or menu >= RAM_END - 0x200 then
        return nil
    end
    local most, longest = mem.u16(menu + 6), mem.u32(menu + 8)
    if not most or not longest or most < 1 or most > 16 or longest < 1 or longest > 100 then
        return nil
    end
    local rows = {}
    for i = 0, most - 1 do
        local at = menu + ANSWERS + i * (longest + 5)
        if mem.u8(at) ~= 1 then
            break
        end
        local row = trim(read(mem.cstr(at + 3, longest + 2) or ""))
        if row ~= "" then
            rows[#rows + 1] = row
        end
    end
    if #rows == 0 then
        return nil
    end
    return table.concat(rows, "\n")
end

-- A watch for calls to the menu routine at `routine`, whose answers `read` turns from bytes to text. `watch.frame()`
-- gives, on the frame a choice is to be said, what to say: its answers, a row each, or "[choice]" where they can't be
-- read; else nil. `watch.loaded()` is called when a savestate is loaded.
function M.watch(routine, read)
    local call = 0x0C000000 | ((routine & 0x0FFFFFFF) >> 2) -- the instruction that calls it
    local returns = {} -- by an address in the program: whether it is the way back from such a call
    local up = false -- a menu is up
    local waited -- frames waited for its answers; nil once it is said
    local rows, last -- its answers as last looked at, and those last said
    local watch = {}

    --- Whether a menu is up, and where it is kept.
    local function menu()
        local stack = mem.read(STACK, WORDS * 4)
        if not stack or #stack < WORDS * 4 then
            return false
        end
        for i = 0, WORDS - 3 do
            local word = string.unpack("<I4", stack, i * 4 + 1)
            if word >= CODE and word < CODE_END and word % 4 == 0 then
                if returns[word] == nil then
                    returns[word] = mem.u32(word - 8) == call
                end
                if returns[word] then
                    return true, string.unpack("<I4", stack, i * 4 + 9)
                end
            end
        end
        return false
    end

    function watch.loaded()
        returns, up, waited, rows, last = {}, false, nil, nil, nil
    end

    function watch.frame()
        local now, at = menu()
        if now and not up then
            waited, rows = 0, nil
        end
        up = now
        if not waited then
            return nil
        end
        waited = waited + 1
        if now then
            rows = answers(at, read)
        end
        if now and waited < WAIT and (not rows or rows == last) then
            return nil
        end
        waited, last = nil, rows
        return rows or "[choice]"
    end

    return watch
end

return M
end
__module["lib.yarudora_canvas"] = function()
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
-- the canvas showing at the same place; closed when the line is let go (a new one begins), the canvas goes or
-- moves, or a cell's ink goes. The picture is 320 by 240; another size gets no layout. It reads video memory (the region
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
end
local halfkana = require("lib.halfkana")
local yarudora_choice = require("lib.yarudora_choice")
local yarudora_canvas = require("lib.yarudora_canvas")

local TOKEN = 0x8011EFE4  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local LISTS, LISTS_END = 0x80079000, 0x8007D000 -- where the game's two lists for the video chip lie

-- Two calls of the program that is there from power-on.
if mem.u32(0x80011EE0) ~= 0x0C016C42 or mem.u32(0x80033708) ~= 0x0C006201 then
    error("this script is for another build of the game", 0)
end

local MENU = 0x80026E60 -- the routine that runs while a menu is up

--- A choice's answer as text.
local function answer(bytes)
    return halfkana.fold(text.sjis(bytes))
end

local said -- the string last taken, by where it is
local pending = {} -- the strings of a line typed so far, one after another
local quiet = 0 -- frames since the last of them began to type
local QUIET = 20 -- frames with no new string before the line is said (its strings began 5 or 6 frames apart)
local choice = yarudora_choice.watch(MENU, answer)
local canvas = yarudora_canvas.new(LISTS, LISTS_END)
local choices = 0

-- A line on screen can be typed from several strings, one after another, with no wait between: the game's own
-- line breaks, the text running on across them. They are said as one line: once one ends with a closing bracket,
-- once no new one has begun for QUIET frames, or before a choice or a line that opens with a bracket.
local OPENS = { ["『"] = true, ["「"] = true }
local CLOSES = { ["』"] = true, ["」"] = true }

-- A line whose bracket is still open when the game waits for a press runs on after it in the same canvas: what is
-- said next (unless it opens a bracket of its own) is boxed where it follows on. `open` holds that line's strings.
local open = nil

local function say_pending()
    if #pending > 0 then
        local pieces = {}
        for _, piece in ipairs(pending) do
            pieces[#pieces + 1] = piece.text
        end
        local line = table.concat(pieces)
        local first = pending[1].text
        local all = {}
        if open and not OPENS[first:sub(1, 3)] then
            table.move(open, 1, #open, 1, all)
        end
        local before = #all
        table.move(pending, 1, #pending, before + 1, all)
        local every = yarudora_canvas.slots(all)
        local slots = table.move(every, #every - utf8.len(line) + 1, #every, 1, {})
        pending = {}
        if CLOSES[line:sub(-3)] then
            open = nil
        elseif before > 0 or OPENS[first:sub(1, 3)] then
            open = all
        else
            open = nil
        end
        reader.emit{ text = line, id = text.hash(line), window = "message" }
        canvas.show(slots)
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, pending, quiet, open = nil, {}, 0, nil
    canvas.loaded()
    choice.loaded()
end)

reader.on_frame(function()
    -- A choice: said once as it comes up, so that a run paced on the script can stop before a press answers it.
    -- The lines are looked at all the same: one can begin to type as soon as an answer is pressed.
    local answers = choice.frame()
    if answers then
        say_pending()
        choices = choices + 1
        open = nil
        canvas.clear()
        reader.emit{ text = answers, channel = "choice", id = "choice-" .. choices }
    end
    quiet = quiet + 1
    if quiet >= QUIET then
        say_pending()
    end
    canvas.frame()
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
    while piece:sub(1, 3) == "\u{3000}" do -- every leading full-width blank (a pattern's + repeats a byte)
        piece = piece:sub(4)
    end
    if piece == "" then
        return
    end
    if OPENS[piece:sub(1, 3)] then
        say_pending()
    end
    canvas.clear() -- a new string: the canvas is being drawn again
    pending[#pending + 1] = { text = piece, lead = (#folded - #piece) // 3 }
    quiet = 0
    if CLOSES[piece:sub(-3)] then
        say_pending()
    end
end)
