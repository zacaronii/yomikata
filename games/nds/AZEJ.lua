-- reader: title ゼルダの伝説 夢幻の砂時計 (Zelda no Densetsu: Mugen no Sunadokei)
-- reader: reads each page of the narration and the talk window as it begins, with the furigana the narration draws
-- reader: version AZEJ
-- reader: build 56565e54
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The scene's message file (a BMG from Japanese/Message on the card, UTF-16, the low byte first) is loaded whole
-- into main memory. Rows are parted by 0x000A and a message ends with 0x0000; the window shows two rows, so a page
-- is two rows (the narration also parts its pages by an empty row). A tag is the word 0x001A, then a byte of its
-- length in bytes (the 0x001A included) and a byte of its group: group 0xFF, kind 2, is a reading (a byte of how
-- many characters of the text after it it stands over, then the reading in UTF-16); group 0xFE is the player's
-- name, which the game keeps at NAME (UTF-16, filled out with spaces); any other tag (a timed wait, a colour) is
-- left out.
-- Two words point into the message being shown as it types, each found by structure in snaps of the opening:
-- TALK, at the character a talk window's page has typed to (zero while no talk is up), and STORY, at the reading
-- the narration has come to (it doesn't move for a talk). Each is followed on its own: a page is said when the
-- word moves into it, so the narration's last page isn't said again while no talk is up.
-- The message it is in is found by the file's own table of messages (its INF1, beside the header "MESGbmg1"),
-- read forward from its start into pages, and the page AT is in is said when AT first comes into it.
--
-- Not covered: who speaks, choices, menus, the map and the touch screen's own messages.

local TALK, STORY = 0x021D524C, 0x021D5B24
local NAME = 0x020EBDD8 -- the player's name
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 0x400 -- bytes of a page, at most
local TAG, ROW = 0x001A, 0x000A
local PAGE_ROWS = 2 -- rows of the window

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "ZELDA_DS:PH\0AZEJ" then
    error("this script is for another build of the game", 0)
end

--- The BMG file loaded around `at`: where its header is, where its messages' text begins, and the messages'
--- starts in it (sorted); nil when none is found within SEARCH bytes before `at`.
local SEARCH = 0x20000
local file = nil
local function file_around(at)
    -- Kept while its table of messages still reads the same: another scene's file can be loaded over the same place.
    if file and at >= file.text and at < file.finish and mem.read(file.inf_at, #file.inf) == file.inf then
        return file
    end
    local from = math.max(LOW, at - SEARCH)
    local bytes = mem.read(from, at - from)
    if not bytes then
        return nil
    end
    local i, last = 1, nil
    while true do
        local k = bytes:find("MESGbmg1", i, true)
        if not k then
            break
        end
        last, i = k, k + 1
    end
    if not last then
        return nil
    end
    local head = from + last - 1
    local size = mem.u32(head + 8)
    local block, starts, text, inf_at, inf = head + 0x20, {}, nil, nil, nil
    for _ = 1, 8 do
        local tag, length = mem.read(block, 4), mem.u32(block + 4)
        if not tag or not length or length < 8 then
            break
        end
        if tag == "INF1" then
            inf_at, inf = block, mem.read(block, length)
            local count, each = mem.u16(block + 8), mem.u16(block + 10)
            for k = 0, count - 1 do
                starts[#starts + 1] = mem.u32(block + 16 + k * each)
            end
        elseif tag == "DAT1" then
            text = block + 8
        end
        block = block + length
    end
    if not text or #starts == 0 or not inf then
        return nil
    end
    table.sort(starts)
    file = { text = text, finish = head + size, starts = starts, inf_at = inf_at, inf = inf }
    return file
end

--- The page of the message that `at` is in: its text with the readings over their words, and where the page
--- begins; nil when `at` isn't in a message of a file found.
local function page(at)
    local f = file_around(at)
    if not f then
        return nil
    end
    local rel, first = at - f.text, nil
    for _, s in ipairs(f.starts) do
        if s <= rel then
            first = s
        else
            break
        end
    end
    if not first then
        return nil
    end
    local begin = f.text + first
    local raw = mem.read(begin, math.min(MOST * 8, f.finish - begin))
    if not raw then
        return nil
    end
    local built, page_from, i, last_row, rows, fresh = reader.builder(), begin, 1, false, 0, true
    local reading, over, held = nil, 0, {}
    local function put(s)
        if reading and over > 0 then
            held[#held + 1] = s
            over = over - 1
            if over == 0 then
                built:add_ruby(table.concat(held), reading)
                reading, held = nil, {}
            end
        else
            built:add(s)
        end
    end
    while i + 1 <= #raw do
        local w = raw:byte(i) + 256 * raw:byte(i + 1)
        if w == 0 then
            break
        elseif w == TAG and i + 3 <= #raw then
            local length, group = raw:byte(i + 2), raw:byte(i + 3)
            if length < 4 then
                break
            end
            if group == 0xFE then
                -- Trimmed a whole character at a time: a byte class would also eat the last byte of ダ or む.
                local name = text.utf16le(mem.wstr(NAME, 32) or "")
                while name:sub(-1) == " " or name:sub(-3) == "\u{3000}" do
                    name = name:sub(1, name:sub(-1) == " " and -2 or -4)
                end
                for _, c in utf8.codes(name) do
                    put(utf8.char(c))
                end
            elseif group == 0xFF and i + 6 <= #raw and raw:byte(i + 4) == 2 then
                over = raw:byte(i + 6)
                local r = {}
                for k = 0, (length - 7) // 2 - 1 do
                    local c = raw:byte(i + 7 + 2 * k) + 256 * raw:byte(i + 8 + 2 * k)
                    if c ~= 0 then
                        r[#r + 1] = utf8.char(c)
                    end
                end
                reading, held = table.concat(r), {}
            end
            i = i + length
        elseif w == ROW then
            -- A page is two rows (the window's): it ends after its second row, or at an empty row.
            if fresh then -- an empty row just after a page's end belongs to that end
                page_from = begin + i + 1
            else
                rows = rows + 1
                if last_row or rows >= PAGE_ROWS then
                    if begin + i + 1 > at then
                        break
                    end
                    built, page_from, reading, over, held = reader.builder(), begin + i + 1, nil, 0, {}
                    last_row, rows, fresh = false, 0, true
                else
                    last_row = true
                end
            end
            i = i + 2
        else
            if last_row then
                -- A reading's tag comes before the row's first character: the row break goes ahead of it, not
                -- into the characters the reading stands over.
                built:add("\n")
                last_row = false
            end
            fresh = false
            put(utf8.char(w))
            i = i + 2
        end
    end
    if reading and #held > 0 then
        built:add(table.concat(held))
    end
    return built, page_from
end

local said = {} -- for each word, where the page it last said begins

reader.on_state_loaded(function()
    reader.forget()
    said, file = {}, nil
end)

--- Says the page the word at `word` has moved into, if it has.
local function follow(word)
    local at = mem.u32(word)
    if at == 0 and word == TALK then
        said[word] = nil -- the talk window has closed: the same page shown again is said again
        return
    end
    if not at or at < LOW + 2 or at >= HIGH or at % 2 ~= 0 then
        return
    end
    local built, from = page(at)
    if not built or from == said[word] then
        return
    end
    if word == TALK and at <= from then
        return -- the talk's word goes to a page's start as soon as the page before has typed: wait for its typing
    end
    said[word] = from
    local shown = built:text()
    if shown:gsub("[%s\u{3000}]", "") ~= "" then
        -- The narration draws a page's readings over it; the talk window draws none, though its messages hold them.
        local ruby = word == STORY and built:ruby() or nil
        reader.emit{ text = shown, ruby = ruby, channel = "dialogue", id = text.hash(shown) }
    end
end

reader.on_frame(function()
    follow(STORY)
    follow(TALK)
end)
