-- reader: title ポケットモンスター ブラック (Pocket Monsters Black)
-- reader: reads the message window's rows once a page has typed out; where they're drawn
-- reader: version IRBJ
-- reader: build 7749dd46
-- reader: no hooks

-- How the game keeps what it shows: lib/pokemon5.lua.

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
__module["lib.pokemon5"] = function()
-- The message window of Pocket Monsters Black and White on the DS (one engine; each game checks its own build).
--
-- A message is kept whole in main memory, in UTF-16 (the low byte first), behind a header: its length in
-- words, then the word pair 0xD2EC 0xB6F8; it ends with 0xFFFF. 0xFFFE ends a row; 0xF000 starts a command,
-- followed by the command's word, the number of words it takes, and those words. The command 0xBE01 waits for
-- the button and then clears the window; 0xBE00 waits and then scrolls a row up. A word of the window's printer
-- (AT) points into the message as it types: once a page has typed out, it stands just past that page's wait.
-- The printer is made anew in the heap by each kind of scene (in White, the opening's at 0x022DFC80, a town's elsewhere);
-- the heap marks it with the bytes "tcbl.c" 0x2C before AT, so it is looked for by them every LOOK_EVERY frames.
-- An old printer may stay in memory, its mark and AT intact, after a new one is made (after the name is typed):
-- of those whose AT points into a message, the one whose AT has moved since the last look is followed. The window
-- shows two rows, so the reader says the last two rows (or one) since the window was last cleared. A message's
-- last page may have no wait after it: AT then stands on the 0xFFFF once it has typed.
--
-- Not covered: other commands (a name put into the message, colours) are left out; the choices, the menus,
-- the fights' own messages unless they use the same window.

local widths = require("lib.pokemon5_widths")

local pokemon5 = {}

local MARK, AFTER = "tcbl.c", 0x2C -- the heap's mark, and where AT stands after it
local LOOK_EVERY = 30 -- frames between looks for the printers
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 0x800 -- bytes looked back for the message's header: more than a message has
local CMD, ROW, ENDS = 0xF000, 0xFFFE, 0xFFFF
local CLEAR, SCROLL = 0xBE01, 0xBE00
local TAG = "\xEC\xD2\xF8\xB6"
local BMP, START, PITCH = -0x0C, 0x24, 0x26 -- from AT: the window's bitmap, the pen's first x, the rows' step
local SPACES = { [0x20] = true, [0x3000] = true }


local function word(s, i)
    return s:byte(i) + 256 * s:byte(i + 1)
end

--- The start of the message that `at` points into: just past its header, the length's end matching an 0xFFFF.
local function start_of(at)
    local from = math.max(LOW, at - MOST)
    local bytes = mem.read(from, at - from)
    if not bytes or #bytes < at - from then
        return nil
    end
    local i = #bytes - 3
    while i >= 3 do
        if bytes:sub(i, i + 3) == TAG and (from + i - 1) % 2 == 0 then
            local first = from + i + 3 -- the text's first byte, as an address
            local length = word(bytes, i - 2)
            local last = mem.read(first + 2 * length, 2)
            if last and word(last, 1) == ENDS and first + 2 * length >= at then
                return first
            end
        end
        i = i - 1
    end
    return nil
end

