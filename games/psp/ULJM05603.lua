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
-- A sentence is added as it begins to be typed, and a spoken line types slowly. Two counters keep the page's
-- typing (LENGTH and TYPED): how much of the page is to be drawn, and how much is drawn. Both run over the whole
-- page, not a sentence: they count each character and each row break, the length jumps by a sentence's worth as
-- it is added and grows by one more when a press moves on from it, and both go back to nothing at a new page. So
-- the sentences added are queued, and they are said when the counters meet at a length not seen before that
-- isn't the last one grown by a press (seen in a watch of the counters and the buffer, frame by frame).
-- What the buffer holds when the reader first looks is taken as said.
--
-- Not covered: choices, the menus, and the title's and chapters' cards.

local PAGE = 0x08A49B5C
local LENGTH, TYPED = 0x08A492EA, 0x08A492F2 -- the line being typed: its length, and how much is drawn
local MOST = 2048 -- bytes of a page, at most

if mem.u32(0x08804108) ~= 0x0E23BA8E or mem.u32(0x08880000) ~= 0x3C1208E1 then
    error("this script is for another build of the game", 0)
end

local said, last, queue, met = nil, nil, {}, -2

reader.on_state_loaded(function()
    reader.forget()
    said, last, queue, met = nil, nil, {}, -2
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
    sentence = sentence:gsub("^%s+", "") -- before the build, so the ruby's places count from the first shown character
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
    local shown = built:text():gsub("%s+$", "")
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
    -- Only what ends in a wait is whole: a sentence with a pause inside it comes in two parts.
    local whole = raw:match("^(.*%%K)") or ""
    if raw ~= last then
        last = raw -- wait a frame: the copy may not be done
    elseif said == nil then
        said = whole -- what is there at the first look is taken as said
    elseif whole ~= said then
        local new = whole
        if #said > 0 and whole:sub(1, #said) == said then
            new = whole:sub(#said + 1)
        else
            queue, met = {}, -2 -- a new page: what was waiting is gone, and the counters start over
        end
        said = whole
        for _, piece in ipairs(sentences(new)) do
            queue[#queue + 1] = piece
        end
    end
    -- The page is typed up to here when the counters meet at a new length: not the one last met, nor that grown by
    -- the press that moved on from it. A meeting with nothing queued (row breaks alone, or the buffer a frame
    -- behind) is left to count once the sentence is there.
    if length > 0 and typed >= length and length ~= met and length ~= met + 1 and #queue > 0 then
        for _, piece in ipairs(queue) do
            say(piece)
        end
        queue, met = {}, length
    end
end)
