-- The picture's settings VanaCam changes for the free camera only: /vana's own keys in vanacore.ini (depth of field,
-- the colour grade, a few effects' strengths, the nameplates, the far scenery), each kept as it was the first time it's
-- changed and put back when the camera goes off. And the looks: sets of those values under a name.
--
-- What each was (its text, or false: not set) is kept in VanaCam's settings (fx_restore), so a game that ends with the
-- camera on gets them back at the next start.
return function (C)
    local cfg, st = C.cfg, C.st
    local X = {}

    local FX = 'graphics.effects'
    X.SECTION = FX

    local function config_on(value)
        value = tostring(value or ''):lower():gsub('%s', '')
        return value == '1' or value == 'on' or value == 'true' or value == 'yes'
    end
    X.config_on = config_on

    -- a number as the ini has it: whole for whole steps, else to four places without the trailing noughts
    function X.text(value, step)
        if step >= 1 then return tostring(math.floor(value + 0.5)) end
        return (string.format('%.4f', value):gsub('0+$', ''):gsub('%.$', ''))
    end

    -- a key's section and name: 'g:<key>' is [graphics] <key> (the nameplates' hide settings, the far scenery), 'c:<key>' [camera], the rest
    -- [graphics.effects]; all are kept and put back the same way
    local function place(key)
        if key:sub(1, 2) == 'g:' then return 'graphics', key:sub(3) end
        if key:sub(1, 2) == 'c:' then return 'camera', key:sub(3) end
        if key:sub(1, 3) == 'np:' then return 'graphics', key:sub(4) end -- (as the freecam addon kept the nameplates')
        return FX, key
    end

    function X.set(key, text)
        if type(cfg.fx_restore) ~= 'table' then cfg.fx_restore = {} end
        local section, name = place(key)
        if cfg.fx_restore[key] == nil then
            local was = vana.config.get(section, name)
            if was == nil or was == '' then was = false end -- (not set: taken out again)
            cfg.fx_restore[key] = was
            C.keep()
        end
        vana.config.set(section, name, text)
        st.fx_dirty = true
    end

    -- the user's own (/vana's) text for `key`, while VanaCam has it changed; nil when it hasn't
    function X.saved(key)
        local saved = nil
        if type(cfg.fx_restore) == 'table' then saved = cfg.fx_restore[key] end -- (false: it wasn't set)
        if saved == nil then return nil end
        if saved == false then return '' end
        return saved
    end

    -- one key put back as the user had it (with /vana's Effects off they have no effect showing: its switch goes off)
    function X.reset(key)
        local saved = X.saved(key)
        if saved ~= nil and key:match('%.enabled$') and X.woken() then saved = '0' end
        if saved ~= nil then X.set(key, saved ~= '' and saved or nil) end
    end

    function X.changed()
        return type(cfg.fx_restore) == 'table' and next(cfg.fx_restore) ~= nil
    end

    -- everything put back: when the camera goes off, when the window is shut with it off, and when the addon unloads
    function X.restore()
        local saved = cfg.fx_restore
        if type(saved) ~= 'table' or next(saved) == nil then return end
        for key, was in pairs(saved) do
            local section, name = place(key)
            vana.config.set(section, name, was ~= false and was or nil)
        end
        cfg.fx_restore = nil
        st.look = nil
        C.keep()
        st.fx_dirty = false
        pcall(vana.graphics.reload)
    end

    -- every key VanaCam has changed, as it is now (false: not set): a sequence's scene (scene.lua)
    function X.snapshot()
        local out = {}
        for key in pairs(type(cfg.fx_restore) == 'table' and cfg.fx_restore or {}) do
            local section, name = place(key)
            local now = vana.config.get(section, name)
            out[key] = (now == nil or now == '') and false or now
        end
        return out
    end

    -- a snapshot put back: its keys as they were, and the ones it doesn't have as the user has them
    function X.apply_snapshot(snap)
        snap = X.wake_for(snap)
        local keys = {}
        for key in pairs(type(cfg.fx_restore) == 'table' and cfg.fx_restore or {}) do keys[key] = true end
        for key in pairs(snap) do keys[key] = true end
        for key in pairs(keys) do
            local want = snap[key]
            if want == nil then want = X.mine(key) end -- (not in it: the user's own)
            if want ~= nil then
                if want == false then want = '' end
                local section, name = place(key)
                if tostring(vana.config.get(section, name) or '') ~= want then X.set(key, want ~= '' and want or nil) end
            end
        end
    end

    -- the renderer takes the frame's changes up once, as /vana's sliders are
    function X.flush()
        if st.fx_dirty then
            st.fx_dirty = false
            pcall(vana.graphics.reload)
        end
    end

    function X.number(key, default)
        return tonumber(vana.config.get(FX, key) or '') or default
    end

    ---------------------------------------------------------------------------
    -- /vana's Effects switch ([graphics] effects): off, none of them shows, whatever its own switch says. One turned on here
    -- turns it on with every other effect's switch off, so what shows is what's picked here and nothing more of /vana's.
    ---------------------------------------------------------------------------

    -- /vana's effects, and the strength of those that are on unless set
    local EFFECTS = { ao = 1, sun = 0.6, fog = 0.01, bloom = 1.5, rays = 0.6, elight = 2.5, grade = 1, refl = 0, gear = 0, gi = 0,
        outline = 0, bands = 0, dof = 0, normalmap = 0, night = 0, night_bright = 0, day_bright = 0, indoor_lighting = 0,
        player_light = 0, sun_disc = 0 }

    local function asleep()
        local on = vana.config.get('graphics', 'effects')
        return on ~= nil and on ~= '' and not config_on(on)
    end

    -- whether VanaCam has them on over a /vana that has them off
    function X.woken()
        local was = X.saved('g:effects')
        return was ~= nil and was ~= '' and not config_on(was)
    end

    function X.wake()
        if not asleep() then return end
        for key, default in pairs(EFFECTS) do
            if X.number(key, default) > 0 then X.put(key .. '.enabled', '0') end
        end
        X.put('g:effects', '1')
    end

    -- the user's own for a key a sequence's scene doesn't have: with their Effects off, its switch off and Effects left on for the
    -- scene's own
    function X.mine(key)
        if X.woken() then
            if key == 'g:effects' then return '1' end
            if key:match('%.enabled$') and EFFECTS[key:sub(1, -9)] ~= nil then return '0' end
        end
        return X.saved(key)
    end

    -- an effect's switch: /vana's (Effects on, its strength above 0, <key>.enabled not 0); sw { key, on (the strength it's
    -- turned on at), default }
    function X.switched(sw)
        return not asleep() and tonumber(vana.config.get(FX, sw.key .. '.enabled') or '') ~= 0 and X.number(sw.key, sw.default) > 0
    end

    function X.turn(sw, on)
        if not on then
            X.set(sw.key .. '.enabled', '0')
            return
        end
        X.wake()
        if vana.config.get(FX, sw.key .. '.enabled') ~= nil then X.set(sw.key .. '.enabled', nil) end
        if X.number(sw.key, sw.default) <= 0 then X.set(sw.key, tostring(sw.on)) end
        X.clear_way(sw.stops)
        if sw.turned_on ~= nil then sw.turned_on() end
    end

    -- What in /vana would keep a row from showing as it says is put right with it: `stops`, what leaves nothing of the effect,
    -- as it's turned on; `limits`, what holds its strength back, and `also`, a key that takes the same strength, as its slider
    -- moves. Each { key, default, least or most: the ends it's let be between }: past them it's put at its default.
    function X.clear_way(list)
        for _, need in ipairs(list or {}) do
            local value = X.number(need[1], need[2])
            if value < (need.least or value) or value > (need.most or value) then X.put(need[1], X.text(need[2], 0.0001)) end
        end
    end

    -- a row's slider moved to `value`
    function X.moved(row, value)
        X.set(row.key, X.text(value, row.step))
        X.clear_way(row.stops)
        X.clear_way(row.limits)
        if row.also then X.put(row.also, X.text(value, row.step)) end
    end

    -- ... and put back as the player has it
    function X.unmoved(row)
        X.reset(row.key)
        for _, other in ipairs(row.limits ~= nil and row.limits.of or {}) do -- (shared: kept while another row of them is moved)
            if X.saved(other.key) ~= nil and X.saved(other.key) ~= tostring(vana.config.get(FX, other.key) or '') then return end
        end
        for _, list in ipairs({ row.stops or {}, row.limits or {} }) do
            for _, need in ipairs(list) do X.reset(need[1]) end
        end
        if row.also then X.reset(row.also) end
    end

    -- whether VanaCore's effects can run (Direct3D 11 or 12; its Effects switch is X.wake's), and whether it's Direct3D 12
    function X.running()
        local ok, info = pcall(vana.graphics.info)
        local good = ok and type(info) == 'table'
        return good and info.effects == true, good and info.running == 'd3d12'
    end

    ---------------------------------------------------------------------------
    -- The rows: each its key, name, icon, /vana's default, the slider's ends and step, and how its value reads
    ---------------------------------------------------------------------------

    local CP = C.G.CP
    X.DOF_SWITCH = { key = 'dof', on = 12, default = 0 }
    X.GRADE_SWITCH = { key = 'grade', on = 1, default = 1 }
    X.DOF = {
        { key = 'dof', label = 'Strength', icon = CP.bullseye, default = 0, min = 1, max = 40, step = 1, fmt = '%.0f px',
          tip = 'How blurred the farthest things get, in pixels.' },
        { focus = 'mode', label = 'Focus', icon = CP.crosshairs },
        { focus = 'distance', label = 'Distance', icon = CP.locate },
        { key = 'dof_range', label = 'Sharp zone', icon = CP.arrows_h, default = 0.5, min = 0, max = 3, step = 0.05, fmt = '%.2f',
          tip = 'How deep the sharp part round the focus is before the blur starts.' },
    }
    local WHOLE = { { 'grade', 1, least = 1 } } -- (the grade at part strength shows only part of what its sliders say)
    X.GRADE = {
        { key = 'sat', label = 'Saturation', icon = CP.droplet, default = 1.12, min = 0, max = 2, step = 0.02, fmt = '%.2f',
          tip = '0 is black and white, 1 the colours as they are.' },
        { key = 'contrast', label = 'Contrast', icon = CP.half, default = 0.2, min = 0, max = 1, step = 0.05, fmt = '%.2f',
          tip = 'Darker darks and brighter lights.' },
        { key = 'brightness', label = 'Brightness', icon = CP.sun, default = 0, min = -1, max = 1, step = 0.05, fmt = '%+.2f',
          tip = 'The midtones lifted or lowered; black and white stay.' },
        { key = 'warmth', label = 'Warmth', icon = CP.fire, default = 0, min = -1, max = 1, step = 0.05, fmt = '%+.2f',
          tip = 'Bluer (cool) to more orange (warm).' },
        { key = 'hue', label = 'Hue', icon = CP.palette, default = 0, min = -180, max = 180, step = 1, fmt = '%+.0f\194\176',
          tip = 'Every colour turned round the colour wheel; greys stay.' },
    }
    -- /vana's effects that most change a picture, each its own switch and its strength
    X.GFX = {
        { key = 'ao', label = 'Occlusion', icon = CP.cube, default = 1.0, on = 1.0, min = 0.05, max = 2, step = 0.05,
          tip = 'Ambient occlusion: how dark corners and creases get.' },
        { key = 'sun', label = 'Shadows', icon = CP.half, default = 0.6, on = 0.6, min = 0.05, max = 1, step = 0.05,
          also = 'sun_moon_strength', stops = { { 'sun_moon', 1, least = 1 }, { 'sun_moon_strength', 0.6, least = 0.05 } },
          tip = "How dark VanaCore's shadows are, the sun's by day and the moon's by night." },
        { key = 'day_bright', label = 'Sun', icon = CP.sun, default = 0, on = 1, min = 0, max = 3, step = 0.05,
          tip = 'A stronger sun outdoors by day: what faces it is lit brighter.' },
        { key = 'refl', label = 'Reflections', icon = CP.water, default = 0, on = 1, min = 0.05, max = 2, step = 0.05, dx12 = true,
          tip = 'How strong reflections are on floors and flat ground. Direct3D 12.' },
        { key = 'bloom', label = 'Bloom', icon = CP.lightbulb, default = 1.5, on = 1.5, min = 0.05, max = 5, step = 0.05,
          stops = { { 'threshold', 0.75, most = 0.95 } }, tip = 'How strongly bright lights glow.' },
        -- (shown as /vana's Density, 0 to 100: `times` what vanacore.ini keeps)
        { key = 'fog', label = 'Height fog', icon = CP.cloud, default = 0.01, on = 0.01, min = 0.0005, max = 0.05, step = 0.0005,
          times = 2000, fmt = '%.0f', stops = { { 'fog_max', 0.6, least = 0.05 } },
          limits = { { 'fog_max', 0.6, least = 0.6 }, { 'fog_start', 0, most = 0 } }, tip = 'How thick the fog near the ground is.' },
    }

    WHOLE.of = X.GRADE
    for _, row in ipairs(X.GRADE) do row.limits = WHOLE end

    ---------------------------------------------------------------------------
    -- Depth of field's focus. /vana's own ("You") is the nearest thing just below the screen's middle, where the game's
    -- camera keeps the character: under the free camera that isn't the character at all.
    --   Player  your character, wherever it is in the view ([graphics.effects] dof_player 1)
    --   Centre  the nearest thing at the view's middle (dof_player 0, written, to tell it from never chosen)
    --   Free    a distance of your own from the camera (dof_focus), 0.5 to 100
    ---------------------------------------------------------------------------

    X.FOCUS_NEAR, X.FOCUS_FAR = 0.5, 100

    function X.focus_mode()
        if X.number('dof_focus', 0) > 0 then return 3 end
        return X.number('dof_player', 0) ~= 0 and 1 or 2
    end

    -- how far along the camera's forward your character's middle is; nil when it can't be told (or it's behind)
    function X.player_depth()
        local e = C.me()
        local x, y, z, yaw, tilt = vana.camera.pose()
        if e == nil or x == nil or z == nil or yaw == nil then return nil end
        tilt = tilt or 0
        -- (the world's x, up and z: an entity's z is its height, its y the world's z; its middle is a yalm up)
        local depth = (e.x - x) * math.cos(tilt) * math.cos(yaw) + (e.z + 1 - y) * math.sin(tilt) + (e.y - z) * math.cos(tilt) * math.sin(yaw)
        return depth > X.FOCUS_NEAR and math.min(depth, X.FOCUS_FAR) or nil
    end

    function X.set_focus_mode(mode)
        local was, at = X.focus_mode(), X.number('dof_focus', 0)
        if at > 0 then st.dof_free = at end
        if mode == 3 then
            local start = (was == 1 and X.player_depth()) or st.dof_free or X.player_depth() or 10
            X.set('dof_focus', X.text(math.max(X.FOCUS_NEAR, math.min(X.FOCUS_FAR, start)), 0.01))
            return
        end
        if vana.config.get(FX, 'dof_focus') ~= nil then X.set('dof_focus', nil) end
        X.set('dof_player', mode == 1 and '1' or '0')
    end

    -- turned on with no focus chosen yet, depth of field is on Player
    function X.DOF_SWITCH.turned_on()
        if vana.config.get(FX, 'dof_player') == nil and X.number('dof_focus', 0) <= 0 then X.set('dof_player', '1') end
    end

    ---------------------------------------------------------------------------
    -- The sun the shadows are cast by, placed by hand: [graphics.effects] sun_free (1: the shadows' light where sun_free_az
    -- and sun_free_el say, whatever the game's sun and the hour), its bearing round the horizon (0 to 360) and its height
    -- over it (-20 to 90, 90 straight down). VanaCore's /vana has them under Shadows, Advanced Settings, Custom sun position.
    ---------------------------------------------------------------------------

    X.SUN_AZ, X.SUN_EL = 170, 41 -- VanaCore's defaults
    X.SUN_EL_MIN, X.SUN_EL_MAX = -20, 90

    function X.sun_placed()
        return X.number('sun_free', 0) ~= 0
    end

    function X.sun_angles()
        return X.number('sun_free_az', X.SUN_AZ) % 360, X.number('sun_free_el', X.SUN_EL)
    end

    -- `key` set to `text` (nil: taken out) only when it isn't already: a track writes every frame it plays, and the
    -- renderer takes a change up again each time
    function X.put(key, text)
        local section, name = place(key)
        local now = vana.config.get(section, name)
        if now == '' then now = nil end
        if now ~= text then X.set(key, text) end
    end

    local SHADOWS
    for _, row in ipairs(X.GFX) do
        if row.key == 'sun' then SHADOWS = row end
    end

    function X.place_sun(on)
        if on and not X.switched(SHADOWS) then X.turn(SHADOWS, true) end -- (nothing to see of it with no shadows)
        if on then X.put('sun_free', '1') else X.reset('sun_free') end
        if not on and X.sun_placed() then X.put('sun_free', '0') end -- (it was on before VanaCam: off is off)
    end

    function X.set_sun(az, el)
        X.place_sun(true)
        X.put('sun_free_az', X.text(az % 360, 0.1))
        X.put('sun_free_el', X.text(math.max(X.SUN_EL_MIN, math.min(X.SUN_EL_MAX, el)), 0.1))
    end

    ---------------------------------------------------------------------------
    -- Falling snow, whatever the weather: VanaCore's ([graphics] weather.snow.force), outdoors, over the weathers ticked for
    -- its settling snow (weather.snow.in.*). A VanaCore without that key goes by the ticks: all of them on, and not kept to
    -- snow zones (weather.snow.zones), it falls in any weather but rain, thunder, heat and dust. It settles with Direct3D 12.
    ---------------------------------------------------------------------------

    local SNOW_IN = { 'clear', 'sun', 'clouds', 'fog', 'wind', 'light', 'dark' }
    -- the tick each weather (0x057's ids) goes by
    local SNOW_TICK = { [0] = 'clear', [1] = 'sun', [2] = 'clouds', [3] = 'fog', [10] = 'wind', [11] = 'wind', [16] = 'light',
        [17] = 'light', [18] = 'dark', [19] = 'dark' }

    local function snow_force() return tonumber(vana.config.get('graphics', 'weather.snow.force') or '') or 0 end
    function X.snow_forced() return snow_force() > 0 end
    function X.snow_kept_out() return snow_force() < 0 end

    -- snow and blizzards, which snow by themselves
    function X.snowy(weather) return weather == 12 or weather == 13 end

    -- whether it snows in `weather`: made to by VanaCam, the weather's own, or by the player's own ticks, which don't count in
    -- a weather VanaCam holds (`held`)
    function X.snowing(weather, held)
        local force = snow_force()
        if force ~= 0 then return force > 0 end
        if X.snowy(weather) then return held or config_on(vana.config.get('graphics', 'weather') or '1') end
        if held then return false end
        local name = SNOW_TICK[weather or -1]
        if name == nil or not config_on(vana.config.get('graphics', 'weather') or '1') then return false end
        if not config_on(vana.config.get('graphics', 'weather.snow.settle') or '1') then return false end
        if config_on(vana.config.get('graphics', 'weather.snow.zones')) then return false end
        local value = vana.config.get('graphics', 'weather.snow.in.' .. name)
        return config_on(value ~= nil and value ~= '' and value or (name == 'clouds' and '1' or '0'))
    end

    -- snow made to fall (true), kept out of `weather` (false: -1 where it would snow with the player's own settings back, and
    -- their ticks off, for a VanaCore without -1), or the weather's own again (nil)
    function X.force_snow(on, weather, held)
        if on then
            X.put('g:weather', '1')
            X.put('g:weather.snow.force', '1')
            X.put('g:weather.snow.settle', '1')
            X.put('g:weather.snow.zones', '0')
            for _, name in ipairs(SNOW_IN) do X.put('g:weather.snow.in.' .. name, '1') end
            return
        end
        for _, name in ipairs(SNOW_IN) do X.reset('g:weather.snow.in.' .. name) end
        X.reset('g:weather.snow.force')
        X.reset('g:weather.snow.zones')
        X.reset('g:weather.snow.settle')
        X.reset('g:weather')
        if X.snow_forced() then X.put('g:weather.snow.force', '0') end
        if on == false and X.snowing(weather, held) then
            X.put('g:weather.snow.force', '-1')
            for _, name in ipairs(SNOW_IN) do X.put('g:weather.snow.in.' .. name, '0') end
        end
    end

    ---------------------------------------------------------------------------
    -- Rain, whatever the weather: VanaCore's ([graphics] rain.force 1; Direct3D 11 or 12), or none in a rainy one (-1: the
    -- game's own faint rain is left out too; a VanaCore without -1 takes rain 0, which still shows that one). The weather's
    -- own sky, light and sound stay.
    ---------------------------------------------------------------------------

    local RAIN_KEYS = { 'g:rain.force', 'g:rain', 'g:water', 'g:water.style', 'g:water.mirror' }

    local function rain_force() return tonumber(vana.config.get('graphics', 'rain.force') or '') or 0 end

    -- whether `weather` rains by itself: rain and squalls, and the thunder weathers with VanaCore's rain in them, in a zone
    -- whose files have a rainy weather (`set`: W.in_zone's; nil, not known)
    local function rains(weather, set)
        if set ~= nil and not set[6] and not set[7] then return false end
        if weather == 6 or weather == 7 then return true end
        local function on(key, default) return config_on(vana.config.get('graphics', key) or default) end
        return (weather == 14 or weather == 15) and on('water', '0') and on('rain', '1') and on('rain.thunder', '1')
    end

    function X.raining(weather, set)
        local force = rain_force()
        if force ~= 0 then return force > 0 end
        return rains(weather, set)
    end

    -- what VanaCam has made of the rain: true falling, false none, nil the weather's own
    function X.rain_held()
        local force, saved = rain_force(), X.saved('g:rain.force')
        if saved == nil or force == 0 or force == (tonumber(saved) or 0) then return nil end
        return force > 0
    end

    -- rain made to fall (true), kept out (false), or the weather's own again (nil)
    function X.hold_rain(on)
        for _, key in ipairs(RAIN_KEYS) do X.reset(key) end
        if on == nil then return end
        X.put('g:rain.force', on and '1' or '-1')
        X.put('g:rain', on and '1' or '0')
        -- (VanaCore's rain needs its Water Shader on: turned on for it, the water is left the game's own)
        if on and not config_on(vana.config.get('graphics', 'water')) then
            X.put('g:water', '1')
            X.put('g:water.style', '0')
            X.put('g:water.mirror', '0')
        end
    end

    -- a weather picked in VanaCam is shown as it's named: /vana's Preview rain doesn't rain in it, and Rain or Snow isn't kept dry
    -- or bare by a switch turned off in the weather before
    function X.weather_picked(weather)
        if rain_force() > 0 and X.rain_held() == nil then X.put('g:rain.force', '0') end
        if (weather == 6 or weather == 7) and rain_force() < 0 then X.hold_rain(nil) end
        if X.snowy(weather) and X.snow_kept_out() then X.force_snow(nil) end
        X.put('g:sky.clouds.held', nil) -- (a preset's clouds were that weather's)
    end

    -- the switch: the weather's own rain, or lack of it, where that is as asked; else held so
    function X.set_rain(on, weather, set)
        X.hold_rain(nil)
        if X.raining(weather, set) ~= on then X.hold_rain(on) end
    end

    ---------------------------------------------------------------------------
    -- How fast the clouds go: VanaCore's own (True Sky, Direct3D 12; [graphics] sky and sky.clouds), sky.clouds.speed, 0
    -- (still) to 10 (VanaCore 0.9.52 and older stop at 4). They go on from where they are at any speed. The game's own clouds have
    -- no speed to set: a speed picked here turns VanaCore's on in their place (and Game's clouds over them off).
    ---------------------------------------------------------------------------

    X.CLOUD_MAX, X.CLOUD_STEP = 10, 0.5

    -- whether VanaCore's clouds can be drawn
    function X.clouds_can()
        local _, d3d12 = X.running()
        return d3d12
    end

    -- whether they are, as /vana has it or as VanaCam does
    function X.clouds_on()
        return X.clouds_can() and config_on(vana.config.get('graphics', 'sky')) and config_on(vana.config.get('graphics', 'sky.clouds') or '1')
    end

    -- (VanaCore after 0.9.67 picks a zone's speed between sky.clouds.speed.min and .max: both are set to the one asked for, with
    -- the one older ones read)
    local CLOUD_KEYS = { 'sky.clouds.speed', 'sky.clouds.speed.min', 'sky.clouds.speed.max' }

    function X.cloud_speed()
        local least = tonumber(vana.config.get('graphics', 'sky.clouds.speed.min') or '')
        local most = tonumber(vana.config.get('graphics', 'sky.clouds.speed.max') or '')
        local speed = least ~= nil and most ~= nil and (least + most) / 2 or least or most
            or tonumber(vana.config.get('graphics', 'sky.clouds.speed') or '') or 1
        return math.max(0, math.min(X.CLOUD_MAX, speed))
    end

    local function show_clouds()
        if not X.clouds_on() then
            X.put('g:sky', '1')
            X.put('g:sky.clouds', '1')
        end
    end

    function X.set_cloud_speed(speed)
        local text = X.text(math.max(0, math.min(X.CLOUD_MAX, speed)), X.CLOUD_STEP)
        for _, key in ipairs(CLOUD_KEYS) do X.put('g:' .. key, text) end
        show_clouds()
        if config_on(vana.config.get('graphics', 'sky.gameclouds')) then X.put('g:sky.gameclouds', '0') end
    end

    local CLOUD_ALL = { 'sky', 'sky.clouds', 'sky.gameclouds' }
    for _, key in ipairs(CLOUD_KEYS) do CLOUD_ALL[#CLOUD_ALL + 1] = key end

    -- whether the clouds' speed is VanaCam's now, and it put back as the player had it
    function X.cloud_moved()
        for _, key in ipairs(CLOUD_ALL) do
            local was = X.saved('g:' .. key)
            if was ~= nil and was ~= tostring(vana.config.get('graphics', key) or '') then return true end
        end
        return false
    end

    function X.reset_cloud_speed()
        for _, key in ipairs(CLOUD_ALL) do X.reset('g:' .. key) end
    end

    -- VanaCore's clouds as they're drawn now, for a preset (vana.graphics.sky_clouds: the zone's own amount, size, height and
    -- streaks, as text); nil when they aren't on, or with a VanaCore without it
    function X.clouds_now()
        if not X.clouds_on() or vana.graphics.sky_clouds == nil then return nil end
        local ok, text = pcall(vana.graphics.sky_clouds)
        return ok and type(text) == 'string' and text or nil
    end

    -- ... put back while a weather is held ([graphics] sky.clouds.held), at `speed` where VanaCam had set one; nil, the zone's own
    function X.hold_clouds(text, speed)
        if X.cloud_moved() then X.reset_cloud_speed() end
        X.put('g:sky.clouds.held', text)
        if not X.clouds_can() then return end
        if speed ~= nil then X.set_cloud_speed(speed) elseif text ~= nil then show_clouds() end
    end

    ---------------------------------------------------------------------------
    -- Nameplates and the far scenery ([graphics] keys)
    ---------------------------------------------------------------------------

    -- hiding every name is all eight on
    local NAMEPLATE_HIDES = { 'hideown', 'hideparty', 'hidealliance', 'hideplayers', 'hidenpcs', 'hidemonsters', 'hidetrusts', 'hidepets' }

    function X.nameplates_shown()
        for _, name in ipairs(NAMEPLATE_HIDES) do
            if not config_on(vana.config.get('graphics', 'nameplates.' .. name)) then return true end
        end
        return false
    end

    function X.show_nameplates(on)
        for _, name in ipairs(NAMEPLATE_HIDES) do
            local key = 'g:nameplates.' .. name
            if on then
                X.reset(key)
                if config_on(vana.config.get('graphics', 'nameplates.' .. name)) then X.put(key, '0') end -- (hidden in /vana: on is on)
            else
                X.set(key, '1')
            end
        end
    end

    -- Scenery detail: Farther ([graphics] lod=range) and Draw the whole zone in view (drawdistance.full), the two a far
    -- view needs
    -- /vana's Draw distance, which both far settings here go by: its switch on (and, for the scenery, past the game's own)
    local function distance_on() return config_on(vana.config.get('graphics', 'drawdistance.enabled') or '1') end
    local function distance() return tonumber(vana.config.get('graphics', 'drawdistance') or '') or 5 end

    function X.scenery_on()
        return distance_on() and distance() > 1 and tostring(vana.config.get('graphics', 'lod') or 'game'):lower() == 'range'
            and config_on(vana.config.get('graphics', 'drawdistance.full'))
    end

    function X.set_scenery(on)
        if on then
            X.set('g:lod', 'range')
            X.set('g:drawdistance.full', '1')
            X.put('g:drawdistance.enabled', '1')
            X.put('g:drawdistance.large_off', '0') -- (Al'Taieu, held at the game's own distance)
            if distance() <= 1 then X.put('g:drawdistance', '5') end
            if (tonumber(vana.config.get('graphics', 'lod.range') or '') or 2) <= 1 then X.put('g:lod.range', '2') end
        elseif X.saved('g:lod') ~= nil and (X.saved('g:lod'):lower() ~= 'range' or not config_on(X.saved('g:drawdistance.full'))) then
            X.reset('g:lod') -- as it was before VanaCam turned it on
            X.reset('g:drawdistance.full')
        else
            X.set('g:lod', 'game') -- it was on already: off is the game's
            X.set('g:drawdistance.full', '0')
        end
    end

    -- Far effects: the zone's effects (fountains, lamps' flames, smoke, crystals' glow) made out to many times their own
    -- distance ([graphics] drawdistance.effects; 0 or 1 is the game's), so a fountain far off plays
    X.EFFECTS_FAR = 10

    function X.effects_far()
        return distance_on() and (tonumber(vana.config.get('graphics', 'drawdistance.effects') or '') or 0) > 1
    end

    function X.set_effects_far(on)
        local saved = X.saved('g:drawdistance.effects')
        if on then
            X.set('g:drawdistance.effects', tostring(X.EFFECTS_FAR))
            X.put('g:drawdistance.enabled', '1')
        elseif saved ~= nil and (tonumber(saved) or 0) <= 1 then
            X.reset('g:drawdistance.effects') -- as it was before VanaCam turned it up
        else
            X.set('g:drawdistance.effects', '0') -- it was far already: off is the game's
        end
    end

    -- the grass grows round the free camera ([graphics] grass.freecam, on unless set): the player's own setting, kept
    function X.grass_follows()
        local follow = vana.config.get('graphics', 'grass.freecam')
        return follow == nil or follow == '' or config_on(follow)
    end

    function X.set_grass(on)
        vana.config.set('graphics', 'grass.freecam', on and '1' or '0')
        st.fx_dirty = true
    end

    ---------------------------------------------------------------------------
    -- Looks: a name over a set of values. The built-in ones are colour grades; one of the player's own keeps the whole
    -- Look tab (depth of field, colour, effects) as it was when it was saved.
    ---------------------------------------------------------------------------

    X.LOOKS = {
        { id = 'vivid', name = 'Vivid', v = { sat = 1.35, contrast = 0.3, brightness = 0.02, warmth = 0.05, hue = 0 } },
        { id = 'warm', name = 'Warm', v = { sat = 1.15, contrast = 0.25, brightness = 0.03, warmth = 0.35, hue = 0 } },
        { id = 'cool', name = 'Cool', v = { sat = 1.0, contrast = 0.25, brightness = 0, warmth = -0.35, hue = 0 } },
        { id = 'dusk', name = 'Dusk', v = { sat = 1.2, contrast = 0.3, brightness = -0.02, warmth = 0.25, hue = -8 } },
        { id = 'faded', name = 'Faded', v = { sat = 0.75, contrast = 0.05, brightness = 0.12, warmth = 0.1, hue = 0 } },
        { id = 'noir', name = 'Noir', v = { sat = 0, contrast = 0.55, brightness = -0.03, warmth = 0, hue = 0 } },
        { id = 'dream', name = 'Dream', v = { sat = 1.1, contrast = 0.1, brightness = 0.1, warmth = 0.1, hue = 0, bloom = 2.5 } },
    }

    local STEPS = {}
    for _, list in ipairs({ X.DOF, X.GRADE, X.GFX }) do
        for _, row in ipairs(list) do
            if row.key then STEPS[row.key] = row.step end
        end
    end

    -- the rest of /vana's colour grade, which a look that comes with VanaCam leaves out: it's the same whatever /vana has
    local REST = { 'shadows', 'highlights', 'midtones', 'whites', 'rolloff', 'light_tint', 'clarity', 'day_night_warmth' }

    -- every key a look of the player's own keeps: the rows' and their switches', and what those put right
    local OWN_KEYS = { 'dof.enabled', 'grade.enabled', 'grade', 'dof_focus', 'dof_player', 'sun_moon', 'sun_moon_strength', 'threshold',
        'fog_max', 'fog_start' }
    for _, key in ipairs(REST) do OWN_KEYS[#OWN_KEYS + 1] = key end
    for key in pairs(STEPS) do OWN_KEYS[#OWN_KEYS + 1] = key end
    for _, row in ipairs(X.GFX) do OWN_KEYS[#OWN_KEYS + 1] = row.key .. '.enabled' end

    -- A sequence's scene made with Effects on, for a player with them off: they're woken, and what it has a setting of is switched on
    -- (its own switch, where the scene has one, says otherwise)
    local PART_OF = { dof_range = 'dof', dof_focus = 'dof', dof_player = 'dof', sun_free = 'sun', sun_free_az = 'sun', sun_free_el = 'sun',
        sun_moon = 'sun', sun_moon_strength = 'sun', threshold = 'bloom', fog_max = 'fog', fog_start = 'fog' }
    for _, row in ipairs(X.GRADE) do PART_OF[row.key] = 'grade' end
    for _, key in ipairs(REST) do PART_OF[key] = 'grade' end

    function X.wake_for(snap)
        if not (asleep() or X.woken()) then return snap end
        local out, parts = {}, {}
        for key, value in pairs(snap) do
            out[key] = value
            local own = key:match('^(.*)%.enabled$')
            local effect = PART_OF[key] or EFFECTS[key] ~= nil and key or own ~= nil and EFFECTS[own] ~= nil and value ~= '0' and own
            if effect then parts[effect] = true end
        end
        if next(parts) == nil then return snap end
        X.wake()
        for effect in pairs(parts) do
            if out[effect .. '.enabled'] == nil then out[effect .. '.enabled'] = false end
        end
        return out
    end

    -- a built-in look: the grade on, whole and with nothing else in it, its values set (and bloom's, for the one that has it)
    function X.apply_look(look)
        X.turn(X.GRADE_SWITCH, true)
        X.clear_way(WHOLE)
        for _, key in ipairs(REST) do
            if X.number(key, 0) ~= 0 then X.put(key, '0') end
        end
        for key, value in pairs(look.v) do
            if key == 'bloom' then
                if vana.config.get(FX, 'bloom.enabled') ~= nil then X.set('bloom.enabled', nil) end
            end
            X.set(key, X.text(value, STEPS[key] or 0.01))
        end
        st.look = look.id
    end

    -- one of the player's own: every key as it was saved (false: not set)
    function X.apply_own(look)
        X.wake()
        for _, key in ipairs(OWN_KEYS) do
            local value = look.v[key]
            if value ~= nil then
                local now = vana.config.get(FX, key)
                if value == false then
                    if now ~= nil and now ~= '' then X.set(key, nil) end
                elseif now ~= value then
                    X.set(key, value)
                end
            end
        end
        st.look = look.name
    end

    function X.save_look(name)
        local v = {}
        for _, key in ipairs(OWN_KEYS) do
            local now = vana.config.get(FX, key)
            if now == nil or now == '' then v[key] = false else v[key] = now end
            if asleep() and key:match('%.enabled$') then v[key] = '0' end -- (none of them shows)
        end
        if type(cfg.looks) ~= 'table' then cfg.looks = {} end
        cfg.looks[#cfg.looks + 1] = { name = name, v = v }
        st.look = name
        C.keep()
    end

    -- the colour as the player has it in /vana: every look's key put back
    function X.clear_look()
        for _, key in ipairs({ 'sat', 'contrast', 'brightness', 'warmth', 'hue', 'grade', 'grade.enabled', 'bloom', 'bloom.enabled' }) do
            X.reset(key)
        end
        for _, key in ipairs(REST) do X.reset(key) end
        st.look = nil
    end

    return X
end
