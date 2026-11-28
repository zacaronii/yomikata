-- The talk window of the Layton games on the 3DS (Level-5's engine; each game at its own addresses).
--
-- A scene's script is in the heap as Shift-JIS markup: a speaker's name, then <T>, a motion tag <M…>, and the
-- page, ended by a zero; a word's furigana is written [base/reading], <W> is a wait within the page and a row
-- ends with a line feed. The page in the window is copied, as it opens, into an array of its own: each character
-- its Shift-JIS code as a 16-bit word (little-endian), the furigana straight after its word, the tags as small
-- numbers, no row breaks and no end (a shorter page leaves the tail of the one before). A count of what has typed
-- rises as the page types and stands once it has.
--
-- The array can't tell a reading from its word, so the page is looked up in the script: the entry whose text,
-- readings kept, the array begins with. It is said with the readings left out, once the count has stood the same
-- for STILL frames and the page differs from the last said.

local layton3ds = {}

local STILL = 90 -- longer than a <W> wait within a page
local MOST = 160 -- words of the array read: more than a page has
local CHUNK = 0xFFC00 -- a read is at most 1 MB: a chunk and the 0x400 that overlap the next

local function sjis_char(code)
    return string.char(code >> 8, code & 0xFF)
end

--- The array's characters as Shift-JIS bytes, tags left out (up to `n` words).
local function array_text(at, n)
    local raw = mem.read(at, 2 * n)
    if not raw or #raw < 2 * n then
        return nil
    end
    local out = {}
    for i = 1, n do
        local code = string.unpack("<I2", raw, 2 * i - 1)
        if code >= 0x8140 then
            out[#out + 1] = sjis_char(code)
        end
    end
    return table.concat(out)
end

--- An entry's markup: its text up to the first tag inside it, with the readings kept (as the array holds it:
--- before a tag inside a page the array has a slot of its own, left as it was), and its whole text with the
--- readings left out (as said). Walked a character at a time: a Shift-JIS character's second byte can be '[' or ']'.
local function entry_forms(markup)
    local kept, said = {}, {}
    local i, n, in_reading, in_tag, cut = 1, #markup, false, false, false
    while i <= n do
        local b = markup:byte(i)
        local wide = (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
        local ch = markup:sub(i, wide and i + 1 or i)
        i = i + #ch
        if in_tag then
            if ch == ">" then in_tag = false end
        elseif ch == "<" then
            in_tag = true
            cut = cut or #kept > 0
        elseif ch == "[" or ch == "\n" then
            -- a word with a reading begins; a row ends
        elseif ch == "/" then
            in_reading = true
        elseif ch == "]" then
            in_reading = false
        else
            if not cut then kept[#kept + 1] = ch end
            if not in_reading then said[#said + 1] = ch end
        end
    end
    return table.concat(kept), table.concat(said)
end

--- Looks for the entry in the script that the array's text begins with, over the heap from `lo` to `hi`: an
--- entry starts after <T> and its tags, so the search is for the array's first character right after a '>' or a
--- '['. Gives the entry's text as said, or nil.
local function find_entry(text, lo, hi)
    local first = text:sub(1, 2)
    for base = lo, hi - 1, CHUNK do
        local chunk = mem.read(base, CHUNK + 0x400)
        if chunk then
            local from = 1
            while true do
                local at = chunk:find(first, from, true)
                if not at then
                    break
                end
                local before = chunk:sub(at - 1, at - 1)
                if before == ">" or before == "[" then
                    local start = before == "[" and at - 1 or at
                    local stop = chunk:find("\0", start, true)
                    if stop then
                        local kept, said = entry_forms(chunk:sub(start, stop - 1))
                        if #kept >= 2 and text:sub(1, #kept) == kept then
                            return said
                        end
                    end
                end
                from = at + 1
            end
        end
    end
    return nil
end

--- Reads the window of a game: `array` (its first word, the header's), `count` (a 16-bit word), and the heap's
--- stretch the script is looked for in.
function layton3ds.read(array, count, lo, hi)
    local said, last, stood = nil, nil, 0

    reader.on_state_loaded(function()
        reader.forget()
        said, last, stood = nil, nil, 0
    end)

    reader.on_frame(function()
        local n = mem.u16(count)
        if not n or n == 0 or n > MOST then
            last, stood = nil, 0
            return
        end
        stood = n == last and stood + 1 or 0
        last = n
        if stood ~= STILL then
            return
        end
        local text = array_text(array, MOST)
        if not text or #text < 2 then
            return
        end
        local page = find_entry(text, lo, hi)
        if not page or page == said or not page:find("%S") then
            return
        end
        said = page
        local shown = _G.text.sjis(page)
        reader.emit{ text = shown, channel = "dialogue", id = _G.text.hash(page) }
    end)
end

return layton3ds
