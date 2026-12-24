-- The talk window of Pokémon X and Y (one engine; each game its build check).
--
-- The page in the window is kept as UTF-16 (little-endian), ended by a zero, in a block of the heap whose header
-- of 0x30 bytes begins with the word 0x5544 and the block's size, with a word 16 bytes in that goes with the size:
-- 0x220 and 0x10C, or 0x420 and 0x119 (KINDS; a few other blocks have these too): the window's is the one that holds
-- a page. The text's codes are the games' own: 0x10, then a count, then that
-- many words (a name or a number filled in, a colour, the wait for the button that ends a page); a line feed
-- ends a row. The window's buffer is found by its header, where it was last found or, once that no longer holds,
-- anew over a stretch of the FCRAM. The page is written whole before it types, so it is said once it has stood
-- the same for STILL frames and differs from the last said.

local pokemon3ds = {}

local MOST = 0x200
local STILL = 150
local AGAIN = 30
local CHUNK = 0xFFF00 -- a read is at most 1 MB: a chunk and the bytes that overlap the next
local MARK = "\x44\x55\0\0"
-- The windows' blocks: their size (the word after 0x5544) to the word 16 bytes in. 0x220: the opening's window;
-- 0x420: the talk window in the house (seen 2026-12-24).
local KINDS = { ["\x20\x02\0\0"] = "\x0C\x01\0\0", ["\x20\x04\0\0"] = "\x19\x01\0\0" }

--- The page at `at` as UTF-8: the 0x10 codes and the rows' breaks left out. Nil when what is there isn't text.
function pokemon3ds.page(at)
    local raw = mem.read(at, 2 * MOST)
    if not raw or #raw < 2 then
        return nil
    end
    local out, i, n = {}, 1, #raw // 2
    while i <= n do
        local c = string.unpack("<I2", raw, 2 * i - 1)
        if c == 0 then
            return table.concat(out)
        elseif c == 0x10 then
            if i + 1 > n then
                return nil
            end
            i = i + 2 + string.unpack("<I2", raw, 2 * (i + 1) - 1)
        elseif c == 0x0A then
            i = i + 1
        elseif c < 0x20 or (c >= 0xD800 and c <= 0xDFFF) then
            return nil
        else
            out[#out + 1] = utf8.char(c)
            i = i + 1
        end
    end
    return nil
end

local function header(at, raw)
    raw = raw or mem.read(at, 20)
    return raw and #raw >= 20 and raw:sub(1, 4) == MARK and KINDS[raw:sub(5, 8)] ~= nil
        and KINDS[raw:sub(5, 8)] == raw:sub(17, 20)
end

local function holds_page(at)
    local page = pokemon3ds.page(at + 0x30)
    return page and page:find("%S") ~= nil
end

local function find(lo, hi)
    for base = lo, hi - 1, CHUNK do
        local chunk = mem.read(base, CHUNK + 16)
        if chunk then
            local from = 1
            while true do
                local i = chunk:find(MARK, from, true)
                if not i then
                    break
                end
                local at = base + i - 1
                if at % 4 == 0 and i + 19 <= #chunk and header(at, chunk:sub(i, i + 19)) and holds_page(at) then
                    return at
                end
                from = i + 1
            end
        end
    end
    return nil
end

--- Reads the window: `first` (where its header was found in play) and the FCRAM's stretch to look over again.
function pokemon3ds.read(first, lo, hi)
    local said, last, stood = nil, nil, 0
    local at, wait = first, 0

    reader.on_state_loaded(function()
        reader.forget()
        said, last, stood = nil, nil, 0
        at, wait = first, 0
    end)

    reader.on_frame(function()
        if not (at and header(at) and holds_page(at)) then
            at = nil
            if wait > 0 then
                wait = wait - 1
                last, stood = nil, 0
                return
            end
            at = (header(first) and holds_page(first) and first) or find(lo, hi)
            if not at then
                wait = AGAIN
                last, stood = nil, 0
                return
            end
        end
        local now = pokemon3ds.page(at + 0x30)
        if not now or not now:find("%S") then
            last, stood = nil, 0
            return
        end
        stood = now == last and stood + 1 or 0
        last = now
        if stood ~= STILL or now == said then
            return
        end
        said = now
        reader.emit{ text = now, channel = "dialogue", id = text.hash(now) }
    end)
end

return pokemon3ds
