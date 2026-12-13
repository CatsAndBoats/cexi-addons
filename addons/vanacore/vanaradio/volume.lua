--[[
VanaRadio's volumes: every slider of the game's Config > Gameplay, for /radio volume.

Music and Sound Effects are the game's own (its options 10 and 9, 0 to 100). Action, Ambient and Interface are the three
VanaCore adds under them ([client] sound.*), each a share of Sound Effects, heard only with its extended game settings on.

make{ cfg, option(id[, value]), ini(key[, value]), changed } -> M
  cfg()        the settings: unmute (the Music Volume to go back to), vol_last (the others'), vol_muted (what a mute put to 0)
  option, ini  read a volume (nil where it can't be), or set it
  changed()    after a volume was set
tools/vanaradio_volume_test.lua runs it without the game.
--]]

local SLIDERS = {
    { id = 'music', name = 'Music', option = 10, usual = 50 },
    { id = 'effects', name = 'Sound Effects', option = 9, usual = 50 },
    { id = 'action', name = 'Action Sounds', key = 'sound.world', usual = 100 },
    { id = 'ambient', name = 'Ambient Sounds', key = 'sound.ambient', usual = 100 },
    { id = 'interface', name = 'Interface Sounds', key = 'sound.interface', usual = 100 },
}
local BY_ID = {}
for _, s in ipairs(SLIDERS) do BY_ID[s.id] = s end
local ALSO = {
    bgm = 'music', effect = 'effects', sfx = 'effects', se = 'effects', sound = 'effects', sounds = 'effects',
    actions = 'action', world = 'action', ambience = 'ambient', weather = 'ambient', menu = 'interface', menus = 'interface', ui = 'interface',
}
-- everything the game plays is under one of these two: the other three are shares of the second
local ALL = { 'music', 'effects' }
local USAGE = '/radio volume [music, effects, action, ambient, interface or all] [0-100, +5, -5 or mute]'

return function (host)
    local M = {}

    local function extended() return tonumber(host.ini('gamesettings.extended') or '') == 1 end

    -- 0 to 100, or nil where it can't be read (or isn't heard: VanaCore's, with its extended game settings off)
    function M.get(id)
        local s = BY_ID[id]
        local v
        if s.option then v = host.option(s.option)
        elseif extended() then
            v = tonumber(host.ini(s.key) or '')
            -- (VanaCore's own rule: ambient unset is action's)
            if v == nil then v = id == 'ambient' and M.get('action') or 100 end
            return math.max(0, math.min(100, v))
        end
        return v ~= nil and v >= 0 and v <= 100 and v or nil
    end

    local function last(id) return id == 'music' and host.cfg().unmute or host.cfg().vol_last[id] end
    local function remember(id, v)
        if v <= 0 then return end
        if id == 'music' then host.cfg().unmute = v else host.cfg().vol_last[id] = v end
    end

    local function put(id, v)
        local now = M.get(id)
        if now == nil then return false end
        v = math.max(0, math.min(100, math.floor(v + 0.5)))
        remember(id, v)
        if v == now then return true end
        local s = BY_ID[id]
        if s.option then host.option(s.option, v)
        else
            -- (an ambient that follows action stays where it is)
            if id == 'action' and host.ini('sound.ambient') == nil then host.ini('sound.ambient', now) end
            host.ini(s.key, v)
        end
        host.changed()
        return true
    end

    -- A volume chosen: what an earlier mute kept for it is forgotten
    function M.set(id, v)
        if not put(id, v) then return false end
        host.cfg().vol_muted[id] = nil
        return true
    end

    -- Mutes these sliders, or puts back what a mute took when all of them are at 0. One already at 0 when the others are
    -- muted is left at 0 after. Returns true when muted, false when back, nil when none can be read.
    function M.toggle(ids)
        local muted = host.cfg().vol_muted
        local readable, heard = {}, false
        for _, id in ipairs(ids) do
            local v = M.get(id)
            if v ~= nil then
                readable[#readable + 1] = id
                if v > 0 then heard = true end
            end
        end
        if #readable == 0 then return nil end
        if heard then
            for _, id in ipairs(readable) do
                local v = M.get(id)
                if v > 0 then
                    muted[id] = v
                    remember(id, v)
                    put(id, 0)
                end
            end
            return true
        end
        local kept = false
        for _, id in ipairs(readable) do
            if muted[id] ~= nil then
                kept = true
                put(id, muted[id])
                muted[id] = nil
            end
        end
        if not kept then
            for _, id in ipairs(readable) do
                local v = last(id)
                put(id, (v or 0) > 0 and v or BY_ID[id].usual)
            end
        end
        return false
    end

    local function describe(ids)
        local parts = {}
        for _, id in ipairs(ids) do
            local v = M.get(id)
            if v ~= nil then parts[#parts + 1] = BY_ID[id].name .. ' ' .. v end
        end
        return table.concat(parts, ', ')
    end

    -- /radio volume's words -> what to say, and whether anything was set
    function M.command(rest)
        local ids, value, mute
        for part in rest:lower():gmatch('%S+') do
            local id = ALSO[part] or part
            local sign, n = part:match('^([+-]?)(%d+%.?%d*)%%?$')
            if BY_ID[id] and ids == nil then ids = { id }
            elseif part == 'all' and ids == nil then ids = ALL
            elseif (part == 'mute' or part == 'unmute' or part == 'toggle') and not mute and value == nil then mute = true
            elseif n and value == nil and not mute then value = { sign = sign, n = tonumber(n) }
            else return USAGE, false end
        end
        if not ids and not value and not mute then
            local every = {}
            for _, s in ipairs(SLIDERS) do every[#every + 1] = s.id end
            local text = describe(every)
            return text == '' and 'the game\'s volumes can\'t be read here' or ('volumes: ' .. text), false
        end
        -- (a number alone is the music's, as it always was; mute alone is everything)
        ids = ids or (mute and ALL or { 'music' })
        if describe(ids) == '' then
            local s = BY_ID[ids[1]]
            if s.key then
                return s.name .. ' Volume needs VanaCore\'s extended game settings: /vana, HUD > Main Menu: Config', false
            end
            return 'the game\'s volumes can\'t be read here', false
        end
        if mute then
            local off = M.toggle(ids)
            return (off and 'muted: ' or 'restored: ') .. describe(ids), true
        end
        if value then
            for _, id in ipairs(ids) do
                local now = M.get(id)
                if now ~= nil then
                    M.set(id, value.sign == '+' and now + value.n or value.sign == '-' and now - value.n or value.n)
                end
            end
        end
        return 'volume: ' .. describe(ids), value ~= nil
    end

    return M
end
