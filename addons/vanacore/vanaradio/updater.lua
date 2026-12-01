-- VanaRadio updating itself. A while after it loads, in the background, nothing of it blocking the game:
--   check     vanaradio.json from CatsAndBoats/cexi-addons' rolling release (vanaradio-latest; the workflow
--             .github/workflows/vanaradio-release.yaml publishes it): the newest version, its package's address, size
--             and SHA-256. Older or the same as this one: done until the next start
--   download  the package into <VanaCore>\cache\vanaradio\ (vana.http.download: GitHub, and only GitHub, may answer it)
--   verify    its size and SHA-256 against vanaradio.json's: a different file is deleted unopened
--   install   once the window is shut, the package goes to VanaCore (vana.addons.package_update_self), which checks it
--             again, and at the next frame unloads this addon, puts the package in place of its folder (the old one kept
--             in backups\addons) and loads it again. If the new one doesn't load, VanaCore puts the old one back; this file
--             then skips that version until a newer one (or a newer VanaCore).
-- The VanaRadio that loads after it says how it went (vana.addons.package_update_result), in the chat log and a toast.
--
-- A VanaCore without package_update_self has no self-update: VanaRadio says so in the log and goes on as it is.
-- /radio update looks now; /radio update off|on switches it (update.json's on); /radio update from <url>|default points it at
-- a copy of vanaradio.json (http on this PC, or https) for testing. Settings has the same: a button and a switch.
-- The same as VanaStore's updater.lua, whose rules these follow.
local SHA = require('sha256')

return function (C)
    local U = C.U
    local UP = {}

    local HOME = 'https://github.com/CatsAndBoats/cexi-addons/releases/download/vanaradio-latest/vanaradio.json'
    local DELAY = 20                      -- seconds after loading before the first look: the game's start comes first
    local MAX_SIZE = 64 * 1024 * 1024
    -- where the package may come from: GitHub's releases (github.com redirects to its own asset hosts)
    local GITHUB = { ['github.com'] = true, ['objects.githubusercontent.com'] = true,
                     ['release-assets.githubusercontent.com'] = true }

    local function clock() return vana.time.clock() end
    local function log(text) vana.log('self-update: ' .. text) end
    local function state() return C.update.data end -- (update.json: the same for every character)
    local function save() C.update:save() end

    local function host_of(url) return type(url) == 'string' and url:match('^%a+://([^/:]+)') or nil end
    local function local_url(url)
        return type(url) == 'string' and (url:match('^http://127%.0%.0%.1[:/]') or url:match('^http://localhost[:/]')) ~= nil
    end
    local function origin_of(url) return type(url) == 'string' and url:match('^(%a+://[^/]+)') or nil end
    -- whether an address may serve the package: GitHub's over https, or (testing with `from`) the copy's own origin
    local function allowed(url)
        local from = state().from
        if from ~= '' and origin_of(url) ~= nil and origin_of(url):lower() == (origin_of(from) or ''):lower() then return true end
        return type(url) == 'string' and url:match('^https://') ~= nil and GITHUB[(host_of(url) or ''):lower()] == true
    end
    -- a version not to try again (it didn't load, or VanaCore refused it) while VanaCore stays the same
    local function core() return tostring(vana.version or '') end
    local function skip(version)
        state().skip, state().skip_core = tostring(version or ''), core()
    end
    local function skipped(version) return state().skip == version and state().skip_core == core() end

    -- '0.3.10' > '0.3.9': numbers compared part by part, a missing part 0
    function UP.compare(a, b)
        local pa, pb = {}, {}
        for n in tostring(a):gmatch('%d+') do pa[#pa + 1] = tonumber(n) end
        for n in tostring(b):gmatch('%d+') do pb[#pb + 1] = tonumber(n) end
        for i = 1, math.max(#pa, #pb) do
            local x, y = pa[i] or 0, pb[i] or 0
            if x ~= y then return x < y and -1 or 1 end
        end
        return 0
    end

    function UP.supported() return type(vana.addons) == 'table' and type(vana.addons.package_update_self) == 'function' end
    function UP.source() return state().from ~= '' and state().from or HOME end

    -- the job, for the settings' line and a test's eyes: { state = 'check' | 'download' | 'verify' | 'waiting' |
    -- 'installing' | 'current' | 'failed', version, why }
    UP.job = nil

    local function fail(job, why)
        job.state, job.why = 'failed', why
        log(why)
    end

    local function tidy(path)
        pcall(vana.fs.remove, path)
        pcall(vana.fs.remove, path .. '.from')
        pcall(vana.fs.remove, path .. '.part')
    end

    -- nothing of VanaRadio is open that an unload would cut short
    local function idle() return not C.st.open end

    -- inside a task: a file's SHA-256 (lowercase hex), VanaCore's where it has one, or in Lua, a few milliseconds a frame
    local function sha256(path)
        if vana.fs.can_sha256 == true and type(vana.fs.sha256) == 'function' then
            local started, hashing = pcall(vana.fs.sha256, path)
            if started and type(hashing) == 'table' then
                local ok, res = pcall(function () return hashing:await() end)
                if ok and type(res) == 'string' and #res == 64 then return res:lower() end
            end
        end
        local file = io.open(path, 'rb')
        if file == nil then return nil end
        local hash, ended = SHA.new(), false
        while not ended do
            local till = clock() + 0.005
            repeat
                local piece = file:read(4096)
                if piece == nil then ended = true break end
                hash:update(piece)
            until clock() >= till
            if not ended then coroutine.yield() end
        end
        file:close()
        return hash:hex()
    end

    -- vanaradio.json, checked: nil and why when it can't be used
    local function read_info(res)
        local ok, info = pcall(function () return res:json() end)
        if not ok or type(info) ~= 'table' then return nil, "vanaradio.json isn't JSON" end
        if info.name ~= C.name then return nil, 'vanaradio.json is for ' .. tostring(info.name) end
        if type(info.version) ~= 'string' or not info.version:match('^%d+[%.%d]*$') then return nil, 'vanaradio.json gives no version' end
        if type(info.sha256) ~= 'string' or not info.sha256:match('^%x+$') or #info.sha256 ~= 64 then return nil, 'vanaradio.json gives no SHA-256' end
        info.sha256 = info.sha256:lower()
        if type(info.size) ~= 'number' or info.size <= 0 or info.size > MAX_SIZE then return nil, 'vanaradio.json gives no size' end
        if not allowed(info.url) then return nil, 'vanaradio.json names a package at ' .. tostring(host_of(info.url)) .. ', not GitHub' end
        return info
    end

    local function cache_dir() return vana.paths.install .. '\\cache\\vanaradio' end

    local function run(job, forced)
        -- 1. the newest version
        job.state = 'check'
        local url = UP.source()
        local started, request = pcall(vana.http.get, url, { timeout = 20, max_time = 60, max_redirects = 5, strict = true })
        if not started or type(request) ~= 'table' then return fail(job, "the check couldn't start: " .. tostring(request)) end
        local ok, res = pcall(function () return request:await() end)
        if not ok then
            local why = type(res) == 'table' and (res.status and ('GitHub answered ' .. tostring(res.status)) or res.message) or tostring(res)
            return fail(job, "the check didn't finish: " .. tostring(why))
        end
        local info, why = read_info(res)
        if info == nil then return fail(job, why) end
        job.version = info.version
        state().checked = os.time()
        save()
        if UP.compare(info.version, C.version) <= 0 then
            job.state = 'current'
            if forced then C.say('VanaRadio ' .. C.version .. ' is the newest') end
            return
        end
        if skipped(info.version) and not forced then
            job.state, job.why = 'failed', info.version .. " didn't install last time: waiting for a newer one, or a newer VanaCore"
            log(job.why)
            return
        end
        log(string.format('%s is out (this is %s): %s', info.version, C.version, info.url))

        -- 2. the download
        job.state = 'download'
        local dir = cache_dir()
        pcall(vana.fs.create_dir, vana.paths.install .. '\\cache')
        pcall(vana.fs.create_dir, dir)
        local path = dir .. '\\vanaradio-' .. info.version .. '.vcaddon'
        tidy(path)
        started, request = pcall(vana.http.download, info.url, path, { timeout = 30, max_time = 600, max_redirects = 5 })
        if not started or type(request) ~= 'table' then return fail(job, "the download couldn't start: " .. tostring(request)) end
        ok, res = pcall(function () return request:await() end)
        if not ok then
            tidy(path)
            local why2 = type(res) == 'table' and (res.status and ('GitHub answered ' .. tostring(res.status)) or res.message) or tostring(res)
            return fail(job, "the download didn't finish: " .. tostring(why2))
        end
        if type(res) == 'table' and type(res.url) == 'string' and not allowed(res.url) then
            tidy(path)
            return fail(job, 'the download was sent to ' .. tostring(host_of(res.url)) .. ', not GitHub, so it was not used')
        end

        -- 3. the size and the checksum, before anything opens it as a package
        job.state = 'verify'
        local file = io.open(path, 'rb')
        local size = file and file:seek('end') or nil
        if file then file:close() end
        if size ~= info.size then
            tidy(path)
            return fail(job, string.format('the download is %s bytes, not the %d vanaradio.json says, so it was deleted', tostring(size), info.size))
        end
        local got = sha256(path)
        if got ~= info.sha256 then
            tidy(path)
            return fail(job, string.format('the download has SHA-256 %s, not %s, so it was deleted', tostring(got), info.sha256))
        end
        pcall(vana.fs.write, path .. '.from', info.url) -- (where it came from, for VanaCore's record of the install)

        -- 4. once the window is shut: VanaCore puts it in place and loads it, at the next frame
        job.state = 'waiting'
        while not idle() do coroutine.sleep(1) end
        state().pending = path
        state().pending_version = info.version
        save()
        local queued, bad = vana.addons.package_update_self(path)
        if not queued then
            state().pending, state().pending_version = '', ''
            skip(info.version) -- (VanaCore found something wrong with it: not downloaded again at every start)
            save()
            tidy(path)
            return fail(job, 'VanaCore could not install it: ' .. tostring(bad))
        end
        job.state = 'installing'
        log(string.format('%s -> %s: VanaCore puts it in place at the next frame', C.version, info.version))
    end

    -- Look for an update (`forced`: the button or /radio update, which says what it found and tries a skipped version again)
    function UP.check(forced)
        if UP.job and UP.job.state ~= 'current' and UP.job.state ~= 'failed' then return end
        if not UP.supported() then
            if forced then C.say("this VanaCore can't update VanaRadio: VanaCore's own update brings one that can") end
            UP.job = { state = 'failed', why = "this VanaCore can't update addons itself" }
            return
        end
        local job = { state = 'check', at = clock() }
        UP.job = job
        vana.async(function ()
            local ok, err = pcall(run, job, forced)
            if not ok then fail(job, 'something went wrong: ' .. tostring(err)) end
            if forced and job.state == 'failed' then C.say('no update: ' .. tostring(job.why)) end
        end)
    end

    -- What the settings say: a line, and its kind ('ok' | 'busy' | 'warn' | 'dim')
    function UP.status()
        local job = UP.job
        if job == nil then
            local at = state().checked
            if at and at > 0 then return 'Last looked ' .. os.date('%d %b %H:%M', at), 'dim' end
            return state().on and 'Looks for a newer one a little after the game starts' or 'Not looking by itself', 'dim'
        end
        if job.state == 'check' then return 'Looking for a newer VanaRadio...', 'busy' end
        if job.state == 'download' then return 'Downloading ' .. tostring(job.version) .. '...', 'busy' end
        if job.state == 'verify' then return 'Checking the download...', 'busy' end
        if job.state == 'waiting' then return tostring(job.version) .. ' is ready: it goes in when you close this window', 'ok' end
        if job.state == 'installing' then return 'Putting ' .. tostring(job.version) .. ' in...', 'ok' end
        if job.state == 'current' then return 'This is the newest (' .. C.version .. ')', 'ok' end
        return 'No update: ' .. tostring(job.why), 'warn'
    end
    function UP.busy()
        local job = UP.job
        return job ~= nil and job.state ~= 'current' and job.state ~= 'failed'
    end

    -- At load: how the last update went (said once), the package it came from tidied, and the first look in a while
    function UP.start()
        local s = state()
        if s.on == nil then s.on = true end
        s.from = type(s.from) == 'string' and s.from or ''
        s.skip = type(s.skip) == 'string' and s.skip or ''
        s.skip_core = type(s.skip_core) == 'string' and s.skip_core or ''
        s.pending = type(s.pending) == 'string' and s.pending or ''
        s.pending_version = type(s.pending_version) == 'string' and s.pending_version or ''
        s.checked = tonumber(s.checked) or 0
        if s.pending ~= '' then
            tidy(s.pending)
            s.pending = ''
        end
        local result = UP.supported() and type(vana.addons.package_update_result) == 'function' and vana.addons.package_update_result() or nil
        if type(result) == 'table' then
            if result.ok then
                skip('')
                C.say('updated to ' .. C.version .. (result.before ~= '?' and (' (from ' .. result.before .. ')') or ''))
                U.toast('ok', 'VanaRadio updated', C.version, 5, 'circle-check')
                log(string.format('now %s (was %s)', C.version, tostring(result.before)))
            else
                -- (one that didn't install or load is skipped until a newer one: never the same download at every start)
                skip(result.version or s.pending_version)
                C.say("couldn't update to " .. tostring(result.version) .. ': ' .. tostring(result.error))
                log(string.format('%s not installed: %s', tostring(result.version), tostring(result.error)))
            end
        end
        s.pending_version = ''
        save()
        if not UP.supported() then
            log("this VanaCore has no vana.addons.package_update_self, so VanaRadio doesn't update itself")
            return
        end
        if s.on then
            vana.async(function ()
                coroutine.sleep(DELAY)
                UP.check(false)
            end)
        end
    end

    -- /radio update [off|on|from <url>|default]
    function UP.command(rest)
        local word, arg = rest:match('^(%S*)%s*(.-)%s*$')
        word = (word or ''):lower()
        local s = state()
        if word == '' or word == 'now' or word == 'check' then
            C.say('looking for a newer VanaRadio (this is ' .. C.version .. ')...')
            UP.check(true)
        elseif word == 'off' or word == 'on' then
            s.on = word == 'on'
            save()
            C.say('updating itself at start is ' .. word)
        elseif word == 'from' then
            -- a developer's: vanaradio.json from a copy (https, or http on this PC); 'default' is GitHub's again
            local url = arg
            if url == '' or url:lower() == 'default' then s.from = ''
            elseif url:match('^https://') or local_url(url) then s.from = url
            else C.say('from: an https address, or http on this PC (127.0.0.1, localhost)') return end
            save()
            C.say('updates come from ' .. UP.source())
        else
            C.say('/radio update: look now; /radio update off|on; /radio update from <url>|default')
        end
    end

    return UP
end
