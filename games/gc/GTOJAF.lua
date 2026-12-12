-- reader: title テイルズ オブ シンフォニア (Tales of Symphonia)
-- reader: reads the page the talk window shows, with its speaker, once it has stood
-- reader: version GTOJAF
-- reader: build GTOJAF-00
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- A talk's page is put, as the game will show it (Shift-JIS, names already filled in), in a buffer at a fixed
-- place (PAGE), ended by a zero byte; whatever an earlier, longer page left after that zero stays. A tab and four
-- bytes inside it mark a pause in the typing (left out), a 0x02 and a byte a code of the window's (left out), and
-- 0x0A a new row. The speaker's name, when the page has one, is at SPEAKER (Shift-JIS, ended by a zero; empty
-- for the narration). The buffer keeps the last page after its window closes, so a page is said once, when its
-- text differs from the last said and has stood STAND frames. Found in snaps of the first talk in the classroom and
-- the black screen before it, a page or two apart.
--
-- A message of several pages may stand in the buffer whole, its pages split by 0x0C: it is said whole, a page a
-- row (which page is up isn't known). Just after a state is loaded, what the buffer holds is taken as said.
--
-- Not covered: the prologue's captions over the map (drawn from a timeline of their own), skits, choices, menus
-- and battles.

local SPEAKER, PAGE = 0x806A1460, 0x806A1478
local NAME_MOST, MOST = 24, 512
local STAND = 20

-- The build: the disc's id and version, which the console puts at the start of main memory.
if mem.read(0x80000000, 6) ~= "GTOJAF" or mem.u8(0x80000007) ~= 0x00 then
    error("this script is for another build of the game", 0)
end

--- Whether Shift-JIS byte `b` begins a character of two bytes.
local function lead(b)
    return (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
end

--- The Shift-JIS bytes up to the first zero, codes and pauses left out, rows kept.
local function clean(raw)
    local out, i = {}, 1
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0 then
            break
        elseif lead(b) and i < #raw then
            out[#out + 1] = raw:sub(i, i + 1)
            i = i + 2
        elseif b == 0x0A then
            out[#out + 1] = "\n"
            i = i + 1
        elseif b == 0x0C then
            out[#out + 1] = "\n" -- a new page of the same message
            i = i + 1
        elseif b == 0x09 then
            i = i + 5 -- a pause: the tab and four bytes
        elseif b == 0x02 then
            i = i + 2 -- a code and its byte
        elseif b >= 0x20 and b < 0x7F then
            out[#out + 1] = string.char(b)
            i = i + 1
        else
            i = i + 1
        end
    end
    return table.concat(out)
end

local said, waiting, stood, fresh = nil, nil, 0, false

reader.on_state_loaded(function()
    reader.forget()
    said, waiting, stood, fresh = nil, nil, 0, true
end)

reader.on_frame(function()
    local page = clean(mem.read(PAGE, MOST) or "")
    if not page:find("[\128-\255]") then
        waiting, stood = nil, 0
        return
    end
    local name = clean(mem.read(SPEAKER, NAME_MOST) or "")
    local key = name .. "\0" .. page
    if fresh then
        -- Just after a state is loaded the buffer may hold a page from well before (a menu's title): it is taken
        -- as said.
        said, fresh = key, false
        return
    end
    if key == said then
        waiting, stood = nil, 0
        return
    end
    if key ~= waiting then
        waiting, stood = key, 0
    end
    stood = stood + 1
    if stood >= STAND then
        said = key
        local shown = text.sjis(page):gsub("^%s+", ""):gsub("%s+$", "")
        reader.emit{ text = shown, speaker = name ~= "" and text.sjis(name) or nil, channel = "dialogue",
                     id = text.hash(key) }
    end
end)
