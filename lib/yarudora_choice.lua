-- A choice in the Yarudora series (PlayStation, Vol. 1-4), known by the routine that runs while a menu is up.
--
-- The game runs each menu in one routine, called from a dozen places (a scene's choices and the prompts to save or
-- to rename the hero from one of them; the others weren't seen in use), and stays in it until it is answered. So
-- while a menu is up, the way back from that call is on the game's stack: a word whose call, two instructions
-- before it, is a call to the routine. A scene's choice has it at 0x801FFD74, the prompts elsewhere, so the stack is
-- looked through. Of 2,700 snaps of the four games it was there in 145, all with a menu up or just coming up, and in
-- none of the others, which show no menu that waits (taken just after an answer, some of them).
--
-- A choice is said when the call comes onto the stack, and again only once it has left it: a menu shown again after
-- an answer is another call. With a savestate loaded while a menu is up, the menu is said.
--
-- The stack is read below its present end too, where the word could outlive the call, and a menu shown again soon
-- would then be missed. It doesn't: played frame by frame in Vol. 3, the word was there on every frame from the one
-- its first menu was said on to the one of the answering press, and gone on the next. It comes while the menu's bars
-- are still empty, 3 or 4 frames before the answers can be read.
--
-- The answers: 8 bytes after the way back, the stack holds where the menu is kept: at +6 the most answers it can have,
-- at +8 the most bytes of one, and from +0x55 a record for each answer, in the order on screen: a byte 1, two bytes
-- (one says which answer of the scene's list it is: they are shuffled), the string and a zero byte. A record that
-- doesn't begin with 1 ends them. They are there before the call is (in Vol. 2 at least 12 frames before). Read so,
-- the answers were those in the picture for every menu looked at in the four games, the prompts among them.
-- Vol. 4's were once thought to be the last menu's still as a choice came up: answers that are the last ones said are
-- waited on for WAIT frames, and said then if no others have come, or as soon as the menu is answered.
--
-- Before this the choice was known by the game's mode, kept in 64 records: said when the count of them holding the
-- choice went up. Over a film that moves, the film's mode goes on being written among them: in Vol. 3's first menu
-- the count went 6, 7, 8, 9, 6, 7 ... until it was answered, and the choice was said every four frames.

local M = {}

local STACK, STACK_END = 0x801FFB00, 0x801FFF80 -- where the game's main stack was seen to reach while a menu is up
local CODE, CODE_END = 0x80010000, 0x80080000 -- the game's program
local WORDS = (STACK_END - STACK) // 4
local RAM, RAM_END = 0x80010000, 0x80200000
local ANSWERS = 0x55 -- from the start of a menu to its first answer
local WAIT = 30 -- frames to wait for other answers than the last ones said

--- `s` without the spaces (full-width or not) at its ends.
local function trim(s)
    local again = true
    while again do
        again = false
        for _, blank in ipairs({ "\u{3000}", " " }) do
            if s:sub(1, #blank) == blank then
                s, again = s:sub(#blank + 1), true
            end
            if #s >= #blank and s:sub(-#blank) == blank then
                s, again = s:sub(1, -#blank - 1), true
            end
        end
    end
    return s
end

--- The answers of the menu kept at `menu` as rows, each read by `read`, or nil when there are none.
local function answers(menu, read)
    if not menu or menu < RAM or menu >= RAM_END - 0x200 then
        return nil
    end
    local most, longest = mem.u16(menu + 6), mem.u32(menu + 8)
    if not most or not longest or most < 1 or most > 16 or longest < 1 or longest > 100 then
        return nil
    end
    local rows = {}
    for i = 0, most - 1 do
        local at = menu + ANSWERS + i * (longest + 5)
        if mem.u8(at) ~= 1 then
            break
        end
        local row = trim(read(mem.cstr(at + 3, longest + 2) or ""))
        if row ~= "" then
            rows[#rows + 1] = row
        end
    end
    if #rows == 0 then
        return nil
    end
    return table.concat(rows, "\n")
end

-- A watch for calls to the menu routine at `routine`, whose answers `read` turns from bytes to text. `watch.frame()`
-- gives, on the frame a choice is to be said, what to say: its answers, a row each, or "[choice]" where they can't be
-- read; else nil. `watch.loaded()` is called when a savestate is loaded.
function M.watch(routine, read)
    local call = 0x0C000000 | ((routine & 0x0FFFFFFF) >> 2) -- the instruction that calls it
    local returns = {} -- by an address in the program: whether it is the way back from such a call
    local up = false -- a menu is up
    local waited -- frames waited for its answers; nil once it is said
    local rows, last -- its answers as last looked at, and those last said
    local watch = {}

    --- Whether a menu is up, and where it is kept.
    local function menu()
        local stack = mem.read(STACK, WORDS * 4)
        if not stack or #stack < WORDS * 4 then
            return false
        end
        for i = 0, WORDS - 3 do
            local word = string.unpack("<I4", stack, i * 4 + 1)
            if word >= CODE and word < CODE_END and word % 4 == 0 then
                if returns[word] == nil then
                    returns[word] = mem.u32(word - 8) == call
                end
                if returns[word] then
                    return true, string.unpack("<I4", stack, i * 4 + 9)
                end
            end
        end
        return false
    end

    function watch.loaded()
        returns, up, waited, rows, last = {}, false, nil, nil, nil
    end

    function watch.frame()
        local now, at = menu()
        if now and not up then
            waited, rows = 0, nil
        end
        up = now
        if not waited then
            return nil
        end
        waited = waited + 1
        if now then
            rows = answers(at, read)
        end
        if now and waited < WAIT and (not rows or rows == last) then
            return nil
        end
        waited, last = nil, rows
        return rows or "[choice]"
    end

    return watch
end

return M
