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
    now = function () if anim.stem == nil then return nil end return { stem = anim.stem, frame = anim.frame, frames = 61, rate = 1, paused = anim.paused } end,
    frame = function (f) anim.frame, anim.paused = f, true end,
    pause = function (on) anim.paused = on end,
    stop = function () anim.stem = nil end,
    playing = function () return anim.stem ~= nil end,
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
    { t = 3.5, race = 2, cat = '', entry = '', stem = '', name = "Game's own", loop = true, speed = 1 },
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
check("Game's own: the clip stopped", anim.stem, nil)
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

-- the clouds' speed: VanaCore's clouds alone, kept between still and ten times, the player's own back after
check('no clouds without True Sky', FX.clouds_on(), false)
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
check('no fov key without true zoom', TR.add_key('fov', true), false)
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

print(('%d checks, %d failed'):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
