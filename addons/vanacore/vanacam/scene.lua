-- A sequence's scene: Save scene (the disk by the sequence, or Ctrl+S) keeps the Scene & Pose and Camera settings with the
-- picked sequence, and picking it with the camera on (or the camera coming on with it picked) puts them all back:
--   the picture: every /vana setting VanaCam has changed (depth of field, the colour grade and look, the effects, the sun
--     placed by hand, falling snow, rain, cloud speed, nameplates, far scenery, far effects), as fx.lua keeps them
--   the weather and the hour held on this screen, and your character's animation
--   the World and NPCs pages' switches (grass round the camera, Hide UI on play, Recorded NPCs: the NPCs are the zone's, not the
--     sequence's)
--   the camera: its speed, Floaty and its lag, the field of view (with Use true zoom), Orbit's settings, the guides and
--     the shutter's
-- Kept in the sequence (sequences.json) as `scene`.
return function (C)
    local camera = vana.camera
    local cfg, st = C.cfg, C.st
    local SN = {}

    local function copy(t)
        if type(t) ~= 'table' then return t end
        local out = {}
        for k, v in pairs(t) do out[k] = copy(v) end
        return out
    end

    function SN.capture()
        local FX, SQ, TR, W, T = C.FX, C.SQ, C.TR, C.W, C.T
        local cs = camera.state()
        local anim = nil
        if C.A ~= nil and C.A.active() then anim = TR.capture('anim') end
        return {
            fx = FX.snapshot(),
            look = st.look,
            weather = W ~= nil and W.held() or -1,
            time = T ~= nil and T.held() or -1,
            anim = anim,
            grass = FX.grass_follows(),
            hide_ui = cfg.hide_ui == true,
            npcs_show = cfg.npcs_show ~= false,
            camera = { speed = cs.speed, float = cs.float == true, lag = st.lag_value or cs.lag,
                fov = SQ.true_zoom() and (st.fov_value or SQ.fov()) or nil },
            orbit = copy(cfg.orbit), guides = copy(cfg.guides), shot = copy(cfg.shot),
            at = os.time(),
        }
    end

    -- the picked sequence's scene, kept from what is set now
    function SN.save()
        local seq, index = C.SQ.current()
        if type(seq) ~= 'table' then return false end
        seq.scene = SN.capture()
        C.SQ.save()
        st.scene_seq = seq -- (it's this one's already: picking it again doesn't put it back over itself)
        C.say('Scene saved with ' .. C.SQ.name(seq, index) .. '.')
        return true
    end

    function SN.has(seq) return type(seq) == 'table' and type(seq.scene) == 'table' end

    -- a scene put on, with the camera on (its picture settings are for the camera only, and go when it goes off)
    function SN.apply(seq)
        if not SN.has(seq) or not camera.state().on then return false end
        local s = seq.scene
        local FX, SQ, TR = C.FX, C.SQ, C.TR
        -- (the weather first: picking one lets go of rain or snow kept out, which the scene may have)
        if C.W ~= nil then
            local id = tonumber(s.weather) or -1
            if id ~= (C.W.held() or -1) then C.set_weather(id >= 0 and id or nil, true) end
        end
        if type(s.fx) == 'table' then FX.apply_snapshot(s.fx) end
        st.look = s.look
        if C.T ~= nil then
            local minute = tonumber(s.time) or -1
            if minute ~= (C.T.held() or -1) then C.set_daytime(minute >= 0 and minute or nil, true) end
        end
        if C.A ~= nil then
            if type(s.anim) == 'table' and (s.anim.stem or '') ~= '' then
                TR.go_to(seq, 'anim', s.anim)
            elseif C.A.active() then
                C.anim_off()
            end
        end
        if s.grass ~= nil and s.grass ~= FX.grass_follows() then FX.set_grass(s.grass) end
        if s.hide_ui ~= nil then cfg.hide_ui = s.hide_ui end
        if s.npcs_show ~= nil then cfg.npcs_show = s.npcs_show end
        local c = s.camera
        if type(c) == 'table' then
            if tonumber(c.speed) then camera.speed(tonumber(c.speed)) end
            if c.float ~= nil and c.float ~= (camera.state().float == true) then camera.float(c.float) end
            if tonumber(c.lag) then
                camera.preview('freecam.lag', tonumber(c.lag))
                vana.config.set('camera', 'freecam.lag', string.format('%.2f', tonumber(c.lag)))
            end
            if tonumber(c.fov) then
                SQ.use_true_zoom()
                camera.preview('fov', tonumber(c.fov))
                vana.config.set('camera', 'fov', string.format('%.1f', tonumber(c.fov)))
            end
        end
        for _, key in ipairs({ 'orbit', 'guides', 'shot' }) do
            if type(s[key]) == 'table' then cfg[key] = copy(s[key]) end
        end
        C.keep()
        return true
    end

    -- each frame: the picked sequence's scene put on when another is picked with the camera on, or the camera comes on
    function SN.update(on)
        if not on then
            st.scene_seq = nil
            return
        end
        local ok, seq = pcall(C.SQ.current)
        if not ok or seq == st.scene_seq then return end
        st.scene_seq = seq
        if SN.has(seq) then
            local done, err = pcall(SN.apply, seq)
            if not done then C.fail('scene', err) end
        end
    end

    return SN
end
