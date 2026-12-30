--[[
Sub menus of your own: every level stays on the screen beside the one before, in one window. MENU is the whole of it.

  { 'Label', { ... } }                    a sub menu
  { 'Label', function () return {...} end }   a sub menu made when it's chosen
  { 'Label', run = '/wave' }              runs a command
  { 'Label', act = fn }                   calls a function
  confirm = true                          asks first (with run or act)
--]]

local style = require('templates.fullui.style')
local items = require('lib.items')
local treasure = require('lib.treasure')
local imgui = vana.imgui

local function usable()
    local out, list, whole = {}, nil, false
    while not whole do list, whole = items.list(0) end -- (the names are read a part at a time)
    for _, item in ipairs(list) do
        for _, action in ipairs(items.actions(item)) do
            if action.label == 'Use' then out[#out + 1] = { ('%s x%d'):format(item.name, item.count), act = action.act } end
        end
    end
    return out
end

local MENU = {
    { 'Items', {
        { 'Use', usable },
        { 'Stack every bag', act = items.stack_all },
        { 'Order', {
            { 'By type', act = function () items.order('kind') end },
            { 'A to Z', act = function () items.order('name') end },
            { 'The game\'s', act = function () items.order(nil) end },
        } },
    } },
    { 'Treasure', {
        { 'Pass all', act = treasure.pass_all, confirm = true },
        { 'Lot all', act = treasure.lot_all, confirm = true },
    } },
    { 'Emotes', {
        { 'Wave', run = '/wave' }, { 'Bow', run = '/bow' }, { 'Cheer', run = '/cheer' }, { 'Clap', run = '/clap' },
    } },
    { 'Rest', run = '/heal' },
}

local WIDTH = 170 -- a column's
local example = { title = 'Sub Menus' }
local path = {}   -- the row chosen in each column
local made = {}   -- the sub menus that are made: entry -> its rows
local asking      -- the row waiting for its Yes

local function choose(entry, level, row)
    for i = #path, level, -1 do path[i] = nil end
    if entry[2] ~= nil then
        path[level], asking = row, nil
        if type(entry[2]) == 'function' then made[entry] = entry[2]() end
    elseif entry.confirm and asking ~= entry then
        path[level], asking = row, entry
    else
        asking = nil
        if entry.run then vana.chat.run(entry.run) else entry.act() end
    end
end

-- The columns up now: the first, and one for each sub menu chosen
local function columns()
    local out, menu = { MENU }, MENU
    for level = 1, #path do
        local entry = menu[path[level]]
        local sub = entry and (made[entry] or entry[2])
        if sub == nil then break end
        out[#out + 1], menu = sub, sub
    end
    return out
end

function example.draw(open)
    local up = columns()
    local size = { width = #up * WIDTH + 28, height = 260, x = 60, y = 480 }
    style.window('example_submenus', example.title, size, function ()
        for level, menu in ipairs(up) do
            if level > 1 then imgui.SameLine() end
            if imgui.BeginChild('##column' .. level, { WIDTH - 8, -28 }) then
                for row, entry in ipairs(menu) do
                    local label = entry[1] .. (entry[2] ~= nil and '  >' or '')
                    if style.row(level .. ':' .. row, label, path[level] == row) then choose(entry, level, row) end
                end
                if #menu == 0 then style.text('Nothing here', style.colors.dim) end
            end
            imgui.EndChild()
        end
        style.text(asking and ('%s: choose it again to go ahead'):format(asking[1]) or '', style.colors.warning)
    end, open)
end

function example.close()
    path, made, asking = {}, {}, nil
end

return example
