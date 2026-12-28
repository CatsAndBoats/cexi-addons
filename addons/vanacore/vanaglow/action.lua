--[[
The server's action packet (0x028), read for one thing: the monsters an attack of someone's has just hit. It's packed in
bits, low bits first, after the header and one byte.

Nothing here touches the game (tools/vanaglow_test.lua runs it alone).
--]]

local A = {}

local function reader(data, bit)
    local r = { bit = bit }
    local most = #data * 8
    function r.take(n)
        local v, at, place = 0, r.bit, 1
        r.bit = at + n
        if r.bit > most then r.past = true return 0 end
        while n > 0 do
            local from = at % 8
            local some = math.min(8 - from, n)
            local byte = data:byte(math.floor(at / 8) + 1)
            v = v + math.floor(byte / 2 ^ from) % 2 ^ some * place
            place, at, n = place * 2 ^ some, at + some, n - some
        end
        return v
    end
    return r
end

-- What an attack that landed says: a hit, a critical; a weapon skill's; a shot's, a critical shot's, and those of a shot
-- that strikes square or true
local LANDED = { [1] = true, [67] = true, [185] = true, [352] = true, [353] = true, [576] = true, [577] = true }
-- A melee round, a shot, a weapon skill
local KIND = { [1] = 'melee', [2] = 'shot', [3] = 'skill' }

-- Whose blow a melee round's is, by the animation it says: the main hand's, the off hand's; a kick or a throw is no weapon's
local HAND = { [0] = 'main', [1] = 'sub' }

-- The attack in the packet: { actor, kind, hits = { { target (server id), blow (which of the attack's results it is, from 1),
-- critical, hand ('main', 'sub', 'ranged' without a weapon that's seen to hit) }... } }, one for each blow that landed; nil for one
-- that isn't an attack, or that hit nothing
function A.read(data)
    if type(data) ~= 'string' or #data < 20 then return nil end
    local r = reader(data, 40)
    local actor = r.take(32)
    local targets = r.take(6)
    r.take(4) -- (how many results in all: unused by the server)
    local kind = KIND[r.take(4)]
    if kind == nil then return nil end
    r.take(32) -- the action's number
    r.take(32) -- its recast
    local hits, blow = {}, 0
    for _ = 1, math.min(targets, 16) do
        local target = r.take(32)
        for _ = 1, r.take(4) do
            r.take(5) -- how it was met (a miss, a parry...) and its kind
            local animation = r.take(12)
            r.take(10) -- what else is seen: the blow's force and the knockback
            r.take(17) -- the damage
            local message = r.take(10)
            r.take(31)
            if r.take(1) == 1 then r.take(6) r.take(4) r.take(17) r.take(10) end -- an added effect's
            if r.take(1) == 1 then r.take(6) r.take(4) r.take(14) r.take(10) end -- a spike's
            blow = blow + 1
            if LANDED[message] and not r.past then
                hits[#hits + 1] = { target = target, blow = blow, critical = message == 67 or message == 353,
                    hand = kind == 'skill' and 'main' or kind == 'melee' and HAND[animation] or 'ranged' }
            end
        end
    end
    if #hits == 0 then return nil end
    return { actor = actor, kind = kind, hits = hits }
end

return A
