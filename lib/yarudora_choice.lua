-- A choice in the Yarudora series (PlayStation, Vol. 1-4), known by the game's mode.
--
-- The game keeps its mode in a ring of 64 records 0x60 apart (a return address, a pointer to the word before the
-- mode, two words, the mode). Each record takes the mode of its moment: a line typing 0x000C0003, a film
-- 0x00A00010, a choice up 0x00010010. When a choice comes up, records turn to the choice a few at a time (6, 9 or
-- 13 had turned when the answers were first on screen, in play) up to all 64; when it is answered they turn to other
-- modes a few at a time (64, 63, 59, 47, 30 ... 0), and a menu shown again after an answer turns them back up.
-- One record alone can still hold the choice long after an answer, or not yet hold it when the answers are up.
--
-- So a choice is said when the count of records holding it goes up, and again only after the count has gone down.
-- After a savestate is loaded, a choice is said if all 64 hold it on the first frame; otherwise the count is only
-- taken, and a rise from it is a choice.

local M = {}

local CHOOSING, RECORDS, STRIDE = 0x00010010, 64, 0x60

-- A watch on the ring whose first record's mode is at `ring`. `watch.frame()` is true on a frame a choice is to be
-- said; `watch.loaded()` is called when a savestate is loaded.
function M.watch(ring)
    local last = 0 -- the count on the frame before
    local armed = true -- a rise is a new choice
    local fresh = false -- the first frame after a savestate
    local watch = {}

    local function count()
        local n = 0
        for i = 0, RECORDS - 1 do
            if mem.u32(ring + i * STRIDE) == CHOOSING then
                n = n + 1
            end
        end
        return n
    end

    function watch.loaded()
        fresh = true
    end

    function watch.frame()
        local n = count()
        local up = false
        if fresh then
            fresh = false
            up = n == RECORDS
            armed = not up
        elseif n > last then
            up = armed
            armed = false
        elseif n < last then
            armed = true
        end
        last = n
        return up
    end

    return watch
end

return M
