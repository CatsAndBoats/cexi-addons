-- Lock-on: a point of the world the camera looks at while a sequence plays (and while its playhead is dragged). The path's keys
-- still move the camera; only where it looks is the lock-on's, and each key keeps its own rotation for when it's off.
-- Placed where your character stands, then moved from there. Kept in the picked sequence as `lock`, so it belongs to that
-- sequence's zone: { on, x, y, z = where it was placed (as vana.game.entity has it: z the feet's height, up is smaller),
-- dx, dy = yalms across the ground from there, up = yalms above it }. The Lock-on track's keys (tracks.lua) move it as the
-- sequence plays: each is a point of the world, so placing it again leaves them where they are.
return function (C)
    local st = C.st
    local K = {}

    K.REACH = 25                 -- X and Y: the most from where it was placed
    K.UP = 1                     -- Height as it's placed: a character's middle
    K.LOW, K.HIGH = -10, 20

    -- A path that passes over the target, or right by it, would whip the camera round in a frame. There the way it looks
    -- is a mean over this many seconds each side, so it swings round instead: whole within NEAR yalms across the ground of
    -- it, none past FAR.
    local WINDOW, STEP = 0.5, 1 / 60
    local NEAR, FAR = 1, 3

    local function current()
        local ok, seq = pcall(C.SQ.current)
        return ok and type(seq) == 'table' and seq or nil
    end

    -- the sequence's lock-on, if it has been placed
    function K.get(seq)
        seq = seq or current()
        return seq ~= nil and type(seq.lock) == 'table' and seq.lock or nil
    end

    -- what a file can lack
    function K.fix(seq)
        local l = seq.lock
        if l == nil then return end
        if type(l) ~= 'table' or type(l.x) ~= 'number' or type(l.y) ~= 'number' or type(l.z) ~= 'number' then
            seq.lock = nil
            return
        end
        l.on = l.on == true
        l.dx, l.dy, l.up = tonumber(l.dx) or 0, tonumber(l.dy) or 0, tonumber(l.up) or K.UP
    end

    -- placed where your character is, and on
    function K.place()
        local seq, e = current(), C.me()
        if seq == nil or type(e) ~= 'table' or e.x == nil or e.y == nil or e.z == nil then
            C.say("Your character isn't in the world yet.")
            return false
        end
        seq.lock = { on = true, x = e.x, y = e.y, z = e.z, dx = 0, dy = 0, up = K.UP }
        C.SQ.claim(seq)
        C.SQ.save()
        return true
    end

    function K.set(on)
        local l = K.get()
        if l == nil then return on and K.place() end
        l.on = on == true
        C.SQ.save()
        return true
    end

    -- where it is now, as the track's keys have it (x, y, and z the point's own height); nil and why with none on
    function K.now()
        local l = K.get()
        if l == nil then return nil, 'Place the lock-on first (Camera, Lock-on).' end
        if not l.on then return nil, 'Turn Lock-on on first (Camera, Lock-on).' end
        return { x = l.x + l.dx, y = l.y + l.dy, z = l.z - l.up }
    end

    -- moved to a key's point, or to one between two. Past a slider's end, it counts as placed there.
    function K.move(seq, x, y, z)
        local l = K.get(seq)
        if l == nil then return end
        l.dx, l.dy, l.up = x - l.x, y - l.y, l.z - z
        if math.abs(l.dx) > K.REACH or math.abs(l.dy) > K.REACH then l.x, l.y, l.dx, l.dy = x, y, 0, 0 end
        if l.up < K.LOW or l.up > K.HIGH then l.z, l.up = z + K.UP, K.UP end
    end

    -- the point, in the camera's x, height and z; nil with none on. `at`: where the track's keys have it at that time, if it
    -- has any and is on.
    function K.point(seq, at)
        local l = K.get(seq)
        if l == nil or not l.on then return nil end
        local track = at ~= nil and seq.tracks.lock or nil
        if track ~= nil and track.on and #track.keys > 0 then
            local p = C.TR.sample(seq, 'lock', at)
            return p.x, p.z, p.y
        end
        return l.x + l.dx, l.z - l.up, l.y + l.dy
    end

    ---------------------------------------------------------------------------
    -- Playing: the way the camera looks at `at` seconds of the path
    ---------------------------------------------------------------------------

    -- the turn from one yaw to the next, the short way round. A half turn, which is either way, is always the same way.
    local function turn(d) return (d + math.pi - 0.05) % (2 * math.pi) - math.pi + 0.05 end

    -- from a place of the camera's to the point: yaw, tilt, and how far across the ground; nil straight over it
    local function look(tx, ty, tz, x, y, z)
        local dx, dz = tx - x, tz - z
        local r = math.sqrt(dx * dx + dz * dz)
        if r < 0.001 then return nil end
        return math.atan2(dz, dx), math.atan2(y - ty, r), r
    end

    -- (x, y, z, yaw, tilt: the path's own there; length: the sequence's, seconds.) Worked out from the keys alone, so a dragged playhead shows what playing does.
    function K.aim(seq, at, x, y, z, yaw, tilt, length)
        local tx, ty, tz = K.point(seq, at)
        if tx == nil then return yaw, tilt end
        local cyaw, ctilt = look(tx, ty, tz, x, y, z)
        local w = math.min(WINDOW, at, length - at)
        if w <= 0 then return cyaw or yaw, ctilt or tilt end

        local total, sum_yaw, sum_tilt, close = 0, 0, 0, 0
        local before, run, centre = nil, 0, nil
        local function follow(a)
            if before ~= nil then run = run + turn(a - before) else run = a end
            before = a
        end
        local function add(t, a, b, r)
            if a == nil then return end
            follow(a)
            local u = (t - at) / w
            local k = (1 - u * u) ^ 2
            total, sum_yaw, sum_tilt = total + k, sum_yaw + k * run, sum_tilt + k * b
            close = math.max(close, k * math.max(0, math.min(1, (FAR - r) / (FAR - NEAR))))
        end
        local passed = false
        for i = math.ceil((at - w) / STEP), math.floor((at + w) / STEP) do
            local t = i * STEP
            if not passed and t >= at then
                passed = true
                -- (where it is now: followed for its turns, and not in the mean, which it would jolt as it passes the point)
                if cyaw ~= nil then
                    follow(cyaw)
                    centre = run
                end
            end
            local sx, sy, sz = C.SQ.sample(seq, t)
            local px, py, pz = K.point(seq, t)
            add(t, look(px, py, pz, sx, sy, sz))
        end
        if total <= 0 then return cyaw or yaw, ctilt or tilt end
        local myaw, mtilt = sum_yaw / total, sum_tilt / total
        if centre == nil then
            if cyaw ~= nil then return cyaw, ctilt end
            return myaw, mtilt
        end
        return centre + (myaw - centre) * close, ctilt + (mtilt - ctilt) * close
    end

    ---------------------------------------------------------------------------
    -- The marker: a ball at the point, over everything, or (Occlude) cut by the floors and walls in front of it. Not while a
    -- sequence plays, and (VanaCam's drawing being left out of it) never in a photo.
    ---------------------------------------------------------------------------

    -- lit from the upper left: discs, each a little smaller, lighter and nearer the light. { size, shift, white, alpha }
    local DISCS = { { 1.06, 0, 1, 0.8 }, { 1, 0, 0, 1 } }
    for i = 1, 5 do DISCS[#DISCS + 1] = { 1 - 0.16 * i, 0.06 * i, 0.15 * i, 0.35 } end

    -- whether there's one to draw: with the camera on, or with its page up
    function K.marked(cs, paged)
        if st.playing or not (cs.on or paged) or K.point() == nil or C.me() == nil then return false end
        if vana.game.zoning ~= nil and vana.game.zoning() then return false end
        return vana.world ~= nil and vana.world.to_screen ~= nil
    end

    -- Occlude's discs: boxes VanaCore draws in the world, where its own depth cuts them by the pixel
    local BOX = 64
    local boxes, boxes_for = nil, nil

    function K.clear()
        if boxes == nil then return end
        for _, box in ipairs(boxes) do box:destroy() end
        boxes = nil
    end

    local function draw_in_world(x, y, h, r)
        local U = C.U
        if boxes ~= nil and boxes_for ~= U.P.accent then K.clear() end -- (another theme)
        local fresh = boxes == nil
        if fresh then boxes, boxes_for = {}, U.P.accent end
        for i, d in ipairs(DISCS) do
            local how = { x = -r * d[2], y = -r * d[2], scale = 2 * r * d[1] / BOX, pivot = 'center', walls = true }
            if fresh then
                boxes[i] = vana.ui.rect({ width = BOX, height = BOX, radius = BOX / 2,
                    color = U.mix(U.P.accent, '#FFFFFF', d[3]) .. string.format('%02X', math.floor(d[4] * 255)) })
                vana.world.place(boxes[i], x, y, h, how)
            else
                how.at = { x = x, y = y, z = h }
                vana.world.update(boxes[i], how)
            end
        end
    end

    -- (gw, gh: ImGui's whole screen; vana.world has its points in vana.ui's)
    function K.draw(gw, gh)
        local x, h, y = K.point()
        local w, sh = vana.ui.screen()
        local sx, sy
        if x ~= nil and (w or 0) > 0 and (sh or 0) > 0 then sx, sy = vana.world.to_screen(x, y, h) end
        if sx == nil then return K.clear() end
        -- a ball a quarter of a yalm in radius: as wide on the screen as the widest of three such offsets
        local r = 0
        for _, o in ipairs({ { 0.25, 0, 0 }, { 0, 0.25, 0 }, { 0, 0, 0.25 } }) do
            local ox, oy = vana.world.to_screen(x + o[1], y + o[2], h - o[3])
            if ox ~= nil then r = math.max(r, math.sqrt((ox - sx) ^ 2 + (oy - sy) ^ 2)) end
        end
        local U = C.U
        r = math.max(U.S(5), math.min(U.S(60), r))
        if C.cfg.lock_occlude then return draw_in_world(x, y, h, r) end
        K.clear()
        local fx, fy = gw / w, gh / sh
        sx, sy, r = sx * fx, sy * fy, r * fy
        local dl = vana.imgui.GetBackgroundDrawList()
        for _, d in ipairs(DISCS) do
            dl:AddCircleFilled({ sx - r * d[2], sy - r * d[2] }, r * d[1], U.u32(U.mix(U.P.accent, '#FFFFFF', d[3]), d[4]), 40)
        end
    end

    return K
end
