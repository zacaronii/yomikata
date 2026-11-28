-- Nintendo's message text (LMS: the MSBT files of the 3DS and later), as a game keeps a page of it in memory:
-- UTF-16 (little-endian), ended by a zero, with tags inline. A tag is 0x0E, then its group, its type and the
-- bytes of its parameters (16-bit numbers each), then the parameters; 0x0F, a group and a type close one. A row
-- ends with a line feed. What a tag stands for (a pause, a colour, a name filled in) is the game's own.

local lms = {}

--- The page at `at`, at most `most` characters, as UTF-8: its tags left out, its rows joined. Nil when what is
--- there isn't text (a character a page can't hold, or no end within `most`).
function lms.page(at, most)
    local raw = mem.read(at, 2 * most)
    if not raw or #raw < 2 then
        return nil
    end
    local out, i, n = {}, 1, #raw // 2
    while i <= n do
        local c = string.unpack("<I2", raw, 2 * i - 1)
        if c == 0 then
            return table.concat(out)
        elseif c == 0x0E then
            if i + 3 > n then
                return nil
            end
            local size = string.unpack("<I2", raw, 2 * (i + 3) - 1)
            i = i + 4 + (size + 1) // 2
        elseif c == 0x0F then
            i = i + 3
        elseif c == 0x0A then
            i = i + 1
        elseif c < 0x20 or (c >= 0xD800 and c <= 0xDFFF) then
            return nil
        else
            out[#out + 1] = utf8.char(c)
            i = i + 1
        end
    end
    return nil
end

return lms
