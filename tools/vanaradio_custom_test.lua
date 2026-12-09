-- VanaRadio's own folders (custom.lua) run for real, outside the game, against stand-ins for VanaCore: a folder tree is
-- written, added, numbered, made ready (copied, or turned into a .wav by Windows' Media Foundation, or vorbis.lua for an
-- .ogg) and checked.
--
--   luajit tools/vanaradio_custom_test.lua [work folder] [folder of more music]
--
-- 32-bit LuaJIT, as the game's (the COM calls are __stdcall). The work folder (default: %TEMP%\vanaradio_custom_test) is
-- emptied first. Any .mp3, .ogg, .flac... in the second folder are added too and must all come out as 44.1 kHz stereo.
-- (vorbis.lua was checked against FFmpeg's decoder on files of 22 to 48 kHz, one and two channels, quality -1 to 10: the
-- same frames, about 140 dB apart, which is a float's own rounding.)
package.path = 'addons/vanacore/vanaradio/?.lua;' .. package.path
local ffi = require('ffi')
pcall(ffi.cdef, 'int __stdcall CreateDirectoryA(const char*, void*);')

local checks, failed = 0, 0
local function check(ok, what)
    checks = checks + 1
    if not ok then
        failed = failed + 1
        print('FAIL ' .. what)
    end
end

-- vorbis.lua's inverse MDCT, the fast way, is the slow one
do
    local V = require('vorbis')
    for _, n in ipairs({ 64, 256, 2048 }) do
        local x, a, b = ffi.new('double[?]', n / 2), ffi.new('double[?]', n), ffi.new('double[?]', n)
        for i = 0, n / 2 - 1 do x[i] = math.sin(i * 1.7) + (i % 7) * 0.1 end
        V.imdct(n)(x, a)
        V.imdct_slow(n, x, b)
        local err = 0
        for i = 0, n - 1 do err = math.max(err, math.abs(a[i] - b[i])) end
        check(err < 1e-8, 'the inverse MDCT of ' .. n .. ' (' .. err .. ' out)')
    end
    check(V.lookup1_values(256, 2) == 16 and V.lookup1_values(255, 2) == 15 and V.ilog(0) == 0 and V.ilog(4) == 3, 'Vorbis\' little sums')
    check(V.float32(0x60000001) == 2 ^ (768 - 788) and V.float32(0xE0000001) == -2 ^ (768 - 788), 'Vorbis\' floats')
end

local WORK = (arg[1] or (os.getenv('TEMP') .. '\\vanaradio_custom_test')):gsub('/', '\\')
local MORE = arg[2] and arg[2]:gsub('/', '\\') or nil
local function mkdirs(path)
    local at = ''
    for part in path:gmatch('[^\\]+') do
        at = at == '' and part or (at .. '\\' .. part)
        if not at:match('^%a:$') then ffi.C.CreateDirectoryA(at, nil) end
    end
end
os.execute('rmdir /s /q "' .. WORK .. '" 2>nul')
mkdirs(WORK)
local function exists(path) local f = io.open(path, 'rb') if f then f:close() return true end return false end
local function read(path) local f = io.open(path, 'rb') local s = f and f:read('*a') if f then f:close() end return s end
local function write(path, data) local f = assert(io.open(path, 'wb')) f:write(data) f:close() end

-- the stand-ins
local clock_t = 0
local ticks = 0
local function clock()
    ticks = ticks + 1
    return os.clock()
end
vana = {
    paths = { install = WORK .. '\\install' },
    settings = { register = function (o)
        local function copy(t) local out = {} for k, v in pairs(t) do out[k] = type(v) == 'table' and copy(v) or v end return out end
        return { data = copy(o.defaults), save = function () end }
    end },
    fs = { exists = exists, create_dir = function (p) mkdirs(p) return true end, list = function () return {} end, is_dir = function () return false end },
    config = { get = function () return nil end },
}
mkdirs(vana.paths.install)

local toasts = {}
local C = {
    SONGS = {}, GROUPS = {}, rev = 0, st = { open = true },
    cfg = { rows = {}, radio = { on = false, song = 109, mode = 'repeat' }, favs = {}, playlists = {}, enabled = true },
    U = { clock = clock, toast = function (kind, title, body) toasts[#toasts + 1] = { kind, title, body } end },
    PL = { packs_ok = true, where = function () return nil end },
    fail = function (where, err) print('  (fail) ' .. where .. ': ' .. tostring(err)) end,
}
C.SONGS[109] = { 'Game song', 'original', 180 }
function C.title(song) local s = C.SONGS[song] return s and s[1] or tostring(song) end
C.E = require('engine')({
    songs = C.SONGS, zones = {}, cfg = function () return C.cfg end, clock = clock,
    send = function (slot, song) C.sent = C.sent or {} C.sent[slot] = song end,
    read = function () return nil end, busy = function () return false end, random = function () return 1 end,
    need = function (song, fn) C.CU.need(song, fn) end,
})
C.K = require('packs')(C)
C.CU = require('custom')(C)
local CU = C.CU
CU.start()

-- the folder: songs in it and in folders under it, and files that aren't songs
local function u16(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function u32(n) return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256) end
local function wav(rate, channels, bits, seconds)
    local frames = rate * seconds
    local bps = bits / 8
    local parts = {}
    for i = 0, frames - 1 do
        local v = math.floor(math.sin(i * 2 * math.pi * 440 / rate) * 8000)
        for _ = 1, channels do
            if bits == 16 then parts[#parts + 1] = u16(v % 65536)
            else parts[#parts + 1] = string.char(0, v % 256, math.floor(v / 256) % 256) end -- 24-bit
        end
    end
    local data = table.concat(parts)
    return 'RIFF' .. u32(36 + #data) .. 'WAVE' .. 'fmt ' .. u32(16) .. u16(1) .. u16(channels) .. u32(rate) .. u32(rate * channels * bps)
        .. u16(channels * bps) .. u16(bits) .. 'data' .. u32(#data) .. data
end
local function bgw(seconds)
    -- a header as the game's: BGMStream, the id at 14h, the blocks at 18h, the rate in two halves at 20h and 24h, a block's samples at 2Fh
    local head = 'BGMStream' .. string.rep('\0', 0x14 - 9) .. u32(77) .. u32(44100 * seconds) .. u32(0) .. u32(22050) .. u32(22050)
        .. string.rep('\0', 0x2F - 0x28) .. '\1'
    return head .. string.rep('\0', 4096)
end
local MUSIC = WORK .. '\\My Music'
mkdirs(MUSIC .. '\\Battle\\Bosses')
mkdirs(MUSIC .. '\\Towns')
write(MUSIC .. '\\Plain.wav', wav(44100, 2, 16, 2))
write(MUSIC .. '\\Towns\\Odd.wav', wav(22050, 1, 24, 3))
write(MUSIC .. '\\Battle\\Bosses\\music108.bgw', bgw(10))
write(MUSIC .. '\\notes.txt', 'not a song')
write(MUSIC .. '\\Battle\\fake.mp3', 'not really an mp3')

local function run(limit)
    local n = 0
    repeat
        CU.frame()
        n = n + 1
    until (not CU.busy()) or n > (limit or 100000)
    return n
end

-- added
local ok, count = CU.add(MUSIC)
check(ok == true and count == 4, 'the folder added, with its four files of music (' .. tostring(count) .. ')')
check(select(2, CU.add(MUSIC)) == 'That folder is there already', 'the same folder not added twice')
check(not CU.add(WORK .. '\\nowhere'), 'a folder that isn\'t there not added')
local node = CU.tree[1]
check(node and node.count == 4 and #node.songs == 1 and #node.dirs == 2, 'the tree: a song at the top, two folders under it')
local battle = node.dirs[1]
check(battle.name == 'Battle' and #battle.dirs == 1 and battle.dirs[1].name == 'Bosses' and battle.count == 2, 'Battle, and Bosses under it')
local pack = C.K.list[1]
check(pack and pack.id:match('^custom:%d+$') and pack.album == 'My Music' and #pack.subs == 4, 'a group, with one for each folder with songs')
local ids = {}
for id, s in pairs(C.SONGS) do if s.custom then ids[s[1]] = id end end
check(ids.Plain and ids.Odd and ids.music108 and ids.fake, 'the songs, by their file names')
check(ids.Plain >= 1024 and math.floor(ids.Plain / 1024) == math.floor(ids.Odd / 1024), 'numbered after the game\'s, one folder\'s together')
check(C.SONGS[ids.Plain].ready == false, 'none ready before it\'s used')

-- numbers kept
local before = ids.Odd
write(MUSIC .. '\\Towns\\Aaa new.wav', wav(44100, 2, 16, 1))
CU.rescan()
local new = nil
for id, s in pairs(C.SONGS) do if s[1] == 'Aaa new' then new = id end end
check(C.SONGS[before] and C.SONGS[before][1] == 'Odd', 'a song keeps its number when another comes in')
check(new and new ~= before and C.SONGS[new].custom, 'the new one has a number of its own')

-- made ready: copied, or by Media Foundation
local function made(id) return CU.cache_file(CU.store.data.folders[1], id % 1024) end
CU.need(ids.Plain)
run()
local plain = read(made(ids.Plain))
check(C.SONGS[ids.Plain].ready and plain == read(MUSIC .. '\\Plain.wav'), 'a plain 16-bit .wav is copied as it is')
check(C.SONGS[ids.Plain][3] == 2, 'and its length known (' .. tostring(C.SONGS[ids.Plain][3]) .. ')')
CU.need(ids.music108)
run()
check((read(made(ids.music108)) or ''):sub(1, 9) == 'BGMStream' and C.SONGS[ids.music108][3] == 10, 'a .bgw copied, its length from its header')
local frames = 0
local played = false
CU.need(ids.Odd, function () played = true end)
check(CU.state(ids.Odd) == 'queued', 'waiting its turn')
frames = run()
local odd = read(made(ids.Odd)) or ''
local rate = odd:byte(25) + odd:byte(26) * 256 + odd:byte(27) * 65536
check(C.SONGS[ids.Odd].ready and odd:sub(1, 4) == 'RIFF' and odd:byte(23) == 2 and rate == 44100 and odd:byte(35) == 16,
    'a 24-bit mono 22 kHz .wav turned into 16-bit stereo 44.1 kHz (' .. #odd .. ' bytes, ' .. rate .. ' Hz, ' .. tostring(odd:byte(23)) .. ' ch)')
check(math.abs(#odd - 44 - 3 * 44100 * 4) < 44100 * 4 * 0.1 and C.SONGS[ids.Odd][3] == 3, 'all three seconds of it')
check(played, 'what waited for it done')
check(frames > 1, 'a little each frame (' .. frames .. ' frames)')
CU.need(ids.fake)
run()
check(CU.state(ids.fake) == 'failed' and not C.SONGS[ids.fake].ready and not exists(made(ids.fake)), 'a file Windows can\'t read: failed, nothing left behind')
check(CU.note(ids.fake) == 'Can\'t be played', 'and said so')

-- the engine: a choice not ready is the server's until it is
C.cfg.rows = { { where = 'all', day = new } }
C.E.zone_in(100, { 101, 102, 103, 104, 105 })
check(C.E.want(0) == 101, 'a swap to a song not ready yet: the server\'s, for now')
check(CU.state(new) == 'queued', 'and the song asked for')
run()
check(C.E.want(0) == new, 'the swap heard once it\'s ready')
local song2 = nil
for id, s in pairs(C.SONGS) do if s.custom and not s.ready and s[1] ~= 'fake' then song2 = id end end
check(song2 == nil, 'every song but the broken one ready now')
C.cfg.favs[ids.music108] = true
local _, _, spare, nspare = CU.usage()
check(nspare > 0 and spare > 0, 'Clear Cache would free ' .. tostring(nspare) .. ' files (' .. tostring(spare) .. ' bytes)')
C.CU.clear()
check(not C.SONGS[ids.Odd].ready and not exists(made(ids.Odd)), 'Clear Cache: a song nothing uses deleted')
check(C.SONGS[new].ready and exists(made(new)), 'a swap\'s song kept')
check(C.SONGS[ids.music108].ready and exists(made(ids.music108)), 'a favourite kept')
check(select(4, CU.usage()) == 0, 'and nothing left to clear')
C.cfg.favs[ids.music108] = nil
check(C.E.play(ids.Odd) == true and C.cfg.radio.song ~= ids.Odd, 'played when not ready: it waits')
run()
check(C.cfg.radio.on and C.cfg.radio.song == ids.Odd, 'and plays once it is')
C.E.set_preview(ids.Plain)
check(C.E.preview_wanted == ids.Plain and C.E.preview == nil, 'listening to one not ready: wanted')
C.E.set_preview(nil)
run()
check(C.E.preview == nil, 'and not heard when it was let go of before it was ready')

-- taken out, and back
local folder = CU.store.data.folders[1]
CU.remove(folder)
check(#CU.tree == 0 and C.SONGS[ids.Odd] == nil and #C.K.list == 0, 'removed: its songs and its group gone')
check(not exists(made(ids.Odd)), 'and the files made from them')
CU.add(MUSIC)
local back = nil
for id, s in pairs(C.SONGS) do if s[1] == 'Odd' then back = id end end
check(back == ids.Odd, 'added again: the same numbers, so the swaps that had them have them again')

-- more music (from ffmpeg): every one turned into 44.1 kHz stereo
if MORE then
    local okm, nm = CU.add(MORE)
    check(okm and nm > 0, 'the second folder added (' .. tostring(nm) .. ' songs)')
    for id, s in pairs(C.SONGS) do
        if s.custom and s.src:sub(1, #MORE) == MORE then
            CU.need(id)
            run()
            local f = read(CU.cache_file(CU.store.data.folders[#CU.store.data.folders], id % 1024)) or ''
            local r = #f > 44 and (f:byte(25) + f:byte(26) * 256 + f:byte(27) * 65536) or 0
            local plainwav = s.ext == 'wav' and f:byte(23) == 2 and r == 44100
            check(s.ready and f:sub(1, 4) == 'RIFF' and f:byte(35) == 16 and (plainwav or (f:byte(23) == 2 and r == 44100)),
                s.src:sub(#MORE + 2) .. ': ' .. (s.ready and ('ready, ' .. r .. ' Hz, ' .. tostring(f:byte(23)) .. ' ch, ' .. tostring(s[3]) .. ' s') or ('not ready: ' .. tostring(select(2, CU.state(id))))))
            print(('  %-28s %s'):format(s.src:sub(#MORE + 2), s.ready and (tostring(s[3]) .. ' s, ' .. #f .. ' bytes') or 'failed'))
        end
    end
end

print(('%d checks, %d failed'):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
