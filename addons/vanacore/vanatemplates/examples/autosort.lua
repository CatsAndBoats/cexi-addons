--[[
Auto sort without the game's four windows: one button puts the part stacks of every bag together, and the others choose
the order the game shows its item lists in.
Shows: calling the game's functions from a button, vana.sort, saying why something didn't work.
--]]

local style = require('templates.fullui.style')
local items = require('lib.items')
local send = require('lib.send')
local imgui = vana.imgui

local SIZE = { width = 340, x = 60, y = 480 }
local ORDERS = { { 'kind', 'By type' }, { 'name', 'A to Z' }, { nil, 'The game\'s' } }
local example = { title = 'Auto Sort' }
local order, said = 3, ''

local function choose(at)
    local ok, why = items.order(ORDERS[at][1])
    order = ok and at or order
    said = ok and 'Lists show it when next opened' or why
end

function example.draw(open)
    style.window('example_autosort', example.title, SIZE, function ()
        if send.left() > 0 then
            style.text(('Stacking: %d to go'):format(send.left()))
        elseif imgui.Button('Stack every bag') then
            local count = items.stack_all()
            said = count == 0 and 'Nothing to stack' or ''
        end
        imgui.Separator()
        style.text('Order of the item lists', style.colors.dim)
        for at = 1, #ORDERS do
            if style.row('order' .. at, ORDERS[at][2], at == order) then choose(at) end
        end
        style.wrapped(said, style.colors.dim)
    end, open)
end

-- The order stays while the window is closed; it goes with the addon
return example
