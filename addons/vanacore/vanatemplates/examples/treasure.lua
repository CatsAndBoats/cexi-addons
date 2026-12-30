--[[
The treasure pool: what's in it, how long is left, who has the highest lot, and Lot, Pass and Pass all.
Shows: a list with buttons on each line, a question before something that can't be undone, a queue of packets.
--]]

local style = require('templates.fullui.style')
local treasure = require('lib.treasure')
local send = require('lib.send')
local imgui = vana.imgui

local SIZE = { width = 520, x = 60, y = 480 }
local example = { title = 'Treasure Pool' }
local asking -- 'pass' or 'lot' while the question for all of them is up
local said = ''

local function line(item)
    style.text(('%d:%02d'):format(math.floor(item.left / 60), item.left % 60), style.colors.dim)
    imgui.SameLine(60)
    style.text(item.name, item.mine == nil and style.colors.accent or style.colors.dim)
    imgui.SameLine(250)
    style.text(item.lot and ('%s %d'):format(item.lot_name, item.lot) or 'No lots', style.colors.dim)
    imgui.SameLine(410)
    if item.mine ~= nil then return style.text(item.mine == 'pass' and 'Passed' or 'Lot ' .. item.mine) end
    local ok, why = true, nil
    if imgui.Button('Lot##' .. item.slot) then ok, why = treasure.lot(item) end
    imgui.SameLine()
    if imgui.Button('Pass##' .. item.slot) then ok, why = treasure.pass(item) end
    if not ok then said = why end
end

local function buttons(open)
    if send.left() > 0 then return style.text(('%d to go'):format(send.left()), style.colors.dim) end
    if open == 0 then asking = nil return end
    if asking == nil then
        if imgui.Button('Pass all') then asking = 'pass' end
        imgui.SameLine()
        if imgui.Button('Lot all') then asking = 'lot' end
        imgui.SameLine()
        return style.text(said, style.colors.dim)
    end
    style.text(('%s on %d? It can\'t be undone.'):format(asking == 'pass' and 'Pass' or 'Lot', open), style.colors.warning)
    imgui.SameLine()
    if imgui.Button('Yes') then
        if asking == 'pass' then treasure.pass_all() else treasure.lot_all() end
        asking, said = nil, ''
    end
    imgui.SameLine()
    if imgui.Button('No') then asking = nil end
end

function example.draw(open)
    local pool, undecided = treasure.list(), 0
    style.window('example_treasure', example.title, SIZE, function ()
        for _, item in ipairs(pool) do
            line(item)
            if item.mine == nil then undecided = undecided + 1 end
        end
        if #pool == 0 then style.text('Nothing in the pool', style.colors.dim) end
        imgui.Separator()
        buttons(undecided)
    end, open)
end

function example.close()
    asking, said = nil, ''
end

return example
