--[[
vanasort (VanaSort): the order the game's own lists are in. Bags, magic, trusts, abilities and the main menu.

Each has its own page in the window, and its own switch. The bags go by item type, equipment slot, rarity, level, auction
house category or name, with categories of the player's own among them; magic by skill, element, level or MP; trusts by role or job; abilities by job, level or recast; and
the main menu's buttons in any order, with the ones the player has no use for put away.

Only how the lists are shown changes: nothing is sent to the server, no item moves, and the order made with the game's own
Rearrange is kept for when VanaSort is off.

In game:
  /vanasort                         the window, on or off
  /vanasort mini                    the window minimised to a small icon, or back (the icon: click it, drag it)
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
addon.version = '1.2.0'
addon.desc    = "VanaSort: the game's lists in your order. Bags, magic, trusts, abilities, the main menu and the Action Menu."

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
local Icon = require('icon')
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
        action = { on = false, first = 'game', order = {}, hidden = {} },
        theme = 'aurora', scale = 0, -- percent; 0 fits the screen
        mini = false, icon_x = -1, icon_y = -1, -- minimised to its icon (icon.lua), and where the icon is (-1: not moved)
        icon = {}, -- how the icon looks (icon.lua's I.DEFAULTS, filled in by check_settings; the Settings page)
        main_button = false, main_label = 'VanaSort', -- VanaSort's button in the game's main menu, and its name there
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
-- (menu: the page's buttons, mainmenu.lua's)
local MENU = { id = 'menu', list = 'menu', label = 'Main Menu', what = 'main menu', keys = M.KEYS, KEY = M.KEY, menu = M }
local ACTION = {
    id = 'action', list = 'action', label = 'Action Menu', what = 'Action Menu', keys = M.KEYS, KEY = M.KEY, menu = M.action,
}
for id, set in pairs({
    magic = { list = 'magic', label = 'Magic', what = 'magic' }, trusts = { list = 'magic', label = 'Trusts', what = 'trusts' },
    abilities = { list = 'abilities', label = 'Abilities', what = 'abilities' },
}) do
    for k, v in pairs(set) do L.PAGES[id][k] = v end
end
local PAGES = { ITEMS, L.PAGES.magic, L.PAGES.trusts, L.PAGES.abilities, MENU, ACTION }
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

-- The window opened, minimised to its icon, or shut (icon and all). Minimised is kept, so the icon is back after a
-- reload or the next login.
local function set_mini(on)
    if cfg.mini ~= on then
        cfg.mini = on
        config:save()
    end
end
function V.restore() V.open = true set_mini(false) end
function V.minimise() V.open = false set_mini(true) end
function V.close() V.open = false set_mini(false) end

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
    if type(cfg.mini) ~= 'boolean' then cfg.mini = false end
    if type(cfg.icon_x) ~= 'number' then cfg.icon_x = -1 end
    if type(cfg.icon_y) ~= 'number' then cfg.icon_y = -1 end
    cfg.icon = Icon.check(cfg.icon)
    if type(cfg.main_button) ~= 'boolean' then cfg.main_button = false end
    cfg.main_label = V.clean_label(cfg.main_label)
    for _, page in ipairs(PAGES) do
        local defaults = config.defaults[page.id]
        if type(cfg[page.id]) ~= 'table' then cfg[page.id] = {} end
        local set = cfg[page.id]
        if type(set.on) ~= 'boolean' then set.on = defaults.on end
        if page.KEY[set.first] == nil then set.first = defaults.first end
        if page.menu ~= nil then
            if type(set.order) ~= 'table' then set.order = {} end
            set.hidden = page.menu.hidden(set.hidden)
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
    if page.menu ~= nil then return true end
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
    if page.menu ~= nil then
        -- (an added button by vana.sort's name for it, on a VanaCore that places added buttons; else it goes last)
        local set = cfg[page.id]
        local order = set.on and {} or nil
        for _, id in ipairs(order ~= nil and page.menu.order(set.first, set.order) or {}) do
            local button = page.menu.BUTTON[id]
            if not button.ours then order[#order + 1] = id
            elseif vana.sort ~= nil and (vana.sort.menu_extras or 0) > 0 then order[#order + 1] = button.sort_name or id end
        end
        hand_over(page.list, order, { hide = set.hidden })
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
    if V.ready(page) and page.menu == nil then make_ranks(page) end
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
    if page.menu ~= nil and id == 'own' and #set.order == 0 then set.order = page.menu.order(set.first) end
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

-- VanaSort's button in the game's main menu (the Settings page): a VanaCore that takes buttons there, and the setting
function V.can_main_button()
    if vana.gameui == nil or vana.gameui.elements == nil then return false end
    local ok, elements = pcall(vana.gameui.elements)
    for _, element in ipairs(ok and type(elements) == 'table' and elements or {}) do
        if element.id == 'main_menu' then
            for _, action in ipairs(element.actions or {}) do
                if action == 'add' then return true end
            end
        end
    end
    return false
end
-- Whether a main menu button can have this name: letters, digits and spaces that fit on it (vana.gameui.label_fits; a
-- VanaCore without it, 10 letters)
function V.label_fits(text)
    local gameui = vana.gameui
    if gameui ~= nil and gameui.label_fits ~= nil then return gameui.label_fits(text) end
    return text:find('%S') ~= nil and #text <= 10 and text:find('[^%w ]') == nil
end
-- A name the game's menu can show (its end left off until it fits), else VanaSort's own
function V.clean_label(text)
    text = type(text) == 'string' and text:gsub('[^%w ]', ''):gsub('^%s+', ''):gsub('%s+$', '') or ''
    while text ~= '' and not V.label_fits(text) do text = text:sub(1, -2):gsub('%s+$', '') end
    return text ~= '' and text or 'VanaSort'
end
local function put_main_button()
    local on = cfg.main_button and V.can_main_button()
    M.OURS.name = cfg.main_label
    M.set_ours(on)
    if on then
        pcall(vana.gameui.remove, 'main_menu') -- (a new name: the button made again)
        pcall(vana.gameui.add, 'main_menu', cfg.main_label, function () V.restore() end)
    elseif vana.gameui ~= nil and vana.gameui.remove ~= nil then
        pcall(vana.gameui.remove, 'main_menu')
    end
end
function V.set_main_button(on)
    cfg.main_button = on
    put_main_button()
    V.changed(MENU)
end
function V.set_main_label(text)
    text = V.clean_label(text)
    if text == cfg.main_label then return end
    cfg.main_label = text
    put_main_button()
    config:save()
end

-- The buttons added to the main menu and Action Menu now (the player's in /vana and other addons'), among the game's on
-- their pages. Asked again at most every second while a page is open: a change re-gives that menu's order, which names
-- them.
local added_at, added_key = -1, {}
local function added_to(items)
    local list, key = {}, {}
    if vana.sort ~= nil and vana.sort[items] ~= nil then
        local ok, _, added = pcall(vana.sort[items])
        for _, button in ipairs(ok and type(added) == 'table' and added or {}) do
            if type(button) == 'table' and type(button.id) == 'string' and type(button.name) == 'string' then
                list[#list + 1] = { id = button.id, name = button.name, ours = true, added = true }
                key[#key + 1] = button.id .. '=' .. button.name
            end
        end
    end
    return list, table.concat(key, '|')
end
function V.check_added(force)
    local now = os.clock()
    if not force and now - added_at < 1 then return end
    added_at = now
    for page, items in pairs({ [MENU] = 'menu_items', [ACTION] = 'action_items' }) do
        local list, key = added_to(items)
        if key ~= added_key[page.id] then
            added_key[page.id] = key
            if page == MENU then M.set_others(list) else M.action.set_added(list) end
            if not force then apply(page) end
        end
    end
end

-- A menu page's order as it's shown, top to bottom, and the hidden ones as a set
function V.buttons(page)
    local set = cfg[page.id]
    local _, hidden = page.menu.hidden(set.hidden)
    return page.menu.order(set.first, set.order), hidden
end
function V.set_buttons(page, list)
    cfg[page.id].first, cfg[page.id].order = 'own', list
    V.changed(page)
end
-- False, and nothing done, for the last button left. VanaSort's own in the main menu is the setting's; one added to the
-- Action Menu can't be hidden here (it's taken out where it was added).
function V.hide_button(page, id, hide)
    local button = page.menu.BUTTON[id]
    if button ~= nil and button.ours then
        if page == MENU and id == M.OURS.id then V.set_main_button(not hide) end
        return true
    end
    local list, hidden = {}, select(2, V.buttons(page))
    hidden[id] = hide or nil
    for _, each in ipairs(page.menu.BUTTONS) do
        if hidden[each.id] then list[#list + 1] = each.id end
    end
    if #list >= page.menu.GAME then return false end
    cfg[page.id].hidden = list
    V.changed(page)
    return true
end

-------------------------------------------------------------------------------
-- What the window and the commands say
-------------------------------------------------------------------------------

local function describe(page)
    local set = cfg[page.id]
    local text = page.KEY[set.first].name
    if page.menu ~= nil then return text .. (#set.hidden > 0 and (', %d hidden'):format(#set.hidden) or '') end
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
    if page == ACTION then return 'On. A change shows the next time you open the Action Menu.', P.ok end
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
    '/vanasort mini: the window minimised to a small icon (click it to open the window, drag it to move it), or back',
    '/vanasort now: sorts the bag, Magic or Abilities list you have open',
    '/vanasort <items, magic, trusts, abilities, menu or action>: the window at that page',
    "/vanasort <page> on, off: your order for it, or the game's",
    '/vanasort <page> by <order>: what it is sorted by; /vanasort <page> orders lists them',
    '/vanasort <page> then <order, or none>: the order of what ties',
    '/vanasort menu (or action) hide <button>, show <button>: /vanasort menu buttons lists them',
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

local function menu_command(page, what, value)
    local menu = page.menu
    if what == 'buttons' or menu.BUTTON[value] == nil then
        V.tell('the buttons: ' .. ids(menu.BUTTONS) .. '.')
    elseif not V.hide_button(page, value, what == 'hide') then
        V.tell('one button has to stay.')
    else
        local later = cfg[page.id].on and '.' or (' once the %s page is on.'):format(page.label)
        V.tell(menu.BUTTON[value].name .. (what == 'hide' and ' is hidden' or ' is shown') .. later)
    end
end

-- The words after the page's name. False for what isn't a command.
local function page_command(page, what, value)
    if what == nil then
        cfg.page = page.id
        V.restore()
    elseif what == 'on' or what == 'off' then
        V.set_on(page, what == 'on')
        V.tell(page.label .. ': ' .. (V.status(page)))
    elseif what == 'by' and page.KEY[value] ~= nil then
        V.set_first(page, value)
        say(page)
    elseif what == 'then' and page.menu == nil and value ~= 'name' and (value == 'none' or page.KEY[value] ~= nil) then
        V.set_second(page, value)
        say(page)
    elseif what == 'orders' or what == 'by' or (what == 'then' and page.menu == nil) then
        V.tell(page.label .. ' can be sorted by ' .. ids(page.keys, what == 'then' and 'name' or nil) .. '.')
    elseif page.menu ~= nil and (what == 'hide' or what == 'show' or what == 'buttons') then
        V.check_added(true)
        menu_command(page, what, value)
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
        if V.open then V.close() else V.restore() end
    elseif words[2] == 'mini' then
        if V.open or not cfg.mini then V.minimise() else V.restore() end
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
    put_main_button()
    V.check_added(true)
    apply(MENU)
    apply(ACTION)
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
    for _, list in ipairs({ 'items', 'magic', 'abilities', 'menu', 'action' }) do
        if vana.sort ~= nil and vana.sort[list] ~= nil then pcall(vana.sort[list], nil) end
    end
    pcall(U.release_textures)
    config:save()
end)
