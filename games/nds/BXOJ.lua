-- reader: title 逆転検事2 (Gyakuten Kenji 2)
-- reader: reads the message window's page once it has typed out
-- reader: version BXOJ
-- reader: build fe9319e7
-- reader: no hooks

-- How the game keeps what it shows.
--
-- Each message window (the narration's, the talk's with a name tab, ...) is an object in main memory, one after
-- another 0x31C bytes apart, and keeps its page as it types, in UTF-16 (the low byte first): a row ended by
-- 0x000A, the page by 0x0000 (what follows is left from pages before). The page grows a character at a time,
-- may stand a moment within it, and is emptied when the window closes. Each window is watched on its own: a page
-- is said once it has stood the same for STILL frames and differs from the last said.
-- The game's own marks are U+E000-U+F8FF, and aren't text. U+E050 takes the code after it as its value (0x0016 and
-- 0x0024 on the one page it was seen on, where a place and time are shown), so that isn't text either.
--
-- Where it shows: every window draws its page in the same place on the top screen, on a background layer (no
-- sprites, and a snap of a DS keeps no video memory). The game keeps one pen for it in main memory: at PEN its
-- x and at PEN + 2 its y, in dots from the text's corner, where the next character goes. A character moves it
-- 14 dots on (the wide space U+FF3F too), a row's end puts it back to 0 and 20 dots down, and U+E050's value puts
-- it at that x (the place and time are set in so). So the script walks the said page the same way, and lays it
-- out only if it ends where the pen is: the pen is the game's own word that the page is the one drawn, typed out.
-- Each box is the font's 14 by 14 cell, from CORNER: the ink seen lies from x 9 and from y 151 on the first
-- row, 171 on the second (as in the first game, whose cells are sprites: 1 to 13 across, 3 to 15 down). A blank
-- gets no box. Closed when the window's page changes or empties.
--
-- Not covered: who speaks (the window's name tab), the choices, the investigation's menus, the court record.

local FIRST, APART, WINDOWS = 0x020D928C, 0x31C, 3
local MOST = 0x200 -- bytes looked at: more than a page has
local VALUED = 0xE050 -- the mark whose next code is its value
local STILL = 45 -- frames a page stands before it is said: longer than a pause within one
local PEN = 0x020D99CE -- the pen's x, then its y (two halfwords)
local STEP, LINE = 14, 20 -- dots a character moves the pen on, and a row down
local CORNER = { 9, 150 } -- where a box is with the pen at 0, 0, on the 256 by 384 picture

-- The build: the card's header, which the console keeps a copy of at the top of main memory.
if mem.read(0x023FFE00, 16) ~= "GYAKUKEN2\0\0\0BXOJ" then
    error("this script is for another build of the game", 0)
end

--- A window's page: its bytes up to its end (0x0000 at an even place), and whether it holds any Japanese.
local function page_bytes(at)
    local raw = mem.read(at, MOST)
    if not raw then
        return nil, false
    end
    local japanese = false
    for i = 1, #raw - 1, 2 do
        local code = raw:byte(i) + 256 * raw:byte(i + 1)
        if code == 0 then
            return raw:sub(1, i - 1), japanese
        end
        japanese = japanese or (code >= 0x3000 and code < 0xA000)
    end
    return raw, japanese
end

local said, last, stood = nil, {}, {}
local placed = nil -- the window whose page is laid out

local function unplace()
    if placed then
        reader.layout("message", nil)
    end
    placed = nil
end

--- The boxes of a page's characters (false for a blank and between rows), walking it as the pen does; and
--- where the pen ends.
local function boxes(codes)
    local glyphs, x, y, value = {}, 0, 0, false
    for _, code in ipairs(codes) do
        if value then
            x, value = code, false
        elseif code == VALUED then
            value = true
        elseif code == 0x0A then
            glyphs[#glyphs + 1] = false
            x, y = 0, y + LINE
        elseif code < 0xE000 or code > 0xF8FF then
            local blank = code == 0xFF3F or code == 0x3000 or code == 0x20
            glyphs[#glyphs + 1] = not blank and { CORNER[1] + x, CORNER[2] + y, STEP, STEP }
            x = x + STEP
        end
    end
    return glyphs, x, y
end

--- Lays out window k's page if the pen stands where it ends.
local function lay_out(k, codes)
    local glyphs, x, y = boxes(codes)
    local w, h = reader.picture()
    if mem.u16(PEN) ~= x or mem.u16(PEN + 2) ~= y or w ~= 256 or h ~= 384 then
        return
    end
    local left, top, right, bottom = math.huge, math.huge, 0, 0
    for _, g in ipairs(glyphs) do
        if g then
            left, top = math.min(left, g[1]), math.min(top, g[2])
            right, bottom = math.max(right, g[1] + g[3]), math.max(bottom, g[2] + g[4])
        end
    end
    if right > 0 then
        reader.layout("message", { space = { w, h }, box = { left, top, right - left, bottom - top },
                                   glyphs = glyphs })
        placed = k
    end
end

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood, placed = nil, {}, {}, nil
end)

reader.on_frame(function()
    for k = 1, WINDOWS do
        local bytes, japanese = page_bytes(FIRST + (k - 1) * APART)
        if placed == k and bytes ~= last[k] then
            unplace()
        end
        if not bytes or not japanese then
            last[k], stood[k] = nil, 0
        else
            stood[k] = bytes == last[k] and (stood[k] or 0) + 1 or 0
            last[k] = bytes
            if stood[k] == STILL and bytes ~= said then
                said = bytes
                local codes, shown, value = {}, {}, false
                for _, code in utf8.codes(text.utf16le(bytes)) do
                    codes[#codes + 1] = code
                    if value then -- the value of the mark before it
                        value = false
                    elseif code == VALUED then
                        value = true
                    elseif code == 0xFF3F then -- the game's wide space, drawn as one
                        shown[#shown + 1] = "\u{3000}"
                    elseif code < 0xE000 or code > 0xF8FF then -- the game's own marks, not characters
                        shown[#shown + 1] = utf8.char(code)
                    end
                end
                shown = table.concat(shown)
                unplace()
                reader.emit{ text = shown, channel = "dialogue", id = text.hash(bytes), window = "message" }
                lay_out(k, codes)
            end
        end
    end
end)
