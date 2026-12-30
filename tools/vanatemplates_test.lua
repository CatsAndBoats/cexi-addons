-- VanaTemplates on its own, no game: luajit tools/vanatemplates_test.lua (from the repository's root). The addon is run on a
-- made-up vana with a main menu, bags and macros that behave as the game's do.
local dir = 'addons/vanacore/vanatemplates/'
package.path = dir .. '?.lua;' .. package.path
local ffi = require('ffi')

local failed, ran = 0, 0
local out = print -- (the addon's own print is caught below)
local function check(what, got, want)
    ran = ran + 1
    if got ~= want then
        failed = failed + 1
        out(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

local clock, frame = 100, 0
local events, logs, chat, sent, ran_lines, hidden = {}, {}, {}, {}, {}, {}
local up, back_to = {}, nil       -- the game's windows, and the page a screen goes back to
local stuck, single, busy = false, false, 0
local down, drawn, click = {}, {}, nil
local break_draw = false
local pool, lots, held, sorted = {}, nil, nil, nil -- the treasure pool, the player's lots, vana.sort's holder and order
local watcher, extra = nil, {} -- gameui.watch's, and windows of the game's with rows of their own
local bags = {}
local saved = {}

local function item(id, count, flags) return { id = id, count = count or 1, flags = flags or 0, price = 0, extra = '' } end
local function make_bag(size, list)
    local out = { capacity = size + 1 }
    for i = 0, size do out[i] = list[i] or item(0, 0) end
    return out
end

local function press(name, row, event)
    event = event or 'select'
    if not up[name] then return false, 'not up' end
    if stuck or busy > 0 then return false, 'busy' end
    busy = 2
    if event == 'cancel' then up[name] = nil
    elseif event == 'right' then
        up[name] = nil
        up[name == 'menuwind' and 'socialme' or 'menuwind'] = true
    else
        up[name], back_to = nil, name
        up['screen:' .. name .. ':' .. row] = true
    end
    return true
end
local function screen()
    for name in pairs(up) do if name:match('^screen') then return name end end
end
local function leave_screen() up[screen()] = nil up[back_to] = true end

local imgui = setmetatable({
    Begin = function (name) if break_draw then error('broken') end drawn[#drawn + 1] = name return true end,
    BeginChild = function () return true end,
    Selectable = function (label) drawn[#drawn + 1] = label return label == click end,
    Button = function (label) drawn[#drawn + 1] = label return label == click end,
    InputTextWithHint = function () return false end,
    IsItemActive = function () return false end,
    TextUnformatted = function (text) assert(type(text) == 'string', 'text') drawn[#drawn + 1] = text end,
    IsKeyPressed = function (key) return down[key] == true end,
    GetCursorScreenPos = function () return 0, 0 end,
    GetWindowDrawList = function ()
        return { AddRectFilled = function () end, AddRect = function () end, AddText = function (_, _, _, text) drawn[#drawn + 1] = text end }
    end,
}, { __index = function (_, name)
    assert(({ PushStyleColor = 1, PopStyleColor = 1, PushStyleVar = 1, PopStyleVar = 1, SetNextWindowPos = 1, SetNextWindowSize = 1, End = 1,
        EndChild = 1, SameLine = 1, Separator = 1, PushTextWrapPos = 1, PopTextWrapPos = 1, SetNextItemWidth = 1, SetScrollHereY = 1 })[name], name)
    return function () end
end })

-- the macros' block, as the game has it
local block = ffi.new('uint8_t[?]', 0x2360)
local function macro(id, name, line)
    ffi.copy(block + 4 + id * 380 + 370, name)
    ffi.copy(block + 4 + id * 380 + 4 + 61, line)
end
macro(0, 'Cure', '/ma "Cure IV" <stpc>')
macro(19, 'Warp', '/ma "Warp" <me>')
local BLOCK, macros_found = 0x100000, true

_G.addon = { path = 'x' }
_G.print = _G.print
local say = print
_G.vana = {
    imgui = imgui,
    on = function (name, fn) events[name] = fn end,
    log = function (text) logs[#logs + 1] = text end,
    settings = { register = function (o)
        saved.data = saved.data or o.defaults
        return { data = saved.data, save = function () end }
    end },
    fs = { list = function (_, filter) return filter and { 'autosort.lua', 'gamemenus.lua', 'menunames.lua', 'submenus.lua', 'treasure.lua' } or { 'fullui' } end },
    time = { clock = function () return clock end },
    tasks = { frame = function () return frame end },
    encoding = { from_shift_jis = function (s) return s end, to_shift_jis = function (s) return s end },
    chat = { run = function (line) ran_lines[#ran_lines + 1] = line end },
    packets = { inject = function (incoming, id, data) assert(incoming == false) sent[#sent + 1] = { id = id, data = data } end },
    gamepad = { nav = function () end, bindings = function () return { xinput = true, options = 14 } end },
    ui = { screen = function () return 1920, 1080 end },
    memory = {
        find = function () return macros_found and 0x500 or 0 end,
        read_uint32 = function (at) return at == 0x500 and 0x600 or at == 0x600 and BLOCK or 0 end,
        read_string = function (at, size) return (ffi.string(block + (at - BLOCK), size):match('^%Z*')) end,
    },
    game = {
        container = function (id) return bags[id] end,
        equipment = function () return { [0] = { container = 0, index = 3 }, [1] = { container = 0, index = 0 } } end,
        player = function () return { main_job = 3, main_job_level = 75 } end,
        self = function () return 1 end, zoning = function () return false end, character = function () return 'Tester' end,
        item = function () end,
        treasure = function () return pool end, world = function () return { server_time = 1000 } end,
        party = function () return { members = { { lots = lots } } } end,
    },
    sort = { items = function (order, options)
        if held then return false, 'held by ' .. held end
        sorted = { order = order, options = options }
        return true
    end },
    gamedata = { jobs = { [3] = { short = 'WHM' } }, items = {
        [4112] = { name = 'Potion', category = 'usable', flags = 0x604, targets = 1, stack = 1 },
        [640] = { name = 'Copper Ore', category = 'general', flags = 4, stack = 12 },
        [17000] = { name = 'Club', category = 'weapon', flags = 0x804, slots = 3, jobs = 8, level = 10 },
        [17001] = { name = 'Big Club', category = 'weapon', flags = 0x804, slots = 1, jobs = 8, level = 99 },
    } },
    gameui = {
        watch = function (names, fn) watcher = { names = names, fn = fn } return 7 end,
        unwatch = function (id) assert(id == 7) watcher = nil end,
        hide = function (name) hidden[name] = true return true end,
        show = function (name) hidden[name] = nil return true end,
        windows = function () local out = {} for name in pairs(up) do out[#out + 1] = name end return out end,
        window = function (name)
            if not up[name] then return nil end
            local rows = {}
            for i = 1, single and 27 or 12 do rows[i] = { id = i, disabled = name == 'menuwind' and i == 7 } end
            return { name = name, count = #rows, closing = false, rows = rows }
        end,
        press = press,
    },
}
_G.print = function (...) chat[#chat + 1] = table.concat({ ... }, ' ') end

local function frames(count, key)
    for i = 1, count do
        clock, frame = clock + 1 / 60, frame + 1
        if busy > 0 then busy = busy - 1 end
        down = i == 1 and key and { [key] = true } or {}
        drawn = {}
        events.present()
        click = nil
    end
end
local function shows(text)
    for _, each in ipairs(drawn) do if each:find(text, 1, true) then return true end end
    return false
end
local UP, DOWN, RIGHT, ENTER, ESCAPE, MINUS = 515, 516, 514, 525, 526, 598
local function press_on(text, whole) -- a click on what starts with that, or is it
    for _, each in ipairs(drawn) do if each == text or not whole and each:sub(1, #text) == text then click = each frames(1) return true end end
    return false
end
local function reset_bags()
    bags = {
        [0] = make_bag(30, { [0] = item(65535, 1234), item(4112), item(640, 5), item(17000, 1, 5), item(17001), item(640, 3, 25), item(17000) }),
        [1] = make_bag(80, { item(640, 12) }), [5] = make_bag(2, { item(640, 1) }), [6] = make_bag(0, {}), [8] = make_bag(80, { item(17000) }),
    }
end
reset_bags()

local ok, err = loadfile(dir .. 'vanatemplates.lua')
assert(ok, err)
ok()
events.load()
frames(3)
check('the game\'s menu is hidden', hidden.menuwind and hidden.socialme, true)
check('and its macro bar', hidden.macro_bar, true)
check('nothing drawn with no menu up', #drawn, 0)
check('keys are the game\'s', events.key(0x26, 0), nil)

-- the menu
up.menuwind = true
frames(4)
check('the menu shows', shows('###fullui_menu'), true)
check('who, and how much gil', shows('WHM 75') and shows('1234 gil'), true)
check('help line hidden with it', hidden.helpwind, true)
check('a press is kept from the game', events.key(0x26, 0), true)
check('a release isn\'t', events.key(0x26, 0xC0000000 - 2 ^ 32), nil)
check('Ctrl isn\'t', events.key(0x11, 0), nil)

-- one of the game's screens on this page, and back
frames(1, DOWN)
frames(1, ENTER)
frames(10)
check('equipment opens', screen(), 'screen:menuwind:2')
check('the menu is away', #drawn, 0)
check('keys are the game\'s there', events.key(0x26, 0), nil)
check('help line back', hidden.helpwind, nil)
leave_screen()
frames(40)
check('backing out comes back to the menu', shows('###fullui_menu'), true)

-- one on the other page
press_on('Config')
frames(60)
check('config, on the second page', screen(), 'screen:socialme:7')
leave_screen()
frames(40)
press_on('Magic')
frames(60)
check('and back over to the first', screen(), 'screen:menuwind:3')
leave_screen()
frames(40)

-- greyed, and one list
press_on('Trade')
frames(10)
check('a greyed one does nothing', screen(), nil)
single = true
frames(2)
press_on('Config')
frames(10)
check('config on the single main menu', screen(), 'screen:menuwind:22')
leave_screen()
single = false
frames(40)

-- closing
frames(1, MINUS)
frames(10)
check('- closes it', next(up), nil)

-- the bag
local function open_bag()
    up.menuwind = true
    frames(4)
    press_on('Inventory')
    frames(12)
end
open_bag()
check('the bag shows', shows('###fullui_bag'), true)
check('its count', shows('Inventory  6/30'), true)
check('all named', shows('...'), false)
check('worn is marked', shows('Club  (worn)'), true)
frames(1, ENTER)
frames(1)
check('a potion can be used', shows('Use##') and shows('Move to Mog Satchel') and shows('Drop##'), true)
check('not put in a wardrobe', shows('Move to Wardrobe'), false)
check('not moved to the Mog House', shows('Move to Mog Safe'), false)
press_on('Use')
frames(20)
check('using it closes the menu', next(up), nil)
check('then uses it', ran_lines[1], '/item "Potion" <me>')

open_bag()
press_on('Copper Ore  x5')
frames(1)
press_on('Move to Mog Satchel')
check('a move is one packet', #sent, 1)
check('its id', sent[1].id, 0x029)
check('its bytes', sent[1].data, '\0\0\0\0\5\0\0\0\0\5\2\82')
frames(1)
press_on('Copper Ore  x5')
frames(1)
press_on('Move to Mog Satchel')
check('not two at once', #sent, 1)
frames(1)
check('and says so', shows('Wait a moment'), true)
frames(90)
bags[0][2].count = 4 -- it changed under the list
press_on('Copper Ore  x5')
check('a changed item isn\'t touched', #sent, 1)
frames(30)

-- drop: No first
press_on('Copper Ore  x4')
frames(1, UP) -- (from the first round to the last: Drop)
frames(1, ENTER)
frames(1)
check('drop asks', shows('Drop Copper Ore x4?'), true)
frames(1, ENTER)
frames(1)
check('Enter again is No', #sent, 1)
frames(1, ENTER)
frames(1, DOWN)
frames(1, ENTER)
check('Yes drops it', #sent, 2)
check('its id', sent[2].id, 0x028)
check('its bytes', sent[2].data, '\0\0\0\0\4\0\0\0\0\2\0\0')

-- gear, and what's in use
frames(90)
press_on('Copper Ore  x3')
frames(1)
check('one in the bazaar is left alone', shows('Nothing to do with it here'), true)
press_on('Big Club')
frames(1)
check('too high a level', shows('Equip:'), false)
check('gear goes in a wardrobe', shows('Move to Wardrobe'), true)
frames(1, ESCAPE)
press_on('Club##0:6')
frames(1)
press_on('Equip: sub')
check('equipped by slot', ran_lines[2], '/equip sub "Club"')

-- stacking
frames(1)
bags[0][2].count, bags[0][5].flags = 5, 0
local PLUS = 626
frames(1, PLUS)
frames(1)
check('+ opens the options', shows('Auto sort##') and shows('Order: In the bag') and shows('Game\'s inventory'), true)
frames(1, PLUS)
frames(1)
check('and closes them', shows('Auto sort##'), false)
events.xinput_button({ button = 13, state = 1 })
frames(2)
check('another button doesn\'t', shows('Auto sort##'), false)
events.xinput_button({ button = 14, state = 1 })
frames(2)
check('the controller\'s own does', shows('Auto sort##'), true)
frames(1, ENTER)
frames(1)
check('auto sort stacks', sent[3] and sent[3].id, 0x03A)
check('its bytes', sent[3].data, '\0\0\0\0\0\0\0\0')
check('and sorts by type', shows('By type##order') and shows('Sorted and stacked'), true)
frames(120)
frames(1, PLUS)
frames(1, ENTER)
frames(1)
check('not again for a while', #sent == 3 and shows('Wait a moment'), true)
frames(1, PLUS)
frames(1)
press_on('Order: By type')
frames(1)
check('one that\'s chosen again and again stays', shows('Order: In the bag'), true)
frames(1, ESCAPE)
frames(1)
check('back to the list', shows('Order:') == false and shows('###fullui_bag'), true)

-- the other bags
frames(1, RIGHT)
frames(2)
check('the next bag', shows('Mog Satchel  1/2'), true)
frames(1, RIGHT)
frames(1, RIGHT)
frames(3)
check('the safe can be seen', shows('Mog Safe  1/80') and shows('Copper Ore  x12'), true)
frames(1, PLUS)
frames(1, ENTER)
frames(1)
check('sorted, not stacked', #sent == 3 and shows('Sorted'), true)
frames(1, ENTER)
frames(1)
check('nor changed', shows('Move to'), false)
frames(1, PLUS)
frames(1)
press_on('Game\'s inventory')
frames(10)
check('the game\'s own inventory', screen(), 'screen:menuwind:4')
leave_screen()
frames(40)
check('back to the menu', shows('###fullui_menu'), true)
up = {}
frames(3)
check('gone when the game closes its own', #drawn, 0)

-- macros
up.mcr1pall = true
frames(1)
check('Ctrl\'s bar', shows('Ctrl 1') and shows('Cure'), true)
up = { mcr2long = true }
frames(1)
check('Alt\'s bar', shows('Alt 0') and shows('Warp') and not shows('Cure'), true)
local macros = require('lib.macros')
check('a macro\'s lines', table.concat(macros.lines('ctrl', 1), '|'), '/ma "Cure IV" <stpc>')
up = {}

-- a menu that takes no keys is given back
check('nothing logged so far', table.concat(logs, '\n'), '')
up.menuwind = true
frames(4)
stuck = true
frames(1, MINUS)
frames(150)
check('a stuck menu is shown', hidden.menuwind, nil)
check('and its keys are the game\'s', events.key(0x26, 0), nil)
stuck, up = false, {}
frames(3)
check('hidden again after', hidden.menuwind, true)

-- a template that breaks
up.menuwind = true
break_draw = true
frames(5)
check('a broken one gives it all back', next(hidden), nil)
check('and the keys', events.key(0x26, 0), nil)
check('and says so', chat[#chat]:match('stopped on an error') ~= nil, true)
break_draw = false

check('its command', events.command({ command = '/vanatemplates on' }), true)
frames(4)
check('on again', shows('###fullui_menu'), true)
check('not another\'s', events.command({ command = '/vanatemplatesx' }), nil)
events.command({ command = '/vanatemplates nothing' })
check('a name there isn\'t', chat[#chat]:match('No template called nothing') ~= nil, true)
events.command({ command = '/vanatemplates off' })
check('off gives it all back', next(hidden), nil)

-- the examples, with the template off
local function example(name) events.command({ command = '/vanatemplates example ' .. name }) frames(1) end
events.command({ command = '/vanatemplates example nothing' })
check('the examples are listed', chat[#chat]:match('autosort, gamemenus, menunames, submenus, treasure') ~= nil, true)

sent, clock = {}, clock + 60
pool = { [2] = { item_id = 640, timestamp = 900 }, [5] = { item_id = 4112, timestamp = 800, lot = 700, lot_name = 'Bob' }, [7] = { item_id = 17000, timestamp = 950 } }
lots = { [5] = 312 }
example('treasure')
check('the pool, with its time', shows('Copper Ore') and shows('3:20') and shows('Bob 700') and shows('Lot 312'), true)
check('no buttons on one lotted', shows('Pass##5'), false)
press_on('Pass##2')
check('a pass', sent[1] and sent[1].id, 0x042)
check('its bytes', sent[1].data, '\0\0\0\0\2\0\0\0')
frames(90)
press_on('Lot##7')
check('a lot', sent[2] and sent[2].id == 0x041 and sent[2].data == '\0\0\0\0\7\0\0\0', true)
frames(90)
press_on('Pass all')
frames(1)
check('pass all asks', shows('Pass on 2?') and #sent == 2, true)
press_on('No', true)
frames(1)
check('No doesn\'t', shows('Pass all') and #sent == 2, true)
press_on('Pass all')
frames(1)
press_on('Yes')
frames(1)
check('one at once', #sent, 3)
check('and one to go', shows('1 to go'), true)
frames(30)
check('not within a second', #sent, 3)
frames(60)
check('then the other', #sent, 4)
check('never the one lotted', sent[3].data:byte(5) == 2 and sent[4].data:byte(5) == 7, true)
frames(90)
press_on('Pass all')
frames(1)
press_on('Yes')
frames(1)
pool[7] = { item_id = 17000, timestamp = 990 } -- another one dropped into the slot meanwhile
frames(90)
check('what took its slot isn\'t passed on', #sent, 5)
example('treasure')
check('the same command closes it', shows('###example_treasure'), false)
check('and it isn\'t remembered', saved.data.examples.treasure, nil)

reset_bags()
bags[5] = make_bag(9, { item(640, 1), item(640, 2) })
bags[0][5].flags = 0
sent, clock = {}, clock + 60
example('autosort')
press_on('Stack every bag')
frames(1)
check('the first bag', #sent == 1 and sent[1].id == 0x03A and sent[1].data:byte(5) == 0, true)
frames(90)
check('then the next', #sent == 2 and sent[2].data:byte(5) == 5, true)
frames(90)
check('and no more', #sent, 2)
bags[0], bags[5] = make_bag(30, { item(640, 5), item(640, 12), item(4112), item(4112) }), make_bag(9, {})
clock = clock + 60
frames(1)
press_on('Stack every bag')
frames(60)
check('nothing sent with nothing to stack', #sent == 2 and shows('Nothing to stack'), true)
press_on('By type')
check('usable before the rest', sorted.order[4112] == 1 and sorted.order[640] == 3, true)
frames(1)
press_on('A to Z')
check('by name', sorted.options.within, 'az')
frames(1)
press_on('The game')
check('and the game\'s own', sorted.order, nil)
held = 'vanasort'
frames(1)
press_on('By type')
frames(1)
check('says who has the order', shows('held by vanasort'), true)
held = nil
example('autosort')

ran_lines = {}
example('submenus')
check('the first column alone', shows('Items  >') and not shows('Order  >'), true)
press_on('Items')
frames(1)
press_on('Order')
frames(1)
check('three beside each other', shows('Items  >') and shows('Use  >') and shows('A to Z'), true)
press_on('Use')
frames(1)
check('one made when chosen', shows('Potion x1') and not shows('A to Z'), true)
press_on('Potion')
check('runs it', ran_lines[1], '/item "Potion" <me>')
frames(1)
press_on('Emotes')
frames(1)
press_on('Wave')
check('a command', ran_lines[2], '/wave')
frames(1)
press_on('Treasure')
frames(1)
lots, sent, clock = nil, {}, clock + 60
press_on('Pass all')
frames(2)
check('one that asks first', #sent == 0 and shows('Pass all: choose it again'), true)
press_on('Pass all')
frames(2)
check('then does it', #sent, 1)
example('submenus')
clock = clock + 60
pool = {}
frames(5)

example('gamemenus')
check('the game\'s are hidden', hidden.mgcmenu and hidden.itmsort2 and hidden.sortyn, true)
local shown = { name = 'itmsort2', x = 10, y = 20, w = 100, h = 60, count = 3, closing = false, lines = { { text = 'Manual', x = 12, y = 41, w = 30, h = 12 } }, rows = {
    { id = 1, text = 'Auto', x = 10, y = 20, w = 90, h = 16, cursor = true }, { id = 2, text = '', x = 10, y = 40, w = 90, h = 16 },
    { id = 3, text = 'Back', x = 10, y = 60, w = 90, h = 16, disabled = true }, { id = 4, text = 'Past', x = 10, y = 80, w = 90, h = 16 } } }
watcher.fn({ name = 'itmsort2', what = 'open', window = shown })
frames(1)
check('its rows', shows('Auto##1') and shows('Manual##2') and shows('Back##3'), true)
check('none past the last', shows('Past'), false)
local pressed
local was = vana.gameui.press
local tries = 0
vana.gameui.press = function (name, row) tries = tries + 1 if tries < 3 then return false, 'busy' end pressed = name .. row return true end
press_on('Manual')
frames(4)
check('a click is the game\'s, once it takes it', pressed == 'itmsort22' and tries == 3, true)
vana.gameui.press = was
watcher.fn({ name = 'itmsort2', what = 'close' })
frames(1)
check('gone with the game\'s', #drawn, 0)
example('gamemenus')
check('and given back', hidden.mgcmenu == nil and watcher == nil, true)

-- one that breaks closes itself, and gives back what it hid
example('gamemenus')
break_draw = true
watcher.fn({ name = 'itmsort2', what = 'open', window = shown })
frames(1)
check('a broken example closes', next(hidden) == nil and chat[#chat]:match('gamemenus stopped on an error') ~= nil, true)
break_draw = false

-- the names of what's up
vana.gameui.window = (function (was_window) return function (name)
    if name == 'itmsort2' then return shown end
    return was_window(name)
end end)(vana.gameui.window)
up.itmsort2 = true
example('menunames')
check('a menu\'s name and row', shows('itmsort2  row 1  Auto'), true)
example('menunames')
up.itmsort2 = nil

-- from the template's menu, and through a reload
events.command({ command = '/vanatemplates on' })
up.menuwind = true
frames(4)
ran_lines = {}
press_on('Treasure Pool')
frames(20)
check('from the menu, once it\'s closed', next(up) == nil and ran_lines[1], '/vanatemplates example treasure')
example('treasure')
events.unload()
check('open ones are remembered over a reload', saved.data.examples.treasure, true)
check('so does unloading', next(hidden), nil)

say(('%d checks, %d failed'):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
