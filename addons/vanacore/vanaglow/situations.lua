--[[
Which preset is on: Default, or the first of the player's rules that fits what's going on now. A rule is one or more
conditions, all of which must be so, and the preset for it: "in battle and at night: Ember". One for a weapon or a piece of armour
(SI.of_gear) is for that piece alone, over the preset the rest is in.

Nothing here touches the game (tools/vanaglow_test.lua runs it alone): what's going on (`now`) is handed in, vanaglow.lua's.
  now.zone       the zone's number
  now.kind       'town', 'field', 'dungeon' or 'other'
  now.mog        in the Mog House
  now.minute     the Vana'diel minute of the day, nil while it isn't known
  now.status     the character's status (0 standing, 1 fighting, 5 or 85 mounted, 33 resting)
  now.hpp        HP percent
  now.party      how many are in the party, the player too
  now.job        main job's number
  now.main       the main weapon's item id, 0 for none
  now.skill      its skill's number
  now.worn       what's worn that can glow, { [its piece in PR.PIECES] = item id } (SI.worn); nil while no rule asks
  now.enspells   which enspells are on the player, { [their place in SI.ENSPELLS] = true }
  now.runes      the Rune Fencer's runes on the player (SI.runes); .lead is the one that counts, its place in SI.RUNES
--]]

local SI = {}

-- Zones the server calls a town that are inside a building
local INSIDE = { [71] = true, [233] = true, [237] = true, [242] = true, [251] = true, [284] = true, [285] = true }

local function indoors(now)
    if now.mog then return true end
    if INSIDE[now.zone] then return true end
    return now.kind == 'dungeon' or now.kind == 'other'
end
local function day(now) return now.minute ~= nil and now.minute >= 360 and now.minute < 1080 end

SI.WEAPONS = {
    { 1, 'Hand-to-hand' }, { 2, 'Dagger' }, { 3, 'Sword' }, { 4, 'Great sword' }, { 5, 'Axe' }, { 6, 'Great axe' },
    { 7, 'Scythe' }, { 8, 'Polearm' }, { 9, 'Katana' }, { 10, 'Great katana' }, { 11, 'Club' }, { 12, 'Staff' },
}
SI.JOBS = { 'WAR', 'MNK', 'WHM', 'BLM', 'RDM', 'THF', 'PLD', 'DRK', 'BST', 'BRD', 'RNG', 'SAM', 'NIN', 'DRG', 'SMN', 'BLU',
            'COR', 'PUP', 'DNC', 'SCH', 'GEO', 'RUN' }

-- 0 is any of them. The status effects that go with each, whoever or whatever put it there: a spell, a summon, an item.
SI.ENSPELLS = { { 0, 'Any enspell' }, { 1, 'Enfire' }, { 2, 'Enblizzard' }, { 3, 'Enaero' }, { 4, 'Enstone' }, { 5, 'Enthunder' }, { 6, 'Enwater' },
    { 7, 'Enlight' }, { 8, 'Endark' }, { 9, 'Endrain' }, { 10, 'Enaspir' } }
local ENSPELL_OF = { [94] = 1, [95] = 2, [96] = 3, [97] = 4, [98] = 5, [99] = 6, [274] = 7, [277] = 1, [278] = 2, [279] = 3, [280] = 4, [281] = 5,
    [282] = 6, [288] = 8, [487] = 9, [488] = 10 }
-- Which of them are among these status effects (vana.game.player().buffs), into `out`
function SI.enspells(buffs, out)
    for i = 1, #SI.ENSPELLS - 1 do out[i] = nil end
    for _, buff in ipairs(buffs or {}) do
        if ENSPELL_OF[buff] ~= nil then out[ENSPELL_OF[buff]] = true end
    end
    return out
end

