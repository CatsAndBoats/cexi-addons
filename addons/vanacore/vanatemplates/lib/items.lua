--[[
The player's bags, and what can be done with an item.

  items.bags()                 { { id, name, used, size }, ... }
  items.list(bag)              the items in it: { bag, index, id, count, name, kind, text, stack, worn, busy, row }
  items.actions(item)          what can be done with it: { { label, act, confirm }, ... }
  items.stack(bag)             puts part stacks together, as the game's own Sort does
  items.has_parts(bag)         true when it has part stacks to put together
  items.stack_all()            the same for every bag on you that has any, one a second. How many bags
  items.order('kind')          the order the game shows its item lists in: 'kind', 'name', or nil for its own
  items.move(item, bag), items.drop(item), items.use(item), items.equip(item, slot)
Each of those gives true, or false and why.

Use and equip are the game's own commands. Move, drop and stack are the packets the game sends for them, so they go one
at a time with a wait between (send.lua), and the item is looked at again just before.
--]]

local ffi = require('ffi')
local send = require('lib.send')
local items = {}

local INVENTORY, TEMPORARY = 0, 3
local BAGS = {
    { 0, 'Inventory' }, { 3, 'Temporary' }, { 5, 'Mog Satchel' }, { 6, 'Mog Sack' }, { 7, 'Mog Case' },
    { 8, 'Wardrobe', gear = true }, { 10, 'Wardrobe 2', gear = true }, { 11, 'Wardrobe 3', gear = true },
    { 12, 'Wardrobe 4', gear = true }, { 13, 'Wardrobe 5', gear = true }, { 14, 'Wardrobe 6', gear = true },
    { 15, 'Wardrobe 7', gear = true }, { 16, 'Wardrobe 8', gear = true },
    -- the Mog House's: looked at anywhere, changed only with the game's own menus
    { 1, 'Mog Safe', far = true }, { 9, 'Mog Safe 2', far = true }, { 2, 'Storage', far = true }, { 4, 'Mog Locker', far = true },
}
local BAG = {}
for _, bag in ipairs(BAGS) do BAG[bag[1]] = bag end

-- /equip's names for the slots, by the game's numbers
local SLOTS = { [0] = 'main', 'sub', 'range', 'ammo', 'head', 'body', 'hands', 'legs', 'feet', 'neck', 'waist', 'ear1', 'ear2',
    'ring1', 'ring2', 'back' }
local CAN_USE = 0x200 -- in an item's flags
local ONE_PART = 4096 -- the item data comes in parts of this many ids

-- Seconds between two stacks of the same bag: the server logs a player out for asking for those too fast
local STACK_WAIT = 5
local next_stack = {} -- by bag

-------------------------------------------------------------------------------
-- Reading
-------------------------------------------------------------------------------

local rows, loaded = {}, {}

-- What an item is, or nil while it's still to be read: one part of the item data a call, so opening a bag doesn't stall
function items.about(id, budget)
    if rows[id] ~= nil then return rows[id] end
    local part = math.floor(id / ONE_PART)
    if not loaded[part] then
        if budget.parts == 0 then return nil end
        budget.parts, loaded[part] = budget.parts - 1, true
    end
    rows[id] = vana.gamedata.items[id] or vana.game.item(id) or { name = 'Item ' .. id }
    return rows[id]
end

local about = items.about

local function kind_of(row)
    if row.category == 'weapon' or row.category == 'armor' then return 'gear' end
    if row.category == 'usable' then return 'usable' end
    return 'other'
end

local function worn_places()
    local worn = {}
    for _, place in pairs(vana.game.equipment() or {}) do
        if place.index ~= 0 then worn[place.container .. ':' .. place.index] = true end
    end
    return worn
end

