--[[
The main menu's buttons: their names as vana.sort.menu has them, and the order the player wants them in.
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
M.BUTTON = {}
for _, button in ipairs(M.BUTTONS) do M.BUTTON[button.id] = button end

M.KEYS = { { id = 'game', name = "The game's order" }, { id = 'name', name = 'A to Z' }, { id = 'own', name = 'My own order' } }
M.KEY = {}
for _, key in ipairs(M.KEYS) do M.KEY[key.id] = key end

-- Every button's id, top to bottom: `by` a key's id, `own` the player's order (what it lacks goes after, in the game's)
function M.order(by, own)
    local list, seen = {}, {}
    local function add(id)
        if M.BUTTON[id] ~= nil and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    if by == 'own' then
        for _, id in ipairs(type(own) == 'table' and own or {}) do add(id) end
    end
    for _, button in ipairs(M.BUTTONS) do add(button.id) end
    if by == 'name' then table.sort(list, function (a, b) return M.BUTTON[a].name < M.BUTTON[b].name end) end
    return list
end

-- The hidden ones' ids out of a saved list: known, each once, and never all of them
function M.hidden(saved)
    local list, seen = {}, {}
    for _, id in ipairs(type(saved) == 'table' and saved or {}) do
        if M.BUTTON[id] ~= nil and not seen[id] and #list < #M.BUTTONS - 1 then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    return list, seen
end

return M
