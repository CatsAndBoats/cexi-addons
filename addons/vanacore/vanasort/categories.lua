--[[
The player's own categories of items: a name, and the items they've put in it. An item is in one at most, and in its
category it's out of its own type.

Nothing here touches the game or the window, so tools/vanasort_test.lua runs it outside the game. The settings hold the
categories as a list of { id = 'own_1', name = 'Raid gear', items = { item ids } }, and their places among the item types in
the types' own order (order.lua's O.group_list, which takes both).
--]]

local C = { MOST = 50, NAME = 30 } -- how many there can be, and the longest name

local function trimmed(name)
    return type(name) == 'string' and name:gsub('%c', ' '):gsub('^%s+', ''):gsub('%s+$', '') or ''
end

-- The settings' list as it should be: edited by hand, it could hold anything. An item in two is the first one's.
function C.clean(saved)
    local list, ids, taken = {}, {}, {}
    for _, entry in ipairs(type(saved) == 'table' and saved or {}) do
        local id = type(entry) == 'table' and type(entry.id) == 'string' and entry.id:match('^own_%d+$') or nil
        if id ~= nil and not ids[id] and #list < C.MOST then
            ids[id] = true
            local name = trimmed(entry.name)
            local category = { id = id, name = name ~= '' and name or 'My category', items = {} }
            for _, item in ipairs(type(entry.items) == 'table' and entry.items or {}) do
                if type(item) == 'number' and item % 1 == 0 and item > 0 and item < 65535 and not taken[item] then
                    taken[item] = true
                    category.items[#category.items + 1] = item
                end
            end
            list[#list + 1] = category
        end
    end
    return list
end

-- { [item id] = its category }
function C.by_item(list)
    local out = {}
    for _, category in ipairs(list) do
        for _, item in ipairs(category.items) do out[item] = category end
    end
    return out
end

-- The item types with the categories after them, as a page has them: the list, and { [id] = its number }
function C.with_types(list, types)
    local groups, GROUP = {}, {}
    for _, group in ipairs(types) do groups[#groups + 1] = group end
    for _, category in ipairs(list) do groups[#groups + 1] = category end
    for i, group in ipairs(groups) do GROUP[group.id] = i end
    return groups, GROUP
end

-- A new one at the list's end, or nil when there are as many as there can be
function C.add(list)
    if #list >= C.MOST then return nil end
    local last, names = 0, {}
    for _, category in ipairs(list) do
        last = math.max(last, tonumber(category.id:match('%d+$')))
        names[category.name] = true
    end
    local name, n = 'My category', 1
    while names[name] do
        n = n + 1
        name = 'My category ' .. n
    end
    local category = { id = 'own_' .. (last + 1), name = name, items = {} }
    list[#list + 1] = category
    return category
end

function C.remove(list, category)
    for i, entry in ipairs(list) do
        if entry == category then return table.remove(list, i) end
    end
end

-- False, and the old name kept, for one with nothing in it
function C.rename(category, name)
    name = trimmed(name)
    if name == '' or name == category.name then return false end
    category.name = name
    return true
end

-- The item put in `category`, out of the one it was in; nil for in none. Whether that changed anything.
function C.put(list, item, category)
    local was = C.by_item(list)[item]
    if was == category then return false end
    if was ~= nil then
        for i, id in ipairs(was.items) do
            if id == item then
                table.remove(was.items, i)
                break
            end
        end
    end
    if category ~= nil then category.items[#category.items + 1] = item end
    return true
end

-- The ids of the items a search finds in `names` ({ [id] = name }), `most` at most: those that start with the text first,
-- then A to Z. A single letter finds nothing.
function C.find(names, text, most)
    text = trimmed(text):lower()
    if #text < 2 then return {}, 0 end
    local found = {}
    for id, name in pairs(names) do
        local lower = name:lower()
        local at = lower:find(text, 1, true)
        if at ~= nil then found[#found + 1] = { id = id, name = lower, late = at > 1 and 1 or 0 } end
    end
    table.sort(found, function (a, b)
        if a.late ~= b.late then return a.late < b.late end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    local ids = {}
    for i = 1, math.min(#found, most) do ids[i] = found[i].id end
    return ids, #found
end

return C
