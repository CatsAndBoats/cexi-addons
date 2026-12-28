-- The Vana addons' shared window and controls (tools/gfx.lua) with no game: luajit tools/gfx_test.lua (from the repository's
-- root). For each addon that has them: its copy is tools/gfx.lua's, everything it calls of them exists, and every control
-- draws, takes a click and gives back what its callers read.
local ADDONS = {
    vanaradio = { 'vanaradio', 'views', 'mini' }, vanacam = { 'vanacam', 'views', 'tools', 'controls' },
    vanamaps = { 'vanamaps', 'canvas', 'sidebar', 'minimap', 'controls', 'bestiary/card' }, vanasort = { 'vanasort', 'views' },
    vanaglow = { 'vanaglow', 'views', 'settings' },
}
local failed, ran = 0, 0
local function check(what, got, want)
    ran = ran + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end
local function read(path)
    local f = assert(io.open(path, 'rb'))
    local text = f:read('*a'):gsub('\r\n', '\n')
    f:close()
    return text
end

-- ImGui: `pressed` is the button clicked this frame; what's drawn is looked at for numbers that aren't
local pressed, frame, cursor, key_down = nil, 0, { 0, 0 }, nil
local bad = {}
local function look(name, v)
    if type(v) == 'number' and (v ~= v or math.abs(v) == math.huge) then bad[#bad + 1] = name end
    if type(v) == 'table' then for _, n in pairs(v) do look(name, n) end end
end
local drawlist = setmetatable({}, { __index = function (_, name)
    return function (_, ...) for i = 1, select('#', ...) do look(name, (select(i, ...))) end end
end })
local font = { GetFontBaked = function () return nil end }
local active = nil -- the item held
local item = nil
local imgui = setmetatable({
    GetIO = function () return { DeltaTime = 0.1, DisplaySize = { x = 1920, y = 1080 } } end, GetFont = function () return font end,
    AddFontFromFileTTF = function () return font end, CalcTextSize = function (s) return #s * 7, 14 end,
    GetWindowDrawList = function () return drawlist end, GetWindowPos = function () return 100, 100 end,
    GetMousePos = function () return 150, 100 end, IsMouseDown = function () return false end,
    SetCursorScreenPos = function (p) look('cursor', p) cursor = p end, GetCursorScreenPos = function () return cursor[1], cursor[2] end,
    GetItemRectMin = function () return 0, 0 end, GetItemRectSize = function () return 100, 24 end,
    InvisibleButton = function (key) item = key return key == pressed end, IsItemHovered = function () return item == pressed end,
    IsItemActive = function () return item == active end, IsItemFocused = function () return false end,
    IsItemDeactivated = function () return false end, GetFrameCount = function () return frame end, GetScrollY = function () return 0 end,
    IsKeyPressed = function (key) return key == key_down end, IsMouseClicked = function () return false end,
    Begin = function () return true end, BeginChild = function () return true end, BeginTooltip = function () return true end,
}, { __index = function () return function () end end })
_G.vana = {
    imgui = imgui, log = print, paths = { addon = 'nowhere', addons = 'root' }, fs = { exists = function () return false end },
    time = { clock = os.clock }, ui = { screen = function () return 1920, 1080 end }, ashita = { object = function () end },
}

local source, path = read('tools/gfx.lua'), package.path
for name, files in pairs(ADDONS) do
    local dir = 'addons/vanacore/' .. name .. '/'
    check(name .. ': its gfx.lua is tools/gfx.lua (python tools/make_ui.py)', read(dir .. 'gfx.lua') == source, true)
    package.path = dir .. '?.lua;' .. path
    for _, module in ipairs({ 'ui', 'gfx', 'controls' }) do package.loaded[module] = nil end
    _G.addon = { name = name }
    local U = require('ui')
    local own = io.open(dir .. 'controls.lua')
    if own then own:close() end
    local G = require(own and 'controls' or 'gfx')

    -- what its files call, and the icons they name
    local main = read(dir .. name .. '.lua')
    for cp in (main:match('for name, cp in pairs(%b())') or ''):gmatch('([%w_]+) = 0x') do G.CP[cp] = true end
    for _, file in ipairs(files) do
        local text = read(dir .. file .. '.lua')
        local prefix = file == 'bestiary/card' and 'GFX' or 'G'
        for what in text:gmatch('%f[%w_]' .. prefix .. '%.([%a_]+)') do
            if what ~= 'no_tips' then check(name .. '/' .. file .. ': G.' .. what, G[what] ~= nil, true) end
        end
        -- (one with another to fall back on may be missing)
        for cp, after in text:gmatch('%f[%w_]CP%.([%a_]+)( ?o?r?)') do
            if after ~= ' or' then check(name .. '/' .. file .. ': the icon ' .. cp, G.CP[cp] ~= nil, true) end
        end
    end
    for cp, value in pairs(G.CP) do if value == true then G.CP[cp] = 0xF000 end end

    -- every control, its click first where it has one
    while not U.frame(0.1, 1.5, 1) do end
    local dl = drawlist
    local function click(key, fn, ...)
        frame = frame + 1
        G.frame(0.1)
        pressed = key
        local out = { fn(dl, ...) }
        pressed = nil
        return out
    end
    local function on(what, got, ...)
        for i = 1, select('#', ...) do check(name .. ': ' .. what .. ' (' .. i .. ')', got[i], (select(i, ...))) end
    end
    on('a round button', click('k', G.icon_button, 'k', 0, 0, 26, G.CP.xmark, '#FFFFFF', 'Close'), true, true)
    on('a button', click('k', G.button, 'k', 0, 0, 'Go', G.CP.check, 'solid', '#FFFFFF', true, 'tip', 80), true, true)
    on('a button that is off', click('k', G.button, 'k', 0, 0, 'Go', nil, 'ghost', '#FFFFFF', false), false)
    on('a button with no words', click(nil, G.button, 'k', 0, 0, '', G.CP.check, 'plain'), false)
    on('pills', click('k2', G.chips, 'k', 0, 0, 300, { { 'a', 'A' }, { 'b', 'B', 'tip' } }, 'a'), 'b')
    on('a switch with words', click('k', G.switch, 'k', 0, 0, 'Words', false), true, true)
    on('a switch with none', click(nil, G.switch, 'k', 0, 0, nil, true, true, 'tip'), true, false)
    on('a switch that is off', click('k', G.switch, 'k', 0, 0, nil, false, false), false, false)
    active = 'k'
    on('a slider by its format', click(nil, G.slider, 'k', 100, 0, 125, 10, 0, 100, '%.0f%%', 5), 100, true, false, false)
    active = 'other'
    on('a slider by a table', click('k.reset', G.slider, 'k', 100, 0, 200, 10, 0, 100, { text = 'ten', reset = true, marks = { 5 } }), 10, false, false, true)
    on('a heading', click(nil, G.section, 0, 10, 200, 'WORDS', G.CP.info), 10 + U.S(24))
    local tabs = { { 1, 'One', G.CP.info, true }, { 2, 'Two', G.CP.info } }
    on('tabs', click('k2', G.tabs, 'k', 0, 0, 300, 26, tabs, 1), 2)
    local _, pressed_key = unpack(click('##' .. name .. '_x', G.header, 0, 0, 600, 400, 1, G.CP.list, 'Name', { { 'x', G.CP.xmark, '#FFFFFF', 'Close' } }))
    check(name .. ': the header\'s button', pressed_key, 'x')
    G.field('f', 'hint', { '' }, 100, 12, 40)
    G.field('g', 'hint', { '' }, 100, 12, 40, 60)

    -- Escape closes the window only with [addons] close.escape on (looked at once a second)
    local clock, now = U.clock, 100
    U.clock = function () return now end
    for _, case in ipairs({ { nil, false }, { '0', false }, { '', false }, { '1', true } }) do
        now = now + 2
        vana.config = { get = function (section, key) return section == 'addons' and key == 'close.escape' and case[1] or nil end }
        check(name .. ': Escape closes it at ' .. tostring(case[1]), G.esc_closes(), case[2])
        check(name .. ': the X\'s hint at ' .. tostring(case[1]), G.close_hint(), case[2] and 'Close (Esc)' or 'Close')
    end
    vana.config, U.clock = nil, clock

    -- the dropdown, with options of either kind
    for what, options in pairs({
        named = { { id = 'a', name = 'Alpha' }, { id = 'b', name = 'Beta' } },
        listed = { { 'a', 'Alpha' }, { header = 'More' }, { 'b', 'Beta' } },
    }) do
        local function drop(value, enabled) return G.dropdown(dl, 'd' .. what, 0, 0, 200, options, value, enabled) end
        click('d' .. what, function () drop('a') G.draw_picker(1) end)
        check(name .. ': the ' .. what .. ' list opens', G.picking(), true)
        click('##' .. name .. '_pick_' .. #options, function () drop('a') G.draw_picker(1) end)
        check(name .. ': and shuts at a pick', G.picking(), false)
        on('the pick of the ' .. what, click(nil, function () return drop('a') end), 'b', true)
        on('and then no more', click(nil, function () return drop('b') end), 'b', false)
        click('d' .. what, function () drop('a', false) end)
        check(name .. ': one that is off stays shut', G.picking(), false)
    end
    click('k', function () G.tip('A hint that is long enough to go on to a second line, as it says rather a lot about the thing it is on') end)
    G.draw_tip(0.1)

    if name == 'vanacam' then
        on('a tool', click('k', G.tool, 'k', 0, 0, G.CP.check, true, true, 'tip'), true)
        on('the record button', click('k', G.record, 'k', 0, 0, 40, 20, true, 'tip'), true)
        on('a stepper', click('k2', G.stepper, 'k', 0, 0, '100%'), 1)
        on('a part that folds', click('k', G.fold, 'k', 0, 10, 200, 'Part', false, 40), 10 + U.S(24), true)
        on('a tab\'s own tabs', click('k2', G.subtabs, 'k', 0, 0, 300, 26, { { 1, 'One', '1' }, { 2, 'Two', '2' } }, 1, 100), 2)
        click(nil, G.label, 0, 0, G.CP.check, 'Name', true, true, 'tip', 100)
        click(nil, G.keycap, 0, 0, 'R')
    elseif name == 'vanamaps' then
        on('a button of any size', click('k', G.box_button, 'k', 0, 0, 100, 26, 'Save', '#FFFFFF', 'solid', G.CP.pin), true)
        on('the map\'s own button', click('k', G.map_button, 'k', 0, 0, 26, 26, G.CP.plus, nil, false, 'tip'), true)
        click(nil, G.marked, 0, 0, 200, 24, 0.2)
        click(nil, G.arrow, 0, 0, 10, 1, '#FFFFFF', 1)
        click(nil, G.pin, 0, 0, 10, G.CP.pin, '#FFFFFF', 1, 1, true, 1)
        click(nil, G.member, 0, 0, 10, '#FFFFFF', 'WAR')
        click(nil, G.reticle, 0, 0, 10, '#FFFFFF', 1)
        click(nil, G.way, 0, 0, 10, 1, 1)
        click(nil, G.tag, 0, 0, 'Name')
    end
end
check('numbers that are numbers', table.concat(bad, ' '), '')
print(('%d checks, %d failed'):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
