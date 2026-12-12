-- VanaRadio's self-update on its own, no game: luajit tools/vanaradio_update_test.lua (from the repository's root)
-- vana.http, vana.fs and the rest are stand-ins; the lists, hashing and package are the addon's own (release.lua).
package.path = 'addons/vanacore/vanaradio/?.lua;' .. package.path
local R = require('release')

local failed, total = 0, 0
local function check(what, got, want)
    total = total + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

local tmp = os.getenv('TEMP') or os.getenv('TMPDIR') or '/tmp'
local root = tmp .. '/vanaradio_update_test_' .. os.time()
os.execute('mkdir "' .. root .. '" 2>nul || mkdir -p "' .. root .. '"')

-- the repository "GitHub" serves: 1.1.0 changes the main file, adds one in a folder, and keeps same.lua
local HOME = 'https://raw.githubusercontent.com/CatsAndBoats/cexi-addons/main/'
local FOLDER = 'addons/vanacore/vanaradio'
local MAIN, SAME, FONT = "addon.name = 'vanaradio'\naddon.version = '1.1.0'\n", ('-- the same\n'):rep(3000), ('\0\1\255'):rep(30000)
local function repo(patch)
    patch = patch or {}
    local served = { ['vanaradio.lua'] = MAIN, ['same.lua'] = SAME, ['fonts/a b.ttf'] = FONT }
    local files = {}
    for path, data in pairs(served) do files[path] = { h = R.sha1(data):sub(1, 6), s = #data } end
    local entry = { launcher = { v = '1.1.0' }, install = 'vanaradio', targets = { 'vanacore' }, manifest = 'manifests/a_vanaradio.json',
                    source = { repo = 'CatsAndBoats/cexi-addons', path = FOLDER } }
    local r = { entry = entry, files = files, served = served,
                lists = { ['addons.json'] = { addons = { a_vanaradio = entry } }, ['manifests/a_vanaradio.json'] = { files = files } } }
    if patch.change then patch.change(r) end
    return r
end
local GOOD = repo()

local function put_file(path, data)
    local f = assert(io.open(path, 'wb'))
    f:write(data)
    f:close()
end
os.execute('mkdir "' .. (root .. '/addons/vanacore/vanaradio'):gsub('/', '\\') .. '" 2>nul')
put_file(root .. '/addons/vanacore/vanaradio/same.lua', SAME)
put_file(root .. '/addons/vanacore/vanaradio/vanaradio.lua', "addon.version = '1.0.0'\n")

local world
local function fresh(info, options)
    options = options or {}
    world = { installed = nil, log = {}, said = {}, repo = info, got = {}, update_self = options.update_self ~= false }
    local fs_ok = {}
    local VANA = {
        version = '0.8.300',
        paths = { install = root },
        time = { clock = os.clock },
        log = function (t) world.log[#world.log + 1] = t end,
        fs = {
            create_dir = function (p) os.execute('mkdir "' .. p .. '" 2>nul') end,
            remove = function (p) os.remove(p) end,
            write = function (p, t) local f = io.open(p, 'wb') if f then f:write(t) f:close() end end,
        },
        http = {
            get = function (url)
                world.got[#world.got + 1] = url
                return { await = function ()
                    local path = url:gsub('^.-/main/', ''):gsub('%%20', ' ')
                    local list, data = world.repo.lists[path], world.repo.served[path:sub(#FOLDER + 2)]
                    if list == nil and data == nil then error({ status = 404 }) end
                    return { url = world.final or url, body = data, json = function () return list end }
                end }
            end,
        },
        addons = {
            package_update_result = function () return world.result end,
        },
        async = function (fn)
            local co = coroutine.create(fn)
            world.tasks = world.tasks or {}
            world.tasks[#world.tasks + 1] = co
        end,
    }
    if world.update_self then
        VANA.addons.package_update_self = function (path)
            world.installed = path
            local f = assert(io.open(path, 'rb'))
            world.package = f:read('*a')
            f:close()
            return true
        end
    end
    vana = VANA
    coroutine.sleep = function () coroutine.yield() end
    local C = {
        name = 'vanaradio', version = '1.0.0',
        U = { toast = function (...) world.toast = { ... } end },
        -- (the character's own settings have nothing of it: at load there may be no character yet)
        cfg = {}, update = { data = { on = true, from = '', skip = '', skip_core = '', pending = '', pending_version = '', checked = 0 },
            save = function () world.saved = (world.saved or 0) + 1 end },
        st = { open = false },
        save = function () world.saved = (world.saved or 0) + 1 end,
        say = function (t) world.said[#world.said + 1] = t end,
    }
    package.loaded['updater'] = nil
    world.C = C
    world.UP = require('updater')(C)
    -- (every background task run through, a frame of the game at a time)
    function world.run(frames)
        for _ = 1, frames or 5000 do
            local live = false
            for _, co in ipairs(world.tasks or {}) do
                if coroutine.status(co) ~= 'dead' then
                    local ok, err = coroutine.resume(co)
                    if not ok then error(err) end
                    live = live or coroutine.status(co) ~= 'dead'
                end
            end
            if not live then return end
        end
    end
    return world
end

-- release.lua: known answers, and VanaStore's the same file
check('SHA-1 of nothing', R.sha1(''), 'da39a3ee5e6b4b0d3255bfef95601890afd80709')
check('SHA-1 of abc', R.sha1('abc'), 'a9993e364706816aba3e25717850c26c9cd0d89d')
check('SHA-1 over blocks', R.sha1(('a'):rep(1000000)), '34aa973cd4c4daa4f61eeb2bdbad27316534016f')
check('CRC-32', bit.tohex(R.crc32('123456789')), 'cbf43926')
local function read(path) local f = assert(io.open(path, 'rb')) local t = f:read('*a') f:close() return t end
check("VanaStore's release.lua is the same", read('addons/vanacore/vanastore/release.lua') == read('addons/vanacore/vanaradio/release.lua'), true)

-- versions
local w = fresh(GOOD)
check('1.10 is newer than 1.9', w.UP.compare('1.10', '1.9'), 1)
check('1.0 is 1.0.0', w.UP.compare('1.0', '1.0.0'), 0)
check('0.9.9 is older than 1.0', w.UP.compare('0.9.9', '1.0'), -1)

-- a newer one: looked for, downloaded, checked, and handed to VanaCore once the window is shut
w = fresh(GOOD)
w.C.st.open = true
w.UP.check(true)
w.run()
check('read from GitHub', w.got[1], HOME .. 'addons.json')
check('then its manifest', w.got[2], HOME .. 'manifests/a_vanaradio.json')
check('then the files that changed, no others', table.concat(w.got, ' ', 3),
    HOME .. FOLDER .. '/fonts/a%20b.ttf ' .. HOME .. FOLDER .. '/vanaradio.lua')
check('waits while the window is open', w.UP.job.state, 'waiting')
check('not handed over yet', w.installed, nil)
check('the settings say so', (w.UP.status()):find('goes in when you close', 1, true) ~= nil, true)
w.C.st.open = false
w.run()
check('handed to VanaCore', w.installed ~= nil and w.installed:find('vanaradio-1.1.0.vcaddon', 1, true) ~= nil, true)
check('installing', w.UP.job.state, 'installing')
check('the package is a zip', w.package:sub(1, 4), 'PK\3\4')
for name, data in pairs({ ['vanaradio.lua'] = MAIN, ['same.lua'] = SAME, ['fonts/a b.ttf'] = FONT }) do
    check('it has ' .. name, w.package:find('vanaradio/' .. name .. data, 1, true) ~= nil, true)
end
if arg[1] then put_file(arg[1], w.package) end -- (for tools/vcaddon/pack.py --check)
check('remembered for the next start', w.C.update.data.pending_version, '1.1.0')

-- the same or an older one: nothing
w = fresh(repo({ change = function (r) r.entry.launcher.v = '1.0.0' end }))
w.UP.check(true)
w.run()
check('the same version', w.UP.job.state, 'current')
check('nothing downloaded', #w.got, 1)
check('said so when asked', w.said[1], 'VanaRadio 1.0.0 is the newest')

-- what must not be installed
local function refused(what, change, gets)
    w = fresh(repo({ change = change }))
    w.UP.check(false)
    w.run()
    check(what .. ': failed', w.UP.job.state, 'failed')
    check(what .. ': not installed', w.installed, nil)
    if gets then check(what .. ': nothing more fetched', #w.got, gets) end
end
refused('a wrong hash', function (r) r.files['vanaradio.lua'].h = '000000' end)
refused('a wrong size', function (r) r.files['vanaradio.lua'].s = #MAIN + 1 end)
refused('a file that is gone', function (r) r.served['vanaradio.lua'] = nil end)
refused("a main file of another version", function (r) r.entry.launcher.v = '1.2.0' end)
refused('a path out of the folder', function (r) r.files['../x.lua'] = { h = '000000', s = 1 } end, 2)
refused('a path with a backslash', function (r) r.files['a\\x.lua'] = { h = '000000', s = 1 } end, 2)
refused('a path with a drive', function (r) r.files['c:x.lua'] = { h = '000000', s = 1 } end, 2)
refused('a file too big', function (r) r.files['big.lua'] = { h = '000000', s = 2 ^ 30 } end, 2)
refused('no main file', function (r) r.files['vanaradio.lua'] = nil end, 2)
refused("another repository's", function (r) r.entry.source.repo = 'someone/else' end, 1)
refused("an Ashita addon's", function (r) r.entry.targets = { 'ashita' } end, 1)
refused('no version', function (r) r.entry.launcher.v = 'new' end, 1)
refused('no manifest', function (r) r.lists['manifests/a_vanaradio.json'] = nil end, 2)

w = fresh(GOOD)
w.final = 'https://evil.example.org/p.vcaddon'
w.UP.check(false)
w.run()
check('a redirect off GitHub is refused', w.UP.job.state, 'failed')
check('and is not installed (redirect)', w.installed, nil)

-- a VanaCore without the call: no update, and it says so
w = fresh(GOOD, { update_self = false })
w.UP.check(true)
w.run()
check('no update_self: nothing fetched', #w.got, 0)
check('says so', w.said[1] ~= nil and w.said[1]:find("can't update", 1, true) ~= nil, true)
check('the settings say so too', (w.UP.status()):find('No update', 1, true) ~= nil, true)

-- at load: how the last update went, and a version that didn't install is not tried again
w = fresh(GOOD)
w.result = { ok = false, version = '1.1.0', error = 'it did not load' }
w.UP.start()
check('said it failed', w.said[1] ~= nil and w.said[1]:find("couldn't update to 1.1.0", 1, true) ~= nil, true)
w.UP.check(false)
w.run()
check('skipped by itself', w.UP.job.state, 'failed')
for _, url in ipairs(w.got) do check('only the list read', url, HOME .. 'addons.json') end -- (by this look and start's own)
w.UP.job = nil
w.UP.check(true)
w.run()
check('tried again when asked', w.installed ~= nil, true)

w = fresh(GOOD)
w.result = { ok = true, before = '0.9.0' }
w.UP.start()
check('said it updated', w.said[1], 'updated to 1.0.0 (from 0.9.0)')
check('and a toast', w.toast ~= nil and w.toast[2], 'VanaRadio updated')

-- at load: the first look comes a while after (a task of its own), unless it's switched off
w = fresh(GOOD)
w.UP.start()
check('a first look is waiting', #w.tasks, 1)
w = fresh(GOOD)
w.C.update.data.on = false
w.UP.start()
check('off: none', #(w.tasks or {}), 0)

-- the commands
w = fresh(GOOD)
w.UP.command('off')
check('off', w.C.update.data.on, false)
check('and kept', w.saved, 1)
w.UP.command('on')
check('on', w.C.update.data.on, true)
w.UP.command('from http://127.0.0.1:8000/main/addons.json')
check('a test copy on this PC', w.UP.source(), 'http://127.0.0.1:8000/main/addons.json')
w.UP.command('from http://example.com/addons.json')
check('not another host over http', w.UP.source(), 'http://127.0.0.1:8000/main/addons.json')
w.UP.command('from https://example.com/vanaradio.json')
check('only an addons.json', w.UP.source(), 'http://127.0.0.1:8000/main/addons.json')
w.UP.command('from default')
check('back to GitHub', w.UP.source(), HOME .. 'addons.json')

os.execute('rmdir /s /q "' .. root .. '" 2>nul || rm -rf "' .. root .. '"')
print(('%d checks, %d failed'):format(total, failed))
os.exit(failed == 0 and 0 or 1)
