--[[
The names of the game's windows that are up, and the row under the cursor in each: what vana.gameui.hide, window, watch
and press take. Open it, then open the menu you want to know about.
--]]

local style = require('templates.fullui.style')

local example = { title = 'Menu Names' }

function example.draw(open)
    style.window('example_menunames', example.title, { width = 340, x = 60, y = 480 }, function ()
        for _, name in ipairs(vana.gameui.windows()) do
            local window = vana.gameui.window(name)
            local row
            for _, each in ipairs(window and window.rows or {}) do
                if each.cursor then row = each end
            end
            local on = row and ('  row %d  %s'):format(row.id, vana.encoding.from_shift_jis(row.text)) or ''
            style.text(name .. on, window and window.focused and style.colors.accent or nil)
        end
    end, open)
end

return example
