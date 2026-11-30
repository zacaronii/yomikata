-- reader: title 英雄伝説 空の軌跡FC (Eiyuu Densetsu: Sora no Kiseki FC)
-- reader: reads the message window's page as it stands
-- reader: version ULJM05170
-- reader: build ULJM05170
-- reader: no hooks
-- reader: no layout where the window and its rows are drawn isn't looked into

-- How the game keeps what it shows. The story is Falcom's scena programs (PSP_GAME/USRDIR/data/scenario/0/*.bin),
-- one for each map, loaded whole. A line said in the message window is copied whole, its control codes too, to a
-- buffer of its own, and the window's object holds where the page shown starts and ends in that copy. The words
-- from WINDOWS point to the windows' objects (0 where no window is up; a second speaker's window takes the next
-- word); +0x7C is the page's start and +0x78 its end. Found in snaps of the opening's pages: the only words that
-- moved with the pages through the copy.
--
-- Text is Shift-JIS with codes among it: 0x01 a new row, 0x02 a wait for a press, 0x03 a new page; "#" and a number
-- and a letter set the face, the size, the place and so on (F, S, P, A, W, K, I), left out; "#" a number "R" and a
-- reading up to "#" is ruby over the word before, left out too. A page types in over some frames: it is said once
-- it has stood STAND frames.
--
-- Not covered: the speaker's name on the window, choices, the menus, books and notes, the battle's lines.

local WINDOWS, SLOTS = 0x08B8782C, 4 -- the words that point to the message windows' objects
local MOST = 1024 -- bytes of a page
local STAND = 12 -- frames a page stands before it is said

if mem.u32(0x08884000) ~= 0x24120005 or mem.u32(0x08944000) ~= 0x14A0FFEB then
    error("this script is for another build of the game", 0)
end

--- Whether `a` is an address in the game's memory.
local function inside(a)
    return a and a >= 0x08800000 and a < 0x0A000000
end

--- A page's bytes as text: rows by 0x01, codes left out.
local function decode(bytes)
    bytes = bytes:gsub("#%d+R[^#]*#", "") -- ruby
    bytes = bytes:gsub("#%d+[A-Za-z]", "") -- face, size, place...
    local out, i = {}, 1
    while i <= #bytes do
        local c = bytes:byte(i)
        if c == 0x01 then
            out[#out + 1] = "\n"
            i = i + 1
        elseif c < 0x20 then
            i = i + 1
        else
            local j = i
            while j <= #bytes and bytes:byte(j) >= 0x20 do
                j = j + 1
            end
            out[#out + 1] = text.sjis(bytes:sub(i, j - 1))
            i = j
        end
    end
    return (table.concat(out):gsub("^\n+", ""):gsub("\n+$", ""))
end

--- The page shown in window `slot`, as (key, text), or nil.
local function page(slot)
    local object = mem.u32(WINDOWS + 4 * slot)
    if not inside(object) then
        return nil
    end
    local from, to = mem.u32(object + 0x7C), mem.u32(object + 0x78)
    if not inside(from) or not inside(to) or to <= from or to - from > MOST then
        return nil
    end
    local bytes = mem.read(from, to - from) or ""
    return string.format("%x:%x", from, to) .. bytes, decode(bytes)
end

local last, waiting, stood -- for each window: what was said last, what was seen last and for how many frames

reader.on_state_loaded(function()
    last, waiting, stood = {}, {}, {}
end)
last, waiting, stood = {}, {}, {}

reader.on_frame(function()
    for slot = 0, SLOTS - 1 do
        local key, said = page(slot)
        if key and key ~= last[slot] then
            if key ~= waiting[slot] then
                waiting[slot], stood[slot] = key, 0
            end
            stood[slot] = stood[slot] + 1
            if stood[slot] >= STAND then
                last[slot] = key
                if said ~= "" then
                    reader.emit({ text = said })
                end
            end
        end
    end
end)