--- The rows shown once the page up to `at` has typed: the last two since the window was last cleared, as text,
--- and as { codes = the row's code points, at = its row in the window from 0, plain = no other command in it }.
local function shown(first, at)
    local bytes = mem.read(first, at - first)
    if not bytes or #bytes < at - first then
        return nil
    end
    local rows, row, plain, i = {}, {}, true, 1
    local function close()
        rows[#rows + 1] = { codes = row, plain = plain }
        row, plain = {}, true
    end
    while i + 1 <= #bytes do
        local w = word(bytes, i)
        if w == CMD and i + 5 <= #bytes then
            local command, count = word(bytes, i + 2), word(bytes, i + 4)
            if command == CLEAR then
                if i + 6 + 2 * count <= #bytes - 1 then -- a wait before this page: the window was cleared
                    rows, row, plain = {}, {}, true
                end
            elseif command == SCROLL then
                close()
            else
                plain = false
            end
            i = i + 6 + 2 * count
        elseif w == ROW then
            close()
            i = i + 2
        else
            row[#row + 1] = w
            i = i + 2
        end
    end
    if #row > 0 then
        close()
    end
    local kept, texts = {}, {}
    local top = math.max(1, #rows - 1)
    for k = top, #rows do
        if #rows[k].codes > 0 then
            rows[k].at = k - top
            kept[#kept + 1] = rows[k]
            texts[#texts + 1] = utf8.char(table.unpack(rows[k].codes))
        end
    end
    return table.concat(texts, "\n"), kept
end

--- The printers: each "tcbl.c" mark in main memory whose word 0x2C on points into a message, as {where AT is = AT}.
local function find_printers()
    local found, CHUNK = {}, 0x100000
    for from = LOW, HIGH - 1, CHUNK - 8 do
        local bytes = mem.read(from, CHUNK)
        if not bytes then
            break
        end
        local i = bytes:find(MARK, 1, true)
        while i do
            local at_word = from + i - 1 + AFTER
            local at = mem.u32(at_word)
            if at and at >= LOW + 6 and at < HIGH and at % 2 == 0 and start_of(at) then
                found[at_word] = at
            end
            i = bytes:find(MARK, i + 1, true)
        end
    end
    return found
end

--- Where the rows `kept` (from shown) are drawn, for the printer whose AT is at `printer`: { box, glyphs } in the
--- pixels of the picture with the top screen above the bottom one (256 by 384), or nil when it can't be told.
local function place(printer, kept)
    local w, h = reader.picture()
    if w ~= 256 or h ~= 384 then
        return nil
    end
    local bmp = mem.u32(printer + BMP)
    if not bmp or bmp < LOW or bmp >= HIGH then
        return nil
    end
    local head = mem.read(bmp, 7)
    local start, pitch = mem.u16(printer + START), mem.u8(printer + PITCH)
    if not head or #head < 7 or not start or not pitch or pitch == 0 or head:byte(3) >= 4 then
        return nil -- a frame from 4 on is the bottom screen's: not seen
    end
    local left, top = 8 * head:byte(4), 8 * head:byte(5)
    local glyphs = {}
    for k, row in ipairs(kept) do
        if not row.plain then
            return nil
        end
        if k > 1 then
            glyphs[#glyphs + 1] = false -- the line break
        end
        local x, y = left + start, top + pitch * row.at
        for _, code in ipairs(row.codes) do
            local step = widths.step(code)
            if not step then
                return nil
            end
            glyphs[#glyphs + 1] = not SPACES[code] and { x, y, step, pitch } or false
            x = x + step
        end
    end
    return { space = { w, h }, box = { left, top, 8 * head:byte(6), 8 * head:byte(7) }, glyphs = glyphs }
end

--- Follows the window and says its rows; a game script calls it once, after its build check. With `layout`
--- (options.layout true), where they are drawn too: each character's cell from the pen, which starts START into the
--- window's bitmap (its corner at +3 and +4, in tiles, its size at +5 and +6) and steps by the font's widths, a row
--- PITCH below the last. A page with a command inside (a colour) isn't laid out.
function pokemon5.read(options)
    local laying = options and options.layout
    local printer, looked, seen = nil, -LOOK_EVERY, {}
    -- Where the last page said stood, and the message's bytes up to there (with its header): a new message in
    -- the same place may stop at the same address, so the address alone doesn't tell a page from the one before.
    local said_at, said_first, said_raw = nil, nil, nil
    local placed = false

    local function unplace()
        if placed then
            reader.layout("dialogue", nil)
            placed = false
        end
    end

    reader.on_state_loaded(function()
        reader.forget()
        unplace()
        said_at, said_first, said_raw = nil, nil, nil
        printer, looked, seen = nil, -LOOK_EVERY, {}
    end)

    local frame = 0

    reader.on_frame(function()
        frame = frame + 1
        if printer and mem.read(printer - AFTER, #MARK) ~= MARK then
            printer = nil
        end
        if frame - looked >= LOOK_EVERY then
            looked = frame
            local found = find_printers()
            if printer and not found[printer] then
                printer = nil
            end
            for where, at in pairs(found) do
                if (seen[where] and seen[where] ~= at) or not printer then
                    printer = where -- one that has moved since the last look, else any while none is followed
                end
            end
            seen = found
        end
        local at = printer and mem.u32(printer)
        if placed and (at ~= said_at or mem.u32(printer - 4) == 0) then
            unplace() -- the next page types, the printer is gone, or its message is done and the window shut
        end
        if not at or at < LOW + 6 or at >= HIGH or at % 2 ~= 0 then
            return
        end
        if at == said_at and mem.read(said_first - 6, at - said_first + 6) == said_raw then
            return
        end
        -- Only once the page has typed: just past a wait, or at the message's end (a last page with no wait after it).
        local tail = mem.read(at - 6, 8)
        if not tail or #tail < 8 then
            return
        end
        local waited = word(tail, 1) == CMD and (word(tail, 3) == CLEAR or word(tail, 3) == SCROLL)
        if not waited and word(tail, 7) ~= ENDS then
            return
        end
        local first = start_of(at)
        if not first then
            return
        end
        said_at, said_first, said_raw = at, first, mem.read(first - 6, at - first + 6)
        local page, kept = shown(first, at)
        if page and page ~= "" then
            reader.emit{ text = page, channel = "dialogue", window = "dialogue", id = text.hash(page) }
            unplace()
            local where = laying and place(printer, kept)
            if where then
                placed = reader.layout("dialogue", where)
            end
        end
    end)
end

return pokemon5
end
__module["lib.pokemon5_widths"] = function()
-- How far the pen of Pocket Monsters Black and White's message font steps for each character: the font is the
-- card's a/0/2/3 file 0 (an NFTR font of 12 by 15 cells, two bits a pixel). Each of its glyphs starts with three
-- bytes, the glyph's left edge, its width and the pen's step, and the step is what is kept here. The step for a
-- code point is that of the last entry at or before it: { first code point, step, ... }, in code point order.
-- The game reads a glyph's bytes from the card as it draws it, so the steps aren't all in main memory.

local pokemon5_widths = {}

local STEPS = {
    0x0020, 4, 0x0021, 5, 0x0022, 6, 0x0024, 7, 0x0025, 6, 0x0027, 5, 0x002A, 6, 0x002C, 5, 0x002F, 6, 0x0031, 5,
    0x0032, 6, 0x003A, 5, 0x003D, 6, 0x003E, 5, 0x003F, 6, 0x005B, 5, 0x005C, 6, 0x005D, 5, 0x005E, 6, 0x0060, 5,
    0x0061, 6, 0x0066, 5, 0x0067, 6, 0x0069, 3, 0x006A, 6, 0x006C, 4, 0x006D, 6, 0x007C, 4, 0x007D, 6, 0x007E, 7,
    0x00A1, 4, 0x00A7, 6, 0x00A8, 8, 0x00AA, 6, 0x00B0, 5, 0x00B1, 11, 0x00B4, 5, 0x00B6, 9, 0x00BA, 6, 0x00C6, 10,
    0x00C7, 6, 0x00D7, 11, 0x00D8, 7, 0x00D9, 6, 0x00E6, 10, 0x00E7, 6, 0x00EC, 4, 0x00F0, 6, 0x00F7, 11,
    0x00F8, 6, 0x0152, 10, 0x015E, 6, 0x0435, 9, 0x0436, 11, 0x0437, 9, 0x043A, 8, 0x043B, 9, 0x043C, 11,
    0x043D, 9, 0x0444, 13, 0x0445, 9, 0x0446, 10, 0x0447, 9, 0x0448, 11, 0x0449, 12, 0x044A, 11, 0x044B, 10,
    0x044C, 9, 0x044E, 11, 0x044F, 9, 0x2010, 7, 0x2015, 13, 0x2018, 5, 0x201C, 6, 0x2020, 9, 0x2026, 12,
    0x2030, 13, 0x2032, 5, 0x2033, 8, 0x203B, 11, 0x2103, 13, 0x212B, 11, 0x2160, 4, 0x2161, 6, 0x2162, 9,
    0x2163, 11, 0x2164, 9, 0x2165, 11, 0x2166, 12, 0x2167, 13, 0x2168, 11, 0x2169, 10, 0x2190, 8, 0x2191, 7,
    0x2192, 8, 0x2193, 7, 0x21D2, 9, 0x21D4, 8, 0x2203, 9, 0x2207, 11, 0x2211, 9, 0x221A, 13, 0x221D, 12,
    0x221E, 13, 0x221F, 9, 0x2220, 11, 0x2225, 6, 0x2227, 9, 0x222B, 7, 0x222C, 9, 0x222E, 7, 0x2234, 12,
    0x223D, 13, 0x2252, 11, 0x226A, 10, 0x22A5, 11, 0x2312, 13, 0x2460, 9, 0x2464, 8, 0x2466, 9, 0x2467, 6,
    0x2469, 8, 0x246B, 5, 0x246C, 6, 0x2486, 12, 0x25A0, 9, 0x25BC, 13, 0x25C6, 9, 0x25CF, 13, 0x2600, 9,
    0x2606, 13, 0x2640, 9, 0x2642, 7, 0x2660, 9, 0x266D, 8, 0x266F, 11, 0x3000, 8, 0x3001, 10, 0x3003, 8,
    0x3005, 12, 0x3006, 13, 0x3008, 7, 0x300A, 10, 0x3010, 6, 0x3012, 11, 0x3013, 13, 0x3014, 6, 0x301D, 8,
    0x3041, 10, 0x3042, 12, 0x3043, 10, 0x3044, 12, 0x3045, 9, 0x3046, 11, 0x3047, 10, 0x3048, 12, 0x3049, 11,
    0x304A, 12, 0x304F, 8, 0x3050, 11, 0x3051, 12, 0x3053, 11, 0x3054, 12, 0x3055, 11, 0x3059, 12, 0x3063, 10,
    0x3064, 12, 0x3066, 11, 0x3067, 12, 0x3068, 11, 0x306A, 12, 0x306D, 11, 0x306E, 12, 0x3083, 11, 0x3084, 12,
    0x3085, 10, 0x3086, 12, 0x3087, 10, 0x3088, 12, 0x308A, 10, 0x308B, 12, 0x308E, 11, 0x308F, 12, 0x3090, 13,
    0x3092, 12, 0x309B, 6, 0x309C, 5, 0x309D, 7, 0x309E, 9, 0x30A1, 10, 0x30A2, 12, 0x30A3, 9, 0x30A4, 12,
    0x30A5, 10, 0x30A6, 12, 0x30A7, 10, 0x30A8, 12, 0x30A9, 10, 0x30AA, 12, 0x30B3, 11, 0x30B5, 12, 0x30BD, 11,
    0x30BE, 12, 0x30C3, 10, 0x30C4, 12, 0x30C8, 9, 0x30CA, 12, 0x30CE, 11, 0x30CF, 12, 0x30D2, 10, 0x30D3, 11,
    0x30D6, 12, 0x30DF, 11, 0x30E0, 12, 0x30E1, 10, 0x30E2, 12, 0x30E3, 10, 0x30E4, 12, 0x30E5, 10, 0x30E6, 12,
    0x30E7, 10, 0x30E8, 12, 0x30EA, 10, 0x30EB, 12, 0x30EC, 11, 0x30ED, 12, 0x30F0, 13, 0x30F2, 12, 0x30F5, 10,
    0x30F6, 11, 0x30FB, 5, 0x30FC, 11, 0x30FD, 7, 0x30FE, 9, 0x3131, 10, 0x3132, 11, 0x3134, 10, 0x3138, 11,
    0x3139, 10, 0x3143, 11, 0x314B, 10, 0x314E, 11, 0x314F, 6, 0x3154, 8, 0x3155, 6, 0x3156, 8, 0x3157, 11,
    0x3163, 4, 0x3231, 13, 0x3314, 12, 0x3318, 13, 0x3326, 11, 0x332B, 13, 0x3349, 12, 0x334A, 13, 0x338E, 12,
    0x339C, 13, 0x339D, 12, 0x339E, 13, 0x33A1, 12, 0x33C4, 11, 0x33CD, 13, 0x4E86, 12, 0x4E88, 13, 0x51FA, 11,
    0x5200, 13, 0x5360, 12, 0x5370, 13, 0x53E3, 12, 0x53E4, 13, 0x540D, 12, 0x540E, 13, 0x5915, 12, 0x5916, 13,
    0x5DDD, 12, 0x5DDE, 13, 0x5F15, 12, 0x5F1F, 13, 0x65E5, 11, 0x65E7, 13, 0x6708, 12, 0x6709, 13, 0x7528, 12,
    0x7530, 13, 0x7532, 11, 0x7537, 13, 0x767D, 12, 0x767E, 13, 0x76EE, 11, 0x76F2, 13, 0x8096, 11, 0x809D, 13,
    0x81EA, 11, 0x81ED, 13, 0x89D2, 12, 0x89E3, 13, 0xAC00, 12, 0xAC1C, 11, 0xAC38, 12, 0xAC54, 11, 0xACFC, 12,
    0xAD18, 11, 0xAE4C, 12, 0xAE68, 11, 0xAE84, 12, 0xAEBC, 11, 0xAF48, 12, 0xAF64, 11, 0xB098, 12, 0xB0B4, 11,
    0xB0D0, 12, 0xB108, 11, 0xB194, 12, 0xB1CC, 11, 0xB2E4, 12, 0xB300, 11, 0xB31C, 12, 0xB354, 11, 0xB3E0, 12,
    0xB3FC, 11, 0xB530, 12, 0xB54C, 11, 0xB62C, 12, 0xB648, 11, 0xB77C, 12, 0xB798, 11, 0xB7B4, 12, 0xB7EC, 11,
    0xB878, 12, 0xB894, 11, 0xB9C8, 12, 0xB9E4, 11, 0xBA00, 12, 0xBA38, 11, 0xBAC4, 12, 0xBAFC, 11, 0xBC14, 12,
    0xBC30, 11, 0xBC4C, 12, 0xBC84, 11, 0xBD10, 12, 0xBD2C, 11, 0xBE60, 12, 0xBE7C, 11, 0xBE98, 12, 0xBED0, 11,
    0xC0AC, 12, 0xC0C8, 11, 0xC0E4, 12, 0xC100, 11, 0xC1A8, 12, 0xC1C4, 11, 0xC2EB, 12, 0xC2EC, 11, 0xC2F8, 12,
    0xC314, 11, 0xC330, 12, 0xC368, 11, 0xC3F4, 12, 0xC410, 11, 0xC544, 12, 0xC560, 11, 0xC57C, 12, 0xC598, 11,
    0xC640, 12, 0xC65C, 11, 0xC783, 12, 0xC784, 11, 0xC790, 12, 0xC7AC, 11, 0xC7C8, 12, 0xC7E4, 11, 0xC88C, 12,
    0xC8A8, 11, 0xC9DC, 12, 0xC9F8, 11, 0xCA14, 12, 0xCA4C, 11, 0xCAD8, 12, 0xCAF4, 11, 0xCC28, 12, 0xCC44, 11,
    0xCC60, 12, 0xCC98, 11, 0xCD24, 12, 0xCD5C, 11, 0xCE74, 12, 0xCE90, 11, 0xCEAC, 12, 0xCEE4, 11, 0xCF70, 12,
    0xCF8C, 11, 0xD0C0, 12, 0xD0DC, 11, 0xD0F8, 12, 0xD130, 11, 0xD1BC, 12, 0xD1D8, 11, 0xD30C, 12, 0xD328, 11,
    0xD344, 12, 0xD37C, 11, 0xD408, 12, 0xD440, 11, 0xD558, 12, 0xD574, 11, 0xD590, 12, 0xD5C8, 11, 0xD654, 12,
    0xD670, 11, 0xFF01, 9, 0xFF03, 11, 0xFF04, 9, 0xFF05, 12, 0xFF06, 9, 0xFF08, 5, 0xFF0A, 9, 0xFF0B, 8,
    0xFF0C, 5, 0xFF0D, 8, 0xFF0E, 5, 0xFF0F, 7, 0xFF10, 8, 0xFF1A, 5, 0xFF1C, 11, 0xFF1F, 9, 0xFF21, 8, 0xFF25, 7,
    0xFF27, 8, 0xFF29, 4, 0xFF2A, 7, 0xFF2B, 8, 0xFF3B, 6, 0xFF3C, 13, 0xFF3D, 6, 0xFF3F, 8, 0xFF40, 5, 0xFF41, 8,
    0xFF46, 7, 0xFF47, 8, 0xFF49, 4, 0xFF4A, 8, 0xFF4B, 7, 0xFF4C, 4, 0xFF4D, 8, 0xFF52, 6, 0xFF53, 8, 0xFF54, 6,
    0xFF55, 8, 0xFF5B, 6, 0xFF5C, 4, 0xFF5D, 6, 0xFF5E, 12, 0xFF61, 6, 0xFF62, 5, 0xFF66, 7, 0xFF70, 6, 0xFF71, 7,
    0xFF9E, 5, 0xFFE0, 9, 0xFFE1, 10, 0xFFE2, 9, 0xFFE3, 13, 0xFFE5, 9
}

--- The pen's step after `code` (a code point), in pixels.
function pokemon5_widths.step(code)
    local lo, hi = 1, #STEPS // 2
    if code < STEPS[1] then
        return nil
    end
    while lo < hi do
        local mid = (lo + hi + 1) // 2
        if STEPS[2 * mid - 1] <= code then
            lo = mid
        else
            hi = mid - 1
        end
    end
    return STEPS[2 * lo]
end

return pokemon5_widths
end
local pokemon5 = require("lib.pokemon5")

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "POKEMON B\0\0\0IRBJ" then
    error("this script is for another build of the game", 0)
end

pokemon5.read{ layout = true } -- the layout checked on Black's pictures only
