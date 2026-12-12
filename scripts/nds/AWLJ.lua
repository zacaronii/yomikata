-- reader: title すばらしきこのせかい (Subarashiki Kono Sekai: It's a Wonderful World)
-- reader: reads each speech bubble's text, from the scene's text as the game unpacks it
-- reader: version AWLJ
-- reader: build 787c9bf2
-- reader: no hooks
-- reader: no layout where the bubbles are drawn isn't looked into

-- How the game keeps what it shows.
--
-- The game's text (Apl_Fuk/mestxt.bin) is in 16-bit codes of its own: 95 to 177 the hiragana and 178 to 263 the
-- katakana in the order of JIS X 0208 (from ぁ and ァ), the signs and kanji after them in an order of the game's own
-- (the table beside this script); 0xFFFF ends a bubble, 0xFFFE breaks its row, and other codes from 0xFF00 are marks
-- with nothing to show. A scene's text, every bubble of it in turn, is unpacked into a buffer (its place in a word at
-- BUFFER, the text 0x20 on) as a bubble begins, and is overwritten some 24 frames later; COUNTER steps as each bubble
-- comes, one behind its place in the scene's text. Found in snaps of the first talk at the crossing: three a bubble
-- apart, and one every 6 frames after a press.
--
-- So the bubbles are kept each time the buffer holds them, and the bubble COUNTER names is said once the buffer has
-- held the scene's text since it stepped and STAND frames have gone by (the bubble's text drawn).
--
-- Not covered: menus, the phone's mails, battles' texts, and kanji the table doesn't have yet (U+FFFD).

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
__module["lib.tbl"] = function()
-- A character table in the Thingy form the catalog keeps (docs/format.md): "0100=学" for a code and its
-- character, the code as hex in the order its bytes lie in memory; "/FFFF" for a code that ends a text and
-- "*FFFE" for one that breaks a line; "#" or ";" for a comment.

local tbl = {}

local function bytes(hex)
    return (hex:gsub("%x%x", function(pair)
        return string.char(tonumber(pair, 16))
    end))
end

--- Reads a table's text (the file a script asks reader.data for). Gives { chars = code -> character,
--- ends = code -> true, newlines = code -> true }, each code a string of its bytes.
function tbl.parse(source)
    local out = { chars = {}, ends = {}, newlines = {} }
    for line in source:gmatch("[^\r\n]+") do
        local first = line:sub(1, 1)
        if first == "/" or first == "*" then
            local code = line:match("^.(%x+)")
            if code and #code % 2 == 0 then
                out[first == "/" and "ends" or "newlines"][bytes(code)] = true
            end
        elseif first ~= "#" and first ~= ";" then
            local code, character = line:match("^(%x+)=(.*)$")
            if code and #code % 2 == 0 and character ~= "" then
                out.chars[bytes(code)] = character
            end
        end
    end
    return out
end

