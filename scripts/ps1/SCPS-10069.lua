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
-- "[choice]" if none come). It is said when the game goes into its menu routine, MENU, as in Vol. 1-3
-- (lib/yarudora_choice.lua says how). The prompts to rename the hero and to save run in it: they are said too.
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
-- Before this the choice was known by the game's mode, kept in 64 records: said when the count of them holding the
-- choice went up. Over a film that moves, the film's mode goes on being written among them: in Vol. 3's first menu
-- the count went 6, 7, 8, 9, 6, 7 ... until it was answered, and the choice was said every four frames.

local M = {}

local STACK, STACK_END = 0x801FFB00, 0x801FFF80 -- where the game's main stack was seen to reach while a menu is up
local CODE, CODE_END = 0x80010000, 0x80080000 -- the game's program
local WORDS = (STACK_END - STACK) // 4

-- A watch for calls to the menu routine at `routine`. `watch.frame()` is true on a frame a choice is to be said;
-- `watch.loaded()` is called when a savestate is loaded.
function M.watch(routine)
    local call = 0x0C000000 | ((routine & 0x0FFFFFFF) >> 2) -- the instruction that calls it
    local returns = {} -- by an address in the program: whether it is the way back from such a call
    local said = false -- the menu that is up has been said
    local watch = {}

    local function up()
        local stack = mem.read(STACK, WORDS * 4)
        if not stack or #stack < WORDS * 4 then
            return false
        end
        for i = 0, WORDS - 1 do
            local word = string.unpack("<I4", stack, i * 4 + 1)
            if word >= CODE and word < CODE_END and word % 4 == 0 then
                if returns[word] == nil then
                    returns[word] = mem.u32(word - 8) == call
                end
                if returns[word] then
                    return true
                end
            end
        end
        return false
    end

    function watch.loaded()
        returns, said = {}, false
    end

    function watch.frame()
        local now = up()
        local new = now and not said
        said = now
        return new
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
local MENU = 0x80027BCC -- the routine that runs while a menu is up

-- Two calls of the program that is there from power-on.
if mem.u32(0x80013808) ~= 0x0C004B96 or mem.u32(0x800395C4) ~= 0x0C00D396 then
    error("this script is for another build of the game", 0)
end

local said -- the string last taken, by where it is
local pending = {} -- the strings of a line typed so far, one after another
local quiet = 0 -- frames since the last of them began to type
local QUIET = 20 -- frames with no new string before the line is said (its strings began 5 or 6 frames apart)
local choice = yarudora_choice.watch(MENU)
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
    -- The lines are looked at all the same (while a choice is up, no line is being typed). In Vol. 2 a line typed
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