-- 0 is any of them. In the order of their status effects, 523 on.
SI.RUNES = { { 0, 'Any rune' }, { 1, 'Ignis' }, { 2, 'Gelus' }, { 3, 'Flabra' }, { 4, 'Tellus' }, { 5, 'Sulpor' }, { 6, 'Unda' }, { 7, 'Lux' }, { 8, 'Tenebrae' } }
-- Up to three are on at once, alike or not. The one there's most of leads; of as many, the newest. The status effects aren't in
-- the order they came, so the newest is the one there's more of than at the last look: `was` is what that gave.
function SI.runes(buffs, was)
    local out, most = { newest = was.newest }, 0
    for i = 1, #SI.RUNES - 1 do out[i] = 0 end
    for _, buff in ipairs(buffs or {}) do
        local i = buff - 522
        if out[i] ~= nil then out[i] = out[i] + 1 end
    end
    for i = 1, #SI.RUNES - 1 do
        if out[i] > (was[i] or 0) then out.newest = i end
        most = math.max(most, out[i])
    end
    if most == 0 then return out end
    if out[out.newest] == most then
        out.lead = out.newest
    elseif was.lead ~= nil and out[was.lead] == most then
        out.lead = was.lead
    else
        for i = 1, #SI.RUNES - 1 do if out[i] == most then out.lead = i break end end
    end
    return out
end

-- The equipment slots of what can glow but the off hand's, by piece: a grip, ammunition and the rest have nothing that's seen
SI.SLOTS = { main = 0, ranged = 2, head = 4, body = 5, hands = 6, legs = 7, feet = 8 }
local ORDER = { 'main', 'ranged', 'head', 'body', 'hands', 'legs', 'feet' }

