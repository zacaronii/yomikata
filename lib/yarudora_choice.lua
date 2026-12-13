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
-- Before this the choice was known by the game's mode, kept in 64 records: said when the count of them holding the
-- choice went up. Over a film that moves, the film's mode goes on being written among them: in Vol. 3's first menu
-- the count went 6, 7, 8, 9, 6, 7 ... until it was answered, and the choice was said every four frames.

local M = {}

local STACK, STACK_END = 0x801FFB00, 0x801FFF80 -- where the game's main stack was seen to reach while a menu is up
local CODE, CODE_END = 0x80010000, 0x80080000 -- the game's program
local WORDS = (STACK_END - STACK) // 4

-- A watch for calls to the menu routine at `routine`. `watch.frame()` is true on a frame a choice is to be said;
-- `watch.loaded()` is called when a savestate is loaded.
function M.watch(routine)
    local call = 0x0C000000 | ((routine & 0x0FFFFFFF) >> 2) -- the instruction that calls it
    local returns = {} -- by an address in the program: whether it is the way back from such a call
    local said = false -- the menu that is up has been said
    local watch = {}

    local function up()
        local stack = mem.read(STACK, WORDS * 4)
        if not stack or #stack < WORDS * 4 then
            return false
        end
        for i = 0, WORDS - 1 do
            local word = string.unpack("<I4", stack, i * 4 + 1)
            if word >= CODE and word < CODE_END and word % 4 == 0 then
                if returns[word] == nil then
                    returns[word] = mem.u32(word - 8) == call
                end
                if returns[word] then
                    return true
                end
            end
        end
        return false
    end

    function watch.loaded()
        returns, said = {}, false
    end

    function watch.frame()
        local now = up()
        local new = now and not said
        said = now
        return new
    end

    return watch
end

return M
