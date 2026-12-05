-- reader: title ときめきメモリアル4 (Tokimeki Memorial 4)
-- reader: reads the message window's page once it has typed out, with the speaker's name
-- reader: version NPJH50127
-- reader: build NPJH50127
-- reader: no hooks
-- reader: no layout the window's place on screen isn't looked into

-- How the game keeps what it shows.
--
-- The page being shown is copied whole, as it begins, to a buffer at a fixed place (PAGE): Shift-JIS up to a zero,
-- rows split by line feeds. The speaker's name stands at NAME (Shift-JIS, full-width spaces when no one speaks).
-- A record at TYPING counts the page's characters (+0x10) and how many have been typed (+0x14); the page is whole
-- on screen once the two are equal. The window shows the name, then the page between 「 and 」. Found in snaps of
-- the prologue's first pages, each typed and just after the press that began the next. The name is written with a
-- copy of its page just after it (NAMED); on short pages it came after the page was typed, so a page waits for its
-- copy there (up to LATEST frames) before it is said with the name.
--
-- Not covered: choices, the calendar and its menus, mails, and the name entry.

local PAGE, NAME, TYPING = 0x0915C3D8, 0x09FBF80C, 0x0919E244
local NAMED = NAME + 0x20 -- the page the name was written for, a copy beside it
local LATEST = 60 -- frames to wait for the name's page before saying without it
local LONGEST = 600
local STAND = 6 -- frames a typed page stands before it is said

if mem.u32(0x08804100) ~= 0x03200008 or mem.u32(0x08900000) ~= 0x8C430004 or mem.u32(0x08850270) ~= 0x27BDFE60 then
    error("this script is for another build of the game", 0)
end

local waiting, stood = nil, 0

reader.on_state_loaded(function()
    reader.forget()
    waiting, stood = nil, 0
end)

reader.on_frame(function()
    local total, typed = mem.u32(TYPING + 0x10), mem.u32(TYPING + 0x14)
    if not total or total == 0 or total > LONGEST or typed ~= total then
        waiting, stood = nil, 0
        return
    end
    local page = mem.cstr(PAGE, LONGEST) or ""
    if page == "" then
        return
    end
    if page ~= waiting then
        waiting, stood = page, 0
    end
    stood = stood + 1
    if stood < STAND or (stood < LATEST and mem.cstr(NAMED, LONGEST) ~= page) then
        return
    end
    local name = (mem.cstr(NAME, 32) or ""):gsub("\129\64", "") -- full-width spaces: no one speaks
    if reader.changed("page", page) then
        reader.emit{ text = text.sjis(name .. "\129\117" .. page .. "\129\118"), speaker = text.sjis(name),
                     id = text.hash(page) }
    end
end)
