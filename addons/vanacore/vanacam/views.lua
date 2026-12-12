-- VanaCam's window: the header and its six pages (Camera, Scene, Look, Pose, Path, Setup). Each page draws from the
-- top down and returns where it ended; the window is as tall as the page was the frame before (vanacam.lua).
return function (C)
    local imgui = vana.imgui
    local camera = vana.camera
    local cfg, st, U, G = C.cfg, C.st, C.U, C.G
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32, mix = U.S, U.u32, U.mix
    local CP, clamp = G.CP, G.clamp
    local SQ, FX, TL = C.SQ, C.FX, C.TL
    local V = {}

    local ROW, LBL = 26, 96 -- a row's height, and the names' column
    local FX_OFF = "Needs VanaCore's effects: /vana, Graphics, Effects (Direct3D 11 or 12)."

    V.TABS = {
        { 'camera', 'Camera', CP.video }, { 'scene', 'Scene', CP.cloud_sun }, { 'look', 'Look', CP.palette },
        { 'pose', 'Pose', CP.person }, { 'path', 'Path', CP.route }, { 'setup', 'Setup', CP.gear },
    }

    -- a part's heading; folded, its rows aren't drawn. Returns where its rows start, whether it's open, and its
    -- heading's middle (for a switch at its right, `right_w` wide)
    local function part(dl, id, x, y, w, label, right_w)
        local folded = cfg.fold[id] == true
        local ny, pressed = G.section(dl, '##vc_part_' .. id, x, y + S(4), w, label, folded, right_w)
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
        return G.switch(dl, key, x + cw - S(G.SWITCH_W) - S(6), cy, on, enabled)
    end

    local function shift_down()
        local got, io = pcall(imgui.GetIO)
        return got and io ~= nil and io.KeyShift == true
    end

    ---------------------------------------------------------------------------
    -- The header: the name, what the camera is doing, and the shutter, the camera's power, hide and close
    ---------------------------------------------------------------------------

    V.HEADER = 44
    function V.header(dl, x, y, w, t, cs)
        local h = S(V.HEADER)
        U.aurora(dl, x, y, w, h + S(16), t, S(14))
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
        local size = S(26)
        local ix, iy = x + w - S(12) - size, mid - size / 2
        if G.icon_button(dl, '##vc_close', ix, iy, size, CP.xmark, P.dim, cs.on and 'Exit the camera and close' or 'Close') then C.exit() end
        if cs.on then
            ix = ix - size - S(5)
            if G.icon_button(dl, '##vc_hide', ix, iy, size, CP.minimize, P.dim, 'Hide this window: the camera stays on. Esc brings it back.') then C.hide() end
        end
        ix = ix - size - S(5)
        if G.icon_button(dl, '##vc_power', ix, iy, size, CP.power, cs.on and P.ok or P.dim,
            cs.on and 'The camera is on: click to go back to the game\'s' or 'Turn the camera on: it leaves your character and flies (/photo)', cs.on) then
            C.power(not cs.on)
        end
        ix = ix - size - S(5)
        if G.icon_button(dl, '##vc_shot', ix, iy, size, CP.camera, P.gold, 'Take a photo (/photo shot)', TL.shooting()) then TL.shoot() end
        return h
    end

    ---------------------------------------------------------------------------
    -- Camera: where it is, how it flies, the lens, Orbit, the guides and the zone's spots
    ---------------------------------------------------------------------------

    local LAG_DEFAULT, SPEED_DEFAULT = 0.35, 10

    local function page_camera(dl, x, y, w, ctx)
        local cs = ctx.cs
        local cx, cw = x + S(LBL), w - S(LBL)
        local px, py, pz, yaw, tilt = camera.pose()
        if px ~= nil then
            y = caption(dl, x, y, w, string.format('X %.1f   Y %.1f   Z %.1f   YAW %.0f\194\176   TILT %.0f\194\176', px, py, pz, math.deg(yaw), math.deg(tilt)))
        else
            y = caption(dl, x, y, w, cs.on and 'Taking the view...' or 'The camera is off: the power button or /photo turns it on.')
        end

        local open, cy
        y, open = part(dl, 'flight', x, y, w, 'FLIGHT')
        if open then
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
            local float, flipped = G.switch(dl, '##vc_float', cx, cy, cs.float == true)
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
            G.label(dl, x, cy, CP.eye, 'Field of view', true_zoom, true_zoom, true_zoom and 'How wide the view is, in degrees: higher shows more.'
                or 'Needs Use true zoom (/vana, Options, Camera): without it the game\'s zoom is the field of view.', S(LBL))
            v, changed, released, reset = G.slider(dl, '##vc_fov', cx, cy, cw, clamp(fov, 10, 120), 10, 120,
                { text = string.format('%.1f\194\176', fov), enabled = true_zoom, reset = math.abs(fov - SQ.FOV_DEFAULT) > 0.01 })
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
        end

        y, open = part(dl, 'orbit', x, y, w, 'ORBIT')
        if open then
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
                local moved, let_go
                v, moved, let_go = G.slider(dl, '##vc_orbit_' .. r[1], cx, cy, cw, clamp(value, r[4], r[5]), r[4], r[5],
                    { step = r[6], text = string.format(r[7], value), marks = r[1] == 'speed' and { 0 } or nil })
                if moved then o[r[1]] = v end
                if let_go then C.keep() end
                y = y + S(ROW)
            end
        end

        y, open = part(dl, 'guides', x, y, w, 'GUIDES')
        if open then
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
        end

        y, open = part(dl, 'spots', x, y, w, 'SPOTS')
        if open then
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
        end
        return y
    end

    ---------------------------------------------------------------------------
    -- Scene: the weather and the hour, on this screen alone, and what the world shows
    ---------------------------------------------------------------------------

    local DAY_MARKS = { 360, 720, 1080 }
    local HOURS = { { 360, 'Dawn' }, { 720, 'Noon' }, { 1080, 'Dusk' }, { 0, 'Midnight' } }

    local function page_scene(dl, x, y, w, ctx)
        local cx, cw = x + S(LBL), w - S(LBL)
        local W, D = C.W, C.T

        -- Weather: Zone's own, then under their elements the weathers this zone's files have a look for (every one when
        -- that can't be told), and the one shown if it isn't among them (typed); made again when the zone or that changes
        local cy = y + S(ROW) / 2
        local held = W ~= nil and W.held() or nil
        local enabled = W ~= nil and W.ready() == true
        G.label(dl, x, cy, CP.cloud_sun, 'Weather', held ~= nil, enabled,
            "Any weather on your screen only: nothing goes to the server. It fades in over a couple of seconds, and ends with the camera.", S(LBL))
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
        local picked, moved = G.select(dl, '##vc_weather', cx, cy, sel_w, st.weather_options or { { -1, "Zone's own" } }, held or -1, enabled)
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
        local lapse, flipped = G.switch(dl, '##vc_lapse', cx, cy, lapsing, can)
        if flipped then TL.lapse(lapse) end
        local lx = cx + S(G.SWITCH_W) + S(12)
        local rate = tonumber(cfg.lapse_rate) or 30
        local v, slid, let_go = G.slider(dl, '##vc_lapse_rate', lx, cy, x + w - lx, clamp(rate, 5, 240), 5, 240,
            { step = 5, text = string.format('%.0f/s', rate), enabled = can, alpha = lapsing and 1 or 0.6 })
        if slid then cfg.lapse_rate = v end
        if let_go then C.keep() end
        y = y + S(ROW)

        local open
        y, open = part(dl, 'world', x, y, w, 'WORLD')
        if open then
            local half = w / 2
            cy = y + S(ROW) / 2
            local on, turned = cell(dl, '##vc_names', x, cy, half, CP.tag, 'Nameplates', FX.nameplates_shown(), true,
                'The names over heads. Put back as they were when the camera goes off.')
            if turned then FX.show_nameplates(on) end
            on, turned = cell(dl, '##vc_scenery', x + half, cy, half, CP.tree, 'Far scenery', FX.scenery_on(), true,
                'Detailed scenery farther out, and the whole zone drawn in view. Put back when the camera goes off.')
            if turned then FX.set_scenery(on) end
            y = y + S(ROW)
            cy = y + S(ROW) / 2
            on, turned = cell(dl, '##vc_grass', x, cy, half, CP.seedling, 'Grass follows', FX.grass_follows(), true,
                'Mass Grass grows round the camera instead of your character.')
            if turned then FX.set_grass(on) end
            on, turned = cell(dl, '##vc_hideui', x + half, cy, half, CP.eye_off, 'Hide UI on play', cfg.hide_ui == true, true,
                'A path hides the interface while it plays, as F11 does, and shows it again after.')
            if turned then
                cfg.hide_ui = on
                C.keep()
            end
            y = y + S(ROW)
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
            FX.reset(row.key)
            st.look = nil
        elseif changed then
            FX.set(row.key, FX.text(v, row.step))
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
        local turned, switched = G.switch(dl, '##vc_gsw_' .. row.key, sx, cy, on, usable)
        if switched then FX.turn(row, turned) end
        local value = FX.number(row.key, row.default)
        local saved = FX.saved(row.key)
        local mine = saved ~= nil and (tonumber(saved) or row.default) or nil
        local lx = sx + S(G.SWITCH_W) + S(12)
        local v, changed, _, reset = G.slider(dl, '##vc_fx_' .. row.key, lx, cy, x + w - lx, clamp(value, row.min, row.max), row.min, row.max,
            { step = row.step, text = string.format('%.2f', value), enabled = usable, alpha = on and 1 or 0.6,
              reset = mine ~= nil and math.abs(mine - value) > row.step / 4, reset_tip = 'Yours again' })
        if reset then
            FX.reset(row.key)
        elseif changed then
            FX.set(row.key, FX.text(v, row.step))
            -- (a strength dragged to 0 is off: turning it on there would put it at the strength it's turned on at)
            if not on and v > 0 then FX.turn(row, true) end
        end
    end

    local function page_look(dl, x, y, w, ctx)
        local enabled, d3d12 = FX.running()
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
        items[#items + 1] = { '+', '+ Save', 'Keeps this page as it is now, as a look of your own.' }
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

        for _, group in ipairs({
            { 'dof', 'DEPTH OF FIELD', FX.DOF, FX.DOF_SWITCH, 'Blurs what is nearer or farther than the focus.' },
            { 'grade', 'COLOUR', FX.GRADE, FX.GRADE_SWITCH, 'The colour grade: saturation, contrast, brightness, warmth and hue.' },
        }) do
            local sw = group[4]
            local open, hy
            y, open, hy = part(dl, group[1], x, y, w, group[2], S(G.SWITCH_W) + S(4))
            local on = FX.switched(sw)
            local turned, flipped = G.switch(dl, '##vc_sw_' .. sw.key, x + w - S(G.SWITCH_W), hy, on, enabled, enabled and group[5] or FX_OFF)
            if flipped then FX.turn(sw, turned) end
            if open then
                for _, row in ipairs(group[3]) do
                    fx_row(dl, x, y + S(ROW) / 2, w, row, sw, enabled, on)
                    y = y + S(ROW)
                end
            end
        end

        local open
        y, open = part(dl, 'gfx', x, y, w, 'EFFECTS')
        if open then
            for _, row in ipairs(FX.GFX) do
                gfx_row(dl, x, y + S(ROW) / 2, w, row, enabled, d3d12)
                y = y + S(ROW)
            end
        end
        return y
    end

    ---------------------------------------------------------------------------
    -- Pose: any of your race's animations played on your character, on this screen alone; which way it faces; and the
    -- clips you starred
    ---------------------------------------------------------------------------

    local ANIM_OFF = "Animations can't be played in this client, or your character isn't there yet."

    local function anim_pick(list, cat, entry)
        st.anim_cat, st.anim_entry, st.anim_stem, st.anim_clips_for = cat, entry, '', nil
        st.anim_loaded = false -- (asked again next frame: its clips are listed from then, however fast its files came)
        C.A.pick(cat > 0 and list[cat][entry + 1] or nil)
    end

    -- the Clip list: Game's own, then the picked animation's clips; made again as its files load and every 2 s (the
    -- race's own are what the character has loaded, which the game changes: a weapon drawn, an emote)
    local function clip_options(now)
        local A = C.A
        local key = st.anim_cat .. ':' .. st.anim_entry .. ':' .. tostring(st.anim_loaded) .. ':' .. math.floor(now / 2)
        if st.anim_clips_for ~= key or st.anim_clips == nil then
            local options = { { '', st.anim_loaded and "Game's own" or 'Loading...' } }
            local found = false
            if st.anim_loaded then
                for _, clip in ipairs(A.clips()) do
                    options[#options + 1] = { clip[1], clip[2] }
                    found = found or clip[1] == st.anim_stem
                end
            end
            -- (the one playing stays in the list while it plays, whatever the list is now)
            if st.anim_stem ~= '' and not found then
                if A.playing() then
                    options[#options + 1] = { st.anim_stem, st.anim_stem }
                else
                    st.anim_stem = ''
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

    local function page_pose(dl, x, y, w, ctx)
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
        local picked, moved = G.select(dl, '##vc_an_cat', cx, cy, cw, st.anim_cats, st.anim_cat, usable)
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
        picked, moved = G.select(dl, '##vc_an_entry', cx, cy, cw, st.anim_entries, st.anim_entry, usable and st.anim_cat > 0)
        if moved and usable then anim_pick(list, st.anim_cat, picked) end
        y = y + S(ROW)

        -- Clip: picked, it plays. After it: play or pause, Loop, Stop, and the star
        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.person, 'Clip', now ~= nil, usable, "The clip to play. Game's own puts your character back as the game has it.", S(LBL))
        local tools_w = S(G.TOOL_W) * 4 + S(6)
        local clips = usable and clip_options(ctx.now) or { { '', "Game's own" } }
        picked, moved = G.select(dl, '##vc_an_clip', cx, cy, cw - tools_w, clips, now ~= nil and now.stem or st.anim_stem, usable and st.anim_loaded)
        if moved and usable then
            st.anim_stem, st.anim_clips_for = picked, nil
            if picked == '' then A.stop() else A.play(picked, st.anim_loop, st.anim_speed) end
        end
        local bx = x + w - S(G.TOOL_W) * 4
        local running = now ~= nil and not now.paused
        if G.tool(dl, '##vc_an_play', bx, cy, running and CP.pause or CP.play, running, usable and st.anim_stem ~= '', 'Play or pause the clip') then
            if now == nil then A.play(st.anim_stem, st.anim_loop, st.anim_speed) else A.pause(not now.paused) end
        end
        bx = bx + S(G.TOOL_W)
        if G.tool(dl, '##vc_an_loop', bx, cy, CP.loop, st.anim_loop, usable, 'Loop: the clip plays over and over. Off, it plays once.') then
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
                local label = st.anim_stem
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
        local last, at = 1, 0
        if now ~= nil and now.rate > 0 then
            last = math.max(1, math.ceil(now.frames / now.rate - 0.001) - 1)
            at = math.max(0, math.min(last, math.floor(now.frame / now.rate + 0.001)))
        end
        G.label(dl, x, cy, CP.film, 'Frame', now ~= nil and now.paused, usable, 'The frame shown. Dragging it pauses the clip there.', S(LBL))
        local value, changed, _, reset = G.slider(dl, '##vc_an_frame', cx, cy, cw, at, 0, last,
            { step = 1, text = now ~= nil and (at .. '/' .. last) or '-', enabled = now ~= nil, reset = now ~= nil and at > 0, reset_tip = 'The first frame' })
        if now ~= nil and (changed or reset) then A.frame((reset and 0 or value) * now.rate) end
        y = y + S(ROW)

        cy = y + S(ROW) / 2
        G.label(dl, x, cy, CP.gauge, 'Speed', false, usable, 'How fast the clip plays: 1 is the game\'s own speed.', S(LBL))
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
    -- Path: the keyframe sequencer. Its transport, its switches, the timeline, the selected key, and the sequences
    ---------------------------------------------------------------------------

    local TL_RULER, TL_LANE = 18, 44

    local function view_span(seq)
        local length = SQ.duration(seq)
        return math.max(8, length + math.max(2, length * 0.2), st.head + 2)
    end

    local function finish_drag(seq)
        local drag = st.drag
        st.drag = nil
        st.scrub = false
        if drag ~= nil and drag.kind == 'key' then
            local key = seq.keys[drag.index]
            SQ.sort_keys(seq)
            st.selected = SQ.index_of(seq, key)
            SQ.touch()
            SQ.save()
        end
    end
    V.finish_drag = finish_drag

    local function fmt_time(t, step)
        if t >= 60 then return string.format('%d:%02d', math.floor(t / 60), math.floor(t % 60)) end
        return string.format(step < 1 and '%.1fs' or '%gs', t)
    end

    local function draw_timeline(dl, x0, y0, width, seq)
        local ruler, lane = S(TL_RULER), S(TL_LANE)
        local height = ruler + lane
        imgui.SetCursorScreenPos({ x0, y0 })
        imgui.InvisibleButton('##vc_timeline', { width, height })
        local hovered = imgui.IsItemHovered()
        local clicked = imgui.IsItemClicked(0)
        local mouse_x, mouse_y = imgui.GetMousePos()
        local free = shift_down()

        local drag = st.drag
        local span = drag ~= nil and drag.span or view_span(seq)
        local left, right = x0 + S(12), x0 + width - S(12)
        local function px(t) return left + t / span * (right - left) end
        local function tm(x) return (x - left) / (right - left) * span end
        local keys = seq.keys
        local lane_top = y0 + ruler
        local cy = lane_top + lane / 2 - S(4)

        -- the key under the mouse
        local over = 0
        if hovered and drag == nil then
            local best = S(9)
            for i, k in ipairs(keys) do
                local d = math.abs(mouse_x - px(k.t))
                if d <= best and mouse_y >= lane_top - S(4) then best, over = d, i end
            end
        end

        -- a press: a key (selected, and dragged; twice, the camera goes there), or the playhead (the ruler, or the lane
        -- between keys)
        if clicked then
            if over > 0 then
                st.selected = over
                st.drag = { kind = 'key', index = over, span = span, offset = px(keys[over].t) - mouse_x }
                drag = st.drag
                if imgui.IsMouseDoubleClicked(0) then SQ.go_to(keys[over]) end
            else
                SQ.stop()
                TL.orbit_stop()
                st.head = SQ.snap_time(clamp(tm(mouse_x), 0, span), free)
                st.scrub = true
                st.drag = { kind = 'head', span = span, offset = 0 }
                drag = st.drag
            end
        end
        if drag ~= nil then
            if imgui.IsMouseDown(0) then
                local t = SQ.snap_time(clamp(tm(mouse_x + drag.offset), 0, drag.span), free)
                if drag.kind == 'head' then
                    st.head = t
                elseif keys[drag.index] ~= nil then
                    keys[drag.index].t = t
                    SQ.touch()
                end
            else
                finish_drag(seq)
                drag = nil
            end
        end

        -- the ruler and the lane
        dl:AddRectFilled({ x0, y0 }, { x0 + width, y0 + height }, u32(P.well), S(8))
        dl:AddRectFilled({ x0, y0 }, { x0 + width, y0 + ruler }, u32(P.card, 0.9), S(8), 3) -- (3: the top corners)
        dl:AddRect({ x0, y0 }, { x0 + width, y0 + height }, u32(P.line), S(8), 15, 1)
        dl:PushClipRect({ x0, y0 }, { x0 + width, y0 + height }, true)

        -- the grid: a tick at every 0.25 s while they're far enough apart, taller at each whole second
        if (right - left) * SQ.SNAP / span >= S(5) then
            for i = 0, math.floor(span / SQ.SNAP) do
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
        for i = 0, math.floor(span / step) do
            local t = i * step
            local x = px(t)
            dl:AddLine({ x, y0 + S(7) }, { x, lane_top }, u32(P.dim, 0.7), 1)
            dl:AddLine({ x, lane_top }, { x, y0 + height }, u32(P.line, 0.8), 1)
            U.text(dl, x + S(3), y0 + S(2), fmt_time(t, step), P.dim, F.text, T.tiny - 1)
        end
        dl:AddLine({ left, cy }, { right, cy }, u32(P.line), 1)

        -- where a press would put the playhead
        if hovered and drag == nil and over == 0 then
            local gx = px(SQ.snap_time(clamp(tm(mouse_x), 0, span), free))
            dl:AddLine({ gx, lane_top }, { gx, y0 + height }, u32(P.accent, 0.35), 1)
        end

        -- the path between keys, then the keys
        for i = 1, #keys - 1 do
            dl:AddLine({ px(keys[i].t), cy }, { px(keys[i + 1].t), cy }, u32(P.accent, 0.55), S(3))
        end
        for i, k in ipairs(keys) do
            local x = px(k.t)
            local r = S(i == st.selected and 7.5 or 6)
            local colour = i == st.selected and P.gold or (i == over and P.cyan or P.accent2)
            local a, b, c, d = { x, cy - r }, { x + r, cy }, { x, cy + r }, { x - r, cy }
            dl:AddQuadFilled(a, b, c, d, u32(colour))
            dl:AddQuad(a, b, c, d, u32(P.ink), 1.5)
            local label = tostring(i)
            local lw = U.measure(label, F.text, T.tiny - 1)
            U.text(dl, x - lw / 2, cy + r + S(1), label, P.dim, F.text, T.tiny - 1)
        end

        -- the playhead, and its time while it (or a key) is dragged
        local hx = px(st.head)
        local colour = u32(st.playing and P.ok or P.gold)
        dl:AddLine({ hx, y0 }, { hx, y0 + height }, colour, 2)
        dl:AddTriangleFilled({ hx - S(5), y0 }, { hx + S(5), y0 }, { hx, y0 + S(8) }, colour)
        if st.drag ~= nil then
            local t = st.drag.kind == 'head' and st.head or (keys[st.drag.index] and keys[st.drag.index].t)
            if t ~= nil then
                local label = string.format('%.2f s', t)
                local lw = U.measure(label, F.semi, T.tiny) + S(10)
                local bx = clamp(px(t) - lw / 2, x0 + S(2), x0 + width - lw - S(2))
                dl:AddRectFilled({ bx, y0 + S(2) }, { bx + lw, y0 + S(16) }, u32(P.gold), S(4))
                U.text_center(dl, bx, y0 + S(9), lw, label, P.ink, F.semi, T.tiny)
            end
        end
        dl:PopClipRect()

        if over > 0 then
            local k = keys[over]
            G.tip(string.format('Key %d at %.2f s\nX %.1f  Y %.1f  Z %.1f  yaw %.0f\194\176  tilt %.0f\194\176%s\nDrag to retime; double-click to go there.',
                over, k.t, k.x, k.y, k.z, math.deg(k.yaw), math.deg(k.tilt), type(k.fov) == 'number' and string.format('  FOV %.1f\194\176', k.fov) or ''))
        end
        return y0 + height
    end

    -- the selected key: which, when, and Go to, Set to camera and Delete
    local function draw_key(dl, x, y, w, seq, cs)
        local n = #seq.keys
        if n == 0 then return caption(dl, x, y, w, 'No keys yet: fly somewhere and press Add key.') end
        local cy = y + S(ROW) / 2
        st.selected = clamp(st.selected, 1, n)
        local key = seq.keys[st.selected]
        U.text_mid(dl, x + S(2), cy, 'KEY', P.faint, F.semi, T.tiny)
        local step = G.stepper(dl, '##vc_key', x + S(30), cy, string.format('%d / %d', st.selected, n), true, S(86))
        if step ~= 0 then
            st.selected = step < 0 and (st.selected > 1 and st.selected - 1 or n) or (st.selected < n and st.selected + 1 or 1)
            key = seq.keys[st.selected]
        end
        -- when: dragged or typed
        local fx = x + S(30) + S(86) + S(8)
        st.key_time[1] = key.t
        imgui.SetCursorScreenPos({ fx, cy - S(11) })
        imgui.SetNextItemWidth(S(76))
        imgui.PushStyleVar(11, { S(8), S(4) }) -- FramePadding
        imgui.PushStyleVar(12, S(7)) -- FrameRounding
        local ok, changed = pcall(U.with_font, F.text, T.small, imgui.DragFloat, '##vc_keytime', st.key_time, 0.01, 0, 3600, '%.2f s')
        local done = imgui.IsItemDeactivatedAfterEdit()
        imgui.PopStyleVar(2)
        if ok and changed then
            key.t = math.max(0, st.key_time[1])
            SQ.touch()
        end
        if done then
            SQ.sort_keys(seq)
            st.selected = SQ.index_of(seq, key)
            SQ.touch()
            SQ.save()
        end
        local bx = x + w - S(G.TOOL_W)
        if G.tool(dl, '##vc_key_del', bx, cy, CP.trash, false, true, 'Delete this key') then
            table.remove(seq.keys, st.selected)
            st.selected = clamp(st.selected, 1, math.max(1, #seq.keys))
            SQ.touch()
            SQ.save()
            return y + S(ROW)
        end
        bx = bx - S(G.TOOL_W)
        if G.tool(dl, '##vc_key_set', bx, cy, CP.camera, false, cs.have == true, 'Set to camera: this key to where the camera is') then
            if SQ.record(seq, key) then
                SQ.touch()
                SQ.save()
                C.say(string.format('Key %d set to where the camera is.', st.selected))
            end
        end
        bx = bx - S(G.TOOL_W)
        if G.tool(dl, '##vc_key_go', bx, cy, CP.locate, false, cs.have == true, 'Go to: the camera to this key') then SQ.go_to(key) end
        return y + S(ROW)
    end

    local function page_path(dl, x, y, w, ctx)
        local cs = ctx.cs
        local seq, index = SQ.current()
        local cx, cw = x + S(LBL), w - S(LBL)

        -- the transport: Play (Stop while it plays), Rewind, Add key, and where the playhead is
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
        local pressed, bw = G.button(dl, '##vc_rewind', bx, cy, '', CP.rewind, 'plain', nil, true, 'Back to the start')
        if pressed then SQ.rewind() end
        bx = bx + bw + S(6)
        pressed, bw = G.button(dl, '##vc_addkey', bx, cy, 'Add key', CP.pin, 'ghost', P.accent, true, 'Records a key where the camera is, at the playhead (/photo key)')
        if pressed then SQ.add_key() end
        local total = string.format(' / %.2f s', SQ.duration(seq))
        local total_w = U.measure(total, F.text, T.small)
        local head = string.format('%.2f', st.head)
        U.text_mid(dl, x + w - total_w, cy, total, P.dim, F.text, T.small)
        U.text_mid(dl, x + w - total_w - U.measure(head, F.semi, T.body), cy, head, st.playing and P.ok or P.text, F.semi, T.body)
        y = y + S(ROW) + S(2)

        -- the sequence's switches, and its name at their right
        cy = y + S(ROW) / 2
        local smooth = seq.mode ~= 'linear'
        bx = x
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
        if tool('lens', CP.lens, seq.lens, SQ.true_zoom(), 'Zoom keys: each key records the field of view too, and the path zooms between them. Needs Use true zoom.') then
            seq.lens = not seq.lens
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
        local name = SQ.name(seq, index)
        local room = x + w - bx - S(6)
        if room > S(40) then
            local shown = U.fit(name, F.text, T.tiny, room)
            U.text_mid(dl, x + w - U.measure(shown, F.text, T.tiny), cy, shown, P.faint, F.text, T.tiny)
        end
        y = y + S(ROW) + S(2)

        y = draw_timeline(dl, x, y, w, seq) + S(4)
        y = draw_key(dl, x, y, w, seq, cs)

        local open
        y, open = part(dl, 'sequence', x, y, w, 'SEQUENCE')
        if open then
            -- which one: picked, it's the one shown and played; New, and Delete (pressed twice)
            cy = y + S(ROW) / 2
            G.label(dl, x, cy, CP.folder, 'Sequence', true, true, 'The path shown and played. They are saved as they change (/photo seq <number or name>).', S(LBL))
            local list = SQ.sequences()
            local options = {}
            for i, s in ipairs(list) do options[i] = { i, SQ.name(s, i) } end
            local tools_w = S(G.TOOL_W) * 2 + S(4)
            local picked, moved = G.select(dl, '##vc_seq', cx, cy, cw - tools_w, options, index)
            if moved then SQ.pick(picked) end
            if G.tool(dl, '##vc_seq_new', x + w - S(G.TOOL_W) * 2, cy, CP.plus, false, true, 'A new, empty sequence') then
                list[#list + 1] = SQ.new_sequence('Sequence ' .. (#list + 1))
                SQ.pick(#list)
                SQ.touch()
            end
            local sure = ctx.now < st.confirm_delete
            if G.tool(dl, '##vc_seq_del', x + w - S(G.TOOL_W), cy, sure and CP.check or CP.trash, sure, true,
                sure and 'Sure? Press again to delete it.' or 'Deletes this sequence and its keys. Press twice.') then
                if sure then
                    table.remove(list, index)
                    st.confirm_delete = 0
                    SQ.pick(clamp(index, 1, math.max(1, #list)))
                    SQ.touch()
                    return y + S(ROW)
                else
                    st.confirm_delete = ctx.now + 3
                end
            end
            y = y + S(ROW)

            cy = y + S(ROW) / 2
            G.label(dl, x, cy, CP.pen, 'Name', true, true, nil, S(LBL))
            if st.name_for ~= seq then st.name_buf[1], st.name_for = seq.name, seq end
            imgui.SetCursorScreenPos({ cx, cy - S(11) })
            local renamed, _, _, left = G.field('##vc_seq_name', 'Name', st.name_buf, cw, T.small, 64)
            if renamed then seq.name = st.name_buf[1] end
            if left then SQ.save() end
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

            cy = y + S(ROW) / 2
            G.label(dl, x, cy, CP.pin, 'Key gap', true, true, 'How far the playhead moves on after Add key, so the next key lands later.', S(LBL))
            local by = G.stepper(dl, '##vc_gap', cx, cy, string.format('%g s', seq.spacing), true)
            if by ~= 0 then
                seq.spacing = clamp(math.floor((seq.spacing + by * SQ.SNAP) / SQ.SNAP + 0.5) * SQ.SNAP, SQ.SNAP, 60)
                SQ.save()
            end
            y = y + S(ROW)
        end
        return y
    end

    ---------------------------------------------------------------------------
    -- Setup: the window, the shutter, the keys
    ---------------------------------------------------------------------------

    local TIMERS = { { 0, 'Off' }, { 3, '3 s' }, { 5, '5 s' }, { 10, '10 s' } }
    local KEYS = {
        { { 'W', 'A', 'S', 'D' }, 'Fly forward, left, back and right' },
        { { 'E', 'Space' }, 'Up' },
        { { 'Q', 'C' }, 'Down' },
        { { 'Shift' }, 'Four times as fast' },
        { { 'Drag' }, 'Look, with either mouse button; the wheel sets the speed' },
        { { 'V' }, 'First person: hides your character' },
        { { 'Esc' }, 'This window again, once it is hidden' },
        { { 'F11' }, 'Hides the interface, this window too' },
    }
    local BINDS = {
        { 'key_add', 'Record key', 'Records a key of the path where the camera is.' },
        { 'key_play', 'Play key', 'Plays the path, or stops it.' },
        { 'key_shot', 'Shutter key', 'Takes a photo.' },
    }

    local function page_setup(dl, x, y, w, ctx)
        local cx, cw = x + S(LBL), w - S(LBL)
        local open, cy
        y, open = part(dl, 'window', x, y, w, 'WINDOW')
        if open then
            cy = y + S(ROW) / 2
            G.label(dl, x, cy, CP.palette, 'Theme', true, true, nil, S(LBL))
            local options = {}
            for i, theme in ipairs(U.THEMES) do options[i] = { theme.id, theme.name } end
            local picked, moved = G.select(dl, '##vc_theme', cx, cy, math.min(S(160), cw), options, cfg.theme)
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
            local on, turned = cell(dl, '##vc_dim', x, cy, w / 2, CP.eye, 'Fade when idle', cfg.dim ~= false, true,
                'While the camera is on, the window fades when the pointer is off it, out of the picture\'s way.')
            if turned then
                cfg.dim = on
                C.keep()
            end
            y = y + S(ROW)
        end

        y, open = part(dl, 'shutter', x, y, w, 'SHUTTER')
        if open then
            cy = y + S(ROW) / 2
            G.label(dl, x, cy, CP.stopwatch, 'Timer', (tonumber(cfg.shot.timer) or 0) > 0, true, 'A countdown before the photo is taken. The shutter again cancels it.', S(LBL))
            local pick = G.chips(dl, '##vc_timer', cx, cy, cw, TIMERS, tonumber(cfg.shot.timer) or 0)
            if pick ~= nil then
                cfg.shot.timer = pick
                C.keep()
            end
            y = y + S(ROW)
            cy = y + S(ROW) / 2
            local on, turned = cell(dl, '##vc_clean', x, cy, w / 2, CP.image, 'Clean shot', cfg.shot.clean ~= false, true,
                'Hides the interface for the photo, as F11 does. Off, the game\'s interface is in it; VanaCam\'s window never is.')
            if turned then
                cfg.shot.clean = on
                C.keep()
            end
            y = y + S(ROW)
        end

        y, open = part(dl, 'keys', x, y, w, 'KEYS')
        if open then
            -- the binds that exist while the camera is on: a key's name as /bind takes it, or off
            for _, b in ipairs(BINDS) do
                cy = y + S(ROW) / 2
                G.label(dl, x, cy, CP.keyboard, b[2], SQ.key_setting(b[1]) ~= nil, true,
                    b[3] .. ' A key\'s name as /bind takes it (r, f9, numpad1...), or off. Only while the camera is on.', S(LBL))
                local buf = st.key_bufs[b[1]]
                if buf == nil then
                    buf = { tostring(cfg[b[1]] or 'off') }
                    st.key_bufs[b[1]] = buf
                end
                imgui.SetCursorScreenPos({ cx, cy - S(11) })
                local _, active, _, left = G.field('##vc_bind_' .. b[1], 'off', buf, S(90), T.small, 16)
                if left then
                    local text = (buf[1] or ''):lower():gsub('%s', '')
                    cfg[b[1]] = text ~= '' and text or 'off'
                    buf[1] = cfg[b[1]]
                    C.keep()
                    if st.binds_on then SQ.set_binds(true) end
                elseif not active and buf[1] ~= tostring(cfg[b[1]] or 'off') then
                    buf[1] = tostring(cfg[b[1]] or 'off')
                end
                y = y + S(ROW)
            end
            y = y + S(4)
            for _, item in ipairs(KEYS) do
                cy = y + S(11)
                local kx = x + S(2)
                for _, cap in ipairs(item[1]) do kx = kx + G.keycap(dl, kx, cy, cap) + S(3) end
                U.text_mid(dl, math.max(kx + S(6), x + S(LBL) + S(24)), cy, item[2], P.dim, F.text, T.tiny)
                y = y + S(22)
            end
        end
        return y
    end

    local PAGES = { camera = page_camera, scene = page_scene, look = page_look, pose = page_pose, path = page_path, setup = page_setup }

    -- the page's rows, from y down; returns where they end
    function V.page(id, dl, x, y, w, ctx)
        return (PAGES[id] or page_camera)(dl, x, y, w, ctx)
    end

    return V
end
