-- Stored NPCs: the server only tells the game about the NPCs near your character, so a camera flown elsewhere finds the
-- streets empty. While storing (World page, Store NPCs), every NPC whose update the server sends is kept, by zone, as
-- the packet that spawns it (incoming 0x00E: its model, name, where it stands and which way it faces). While the camera is
-- on, the stored NPCs near the camera are handed to the game as if the server had sent them, and the server's own
-- despawns of stored NPCs are held back, so they stay as they were last seen. When the camera goes off (or moves away from
-- them), each one VanaCam put there is despawned again; the server sends the real ones back as your character nears them.
-- Nothing is sent to the server. Monsters, players, pets and trusts are never stored.
--
-- Kept in settings\addons\vanacam\npcs.json: zones = { [zone] = { [index] = { b = bytes 0x04 to 0x2F (hex), t = from 0x30
-- on (hex: the model, or the look's race, face and gear, then the name), h = the mask bits for them } } }.
return function (C)
    local bit = require('bit')
    local ffi = require('ffi')
    local band, bor = bit.band, bit.bor
    local camera = vana.camera
    local st = C.st
    local N = {}

    local NEAR, FAR = 50, 65    -- yalms from the camera: stored NPCs are shown inside NEAR, taken off again past FAR
    local PER_TICK = 24          -- injected at most each tick (four ticks a second), so a city comes in over a moment
    local KEY = 'vanacam_npcs'

    -- the update packet's parts (offsets from its start, its 4-byte header included) and the mask bit that says each was sent.
    -- From 0x30 on is the model and name: a plain model (mask 0x08: the name at 0x34), or a look (0x10, with 0x40: race,
    -- face and gear to 0x43, the name after it). A packet with neither bit has no tail worth keeping.
    local M_POS, M_CLAIM, M_HP, M_NAME, M_LOOK, M_DESPAWN = 0x01, 0x02, 0x04, 0x08, 0x10, 0x20
    local HEAD = 0x30 -- the fixed part ends here

    local store = vana.settings.register({ name = 'npcs', defaults = { zones = {} } })
    local data = store.data
    if type(data.zones) ~= 'table' then data.zones = {} end

    local zone = nil      -- the zone's key, as the spots have it
    local recs = {}       -- index -> { b = offsets 0x04-0x2F, t = 0x30 on, h = the mask bits of b's parts seen, tm = t's, x, y }
    local fresh = {}      -- index -> a rec seen in this zone and not stored (yet): `npc` once its entity says it's one
    local mobs = {}       -- index -> true: not an NPC, this zone
    local live = {}       -- index -> true: the server has it spawned for us
    local ours = {}       -- index -> the server's despawn held back (a string), or true: one VanaCam put there
    local dirty, saved_at, tick_at, sweep_at = false, 0, 0, 0
    st.npc_storing = false

    local function clock() return vana.time.clock() end

    local function hex(s)
        return (s:gsub('.', function (c) return string.format('%02x', c:byte()) end))
    end
    local function unhex(s)
        if type(s) ~= 'string' then return '' end
        return (s:gsub('%x%x', function (h) return string.char(tonumber(h, 16)) end))
    end
    local function float_at(s, off) -- off: from the body's start
        if #s < off + 4 then return nil end
        return ffi.cast('const float*', ffi.cast('const uint8_t*', s) + off)[0]
    end
    local function place(rec)
        rec.x, rec.y = float_at(rec.b, 0x0C - 4), float_at(rec.b, 0x14 - 4)
    end

    -- the zone now, its key as a string; nil with no character in
    local function zone_now()
        local ok, _, z = pcall(vana.game.self)
        return ok and z ~= nil and tostring(z) or nil
    end

    local function save(force)
        if not dirty or zone == nil then return end
        if not force and clock() - saved_at < 15 then return end
        local out = {}
        for index, rec in pairs(recs) do
            if rec.t ~= nil then out[tostring(index)] = { b = hex(rec.b), t = hex(rec.t), h = rec.h, tm = rec.tm } end
        end
        data.zones[zone] = next(out) ~= nil and out or nil
        local ok, why = store:save()
        if not ok then C.fail('saving npcs.json', why) end
        dirty, saved_at = false, clock()
    end

    local function load_zone(z)
        zone, recs, fresh, mobs, live, ours = z, {}, {}, {}, {}, {}
        local list = z ~= nil and data.zones[z] or nil
        if type(list) ~= 'table' then return end
        for key, v in pairs(list) do
            local index = tonumber(key)
            if index ~= nil and type(v) == 'table' then
                local rec = { b = unhex(v.b), t = unhex(v.t), h = tonumber(v.h) or 0, tm = tonumber(v.tm) or 0 }
                if #rec.b == HEAD - 4 and #rec.t > 0 then
                    place(rec)
                    recs[index] = rec
                end
            end
        end
    end

    -- a packet's region [from, to] (offsets) over the rec's body
    local function take(rec, p, from, to)
        local a, b = from - 3, to - 3 -- (the body starts at offset 4: offset o is its byte o - 3)
        rec.b = rec.b:sub(1, a - 1) .. p:sub(from + 1, to + 1) .. rec.b:sub(b + 1)
    end

    -- what an update packet says, laid over what was kept: each part from the newest packet that had it
    local function merge(rec, p, mask)
        if rec.b == nil then rec.b, rec.h, rec.tm = p:sub(5, HEAD), 0, 0 end
        take(rec, p, 0x04, 0x0A)                                    -- the id, the index, the mask
        if band(mask, M_POS) ~= 0 then take(rec, p, 0x0B, 0x1D) end -- which way, where, walking
        if band(mask, M_HP) ~= 0 then take(rec, p, 0x1E, 0x2B) end  -- HP, status and its flags
        if band(mask, M_CLAIM) ~= 0 then take(rec, p, 0x2C, 0x2F) end
        if band(mask, bor(M_NAME, M_LOOK)) ~= 0 then             -- the model or look, and the name
            rec.t, rec.tm = p:sub(HEAD + 1), band(mask, 0xD8)
        end
        rec.h = bor(rec.h, band(mask, 0x07))
        place(rec)
    end

    -- the packet that spawns it: every part that was seen
    local function spawn_packet(rec)
        local body = rec.b:sub(1, 6) .. string.char(bor(rec.h, rec.tm)) .. rec.b:sub(8)
        local p = '\0\0\0\0' .. body .. rec.t
        if #p % 4 ~= 0 then p = p .. string.rep('\0', 4 - #p % 4) end
        return p
    end

    local function despawn_packet(rec)
        return '\0\0\0\0' .. rec.b:sub(1, 6) .. string.char(M_DESPAWN) .. rec.b:sub(8)
    end

    local function keeping()
        if C.cfg.npcs_show == false then return false end
        local ok, cs = pcall(camera.state)
        return ok and type(cs) == 'table' and cs.on == true
    end

    local function on_packet(e)
        if e.injected then return end
        if e.id == 0x00A then
            -- the zone-in: the NPCs after it are the new zone's (it comes before them, as the game's own check doesn't)
            local p = e.data
            if type(p) == 'string' and #p >= 0x32 then
                save(true)
                load_zone(tostring(p:byte(0x31) + p:byte(0x32) * 256))
            end
            return
        end
        if e.id ~= 0x00E or zone == nil then return end
        local p = e.data
        if type(p) ~= 'string' or #p < HEAD then return end
        local index = p:byte(9) + p:byte(10) * 256
        if index == 0 or index >= 0x400 then return end -- (0x400 on: players, pets, trusts)
        local mask = p:byte(11)
        if band(mask, M_DESPAWN) ~= 0 then
            live[index] = nil
            if recs[index] ~= nil and keeping() then
                ours[index] = p -- held back: given to the game when VanaCam takes it off
                return true
            end
            ours[index] = nil
            return
        end
        live[index] = true
        ours[index] = nil -- the server's own again
        if mobs[index] then return end
        local rec = recs[index]
        if rec ~= nil then
            merge(rec, p, mask)
            dirty = true
        else
            -- (every one is remembered, so Store keeps the NPCs already round you too)
            rec = fresh[index] or {}
            merge(rec, p, mask)
            fresh[index] = rec
        end
    end
    vana.events.on('packet_in', on_packet, KEY)

    -- the fresh ones the game has an entity for are NPCs or not (the rest not looked at again in this zone); while
    -- storing, the NPCs are stored
    local function sweep()
        for index, rec in pairs(fresh) do
            if not rec.npc then
                local ok, e = pcall(vana.game.entity, index)
                if ok and type(e) == 'table' then
                    if e.is_monster or not e.is_npc then
                        mobs[index], fresh[index] = true, nil
                    else
                        rec.npc = true
                    end
                end
            end
            if rec.npc and st.npc_storing and rec.t ~= nil then
                fresh[index], rec.npc = nil, nil
                recs[index] = rec
                dirty = true
            end
        end
    end

    -- every NPC VanaCam put there taken off again
    function N.release()
        for index, held in pairs(ours) do
            local rec = recs[index]
            local p = type(held) == 'string' and held or (rec ~= nil and despawn_packet(rec)) or nil
            if p ~= nil then pcall(vana.packets.inject, true, 0x00E, p) end
        end
        ours = {}
    end

    -- the NPCs the game has now count as the server's (it sent them before VanaCam was loaded)
    local function seed_live()
        for index = 1, 0x3FF do
            local ok, e = pcall(vana.game.entity, index)
            if ok and type(e) == 'table' then live[index] = true end
        end
    end

    local function centre()
        local ok, cs = pcall(camera.state)
        if ok and type(cs) == 'table' and cs.have then
            local x, _, z = camera.pose()
            if x ~= nil then return x, z end -- (the camera's z is the world's y)
        end
        local me = C.me()
        if me ~= nil then return me.x, me.y end
        return nil
    end

    function N.tick()
        local now = clock()
        if now - tick_at < 0.25 and now >= tick_at then return end
        tick_at = now
        if zone == nil then
            load_zone(zone_now())
            if zone == nil then return end
            seed_live()
        end
        if (vana.game.zoning and vana.game.zoning()) then return end
        if now - sweep_at >= 1 then
            sweep_at = now
            sweep()
        end
        save(false)
        if not keeping() then
            if next(ours) ~= nil then N.release() end
            return
        end
        local cx, cy = centre()
        if cx == nil then return end
        local near, far, sent = NEAR * NEAR, FAR * FAR, 0
        for index, rec in pairs(recs) do
            if rec.x ~= nil and rec.t ~= nil and band(rec.h, M_POS) ~= 0 then
                local dx, dy = rec.x - cx, rec.y - cy
                local d = dx * dx + dy * dy
                if ours[index] ~= nil then
                    if d > far then
                        local held = ours[index]
                        pcall(vana.packets.inject, true, 0x00E, type(held) == 'string' and held or despawn_packet(rec))
                        ours[index] = nil
                    end
                elseif not live[index] and d < near and sent < PER_TICK then
                    pcall(vana.packets.inject, true, 0x00E, spawn_packet(rec))
                    ours[index] = true
                    sent = sent + 1
                end
            end
        end
    end

    vana.events.on('zone_out', function ()
        save(true)
        live, ours, fresh = {}, {}, {} -- (the game forgets every entity on a zone)
    end, KEY)

    function N.count()
        local n = 0
        for _ in pairs(recs) do n = n + 1 end
        return n
    end
    function N.storing() return st.npc_storing == true end
    function N.shown()
        local n = 0
        for _ in pairs(ours) do n = n + 1 end
        return n
    end

    function N.store(on)
        if on == nil then on = not st.npc_storing end
        st.npc_storing = on
        sweep()
        if not on then save(true) end
    end

    function N.clear()
        N.release()
        recs, fresh, mobs = {}, {}, {}
        dirty = true
        save(true)
        C.say("This zone's stored NPCs cleared.")
    end

    function N.unload()
        N.release()
        save(true)
        vana.events.off('packet_in', KEY)
        vana.events.off('zone_out', KEY)
    end

    load_zone(zone_now())
    if zone ~= nil then seed_live() end
    return N
end
