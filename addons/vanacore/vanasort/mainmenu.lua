--[[
The main menu's and Action Menu's buttons: their names as vana.sort.menu and vana.sort.action have them, and the order the
player wants them in.
--]]

local M = {}

-- As the game has them: its first page, then its second
M.BUTTONS = {
    { id = 'status', name = 'Status' }, { id = 'equipment', name = 'Equipment' }, { id = 'magic', name = 'Magic' },
    { id = 'items', name = 'Items' }, { id = 'synthesis', name = 'Synthesis' }, { id = 'abilities', name = 'Abilities' },
    { id = 'party', name = 'Party' }, { id = 'trade', name = 'Trade' }, { id = 'search', name = 'Search' },
    { id = 'linkshell', name = 'Linkshell' }, { id = 'region_info', name = 'Region Info' }, { id = 'map', name = 'Map' },
    { id = 'missions', name = 'Missions' }, { id = 'quests', name = 'Quests' }, { id = 'key_items', name = 'Key Items' },
    { id = 'view_house', name = 'View House' }, { id = 'set_bazaar', name = 'Set Bazaar' }, { id = 'macro_palette', name = 'Macros' },
    { id = 'config', name = 'Config' }, { id = 'help_desk', name = 'Help Desk' }, { id = 'current_time', name = 'Current Time' },
    { id = 'communication', name = 'Communication' }, { id = 'shut_down', name = 'Shut Down' }, { id = 'log_out', name = 'Log Out' },
}
M.KEYS = { { id = 'game', name = "The game's order" }, { id = 'name', name = 'A to Z' }, { id = 'own', name = 'My own order' } }
M.KEY = {}
for _, key in ipairs(M.KEYS) do M.KEY[key.id] = key end

-- A menu's buttons, the game's (`buttons`, as the game has them) and after them those added to it (set_added), with the
-- orders they can be put in. M is the main menu's; M.action the Action Menu's.
local function make(menu, buttons)
    menu.BUTTONS, menu.BUTTON, menu.GAME = {}, {}, #buttons
    for i, button in ipairs(buttons) do
        menu.BUTTONS[i] = button
        menu.BUTTON[button.id] = button
    end

    -- The added buttons after the game's: { id, name, ours = true }, the id vana.sort's name for it
    function menu.set_added(list)
        for i = #menu.BUTTONS, menu.GAME + 1, -1 do
            menu.BUTTON[menu.BUTTONS[i].id] = nil
            menu.BUTTONS[i] = nil
        end
        for _, button in ipairs(list) do
            if menu.BUTTON[button.id] == nil then
                menu.BUTTONS[#menu.BUTTONS + 1] = button
                menu.BUTTON[button.id] = button
            end
        end
    end

    -- Every button's id, top to bottom: `by` a key's id, `own` the player's order (what it lacks goes after, in the game's)
    function menu.order(by, own)
        local list, seen = {}, {}
        local function add(id)
            if menu.BUTTON[id] ~= nil and not seen[id] then
                seen[id] = true
                list[#list + 1] = id
            end
        end
        if by == 'own' then
            for _, id in ipairs(type(own) == 'table' and own or {}) do add(id) end
        end
        for _, button in ipairs(menu.BUTTONS) do add(button.id) end
        if by == 'name' then table.sort(list, function (a, b) return menu.BUTTON[a].name < menu.BUTTON[b].name end) end
        return list
    end

    -- The hidden ones' ids out of a saved list: the game's, each once, and never all of them
    function menu.hidden(saved)
        local list, seen = {}, {}
        for _, id in ipairs(type(saved) == 'table' and saved or {}) do
            if menu.BUTTON[id] ~= nil and not menu.BUTTON[id].ours and not seen[id] and #list < menu.GAME - 1 then
                seen[id] = true
                list[#list + 1] = id
            end
        end
        return list, seen
    end
    return menu
end
make(M, M.BUTTONS)

-- VanaSort's own button (the Settings page puts it in the game's main menu), placed among the game's while it's there.
-- vana.sort.menu names it 'addon:vanasort'; it can't be hidden (its switch is the setting's). After it, the other buttons
-- added to the main menu (the player's in /vana, other addons'), from vana.sort.menu_items (set_others).
M.OURS = { id = 'vanasort', name = 'VanaSort', ours = true, sort_name = 'addon:vanasort' }
M.ours_on, M.others = false, {}
local function put_added()
    local list = { M.ours_on and M.OURS or nil }
    for _, button in ipairs(M.others) do
        if button.id ~= M.OURS.sort_name then list[#list + 1] = button end
    end
    M.set_added(list)
end
function M.set_ours(on)
    M.ours_on = on
    put_added()
end
function M.set_others(list)
    M.others = list
    put_added()
end

-- The Action Menu's commands, by vana.sort.action's names, in the order the game puts them in whatever it shows: each
-- target has some of them (Attack on a monster, Trade and Invite on a player, Dig on a chocobo). The buttons the player
-- and addons add to it go after (set_added, from vana.sort.action_items).
M.action = make({ KEYS = M.KEYS, KEY = M.KEY }, {
    { id = 'attack', name = 'Attack' }, { id = 'chat', name = 'Chat' }, { id = 'talk', name = 'Talk' }, { id = 'dig', name = 'Dig' },
    { id = 'magic', name = 'Magic' }, { id = 'abilities', name = 'Abilities' }, { id = 'trust', name = 'Trust' },
    { id = 'items', name = 'Items' }, { id = 'disengage', name = 'Disengage' }, { id = 'call_for_help', name = 'Call for Help' },
    { id = 'trade', name = 'Trade' }, { id = 'invite', name = 'Invite' }, { id = 'dismiss', name = 'Dismiss' },
    { id = 'treasure_pool', name = 'Treasure Pool' }, { id = 'fish', name = 'Fish' }, { id = 'search', name = 'Search Petra' },
    { id = 'rook', name = 'Rook Info' }, { id = 'release', name = 'Release Trust' }, { id = 'dismount', name = 'Dismount' },
    { id = 'sprint', name = 'Sprint' }, { id = 'join_party', name = 'Join Party' }, { id = 'check', name = 'Check' },
})

return M
