-- VanaCam's sequencer and its scene tracks on their own, no game: luajit tools/vanacam_tracks_test.lua (from the
-- repository's root). seq.lua, tracks.lua and fx.lua as they are; VanaCore, the weather, the hour and the animations
-- pretend.
local dir = 'addons/vanacore/vanacam/'

local failed, ran = 0, 0
local function check(what, got, want)
    ran = ran + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end
local function near(what, got, want, within)
    ran = ran + 1
    if type(got) ~= 'number' or math.abs(got - want) > (within or 1e-6) then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

-- a pretend VanaCore: its settings file, the free camera, the clock
local ini = {}
local said = {}
local ran_lines = {} -- what was sent through chat
local cam = { on = true, have = true, hold = false, x = 0, y = 0, z = 0, yaw = 0, tilt = 0, roll = 0, fov = nil }
local clock = 0
local store_data = {}
vana = {
    config = {
        get = function (section, key) return ini[section .. '|' .. key] end,
        set = function (section, key, value) ini[section .. '|' .. key] = value ~= nil and tostring(value) or nil return true end,
    },
    graphics = { reload = function () end, info = function () return { effects = true, running = 'd3d12' } end },
    settings = { register = function (o)
        local data = store_data[o.name or 'settings'] or {}
        for k, v in pairs(o.defaults or {}) do if data[k] == nil then data[k] = v end end
        store_data[o.name or 'settings'] = data
        return { data = data, save = function () return true end }
    end },
    paths = { install = 'C:\\game' },
    fs = { exists = function () return false end },
    json = { decode = function () return nil end },
    time = { clock = function () return clock end },
    log = function () end,
    chat = { run = function (line) ran_lines[#ran_lines + 1] = line end },
    encoding = { to_shift_jis = function (text) return text end },
    ui = { interface_hidden = function () return false end, set_interface_hidden = function () return true end },
    binds = { list = function () return {} end, add = function () return true end, remove = function () return true end },
    camera = {
        pose = function () if not cam.have then return nil end return cam.x, cam.y, cam.z, cam.yaw, cam.tilt, cam.roll end,
        set_pose = function (x, y, z, yaw, tilt, roll) cam.x, cam.y, cam.z, cam.yaw, cam.tilt, cam.roll = x, y, z, yaw, tilt, roll or 0 return true end,
        preview = function (key, value) if key == 'fov' then cam.fov = value end end,
        hold = function (on) cam.hold = on end,
        state = function () return { on = cam.on, have = cam.have, hold = cam.hold } end,
        free = function () return true end,
    },
}

-- the weather, the hour, the animations: what was asked of them
local weather = { held = nil, sets = 0 }
local W = {
    held = function () return weather.held end,
    name = function (id) return 'weather ' .. id end,
    now = function () return weather.held or 0 end,
    zone = function () return 0 end,
}
local hour = { held = nil, sets = 0 }
local D = {
    held = function () return hour.held end,
    now = function () return hour.held or 720 end,
    set = function (m) hour.held, hour.sets = m, hour.sets + 1 return true end,
}
local anim = { stem = nil, frame = nil, paused = false, picks = 0, loaded = true, plays = {} }
local LIST = { { 'Emotes', { 'Dance', 100 }, { 'Wave', 101 } }, { 'Skills', { 'Slash', 200 } } }
local A = {
    ready = function () return true end,
    list = function () return LIST end,
    pick = function () anim.picks = anim.picks + 1 anim.loaded = false return true end,
    play = function (stem, loop, speed) anim.stem, anim.frame, anim.paused = stem, 0, false anim.plays[#anim.plays + 1] = stem return true end,
    label = function (key) return #key > 3 and key:sub(1, 4) or key end,
    now = function ()
        if anim.stem == nil then return nil end
        if #anim.stem > 3 then return { stem = anim.stem, len = 2.5, frame = 0, frames = 0, rate = 0, paused = anim.paused } end
        return { stem = anim.stem, frame = anim.frame, frames = 61, rate = 1, paused = anim.paused }
    end,
    frame = function (f) anim.frame, anim.paused = f, true end,
    pause = function (on) anim.paused = on end,
    stop = function () anim.stem = nil end,
    playing = function () return anim.stem ~= nil end,
    last = function () return anim.stem end,
}

local cfg = {}
local st = { head = 0, playing = false, pending_play = false, rate = 1, last = 0, scrub = false, drag = nil, driving = false,
    selected = 1, sel_track = nil, sel_tkey = 1, we_hid = false, quiet_on = false, binds_on = false, bound = {},
    anim_cat = 0, anim_entry = 0, anim_stem = '', anim_loop = true, anim_speed = 1, anim_loaded = true }
local C = { cfg = cfg, st = st, W = W, T = D, A = A, AD = {} }
C.say = function (text) said[#said + 1] = text end
C.fail = function (where, err) error(where .. ': ' .. tostring(err)) end
C.keep = function () end
C.me = function () return { race = 2, x = 0, y = 0, z = 0 } end
C.G = { CP = setmetatable({}, { __index = function () return 0 end }) }
C.TL = { orbit_stop = function () end, orbiting = function () return false end, lapsing = function () return false end,
    lapse = function () end }
C.set_weather = function (id) weather.held, weather.sets = id, weather.sets + 1 return true end

package.path = dir .. '?.lua;' .. package.path
C.LK = dofile(dir .. 'lockon.lua')(C)
C.TR = dofile(dir .. 'tracks.lua')(C)
local SQ = dofile(dir .. 'seq.lua')(C)
C.SQ = SQ
local FX = dofile(dir .. 'fx.lua')(C)
C.FX = FX
local TR = C.TR

---------------------------------------------------------------------------------------------------------------------------
-- An older sequence's Zoom keys become its FOV track; a sequence without the lens loses its stray fields of view
---------------------------------------------------------------------------------------------------------------------------

store_data.sequences.sequences = {
    { name = 'Old', mode = 'spline', ends = true, loop = false, spacing = 2, lens = true, keys = {
        { t = 0, x = 0, y = 0, z = 0, yaw = 0, tilt = 0, fov = 40 },
        { t = 4, x = 10, y = 0, z = 0, yaw = 0, tilt = 0, fov = 80 } } },
    { name = 'No lens', mode = 'linear', ends = true, loop = false, spacing = 2, lens = false, keys = {
        { t = 0, x = 0, y = 0, z = 0, yaw = 0, tilt = 0, fov = 30 } } },
}
store_data.sequences.current = 1
local seq = SQ.current()
check('migrated: lens gone', seq.lens, nil)
check('migrated: fov keys', #seq.tracks.fov.keys, 2)
check('migrated: fov value', seq.tracks.fov.keys[2].v, 80)
check('migrated: camera key keeps no fov', seq.keys[1].fov, nil)
check('every track there', #seq.tracks.anim.keys, 0)
SQ.pick(2)
local other = SQ.current()
check('lens off: no fov keys', #other.tracks.fov.keys, 0)
check('lens off: stray fov dropped', other.keys[1].fov, nil)
check('new sequences have tracks', type(SQ.new_sequence('x').tracks.weather), 'table')
SQ.pick(1)
seq = SQ.current()

---------------------------------------------------------------------------------------------------------------------------
-- Curves: the field of view eased, the sun and the hour the short way round, held tracks held
---------------------------------------------------------------------------------------------------------------------------

ini['camera|zoom'] = '1'
local v = TR.sample(seq, 'fov', 2)
near('fov halfway (eased, ends rest)', v.v, 60)
near('fov before the first key', TR.sample(seq, 'fov', -1).v, 40)
near('fov after the last key', TR.sample(seq, 'fov', 9).v, 80)

seq.mode = 'linear'
seq.tracks.sun.keys = { { t = 0, az = 350, el = 10 }, { t = 2, az = 10, el = 50 } }
SQ.touch()
v = TR.sample(seq, 'sun', 1)
near('sun turns the short way (350 to 10 through 0)', v.az, 0, 1e-6)
near('sun height halfway', v.el, 30)
seq.tracks.time.keys = { { t = 0, minute = 1380 }, { t = 2, minute = 60 } }
SQ.touch()
near('the hour runs on through midnight', TR.sample(seq, 'time', 1).minute, 0)
near('a quarter of the way', TR.sample(seq, 'time', 0.5).minute, 1410)
seq.tracks.dof.keys = { { t = 0, on = true, mode = 3, focus = 1, px = 10, range = 0.5 }, { t = 2, on = true, mode = 3, focus = 100, px = 30, range = 0.5 } }
SQ.touch()
near('focus eased on a log scale', TR.sample(seq, 'dof', 1).focus, 10, 1e-6)
near('strength eased', TR.sample(seq, 'dof', 1).px, 20)

seq.tracks.weather.keys = { { t = 1, id = 12, snow = false }, { t = 3, id = 2, snow = true, rain = false } }
check('held: the first before it', TR.held(seq.tracks.weather, 0).id, 12)
check('held: strictly none before it', TR.held(seq.tracks.weather, 0, true), nil)
check('held: the key at its time', TR.held(seq.tracks.weather, 3).id, 2)
check('held: between', TR.held(seq.tracks.weather, 2.5).id, 12)
-- (a key dragged past another: still the latest at or before)
seq.tracks.weather.keys[1].t = 5
check('held: out of order', TR.held(seq.tracks.weather, 4).id, 2)
seq.tracks.weather.keys[1].t = 1
SQ.touch()

check('duration counts the tracks', SQ.duration(seq), 4)
seq.tracks.anim.keys = { { t = 6, race = 2, cat = '', entry = '', stem = 'idl', name = 'Idle', loop = true, speed = 1 } }
SQ.touch()
check('duration to the last track key', SQ.duration(seq), 6)

---------------------------------------------------------------------------------------------------------------------------
-- Playing: each track put on as the playhead passes
---------------------------------------------------------------------------------------------------------------------------

seq.tracks.anim.keys = {
    { t = 0.5, race = 2, cat = 'Emotes', entry = 'Wave', stem = 'wav', name = 'Wave', loop = false, speed = 1 },
    { t = 2.5, race = 2, cat = '', entry = '', stem = 'idl', name = 'Idle', loop = true, speed = 1 },
    { t = 3.5, race = 2, cat = '', entry = '', stem = '', name = 'Stop', loop = true, speed = 1 },
}
SQ.touch()
local cs = vana.camera.state
SQ.toggle_play()
check('playing', st.playing, true)
local function frame(to)
    clock = to
    SQ.update(clock, cs())
end
frame(0)
check('weather put on from the start (its first key)', weather.held, 12)
check('snow as the key has it', FX.snow_forced(), false)
near('fov previewed', cam.fov, 40)
check('sun placed', ini['graphics.effects|sun_free'], '1')
check('sun bearing', ini['graphics.effects|sun_free_az'], '350')
check('the hour held', hour.held, 1380)
check('dof on', ini['graphics.effects|dof.enabled'], nil)
check('dof free focus', ini['graphics.effects|dof_focus'], '1')
check('no clip before its key', anim.stem, nil)
local sets = weather.sets
frame(0.25)
check('the weather is set once per key', weather.sets, sets)
frame(0.6)
check('a clip from another animation: its files picked first', anim.picks, 1)
check('... and not played till they load', anim.stem, nil)
anim.loaded = false
st.anim_loaded = false
frame(0.7)
check('still loading', anim.stem, nil)
st.anim_loaded = true
frame(0.8)
check('loaded: played', anim.stem, 'wav')
near('... from where it would be by now (0.3 s in, 30 frames a second)', anim.frame, 9, 1e-6)
check('... and running', anim.paused, false)
check('the Character page follows it', st.anim_cat .. ':' .. st.anim_entry, '1:2')
frame(2.6)
check('the next clip strung on', anim.stem, 'idl')
check('basic motions need no files', anim.picks, 2)
frame(3.2)
check('weather from the second key', weather.held, 2)
check('snow made to fall', FX.snow_forced(), true)
check('settling snow on', ini['graphics|weather.snow.settle'], '1')
check('rain kept out', FX.rain_held(), false)
frame(3.6)
check('a Stop key: the clip stopped', anim.stem, nil)
frame(7)
check('the end: stopped', st.playing, false)
check('scene left as at the end', weather.held, 2)

-- dragging the playhead poses the clip at its frame
st.scrub, st.head = true, 1.5
frame(7.1)
check('scrubbed onto another animation: its files picked', anim.picks, 3)
st.anim_loaded = true -- (vanacam.lua's frame says so once they're in)
frame(7.15)
check('scrubbed: the clip at the playhead', anim.stem, 'wav')
near('scrubbed: frame 30 (1 s in)', anim.frame, 30, 1e-6)
check('scrubbed: paused', anim.paused, true)
st.head = 1.0
frame(7.2)
near('scrubbed back: frame 15', anim.frame, 15, 1e-6)
st.scrub = false
frame(7.3)
check('camera let go', cam.hold, false)

-- a track switched off plays nothing
seq.tracks.weather.on = false
weather.held = nil
st.head = 0
SQ.toggle_play()
frame(8)
check('a track off: nothing of it', weather.held, nil)
SQ.stop()
seq.tracks.weather.on = true

-- the last clip plays through: its length counts, it isn't posed at the end, and one still loading is waited for
local kept = { cam = seq.keys, tracks = seq.tracks }
local function only_clips(keys)
    seq.keys = {}
    seq.tracks = {}
    TR.fix(seq)
    seq.tracks.anim.keys = keys
    SQ.touch()
    SQ.stop()
    anim.stem, anim.paused, st.anim_loaded = nil, false, true
    st.anim_cat, st.anim_entry, st.head, clock = 0, 0, 0, 100
    SQ.update(clock, cs())
end
only_clips({ { t = 0, race = 2, cat = '', entry = '', stem = 'idl', name = 'Idle', loop = false, speed = 0.5 } })
SQ.toggle_play()
check('one clip alone plays', st.playing, true)
frame(100)
check('... started', anim.stem, 'idl')
near('... its length learned (60 frames, 2 s)', seq.tracks.anim.keys[1].len, 2)
near('... the sequence as long, at half speed', SQ.duration(seq), 4)
frame(103.9)
check('... still playing before its end', st.playing, true)
frame(104.1)
check('... over once it is through', st.playing, false)
check('... and not left posed', anim.paused, false)

only_clips({ { t = 0, race = 2, cat = '', entry = '', stem = 'idl', name = 'Idle', loop = true, speed = 1 },
    { t = 1, race = 2, cat = 'Emotes', entry = 'Wave', stem = 'wav', name = 'Wave', loop = false, speed = 1 } })
SQ.toggle_play()
frame(100)
frame(101.1)
check('the last clip loading: waited for', st.playing, true)
check('... the playhead held at its key', st.head, 1)
st.anim_loaded = false
frame(102)
check('... still waited for', st.playing, true)
st.anim_loaded = true
frame(102.1)
check('... played once loaded', anim.stem, 'wav')
near('... from its start', anim.frame, 0)
frame(103)
check('... on past its key', st.playing, true)
frame(104.2)
check('... to its end', st.playing, false)
check('... running, not posed', anim.paused, false)

only_clips({ { t = 1, race = 2, cat = 'Emotes', entry = 'Wave', stem = 'wav', name = 'Wave', loop = false, speed = 1 } })
SQ.toggle_play()
frame(100)
frame(101.1)
st.anim_loaded = false
frame(105)
check('files that never load: waited for', st.playing, true)
frame(106.2)
check('... but not for ever', st.playing, false)

only_clips({ { t = 1, race = 5, cat = '', entry = '', stem = 'idl', name = 'Idle', loop = false, speed = 1 } })
SQ.toggle_play()
frame(100)
frame(101.1)
frame(101.2)
check("another race's clip isn't waited for", st.playing, false)

only_clips({ { t = 1, race = 2, cat = '', entry = '', stem = 'idl', name = 'Idle', loop = false, speed = 1, len = 2 } })
near('a known length counts', SQ.duration(seq), 3)
seq.tracks.anim.on = false
near('... not with the track off', SQ.duration(seq), 1)
seq.tracks.anim.on = true
seq.loop = true
SQ.toggle_play()
frame(100)
frame(101)
frame(102.9)
local plays = #anim.plays
frame(103.1)
check('looping: from the start once the last clip is through', st.head < 1, true)
check('... nothing played before its key', #anim.plays, plays)
frame(104.1)
check('... and the clip again', #anim.plays, plays + 1)
SQ.stop()
seq.loop = false
seq.keys, seq.tracks = kept.cam, kept.tracks
SQ.touch()
SQ.update(clock, cs())
weather.held = 2
FX.force_snow(true)

-- snow off again: the player's own settings back
FX.force_snow(false)
check('snow off', FX.snow_forced(), false)
check('settle as it was', ini['graphics|weather.snow.settle'], nil)
check('force as it was', ini['graphics|weather.snow.force'], nil)
-- whatever the weather, and over the player's own settings
FX.force_snow(true)
check('snow in a squall', FX.snowing(7), true)
check('over the ticks', ini['graphics|weather.snow.force'], '1')
FX.restore()
for _, name in ipairs({ 'clear', 'sun', 'fog', 'wind', 'light', 'dark' }) do ini['graphics|weather.snow.in.' .. name] = '1' end
check('the ticks: in sunshine', FX.snowing(1), true)
check('the ticks: not in a squall', FX.snowing(7), false)
FX.force_snow(false, 1)
check('off over the ticks', FX.snowing(1), false)
check('... the clouds\' too', FX.snowing(2), false)
FX.force_snow(true)
check('on again', FX.snowing(15), true)
FX.restore()
check('the ticks back', ini['graphics|weather.snow.in.sun'], '1')
for _, name in ipairs({ 'clear', 'sun', 'fog', 'wind', 'light', 'dark' }) do ini['graphics|weather.snow.in.' .. name] = nil end
-- rain: made to fall in clear skies, the game's water kept
check('dry', FX.raining(0), false)
FX.set_rain(true, 0)
check('rain on', FX.raining(0), true)
check('rain forced', ini['graphics|rain.force'], '1')
check('water the game\'s own', ini['graphics|water.style'], '0')
check('rain held', FX.rain_held(), true)
FX.set_rain(false, 0)
check('rain off: the weather\'s own', ini['graphics|rain.force'], nil)
check('water as it was', ini['graphics|water'], nil)
-- kept out of a rainy weather, then the weather's own again
check('raining', FX.raining(6), true)
check('a zone with no rain', FX.raining(6, { [0] = true }), false)
FX.set_rain(false, 6)
check('kept out', ini['graphics|rain.force'], '-1')
check('not raining', FX.raining(6), false)
FX.set_rain(true, 6)
check('its own again', ini['graphics|rain.force'], nil)
check('not held', FX.rain_held(), nil)
-- the player's own Preview rain
FX.restore()
ini['graphics|rain.force'], ini['graphics|water'] = '1', '1'
FX.set_rain(false, 0)
check('previewed rain kept out', FX.raining(0), false)
FX.restore()
check('preview back', ini['graphics|rain.force'], '1')
ini['graphics|rain.force'], ini['graphics|water'] = nil, nil
FX.restore()
check('restored: sun', ini['graphics.effects|sun_free'], nil)

-- VanaCam's settings over /vana's: whatever /vana has, each shows as it says, and /vana's is back after
local function fx_key(key) return ini['graphics.effects|' .. key] end
local function row_of(list, key) for _, row in ipairs(list) do if row.key == key then return row end end end
local theirs = { ['graphics.effects|grade'] = '0.3', ['graphics.effects|clarity'] = '1.5', ['graphics.effects|fog_max'] = '0', ['graphics.effects|fog_start'] = '80',
    ['graphics.effects|threshold'] = '1', ['graphics.effects|sun.enabled'] = '0', ['graphics.effects|sun_moon'] = '0',
    ['graphics|drawdistance.enabled'] = '0', ['graphics|drawdistance'] = '1', ['graphics|lod.range'] = '0.25', ['graphics|nameplates.hideplayers'] = '1',
    ['graphics|weather'] = '0', ['graphics|rain.force'] = '1', ['graphics|weather.snow.in.sun'] = '1', ['camera|zoom'] = '0' }
for key, value in pairs(theirs) do ini[key] = value end
FX.moved(row_of(FX.GRADE, 'sat'), 0)
check('saturation at the whole grade', fx_key('grade'), '1')
FX.moved(row_of(FX.GRADE, 'contrast'), 0.5)
FX.unmoved(row_of(FX.GRADE, 'sat'))
check('... while another slider is moved', fx_key('grade'), '1')
FX.unmoved(row_of(FX.GRADE, 'contrast'))
check('... and theirs after', fx_key('grade'), '0.3')
FX.apply_look(FX.LOOKS[6])
check('a look is the same for all', fx_key('grade') .. fx_key('clarity') .. fx_key('sat'), '100')
FX.clear_look()
check('their colour back', fx_key('grade') .. fx_key('clarity'), '0.31.5')
local fog = row_of(FX.GFX, 'fog')
FX.turn(fog, false)
FX.turn(fog, true)
check('fog on shows', fx_key('fog_max') .. '/' .. fx_key('fog_start'), '0.6/80')
FX.moved(fog, 0.05)
check('fog as thick as it says', fx_key('fog_max') .. '/' .. fx_key('fog_start'), '0.6/0')
FX.moved(row_of(FX.GFX, 'bloom'), 2)
check('bloom glows', fx_key('threshold'), '0.75')
FX.set_sun(90, 30)
check('a placed sun casts', FX.switched(row_of(FX.GFX, 'sun')), true)
check('... at night too', fx_key('sun_moon'), '1')
FX.moved(row_of(FX.GFX, 'sun'), 0.9)
check('... as dark', fx_key('sun_moon_strength'), '0.9')
check('far scenery off', FX.scenery_on(), false)
FX.set_scenery(true)
check('far scenery on', FX.scenery_on(), true)
check('... really far', ini['graphics|drawdistance.enabled'] .. ini['graphics|drawdistance'] .. ini['graphics|lod.range'], '152')
FX.set_scenery(false)
check('... and off', FX.scenery_on(), false)
FX.set_effects_far(true)
check('far effects on', FX.effects_far(), true)
FX.show_nameplates(true)
check('every name shown', ini['graphics|nameplates.hideplayers'], '0')
FX.weather_picked(1)
check('no previewed rain in sunshine', FX.raining(1), false)
check('no ticked snow in a held sunshine', FX.snowing(1, true), false)
check('a held snow snows', FX.snowing(12, true), true)
FX.force_snow(false, 12, true)
check('snow kept out of snow', FX.snowing(12, true), false)
FX.weather_picked(12)
check('picked again, it snows', FX.snowing(12, true), true)
FX.set_rain(false, 6)
check('rain kept out of rain', FX.raining(6), false)
FX.weather_picked(7)
check('a squall picked, it rains', FX.raining(7), true)
SQ.use_true_zoom()
check('true zoom on', SQ.true_zoom(), true)
FX.restore()
for key, value in pairs(theirs) do
    check('back: ' .. key, ini[key], value)
    ini[key] = nil
end
-- an old key on a snowy weather leaves its snow alone; one that says so keeps it out
ini['graphics|weather.snow.force'] = nil
local held_was = weather.held
weather.held = 12
TR.go_to(seq, 'weather', { id = 12, snow = false })
check('an old snow key snows', FX.snowing(12, true), true)
TR.go_to(seq, 'weather', { id = 12, snow = false, no_snow = true })
check('a bare snow key', FX.snowing(12, true), false)
check('captured so', TR.capture('weather').no_snow, true)
weather.held = held_was
FX.restore()

-- the clouds' speed: VanaCore's clouds alone, kept between still and ten times, the player's own back after
check('no clouds without True Sky', FX.clouds_on(), false)
ini['graphics|sky.gameclouds'] = '1'
FX.set_cloud_speed(3)
check('a speed picked: VanaCore\'s clouds on', FX.clouds_on(), true)
check('... the game\'s off', ini['graphics|sky.gameclouds'], '0')
check('... and it\'s moved', FX.cloud_moved(), true)
FX.reset_cloud_speed()
check('reset: True Sky as it was', ini['graphics|sky'], nil)
check('... the game\'s clouds too', ini['graphics|sky.gameclouds'], '1')
check('... and not moved', FX.cloud_moved(), false)
FX.restore()
ini['graphics|sky.gameclouds'] = nil

-- /vana's Effects off: what's turned on here shows, and nothing else of /vana's
do
    local function fxi(key) return ini['graphics.effects|' .. key] end
    local row = {}
    for _, r in ipairs(FX.GFX) do row[r.key] = r end
    ini['graphics|effects'], ini['graphics.effects|refl'] = '0', '1'
    check('asleep: none on', FX.switched(row.bloom), false)
    FX.moved(row.bloom, 3)
    if not FX.switched(row.bloom) then FX.turn(row.bloom, true) end
    check('woken', ini['graphics|effects'], '1')
    check('bloom on', FX.switched(row.bloom), true)
    check('bloom as moved', fxi('bloom'), '3')
    for _, key in ipairs({ 'ao', 'sun', 'refl', 'fog' }) do check('not ' .. key, FX.switched(row[key]), false) end
    check('nor the rays', fxi('rays.enabled'), '0')
    check('nor the grade', FX.switched(FX.GRADE_SWITCH), false)
    FX.apply_look(FX.LOOKS[1])
    check('a look shows', FX.switched(FX.GRADE_SWITCH), true)
    FX.clear_look()
    check('Yours is none', FX.switched(FX.GRADE_SWITCH), false)
    local snap = FX.snapshot()
    FX.restore()
    check('back asleep', ini['graphics|effects'], '0')
    check('rays as they were', fxi('rays.enabled'), nil)
    check('refl as it was', fxi('refl'), '1')
    check('bloom as it was', fxi('bloom'), nil)
    FX.apply_snapshot(snap)
    check('a scene made asleep', ini['graphics|effects'], '1')
    FX.restore()
    local theirs = { bloom = '4', sat = '0' } -- (made by a player with Effects on)
    FX.apply_snapshot(theirs)
    check('another\'s scene: bloom', FX.switched(row.bloom), true)
    check('... its grade', FX.switched(FX.GRADE_SWITCH), true)
    check('... no shadows', FX.switched(row.sun), false)
    check('... the scene itself untouched', theirs['bloom.enabled'], nil)
    FX.apply_snapshot({ ['g:lod'] = 'range' })
    check('the next scene has none', FX.switched(row.bloom), false)
    FX.restore()
    check('asleep again', ini['graphics|effects'], '0')
    for key in pairs(ini) do
        if key:match('^graphics%.effects|.*%.enabled$') then check('left behind: ' .. key, ini[key], nil) end
    end
    ini['graphics|effects'], ini['graphics.effects|refl'] = nil, nil
end
ini['graphics|sky'] = '1'
check('clouds with it', FX.clouds_on(), true)
ini['graphics|sky.clouds'] = '0'
check('clouds switched off', FX.clouds_on(), false)
ini['graphics|sky.clouds'] = nil
check('as made', FX.cloud_speed(), 1)
FX.set_cloud_speed(0)
check('held still', ini['graphics|sky.clouds.speed'], '0')
FX.set_cloud_speed(9.5)
check('nine and a half times', ini['graphics|sky.clouds.speed'], '9.5')
FX.set_cloud_speed(12)
check('no faster than ten times', ini['graphics|sky.clouds.speed'], '10')
FX.restore()
check('restored: not set', ini['graphics|sky.clouds.speed'], nil)
ini['graphics|sky.clouds.speed'] = '2.5'
FX.set_cloud_speed(0.35)
check('slowed', FX.cloud_speed(), 0.35)
FX.restore()
check('restored: the player\'s own', ini['graphics|sky.clouds.speed'], '2.5')
-- (newer VanaCores pick a zone's speed between two: held at one, both the player's own after)
ini['graphics|sky.clouds.speed.min'], ini['graphics|sky.clouds.speed.max'] = '0.5', '1.5'
check('between the two', FX.cloud_speed(), 1)
check('not moved', FX.cloud_moved(), false)
FX.set_cloud_speed(4)
check('both held: least', ini['graphics|sky.clouds.speed.min'], '4')
check('both held: most', ini['graphics|sky.clouds.speed.max'], '4')
check('moved', FX.cloud_moved(), true)
FX.reset_cloud_speed()
check('reset: least', ini['graphics|sky.clouds.speed.min'], '0.5')
check('reset: most', ini['graphics|sky.clouds.speed.max'], '1.5')
check('reset: not moved', FX.cloud_moved(), false)
FX.restore()
ini['graphics|sky.clouds.speed.min'], ini['graphics|sky.clouds.speed.max'] = nil, nil
ini['graphics|sky'], ini['graphics|sky.clouds.speed'] = nil, nil

---------------------------------------------------------------------------------------------------------------------------
-- Recording: a key at the playhead from what is set now
---------------------------------------------------------------------------------------------------------------------------

SQ.pick(1)
seq = SQ.current()
st.head = 2.1
weather.held = 13
check('a weather key recorded', TR.add_key('weather', true), true)
local wk = TR.held(seq.tracks.weather, 2)
check('... snapped to the grid', wk.t, 2)
check('... with the weather shown', wk.id, 13)
check('... and selected', st.sel_track, 'weather')
weather.held = 4
TR.add_key('weather', true)
check('recorded again at the same time: no second key', #seq.tracks.weather.keys, 3)
check('... with the new weather', TR.held(seq.tracks.weather, 2).id, 4)
check('no sun key while the sun is the game\'s', TR.add_key('sun', true), false)
FX.place_sun(true)
FX.set_sun(200, 33)
check('a sun key', TR.add_key('sun', true), true)
check('... its bearing', TR.held(seq.tracks.sun, 2.1).az, 200)
ini['camera|zoom'] = '0'
check('a fov key without true zoom', TR.capture('fov') ~= nil, true)
ini['camera|zoom'] = '1'
ini['camera|fov'] = '33.5'
TR.add_key('fov', true)
check('a fov key', TR.held(seq.tracks.fov, 2.05).v, 33.5)
st.anim_cat, st.anim_entry, st.anim_loop, st.anim_speed = 1, 1, false, 0.5
anim.stem = 'dnc'
TR.add_key('anim', true)
local ak = TR.held(seq.tracks.anim, 2.05)
check('an animation key: its clip', ak.stem, 'dnc')
check('... its category by name', ak.cat, 'Emotes')
check('... its animation by name', ak.entry, 'Dance')
check('... once', ak.loop, false)
check('... at half speed', ak.speed, 0.5)
check('... its race', ak.race, 2)
near('... its length', ak.len, 2)

-- a sequence (a whole animation, effects and sounds: it has a length and no frames)
do
    anim.stem = 'main:1'
    TR.add_key('anim', true)
    local key = TR.held(seq.tracks.anim, 2.05)
    check('a sequence key: its sequence', key.stem, 'main:1')
    check('... by its name', key.name, 'Dance: main')
    anim.stem, anim.paused, key.len = nil, false, nil
    TR.reset()
    TR.apply(seq, key.t, false)
    check('scrubbed onto it: started', anim.stem, 'main:1')
    check('... and held at its start', anim.paused, true)
    check('... its length learned', key.len, 2.5)
    anim.stem, st.anim_stem = nil, 'main:1'
    check('picked in the list and not played: a key that stops', (TR.capture('anim') or {}).stem, '')
end

check('/photo key finds tracks', TR.find('shadows') .. TR.find('Weather') .. TR.find('depth') .. TR.find('anim'), 'sunweatherdofanim')

-- a copy of a sequence: after it, picked, and its keys its own
local first, at = SQ.current()
local keys, count = #first.tracks.sun.keys, #SQ.sequences()
SQ.duplicate(at)
local twin, twin_at = SQ.current()
check('a copy: one more', #SQ.sequences(), count + 1)
check('... after it, and picked', twin_at, at + 1)
check('... its name', twin.name, SQ.name(first, at) .. ' copy')
check('... the same keys', #twin.tracks.sun.keys, keys)
twin.tracks.sun.keys[1].az = 12
check('... but its own', first.tracks.sun.keys[1].az ~= 12, true)

-- deleted keys put back, the last first, each sequence its own
local here = SQ.current()
here.keys = {}
for _, t in ipairs({ 1, 2, 5 }) do here.keys[#here.keys + 1] = { t = t, x = t, y = 0, z = 0, yaw = 0, tilt = 0 } end
SQ.touch()
local suns = #here.tracks.sun.keys
SQ.delete_key(here, nil, 2)
SQ.delete_key(here, 'sun', 1)
check('deleted: a camera key', #here.keys, 2)
check('... and a sun key', #here.tracks.sun.keys, suns - 1)
check('nothing to undo in another sequence', SQ.undo_delete(first), false)
check('undo: the sun key', SQ.undo_delete(here) and #here.tracks.sun.keys, suns)
check('... selected', st.sel_track, 'sun')
here.keys[#here.keys + 1] = { t = 2, x = 7, y = 0, z = 0, yaw = 0, tilt = 0 } -- (another is there by now)
SQ.sort_keys(here)
check('undo: the camera key', SQ.undo_delete(here) and #here.keys, 4)
check('... in order, beside the one there', here.keys[2].t < here.keys[3].t and here.keys[3].t < here.keys[4].t, true)
check('... selected', here.keys[st.selected].x, 2)
check('no more to undo', SQ.undo_delete(here), false)

-- the camera's roll: in a key, the short way round between two, and none in a key from before it
local rolled = SQ.new_sequence('rolled')
rolled.mode = 'linear'
rolled.keys = { { t = 0, x = 0, y = 0, z = 0, yaw = 0, tilt = 0 }, { t = 1, x = 0, y = 0, z = 0, yaw = 0, tilt = 0, roll = 3 },
    { t = 2, x = 0, y = 0, z = 0, yaw = 0, tilt = 0, roll = -3 } }
SQ.touch()
near('roll: an old key is level', select(6, SQ.sample(rolled, 0)), 0)
near('... half way to a rolled one', select(6, SQ.sample(rolled, 0.5)), 1.5)
near('... the short way round', select(6, SQ.sample(rolled, 1.5)), math.pi)
cam.roll = 0.4
SQ.record(rolled, rolled.keys[1])
near('... recorded', rolled.keys[1].roll, 0.4)
cam.roll = 0
SQ.go_to(rolled.keys[2])
near('... and gone to', cam.roll, 3)

-- sequences by zone: each zone lists its own and those with no zone; a key recorded gives an older one this zone
local zone_id = 245
vana.game = { self = function () return 1, zone_id end }
store_data.sequences.sequences = {
    { name = 'Old', keys = { { t = 0, x = 0, y = 0, z = 0, yaw = 0, tilt = 0 } } },
    { name = 'Jeuno', zone = 245, keys = { { t = 0, x = 0, y = 0, z = 0, yaw = 0, tilt = 0 } } },
    { name = 'Sandy', zone = 231, keys = { { t = 0, x = 0, y = 0, z = 0, yaw = 0, tilt = 0 } } },
}
store_data.sequences.picked = {}
SQ.touch()
local names = function ()
    local out = {}
    for i, s in ipairs(SQ.sequences()) do out[i] = s.name end
    return table.concat(out, ',')
end
check('zone: its own and the older', names(), 'Old,Jeuno')
SQ.pick(2)
check('... picked', SQ.current().name, 'Jeuno')
zone_id = 231
check('another zone', names(), 'Old,Sandy')
check('... its own pick', select(2, SQ.current()), 1)
SQ.pick(1)
cam.have = true
SQ.add_key()
check('a key gives the older one this zone', store_data.sequences.sequences[1].zone, 231)
check('... and it leaves Jeuno', (function () zone_id = 245 return names() end)(), 'Jeuno')
check('... Jeuno still picked', SQ.current().name, 'Jeuno')
zone_id = 100
check('a zone with none gets one', names(), 'Sequence 1')
check('... with the zone', SQ.current().zone, 100)
SQ.add('Two')
check('new: in this zone, picked', names() .. '|' .. SQ.current().name, 'Sequence 1,Two|Two')
SQ.duplicate(2)
check('copy: after it', names(), 'Sequence 1,Two,Two copy')
SQ.remove(3)
check('delete', names() .. '|' .. select(2, SQ.current()), 'Sequence 1,Two|2')
zone_id = 245
names()
local left = 0
for _, s in ipairs(store_data.sequences.sequences) do if s.zone == 100 then left = left + 1 end end
check('leaving: the empty ones there go', left, 0)
check('... the others stay', #store_data.sequences.sequences, 3)
vana.game = nil

---------------------------------------------------------------------------------------------------------------------------
-- Weather presets: what's on the screen kept, and put back
---------------------------------------------------------------------------------------------------------------------------

do
    local D12 = vana.graphics
    local zone, real, minute = 100, 18, 1120
    local clouds = '0.600 0.800 1.200 0.900 1'
    ini = {}
    cfg.fx_restore, cfg.presets = nil, nil
    weather.held, hour.held = nil, nil
    D12.sky_clouds = function () return clouds end
    W.ready = function () return true end
    W.shown = function () return weather.held or real end
    W.zone_id = function () return zone end
    W.in_zone = function () return nil end
    D.now = function () return hour.held or minute end
    D.name = function (m) return string.format('%02d:%02d', math.floor(m / 60), m % 60) end
    C.set_weather = function (id)
        weather.held = id
        if id ~= nil then FX.weather_picked(id) end
        return true
    end
    C.set_daytime = function (m) hour.held = m return true end
    C.U = { S = function (v) return v end, P = {}, fonts = function () return {} end }
    C.G.clamp = function (v, lo, hi) return math.max(lo, math.min(hi, v)) end
    vana.imgui = {}
    local TL = dofile(dir .. 'tools.lua')(C)
    ini['graphics|sky'], ini['graphics|rain.force'] = '1', '1'

    check('preset: saved with nothing held', TL.preset_save(''), true)
    local p = TL.presets()[1]
    check('preset: named for what it is', p.name, 'weather 18, 18:40')
    check('preset: its weather', p.weather, 18)
    check('preset: its hour', p.time, 1120)
    check('preset: its rain', p.rain, true)
    check('preset: its clouds', p.clouds, clouds)
    check('preset: no sun placed', p.sun, nil)
    check('preset: none of its own cloud speed', p.speed, nil)
    check('preset: nothing changed by saving', weather.held == nil and hour.held == nil and not FX.changed(), true)
    TL.preset_save('')
    check('preset: a name taken here gets a number', TL.presets()[2].name, 'weather 18, 18:40 (2)')
    TL.preset_save('  Dusk  ')
    check('preset: a name typed', TL.presets()[3].name, 'Dusk')

    zone, real, minute = 200, 0, 300
    ini['graphics|rain.force'], ini['graphics|sky'] = nil, nil
    check('preset: none shown', TL.preset_shown(), nil)
    check('preset: shown', TL.preset_show(1), true)
    check('preset: the weather held', weather.held, 18)
    check('preset: the hour held', hour.held, 1120)
    check('preset: rain made to fall', FX.raining(18), true)
    check('preset: no snow', FX.snowing(18, true), false)
    check('preset: the clouds held', ini['graphics|sky.clouds.held'], clouds)
    check('preset: True Sky on for them', ini['graphics|sky'], '1')
    check('preset: which is shown', TL.preset_shown(), 1)
    hour.held = 720
    check('preset: not once the hour is another', TL.preset_shown(), nil)
    C.set_weather(2)
    check('preset: another weather lets go of its clouds', ini['graphics|sky.clouds.held'], nil)
    TL.preset_show(1)
    TL.preset_off()
    check('preset: off', weather.held == nil and hour.held == nil and TL.preset_shown() == nil, true)
    check('preset: off, its rain too', FX.raining(0), false)
    check('preset: off, its clouds too', ini['graphics|sky.clouds.held'], nil)
    TL.preset_show(1)
    FX.restore()
    check('preset: the camera off puts the settings back', ini['graphics|sky.clouds.held'] == nil and ini['graphics|sky'] == nil and ini['graphics|rain.force'] == nil, true)
    FX.set_sun(200, 35)
    TL.preset_save('Sun')
    FX.restore()
    check('preset: the sun gone with the camera', FX.sun_placed(), false)
    TL.preset_show(4)
    check('preset: the sun placed again', FX.sun_placed() and select(1, FX.sun_angles()) .. ' ' .. select(2, FX.sun_angles()), '200 35')
    TL.preset_show(1)
    check('preset: one without it lets go of it', FX.sun_placed(), false)
    FX.restore()
    TL.preset_delete(4)
    TL.preset_delete(1)
    check('preset: deleted', #TL.presets(), 2)
end

---------------------------------------------------------------------------------------------------------------------------
-- Lock-on: the path moves the camera, the point turns it
---------------------------------------------------------------------------------------------------------------------------

do
    local LK = C.LK
    local function path(keys)
        local s = SQ.new_sequence('Lock')
        s.mode, s.keys = 'linear', keys
        SQ.touch()
        return s
    end
    -- (the camera's y is the height, an entity's z; up is smaller in both)
    local current = SQ.current
    local by = path({ { t = 0, x = -10, y = 0, z = 0, yaw = 1, tilt = 0.5, roll = 0.2 }, { t = 4, x = 10, y = 0, z = 0, yaw = 1, tilt = 0.5, roll = 0.2 } })
    SQ.current = function () return by, 1 end
    check('lock-on: none till placed', LK.point(), nil)
    LK.set(true)
    near('lock-on: placed at the character, its middle', select(2, LK.point()), -1)
    by.lock.dy, by.lock.up = 10, 0
    st.head = 0
    SQ.apply_head(by, true)
    near('lock-on: looks at it from the first key', cam.yaw, math.pi / 4)
    near('lock-on: the path still moves the camera', cam.x, -10)
    near('lock-on: the roll is the path\'s', cam.roll, 0.2)
    st.head = 1
    SQ.apply_head(by, true)
    near('lock-on: looks at it between keys', cam.yaw, math.atan2(10, 5))
    near('lock-on: level with it', cam.tilt, 0)
    by.lock.up = 5
    SQ.apply_head(by, true)
    near('lock-on: up at one higher', cam.tilt, math.atan2(5, math.sqrt(125)))
    LK.set(false)
    SQ.apply_head(by, true)
    near('lock-on: off, the keys\' own rotation', cam.yaw, 1)
    near('lock-on: off, the keys\' own tilt', cam.tilt, 0.5)
    check('lock-on: off keeps its place', by.lock.up, 5)

    -- over it and right by it, at 10 yalms a second: no frame turns the camera far, and it's on it again soon after
    for _, across in ipairs({ 0, 1e-7, 0.02, 0.5, 1.5, 2.5 }) do
        for _, start in ipairs({ -10, -10.03 }) do
            by = path({ { t = 0, x = start, y = -6, z = across, yaw = 0, tilt = 0, roll = 0 }, { t = 2, x = 10, y = -6, z = across, yaw = 0, tilt = 0, roll = 0 } })
            by.lock = { on = true, x = 0, y = 0, z = 0, dx = 0, dy = 0, up = 0 }
            local most, most_tilt, yaw, tilt = 0, 0, nil, nil
            for i = 0, 288 do -- (144 frames a second)
                st.head = i / 144
                SQ.apply_head(by, true)
                if yaw ~= nil then
                    local d = (cam.yaw - yaw + math.pi) % (2 * math.pi) - math.pi
                    most, most_tilt = math.max(most, math.abs(d)), math.max(most_tilt, math.abs(cam.tilt - tilt))
                end
                yaw, tilt = cam.yaw, cam.tilt
            end
            check(('lock-on: no whip %.7f by (%.1f, %.1f degrees a frame)'):format(across, math.deg(most), math.deg(most_tilt)), math.deg(most) < 6 and math.deg(most_tilt) < 3, true)
            near('lock-on: on it at the end', math.cos(cam.yaw - math.atan2(-across, -10)), 1)
        end
    end

    -- the lock-on moved by keys of its own: the camera on one key, turning after it
    by = path({ { t = 0, x = 0, y = 0, z = 0, yaw = 0, tilt = 0, roll = 0 } })
    check('lock-on track: no key before it is placed', TR.add_key('lock', true), false)
    by.lock = { on = true, x = 10, y = 0, z = 0, dx = 0, dy = 0, up = 0 }
    st.head = 0
    check('lock-on track: a key where it is', TR.add_key('lock', true), true)
    by.lock.dy, by.lock.up, st.head = 10, 2, 4
    TR.add_key('lock', true)
    check('lock-on track: two keys', #by.tracks.lock.keys, 2)
    near('lock-on track: the key holds the height', by.tracks.lock.keys[2].z, -2)
    check('lock-on track: found by name', TR.find('lock-on'), 'lock')
    near('lock-on track: the sequence is as long as it', SQ.duration(by), 4)
    st.head = 2
    SQ.apply_head(by)
    near('lock-on track: the camera follows it between keys', cam.yaw, math.atan2(5, 10), 0.01)
    near('lock-on track: up at it too', cam.tilt, math.atan2(1, math.sqrt(125)), 0.01)
    near('lock-on track: the marker is there', by.lock.dy, 5)
    near('lock-on track: and its height', by.lock.up, 1)
    st.head = 4
    SQ.apply_head(by)
    near('lock-on track: on it at the last key', cam.yaw, math.pi / 4)
    by.tracks.lock.on, st.head = false, 0
    SQ.apply_head(by)
    near('lock-on track: off, the marker stays', cam.yaw, math.pi / 4)
    by.tracks.lock.on = true
    by.lock.on = false
    SQ.apply_head(by)
    near('lock-on track: lock-on off, the key\'s own rotation', cam.yaw, 0)
    by.lock.on = true
    LK.move(by, 200, -300, -40)
    local at = LK.now()
    check('lock-on track: moved far, the sliders start from there', by.lock.dx .. ' ' .. by.lock.dy .. ' ' .. by.lock.up, '0 0 1')
    check('lock-on track: and it is there', at.x .. ' ' .. at.y .. ' ' .. at.z, '200 -300 -40')
    by.tracks.lock.keys[1].x = nil
    TR.fix(by)
    check('lock-on track: a broken key is dropped', #by.tracks.lock.keys, 1)
    st.sel_track = nil

    -- the target run past a camera standing still, close by
    by = path({ { t = 0, x = 0, y = -6, z = 0, yaw = 0, tilt = 0, roll = 0 } })
    by.lock = { on = true, x = 0, y = 0, z = 0, dx = 0, dy = 0, up = 0 }
    by.tracks.lock.keys = { { t = 0, x = -10, y = 0.02, z = 0 }, { t = 2, x = 10, y = 0.02, z = 0 } }
    SQ.touch()
    local most, yaw = 0, nil
    for i = 0, 288 do
        st.head = i / 144
        SQ.apply_head(by)
        if yaw ~= nil then most = math.max(most, math.abs((cam.yaw - yaw + math.pi) % (2 * math.pi) - math.pi)) end
        yaw = cam.yaw
    end
    check('lock-on track: no whip as it passes under', math.deg(most) < 6, true)

    -- a path through the point itself, and one key alone
    by = path({ { t = 0, x = 0, y = 0, z = 0, yaw = 0.7, tilt = 0.1, roll = 0 } })
    by.lock = { on = true, x = 0, y = 0, z = 0, dx = 0, dy = 0, up = 0 }
    st.head = 0
    SQ.apply_head(by, true)
    near('lock-on: a camera on the point keeps the key\'s', cam.yaw, 0.7)
    by.lock = { on = true, x = 'far' }
    LK.fix(by)
    check('lock-on: a broken one is dropped', by.lock, nil)
    SQ.current = current
end

---------------------------------------------------------------------------------------------------------------------------
-- Commands: each sent once as the path plays past its key, never by dragging the playhead
---------------------------------------------------------------------------------------------------------------------------
do
    local current = SQ.current
    local by = SQ.new_sequence('Commands')
    SQ.current = function () return by, 1 end
    local function sent()
        local text = table.concat(ran_lines, ' | ')
        for i = #ran_lines, 1, -1 do ran_lines[i] = nil end
        return text
    end
    SQ.stop()
    cfg.snap = true
    st.head, st.scrub, st.rate = 1, false, 1
    check('commands: a key added', TR.add_key('cmd', true), true)
    check('commands: nothing typed yet', by.tracks.cmd.keys[1].text, '')
    by.tracks.cmd.keys[1].text = '/jump'
    TR.add_key('cmd', true)
    check('commands: KF on a key there keeps its command', #by.tracks.cmd.keys .. by.tracks.cmd.keys[1].text, '1/jump')
    by.tracks.cmd.keys = { { t = 0, text = '/first' }, { t = 1, text = '/jump' }, { t = 1.5, text = '' }, { t = 2, text = '!last' } }
    SQ.touch()
    st.head, clock = 0, 100
    SQ.toggle_play()
    frame(100.1)
    check('commands: one at the very start', sent(), '/first')
    frame(100.9)
    check('commands: not before its time', sent(), '')
    frame(101.2)
    check('commands: sent as it is passed', sent(), '/jump')
    frame(101.3)
    check('commands: once', sent(), '')
    frame(103)
    check('commands: one at the very end, none for an empty key', sent(), '!last')
    check('commands: stopped at the end', st.playing, false)
    frame(103.1)
    check('commands: none after', sent(), '')

    st.head, st.scrub = 0.5, true
    frame(103.2)
    st.head = 1.75
    frame(103.3)
    st.scrub = false
    frame(103.4)
    check('commands: dragging the playhead sends none', sent(), '')
    st.head = 1.25
    SQ.toggle_play()
    frame(103.5)
    check('commands: played from part way, none from before', sent(), '')
    frame(104.4)
    check('commands: ... and the rest', sent(), '!last')

    by.loop, st.head = true, 0
    SQ.toggle_play()
    frame(105.9)
    sent()
    frame(106.5)
    check('commands: looped, the last and the first again', sent(), '!last | /first')
    frame(107.5)
    check('commands: ... and on', sent(), '/jump')
    SQ.stop()
    by.loop, by.tracks.cmd.on, st.head = false, false, 0
    SQ.toggle_play()
    frame(110)
    check('commands: switched off, none', sent(), '')
    by.tracks.cmd.on = true
    by.tracks.cmd.keys = { { t = 1, text = 5 }, { t = 2, text = ' /wave\n' } }
    TR.fix(by)
    check('commands: a broken key is dropped, the text made one line', #by.tracks.cmd.keys .. by.tracks.cmd.keys[1].text, '1/wave')
    check('commands: found by name', TR.find('commands') .. TR.find('command') .. TR.find('cmd'), 'cmdcmdcmd')
    SQ.stop()
    SQ.current = current
end

print(('%d checks, %d failed'):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
