--[[
The preset that's on, shown: handed to VanaCore's vana.world.glow, trail, saber, element, footprints and sparks each time it changes, each frame
while something in it moves (a breathing glow), and twice a second else, since a character who comes back into range has to be
asked for again.

Called with what vanaglow.lua shares (its V); returns tick(t), run each frame, off(), and hit(data), given each action packet.
--]]

local PR = require('presets')
local A = require('action')

return function (V)
    local X = {}
    local world = vana.world or {}
    local shown = {}  -- by target index: { preset, moving, at, id }
    local asked = {}  -- by target index: the options table handed over, used again
    X.old = world.trail == nil or world.saber == nil or world.sparks == nil -- a VanaCore from before VanaGlow
    X.can_glow = world.glow ~= nil
    X.can_element, X.can_print = world.element ~= nil, world.footprints ~= nil -- (they came later)
    X.can_part = world.weapon_parts == true -- part of a weapon's glow and trail, and a trail as long as its weapon: later still
    local unread = {} -- pictures VanaCore couldn't read, by path

    local OLD = { 'main', 'sub', 'ranged', 'shield' } -- what an older VanaCore can make glow

    -- An older VanaCore: the weapons alone, all in one look
    local function glow_old(index, p, t)
        local slots, look = {}, nil
        for _, id in ipairs(OLD) do
            if p.pieces[id].on then
                slots[#slots + 1] = id
                look = look or p.pieces[id]
            end
        end
        if look == nil then world.glow(index) return false end
        local color, strength, moving = PR.now(look, t)
        world.glow(index, { slots = slots, color = color, strength = strength })
        return moving
    end

    local function glow(index, p, t)
        if X.old then return glow_old(index, p, t) end
        local o = asked[index]
        if o == nil then
            o = { pieces = {} }
            asked[index] = o
        end
        local any, moving = false, false
        for _, piece in ipairs(PR.PIECES) do
            local look = p.pieces[piece.id]
            if look.on then
                local each = o.kept and o.kept[piece.id] or {}
                o.kept = o.kept or {}
                o.kept[piece.id], o.pieces[piece.id] = each, each
                local moves
                each.color, each.strength, moves = PR.now(look, t)
                each.match, each.size = look.match and look.effect ~= 'rainbow', look.size
                if PR.HAND[piece.id] then each.start, each.finish = look.start / 100, look.finish / 100 end
                any, moving = true, moving or moves
            else
                o.pieces[piece.id] = nil
            end
        end
        o.resolution = V.cfg.resolution
        if any then world.glow(index, o) else world.glow(index) end
        return moving
    end

    local HANDS = { main = { 'main' }, sub = { 'sub' }, both = { 'main', 'sub' } }
    local function blades(index, p, fighting)
        if X.old then return end
        local saber = p.saber
        if saber.on then
            local hilt2 = saber.hilt
            if saber.hilt2 ~= nil then hilt2 = saber.hilt2 end
            world.saber(index, { slots = HANDS[saber.hands], color = saber.color, color2 = saber.color2, length = saber.length,
                width = saber.width, strength = saber.strength, hilt = saber.hilt and saber.design, hilt2 = hilt2 and saber.design2,
                shape = saber.shape, shape2 = saber.shape2,
                lit = saber.lit == 'always' or fighting, resolution = V.cfg.resolution, length2 = saber.length2, width2 = saber.width2,
                strength2 = saber.strength2, lit2 = saber.lit2 ~= nil and (saber.lit2 == 'always' or fighting) or nil })
        else
            world.saber(index)
        end
        local pieces, any = {}, false
        for _, hand in ipairs(PR.HELD) do
            local t = p.trails[hand.id]
            if t.on and (t.when == 'always' or fighting) then
                pieces[hand.id], any = { color = t.color, color2 = t.color2, follow = t.follow, style = t.style, time = t.time, strength = t.strength,
                    start = not t.hand and t.start / 100 or nil, finish = t.finish / 100,
                    length = PR.saber_in(p, hand.id) and PR.saber_length(p, hand.id) or t.length }, true -- (none: the weapon's own)
            end
        end
        if any then world.trail(index, { pieces = pieces }) else world.trail(index) end
    end

    local function element(index, p, fighting)
        if not X.can_element then return end
        local pieces, any = {}, false
        for _, piece in ipairs(PR.PIECES) do
            local e = p.elements[piece.id]
            if e.on and (e.when == 'always' or fighting) then
                pieces[piece.id], any = { element = e.kind, color = e.own and e.color or nil, amount = e.amount, size = e.size, strength = e.strength,
                    speed = e.speed, start = e.start / 100, finish = e.finish / 100 }, true
            end
        end
        if any then world.element(index, { pieces = pieces }) else world.element(index) end
    end

    -- Its footprints; those of a picture that isn't there (a friend's preset) or can't be read, in the shape picked
    local function footprints(index, p, t)
        if not X.can_print then return end
        local prints = p.prints
        if not prints.on then world.footprints(index) return end
        local color, rainbow = PR.print_color(p, t)
        local o = { shape = prints.shape, color = color, rainbow = rainbow, paint = prints.paint, effect = prints.effect, size = prints.size,
            strength = prints.strength, life = prints.life }
        local path = V.picture_path(prints.picture)
        if path ~= nil and not unread[path] then
            o.picture = path
            if pcall(world.footprints, index, o) then return end
            unread[path], o.picture = true, nil
        end
        if prints.picture ~= '' and not prints.tint then o.color = prints.color end
        world.footprints(index, o)
    end
    function X.look_again() unread = {} end -- the pictures folder may hold others now

    local function hide(index)
        if X.can_glow then world.glow(index) end
        if not X.old then
            world.saber(index)
            world.trail(index)
        end
        if X.can_element then world.element(index) end
        if X.can_print then world.footprints(index) end
        shown[index], asked[index] = nil, nil
    end

    -- Everyone's off
    function X.off()
        if X.can_glow then world.glow() end
        if not X.old then
            world.saber()
            world.trail()
        end
        if X.can_element then world.element() end
        if X.can_print then world.footprints() end
        shown, asked = {}, {}
    end

    local function show(who, t)
        local index, p = who.index, who.preset
        local now = shown[index]
        local fresh = now == nil or now.id ~= who.id or now.preset ~= p or now.fighting ~= who.fighting or now.rev ~= V.rev
        if now == nil then
            now = {}
            shown[index] = now
        end
        if fresh or now.moving or t - now.at >= 0.5 or t < now.at then
            now.moving = X.can_glow and glow(index, p, t)
            if fresh or t - now.at >= 0.5 or t < now.at then
                blades(index, p, who.fighting)
                element(index, p, who.fighting)
                footprints(index, p, t)
                now.at = t
            end
            now.id, now.preset, now.fighting, now.rev = who.id, p, who.fighting, V.rev
        end
    end

    -- list: who wears what now, { index, id, preset, fighting }... (V.wearers)
    function X.tick(t)
        local here = {}
        for _, who in ipairs(V.wearers()) do
            here[who.index] = true
            show(who, t)
        end
        for index in pairs(shown) do
            if not here[index] then hide(index) end
        end
    end

    -- A hit of someone who wears sparks: a burst for each blow that landed, at the monster, as VanaCore sees the weapon reach it
    function X.hit(data)
        if X.old then return end
        local any = false
        for _, who in ipairs(V.wearers()) do any = any or PR.has_sparks(who.preset) end
        if not any then return end
        local act = A.read(data)
        if act == nil then return end
        for _, who in ipairs(V.wearers()) do
            if who.id == act.actor then
                for _, hit in ipairs(act.hits) do
                    -- (a kick or a throw says 'ranged' too, and is no weapon's)
                    local s = PR.sparks_of(who.preset, (act.kind == 'shot' or hit.hand ~= 'ranged') and hit.hand or nil)
                    local target = s.on and vana.game.entity_by_id(hit.target) or nil
                    if target ~= nil then
                        local more = act.kind == 'skill' and 2 or hit.critical and 1.6 or 1
                        world.sparks(target.index, { from = who.index, color = s.color, amount = math.min(160, s.amount * more), size = s.size,
                            hand = hit.hand, blow = hit.blow })
                    end
                end
            end
        end
    end

    return X
end
