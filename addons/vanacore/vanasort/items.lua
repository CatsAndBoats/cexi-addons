--[[
The index: every item's group, slot, rarity, level and name, made from VanaCore's game data (libs\gamedata\items_*.lua).

Those files are 18 MB of Lua, so vana.gamedata isn't asked: it would keep all of it in this addon's memory. Each part is
read on its own, a few frames apart, what the orders need is kept, and the rest is let go. The result is written to
settings\addons\vanasort\items.txt and read from there the next time, until VanaCore brings newer game data.
--]]

local O = require('order')

local I = { items = {}, names = {}, ready = false, failed = nil, done = 0, parts = 0 }

local VERSION = 1 -- raise it when O.classify, its groups or the file's lines change
local FILE = 'items.txt'

local function read_cache(stamp)
    local text = vana.settings.read(FILE)
    if type(text) ~= 'string' or text:match('^[^\n]*') ~= stamp then return false end
    local items, names, n = {}, {}, 0
    for id, group, slot, rarity, level, ah, name in text:gmatch('\n(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t([^\n]*)') do
        id, group, slot, rarity = tonumber(id), tonumber(group), tonumber(slot), tonumber(rarity)
        if O.GROUPS[group] == nil or O.SLOTS[slot] == nil or O.RARITIES[rarity] == nil then return false end
        items[id] = { group = group, slot = slot, rarity = rarity, level = tonumber(level), ah = tonumber(ah) }
        names[id] = name
        n = n + 1
    end
    if n == 0 or text:sub(-40):match('\nend (%d+)\n$') ~= tostring(n) then return false end -- (cut short, or edited)
    I.items, I.names = items, names
    return true
end

local function write_cache(stamp)
    local lines, n = { stamp }, 0
    for id, item in pairs(I.items) do
        n = n + 1
        lines[#lines + 1] = table.concat({ id, item.group, item.slot, item.rarity, item.level, item.ah, I.names[id] }, '\t')
    end
    lines[#lines + 1] = 'end ' .. n .. '\n'
    local ok, why = vana.settings.write(FILE, table.concat(lines, '\n'))
    if not ok then vana.log('vanasort: ' .. FILE .. " couldn't be written: " .. tostring(why)) end
end

-- Makes the index ready, then calls fn(). Run as a task (it waits between the parts).
function I.load(fn)
    local meta = (vana.gamedata.tables() or {}).items
    if meta == nil or type(meta.parts) ~= 'table' then
        I.failed = "VanaCore's item data isn't there"
        return
    end
    local stamp = ('vanasort items %d %s %s'):format(VERSION, tostring(meta.generated), tostring(meta.rows))
    if not read_cache(stamp) then
        local parts = {}
        for part in pairs(meta.parts) do parts[#parts + 1] = part end
        table.sort(parts)
        I.parts = #parts
        for at, part in ipairs(parts) do
            coroutine.sleepf(10)
            local chunk, why = loadfile(vana.paths.addons .. '\\vanacore\\libs\\gamedata\\items_' .. part .. '.lua')
            local ok, rows = false, why
            if chunk ~= nil then ok, rows = pcall(chunk) end
            if not ok or type(rows) ~= 'table' then
                I.failed = "VanaCore's item data couldn't be read"
                vana.log(('vanasort: items_%s.lua: %s'):format(tostring(part), tostring(rows)))
                return
            end
            for id, row in pairs(rows) do
                I.items[id] = O.classify(row)
                I.names[id] = (tostring(row.name or ('Item ' .. id)):gsub('[\t\r\n]', ' '))
            end
            I.done = at
        end
        write_cache(stamp)
    end
    I.ready = true
    fn()
end

return I
