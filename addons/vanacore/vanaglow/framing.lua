--[[
The camera set to look at your character while the window's open: level with the middle of the screen, and to one side of it so
the window isn't in the way. The first click puts the character on the side with the most room, the second on the other, the
third puts the camera back.

It's the player's own camera setting (/vana's Horizontal and Vertical position) shown another way for now: nothing is written, so
theirs is read back when it ends, or if the game ends first.
--]]

local NEAR, FAR = 12, 30 -- how far to the side at least and at most, percent of the screen's width

return function (V)
    local M = { side = 0, x = 0 } -- side: 0 off, 1 right, -1 left

    function M.can() return vana.camera ~= nil and vana.camera.preview ~= nil end

    -- the middle of the room between the window (from `left`, `w` wide) and that side of the screen, percent from the middle
    local function place(side, left, w, screen)
        local middle = side > 0 and (left + w + screen) / 2 or left / 2
        return side * math.max(NEAR, math.min(FAR, side * (middle / screen - 0.5) * 100))
    end
    local function show(x, y)
        vana.camera.preview('offset.x', x)
        vana.camera.preview('offset.y', y)
    end

    function M.click(left, w, screen)
        if not M.can() then return end
        local first = left + w / 2 <= screen / 2 and 1 or -1
        if M.side == 0 then
            M.first, M.side = first, first
        elseif M.side == M.first then
            M.side = -M.first
        else
            M.stop()
            return
        end
        M.x = place(M.side, left, w, screen)
        show(M.x, 0)
    end
    function M.stop()
        if M.side == 0 then return end
        M.side = 0
        show(tonumber(vana.config.get('camera', 'offset.x')) or 0, tonumber(vana.config.get('camera', 'offset.y')) or 0)
    end
    -- each frame: a setting saved meanwhile has VanaCore read the player's own again
    function M.tick()
        if M.side == 0 then return end
        if V.open then show(M.x, 0) else M.stop() end
    end
    function M.tip()
        if M.side == 0 then return 'Frame your character beside the window' end
        return M.side == M.first and 'Frame your character on the other side' or 'Put your camera back'
    end
    return M
end
