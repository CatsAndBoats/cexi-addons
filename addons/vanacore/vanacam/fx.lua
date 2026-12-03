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
    -- Look page (depth of field, colour, effects) as it was when it was saved.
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

    -- every key a look of the player's own keeps: the rows' and their switches'
    local OWN_KEYS = { 'dof.enabled', 'grade.enabled', 'grade', 'dof_focus', 'dof_player' }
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
