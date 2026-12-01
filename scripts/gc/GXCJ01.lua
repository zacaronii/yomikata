-- reader: title カスタムロボ バトルレボリューション (Custom Robo: Battle Revolution)
-- reader: reads the scenario's message the talk is showing, by the scene's script
-- reader: version GXCJ01
-- reader: build GXCJ01-00
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- A scene of the scenario is a script (scenario/snr_*.bin) and a message file (scenario_jp/snr_*.bmg, a BMG:
-- INF1 with each message's place, DAT1 with the text), both loaded whole; words of the game's own (static) point
-- at them: BMG at the message file, SCRIPT at the script, and PC is where the script has got to. The talk is a
-- command of eight bytes, 0x003B, the speaker's number and the message's number (halfwords), then 0x0000; while
-- its window is up, PC stands just past it. Found in snaps of the scenario's first two pages: nothing else in
-- memory follows the page (the window keeps no copy of the text and no pointer to it).
--
-- A message is Shift-JIS, a row a line (0x0A), ended by a zero byte, with escapes left out: 0x1A, its length in
-- all, and its bytes (the furigana over a word among them). It is said once PC has stood STAND frames on it.
--
-- Not covered: who speaks (the speaker's number is the command's; its name isn't looked up), furigana, choices,
-- menus, battles, and talk outside the scenario's scripts.

local BMG, SCRIPT, PC = 0x80450ADC, 0x80450AE4, 0x80450F50
local TALK = 0x003B
local LOW, HIGH = 0x80000000, 0x81800000
local MOST = 0x400 -- the most bytes a message is read over
local STAND = 10

-- The build: the disc's id and version, which the console puts at the start of main memory.
if mem.read(0x80000000, 6) ~= "GXCJ01" or mem.u8(0x80000007) ~= 0x00 then
    error("this script is for another build of the game", 0)
end

local function inside(at)
    return at and at >= LOW and at < HIGH
end

--- Whether Shift-JIS byte `b` begins a character of two bytes.
local function lead(b)
    return (b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)
end

--- Message `n` of the BMG at `bmg` as Shift-JIS bytes, escapes left out; nil if it isn't there.
local function message(bmg, n)
    if mem.read(bmg, 8) ~= "MESGbmg1" or mem.read(bmg + 0x20, 4) ~= "INF1" then
        return nil
    end
    local count, size = mem.u16be(bmg + 0x28), mem.u16be(bmg + 0x2A)
    local inf_length = mem.u32be(bmg + 0x24)
    if not count or not size or not inf_length or n >= count or size < 4 then
        return nil
    end
    local dat = bmg + 0x20 + inf_length
    if mem.read(dat, 4) ~= "DAT1" then
        return nil
    end
    local offset = mem.u32be(bmg + 0x30 + n * size)
    local raw = offset and mem.read(dat + 8 + offset, MOST)
    if not raw then
        return nil
    end
    local out, i = {}, 1
    while i <= #raw do
        local c = raw:byte(i)
        if c == 0 then
            break
        elseif c == 0x1A then
            i = i + math.max(raw:byte(i + 1) or 2, 2)
        elseif lead(c) then
            out[#out + 1] = raw:sub(i, i + 1)
            i = i + 2
        else
            out[#out + 1] = string.char(c)
            i = i + 1
        end
    end
    return table.concat(out)
end

local last_said, waiting, stood = nil, nil, 0

reader.on_state_loaded(function()
    last_said, waiting, stood = nil, nil, 0
end)

reader.on_frame(function()
    local bmg, script, pc = mem.u32be(BMG), mem.u32be(SCRIPT), mem.u32be(PC)
    local key = nil
    if inside(bmg) and inside(script) and inside(pc) and pc - 8 >= script and mem.u16be(pc - 8) == TALK then
        key = string.format("%x:%x:%d", bmg, pc, mem.u16be(pc - 4) or 0)
    end
    if not key or key == last_said then
        waiting, stood = nil, 0
        return
    end
    if key ~= waiting then
        waiting, stood = key, 0
    end
    stood = stood + 1
    if stood >= STAND then
        last_said = key
        local bytes = message(bmg, mem.u16be(pc - 4))
        local said = bytes and text.sjis(bytes):gsub("^\n+", ""):gsub("\n+$", "")
        if said and said ~= "" then
            reader.emit({ text = said })
        end
    end
end)
