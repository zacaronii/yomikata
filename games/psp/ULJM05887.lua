-- reader: title STEINS;GATE (Steins;Gate)
-- reader: reads the message window's page as it begins, with the speaker's name and the script's furigana
-- reader: version ULJM05887
-- reader: build 9daa9b5253adbcb3fce7bcd738c22a4384f97e64
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The page being shown is copied, as it begins, into a buffer at a fixed place in user memory (PAGE): the
-- script's own Shift-JIS line, up to the mark "%K%P" that waits for the button (what follows is left from pages
-- before). It may begin with a header (two bytes and a run of 0xFF, or only 0xFF), left out; a spoken line's text
-- begins with the speaker's name in 【】. Furigana are written {base}[reading]; marks such as %B1S…%B1E (a
-- word set apart) are left out. The word before the buffer (COUNT) counts the scene's pages: it moves on as a
-- page begins and is 0 while none is up, and once a page is done the game clears its first byte. So a page is
-- said when COUNT moves on to a number other than 0. A line may be kept in pieces: one that ends in a plain zero,
-- with no mark, goes on in the same window as the next page of the count, so each piece is said as it begins, the
-- speaker's name carried over to the rest. A long dash is drawn in parts by ├, ─ and ┤.
-- Found by structure in snaps of the first scene: the one place the page on screen stood at a fixed address, its
-- count rising with each page.
--
-- Not covered: the prologue's lines before the first scene (not in memory as text), choices, the phone's mails
-- and the menus.

local PAGE, COUNT = 0x08C9747C, 0x08C9747A
local MOST = 512 -- bytes of a page, at most

if mem.u32(0x08804100) ~= 0x8FB10004 or mem.u32(0x08900000) ~= 0xAFB20108 then
    error("this script is for another build of the game", 0)
end

local said = nil
local carried = nil -- the speaker of a piece that the next page goes on from

reader.on_state_loaded(function()
    reader.forget()
    said, carried = nil, nil
end)

reader.on_frame(function()
    local count = mem.u16(COUNT)
    if count == 0 then
        carried = nil
    end
    if not count or count == 0 or count == said then
        return
    end
    local raw = mem.read(PAGE, MOST)
    if not raw or #raw < 4 then
        return
    end
    local i = 1
    if raw:byte(3) == 0xFF then
        i = 3 -- two bytes before the run of 0xFF
    end
    while i <= #raw and raw:byte(i) == 0xFF do
        i = i + 1
    end
    raw = raw:sub(i)
    local stop = raw:find("%K%P", 1, true)
    local zero = raw:find("\0", 1, true)
    local goes_on = zero and (not stop or zero < stop)
    if goes_on then
        stop = zero -- what follows is left from pages before
    end
    if not stop or stop == 1 then
        return
    end
    said = count
    raw = raw:sub(1, stop - 1):gsub("%%B%d+[SE]", "")
    local page = text.sjis(raw):gsub("├", "―"):gsub("─", "―"):gsub("┤", "―")
    local speaker = carried
    local name, rest = page:match("^【(.-)】(.*)$")
    if name then
        speaker, page = name, rest
    end
    carried = goes_on and speaker or nil
    local built, k = reader.builder(), 1
    while k <= #page do
        local b, e, base, reading = page:find("^{(.-)}%[(.-)%]", k)
        if b then
            built:add_ruby(base, reading)
            k = e + 1
        else
            local c = page:match("^[%z\1-\127\194-\244][\128-\191]*", k)
            built:add(c)
            k = k + #c
        end
    end
    local shown = built:text()
    if shown:find("%S") then
        reader.emit{ text = shown, speaker = speaker, ruby = built:ruby(), channel = "dialogue",
                     id = text.hash((speaker or "") .. "\n" .. shown) }
    end
end)
