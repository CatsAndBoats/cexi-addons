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

    -- a key's section and name: 'g:<key>' is [graphics] <key> (the nameplates' hide settings, the far scenery), the rest
    -- [graphics.effects]; all are kept and put back the same way
    local function place(key)
        if key:sub(1, 2) == 'g:' then return 'graphics', key:sub(3) end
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

    -- one key put back as the user had it
    function X.reset(key)
        local saved = X.saved(key)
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
        local keys = {}
        for key in pairs(type(cfg.fx_restore) == 'table' and cfg.fx_restore or {}) do keys[key] = true end
        for key in pairs(snap) do keys[key] = true end
        for key in pairs(keys) do
            local want = snap[key]
            if want == nil then want = X.saved(key) end -- (not in it: the user's own)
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

    -- an effect's switch: /vana's (its strength above 0, <key>.enabled not 0); sw { key, on (the strength it's turned on
    -- at), default }
    function X.switched(sw)
        return tonumber(vana.config.get(FX, sw.key .. '.enabled') or '') ~= 0 and X.number(sw.key, sw.default) > 0
    end

    function X.turn(sw, on)
        if not on then
            X.set(sw.key .. '.enabled', '0')
            return
        end
        if vana.config.get(FX, sw.key .. '.enabled') ~= nil then X.set(sw.key .. '.enabled', nil) end
        if X.number(sw.key, sw.default) <= 0 then X.set(sw.key, tostring(sw.on)) end
        if sw.turned_on ~= nil then sw.turned_on() end
    end

    -- whether VanaCore's effects are running (/vana's Effects on, Direct3D 11 or 12), and whether it's Direct3D 12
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
    X.FOG_SWITCH = { key = 'fog', on = 0.01, default = 0.01 }
    X.DOF = {
        { key = 'dof', label = 'Strength', icon = CP.bullseye, default = 0, min = 1, max = 40, step = 1, fmt = '%.0f px',
          tip = 'How blurred the farthest things get, in pixels.' },
        { focus = 'mode', label = 'Focus', icon = CP.crosshairs },
        { focus = 'distance', label = 'Distance', icon = CP.locate },
        { key = 'dof_range', label = 'Sharp zone', icon = CP.arrows_h, default = 0.5, min = 0, max = 3, step = 0.05, fmt = '%.2f',
          tip = 'How deep the sharp part round the focus is before the blur starts.' },
    }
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
          tip = "How dark VanaCore's sun shadows are." },
        { key = 'day_bright', label = 'Sun', icon = CP.sun, default = 0, on = 1, min = 0, max = 3, step = 0.05,
          tip = 'A stronger sun outdoors by day: what faces it is lit brighter.' },
        { key = 'refl', label = 'Reflections', icon = CP.water, default = 0, on = 1, min = 0.05, max = 2, step = 0.05, dx12 = true,
          tip = 'How strong reflections are on floors and flat ground. Direct3D 12.' },
        { key = 'bloom', label = 'Bloom', icon = CP.lightbulb, default = 1.5, on = 1.5, min = 0.05, max = 5, step = 0.05,
          tip = 'How strongly bright lights glow.' },
    }
    -- the height fog (VanaCore's; the game's own distance fog isn't touched), as /vana's panel has it: a row's value reads
    -- `times` what vanacore.ini keeps. (Its density stops short of 0, which is the switch's off.)
    X.FOG = {
        { key = 'fog', label = 'Density', icon = CP.cloud, default = 0.01, min = 0.0005, max = 0.05, step = 0.0005, times = 2000,
          fmt = '%.0f', tip = 'How thick the fog is.' },
        { key = 'fog_max', label = 'Thickness', icon = CP.half, default = 0.6, min = 0, max = 1, step = 0.05, fmt = '%.2f',
          tip = 'The most fog that can ever cover something.' },
        { key = 'fog_falloff', label = 'Thinning', icon = CP.sliders, default = 0.08, min = 0, max = 0.5, step = 0.005, times = 200,
          fmt = '%.0f', tip = 'How quickly the fog thins as you go higher.' },
        { key = 'fog_height', label = 'Distance', icon = CP.video, default = 2, min = 0, max = 20, step = 0.5, fmt = '%.1f',
          tip = 'How far below the camera the density is measured. Higher thins the fog round the camera.' },
        { key = 'fog_floor', label = 'Stops below', icon = CP.chev_down, default = 4, min = 0, max = 30, step = 0.5, fmt = '%.1f',
          tip = 'How far below the camera the fog keeps thickening; lower down it stays that thick.' },
        { key = 'fog_sunlight', label = 'Sunlight', icon = CP.sun, default = 2.5, min = 0, max = 10, step = 0.5, fmt = '%.1f',
          tip = 'How much the sun lights up the fog.' },
        { fog = 'glow', label = 'Sun glow', icon = CP.lightbulb, tip = 'How wide the fog glows when you look toward the sun.' },
        { fog = 'colour', label = 'Colour', icon = CP.palette, tip = "The fog's colour." },
    }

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
    -- The height fog's glow (fog_glow: a word, or a number, which is the nearest word's) and colour (fog_color: the zone's
    -- own, the sky's, or fog_custom's)
    ---------------------------------------------------------------------------

    X.FOG_CUSTOM = '#B8C8DC' -- VanaCore's default

    function X.fog_glow()
        local text = tostring(vana.config.get(FX, 'fog_glow') or ''):lower()
        if text == 'low' or text == 'medium' or text == 'high' then return text end
        local value = tonumber(text)
        if value == nil or value >= 0.85 then return 'low' end
        return value >= 0.675 and 'medium' or 'high'
    end

    function X.fog_colour()
        local text = tostring(vana.config.get(FX, 'fog_color') or ''):lower()
        return (text == 'sky' or text == 'custom') and text or 'game'
    end

    -- the custom colour, as #RRGGBB
    function X.fog_custom()
        local digits = tostring(vana.config.get(FX, 'fog_custom') or ''):match('^#?(%x%x%x%x%x%x)$')
        return digits ~= nil and '#' .. digits or X.FOG_CUSTOM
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

    function X.place_sun(on)
        if on then X.put('sun_free', '1') else X.reset('sun_free') end
        if not on and X.sun_placed() then X.put('sun_free', '0') end -- (it was on before VanaCam: off is off)
    end

    function X.set_sun(az, el)
        X.put('sun_free', '1')
        X.put('sun_free_az', X.text(az % 360, 0.1))
        X.put('sun_free_el', X.text(math.max(X.SUN_EL_MIN, math.min(X.SUN_EL_MAX, el)), 0.1))
    end

    ---------------------------------------------------------------------------
    -- Falling snow, whatever the weather: VanaCore's settling snow (Direct3D 12; [graphics] weather.snow.settle) lies in
    -- the weathers ticked for it (weather.snow.in.*), and in one that isn't snow it makes snow fall as well, as much as in a
    -- snowfall. All of them ticked, and not kept to snow zones (weather.snow.zones), snow falls outdoors in clear skies,
    -- sunshine, clouds, fog, wind, auroras and gloom. Not in rain, thunder, heat or dust: VanaCore draws one of those in
    -- its place. Snow and blizzards fall as they do, where the zone's own files have them.
    ---------------------------------------------------------------------------

    local SNOW_IN = { 'clear', 'sun', 'clouds', 'fog', 'wind', 'light', 'dark' }
    -- the weathers (0x057's ids) snow can be made to fall in
    X.SNOW_WEATHERS = { [0] = true, [1] = true, [2] = true, [3] = true, [10] = true, [11] = true, [16] = true, [17] = true,
        [18] = true, [19] = true }

    function X.snow_forced()
        if not config_on(vana.config.get('graphics', 'weather.snow.settle') or '1') then return false end
        if config_on(vana.config.get('graphics', 'weather.snow.zones')) then return false end
        for _, name in ipairs(SNOW_IN) do
            local value = vana.config.get('graphics', 'weather.snow.in.' .. name)
            if not config_on(value ~= nil and value ~= '' and value or (name == 'clouds' and '1' or '0')) then return false end
        end
        return true
    end

    function X.force_snow(on)
        if on then
            X.put('g:weather', '1')
            X.put('g:weather.snow.settle', '1')
            X.put('g:weather.snow.zones', '0')
            for _, name in ipairs(SNOW_IN) do X.put('g:weather.snow.in.' .. name, '1') end
            return
        end
        for _, name in ipairs(SNOW_IN) do X.reset('g:weather.snow.in.' .. name) end
        X.reset('g:weather.snow.zones')
        X.reset('g:weather.snow.settle')
        X.reset('g:weather')
        if X.snow_forced() then -- (the player has snow everywhere of their own: off is the clear skies' and the sun's off)
            for _, name in ipairs({ 'clear', 'sun', 'fog', 'wind', 'light', 'dark' }) do X.put('g:weather.snow.in.' .. name, '0') end
        end
    end

    ---------------------------------------------------------------------------
    -- How fast the clouds go: VanaCore's own (True Sky, Direct3D 12; [graphics] sky and sky.clouds), sky.clouds.speed, 0
    -- (still) to 10 (VanaCore 0.9.52 and older stop at 4). They go on from where they are at any speed. The game's own clouds have no speed to set.
    ---------------------------------------------------------------------------

    X.CLOUD_MAX, X.CLOUD_STEP = 10, 0.5

    -- whether VanaCore's clouds are drawn
    function X.clouds_on()
        local _, d3d12 = X.running()
        return d3d12 and config_on(vana.config.get('graphics', 'sky')) and config_on(vana.config.get('graphics', 'sky.clouds') or '1')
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

    function X.set_cloud_speed(speed)
        local text = X.text(math.max(0, math.min(X.CLOUD_MAX, speed)), X.CLOUD_STEP)
        for _, key in ipairs(CLOUD_KEYS) do X.put('g:' .. key, text) end
    end

    -- whether the clouds' speed is VanaCam's now, and it put back as the player had it
    function X.cloud_moved()
        for _, key in ipairs(CLOUD_KEYS) do
            local was = X.saved('g:' .. key)
            if was ~= nil and was ~= tostring(vana.config.get('graphics', key) or '') then return true end
        end
        return false
    end

    function X.reset_cloud_speed()
        for _, key in ipairs(CLOUD_KEYS) do X.reset('g:' .. key) end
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
                X.reset(key) -- (as they were: some of them may have been hidden already)
            else
                X.set(key, '1')
            end
        end
    end

    -- Scenery detail: Farther ([graphics] lod=range) and Draw the whole zone in view (drawdistance.full), the two a far
    -- view needs
    function X.scenery_on()
        return tostring(vana.config.get('graphics', 'lod') or 'game'):lower() == 'range'
            and config_on(vana.config.get('graphics', 'drawdistance.full'))
    end

    function X.set_scenery(on)
        if on then
            X.set('g:lod', 'range')
            X.set('g:drawdistance.full', '1')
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
        return (tonumber(vana.config.get('graphics', 'drawdistance.effects') or '') or 0) > 1
    end

    function X.set_effects_far(on)
        local saved = X.saved('g:drawdistance.effects')
        if on then
            X.set('g:drawdistance.effects', tostring(X.EFFECTS_FAR))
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
    for _, list in ipairs({ X.DOF, X.GRADE, X.GFX, X.FOG }) do
        for _, row in ipairs(list) do
            if row.key then STEPS[row.key] = row.step end
        end
    end

    -- every key a look of the player's own keeps: the rows' and their switches'
    local OWN_KEYS = { 'dof.enabled', 'grade.enabled', 'grade', 'dof_focus', 'dof_player', 'fog.enabled', 'fog_glow', 'fog_color',
        'fog_custom' }
    for key in pairs(STEPS) do OWN_KEYS[#OWN_KEYS + 1] = key end
    for _, row in ipairs(X.GFX) do OWN_KEYS[#OWN_KEYS + 1] = row.key .. '.enabled' end

    -- a built-in look: the grade on, its values set (and bloom's, for the one that has it)
    function X.apply_look(look)
        X.turn(X.GRADE_SWITCH, true)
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
        st.look = nil
    end

    return X
end
