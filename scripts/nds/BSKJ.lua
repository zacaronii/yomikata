-- reader: title 極限脱出 9時間9人9の扉 (Kyokugen Dasshutsu: 9-jikan, 9-nin, 9 no Tobira)
-- reader: reads each segment of text as it is shown
-- reader: version BSKJ
-- reader: build dfdaa191
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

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
-- Not covered: who speaks (the name tab), the choices, the puzzles' screens and menus.

-- The windows: the word pointing at each one's segment; the pieces of it shown are counted 0x60 on.
local WINDOWS = { 0x02209790, 0x0227B670 } -- the narration, the talk window
local SHOWN = 0x60
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 0x200 -- bytes looked at: more than a segment has

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "KYOKUGEN999\0BSKJ" then
    error("this script is for another build of the game", 0)
end

-- The half-width kana 0xA1-0xDD as the game means them: signs, then hiragana in the half-width kana's order.
local HALF = { "。", "「", "」", "、", "…", "を", "ぁ", "ぃ", "ぅ", "ぇ", "ぉ", "ゃ", "ゅ", "ょ", "っ", "ー",
               "あ", "い", "う", "え", "お", "か", "き", "く", "け", "こ", "さ", "し", "す", "せ", "そ",
               "た", "ち", "つ", "て", "と", "な", "に", "ぬ", "ね", "の", "は", "ひ", "ふ", "へ", "ほ",
               "ま", "み", "む", "め", "も", "や", "ゆ", "よ", "ら", "り", "る", "れ", "ろ", "わ", "ん" }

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

--- The segment at `at`, as its pieces of text: split at 0x8752, the wait left out.
local function pieces(at)
    local raw = mem.read(at, MOST)
    if not raw then
        return nil
    end
    local all, out, i = {}, {}, 1
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0 then
            break
        elseif lead(b) and i < #raw then
            local pair = raw:sub(i, i + 1)
            if pair == "\x87\x52" then
                all[#all + 1], out = table.concat(out), {}
            elseif pair ~= "\x81\xA5" and pair ~= "\x87\x53" then
                out[#out + 1] = text.sjis(pair)
            end
            i = i + 2
        elseif b >= 0xA1 and b <= 0xDD then
            out[#out + 1] = HALF[b - 0xA0]
            i = i + 1
        elseif (b == 0xDE or b == 0xDF) and #out > 0 then
            out[#out] = voiced(out[#out], b)
            i = i + 1
        else
            i = i + 1 -- a mark of the game's own
        end
    end
    all[#all + 1] = table.concat(out)
    return all
end

local state = {} -- for each window: its segment, the pieces said of it, and whether its count is its own yet

reader.on_state_loaded(function()
    reader.forget()
    state = {}
end)

local function look(window)
    local at = mem.u32(window)
    if not at or at < LOW or at >= HIGH then
        return
    end
    local shown = mem.u32(window + SHOWN) or 0
    local w = state[window]
    if not w or w.at ~= at then
        -- a new segment: the count may still be the last one's for a moment, so wait for it to start over
        w = { at = at, said = 0, fresh = false }
        state[window] = w
    end
    if not w.fresh then
        if shown > 1 then
            return
        end
        w.fresh = true
    end
    local parts = pieces(at)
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
            reader.emit{ text = piece, channel = "dialogue", id = text.hash(at .. ":" .. w.said .. ":" .. piece) }
        end
    end
end

reader.on_frame(function()
    for _, window in ipairs(WINDOWS) do
        look(window)
    end
end)
