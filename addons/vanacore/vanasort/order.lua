--[[
The orders: which group, slot, rarity and level an item has, and the rank each item gets from the player's choices.
Nothing here touches the game or the window, so tools/vanasort_test.lua runs it outside the game.

An item in the index (items.lua) is { group, slot, rarity, level, ah }:
  group   a number into O.GROUPS
  slot    1 to 14 in O.SLOTS' order, 15 for what isn't worn
  rarity  1 Rare and Ex, 2 Rare, 3 Ex, 4 neither
  level   its level (an item level piece's item level), 0 for what has none
  ah      its auction house category, 0 for none
--]]

local O = {}

-- In the order they come in until the player moves them
O.GROUPS = {
    { id = 'slips', name = 'Storage slips' },
    { id = 'crystals', name = 'Crystals' },
    { id = 'usable', name = 'Medicines and usables' },
    { id = 'food', name = 'Food' },
    { id = 'tools', name = 'Ninja tools' },
    { id = 'scrolls', name = 'Scrolls and dice' },
    { id = 'ammo', name = 'Ammunition' },
    { id = 'weapons', name = 'Weapons' },
    { id = 'armor', name = 'Armor' },
    { id = 'accessories', name = 'Accessories' },
    { id = 'materials', name = 'Crafting materials' },
    { id = 'fishing', name = 'Fish and fishing' },
    { id = 'furnishings', name = 'Furnishings' },
    { id = 'other', name = 'Everything else' },
}
O.GROUP = {} -- id -> its number
for i, group in ipairs(O.GROUPS) do O.GROUP[group.id] = i end

O.SLOTS = { 'Main', 'Sub', 'Range', 'Ammo', 'Head', 'Neck', 'Ears', 'Body', 'Hands', 'Rings', 'Back', 'Waist', 'Legs', 'Feet', 'Not worn' }
O.NOT_WORN = #O.SLOTS
O.RARITIES = { 'Rare/Ex', 'Rare', 'Ex', 'Normal' }

O.KEYS = {
    { id = 'type', name = 'Item type' },
    { id = 'slot', name = 'Equipment slot' },
    { id = 'rarity', name = 'Rarity (Rare/Ex first)' },
    { id = 'level', name = 'Level, high to low' },
    { id = 'level_up', name = 'Level, low to high' },
    { id = 'ah', name = 'Auction house category' },
    { id = 'name', name = 'Name only' },
}
O.KEY = {}
for _, key in ipairs(O.KEYS) do O.KEY[key.id] = key end

-------------------------------------------------------------------------------
-- What an item is, from its row in VanaCore's game data
-------------------------------------------------------------------------------

-- the slots field's bits, as the item DATs have them -> O.SLOTS
local SLOT_BITS = {
    { 0x0001, 1 }, { 0x0002, 2 }, { 0x0004, 3 }, { 0x0008, 4 }, { 0x0010, 5 }, { 0x0200, 6 }, { 0x1800, 7 }, { 0x0020, 8 },
    { 0x0040, 9 }, { 0x6000, 10 }, { 0x8000, 11 }, { 0x0400, 12 }, { 0x0080, 13 }, { 0x0100, 14 },
}
local RARE, EX = 0x8000, 0x4000 -- the flags field's

local function set(...)
    local out = {}
    for _, v in ipairs({ ... }) do out[v] = true end
    return out
end
-- auction house categories
local AH_FOOD = set(52, 53, 54, 55, 56, 57, 58)
local AH_SCROLLS = set(28, 29, 30, 31, 32, 45, 60)
local AH_MATERIALS = set(38, 39, 40, 41, 42, 43, 44, 50, 59, 63)
local AH_FISHING = set(47, 51)

local function slot_of(slots)
    for _, entry in ipairs(SLOT_BITS) do
        if bit.band(slots, entry[1]) ~= 0 then return entry[2] end
    end
    return O.NOT_WORN
end

-- By the client's own fields (type, slots) where they say enough, else by the auction house category
local function group_of(row, slot)
    local kind, ah = row.type or 0, row.ah or 0
    if kind == 27 then return 'slips' end
    if kind == 8 or ah == 35 then return 'crystals' end
    if AH_FISHING[ah] or kind == 3 then return 'fishing' end
    if slot == 4 or ah == 15 then return 'ammo' end
    if kind == 4 then return 'weapons' end
    if kind == 5 and slot ~= O.NOT_WORN then
        return (slot == 6 or slot == 7 or slot == 10 or slot == 11 or slot == 12) and 'accessories' or 'armor'
    end
    if kind == 10 or kind == 12 or kind == 14 or ah == 34 then return 'furnishings' end
    if ah == 49 then return 'tools' end
    if AH_FOOD[ah] then return 'food' end
    if AH_SCROLLS[ah] then return 'scrolls' end
    if AH_MATERIALS[ah] then return 'materials' end
    if kind == 7 then return 'usable' end
    return 'other'
end

function O.classify(row)
    local slot = slot_of(row.slots or 0)
    local flags = row.flags or 0
    local rare, ex = bit.band(flags, RARE) ~= 0, bit.band(flags, EX) ~= 0
    return {
        group = O.GROUP[group_of(row, slot)], slot = slot,
        rarity = rare and ex and 1 or rare and 2 or ex and 3 or 4,
        level = math.max(row.level or 0, row.item_level or 0), ah = row.ah or 0,
    }
end

-------------------------------------------------------------------------------
-- The ranks
-------------------------------------------------------------------------------

local LAST = 1023 -- (a key's numbers go from 0 to this)

-- The groups' ids in the player's order. What a saved order lacks (a group added since) goes after the rest; what it has
-- twice, or VanaSort doesn't know, is passed over. `of`: whose groups ({ groups, GROUP }, lists.lua's pages), or the items'.
function O.group_list(saved, of)
    local groups, known = of and of.groups or O.GROUPS, of and of.GROUP or O.GROUP
    local list, seen = {}, {}
    for _, id in ipairs(type(saved) == 'table' and saved or {}) do
        if known[id] ~= nil and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    for _, group in ipairs(groups) do
        if not seen[group.id] then list[#list + 1] = group.id end
    end
    return list
end

local function key_function(id, places)
    if id == 'type' then return function (item) return places[item.group] end end
    if id == 'slot' then return function (item) return item.slot end end
    if id == 'rarity' then return function (item) return item.rarity end end
    if id == 'level' then return function (item) return item.level > 0 and LAST - 1 - math.min(item.level, LAST - 1) or LAST end end
    if id == 'level_up' then return function (item) return item.level > 0 and math.min(item.level, LAST - 1) or LAST end end
    if id == 'ah' then return function (item) return item.ah > 0 and item.ah or LAST end end
    return function () return 0 end -- name, none: every item the same, so what comes after decides
end

-- `full` with the ids of `part` in part's order, in the places they had between them; the rest stay where they are
function O.merged(full, part)
    local mine, out, at = {}, {}, 0
    for _, id in ipairs(part) do mine[id] = true end
    for i, id in ipairs(full) do
        if mine[id] then
            at = at + 1
            out[i] = part[at]
        else
            out[i] = id
        end
    end
    return out
end

-- An item that's in a category but not in the index
local UNKNOWN = O.classify({})

-- choice: { first, second (a key's id, or 'none'), groups, own, of }. -> { [item id] = rank }, 1 the first; items that tie
-- share one. own: the player's categories, { [item id] = category } (categories.lua), and `of` the groups with those in it.
-- By type, a category has its place among the types; by anything else, the categories come first. In one, its items go by
-- what's left of the choice.
function O.ranks(items, choice)
    local places, own_places, own = {}, {}, choice.own or {}
    for place, id in ipairs(O.group_list(choice.groups, choice.of)) do
        if O.GROUP[id] ~= nil then places[O.GROUP[id]] = place else own_places[id] = place end
    end
    local first, second = key_function(choice.first, places), key_function(choice.second, places)
    local by_type, step = choice.first == 'type', LAST + 1
    local value, rank_of, distinct = {}, {}, {}
    local function add(id, item)
        local category, v = own[id], nil
        if by_type then
            v = (category ~= nil and own_places[category.id] or first(item)) * step + second(item)
        else
            v = ((category ~= nil and own_places[category.id] or LAST) * step + first(item)) * step + second(item)
        end
        value[id] = v
        if not rank_of[v] then
            rank_of[v] = true
            distinct[#distinct + 1] = v
        end
    end
    for id, item in pairs(items) do add(id, item) end
    for id in pairs(own) do
        if items[id] == nil then add(id, UNKNOWN) end
    end
    table.sort(distinct)
    for rank, v in ipairs(distinct) do rank_of[v] = rank end
    local ranks = {}
    for id, v in pairs(value) do ranks[id] = rank_of[v] end
    return ranks
end

-- The preview: a bag's slots ({ id, count }) in the order the ranks put them, as VanaCore's comparison does: the lower rank
-- first, what has none last, then by name (by_name) or the item's number (near enough the game's own order)
function O.sorted(slots, ranks, names, by_name)
    local out = {}
    for at, slot in ipairs(slots) do
        out[at] = { id = slot.id, count = slot.count, rank = ranks[slot.id] or math.huge, name = (names[slot.id] or ''):lower(), at = at }
    end
    table.sort(out, function (a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if by_name and a.name ~= b.name then return a.name < b.name end
        if a.id ~= b.id then return a.id < b.id end
        return a.at < b.at
    end)
    return out
end

-- The heading an item is under in the preview, for the first key; nil for a key without headings
function O.heading(item, key)
    if key == 'name' or key == 'ah' then return nil end
    if item == nil then return 'Not known' end
    if key == 'type' then return O.GROUPS[item.group].name end
    if key == 'slot' then return O.SLOTS[item.slot] end
    if key == 'rarity' then return O.RARITIES[item.rarity] end
    return item.level > 0 and ('Level ' .. item.level) or 'No level'
end

return O