-- Which piece an item is (vana.game.item's), wherever it is now: 'main' for any weapon a hand holds, nil for what can't glow
function SI.piece_of(item)
    local slots = item ~= nil and item.slots or 0
    if (item ~= nil and item.shield_size or 0) > 0 then return 'shield' end
    for _, piece in ipairs(ORDER) do
        if math.floor(slots / 2 ^ SI.SLOTS[piece]) % 2 == 1 then return piece end
    end
    return math.floor(slots / 2) % 2 == 1 and (item.skill or 0) > 0 and 'main' or nil
end

-- What's worn, by piece, from the item in each equipment slot (0 or nil for none) and what an item is (item_of(id)). A
-- hand-to-hand weapon is on both hands
local HAND_TO_HAND = 1
function SI.worn(ids, item_of)
    local out = {}
    for piece, slot in pairs(SI.SLOTS) do
        if (ids[slot] or 0) ~= 0 then out[piece] = ids[slot] end
    end
    local other, main = ids[1] or 0, out.main ~= nil and item_of(out.main) or nil
    if other ~= 0 then
        local piece = SI.piece_of(item_of(other))
        if piece ~= nil then out[piece == 'main' and 'sub' or piece] = other end
    elseif main ~= nil and main.skill == HAND_TO_HAND then
        out.sub = out.main
    end
    return out
end

-- The conditions, under their headings. `value`: it asks for one ('job', 'weapon', 'item', 'gear', 'zone', 'enspell', 'rune').
-- `old`: only for the rules that have it already, `gear` took its place
SI.CONDITIONS = {
    { header = 'Doing' },
    { id = 'battle', name = 'In battle', is = function (now) return now.status == 1 end },
    { id = 'peace', name = 'Not in battle', is = function (now) return now.status ~= 1 end },
    { id = 'mount', name = 'On a mount', is = function (now) return now.status == 5 or now.status == 85 end },
    { id = 'resting', name = 'Resting', is = function (now) return now.status == 33 end },
    { id = 'low_hp', name = 'HP under 50%', is = function (now) return (now.hpp or 100) > 0 and (now.hpp or 100) < 50 end },
    { header = 'Time' },
    { id = 'day', name = 'Daytime', is = day },
    { id = 'night', name = 'Night time', is = function (now) return now.minute ~= nil and not day(now) end },
    { header = 'Company' },
    { id = 'party', name = 'In a party', is = function (now) return (now.party or 1) > 1 end },
    { id = 'alone', name = 'Alone', is = function (now) return (now.party or 1) <= 1 end },
    { header = 'Place' },
    { id = 'outdoors', name = 'Outdoors', is = function (now) return not indoors(now) end },
    { id = 'indoors', name = 'Indoors', is = indoors },
    { id = 'town', name = 'In a town', is = function (now) return now.kind == 'town' and not now.mog end },
    { id = 'field', name = 'In the field', is = function (now) return now.kind == 'field' end },
    { id = 'dungeon', name = 'In a dungeon', is = function (now) return now.kind == 'dungeon' end },
    { id = 'mog', name = 'In your Mog House', is = function (now) return now.mog == true end },
    { id = 'zone', name = 'In this zone', value = 'zone', is = function (now, v) return now.zone == v end },
    { header = 'Character' },
    { id = 'job', name = 'Main job', value = 'job', is = function (now, v) return now.job == v end },
    { id = 'weapon', name = 'Weapon type', value = 'weapon', is = function (now, v) return now.skill == v end },
    { id = 'enspell', name = 'Enspell on', value = 'enspell', is = function (now, v)
        local on = now.enspells or {}
        return v == 0 and next(on) ~= nil or on[v] == true
    end },
    { id = 'rune', name = 'Rune on', value = 'rune', is = function (now, v)
        local lead = now.runes ~= nil and now.runes.lead or nil
        return lead ~= nil and (v == 0 or v == lead)
    end },
    { id = 'gear', name = 'Specific weapon/armour', value = 'gear', is = function (now, v)
        for _, id in pairs(now.worn or {}) do if id == v then return v ~= 0 end end
        return false
    end },
    { id = 'item', name = 'This main weapon', value = 'item', old = true, is = function (now, v) return now.main == v and v ~= 0 end },
}
SI.CONDITION = {}
for _, each in ipairs(SI.CONDITIONS) do
    if each.id ~= nil then SI.CONDITION[each.id] = each end
end
SI.RULES_MOST, SI.WHEN_MOST = 100, 4

-- A condition's value to start with: what the player has now
function SI.value(id, now)
    local kind = SI.CONDITION[id].value
    if kind == 'zone' then return now.zone or 0 end
    if kind == 'job' then return (now.job or 0) > 0 and now.job or 1 end
    if kind == 'weapon' then
        for _, each in ipairs(SI.WEAPONS) do if each[1] == now.skill then return now.skill end end
        return 3
    end
    if kind == 'item' then return now.main or 0 end
    if kind == 'gear' then
        for _, piece in ipairs(ORDER) do if (now.worn or {})[piece] ~= nil then return now.worn[piece] end end
        return 0
    end
    if kind == 'enspell' then return next(now.enspells or {}) or 0 end
    if kind == 'rune' then return now.runes ~= nil and now.runes.lead or 0 end
    return nil
end

local function whole(v) return type(v) == 'number' and v == math.floor(v) and v >= 0 and v <= 65535 end

-- The saved rules as they should be: { on, when = { { id, value }... }, preset }. (A preset that's gone stays named: `known`
-- says which there are, and SI.pick goes past a rule whose isn't.)
function SI.clean(list)
    local out = {}
    for _, rule in ipairs(type(list) == 'table' and list or {}) do
        if type(rule) == 'table' and type(rule.preset) == 'string' and #out < SI.RULES_MOST then
            local when = {}
            for _, each in ipairs(type(rule.when) == 'table' and rule.when or {}) do
                local condition = type(each) == 'table' and SI.CONDITION[each.id] or nil
                if condition ~= nil and #when < SI.WHEN_MOST and (condition.value == nil or whole(each.value)) then
                    when[#when + 1] = { id = each.id, value = condition.value ~= nil and each.value or nil }
                end
            end
            if #when > 0 then out[#out + 1] = { on = rule.on ~= false, when = when, preset = rule.preset } end
        end
    end
    return out
end

function SI.fits(rule, now)
    for _, each in ipairs(rule.when) do
        if not SI.CONDITION[each.id].is(now, each.value) then return false end
    end
    return #rule.when > 0
end

-- Whether a rule is for the pieces it names alone
function SI.of_gear(rule)
    for _, each in ipairs(rule.when) do if each.id == 'gear' then return true end end
    return false
end

-- The pieces worn that have a look of their own: { [piece] = { preset, rule (its place in the list) } }, the first that fits for each.
-- The same weapon in both hands has it in both
function SI.gear(rules, now, known)
    local out = {}
    for i, rule in ipairs(rules) do
        if rule.on and known[rule.preset] ~= nil and SI.of_gear(rule) and SI.fits(rule, now) then
            for _, each in ipairs(rule.when) do
                for piece, id in pairs(each.id == 'gear' and now.worn or {}) do
                    if id == each.value and out[piece] == nil then out[piece] = { preset = rule.preset, rule = i } end
                end
            end
        end
    end
    return out
end

-- The preset's id and the rule's place in the list; `default` and nil when none fits. (Those of gear aside: SI.gear)
function SI.pick(rules, default, now, known)
    for i, rule in ipairs(rules) do
        if rule.on and known[rule.preset] ~= nil and not SI.of_gear(rule) and SI.fits(rule, now) then return rule.preset, i end
    end
    return default, nil
end

return SI
