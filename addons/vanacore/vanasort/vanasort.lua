--[[
vanasort (VanaSort): the order the game's own lists are in. Bags, magic, trusts, abilities and the main menu.

Each has its own page in the window, and its own switch. The bags go by item type, equipment slot, rarity, level, auction
house category or name, with categories of the player's own among them; magic by skill, element, level or MP; trusts by role or job; abilities by job, level or recast; and
the main menu's buttons in any order, with the ones the player has no use for put away.

Only how the lists are shown changes: nothing is sent to the server, no item moves, and the order made with the game's own
Rearrange is kept for when VanaSort is off.

In game:
  /vanasort                         the window, on or off
  /vanasort <page>                  the window at that page: items, magic, trusts, abilities or menu
  /vanasort <page> on | off         VanaSort's order for it, or the game's
  /vanasort <page> by <order>       what it's sorted by (/vanasort <page> orders lists them)
  /vanasort <page> then <order>     the same, for what ties; or none
  /vanasort menu hide | show <button>
  /vanasort status                  what each is sorted by now
  /vanasort help                    this list

How: vana.sort gives VanaCore a rank for every item, spell and ability, and the buttons' order, and the game's own lists go
by them. order.lua and items.lua do the bags, categories.lua the player's own categories in them, lists.lua magic, trusts
and abilities, mainmenu.lua the main menu, views.lua and catviews.lua the window; this file is the settings, what's handed to VanaCore, and the commands. On a VanaCore without vana.sort the
window and its previews work and the lists stay as they are.

Settings: settings\addons\vanasort\settings.json.
--]]

addon.name    = 'vanasort'
addon.author  = 'vekien'
addon.version = '1.1.0'
addon.desc    = "VanaSort: the game's lists in your order. Bags, magic, trusts, abilities and the main menu."

if vana.imgui == nil then
    print('vanasort needs a newer VanaCore.Core.dll (vana.imgui)')
    return
end

local U = require('ui') -- the family's drawing kit (tools/make_ui.py)
local O = require('order')
local I = require('items')
local L = require('lists')
local M = require('mainmenu')
local C = require('categories')
local P = U.P

-- Only the bags are sorted until the player says so: the other lists may be in an order made with Rearrange
local config = vana.settings.register({
    defaults = {
        page = 'items',
        items = { on = true, first = 'type', second = 'level', by_name = true, groups = {}, own = {}, view = 0 },
        magic = { on = false, first = 'skill', second = 'level', by_name = true, groups = {}, view = 'all' },
        trusts = { on = false, first = 'role', second = 'job', by_name = true, groups = {} },
        abilities = { on = false, first = 'job', second = 'level', by_name = true, groups = {}, view = 'ability' },
        menu = { on = false, first = 'game', order = {}, hidden = {} },
        theme = 'aurora', scale = 0, -- percent; 0 fits the screen
    },
})
local cfg = config.data

-------------------------------------------------------------------------------
-- The pages
-------------------------------------------------------------------------------

-- list: vana.sort's name for what the page sorts (trusts are spells to the game, so two pages share one)
local ITEMS = {
    id = 'items', list = 'items', label = 'Items', what = 'bags', groups = O.GROUPS, GROUP = O.GROUP, keys = O.KEYS, KEY = O.KEY,
    group_key = 'type', group_title = 'Item types',
    views = {
        { id = 0, name = 'Inventory' }, { id = 1, name = 'Mog Safe' }, { id = 9, name = 'Mog Safe 2' }, { id = 2, name = 'Storage' },
        { id = 4, name = 'Mog Locker' }, { id = 5, name = 'Mog Satchel' }, { id = 6, name = 'Mog Sack' }, { id = 7, name = 'Mog Case' },
        { id = 8, name = 'Mog Wardrobe' }, { id = 10, name = 'Mog Wardrobe 2' }, { id = 11, name = 'Mog Wardrobe 3' },
        { id = 12, name = 'Mog Wardrobe 4' }, { id = 13, name = 'Mog Wardrobe 5' }, { id = 14, name = 'Mog Wardrobe 6' },
        { id = 15, name = 'Mog Wardrobe 7' }, { id = 16, name = 'Mog Wardrobe 8' },
    },
}
local MENU = { id = 'menu', list = 'menu', label = 'Main Menu', what = 'main menu', keys = M.KEYS, KEY = M.KEY }
for id, set in pairs({
    magic = { list = 'magic', label = 'Magic', what = 'magic' }, trusts = { list = 'magic', label = 'Trusts', what = 'trusts' },
    abilities = { list = 'abilities', label = 'Abilities', what = 'abilities' },
}) do
    for k, v in pairs(set) do L.PAGES[id][k] = v end
