-- Item icons, straight from the game's DATs through its resource manager (the Auction House's way: GetItemById is
-- vtable slot 5 of vana.ashita.object('resources'); the icon is a bitmap in the item's record that D3DX reads).
-- Textures are kept for the items drawn lately and the oldest let go past a limit.
local ffi = require('ffi')
local U = require('ui')

local I = {}

pcall(ffi.cdef, [[
typedef struct { uint16_t AbilityId; int8_t Level; uint8_t Unknown0000; } bes_IMonAbility;
typedef struct {
    uint32_t Id; uint16_t Flags; uint16_t StackSize; uint16_t Type; uint16_t ResourceId; uint16_t Targets;
    uint16_t Level; uint16_t Slots; uint16_t Races; uint32_t Jobs; uint16_t SuperiorLevel; uint16_t ShieldSize;
    uint8_t MaxCharges; uint16_t CastTime; uint16_t CastDelay; uint32_t RecastDelay; uint16_t BaseItemId;
    uint16_t ItemLevel; uint16_t Damage; uint16_t Delay; uint16_t DPS; uint8_t Skill; uint8_t JugSize;
    uint32_t WeaponUnknown0000; uint8_t Range; uint8_t AreaRange; uint8_t AreaShapeType; uint8_t AreaCursorTargetType;
    uint16_t Element; uint32_t Storage; uint32_t AttachmentFlags;
    uint16_t InstinctCost;
    uint16_t MonstrosityId; char MonstrosityName[0x20]; uint8_t MonstrosityData[0x0A];
    bes_IMonAbility MonstrosityAbilities[0x10];
    uint16_t PuppetSlotId; uint32_t PuppetElements;
    uint8_t SlipData[0x46];
    uint16_t UsableData0000; uint32_t UsableData0001; uint32_t UsableData0002;
    uint32_t Article;
    const char* Name[3]; const char* Description[3]; const char* LogNameSingular[3]; const char* LogNamePlural[3];
    uint32_t ImageSize; uint8_t ImageType; uint8_t ImageName[0x10]; uint8_t Bitmap[0x980];
} bes_IItem;
]])

local get_item = nil
local function resources()
    if get_item ~= nil then return get_item end
    local ok, res = pcall(vana.ashita.object, 'resources')
    if not ok or res == nil then return nil end
    local ptr = ffi.cast('void*', res)
    local fn = ffi.cast('void* (__thiscall *)(void*, uint32_t)', ffi.cast('void***', ptr)[0][5])
    get_item = function (id)
        local p = fn(ptr, id)
        if p == nil then return nil end
        return ffi.cast('bes_IItem*', p)
    end
    return get_item
end

local icons, count, tick = {}, 0, 0
local LIMIT = 160

function I.icon(id)
    tick = tick + 1
    local e = icons[id]
    if e ~= nil then
        e.used = tick
        return e.tex
    end
    local tex = nil
    local ok, err = pcall(function ()
        local get = resources()
        local it = get and get(id) or nil
        if it == nil then return end
        local size = math.min(tonumber(it.ImageSize) or 0, 0x980)
        if size > 0 then tex = U.texture_from_memory('bes_icon' .. id, ffi.string(it.Bitmap, size)) end
    end)
    if not ok then vana.log('bestiary icon ' .. tostring(id) .. ': ' .. tostring(err)) end
    icons[id] = { tex = tex, used = tick }
    count = count + 1
    if count > LIMIT then
        local list = {}
        for k, v in pairs(icons) do list[#list + 1] = { k, v.used } end
        table.sort(list, function (a, b) return a[2] < b[2] end)
        for i = 1, math.floor(#list / 3) do
            U.release_texture('bes_icon' .. list[i][1])
            icons[list[i][1]] = nil
            count = count - 1
        end
    end
    return tex
end

function I.release()
    for id in pairs(icons) do U.release_texture('bes_icon' .. id) end
    icons, count = {}, 0
end

-- the item's description, as the game shows it (gamedata first: UTF-8 and the element words already done)
function I.description(id)
    local ok, it = pcall(function () return vana.gamedata.items[id] end)
    if ok and it and type(it.description) == 'string' and it.description ~= '' then return it.description end
    return nil
end

return I
