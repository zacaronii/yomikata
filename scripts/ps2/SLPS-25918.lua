-- reader: title アマガミ (Amagami)
-- reader: reads the message window's page
-- reader: version SLPS-25918
-- reader: build SLPS-25918-d72c9e2a
-- reader: no hooks

-- How the game keeps what it shows. A scene's script is loaded whole twice (as Shift-JIS with the engine's
-- marks, and parsed into string objects), and nothing in main memory points at the line being shown. What the
-- window draws from is a list the engine builds for each page: 32-bit values, each tagged (value * 2 + 1). A
-- character is its Shift-JIS code (0x82A9 is kept as 0x10553); a small number is a mark: 1 and the number after
-- it is a wait, 7 starts a new row, 6 starts a choice's answer. A page starts with the values OPEN and one more:
-- 2, or 0 when the speaker's name comes next, as characters up to the value NAME_END (the window shows it before
-- the line, spaced out to a width with ideographic spaces, which are taken out of the speaker given). The
-- player's names are in the list as characters, as the window shows them.
--
-- The list hangs from a fixed place in the engine's data: the word at ROOT points at an object (its second
-- word the class TYPE), whose third word is the list. In the list: +4 the values typed so far, +8 how many
-- there are, +0x10 how many it holds at most, all tagged; the values from +0x30. The window keeps two such
-- lists. The other (from AHEAD) is the one the window draws as it types: ROOT's count of values typed lags a
-- dozen or so behind it, and comes to the end after a reader may have pressed on. But AHEAD's count of values
-- typed goes on past the values it has once it drops some. So the page is read from ROOT's list, and taken as
-- all drawn when AHEAD's has typed all it has and ends with the same characters (as many as both have).
--
-- How a page goes into the list differs by scene. In some (the prologue's narration) the list is emptied (one
-- value) and the page put in alone. In others (a monologue at night) each page is put after the ones before,
-- and the window shows only the last; the page then starts where the list ended before it came, and that is
-- kept from tick to tick. A page that doesn't fit makes the list drop the most it holds from its front, the
-- start of that page with it: the start is then taken from the scene's script, which the game keeps loaded as
-- Shift-JIS records (a zero byte before each line's text, a zero after) with its marks in ASCII: the record
-- that has the part still in the list.
--
-- A page is said once it is all drawn, once. Found by structure in snaps of the prologue and
-- the night scene after it, typing and whole, and the screens between.
--
-- Where it is drawn. The frame's draw lists are DMA chains hung from ordering tables, whose three places the
-- engine keeps at OTS. Each character of the window is a sprite of its own in them, 24 by 14 (in the field's
-- coordinates; 28 lines high on the frame), drawn twice: its shadow, then the character 2 to the left and 1 line
-- up. The window draws the speaker's name in three cells, then the page a cell for each character (a full-width
-- space too, drawn empty), 23 apart, each row 22 field lines below the last; it keeps the pages before on the rows
-- above, so the page is the window's last characters. A page gets a layout only when the tables that hold any
-- agree, have as many characters as the page (its name's cells with it), the one before it on a row above, and its
-- rows step as the window's do: otherwise none. Places are the frame's: x less the screen's offset, lines twice the
-- field's (XYOFFSET, written as 1728 and 1936 for both fields). Read off 80 kept pages: 79 laid out, the one left
-- out still drawing its last characters when its snap was taken.
--
-- Not covered: the player's names in a page's start taken from the script (left out); the map board, the
-- backlog, the menus and the memory card's messages; marks other than the wait and the new row (a reading over
-- a word, a voice) are left out of what is said. A choice's answers are said as a page, with the marks before
-- each left out.

local ROOT = 0x0020D1B4 -- word: the window's list object
local AHEAD = 0x0020D1BC -- word: the other list's object, ahead of it
local TYPE = 0x0109EA24 -- the list object's class
local OPEN = { 0, 14, 0, 4, 2 } -- the values a page starts with (untagged); the next is 0 when a name follows
local NAME_END = 8 -- the value after a speaker's name
local MOST = 400 -- values a list has at most
local SCRIPT_FROM, SCRIPT_TO = 0x01000000, 0x02000000 -- where a scene's script is looked for
local OTS = 0x0029CE48 -- three words: the frame's ordering tables, each a DMA chain
local OFFSET_X, OFFSET_Y = 1728, 1936 -- the screen's place in the GS's coordinates (XYOFFSET)
local CELL_W, CELL_H, STEP, ROW = 24, 14, 23, 22 -- a character's sprite, the pen's step, a row's (field lines)
local NAME_CELLS = 3 -- the cells a speaker's name takes before the page
local CHAIN_MOST = 4000 -- tags followed in a chain at most
local TRIES = 30 -- frames a said page waits for its characters to be in the draw lists

