-- The scene tracks of a sequence: beside the camera's keys, keys of their own on the same timeline for the lock-on, the field of view,
-- the sun the shadows are cast by, the weather (and snow or rain made to fall in it, or rain kept out), the hour, depth of field and your character's
-- animation; and commands, sent through chat as the path plays past them. A key is recorded from what is set now (the
-- Scene & Pose and Camera tabs) at the playhead, and played back with the path, or as the playhead is dragged. A track
-- switched off keeps its keys and plays nothing.
--
-- In sequences.json, beside a sequence's keys: tracks = { <id> = { on, keys = { { t, ... }... } } }, the keys as:
--   lock     { t, x, y, z }                         the lock-on's point of the world (z its height); eased between keys
--   fov      { t, v }                               degrees; eased between keys (Use true zoom turned on for it)
--   sun      { t, az, el }                          the shadows' light placed by hand, degrees; eased between keys
--   weather  { t, id, snow, no_snow, rain }         id 0 to 19, -1 the zone's own; snow: snow falls in it too; no_snow: none
--                                                   falls in a snowy one; rain: true it
--                                                   rains, false it doesn't, not there the weather's own. Held to the next
--   time     { t, minute }                          the hour held (0 to 1439); eased the short way round the clock
--   dof      { t, on, mode, focus, px, range }      depth of field: on and the focus (1 Player, 2 Centre, 3 Free) held to the
--                                                   next key; the strength, the distance and the sharp zone eased
--   anim     { t, race, cat, entry, stem, name, loop, speed, len }  a clip started at its key, played on to the next (''
--                                                   as the stem: the game's own motion back); cat and entry by their
--                                                   names; len its seconds at speed 1, once known: the last clip plays
--                                                   through before the sequence ends
--   cmd      { t, text }                            a line run as if typed in chat as the path plays past its key ('' none
--                                                   typed yet); never while the playhead is dragged
-- Everything a track does but the commands is on this screen alone and ends with the camera, as the pages' own changes do.
return function (C)
    local cfg, st = C.cfg, C.st
    local R = {}

    R.LIST = {
        { id = 'lock', name = 'Lock-on', short = 'Lock', eased = true,
          tip = 'Where the lock-on is (Camera, Lock-on): it moves from key to key, and the camera follows it.' },
        { id = 'fov', name = 'Field of view', short = 'FOV', eased = true,
          tip = 'The lens: Field of view (Camera & Settings, Flight), eased from key to key.' },
        { id = 'sun', name = 'Shadows', short = 'Sun', eased = true,
          tip = 'Where the sun that casts the shadows is: Scene & Pose, Weather and time, placed by hand; eased from key to key.' },
        { id = 'weather', name = 'Weather', short = 'Weather', eased = false,
          tip = 'The weather, Falling snow and Rain (Scene & Pose, Weather and time), from each key to the next. The game fades between weathers over a couple of seconds.' },
        { id = 'time', name = 'Time', short = 'Time', eased = true,
          tip = 'The hour of the day held, eased from key to key the short way round the clock: two keys an hour apart run that hour through.' },
        { id = 'dof', name = 'Depth of field', short = 'DOF', eased = true,
          tip = 'Depth of field (Scene & Pose, Depth of field): on or off and the focus held to the next key, the strength, distance and sharp zone eased.' },
        { id = 'anim', name = 'Animation', short = 'Anim', eased = false,
          tip = 'Your character\'s clip (Scene & Pose, Character), started at each key: a key after it plays the next, so clips string together. Game\'s own as a key ends them.' },
        { id = 'cmd', name = 'Commands', short = 'Cmd', eased = false, moment = true,
          tip = 'Commands sent through chat, as if you typed them, when the path plays past their keys. Dragging the playhead sends nothing.',
          adds = '\226\128\162KF adds one: click it to type the command', record = 'Adds a key at the playhead: click it to type its command' },
    }
    R.BY = {}
    for i, def in ipairs(R.LIST) do
        def.index = i
        R.BY[def.id] = def
    end

    local function clamp(v, lo, hi)
        if v < lo then return lo end
        if v > hi then return hi end
        return v
    end

    local function num(v, default)
        if type(v) == 'number' and v == v then return v end
        return default
    end

    ---------------------------------------------------------------------------
    -- Keeping: what a file can lack (an older one, a hand edit), and a sequence's tracks
    ---------------------------------------------------------------------------

    -- a command as it's kept: one line, no spaces round it
    function R.command(text)
        return (tostring(text or ''):gsub('%c', ' '):gsub('^%s+', ''):gsub('%s+$', ''))
    end

    local FIX = {
        cmd = function (k)
            if type(k.text) ~= 'string' then return false end
            k.text = R.command(k.text)
            return true
        end,
        lock = function (k)
            return num(k.x) ~= nil and num(k.y) ~= nil and num(k.z) ~= nil
        end,
        fov = function (k)
            if type(k.v) ~= 'number' then return false end
            k.v = clamp(k.v, 10, 120)
            return true
        end,
        sun = function (k)
            if type(k.az) ~= 'number' or type(k.el) ~= 'number' then return false end
            k.az, k.el = k.az % 360, clamp(k.el, -20, 90)
            return true
        end,
        weather = function (k)
            if type(k.id) ~= 'number' then return false end
            k.id = math.floor(k.id)
            if k.id < -1 or k.id > 19 then k.id = -1 end
            k.snow = k.snow == true
            k.no_snow = not k.snow and k.no_snow == true or nil
            if type(k.rain) ~= 'boolean' then k.rain = nil end
            return true
        end,
        time = function (k)
            if type(k.minute) ~= 'number' then return false end
            k.minute = math.floor(k.minute) % 1440
            return true
        end,
        dof = function (k)
            k.on = k.on ~= false
            k.mode = math.floor(num(k.mode, 1))
            if k.mode < 1 or k.mode > 3 then k.mode = 1 end
            k.focus = clamp(num(k.focus, 10), 0.5, 100)
            k.px = clamp(num(k.px, 12), 1, 40)
            k.range = clamp(num(k.range, 0.5), 0, 3)
            return true
        end,
        anim = function (k)
            if type(k.stem) ~= 'string' or (k.stem ~= '' and #k.stem ~= 3 and not k.stem:match('^....:%d+$')) then return false end
            if type(k.cat) ~= 'string' then k.cat = '' end
            if type(k.entry) ~= 'string' then k.entry = '' end
            if type(k.name) ~= 'string' then k.name = k.stem end
            k.race = type(k.race) == 'number' and k.race or nil
            k.loop = k.loop ~= false
            k.speed = clamp(num(k.speed, 1), 0.1, 2)
            k.len = type(k.len) == 'number' and k.len >= 0 and k.len < 3600 and k.len or nil
            return true
        end,
    }

    function R.sort(track)
        table.sort(track.keys, function (a, b) return a.t < b.t end)
        for i = 2, #track.keys do
            if track.keys[i].t < track.keys[i - 1].t + 0.01 then track.keys[i].t = track.keys[i - 1].t + 0.01 end
        end
    end

    -- the sequence's tracks as they should be; an older sequence's Zoom keys (a field of view on each camera key, played
    -- with the sequence's lens switch on) become keys of the FOV track
    function R.fix(seq)
        if type(seq.tracks) ~= 'table' then seq.tracks = {} end
        for _, def in ipairs(R.LIST) do
            local track = seq.tracks[def.id]
            if type(track) ~= 'table' then
                track = { on = true, keys = {} }
                seq.tracks[def.id] = track
            end
            if type(track.keys) ~= 'table' then track.keys = {} end
            track.on = track.on ~= false
            for i = #track.keys, 1, -1 do
                local k = track.keys[i]
                if type(k) ~= 'table' or type(k.t) ~= 'number' or k.t ~= k.t or not FIX[def.id](k) then
                    table.remove(track.keys, i)
                else
                    k.t = math.max(0, k.t)
                end
            end
            R.sort(track)
        end
        if seq.lens ~= nil then
            local fov = seq.tracks.fov
            for _, k in ipairs(seq.keys) do
                if seq.lens == true and type(k.fov) == 'number' and #fov.keys < 500 then
                    fov.keys[#fov.keys + 1] = { t = k.t, v = clamp(k.fov, 10, 120) }
                end
                k.fov = nil
            end
            seq.lens = nil
            R.sort(fov)
        end
        return seq
    end

    function R.track(seq, id)
        return seq.tracks[id]
    end

    -- the animation track's last key when it starts a clip (and the track is on), else nil
    local function last_clip(seq)
        local track = seq.tracks.anim
        local k = track.on and R.held(track, math.huge, true) or nil
        return k ~= nil and k.stem ~= '' and k or nil
    end

    local anim_failed = nil -- the last animation key that couldn't be played: not waited for

    -- the last clip's length isn't known yet (it's still loading, or was never played): the sequence's end waits for it
    function R.unfinished(seq)
        local k = last_clip(seq)
        return k ~= nil and k.len == nil and anim_failed ~= k
    end

    -- the end of the tracks, seconds: their last key, or the last clip played through once (0 without any)
    function R.duration(seq)
        local last = 0
        for _, def in ipairs(R.LIST) do
            local keys = seq.tracks[def.id].keys
            if #keys > 0 and keys[#keys].t > last then last = keys[#keys].t end
        end
        local k = last_clip(seq)
        if k ~= nil and k.len ~= nil then last = math.max(last, k.t + k.len / k.speed) end
        return last
    end

    function R.any(seq)
        for _, def in ipairs(R.LIST) do
            if #seq.tracks[def.id].keys > 0 then return true end
        end
        return false
    end

    -- a track by what's typed (/photo key <track>): its id, its name or short name, or the start of one
    function R.find(text)
        local word = tostring(text or ''):lower():gsub('[%s_%-]', '')
        if word == '' then return nil end
        local ALSO = { lockon = 'lock', actor = 'lock', target = 'lock', lens = 'fov', zoom = 'fov', shadow = 'sun', shadows = 'sun', light = 'sun', hour = 'time', day = 'time',
            focus = 'dof', depth = 'dof', blur = 'dof', pose = 'anim', animation = 'anim', clip = 'anim', snow = 'weather', rain = 'weather',
            command = 'cmd', chat = 'cmd' }
        if ALSO[word] then return ALSO[word] end
        for _, def in ipairs(R.LIST) do
            if def.id == word or def.short:lower() == word or def.name:lower():gsub('%s', '') == word then return def.id end
        end
        for _, def in ipairs(R.LIST) do
            if def.name:lower():gsub('%s', ''):sub(1, #word) == word then return def.id end
        end
        return nil
    end

    ---------------------------------------------------------------------------
    -- The curves: each eased track's numbers through its keys by time, as the camera's are (seq.lua): a Catmull-Rom spline,
    -- or straight lines, as the sequence says. The angles and the hour go the short way round.
    ---------------------------------------------------------------------------

    local CHANNELS = {
        lock = { { 'x' }, { 'y' }, { 'z' } },
        fov = { { 'v' } },
        sun = { { 'az', 360 }, { 'el' } },
        time = { { 'minute', 1440 } },
        dof = { { 'px' }, { 'focus', nil, true }, { 'range' } }, -- (the distance on a log scale: every step the same share)
    }

    local function wrap(d, period)
        return d - period * math.floor((d + period / 2) / period)
    end

    local curves = setmetatable({}, { __mode = 'k' }) -- track -> its curve
    local version = function () return 0 end
    function R.set_version(fn) version = fn end

    local function build(seq, track, id)
        local chans = CHANNELS[id]
        local keys = {}
        for i, k in ipairs(track.keys) do keys[i] = k end -- (in time order: a key being dragged can pass another)
        table.sort(keys, function (a, b) return a.t < b.t end)
        local n = #keys
        local t, v, m = {}, {}, {}
        for c = 1, #chans do v[c], m[c] = {}, {} end
        for i, k in ipairs(keys) do
            t[i] = k.t
            if i > 1 and t[i] < t[i - 1] + 0.01 then t[i] = t[i - 1] + 0.01 end
            for c, ch in ipairs(chans) do
                local value = k[ch[1]]
                if ch[3] then value = math.log(math.max(0.5, value)) end
                if ch[2] and i > 1 then value = v[c][i - 1] + wrap(value - v[c][i - 1], ch[2]) end
                v[c][i] = value
            end
        end
        local spline = seq.mode ~= 'linear' and n >= 2
        for c = 1, #chans do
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
        local curve = { version = version(), mode = seq.mode, ends = seq.ends, n = n, t = t, v = v, m = m, spline = spline, out = {} }
        curves[track] = curve
        return curve
    end

    -- the eased track's values at `at` seconds, by name ({ v = ... }, { az, el }...), and the index of the key at or
    -- before it (1 before the first); nil without keys
    function R.sample(seq, id, at)
        local track = seq.tracks[id]
        local curve = curves[track]
        if curve == nil or curve.version ~= version() or curve.mode ~= seq.mode or curve.ends ~= seq.ends or curve.n ~= #track.keys then
            curve = build(seq, track, id)
        end
        local n = curve.n
        if n == 0 then return nil end
        local chans = CHANNELS[id]
        local t, v, m, out = curve.t, curve.v, curve.m, curve.out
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
        for c, ch in ipairs(chans) do
            local value
            if s == 0 then
                value = v[c][i]
            elseif curve.spline then
                local dt = t[i + 1] - t[i]
                local s2 = s * s
                local s3 = s2 * s
                value = (2 * s3 - 3 * s2 + 1) * v[c][i] + (s3 - 2 * s2 + s) * dt * m[c][i] + (-2 * s3 + 3 * s2) * v[c][i + 1]
                    + (s3 - s2) * dt * m[c][i + 1]
            else
                value = v[c][i] + (v[c][i + 1] - v[c][i]) * s
            end
            if ch[3] then value = math.exp(value) end
            if ch[2] then value = value % ch[2] end
            out[ch[1]] = value
        end
        return out, i
    end

    -- the key a held track has at `at`: the last at or before it (the first before it: the track's from its start), or nil
    -- without keys. `strict`: nil before the first key.
    function R.held(track, at, strict)
        local keys = track.keys
        if #keys == 0 then return nil end
        local found, first = nil, 1
        for i, k in ipairs(keys) do
            if k.t <= at + 1e-6 and (found == nil or k.t >= keys[found].t) then found = i end
            if k.t < keys[first].t then first = i end
        end
        if found == nil and not strict then found = first end
        return found and keys[found] or nil, found
    end

    ---------------------------------------------------------------------------
    -- What is set now, as a key's values (a key is recorded from it); nil and why when it can't be told
    ---------------------------------------------------------------------------

    -- the Character page's category and animation by their names, for a race's list
    local function anim_names(list)
        local cat_name, entry_name = '', ''
        if st.anim_cat > 0 and list ~= nil and list[st.anim_cat] ~= nil then
            cat_name = list[st.anim_cat][1]
            local entry = list[st.anim_cat][st.anim_entry + 1]
            entry_name = entry ~= nil and entry[1] or ''
        end
        return cat_name, entry_name
    end

    -- how long the clip playing is at speed 1, seconds (what A.now() says of it): its `rate` frames go by in a thirtieth, a
    -- sequence's seconds are its own
    local function clip_len(now)
        if now.len ~= nil then return now.len end
        if now.rate <= 0 or now.frames <= 1 then return 0 end
        return (now.frames - 1) / (30 * now.rate)
    end

    function R.capture(id)
        local SQ, FX = C.SQ, C.FX
        if id == 'cmd' then
            return { text = '' } -- (typed after, in its box: cmdbox.lua)
        elseif id == 'lock' then
            return C.LK.now()
        elseif id == 'fov' then
            return { v = st.fov_value or SQ.fov() }
        elseif id == 'sun' then
            if not FX.sun_placed() then return nil, 'Place the sun first (Scene & Pose, Weather and time).' end
            local az, el = FX.sun_angles()
            return { az = az, el = el }
        elseif id == 'weather' then
            local W = C.W
            if W == nil then return nil, "Weather couldn't load (vanacore.log says why)." end
            local held = W.held()
            local weather = held or W.now()
            local snowing = FX.snowing(weather, held ~= nil)
            return { id = held or -1, snow = snowing and (FX.snow_forced() or not FX.snowy(weather)),
                no_snow = FX.snow_kept_out() or nil, rain = FX.rain_held() }
        elseif id == 'time' then
            local D = C.T
            local minute = D ~= nil and (D.held() or D.now()) or nil
            if minute == nil then return nil, "The time can't be read in this client." end
            return { minute = minute }
        elseif id == 'dof' then
            local mode = FX.focus_mode()
            local focus = FX.number('dof_focus', 0)
            if focus <= 0 then focus = FX.player_depth() or 10 end
            local px = FX.number('dof', 0)
            return { on = FX.switched(FX.DOF_SWITCH), mode = mode, focus = clamp(focus, FX.FOCUS_NEAR, FX.FOCUS_FAR),
                px = px > 0 and clamp(px, 1, 40) or FX.DOF_SWITCH.on, range = clamp(FX.number('dof_range', 0.5), 0, 3) }
        elseif id == 'anim' then
            local A = C.A
            if A == nil or not A.ready() then return nil, "Animations can't be played in this client, or your character isn't there yet." end
            local me = C.me()
            local race = me ~= nil and tonumber(me.race) or nil
            local list = A.list(C.AD)
            local now = A.now()
            -- (what was played, not what's only picked in the list: nothing played, or stopped, is a key that stops it)
            local stem = now ~= nil and now.stem or st.anim_pending or A.last() or ''
            local cat_name, entry_name = anim_names(list)
            local name = stem == '' and 'Stop' or A.label(stem)
            for _, clip in ipairs(st.anim_clips or {}) do
                if clip[1] == stem and stem ~= '' then name = clip[2] end
            end
            if entry_name ~= '' and stem ~= '' then name = entry_name .. ': ' .. name end
            return { race = race, cat = stem ~= '' and cat_name or '', entry = stem ~= '' and entry_name or '', stem = stem,
                name = name, loop = st.anim_loop ~= false, speed = st.anim_speed or 1, len = now ~= nil and clip_len(now) or nil }
        end
        return nil, 'no track ' .. tostring(id)
    end

    -- a key's value in a few words
    function R.describe(id, k)
        if k == nil then return '-' end
        if id == 'cmd' then
            return k.text ~= '' and k.text or 'No command yet'
        elseif id == 'lock' then
            return string.format('X %.1f  Y %.1f  Height %.1f', k.x, k.y, -k.z) -- (up is smaller)
        elseif id == 'fov' then
            return string.format('%.1f\194\176', k.v)
        elseif id == 'sun' then
            return string.format('%.0f\194\176 / %.0f\194\176', k.az, k.el)
        elseif id == 'weather' then
            local name = k.id < 0 and "Zone's own" or (C.W ~= nil and C.W.name(k.id) or ('weather ' .. k.id))
            if k.snow then name = name .. ' + snow' elseif k.no_snow then name = name .. ', no snow' end
            return k.rain ~= nil and name .. (k.rain and ' + rain' or ', no rain') or name
        elseif id == 'time' then
            return string.format('%02d:%02d', math.floor(k.minute / 60) % 24, math.floor(k.minute) % 60)
        elseif id == 'dof' then
            if not k.on then return 'Off' end
            local mode = k.mode == 1 and 'Player' or k.mode == 2 and 'Centre' or string.format(k.focus < 10 and 'Free %.1f' or 'Free %.0f', k.focus)
            return string.format('%s, %.0f px', mode, k.px)
        elseif id == 'anim' then
            if k.stem == '' then return 'Stop' end
            local speed = math.abs(k.speed - 1) > 0.01 and string.format(' %.2fx', k.speed) or ''
            return k.name .. speed .. (k.loop and '' or ' (once)')
        end
        return '?'
    end

    ---------------------------------------------------------------------------
    -- Playing: each track's key put on the scene, once a frame while the path plays or the playhead is dragged
    ---------------------------------------------------------------------------

    local applied = {}   -- id -> the held key last put on the scene (weather, dof's switch, anim)
    local anim_wait = nil -- an animation key waiting for its files: { key }
    local told = {}      -- what's been said while playing, once each

    -- everything put on again from the next frame: playing starts, the playhead's taken, the path loops
    function R.reset()
        applied = {}
        anim_wait = nil
        anim_failed = nil
        told = {}
    end

    local function tell_once(what, text)
        if told[what] then return end
        told[what] = true
        C.say(text)
    end

    local function apply_weather(k)
        if applied.weather == k then return end
        applied.weather = k
        local W, FX = C.W, C.FX
        if W ~= nil then
            local held = W.held()
            if k.id >= 0 and held ~= k.id then
                C.set_weather(k.id, true)
            elseif k.id < 0 and held ~= nil then
                C.set_weather(nil, true)
            end
        end
        local weather = k.id >= 0 and k.id or (W ~= nil and W.zone() or nil)
        if k.snow then
            if not FX.snow_forced() then FX.force_snow(true) end
        elseif k.no_snow or not FX.snowy(weather) then
            if FX.snowing(weather, k.id >= 0) then FX.force_snow(false, weather, k.id >= 0) end
        elseif FX.snow_forced() or FX.snow_kept_out() then
            FX.force_snow(nil)
        end
        if FX.rain_held() ~= k.rain then FX.hold_rain(k.rain) end
    end

    local function apply_time(minute)
        local D = C.T
        if D == nil then return end
        if C.TL.lapsing() then C.TL.lapse(false) end
        minute = math.floor(minute) % 1440
        if D.held() ~= minute then
            local ok, why = D.set(minute)
            if not ok then tell_once('time', "The time can't be held: " .. tostring(why) .. '.') end
        end
    end

    local function apply_dof(k, values)
        local FX = C.FX
        local was = FX.switched(FX.DOF_SWITCH)
        if k.on ~= was then FX.turn(FX.DOF_SWITCH, k.on) end
        if not k.on then return end
        FX.put('dof', FX.text(values.px, 0.1))
        FX.put('dof_range', FX.text(values.range, 0.01))
        if k.mode == 3 then
            FX.put('dof_focus', FX.text(clamp(values.focus, FX.FOCUS_NEAR, FX.FOCUS_FAR), 0.01))
        else
            FX.put('dof_focus', nil)
            FX.put('dof_player', k.mode == 1 and '1' or '0')
        end
    end

    -- An animation key's clip: its category and animation picked (as the Character page picks them: their files loaded first),
    -- then played from `offset` seconds in. Returns true once it's playing (or the key is the game's own), false while its
    -- files load, nil when it can't be played.
    local function anim_start(k, offset, run)
        local A = C.A
        if A == nil or not A.ready() then return nil end
        if k.stem == '' then
            A.stop()
            st.anim_stem, st.anim_clips_for = '', nil
            return true
        end
        local me = C.me()
        local race = me ~= nil and tonumber(me.race) or nil
        if k.race ~= nil and race ~= nil and k.race ~= race then
            tell_once('race', "An animation key is another race's: it's left out.")
            return nil
        end
        local list = A.list(C.AD)
        local cat, entry = 0, 0
        if k.cat ~= '' then
            for ci, category in ipairs(list or {}) do
                if category[1] == k.cat then
                    for ei = 2, #category do
                        if category[ei][1] == k.entry then cat, entry = ci, ei - 1 end
                    end
                end
            end
            if cat == 0 then
                tell_once('anim:' .. k.cat .. k.entry, "An animation key's animation (" .. k.entry .. ") isn't in this client's list.")
                return nil
            end
        end
        if cat ~= st.anim_cat or entry ~= st.anim_entry then
            -- (as the Character page's pick: its files loaded first, then the clip)
            st.anim_cat, st.anim_entry, st.anim_stem, st.anim_clips_for = cat, entry, '', nil
            st.anim_loaded = cat == 0
            A.pick(cat > 0 and list[cat][entry + 1] or nil)
            if cat > 0 then return false end
        end
        if not st.anim_loaded then return false end
        if not A.play(k.stem, k.loop, k.speed) then
            tell_once('play:' .. k.stem, "An animation key's clip (" .. k.stem .. ") couldn't be played.")
            return nil
        end
        st.anim_stem, st.anim_loop, st.anim_speed, st.anim_clips_for = k.stem, k.loop, k.speed, nil
        -- the frame it would be at by now: a clip's `rate` frames a thirtieth of a second, at its speed
        local now = A.now()
        if now ~= nil then k.len = clip_len(now) end
        if now ~= nil and now.rate > 0 and now.frames > 1 and (offset > 1 / 60 or not run) then
            local frame = offset * 30 * now.rate * k.speed
            local last = now.frames - 1
            if k.loop then frame = frame % last else frame = math.min(frame, last) end
            A.frame(frame)
            if run then A.pause(false) end
        elseif now ~= nil and now.len ~= nil and not run then
            A.pause(true) -- (a sequence can't be put part way in: held at its start)
        end
        return true
    end

    local function apply_anim(track, at, run)
        local k = R.held(track, at, true)
        if k == nil then return end -- (before the first key the character is left as it is)
        local A = C.A
        if applied.anim ~= k then
            applied.anim = k
            anim_wait = nil
            local done = anim_start(k, at - k.t, run)
            if done == false then anim_wait = k elseif done == nil then anim_failed = k end
        elseif anim_wait == k then
            if st.anim_loaded then
                anim_wait = nil
                local done = anim_start(k, at - k.t, run)
                if done == false then anim_wait = k elseif done == nil then anim_failed = k end
            end
        elseif not run and A ~= nil and k.stem ~= '' then
            -- dragged: the clip shown at the frame the playhead is at
            local now = A.now()
            if now == nil or now.stem ~= k.stem then
                anim_start(k, at - k.t, false)
            elseif now.rate > 0 and now.frames > 1 then
                local frame = (at - k.t) * 30 * now.rate * k.speed
                local last = now.frames - 1
                if k.loop then frame = frame % last else frame = math.min(frame, last) end
                A.frame(frame)
            end
        end
    end

    -- The commands: each sent once, as the path plays past its key. R.cue: playing starts at `at` (a key right on it is sent)
    local sent_to, sent_none = 0, true -- the time they've been sent up to, and whether none has been from there yet
    function R.cue(at) sent_to, sent_none = at, true end

    function R.send(k)
        if k.text == '' then return end
        vana.chat.run(vana.encoding ~= nil and vana.encoding.to_shift_jis(k.text) or k.text)
    end

    -- those after the last time up to `at`
    function R.send_due(seq, at)
        local from = sent_none and sent_to - 1e-6 or sent_to + 1e-6
        sent_to, sent_none = at, false
        local track = seq.tracks.cmd
        if not track.on then return end
        for _, k in ipairs(track.keys) do
            if k.t > from and k.t <= at + 1e-6 then R.send(k) end
        end
    end

    -- the scene at `at` seconds: `run` while the path plays (the clips run on), else the playhead dragged (they're posed)
    function R.apply(seq, at, run)
        local SQ, FX = C.SQ, C.FX
        local tracks = seq.tracks
        if tracks == nil then return end
        local lock = tracks.lock
        if lock.on and #lock.keys > 0 then
            local p = R.sample(seq, 'lock', at)
            C.LK.move(seq, p.x, p.y, p.z)
        end
        local fov = tracks.fov
        if fov.on and #fov.keys > 0 then
            local values = R.sample(seq, 'fov', at)
            SQ.drive_fov(values.v)
        end
        local sun = tracks.sun
        if sun.on and #sun.keys > 0 then
            local values = R.sample(seq, 'sun', at)
            FX.set_sun(values.az, values.el)
        end
        local weather = tracks.weather
        if weather.on and #weather.keys > 0 then apply_weather((R.held(weather, at))) end
        local time = tracks.time
        if time.on and #time.keys > 0 then
            local values = R.sample(seq, 'time', at)
            apply_time(values.minute)
        end
        local dof = tracks.dof
        if dof.on and #dof.keys > 0 then
            local values = R.sample(seq, 'dof', at)
            apply_dof((R.held(dof, at)), values)
        end
        local anim = tracks.anim
        if anim.on and #anim.keys > 0 then apply_anim(anim, at, run) end
        if run then R.send_due(seq, at) end
    end

    -- one key put on the scene now (the key's Go to, or a double-click on it)
    function R.go_to(seq, id, k)
        R.reset()
        local SQ, FX = C.SQ, C.FX
        if id == 'cmd' then
            R.send(k)
        elseif id == 'lock' then
            C.LK.move(seq, k.x, k.y, k.z)
        elseif id == 'fov' then
            SQ.use_true_zoom()
            vana.camera.preview('fov', clamp(k.v, 10, 120))
            vana.config.set('camera', 'fov', string.format('%.1f', k.v))
        elseif id == 'sun' then
            FX.set_sun(k.az, k.el)
        elseif id == 'weather' then
            apply_weather(k)
        elseif id == 'time' then
            apply_time(k.minute)
        elseif id == 'dof' then
            apply_dof(k, k)
        elseif id == 'anim' then
            if anim_start(k, 0, true) == false then
                st.anim_pending, st.anim_loop, st.anim_speed = k.stem, k.loop, k.speed -- (played once its files are in: vanacam.lua)
                st.anim_stem = k.stem
            end
        end
        R.reset()
    end

    ---------------------------------------------------------------------------
    -- Recording: a key at the playhead from what is set now
    ---------------------------------------------------------------------------

    function R.add_key(id, quiet)
        local SQ = C.SQ
        local def = R.BY[id]
        if def == nil then return false end
        local values, why = R.capture(id)
        if values == nil then
            C.say(def.name .. ': ' .. tostring(why))
            return false
        end
        local seq = SQ.current()
        local track = seq.tracks[id]
        local at = SQ.snap_time(math.max(0, st.head), false)
        local key
        for _, k in ipairs(track.keys) do
            if math.abs(k.t - at) < 0.02 then
                key = k
                break
            end
        end
        local added = key == nil
        if added then
            key = { t = at }
            track.keys[#track.keys + 1] = key
        elseif id == 'cmd' then
            values = {} -- (one there already keeps what was typed)
        else
            for name in pairs(key) do
                if name ~= 't' then key[name] = nil end
            end
        end
        for name, value in pairs(values) do key[name] = value end
        R.sort(track)
        SQ.claim(seq)
        st.sel_track = id
        for i, k in ipairs(track.keys) do
            if k == key then st.sel_tkey = i end
        end
        SQ.touch()
        SQ.save()
        if not quiet and id == 'cmd' then
            C.say(string.format('Commands key %d %s at %.2f s: click it to %s.', st.sel_tkey, added and 'added' or 'is already', key.t,
                key.text == '' and 'type its command' or 'change its command'))
        elseif not quiet then
            C.say(string.format('%s key %d %s at %.2f s: %s.', def.name, st.sel_tkey, added and 'recorded' or 'recorded again', key.t,
                R.describe(id, key)))
        end
        return true
    end

    -- a key of the track recorded again from what is set now, at its own time
    function R.set_key(id, key)
        local values, why = R.capture(id)
        if values == nil then
            C.say(R.BY[id].name .. ': ' .. tostring(why))
            return false
        end
        for name in pairs(key) do
            if name ~= 't' then key[name] = nil end
        end
        for name, value in pairs(values) do key[name] = value end
        C.SQ.touch()
        C.SQ.save()
        return true
    end

    return R
end
