-- Downloads: files a VanaCore feature uses that don't ship with VanaCore and aren't addons, such as Stone Relief's
-- textures (/vana > Mods > Stone Relief). Each is a manifest.json on CatsEyeXI's R2, naming its zips with their sizes
-- and SHA-256s, fetched into a folder of VanaCore's. What it's for picks them up from there itself (Stone Relief: as
-- the game starts, src\core\relief_pack.hpp in VanaCore).
--
-- A zip's name holds its hash, so a new pack has new names: a zip the folder has at the manifest's size is the one
-- the manifest means, and only the others come down. Each is checked against the manifest's SHA-256 before it's kept
-- (install.lua's checksum: VanaCore's own where it has one), and zips the manifest no longer names are removed, so the
-- folder holds one pack. Loaded by vanastore.lua with the table every part shares (C); its page is views.lua's
-- 'downloads' view.
local imgui = vana.imgui

return function (C)
    local U, G, L = C.U, C.G, C.L
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32, mix = U.S, U.u32, U.mix

    local DL = {}
    local HOME = 'https://launcher.catseyexi.com/'
    local ORIGIN = HOME -- (where the manifests and their zips are: DL.set_origin)

    -- what there is: a manifest each (its path under ORIGIN), and the folder of VanaCore's it fills
    DL.LIST = {
        {
            id = 'stone-relief',
            title = 'Stone Relief textures',
            desc = "Paving with real depth, kerbs where paving changes, and floors without seams, for VanaCore's Stone Relief "
                .. '(/vana > Mods). Towns and some dungeons so far. They show from the next game start.',
            path = 'stone-relief/manifest.json',
            folder = 'textures\\stone-relief',
        },
    }
    for _, item in ipairs(DL.LIST) do
        item.state = 'unknown' -- unknown, checking, missing, update, ready, error
        item.search = (item.title .. ' ' .. item.desc):lower()
    end

    local function clock() return vana.time.clock() end
    local function folder_of(item) return vana.paths.install .. '\\' .. item.folder end
    local function manifest_of(item) return ORIGIN .. item.path end
    local function base_of(item) return manifest_of(item):match('^(.*/)') end

    -- a developer's: the manifests from a copy on this PC (http on 127.0.0.1 or localhost, or https); '' is R2 again.
    -- Returns where they come from now.
    function DL.set_origin(url)
        url = type(url) == 'string' and url:gsub('/+$', '') or ''
        local ok = url:match('^https://[%w%.%-]+:?%d*$') or url:match('^http://127%.0%.0%.1:?%d*$') or url:match('^http://localhost:?%d*$')
        ORIGIN = ok and (url .. '/') or HOME
        for _, item in ipairs(DL.LIST) do item.checked_at, item.state, item.job = nil, 'unknown', nil end
        return ORIGIN
    end
    local function mb(bytes) return string.format(bytes >= 10485760 and '%.0f MB' or '%.1f MB', bytes / 1048576) end

    local function size_of(path)
        local file = io.open(path, 'rb')
        if file == nil then return nil end
        local n = file:seek('end')
        file:close()
        return n
    end

    -- a manifest's file: a plain zip name (nothing that leaves the folder), its size and SHA-256
    local function valid(f)
        return type(f) == 'table' and type(f.name) == 'string' and #f.name < 120 and f.name:match('^[%w_%-%.]+%.zip$') ~= nil
            and not f.name:find('..', 1, true) and tonumber(f.size) ~= nil and type(f.sha256) == 'string'
            and f.sha256:match('^%x+$') ~= nil and #f.sha256 == 64
    end

    -- the manifest's zips the folder lacks (or has at another size): item.want, item.total; item.have: all of them there
    local function plan(item, manifest)
        local files = type(manifest) == 'table' and manifest.files or nil
        if type(files) ~= 'table' or #files == 0 then error('its list of files is empty', 0) end
        local want, total, all = {}, 0, 0
        for _, f in ipairs(files) do
            if not valid(f) then error('its list names a file it may not: ' .. tostring(type(f) == 'table' and f.name), 0) end
            local size = tonumber(f.size)
            all = all + size
            if size_of(folder_of(item) .. '\\' .. f.name) ~= size then
                want[#want + 1] = { name = f.name, size = size, sha256 = f.sha256:lower() }
                total = total + size
            end
        end
        item.files, item.want, item.total, item.size = files, want, total, all
        item.version = tostring(manifest.version or '')
        local any = false
        for _, name in ipairs(vana.fs.list(folder_of(item), '.*\\.zip', 'files') or {}) do any = any or name ~= nil end
        item.state = #want == 0 and 'ready' or (any and 'update' or 'missing')
    end

    -- Reads the manifests again (the page shown, or ten minutes on).
    function DL.check(force)
        for _, item in ipairs(DL.LIST) do
            local busy = item.job and item.job.state ~= 'refused'
            if not busy and item.state ~= 'checking' and (force or clock() - (item.checked_at or -1e9) > 600) then
                item.state, item.why, item.checked_at = 'checking', nil, clock()
                vana.http.json(manifest_of(item), { timeout = 20 }):next(function (manifest)
                    plan(item, manifest)
                end, function (err)
                    item.state = 'error'
                    item.why = type(err) == 'table' and (err.status and ('the server answered ' .. tostring(err.status)) or err.message or err.code) or tostring(err)
                    vana.log(item.id .. ': ' .. manifest_of(item) .. ': ' .. tostring(item.why))
                end)
            end
        end
    end

    -- zips of an older pack, gone from the manifest: VanaCore takes every zip in the folder
    local function prune(item)
        local keep = {}
        for _, f in ipairs(item.files or {}) do keep[f.name:lower()] = true end
        for _, name in ipairs(vana.fs.list(folder_of(item), '', 'files') or {}) do
            local low = name:lower()
            if (low:match('%.zip$') and not keep[low]) or low:match('%.zip%.part$') then vana.fs.remove(folder_of(item) .. '\\' .. name) end
        end
    end

    local function refuse(item, why)
        item.job = { state = 'refused', why = why }
        vana.log(item.id .. ': not downloaded: ' .. why)
    end

    -- inside a task: each zip the folder lacks, downloaded and checked, then the old ones out
    local function run(item)
        local dir = folder_of(item)
        vana.fs.create_dir(dir)
        local job = item.job
        job.n, job.done = #item.want, 0
        for i, f in ipairs(item.want) do
            local path = dir .. '\\' .. f.name
            job.state, job.i, job.progress, job.size = 'download', i, nil, f.size
            job.part = path .. '.part'
            local request = vana.http.download(base_of(item) .. f.name, path, { timeout = 30, max_time = 3600, max_redirects = 3 })
            job.request = request
            local ok, res = pcall(function () return request:await() end)
            job.request, job.part = nil, nil
            if not ok then
                local why = type(res) == 'table' and (res.status and ('the server answered ' .. tostring(res.status)) or res.message) or tostring(res)
                vana.fs.remove(path)
                return refuse(item, "The download didn't finish: " .. tostring(why))
            end
            if type(res) == 'table' and type(res.url) == 'string' and res.url:sub(1, #ORIGIN) ~= ORIGIN then
                vana.fs.remove(path)
                return refuse(item, 'The download was sent to another address, so it was not used')
            end
            job.state, job.progress = 'verify', 0
            local got = C.I.sha256(path, job, f.size)
            if got ~= f.sha256 then
                vana.fs.remove(path)
                vana.log(string.format('%s: %s has sha256 %s; the manifest says %s', item.id, f.name, tostring(got), f.sha256))
                return refuse(item, "A download doesn't match its checksum, so it was not kept")
            end
            job.done = job.done + f.size
        end
        prune(item)
        item.job, item.fresh = nil, true
        plan(item, { files = item.files, version = item.version })
        U.toast('ok', 'Downloaded', item.title .. ': restart the game to see them', 5, 'circle-check')
        vana.log(string.format('%s: %d files (%s) into %s', item.id, job.n, mb(job.done), dir))
    end

    function DL.start(item)
        if item.job and item.job.state ~= 'refused' then return end
        if item.state ~= 'missing' and item.state ~= 'update' then return end
        item.job = { state = 'download' }
        vana.async(function ()
            local ok, err = pcall(run, item)
            if not ok then refuse(item, 'Something went wrong: ' .. tostring(err)) end
        end)
    end

    -- each frame: how far a download has come, from its part file's size
    function DL.tick()
        for _, item in ipairs(DL.LIST) do
            local job = item.job
            if job and job.state == 'download' and job.part and (job.size or 0) > 0 then
                local size = size_of(job.part)
                if size and size > 0 then job.progress = math.min(1, size / job.size) end
            end
        end
    end

    -- how many there are, and how many want something from the player (the rail's count)
    function DL.counts()
        local wanting = 0
        for _, item in ipairs(DL.LIST) do
            if item.state == 'missing' or item.state == 'update' then wanting = wanting + 1 end
        end
        return #DL.LIST, wanting
    end

    ---------------------------------------------------------------------------
    -- The page
    ---------------------------------------------------------------------------

    local function button_of(item)
        local job = item.job
        if job and job.state == 'download' then
            local of = (job.n or 1) > 1 and string.format(' %d/%d', job.i or 1, job.n) or ''
            return 'Downloading' .. of, { progress = job.progress or -1, disabled = true }
        elseif job and job.state == 'verify' then
            return 'Checking', { progress = job.progress or -1, disabled = true }
        elseif item.state == 'checking' or item.state == 'unknown' then
            return 'Looking', { progress = -1, disabled = true }
        elseif item.state == 'missing' then return 'Download ' .. mb(item.total or 0), {}
        elseif item.state == 'update' then return 'Update ' .. mb(item.total or 0), {}
        elseif item.state == 'error' then return 'Try again', { kind = 'ghost' }
        end
        return 'Downloaded', { disabled = true, kind = 'ghost', color = P.cyan }
    end

    -- the line under the description: what went wrong, or what to do next
    local function note_of(item)
        if item.job and item.job.state == 'refused' then return item.job.why, P.danger end
        if item.state == 'error' then return "Couldn't read its list: " .. tostring(item.why or '?'), P.danger end
        if item.fresh then return 'Restart the game to see them.', P.cyan end
        if item.state == 'ready' then return 'Up to date (' .. mb(item.size or 0) .. ').', P.faint end
        return nil
    end

    local function row(dl, item, x, y, w, h)
        local key = '##vs_dl_' .. item.id
        local hv = U.anim.hover[key] or 0
        local r = S(10)
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(P.card, P.card_hi, 0.5 * hv)), r)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(mix(P.line, P.accent, 0.8 * hv), 0.95), r, 15, 1)
        local px, bw = x + S(14), S(150)
        local room = w - S(28) - bw - S(14)
        G.icon(dl, px + S(7), y + S(17), L.CP.download, P.accent, T.small)
        local tx = px + S(22)
        local title = U.fit(item.title, F.semi, T.body, room - S(22))
        U.text(dl, tx, y + S(8), title, mix(P.text, P.accent, 0.35 * hv), F.semi, T.body)
        if (item.version or '') ~= '' then
            U.text(dl, tx + U.measure(title, F.semi, T.body) + S(10), y + S(11), item.version, P.faint, F.text, T.tiny)
        end
        local lines = U.wrap(item.desc, F.text, T.small, room)
        local ly = y + S(30)
        for i = 1, math.min(2, #lines) do
            U.text(dl, px, ly, lines[i], mix(P.text, P.dim, 0.45), F.text, T.small)
            ly = ly + S(16)
        end
        local note, col = note_of(item)
        if note then U.text(dl, px, ly + S(2), U.fit(note, F.text, T.small, room), col, F.semi, T.small) end
        imgui.SetCursorScreenPos({ x, y })
        U.hit(key, w - bw - S(24), h, r, { x = x, y = y, w = w, h = h })
        local label, opts = button_of(item)
        opts.h = 26
        local pressed = L.action(dl, key .. '_b', x + w - S(14) - bw, y + h / 2, bw, label, opts)
        if pressed and not opts.disabled then
            if item.state == 'error' then DL.check(true) else DL.start(item) end
        end
    end

    -- the Downloads view: `query` the search box's words; returns how tall it was
    function DL.page(dl, ox, oy, w, query)
        DL.check(false)
        local at = 0
        local words = {}
        for word in (query or ''):lower():gmatch('%S+') do words[#words + 1] = word end
        local list = {}
        for _, item in ipairs(DL.LIST) do
            local keep = true
            for _, word in ipairs(words) do
                if not item.search:find(word, 1, true) then keep = false break end
            end
            if keep then list[#list + 1] = item end
        end
        at = at + L.heading(dl, ox + S(2), oy + at, w - S(4), 'DOWNLOADS')
        U.text(dl, ox + S(2), oy + at, "Files VanaCore's own features use. They aren't addons: each goes into VanaCore's folder.",
            P.dim, F.text, T.small)
        at = at + S(26)
        local row_h, gap = S(86), S(8)
        for i, item in ipairs(list) do
            local a_in = U.ease((U.clock() - (C.st.grid_at or 0) - 0.04 - (i - 1) * 0.03) / 0.25)
            C.fade(a_in)
            local ok, err = pcall(row, dl, item, ox + S(2), oy + at, w - S(4), row_h)
            if not ok then C.fail('download', err) end
            C.fade(1)
            at = at + row_h + gap
        end
        if #list == 0 then
            U.text(dl, ox + S(2), oy + at + S(20), 'Nothing matches "' .. tostring(query) .. '".', P.faint, F.text, T.body)
            at = at + S(80)
        end
        return at
    end

    return DL
end
