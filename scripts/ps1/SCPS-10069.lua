-- reader: title やるドラシリーズVol.4 雪割りの花 (Yarudora Series Vol. 4: Yukiwari no Hana)
-- reader: reads each line under the film as the game starts to type it
-- reader: version SCPS-10069
-- reader: build SCPS-10069
-- reader: no hooks
-- reader: no layout where the lines are drawn isn't looked into

-- The engine of Vol. 2 and Vol. 3 (games/ps1/SCPS-10056.lua, SCPS-10067.lua), whose notes say how a scene is kept
-- and why a line is read while it is typed; most of this game's program is Vol. 3's, the two calls checked
-- included (found by the code around them). TYPING is at Vol. 3's place. TOKEN was found in snaps of the first
-- line of the story once it was typed: the one word pointing at the string after the line (the wait for a
-- press), with TYPING inside that string, as in Vol. 3 after a line.
--
-- A choice is said, once, on the choice channel with its answers a row each, so that a run paced on the script can
-- stop before a press answers it. The answers are records ANSWERS_STRIDE bytes apart from ANSWERS (found offline in
-- snaps of four choices): a byte 1, two bytes, then the answer's string; the records end at a byte other than 1. They
-- may still hold the last choice's answers as it comes up, so the script waits up to WAIT frames for others (and says
-- "[choice]" if none come). When it is said comes from the game's mode, kept in a ring of 64 records from RING, as in
-- Vol. 1-3 (lib/yarudora_choice.lua says how). The ring was found at the first line, in Vol. 3's layout, holding
-- Vol. 3's values for a line and for films. The system's prompt to rename the hero turns one record: it is said too.
--
-- Disc 1 only.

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
-- A choice in the Yarudora series (PlayStation, Vol. 1-4), known by the game's mode.
--
-- The game keeps its mode in a ring of 64 records 0x60 apart (a return address, a pointer to the word before the
-- mode, two words, the mode). Each record takes the mode of its moment: a line typing 0x000C0003, a film
-- 0x00A00010, a choice up 0x00010010. When a choice comes up, records turn to the choice a few at a time (6, 9 or
-- 13 had turned when the answers were first on screen, in play) up to all 64; when it is answered they turn to other
-- modes a few at a time (64, 63, 59, 47, 30 ... 0), and a menu shown again after an answer turns them back up.
-- One record alone can still hold the choice long after an answer, or not yet hold it when the answers are up.
--
-- So a choice is said when the count of records holding it goes up, and again only after the count has gone down.
-- After a savestate is loaded, a choice is said if all 64 hold it on the first frame; otherwise the count is only
-- taken, and a rise from it is a choice.

local M = {}

local CHOOSING, RECORDS, STRIDE = 0x00010010, 64, 0x60

-- A watch on the ring whose first record's mode is at `ring`. `watch.frame()` is true on a frame a choice is to be
-- said; `watch.loaded()` is called when a savestate is loaded.
function M.watch(ring)
    local last = 0 -- the count on the frame before
    local armed = true -- a rise is a new choice
    local fresh = false -- the first frame after a savestate
    local watch = {}

    local function count()
        local n = 0
        for i = 0, RECORDS - 1 do
            if mem.u32(ring + i * STRIDE) == CHOOSING then
                n = n + 1
            end
        end
        return n
    end

    function watch.loaded()
        fresh = true
    end

    function watch.frame()
        local n = count()
        local up = false
        if fresh then
            fresh = false
            up = n == RECORDS
            armed = not up
        elseif n > last then
            up = armed
            armed = false
        elseif n < last then
            armed = true
        end
        last = n
        return up
    end

    return watch
end

return M
end
local halfkana = require("lib.halfkana")
local yarudora_choice = require("lib.yarudora_choice")

local TOKEN = 0x8013224C  -- word: the string the scene is at
local TYPING = 0x801FFE00 -- word: how far into a line the typing has got, while it types
local RAM, RAM_END = 0x80010000, 0x80200000
local LONGEST = 400 -- bytes of a line
local RING = 0x800A4FE8 -- the first of the mode's 64 records

-- Two calls of the program that is there from power-on.
if mem.u32(0x80013808) ~= 0x0C004B96 or mem.u32(0x800395C4) ~= 0x0C00D396 then
    error("this script is for another build of the game", 0)
end

local said -- the string last taken, by where it is
local pending = {} -- the strings of a line typed so far, one after another
local quiet = 0 -- frames since the last of them began to type
local QUIET = 20 -- frames with no new string before the line is said (its strings began 5 or 6 frames apart)
local choice = yarudora_choice.watch(RING)
local choices = 0
local ANSWERS, ANSWERS_STRIDE, MOST_ANSWERS = 0x80169319, 0x29, 4 -- the choice's answers (see above)
local WAIT = 30 -- frames to wait for a new choice's answers
local asked, waited, last_answers = false, 0, nil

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

--- The choice's answers as rows, or nil when there are none.
local function answers()
    local rows = {}
    for i = 0, MOST_ANSWERS - 1 do
        local at = ANSWERS + i * ANSWERS_STRIDE
        if mem.u8(at) ~= 1 then
            break
        end
        local bytes = mem.cstr(at + 3, ANSWERS_STRIDE - 3) or ""
        local row = trim(halfkana.fold(text.sjis(bytes)))
        if row ~= "" then
            rows[#rows + 1] = row
        end
    end
    if #rows == 0 then
        return nil
    end
    return table.concat(rows, "\n")
end

-- A line on screen can be typed from several strings, one after another, with no wait between: the game's own
-- line breaks, the text running on across them. They are said as one line: once one ends with a closing bracket,
-- once no new one has begun for QUIET frames, or before a choice or a line that opens with a bracket.
local OPENS = { ["『"] = true, ["「"] = true }
local CLOSES = { ["』"] = true, ["」"] = true }

local function say_pending()
    if #pending > 0 then
        local line = table.concat(pending)
        pending = {}
        reader.emit{ text = line, id = text.hash(line) }
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, pending, quiet = nil, {}, 0
    asked, waited, last_answers = false, 0, nil
    choice.loaded()
end)

reader.on_frame(function()
    -- A choice: said once as it comes up, so that a run paced on the script can stop before a press answers it.
    -- Its answers are said with it, once they are the new choice's (see above).
    -- The lines are looked at all the same: the mode still says choice for a moment after one is answered,
    -- while the next line may type (and while a choice is up, no line is being typed). In Vol. 2 a line typed
    -- after one answer was on screen and not said, TOKEN and TYPING being elsewhere for it.
    if choice.frame() then
        say_pending()
        asked, waited = true, 0
    end
    if asked then
        local rows = answers()
        waited = waited + 1
        if (rows and rows ~= last_answers) or waited >= WAIT then
            asked, last_answers = false, rows
            choices = choices + 1
            reader.emit{ text = rows or "[choice]", channel = "choice", id = "choice-" .. choices }
        end
    end
    quiet = quiet + 1
    if quiet >= QUIET then
        say_pending()
    end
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
    local piece = halfkana.fold(text.sjis(bytes)):gsub("^\u{3000}+", "")
    if piece == "" then
        return
    end
    if OPENS[piece:sub(1, 3)] then
        say_pending()
    end
    pending[#pending + 1] = piece
    quiet = 0
    if CLOSES[piece:sub(-3)] then
        say_pending()
    end
end)
