-- reader: title My Merry May with be
-- reader: reads each sentence once it is typed out, with the speaker's name and the script's furigana
-- reader: version ULJM05603
-- reader: build ULJM05603
-- reader: no hooks
-- reader: no layout the text is drawn over the picture, and where isn't looked into

-- How the game keeps what it shows.
--
-- The story is the scenes' own Shift-JIS script (PSP_GAME/USRDIR/FILES/SCENE*.AFS), marked up as Steins;Gate's
-- is on the same engine: a sentence ends with %K (a wait for the button), %N breaks a row, %P turns the page,
-- %O and a number make a pause, a spoken sentence begins with the speaker's name in 【】, and furigana are
-- written {base}[reading]. The page on screen gathers in a buffer at a fixed place in user memory (PAGE), after
-- a run of 0xFF: each sentence is added whole, script marks and all, as it begins to be typed, and the buffer
-- is emptied when the page turns. Found by structure in snaps of the opening: the one place the page on screen
-- stood at a fixed address, growing by a sentence at each press.
--
-- A sentence is added before it is drawn (after a pause the next may be added while one is still typing), and
-- a spoken line types slowly. The line being typed has its length (LENGTH) and the characters typed so far
-- (TYPED) beside each other: they are equal once it is all drawn. So the sentences added are queued, and one is
-- said each time a line is typed out. What the buffer holds when the reader first looks is taken as said.
--
-- Around a press the counters meet twice: once before the next line has begun to type (left over from the last),
-- then when it is typed out. Counting the first would say each sentence one line early (seen in the full-screen
-- narration, sayings in pairs 18 to 24 frames apart after a press). So a meeting counts only once the counters have
-- stood mid-line, some typed and fewer than the length, for a couple of frames since the last one.
--
-- Not covered: choices, the menus, and the title's and chapters' cards.

local PAGE = 0x08A49B5C
local LENGTH, TYPED = 0x08A492EA, 0x08A492F2 -- the line being typed: its length, and how much is drawn
local MOST = 2048 -- bytes of a page, at most

if mem.u32(0x08804108) ~= 0x0E23BA8E or mem.u32(0x08880000) ~= 0x3C1208E1 then
    error("this script is for another build of the game", 0)
end

local said, last, queue, done, typing = nil, nil, {}, true, 0
local TYPING = 2 -- frames the counters must stand mid-line before a finish counts

reader.on_state_loaded(function()
    reader.forget()
    said, last, queue, done, typing = nil, nil, {}, true, 0
end)

--- One sentence of the script's markup as the player sees it: the speaker apart, furigana as ruby.
local function say(raw)
    if not raw then
        return
    end
    raw = raw:gsub("%%B%d*[SE]", ""):gsub("%%F[SE]", ""):gsub("%%N", "\n"):gsub("%%[A-Z]%d*", "")
    local sentence = text.sjis(raw)
    local speaker = nil
    local name, rest = sentence:match("^%s*【(.-)】(.*)$")
    if name then
        speaker, sentence = name, rest
    end
    local built, k = reader.builder(), 1
    while k <= #sentence do
        local b, e, base, reading = sentence:find("^{(.-)}%[(.-)%]", k)
        if b then
            built:add_ruby(base, reading)
            k = e + 1
        else
            local c = sentence:match("^[%z\1-\127\194-\244][\128-\191]*", k)
            built:add(c)
            k = k + #c
        end
    end
    local shown = built:text():gsub("^%s+", ""):gsub("%s+$", "")
    if shown:find("%S") then
        reader.emit{ text = shown, speaker = speaker, ruby = built:ruby(), channel = "dialogue",
                     id = text.hash((speaker or "") .. "\n" .. shown) }
    end
end

--- The sentences in a stretch of the script: each up to a %K, those with something to show.
local function sentences(raw)
    local out, from = {}, 1
    while from <= #raw do
        local k = raw:find("%K", from, true)
        local piece = raw:sub(from, k and k - 1 or #raw)
        if piece:gsub("%%[A-Z]%d*", ""):find("[^%s]") then
            out[#out + 1] = piece
        end
        from = k and k + 2 or #raw + 1
    end
    return out
end

reader.on_frame(function()
    local raw = mem.read(PAGE, MOST)
    local length, typed = mem.u16(LENGTH), mem.u16(TYPED)
    if not raw or not length or not typed then
        return
    end
    local stop = raw:find("\0", 1, true)
    raw = stop and raw:sub(1, stop - 1) or raw
    if raw ~= last then
        last = raw -- wait a frame: the copy may not be done
    elseif said == nil then
        said = raw -- what is there at the first look is taken as said
    elseif raw ~= said then
        local new = raw
        if #said > 0 and raw:sub(1, #said) == said then
            new = raw:sub(#said + 1)
        else
            queue = {} -- a new page: what was waiting from the last is gone
        end
        said = raw
        for _, piece in ipairs(sentences(new)) do
            queue[#queue + 1] = piece
        end
    end
    -- A line is typed out when the counters meet; but around a press they meet twice, the first time before the
    -- next line has begun to type. So a meeting counts only after the counters have stood mid-line (some typed,
    -- fewer than the length) for TYPING frames in a row since the last one.
    if length > 0 and typed > 0 and typed < length then
        typing = typing + 1
    end
    local now = length > 0 and typed >= length
    if now and not done and typing >= TYPING and #queue > 0 then
        say(table.remove(queue, 1))
        typing = 0
    end
    done = now
end)
