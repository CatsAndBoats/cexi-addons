-- VanaCam's window: the header, its four tabs (Sequencer, Scene & Pose, Camera, Export / Import) and, under the middle two, their own
-- (V.SUBS): a page for each, and one for the settings, behind the header's gear. Each page draws from the top down and returns where it ended; the window is as tall as the
-- page was the frame before (vanacam.lua).
return function (C)
    local imgui = vana.imgui
    local camera = vana.camera
    local cfg, st, U, G = C.cfg, C.st, C.U, C.G
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32, mix = U.S, U.u32, U.mix
    local CP, clamp = G.CP, G.clamp
    local SQ, FX, TL, TR, LK, CB = C.SQ, C.FX, C.TL, C.TR, C.LK, C.CB
    local V = {}

    local ROW, LBL = 26, 96 -- a row's height, and the names' column
    local CLOUD_TIP = "How fast the clouds cross the sky: 0 holds them still. The game's own clouds can't be, so VanaCore's (True Sky) show in their place. Put back when the camera goes off."
    local FX_OFF = 'Needs DirectX 11 or 12: /vana, Graphics, Renderer.'

    V.TABS = {
        { 'sequencer', 'Sequencer', CP.route }, { 'scene', 'Scene & Pose', CP.cloud_sun },
        { 'camera', 'Camera', CP.video }, { 'exports', 'Export / Import', CP.file_export },
    }
    -- a tab's own tabs, the first one shown till another is picked (cfg.sub: tab -> the one picked); a third name is the
    -- short one, for a window too narrow for the full ones
    V.SUBS = {
        scene = { { 'weather', 'Weather and time', 'Weather' }, { 'character', 'Character' },
            { 'world', 'World' }, { 'npcs', 'NPCs' }, { 'colour', 'Looks and colour', 'Looks' }, { 'focus', 'Depth of field', 'Focus' }, { 'effects', 'Effects' } },
        camera = { { 'flight', 'Flight' }, { 'orbit', 'Orbit' }, { 'lock', 'Lock-on' }, { 'guides', 'Guides' }, { 'spots', 'Spots' }, { 'shutter', 'Shutter' } },
    }
    -- the pages of VanaCam 1.0 (and the Look tab, its own tabs among Scene & Pose's now) and where they went
    V.MOVED = { look = { 'scene', 'colour' }, path = { 'sequencer' }, pose = { 'scene', 'character' }, setup = { 'camera' } }

    -- the tab's own tab that is shown; nil for a tab without any
    function V.sub(id)
        local list = V.SUBS[id]
        if list == nil then return nil end
        for _, sub in ipairs(list) do
            if sub[1] == cfg.sub[id] then return sub[1] end
        end
        return list[1][1]
    end

    -- a part's heading; folded, its rows aren't drawn. Returns where its rows start, whether it's open, and its
    -- heading's middle (for a switch at its right, `right_w` wide)
    local function part(dl, id, x, y, w, label, right_w)
        local folded = cfg.fold[id] == true
        local ny, pressed = G.fold(dl, '##vc_part_' .. id, x, y + S(4), w, label, folded, right_w)
        if pressed then
            cfg.fold[id] = (not folded) and true or nil
            C.keep()
        end
        return ny, not folded, y + S(4) + S(G.SECTION_H) / 2 + S(1)
    end

    -- a small line of words
    local function caption(dl, x, y, w, text, color, cp)
        local tx = x + S(2)
        if cp then
            G.icon(dl, x + S(7), y + S(10), cp, color or P.faint, T.tiny)
            tx = x + S(20)
        end
        U.text_mid(dl, tx, y + S(10), U.fit(text, F.text, T.tiny, w - (tx - x)), color or P.faint, F.text, T.tiny)
        return y + S(20)
    end

    -- a name and its switch, in a cell `cw` wide (two to a row)
    local function cell(dl, key, x, cy, cw, cp, label, on, enabled, tip)
        G.label(dl, x, cy, cp, label, on and enabled ~= false, enabled, tip, cw - S(G.SWITCH_W) - S(8))
        return G.switch(dl, key, x + cw - S(G.SWITCH_W) - S(6), cy, nil, on, enabled)
    end

    -- a page's own switch, on the row at its top
    local function switch_row(dl, key, x, y, cp, label, on, enabled, tip)
        local cy = y + S(ROW) / 2
        G.label(dl, x, cy, cp, label, on, enabled, tip, S(LBL))
        local value, flipped = G.switch(dl, key, x + S(LBL), cy, nil, on, enabled, tip)
        return y + S(ROW), value, flipped
    end

    local function shift_down()
        local got, io = pcall(imgui.GetIO)
        return got and io ~= nil and io.KeyShift == true
    end

    ---------------------------------------------------------------------------
    -- The header: the name, what the camera is doing, and the shutter, the camera's power, hide, the settings and close
    ---------------------------------------------------------------------------

    V.HEADER = 44
    function V.header(dl, x, y, w, win_h, t, cs)
        local h = S(V.HEADER)
        G.backdrop(dl, x, y, w, win_h, h + S(16), t, S(14))
        local mid = y + S(23)
        G.icon(dl, x + S(22), mid, CP.video, mix(P.accent, P.cyan, 0.5 + 0.5 * math.sin(t * 1.3)), T.h2)
        local tw = U.gradient_text(dl, x + S(38), mid - S(10.5), 'VanaCam', P.text, mix(P.accent, P.text, 0.35), F.dispb, T.h1)
        local label, color = 'OFF', P.dim
        if TL.shooting() then
            label, color = 'SHOT', P.gold
        elseif st.playing or st.pending_play then
            label, color = 'PLAYING', P.ok
        elseif TL.orbiting() then
            label, color = 'ORBIT', P.cyan
        elseif cs.on then
            label, color = 'LIVE', P.ok
        end
        U.pill(dl, x + S(38) + tw + S(10), mid - S(9.5), label, mix(color, P.ink, 0.78), color, F.semi, T.tiny)
        local size, gap = math.floor(S(26) + 0.5), math.floor(S(5) + 0.5) -- (whole pixels, so they're spaced alike)
        local ix, iy = math.floor(x + w - S(12) + 0.5) - size, mid - size / 2
        if G.icon_button(dl, '##vc_close', ix, iy, size, CP.xmark, P.dim, cs.on and 'Exit the camera and close' or 'Close') then C.exit() end
        ix = ix - size - gap
        if G.icon_button(dl, '##vc_settings', ix, iy, size, CP.gear, st.settings_open and P.accent or P.dim, 'Settings', st.settings_open) then
            st.settings_open = not st.settings_open
        end
        if cs.on then
            ix = ix - size - gap
            if G.icon_button(dl, '##vc_hide', ix, iy, size, CP.minimize, P.dim, 'Hide this window: the camera stays on. Esc brings it back.') then C.hide() end
        end
        ix = ix - size - gap
        if G.icon_button(dl, '##vc_power', ix, iy, size, CP.power, cs.on and P.ok or P.dim,
            cs.on and 'Back to your character: the camera goes off and this window stays' or 'Turn the camera on: it leaves your character and flies (/photo)', cs.on) then
            C.power(not cs.on, cs.on)
        end
        ix = ix - size - gap
        if G.icon_button(dl, '##vc_shot', ix, iy, size, CP.camera, P.gold, 'Take a photo (/photo shot)', TL.shooting()) then TL.shoot() end
        return h
    end

    ---------------------------------------------------------------------------
    -- Camera: where it is, how it flies and the lens; Orbit; Lock-on; the guides; the zone's spots (and, at the end of this file, the
    -- shutter)
    ---------------------------------------------------------------------------

    local LAG_DEFAULT, SPEED_DEFAULT = 0.35, 10

    -- a roll for the readouts, in degrees; nothing while it's level
    local function roll_text(roll, text)
        local deg = math.floor(math.deg(roll or 0) + 0.5)
        return deg ~= 0 and string.format(text, deg) or ''
    end

    -- where the camera is, or that it's off
    local function pose_line(dl, x, y, w, cs)
        local px, py, pz, yaw, tilt, roll = camera.pose()
        if px ~= nil then
            return caption(dl, x, y, w, string.format('X %.1f   Y %.1f   Z %.1f   YAW %.0f\194\176   TILT %.0f\194\176', px, py, pz, math.deg(yaw), math.deg(tilt))
                .. roll_text(roll, '   ROLL %d\194\176'))
        end
        return caption(dl, x, y, w, cs.on and 'Taking the view...' or 'The camera is off: the power button or /photo turns it on.')
    end

    local function page_flight(dl, x, y, w, ctx)
        local cs = ctx.cs
        local cx, cw = x + S(LBL), w - S(LBL)
        y = pose_line(dl, x, y, w, cs)
        local cy
        cy = y + S(ROW) / 2
        local speed = cs.speed or SPEED_DEFAULT
        G.label(dl, x, cy, CP.gauge, 'Speed', true, true, 'How fast it flies, in yalms a second. The wheel sets it too; Shift is four times as fast.', S(LBL))
        local lo, hi = math.log(0.5), math.log(200)
        local v, changed, _, reset = G.slider(dl, '##vc_speed', cx, cy, cw, math.log(clamp(speed, 0.5, 200)), lo, hi,
            { text = string.format(speed < 10 and '%.1f' or '%.0f', speed), reset = math.abs(speed - SPEED_DEFAULT) > 0.05 })
        if reset then camera.speed(SPEED_DEFAULT) elseif changed then camera.speed(math.exp(v)) end
        y = y + S(ROW)

        -- Floaty, and how long its glide takes (the slider's value while it's held, saved when it's let go)
        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.wind, 'Floaty', cs.float, true, 'It glides to a stop and turns with some lag, as though on a spring.', S(LBL))
        local float, flipped = G.switch(dl, '##vc_float', cx, cy, nil, cs.float == true)
        if flipped then camera.float(float) end
        local lx = cx + S(G.SWITCH_W) + S(12)
        local lag = st.lag_value or cs.lag or LAG_DEFAULT
        local released
        v, changed, released, reset = G.slider(dl, '##vc_lag', lx, cy, x + w - lx, clamp(lag, 0.05, 2), 0.05, 2,
            { text = string.format('%.2f s', lag), enabled = cs.float == true, reset = math.abs(lag - LAG_DEFAULT) > 0.004 })
        if reset then
            st.lag_value = nil
            camera.preview('freecam.lag', LAG_DEFAULT)
            vana.config.set('camera', 'freecam.lag', string.format('%.2f', LAG_DEFAULT))
        else
            if changed then
                st.lag_value = v
                camera.preview('freecam.lag', v)
            end
            if released and st.lag_value ~= nil then
                vana.config.set('camera', 'freecam.lag', string.format('%.2f', st.lag_value))
                st.lag_value = nil
            end
        end
        y = y + S(ROW)

        -- the lens: [camera] fov, which VanaCore keeps only with True Zoom
        cy = y + S(ROW) / 2
        local true_zoom = SQ.true_zoom()
        local fov = st.fov_value or SQ.fov()
        G.label(dl, x, cy, CP.eye, 'Field of view', true_zoom, true, true_zoom and 'How wide the view is, in degrees: higher shows more.'
            or 'How wide the view is, in degrees. Moving it turns on Use true zoom (/vana, Options, Camera) while the camera is on.', S(LBL))
        v, changed, released, reset = G.slider(dl, '##vc_fov', cx, cy, cw, clamp(fov, 10, 120), 10, 120,
            { text = string.format('%.1f\194\176', fov), alpha = true_zoom and 1 or 0.6, reset = math.abs(fov - SQ.FOV_DEFAULT) > 0.01 })
        if reset or changed then SQ.use_true_zoom() end
        if reset then
            st.fov_value = nil
            camera.preview('fov', SQ.FOV_DEFAULT)
            vana.config.set('camera', 'fov', string.format('%.1f', SQ.FOV_DEFAULT))
        else
            if changed then
                st.fov_value = math.floor(v * 2 + 0.5) / 2
                camera.preview('fov', st.fov_value)
            end
            if released and st.fov_value ~= nil then
                vana.config.set('camera', 'fov', string.format('%.1f', st.fov_value))
                st.fov_value = nil
            end
        end
        y = y + S(ROW)
        return y
    end

    local function page_orbit(dl, x, y, w, ctx)
        local cs = ctx.cs
        local cx, cw = x + S(LBL), w - S(LBL)
        local cy
        local o = cfg.orbit
        local going = TL.orbiting()
        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.orbit, 'Around', going, true, 'The camera circles your character or your target, looking at it.', S(LBL))
        local pick = G.chips(dl, '##vc_orbit_a', cx, cy, cw - S(72), { { 'me', 'Me' }, { 'target', 'Target' } }, o.around)
        if pick then
            o.around = pick
            C.keep()
        end
        local bw = S(66)
        if going then
            if G.button(dl, '##vc_orbit_go', x + w - bw, cy, 'Stop', CP.stop, 'ghost', P.danger, true, nil, bw) then TL.orbit_stop() end
        elseif G.button(dl, '##vc_orbit_go', x + w - bw, cy, 'Start', CP.play, 'solid', P.accent, cs.have == true,
            'Starts from where the camera is (/photo orbit).', bw) then
            TL.orbit_start()
        end
        y = y + S(ROW)
        for _, r in ipairs({
            { 'radius', 'Radius', CP.arrows_h, 1, 40, nil, '%.1f', 'How far from it the camera circles, in yalms.' },
            { 'height', 'Height', CP.layers, -5, 20, nil, '%+.1f', 'How far above its middle the camera is.' },
            { 'speed', 'Turn', CP.loop, -90, 90, 1, '%+.0f\194\176/s', 'Degrees a second; below 0 goes the other way round.' },
        }) do
            cy = y + S(ROW) / 2
            G.label(dl, x, cy, r[3], r[2], going, true, r[8], S(LBL))
            local value = tonumber(o[r[1]]) or 0
            local v, moved, let_go
            v, moved, let_go = G.slider(dl, '##vc_orbit_' .. r[1], cx, cy, cw, clamp(value, r[4], r[5]), r[4], r[5],
                { step = r[6], text = string.format(r[7], value), marks = r[1] == 'speed' and { 0 } or nil })
            if moved then o[r[1]] = v end
            if let_go then C.keep() end
            y = y + S(ROW)
        end
        return y
    end

    -- the point the picked sequence looks at while it plays (lockon.lua)
    local function page_lock(dl, x, y, w)
        local cx, cw = x + S(LBL), w - S(LBL)
        local l = LK.get()
        local on = l ~= nil and l.on
        local cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.crosshairs, 'Lock-on', on, true,
            'The camera looks at the marker while the sequence plays. The keys still move it. Saved with the sequence.\nTo move the marker as it plays, record keys on the Sequencer\'s Lock-on row.', S(LBL))
        local value, flipped = G.switch(dl, '##vc_lock', cx, cy, nil, on)
        if flipped then LK.set(value) end
        local bw = S(66)
        if G.button(dl, '##vc_lock_place', x + w - bw, cy, 'Place', CP.pin, 'solid', P.accent, true,
            'Puts the marker where your character stands.', bw) then
            LK.place()
        end
        y = y + S(ROW)
        l = LK.get()
        on = l ~= nil and l.on
        for _, r in ipairs({
            { 'dx', 'X', CP.arrows_h, -LK.REACH, LK.REACH, 0, 'Yalms from where it was placed.' },
            { 'dy', 'Y', CP.arrows_h, -LK.REACH, LK.REACH, 0, 'Yalms from where it was placed.' },
            { 'up', 'Height', CP.layers, LK.LOW, LK.HIGH, LK.UP, 'Yalms above the ground it was placed on.' },
        }) do
            cy = y + S(ROW) / 2
            G.label(dl, x, cy, r[3], r[2], on, on, r[7], S(LBL))
            local at = l ~= nil and l[r[1]] or r[6]
            local v, moved, let_go, reset = G.slider(dl, '##vc_lock_' .. r[1], cx, cy, cw, clamp(at, r[4], r[5]), r[4], r[5],
                { text = string.format('%.1f', at), enabled = on, marks = { r[6] }, reset = math.abs(at - r[6]) > 0.01 })
            if reset then l[r[1]] = r[6] elseif moved then l[r[1]] = v end
            if reset or let_go then SQ.save() end
            y = y + S(ROW)
        end
        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.half, 'Occlude', on and cfg.lock_occlude, on,
            'Floors and walls hide the marker, so you can see when it is inside one. Off, it shows through them.', S(LBL))
        value, flipped = G.switch(dl, '##vc_lock_occlude', cx, cy, nil, cfg.lock_occlude == true, on)
        if flipped then
            cfg.lock_occlude = value
            C.keep()
        end
        return y + S(ROW)
    end

    local function page_guides(dl, x, y, w)
        local cx, cw = x + S(LBL), w - S(LBL)
        local cy
        local g = cfg.guides
        for _, r in ipairs({
            { 'grid', 'Grid', CP.grid, TL.GRIDS, 'Lines over the view to frame by. They aren\'t in a clean shot.' },
            { 'frame', 'Frame', CP.crop, TL.FRAMES, 'The picture\'s shape: what is outside it is dimmed, to frame for a crop.' },
        }) do
            cy = y + S(ROW) / 2
            G.label(dl, x, cy, r[3], r[2], g[r[1]] ~= 'off', true, r[5], S(LBL))
            local pick, ey = G.chips(dl, '##vc_guide_' .. r[1], cx, cy, cw, r[4], g[r[1]])
            if pick then
                g[r[1]] = pick
                C.keep()
            end
            y = math.max(y + S(ROW), ey)
        end
        cy = y + S(ROW) / 2
        local lit = g.grid ~= 'off' or g.frame ~= 'off'
        G.label(dl, x, cy, CP.half, 'Strength', lit, true, 'How strongly the guides are drawn.', S(LBL))
        local strength = tonumber(g.alpha) or 60
        local v, moved, let_go = G.slider(dl, '##vc_guide_alpha', cx, cy, cw, clamp(strength, 10, 100), 10, 100,
            { step = 5, text = string.format('%.0f%%', strength), alpha = lit and 1 or 0.6 })
        if moved then g.alpha = v end
        if let_go then C.keep() end
        y = y + S(ROW)
        return y
    end

    local function page_spots(dl, x, y, w, ctx)
        local cs = ctx.cs
        local cy
        y = pose_line(dl, x, y, w, cs)
        local list = TL.spots()
        cy = y + S(ROW) / 2
        local bw = G.button_w('Save spot', CP.bookmark)
        imgui.SetCursorScreenPos({ x, cy - S(11) })
        G.field('##vc_spot_name', 'A name for where the camera is', st.spot_buf, w - bw - S(8), T.small, 32)
        if G.button(dl, '##vc_spot_save', x + w - bw, cy, 'Save spot', CP.bookmark, 'ghost', P.accent, cs.have == true,
            'Keeps where the camera is, for this zone (/photo spot).', bw) then
            if TL.spot_save(st.spot_buf[1]) then st.spot_buf[1] = '' end
        end
        y = y + S(ROW) + S(2)
        local gone
        for i, spot in ipairs(list) do
            local rh = S(22)
            imgui.SetCursorScreenPos({ x, y })
            local pressed, _, hv = U.hit('##vc_spot' .. i, w - S(30), rh, S(6))
            if hv > 0 then dl:AddRectFilled({ x, y }, { x + w - S(30), y + rh }, u32(P.accent, 0.12 * hv), S(6)) end
            G.icon(dl, x + S(9), y + rh / 2, CP.pin, mix(P.accent2, P.cyan, hv), T.tiny)
            U.text_mid(dl, x + S(22), y + rh / 2, U.fit(tostring(spot.name or ('Spot ' .. i)), F.text, T.small, w - S(60)), mix(P.dim, P.text, 0.5 + 0.5 * hv), F.text, T.small)
            if pressed then TL.spot_go(i) end
            if G.tool(dl, '##vc_spot_del' .. i, x + w - S(G.TOOL_W), y + rh / 2, CP.trash, false, true, 'Delete this spot') then gone = i end
            y = y + S(24)
        end
        if #list == 0 then y = caption(dl, x, y, w, 'No spots in this zone yet.') end
        if gone then TL.spot_delete(gone) end
        return y
    end

    ---------------------------------------------------------------------------
    -- Scene: the weather and the hour, on this screen alone; the sun the shadows are cast by; and what the world shows (its
    -- Character page is further down)
    ---------------------------------------------------------------------------

    local DAY_MARKS = { 360, 720, 1080 }
    local SNOW_TIP = 'On, snow falls outdoors whatever the weather, and settles with Direct3D 12; off, none does. Put back when the camera goes off.'
    local RAIN_TIP = 'On, it rains whatever the weather; off, no rain falls. Put back when the camera goes off.'
    local SUN_TIP = 'The sun the shadows are cast by, placed by hand: they fall where you put it, whatever the hour. '
        .. "Turns Shadows on (Scene & Pose, Effects). Put back when the camera goes off."
    local HOURS = { { 360, 'Dawn' }, { 720, 'Noon' }, { 1080, 'Dusk' }, { 0, 'Midnight' } }

    -- the sun the shadows are cast by, placed by hand, on one row: its switch, its direction and its height. In a narrow
    -- window icons stand for their names, and the switch is nearer, for longer sliders.
    local function sun_row(dl, x, y, w)
        local cy, fx_on, placed = y + S(ROW) / 2, FX.running(), FX.sun_placed()
        local tip = fx_on and SUN_TIP or FX_OFF
        local named = w >= S(490)
        local sx = x + S(named and LBL or 46)
        G.label(dl, x, cy, CP.sun, 'Sun', placed, fx_on, tip, sx - x)
        local place, flipped = G.switch(dl, '##vc_sun_free', sx, cy, nil, placed, fx_on, tip)
        if flipped then FX.place_sun(place) end
        local az, el = FX.sun_angles()
        local at, gap = sx + S(G.SWITCH_W) + S(12), S(10)
        local names = named and { S(56), S(42) } or { S(20), S(20) }
        local sw = (x + w - at - gap - names[1] - names[2]) / 2
        for i, r in ipairs({
            { 'sun_free_az', 'Direction', CP.compass, az, 0, 360, 1, 'Direction: its bearing round the horizon, in degrees.' },
            { 'sun_free_el', 'Height', CP.caret_up, el, FX.SUN_EL_MIN, FX.SUN_EL_MAX, 0.5,
              'Height: how high over the horizon, in degrees. 90 is straight down, below 0 under it.' },
        }) do
            local lw = names[i]
            -- (a label's name is 20 in from its icon: with none, it starts where the icon would)
            G.label(dl, named and at - S(20) or at, cy, not named and r[3] or nil, named and r[2] or '', placed, fx_on, nil)
            if G.over(at, cy - S(12), lw, S(24)) then G.tip(fx_on and r[8] or FX_OFF) end
            local saved = FX.saved(r[1])
            local mine = saved ~= nil and tonumber(saved) or nil
            local v, slid, _, reset = G.slider(dl, '##vc_' .. r[1], at + lw, cy, sw, clamp(r[4], r[5], r[6]), r[5], r[6],
                { step = r[7], text = string.format('%.0f\194\176', r[4]), enabled = fx_on, alpha = placed and 1 or 0.6,
                  reset = mine ~= nil and math.abs(mine - r[4]) > r[7] / 2, reset_tip = 'Yours again' })
            if reset then
                FX.reset(r[1])
            elseif slid then
                -- (moved, the sun is placed: the shadows follow it)
                if i == 1 then FX.set_sun(v, el) else FX.set_sun(az, v) end
            end
            at = at + lw + sw + gap
        end
        return y + S(ROW)
    end

    -- the presets for the picker, under their zones' names: this zone's first; made again when one is saved or deleted, or the
    -- zone changes
    local function preset_options()
        local here = SQ.zone()
        if st.preset_options == nil or st.preset_zone ~= here then
            local zones, by = {}, {}
            for i, p in ipairs(TL.presets()) do
                local key = p.zone or -1
                if by[key] == nil then
                    by[key] = { name = SQ.zone_name(p.zone), here = p.zone == here }
                    zones[#zones + 1] = by[key]
                end
                table.insert(by[key], { i, tostring(p.name) })
            end
            table.sort(zones, function (a, b)
                if a.here ~= b.here then return a.here end
                return a.name < b.name
            end)
            local options = { { -1, 'None' } }
            for _, zone in ipairs(zones) do
                options[#options + 1] = { header = zone.name }
                for _, option in ipairs(zone) do options[#options + 1] = option end
            end
            st.preset_options, st.preset_zone = options, here
        end
        return st.preset_options
    end

    local function page_weather(dl, x, y, w, ctx)
        local cx, cw = x + S(LBL), w - S(LBL)
        local W, D = C.W, C.T

        -- Weather: Zone's own, then under their elements the weathers this zone's files have a look for (every one when
        -- that can't be told), and the one shown if it isn't among them (typed); made again when the zone or that changes
        local cy = y + S(ROW) / 2
        local held = W ~= nil and W.held() or nil
        local enabled = W ~= nil and W.ready() == true
        G.label(dl, x, cy, CP.cloud_sun, 'Weather', held ~= nil, enabled,
            "Any weather on your screen only: nothing goes to the server. It fades in over a couple of seconds, wins over /vana's weather settings, and ends with the camera.", S(LBL))
        if W ~= nil then
            local zone = W.zone_id()
            local key = tostring(zone) .. ':' .. tostring(held)
            if st.weather_for ~= key then
                local set = W.in_zone(zone)
                local options = { { -1, "Zone's own" } }
                for _, group in ipairs(W.GROUPS) do
                    local header = false
                    for i = 2, #group do
                        local id = group[i][1]
                        if set == nil or set[id] or id == held then
                            if not header then
                                options[#options + 1] = { header = group[1] }
                                header = true
                            end
                            options[#options + 1] = { id, group[i][2] }
                        end
                    end
                end
                st.weather_options, st.weather_for = options, key
            end
        end
        local sel_w = math.min(S(160), cw)
        local picked, moved = G.dropdown(dl, '##vc_weather', cx, cy, sel_w, st.weather_options or { { -1, "Zone's own" } }, held or -1, enabled)
        if moved then C.set_weather(picked, true) end
        if W ~= nil then
            -- beside it: Changing: 3, 2, 1 while the game fades into it, else what the zone itself has
            local wait = (st.weather_changing or 0) - ctx.now
            local tag, color
            if wait > 0 then
                tag, color = 'Changing: ' .. math.ceil(wait), P.warn
            elseif held ~= nil then
                local zone_has = W.zone()
                tag, color = zone_has ~= nil and ('Zone: ' .. W.name(zone_has)) or nil, P.faint
            else
                local has = W.now()
                tag, color = has ~= nil and W.name(has) or nil, P.faint
            end
            if tag ~= nil then
                U.text_mid(dl, cx + sel_w + S(10), cy, U.fit(tag, F.text, T.tiny, cw - sel_w - S(10)), color, F.text, T.tiny)
            end
        end
        y = y + S(ROW)

        -- Cloud speed: VanaCore's clouds (True Sky), from still to ten times as fast; no row where they can't be drawn (DirectX 12)
        if FX.clouds_can() then
            cy = y + S(ROW) / 2
            local speed, cloud_moved = FX.cloud_speed(), FX.cloud_moved()
            G.label(dl, x, cy, CP.cloud, 'Cloud speed', cloud_moved, true, CLOUD_TIP, S(LBL))
            local cv, cslid, _, creset = G.slider(dl, '##vc_clouds', cx, cy, cw, speed, 0, FX.CLOUD_MAX,
                { step = FX.CLOUD_STEP, text = speed < 0.01 and 'Still' or string.format('%.4g\195\151', speed), marks = { 1 },
                  alpha = FX.clouds_on() and 1 or 0.6, reset = cloud_moved, reset_tip = 'Yours again' })
            if creset then FX.reset_cloud_speed() elseif cslid then FX.set_cloud_speed(cv) end
            y = y + S(ROW)
        end

        -- Time: the knob is at the hour the game draws: the zone's own till it's dragged, which holds the day there
        cy = y + S(ROW) / 2
        local hour = D ~= nil and D.held() or nil
        local can = D ~= nil and D.ready() == true
        G.label(dl, x, cy, CP.clock, 'Time', hour ~= nil, can,
            "Any hour of the Vana'diel day, held on your screen only: the sky, the sun and moon and the light follow. It ends with the camera.", S(LBL))
        local shown = hour or (D ~= nil and D.now()) or 720
        local value, changed, released, reset = G.slider(dl, '##vc_time', cx, cy, cw, clamp(shown, 0, 1430), 0, 1430,
            { step = 10, text = D ~= nil and D.name(shown) or '--:--', enabled = can, reset = hour ~= nil, marks = DAY_MARKS,
              reset_tip = "The zone's own hour again" })
        if reset then
            C.set_daytime(nil, true)
        elseif changed then
            -- (held at once, every step of the drag; said only if it can't be)
            local ok, why = D.set(value)
            if ok then TL.lapse_from(value) else st.daytime_why = why end
        end
        if released and st.daytime_why ~= nil then
            C.say("The time can't be held: " .. tostring(st.daytime_why) .. '.')
            st.daytime_why = nil
        end
        y = y + S(ROW)

        cy = y + S(ROW) / 2
        local pick = G.chips(dl, '##vc_hours', cx, cy, cw, HOURS, hour, nil, can)
        if pick ~= nil then
            if C.set_daytime(pick, true) then TL.lapse_from(pick) end
        end
        y = y + S(ROW)

        -- Timelapse: the day run through, so many Vana'diel minutes a second
        cy = y + S(ROW) / 2
        local lapsing = TL.lapsing()
        G.label(dl, x, cy, CP.stopwatch, 'Timelapse', lapsing, can, "Runs the day through from the hour shown, on your screen only.", S(LBL))
        local lapse, flipped = G.switch(dl, '##vc_lapse', cx, cy, nil, lapsing, can)
        if flipped then TL.lapse(lapse) end
        local lx = cx + S(G.SWITCH_W) + S(12)
        local rate = tonumber(cfg.lapse_rate) or 30
        local v, slid, let_go = G.slider(dl, '##vc_lapse_rate', lx, cy, x + w - lx, clamp(rate, 5, 240), 5, 240,
            { step = 5, text = string.format('%.0f/s', rate), enabled = can, alpha = lapsing and 1 or 0.6 })
        if slid then cfg.lapse_rate = v end
        if let_go then C.keep() end
        y = y + S(ROW)

        -- Falling snow and Rain, side by side. Falling snow: on while snow is made to fall in the weather shown, whatever it is
        cy = y + S(ROW) / 2
        local now_weather = held or (W ~= nil and W.now()) or nil
        local snowing = FX.snowing(now_weather, held ~= nil)
        G.label(dl, x, cy, CP.snowflake, 'Falling snow', snowing, true, SNOW_TIP, S(LBL))
        local snow, snow_moved = G.switch(dl, '##vc_snow', cx, cy, nil, snowing, true, SNOW_TIP)
        if snow_moved then FX.force_snow(snow, now_weather, held ~= nil) end
        -- Rain: on while it rains, the weather's own or made to; off, none falls in a rainy weather either
        local rx = x + w / 2
        local rainy = W ~= nil and held == nil and W.in_zone(W.zone_id()) or nil -- (a held Rain rains in any zone)
        local raining = FX.raining(now_weather, rainy)
        G.label(dl, rx, cy, CP.droplet, 'Rain', raining, true, RAIN_TIP, S(LBL))
        local rain, turned = G.switch(dl, '##vc_rain', rx + S(LBL), cy, nil, raining, true, RAIN_TIP)
        if turned then FX.set_rain(rain, now_weather, rainy) end
        y = y + S(ROW)

        y = sun_row(dl, x, y, w)

        -- Presets: what's on the screen now kept under a name, and the ones kept, this zone's first
        cy = y + S(ROW) / 2
        local bw = G.button_w('Save Current Weather & Time', CP.bookmark)
        imgui.SetCursorScreenPos({ x, cy - S(12) })
        G.field('##vc_preset_name', 'Name', st.preset_buf, w - bw - S(8), T.small, 32)
        if G.button(dl, '##vc_preset_save', x + w - bw, cy, 'Save Current Weather & Time', CP.bookmark, 'ghost', P.accent, enabled,
            "Keeps the weather and time on your screen now, the zone's own too, as a preset (/photo weather save).", bw) then
            if TL.preset_save(st.preset_buf[1]) then st.preset_buf[1] = '' end
        end
        y = y + S(ROW)
        if #TL.presets() > 0 then
            cy = y + S(ROW) / 2
            local on = TL.preset_shown()
            G.label(dl, x, cy, CP.bookmark, 'Presets', on ~= nil, enabled, 'Your saved weathers and times, for any zone. They end with the camera.', S(LBL))
            local which, chosen = G.dropdown(dl, '##vc_presets', cx, cy, cw - S(G.TOOL_W) - S(6), preset_options(), on or -1, enabled)
            if chosen and which > 0 then
                TL.preset_show(which)
            elseif chosen and on ~= nil then
                TL.preset_off()
            end
            if G.tool(dl, '##vc_preset_del', x + w - S(G.TOOL_W), cy, CP.trash, false, on ~= nil, 'Delete this preset') then TL.preset_delete(on) end
            y = y + S(ROW)
        end

        return y
    end

    local CELL_W = 240 -- a switch's cell at its widest: in a wide window it stays near its name

    local function page_world(dl, x, y, w)
        local cy
        local half = math.min(w / 2, S(CELL_W))
        cy = y + S(ROW) / 2
        local on, turned = cell(dl, '##vc_names', x, cy, half, CP.tag, 'Nameplates', FX.nameplates_shown(), true,
            'The names over heads, all of them. Put back as they were when the camera goes off.')
        if turned then FX.show_nameplates(on) end
        on, turned = cell(dl, '##vc_scenery', x + half, cy, half, CP.tree, 'Far scenery', FX.scenery_on(), true,
            'Detailed scenery farther out, and the whole zone drawn in view. Put back when the camera goes off.')
        if turned then FX.set_scenery(on) end
        y = y + S(ROW)
        cy = y + S(ROW) / 2
        on, turned = cell(dl, '##vc_grass', x, cy, half, CP.seedling, 'Grass follows', FX.grass_follows(), true,
            'Mass Grass grows round the camera instead of your character.')
        if turned then FX.set_grass(on) end
        on, turned = cell(dl, '##vc_effects_far', x + half, cy, half, CP.water, 'Far effects', FX.effects_far(), true,
            "The zone's fountains, lamps' flames, smoke and crystals' glow play from " .. FX.EFFECTS_FAR .. ' times as far off. Put back when the camera goes off.')
        if turned then FX.set_effects_far(on) end
        y = y + S(ROW)
        cy = y + S(ROW) / 2
        on, turned = cell(dl, '##vc_hideui', x, cy, half, CP.eye_off, 'Hide UI on play', cfg.hide_ui == true, true,
            'A path hides the interface while it plays, as F11 does, and shows it again after.')
        if turned then
            cfg.hide_ui = on
            C.keep()
        end
        y = y + S(ROW)
        return y
    end

    -- NPCs: the recorded ones shown or not, recording them, how many are drawn at once, and how it's done (npcs.lua)
    local NPC_STEPS = { 'Press Record NPCs. The camera turns off, so you can run.',
        'Run through the parts of the zone you want to film, past the NPCs there.',
        'Press Stop recording. The camera goes back to where it was, with the NPCs in place.' }

    local function words(dl, x, y, w, text, color)
        for _, line in ipairs(U.wrap(text, F.text, T.small, w)) do
            U.text_mid(dl, x, y + S(10), line, color, F.text, T.small)
            y = y + S(18)
        end
        return y
    end

    local function page_npcs(dl, x, y, w)
        local NP = C.NP
        local half = math.min(w / 2, S(CELL_W))
        local cy = y + S(ROW) / 2
        local on, turned = cell(dl, '##vc_npcs_show', x, cy, half, CP.person, 'Recorded NPCs', cfg.npcs_show ~= false, true,
            "Shows this zone's recorded NPCs while the camera is on, on your screen only.")
        if turned then
            cfg.npcs_show = on
            C.keep()
        end
        local storing, count = NP.storing(), NP.count()
        local bw = math.max(G.button_w('Record NPCs', CP.walking), G.button_w('Stop recording', CP.stop))
        local bx = x + half + S(6)
        if storing then
            if G.button(dl, '##vc_npcs_store', bx, cy, 'Stop recording', CP.stop, 'ghost', P.danger, true,
                st.npc_return ~= nil and 'Stops recording, and the camera comes back where it was (/photo does too).' or nil, bw) then
                C.npcs_store(false)
            end
        elseif G.button(dl, '##vc_npcs_store', bx, cy, 'Record NPCs', CP.walking, 'ghost', P.accent, true,
            'Keeps the NPCs you run past, for this zone (/photo npcs record).', bw) then
            C.npcs_store(true)
        end
        if G.tool(dl, '##vc_npcs_clear', bx + bw + S(6), cy, CP.trash, false, count > 0, "Forget this zone's recorded NPCs") then NP.clear() end
        y = y + S(ROW)

        cy = y + S(ROW) / 2
        local can, most = camera.models ~= nil, NP.most()
        G.label(dl, x, cy, CP.users, 'Drawn at once', can, can,
            can and 'The most characters and NPCs drawn at once while the camera is on, nearest first. The game stops at 50. More costs FPS.'
                or 'Needs a newer VanaCore.', S(LBL))
        local value, changed, released, reset = G.slider(dl, '##vc_npcs_most', x + S(LBL), cy, w - S(LBL), most, NP.MOST[1], NP.MOST[2],
            { step = 10, text = string.format('%d', most), enabled = can, reset = most ~= NP.MOST[2] })
        if reset then value = NP.MOST[2] end
        if reset or changed then cfg.npcs_most = value end
        if reset or released then C.keep() end
        y = y + S(ROW)

        local text
        if storing then
            text = 'Recording: ' .. count .. ' NPC' .. (count == 1 and '' or 's') .. ' so far.'
        elseif count > 0 then
            text = count .. ' NPC' .. (count == 1 and '' or 's') .. ' recorded in this zone' ..
                (camera.state().on and NP.shown() > 0 and (', ' .. NP.shown() .. ' shown.') or '.')
        else
            text = 'No NPCs recorded in this zone.'
        end
        local shade = storing and P.gold or mix(P.dim, P.text, 0.6)
        G.icon(dl, x + S(7), y + S(10), CP.info, shade, T.small)
        y = words(dl, x + S(20), y, w - S(20), text, shade)

        local open
        y, open = part(dl, 'npcs_how', x, y, w, 'How it works')
        if open then
            local tint = mix(P.dim, P.text, 0.45)
            y = words(dl, x + S(2), y, w - S(2), 'The game only loads the NPCs near your character, so streets far from it are empty.', tint) + S(4)
            for i, step in ipairs(NPC_STEPS) do
                U.text_mid(dl, x + S(4), y + S(10), tostring(i), P.accent, F.semi, T.small)
                y = words(dl, x + S(20), y, w - S(20), step, tint) + S(2)
            end
            y = words(dl, x + S(2), y + S(2), w - S(2), "A zone stays recorded. If NPCs are missing somewhere, record again and run there.", tint) + S(2)
        end
        return y
    end

    ---------------------------------------------------------------------------
    -- Look: looks (sets of these values under a name), depth of field, colour and the effects, for the camera only
    ---------------------------------------------------------------------------

    local FOCUS = { { 1, 'Player', 'Your character stays sharp, wherever it is in the view.' },
        { 2, 'Centre', 'Whatever is nearest at the middle of the view stays sharp.' },
        { 3, 'Free', 'A distance of your own from the camera.' } }

    local function fx_row(dl, x, cy, w, row, sw, enabled, on)
        local cx, cw = x + S(LBL), w - S(LBL)
        if row.focus == 'mode' then
            G.label(dl, x, cy, row.icon, row.label, enabled and on, enabled, enabled and 'What stays sharp.' or FX_OFF, S(LBL))
            local pick = G.chips(dl, '##vc_focus', cx, cy, cw, FOCUS, FX.focus_mode(), nil, enabled)
            if pick ~= nil then
                FX.set_focus_mode(pick)
                if not on then FX.turn(sw, true) end
            end
            return
        end
        if row.focus == 'distance' then
            -- every step the same share nearer or farther, so a close-up can be set as finely as a landscape
            local free = FX.focus_mode() == 3
            G.label(dl, x, cy, row.icon, row.label, enabled and on and free, enabled,
                enabled and 'How far from the camera stays sharp. Free focus only.' or FX_OFF, S(LBL))
            local span = math.log(FX.FOCUS_FAR / FX.FOCUS_NEAR)
            local at = free and clamp(FX.number('dof_focus', 10), FX.FOCUS_NEAR, FX.FOCUS_FAR) or nil
            local v, changed = G.slider(dl, '##vc_fx_dof_focus', cx, cy, cw, at ~= nil and math.log(at / FX.FOCUS_NEAR) / span or 0, 0, 1,
                { text = at ~= nil and string.format(at < 10 and '%.1f' or '%.0f', at) or 'Auto', enabled = enabled and free,
                  alpha = (on and free) and 1 or 0.6, reset = false })
            if changed then
                FX.set('dof_focus', FX.text(FX.FOCUS_NEAR * math.exp(v * span), 0.01))
                if not on then FX.turn(sw, true) end
            end
            return
        end
        G.label(dl, x, cy, row.icon, row.label, enabled and on, enabled, enabled and row.tip or FX_OFF, S(LBL))
        local value = FX.number(row.key, row.default)
        local saved = FX.saved(row.key)
        local mine = saved ~= nil and (tonumber(saved) or row.default) or nil
        local v, changed, _, reset = G.slider(dl, '##vc_fx_' .. row.key, cx, cy, cw, clamp(value, row.min, row.max), row.min, row.max,
            { step = row.step, text = string.format(row.fmt, value), enabled = enabled, alpha = on and 1 or 0.6,
              reset = mine ~= nil and math.abs(mine - value) > row.step / 4, reset_tip = 'Yours again' })
        if reset then
            FX.unmoved(row)
            st.look = nil
        elseif changed then
            FX.moved(row, v)
            st.look = nil
            if not on then FX.turn(sw, true) end
        end
    end

    -- an effect's row: its name, its switch, then its strength; a strength moved while it's off turns it on
    local function gfx_row(dl, x, cy, w, row, enabled, d3d12)
        local usable = enabled and (not row.dx12 or d3d12)
        local on = FX.switched(row)
        G.label(dl, x, cy, row.icon, row.label, usable and on, usable, usable and row.tip or (enabled and 'Needs the Direct3D 12 renderer.' or FX_OFF), S(LBL))
        local sx = x + S(LBL)
        local turned, switched = G.switch(dl, '##vc_gsw_' .. row.key, sx, cy, nil, on, usable)
        if switched then FX.turn(row, turned) end
        local value = FX.number(row.key, row.default)
        local saved = FX.saved(row.key)
        local mine = saved ~= nil and (tonumber(saved) or row.default) or nil
        local lx = sx + S(G.SWITCH_W) + S(12)
        local v, changed, _, reset = G.slider(dl, '##vc_fx_' .. row.key, lx, cy, x + w - lx, clamp(value, row.min, row.max), row.min, row.max,
            { step = row.step, text = string.format(row.fmt or '%.2f', value * (row.times or 1)), enabled = usable, alpha = on and 1 or 0.6,
              reset = mine ~= nil and math.abs(mine - value) > row.step / 4, reset_tip = 'Yours again' })
        if reset then
            FX.unmoved(row)
        elseif changed then
            FX.moved(row, v)
            -- (a strength dragged to 0 is off: turning it on there would put it at the strength it's turned on at)
            if not on and v > 0 then FX.turn(row, true) end
        end
    end

    -- a group of the picture's settings (depth of field, the colour grade): its switch, then its rows
    local function fx_group(dl, x, y, w, cp, label, rows, sw, tip, enabled)
        local on = FX.switched(sw)
        local turned, flipped
        y, turned, flipped = switch_row(dl, '##vc_sw_' .. sw.key, x, y, cp, label, on, enabled, enabled and tip or FX_OFF)
        if flipped then FX.turn(sw, turned) end
        for _, row in ipairs(rows) do
            fx_row(dl, x, y + S(ROW) / 2, w, row, sw, enabled, on)
            y = y + S(ROW)
        end
        return y
    end

    local function page_colour(dl, x, y, w)
        local enabled = FX.running()
        if not enabled then y = caption(dl, x, y, w, FX_OFF, P.warn, CP.warn) end

        -- the looks: Yours (the colour as /vana has it), the ones that come with VanaCam, your own, and Save
        local items = { { '', 'Yours', 'The colour as you have it in /vana.' } }
        for _, look in ipairs(FX.LOOKS) do items[#items + 1] = { look.id, look.name } end
        local own = type(cfg.looks) == 'table' and cfg.looks or {}
        local value = st.look or ''
        for i, look in ipairs(own) do
            items[#items + 1] = { 'own:' .. i, tostring(look.name), 'One of yours. Shift and click deletes it.' }
            if st.look == look.name then value = 'own:' .. i end
        end
        items[#items + 1] = { '+', '+ Save', 'Keeps the whole Look tab as it is now (colour, depth of field and effects), as a look of your own.' }
        local pick, ey = G.chips(dl, '##vc_looks', x, y + S(ROW) / 2, w, items, value, P.accent2, enabled)
        y = ey + S(2)
        if pick == '' then
            FX.clear_look()
        elseif pick == '+' then
            FX.save_look('Look ' .. (#own + 1))
        elseif pick ~= nil and pick:sub(1, 4) == 'own:' then
            local i = tonumber(pick:sub(5))
            if shift_down() then
                table.remove(own, i)
                st.look = nil
                C.keep()
            elseif own[i] ~= nil and type(own[i].v) == 'table' then
                FX.apply_own(own[i])
            end
        elseif pick ~= nil then
            for _, look in ipairs(FX.LOOKS) do
                if look.id == pick then FX.apply_look(look) end
            end
        end

        return fx_group(dl, x, y, w, CP.palette, 'Grade', FX.GRADE, FX.GRADE_SWITCH,
            'The colour grade: saturation, contrast, brightness, warmth and hue.', enabled)
    end

    local function page_focus(dl, x, y, w)
        local enabled = FX.running()
        if not enabled then y = caption(dl, x, y, w, FX_OFF, P.warn, CP.warn) end
        return fx_group(dl, x, y, w, CP.eye, 'Blur', FX.DOF, FX.DOF_SWITCH, 'Blurs what is nearer or farther than the focus.', enabled)
    end

    local function page_effects(dl, x, y, w)
        local enabled, d3d12 = FX.running()
        if not enabled then y = caption(dl, x, y, w, FX_OFF, P.warn, CP.warn) end
        for _, row in ipairs(FX.GFX) do
            gfx_row(dl, x, y + S(ROW) / 2, w, row, enabled, d3d12)
            y = y + S(ROW)
        end
        return y
    end

    ---------------------------------------------------------------------------
    -- Scene's Character: any of your race's animations played on your character, on this screen alone; which way it faces; and the
    -- clips you starred
    ---------------------------------------------------------------------------

    local ANIM_OFF = "Animations can't be played in this client, or your character isn't there yet."

    local function anim_pick(list, cat, entry)
        st.anim_cat, st.anim_entry, st.anim_stem, st.anim_clips_for = cat, entry, '', nil
        st.anim_loaded = false -- (asked again next frame: its clips are listed from then, however fast its files came)
        C.A.pick(cat > 0 and list[cat][entry + 1] or nil)
    end

    -- what the Clip list starts on: main, the whole of a weapon skill; Basic's is Idle; else the first there is
    local function clip_default(options)
        local first
        for _, o in ipairs(options) do
            if o.header == nil then
                if o[1]:sub(1, 5) == 'main:' or (st.anim_cat == 0 and o[1] == 'idl') then return o[1] end
                first = first or o[1]
            end
        end
        return first or ''
    end

    -- the Clip list: the picked animation's sequences (the whole of it, effects and sounds too) and its clips (one motion);
    -- made again as its files load and every 2 s (the race's own are what the character has loaded, which the game changes: a
    -- weapon drawn, an emote)
    local function clip_options(now)
        local A = C.A
        local key = st.anim_cat .. ':' .. st.anim_entry .. ':' .. tostring(st.anim_loaded) .. ':' .. math.floor(now / 2)
        if st.anim_clips_for ~= key or st.anim_clips == nil then
            local options = {}
            local found = false
            if st.anim_loaded then
                for _, kind in ipairs({ { 'Sequences', A.sequences() }, { 'Clips', A.clips() } }) do
                    if #kind[2] > 0 then options[#options + 1] = { header = kind[1] } end
                    for _, clip in ipairs(kind[2]) do
                        options[#options + 1] = { clip[1], clip[2] }
                        found = found or clip[1] == st.anim_stem
                    end
                end
            end
            -- (the one playing stays in the list while it plays, whatever the list is now)
            if not st.anim_loaded then
                options[1] = { st.anim_stem, 'Loading...' }
            elseif not found then
                if st.anim_stem ~= '' and (A.playing() or st.anim_pending ~= nil) then
                    options[#options + 1] = { st.anim_stem, A.label(st.anim_stem) }
                else
                    st.anim_stem = clip_default(options)
                end
            end
            st.anim_clips, st.anim_clips_for = options, key
        end
        return st.anim_clips
    end

    -- the starred clips of this race: { race, cat, entry, stem, name }, the category and animation by their names
    local function favourites(race)
        local out = {}
        if type(cfg.favs) ~= 'table' then cfg.favs = {} end
        for i, fav in ipairs(cfg.favs) do
            if type(fav) == 'table' and fav.race == race then out[#out + 1] = { i, fav } end
        end
        return out
    end

    local function play_favourite(list, fav)
        local cat, entry = 0, 0
        if fav.cat ~= '' then
            for ci, category in ipairs(list) do
                if category[1] == fav.cat then
                    for ei = 2, #category do
                        if category[ei][1] == fav.entry then cat, entry = ci, ei - 1 end
                    end
                end
            end
            if cat == 0 then
                C.say("That animation isn't in this client's list any more.")
                return
            end
        end
        if cat ~= st.anim_cat or entry ~= st.anim_entry then anim_pick(list, cat, entry) end
        st.anim_stem, st.anim_clips_for = fav.stem, nil
        st.anim_pending = fav.stem -- played once its files have loaded (vanacam.lua)
    end

    local function page_character(dl, x, y, w, ctx)
        local A = C.A
        local cx, cw = x + S(LBL), w - S(LBL)
        local list = A ~= nil and A.list(C.AD) or nil
        local usable = list ~= nil and A.ready()
        local now = usable and A.now() or nil
        local me = C.me()
        local race = me ~= nil and tonumber(me.race) or nil
        if not usable then y = caption(dl, x, y, w, ANIM_OFF, P.warn, CP.warn) end

        -- Category: Basic (the race's own motions, which need no loading), then the list's
        local cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.layers, 'Category', false, usable, 'The kind of animation. On your screen only: others see you standing.', S(LBL))
        if st.anim_cats_for ~= list or st.anim_cats == nil then
            local options = { { 0, 'Basic' } }
            for i, category in ipairs(list or {}) do options[#options + 1] = { i, category[1] } end
            st.anim_cats, st.anim_cats_for, st.anim_entries_for = options, list, nil
        end
        if usable and st.anim_cat > #list then anim_pick(list, 0, 0) end
        local picked, moved = G.dropdown(dl, '##vc_an_cat', cx, cy, cw, st.anim_cats, st.anim_cat, usable)
        if moved and usable then anim_pick(list, picked, picked > 0 and 1 or 0) end
        y = y + S(ROW)

        -- Animation: the category's
        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.list, 'Animation', false, usable, 'An emote, a weapon skill, a battle stance... Its clips are listed under it once it has loaded.', S(LBL))
        if st.anim_entries_for ~= st.anim_cat or st.anim_entries == nil then
            local options = {}
            if st.anim_cat == 0 or list == nil then
                options[1] = { 0, 'Standard' }
            else
                local category = list[st.anim_cat]
                for i = 2, #category do options[#options + 1] = { i - 1, category[i][1] } end
            end
            st.anim_entries, st.anim_entries_for = options, st.anim_cat
        end
        picked, moved = G.dropdown(dl, '##vc_an_entry', cx, cy, cw, st.anim_entries, st.anim_entry, usable and st.anim_cat > 0)
        if moved and usable then anim_pick(list, st.anim_cat, picked) end
        y = y + S(ROW)

        -- Clip: a sequence or a clip; picked, it plays. After it: the clip before and the next, play or pause, Loop, Stop, and the star
        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.person, 'Clip', now ~= nil, usable, "What to play: a sequence is the whole animation with its effects and sounds, a clip one motion of it.", S(LBL))
        local tools_w = S(G.TOOL_W) * 6 + S(6)
        local clips = usable and clip_options(ctx.now) or {}
        local shown = now ~= nil and now.stem or st.anim_stem
        picked, moved = G.dropdown(dl, '##vc_an_clip', cx, cy, cw - tools_w, clips, shown, usable and st.anim_loaded)
        -- (the arrows pass over the headings)
        local turns, at = {}, nil
        for _, clip in ipairs(clips) do
            if clip.header == nil then
                turns[#turns + 1] = clip[1]
                if clip[1] == shown then at = #turns end
            end
        end
        local bx = x + w - S(G.TOOL_W) * 6
        local flips = usable and st.anim_loaded and #turns > 0
        local step = 0
        if G.tool(dl, '##vc_an_prev', bx, cy, CP.chev_left, false, flips, 'The one before') then step = -1 end
        bx = bx + S(G.TOOL_W)
        if G.tool(dl, '##vc_an_next', bx, cy, CP.chev_right, false, flips, 'The next one') then step = 1 end
        bx = bx + S(G.TOOL_W)
        if step ~= 0 and flips then
            at = at or (step > 0 and 0 or 1) -- (from one not in the list: the first, or the last)
            picked, moved = turns[(at - 1 + step) % #turns + 1], true
        end
        if moved and usable then
            st.anim_stem, st.anim_clips_for = picked, nil
            A.play(picked, st.anim_loop, st.anim_speed)
        end
        local running = now ~= nil and not now.paused
        if G.tool(dl, '##vc_an_play', bx, cy, running and CP.pause or CP.play, running, usable and st.anim_loaded and st.anim_stem ~= '', 'Play or pause') then
            if now == nil then A.play(st.anim_stem, st.anim_loop, st.anim_speed) else A.pause(not now.paused) end
        end
        bx = bx + S(G.TOOL_W)
        if G.tool(dl, '##vc_an_loop', bx, cy, CP.loop, st.anim_loop, usable, 'Loop: it plays over and over. Off, it plays once.') then
            st.anim_loop = not st.anim_loop
            A.loop(st.anim_loop)
        end
        bx = bx + S(G.TOOL_W)
        if G.tool(dl, '##vc_an_stop', bx, cy, CP.stop, false, usable, 'Stop: your character back as the game has it') then A.stop() end
        bx = bx + S(G.TOOL_W)
        local favs = race ~= nil and favourites(race) or {}
        local cat_name = (st.anim_cat > 0 and list ~= nil and list[st.anim_cat] ~= nil) and list[st.anim_cat][1] or ''
        local entry_name = (cat_name ~= '' and list[st.anim_cat][st.anim_entry + 1] ~= nil) and list[st.anim_cat][st.anim_entry + 1][1] or ''
        local starred
        for _, f in ipairs(favs) do
            if f[2].stem == st.anim_stem and f[2].cat == cat_name and f[2].entry == entry_name then starred = f[1] end
        end
        if G.tool(dl, '##vc_an_star', bx, cy, CP.star, starred ~= nil, usable and st.anim_stem ~= '' and race ~= nil,
            starred and 'Starred: click to take it off your list' or 'Star this clip, to play it again with one click') then
            if starred then
                table.remove(cfg.favs, starred)
            else
                local label = A.label(st.anim_stem)
                for _, clip in ipairs(clips) do
                    if clip[1] == st.anim_stem then label = clip[2] end
                end
                cfg.favs[#cfg.favs + 1] = { race = race, cat = cat_name, entry = entry_name, stem = st.anim_stem,
                    name = entry_name ~= '' and (entry_name .. ': ' .. label) or label }
            end
            C.keep()
            favs = favourites(race)
        end
        y = y + S(ROW)

        -- Frame: thirtieths of a second into the clip (a clip's own frames are its keys, `rate` of them a thirtieth)
        cy = y + S(ROW) / 2
        local last = 1
        at = 0
        if now ~= nil and now.rate > 0 then
            last = math.max(1, math.ceil(now.frames / now.rate - 0.001) - 1)
            at = math.max(0, math.min(last, math.floor(now.frame / now.rate + 0.001)))
        end
        local framed = now ~= nil and not A.is_sequence(now.stem) -- (a sequence can't be moved through)
        G.label(dl, x, cy, CP.film, 'Frame', framed and now.paused, usable, 'The frame shown, for a clip. Dragging it pauses the clip there.', S(LBL))
        local value, changed, _, reset = G.slider(dl, '##vc_an_frame', cx, cy, cw, at, 0, last,
            { step = 1, text = framed and (at .. '/' .. last) or '-', enabled = framed, reset = framed and at > 0, reset_tip = 'The first frame' })
        if framed and (changed or reset) then A.frame((reset and 0 or value) * now.rate) end
        y = y + S(ROW)

        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.gauge, 'Speed', false, usable, 'How fast it plays: 1 is the game\'s own speed.', S(LBL))
        value, changed, _, reset = G.slider(dl, '##vc_an_speed', cx, cy, cw, st.anim_speed, 0.1, 2,
            { step = 0.05, text = string.format('%.2fx', st.anim_speed), enabled = usable, reset = math.abs(st.anim_speed - 1) > 0.01 })
        if reset then value, changed = 1, true end
        if changed and usable then
            st.anim_speed = value
            A.speed(value)
        end
        y = y + S(ROW)

        -- Facing: your character turned on the spot, in degrees; the reset arrow puts back how it faced
        cy = y + S(ROW) / 2
        local facing = (A ~= nil and A.ready()) and A.facing() or nil
        local degrees = facing ~= nil and (math.deg(facing) % 360) or 0
        G.label(dl, x, cy, CP.walking, 'Facing', st.facing_was ~= nil, facing ~= nil,
            'Turns your character on the spot, on your screen only. It turns back when the camera goes off.', S(LBL))
        value, changed, _, reset = G.slider(dl, '##vc_facing', cx, cy, cw, degrees, 0, 360,
            { step = 1, text = string.format('%.0f\194\176', math.floor(degrees + 0.5) % 360), enabled = facing ~= nil, reset = st.facing_was ~= nil,
              reset_tip = 'As it faced' })
        if reset then
            A.facing(st.facing_was)
            st.facing_was = nil
        elseif changed and facing ~= nil then
            if st.facing_was == nil then st.facing_was = facing end
            A.facing(math.rad(value))
        end
        y = y + S(ROW)

        if #favs > 0 then
            local open
            y, open = part(dl, 'favs', x, y, w, 'STARRED')
            if open then
                local items = {}
                for _, f in ipairs(favs) do items[#items + 1] = { f[1], tostring(f[2].name or f[2].stem), 'Plays it. Shift and click takes it off the list.' } end
                local pick, ey = G.chips(dl, '##vc_favs', x, y + S(ROW) / 2, w, items, starred, P.gold, usable)
                y = ey + S(2)
                if pick ~= nil and cfg.favs[pick] ~= nil then
                    if shift_down() then
                        table.remove(cfg.favs, pick)
                        C.keep()
                    else
                        play_favourite(list, cfg.favs[pick])
                    end
                end
            end
        end
        return y
    end

    ---------------------------------------------------------------------------
    -- Sequencer: the camera's path by keyframes. Its transport, its switches, the timeline (a row for the camera's path and
    -- one for each of the scene's tracks, each with its record button), the selected key, and the sequences
    ---------------------------------------------------------------------------

    local TL_RULER, TL_LANE, TL_TRACK, TL_GUTTER, TL_REC = 18, 26, 24, 24, 38
    local TRACK_ICON = { lock = CP.crosshairs, fov = CP.lens, sun = CP.sun, weather = CP.cloud_sun, time = CP.clock, dof = CP.bullseye, anim = CP.walking, cmd = CP.terminal }

    local function view_span(seq)
        local length = SQ.duration(seq)
        return math.max(8, length + math.max(2, length * 0.2), st.head + 2)
    end

    -- The timeline's zoom: st.tl_span is how many seconds of it show (nil: all of it) and st.tl_from the first of them, this
    -- sequence's till another is picked. What shows now, of `total` seconds:
    local TL_CLOSEST = 2 -- seconds across, zoomed right in
    local function tl_view(seq, total)
        if st.tl_seq ~= seq then st.tl_seq, st.tl_span, st.tl_from = seq, nil, 0 end
        local span = math.min(st.tl_span or total, total)
        st.tl_from = clamp(st.tl_from or 0, 0, total - span)
        return st.tl_from, span
    end

    -- closer (`by` over 1) or farther, the time `at` staying where it is: the pointer's, or with none the playhead's, or
    -- the middle's while the playhead is out of view
    local function tl_zoom(seq, total, by, at)
        local from, span = tl_view(seq, total)
        if at == nil then at = (st.head >= from and st.head <= from + span) and st.head or from + span / 2 end
        local new = clamp(span / by, TL_CLOSEST, total)
        st.tl_from = clamp(at - (at - from) * new / span, 0, total - new)
        st.tl_span = new < total * 0.999 and new or nil
    end

    -- the playhead, moved by anything but the pointer, and a key stepped to or retimed (st.tl_show) come into view. While
    -- it plays, only from in view: scrolled away from, it isn't followed.
    local function tl_follow(seq, total)
        local from, span = tl_view(seq, total)
        local function seen(t) return t ~= nil and t >= from - 0.001 and t <= from + span + 0.001 end
        local show = st.tl_show
        if show == nil and st.head ~= st.tl_head and (not st.playing or seen(st.tl_head)) then show = st.head end
        st.tl_show, st.tl_head = nil, st.head
        if show ~= nil and st.drag == nil and not seen(show) then st.tl_from = clamp(show - span * 0.1, 0, total - span) end
    end

    -- the scroll bar under the lanes: as wide as what shows, all of it while it isn't zoomed. Pressed beside its handle, the
    -- handle goes there.
    local TL_SCROLL = 6
    local function draw_scroll(dl, x, y, w, seq, total)
        local from, span = tl_view(seq, total)
        local h, zoomed = S(TL_SCROLL), span < total
        local thumb = math.max(S(24), w * span / total)
        local room = w - thumb
        local tx = x + (zoomed and from / (total - span) * room or 0)
        imgui.SetCursorScreenPos({ x, y - S(2) })
        imgui.InvisibleButton('##vc_tl_scroll', { w, h + S(4) })
        local held = zoomed and imgui.IsItemActive()
        local hot = zoomed and (held or imgui.IsItemHovered())
        if zoomed and imgui.IsItemClicked(0) then
            local mx = imgui.GetMousePos()
            st.tl_grab = (mx >= tx and mx < tx + thumb) and mx - tx or thumb / 2
        end
        if held and st.tl_grab ~= nil and room > 0 then
            local mx = imgui.GetMousePos()
            tx = clamp(mx - st.tl_grab, x, x + room)
            st.tl_from = (tx - x) / room * (total - span)
        end
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.well), h / 2)
        dl:AddRectFilled({ tx, y }, { tx + thumb, y + h }, u32(hot and P.accent or P.dim, zoomed and (hot and 0.9 or 0.6) or 0.2), h / 2)
    end

    -- a lane's keys: the camera's (id 'cam') or a track's
    local function keys_of(seq, id)
        if id == nil or id == 'cam' then return seq.keys end
        return seq.tracks[id].keys
    end

    local function finish_drag(seq)
        local drag = st.drag
        st.drag = nil
        st.scrub = false
        if drag ~= nil and drag.kind == 'key' then
            local keys = keys_of(seq, drag.track)
            local key = keys[drag.index]
            if drag.track == nil or drag.track == 'cam' then
                SQ.sort_keys(seq)
                st.selected = SQ.index_of(seq, key)
            else
                TR.sort(seq.tracks[drag.track])
                for i, k in ipairs(keys) do
                    if k == key then st.sel_tkey = i end
                end
            end
            SQ.touch()
            SQ.save()
        end
    end
    V.finish_drag = finish_drag

    local function fmt_time(t, step)
        if t >= 60 then return string.format(step < 1 and '%d:%04.1f' or '%d:%02d', math.floor(t / 60), step < 1 and t % 60 or math.floor(t % 60)) end
        return string.format(step < 1 and '%.1fs' or '%gs', t)
    end

    -- the lanes, top down: the camera's path, then every scene track, with keys or without (only those with, while the
    -- toolbar's filter is on; the camera's row always shows)
    local function lanes_of(seq)
        local lanes = { { id = 'cam', name = 'Camera', short = 'Camera', keys = seq.keys } }
        for _, def in ipairs(TR.LIST) do
            local track = seq.tracks[def.id]
            if cfg.keyed_only ~= true or #track.keys > 0 then
                lanes[#lanes + 1] = { id = def.id, name = def.name, short = def.short, def = def, track = track, keys = track.keys }
            end
        end
        return lanes
    end

    -- the record buttons beside the lanes: a key at the playhead, from what is set now
    local function draw_records(dl, x, w, lanes, cs)
        for _, l in ipairs(lanes) do
            if l.id == 'cam' then
                if G.record(dl, '##vc_rec_cam', x, l.cy, w, S(19), cs.have == true, cs.have == true
                    and 'Records a key where the camera is, at the playhead (/photo key).'
                    or 'Turn the camera on first: a key records where it is.') then
                    SQ.add_key()
                end
            else
                if G.record(dl, '##vc_rec_' .. l.id, x, l.cy, w, S(19), l.now ~= nil, l.now ~= nil
                    and ((l.def.record or 'Records a key at the playhead from what is set now: ' .. l.now) .. ' (/photo key ' .. l.id .. ')') or l.why) then
                    TR.add_key(l.id)
                end
            end
        end
    end

    local function draw_timeline(dl, x0, y0, full, seq, cs)
        local width = full - S(TL_REC) - S(6) -- (the record buttons, at its right)
        local ruler, lane, tlane = S(TL_RULER), S(TL_LANE), S(TL_TRACK)
        local lanes = lanes_of(seq)
        local top = y0 + ruler
        for i, l in ipairs(lanes) do
            l.top, l.h = top, i == 1 and lane or tlane
            l.cy = top + l.h / 2
            top = top + l.h
            if l.def ~= nil then
                local values, why = TR.capture(l.id)
                l.now, l.why = values ~= nil and TR.describe(l.id, values) or nil, why
            end
        end
        local height = top - y0
        imgui.SetCursorScreenPos({ x0, y0 })
        imgui.InvisibleButton('##vc_timeline', { width, height })
        local hovered = imgui.IsItemHovered()
        local clicked = imgui.IsItemClicked(0)
        local mouse_x, mouse_y = imgui.GetMousePos()
        local free = shift_down()

        local drag = st.drag
        local total = drag ~= nil and drag.total or view_span(seq)
        -- the tracks' icons and names down the left (short ones in a narrow window): a click there switches a track on or off
        local names, name_w = width >= S(440) and 'name' or 'short', 0
        for _, l in ipairs(lanes) do name_w = math.max(name_w, (U.measure(l[names], F.text, T.tiny))) end
        local gutter = S(TL_GUTTER) + name_w + S(8)
        local left, right = x0 + gutter + S(12), x0 + width - S(12)
        -- Ctrl or Alt with the wheel zooms about the pointer; a key or the playhead dragged past an end scrolls that way
        local edge_l, edge_r = x0 + gutter, x0 + width -- (the lanes' own ends: what's drawn on them is clipped to these)
        local io = imgui.GetIO()
        tl_follow(seq, total)
        if drag ~= nil then
            local past = mouse_x < edge_l and mouse_x - edge_l or math.max(0, mouse_x - edge_r)
            if past ~= 0 and imgui.IsMouseDown(0) then
                local _, shown = tl_view(seq, total)
                st.tl_from = st.tl_from + clamp(past / S(60), -1, 1) * shown * 1.2 * math.min(0.1, io.DeltaTime or 0.016)
            end
            mouse_x = clamp(mouse_x, edge_l, edge_r)
        elseif hovered and io.MouseWheel ~= 0 and (io.KeyCtrl or io.KeyAlt) then
            local first, shown = tl_view(seq, total)
            tl_zoom(seq, total, 1.22 ^ io.MouseWheel, first + clamp((mouse_x - left) / (right - left), 0, 1) * shown)
        end
        local from, span = tl_view(seq, total)
        local function px(t) return left + (t - from) / span * (right - left) end
        local function tm(x) return from + (x - left) / (right - left) * span end
        local t_first, t_last = math.max(0, tm(edge_l)), math.min(total, tm(edge_r)) -- (the times at those ends)
        local cam = lanes[1]
        local lane_top = cam.top
        local sel_track = st.sel_track
        if sel_track ~= nil and #keys_of(seq, sel_track) == 0 then sel_track = nil end

        -- the lane under the mouse, and the key on it
        local over_lane, over = nil, 0
        if hovered and drag == nil then
            for _, l in ipairs(lanes) do
                if mouse_y >= l.top - (l == cam and S(4) or 0) and mouse_y < l.top + l.h then over_lane = l end
            end
            if over_lane ~= nil and mouse_x >= x0 + gutter then
                local best = S(9)
                for i, k in ipairs(over_lane.keys) do
                    local d = math.abs(mouse_x - px(k.t))
                    if d <= best then best, over = d, i end
                end
            end
        end
        local in_gutter = hovered and mouse_x < x0 + gutter and over_lane ~= nil

        -- a press: a key (selected, and dragged; twice, it's put on: the camera goes there, or the scene takes it), a
        -- track's icon (on or off), or the playhead (the ruler, or a lane between keys)
        if clicked then
            if in_gutter then
                if over_lane ~= cam then
                    over_lane.track.on = not over_lane.track.on
                    SQ.save()
                end
            elseif over > 0 then
                local k = over_lane.keys[over]
                if over_lane == cam then
                    st.selected, st.sel_track = over, nil
                else
                    st.sel_track, st.sel_tkey = over_lane.id, over
                end
                sel_track = st.sel_track
                st.drag = { kind = 'key', track = over_lane.id, index = over, total = total, offset = px(k.t) - mouse_x, from = mouse_x }
                drag = st.drag
                if imgui.IsMouseDoubleClicked(0) and over_lane.id ~= 'cmd' then -- (a command's is a click on its box)
                    if over_lane == cam then SQ.go_to(k) else TR.go_to(seq, over_lane.id, k) end
                end
            else
                SQ.stop()
                TL.orbit_stop()
                st.head = SQ.snap_time(clamp(tm(mouse_x), 0, total), free)
                st.scrub = true
                st.drag = { kind = 'head', total = total, offset = 0 }
                drag = st.drag
            end
        end
        if drag ~= nil then
            if imgui.IsMouseDown(0) then
                local t = SQ.snap_time(clamp(tm(mouse_x + drag.offset), 0, drag.total), free)
                if drag.kind == 'head' then
                    st.head = t
                elseif drag.moved or math.abs(mouse_x - drag.from) >= S(3) then -- (a click alone doesn't retime it)
                    drag.moved = true
                    local keys = keys_of(seq, drag.track)
                    if keys[drag.index] ~= nil then
                        keys[drag.index].t = t
                        SQ.touch()
                    end
                end
            else
                -- (a Commands key clicked, not dragged: the box to type its command)
                local typed = drag.track == 'cmd' and not drag.moved and keys_of(seq, 'cmd')[drag.index] or nil
                finish_drag(seq)
                drag = nil
                if typed ~= nil then CB.open(typed) end
            end
        end

        -- the ruler and the lanes
        dl:AddRectFilled({ x0, y0 }, { x0 + width, y0 + height }, u32(P.well), S(8))
        dl:AddRectFilled({ x0, y0 }, { x0 + width, y0 + ruler }, u32(mix(P.card, P.card_hi, 0.6)), S(8), 48) -- (48: the top corners)
        dl:PushClipRect({ x0, y0 }, { x0 + width, y0 + height }, true)
        for i, l in ipairs(lanes) do -- (every other row lighter, from the first: the ruler's shadow shows on it)
            if i % 2 == 1 then dl:AddRectFilled({ x0, l.top }, { x0 + width, l.top + l.h }, u32(P.card, i == 1 and 0.75 or 0.35), i == #lanes and S(8) or 0, 192) end
            if i > 1 then dl:AddLine({ x0, l.top }, { x0 + width, l.top }, u32(P.line, 0.8), 1) end
        end

        dl:PushClipRect({ edge_l, y0 }, { edge_r, y0 + height }, true) -- (zoomed, what's before the view would run over the names)
        -- the grid: a tick at every 0.25 s while they're far enough apart, taller at each whole second
        if (right - left) * SQ.SNAP / span >= S(5) then
            for i = math.ceil(t_first / SQ.SNAP), math.floor(t_last / SQ.SNAP) do
                local x = px(i * SQ.SNAP)
                local whole = i % 4 == 0
                dl:AddLine({ x, lane_top - S(whole and 5 or 3) }, { x, lane_top }, u32(P.faint, whole and 0.9 or 0.6), 1)
            end
        end
        local steps = { 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300 }
        local step = steps[#steps]
        for _, candidate in ipairs(steps) do
            if candidate / span * (right - left) >= S(52) then
                step = candidate
                break
            end
        end
        -- down the lanes: faint dashes, on whole pixels so they're all alike
        local dash, gap, faint = math.max(2, math.floor(S(3) + 0.5)), math.max(2, math.floor(S(4) + 0.5)), u32(P.line, 0.45)
        local at_end = from + span >= total - 0.001
        for i = math.floor(t_first / step), math.floor(t_last / step) do -- (from the one before the view: its label may reach in)
            local t = i * step
            local x = px(t)
            dl:AddLine({ x, y0 + S(7) }, { x, lane_top }, u32(P.dim, 0.7), 1)
            local lx = math.floor(x)
            for ly = math.floor(lane_top) + gap, math.floor(y0 + height) - 1, dash + gap do
                dl:AddRectFilled({ lx, ly }, { lx + 1, math.min(ly + dash, y0 + height - 1) }, faint)
            end
            local label = fmt_time(t, step)
            local tw = U.measure(label, F.text, T.tiny - 1)
            U.text(dl, at_end and x + S(3) + tw > x0 + width - S(2) and x - S(3) - tw or x + S(3), y0 + S(2), label, P.dim, F.text, T.tiny - 1) -- (left of its line at the end)
        end
        dl:AddLine({ px(0), cam.cy }, { px(total), cam.cy }, u32(P.line), 1)
        dl:PopClipRect()

        -- the icons and names down the left: the camera's, and each track's (dim, and a crossed eye, while it's off)
        dl:AddRectFilled({ x0, lane_top }, { x0 + gutter, y0 + height }, u32(P.card, 0.55), S(8), 64) -- (64: the bottom left corner, the timeline's)
        dl:AddLine({ x0 + gutter, lane_top }, { x0 + gutter, y0 + height }, u32(P.line, 0.9), 1)
        -- the ruler's shadow on the rows under it: dark at its edge, then a longer soft fade
        local edge = lane_top
        for _, part in ipairs({ { 3, 0.7, 0.4 }, { 9, 0.4, 0 } }) do
            local from, to = u32('#000000', part[2]), u32('#000000', part[3])
            dl:AddRectFilledMultiColor({ x0 + 1, edge }, { x0 + width - 1, edge + S(part[1]) }, from, from, to, to)
            edge = edge + S(part[1])
        end
        dl:AddLine({ x0 + 1, lane_top }, { x0 + width - 1, lane_top }, u32(mix(P.line, P.text, 0.12)), 1)
        dl:AddRect({ x0, y0 }, { x0 + width, y0 + height }, u32(P.line), S(8), 15, 1)
        for _, l in ipairs(lanes) do
            local on = l == cam or l.track.on
            local hot = in_gutter and over_lane == l and l ~= cam
            if hot then dl:AddRectFilled({ x0 + S(2), l.top + S(2) }, { x0 + gutter - S(2), l.top + l.h - S(2) }, u32(P.accent, 0.16), S(5)) end
            G.icon(dl, x0 + S(TL_GUTTER) / 2 + S(1), l.cy, l == cam and CP.video or (on and TRACK_ICON[l.id] or CP.eye_off),
                hot and P.cyan or (on and P.accent2 or P.faint), T.tiny, on and 1 or 0.6)
            U.text_mid(dl, x0 + S(TL_GUTTER), l.cy, l[names], hot and P.text or (on and (#l.keys > 0 and P.text or P.dim) or P.faint), F.text, T.tiny)
        end

        -- a row with no keys: what its button would record, or why it can't
        for _, l in ipairs(lanes) do
            if #l.keys == 0 then
                local text, color = nil, P.faint
                if l == cam then text = 'Fly somewhere and press \226\128\162KF'
                elseif l.now ~= nil then text = l.def.adds or '\226\128\162KF records: ' .. l.now
                else text, color = l.why or '', P.warn end
                U.text_mid(dl, left + S(8), l.cy, U.fit(text, F.text, T.tiny, right - left - S(8)), color, F.text, T.tiny, 0.8)
            end
        end

        dl:PushClipRect({ edge_l, y0 }, { edge_r, y0 + height }, true)
        -- where a press would put the playhead
        if hovered and drag == nil and over == 0 and not in_gutter then
            local gx = px(SQ.snap_time(clamp(tm(mouse_x), 0, total), free))
            dl:AddLine({ gx, lane_top }, { gx, y0 + height }, u32(P.accent, 0.35), 1)
        end

        -- the camera's path between keys, then its keys
        local keys = seq.keys
        local cy = cam.cy
        local cam_sel = sel_track == nil and st.selected or 0
        for i = 1, #keys - 1 do
            dl:AddLine({ px(keys[i].t), cy }, { px(keys[i + 1].t), cy }, u32(P.accent, 0.55), S(3))
        end
        for i, k in ipairs(keys) do
            local x = px(k.t)
            local r = S(i == cam_sel and 7.5 or 6)
            local colour = i == cam_sel and P.gold or ((over_lane == cam and i == over) and P.cyan or P.accent2)
            local a, b, c, d = { x, cy - r }, { x + r, cy }, { x, cy + r }, { x - r, cy }
            dl:AddQuadFilled(a, b, c, d, u32(colour))
            dl:AddQuad(a, b, c, d, u32(P.ink), 1.5)
        end

        -- each track's keys: a line between eased ones, a bar from each held one to the next; its value beside it
        for i = 2, #lanes do
            local l = lanes[i]
            local tk = l.keys
            local a = l.track.on and 1 or 0.4
            local ty = l.cy
            local sel = sel_track == l.id and st.sel_tkey or 0
            for j, k in ipairs(tk) do
                local x = px(k.t)
                local nx = tk[j + 1] ~= nil and px(tk[j + 1].t) or px(total)
                local vx = (l.def.eased or l.def.moment) and x or math.max(x, edge_l) -- (a held value's name stays in view with its bar)
                if l.def.eased then
                    if tk[j + 1] ~= nil then dl:AddLine({ x, ty }, { nx, ty }, u32(P.accent, 0.45 * a), S(2)) end
                elseif not l.def.moment then
                    dl:AddRectFilled({ x, ty - S(6) }, { math.max(x, nx - S(3)), ty + S(6) }, u32(P.accent, 0.16 * a), S(3))
                end
                local room = nx - vx - S(12)
                if room > S(18) then
                    local text = U.fit(TR.describe(l.id, k), F.text, T.tiny - 1, room)
                    U.text_mid(dl, vx + S(8), ty, text, P.dim, F.text, T.tiny - 1, a)
                end
            end
            for j, k in ipairs(tk) do
                local x = px(k.t)
                CB.place(k, clamp(x, edge_l, edge_r), l.top, l.h)
                local r = S(j == sel and 5.5 or 4.5)
                local colour = j == sel and P.gold or ((over_lane == l and j == over) and P.cyan or P.accent2)
                if l.def.eased then
                    dl:AddCircleFilled({ x, ty }, r, u32(colour, a))
                    dl:AddCircle({ x, ty }, r, u32(P.ink, a), 0, 1.5)
                else
                    dl:AddRectFilled({ x - r, ty - r }, { x + r, ty + r }, u32(colour, a), S(2))
                    dl:AddRect({ x - r, ty - r }, { x + r, ty + r }, u32(P.ink, a), S(2), 15, 1.5)
                end
            end
        end

        -- the playhead, and its time while it (or a key) is dragged
        local hx = px(st.head)
        local colour = u32(st.playing and P.ok or P.gold)
        dl:AddLine({ hx, y0 }, { hx, y0 + height }, colour, 2)
        dl:AddTriangleFilled({ hx - S(5), y0 }, { hx + S(5), y0 }, { hx, y0 + S(8) }, colour)
        dl:PopClipRect()
        if st.drag ~= nil then
            local dk = st.drag.kind ~= 'head' and keys_of(seq, st.drag.track)[st.drag.index] or nil
            local t = st.drag.kind == 'head' and st.head or (dk and dk.t)
            if t ~= nil then
                local label = string.format('%.2f s', t)
                local lw = U.measure(label, F.semi, T.tiny) + S(10)
                local bx = clamp(px(t) - lw / 2, x0 + S(2), x0 + width - lw - S(2))
                dl:AddRectFilled({ bx, y0 + S(2) }, { bx + lw, y0 + S(16) }, u32(P.gold), S(4))
                U.text_center(dl, bx, y0 + S(9), lw, label, P.ink, F.semi, T.tiny)
            end
        end
        dl:PopClipRect()

        if in_gutter then
            if over_lane == cam then
                G.tip('The camera\'s path')
            else
                G.tip(over_lane.def.tip .. (over_lane.track.on and '\nClick to switch it off (its keys stay).' or '\nOff: it plays nothing, its keys kept. Click to switch it on.'))
            end
        elseif over > 0 and over_lane == cam then
            local k = keys[over]
            G.tip(string.format('Key %d at %.2f s\nX %.1f  Y %.1f  Z %.1f  yaw %.0f\194\176  tilt %.0f\194\176%s\nDrag to retime; double-click to go there.',
                over, k.t, k.x, k.y, k.z, math.deg(k.yaw), math.deg(k.tilt), roll_text(k.roll, '  roll %d\194\176')))
        elseif over > 0 and not CB.is_open() then
            local k = over_lane.keys[over]
            G.tip(string.format('%s key %d at %.2f s\n%s%s\nDrag to retime; ' .. (over_lane.id == 'cmd' and 'click to type its command.' or 'double-click to put it on now.'),
                over_lane.def.name, over, k.t,
                TR.describe(over_lane.id, k), over_lane.track.on and '' or '\n(The track is off: it doesn\'t play.)'))
        end
        draw_records(dl, x0 + width + S(6), S(TL_REC), lanes, cs)
        draw_scroll(dl, edge_l, y0 + height + S(5), width - gutter, seq, total)
        return y0 + height + S(5) + S(TL_SCROLL)
    end

    -- the time field of the selected key, dragged or typed; returns whether its edit ended (to be sorted then)
    local function key_time(fx, cy, key, id)
        st.key_time[1] = key.t
        imgui.SetCursorScreenPos({ fx, cy - S(11) })
        imgui.SetNextItemWidth(S(76))
        imgui.PushStyleVar(11, { S(8), S(4) }) -- FramePadding
        imgui.PushStyleVar(12, S(7)) -- FrameRounding
        local ok, changed = pcall(U.with_font, F.text, T.small, imgui.DragFloat, id, st.key_time, 0.01, 0, 3600, '%.2f s')
        local done = imgui.IsItemDeactivatedAfterEdit()
        imgui.PopStyleVar(2)
        if ok and changed then
            key.t = math.max(0, st.key_time[1])
            st.tl_show = key.t
            SQ.touch()
        end
        return done
    end

    -- Undo, left of a key's buttons while there's a deleted one to put back (the same place with no key selected, so it
    -- isn't under a pointer that has just pressed Delete). Returns whether it was pressed, and where the row's room ends.
    local function undo_tool(dl, x, y, w, seq)
        local last = SQ.deleted(seq)
        local bx = x + w - S(G.TOOL_W) * 3
        if last == nil then return false, bx end
        bx = bx - S(G.TOOL_W) - S(4)
        local name = last.id ~= nil and TR.BY[last.id].name or 'Camera'
        if G.tool(dl, '##vc_key_undo', bx, y + S(ROW) / 2, CP.undo, true, true, string.format('Undo: puts back the %s key deleted at %.2f s', name, last.key.t)) then
            SQ.undo_delete(seq)
            return true, bx
        end
        return false, bx
    end

    -- a scene track's selected key: which, when, what it holds, and Put on, Set to now and Delete
    local function draw_track_key(dl, x, y, w, seq, id)
        local def, track = TR.BY[id], seq.tracks[id]
        local keys = track.keys
        local n = #keys
        local cy = y + S(ROW) / 2
        st.sel_tkey = clamp(st.sel_tkey or 1, 1, n)
        local key = keys[st.sel_tkey]
        G.icon(dl, x + S(10), cy, TRACK_ICON[id], track.on and P.accent2 or P.faint, T.small)
        if G.over(x, cy - S(11), S(24), S(22)) then G.tip(def.name .. ': ' .. def.tip) end
        local step = G.stepper(dl, '##vc_tkey', x + S(30), cy, string.format('%d / %d', st.sel_tkey, n), true, S(86))
        if step ~= 0 then
            st.sel_tkey = step < 0 and (st.sel_tkey > 1 and st.sel_tkey - 1 or n) or (st.sel_tkey < n and st.sel_tkey + 1 or 1)
            key = keys[st.sel_tkey]
            st.tl_show = key.t
        end
        local fx = x + S(30) + S(86) + S(8)
        if key_time(fx, cy, key, '##vc_tkeytime') then
            TR.sort(track)
            for i, k in ipairs(keys) do
                if k == key then st.sel_tkey = i end
            end
            SQ.touch()
            SQ.save()
        end
        local bx = x + w - S(G.TOOL_W)
        if G.tool(dl, '##vc_tkey_del', bx, cy, CP.trash, false, true, 'Delete this key') then
            SQ.delete_key(seq, id, st.sel_tkey)
            return y + S(ROW)
        end
        bx = bx - S(G.TOOL_W)
        local can = TR.capture(id) ~= nil
        if id == 'cmd' then
            if G.tool(dl, '##vc_tkey_type', bx, cy, CP.pen, CB.is_open(), true, 'Change the command') then CB.open(key) end
        elseif G.tool(dl, '##vc_tkey_set', bx, cy, CP.pin, false, can, 'Set to now: this key recorded again from what is set now') then
            if TR.set_key(id, key) then C.say(string.format('%s key %d set to %s.', def.name, st.sel_tkey, TR.describe(id, key))) end
        end
        bx = bx - S(G.TOOL_W)
        if id == 'cmd' then
            if G.tool(dl, '##vc_tkey_send', bx, cy, CP.play, false, key.text ~= '', 'Send it now') then TR.go_to(seq, id, key) end
        elseif G.tool(dl, '##vc_tkey_go', bx, cy, CP.locate, false, true, 'Put it on now: the scene as this key has it') then
            TR.go_to(seq, id, key)
        end
        local undone
        undone, bx = undo_tool(dl, x, y, w, seq)
        if undone then return y + S(ROW) end
        local tx = fx + S(76) + S(10)
        local room = bx - S(6) - tx
        if room > S(20) then
            U.text_mid(dl, tx, cy, U.fit(TR.describe(id, key), F.text, T.small, room), track.on and P.text or P.dim, F.text, T.small)
        end
        return y + S(ROW)
    end

    -- the selected key: which, when, and Go to, Set to camera and Delete (a scene track's, if one of theirs is selected)
    local function draw_key(dl, x, y, w, seq, cs)
        if st.sel_track ~= nil and TR.BY[st.sel_track] ~= nil and #seq.tracks[st.sel_track].keys > 0 then
            return draw_track_key(dl, x, y, w, seq, st.sel_track)
        end
        st.sel_track = nil
        local n = #seq.keys
        if n == 0 then
            local _, right = undo_tool(dl, x, y, w, seq)
            caption(dl, x, y + S(ROW) / 2 - S(10), SQ.deleted(seq) ~= nil and right - x - S(6) or w, 'No camera keys yet: fly somewhere and press \226\128\162KF.')
            return y + S(ROW)
        end
        local cy = y + S(ROW) / 2
        st.selected = clamp(st.selected, 1, n)
        local key = seq.keys[st.selected]
        U.text_mid(dl, x + S(2), cy, 'KEY', P.faint, F.semi, T.tiny)
        local step = G.stepper(dl, '##vc_key', x + S(30), cy, string.format('%d / %d', st.selected, n), true, S(86))
        if step ~= 0 then
            st.selected = step < 0 and (st.selected > 1 and st.selected - 1 or n) or (st.selected < n and st.selected + 1 or 1)
            key = seq.keys[st.selected]
            st.tl_show = key.t
        end
        -- when: dragged or typed
        local fx = x + S(30) + S(86) + S(8)
        if key_time(fx, cy, key, '##vc_keytime') then
            SQ.sort_keys(seq)
            st.selected = SQ.index_of(seq, key)
            SQ.touch()
            SQ.save()
        end
        local bx = x + w - S(G.TOOL_W)
        if G.tool(dl, '##vc_key_del', bx, cy, CP.trash, false, true, 'Delete this key') then
            SQ.delete_key(seq, nil, st.selected)
            return y + S(ROW)
        end
        bx = bx - S(G.TOOL_W)
        if G.tool(dl, '##vc_key_set', bx, cy, CP.camera, false, cs.have == true, 'Set to camera: this key to where the camera is') then
            if SQ.record(seq, key) then
                SQ.claim(seq)
                SQ.touch()
                SQ.save()
                C.say(string.format('Key %d set to where the camera is.', st.selected))
            end
        end
        bx = bx - S(G.TOOL_W)
        if G.tool(dl, '##vc_key_go', bx, cy, CP.locate, false, cs.have == true, 'Go to: the camera to this key') then SQ.go_to(key) end
        undo_tool(dl, x, y, w, seq)
        return y + S(ROW)
    end

    local function page_sequencer(dl, x, y, w, ctx)
        local cs = ctx.cs
        local seq, index = SQ.current()
        local cx, cw = x + S(LBL), w - S(LBL)

        -- one row: Play (Stop while it plays), Rewind, the sequence's switches, and where the playhead is
        local cy = y + S(ROW) / 2
        local playing = st.playing or st.pending_play
        local play_w = math.max(G.button_w('Play', CP.play), G.button_w('Stop', CP.stop)) -- (so what's after it stays put)
        local go
        if playing then
            go = G.button(dl, '##vc_play', x, cy, 'Stop', CP.stop, 'ghost', P.danger, true, nil, play_w)
        else
            go = G.button(dl, '##vc_play', x, cy, 'Play', CP.play, 'solid', P.accent, true, 'Flies the camera through the keys (/photo play)', play_w)
        end
        if go then SQ.toggle_play() end
        local bx = x + play_w + S(6)
        local pressed = G.button(dl, '##vc_rewind', bx, cy, '', CP.rewind, 'plain', nil, true, 'Back to the start')
        if pressed then SQ.rewind() end
        local smooth = seq.mode ~= 'linear'
        bx = bx + G.button_w('', CP.rewind) + S(8)
        local function tool(key, cp, on, enabled, tip)
            local hit = G.tool(dl, '##vc_t_' .. key, bx, cy, cp, on, enabled, tip)
            bx = bx + S(G.TOOL_W) + S(2)
            return hit
        end
        if tool('smooth', CP.curve, smooth, true, 'Smooth curve through the keys. Off, straight lines from one key to the next.') then
            seq.mode = smooth and 'linear' or 'spline'
            SQ.touch()
            SQ.save()
        end
        if tool('ease', CP.ease, seq.ends, smooth, 'Ease in and out: rests at the first and last key. Smooth curve only.') then
            seq.ends = not seq.ends
            SQ.touch()
            SQ.save()
        end
        if tool('loop', CP.loop, seq.loop, true, 'Loop: starts again from the first key when it gets to the last.') then
            seq.loop = not seq.loop
            SQ.touch()
            SQ.save()
        end
        if tool('snap', CP.magnet, cfg.snap ~= false, true, 'Snap: the playhead and the keys land on every 0.25 s. Hold Shift to place one freely.') then
            cfg.snap = cfg.snap == false
            C.keep()
        end
        if tool('hideui', CP.eye_off, cfg.hide_ui == true, true, 'Hide the interface while it plays, as F11 does; shown again after.') then
            cfg.hide_ui = not cfg.hide_ui
            C.keep()
        end
        if tool('space', CP.keyboard, cfg.space_play == true, true, 'Space plays and stops the path while the camera is on, instead of opening the chat line.') then
            cfg.space_play = cfg.space_play ~= true
            C.keep()
            if st.binds_on and not SQ.set_space_bind(cfg.space_play) then C.say('Space is already one of your own binds, so it is left as it is.') end
        end
        -- what the timeline shows: every row or those with keys; and its zoom, out, in, and all of it again
        bx = bx + S(6)
        if tool('keyed', CP.filter, cfg.keyed_only == true, true, 'Only rows with keys: hides the empty ones. The Camera row always shows.') then
            finish_drag(seq)
            cfg.keyed_only = cfg.keyed_only ~= true
            C.keep()
        end
        local whole = st.drag ~= nil and st.drag.total or view_span(seq)
        local _, shown = tl_view(seq, whole)
        if tool('zoom_out', CP.zoom_out, false, shown < whole, 'Zoom out (Ctrl or Alt and the wheel, on the timeline)') then tl_zoom(seq, whole, 1 / 1.5) end
        if tool('zoom_in', CP.zoom_in, false, shown > TL_CLOSEST, 'Zoom in (Ctrl or Alt and the wheel, on the timeline)') then tl_zoom(seq, whole, 1.5) end
        if tool('zoom_reset', CP.expand, false, shown < whole, 'Reset zoom: the whole timeline') then st.tl_span, st.tl_from = nil, 0 end
        local head, total = string.format('%.2f', st.head), string.format(' / %.2f s', SQ.duration(seq))
        local head_w, total_w = U.measure(head, F.semi, T.body), U.measure(total, F.text, T.small)
        if head_w + total_w > x + w - bx - S(4) then total, total_w = '', 0 end -- (no room for the length in a narrow window)
        if total ~= '' then U.text_mid(dl, x + w - total_w, cy, total, P.dim, F.text, T.small) end
        U.text_mid(dl, x + w - total_w - head_w, cy, head, st.playing and P.ok or P.text, F.semi, T.body)
        y = y + S(ROW) + S(8)

        y = draw_timeline(dl, x, y, w, seq, cs) + S(4)
        y = draw_key(dl, x, y, w, seq, cs)

        local open
        y, open = part(dl, 'sequence', x, y, w, cfg.fold.sequence and 'SEQUENCE: ' .. SQ.name(seq, index) or 'SEQUENCE')
        if open then
            -- which one (picked, it's the one shown and played), or its name while it's renamed; then Save scene, Rename,
            -- Copy, New, and Delete (pressed twice)
            cy = y + S(ROW) / 2
            local list = SQ.sequences()
            local tw = S(G.TOOL_W)
            local frame = imgui.GetFrameCount()
            if st.renaming ~= nil and frame - (st.rename_frame or 0) > 1 then -- (its box wasn't drawn: another tab, or folded)
                st.renaming = nil
                SQ.save()
            end
            local renaming = st.renaming == seq
            if renaming then
                st.rename_frame = frame
                imgui.SetCursorScreenPos({ x, cy - S(12) })
                if st.rename_focus then
                    imgui.SetKeyboardFocusHere()
                    st.rename_focus = nil
                end
                local changed, _, entered, left = G.field('##vc_seq_name', 'Name', st.name_buf, w - tw * 5 - S(6), T.small, 64)
                if changed then seq.name = st.name_buf[1] end
                if entered or left then
                    st.renaming, st.rename_left = nil, imgui.IsMouseDown(0)
                    SQ.save()
                end
            else
                local options = {}
                for i, s in ipairs(list) do options[i] = { i, SQ.name(s, i) } end
                local picked, moved = G.dropdown(dl, '##vc_seq', x, cy, w - tw * 5 - S(6), options, index)
                if moved then SQ.pick(picked) end
            end
            local saved = C.SN.has(seq)
            if G.tool(dl, '##vc_seq_scene', x + w - tw * 5, cy, CP.floppy, saved, true,
                (saved and 'This sequence has its scene (picking it puts it back). Press to save it again from what is set now (Ctrl+S).'
                    or 'Saves the Scene & Pose and Camera settings with this sequence: picking it puts them back (Ctrl+S).')) then
                C.SN.save()
            end
            local pen = G.tool(dl, '##vc_seq_rename', x + w - tw * 4, cy, renaming and CP.check or CP.pen, renaming, true, renaming and 'Done' or 'Rename this sequence')
            if pen and renaming then
                if st.renaming ~= nil then SQ.save() end
                st.renaming = nil
            elseif pen and not st.rename_left then
                st.renaming, st.rename_focus, st.rename_frame = seq, true, frame
                st.name_buf[1] = SQ.name(seq, index)
            end
            -- (the press that left the box may be on this button: let go there, it doesn't open the box again)
            if not imgui.IsMouseDown(0) then st.rename_left = nil end
            if G.tool(dl, '##vc_seq_copy', x + w - tw * 3, cy, CP.copy, false, true, 'A copy of this sequence, to change without losing this one') then
                SQ.duplicate(index)
            end
            if G.tool(dl, '##vc_seq_new', x + w - tw * 2, cy, CP.plus, false, true, 'A new, empty sequence') then
                SQ.add('Sequence ' .. (#list + 1))
            end
            local sure = ctx.now < st.confirm_delete
            if G.tool(dl, '##vc_seq_del', x + w - tw, cy, sure and CP.check or CP.trash, sure, true,
                sure and 'Sure? Press again to delete it.' or 'Deletes this sequence and its keys. Press twice.') then
                if sure then
                    st.confirm_delete = 0
                    SQ.remove(index)
                    return y + S(ROW)
                else
                    st.confirm_delete = ctx.now + 3
                end
            end
            y = y + S(ROW)

            -- Playback: a log scale, 0.25 to 4 times, with 1 (as recorded) caught as it passes
            cy = y + S(ROW) / 2
            G.label(dl, x, cy, CP.film, 'Playback', true, true, 'How fast the path plays: 1 is as recorded.', S(LBL))
            local log_rate, slid, _, reset = G.slider(dl, '##vc_rate', cx, cy, cw, math.log(clamp(st.rate, 0.25, 4)), math.log(0.25), math.log(4),
                { text = string.format('%g', st.rate) .. '\195\151', reset = st.rate ~= 1 })
            if reset then
                st.rate = 1
            elseif slid then
                local rate = math.exp(log_rate)
                st.rate = math.abs(rate - 1) < 0.04 and 1 or clamp(math.floor(rate * 20 + 0.5) / 20, 0.25, 4)
            end
            y = y + S(ROW)
        end
        return y
    end

    ---------------------------------------------------------------------------
    -- Camera's last page, the shutter; and the settings: the window and the keys
    ---------------------------------------------------------------------------

    local TIMERS = { { 0, 'Off' }, { 3, '3 s' }, { 5, '5 s' }, { 10, '10 s' } }
    -- the camera's own keys, in two columns: what each does, and more of it for the pointer
    local GUIDE = {
        { 'FLYING', { { 'W', 'A', 'S', 'D' }, 'Move', 'Fly forward, left, back and right.' }, { { 'E', 'Space' }, 'Up' }, { { 'Q', 'C' }, 'Down' },
            { { 'Shift' }, 'Go faster', 'Four times as fast, while it is held.' }, { { 'Wheel' }, 'Set the speed' } },
        { 'VIEW', { { 'Drag' }, 'Look around', 'With either mouse button, or the arrow keys.' },
            { { 'Alt', 'Q', 'E' }, 'Roll', 'Alt with Q leans it left, with E right. It stops at level on its way past: let go and press again to go on.' }, { { 'V' }, 'First person', 'Hides your character.' },
            { { 'Esc' }, 'Show this window', 'This window again, once it is hidden.' }, { { 'F11' }, 'Hide the interface', 'The game\'s and this window too.' } },
    }
    -- (while Space plays the path, the Sequencer's switch)
    local UP_ALONE = { { 'E' }, 'Up' }
    local SPACE_PLAYS = { { 'Space' }, 'Play the path', 'Or stops it. The keyboard button on the Sequencer turns this off.' }
    -- the keys a shortcut can't have: they fly the camera
    local FLYING = { w = true, a = true, s = true, d = true, e = true, q = true, c = true, v = true, space = true, f11 = true,
        left = true, right = true, up = true, down = true }
    local BINDS = {
        { 'key_add', 'Record', CP.plus, 'Records a key of the path where the camera is.' },
        { 'key_play', 'Play', CP.play, 'Plays the path, or stops it.' },
        { 'key_shot', 'Shutter', CP.camera, 'Takes a photo.' },
    }

    local function page_window(dl, x, y, w)
        local cx, cw = x + S(LBL), w - S(LBL)
        local cy
        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.palette, 'Theme', true, true, nil, S(LBL))
        local options = {}
        for i, theme in ipairs(U.THEMES) do options[i] = { theme.id, theme.name } end
        local picked, moved = G.dropdown(dl, '##vc_theme', cx, cy, math.min(S(160), cw), options, cfg.theme)
        if moved then
            cfg.theme = picked
            U.apply_theme(picked)
            C.keep()
        end
        y = y + S(ROW)

        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.expand, 'Size', true, true, 'The window\'s size: Auto goes by the screen (/photo scale).', S(LBL))
        local auto = not (cfg.scale and cfg.scale > 0)
        local by = G.stepper(dl, '##vc_scale', cx, cy, auto and 'Auto' or (cfg.scale .. '%'), true)
        if by ~= 0 then
            local now = C.scale_now()
            local next = math.floor(now / 5 + 0.5) * 5 + by * 5
            cfg.scale = clamp(next, 60, 250)
            C.keep()
        end
        if not auto and G.chip(dl, '##vc_scale_auto', cx + S(G.STEPPER_W) + S(8), cy, 'Auto', false) then
            cfg.scale = 0
            C.keep()
        end
        y = y + S(ROW)

        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.half, 'Opacity', true, true, nil, S(LBL))
        local opacity = tonumber(cfg.opacity) or 100
        local v, slid, let_go = G.slider(dl, '##vc_opacity', cx, cy, cw, clamp(opacity, 40, 100), 40, 100, { step = 5, text = string.format('%.0f%%', opacity) })
        if slid then cfg.opacity = v end
        if let_go then C.keep() end
        y = y + S(ROW)

        cy = y + S(ROW) / 2
        local on, turned = cell(dl, '##vc_dim', x, cy, math.min(w / 2, S(CELL_W)), CP.eye, 'Fade when idle', cfg.dim ~= false, true,
            'While the camera is on, the window fades when the pointer is off it, out of the picture\'s way.')
        if turned then
            cfg.dim = on
            C.keep()
        end
        y = y + S(ROW)
        return y
    end

    local function page_shutter(dl, x, y, w)
        local cx, cw = x + S(LBL), w - S(LBL)
        local cy
        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.stopwatch, 'Timer', (tonumber(cfg.shot.timer) or 0) > 0, true, 'A countdown before the photo is taken. The shutter again cancels it.', S(LBL))
        local pick = G.chips(dl, '##vc_timer', cx, cy, cw, TIMERS, tonumber(cfg.shot.timer) or 0)
        if pick ~= nil then
            cfg.shot.timer = pick
            C.keep()
        end
        y = y + S(ROW)
        local on, turned
        y, on, turned = switch_row(dl, '##vc_clean', x, y, CP.image, 'Clean shot', cfg.shot.clean ~= false, true,
            'Hides the interface for the photo, as F11 does. Off, the game\'s interface is in it; VanaCam\'s window never is.')
        if turned then
            cfg.shot.clean = on
            C.keep()
        end
        return y
    end

    local KEY_NAMES = { mbutton = 'Middle button', xbutton1 = 'Mouse 4', xbutton2 = 'Mouse 5' }
    local function key_label(key)
        local mods, name = SQ.split_key(key)
        return (mods.ctrl and 'Ctrl + ' or '') .. (mods.alt and 'Alt + ' or '') .. (mods.shift and 'Shift + ' or '') .. (KEY_NAMES[name] or name:upper())
    end

    local function set_key(id, key)
        -- (a key another of the three has moves to this one)
        for _, b in ipairs(BINDS) do
            if key ~= 'off' and b[1] ~= id and SQ.key_setting(b[1]) == key then cfg[b[1]] = 'off' end
        end
        cfg[id] = key
        st.key_taken = nil
        C.keep()
        if st.binds_on then SQ.set_binds(true) end
    end

    -- "Press a key": VanaCore's capture keeps every key from the game until it's ended, so it's ended whichever way its
    -- page goes (vanacam.lua, when a frame hasn't drawn it)
    function V.end_catch()
        if st.catch ~= nil then pcall(vana.binds.capture_end) end
        st.catch = nil
    end

    local function catch_key()
        st.catch_frame = imgui.GetFrameCount()
        st.seen = U.clock()
        local cap = vana.binds.capture()
        if cap == nil or cap.cancelled or not (cap.active or cap.done) then
            V.end_catch()
        elseif cap.done and cap.key then
            local id, name = st.catch, tostring(cap.key):lower()
            V.end_catch()
            if FLYING[name] and not cap.ctrl and not cap.alt then
                C.say(key_label(name) .. ' is one of the camera\'s own keys: pick another.')
            else
                set_key(id, (cap.ctrl and '^' or '') .. (cap.alt and '!' or '') .. (cap.shift and '+' or '') .. name)
            end
        end
    end

    -- a shortcut: its name, and its key as a button that takes the next key pressed
    local function shortcut(dl, b, x, y, w)
        local id = b[1]
        local key, catching = SQ.key_setting(id), st.catch == id
        local taken = key ~= nil and st.key_taken[id] or nil
        G.label(dl, x, y + S(10), b[3], b[2], key ~= nil, true, b[4], w - S(22))
        if key ~= nil and not catching and G.tool(dl, '##vc_nokey_' .. id, x + w - S(G.TOOL_W) + S(5), y + S(10), CP.xmark, false, true, 'No key') then
            V.end_catch()
            set_key(id, 'off')
        end
        local by, h, r = y + S(22), S(26), S(8)
        imgui.SetCursorScreenPos({ x, by })
        local pressed, over, hv = U.hit('##vc_key_' .. id, w, h, r)
        local color = (catching and P.gold) or (taken and P.warn) or (key ~= nil and P.accent) or P.faint
        dl:AddRectFilled({ x, by }, { x + w, by + h }, u32(color, (catching and 0.14 or 0.08) + 0.12 * hv), r)
        dl:AddRect({ x, by }, { x + w, by + h }, u32(color, (catching and 0.95 or 0.45) + (catching and 0 or 0.5 * hv)), r, 15, 1)
        local text = (catching and 'Press a key...') or (key ~= nil and key_label(key)) or 'Set a key'
        local font = (catching or key == nil) and F.text or F.semi
        U.text_center(dl, x, by + h / 2, w, U.fit(text, font, T.small, w - S(10)), (catching and P.gold) or (key ~= nil and P.text) or mix(P.dim, P.text, hv), font, T.small)
        if over and not catching then
            G.tip(taken and (key_label(key) .. ' already runs ' .. taken .. ', so it is left to that. Click to pick another.')
                or (b[4] .. ' Click, then press the key you want. It works only while the camera is on.'))
        end
        if pressed then
            V.end_catch()
            if not catching then
                pcall(vana.binds.capture_begin)
                st.catch, st.catch_frame = id, imgui.GetFrameCount()
            end
        end
    end

    local function page_keys(dl, x, y, w)
        if st.catch ~= nil then catch_key() end
        -- (which of them a bind of the player's own has, looked up once a second)
        local now = U.clock()
        if st.key_taken == nil or now - (st.key_taken.at or 0) > 1 or now < st.key_taken.at then
            st.key_taken = { at = now }
            for _, b in ipairs(BINDS) do
                local key = SQ.key_setting(b[1])
                local ok, command = pcall(SQ.bound_already, key)
                if key ~= nil and ok then st.key_taken[b[1]] = command end
            end
        end
        local gap = S(8)
        local tw = math.min((w - gap * 2) / 3, S(170))
        for i, b in ipairs(BINDS) do shortcut(dl, b, x + (i - 1) * (tw + gap), y, tw) end
        y = y + S(60)

        local cw, rows = math.min(w / 2, S(CELL_W)), 0
        for c, column in ipairs(GUIDE) do
            if cfg.space_play == true then
                column = { unpack(column) }
                if c == 1 then column[3] = UP_ALONE else column[#column + 1] = SPACE_PLAYS end
            end
            local cx = x + (c - 1) * cw
            U.text_mid(dl, cx + S(2), y + S(8), column[1], P.faint, F.semi, T.tiny)
            -- (the words of a column start together, past its widest keys)
            local caps = 0
            for i = 2, #column do
                local kw = 0
                for _, cap in ipairs(column[i][1]) do kw = kw + U.measure(cap, F.semi, T.tiny) + S(13) end
                caps = math.max(caps, kw)
            end
            for i = 2, #column do
                local item = column[i]
                local cy, kx = y + S(8) + (i - 1) * S(23), cx + S(2)
                for _, cap in ipairs(item[1]) do kx = kx + G.keycap(dl, kx, cy, cap) + S(3) end
                local sx = cx + S(2) + caps + S(6)
                U.text_mid(dl, sx, cy, U.fit(item[2], F.text, T.small, cx + cw - sx - S(4)), mix(P.dim, P.text, 0.35), F.text, T.small)
                if item[3] and G.over(cx, cy - S(11), cw, S(22)) then G.tip(item[3]) end
            end
            rows = math.max(rows, #column - 1)
        end
        return y + S(20) + rows * S(23)
    end

    ---------------------------------------------------------------------------
    -- Export / Import: this zone's sequences, each with its Export, and above them the zone's and every zone's at once,
    -- each to a file of its own in settings\addons\vanacam\exports, and Import, which adds an exported file's back
    ---------------------------------------------------------------------------

    local function exported(name, n)
        if name ~= nil then
            C.say(string.format('Exported %d sequence%s to %s.', n, n == 1 and '' or 's', name))
        else
            C.say('Nothing exported: ' .. tostring(n) .. '.')
        end
    end

    local function plural(n, one) return n == 1 and ('1 ' .. one) or (n .. ' ' .. one .. 's') end

    local function imported(file)
        local added, here, skipped = SQ.import(file)
        if added == nil then
            C.say('Nothing imported: ' .. tostring(here) .. '.')
        elseif added == 0 then
            C.say(skipped == 1 and 'That sequence is here already.' or 'Those sequences are here already.')
        else
            local text = 'Imported ' .. plural(added, 'sequence')
            if here == added and added > 1 then
                text = text .. ', all of them this zone\'s'
            elseif here > 0 and here < added then
                text = text .. ', ' .. here .. ' of them this zone\'s'
            elseif here == 0 then
                text = text .. ': ' .. (added == 1 and 'it is' or 'they are') .. ' in the Sequencer in ' .. (added == 1 and 'its zone' or 'their zones')
            end
            if skipped > 0 then text = text .. ' (' .. skipped .. (skipped == 1 and ' was' or ' were') .. ' here already)' end
            C.say(text .. '.')
        end
    end

    local function export_rows(dl, x, y, w)
        local gap = S(8)
        local bw = (w - gap * 2) / 3
        local labels = { 'Export Zone Sequences', 'Export All Sequences', 'Import Sequences' }
        local icons = { CP.file_export, CP.file_export, CP.download }
        for k, label in ipairs(labels) do
            if G.button_w(label, icons[k]) > bw then
                labels = { 'Export Zone', 'Export All', 'Import' }
                break
            end
        end
        local cy = y + S(ROW) / 2
        if G.button(dl, '##vc_export_zone', x, cy, labels[1], icons[1], 'ghost', P.accent, true,
            'Every sequence of this zone with keys in it, in one file.', bw) then
            exported(SQ.export_zone())
        end
        if G.button(dl, '##vc_export_all', x + bw + gap, cy, labels[2], icons[2], 'solid', P.ok, true,
            'Every sequence with keys in it, of every zone, in one file.', bw) then
            exported(SQ.export_all())
        end
        if G.button(dl, '##vc_import', x + (bw + gap) * 2, cy, labels[3], icons[3], 'ghost', P.accent, SQ.can_browse(),
            "Pick an exported file (or a sequences.json): its sequences are added, each to the zone it was made in.", bw) then
            local path = SQ.browse()
            if path == false then
                C.say("Windows' Open dialog couldn't be shown.")
            elseif path ~= nil then
                imported(path)
            end
        end
        y = y + S(ROW) + S(6)
        y = caption(dl, x, y, w, SQ.zone_name(SQ.zone()) .. "'s sequences", nil, CP.pin)
        local export
        local ew = G.button_w('Export', CP.file_export)
        for i, seq in ipairs(SQ.sequences()) do
            local keys = SQ.count(seq)
            local mid = y + S(13)
            G.icon(dl, x + S(9), mid, CP.route, keys > 0 and P.accent2 or P.faint, T.tiny)
            local detail = keys == 0 and 'Empty' or plural(keys, 'key')
            local dw = U.measure(detail, F.text, T.tiny)
            local nw = w - S(22) - ew - dw - S(20)
            U.text_mid(dl, x + S(22), mid, U.fit(SQ.name(seq, i), F.text, T.small, nw), keys > 0 and P.text or P.dim, F.text, T.small)
            U.text_mid(dl, x + w - ew - S(10) - dw, mid, detail, P.faint, F.text, T.tiny)
            if G.button(dl, '##vc_export' .. i, x + w - ew, mid, 'Export', CP.file_export, 'plain', nil, keys > 0,
                keys > 0 and 'This sequence alone, in a file of its own.' or 'Nothing is recorded in it yet.', ew) then
                export = i
            end
            y = y + S(28)
        end
        if export ~= nil then exported(SQ.export_one(export)) end
        return y + S(4)
    end

    local function page_exports(dl, x, y, w)
        y = export_rows(dl, x, y + S(4), w)
        local fy = y + S(2)
        imgui.SetCursorScreenPos({ x, fy })
        local pressed, _, hv = U.hit('##vc_exports_open', w, S(20), S(6))
        y = caption(dl, x, fy, w, 'Files are in settings\\addons\\vanacam\\exports. Click to open the folder.', mix(P.faint, P.accent, hv), CP.folder_open)
        if pressed and not SQ.open_exports() then C.say("The exports folder couldn't be opened.") end
        return y
    end

    local function page_settings(dl, x, y, w)
        local open
        y, open = part(dl, 'window', x, y, w, 'WINDOW')
        if open then y = page_window(dl, x, y, w) end
        y, open = part(dl, 'keys', x, y, w, 'KEYS')
        if open then y = page_keys(dl, x, y, w) end
        return y
    end

    local PAGES = {
        sequencer = page_sequencer, settings = page_settings, exports = page_exports,
        scene = { weather = page_weather, character = page_character, world = page_world, npcs = page_npcs,
            colour = page_colour, focus = page_focus, effects = page_effects },
        camera = { flight = page_flight, orbit = page_orbit, lock = page_lock, guides = page_guides, spots = page_spots, shutter = page_shutter },
    }

    -- the rows of a tab (and of its own tab, V.sub), from y down; returns where they end
    function V.page(id, sub, dl, x, y, w, ctx)
        local page = PAGES[id] or page_sequencer
        if type(page) == 'table' then page = page[sub] end
        return page(dl, x, y, w, ctx)
    end

    return V
end
