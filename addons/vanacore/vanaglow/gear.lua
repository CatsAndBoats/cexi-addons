--[[
The player's gear: what's worn that can glow (now.worn, situations.lua), and every weapon and piece of armour they have, for a
situation to be for one of them.

The bags are read one at a time, and only while a situation's list of them shows: the inventory, the wardrobes, and the rest as
far as the game has them.

Called with what vanaglow.lua shares (its V).
--]]

local SI = require('situations')

local BAGS = { 0, 8, 10, 11, 12, 13, 14, 15, 16, 5, 6, 7, 1, 9, 2, 4 } -- (not the temporary items' or the recycle bin)
local GROUPS = { { 'main', 'Weapons' }, { 'shield', 'Shields' }, { 'ranged', 'Ranged' }, { 'head', 'Head' }, { 'body', 'Body' }, { 'hands', 'Hands' },
    { 'legs', 'Legs' }, { 'feet', 'Feet' } }
local WORN = { { 'main', 'Main hand' }, { 'sub', 'Off hand' }, { 'shield', 'Shield' }, { 'ranged', 'Ranged' }, { 'head', 'Head' }, { 'body', 'Body' },
    { 'hands', 'Hands' }, { 'legs', 'Legs' }, { 'feet', 'Feet' } }
local ITEMS_A_FRAME = 16 -- an item's first look reads it from the disk
local AGAIN = 0.25       -- seconds from one bag to the next, once all have been read

return function (V)
    local GE = {}
    local items = {}  -- by id: { name, piece, slots, skill, shield_size }
    local owned = {}  -- { [item id] = true }, as of the last time round the bags
    local found, new = {}, {} -- ... and this time; the ids still to be looked up
    local at, whose, next_at, first = 1, nil, 0, true
    local made = nil  -- the list as it was last made, and what it was made of

    function GE.item(id)
        if items[id] == nil then
            local item = vana.game.item(id)
            items[id] = item == nil and { name = 'Item ' .. id }
                or { name = item.name or ('Item ' .. id), piece = SI.piece_of(item), slots = item.slots, skill = item.skill, shield_size = item.shield_size }
        end
        return items[id]
    end

    -- What's worn, nil while the game has no inventory yet
    function GE.worn()
        local worn = vana.game.equipment()
        if worn == nil then return nil end
        local ids, bags = {}, {}
        for slot = 0, 8 do
            local each = worn[slot]
            if each ~= nil and (each.index or 0) ~= 0 then
                if bags[each.container] == nil then bags[each.container] = vana.game.container(each.container) or {} end
                local item = bags[each.container][each.index]
                ids[slot] = item ~= nil and item.id or 0
            end
        end
        return SI.worn(ids, GE.item)
    end

    -- The next bag read, and a few of the items in them looked up. Each frame the list may show.
    function GE.tick(t)
        if whose ~= V.id then
            whose, owned, found, new, at, first, made = V.id, {}, {}, {}, 1, true, nil
        end
        for _ = 1, ITEMS_A_FRAME do
            local id = table.remove(new)
            if id == nil then break end
            GE.item(id)
            made = nil
        end
        if not first and t < next_at and next_at - t <= AGAIN then return end
        next_at = t + AGAIN
        local bag = vana.game.container(BAGS[at])
        if bag == nil and at == 1 then return end -- (the inventory isn't there yet)
        for i = 1, bag ~= nil and (bag.capacity or 81) - 1 or 0 do
            local id = bag[i] ~= nil and bag[i].id or 0
            if id ~= 0 and not found[id] then
                found[id] = true
                if items[id] == nil then new[#new + 1] = id end
                if not owned[id] then owned[id], made = true, nil end
            end
        end
        at = at + 1
        if at <= #BAGS then return end
        for id in pairs(owned) do if not found[id] then made = nil end end -- (gone since)
        owned, found, at, first = found, {}, 1, false
    end

    local function by_name(a, b)
        if a[2]:lower() ~= b[2]:lower() then return a[2]:lower() < b[2]:lower() end
        return a[1] < b[1]
    end

    -- The pieces as a dropdown's options: what's worn, then the rest by where it goes. `value`, the one picked, is there whether
    -- or not the player still has it
    local function list(worn, value)
        local out, taken = {}, {}
        if value == 0 then out[1] = { 0, 'Pick a piece' } end
        for _, each in ipairs(WORN) do
            local id = worn[each[1]]
            if id ~= nil and not taken[id] then
                if next(taken) == nil then out[#out + 1] = { header = 'Worn now' } end
                taken[id] = true
                out[#out + 1] = { id, ('%s (%s)'):format(GE.item(id).name, each[1] == 'main' and worn.sub == id and 'Both hands' or each[2]) }
            end
        end
        local groups = {}
        local function put(id)
            local item = items[id]
            local piece = item ~= nil and (item.piece or id == value and 'main') or nil
            if piece == nil or taken[id] then return end
            taken[id] = true
            groups[piece] = groups[piece] or {}
            table.insert(groups[piece], { id, item.name })
        end
        if value ~= 0 then
            GE.item(value)
            put(value)
        end
        for id in pairs(owned) do put(id) end
        for _, group in ipairs(GROUPS) do
            if groups[group[1]] ~= nil then
                table.sort(groups[group[1]], by_name)
                out[#out + 1] = { header = group[2] }
                for _, each in ipairs(groups[group[1]]) do out[#out + 1] = each end
            end
        end
        return out
    end
    function GE.options(value)
        local worn, key = V.now.worn or {}, ''
        for _, each in ipairs(WORN) do key = key .. (worn[each[1]] or 0) .. ' ' end
        if made == nil or made.key ~= key then made = { key = key, by = {} } end
        if made.by[value] == nil then made.by[value] = list(worn, value) end
        return made.by[value]
    end

    -- The pieces that item is on now, or where it would be: { [piece] = true }
    function GE.on(id)
        local out = {}
        for piece, each in pairs(V.now.worn or {}) do if each == id then out[piece] = true end end
        if next(out) == nil and id ~= 0 and GE.item(id).piece ~= nil then out[GE.item(id).piece] = true end
        return out
    end

    return GE
end