--- Text from `bytes`, `unit` bytes a code, with a parsed table: a code the table ends a text with is a blank
--- line, one it breaks a line with a line break, and one it hasn't got is U+FFFD.
function tbl.decode(bytes, parsed, unit)
    local out = {}
    for i = 1, #bytes - unit + 1, unit do
        local code = bytes:sub(i, i + unit - 1)
        if parsed.ends[code] then
            out[#out + 1] = "\n\n"
        elseif parsed.newlines[code] then
            out[#out + 1] = "\n"
        else
            out[#out + 1] = parsed.chars[code] or "\u{FFFD}"
        end
    end
    return table.concat(out)
end

--- A line without the wide spaces at its end, as a game pads a window's rows.
function tbl.trim_end(line)
    while line:sub(-3) == "\u{3000}" do
        line = line:sub(1, -4)
    end
    return line
end

--- A line without the wide spaces at its start and its end, as a game pads a window's rows.
function tbl.trim_wide(line)
    local space = "\u{3000}"
    local first, last = 1, #line
    while line:sub(first, first + 2) == space do
        first = first + 3
    end
    while last - 2 >= first and line:sub(last - 2, last) == space do
        last = last - 3
    end
    return line:sub(first, last)
end

return tbl
end
local BUFFER, COUNTER = 0x022E29C0, 0x0206D1DA
local LOW, HIGH = 0x02000000, 0x02400000
local MOST = 0x1000 -- bytes of a scene's text read at most
local STAND = 40

if mem.read(0x023FFE0C, 4) ~= "AWLJ" then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("AWLJ.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

local HIRAGANA = "ぁあぃいぅうぇえぉおかがきぎくぐけげこごさざしじすずせぜそぞただちぢっつづてでとどなにぬねのはばぱひびぴふぶぷへべぺほぼぽ"
    .. "まみむめもゃやゅゆょよらりるれろゎわゐゑをん"

--- A code's character: kana by rule, the rest by the table.
local function character(code)
    if code >= 95 and code <= 263 then
        local at = code < 178 and code - 95 or code - 178
        local from = utf8.offset(HIRAGANA, at + 1)
        local to = from and utf8.offset(HIRAGANA, at + 2)
        if code >= 178 and code - 178 >= 83 then
            return ({ [83] = "ヴ", [84] = "ヵ", [85] = "ヶ" })[code - 178]
        end
        local ch = HIRAGANA:sub(from, (to or #HIRAGANA + 1) - 1)
        return code < 178 and ch or utf8.char(utf8.codepoint(ch) + 0x60)
    end
    return characters[string.char(code >> 8, code & 0xFF)] or "\u{FFFD}"
end

--- The scene's text in the buffer, as its bubbles' codes, or nil if the buffer doesn't hold one now.
local function scene()
    local at = mem.u32(BUFFER)
    if not at or at < LOW or at >= HIGH then
        return nil
    end
    local raw = mem.read(at + 0x20, MOST)
    if not raw or #raw < 4 then
        return nil
    end
    local bubbles, now, ends = {}, {}, 0
    for i = 1, #raw - 1, 2 do
        local code = raw:byte(i) | (raw:byte(i + 1) << 8)
        if code == 0 then
            break
        elseif code == 0xFFFF then
            bubbles[#bubbles + 1] = now
            now, ends = {}, ends + 1
        elseif code < 0xFF00 and code > 2400 then
            return nil -- not text: the buffer has been written over
        else
            now[#now + 1] = code
        end
    end
    if ends < 2 then
        return nil
    end
    return bubbles, raw
end

local function decode(codes)
    local out = {}
    for _, code in ipairs(codes) do
        if code == 0xFFFE then
            out[#out + 1] = "\n"
        elseif code < 0xFF00 then
            out[#out + 1] = character(code)
        end
    end
    return (table.concat(out):gsub("^%s+", ""):gsub("%s+$", ""))
end

local kept, key, step, seen, since, said = nil, nil, nil, false, 0, {}

reader.on_state_loaded(function()
    reader.forget()
    kept, key, step, seen, since, said = nil, nil, nil, false, 0, {}
end)

reader.on_frame(function()
    local bubbles, raw = scene()
    if bubbles then
        local k = text.hash(raw:sub(1, 64))
        if k ~= key then
            kept, key = bubbles, k
        end
        seen = true
    end
    local now = mem.u16(COUNTER)
    if now ~= step then
        step, seen, since = now, bubbles ~= nil, 0
        return
    end
    since = since + 1
    if not kept or not seen or since < STAND or not now then
        return
    end
    local which = now + 2 -- one behind its place, and Lua counts from 1
    local id = key .. ":" .. which
    if said[id] or not kept[which] then
        return
    end
    said[id] = true
    local page = decode(kept[which])
    if page:find("%S") then
        reader.emit{ text = page, channel = "dialogue", id = text.hash(id) }
    end
end)
