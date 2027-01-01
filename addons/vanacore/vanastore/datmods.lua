-- DAT mods: changed game files (a map, a model), listed, installed and kept up to date by the store among the addons.
--
-- The list is datmods.json in CatsAndBoats/cexi-addons, beside addons.json. It says where each file is, so the files can
-- be kept anywhere:
--   { "schema": 1, "mods": [ {
--       "id": "train", "name": ..., "author": ..., "version": "1.0", "updated": "2027-01-01T12:00:00Z",
--       "description": ..., "summary": (a card's two lines; left out, the description's first),
--       "notes": (this version's patch notes), "thumbnail": ..., "previews": [ ... ] (in this repository, as
--       "mods/moghouse/monorail/balcony.jpg", or https links; the first is the page's),
--       "needs": ... (the oldest VanaCore it works on, such as "1.0.0"; left out, any),
--       "files": [ { "path": "ROM/1/20.DAT" (as in the game's folder), "url": "https://...", "size": <bytes>, "sha256": ... } ] } ] }
-- The files are on that repository's one "DAT Mods" release (tag dat-mods). A mod is updated by putting its new file up
-- there and changing its entry; a file and a list that don't match, as while that's done, leave what the player has. What
-- the player has is compared with the list by SHA-256, as the store loads and whenever it asks for the catalog. Nothing
-- comes down until the player presses Update.
--
-- Each goes in <VanaCore>\datmods\<id>\, laid out as the game's folder, with a mod.json saying what it is and its
-- picture, for /vana > Mods > DAT Mods. VanaCore uses the ones switched on ([datmods] <id>=1 in its settings): a new one is
-- switched on as it's installed, and the store's Enable and Disable, and /vana's switch, change it.
return function (C)
    local D, U, I = C.D, C.U, C.I
    local DM = {}
    -- (beside addons.json, wherever /store update from has that come from)
    function DM.url() return (C.UP.source():gsub('addons%.json$', 'datmods.json')) end

    local DELAY = 10 -- seconds after loading before the first look: the game's start comes first
    local EVERY = 15 * 60 -- seconds between looks after it
    local KEPT, MARK = 'datmods.json', 'mod.json'

    local function text(v, fallback) return type(v) == 'string' and v or fallback or '' end
    local function dir_of(a) return vana.paths.install .. '\\datmods\\' .. a.mod end
    local function path_of(a, path) return dir_of(a) .. '\\' .. path:gsub('/', '\\') end
    local function size_of(path)
        local file = io.open(path, 'rb')
        if file == nil then return nil end
        local n = file:seek('end')
        file:close()
        return n
    end

    -- a file a mod may hold: one of the game's own kinds, in its ROM or sound folders, and nothing that leads out of them
    local KINDS = { dat = true, bgw = true, spw = true }
    local function good_path(path)
        if type(path) ~= 'string' or #path > 120 or not path:match('^[%w_/%-]+%.%w+$') or path:find('//', 1, true) then return false end
        local low = path:lower()
        return (low:match('^rom%d*/') or low:match('^sound%d*/')) ~= nil and KINDS[low:match('%.(%w+)$')] == true
    end

    -------------------------------------------------------------------------------
    -- The list
    -------------------------------------------------------------------------------

    -- an address the store may ask: https, or http on this PC for a test
    local function good_link(url)
        return type(url) == 'string' and (url:match('^https://%S+$') or url:match('^http://127%.0%.0%.1[:/]%S*$')) ~= nil
    end

    -- one mod as the store's pages take it (catalog.lua's entry), or nil and why
    local function entry(raw, base)
        local id = type(raw) == 'table' and text(raw.id) or ''
        if not id:match('^[%w_%-]+$') or #id > 40 then return nil, 'a mod with no id' end
        local files, size = {}, 0
        for _, f in ipairs(type(raw.files) == 'table' and raw.files or {}) do
            local sha = type(f) == 'table' and text(f.sha256):lower() or ''
            if type(f) ~= 'table' or not good_path(f.path) or not good_link(f.url) or not sha:match('^%x+$') or #sha ~= 64 or (tonumber(f.size) or 0) <= 0 then
                return nil, id .. ': a file it may not hold, or one with no address, size or checksum'
            end
            files[#files + 1] = { path = f.path, size = tonumber(f.size), sha256 = sha, url = f.url }
            size = size + tonumber(f.size)
        end
        if #files == 0 then return nil, id .. ': no files' end
        local function picture(link)
            link = text(link)
            if link:match('^[%w_%-][%w_%-%./]*$') and not link:find('..', 1, true) then return base .. link end
            return good_link(link) and link or nil
        end
        local thumb, shots = picture(raw.thumbnail), {}
        local updated = text(raw.updated)
        for _, link in ipairs(type(raw.previews) == 'table' and raw.previews or {}) do
            local url = picture(link)
            if url then shots[#shots + 1] = { url = url, thumb = url, w = 16, h = 9, stamp = updated } end
        end
        if thumb and #shots == 0 then shots[1] = { url = thumb, w = 16, h = 9, stamp = updated } end
        if thumb then shots[1].thumb = thumb end
        local title, description = text(raw.name, id), D.plain(text(raw.description))
        local summary = text(raw.summary)
        local a = {
            mod = id, kind = 'dat', slug = 'dat:' .. id, title = title, author = text(raw.author), version = text(raw.version),
            framework = 'dat', framework_name = 'DAT mod', family = 'dat', trusted = true, hosted = true, review = '', scan = '',
            status = 'trusted', compatibility = 'general', summary = summary ~= '' and summary or D.summary_of(description, title),
            description = description, notes = D.plain(text(raw.notes)),
            updated = updated:sub(1, 10), updated_at = updated, created_at = updated, featured = false, flags = {}, shots = shots,
            package = { size = size, sha256 = '' }, files = files, sha = {},
        }
        local needs = text(raw.needs)
        if needs ~= '' and not D.core_at_least(needs) then a.locked = 'core' end
        a.search = (title .. ' ' .. a.author .. ' ' .. a.summary .. ' dat mod'):lower()
        return a
    end

    local function take(doc, base)
        if type(doc) ~= 'table' or type(doc.mods) ~= 'table' or tonumber(doc.schema) ~= 1 then return false end
        local list, seen, pictures, before = {}, {}, {}, {}
        for _, a in ipairs(D.mods) do before[a.mod] = a.sha end
        for _, raw in ipairs(doc.mods) do
            local a, why = entry(raw, base)
            if a and not seen[a.mod] then
                seen[a.mod] = true
                a.sha = before[a.mod] or a.sha
                for _, s in ipairs(a.shots) do pictures[s.url], pictures[s.thumb] = true, true end
                list[#list + 1] = a
            elseif why then
                vana.log('datmods: left out ' .. why)
            end
        end
        D.mod_pictures = pictures
        D.set_mods(list)
        return true
    end

    -------------------------------------------------------------------------------
    -- What's on this PC
    -------------------------------------------------------------------------------

    local function marker(a)
        local ok, doc = pcall(function () return vana.json.decode(D.read_file(dir_of(a) .. '\\' .. MARK, 256 * 1024)) end)
        return ok and type(doc) == 'table' and doc or {}
    end
    -- the files the mod's folder was given when it was installed: path -> SHA-256
    local function given(mark)
        local out = {}
        for _, f in ipairs(type(mark.files) == 'table' and mark.files or {}) do
            if type(f) == 'table' and good_path(f.path) then out[f.path] = text(f.sha256) end
        end
        return out
    end

    -- Whether it's installed, and whether what's there is what the list has. A file's SHA-256 is its own once it has been
    -- worked out (a.sha), and the one it was installed with until then.
    function D.look_mod(a)
        local mark = marker(a)
        local had = given(mark)
        local here, same = false, true
        for path in pairs(had) do here = here or vana.fs.exists(path_of(a, path)) end
        for _, f in ipairs(a.files) do
            local size = size_of(path_of(a, f.path))
            local sha = a.sha[f.path] or had[f.path]
            here = here or size ~= nil
            if size ~= f.size or (sha ~= nil and sha ~= f.sha256) then same = false end
        end
        a.have = here and text(mark.version, '?') or nil
        a.update = here and not same and not a.locked
    end

    -------------------------------------------------------------------------------
    -- Its switch, and what /vana shows of it
    -------------------------------------------------------------------------------

    function DM.enabled(a) return (tonumber(vana.config.get('datmods', a.mod:lower()) or '') or 0) ~= 0 end

    -- when a change to the switch shows, in a sentence
    local function shows()
        local state = vana.graphics and vana.graphics.dat_mods and vana.graphics.dat_mods()
        if state == 'restart' then return 'Restart the game to see it.' end
        if state == 'renderer' then return 'It needs DirectX 11 or 12 (/vana > Graphics > Display).' end
        return nil
    end
    local function set(a, on) vana.config.set('datmods', a.mod:lower(), on and '1' or '0') end
    function DM.switch(a, on)
        set(a, on)
        U.toast('ok', a.title .. (on and ' is on' or ' is off'), on and shows() or 'You see the change the next time you enter the area.', 5, 'circle-check')
    end

    -- inside a task: the name, author and picture in an installed mod's mod.json brought to the list's. Its picture is a copy of the
    -- first one on its page; with none to be had it's left for the next look.
    local function describe(a)
        local mark, shot = marker(a), a.shots[1]
        local there = text(mark.picture) ~= '' and vana.fs.exists(dir_of(a) .. '\\' .. mark.picture)
        if mark.updated == a.updated_at and mark.name == a.title and mark.author == a.author and (there or shot == nil) then return end
        local done = shot == nil
        if shot then
            local url = shot.thumb or shot.url
            local path = D.picture_file(url, shot.stamp)
            if path and not vana.fs.exists(path) then
                vana.fs.create_dir(D.cache_dir())
                pcall(function () vana.http.download(url, path, { timeout = 20, max_time = 90, max_redirects = 2 }):await() end)
            end
            local image = path and D.read_file(path, 16 * 1024 * 1024)
            if image and #image > 0 then
                local name = 'picture.' .. (url:lower():match('%.(png)$') or 'jpg')
                vana.fs.write(dir_of(a) .. '\\' .. name, image)
                mark.picture, done = name, true
            end
        end
        mark.id, mark.name, mark.author = a.mod, a.title, a.author
        if done then mark.updated = a.updated_at end
        vana.fs.write(dir_of(a) .. '\\' .. MARK, vana.json.encode(mark))
    end
    local function describe_installed()
        for _, a in ipairs(D.mods) do
            if a.have and C.jobs[a.slug] == nil then pcall(describe, a) end
        end
    end

    -- inside a task: each installed mod's files hashed, once a session. Where that would be slow
    -- (install.lua, I.quick) the checksum the file was installed with stands.
    local function hash_installed()
        if not I.quick() then return end
        for _, a in ipairs(D.mods) do
            for _, f in ipairs(a.files) do
                local path = path_of(a, f.path)
                if a.sha[f.path] == nil and C.jobs[a.slug] == nil and size_of(path) == f.size then
                    local got = I.sha256(path, {}, f.size)
                    if C.jobs[a.slug] == nil then a.sha[f.path] = got end
                end
            end
        end
        D.look(true)
    end

    -- Asks for the list; nothing waits on it. With no answer the list as it was last read stands, and nothing is said.
    function DM.fetch()
        if DM.fetching then return end
        DM.fetching = true
        local address = DM.url()
        local base, home = address:match('^(.*/)'), address:match('^https://raw%.githubusercontent%.com/') ~= nil
        local function done(doc)
            DM.fetching = false
            if take(doc, base) then
                if home then pcall(vana.settings.write, KEPT, vana.json.encode(doc)) end
            elseif #D.mods == 0 and home then
                local ok, kept = pcall(function () return vana.json.decode(vana.settings.read(KEPT)) end)
                if ok then take(kept, base) end
            end
            D.look(true)
            vana.async(function ()
                describe_installed()
                hash_installed()
            end)
        end
        local ok, request = pcall(vana.http.json, address, { timeout = 15, max_time = 40, max_size = 1024 * 1024, max_redirects = 2 })
        if not ok or type(request) ~= 'table' then return done(nil) end
        request:next(done, function (err)
            vana.log('no datmods.json: ' .. tostring(type(err) == 'table' and (err.status or err.message) or err))
            done(nil)
        end)
    end
    D.fetch_mods = DM.fetch

    function DM.start_up()
        vana.async(function ()
            coroutine.sleep(DELAY)
            if #D.mods == 0 then DM.fetch() end
            while true do
                coroutine.sleep(EVERY)
                -- (the addons too, once the store has been opened)
                if D.state == 'ready' then C.refresh(true) else DM.fetch() end
            end
        end)
    end

    -------------------------------------------------------------------------------
    -- Install and update
    -------------------------------------------------------------------------------

    -- inside a task: every file that differs comes down and is checked, and only then do they go in
    local function run(a, job, temp)
        local want = {}
        job.size, job.done = 0, 0
        for i, f in ipairs(a.files) do
            if size_of(path_of(a, f.path)) ~= f.size or (a.sha[f.path] or given(marker(a))[f.path]) ~= f.sha256 then
                want[#want + 1] = { f = f, temp = D.cache_dir() .. '\\' .. a.mod .. '-' .. i .. '.dat' }
                job.size = job.size + f.size
            end
        end
        vana.fs.create_dir(D.cache_dir())
        for _, w in ipairs(want) do
            local f = w.f
            temp[#temp + 1] = w.temp
            job.state, job.part = 'download', w.temp .. '.part'
            job.request = vana.http.download(f.url, w.temp, { timeout = 30, max_time = 3600, max_redirects = 3 })
            local ok, res = pcall(function () return job.request:await() end)
            job.request, job.part = nil, nil
            if not ok then
                if type(res) == 'table' and res.status == 404 then DM.fetch() end -- (the list may name another by now)
                return I.refuse(job, "The download didn't finish: " .. tostring(type(res) == 'table' and (res.status and ('the server answered ' .. res.status) or res.message) or res))
            end
            job.state, job.progress = 'verify', 0
            local got = I.sha256(w.temp, job, f.size)
            if got ~= f.sha256 then
                vana.log(string.format('%s: %s has sha256 %s; the list says %s', a.slug, f.path, tostring(got), f.sha256))
                DM.fetch() -- (it may have changed since the list was read)
                return I.refuse(job, "The download doesn't match its checksum, so it wasn't installed. Try again in a few minutes")
            end
            job.done = job.done + f.size
        end
        job.state, job.progress = 'install', nil
        local fresh, old = a.have == nil, given(marker(a))
        for _, w in ipairs(want) do
            local path = path_of(a, w.f.path)
            vana.fs.create_dir(path:match('^(.*)\\'))
            os.remove(path)
            if not os.rename(w.temp, path) then
                return I.refuse(job, "The file couldn't be replaced: the game may be using it. Go to another area and try again")
            end
            a.sha[w.f.path] = w.f.sha256
        end
        -- (files the mod no longer has)
        for _, f in ipairs(a.files) do old[f.path] = nil end
        for path in pairs(old) do os.remove(path_of(a, path)) end
        local files, was = {}, marker(a)
        for i, f in ipairs(a.files) do files[i] = { path = f.path, size = f.size, sha256 = f.sha256 } end
        vana.fs.write(dir_of(a) .. '\\' .. MARK, vana.json.encode({ id = a.mod, name = a.title, author = a.author, version = a.version, picture = was.picture,
            updated = was.updated, files = files }))
        pcall(describe, a)
        C.jobs[a.slug] = nil
        D.look(true)
        if fresh then -- (an update leaves the switch as the player has it)
            set(a, true)
            U.toast('ok', a.title .. ' is installed', shows() or "It's on: you see it the next time you enter the area.", 10, 'circle-check')
        else
            U.toast('ok', 'Updated', a.title .. ' ' .. a.version, 4, 'circle-check')
        end
        vana.log(string.format('%s %s %s', fresh and 'installed' or 'updated', a.slug, a.version))
    end

    function DM.start(a)
        local job = C.jobs[a.slug]
        if a.locked or (job and job.state ~= 'refused') then return end
        job = { slug = a.slug, state = 'download' }
        C.jobs[a.slug] = job
        vana.async(function ()
            local temp = {}
            local ok, err = pcall(run, a, job, temp)
            if not ok then I.refuse(job, 'Something went wrong: ' .. tostring(err)) end
            for _, path in ipairs(temp) do os.remove(path) end
        end)
    end

    return DM
end