if mem.u32(0x001001E8) ~= 0x44805800 or mem.u32(0x00139000) ~= 0x0080802D then
    error("this script is for another build of the game", 0)
end

--- A window's list (from ROOT, or AHEAD): its address, values typed, count, and the most it holds; nil when it
--- isn't there.
local function list(root)
    local object = mem.u32(root or ROOT)
    if not object or object < 0x100000 or object >= 0x2000000 or mem.u32(object + 4) ~= TYPE then
        return nil
    end
    local at = mem.u32(object + 8)
    if not at or at < 0x100000 or at >= 0x2000000 then
        return nil
    end
    return at, (mem.u32(at + 4) or 0) // 2, (mem.u32(at + 8) or 0) // 2, (mem.u32(at + 0x10) or 0) // 2
end

local function value(at, k)
    return (mem.u32(at + 0x30 + 4 * k) or 0) // 2
end

--- The last few characters of a list, marks passed by, the last first.
local function tail(at, count)
    local out, k = {}, count - 1
    while k >= 0 and #out < 8 do
        local v = value(at, k)
        if v >= 0x8100 and v <= 0xFCFF then out[#out + 1] = v end
        k = k - 1
    end
    return out
end

--- Whether two lists end with the same page: as many last characters as both have are the same. (A list that has
--- just dropped values may keep only two or three of its page's characters.)
local function same_end(a, a_count, b, b_count)
    local x, y = tail(a, a_count), tail(b, b_count)
    if #x == 0 or #y == 0 then
        return false
    end
    for i = 1, math.min(#x, #y) do
        if x[i] ~= y[i] then return false end
    end
    return true
end

--- Values from..count-1 as Shift-JIS bytes: a new row as a line break, other marks left out. Also the longest
--- stretch of characters with no mark in it, as bytes and where in the values it starts, and where each of a
--- choice's answers starts (mark 6).
local function page(at, from, count)
    local out, k, run, best, best_at, run_at, answers = {}, from, {}, "", nil, nil, {}
    local function close()
        local joined = table.concat(run)
        if #joined > #best then best, best_at = joined, run_at end
        run = {}
    end
    while k < count do
        local v = value(at, k)
        if v >= 0x8100 and v <= 0xFCFF then
            local char = string.char(v >> 8, v & 0xFF)
            out[#out + 1] = char
            if #run == 0 then run_at = k end
            run[#run + 1] = char
        else
            close()
            if v == 7 then
                out[#out + 1] = "\n"
            elseif v == 6 then
                answers[#answers + 1] = k -- an answer of a choice starts
            elseif v == 1 then
                k = k + 1 -- the wait's length
            end
        end
        k = k + 1
    end
    close()
    return table.concat(out), best, best_at, answers
end

--- A line of the script as the window shows it: readings and the engine's marks undone. The player's names (Nn,
--- Nm) are marks here too and are left out: only a page's start taken from the script can lack them.
local function clean(raw)
    local out, i, ruby = {}, 1, false
    while i <= #raw do
        local b = raw:byte(i)
        if (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC) then
            local char = raw:sub(i, i + 1)
            out[#out + 1] = char == "\x81\x5E" and "\n" or char -- ／ starts a row
            i = i + 2
        elseif b == 0x52 then -- R: a reading over a word, R<word>R<n> and n characters
            if ruby then
                local digits = raw:match("^%d+", i + 1) or "0"
                i = i + 1 + #digits
                for _ = 1, tonumber(digits) do
                    local c = raw:byte(i) or 0
                    i = i + (((c >= 0x81 and c <= 0x9F) or (c >= 0xE0 and c <= 0xFC)) and 2 or 1)
                end
            else
                i = i + 1
            end
            ruby = not ruby
        elseif (b >= 0x41 and b <= 0x5A) or (b >= 0x61 and b <= 0x7A) then -- a mark: letters, then digits
            i = i + 1
            while (raw:byte(i) or 0) >= 0x61 and raw:byte(i) <= 0x7A do i = i + 1 end
            while (raw:byte(i) or 0) >= 0x30 and raw:byte(i) <= 0x39 do i = i + 1 end
        else
            out[#out + 1] = b >= 0xA1 and b <= 0xDF and raw:sub(i, i) or ""
            i = i + 1
        end
    end
    return table.concat(out)
end

local BULLET, DOT = "\x81\x9C", "\x81\x45" -- ● as the window shows an answer, ・ as the script has it

--- Where `bytes` is in the scene's script: the chunk read, the place in it, and where its record's text starts.
--- A record is 0x05, its text's length (16 bits), then the text; a match inside a character is passed by.
local function record(bytes)
    if #bytes < 4 then
        return nil
    end
    local size = 0x100000 -- the most mem.read gives; chunks overlap by a line's length
    for from = SCRIPT_FROM, SCRIPT_TO - 1, size - 0x400 do
        local chunk = mem.read(from, size)
        local at = chunk and chunk:find(bytes, 1, true)
        while at do
            local start = at
            while start > 1 and chunk:byte(start - 1) ~= 0 do start = start - 1 end
            if (at - start) % 2 == 0 or chunk:sub(start, at - 1):find("[!-~]") then
                return chunk, at, start
            end
            at = chunk:find(bytes, at + 1, true)
        end
    end
    return nil
end

--- The records just before the one whose text starts at `start`, while their text starts with ・ (a choice's
--- answers), oldest first.
local function answers_before(chunk, start)
    local found = {}
    while true do
        local head, text = start - 3, nil
        for length = 2, 400, 2 do
            local at = head - length
            if at < 4 then break end
            if chunk:byte(at - 3) == 0x05 and chunk:byte(at - 2) + 256 * chunk:byte(at - 1) == length then
                text = chunk:sub(at, head - 1)
                start = at
                break
            end
        end
        if not text or text:sub(1, 2) ~= DOT then
            return found
        end
        table.insert(found, 1, (clean(text):gsub("^\x81\x45", BULLET)))
    end
end

--- What a page's record in the script has before `bytes` (characters of it still in the list), as shown.
local function before(bytes)
    local chunk, at, start = record(bytes)
    return chunk and clean(chunk:sub(start, at - 1)) or nil
end

--- The text of the record after the one with `bytes` in it, as shown: the next line of the scene's script.
local function next_record(bytes)
    local chunk, _, start = record(bytes or "")
    if not chunk or start < 4 then
        return nil
    end
    local j = start + chunk:byte(start - 2) + 256 * chunk:byte(start - 1)
    for k = j, math.min(j + 0x200, #chunk - 4) do
        local length = chunk:byte(k + 1) + 256 * chunk:byte(k + 2)
        local lead = chunk:byte(k + 3)
        if chunk:byte(k) == 0x05 and length >= 2 and length <= 600 and k + 2 + length <= #chunk
                and ((lead >= 0x81 and lead <= 0x9F) or (lead >= 0xE0 and lead <= 0xFC)) then
            return clean(chunk:sub(k + 3, k + 2 + length))
        end
    end
    return nil
end

--- A choice whose first answers the list has dropped: those answers from the script, then the ones it has whole.
local function choice(at, count, starts)
    local whole = {}
    for i = 2, #starts do
        local stop = starts[i + 1] and starts[i + 1] - 1 or count
        whole[#whole + 1] = (page(at, starts[i] + 1, stop):gsub("\n$", ""))
    end
    if #whole == 0 then
        return nil
    end
    local chunk, _, start = record(DOT .. whole[1]:gsub("^\x81\x9C", ""))
    if not chunk then
        return nil
    end
    local lost = answers_before(chunk, start)
    return #lost > 0 and table.concat(lost, "\n") .. "\n" .. table.concat(whole, "\n") or nil
end

--- The window's characters in a draw list from `ot`: each its sprite's corner (GS coordinates, 16ths), in the
--- order they are read (the list draws the window's last character first). A character is a pair of sprites of a
--- cell's size: its shadow, then itself 2 left and 1 line up.
local function characters(ot)
    local sprites, at, seen = {}, ot, {}
    for _ = 1, CHAIN_MOST do
        if not at or at < 0x100000 or at >= 0x2000000 or seen[at] then break end
        seen[at] = true
        local tag, next_at = mem.u32(at) or 0, (mem.u32(at + 4) or 0) & 0x7FFFFFF0
        local count, id = tag & 0xFFFF, (tag >> 28) & 7
        if id == 1 or id == 2 then
            for k = 1, math.min(count, 64) do
                local q = at + 16 * k
                local high = mem.u32(q + 4) or 0
                if mem.u32(q + 8) == 0x5353 and mem.u32(q + 12) == 0 and high >> 28 == 4 and (high >> 26) & 3 == 1 then
                    -- a GIF tag, packed as a list of registers: UV, XYZ2, UV, XYZ2 (a sprite's two corners)
                    for j = 0, math.min((mem.u32(q) or 0) & 0x7FFF, 64) - 1 do
                        local one, two = mem.u32(q + 24 + 32 * j) or 0, mem.u32(q + 40 + 32 * j) or 0
                        sprites[#sprites + 1] = { one & 0xFFFF, one >> 16, (two & 0xFFFF) - (one & 0xFFFF),
                                                  (two >> 16) - (one >> 16) }
                    end
                end
            end
        end
        if id == 2 then
            at = next_at
        elseif id == 1 then
            at = at + 16 * (count + 1)
        elseif id == 3 or id == 4 then
            at = at + 16
        else
            break
        end
    end
    local out, i = {}, 1
    while i < #sprites do
        local a, b = sprites[i], sprites[i + 1]
        if a[3] == 16 * CELL_W and a[4] == 16 * CELL_H and b[3] == a[3] and b[4] == a[4]
                and b[1] == a[1] - 32 and b[2] == a[2] - 16 then
            table.insert(out, 1, b)
            i = i + 2
        else
            i = i + 1
        end
    end
    return out
end

local placed, pending, tries = false, nil, 0 -- a layout up; the page said and waiting for one, and for how long
local placed_last, gone = nil, 0 -- the laid-out page's last cell; frames its characters have not been drawn

local function unplace()
    pending, placed_last, gone = nil, nil, 0
    if placed then
        reader.layout("dialogue", nil)
        placed = false
    end
end

--- The window's characters in the draw lists, from the tables that hold any, when they agree; else nil.
local function window_cells()
    local cells = nil
    for k = 0, 2 do
        local ot = mem.u32(OTS + 4 * k)
        local found = ot and characters(ot) or {}
        if #found > 0 then
            if cells and #cells ~= #found then return nil end
            if cells then
                for i = 1, #found do
                    if found[i][1] ~= cells[i][1] or found[i][2] ~= cells[i][2] then return nil end
                end
            end
            cells = found
        end
    end
    return cells
end

--- Lays out the page said last (`shown`, with a speaker's name before it or not) from the window's characters in
--- the draw lists; true once done.
local function place(shown, named)
    local cells = window_cells()
    if not cells then return false end
    local wanted = named and NAME_CELLS or 0
    for _, code in utf8.codes(shown) do
        if code ~= 10 then wanted = wanted + 1 end
    end
    local first = #cells - wanted + 1 -- the window's last characters are the page's
    if first < 1 or (first > 1 and cells[first - 1][2] >= cells[first][2]) then return false end
    local glyphs, k, prev, broke = {}, first + (named and NAME_CELLS or 0), nil, false
    if named then prev = cells[k - 1] end
    local left, top, right, bottom = math.huge, math.huge, 0, 0
    for _, code in utf8.codes(shown) do
        if code == 10 then
            glyphs[#glyphs + 1] = false
            broke = true
        else
            local c = cells[k]
            if prev then
                if broke then
                    if c[2] - prev[2] ~= 16 * ROW then return false end
                elseif c[2] ~= prev[2] or c[1] - prev[1] ~= 16 * STEP then
                    return false
                end
            end
            local x, y = c[1] / 16 - OFFSET_X, (c[2] / 16 - OFFSET_Y) * 2
            glyphs[#glyphs + 1] = code ~= 0x3000 and { x, y, STEP, 2 * CELL_H } -- a space is drawn empty
            left, top = math.min(left, x), math.min(top, y)
            right, bottom = math.max(right, x + STEP), math.max(bottom, y + 2 * CELL_H)
            prev, broke, k = c, false, k + 1
        end
    end
    if right == 0 then return false end
    reader.layout("dialogue", { space = { 640, 448 }, glyphs = glyphs,
                                box = { left, top, right - left, bottom - top } })
    placed, placed_last, gone = true, cells[k - 1], 0
    return true
end

local last, start, head -- the list's count the tick before, where the page starts in it, and its lost start
local said_run -- the longest stretch of characters of the page said last, to find its record by

reader.on_state_loaded(function()
    reader.forget()
    last, start, head, said_run = nil, nil, nil, nil
    unplace()
end)

--- Whether the values a page starts with are at k.
local function opens(at, k)
    for j = 1, #OPEN do
        if value(at, k + j - 1) ~= OPEN[j] then return false end
    end
    return true
end

--- Where the last page in the list starts: the last place the values a page starts with are.
local function opening(at, count)
    for k = count - #OPEN, 0, -1 do
        if opens(at, k) then return k end
    end
    return 0
end

reader.on_frame(function()
    local at, _, count, holds = list()
    if not at or count <= 1 or count > MOST then
        last, start, head = at and count or nil, nil, nil
        reader.forget("page")
        unplace()
        return
    end
    if count ~= last then
        unplace() -- another page coming: the last one's layout goes
        if last and count > last and opens(at, last) then
            start, head = last, nil -- a page put after the ones before it
        elseif last and count < last and last < holds and not opens(at, 0) then
            -- The list dropped `holds` values from its front to make room, and the page's start with them.
            local _, run, run_at, starts = page(at, 0, count)
            if #starts > 0 then
                start, head = 0, choice(at, count, starts)
            else
                -- From the record with the characters still in the list, or with none left, the record after the
                -- page said before (its speaker isn't in the script, and isn't said).
                local found = run_at and before(run)
                start, head = 0, found and found .. page(at, run_at, count) or next_record(said_run)
            end
        else
            start, head = opening(at, count), nil -- a list begun anew, or nothing to go by
        end
    end
    last = count
    -- All drawn: the list ahead has typed all it has, and it is this page.
    local ahead, ahead_typed, ahead_count = list(AHEAD)
    if not ahead or ahead_typed ~= ahead_count or ahead_count <= 1 or not same_end(ahead, ahead_count, at, count) then
        unplace()
        return
    end
    local bytes, speaker = head, nil
    if not bytes then
        local from = start or 0
        if opens(at, from) and value(at, from + #OPEN) == 0 then
            -- A speaker's name, then the line.
            local stop = from + #OPEN + 1
            while stop < count and value(at, stop) ~= NAME_END do stop = stop + 1 end
            speaker = text.sjis((page(at, from + #OPEN + 1, stop))):gsub("\u{3000}", "")
            from = stop + 1
        end
        bytes = page(at, from, count)
    end
    local _, run = page(at, start or 0, count)
    if reader.changed("page", (speaker or "") .. "\0" .. bytes) then
        local shown = text.sjis(bytes)
        if shown:find("%S") and not shown:find("\u{FFFD}", 1, true) then
            unplace()
            reader.emit{ text = shown, speaker = speaker ~= "" and speaker or nil, channel = "dialogue",
                         id = text.hash(bytes), window = "dialogue" }
            pending, tries = { shown, speaker ~= nil and speaker ~= "" }, 0
            said_run = #run >= 4 and run or (head and head:match("[\x81-\x9F\xE0-\xFC][\x40-\xFC][^\n]*")) or said_run
        end
    end
    if placed then
        -- The page's window closes or fades (a scene's end) while its list stands: the layout goes once its last
        -- character has not been drawn for two frames running.
        local cells = window_cells()
        local last_cell = cells and cells[#cells]
        if last_cell and last_cell[1] == placed_last[1] and last_cell[2] == placed_last[2] then
            gone = 0
        else
            gone = gone + 1
            if gone >= 2 then unplace() end
        end
    end
    if pending and not placed then
        tries = tries + 1
        if place(pending[1], pending[2]) or tries >= TRIES then
            pending = nil
        end
    end
end)
