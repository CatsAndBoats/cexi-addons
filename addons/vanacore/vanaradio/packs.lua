-- The songs in the Pivot folders ([pivot] rootfolder in vanacore.ini): each folder there with sound*\win\music\data\
-- musicNNN.bgw files is a group of its own, split as the game's own songs are (Base Game, Rise of the Zilart...). They're played from where they are, switched on in Pivot or not, so the game's
-- own songs of the same numbers are still there to choose.
--
-- A pack's songs are numbered 1024 times the pack's own number and the file's. A pack keeps its number (packs.json), so a
-- choice of its song is the same one next time; one that has gone is as a choice never made.
return function (C)
    local K = { list = {}, pivot = {}, at = -1e9 }
    local FOLDERS = { 'sound', 'sound2', 'sound3', 'sound4', 'sound5', 'sound6', 'sound7', 'sound8', 'sound9' }
    -- the part of the game a file's folder holds (as tools/make_vanaradio_data.py has it), for a number the game hasn't
    local KIND = { sound2 = 'zilart', sound3 = 'promathia', sound4 = 'urhgan', sound5 = 'goddess', sound6 = 'addons', sound9 = 'adoulin' }
    local function kind_of(folder, number)
        local own = C.SONGS[number]
        if own then return own[2] end
        return KIND[folder] or ((number >= 101 and number <= 254) and 'original' or 'later')
    end
    local MOST = 60 -- (a song's number is sixteen bits)
    local store = vana.settings.register({ name = 'packs', defaults = { ids = {} } })
    local heads = {} -- a file -> its length in seconds, or false for one that isn't a song

    local function u32(s, at) local a, b, c, d = s:byte(at + 1, at + 4) return a + b * 256 + c * 65536 + d * 16777216 end
    local function i32(s, at) local n = u32(s, at) return n >= 2147483648 and n - 4294967296 or n end
    K.i32 = i32

    -- a song's length from its file's first bytes and its size (nil: not one). The game plays a .bgw that is a .wav inside too.
    function K.length(head, size)
        if #head >= 0x30 and head:sub(1, 9) == 'BGMStream' then
            local rate = i32(head, 0x20) + i32(head, 0x24)
            if rate < -2147483648 then rate = rate + 4294967296 elseif rate > 2147483647 then rate = rate - 4294967296 end
            if rate <= 0 then return nil end
            return math.floor(i32(head, 0x18) * math.max(1, head:byte(0x30)) / rate + 0.5)
        end
        if #head >= 0x24 and head:sub(1, 4) == 'RIFF' and head:sub(9, 12) == 'WAVE' then
            local bytes = u32(head, 0x1C)
            return bytes > 0 and math.floor((size - 44) / bytes + 0.5) or 0
        end
        return nil
    end

    local function length_of(path)
        local known = heads[path]
        if known == nil then
            known = false
            local f = io.open(path, 'rb')
            if f then
                local head = f:read(0x30) or ''
                local size = f:seek('end') or 0
                f:close()
                local ok, n = pcall(K.length, head, size)
                known = ok and n or false
            end
            heads[path] = known
        end
        return known or nil
    end

    function K.root()
        local root = vana.config.get('pivot', 'rootfolder', 'pivot')
        if root == nil or root == '' then root = 'pivot' end
        if not root:match('^%a:[\\/]') and not root:match('^[\\/][\\/]') then root = vana.paths.install .. '\\' .. root end
        return (root:gsub('/', '\\'):gsub('\\+$', ''))
    end

    -- the folders to look in: those in the root, and those [pivot.order] names (which may be deeper, or elsewhere)
    local function candidates()
        local root, out, seen = K.root(), {}, {}
        local function add(name, path)
            local key = path:lower()
            if seen[key] then return end
            seen[key] = true
            out[#out + 1] = { name = name, path = path }
        end
        for _, name in ipairs(vana.fs.list(root, nil, 'folders') or {}) do add(name, root .. '\\' .. name) end
        for i = 0, 31 do
            local name = vana.config.get('pivot.order', tostring(i))
            if name and name ~= '' then
                name = name:gsub('/', '\\'):gsub('\\+$', '')
                if name:match('^%a:\\') then add(name:match('([^\\]+)$'), name) else add(name, root .. '\\' .. name) end
            end
        end
        return out
    end

    local function number_of(name)
        -- (Pivot folders by their names, custom folders as 'custom:<path>')
        local id = store.data.ids[name]
        if id ~= nil then return id end
        local used = {}
        for _, n in pairs(store.data.ids) do used[n] = true end
        for n = 1, MOST do
            if not used[n] then
                store.data.ids[name] = n
                store:save()
                return n
            end
        end
        return nil
    end
    K.number_of = number_of -- (custom.lua's folders have numbers from the same 60: a song's number is one or the other's)

    -- the groups: the Pivot folders' and custom.lua's, by name
    function K.merge()
        K.list = {}
        for _, g in ipairs(K.pivot) do K.list[#K.list + 1] = g end
        for _, g in ipairs(C.CU and C.CU.list or {}) do K.list[#K.list + 1] = g end
        table.sort(K.list, function (a, b) return a.name:lower() < b.name:lower() end)
    end

    -- Looks again: the packs in K.list ({ id, name, count }), their songs in C.SONGS. Quick enough for every opening of the
    -- window; a file's header is read once.
    function K.scan()
        K.at = C.U.clock()
        local before = {}
        for id, s in pairs(C.SONGS) do if id >= 1024 and not s.custom then before[#before + 1] = id end end
        for _, id in ipairs(before) do C.SONGS[id] = nil end
        K.pivot = {}
        for _, place in ipairs(candidates()) do
            local found, n = {}, 0
            for _, folder in ipairs(FOLDERS) do
                local dir = place.path .. '\\' .. folder .. '\\win\\music\\data'
                if #dir <= 240 and vana.fs.is_dir(dir) then
                    for _, file in ipairs(vana.fs.list(dir, nil, 'files') or {}) do
                        local number = tonumber(file:lower():match('^music(%d%d%d%d?)%.bgw$'))
                        if number and number >= 1 and number <= 1023 and found[number] == nil then
                            local length = length_of(dir .. '\\' .. file)
                            if length then
                                found[number] = { name = file:sub(1, -5), dir = dir, length = length, kind = kind_of(folder, number) }
                                n = n + 1
                            end
                        end
                    end
                end
            end
            local id = n > 0 and number_of(place.name) or nil
            if id then
                -- the folder, and under it a group for each part of the game it has songs of, in the game's order
                local pack = 'pivot:' .. place.name
                local counts = {}
                for number, song in pairs(found) do
                    local own = C.SONGS[number]
                    local sub = pack .. ':' .. song.kind
                    counts[song.kind] = (counts[song.kind] or 0) + 1
                    C.SONGS[id * 1024 + number] = { own and (song.name .. ' - ' .. own[1]) or song.name, sub, song.length, dir = song.dir, pack = pack, kind = song.kind }
                end
                local subs = {}
                for _, g in ipairs(C.GROUPS) do
                    if counts[g.id] then subs[#subs + 1] = { id = pack .. ':' .. g.id, name = g.name, full = place.name .. ': ' .. g.name, count = counts[g.id] } end
                end
                K.pivot[#K.pivot + 1] = { id = pack, name = 'Pivot: ' .. place.name, album = place.name, count = n, subs = subs }
            end
        end
        K.merge()
        C.E.songs_changed()
        C.rev = C.rev + 1
    end

    return K
end