end
local PAGES = { ITEMS, L.PAGES.magic, L.PAGES.trusts, L.PAGES.abilities, MENU }
local PAGE = {}
for _, page in ipairs(PAGES) do PAGE[page.id] = page end

-- What the window (views.lua) shares: the settings, the pages, and what has come of them
local V = {
    cfg = cfg, pages = PAGES, page = PAGE, config = config,
    ranks = {},  -- by page id: { [id] = rank }, made whether or not the page is on (the preview's)
    groups = {}, -- by page id: the groups' ids in the player's order
    lists = {},  -- by vana.sort's name: { state = 'on', 'off', 'held' (by holder) or 'old' (no vana.sort for it), holder }
    own = {},    -- the player's categories: { [item id] = category } (the settings' items.own is the list)
    made = 0,    -- goes up with each new order: a preview made before it is made again
    open = false, anim = 0, errors = 0, failed = {},
}

function V.tell(text) vana.chat.write('[VanaSort] ' .. text, 106) end
function V.fail(where, err)
    if V.failed[where] then return end -- (once each: a frame's failure would fill the log)
    V.failed[where] = true
    vana.log('vanasort ' .. where .. ': ' .. tostring(err))
end

-- The item types with the player's categories among them, after a change to what categories there are or what's in them
local function regroup(saved)
    ITEMS.groups, ITEMS.GROUP = C.with_types(cfg.items.own, O.GROUPS)
    V.own = C.by_item(cfg.items.own)
    V.groups.items = O.group_list(saved or V.groups.items, ITEMS)
end

-- Settings edited by hand, or from another version
local function check_settings()
    if PAGE[cfg.page] == nil then cfg.page = 'items' end
    if type(cfg.scale) ~= 'number' then cfg.scale = 0 end
    for _, page in ipairs(PAGES) do
        local defaults = config.defaults[page.id]
        if type(cfg[page.id]) ~= 'table' then cfg[page.id] = {} end
        local set = cfg[page.id]
        if type(set.on) ~= 'boolean' then set.on = defaults.on end
        if page.KEY[set.first] == nil then set.first = defaults.first end
        if page == MENU then
            if type(set.order) ~= 'table' then set.order = {} end
            set.hidden = M.hidden(set.hidden)
        else
            if type(set.by_name) ~= 'boolean' then set.by_name = true end
            if page.KEY[set.second] == nil or set.second == 'name' or set.second == set.first then set.second = 'none' end
            if page == ITEMS then
                set.own = C.clean(set.own)
                regroup(set.groups)
            else
                V.groups[page.id] = O.group_list(set.groups, page)
            end
            local known = page.views == nil
            for _, view in ipairs(page.views or {}) do known = known or view.id == set.view end
            if not known then set.view = defaults.view end
        end
    end
end

-- { main, sub } jobs and their levels, zeros before a character is in
function V.jobs()
    local ok, player = pcall(vana.game.player)
    player = ok and type(player) == 'table' and player or {}
    return { player.main_job or 0, player.sub_job or 0 }, { player.main_job_level or 0, player.sub_job_level or 0 }
end

-------------------------------------------------------------------------------
-- The orders
-------------------------------------------------------------------------------

function V.ready(page)
    if page == MENU then return true end
    if page == ITEMS then return I.ready end
    return L.ready
end
function V.by_name(page) return cfg[page.id].by_name or cfg[page.id].first == 'name' end

local function make_ranks(page)
    local set = cfg[page.id]
    local choice = {
        first = set.first, second = set.first ~= 'name' and set.second or 'none', groups = V.groups[page.id], by_name = set.by_name,
    }
    if page == ITEMS then choice.own, choice.of = V.own, ITEMS end
    V.ranks[page.id] = page == ITEMS and O.ranks(I.items, choice) or L.ranks(page, choice, (V.jobs()))
    V.made = V.made + 1
end

-- Gives vana.sort's `list` its order, or lets go of it (nil)
local function hand_over(list, order, options)
    local give = vana.sort ~= nil and vana.sort[list] or nil
    if give == nil then
        V.lists[list] = { state = 'old' }
    elseif order == nil then
        give(nil)
        V.lists[list] = { state = 'off' }
    else
        local ok, why = give(order, options)
        V.lists[list] = ok and { state = 'on' } or { state = 'held', holder = (tostring(why):gsub('^held by ', '')) }
    end
end

-- A page's choices given to VanaCore. A list takes a new order the next time it opens.
local function hand_page(page)
    if not V.ready(page) then return end
    if page == MENU then
        hand_over('menu', cfg.menu.on and M.order(cfg.menu.first, cfg.menu.order) or nil, { hide = cfg.menu.hidden })
    elseif page == ITEMS then
        hand_over('items', cfg.items.on and V.ranks.items or nil, { within = V.by_name(ITEMS) and 'az' or 'game' })
    elseif page.list == 'magic' then
        -- one table for both: the one that's off has no ranks in it, which leaves its lists in the game's order
        local ranks = (cfg.magic.on or cfg.trusts.on) and {} or nil
        for _, id in ipairs({ 'magic', 'trusts' }) do
            if cfg[id].on then
                for spell, rank in pairs(V.ranks[id]) do ranks[spell] = rank end
            end
        end
        hand_over('magic', ranks)
    else
        hand_over(page.list, cfg[page.id].on and V.ranks[page.id] or nil)
    end
end

local function apply(page)
    if V.ready(page) and page ~= MENU then make_ranks(page) end
    hand_page(page)
end

function V.changed(page)
    config:save()
    apply(page)
end

-- Another addon's order let go while ours waited: ours is in force from then
function V.check_held()
    for list, now in pairs(V.lists) do
        if now.state == 'held' and vana.sort.held(list) == addon.name then V.lists[list] = { state = 'on' } end
    end
end

function V.set_on(page, on)
    cfg[page.id].on = on
    V.changed(page)
end
function V.set_first(page, id)
    local set = cfg[page.id]
    if page == MENU and id == 'own' and #set.order == 0 then set.order = M.order(set.first) end
    set.first = id
    if set.second == id then set.second = 'none' end
    V.changed(page)
end
function V.set_second(page, id)
    cfg[page.id].second = id ~= cfg[page.id].first and id or 'none'
    V.changed(page)
end
function V.set_by_name(page, on)
    cfg[page.id].by_name = on
    V.changed(page)
end
function V.set_groups(page, list)
    V.groups[page.id], cfg[page.id].groups = list, {}
    for i, id in ipairs(list) do cfg[page.id].groups[i] = id end
    V.changed(page)
end

-- The player's own categories (categories.lua). A new one is first until it's moved; nil when there's no room for another.
function V.new_category(item)
    local category = C.add(cfg.items.own)
    if category == nil then return nil end
    if item ~= nil then C.put(cfg.items.own, item, category) end
    local list = { category.id }
    for _, id in ipairs(V.groups.items) do list[#list + 1] = id end
    regroup(list)
    V.set_groups(ITEMS, V.groups.items)
    return category
end
function V.delete_category(category)
    C.remove(cfg.items.own, category)
    regroup()
    V.set_groups(ITEMS, V.groups.items)
end
-- (as it's typed: V.config:save() once it's done)
function V.rename_category(category, name)
    if C.rename(category, name) then V.made = V.made + 1 end
end
-- category nil: out of the one it's in
function V.put(item, category)
    if not C.put(cfg.items.own, item, category) then return end
    regroup()
    V.changed(ITEMS)
end

-- The main menu's order as it's shown, top to bottom, and the hidden ones as a set
function V.buttons()
    local _, hidden = M.hidden(cfg.menu.hidden)
    return M.order(cfg.menu.first, cfg.menu.order), hidden
end
function V.set_buttons(list)
    cfg.menu.first, cfg.menu.order = 'own', list
    V.changed(MENU)
end
-- False, and nothing done, for the last button left
function V.hide_button(id, hide)
    local list, hidden = {}, select(2, V.buttons())
    hidden[id] = hide or nil
    for _, button in ipairs(M.BUTTONS) do
        if hidden[button.id] then list[#list + 1] = button.id end
    end
    if #list >= #M.BUTTONS then return false end
    cfg.menu.hidden = list
    V.changed(MENU)
    return true
end
function V.show_buttons()
    cfg.menu.hidden = {}
    V.changed(MENU)
end

-------------------------------------------------------------------------------
-- What the window and the commands say
-------------------------------------------------------------------------------

local function describe(page)
    local set = cfg[page.id]
    local text = page.KEY[set.first].name
    if page == MENU then return text .. (#set.hidden > 0 and (', %d hidden'):format(#set.hidden) or '') end
    if set.first ~= 'name' then
        if set.second ~= 'none' then text = text .. ', then ' .. page.KEY[set.second].name:lower() end
        text = text .. (set.by_name and ', then A to Z' or ", then the game's order")
    end
    return text
end

-- What a page's list is sorted by now, in a line, and its colour
function V.status(page)
    if page == ITEMS and I.failed ~= nil then return I.failed .. ', so your bags are not sorted by VanaSort.', P.gold end
    if not V.ready(page) then
        local parts = page == ITEMS and I.parts > 0 and (' (%d of %d)'):format(I.done, I.parts) or ''
        return "Reading VanaCore's game data" .. parts .. '...', P.dim
    end
    local now = V.lists[page.list] or { state = 'off' }
    if now.state == 'old' then return "This VanaCore can't sort this for addons yet. The window shows your order.", P.gold end
    if not cfg[page.id].on then return 'Off: your ' .. page.what .. ' in the order the game has.', P.dim end
    if now.state == 'held' then return 'The ' .. now.holder .. ' addon is sorting this. Yours starts when it stops.', P.gold end
    if page == MENU then return "On. A change shows once the game's menu is closed.", P.ok end
    return 'On. A change shows the next time you open it, or with Sort now.', P.ok
end

-- The game's list that's open, put in its order there and then. What to say of it, and its colour.
function V.sort_now()
    if vana.sort == nil or vana.sort.now == nil then
        return "This VanaCore can't sort an open list yet. Close it and open it again.", P.gold
    elseif vana.sort.now() then
        return 'Sorted.', P.ok
    end
    return 'Nothing to sort: open your bags, Magic or Abilities in the game first.', P.gold
end

require('views')(V)

-------------------------------------------------------------------------------
-- Commands
-------------------------------------------------------------------------------

local HELP = {
    '/vanasort, or /sort for short: the window on or off',
    '/vanasort now: sorts the bag, Magic or Abilities list you have open',
    '/vanasort <items, magic, trusts, abilities or menu>: the window at that page',
    "/vanasort <page> on, off: your order for it, or the game's",
    '/vanasort <page> by <order>: what it is sorted by; /vanasort <page> orders lists them',
    '/vanasort <page> then <order, or none>: the order of what ties',
    '/vanasort menu hide <button>, show <button>: /vanasort menu buttons lists them',
    '/vanasort status: what each is sorted by now',
}

local function ids(list, but)
    local out = {}
    for _, entry in ipairs(list) do
        if entry.id ~= but then out[#out + 1] = entry.id end
    end
    return table.concat(out, ', ')
end

local function say(page) V.tell(('%s (%s): %s.'):format(page.label, cfg[page.id].on and 'on' or 'off', describe(page))) end

local function menu_command(what, value)
    if what == 'buttons' or M.BUTTON[value] == nil then
        V.tell('the buttons: ' .. ids(M.BUTTONS) .. '.')
    elseif not V.hide_button(value, what == 'hide') then
        V.tell('one button has to stay.')
    else
        V.tell(M.BUTTON[value].name .. (what == 'hide' and ' is hidden' or ' is shown') .. (cfg.menu.on and '.' or ' once the Main Menu page is on.'))
    end
end

-- The words after the page's name. False for what isn't a command.
local function page_command(page, what, value)
    if what == nil then
        cfg.page, V.open = page.id, true
    elseif what == 'on' or what == 'off' then
        V.set_on(page, what == 'on')
        V.tell(page.label .. ': ' .. (V.status(page)))
    elseif what == 'by' and page.KEY[value] ~= nil then
        V.set_first(page, value)
        say(page)
    elseif what == 'then' and page ~= MENU and value ~= 'name' and (value == 'none' or page.KEY[value] ~= nil) then
        V.set_second(page, value)
        say(page)
    elseif what == 'orders' or what == 'by' or (what == 'then' and page ~= MENU) then
        V.tell(page.label .. ' can be sorted by ' .. ids(page.keys, what == 'then' and 'name' or nil) .. '.')
    elseif page == MENU and (what == 'hide' or what == 'show' or what == 'buttons') then
        menu_command(what, value)
    else
        return false
    end
    return true
end

vana.events.on('command', function (e)
    local words = {}
    for word in e.command:gmatch('%S+') do words[#words + 1] = word:lower() end
    if words[1] ~= '/vanasort' and words[1] ~= '/sort' then return false end
    local page = PAGE[words[2] or '']
    if words[2] == nil then
        V.open = not V.open
    elseif words[2] == 'now' then
        V.tell((V.sort_now()))
    elseif words[2] == 'status' then
        V.check_held()
        for _, each in ipairs(PAGES) do say(each) end
    elseif page == nil or not page_command(page, words[3], words[4] or '') then
        for _, line in ipairs(HELP) do vana.chat.write(line, 106) end
    end
    return true
end)

-------------------------------------------------------------------------------
-- Loading and unloading
-------------------------------------------------------------------------------

-- "Your main job first" and the spells' levels go by the jobs
local function job_changed()
    if not L.ready then return end
    apply(PAGE.magic)
    apply(PAGE.abilities)
end
for _, event in ipairs({ 'job_change', 'subjob_change', 'login' }) do vana.events.on(event, job_changed) end

-- The player's own items, as their game has them (items.lua's I.learn): those in the bags or a category when the index is
-- made, and each that comes in after
local function learn_bags()
    local ids = {}
    for id in pairs(V.own) do ids[id] = true end
    for _, view in ipairs(ITEMS.views) do
        local bag = vana.game.container(view.id)
        for i = 1, type(bag) == 'table' and (bag.capacity or 1) - 1 or 0 do
            if bag[i] ~= nil and bag[i].id ~= nil then ids[bag[i].id] = true end
        end
    end
    return I.learn(ids)
end

local new = nil -- { [id] = true } while a look at them is on its way: a zone's worth come together, and make one new order
local function learn_new()
    local ids = new
    new = nil
    if I.learn(ids) then apply(ITEMS) end
end
local ITEM_AT = { [0x01F] = 9, [0x020] = 13 } -- the packets that put an item in a bag, and where its id is in them
vana.events.on('packet_in', function (e)
    local at = ITEM_AT[e.id]
    if at == nil or #e.data < at + 1 then return end
    local low, high = e.data:byte(at, at + 1)
    local id = low + high * 256
    if not I.unasked(id) then return end
    if new == nil then
        new = {}
        vana.tasks.once(1, learn_new)
    end
    new[id] = true
end)

vana.events.on('load', function ()
    check_settings()
    U.apply_theme(cfg.theme)
    apply(MENU)
    vana.tasks.once(0, L.load, function ()
        for _, id in ipairs({ 'magic', 'trusts', 'abilities' }) do make_ranks(PAGE[id]) end
        hand_page(PAGE.magic) -- (and trusts with it)
        hand_page(PAGE.abilities)
    end)
    vana.tasks.once(0, I.load, function ()
        local ok, err = pcall(learn_bags)
        if not ok then V.fail('bags', err) end
        apply(ITEMS)
    end)
end)

vana.events.on('unload', function ()
    for _, list in ipairs({ 'items', 'magic', 'abilities', 'menu' }) do
        if vana.sort ~= nil and vana.sort[list] ~= nil then pcall(vana.sort[list], nil) end
    end
    pcall(U.release_textures)
    config:save()
end)
