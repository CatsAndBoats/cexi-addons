-- Where VanaRadio's songs start, with no game: luajit tools/vanaradio_player_test.lua (from the repository's root)
-- A pretend music player that keeps each song's place under the id inside its file, as the game does (player.lua).
package.path = 'addons/vanacore/vanaradio/?.lua;' .. package.path
local failed, total = 0, 0
local function check(what, got, want)
    total = total + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

local BASE = 0x10000000
local FROM, MUSIC, ASKED, CHANGE, LEFT = BASE + 0x100, BASE + 0x104, BASE + 0x10C, BASE + 0x110, BASE + 0x114
local OBJ, TABLE = 0x20000000, 0x30000000
local M, now = {}, 100
local function get(a) return M[a] or 0 end
local code, n = {}, 0
vana = { paths = { install = '' }, memory = {
    module = function () return BASE, 0x100000 end,
    find = function (_, _, pattern)
        local want = nil
        if pattern:sub(1, 5) == 'D9 05' then want = { 2, FROM }
        elseif pattern:sub(1, 5) == '8B 15' then want = { 2, LEFT }
        elseif pattern:find('8B 81 94', 1, true) then want = { 2, MUSIC }
        elseif pattern:find('85 C9 74 11', 1, true) then want = { 28, ASKED } M[0x40000100 + 2] = CHANGE
            M[0x40000100 + 28] = ASKED return 0x40000100
        else return nil end
        n = n + 1
        local at = 0x40001000 + n * 0x100
        M[at + want[1]] = want[2]
        return at
    end,
    read_uint32 = get, read_int32 = get, read_float = get, read_uint8 = get, read_string = function () return nil end,
    write_int32 = function (a, v) M[a] = v end, write_float = function (a, v) M[a] = v end,
} }
M[MUSIC], M[LEFT] = OBJ, TABLE
-- the files: a Pivot folder's songs, two with one id between them and one with its own
local IDS = { [108] = 100, [110] = 100, [111] = 111 }
local open = io.open
io.open = function (path, mode)
    local number = tonumber(path:match('^X:\\pack\\music(%d+)%.bgw$'))
    if number == nil then return open(path, mode) end
    local id = IDS[number]
    return { read = function () return 'BGMStream\0\0\0' .. ('\0'):rep(8) .. string.char(id, 0, 0, 0) end, close = function () end }
end
local P = 1024
local C = { U = { clock = function () return now end }, SONGS = { [101] = { 'Battle' }, [102] = { 'Other' },
    [P + 108] = { 'A', dir = 'X:\\pack' }, [P + 110] = { 'B', dir = 'X:\\pack' }, [P + 111] = { 'C', dir = 'X:\\pack' } } }
local PL = require('player')(C)
PL.find()

local LENGTH, RATE = 1000, 44100 -- seconds
M[OBJ + 4], M[OBJ + 0x28], M[OBJ + 0x2C], M[OBJ + 0x37], M[OBJ + 0x20], M[OBJ + 0x94] = 1, RATE, 0, 1, LENGTH * RATE, -1
local base_ids = { [101] = 101, [102] = 100 } -- (102's file has another's id too: a Pivot folder's over the game's own)
local function id_of(song) return song >= 1024 and IDS[song - 1024] or base_ids[song] end
local function at() return math.floor(get(OBJ + 0x98) / RATE + 0.5) end
local function play(seconds)
    for _ = 1, seconds * 10 do
        now = now + 0.1
        M[OBJ + 0x98] = get(OBJ + 0x98) + RATE / 10
        PL.frame()
    end
end
-- the game changes over: the song asked for, half a second later the old one kept and stopped, the new one opened
local function change(song)
    M[ASKED] = song
    for _ = 1, 5 do now = now + 0.1 PL.frame() end
    local old = get(OBJ + 0x94)
    if old >= 0 then M[TABLE + old * 4] = get(OBJ + 0x98) end
    local id = id_of(song)
    M[OBJ + 0x98] = get(TABLE + id * 4)
    M[TABLE + id * 4] = 0
    if get(FROM) > 0 then
        M[OBJ + 0x98] = math.floor(LENGTH * RATE * get(FROM))
        M[FROM] = 0
    end
    M[OBJ + 0x94], M[ASKED - 4] = id, song
    PL.frame()
end
local function pick(song) PL.fresh(song) now = now + 0.1 PL.frame() change(song) end

-- picked: from the beginning, though the one before leaves its place under the same id
pick(P + 108) play(40)
pick(P + 110)
check('picked after another of the same id', at(), 0)
play(30) pick(P + 108)
check('picked again', at(), 0)
check('nothing left set', get(FROM), 0)
-- not picked (a swap, after a battle): its own place, not the one before's
play(50) change(P + 110)
check('a swap: where it was left itself', at(), 30)
play(5) change(P + 108)
check('and back: where that was left', at(), 50)
-- a song not heard since the zone-in: its beginning
PL.zoned()
play(3) change(P + 110)
check('another zone: the beginning', at(), 0)
-- a good id: the game's own doing
play(20) change(P + 111) play(25) change(101) play(10) change(P + 111)
check('its own id: gone on from by the game', at(), 25)
check('the game\'s own too', (function () change(101) return at() end)(), 10)
-- one of the game's own numbers with another's id: known once it has been heard
change(102) play(15)
local left = at()
change(P + 110) play(60) change(102)
check('the game\'s own number, another\'s id', at(), left)
-- picked but not heard (a battle's song first): still from the beginning when it is
PL.fresh(P + 110)
change(101) play(5) change(P + 110)
check('heard later: from the beginning', at(), 0)
-- a start that is set and not used is taken back
M[ASKED] = P + 108 now = now + 0.1 PL.frame()
check('set while changing', get(FROM) > 0, true)
M[ASKED] = 101 now = now + 0.1 PL.frame()
check('taken back when another is asked for', get(FROM), 0)
M[ASKED] = P + 108 now = now + 0.1 PL.frame()
PL.release()
check('and on unload', get(FROM), 0)

-- sent to another place: that place is shown until the game says the same, whatever it says meanwhile
local function shown(song, place) return math.floor((PL.settle(song, place, place and 240 or nil) or -1) + 0.5) end
PL.jumped(71, 100, 240)
check('at once', shown(71, 10), 100)
now = now + 0.1 check('the old place meanwhile', shown(71, 10), 100)
now = now + 0.1 check('nothing', shown(71, nil), 100)
now = now + 0.1 check('the beginning', shown(71, 0), 100)
now = now + 0.2 check('the same for a moment', shown(71, 100.5), 101)
now = now + 0.1 check('and off again', shown(71, 0), 101)
now = now + 0.4 check('there', shown(71, 101), 101)
now = now + 0.4 check('its count behind: not yet', shown(71, 100.45), 101)
now = now + 0.1 check('caught up: the game\'s word', shown(71, 101.7), 102)
now = now + 0.1 check('from then on', shown(71, 50), 50)
PL.jumped(71, 100, 240)
check('another song: its own place', shown(72, 3), 3)
PL.jumped(71, 100, 240)
now = now + 2.1 check('never there: the game\'s word after two seconds', shown(71, 20), 20)
PL.jumped(71, 239.5, 240)
now = now + 1 check('not past the end', shown(71, nil), 240)

print(('%d checks, %d failed'):format(total, failed))
os.exit(failed == 0 and 0 or 1)
