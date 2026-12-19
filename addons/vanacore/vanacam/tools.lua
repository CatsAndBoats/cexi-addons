-- The camera's tools: Orbit (the camera circling your character or your target), Spots (camera poses kept by zone),
-- the weather presets (the weather and the hour on the screen, kept under a name),
-- the framing guides (a grid and a picture's shape over the view), the shutter (a screenshot with the interface out
-- of the way, after a countdown if one is set) and the timelapse (the Vana'diel day run through on this screen alone).
return function (C)
    local imgui = vana.imgui
    local camera = vana.camera
    local cfg, st, U, G = C.cfg, C.st, C.U, C.G
    local P, F = U.P, U.fonts()
    local S, u32 = U.S, U.u32
    local clamp = G.clamp
    local L = {}

    ---------------------------------------------------------------------------
    -- Orbit: the camera goes round a point (your character's middle, or your target's), looking at it. From where the
    -- camera is when it starts, when that's near enough to circle from. The point is read every frame, so it follows.
    ---------------------------------------------------------------------------

    local orbit = nil -- { angle }

    function L.orbiting() return orbit ~= nil end

    -- the point, in the camera's x, height and z (an entity's z is its height, its y the world's z). Up is the game's
    -- way round in both, a smaller number: the middle is a yalm up from the feet, so a yalm less.
    local function centre()
        local e
        if cfg.orbit.around == 'target' then
            local target = vana.game.target()
            if type(target) == 'table' and target.active and (target.index or 0) > 0 then e = vana.game.entity(target.index) end
        end
        e = e or C.me()
        if type(e) ~= 'table' or e.x == nil or e.y == nil or e.z == nil then return nil end
        return e.x, e.z - 1, e.y
    end

    function L.orbit_stop()
        if orbit ~= nil then
            orbit = nil
            if not st.driving then camera.hold(false) end
        end
    end

    function L.orbit_start()
        if not camera.state().have then
            C.say('Turn the camera on first.')
            return false
        end
        local cx, cy, cz = centre()
        if cx == nil then
            C.say("There's nothing to orbit yet.")
            return false
        end
        C.SQ.stop()
        local x, y, z, _, _, roll = camera.pose()
        local o = cfg.orbit
        local dx, dz = x - cx, z - cz
        local r = math.sqrt(dx * dx + dz * dz)
        if r >= 1 and r <= 40 then
            o.radius, o.height = r, clamp(cy - y, -5, 20) -- yalms above the point
        end
        orbit = { angle = r > 0.01 and math.atan2(dz, dx) or 0, roll = roll or 0 } -- (it keeps the roll it had)
        return true
    end

    local function orbit_update(dt, cs)
        if orbit == nil then return end
        if not cs.have then
            orbit = nil
            return
        end
        local cx, cy, cz = centre()
        if cx == nil then
            L.orbit_stop()
            return
        end
        local o = cfg.orbit
        orbit.angle = (orbit.angle + math.rad(o.speed) * dt) % (2 * math.pi)
        local r, h = math.max(0.5, o.radius), o.height
        if not cs.hold then camera.hold(true) end
        -- h yalms above the point (a smaller height), looking back at it: the tilt is up from level, so down by h over r
        camera.set_pose(cx + r * math.cos(orbit.angle), cy - h, cz + r * math.sin(orbit.angle), orbit.angle + math.pi, math.atan2(-h, r),
            orbit.roll)
    end

    ---------------------------------------------------------------------------
    -- Spots: where the camera was, by zone, to go back to
    ---------------------------------------------------------------------------

    local function zone_key()
        local _, zone = vana.game.self()
        return zone ~= nil and tostring(zone) or nil
    end

    -- the zone's spots (a list, empty if it has none), and the zone's key; nil with no character in
    function L.spots()
        local key = zone_key()
        if key == nil then return {}, nil end
        if type(cfg.spots) ~= 'table' then cfg.spots = {} end
        local list = cfg.spots[key]
        if type(list) ~= 'table' then list = {} end
        return list, key
    end

    function L.spot_save(name)
        local x, y, z, yaw, tilt, roll = camera.pose()
        local list, key = L.spots()
        if x == nil or key == nil then
            C.say('Turn the camera on first: a spot is where it is.')
            return false
        end
        cfg.spots[key] = list
        name = (name ~= nil and name ~= '') and name or ('Spot ' .. (#list + 1))
        list[#list + 1] = { name = name, x = x, y = y, z = z, yaw = yaw, tilt = tilt, roll = roll or 0,
            fov = C.SQ.true_zoom() and (st.fov_value or C.SQ.fov()) or nil }
        C.keep()
        C.say(name .. ' saved for this zone.')
        return true
    end

    local function spot_apply(spot)
        L.orbit_stop()
        C.SQ.stop()
        camera.set_pose(spot.x, spot.y, spot.z, spot.yaw, spot.tilt, spot.roll or 0)
        if type(spot.fov) == 'number' then
            C.SQ.use_true_zoom()
            camera.preview('fov', clamp(spot.fov, 10, 120))
            vana.config.set('camera', 'fov', string.format('%.1f', spot.fov))
        end
    end

    -- by its place in the zone's list, or its name
    function L.spot_go(which)
        local list = L.spots()
        local spot = list[tonumber(which) or 0]
        if spot == nil and type(which) == 'string' then
            for _, s in ipairs(list) do
                if tostring(s.name):lower() == which:lower() then spot = s end
            end
        end
        if type(spot) ~= 'table' or type(spot.x) ~= 'number' then
            C.say('No such spot in this zone.')
            return false
        end
        local cs = camera.state()
        if cs.have then
            spot_apply(spot)
            return true
        end
        if not cs.on then
            local ok, why = camera.free(true)
            if not ok then
                C.say("The camera couldn't turn on: " .. tostring(why))
                return false
            end
        end
        st.pending_spot = spot -- once the camera has taken its pose from the game's
        return true
    end

    function L.spot_delete(index)
        local list, key = L.spots()
        if list[index] ~= nil then
            table.remove(list, index)
            cfg.spots[key] = #list > 0 and list or nil
            C.keep()
        end
    end

    ---------------------------------------------------------------------------
    -- Weather presets: the weather and the hour on the screen as they were when saved, the zone's own or not, with the snow,
    -- the rain, the sun placed by hand and VanaCore's clouds; put back on this screen in any zone
    ---------------------------------------------------------------------------

    function L.presets()
        if type(cfg.presets) ~= 'table' then cfg.presets = {} end
        return cfg.presets
    end

    local function preset_name(name, zone, weather, minute)
        name = tostring(name or ''):gsub('^%s+', ''):gsub('%s+$', '')
        if name == '' then name = C.W.name(weather) .. (minute ~= nil and ', ' .. C.T.name(minute) or '') end
        local taken = {}
        for _, p in ipairs(L.presets()) do
            if p.zone == zone then taken[p.name] = true end
        end
        local free, n = name, 2
        while taken[free] do free, n = name .. ' (' .. n .. ')', n + 1 end
        return free
    end

    function L.preset_save(name)
        local W, D, FX = C.W, C.T, C.FX
        local ok, why = false, "weather couldn't load"
        if W ~= nil then ok, why = W.ready() end
        local weather = ok and W.shown() or nil
        if weather == nil then
            C.say("The weather can't be saved: " .. tostring(why or "it isn't known yet") .. '.')
            return false
        end
        local held, zone = W.held() ~= nil, W.zone_id()
        local minute = D ~= nil and D.now() or nil
        local preset = { name = preset_name(name, zone, weather, minute), zone = zone, weather = weather, time = minute,
            snow = FX.snowing(weather, held), rain = FX.raining(weather, not held and W.in_zone(zone) or nil),
            sun = FX.sun_placed() and { FX.sun_angles() } or nil, clouds = FX.clouds_now(), speed = FX.cloud_moved() and FX.cloud_speed() or nil }
        local list = L.presets()
        list[#list + 1] = preset
        st.preset_options = nil
        C.keep()
        C.say(preset.name .. ' saved.')
        return true
    end

    function L.preset_show(index)
        local p = L.presets()[index]
        if type(p) ~= 'table' then return false end
        local FX = C.FX
        if not C.set_weather(p.weather, true) then return false end
        FX.force_snow(nil)
        if FX.snowing(p.weather, true) ~= p.snow then FX.force_snow(p.snow, p.weather, true) end
        FX.set_rain(p.rain, p.weather, nil)
        if type(p.sun) == 'table' then
            FX.set_sun(p.sun[1], p.sun[2])
        elseif FX.sun_placed() then
            FX.place_sun(false)
        end
        FX.hold_clouds(p.clouds, p.speed)
        if p.time ~= nil then
            L.lapse(false)
            C.set_daytime(p.time, true)
        end
        st.preset = p
        return true
    end

    -- the one on the screen (its place in the list), till another weather or hour is picked; nil, none
    function L.preset_shown()
        local p = st.preset
        if p == nil or C.W == nil or C.W.held() ~= p.weather then return nil end
        if p.time ~= nil and (C.T == nil or C.T.held() ~= p.time) then return nil end
        for i, other in ipairs(L.presets()) do
            if other == p then return i end
        end
        return nil
    end

    -- the zone's own weather and hour again
    function L.preset_off()
        st.preset = nil
        C.set_weather(nil, true)
        C.set_daytime(nil, true)
        C.FX.force_snow(nil)
        C.FX.hold_rain(nil)
        C.FX.hold_clouds(nil)
        for _, key in ipairs({ 'sun_free', 'sun_free_az', 'sun_free_el' }) do C.FX.reset(key) end
    end

    function L.preset_delete(index)
        if table.remove(L.presets(), index) ~= nil then
            st.preset_options = nil
            C.keep()
        end
    end

    ---------------------------------------------------------------------------
    -- The guides: a grid over the view, and a picture's shape (the rest dimmed). On the screen under every window;
    -- they are VanaCore's drawing, so a clean shot (the interface hidden) doesn't have them.
    ---------------------------------------------------------------------------

    L.GRIDS = { { 'off', 'Off' }, { 'thirds', 'Thirds' }, { 'golden', 'Golden' }, { 'cross', 'Cross' }, { 'diagonal', 'Diagonals' } }
    L.FRAMES = { { 'off', 'Off' }, { '16:9', '16:9' }, { '21:9', '21:9' }, { '4:3', '4:3' }, { '1:1', '1:1' }, { '4:5', '4:5' }, { '9:16', '9:16' } }
    local RATIOS = { ['16:9'] = 16 / 9, ['21:9'] = 21 / 9, ['4:3'] = 4 / 3, ['1:1'] = 1, ['4:5'] = 4 / 5, ['9:16'] = 9 / 16 }

    -- (sw, sh: ImGui's whole screen; wide: how wide a unit of it is shown beside its height)
    function L.draw_guides(sw, sh, wide)
        local g = cfg.guides
        if g.grid == 'off' and g.frame == 'off' then return end
        local dl = imgui.GetBackgroundDrawList()
        local a = clamp((tonumber(g.alpha) or 60) / 100, 0.1, 1)
        local x0, y0, x1, y1 = 0, 0, sw, sh
        local ratio = RATIOS[g.frame]
        if ratio ~= nil then
            ratio = ratio / (wide or 1)
            local w, h = sw, sw / ratio
            if h > sh then w, h = sh * ratio, sh end
            w, h = math.floor(w + 0.5), math.floor(h + 0.5)
            x0, y0 = math.floor((sw - w) / 2), math.floor((sh - h) / 2)
            x1, y1 = x0 + w, y0 + h
            local dim = u32('#000000', 0.25 + 0.6 * a)
            if y0 > 0 then
                dl:AddRectFilled({ 0, 0 }, { sw, y0 }, dim)
                dl:AddRectFilled({ 0, y1 }, { sw, sh }, dim)
            end
            if x0 > 0 then
                dl:AddRectFilled({ 0, y0 }, { x0, y1 }, dim)
                dl:AddRectFilled({ x1, y0 }, { sw, y1 }, dim)
            end
            dl:AddRect({ x0, y0 }, { x1, y1 }, u32('#FFFFFF', 0.5 * a), 0, 0, 1)
        end
        local w, h = x1 - x0, y1 - y0
        local dark, light = u32('#000000', 0.35 * a), u32('#FFFFFF', 0.6 * a)
        local function line(ax, ay, bx, by)
            dl:AddLine({ ax + 1, ay + 1 }, { bx + 1, by + 1 }, dark, 1)
            dl:AddLine({ ax, ay }, { bx, by }, light, 1)
        end
        local function at(fx, fy) return math.floor(x0 + w * fx) + 0.5, math.floor(y0 + h * fy) + 0.5 end
        local function cuts(f)
            for _, v in ipairs({ f, 1 - f }) do
                local vx, vy = at(v, v)
                line(vx, y0, vx, y1)
                line(x0, vy, x1, vy)
            end
        end
        if g.grid == 'thirds' then
            cuts(1 / 3)
        elseif g.grid == 'golden' then
            cuts(0.381966)
        elseif g.grid == 'cross' then
            local cx, cy = at(0.5, 0.5)
            line(cx, y0, cx, y1)
            line(x0, cy, x1, cy)
            dl:AddCircle({ cx, cy }, math.min(w, h) * 0.06, light, 48, 1)
        elseif g.grid == 'diagonal' then
            line(x0, y0, x1, y1)
            line(x0, y1, x1, y0)
        end
    end

    ---------------------------------------------------------------------------
    -- The shutter: a countdown (if one is set), the interface hidden as F11 hides it (Clean shot; VanaCam's own window
    -- and guides go either way), VanaCore's /screenshot, and everything back.
    ---------------------------------------------------------------------------

    local shot = nil -- { phase = 'count' | 'hide' | 'taken', at, total, frames, hid }

    function L.shooting() return shot ~= nil end
    -- VanaCam's own drawing is left out while the picture is taken
    function L.hiding() return shot ~= nil and shot.phase ~= 'count' end

    function L.shoot(seconds)
        if shot ~= nil then
            if shot.phase == 'count' then
                shot = nil
                C.note('Shot cancelled.')
            end
            return
        end
        seconds = clamp(tonumber(seconds) or tonumber(cfg.shot.timer) or 0, 0, 60)
        shot = { phase = 'count', at = vana.time.clock() + seconds, total = seconds }
    end

    local function shot_update(now)
        if shot == nil then return end
        if shot.phase == 'count' then
            if now >= shot.at then
                shot.phase, shot.frames = 'hide', 0
                if cfg.shot.clean and vana.ui.interface_hidden ~= nil and not vana.ui.interface_hidden() then
                    shot.hid = vana.ui.set_interface_hidden(true) == true
                end
            end
        elseif shot.phase == 'hide' then
            -- (a few frames for the interface to be gone from the picture)
            shot.frames = shot.frames + 1
            if shot.frames >= 3 then
                vana.chat.run('/screenshot')
                shot.phase, shot.at = 'taken', now + 0.6
            end
        elseif now >= shot.at then
            if shot.hid and vana.ui.interface_hidden() then vana.ui.set_interface_hidden(false) end
            shot = nil
            C.note('Photo saved to the screenshots folder.')
        end
    end

    -- the countdown, large, in the middle of the screen
    function L.draw_countdown(sw, sh, now)
        if shot == nil or shot.phase ~= 'count' or shot.total <= 0 then return end
        local left = shot.at - now
        local dl = imgui.GetForegroundDrawList()
        local cx, cy, r = sw / 2, sh / 2, S(54)
        dl:AddCircleFilled({ cx, cy }, r, u32(P.ink, 0.55), 64)
        U.ring(dl, cx, cy, r, 1 - left / shot.total, P.accent, P.line, S(4))
        local label = tostring(math.max(1, math.ceil(left)))
        local size = 52
        local tw, th = U.measure(label, F.dispb, size)
        U.text(dl, cx - tw / 2, cy - th / 2, label, P.text, F.dispb, size)
    end

    ---------------------------------------------------------------------------
    -- The timelapse: the held hour moved on every frame, `cfg.lapse_rate` Vana'diel minutes a second
    ---------------------------------------------------------------------------

    local lapse = nil -- { minute, set }

    function L.lapsing() return lapse ~= nil end

    function L.lapse(on)
        local T = C.T
        if not on then
            lapse = nil
            return true
        end
        local ok, why = false, 'it couldn\'t load'
        if T ~= nil then ok, why = T.ready() end
        if not ok then
            C.say("The time can't be held: " .. tostring(why) .. '.')
            return false
        end
        lapse = { minute = T.held() or T.now() or 720 }
        return true
    end

    -- the hour it runs on from (the Time slider dragged while it runs)
    function L.lapse_from(minute)
        if lapse ~= nil then lapse.minute, lapse.set = minute, math.floor(minute) end
    end

    local function lapse_update(dt)
        if lapse == nil then return end
        lapse.minute = (lapse.minute + (tonumber(cfg.lapse_rate) or 30) * dt) % 1440
        local minute = math.floor(lapse.minute)
        if minute ~= lapse.set then
            if not C.T.set(minute) then
                lapse = nil
                return
            end
            lapse.set = minute
        end
    end

    ---------------------------------------------------------------------------

    -- once a frame, window or not
    function L.update(now, dt, cs)
        if st.pending_spot ~= nil then
            if not cs.on then
                st.pending_spot = nil
            elseif cs.have then
                local spot = st.pending_spot
                st.pending_spot = nil
                spot_apply(spot)
            end
        end
        orbit_update(dt, cs)
        lapse_update(dt)
        shot_update(now)
    end

    -- the camera has gone off: what needs it stops (a shot being taken finishes: it's a picture of the game either way)
    function L.camera_off()
        orbit = nil
        lapse = nil
        st.pending_spot = nil
    end

    -- the addon is going: the interface back if a shot had it hidden
    function L.unload()
        if shot ~= nil and shot.hid and vana.ui.interface_hidden() then vana.ui.set_interface_hidden(false) end
        shot = nil
    end

    return L
end
