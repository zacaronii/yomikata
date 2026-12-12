-- reader: title 逆転検事2 (Gyakuten Kenji 2)
-- reader: reads the message window's page once it has typed out
-- reader: version BXOJ
-- reader: build fe9319e7
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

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
-- Not covered: who speaks (the window's name tab), the choices, the investigation's menus, the court record.

local FIRST, APART, WINDOWS = 0x020D928C, 0x31C, 3
local MOST = 0x200 -- bytes looked at: more than a page has
local VALUED = 0xE050 -- the mark whose next code is its value
local STILL = 45 -- frames a page stands before it is said: longer than a pause within one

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

reader.on_state_loaded(function()
    reader.forget()
    said, last, stood = nil, {}, {}
end)

reader.on_frame(function()
    for k = 1, WINDOWS do
        local bytes, japanese = page_bytes(FIRST + (k - 1) * APART)
        if not bytes or not japanese then
            last[k], stood[k] = nil, 0
        else
            stood[k] = bytes == last[k] and (stood[k] or 0) + 1 or 0
            last[k] = bytes
            if stood[k] == STILL and bytes ~= said then
                said = bytes
                local shown, value = {}, false
                for _, code in utf8.codes(text.utf16le(bytes)) do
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
                reader.emit{ text = shown, channel = "dialogue", id = text.hash(bytes) }
            end
        end
    end
end)
