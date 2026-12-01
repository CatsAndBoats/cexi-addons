-- VanaRadio's engine on its own, no game: luajit tools/vanaradio_test.lua (from the repository's root)
local dir = 'addons/vanacore/vanaradio/'
local songs, zones = dofile(dir .. 'songs.lua'), dofile(dir .. 'zones.lua')
local make = dofile(dir .. 'engine.lua')

local failed, ran = 0, 0
local function check(what, got, want)
    ran = ran + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

-- a pretend game: the eight songs, a packet taking half a second, the rules the client goes by
local function world(choices)
    local w = { now = 1000, game = { [0] = 0, 0, 0, 0, 212, 111, 126, 0 }, queue = {}, sends = 0, slot = 0, zoning = false, event = false, lose = 0 }
    w.cfg = { enabled = true, respect = true, radio = { on = false, mode = 'repeat', from = 'all', battle = true, elsewhere = true },
        swaps = {}, silent = {}, zones = {}, favs = {} }
    for k, v in pairs(choices or {}) do w.cfg[k] = v end
    w.E = make({
        songs = songs, zones = zones, cfg = function () return w.cfg end, clock = function () return w.now end,
        random = function (n) return 1 + (w.roll or 0) % n end,
        send = function (slot, song)
            w.sends = w.sends + 1
            if w.lose > 0 then w.lose = w.lose - 1 return end
            w.queue[#w.queue + 1] = { slot, song, w.now + 0.5 }
        end,
        read = function () return w.game, w.game[w.slot], w.slot end,
        busy = function (what) return w.zoning or (what == 'event' and w.event) end,
    })
    function w.zone(id, day, night, solo, party, mount)
        local out = w.E.zone_in(id, { day, night or day, solo or 101, party or 103, mount or 212 })
        for i = 1, 5 do w.game[i - 1] = out[i] end
        w.game[5] = 111
        w.run(5)
    end
    function w.server(slot, song) w.game[slot] = w.E.music(slot, song) end
    function w.run(seconds)
        for _ = 1, math.floor(seconds * 2) do
            w.now = w.now + 0.5
            for i = #w.queue, 1, -1 do
                if w.queue[i][3] <= w.now then
                    w.game[w.queue[i][1]] = w.queue[i][2]
                    table.remove(w.queue, i)
                end
            end
            w.E.observe()
            w.E.apply()
            w.E.tick(0.5)
        end
    end
    return w
end

local SANDY, VALKURM, RONFAURE, NEST = 230, 103, 100, 197
check('a town', zones[SANDY][1], 'town')
check('a silent field', zones[VALKURM][3], 0)

-- nothing chosen: nothing changes, nothing is sent
local w = world()
w.zone(SANDY, 107)
w.run(20)
check('untouched', w.game[0], 107)
check('nothing sent', w.sends, 0)
w.server(0, 239)
w.run(5)
check('the server sets a song', w.game[0], 239)
check('still nothing sent', w.sends, 0)

-- swaps by kind of zone, and not where there is no music
w = world({ swaps = { town = 152, field = 109, solo = 125, party = 191 }, silent = { field = 113 } })
w.zone(SANDY, 107)
check('town swap', w.game[0], 152)
check('town swap at night', w.game[1], 152)
check('solo battle', w.game[2], 125)
check('party battle', w.game[3], 191)
w.zone(VALKURM, 0)
check('silent field filled', w.game[0], 113)
w.zone(RONFAURE, 109)
check('field swap', w.game[0], 109)
check('swaps need no sends', w.sends, 0)

-- a zone's own choice first; night apart
w.cfg.zones[VALKURM] = { music = 900, night = 110, battle = 0 }
w.run(1)
w.zone(VALKURM, 0)
check('zone choice by day', w.game[0], 900)
check('zone choice by night', w.game[1], 110)
check('silence in battle', w.game[2], 0)
-- changed while there
w.cfg.zones[VALKURM] = nil
w.run(5)
check('choice taken back', w.game[0], 113)
check('and at night', w.game[1], 113)
check('and in battle', w.game[2], 125)

-- the server's special songs win, until it puts the zone's back
w = world({ swaps = { town = 152, dungeon = 121 }, silent = { dungeon = 109 } })
w.zone(SANDY, 107)
w.server(0, 239)
w.run(3)
check('special wins', w.game[0], 239)
w.server(0, 107)
w.run(3)
check('swap back after it', w.game[0], 152)
w.cfg.respect = false
w.server(0, 239)
w.run(3)
check('unless told not to', w.game[0], 152)
w.cfg.respect = true
w.zone(NEST, 0)
check('silent dungeon', w.game[0], 109)
w.server(0, 136)
w.run(3)
check('special in a silent zone', w.game[0], 136)
w.server(0, 0)
w.run(3)
check('and its end', w.game[0], 109)

-- the radio: everywhere, over special songs, across zones, and back
w = world({ swaps = { town = 152 } })
w.zone(SANDY, 107)
w.E.play(900)
w.run(3)
for slot = 0, 7 do check('radio in slot ' .. slot, w.game[slot], 900) end
w.server(0, 239)
check('radio over special', w.game[0], 900)
w.zone(VALKURM, 0)
for slot = 0, 7 do check('radio after a zone in slot ' .. slot, w.game[slot], 900) end
w.cfg.radio.battle, w.cfg.radio.elsewhere = false, false
w.run(5)
check('not in battle', w.game[2], 101)
check('nor mounted', w.game[4], 212)
check('nor defeated', w.game[5], 111)
check('nor the Mog House', w.game[6], 126)
check('nor fishing', w.game[7], 0)
w.E.stop()
w.run(3)
check('radio off in a silent zone', w.game[0], 0)
w.cfg.radio.battle, w.cfg.radio.elsewhere = true, true
check('no such song', w.E.play(5000), false)
w.E.play(0)
w.run(3)
check('silence', w.game[0], 0)
check('silence in battle too', w.game[3], 0)
w.E.stop()

-- off: all the server's
w.cfg.silent.field = 113
w.run(3)
check('on', w.game[0], 113)
w.cfg.enabled = false
w.run(3)
check('off', w.game[0], 0)

-- mounts: the chocobo's song told from the rest; one another addon took out stays out
w = world({ swaps = { chocobo = 176, mount = 177, dead = 900, mog = 63, fishing = 136 } })
w.zone(RONFAURE, 109)
check('chocobo', w.game[4], 176)
w.server(4, 84)
check('another mount', w.game[4], 177)
check('defeat', w.game[5], 900)
check('Mog House', w.game[6], 63)
check('fishing', w.game[7], 136)
w.server(6, 126)
check('the orchestrion swapped', w.game[6], 63)
w.zone(RONFAURE, 109, 109, 101, 103, 0)
check('mount music taken out', w.game[4], 0)
w.cfg.swaps = {}
w.run(5)
check('fishing back', w.game[7], 0)
check('Mog House back', w.game[6], 126)
check('defeat back', w.game[5], 111)

-- a cutscene sets songs by itself: left alone during it, then taken as the server's
w = world({ swaps = { town = 152 } })
w.zone(SANDY, 107)
w.event = true
w.game[0] = 161
w.run(10)
check('a cutscene keeps its song', w.game[0], 161)
w.game[0] = 107
w.event = false
w.run(6)
check('the zone put back by it: the swap again', w.game[0], 152)
w.event = true
w.game[0] = 161
w.run(3)
w.event = false
w.run(6)
check('a song it leaves behind', w.game[0], 161)
check('radio still gets through', w.E.play(900) and (w.run(3) or true) and w.game[0], 900)

-- a lost packet is sent again
w = world()
w.zone(SANDY, 107)
w.lose = 1
w.cfg.zones[SANDY] = { music = 900 }
w.run(8)
check('lost, then sent again', w.game[0], 900)
check('not for ever', w.sends < 8, true)

-- a mix: one favourite for the visit, the same by day and by night
w = world({ silent = { field = 'mix' }, favs = { [101] = true, [109] = true, [9999] = true } })
w.roll = 1
w.zone(VALKURM, 0)
check('mix', w.game[0], 109)
check('mix by night', w.game[1], 109)
w.roll = 0
w.run(20)
check('mix stays', w.game[0], 109)
w.zone(VALKURM, 0)
check('another at the next visit', w.game[0], 101)
w.cfg.favs = {}
w.zone(VALKURM, 0)
check('no favourites: any song', songs[w.game[0]] ~= nil, true)

-- next, previous, shuffle and playing on
w = world({ favs = { [101] = true, [109] = true, [152] = true } })
w.zone(SANDY, 107)
w.cfg.radio.from = 'favs'
w.E.play(101)
w.E.next(1)
check('next', w.cfg.radio.song, 109)
w.E.next(1)
w.E.next(1)
check('round again', w.cfg.radio.song, 101)
w.E.next(-1)
check('previous', w.cfg.radio.song, 152)
w.cfg.radio.mode = 'next'
w.E.play(101)
w.run(songs[101][3] + 6)
check('plays on', w.cfg.radio.song, 109)
w.cfg.radio.mode = 'shuffle'
for i = 0, 5 do
    local was = w.cfg.radio.song
    w.roll = i
    w.E.next(1)
    check('shuffle never repeats', w.cfg.radio.song ~= was, true)
end
w.cfg.radio.mode = 'repeat'
local song = w.cfg.radio.song
w.run(400)
check('repeat stays', w.cfg.radio.song, song)
w.cfg.radio.mode = 'next'
w.E.play(101)
w.slot = 6
w.game[6] = 126
w.cfg.radio.elsewhere = false
w.run(songs[101][3] + 6)
check('not counted while something else plays', w.cfg.radio.song, 101)

-- a preview, and after it
w = world({ swaps = { town = 152 } })
w.zone(SANDY, 107)
w.E.set_preview(900)
w.run(3)
check('preview', w.game[0], 900)
w.E.set_preview(nil)
w.run(3)
check('after it', w.game[0], 152)

-- loaded in the middle of a zone, and unloaded
w = world({ swaps = { town = 152 } })
w.game[0], w.game[1], w.game[2], w.game[3] = 107, 107, 101, 103
w.E.resume(SANDY, { [0] = 107, 107, 101, 103, 212 }, {}, w.game)
w.run(3)
check('resumed', w.game[0], 152)
check('only what differs is sent', w.sends, 2)
w.E.restore()
w.now = w.now + 1
for _, q in ipairs(w.queue) do w.game[q[1]] = q[2] end
check('restored', w.game[0], 107)

-- between zones nothing is sent
w = world()
w.zone(SANDY, 107)
w.zoning = true
w.cfg.zones[SANDY] = { music = 900 }
w.run(10)
check('zoning: nothing sent', w.sends, 0)
w.E.forget()
w.zoning = false
w.run(5)
check('logged out: nothing sent', w.sends, 0)

-- what is heard can be followed: the place in the song, its end, a song that stops by itself
do
    local real = make
    local function followed(choices)
        local w = nil
        local heard = { song = nil, playing = true, at = 0, length = 100 }
        local restarts = 0
        make = function (env)
            env.where = function () return heard end
            env.restart = function () restarts = restarts + 1 heard.at, heard.playing = 0, true end
            return real(env)
        end
        w = world(choices)
        make = real
        function w.restarts() return restarts end
        w.heard = heard
        return w
    end
    w = followed()
    w.zone(SANDY, 107)
    w.E.play(101)
    w.run(1)
    w.heard.song, w.heard.at = 101, 12
    w.run(1)
    check('the radio is where the song is', w.E.elapsed, 12)
    w.run(3)
    w.heard.at = 50
    w.run(1)
    w.cfg.radio.mode = 'next'
    w.heard.at = 99.8
    w.run(0.5)
    check('the next at the end', w.cfg.radio.song, 102)
    w.heard.song, w.heard.at = nil, 0
    w.run(2)
    check('not while it changes over', w.cfg.radio.song, 102)
    w.heard.song, w.heard.at = 102, 60
    w.run(1)
    w.heard.at = 1
    w.run(0.5)
    check('the next when it comes round', w.cfg.radio.song, 103)
    w.heard.song, w.heard.at = 103, 80
    w.run(3)
    w.E.jumped()
    w.run(0.5)
    w.heard.at = 5
    w.run(3)
    check('moved back by the player: not its end', w.cfg.radio.song, 103)
    w.heard.at = 60
    w.run(1)
    w.E.jumped()
    w.heard.playing = false
    w.run(1.5)
    w.heard.playing = true
    w.run(2)
    check('a silence as it is moved: not its end', w.cfg.radio.song, 103)
    w.heard.playing = false
    w.run(3)
    check('the next when it stops', w.cfg.radio.song, 104)
    w = followed({ swaps = { town = 152 } })
    w.zone(SANDY, 107)
    w.heard.song, w.heard.at = 152, 50
    w.run(1)
    w.heard.playing = false
    w.run(3)
    check('a choice that stops is started again', w.restarts(), 1)
    w.heard.playing = false
    w.run(10)
    check('not again until it has been heard', w.restarts() <= 2, true)
    w = followed()
    w.zone(SANDY, 107)
    w.heard.song = 107
    w.run(1)
    w.heard.playing = false
    w.run(5)
    check('the server\'s own is left', w.restarts(), 0)
end

-- a Pivot folder's songs: a group of their own, out of "all", and choices that outlive the folder
do
    songs[1 * 1024 + 109] = { 'music109 - Ronfaure', 'pivot:pack', 200, dir = 'x' }
    songs[1 * 1024 + 300] = { 'music300', 'pivot:pack', 100, dir = 'x' }
    w = world({ swaps = { town = 1133 }, favs = { [1133] = true } })
    check('not among the game\'s own', #w.E.all_songs(), 220)
    check('its group', #w.E.group_songs('pivot:pack'), 2)
    w.zone(SANDY, 107)
    check('as a swap', w.game[0], 1133)
    check('as a favourite', w.E.favourites()[1], 1133)
    w.cfg.radio.from = 'pivot:pack'
    w.E.play(1133)
    w.E.next(1)
    check('next in the folder', w.cfg.radio.song, 1324)
    w.E.next(1)
    check('and round', w.cfg.radio.song, 1133)
    w.run(3)
    check('in the game', w.game[3], 1133)
    songs[1133], songs[1324] = nil, nil
    w.E.songs_changed()
    w.run(3)
    check('the folder gone: the server\'s', w.game[0], 107)
    check('no such group: all of them', #w.E.playlist(), 220)
end

-- a song file's length
do
    local C = { SONGS = {}, E = {}, U = { clock = os.clock } }
    vana = { settings = { register = function () return { data = { ids = {} } } end } }
    local K = dofile(dir .. 'packs.lua')(C)
    local function le(n) local s = '' for _ = 1, 4 do s = s .. string.char(n % 256) n = math.floor(n / 256) end return s end
    local head = 'BGMStream\0\0\0' .. le(0) .. le(0) .. le(100) .. le(441000) .. le(1) .. le(44100 + 123) .. le(4294967296 - 123) .. le(0x30) .. '\127\16\2\16'
    check('a song\'s length', K.length(head, 0), 160)
    check('its rate in two large halves', K.length(head:sub(1, 32) .. le(4294967296 - 974892112) .. le(974936212) .. head:sub(41), 0), 160)
    check('a .wav inside', K.length('RIFF' .. le(0) .. 'WAVEfmt ' .. le(16) .. '\1\0\2\0' .. le(44100) .. le(176400) .. le(0) .. le(0), 1764044), 10)
    check('not a song', K.length(('x'):rep(48), 100), nil)
end

print(('%d checks, %d failed'):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
