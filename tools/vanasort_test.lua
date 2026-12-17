-- VanaSort on its own, no game: luajit tools/vanasort_test.lua [VanaCore's libs\gamedata folder] (from the repository's
-- root). Given the folder, the index is made from VanaCore's real item data too, and the whole addon is run on a made-up vana.
local dir = 'addons/vanacore/vanasort/'
package.path = dir .. '?.lua;' .. package.path
local O = require('order')
local gamedata = arg and arg[1]

local failed, ran = 0, 0
local function check(what, got, want)
    ran = ran + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

-------------------------------------------------------------------------------
-- What an item is
-------------------------------------------------------------------------------

local function kind(row)
    local item = O.classify(row)
    return O.GROUPS[item.group].id
end
check('a storage slip', kind({ type = 27 }), 'slips')
check('a crystal', kind({ type = 8, ah = 35 }), 'crystals')
check('a crystal with no category', kind({ type = 8, ah = 0 }), 'crystals')
check('a cluster', kind({ type = 7, ah = 35 }), 'crystals')
check('a potion', kind({ type = 7, ah = 33 }), 'usable')
check('a dish', kind({ type = 7, ah = 56 }), 'food')
check('a scroll', kind({ type = 7, ah = 28 }), 'scrolls')
check('a ninja tool', kind({ type = 1, ah = 49 }), 'tools')
check('an arrow', kind({ type = 4, slots = 8, ah = 15 }), 'ammo')
check('a quiver', kind({ type = 7, ah = 15 }), 'ammo')
check('bait', kind({ type = 4, slots = 8, ah = 47 }), 'fishing')
check('a sword', kind({ type = 4, slots = 3, ah = 3 }), 'weapons')
check('a helm', kind({ type = 5, slots = 0x10, ah = 17 }), 'armor')
check('a ring', kind({ type = 5, slots = 0x6000, ah = 25 }), 'accessories')
check('a row of armor with no slot', kind({ type = 5 }), 'other')
check('an ore', kind({ type = 1, ah = 38 }), 'materials')
check('a bed', kind({ type = 10, ah = 34 }), 'furnishings')
check('an empty row', kind({}), 'other')

local ring = O.classify({ type = 5, slots = 0x6000, flags = 0xC000, level = 99, item_level = 119, ah = 25 })
check('a ring\'s slot', O.SLOTS[ring.slot], 'Rings')
check('rare and ex', O.RARITIES[ring.rarity], 'Rare/Ex')
check('its item level', ring.level, 119)
check('rare', O.classify({ flags = 0x8000 }).rarity, 2)
check('ex', O.classify({ flags = 0x4000 }).rarity, 3)
check('neither', O.classify({ flags = 4 }).rarity, 4)

-------------------------------------------------------------------------------
-- The ranks
-------------------------------------------------------------------------------

