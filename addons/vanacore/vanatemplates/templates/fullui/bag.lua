--[[
The inventory: every bag in one window, with what can be done to the item under the cursor beside it.

  Up and Down      the list               Left and Right, or LB and RB   the bag
  Confirm          the item's actions     Cancel                         back
  +                Options: Auto sort and the rest, as in the game (the controller's button for it too)
  S                the order              F                              which kinds
Typing in the Search box narrows the list by name.
--]]

local style = require('templates.fullui.style')
local keys = require('lib.keys')
local game = require('lib.gamemenu')
local items = require('lib.items')
local imgui = vana.imgui

local ORDERS = { { 'game', 'In the bag\'s order' }, { 'name', 'A to Z' }, { 'kind', 'By type' } }
local KINDS = { { 'all', 'Everything' }, { 'usable', 'Usable' }, { 'gear', 'Gear' }, { 'other', 'Other' } }
local READ_EVERY = 0.25 -- seconds

local bag = {}
local order, kind, search = 1, 1, { '' }
local bags, list, at_bag, cursor = {}, {}, 1, 1
local next_read = 0
local actions, action       -- the open action list, and the cursor in it
local options = false       -- it's the Options list, not an item's
local confirming, yes       -- the action waiting for an answer, and whether the cursor is on Yes
local said, said_till = '', 0
local typing, moved = false, false

local function say(text)
    said, said_till = text, vana.time.clock() + 3
end

local before = {
    game = function (a, b) return a.index < b.index end,
    name = function (a, b) return a.name == b.name and a.index < b.index or a.name < b.name end,
    kind = function (a, b)
        if a.kind ~= b.kind then return a.kind < b.kind end
        return a.name == b.name and a.index < b.index or a.name < b.name
    end,
}

local function read()
    bags = items.bags()
    at_bag = math.max(1, math.min(at_bag, #bags))
    local all, whole = {}, true
    if bags[at_bag] ~= nil then all, whole = items.list(bags[at_bag].id) end
    local wanted, text = KINDS[kind][1], search[1]:lower()
    list = {}
    for _, item in ipairs(all) do
        if (wanted == 'all' or item.kind == wanted) and item.name:lower():find(text, 1, true) then list[#list + 1] = item end
    end
    table.sort(list, before[ORDERS[order][1]])
    cursor = math.max(1, math.min(cursor, #list))
    next_read = whole and vana.time.clock() + READ_EVERY or 0
end

local function leave_actions()
    actions, action, confirming, options = nil, nil, nil, false
end

local function turn_to(index)
    if #bags == 0 then return end
    at_bag, cursor, moved = (index - 1) % #bags + 1, 1, true
    leave_actions()
    read()
end

local function open_actions()
    local item = list[cursor]
    if item == nil then return end
    actions, action, confirming = items.actions(item), 1, nil
    if #actions == 0 then
        leave_actions()
        say(item.worn and 'You\'re wearing it' or 'Nothing to do with it here')
    end
end

local function next_order() order, next_read = order % #ORDERS + 1, 0 end
local function next_kind() kind, cursor, next_read = kind % #KINDS + 1, 1, 0 end

local function sort_by_type()
    order, cursor, moved, next_read = 3, 1, true, 0
end

-- What + opens. A line here is one more option: `stays` keeps the list open after it.
local function option_list()
    local now = bags[at_bag]
    return {
        { label = 'Auto sort', act = function ()
            sort_by_type()
            if now == nil or not items.can_stack(now.id) or not items.has_parts(now.id) then return true, 'Sorted' end
            local ok, why = items.stack(now.id)
            return ok, ok and 'Sorted and stacked' or why
        end },
        { label = 'Auto sort every bag', act = function ()
            sort_by_type()
            local count = items.stack_all()
            return true, count > 0 and ('Stacking %d bags'):format(count) or 'Sorted'
        end },
        { label = 'Order: ' .. ORDERS[order][2], act = next_order, stays = true },
        { label = 'Show: ' .. KINDS[kind][2], act = next_kind, stays = true },
        { label = 'Game\'s inventory (Manual, Recycle Bin)', act = function ()
            if not game.open('items') then return false, 'It can\'t be opened now' end
            return true
        end },
    }
end

local function open_options()
    leave_actions()
    actions, action, options = option_list(), 1, true
end

local function run(chosen)
    if chosen.stays then
        chosen.act()
        actions = option_list()
        return
    end
    if chosen.confirm and confirming ~= chosen then
        confirming, yes = chosen, false -- No first, so pressing on through doesn't drop anything
        return
    end
    leave_actions()
    if chosen.leaves then return game.close(chosen.act) end
    local ok, why = chosen.act()
    say(why or (ok and 'Done') or '')
    next_read = 0
end

local function input(show)
    if typing then return end -- the keys are the Search box's
    if actions ~= nil then
        if confirming ~= nil then
            for _, name in ipairs({ 'up', 'down', 'left', 'right' }) do
                if keys.pressed(name) then yes = not yes end
            end
            if keys.pressed('confirm') and yes then run(confirming)
            elseif keys.pressed('confirm') or keys.pressed('cancel') then confirming = nil end
        elseif keys.pressed('cancel') or (options and keys.pressed('options')) then leave_actions()
        elseif keys.pressed('options') then open_options()
        elseif keys.pressed('confirm') then run(actions[action])
        else
            if keys.pressed('down') then action = action % #actions + 1 end
            if keys.pressed('up') then action = (action - 2) % #actions + 1 end
        end
        return
    end
    if keys.pressed('cancel') then return show('menu') end
    if keys.pressed('menu') then return game.close() end
    if keys.pressed('options') then return open_options() end
    if keys.pressed('confirm') then return open_actions() end
    if keys.pressed('down') and #list > 0 then cursor, moved = cursor % #list + 1, true end
    if keys.pressed('up') and #list > 0 then cursor, moved = (cursor - 2) % #list + 1, true end
    if keys.pressed('right') or keys.pressed('next') then turn_to(at_bag + 1) end
    if keys.pressed('left') or keys.pressed('previous') then turn_to(at_bag - 1) end
    if keys.pressed('sort') then next_order() end
    if keys.pressed('kind') then next_kind() end
end

local function top()
    local now = bags[at_bag]
    if imgui.Button('<##bag') then turn_to(at_bag - 1) end
    imgui.SameLine()
    if imgui.Button('>##bag') then turn_to(at_bag + 1) end
    imgui.SameLine()
    style.text(now and ('%s  %d/%d'):format(now.name, now.used, now.size) or 'No bags yet', style.colors.accent)

    if imgui.Button(ORDERS[order][2] .. '##order') then next_order() end
    imgui.SameLine()
    if imgui.Button(KINDS[kind][2] .. '##kind') then next_kind() end
    imgui.SameLine()
    if imgui.Button('Options  +') then
        if options then leave_actions() else open_options() end
    end
    imgui.SameLine()
    imgui.SetNextItemWidth(-1)
    if imgui.InputTextWithHint('##search', 'Search', search, 32) then cursor, next_read = 1, 0 end
    typing = imgui.IsItemActive()
    imgui.Separator()
end

local function left()
    for i, item in ipairs(list) do
        local label = item.name .. (item.count > 1 and ('  x%d'):format(item.count) or '') .. (item.worn and '  (worn)' or '')
        if style.row(item.bag .. ':' .. item.index, label, i == cursor, 0, item.busy and style.colors.accent or nil) then
            cursor = i
            open_actions()
        end
        if i == cursor and moved then
            imgui.SetScrollHereY(0.5)
            moved = false
        end
    end
    if #list == 0 then style.text('Nothing here', style.colors.dim) end
end

local function right()
    local item = list[cursor]
    if options then
        style.text('Options', style.colors.accent)
    elseif item == nil then
        return
    else
        style.wrapped(item.name, style.colors.accent)
        if (item.row.level or 0) > 0 then style.text('Level ' .. item.row.level, style.colors.dim) end
        style.wrapped(item.text)
    end
    imgui.Separator()
    if confirming then
        style.wrapped(confirming.confirm, style.colors.warning)
        if style.row('no', 'No', not yes) then confirming = nil
        elseif style.row('yes', 'Yes', yes) then run(confirming) end
    elseif actions then
        local chosen
        for i, each in ipairs(actions) do
            if style.row('action' .. i, each.label, i == action) then chosen = each end
        end
        if chosen then run(chosen) end
    end
end

function bag.opened()
    leave_actions()
    cursor, next_read, typing, moved = 1, 0, false, true
end

function bag.draw(show)
    -- The action list is about one item: when that has gone or changed, so has the list
    local item = list[cursor]
    if vana.time.clock() >= next_read then
        read()
        local now = list[cursor]
        if actions ~= nil and not options and (now == nil or now.index ~= item.index or now.id ~= item.id or now.count ~= item.count or now.busy ~= item.busy) then
            leave_actions()
        end
    end
    input(show)
    style.window('fullui_bag', 'Inventory', style.bag, function ()
        top()
        if imgui.BeginChild('##list', { style.bag.list, -28 }) then left() end
        imgui.EndChild()
        imgui.SameLine()
        if imgui.BeginChild('##item', { 0, -28 }) then right() end
        imgui.EndChild()
        style.text(vana.time.clock() < said_till and said or '', style.colors.dim)
    end)
end

return bag
