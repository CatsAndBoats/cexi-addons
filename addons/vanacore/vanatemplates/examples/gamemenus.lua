--[[
The game's own sub menus with your look. The game still runs them: they're hidden, their rows are read and drawn here,
and a click is pressed on the game's row. The keys and the controller work them as before, so nothing has to be remade.
MENUS is which: a name here is one more menu that's drawn your way. GUIDE.md has how to find a menu's name.
--]]

local style = require('templates.fullui.style')
local imgui = vana.imgui

local MENUS = {
    mgcmenu = 'Magic', abimenu = 'Abilities', cmbmenu = 'Synthesis', missionm = 'Missions', statcom2 = 'Status',
    prty1 = 'Party', region = 'Region Info', mogcont = 'Mog House', bazaar = 'Bazaar', configwi = 'Config', searchma = 'Search',
    itmsortw = 'Options', itmsort2 = 'Options', mgcsortw = 'Options', abisortw = 'Options', sortyn = 'Sort?',
}
local PRESS_FOR = 0.5 -- seconds a click is tried for: the game takes none while a menu is still opening

local example = { title = 'Game Menus' }
local up = {}    -- name -> the window as the game last drew it
local watching   -- the watch's id
local click      -- { name, row, till }: one the game hasn't taken yet

function example.open()
    local names = {}
    for name in pairs(MENUS) do
        names[#names + 1] = name
        vana.gameui.hide(name)
    end
    watching = vana.gameui.watch(names, function (e) up[e.name] = e.window end)
end

function example.close()
    if watching ~= nil then vana.gameui.unwatch(watching) end
    for name in pairs(MENUS) do vana.gameui.show(name) end
    up, watching, click = {}, nil, nil
end

-- A row's label. A few are only in what the game drew: the text inside the row's place.
local function label_of(window, row)
    if row.text ~= '' then return row.text end
    for _, line in ipairs(window.lines) do
        local middle = line.y + line.h / 2
        if middle >= row.y and middle < row.y + row.h and line.x >= row.x and line.x < row.x + row.w then return line.text end
    end
    return ''
end

local function draw(name, window)
    local size = { x = window.x, y = window.y, width = math.max(window.w, 180), fixed = true } -- where the game has it
    style.window('example_' .. name, MENUS[name], size, function ()
        for _, row in ipairs(window.rows) do
            local label = row.id <= window.count and label_of(window, row) or ''
            if label ~= '' then
                label = vana.encoding.from_shift_jis(label)
                if style.row(row.id, label, row.cursor, 0, row.disabled and style.colors.dim or nil) then
                    click = { name = name, row = row.id, till = vana.time.clock() + PRESS_FOR }
                end
            end
        end
    end)
end

function example.draw()
    for name, window in pairs(up) do
        if not window.closing then draw(name, window) end
    end
    if click ~= nil and (vana.gameui.press(click.name, click.row) or vana.time.clock() > click.till) then click = nil end
end

return example