local rows = {
    [1] = { type = 4, slots = 1, level = 10, ah = 3 },                 -- a low sword
    [2] = { type = 4, slots = 1, level = 75, flags = 0xC000, ah = 3 }, -- a high one, rare and ex
    [3] = { type = 5, slots = 0x10, level = 75, ah = 17 },             -- a helm
    [4] = { type = 7, ah = 33 },                                       -- a potion
    [5] = { type = 7, ah = 33, flags = 0x8000 },                       -- a rare one
    [6] = { type = 27, flags = 0xC000 },                               -- a slip
}
local names = { 'Wax Sword', 'Excalibur', 'Iron Mask', 'Potion', 'Elixir', 'Storage Slip 01' }
local items = {}
for id, row in pairs(rows) do items[id] = O.classify(row) end
local function order(choice, by_name)
    local slots = {}
    for id = 1, 7 do slots[id] = { id = id, count = 1 } end -- (7 isn't in the index)
    local out = {}
    for i, slot in ipairs(O.sorted(slots, O.ranks(items, choice), names, by_name)) do out[i] = slot.id end
    return table.concat(out, ' ')
end
check('by type, level', order({ first = 'type', second = 'level' }, true), '6 5 4 2 1 3 7')
check('by type, level, the game\'s order', order({ first = 'type', second = 'level' }, false), '6 4 5 2 1 3 7')
check('by type, low to high', order({ first = 'type', second = 'level_up' }, true), '6 5 4 1 2 3 7')
check('armor first', order({ first = 'type', second = 'none', groups = { 'armor' } }, true), '3 6 5 4 2 1 7')
check('by slot', order({ first = 'slot', second = 'none' }, true), '2 1 3 5 4 6 7')
check('by rarity', order({ first = 'rarity', second = 'none' }, true), '2 6 5 3 4 1 7')
check('by level, then type', order({ first = 'level', second = 'type' }, true), '2 3 1 6 5 4 7')
check('by ah', order({ first = 'ah', second = 'none' }, true), '2 1 3 5 4 6 7')
check('by name', order({ first = 'name', second = 'none' }, true), '5 2 3 4 6 1 7')

check('a saved order short of some, with one twice and one unknown',
    table.concat(O.group_list({ 'other', 'food', 'other', 'nonsense' }), ' ', 1, 4), 'other food slips crystals')
check('every group in it once', #O.group_list({ 'other', 'food', 'other', 'nonsense' }), #O.GROUPS)
check('a saved order that is not a table', #O.group_list('x'), #O.GROUPS)

-------------------------------------------------------------------------------
-- The player's own categories
-------------------------------------------------------------------------------

local C = require('categories')
do
    local list = C.clean({
        { id = 'own_3', name = '  Raid\tgear ', items = { 1, 4, 'x', 1, 2.5, 70000, 9 } }, { id = 'own_3', name = 'twice', items = { 5 } },
        { id = 'weapons', name = 'a type', items = {} }, 'x', { id = 'own_7', items = { 4, 3 } }, { id = 'own_8', name = 'bare' },
    })
    check('only those that are categories', #list, 3)
    check('a name trimmed', list[1].name, 'Raid gear')
    check('its items, once each', table.concat(list[1].items, ' '), '1 4 9')
    check('one in two is the first\'s', table.concat(list[2].items, ' '), '3')
    check('one with no name', list[2].name, 'My category')
    check('and no items', #list[3].items, 0)
    check('settings that are not a list', #C.clean('x'), 0)
    table.remove(list, 3)
    local new = C.add(list)
    check('a new one\'s id is its own', new.id, 'own_8')
    check('and its name', new.name, 'My category 2')
    check('a blank name is not taken', C.rename(new, '  ') or new.name, 'My category 2')
    check('a name is', C.rename(new, ' Junk ') and new.name, 'Junk')
    check('an item put in', C.put(list, 6, new), true)
    check('again', C.put(list, 6, new), false)
    check('moved from another', C.put(list, 1, new) and table.concat(list[1].items, ' ') .. ', ' .. table.concat(new.items, ' '), '4 9, 6 1')
    check('taken out', C.put(list, 6, nil) and table.concat(new.items, ' '), '1')
    check('one in none taken out', C.put(list, 6, nil), false)
    C.remove(list, new)
    check('removed', #list, 2)
    while C.add(list) ~= nil do end
    check('no more than there can be', #list, C.MOST)

    -- the ranks: 1 the low sword, 4 the potion, 9 isn't in the index
    local own = C.clean({ { id = 'own_1', name = 'A', items = { 1, 4, 9 } }, { id = 'own_2', name = 'B', items = { 3 } } })
    local page = {}
    page.groups, page.GROUP = C.with_types(own, O.GROUPS)
    check('the types with the categories', #page.groups, #O.GROUPS + 2)
    local function own_order(choice)
        choice.own, choice.of = C.by_item(own), page
        local ranks, slots, out = O.ranks(items, choice), {}, {}
        for i, id in ipairs({ 1, 2, 3, 4, 5, 6, 9 }) do slots[i] = { id = id, count = 1 } end
        for i, slot in ipairs(O.sorted(slots, ranks, names, true)) do out[i] = slot.id end
        return table.concat(out, ' ')
    end
    check('a category not placed yet goes after the types', own_order({ first = 'type', second = 'level' }), '6 5 2 1 9 4 3')
    check('first, by what is left of the choice', own_order({ first = 'type', second = 'level', groups = { 'own_1' } }), '1 9 4 6 5 2 3')
    check('between two types', own_order({ first = 'type', second = 'level', groups = { 'slips', 'own_2', 'usable', 'own_1' } }), '6 3 5 1 9 4 2')
    check('by anything else they come first', own_order({ first = 'level', second = 'none' }), '1 9 4 3 2 5 6')
    check('in their own order', own_order({ first = 'level', second = 'none', groups = { 'own_2', 'food', 'own_1' } }), '3 1 9 4 2 5 6')
    check('by name too', own_order({ first = 'name', second = 'none' }), '9 4 1 3 5 2 6')
    check('some of an order put in another', table.concat(O.merged({ 'a', 'b', 'c', 'd', 'e' }, { 'e', 'b' }), ' '), 'a e c d b')

    local found = { [1] = 'Fire Crystal', [2] = 'Crystal Ring', [3] = 'crystal ring', [4] = 'Potion', [5] = 'Crystal Bow' }
    check('a search: what starts with it first', table.concat(C.find(found, ' CRYSTAL', 10), ' '), '5 2 3 1')
    check('no more than asked', #C.find(found, 'crystal', 2), 2)
    check('but how many there are', select(2, C.find(found, 'crystal', 2)), 4)
    check('not by a pattern', #C.find(found, 'c.y', 10), 0)
    check('nor by one letter', #C.find(found, 'c', 10), 0)
end

-------------------------------------------------------------------------------
-- The whole addon, on a made-up vana and ImGui
-------------------------------------------------------------------------------

if gamedata ~= nil then
    -- the game's bits, for ids given
    local function bits(size, list)
        local bytes = {}
        for i = 1, size do bytes[i] = 0 end
        for _, id in ipairs(list) do
            local at = math.floor(id / 8) + 1
            bytes[at] = bytes[at] + 2 ^ (id % 8)
        end
        for i = 1, size do bytes[i] = string.char(bytes[i]) end
        return table.concat(bytes)
    end
    local item_rows = dofile(gamedata .. '/manifest.lua').tables.items.rows
    local events, chat, logs, files, tasks = {}, {}, {}, {}, {}
    local saved = {}
    local bag = { capacity = 81 }
    for i, id in ipairs({ 4112, 29312, 13000, 14000, 4096, 5000, 17299, 1200, 512 }) do bag[i] = { id = id, count = i } end
    local given, options, holder = nil, nil, nil
    local orders, player = {}, { main_job = 3, main_job_level = 75, sub_job = 4, sub_job_level = 37 } -- WHM/BLM
    -- Cure, Cure V, Protect, Fire, Fire III (a BLM's 62), Dia; Shantotto, Kupipi, Trion, Tenzen, Joachim, Najelith
    local spells = bits(128, { 1, 5, 43, 144, 146, 23, 896, 898, 905, 908, 911, 929 })
    local function ranked(list) -- what vana.sort.magic and .abilities do
        return function (order)
            orders[list] = order
            if order ~= nil and holder ~= nil then return false, 'held by ' .. holder end
            return true
        end
    end
    -- ImGui: numbers where the addon wants numbers, nothing drawn; `mouse` is where the pointer is, `held` the item pressed
    local mouse, held, down, pressed = { 0, 0 }, nil, false, nil
    local cursor, item = { 0, 0 }, nil
    local frame, key_down = 0, nil
    local popup, right, typed = nil, nil, {} -- the popup that's open, the item the right button is let go on, and what's typed by field
    local drawlist = setmetatable({}, { __index = function () return function () end end })
    local font = { GetFontBaked = function () return nil end }
    local imgui = setmetatable({
        GetIO = function () return { DeltaTime = 0.1, DisplaySize = { x = 1920, y = 1080 } } end, GetTime = function () return 1 end, GetFont = function () return font end,
        AddFontFromFileTTF = function () return font end,
        CalcTextSize = function (s) return #s * 7, 14 end, GetWindowDrawList = function () return drawlist end,
        GetWindowPos = function () return 100, 100 end, GetWindowSize = function () return 640, 590 end,
        GetMousePos = function () return mouse[1], mouse[2] end, IsMouseDown = function () return down end,
        IsMouseDragging = function () return down end, SetCursorScreenPos = function (p) cursor = p end,
        GetCursorScreenPos = function () return cursor[1], cursor[2] end, GetItemRectMin = function () return 0, 0 end,
        InvisibleButton = function (key) item = { key = key, x = cursor[1], y = cursor[2] } return key == pressed end,
        IsItemHovered = function () return right ~= nil and item ~= nil and item.key == right end,
        IsMouseReleased = function (button) return button == 1 and right ~= nil end,
        OpenPopup = function (id) popup = id end, CloseCurrentPopup = function () popup = nil end,
        InputTextWithHint = function (id, _, buf)
            item = { key = id, x = 0, y = 0 }
            if typed[id] ~= nil then buf[1], typed[id] = typed[id], nil end
            return false
        end, IsItemActive = function () return item ~= nil and item.key == held end,
        GetFrameCount = function () return frame end, GetScrollY = function () return 0 end, GetItemRectSize = function () return 100, 24 end,
        IsWindowFocused = function () return true end, IsKeyPressed = function (key) return key == key_down end,
        IsItemFocused = function () return false end, IsItemDeactivated = function () return false end,
        Begin = function () return true end, BeginChild = function () return true end, BeginPopup = function (id) return popup == id end,
    }, { __index = function () return function () end end })
    local function noop() end
    _G.addon = {}
    _G.vana = {
        imgui = imgui, log = function (line) logs[#logs + 1] = line end,
        paths = { addon = 'nowhere', addons = 'root' },
        fs = { exists = function () return false end },
        config = { get = function (_, name) return name == 'close.escape' and '1' or nil end },
        time = { clock = os.clock }, ui = { screen = function () return 1920, 1080 end },
        chat = { write = function (line) chat[#chat + 1] = line end },
        events = { on = function (name, fn) events[name] = fn end },
        tasks = { once = function (_, fn, ...) tasks[#tasks + 1] = { coroutine.create(fn), ... } end },
        game = {
            container = function () return bag end, player = function () return player end, spells = function () return spells end,
            -- Benediction, Elemental Seal, Hexa Strike, and a trait
            abilities = function () return bits(224, { 512 + 18, 512 + 75, 168, 1536 + 1 }) end,
        },
        gamedata = setmetatable({ tables = function () return dofile(gamedata .. '/manifest.lua').tables end }, {
            __index = function (t, name)
                if dofile(gamedata .. '/manifest.lua').tables[name] == nil then return nil end
                t[name] = dofile(gamedata .. '/' .. name .. '.lua')
                return t[name]
            end,
        }),
        ashita = { object = noop },
        settings = {
            register = function (o) saved.data = saved.data or o.defaults saved.defaults = o.defaults saved.save = function () return true end return saved end,
            read = function (name) return files[name] end, write = function (name, text) files[name] = text return true end,
        },
        sort = {
            items = function (ranks, o)
                given, options = ranks, o
                if ranks ~= nil and holder ~= nil then return false, 'held by ' .. holder end
                return true
            end,
            magic = ranked('magic'), abilities = ranked('abilities'),
            menu = function (order, o)
                orders.menu, orders.hide = order, o and o.hide
                if order ~= nil and holder ~= nil then return false, 'held by ' .. holder end
                return true
            end,
            action = function (order, o)
                orders.action, orders.action_hide = order, o and o.hide
                if order ~= nil and holder ~= nil then return false, 'held by ' .. holder end
                return true
            end,
            menu_items = function ()
                return {}, { { id = 'button:hello world', name = 'Hello World' }, { id = 'addon:vanasort', name = 'VanaSort' } }
            end,
            action_items = function ()
                return {}, { { id = 'button:warp', name = 'Warp' }, { id = 'addon:other', name = 'Other' } }
            end,
            held = function () return holder or (given ~= nil and 'vanasort' or nil) end,
        },
    }
    coroutine.sleepf = coroutine.yield
    local real_loadfile = loadfile
    _G.loadfile = function (path)
        local part = path:match('items_(%d+)%.lua$')
        return real_loadfile(gamedata .. '/items_' .. part .. '.lua')
    end
    local function run_tasks()
        for _, task in ipairs(tasks) do
            while coroutine.status(task[1]) ~= 'dead' do
                local ok, err = coroutine.resume(task[1], unpack(task, 2))
                if not ok then error(err, 0) end
            end
        end
        tasks = {}
    end
    local function start()
        for _, name in ipairs({ 'ui', 'gfx', 'order', 'items', 'lists', 'trusts', 'mainmenu', 'categories', 'catviews', 'views', 'icon' }) do package.loaded[name] = nil end
        dofile(dir .. 'vanasort.lua')
        events.load()
    end
    local function frames(n) for _ = 1, n do frame = frame + 1 events.present() end end
    local function command(line) return events.command({ command = line }) end

    start()
    command('/vanasort')
    frames(3) -- (the window before the index is ready)
    local at = os.clock()
    run_tasks()
    print(('the index made in %.2f s'):format(os.clock() - at))
    check('ranks handed over', type(given), 'table')
    check('A to Z within a rank', options and options.within, 'az')
    local count, lowest, highest = 0, math.huge, 0
    for id, rank in pairs(given or {}) do
        count = count + 1
        lowest, highest = math.min(lowest, rank), math.max(highest, rank)
        if id < 0 or id > 65535 or rank % 1 ~= 0 then check('an id and rank VanaCore takes', id .. '=' .. rank, '') end
    end
    check('every item ranked', count, item_rows)
    check('from 1', lowest, 1)
    check('no rank past 65535', highest <= 65535, true)
    frames(10)
    check('the window drew', #logs, 0)
    for _, line in ipairs(logs) do print(line) end

    -- minimised to its icon: kept in the settings, drawn while the window is shut, and a click on it opens the window
    command('/vanasort mini')
    check('minimised', saved.data.mini, true)
    frames(10)
    check('the icon drew', #logs, 0)
    local hovered_was = vana.imgui.IsItemHovered
    rawset(vana.imgui, 'IsItemHovered', function () return true end)
    rawset(vana.imgui, 'IsMouseClicked', function () return true end)
    frames(2) -- (pressed, then let go where it was pressed)
    rawset(vana.imgui, 'IsItemHovered', hovered_was)
    rawset(vana.imgui, 'IsMouseClicked', nil)
    check('a click on the icon opens the window', saved.data.mini, false)
    command('/vanasort mini')
    command('/vanasort')
    check('/vanasort from the icon opens the window', saved.data.mini, false)
    command('/vanasort')
    frames(10)
    check('the window and the icon drew', #logs, 0)

    -- a real bag: slips, crystals, medicines, scrolls, ammunition, armor by level, the rest
    local function listed()
        local index = require('items')
        local out, slots = {}, {}
        for i = 1, 9 do slots[i] = bag[i] end
        for i, slot in ipairs(O.sorted(slots, given, index.names, true)) do out[i] = index.names[slot.id] end
        return table.concat(out, ', ')
    end
    check('the bag by type', listed(), "Storage Slip 01, Fire Crystal, Potion, Knight's Minne IV, Astragalos, Praeda Sabatons, Silk Mitts +1, Eastern Pottery, New Linkshell")

    -- the second time, from the file
    local first = given
    start()
    at = os.clock()
    run_tasks()
    print(('the index read back in %.2f s (%d KB)'):format(os.clock() - at, #files['items.txt'] / 1024))
    local same = true
    for id, rank in pairs(first) do same = same and given[id] == rank end
    check('the same ranks from the file', same, true)
    files['items.txt'] = files['items.txt']:sub(1, -5000)
    start()
    run_tasks()
    count = 0
    for _ in pairs(given) do count = count + 1 end
    check('a file cut short is made again', count, item_rows)

    -- a VanaCore with retail's data: vana.gamedata.part is asked, and the file made from the other data isn't used
    local tables_of = vana.gamedata.tables
    rawset(vana.gamedata, 'tables', function ()
        local tables = tables_of()
        tables.items.data = 'retail'
        return tables
    end)
    rawset(vana.gamedata, 'part', function (_, part)
        local part_rows = dofile(gamedata .. '/items_' .. part .. '.lua')
        if part == 1 then part_rows[4112].name = 'Retail Potion' end
        return part_rows
    end)
    start()
    run_tasks()
    check('retail\'s data', require('items').names[4112], 'Retail Potion')
    rawset(vana.gamedata, 'tables', tables_of)
    rawset(vana.gamedata, 'part', nil)
    start()
    run_tasks()
    check('and back', require('items').names[4112], 'Potion')

    -- the player's own game's records: for each item in a bag as it loads, and for one that comes in. Ids nothing has, and
    -- some the server has under another name or at another level
    local client = {
        [64000] = { name = 'Telopanos Grip', type = 4, slots = 2, flags = 63552, level = 99, item_level = 0 },
        [64001] = { name = 'Telopanos Knuckles', type = 4, slots = 1, flags = 63552, level = 99, item_level = 119 },
        [4112] = { name = 'Not a Potion', type = 5, slots = 0x10, flags = 0, level = 50, item_level = 0 },
        [13000] = { name = 'x', type = 5, slots = 0x10, flags = 0, level = 61, item_level = 0 }, -- (its own name, put in below)
        [64002] = { name = '.', type = 0, slots = 0, flags = 0, level = 0, item_level = 0 },
    }
    local lookups = 0
    local function with_client()
        start()
        require('items').client_row = function (id) lookups = lookups + 1 return client[id] end
    end
    local function arrives(packet, id)
        local word = string.char(id % 256, math.floor(id / 256))
        events.packet_in({ id = packet, data = (packet == 0x01F and ('\0'):rep(8) or ('\0'):rep(12)) .. word .. ('\0'):rep(8) })
    end
    local index_file = files['items.txt']
    local last = bag[9]
    bag[9] = { id = 64000, count = 1 }
    client[13000].name = require('items').names[13000]
    local category = require('items').items[13000].ah
    with_client()
    arrives(0x020, 64000)
    check('nothing is asked before the index is there', #tasks, 2)
    run_tasks()
    check('a new item in a bag is known', require('items').names[64000], 'Telopanos Grip')
    check('each in the bag is asked for once', lookups, 9)
    check('another item under the id: its name', require('items').names[4112], 'Not a Potion')
    check('its type', O.heading(require('items').items[4112], 'type'), 'Armor')
    check('and no category of the other\'s', require('items').items[4112].ah, 0)
    check('the same item at another level', require('items').items[13000].level, 61)
    check('keeps its category', require('items').items[13000].ah, category)
    check('under weapons', O.heading(require('items').items[64000], 'type'), 'Weapons')
    check('and ranked', given[64000] ~= nil and given[64000] < given[512], true)
    check('not written to the file', files['items.txt'], index_file)
    arrives(0x01F, 64001)
    arrives(0x020, 64001)
    arrives(0x020, 64002)
    arrives(0x020, 64000)
    arrives(0x020, 4096)
    arrives(0x020, 4112)
    events.packet_in({ id = 0x020, data = 'short' })
    events.packet_in({ id = 0x00E, data = ('x'):rep(40) })
    check('what comes in together is looked up together', #tasks, 1)
    at = os.clock()
    run_tasks()
    print(('a new item ranked in %.3f s'):format(os.clock() - at))
    check('one that comes in is known', require('items').names[64001], 'Telopanos Knuckles')
    check('its item level', require('items').items[64001].level, 119)
    check('and ranked by it, before the grip', given[64001] < given[64000], true)
    check('a blank record is not an item', given[64002], nil)
    arrives(0x020, 64002)
    check('and is not asked for again', #tasks, 0)
    require('items').client_row = function () error('no resources') end
    arrives(0x020, 64003)
    run_tasks()
    check('a lookup that fails is logged', #logs, 1)
    arrives(0x020, 64003)
    check('once', #tasks, 0)
    logs = {}
    bag[9] = last
    start()
    run_tasks()

    -- the window: an arrow, a drag
    command('/vanasort')
    frames(5)
    pressed = '##vs_items_group_down_slips'
    frames(1)
    pressed = nil
    check('an arrow moves a type down', table.concat(saved.data.items.groups, ' ', 1, 3), 'crystals slips usable')
    held, down = '##vs_items_group_other', true
    mouse = { 200, 0 }
    frames(2)
    check('a drag is kept only when let go', saved.data.items.groups[1], 'crystals')
    held, down = nil, false
    frames(1)
    check('a drag moves a type to the top', table.concat(saved.data.items.groups, ' ', 1, 3), 'other crystals slips')
    check('and the bag follows', listed():match('^[^,]+'), 'Eastern Pottery')

    -- a dropdown: opened, a row of its list picked, and Escape
    local function press(key)
        pressed = key
        frames(1)
        pressed = nil
    end
    local G = require('gfx')
    press('##vs_items_first')
    check('the dropdown opens', G.picking(), true)
    press('##vanasort_pick_3')
    frames(1)
    check('its pick is taken', saved.data.items.first, 'rarity')
    check('and it shuts', G.picking(), false)
    press('##vs_items_first')
    key_down = 526
    frames(1)
    key_down = nil
    check('Escape shuts the list', G.picking(), false)
    press('##vs_items_view')
    check('but not the window', G.picking(), true)
    press('##vanasort_pick_2')
    frames(1)
    check('another bag in the preview', saved.data.items.view, 1)
    press('##vs_items_last2')
    check('the game\'s order within a rank', options.within, 'game')
    press('##vs_items_last1')
    press('##vs_items_on')
    check('the switch lets go', given, nil)
    press('##vs_items_on')
    check('and takes it again', type(given), 'table')
    -- Sort now: a VanaCore without it, nothing open, a list open
    press('##vanasort_now')
    command('/vanasort now')
    check('a VanaCore without sort.now', chat[#chat]:match("can't sort an open list") ~= nil, true)
    local open, sorted = false, 0
    vana.sort.now = function () sorted = sorted + 1 return open end
    command('/sort now')
    check('nothing open', chat[#chat]:match('Nothing to sort') ~= nil, true)
    open = true
    press('##vanasort_now')
    check('the button sorts', sorted, 2)
    command('/vanasort now')
    check('and the command', chat[#chat], '[VanaSort] Sorted.')
    press('##vanasort_close')
    frames(60)
    press('##vs_items_first')
    check('the X shuts the window', G.picking(), false)
    command('/vanasort')
    frames(3)
    key_down = 526
    frames(1)
    key_down = nil
    frames(60)
    press('##vs_items_first')
    check('and so does Escape', G.picking(), false)
    command('/vanasort')
    frames(3)

    -- the player's own categories. The bag: Potion, Praeda Sabatons, Silk Mitts +1, ..., its preview as listed() has it
    local function row_of(name) -- an item's row in the preview
        local at = 0
        for each in (listed() .. ', '):gmatch('(.-), ') do
            at = at + 1
            if each == name then return '##vs_item_' .. at end
        end
    end
    local function right_click(key)
        right = key
        frames(1)
        right = nil
        frames(1)
    end
    local function settle() frames(12) end -- (the preview is made again)
    command('/vanasort items by type')
    command('/vanasort items then level')
    settle()
    local types_before = #saved.data.items.groups
    right_click(row_of('Potion'))
    check('the right button opens an item\'s menu', popup, '##vs_menu')
    key_down = 526
    frames(1)
    key_down = nil
    frames(1)
    check('Escape shuts it', popup, nil)
    frames(60)
    check('and not the window', select(2, pcall(function () press('##vs_items_view') return G.picking() end)), true)
    G.close_picker()
    right_click(row_of('Potion'))
    press('##vs_menu_new')
    check('the menu shuts with its pick', popup, nil)
    local own = saved.data.items.own
    check('a new category', #own, 1)
    check('with the item in it', own[1].items[1], 4112)
    check('first of the types', saved.data.items.groups[1], own[1].id)
    check('and the types are all still there', #saved.data.items.groups, types_before + 1)
    check('so the bag starts with it', listed():match('^[^,]+'), 'Potion')
    frames(2)
    typed['##vs_own_name_' .. own[1].id] = 'Raid gear'
    frames(2)
    check('its name is typed', own[1].name, 'Raid gear')
    typed['##vs_own_name_' .. own[1].id] = '   '
    frames(2)
    check('a blank one is not taken', own[1].name, 'Raid gear')
    typed['##vs_own_find_' .. own[1].id] = 'silk mitts +1'
    frames(2)
    press('##vs_own_found_14000')
    check('a search adds one', table.concat(own[1].items, ' '), '4112 14000')
    press('##vs_own_found_14000')
    check('and takes it out', table.concat(own[1].items, ' '), '4112')
    press('##vs_own_found_14000')
    typed['##vs_own_find_' .. own[1].id] = 'zzzzzz'
    frames(2)
    typed['##vs_own_find_' .. own[1].id] = ''
    frames(2)
    check('the bag follows', listed():match('^[^,]+, [^,]+'), 'Silk Mitts +1, Potion')
    press('##vs_own_out_4112')
    check('one taken out in the list', table.concat(own[1].items, ' '), '14000')
    key_down = 526
    frames(1)
    key_down = nil
    frames(60)
    press('##vs_items_new')
    check('Escape goes back to the list, and a second is made', #own, 2)
    check('an empty one has a name', own[2].name, 'My category')
    press('##vs_own_back')
    settle()
    check('newest first', table.concat(saved.data.items.groups, ' ', 1, 2), own[2].id .. ' ' .. own[1].id)
    press('##vs_items_group_down_' .. own[2].id)
    check('an arrow moves one', table.concat(saved.data.items.groups, ' ', 1, 2), own[1].id .. ' ' .. own[2].id)
    press(row_of('Potion'))
    frames(1)
    press('##vs_menu_' .. own[2].id)
    check('the left button opens the menu too, and a category takes the item', table.concat(own[2].items, ' '), '4112')
    frames(1)
    held, down, mouse = '##vs_items_group_' .. own[1].id, true, { 200, 5000 }
    frames(2)
    held, down = nil, false
    frames(1)
    check('dragged to the end', saved.data.items.groups[#saved.data.items.groups], own[1].id)
    check('its items go with it', listed():match('[^,]+$'), ' Silk Mitts +1')

    -- by anything but type: above everything, in their own order
    command('/vanasort items by name')
    settle()
    check('by name, the categories first', listed():match('^[^,]+, [^,]+, [^,]+'), 'Potion, Silk Mitts +1, Astragalos')
    press('##vs_items_own_down_' .. own[2].id)
    check('put in order there', listed():match('^[^,]+, [^,]+, [^,]+'), 'Silk Mitts +1, Potion, Astragalos')
    check('the types keep their places', #saved.data.items.groups, types_before + 2)
    command('/vanasort items by rarity')
    command('/vanasort items then type')
    settle()
    local slips = saved.data.items.groups
    held, down, mouse = '##vs_items_own_' .. own[2].id, true, { 200, 0 }
    frames(2)
    held, down = nil, false
    frames(1)
    check('a drag there', listed():match('^[^,]+, [^,]+'), 'Potion, Silk Mitts +1')
    check('moves no type', #saved.data.items.groups, #slips)

    -- edited, emptied, deleted; and the same after a load
    press('##vs_items_own_edit_' .. own[2].id)
    frames(1)
    press('##vs_own_delete')
    check('a full one is asked about first', #own, 2)
    press('##vs_own_delete')
    check('and deleted by the second press', #own, 1)
    check('it leaves the types\' order', #saved.data.items.groups, types_before + 1)
    command('/vanasort items by type')
    settle()
    check('its item is back in its type', listed():match('Storage Slip 01, Potion, Knight') ~= nil, true) -- (the types as moved above)
    local before = listed()
    start()
    run_tasks()
    check('the same after a load', listed(), before)
    own = saved.data.items.own
    check('with the category', own[1].name, 'Raid gear')
    command('/vanasort')
    settle()
    G = require('gfx')
    right_click(row_of('Silk Mitts +1'))
    press('##vs_menu_out')
    check('the menu takes one out', #own[1].items, 0)
    press('##vs_items_group_edit_' .. own[1].id)
    frames(1)
    press('##vs_own_delete')
    check('an empty one goes at once', #own, 0)
    frames(2)
    check('nothing went wrong in any of it', #logs, 0)
    for _, line in ipairs(logs) do print(line) end
    command('/vanasort items then type')
    command('/vanasort items by rarity')

    -- the commands
    command('/vanasort items by level')
    check('by level: a second key the same goes', saved.data.items.second, 'none')
    command('/sort items by name')
    frames(2)
    check('by name', listed():match('^[^,]+'), 'Astragalos')
    command('/vanasort items by nonsense')
    check('not a known order', saved.data.items.first, 'name')
    command('/vanasort items off')
    check('off lets go', given, nil)
    holder = 'othersort'
    command('/vanasort items on')
    check('held by another', chat[#chat]:match('The othersort addon') ~= nil, true)
    frames(2)
    check('another addon\'s command', command('/other'), false)
    check('nor one that starts the same', command('/sorting'), false)
    -- magic and trusts: one table for both, only what's on in it
    holder = nil
    local lists, G2 = require('lists'), require('gfx')
    local function names_of(page, view, ranks, levels)
        local out = {}
        for i, entry in ipairs(lists.known(lists.PAGES[page], view, ranks, page == 'abilities' and vana.game.abilities() or spells, { 3, 4 }, levels)) do
            out[i] = entry.name
        end
        return table.concat(out, ', ')
    end
    check('magic is left alone until it is switched on', orders.magic, nil)
    command('/vanasort trusts on')
    check('trusts by role', names_of('trusts', nil, orders.magic), 'Trion, Kupipi, Joachim, Tenzen, Najelith, Shantotto')
    check('and magic unranked', orders.magic[1], nil)
    command('/vanasort magic on')
    check('magic by skill, then its level for the job', names_of('magic', 'all', orders.magic), 'Cure, Cure V, Protect, Dia, Fire, Fire III')
    check('only what the jobs can cast', names_of('magic', 'all', orders.magic, { 75, 37 }), 'Cure, Cure V, Protect, Dia, Fire')
    check('one kind of it', names_of('magic', 'black', orders.magic), 'Fire, Fire III')
    check('with the trusts still there', orders.magic[905] ~= nil, true)
    command('/vanasort trusts off')
    check('trusts off: out of the table', orders.magic[905], nil)
    command('/vanasort magic by mp_down')
    check('by MP', names_of('magic', 'all', orders.magic):match('^[^,]+'), 'Cure V')
    command('/vanasort magic by name')
    check('by name', names_of('magic', 'all', orders.magic), 'Cure, Cure V, Dia, Fire, Fire III, Protect')
    command('/vanasort magic off')
    check('both off: let go', orders.magic, nil)
    command('/vanasort trusts by job')
    check('it says the order, and that it is off', chat[#chat], '[VanaSort] Trusts (off): Job, then A to Z.')
    command('/vanasort trusts by newest')
    command('/vanasort trusts on')
    check('newest first', names_of('trusts', nil, orders.magic):match('^[^,]+'), 'Najelith')
    command('/vanasort magic orders')
    check('the orders listed', chat[#chat]:match('skill, element, level') ~= nil, true)

    -- every spell and ability has a rank VanaCore takes
    command('/vanasort magic on')
    command('/vanasort abilities on')
    for _, list in ipairs({ 'magic', 'abilities' }) do
        local bad = 0
        for id, rank in pairs(orders[list]) do
            if id < 0 or id > 65535 or id % 1 ~= 0 or rank < 1 or rank > 65535 or rank % 1 ~= 0 then bad = bad + 1 end
        end
        check(list .. ': ids and ranks', bad, 0)
    end

    -- abilities: the main job's, then the support job's; a job change makes the order again
    check('abilities by job', names_of('abilities', 'ability', orders.abilities), 'Benediction, Elemental Seal')
    check('a weapon skill', names_of('abilities', 'weapon', orders.abilities), 'Hexa Strike')
    player = { main_job = 4, main_job_level = 75, sub_job = 3, sub_job_level = 37 }
    events.job_change()
    check('the other way round after a job change', names_of('abilities', 'ability', orders.abilities), 'Elemental Seal, Benediction')

    -- the main menu
    local M = require('mainmenu')
    check('the main menu is left alone until it is switched on', orders.menu, nil)
    command('/vanasort menu on')
    check('the game\'s order', table.concat(orders.menu, ' ', 1, 5), 'status equipment magic items synthesis')
    check('all 24', #orders.menu, 24)
    command('/vanasort menu by name')
    check('A to Z', table.concat(orders.menu, ' ', 1, 3), 'abilities communication config')
    command('/vanasort menu hide help_desk')
    check('one hidden', table.concat(orders.hide, ' '), 'help_desk')
    command('/vanasort menu show help_desk')
    check('and back', #orders.hide, 0)
    command('/vanasort menu hide nonsense')
    check('not a button', chat[#chat]:match('the buttons: status') ~= nil, true)
    for i = 1, M.GAME do command('/vanasort menu hide ' .. M.BUTTONS[i].id) end
    check('the last one stays', #orders.hide, 23)
    check('and it says so', chat[#chat], '[VanaSort] one button has to stay.')

    -- its page: shown again, dragged, stepped and switched off
    command('/vanasort menu')
    frames(5)
    for i = 1, M.GAME do command('/vanasort menu show ' .. M.BUTTONS[i].id) end
    check('shown again', #orders.hide, 0)
    check('no Show all button', #logs, 0)
    press('##vs_menu_first')
    press('##vanasort_pick_1')
    frames(1)
    check('the game\'s order again', orders.menu[1], 'status')
    held, down, mouse = '##vs_menu_log_out', true, { 450, 0 }
    frames(2)
    check('nothing is changed while it is held', orders.menu[1], 'status')
    held, down = nil, false
    frames(1)
    check('a drag moves a button to the top', table.concat(orders.menu, ' ', 1, 3), 'log_out status equipment')
    check('and the order is the player\'s own', saved.data.menu.first, 'own')
    press('##vs_menu_down_log_out')
    check('an arrow moves it down', table.concat(orders.menu, ' ', 1, 3), 'status log_out equipment')
    press('##vs_menu_show_log_out')
    check('its switch hides it', table.concat(orders.hide, ' '), 'log_out')
    press('##vs_menu_show_log_out')
    check('and shows it', #orders.hide, 0)

    -- the Settings page (the gear): it draws, a picture and the background switch change the icon, and VanaSort's own
    -- main menu button goes into the game's menu and among the buttons of the Main Menu tab, by vana.sort.menu's name
    press('##vanasort_settings')
    frames(3)
    check('the settings page drew', #logs, 0)
    press('##vs_icon_star')
    check('a picture', saved.data.icon.glyph, 'star')
    press('##vs_icon_bg')
    check('no background', saved.data.icon.bg, false)
    local added = {}
    rawset(vana, 'gameui', {
        elements = function () return { { id = 'main_menu', actions = { 'add' } } } end,
        add = function (menu, label) added[menu] = label return true end,
        remove = function (menu) added[menu] = nil return true end,
    })
    rawset(vana.sort, 'menu_extras', 8)
    press('##vs_main_button')
    check('VanaSort in the main menu', added.main_menu, 'VanaSort')
    check('placed among the buttons', orders.menu[#orders.menu], 'addon:vanasort')
    check('the player\'s own button among them too', table.concat(orders.menu, ' '):find('button:hello world', 1, true) ~= nil, true)
    frames(3)
    check('the page with it on drew', #logs, 0)
    press('##vanasort_settings')
    held, down, mouse = '##vs_menu_vanasort', true, { 450, 0 }
    frames(2)
    held, down = nil, false
    frames(1)
    check('dragged to the top', orders.menu[1], 'addon:vanasort')
    press('##vs_menu_show_vanasort')
    check('its switch takes it out', added.main_menu, nil)
    check('and out of the order', table.concat(orders.menu, ' '):find('vanasort'), nil)
    rawset(vana, 'gameui', nil)
    rawset(vana.sort, 'menu_extras', nil)
    for _, line in ipairs(logs) do print(line) end

    -- the Action Menu: its commands, and the buttons added to it among them
    check('the Action Menu is left alone until it is switched on', orders.action, nil)
    rawset(vana.sort, 'menu_extras', 8)
    command('/vanasort action on')
    check('the game\'s order, the added ones after', table.concat(orders.action, ' ', 1, 3), 'attack chat talk')
    check('all 22 and the 2 added', #orders.action, 24)
    check('an added one by its name', orders.action[23], 'button:warp')
    command('/vanasort action hide treasure_pool')
    check('hides a command', table.concat(orders.action_hide, ' '), 'treasure_pool')
    command('/vanasort action hide button:warp')
    check('an added one isn\'t hidden here', table.concat(orders.action_hide, ' '), 'treasure_pool')
    command('/vanasort action')
    frames(3)
    check('the Action Menu page drew', #logs, 0)
    held, down, mouse = '##vs_action_button:warp', true, { 450, 0 }
    frames(2)
    held, down = nil, false
    frames(1)
    check('an added one dragged to the top', table.concat(orders.action, ' ', 1, 2), 'button:warp attack')
    press('##vs_action_show_treasure_pool')
    check('its switch shows it again', #orders.action_hide, 0)
    rawset(vana.sort, 'menu_extras', nil)
    for _, line in ipairs(logs) do print(line) end

    -- the tabs: each page draws
    for i, id in ipairs({ 'items', 'magic', 'trusts', 'abilities', 'menu', 'action' }) do
        press('##vs_tab' .. i)
        frames(3)
        check('tab ' .. id, saved.data.page, id)
    end
    press('##vs_tab3')
    frames(2)
    press('##vs_trusts_first')
    check('a page\'s own dropdown', G2.picking(), true)
    press('##vanasort_pick_1')
    frames(2)
    pressed = '##vs_trusts_group_up_healer'
    frames(1)
    pressed = nil
    check('healers before tanks', names_of('trusts', nil, orders.magic), 'Kupipi, Trion, Joachim, Tenzen, Najelith, Shantotto')
    check('nothing went wrong on any page', #logs, 0)
    for _, line in ipairs(logs) do print(line) end

    -- the settings a file could hold
    saved.data.magic, saved.data.page, saved.data.trusts.first = 'x', 'nonsense', 'nonsense'
    saved.data.menu.hidden = { 'map', 'map', 'nonsense' }
    start()
    run_tasks()
    check('a page that is not a table', saved.data.magic.on, false)
    check('a page not known', saved.data.page, 'items')
    check('an order not known', saved.data.trusts.first, 'role')
    check('hidden ones not known', table.concat(orders.hide, ' '), 'map')
    command('/vanasort status')
    check('status says each', chat[#chat - 1], '[VanaSort] Main Menu (on): My own order, 1 hidden.')
    check('the Action Menu last', chat[#chat], '[VanaSort] Action Menu (on): My own order.')

    events.unload()
    check('unloading lets go', given == nil and orders.magic == nil and orders.abilities == nil and orders.menu == nil and orders.action == nil, true)

    -- a VanaCore without vana.sort
    _G.vana.sort, holder = nil, nil
    start()
    run_tasks()
    command('/vanasort')
    frames(5)
    command('/vanasort items on')
    check('says what it needs', chat[#chat]:match("can't sort this for addons yet") ~= nil, true)
    events.unload()
    check('nothing went wrong in a frame', #logs, 0)
    for _, line in ipairs(logs) do print(line) end
end

print(('%d checks, %d failed'):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
