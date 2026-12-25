-- reader: title Dunamis 15
-- reader: reads each line as the text window is given it, with the speaker's name
-- reader: version ULJM06119
-- reader: build ULJM06119
-- reader: no hooks
-- reader: no layout where the window is drawn isn't looked into

-- How the game keeps what it shows.
--
-- The game runs its story in Squirrel. A line is a Squirrel string (STRING_VT): its length in bytes at +0x14 and
-- its UTF-8 text from +0x1C. The text window is an instance of a widget class (WIDGET_VT, a class 145 objects
-- share), and the line it shows is one of its members: the member's type tag at +0x8C (a string's is STRING_TAG)
-- and the string at +0x90. Its other members are whole numbers (each tagged INT_TAG): the line window's width
-- and height at +0x80 and +0x88 are 460 and 80, the name window's (the same class, its string the speaker)
-- 115 and 26. Where the instances are differs from boot to boot, as the heap fills differently: no pointer
-- from static memory leads to them the same way twice. So the window is found by a search for the class's word
-- in user memory with its width and height, kept while it still holds them, and searched for again when not.
-- Found in four boots of the opening with different timings: the window at a different place in each, and
-- one window only with that width and height in each.
--
-- A new line is a new string in the window's member, or new text in a string made where the last one was
-- freed: it is said once it has stood for STILL frames, whole from the first (the window types out what the
-- string already holds). Furigana come as [reading] before their base and colours as %<n>#rrggbbaa; both are
-- taken out, as are \k, \x, %C and %B.
--
-- Not covered: choices, the menus, and the title's and chapters' cards.

local WIDGET_VT, STRING_VT = 0x0897CFA8, 0x0897DC08
local STRING_TAG, INT_TAG = 0x08000010, 0x05000002
local LINE, NAME = { 460, 80 }, { 115, 26 }
local LOW, HIGH, BLOCK = 0x08A00000, 0x09800000, 0x40000 -- where the heap's widgets are searched for
local AGAIN = 60 -- frames between searches while no window is found
local STILL = 2
local MOST = 4096 -- bytes of a line, at most

if mem.u32(0x08804000) ~= 0x27BDFFE0 or mem.u32(0x08804100) ~= 0x24590000 then
    error("this script is for another build of the game", 0)
end

local function sized(o, size)
    return mem.u32(o) == WIDGET_VT and mem.u32(o + 0x7C) == INT_TAG and mem.u32(o + 0x80) == size[1]
        and mem.u32(o + 0x84) == INT_TAG and mem.u32(o + 0x88) == size[2]
end

--- The first widget of this size in the heap, or nil.
local function find(size)
    local word = string.pack("<I4", WIDGET_VT)
    for base = LOW, HIGH - 1, BLOCK do
        local s = mem.read(base, BLOCK)
        local i = 1
        while s do
            local j = string.find(s, word, i, true)
            if not j then
                break
            end
            if (j - 1) % 4 == 0 and sized(base + j - 1, size) then
                return base + j - 1
            end
            i = j + 1
        end
    end
    return nil
end

--- The string a widget holds, as its address and its raw bytes, or nil.
local function held(o)
    if not o or mem.u32(o + 0x8C) ~= STRING_TAG then
        return nil
    end
    local p = mem.u32(o + 0x90)
    if not p or p < 0x08800000 or p >= 0x0A000000 or mem.u32(p) ~= STRING_VT then
        return nil
    end
    local len = mem.u32(p + 0x14) or 0
    if len == 0 or len > MOST then
        return nil
    end
    return p, mem.read(p + 0x1C, len)
end

local function clean(raw)
    raw = raw:gsub("%[[^%]]*%]", ""):gsub("%%%d+#%x*;", ""):gsub("\\[kx]", ""):gsub("%%[CB]", "")
    return (raw:gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local line, name, wait, seen, standing, said

local function start()
    line, name, wait, seen, standing, said = nil, nil, 0, nil, 0, nil
end
start()

reader.on_state_loaded(function()
    reader.forget()
    start()
end)

reader.on_frame(function()
    if not (line and sized(line, LINE)) then
        line = nil
        if wait > 0 then
            wait = wait - 1
            return
        end
        line, name = find(LINE), find(NAME)
        if not line then
            wait = AGAIN
            return
        end
    end
    local p, raw = held(line)
    -- A line is its string and what it holds: a new string can be made where the last one was freed.
    local key = p and string.format("%08X", p) .. raw or nil
    if key ~= seen then
        seen, standing = key, 0
        return
    end
    standing = standing + 1
    if not key or key == said or standing < STILL then
        return
    end
    said = key
    local shown = clean(raw)
    if not shown:find("%S") then
        return
    end
    if not (name and sized(name, NAME)) then
        name = find(NAME) -- looked for again at each line said: the name window can be made after the line window
    end
    local _, who = held(name)
    who = who and clean(who) or nil
    reader.emit{ text = shown, speaker = who, channel = "dialogue", id = text.hash((who or "") .. "\n" .. shown) }
end)
