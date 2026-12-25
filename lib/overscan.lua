-- A Super Famicom picture with or without the console's overscan. Most hosts give 224 lines; one that shows the
-- overscan (bsnes-mercury when the game turns it on, Snes9x with its crop off) gives 239, the rest of the picture
-- drawn 7 lines lower. A layout follows the picture the host gives (reader.picture()), measured by its shape so a
-- hi-res picture (512 by 448) counts as 224 lines: taller than 232 lines at 256 across is the overscan.

local overscan = {}

overscan.LINES, overscan.TALL, overscan.BELOW = 224, 239, 7

--- The layout space's height and how many lines lower the boxes go: 239 and 7 on a picture with the overscan,
--- else 224 and 0 (also before a picture has been given).
function overscan.picture()
    local width, height = reader.picture()
    if width and height and width > 0 and height * 256 / width > 232 then
        return overscan.TALL, overscan.BELOW
    end
    return overscan.LINES, 0
end

return overscan
