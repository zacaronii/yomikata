-- reader: title どうぶつの森 (Doubutsu no Mori)
-- reader: reads a speech bubble's page once the game has typed it out and waits for the button, who speaks, and a choice's answers
-- reader: version NUS-NAFJ
-- reader: build NUS-NAFJ-00
-- reader: no hooks
-- reader: no layout the bubble's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The message is put whole at MESSAGE: whether one is there (1), its number, its length in bytes, and from TEXT on
-- its bytes. The bubble keeps where in those bytes the page it shows begins (START) and how far it has typed (AT);
-- both stay for as long as the page does. (An earlier version of this script followed two words of the program's
-- stack, which the game uses for other things too: on one snap in ten they held something else.)
--
-- A character is a byte: the table beside this script says which. Other bytes:
--   0xCD      a new row
--   0x7F n …  a command, of as many bytes as the game's own table of them at 0x80106BF4 says (LENGTH). 0x7F 0x04
--             waits for the button, 0x7F 0x02 begins a new page, 0x7F 0x55 puts the keyboard up, 0x7F 0x00 ends the
--             message. 0x7F 0x16, 0x17 and 0x18 name a choice's two, three or four answers, and 0x7F 0x0D, after the
--             button, puts them up. A name or a date is a command as well (0x7F 0x1A the player's, 0x7F 0x2F the
--             village's, 0x7F 0x1D to 0x22 the date and time): the game writes it into the message in the command's
--             place as it gets there, so a page typed out has it as characters.
-- So a page is the bytes from START to the last wait the bubble has passed, or to the message's end. A page may have
-- more than one wait: it is said at each, with what came before it.
--
-- Who speaks is kept apart, six characters at NAME, while the bubble has a speaker (SPEAKER points at them).
--
-- Not covered: the answer the cursor is on, the name and letter screens, and characters the table hasn't got
-- (U+FFFD). What the bubble keeps stays after it closes, so a state loaded then says the last page again.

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
local MESSAGE, TEXT = 0x80141FF0, 0x80142000 -- words: 1 with a message there, its number, its length; then its bytes
local START, AT = 0x801426AC, 0x801426B0 -- words: places in the message's bytes
local ANSWERS, LENGTHS = 0x801425F4, 0x8014261C -- ten bytes an answer; a word each, how many of them it has
local SPEAKER, NAME = 0x80142430, 0x80142F68
local ANSWER, NAME_BYTES = 10, 6

local ROW, COMMAND = 0xCD, 0x7F
local FINISH, WAIT, OPEN, KEYBOARD = 0x00, 0x04, 0x0D, 0x55
local CHOICES = { [0x16] = 2, [0x17] = 3, [0x18] = 4 } -- a command that names a choice's answers: how many
-- A command's bytes in all, those that aren't 2 (the game's own table, read off its memory).
local LENGTH = { [0x03] = 3, [0x05] = 5, [0x08] = 5, [0x09] = 5, [0x0A] = 5, [0x0B] = 5, [0x0C] = 5, [0x0E] = 4,
    [0x0F] = 4, [0x10] = 4, [0x11] = 4, [0x12] = 4, [0x13] = 6, [0x14] = 8, [0x15] = 10, [0x16] = 6, [0x17] = 8,
    [0x18] = 10, [0x50] = 6, [0x51] = 3, [0x52] = 3, [0x53] = 3, [0x54] = 3, [0x56] = 4, [0x57] = 4, [0x58] = 3,
    [0x59] = 3, [0x5A] = 3 }
local MOST = 0x400 -- the most bytes a message can have: the bubble's own words begin soon after

-- The build: three calls in the game's main code, far apart, each as the cartridge has it. (Pointers were looked at
-- before, and they change while the game runs.)
if mem.u32be(0x80060004) ~= 0x0C017F52 or mem.u32be(0x800A80C0) ~= 0x0C029F68
    or mem.u32be(0x800ED020) ~= 0x0C03BF30 then
    error("this script is for another build of the game", 0)
end

local tbl = require("lib.tbl")
local source = reader.data("tbl")
if not source then
    error("NUS-NAFJ.tbl is missing: the game's table of characters", 0)
end
local characters = tbl.parse(source).chars

--- Bytes as rows of text, without the blanks a row ends with and the empty rows around them.
local function decode(bytes)
    local rows, row, i = {}, {}, 1
    while i <= #bytes + 1 do
        local c = bytes:byte(i)
        if c == COMMAND then
            i = i + (LENGTH[bytes:byte(i + 1)] or 2)
        elseif c == ROW or not c then
            local r = table.concat(row)
            while r:sub(-3) == "\u{3000}" do
                r = r:sub(1, -4)
            end
            rows[#rows + 1] = r
            row, i = {}, i + 1
        else
            row[#row + 1] = characters[string.char(c)] or "\u{FFFD}"
            i = i + 1
        end
    end
    while rows[#rows] == "" do
        rows[#rows] = nil
    end
    while rows[1] == "" do
        table.remove(rows, 1)
    end
    return table.concat(rows, "\n")
end

--- How far into a page's typed bytes it has been whole (the last wait, or all of it at the message's end; nil before
--- either), and how many answers are up.
local function whole(bytes, finished)
    local ends, named, up, i = finished and #bytes or nil, nil, nil, 1
    while i < #bytes do
        if bytes:byte(i) == COMMAND then
            local command = bytes:byte(i + 1)
            if command == WAIT or command == KEYBOARD then
                ends = math.max(i - 1, finished and #bytes or 0)
            elseif CHOICES[command] then
                named = CHOICES[command]
            elseif command == OPEN then
                up = named
            end
            i = i + (LENGTH[command] or 2)
        else
            i = i + 1
        end
    end
    return ends, up
end

local function answers(count)
    local rows = {}
    for k = 0, count - 1 do
        local length = mem.u32be(LENGTHS + 4 * k)
        local bytes = length and length <= ANSWER and mem.read(ANSWERS + ANSWER * k, length)
        if not bytes or #bytes < length then
            return nil
        end
        rows[#rows + 1] = decode(bytes)
    end
    return table.concat(rows, "\n")
end

local function speaker()
    local who, name = mem.u32be(SPEAKER), mem.read(NAME, NAME_BYTES)
    if not who or who == 0 or not name or #name < NAME_BYTES then
        return nil
    end
    name = decode(name)
    return name ~= "" and name or nil
end

local page, typed, said, asked -- the page (its message's number and where it begins), how far it had typed, what was said of it

reader.on_state_loaded(function()
    reader.forget()
    page = nil
end)

reader.on_frame(function()
    local number, length = mem.u32be(MESSAGE + 4), mem.u32be(MESSAGE + 8)
    local start, at = mem.u32be(START), mem.u32be(AT)
    if mem.u32be(MESSAGE) ~= 1 or not (number and length and start and at) or length > MOST or at > length
        or start > at then
        return
    end
    local now = string.format("%X %X", number, start)
    if now ~= page or at < typed then -- another page, or the same one typed again
        page, said, asked = now, nil, nil
    end
    typed = at
    if at == start then
        return
    end
    local bytes = mem.read(TEXT + start, at - start)
    if not bytes or #bytes < at - start then
        return
    end
    local ends, up = whole(bytes, mem.read(TEXT + at, 2) == string.char(COMMAND, FINISH))
    if not ends then
        return -- typing
    end
    local shown = decode(bytes:sub(1, ends))
    if shown ~= said then
        said = shown
        if shown:find("%S") then
            reader.emit{ text = shown, speaker = speaker(), channel = "dialogue", id = text.hash(now .. shown) }
        end
    end
    if up and not asked then
        local given = answers(up)
        if given and given:find("%S") then
            asked = true
            reader.emit{ text = given, channel = "choice", id = text.hash(now .. given) }
        end
    end
end)
