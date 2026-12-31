-- The camera paths: sequences of keys (where the camera is, where it looks, when), the curve through them, recording and
-- playing, and the keys that record and play while the free camera is on. No drawing: views.lua has the timeline.
--
-- Sequences are kept in settings\addons\vanacam\sequences.json: { current, sequences = { { name, mode, ends, loop,
-- keys = { { t, x, y, z, yaw, tilt, roll }... }, tracks = { ... } }... } }, the angles in radians; tracks are the
-- scene's (the field of view, the shadows, the weather, the hour, depth of field, the animation, commands: tracks.lua).
-- The freecam addon's file (settings\addons\freecam\sequences.json) is the same shape, and is taken over once, the first time
-- VanaCam runs. An older sequence's Zoom keys (a field of view on each key, lens on) become its FOV track.
--
-- A sequence belongs to the zone it was made in (its `zone`, the zone's id): the Sequencer lists only this zone's, and
-- remembers which of them was picked in each zone (`picked`, by zone). One from before that has no zone, and is listed in
-- every zone till a key is recorded into it, which gives it the zone it's recorded in.
return function (C)
    local camera = vana.camera
    local cfg, st = C.cfg, C.st
    local TR = C.TR
    local Q = {}

    local TWO_PI = 2 * math.pi
    local MIN_GAP = 0.01 -- seconds between two keys, at the least
    Q.SNAP = 0.25        -- the timeline's grid, seconds
    Q.FOV_DEFAULT = 57.5 -- the game's own field of view, degrees

    local store = vana.settings.register({ name = 'sequences', defaults = { current = 1, picked = {}, sequences = {}, imported = false } })
    local data = store.data
    Q.data = data

    local function clamp(v, lo, hi)
        if v < lo then return lo end
        if v > hi then return hi end
        return v
    end

    -- an angle in [-pi, pi)
    local function wrap(angle)
        return angle - TWO_PI * math.floor((angle + math.pi) / TWO_PI)
    end

    Q.CLIP_WAIT = 5 -- the seconds a sequence's end waits for its last clip's files

    local version = 0 -- bumped by every change to a sequence's keys or options: the curve is built again
    function Q.touch() version = version + 1 end
    TR.set_version(function () return version end)

    function Q.save()
        local ok, why = store:save()
        if not ok then C.fail('saving sequences.json', why) end
    end

    function Q.new_sequence(name)
        return TR.fix({ name = name, mode = 'spline', ends = true, loop = false, keys = {}, tracks = {} })
    end

    -- what a file can lack (an older one, a hand edit)
    local function fix(seq)
        if type(seq) ~= 'table' then return Q.new_sequence('Sequence') end
        if type(seq.keys) ~= 'table' then seq.keys = {} end
        if type(seq.name) ~= 'string' then seq.name = 'Sequence' end
        if seq.mode ~= 'linear' then seq.mode = 'spline' end
        if type(seq.ends) ~= 'boolean' then seq.ends = true end
        if type(seq.loop) ~= 'boolean' then seq.loop = false end
        seq.spacing = nil -- (an older VanaCam's Key gap)
        if seq.zone ~= nil and type(seq.zone) ~= 'number' then seq.zone = tonumber(seq.zone) end
        for i = #seq.keys, 1, -1 do
            local k = seq.keys[i]
            if type(k) ~= 'table' or type(k.t) ~= 'number' or type(k.x) ~= 'number' or type(k.y) ~= 'number'
                or type(k.z) ~= 'number' or type(k.yaw) ~= 'number' or type(k.tilt) ~= 'number' then
                table.remove(seq.keys, i)
            elseif type(k.roll) ~= 'number' then
                k.roll = 0 -- (a key from before the camera rolled)
            end
        end
        if C.LK ~= nil then C.LK.fix(seq) end
        return TR.fix(seq)
    end

    -- the freecam addon's sequences, once: VanaCam's own file has none yet
    local function import_old()
        if data.imported then return end
        data.imported = true
        local path = vana.paths.install .. '\\settings\\addons\\freecam\\sequences.json'
        if type(data.sequences) == 'table' and #data.sequences > 0 then return end
        local f = vana.fs.exists(path) and io.open(path, 'rb') or nil
        if f == nil then return end
        local text = f:read('*a')
        f:close()
        local old = vana.json.decode(text or '')
        -- (a game that ended with the freecam addon's camera on left its View & Effects changes in vanacore.ini, for
        -- that addon to put back at its next start: it won't start again, so they're VanaCam's to put back)
        if type(old) == 'table' and type(old.fx_restore) == 'table' and next(old.fx_restore) ~= nil and cfg.fx_restore == nil then
            cfg.fx_restore = old.fx_restore
            C.keep()
        end
        if type(old) == 'table' and type(old.sequences) == 'table' and #old.sequences > 0 then
            data.sequences, data.current = old.sequences, tonumber(old.current) or 1
            for _, name in ipairs({ 'hide_ui', 'snap', 'space_play' }) do
                if type(old[name]) == 'boolean' then cfg[name] = old[name] end
            end
            vana.log('vanacam: took over ' .. #old.sequences .. ' sequence(s) from the freecam addon')
        end
        Q.save()
    end

    ---------------------------------------------------------------------------
    -- The zone's sequences: data.sequences holds every zone's; the Sequencer, /vanacam seq and the picked index see only
    -- the ones of the zone the character is in (and those with no zone)
    ---------------------------------------------------------------------------

    local zone_now -- the character's zone, or the last one known while zoning (nil till there's been one)
    local function zone()
        if vana.game ~= nil and vana.game.self ~= nil then
            local _, id = vana.game.self()
            if id ~= nil then zone_now = id end
        end
        return zone_now
    end
    Q.zone = zone

    local function all()
        if type(data.sequences) ~= 'table' then data.sequences = {} end
        return data.sequences
    end

    -- nothing recorded in it, on the path or on a track
    local function empty(seq)
        if type(seq) ~= 'table' then return true end
        if type(seq.keys) == 'table' and #seq.keys > 0 then return false end
        if type(seq.tracks) == 'table' then
            for _, track in pairs(seq.tracks) do
                if type(track) == 'table' and type(track.keys) == 'table' and #track.keys > 0 then return false end
            end
        end
        return true
    end

    local shape = 0 -- bumped when sequences come or go, or a sequence gets a zone: the zone's list is made again
    local view = { list = nil, at = nil, zone = nil, shape = -1, n = -1 }

    -- the zone's sequences (one, new and empty, if it has none), and for each its place in data.sequences
    local function zone_list()
        local z = zone()
        local list = all()
        if view.list ~= nil and view.src == list and view.zone == z and view.shape == shape and view.n == #list then
            return view.list, view.at
        end
        local left = view.list ~= nil and view.zone ~= z
        if left then
            -- the zone changed: another zone's sequences with nothing in them (the one made for a zone that had none)
            -- aren't kept, and the playhead and selection start over on this zone's sequence
            local dropped = false
            for i = #list, 1, -1 do
                local s = list[i]
                if type(s) == 'table' and s.zone ~= nil and s.zone ~= z and s.lock == nil and empty(s) then
                    table.remove(list, i)
                    dropped = true
                end
            end
            if dropped then Q.save() end
            if st.playing or st.pending_play then Q.stop() end
            st.head, st.selected, st.sel_track, st.sel_tkey = 0, 1, nil, 1
            TR.reset()
        end
        local out, at = {}, {}
        for i, s in ipairs(list) do
            if type(s) ~= 'table' or s.zone == nil or s.zone == z then
                out[#out + 1] = s
                at[#out] = i
            end
        end
        if #out == 0 then
            local s = Q.new_sequence('Sequence 1')
            s.zone = z
            if z ~= nil then
                list[#list + 1] = s
                out[1], at[1] = s, #list
            else
                out[1] = s -- (no zone known yet, at the title screen: one to show, kept nowhere)
            end
        end
        view.list, view.at, view.src, view.zone, view.shape, view.n = out, at, list, z, shape, #list
        return out, at
    end

    function Q.sequences()
        return (zone_list())
    end

    local function picked_key()
        return tostring(zone() or 'none')
    end

    local fixed = setmetatable({}, { __mode = 'k' }) -- sequences already through fix(), by identity

    -- the picked sequence of the zone's, and its place in the zone's list
    function Q.current()
        local list, at = zone_list()
        if type(data.picked) ~= 'table' then data.picked = {} end
        local key = picked_key()
        local n = math.floor(tonumber(data.picked[key]) or 1)
        if n < 1 or n > #list then n = 1 end
        data.picked[key] = n
        if not fixed[list[n]] then
            local s = fix(list[n])
            list[n] = s
            if at[n] ~= nil then all()[at[n]] = s end
            fixed[s] = true
        end
        return list[n], n
    end

    -- a sequence with no zone (from before they had one) gets this one: a key is being recorded into it here
    function Q.claim(seq)
        if seq.zone == nil and zone() ~= nil then
            seq.zone = zone()
            shape = shape + 1
        end
    end

    -- a new, empty sequence for this zone, at the end of its list, and picked
    function Q.add(name)
        local s = Q.new_sequence(name)
        s.zone = zone()
        local list = all()
        list[#list + 1] = s
        shape = shape + 1
        Q.pick(#Q.sequences())
        Q.touch()
    end

    -- deletes the zone's sequence at `index`, and picks the one now there
    function Q.remove(index)
        local _, at = zone_list()
        if at[index] == nil then return end
        table.remove(all(), at[index])
        shape = shape + 1
        Q.pick(clamp(index, 1, math.max(1, #Q.sequences())))
        Q.touch()
    end

    function Q.name(seq, i)
        return (type(seq.name) == 'string' and seq.name ~= '') and seq.name or ('Sequence ' .. i)
    end

    -- a time put on the timeline's grid while Snap is on and `free` (Shift held) isn't, else to the hundredth
    function Q.snap_time(t, free)
        if cfg.snap ~= false and not free then return math.floor(t / Q.SNAP + 0.5) * Q.SNAP end
        return math.floor(t * 100 + 0.5) / 100
    end

    function Q.sort_keys(seq)
        local keys = seq.keys
        table.sort(keys, function (a, b) return a.t < b.t end)
        for i = 2, #keys do
            if keys[i].t < keys[i - 1].t + MIN_GAP then keys[i].t = keys[i - 1].t + MIN_GAP end
        end
    end

    function Q.index_of(seq, key)
        for i, k in ipairs(seq.keys) do
            if k == key then return i end
        end
        return 0
    end

    ---------------------------------------------------------------------------
    -- The curve: x, y, z, yaw, tilt and roll (yaw and roll unwrapped, so they turn the short way round), each through the
    -- keys by time (the field of view is a track of its own: tracks.lua)
    ---------------------------------------------------------------------------

    local CHANNELS = 6
    local curve = { seq = nil, version = -1, n = 0, t = {}, v = {}, m = {} }
    local out = { 0, 0, 0, 0, 0, 0 }

    local function build(seq)
        local list = {}
        for i, k in ipairs(seq.keys) do list[i] = k end
        table.sort(list, function (a, b) return a.t < b.t end)
        local n = #list
        local t, v, m = {}, {}, {}
        for c = 1, CHANNELS do v[c], m[c] = {}, {} end
        local yaw_before, roll_before
        for i, k in ipairs(list) do
            local at = k.t
            if i > 1 and at < t[i - 1] + MIN_GAP then at = t[i - 1] + MIN_GAP end
            t[i] = at
            v[1][i], v[2][i], v[3][i], v[5][i] = k.x, k.y, k.z, k.tilt
            local yaw, roll = k.yaw, k.roll or 0
            if yaw_before ~= nil then yaw = yaw_before + wrap(yaw - yaw_before) end
            if roll_before ~= nil then roll = roll_before + wrap(roll - roll_before) end
            v[4][i], v[6][i] = yaw, roll
            yaw_before, roll_before = yaw, roll
        end
        -- a Catmull-Rom spline through the keys at their times (each key's slope the one between its neighbours'); the
        -- ends rest, or run straight on, as the sequence says. Straight lines need no slopes.
        local spline = seq.mode ~= 'linear' and n >= 2
        for c = 1, CHANNELS do
            local vc, mc = v[c], m[c]
            for i = 1, n do
                if not spline then
                    mc[i] = 0
                elseif i == 1 then
                    mc[i] = seq.ends and 0 or (vc[2] - vc[1]) / (t[2] - t[1])
                elseif i == n then
                    mc[i] = seq.ends and 0 or (vc[n] - vc[n - 1]) / (t[n] - t[n - 1])
                else
                    mc[i] = (vc[i + 1] - vc[i - 1]) / (t[i + 1] - t[i - 1])
                end
            end
        end
        curve.seq, curve.version, curve.n, curve.t, curve.v, curve.m = seq, version, n, t, v, m
        curve.spline = spline
    end

    local function ready(seq)
        if curve.seq ~= seq or curve.version ~= version then build(seq) end
    end

    -- how long the sequence is: to its last key, the camera's or a track's, or till its last clip has played through once
    function Q.duration(seq)
        ready(seq)
        return math.max(curve.n > 0 and curve.t[curve.n] or 0, TR.duration(seq))
    end

    -- the camera's x, y, z, yaw, tilt and roll at `at` seconds; nil without keys. Before the first key and after the last it
    -- stays on them.
    function Q.sample(seq, at)
        ready(seq)
        local n = curve.n
        if n == 0 then return nil end
        local t, v, m = curve.t, curve.v, curve.m
        local i, s
        if n == 1 or at <= t[1] then
            i, s = 1, 0
        elseif at >= t[n] then
            i, s = n, 0
        else
            i = 1
            while i < n - 1 and at >= t[i + 1] do i = i + 1 end
            s = (at - t[i]) / (t[i + 1] - t[i])
        end
        if s == 0 then
            for c = 1, CHANNELS do out[c] = v[c][i] end
        elseif curve.spline then
            local dt = t[i + 1] - t[i]
            local s2 = s * s
            local s3 = s2 * s
            local h00, h10, h01, h11 = 2 * s3 - 3 * s2 + 1, s3 - 2 * s2 + s, -2 * s3 + 3 * s2, s3 - s2
            for c = 1, CHANNELS do
                out[c] = h00 * v[c][i] + h10 * dt * m[c][i] + h01 * v[c][i + 1] + h11 * dt * m[c][i + 1]
            end
        else
            for c = 1, CHANNELS do
                out[c] = v[c][i] + (v[c][i + 1] - v[c][i]) * s
            end
        end
        return out[1], out[2], out[3], out[4], out[5], out[6]
    end

    ---------------------------------------------------------------------------
    -- Recording and playing
    ---------------------------------------------------------------------------

    -- the field of view: VanaCore keeps [camera] fov only with True Zoom on (without it the game's zoom is the field of view)
    function Q.true_zoom()
        local zoom = tostring(vana.config.get('camera', 'zoom') or ''):lower()
        return zoom == '1' or zoom == 'on' or zoom == 'distance'
    end

    -- ... turned on for a field of view set here, and put back with the rest when the camera goes off
    function Q.use_true_zoom()
        if not Q.true_zoom() then C.FX.put('c:zoom', '1') end
    end

    function Q.fov()
        return tonumber(vana.config.get('camera', 'fov')) or Q.FOV_DEFAULT
    end

    -- the FOV track's field of view while the sequence plays or is scrubbed: previewed, as the FOV slider's drag is, and
    -- the user's own put back when the sequence lets go of the camera
    function Q.drive_fov(fov)
        if fov == nil then return end
        Q.use_true_zoom()
        if st.fov_before == nil then st.fov_before = Q.fov() end
        camera.preview('fov', clamp(fov, 10, 120))
    end

    local function release_fov()
        if st.fov_before ~= nil then
            camera.preview('fov', st.fov_before)
            st.fov_before = nil
        end
    end

    -- the camera where the path has it at the playhead (and the scene as its tracks have it, unless `camera_only`)
    -- (with a lock-on, looking at it: lockon.lua)
    function Q.apply_head(seq, camera_only)
        local x, y, z, yaw, tilt, roll = Q.sample(seq, st.head)
        if x ~= nil then
            if C.LK ~= nil then yaw, tilt = C.LK.aim(seq, st.head, x, y, z, yaw, tilt, Q.duration(seq)) end
            camera.set_pose(x, y, z, yaw, tilt, roll)
        end
        if not camera_only then
            TR.reset()
            TR.apply(seq, st.head, false)
        end
    end

    function Q.go_to(key)
        return camera.set_pose(key.x, key.y, key.z, key.yaw, key.tilt, key.roll or 0)
    end

    -- a key's pose taken from the camera
    local function record(seq, key)
        local x, y, z, yaw, tilt, roll = camera.pose()
        if x == nil then return false end
        key.x, key.y, key.z, key.yaw, key.tilt, key.roll = x, y, z, yaw, tilt, roll or 0 -- (an older VanaCore has no roll)
        return true
    end
    Q.record = record

    function Q.add_key()
        if camera.pose() == nil then
            C.say('Turn the camera on first: a key records where it is.')
            return false
        end
        local seq = Q.current()
        local at = Q.snap_time(math.max(0, st.head), false)
        local key
        for _, k in ipairs(seq.keys) do
            if math.abs(k.t - at) < 0.02 then
                key = k
                break
            end
        end
        local added = key == nil
        if added then
            key = { t = at }
            seq.keys[#seq.keys + 1] = key
        end
        record(seq, key)
        Q.claim(seq)
        if added then Q.sort_keys(seq) end
        st.selected = Q.index_of(seq, key)
        st.sel_track = nil
        Q.touch()
        Q.save()
        C.say(string.format(added and 'Key %d recorded at %.2f s.' or 'Key %d recorded again at %.2f s.', st.selected, key.t))
        return true
    end

    -- Hide UI: Play hides the interface as F11 does (the window goes with it), and shows it again once the sequence is
    -- over, unless the player has shown it already
    local function hide_interface()
        if cfg.hide_ui and not st.we_hid and vana.ui.interface_hidden ~= nil and not vana.ui.interface_hidden() then
            st.we_hid = vana.ui.set_interface_hidden(true)
        end
    end

    local function show_interface()
        if st.we_hid then
            st.we_hid = false
            if vana.ui.interface_hidden() then vana.ui.set_interface_hidden(false) end
        end
    end

    local function begin_play()
        local seq = Q.current()
        if st.head >= Q.duration(seq) - 0.001 then st.head = 0 end
        if C.TL then C.TL.orbit_stop() end
        TR.reset()
        TR.cue(st.head)
        st.playing, st.end_wait = true, nil
        st.pending_play = false
        st.last = vana.time.clock()
        hide_interface()
    end

    function Q.stop()
        st.playing = false
        st.pending_play = false
        show_interface()
    end

    function Q.toggle_play()
        if st.playing or st.pending_play then
            Q.stop()
            C.say('Stopped.')
            return
        end
        local seq = Q.current()
        if Q.duration(seq) <= 0 and not TR.unfinished(seq) then
            C.say('Record at least two keys first: on the path, or on the scene\'s tracks.')
            return
        end
        if not camera.state().on then
            st.quiet_on = true
            local ok, why = camera.free(true)
            if not ok then
                st.quiet_on = false
                C.say("The camera couldn't turn on: " .. tostring(why))
                return
            end
            st.pending_play = true -- once the camera has taken its pose from the game's
            return
        end
        begin_play()
    end

    function Q.rewind()
        Q.stop()
        st.head = 0
        if camera.state().have then Q.apply_head(Q.current()) end
    end

    -- picks a sequence by its place in the list
    function Q.pick(index)
        if type(data.picked) ~= 'table' then data.picked = {} end
        data.picked[picked_key()] = index
        Q.stop()
        st.head, st.selected, st.sel_track, st.sel_tkey = 0, 1, nil, 1
        TR.reset()
        Q.save()
    end

    -- Deletes a key of `seq`: the camera's, or the scene track's of that id. The last 30 are kept for Undo till the addon stops.
    local gone = {}
    function Q.delete_key(seq, id, index)
        local keys = id ~= nil and seq.tracks[id].keys or seq.keys
        local key = table.remove(keys, index)
        if key == nil then return false end
        gone[#gone + 1] = { seq = seq, id = id, key = key }
        if #gone > 30 then table.remove(gone, 1) end
        if id ~= nil then
            st.sel_tkey = clamp(index, 1, math.max(1, #keys))
            if #keys == 0 then st.sel_track = nil end
        else
            st.selected = clamp(index, 1, math.max(1, #keys))
        end
        Q.touch()
        Q.save()
        return true
    end

    -- the last key deleted from `seq` (nil: none): its track's id (nil: the camera's), the key, and its place in the list
    function Q.deleted(seq)
        for i = #gone, 1, -1 do
            if gone[i].seq == seq then return gone[i], i end
        end
        return nil
    end

    -- puts it back where it was, and selects it
    function Q.undo_delete(seq)
        local last, at = Q.deleted(seq)
        if last == nil then return false end
        table.remove(gone, at)
        if last.id ~= nil then
            local track = seq.tracks[last.id]
            track.keys[#track.keys + 1] = last.key
            TR.sort(track)
            st.sel_track = last.id
            for i, k in ipairs(track.keys) do
                if k == last.key then st.sel_tkey = i end
            end
        else
            seq.keys[#seq.keys + 1] = last.key
            Q.sort_keys(seq)
            st.sel_track, st.selected = nil, Q.index_of(seq, last.key)
        end
        Q.touch()
        Q.save()
        return true
    end

    -- a copy of the zone's sequence at `index`, right after it in the list (this zone's), and picked
    function Q.duplicate(index)
        local function copy(t)
            if type(t) ~= 'table' then return t end
            local out = {}
            for k, v in pairs(t) do out[k] = copy(v) end
            return out
        end
        local list, at = zone_list()
        if at[index] == nil then return end
        local twin = copy(list[index])
        twin.name = Q.name(list[index], index) .. ' copy'
        twin.zone = zone()
        table.insert(all(), at[index] + 1, twin)
        shape = shape + 1
        Q.pick(index + 1)
        Q.touch()
    end

    ---------------------------------------------------------------------------
    -- Exports: sequences written to settings\addons\vanacam\exports\, a new file each time, in sequences.json's shape
    -- ({ sequences = { ... } }), each with its zone's name beside its id
    ---------------------------------------------------------------------------

    Q.EXPORTS = 'exports'
    Q.empty = empty

    -- the keys recorded in it, the camera's and the scene tracks'
    function Q.count(seq)
        local n = type(seq.keys) == 'table' and #seq.keys or 0
        if type(seq.tracks) == 'table' then
            for _, track in pairs(seq.tracks) do
                if type(track) == 'table' and type(track.keys) == 'table' then n = n + #track.keys end
            end
        end
        return n
    end

    function Q.zone_name(id)
        if id == nil then return 'No zone' end
        local ok, name = pcall(vana.ashita.string, 'zones.names', id)
        if ok and type(name) == 'string' and name ~= '' then return name end
        return 'Zone ' .. id
    end

    -- a file name Windows takes
    local function file_name(text)
        text = tostring(text):gsub('[%c<>:"/\\|%?%*]', ''):gsub('%s+', ' '):gsub('^[%s%.]+', ''):gsub('[%s%.]+$', '')
        if text == '' then return 'Sequence' end
        local upper = text:upper()
        if upper:match('^CON$') or upper:match('^PRN$') or upper:match('^AUX$') or upper:match('^NUL$')
            or upper:match('^COM%d$') or upper:match('^LPT%d$') then
            text = '_' .. text
        end
        return text
    end

    -- the exports folder's file for `base` not there yet: base.json, else base (2).json and on
    local function free_name(base)
        local name, n = base .. '.json', 1
        while true do
            local path = vana.settings.path(Q.EXPORTS .. '/' .. name)
            if path == nil or not vana.fs.exists(path) then return name end
            n = n + 1
            name = string.format('%s (%d).json', base, n)
        end
    end

    -- `list` written to a new file named for `base`: its name and how many, or nil and why
    local function export(list, base)
        local out = {}
        for _, s in ipairs(list) do
            local copy = {}
            for k, v in pairs(s) do copy[k] = v end
            if s.zone ~= nil then copy.zone_name = Q.zone_name(s.zone) end
            out[#out + 1] = copy
        end
        local text, why = vana.json.encode({ vanacam = addon and addon.version or nil, exported = os.date('%Y-%m-%d %H:%M:%S'),
            sequences = out })
        if text == nil then return nil, why end
        local name = free_name(file_name(base))
        local ok, err = vana.settings.write(Q.EXPORTS .. '/' .. name, text)
        if not ok then return nil, err end
        return name, #out
    end

    -- the zone's sequence at `index` (its place in the Sequencer's list)
    function Q.export_one(index)
        local s = zone_list()[index]
        if s == nil or empty(s) then return nil, 'nothing is recorded in it yet' end
        return export({ s }, Q.zone_name(s.zone) .. ' - ' .. Q.name(s, index))
    end

    -- every sequence of the zone's with keys in it, in one file
    function Q.export_zone()
        local keep = {}
        for _, s in ipairs((zone_list())) do
            if not empty(s) then keep[#keep + 1] = s end
        end
        if #keep == 0 then return nil, 'no sequence in this zone has keys yet' end
        return export(keep, Q.zone_name(zone()))
    end

    -- every zone's, in one file
    function Q.export_all()
        local keep = {}
        for _, s in ipairs(all()) do
            if type(s) == 'table' and not empty(s) then keep[#keep + 1] = s end
        end
        if #keep == 0 then return nil, 'no sequence has keys yet' end
        return export(keep, 'All sequences')
    end

    -- An exported file's sequences (or a sequences.json's) added to the list, each in the zone it was made in, its name
    -- given a (2) where that zone has one by it already; one that's here already, the same in every way, isn't added
    -- again. `file` is a name in the exports folder, or a full path. Returns how many were added, how many of them are
    -- this zone's (the first of those is picked) and how many were here already; or nil and why.
    function Q.import(file)
        file = tostring(file or ''):gsub('^%s+', ''):gsub('%s+$', ''):gsub('^"(.*)"$', '%1')
        if file == '' then return nil, 'name a file first' end
        local path = file
        if not file:find('[\\/]') then -- (a name alone: the exports folder's)
            if not file:lower():find('%.json$') then file = file .. '.json' end
            path = vana.settings.path(Q.EXPORTS .. '/' .. file)
        end
        if path == nil or not vana.fs.exists(path) then return nil, 'there is no file called ' .. file end
        local f = io.open(path, 'rb')
        if f == nil then return nil, "the file couldn't be read" end
        local text = f:read('*a')
        f:close()
        local got = vana.json.decode(text or '')
        local list
        if type(got) == 'table' then
            if type(got.sequences) == 'table' then
                list = got.sequences
            elseif got[1] ~= nil then
                list = got
            elseif got.keys ~= nil then
                list = { got }
            end
        end
        if type(list) ~= 'table' or #list == 0 then return nil, 'there are no sequences in it' end
        local seqs, z = all(), zone()
        local taken, same = {}, {}
        -- a sequence as text, its fields in order and its numbers rounded (a file has fewer digits than the game), to
        -- tell one that's here already
        local function canon(v)
            if type(v) == 'number' then return string.format('%.4f', v) end
            if type(v) ~= 'table' then return tostring(v) end
            local names = {}
            for k in pairs(v) do
                if k ~= 'zone_name' then names[#names + 1] = k end
            end
            table.sort(names, function (a, b) return tostring(a) < tostring(b) end)
            local parts = {}
            for i, k in ipairs(names) do parts[i] = tostring(k) .. '=' .. canon(v[k]) end
            return '{' .. table.concat(parts, ',') .. '}'
        end
        local function copy(v)
            if type(v) ~= 'table' then return v end
            local out = {}
            for k, x in pairs(v) do out[k] = copy(x) end
            return out
        end
        local function encoded(s) return canon(fix(copy(s))) end
        for _, s in ipairs(seqs) do
            if type(s) == 'table' then
                taken[tostring(s.zone) .. '|' .. tostring(s.name)] = true
                same[encoded(s)] = true
            end
        end
        local added, here, skipped, first = 0, 0, 0, nil
        for _, s in ipairs(list) do
            if type(s) == 'table' and not empty(s) then
                s.zone_name = nil
                s = fix(s)
                local key = encoded(s)
                if same[key] then
                    skipped = skipped + 1
                else
                    same[key] = true
                    local base, n = s.name, 1
                    while taken[tostring(s.zone) .. '|' .. s.name] do
                        n = n + 1
                        s.name = string.format('%s (%d)', base, n)
                    end
                    taken[tostring(s.zone) .. '|' .. s.name] = true
                    seqs[#seqs + 1] = s
                    added = added + 1
                    if s.zone == nil or s.zone == z then
                        here = here + 1
                        first = first or s
                    end
                end
            end
        end
        if added == 0 and skipped == 0 then return nil, 'there are no sequences with keys in it' end
        if added > 0 then
            shape = shape + 1
            Q.touch()
            Q.save()
            if first ~= nil then
                for i, s in ipairs(Q.sequences()) do
                    if s == first then Q.pick(i) end
                end
            end
        end
        return added, here, skipped
    end

    -- Windows' Open dialog, in the exports folder, for a .json file: its full path, or nil when it's cancelled (or there's
    -- no dialog: false). The game waits while it's open, as it does in /vana's Add font.
    local dialog
    local function open_dialog()
        if dialog ~= nil then return dialog end
        dialog = false
        local ok, ffi = pcall(require, 'ffi')
        if not ok then return false end
        local defined = pcall(ffi.cdef, [[
            typedef struct {
                uint32_t lStructSize; void* hwndOwner; void* hInstance; const uint16_t* lpstrFilter;
                uint16_t* lpstrCustomFilter; uint32_t nMaxCustFilter; uint32_t nFilterIndex; uint16_t* lpstrFile;
                uint32_t nMaxFile; uint16_t* lpstrFileTitle; uint32_t nMaxFileTitle; const uint16_t* lpstrInitialDir;
                const uint16_t* lpstrTitle; uint32_t Flags; uint16_t nFileOffset; uint16_t nFileExtension;
                const uint16_t* lpstrDefExt; intptr_t lCustData; void* lpfnHook; const uint16_t* lpTemplateName;
                void* pvReserved; uint32_t dwReserved; uint32_t FlagsEx;
            } vanacam_ofn;
            int __stdcall GetOpenFileNameW(vanacam_ofn* ofn);
            void* __stdcall GetForegroundWindow(void);
            int __stdcall MultiByteToWideChar(uint32_t page, uint32_t flags, const char* text, int n, uint16_t* out, int size);
            int __stdcall WideCharToMultiByte(uint32_t page, uint32_t flags, const uint16_t* text, int n, char* out, int size,
                const char* default_char, int* used_default);
        ]])
        local has_dlg, comdlg = pcall(ffi.load, 'comdlg32')
        local has_user, user = pcall(ffi.load, 'user32')
        if not (defined and has_dlg and has_user) then return false end
        local UTF8 = 65001
        -- (by length, not to the first \0: the filter has several; the +1 is the \0 Lua keeps after every string)
        local function wide(text)
            local n = ffi.C.MultiByteToWideChar(UTF8, 0, text, #text + 1, nil, 0)
            local out = ffi.new('uint16_t[?]', math.max(n, 1))
            ffi.C.MultiByteToWideChar(UTF8, 0, text, #text + 1, out, n)
            return out
        end
        local function narrow(text)
            local n = ffi.C.WideCharToMultiByte(UTF8, 0, text, -1, nil, 0, nil, nil)
            if n <= 1 then return '' end
            local out = ffi.new('char[?]', n)
            ffi.C.WideCharToMultiByte(UTF8, 0, text, -1, out, n, nil, nil)
            return ffi.string(out, n - 1)
        end
        -- the filter's pairs are split by \0, and it ends in two
        local filter = wide('Sequences (*.json)\0*.json\0All files (*.*)\0*.*\0\0')
        local title = wide('Import sequences')
        dialog = function (folder)
            local picked = ffi.new('uint16_t[?]', 1024)
            local ofn = ffi.new('vanacam_ofn')
            local dir = folder and wide(folder) or nil
            ofn.lStructSize = ffi.sizeof(ofn)
            ofn.hwndOwner = user.GetForegroundWindow()
            ofn.lpstrFilter, ofn.lpstrFile, ofn.nMaxFile = filter, picked, 1024
            ofn.lpstrInitialDir, ofn.lpstrTitle = dir, title
            ofn.Flags = 0x1000 + 0x800 + 0x4 + 0x8 -- (the file and its folder must be there, no read-only box, the folder isn't changed)
            if comdlg.GetOpenFileNameW(ofn) == 0 then return nil end
            return narrow(picked)
        end
        return dialog
    end

    -- whether there's an Open dialog to show
    function Q.can_browse() return open_dialog() ~= false end

    function Q.browse()
        local open = open_dialog()
        if not open then return false end
        local folder = vana.settings.path(Q.EXPORTS)
        if folder ~= nil then pcall(vana.fs.create_dir, folder) end
        local ok, path = pcall(open, folder)
        if not ok then
            C.fail('the Open dialog', path)
            return false
        end
        return path
    end

    -- the exports folder, made if it isn't there, opened in Explorer
    function Q.open_exports()
        local path = vana.settings.path(Q.EXPORTS)
        if path == nil then return false end
        pcall(vana.fs.create_dir, path)
        local ok, opened = pcall(vana.ashita.execute, path)
        return ok and opened == true
    end

    -- Once a frame, window or not: playback, and the camera held while the sequence sets it. Returns whether the
    -- sequence has the camera this frame.
    function Q.update(now, cs)
        local seq = Q.current()
        if st.pending_play then
            if not cs.on then
                st.pending_play = false
            elseif cs.have then
                begin_play()
            end
        end
        local drive, run = false, false
        if st.playing then
            run = true -- (on the last frame too: the clips run on, where a dragged playhead poses them)
            if not cs.have then
                Q.stop() -- the free camera went off (a zone)
            else
                st.head = st.head + (now - st.last) * st.rate
                st.last = now
                local length = Q.duration(seq)
                if st.head >= length and TR.unfinished(seq) and now - (st.end_wait or now) < Q.CLIP_WAIT then
                    -- the last clip's files are still loading: held here till it plays, and the sequence is as long as it
                    st.end_wait = st.end_wait or now
                    st.head = length
                elseif st.head >= length then
                    st.end_wait = nil
                    if seq.loop and length > 0 then
                        TR.send_due(seq, length) -- (the commands up to the end, before it starts over)
                        TR.cue(0)
                        st.head = st.head % length
                        TR.reset() -- (the scene from its start again: the first clip plays again)
                    else
                        st.head = length
                        Q.stop()
                    end
                end
                drive = true -- (the last frame too)
            end
        end
        if st.scrub and cs.have then drive = true end
        if drive then
            if not st.driving then TR.reset() end -- (taken anew: every track puts its key on)
            -- (a sequence of scene keys alone leaves the camera to fly)
            if #seq.keys > 0 then
                if not cs.hold then camera.hold(true) end
                Q.apply_head(seq, true)
            end
            TR.apply(seq, st.head, run)
        elseif st.driving then
            if not (C.TL and C.TL.orbiting()) then camera.hold(false) end
            release_fov()
        end
        st.driving = drive
        return drive
    end

    -- the camera has gone off: nothing of the sequence's is left on it
    function Q.camera_off()
        Q.stop()
        st.scrub, st.drag, st.driving = false, nil, false
        release_fov()
    end

    ---------------------------------------------------------------------------
    -- The keys that record and play (R and P, unless the settings name others): binds that exist while the free camera
    -- is on and the chat line is shut. A key the player has bound already is left alone.
    ---------------------------------------------------------------------------

    local function key_setting(name)
        local value = tostring(cfg[name] or ''):lower():gsub('%s', '')
        if value == '' or value == 'off' or value == 'none' or value == '0' then return nil end
        return value
    end
    Q.key_setting = key_setting

    local BIND_ACTIONS = { { 'key_add', '/vanacam key' }, { 'key_play', '/vanacam play' }, { 'key_shot', '/vanacam shot' } }

    -- a key as /bind spells it, its modifiers first ('r', '^f9' for Ctrl+F9)
    function Q.split_key(key)
        local mods, name = tostring(key or ''):lower():match('^([%^!+~@#]*)(.-)$')
        return { ctrl = mods:find('^', 1, true) ~= nil, alt = mods:find('!', 1, true) ~= nil, shift = mods:find('[+~]') ~= nil,
            win = mods:find('@', 1, true) ~= nil, apps = mods:find('#', 1, true) ~= nil }, name
    end

    -- the command of a bind of the player's already on this key (or only while the chat line is closed), or nil
    local function bound_already(key)
        local mods, name = Q.split_key(key)
        for _, b in ipairs(vana.binds.list()) do
            local same = b.key:lower() == name and not b.up and b.when ~= 'open'
            for mod, held in pairs(mods) do same = same and (b[mod] == true) == held end
            if same and not tostring(b.command):find('/vanacam ', 1, true) then return tostring(b.command) end
        end
        return nil
    end
    Q.bound_already = bound_already

    -- Space plays and stops the sequence (the Sequencer's switch), for the free camera's time as R and P are. A bind, so
    -- the game doesn't see the key and the chat line it opens stays shut. False when a bind of the player's own has Space.
    local SPACE = '%space'
    function Q.set_space_bind(want)
        local at
        for i, spec in ipairs(st.bound) do
            if spec == SPACE then at = i end
        end
        if want and at == nil then
            if bound_already('space') then return false end
            if vana.binds.add(SPACE, '/vanacam play') then st.bound[#st.bound + 1] = SPACE end
        elseif not want and at ~= nil then
            vana.binds.remove(SPACE)
            table.remove(st.bound, at)
        end
        return true
    end

    function Q.set_binds(on)
        for _, spec in ipairs(st.bound) do vana.binds.remove(spec) end
        st.bound = {}
        st.binds_on = on
        if not on then return end
        for _, action in ipairs(BIND_ACTIONS) do
            local key = key_setting(action[1])
            if key ~= nil and not bound_already(key) then
                local spec = '%' .. key
                if vana.binds.add(spec, action[2]) then st.bound[#st.bound + 1] = spec end
            end
        end
        Q.set_space_bind(cfg.space_play == true)
    end

    local ok, err = pcall(import_old)
    if not ok then C.fail('the freecam addon\'s sequences', err) end
    return Q
end
