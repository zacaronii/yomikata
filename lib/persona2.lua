-- The message window of Persona 2 (Tsumi and Batsu share the engine, at other addresses and with other codes).
--
-- A scene's messages are loaded as one stretch of 16-bit codes, one message after another, each ended by the
-- code 0x1103. A code is the number of a glyph in the game's own 12x12 font, or a control; some controls have
-- argument words after them. The window's object holds its kind and the address the game is reading the
-- stretch at: the message on screen is the one that address stands in, and it rests on the message's end code
-- while the window waits.

local tbl = require("lib.tbl")

local persona2 = {}

local END = "\x03\x11"
local NEWLINE, CLEAR = "\x01\x11", "\x02\x11"
local KIND, READING = 0x04, 0x0C
local HIGH = 12 -- the font's height
local LONGEST = 36864 -- bytes read of a scene's text: more than the longest has

--- The bytes of the message the game is reading: the last one with anything in it that starts at or before
--- `at`, an offset into the scene's text. An offset outside the text is on its last message. `sizes` gives the
--- bytes of each control that has arguments.
local function message_at(text, at, sizes)
    local inside = at >= 0 and at <= #text
    local found
    local start, i = 1, 1
    while i + 1 <= #text do
        local code = text:sub(i, i + 1)
        if code == END then
            if i > start and (start - 1 <= at or not inside) then
                found = text:sub(start, i - 1)
            end
            start, i = i + 2, i + 2
            if inside and start - 1 > at then
                return found
            end
        else
            i = i + (sizes[code] or 2)
        end
    end
    if #text + 1 > start and (start - 1 <= at or not inside) then
        found = text:sub(start)
    end
    return found
end

--- The text of `message`, and, when the game lays out (game.layout), where each of its code points is drawn as
--- {column, row} (false for a line break or a space), or nil when it can't be told: a page cleared with more
--- drawn after it, or a control that draws what the text hasn't got (game.layout.shifts).
local function decode(message, game)
    local rows, row, cells, cleared, i = {}, {}, true, false, 1
    local column = 0
    while i + 1 <= #message do
        local code = message:sub(i, i + 1)
        local size = game.sizes[code]
        if game.layout and game.layout.shifts[code] then
            cells = nil
        end
        if size then
            i = i + size
        else
            if code == NEWLINE then
                rows[#rows + 1], row, column = row, {}, 0
            elseif code == CLEAR then
                rows[#rows + 1], row, column = row, {}, 0
                rows[#rows + 1], cleared = {}, true
            elseif not game.silent[code] then
                row[#row + 1] = { game.characters[code] or "\u{FFFD}", column }
                column = column + 1
                if cleared then
                    cells = nil -- a later page, drawn over the first
                end
            end
            i = i + 2
        end
    end
    rows[#rows + 1] = row
    while #rows > 0 and #rows[#rows] == 0 do
        rows[#rows] = nil
    end
    local lines, places = {}, {}
    for r, list in ipairs(rows) do
        local first, last = 1, #list
        while first <= last and list[first][1] == "\u{3000}" do
            first = first + 1
        end
        while last >= first and list[last][1] == "\u{3000}" do
            last = last - 1
        end
        local parts = {}
        if r > 1 then
            places[#places + 1] = false
        end
        for k = first, last do
            parts[#parts + 1] = list[k][1]
            for _ in utf8.codes(list[k][1]) do
                places[#places + 1] = list[k][1] ~= "\u{3000}" and { list[k][2], r - 1 }
            end
        end
        lines[#lines + 1] = table.concat(parts)
    end
    return table.concat(lines, "\n"), cells and places
end

--- Codes as the strings of their bytes: {0x1106, …} gives a set, {[0x1205] = 4, …} a map.
function persona2.codes(list)
    local out = {}
    for key, value in pairs(list) do
        if math.type(key) == "integer" and key > 0xFF then
            out[string.pack("<I2", key)] = value
        else
            out[string.pack("<I2", value)] = true
        end
    end
    return out
end

--- Reads the window each frame. `game` has: scene and window (addresses of the two words), kind (the message
--- window's), up (a function of the window object's address: whether a message is on screen), silent (controls
--- that draw nothing) and sizes (controls with arguments: their bytes in all), both from persona2.codes; and
--- layout, when the game's message is laid out: { step = a character's width, origin = where in the window's
--- object the first row's x and y are (half words), pitch = where the rows' step is (a half word), shifts =
--- controls (from persona2.codes) that draw something the text hasn't got, so that nothing is laid out after
--- them }.
function persona2.read(game)
    local source = reader.data("tbl")
    if not source then
        error(reader.game_id .. ".tbl is missing: the game's character table", 0)
    end
    game.characters = tbl.parse(source).chars

    local placed = false
    local function unplace()
        if placed then
            reader.layout("dialogue", nil)
            placed = false
        end
    end

    --- Lays out a message's code points ({column, row} each) from the window's first row.
    local function place(window, places)
        local corner = mem.read(window + game.layout.origin, 4)
        local pitch = mem.u16(window + game.layout.pitch)
        if not places or not corner or #corner < 4 or not pitch or pitch == 0 then
            unplace()
            return
        end
        local x0, y0 = string.unpack("<i2i2", corner)
        local step, glyphs, box = game.layout.step, {}, nil
        for k, place in ipairs(places) do
            if place then
                local x, y = x0 + step * place[1], y0 + pitch * place[2]
                glyphs[k] = { x, y, step, HIGH }
                box = box or { x, y, x + step, y + HIGH }
                box[1], box[2] = math.min(box[1], x), math.min(box[2], y)
                box[3], box[4] = math.max(box[3], x + step), math.max(box[4], y + HIGH)
            else
                glyphs[k] = false
            end
        end
        if not box then
            unplace()
            return
        end
        reader.layout("dialogue", { space = { 320, 240 }, glyphs = glyphs,
                                    box = { box[1], box[2], box[3] - box[1], box[4] - box[2] } })
        placed = true
    end

    reader.on_state_loaded(function()
        reader.forget()
        unplace()
    end)

    reader.on_frame(function()
        local window = mem.u32(game.window)
        local kind = window and mem.u16(window + KIND)
        if kind ~= game.kind or not game.up(window) then
            reader.forget("message")
            unplace()
            return
        end
        local scene, reading = mem.u32(game.scene), mem.u32(window + READING)
        if not scene or not reading then
            return
        end
        local message = message_at(mem.read(scene, LONGEST), reading - scene, game.sizes)
        if message and reader.changed("message", scene .. ":" .. message) then
            local shown, places = decode(message, game)
            if shown ~= "" then
                reader.emit{ text = shown, id = text.hash(message), window = "dialogue" }
                if game.layout then
                    place(window, places)
                end
            end
        end
    end)
end

return persona2
