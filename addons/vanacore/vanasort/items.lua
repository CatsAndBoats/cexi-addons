--[[
The index: every item's group, slot, rarity, level and name, made from VanaCore's game data (libs\gamedata\items_*.lua).

Those files are 18 MB of Lua, so vana.gamedata isn't asked: it would keep all of it in this addon's memory. Each part is
read on its own, a few frames apart, what the orders need is kept, and the rest is let go. The result is written to
settings\addons\vanasort\items.txt and read from there the next time, until VanaCore brings newer game data.

That data is CatsEyeXI's, or retail's there from the VanaCore that has both. Where it isn't the player's own server's, some
items aren't in it and others have another name, level or slot. So each item the player has is asked of their own game's files (I.learn), which are right whatever the server,
and its answer goes before the data's. It's in the index until the addon unloads, and not in the file.
--]]

local ffi = require('ffi')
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

-- One part's rows: true and them, or false and why not. vana.gamedata.part gives retail's on retail; a VanaCore without it
-- has the one file.
local function read_part(part)
    if type(vana.gamedata.part) == 'function' then
        local rows, why = vana.gamedata.part('items', part)
        return rows ~= nil, rows or why
    end
    local chunk, why = loadfile(vana.paths.addons .. '\\vanacore\\libs\\gamedata\\items_' .. part .. '.lua')
    if chunk == nil then return false, why end
    return pcall(chunk)
end

-- Makes the index ready, then calls fn(). Run as a task (it waits between the parts).
function I.load(fn)
    local meta = (vana.gamedata.tables() or {}).items
    if meta == nil or type(meta.parts) ~= 'table' then
        I.failed = "VanaCore's item data isn't there"
        return
    end
    local stamp = ('vanasort items %d %s %s %s'):format(VERSION, tostring(meta.data or 'catseyexi'), tostring(meta.generated), tostring(meta.rows))
    if not read_cache(stamp) then
        local parts = {}
        for part in pairs(meta.parts) do parts[#parts + 1] = part end
        table.sort(parts)
        I.parts = #parts
        for at, part in ipairs(parts) do
            coroutine.sleepf(10)
            local ok, rows = read_part(part)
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

-------------------------------------------------------------------------------
-- What the player has, from their own game's item files
-------------------------------------------------------------------------------

-- Ashita's IItem up to its names, as VanaCore gives it
pcall(ffi.cdef, [[
typedef struct { uint16_t AbilityId; int8_t Level; uint8_t Unknown0000; } vs_IMonAbility;
typedef struct {
    uint32_t Id; uint16_t Flags; uint16_t StackSize; uint16_t Type; uint16_t ResourceId; uint16_t Targets;
    uint16_t Level; uint16_t Slots; uint16_t Races; uint32_t Jobs; uint16_t SuperiorLevel; uint16_t ShieldSize;
    uint8_t MaxCharges; uint16_t CastTime; uint16_t CastDelay; uint32_t RecastDelay; uint16_t BaseItemId;
    uint16_t ItemLevel; uint16_t Damage; uint16_t Delay; uint16_t DPS; uint8_t Skill; uint8_t JugSize;
    uint32_t WeaponUnknown0000; uint8_t Range; uint8_t AreaRange; uint8_t AreaShapeType; uint8_t AreaCursorTargetType;
    uint16_t Element; uint32_t Storage; uint32_t AttachmentFlags;
    uint16_t InstinctCost;
    uint16_t MonstrosityId; char MonstrosityName[0x20]; uint8_t MonstrosityData[0x0A];
    vs_IMonAbility MonstrosityAbilities[0x10];
    uint16_t PuppetSlotId; uint32_t PuppetElements;
    uint8_t SlipData[0x46];
    uint16_t UsableData0000; uint32_t UsableData0001; uint32_t UsableData0002;
    uint32_t Article;
    const char* Name[3];
} vs_IItem;
]])

-- A row as the game data has them, but for the auction house category, which is the server's; nil for none.
-- GetItemById is slot 5 of the resource manager's vtable.
function I.client_row(id)
    local resources = vana.ashita.object('resources')
    if resources == nil then return nil end
    local ptr = ffi.cast('void*', resources)
    local found = ffi.cast('void* (__thiscall *)(void*, uint32_t)', ffi.cast('void***', ptr)[0][5])(ptr, id)
    if found == nil then return nil end
    local item = ffi.cast('vs_IItem*', found)
    local name = item.Name[2] -- (the English one, as the game data's names are; [0] is in the client's language)
    if name == nil then name = item.Name[0] end
    return {
        name = name ~= nil and vana.encoding.from_shift_jis(ffi.string(name)) or '', type = item.Type, slots = item.Slots, flags = item.Flags,
        level = item.Level, item_level = item.ItemLevel,
    }
end

local asked = {} -- [id] = true: answered, so it isn't asked for again
local AT_ONCE = 25 -- lookups a frame: each reads the item's record from the disk

function I.unasked(id) return I.ready and id > 0 and id < 65535 and not asked[id] end

-- The item as the game's record has it, put over the game data's. True when that changes the index.
local function take(id, row)
    local had, name = I.items[id], I.names[id]
    if row.name == '' or row.name == '.' then return false end -- (a blank record)
    local same = had ~= nil and row.name == name
    if same then row.ah = had.ah end -- (another item under the same id has another category)
    local item = O.classify(row)
    if same and item.group == had.group and item.slot == had.slot and item.rarity == had.rarity and item.level == had.level then
        return false
    end
    I.items[id], I.names[id] = item, row.name
    return true
end

-- Asks the game for those of `ids` ({ [id] = true }) it hasn't been asked for. True when the index isn't what it was.
-- Run as a task (it waits between the frames' worth).
function I.learn(ids)
    local changed, count = false, 0
    for id in pairs(ids) do
        if I.unasked(id) then
            count = count + 1
            if count % AT_ONCE == 0 then coroutine.sleepf(1) end
            local ok, row = pcall(I.client_row, id)
            if not ok then
                asked[id] = true
                if not I.failed_lookup then vana.log(('vanasort: item %d: %s'):format(id, tostring(row))) end
                I.failed_lookup = true
            elseif row ~= nil then
                asked[id] = true
                changed = take(id, row) or changed
            end
        end
    end
    return changed
end

return I