function items.bags()
    local out = {}
    for _, bag in ipairs(BAGS) do
        local content = vana.game.container(bag[1])
        if content ~= nil and content.capacity > 1 then
            local used = 0
            for i = 1, content.capacity - 1 do
                if content[i] ~= nil and content[i].id ~= 0 then used = used + 1 end
            end
            if bag[1] ~= TEMPORARY or used > 0 then
                out[#out + 1] = { id = bag[1], name = bag[2], used = used, size = content.capacity - 1 }
            end
        end
    end
    return out
end

-- The second value is false while some of the names are still being read
function items.list(bag)
    local content, out, budget, whole = vana.game.container(bag), {}, { parts = 1 }, true
    if content == nil then return out, true end
    local worn = worn_places()
    for index = 1, content.capacity - 1 do
        local slot = content[index]
        if slot ~= nil and slot.id ~= 0 then
            local row = about(slot.id, budget)
            whole = whole and row ~= nil
            row = row or { name = '...' }
            local on = worn[bag .. ':' .. index] == true
            out[#out + 1] = {
                bag = bag, index = index, id = slot.id, count = slot.count, row = row, name = row.name, text = row.description or '',
                kind = kind_of(row), stack = row.stack or 1, worn = on,
                busy = on or slot.flags ~= 0, -- worn, a linkshell in use, or in the bazaar
            }
        end
    end
    return out, whole
end

-------------------------------------------------------------------------------
-- Doing
-------------------------------------------------------------------------------

local function command_name(item)
    return vana.encoding.to_shift_jis(item.name)
end

function items.use(item)
    local on_self = bit.band(item.row.targets or 1, 1) ~= 0
    vana.chat.run(('/item "%s" %s'):format(command_name(item), on_self and '<me>' or '<t>'))
    return true
end

function items.equip(item, slot)
    vana.chat.run(('/equip %s "%s"'):format(SLOTS[slot], command_name(item)))
    return true
end

-- Whether the item is still where it was, and free
local function still_there(item)
    local content = vana.game.container(item.bag)
    local slot = content and content[item.index]
    if slot == nil or slot.id ~= item.id or slot.count ~= item.count then return false, 'It has moved' end
    if slot.flags ~= 0 or worn_places()[item.bag .. ':' .. item.index] then return false, 'It\'s in use' end
    return true
end

local function count_bytes(count)
    return ffi.string(ffi.new('uint32_t[1]', count), 4)
end

local function room_in(bag)
    local content = vana.game.container(bag)
    for index = 1, content and content.capacity - 1 or 0 do
        if content[index] ~= nil and content[index].id == 0 then return true end
    end
    return false
end

-- Whether an item could go in a bag at all
function items.fits(item, bag)
    local to, from = BAG[bag], BAG[item.bag]
    return to ~= nil and bag ~= item.bag and not to.far and not from.far and bag ~= TEMPORARY and item.bag ~= TEMPORARY
        and (not to.gear or item.kind == 'gear')
end

function items.move(item, bag)
    if not items.fits(item, bag) then return false, 'It can\'t go there' end
    local ok, why = still_there(item)
    if not ok then return false, why end
    if not room_in(bag) then return false, BAG[bag][2] .. ' is full' end
    return send.now(0x029, count_bytes(item.count) .. string.char(item.bag, bag, item.index, 0x52)) -- 52h: any free place
end

function items.drop(item)
    if item.bag ~= INVENTORY then return false, 'Only from the inventory' end
    local ok, why = still_there(item)
    if not ok then return false, why end
    return send.now(0x028, count_bytes(item.count) .. string.char(item.bag, item.index, 0, 0))
end

function items.can_stack(bag)
    return BAG[bag] ~= nil and not BAG[bag].far and bag ~= TEMPORARY
end

function items.stack(bag)
    if not items.can_stack(bag) then return false, 'Not here' end
    local now = vana.time.clock()
    if now < (next_stack[bag] or 0) then return false, 'Wait a moment' end
    local ok, why = send.now(0x03A, string.char(bag, 0, 0, 0))
    if ok then next_stack[bag] = now + STACK_WAIT end
    return ok, why
end

-- Whether a bag has two part stacks of the same item, both free to be put together
function items.has_parts(bag)
    local content, seen = vana.game.container(bag), {}
    for index = 1, content and content.capacity - 1 or 0 do
        local slot = content[index]
        if slot ~= nil and slot.id ~= 0 and slot.flags == 0 then
            if seen[slot.id] == nil then
                seen[slot.id] = slot.count
            else
                local stack = about(slot.id, { parts = 1 }).stack or 1
                if slot.count < stack and seen[slot.id] < stack then return true end
                seen[slot.id] = math.min(seen[slot.id], slot.count)
            end
        end
    end
    return false
end

local has_parts = items.has_parts

function items.stack_all()
    local count = 0
    if send.left() > 0 then return 0 end -- still on the last lot
    for _, bag in ipairs(items.bags()) do
        if items.can_stack(bag.id) and has_parts(bag.id) and vana.time.clock() >= (next_stack[bag.id] or 0) then
            count = count + 1
            send.later(function ()
                if not has_parts(bag.id) then return end
                next_stack[bag.id] = vana.time.clock() + STACK_WAIT
                return 0x03A, string.char(bag.id, 0, 0, 0)
            end)
        end
    end
    return count
end

-- The order of the game's own item lists, by VanaCore's vana.sort: only how they're shown, nothing is moved. One addon
-- at a time has it, so this gives false and who when another does.
function items.order(by)
    if vana.sort == nil then return false, 'Needs a newer VanaCore' end
    if by == nil then return vana.sort.items(nil) end
    local order = {}
    if by == 'name' then
        for id = 1, 65534 do order[id] = 1 end
        return vana.sort.items(order, { within = 'az' })
    end
    local rank = { usable = 1, gear = 2, other = 3 }
    for _, bag in ipairs(items.bags()) do
        local content = vana.game.container(bag.id)
        for index = 1, content and content.capacity - 1 or 0 do
            local id = content[index] and content[index].id or 0
            if id ~= 0 and id < 65535 and order[id] == nil then order[id] = rank[kind_of(about(id, { parts = 1 }))] end
        end
    end
    return vana.sort.items(order)
end

local function can_wear(row)
    local me = vana.game.player()
    return me ~= nil and bit.band(row.jobs or 0, bit.lshift(1, me.main_job)) ~= 0 and (row.level or 0) <= me.main_job_level
end

-- What can be done with an item, in the order it's shown. `leaves`: the menu has to close first, as the game's does.
function items.actions(item)
    local out = {}
    local function add(label, act, more)
        local action = { label = label, act = act }
        for k, v in pairs(more or {}) do action[k] = v end
        out[#out + 1] = action
    end
    local row = item.row
    local can_use = bit.band(row.flags or 0, CAN_USE) ~= 0
    if can_use and (item.worn or (item.kind ~= 'gear' and (item.bag == INVENTORY or item.bag == TEMPORARY))) then
        add('Use', function () return items.use(item) end, { leaves = true })
    end
    local worn_from = item.bag == INVENTORY or (BAG[item.bag] or {}).gear
    if item.kind == 'gear' and not item.worn and worn_from and can_wear(row) then
        for slot = 0, 15 do
            if bit.band(row.slots or 0, bit.lshift(1, slot)) ~= 0 then
                add('Equip: ' .. SLOTS[slot], function () return items.equip(item, slot) end)
            end
        end
    end
    if not item.busy then
        for _, bag in ipairs(items.bags()) do
            if items.fits(item, bag.id) and bag.used < bag.size then
                add('Move to ' .. bag.name, function () return items.move(item, bag.id) end)
            end
        end
        if item.bag == INVENTORY then
            add('Drop', function () return items.drop(item) end, { confirm = ('Drop %s x%d? It can\'t be undone.'):format(item.name, item.count) })
        end
    end
    return out
end

return items
