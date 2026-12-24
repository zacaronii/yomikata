-- reader: title ゼノサーガ エピソードIII ツァラトゥストラはかく語りき (Xenosaga Episode III: Also sprach Zarathustra)
-- reader: reads the talk windows of the scenes played in the engine, with the speaker's name, and the movies' captions
-- reader: version SLPS-25640 (disc 1; disc 2, SLPS-25641, runs the same program)
-- reader: build SLPS-25640-e0347841
-- reader: no hooks
-- reader: no layout where a window or a caption is drawn isn't looked into

-- How the game keeps what it shows.
--
-- What is written on screen is set out in one place, TEXT, as a row of objects: each a head of six bytes (a
-- byte, 0x07, then where it is across and down, 16 bits each, high byte first) and EUC-JP text ending with a
-- zero. The text starts with 0xFF 0xFF 0xFF and bytes for drawing, up to its first "$"; then "$…;" marks (a
-- setting: "$bg3;$prop1;…") and what is shown. A caption has further records after it, each the byte 0x01, a
-- byte of its own and text ending with a zero. Rows are broken by a new line (in a caption, then the row's 0x01 and
-- byte). While a page is typed, each
-- character comes in behind a mark 0x0F 0x44 0x01 and its strength, below 0x80 while it fades in: a page with no
-- such mark left is whole. A colour (0x0C and three bytes) dims a window while another speaks.
--
-- In a scene in the engine, a talk window is two objects: the speaker's name, then the page. The byte OPEN is 4
-- while a window is up and 8 while none is; the objects are left as they were when a window closes. A movie's
-- caption is one object whose first record is a setting with "$bg": its last record is the caption, and one with
-- no text (0x01 0xFF 0x00) clears it. Found in snaps of the opening's movie and of the first scene in the engine,
-- every 2 frames while a page was typed and every 30 frames otherwise, against their pictures.
--
-- When a second window opens while one is up, the objects are the second window's; what the first says then
-- isn't among them and isn't said (where it is kept wasn't found).
--
-- Not covered: talk in the field, menus, fights. Not checked on disc 2.

local TEXT = 0x007E66B4 -- the objects
local MOST = 0x400 -- bytes looked at
local OPEN = 0x004C6576 -- 4 while a talk window is up
local STILL = 2 -- frames a page stands before it is said

-- The build: two words of the game's code.
if mem.u32(0x00140000) ~= 0x5622000A or mem.u32(0x00200000) ~= 0x0C080854 then
    error("this script is for another build of the game", 0)
end

--- What one record's bytes show: its text (rows broken, marks and a ruby's reading left out), whether it is still
--- being typed, and whether it had a setting with "$bg"; nil if the bytes aren't a record's.
local function shown_of(raw)
    local out, i, typing, bg, in_ruby = {}, 1, false, false, false
    if raw:sub(1, 3) == "\255\255\255" then -- bytes for drawing, up to the first mark
        i = raw:find("$", 4, true) or (#raw + 1)
    end
    while i <= #raw do
        local b = raw:byte(i)
        if b == 0x24 then -- "$": a mark, to its ";"
            local e = raw:find(";", i, true)
            if not e then
                return nil
            end
            local mark = raw:sub(i + 1, e - 1)
            if mark:sub(1, 2) == "bg" then
                bg = true
            elseif mark == "rubys" then
                in_ruby = true
            elseif mark == "rubye" then
                in_ruby = false
            end
            i = e + 1
        elseif b == 0x0C then -- a colour: three bytes (a window is dimmed while another speaks)
            if #raw < i + 3 then
                return nil
            end
            i = i + 4
        elseif b == 0x0F then -- a character's strength
            local s = raw:byte(i + 3)
            if not s then
                return nil
            end
            if s < 0x80 then
                typing = true
            end
            i = i + 4
        elseif (b >= 0xA1 and b <= 0xFE) or b == 0x8E then
            local t = raw:byte(i + 1)
            if not t or t < 0xA1 or t > 0xFE then
                return nil
            end
            if not in_ruby then
                out[#out + 1] = raw:sub(i, i + 1)
            end
            i = i + 2
        elseif b == 0x0A then -- a new row; in a caption, the row's 0x01 and byte follow
            out[#out + 1] = "\n"
            i = raw:byte(i + 1) == 0x01 and i + 3 or i + 1
        elseif b >= 0x20 and b < 0x7F then
            if not in_ruby then
                out[#out + 1] = string.char(b)
            end
            i = i + 1
        else
            return nil
        end
    end
    return table.concat(out), typing, bg
end

--- The objects set out now: a list of objects, each a list of records { bytes, text, typing, bg }: the object's
--- own text first, then a caption's further records. A record's bytes, for telling one from the next, are its
--- object's head and its text: a window dimmed or lit again is the same.
local function objects()
    local raw = mem.read(TEXT, MOST)
    if not raw then
        return {}
    end
    local list, i = {}, 1
    while #list < 8 and i + 6 <= #raw and raw:byte(i + 1) == 0x07 do
        local records, at = {}, i + 6 -- the head: a byte, 0x07, where across and down (16 bits each)
        repeat
            local e = raw:find("\0", at, true)
            if not e then
                return list
            end
            local t, typing, bg = shown_of(raw:sub(at, e - 1))
            if t == nil then
                return list
            end
            records[#records + 1] = { bytes = raw:sub(i, i + 5) .. t, text = t, typing = typing, bg = bg }
            i, at = e + 1, e + 3 -- a further record: 0x01, a byte, its text
        until raw:byte(i) ~= 0x01 or raw:byte(i + 1) == 0x07
        list[#list + 1] = records
    end
    return list
end

--- What is up now: its bytes (for telling one from the next), its text and its speaker; nil if nothing whole is up.
local function current()
    local list = objects()
    local first = list[1]
    if not first or not first[1] then
        return nil
    end
    if mem.u8(OPEN) == 4 then -- a talk window: the name, then the page
        local name, page = first[#first], list[2] and list[2][#list[2]]
        if not page or page.typing or page.text == "" then
            return nil
        end
        return name.bytes .. page.bytes, page.text, name.text
    end
    if first[1].bg then -- a movie's caption
        local last = first[#first]
        if #first < 2 or last.typing or last.text == "" or last.text:find("^%s*$") then
            return nil
        end
        return last.bytes, last.text, nil
    end
    return nil
end

local last, stood, said = nil, 0, nil

reader.on_state_loaded(function()
    reader.forget()
    last, stood, said = nil, 0, nil
end)

reader.on_frame(function()
    local bytes, line, speaker = current()
    if not bytes then
        last, stood, said = nil, 0, nil
        return
    end
    stood = bytes == last and stood + 1 or 0
    last = bytes
    if stood ~= STILL or bytes == said then
        return
    end
    said = bytes
    local shown = text.eucjp(line):gsub("^%s+", ""):gsub("%s+$", "")
    if shown ~= "" then
        local who = speaker and text.eucjp(speaker):gsub("^%s+", ""):gsub("%s+$", "") or nil
        reader.emit{ text = shown, speaker = who ~= "" and who or nil, channel = "dialogue", id = text.hash(bytes) }
    end
end)
