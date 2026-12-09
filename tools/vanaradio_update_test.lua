-- VanaRadio's self-update on its own, no game: luajit tools/vanaradio_update_test.lua (from the repository's root)
-- vana.http, vana.fs and the rest are stand-ins; the file hashing is the addon's own (sha256.lua).
package.path = 'addons/vanacore/vanaradio/?.lua;' .. package.path
local SHA = require('sha256')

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

-- the package that "GitHub" serves: any bytes, its size and checksum known
local PACKAGE = ('a package of VanaRadio '):rep(500)
local GOOD = { name = 'vanaradio', version = '1.1.0', size = #PACKAGE, sha256 = SHA.hex_of(PACKAGE),
               url = 'https://github.com/CatsAndBoats/cexi-addons/releases/download/vanaradio-v1.1.0/vanaradio-1.1.0.vcaddon' }

local world
local function fresh(info, options)
    options = options or {}
    world = { installed = nil, log = {}, said = {}, served = PACKAGE, info = info, update_self = options.update_self ~= false }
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
                world.got = url
                return { await = function ()
                    return { json = function () return world.info end }
                end }
            end,
            download = function (url, path)
                world.downloaded = url
                return { await = function ()
                    local f = io.open(path, 'wb')
                    f:write(world.served)
                    f:close()
                    return { url = world.final or url }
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
        for _ = 1, frames or 50 do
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

local function copy(t, patch)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    for k, v in pairs(patch or {}) do c[k] = v end
    return c
end

-- versions
local w = fresh(GOOD)
check('1.10 is newer than 1.9', w.UP.compare('1.10', '1.9'), 1)
check('1.0 is 1.0.0', w.UP.compare('1.0', '1.0.0'), 0)
check('0.9.9 is older than 1.0', w.UP.compare('0.9.9', '1.0'), -1)

-- a newer one: looked for, downloaded, checked, and handed to VanaCore once the window is shut
w = fresh(GOOD)
w.C.st.open = true
w.UP.check(true)
w.run(50)
check('read from GitHub', w.got, 'https://github.com/CatsAndBoats/cexi-addons/releases/download/vanaradio-latest/vanaradio.json')
check('downloaded', w.downloaded, GOOD.url)
check('waits while the window is open', w.UP.job.state, 'waiting')
check('not handed over yet', w.installed, nil)
check('the settings say so', (w.UP.status()):find('goes in when you close', 1, true) ~= nil, true)
w.C.st.open = false
w.run(50)
check('handed to VanaCore', w.installed ~= nil and w.installed:find('vanaradio-1.1.0.vcaddon', 1, true) ~= nil, true)
check('installing', w.UP.job.state, 'installing')
check('remembered for the next start', w.C.update.data.pending_version, '1.1.0')

-- the same or an older one: nothing
w = fresh(copy(GOOD, { version = '1.0.0' }))
w.UP.check(true)
w.run(20)
check('the same version', w.UP.job.state, 'current')
check('nothing downloaded', w.downloaded, nil)
check('said so when asked', w.said[1], 'VanaRadio 1.0.0 is the newest')

-- what must not be installed
w = fresh(copy(GOOD, { sha256 = ('0'):rep(64) }))
w.UP.check(false)
w.run(50)
check('a wrong checksum fails', w.UP.job.state, 'failed')
check('and is not installed', w.installed, nil)

w = fresh(copy(GOOD, { size = GOOD.size + 1 }))
w.UP.check(false)
w.run(50)
check('a wrong size fails', w.UP.job.state, 'failed')
check('and is not installed (size)', w.installed, nil)

w = fresh(copy(GOOD, { url = 'https://example.com/vanaradio-1.1.0.vcaddon' }))
w.UP.check(false)
w.run(50)
check('a package from another host', w.UP.job.state, 'failed')
check('is not downloaded', w.downloaded, nil)

w = fresh(copy(GOOD, { url = 'http://github.com/x/vanaradio.vcaddon' }))
w.UP.check(false)
w.run(50)
check('plain http is refused', w.UP.job.state, 'failed')

w = fresh(copy(GOOD, { name = 'vanastore' }))
w.UP.check(false)
w.run(50)
check("another addon's file is refused", w.UP.job.state, 'failed')

w = fresh(GOOD)
w.final = 'https://evil.example.org/p.vcaddon'
w.UP.check(false)
w.run(50)
check('a redirect off GitHub is refused', w.UP.job.state, 'failed')
check('and is not installed (redirect)', w.installed, nil)

-- a release's redirect to GitHub's asset host is fine
w = fresh(GOOD)
w.final = 'https://release-assets.githubusercontent.com/github-production-release-asset/1'
w.UP.check(false)
w.run(50)
check("GitHub's asset host is allowed", w.installed ~= nil, true)

-- a VanaCore without the call: no update, and it says so
w = fresh(GOOD, { update_self = false })
w.UP.check(true)
w.run(20)
check('no update_self: nothing fetched', w.got, nil)
check('says so', w.said[1] ~= nil and w.said[1]:find("can't update", 1, true) ~= nil, true)
check('the settings say so too', (w.UP.status()):find('No update', 1, true) ~= nil, true)

-- at load: how the last update went, and a version that didn't install is not tried again
w = fresh(GOOD)
w.result = { ok = false, version = '1.1.0', error = 'it did not load' }
w.UP.start()
check('said it failed', w.said[1] ~= nil and w.said[1]:find("couldn't update to 1.1.0", 1, true) ~= nil, true)
w.UP.check(false)
w.run(50)
check('skipped by itself', w.UP.job.state, 'failed')
check('and not downloaded', w.downloaded, nil)
w.UP.job = nil
w.UP.check(true)
w.run(50)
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
w.UP.command('from http://127.0.0.1:8000/vanaradio.json')
check('a test copy on this PC', w.UP.source(), 'http://127.0.0.1:8000/vanaradio.json')
w.UP.command('from http://example.com/x.json')
check('not another host over http', w.UP.source(), 'http://127.0.0.1:8000/vanaradio.json')
w.UP.command('from default')
check('back to GitHub', w.UP.source():find('github.com', 1, true) ~= nil, true)

os.execute('rmdir /s /q "' .. root .. '" 2>nul || rm -rf "' .. root .. '"')
print(('%d checks, %d failed'):format(total, failed))
os.exit(failed == 0 and 0 or 1)
