-- VanaRadio's volumes on their own, no game: luajit tools/vanaradio_volume_test.lua (from the repository's root)
local make = dofile('addons/vanacore/vanaradio/volume.lua')

local failed, ran = 0, 0
local function check(what, got, want)
    ran = ran + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

-- a pretend game: its options and vanacore.ini (text, as the real one)
local function world(music, effects, ini)
    local w = { options = { [10] = music, [9] = effects }, ini = ini or {}, cfg = { unmute = 50, vol_last = {}, vol_muted = {} } }
    w.M = make({
        cfg = function () return w.cfg end,
        option = function (id, v) if v ~= nil then w.options[id] = v end return w.options[id] end,
        ini = function (key, v) if v ~= nil then w.ini[key] = tostring(v) end return w.ini[key] end,
        changed = function () end,
    })
    function w.at() return tostring(w.options[10]) .. '/' .. tostring(w.options[9]) end
    return w
end
local function extended(world_, ambient, interface)
    return { ['gamesettings.extended'] = '1', ['sound.world'] = world_, ['sound.ambient'] = ambient, ['sound.interface'] = interface }
end

local w = world(40, 70, extended('33', '51', '48'))
check('all five said', w.M.command(''), 'volumes: Music 40, Sound Effects 70, Action Sounds 33, Ambient Sounds 51, Interface Sounds 48')
w.M.command('25') check('a number alone is the music', w.at(), '25/70')
w.M.command('effects 60%') check('effects', w.at(), '25/60')
w.M.command('sfx +5') check('a step up', w.at(), '25/65')
w.M.command('music -30') check('a step down stops at 0', w.at(), '0/65')
w.M.command('all 200') check('all, at most 100', w.at(), '100/100')
w.M.command('action 10') check('action', w.ini['sound.world'], '10')
w.M.command('ambient 20') check('ambient', w.ini['sound.ambient'], '20')
w.M.command('menu 30') check('interface', w.ini['sound.interface'], '30')
check('nonsense', w.M.command('loud'):sub(1, 13), '/radio volume')
check('two numbers', w.M.command('music 5 6'):sub(1, 13), '/radio volume')
check('and nothing set', w.at(), '100/100')

w = world(40, 70)
check('muted', w.M.command('mute'), 'muted: Music 0, Sound Effects 0')
check('restored', w.M.command('mute'), 'restored: Music 40, Sound Effects 70')
w.M.command('mute music') check('one slider', w.at(), '0/70')
w.M.command('music mute') check('and back', w.at(), '40/70')

w = world(0, 70) -- the music turned off by choice
w.M.command('mute') w.M.command('mute')
check('a slider off before the mute stays off', w.at(), '0/70')

w = world(40, 70) -- one turned up by hand in the middle of a mute
w.M.command('mute') w.M.command('music 30') w.M.command('mute') w.M.command('mute')
check('what a mute kept is kept', w.at(), '30/70')

w = world(40, 70)
w.M.command('effects 0') w.M.command('mute') w.M.command('mute')
check('a 0 by command is a choice', w.at(), '40/0')

w = world(0, 0)
w.M.command('mute') check('nothing to go back to: the usual', w.at(), '50/50')

w = world(40, 70, extended('33'))
check('ambient unset is action\'s', w.M.get('ambient'), 33)
w.M.command('action 80') check('and stays where it was', w.ini['sound.ambient'], '33')
w.M.command('action mute') check('a share muted', w.ini['sound.world'], '0')
w.M.command('action mute') check('a share restored', w.ini['sound.world'], '80')

w = world(40, 70)
check('VanaCore\'s off', w.M.command('action 10'):match('needs VanaCore') ~= nil, true)
check('not written', w.ini['sound.world'], nil)
check('only the game\'s two said', w.M.command(''), 'volumes: Music 40, Sound Effects 70')
w = world(nil, nil)
check('nothing readable', w.M.command('mute'), 'the game\'s volumes can\'t be read here')

print(('%d checks, %d failed'):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
