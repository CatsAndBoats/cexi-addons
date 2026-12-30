--[[
The main menu. ENTRIES is the whole of it, in order: change a label, move a line, take one out.

  open = 'equipment'   opens the game's own screen (gamemenu.lua's SCREENS)
  view = 'bag'         opens one of the template's own (main.lua's views)
  run = '/heal'        closes the menu and runs that command
--]]

local style = require('templates.fullui.style')
local keys = require('lib.keys')
local game = require('lib.gamemenu')
local imgui = vana.imgui

local ENTRIES = {
    { 'Inventory', view = 'bag' },
    { 'Equipment', open = 'equipment' }, { 'Magic', open = 'magic' }, { 'Abilities', open = 'abilities' },
    { 'Status', open = 'status' }, { 'Party', open = 'party' }, { 'Trade', open = 'trade' }, { 'Search', open = 'search' },
    { 'Linkshell', open = 'linkshell' }, { 'Synthesis', open = 'synthesis' }, { 'Map', open = 'map' },
    { 'Region Info', open = 'region_info' }, { 'Game Inventory', open = 'items' },
    { 'Missions', open = 'missions' }, { 'Quests', open = 'quests' }, { 'Key Items', open = 'key_items' },
    { 'View House', open = 'view_house' }, { 'Bazaar', open = 'set_bazaar' }, { 'Macros', open = 'macro_palette' },
    { 'Config', open = 'config' }, { 'Help Desk', open = 'help_desk' }, { 'Communication', open = 'communication' },
    { 'Current Time', open = 'current_time' },
    { 'Treasure Pool', run = '/vanatemplates example treasure' }, { 'Auto Sort', run = '/vanatemplates example autosort' },
    { 'Log Out', open = 'log_out' }, { 'Shut Down', open = 'shut_down' },
}
local COLUMNS = 2
local ROWS = math.ceil(#ENTRIES / COLUMNS) -- down the first column, then the next

local menu = {}
local cursor = 1

local function header()
    local me, bag = vana.game.player(), vana.game.container(0)
    if me == nil then return end
    local job = vana.gamedata.jobs[me.main_job]
    style.text(vana.game.character() or '', style.colors.accent)
    imgui.SameLine()
    style.text(('%s %d'):format(job and job.short or '', me.main_job_level or 0))
    imgui.SameLine()
    style.text(('%d gil'):format(bag and bag[0] and bag[0].count or 0), style.colors.dim)
    imgui.Separator()
end

local function choose(entry, show)
    if entry.view then return show(entry.view) end
    if entry.run then return game.close(function () vana.chat.run(entry.run) end) end
    if not game.greyed(entry.open) then game.open(entry.open) end
end

-- show(view): the template's other windows
function menu.draw(show)
    if keys.pressed('cancel') or keys.pressed('menu') then return game.close() end
    if keys.pressed('down') then cursor = cursor % #ENTRIES + 1 end
    if keys.pressed('up') then cursor = (cursor - 2) % #ENTRIES + 1 end
    if keys.pressed('right') then cursor = math.min(cursor + ROWS, #ENTRIES) end
    if keys.pressed('left') and cursor > ROWS then cursor = cursor - ROWS end
    if keys.pressed('confirm') then return choose(ENTRIES[cursor], show) end

    style.window('fullui_menu', 'Main Menu', style.menu, function ()
        header()
        local width = style.menu.width / COLUMNS - 20
        for row = 1, ROWS do
            for column = 0, COLUMNS - 1 do
                local at = column * ROWS + row
                local entry = ENTRIES[at]
                if entry ~= nil then
                    if column > 0 then imgui.SameLine(column * width + 24) end
                    local grey = entry.open ~= nil and game.greyed(entry.open)
                    if style.row('entry' .. at, entry[1], at == cursor, width, grey and style.colors.dim or nil) then
                        cursor = at
                        choose(entry, show)
                    end
                end
            end
        end
    end)
end

return menu
