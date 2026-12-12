-- What plays, and why. The game keeps eight songs, one for each thing that can be going on, and plays the one for what is
-- (in this order: in your Mog House, defeated, mounted, fishing, fighting, else the zone's by day or by night). The server
-- names them: five in the zone-in packet (0x00A), one at a time in the music packet (0x05F). VanaRadio puts its own choice
-- in as those packets pass, and sets the game's song itself when a choice changes in between.
--
-- Nothing here touches the game: what it needs is handed in (env), so tests run it alone (tools/vanaradio_test.lua).
--   env.songs, env.zones   the two tables
--   env.cfg()              the player's choices (vanaradio.lua's DEFAULTS)
--   env.clock()            seconds
--   env.send(slot, song)   sets the game's song for a slot (at once, or when a packet gets there)
--   env.read()             the game's eight songs ([0..7]), the song playing and its slot; nil when they can't be read
--   env.busy()             true while what the game has isn't to be judged (between zones, in an event)
--   env.random(n)          1 to n
--   env.where()            what is heard: { song (nil while it changes over), playing, at, length (seconds) }; nil, or no
--                          such function, when it can't be told
--   env.restart()          starts the song heard from its beginning
--   env.fresh(song)        the song, when next heard, from its beginning (not where it was left)
--   env.paused()           true while the player has paused the song: it isn't over, and it's left alone
--   env.need(song, fn)     a song of the player's own (song.ready false) is wanted: it's made ready, and fn (if any) is
--                          done once it is. Till then it is as no choice at all.
return function (env)
    local E = {}

    local DAY, NIGHT, SOLO, PARTY, MOUNT, DEAD, MOG, FISH = 0, 1, 2, 3, 4, 5, 6, 7
    E.SLOT_NAME = { [0] = 'Zone, by day', 'Zone, by night', 'Battle', 'Party battle', 'Mount', 'Defeat', 'Mog House', 'Fishing' }
    -- what the game has for the last three before the server says otherwise (defeat's comes back at every zone-in)
    local DEFAULT = { [DEAD] = 111, [MOG] = 126, [FISH] = 0 }
    E.MIX = 'mix' -- a choice: one of the favourites, another at each zone-in
    -- a choice: 'pl:' and a playlist's id, one of its songs, another at each zone-in and when the song ends
    function E.pl_of(choice)
        return type(choice) == 'string' and choice:sub(1, 3) == 'pl:' and choice:sub(4) or nil
    end

    -- zone nil: not known yet, and nothing is done
    E.zone, E.preview = nil, nil
    E.base = {}    -- the zone-in's songs
    E.server = {}  -- what the server (or an event) has set since
    E.special = {} -- slot -> true: the server set that slot to something other than the zone-in's
    E.sent = {}    -- what the game was last given
    E.elapsed = 0  -- how long the radio's song has been heard
    local pending, mismatch, picks, history = {}, {}, {}, {}
    local last = {} -- (a playlist's last song in each place, not picked again at once)
    local zoned_at = -1e9

    local function cfg() return env.cfg() end
    -- a song that can be heard now (one of the player's own once it is ready: asked for, when it isn't)
    local function known(song)
        if type(song) ~= 'number' then return false end
        if song == 0 then return true end
        local s = env.songs[song]
        if s == nil then return false end
        if s.ready == false then
            if env.need then env.need(song) end
            return false
        end
        return true
    end
    -- one of the player's own songs, not ready yet
    local function waiting(song)
        local s = type(song) == 'number' and env.songs[song] or nil
        return s ~= nil and s.ready == false and env.need ~= nil
    end
    E.waiting = waiting

    ---------------------------------------------------------------------------
    -- Choices
    ---------------------------------------------------------------------------

    function E.favourites()
        local list = {}
        for id in pairs(cfg().favs or {}) do
            if env.songs[id] then list[#list + 1] = id end
        end
        table.sort(list)
        return list
    end

    -- The last songs the radio played, the latest first, each once (a swap's, a preview's and silence aren't counted)
    E.RECENT = 50
    E.plays = 0 -- (how many were put there since the addon loaded: it going up says the list is to be saved)
    local function remember(song)
        if song == 0 then return end
        local c = cfg()
        c.recent = c.recent or {}
        for i = #c.recent, 1, -1 do
            if c.recent[i] == song then table.remove(c.recent, i) end
        end
        table.insert(c.recent, 1, song)
        while #c.recent > E.RECENT do table.remove(c.recent) end
        E.plays = E.plays + 1
    end
    -- (those still known: a folder may have gone)
    function E.recent()
        local out = {}
        for _, song in ipairs(cfg().recent or {}) do
            if env.songs[song] then out[#out + 1] = song end
        end
        return out
    end

    -- The player's playlists: { id, name, songs = { song, ... } }, in the order made; a song once in each
    function E.playlists() return cfg().playlists or {} end
    function E.pl(id)
        for i, p in ipairs(E.playlists()) do
            if p.id == id then return p, i end
        end
        return nil
    end
    -- the songs of a playlist that are still known (a Pivot folder may have gone), in its order
    function E.pl_songs(id)
        local p = E.pl(id)
        local out = {}
        for _, song in ipairs(p and p.songs or {}) do
            if env.songs[song] then out[#out + 1] = song end
        end
        return out
    end
    function E.pl_has(id, song)
        local p = E.pl(id)
        for _, s in ipairs(p and p.songs or {}) do
            if s == song then return true end
        end
        return false
    end
    -- a playlist made (with a song in it, if one is given): its id, or nil when the name is empty
    function E.pl_new(name, song)
        name = tostring(name or ''):gsub('^%s+', ''):gsub('%s+$', '')
        if name == '' then return nil end
        local c = cfg()
        c.playlists = c.playlists or {}
        c.pl_next = (c.pl_next or 1)
        local id = 'p' .. c.pl_next
        c.pl_next = c.pl_next + 1
        c.playlists[#c.playlists + 1] = { id = id, name = name:sub(1, 40), songs = song ~= nil and env.songs[song] and { song } or {} }
        return id
    end
    -- a song in a playlist, or out of it when it was in: true when it is in now
    function E.pl_toggle(id, song)
        local p = E.pl(id)
        if p == nil or env.songs[song] == nil then return false end
        for i, s in ipairs(p.songs) do
            if s == song then
                table.remove(p.songs, i)
                return false
            end
        end
        p.songs[#p.songs + 1] = song
        return true
    end
    function E.pl_delete(id)
        local _, i = E.pl(id)
        if i == nil then return false end
        table.remove(cfg().playlists, i)
        -- (the swaps that had it: the server's again)
        local gone = 'pl:' .. id
        for _, row in ipairs(cfg().rows or {}) do
            for _, f in ipairs({ 'day', 'night', 'solo', 'party', 'mount', 'song' }) do
                if row[f] == gone then row[f] = nil end
            end
        end
        local r = cfg().radio
        if r.list == id then r.list = nil end
        if cfg().pl_open then cfg().pl_open[id] = nil end
        return true
    end

    -- the game's own songs (a Pivot folder's have numbers of 1024 and up)
    local all_songs, by_group = nil, {}
    function E.all_songs()
        if all_songs == nil then
            all_songs = {}
            for id in pairs(env.songs) do
                if id < 1024 then all_songs[#all_songs + 1] = id end
            end
            table.sort(all_songs)
        end
        return all_songs
    end
    -- a group's songs: one of songs.lua's, a Pivot folder (song.pack), or a part of one
    function E.group_songs(group)
        -- (a playlist's, in its own order, as it is now)
        if group:sub(1, 3) == 'pl:' then return E.pl_songs(group:sub(4)) end
        if by_group[group] == nil then
            local list = {}
            for id, song in pairs(env.songs) do
                if song[2] == group or song.pack == group then list[#list + 1] = id end
            end
            table.sort(list)
            by_group[group] = list
        end
        return by_group[group]
    end
    function E.songs_changed() all_songs, by_group = nil, {} end

    function E.kind(zone)
        local z = env.zones[zone or E.zone or -1]
        return z and z[1] or 'other'
    end

    -- one of a list's songs at random, not `avoid` (unless it is the only one); nil when it is empty
    local function pick_from(list, avoid)
        if #list == 0 then return nil end
        local at = 0
        for i, id in ipairs(list) do if id == avoid then at = i end end
        if at == 0 or #list == 1 then return list[env.random(#list)] end
        local i = env.random(#list - 1)
        if i >= at then i = i + 1 end
        return list[i]
    end
    -- a playlist's songs that can be heard now
    local function pl_known(id)
        local list = {}
        for _, song in ipairs(E.pl_songs(id)) do if known(song) then list[#list + 1] = song end end
        return list
    end

    -- a choice as a song, and what it was picked as: a number is itself, a mix is one of the favourites (any song while
    -- there are none), the same one until the next zone-in; a playlist one of its songs, until the next zone-in or the
    -- song's end (none while none of them can be heard yet: asked again till one can). `what` is the place and part of the
    -- day: a mix or a playlist is one song in it (by day and by night, when both have the same).
    local function resolve(choice, what)
        if choice == nil then return nil end
        if choice ~= E.MIX and E.pl_of(choice) == nil then return known(choice) and choice or nil end
        local key = what .. '|' .. choice
        if picks[key] ~= nil then return picks[key].song, key end
        if choice == E.MIX then
            local list = {}
            for _, id in ipairs(E.favourites()) do if known(id) then list[#list + 1] = id end end
            if #list == 0 then list = E.all_songs() end
            picks[key] = { choice = choice, song = list[env.random(#list)] }
            return picks[key].song, key
        end
        local song = pick_from(pl_known(E.pl_of(choice)), last[key])
        if song == nil then return nil end
        picks[key], last[key] = { choice = choice, song = song }, song
        return song, key
    end
    -- the next of a playlist's songs where it was picked (the key resolve gave): true when it changed
    local function pl_next(key)
        local p = key and picks[key]
        local pl = p and E.pl_of(p.choice)
        if pl == nil then return false end
        local song = pick_from(pl_known(pl), p.song)
        if song == nil or song == p.song then return false end
        p.song, last[key] = song, song
        return true
    end

    -- The player's swaps: rows of { where, day, night, solo, party, mount }, a choice or nil (the server's) in each. `where`
    -- is a zone's number, 'town', 'field', 'dungeon' or 'other' (every zone of that kind), 'silent:' and one of those (every
    -- such zone the server gives no music to; 'silent:all' all of them), or 'all'. The closest row with a choice wins.
    E.FIELD = { [DAY] = 'day', [NIGHT] = 'night', [SOLO] = 'solo', [PARTY] = 'party', [MOUNT] = 'mount' }
    -- the places that are one song's own, by the slot of that song
    E.SPECIAL = { [MOG] = 'mog', [FISH] = 'fishing', [DEAD] = 'dead' }
    local function find_row(rows, where)
        for i, r in ipairs(rows or {}) do
            if r.where == where then return r, i end
        end
        return nil
    end
    function E.row(where) return find_row(cfg().rows, where) end
    function E.is_special(where)
        for _, w in pairs(E.SPECIAL) do if w == where then return true end end
        return false
    end

    -- the rows that apply here, the closest first
    function E.order(slot, zone)
        zone = zone or E.zone
        local kind = E.kind(zone)
        local silent = (E.server[slot] or 0) == 0
        return { zone, silent and ('silent:' .. kind) or false, kind, silent and 'silent:all' or false, 'all' }
    end

    -- the player's choice for a slot, before the radio and the server's special songs, and the place it was picked for
    local function choice_for(slot)
        local c = cfg()
        local field = E.FIELD[slot]
        if field then
            -- (no mount song: another addon has taken mount music out, and it stays out)
            if slot == MOUNT and (E.server[slot] or 0) == 0 then return nil end
            for _, where in ipairs(E.order(slot)) do
                local r = where and find_row(c.rows, where)
                if r and r[field] ~= nil then
                    -- (a mix is one song by day and by night)
                    return resolve(r[field], tostring(where) .. ':' .. (slot <= NIGHT and 'zone' or field))
                end
            end
            return nil
        end
        -- (the Mog House, fishing and being defeated: rows of their own, with a `song`)
        local where = E.SPECIAL[slot]
        local r = where and find_row(c.rows, where)
        if r and r.song ~= nil then return resolve(r.song, where) end
        return nil
    end

    -- Settings of an earlier VanaRadio as rows: swaps by kind of place (and silent ones), and zones' own choices
    function E.migrate(c)
        c.rows = c.rows or {}
        c.playlists, c.pl_open, c.pl_next = c.playlists or {}, c.pl_open or {}, c.pl_next or 1
        local function row(where)
            local r = find_row(c.rows, where)
            if r == nil then
                r = { where = where }
                c.rows[#c.rows + 1] = r
            end
            return r
        end
        local s, silent, zones = c.swaps or {}, c.silent or {}, c.zones or {}
        for _, where in pairs(E.SPECIAL) do
            if s[where] ~= nil then
                row(where).song = s[where]
                s[where] = nil
            end
        end
        for _, kind in ipairs({ 'town', 'field', 'dungeon', 'other' }) do
            if s[kind] ~= nil then
                local r = row(kind)
                r.day, r.night = s[kind], s[kind]
            end
            if silent[kind] ~= nil then
                local r = row('silent:' .. kind)
                r.day, r.night = silent[kind], silent[kind]
            end
        end
        local mount = s.mount ~= nil and s.mount or s.chocobo
        if s.solo ~= nil or s.party ~= nil or mount ~= nil then
            local r = row('all')
            r.solo, r.party, r.mount = s.solo, s.party, mount
        end
        for zone, z in pairs(zones) do
            local id = tonumber(zone)
            if id and type(z) == 'table' then
                local r = row(id)
                r.day = z.music
                if z.night ~= nil then r.night = z.night else r.night = z.music end
                r.solo, r.party = z.battle, z.battle
            end
        end
        for _, k in ipairs({ 'town', 'field', 'dungeon', 'other', 'solo', 'party', 'mount', 'chocobo' }) do s[k] = nil end
        c.silent, c.zones = nil, nil
        c.update = nil -- (the update's own file has it, for every character)
    end

    function E.radio_covers(slot)
        local r = cfg().radio or {}
        if slot <= NIGHT then return true end
        if slot <= PARTY then return r.battle ~= false end
        return r.elsewhere ~= false
    end

    -- the song a slot should have, and why ('preview', 'radio', 'special', 'choice', 'server'); for a choice, the place it
    -- was picked for too
    function E.want(slot)
        local c = cfg()
        if E.preview ~= nil then return E.preview, 'preview' end
        if c.enabled ~= false then
            local r = c.radio or {}
            if r.on and known(r.song) and E.radio_covers(slot) then return r.song, 'radio' end
            if E.special[slot] and c.respect ~= false then return E.server[slot] or 0, 'special' end
            local song, what = choice_for(slot)
            if song ~= nil then return song, 'choice', what end
        end
        return E.server[slot] or DEFAULT[slot] or 0, E.special[slot] and 'special' or 'server'
    end

    ---------------------------------------------------------------------------
    -- The server's packets
    ---------------------------------------------------------------------------

    -- The server's zone-in: its five songs ([1..5], day to mount). Returns the five the game is to have.
    function E.zone_in(zone, five)
        E.zone = zone
        zoned_at = env.clock()
        picks, pending, mismatch = {}, {}, {}
        for slot = DAY, MOUNT do
            E.base[slot], E.server[slot], E.special[slot] = five[slot + 1], five[slot + 1], nil
        end
        E.base[DEAD], E.server[DEAD] = DEFAULT[DEAD], DEFAULT[DEAD]
        -- (the game starts the zone with its own for defeat; what it has for the Mog House and fishing stays)
        E.sent[DEAD] = DEFAULT[DEAD]
        for slot = MOG, FISH do
            E.server[slot] = E.server[slot] or DEFAULT[slot]
            if E.sent[slot] == nil then E.sent[slot] = DEFAULT[slot] end
        end
        local out = {}
        for slot = DAY, MOUNT do
            local song = E.want(slot)
            out[slot + 1], E.sent[slot] = song, song
        end
        return out
    end

    -- the server (or an event of the game's) set a slot
    local function set_by_game(slot, song)
        E.server[slot] = song
        -- (the rest are the game's everyday ones: a mount's song as you mount, your orchestrion's in the Mog House)
        E.special[slot] = (slot <= PARTY and song ~= E.base[slot]) or nil
    end

    -- The server's music packet. Returns the song the game is to have.
    function E.music(slot, song)
        if slot < DAY or slot > FISH then return song end
        if E.zone == nil then return song end
        set_by_game(slot, song)
        local want = E.want(slot)
        E.sent[slot] = want
        pending[slot], mismatch[slot] = nil, nil
        return want
    end

    -- Picked up in the middle of a zone (the addon loaded late): the zone's songs, what the server has set since, and what
    -- the game has (`now`, as env.read gives it, nil if it can't be read)
    function E.resume(zone, base, server, now)
        E.zone = zone
        zoned_at = env.clock() - 60
        picks, pending, mismatch = {}, {}, {}
        for slot = DAY, FISH do
            E.base[slot] = base[slot] or DEFAULT[slot] or 0
            E.server[slot] = server[slot] or E.base[slot]
            E.special[slot] = (slot <= PARTY and E.server[slot] ~= E.base[slot]) or nil
            E.sent[slot] = now and now[slot] or E.server[slot]
        end
    end

    function E.forget()
        E.zone, E.preview = nil, nil
        E.base, E.server, E.special, E.sent = {}, {}, {}, {}
        pending, mismatch, picks = {}, {}, {}
    end

    ---------------------------------------------------------------------------
    -- Between packets
    ---------------------------------------------------------------------------

    local function give(slot, song)
        pending[slot] = { from = E.sent[slot], at = env.clock(), tries = (pending[slot] and pending[slot].song == song) and pending[slot].tries + 1 or 1, song = song }
        E.sent[slot] = song
        env.send(slot, song)
    end

    -- Hands the game whatever isn't as it should be. A zone's own start isn't disturbed: the game takes the last three
    -- slots' songs only once it is in the zone.
    function E.apply()
        if E.zone == nil or env.busy('zone') then return end
        if env.clock() - zoned_at < 3 then return end
        for slot = DAY, FISH do
            local song = E.want(slot)
            if song ~= E.sent[slot] then give(slot, song) end
        end
    end

    -- Compares what the game has with what it was given. One of ours that got lost is sent again; anything else is
    -- an event's doing (a cutscene sets songs by itself, with no packet), and is the server's word from then on.
    function E.observe()
        if E.zone == nil or env.busy('event') then mismatch = {} return end
        local now = env.clock()
        if now - zoned_at < 4 then return end
        local has = env.read()
        if has == nil then return end
        for slot = DAY, FISH do
            local p = pending[slot]
            if has[slot] == E.sent[slot] then
                pending[slot], mismatch[slot] = nil, nil
            elseif p ~= nil and now - p.at < 2 then
                -- on its way
            elseif p ~= nil and has[slot] == p.from and p.tries < 4 then
                local want = p.song
                E.sent[slot] = p.from
                give(slot, want)
            else
                -- (seen for a second before it counts: the game may be between two steps)
                mismatch[slot] = mismatch[slot] or now
                if now - mismatch[slot] >= 1 then
                    mismatch[slot], pending[slot] = nil, nil
                    set_by_game(slot, has[slot])
                    E.sent[slot] = has[slot]
                end
            end
        end
    end

    -- Every slot back to the server's, for the addon going away
    function E.restore()
        if E.zone == nil then return end
        for slot = DAY, FISH do
            local song = E.server[slot] or DEFAULT[slot] or 0
            if E.sent[slot] ~= song then env.send(slot, song) E.sent[slot] = song end
        end
    end

    ---------------------------------------------------------------------------
    -- The radio
    ---------------------------------------------------------------------------

    function E.play(song, keep_history)
        -- (one of the player's own: played once it's ready)
        if waiting(song) then
            env.need(song, function () E.play(song, keep_history) end)
            return true
        end
        if not known(song) then return false end
        local r = cfg().radio
        if not keep_history and r.on and r.song ~= nil and r.song ~= song then
            history[#history + 1] = r.song
            if #history > 50 then table.remove(history, 1) end
        end
        r.on, r.song = true, song
        remember(song)
        E.elapsed, E.preview = 0, nil
        E.jumped()
        if env.fresh then env.fresh(song) end
        cfg().enabled = true
        E.apply()
        return true
    end

    -- a playlist played, from one of its songs (the first, or any one while shuffled); its songs go on after it: In order loops it,
    -- Randomise shuffles it, and the same song again is changed to loop it
    function E.pl_play(id, song)
        local list = E.pl_songs(id)
        if #list == 0 then return false end
        local r = cfg().radio
        if song == nil then song = r.mode == 'shuffle' and list[env.random(#list)] or list[1] end
        r.list = id
        if r.mode == 'repeat' then r.mode = 'next' end
        return E.play(song)
    end

    function E.stop()
        cfg().radio.on = false
        E.elapsed, E.preview = 0, nil
        E.apply()
    end

    E.preview_wanted = nil -- (a song of the player's own to listen to, once it's ready)
    function E.set_preview(song)
        E.preview_wanted = song
        if waiting(song) then
            env.need(song, function () if E.preview_wanted == song then E.set_preview(song) end end)
            return
        end
        if song ~= nil and not known(song) then return end
        if song ~= nil and env.fresh then env.fresh(song) end
        E.preview = song
        E.apply()
    end

    -- the songs Next goes through: a part of the game's, the favourites, or all of them
    function E.playlist()
        local from = cfg().radio.from or 'all'
        -- (a playlist heard as a whole: its songs, in its order)
        local listed = cfg().radio.list
        if listed ~= nil then
            local list = E.pl_songs(listed)
            if #list > 0 then return list end
        end
        if from == 'favs' then
            local list = E.favourites()
            if #list > 0 then return list end
        elseif from ~= 'all' then
            local list = E.group_songs(from)
            if #list > 0 then return list end
        end
        return E.all_songs()
    end

    function E.next(by)
        local r = cfg().radio
        by = by or 1
        if by < 0 and #history > 0 then
            return E.play(table.remove(history), true)
        end
        local list = E.playlist()
        local at = 0
        for i, id in ipairs(list) do if id == r.song then at = i end end
        if r.mode == 'shuffle' and by > 0 and #list > 1 then
            local i = env.random(#list - (at > 0 and 1 or 0))
            if at > 0 and i >= at then i = i + 1 end
            return E.play(list[i])
        end
        if at == 0 and by < 0 then at = 1 end
        return E.play(list[(at - 1 + by) % #list + 1])
    end

    function E.length(song)
        local s = env.songs[song or -1]
        local n = s and s[3] or 0
        return n > 0 and n or 180
    end

    -- how the song heard has gone: the song, where it was last look, whether it has been heard, since when it's silent
    local T = {}
    -- the place in the song was changed: going back isn't the song coming round again
    -- (nor is the moment's silence its end: the next two seconds say nothing)
    function E.jumped() T.at, T.jump = nil, env.clock() end

    -- What is heard is followed: the radio goes on to the next song at the end of one (when that's asked for), and a song of
    -- the player's choosing that doesn't come round by itself (some don't) is started again.
    local function follow(w)
        local r = cfg().radio or {}
        if w.song == nil then return end -- changing over
        if env.paused and env.paused() then T.silent, T.heard = nil, nil return end
        if T.song ~= w.song then T = { song = w.song } end
        local now = env.clock()
        local ended, stopped = false, false
        local settled = now - (T.jump or -1e9) > 2
        if w.playing then
            if T.at ~= nil and w.at < T.at - 3 then ended = true end
            if w.length > 2 and w.at >= w.length - 0.35 then ended = true end
            T.at, T.heard, T.silent = w.at, true, nil
        elseif T.heard then
            T.silent = T.silent or now
            stopped = now - T.silent >= 0.5
        end
        if not settled then
            ended, stopped, T.at, T.silent = false, false, nil, nil
        end
        local radio = r.on and cfg().enabled ~= false and (r.song or 0) ~= 0 and E.preview == nil and w.song == r.song
        if radio and w.playing then E.elapsed = w.at end
        if radio and (ended or stopped) and (r.mode == 'next' or r.mode == 'shuffle') then
            E.next(1)
            if r.song ~= w.song then return end
        end
        -- (a playlist chosen in a swap: its next song at the end of one)
        if (ended or stopped) and not radio and w.song ~= 0 and not env.busy('event') then
            local _, _, slot = env.read()
            if slot ~= nil and slot <= 7 then
                local song, why, what = E.want(slot)
                if why == 'choice' and song == w.song and pl_next(what) then
                    E.jumped()
                    E.apply()
                    return
                end
            end
        end
        if stopped and w.song ~= 0 and not env.busy('event') then
            local _, _, slot = env.read()
            local song, why = nil, nil
            if slot ~= nil and slot <= 7 then song, why = E.want(slot) end
            T.heard, T.silent, T.at = nil, nil, nil -- (once, until it has been heard again)
            if song == w.song and (why == 'radio' or why == 'choice' or why == 'preview') then env.restart() end
        end
    end

    -- Without that, the radio's song is counted while it is the one playing. (The game's songs go round for ever: once
    -- through is the length in songs.lua.)
    function E.tick(dt)
        if E.zone == nil then return end
        local w = env.where and env.where() or nil
        if w ~= nil then return follow(w) end
        local r = cfg().radio or {}
        if not (r.on and cfg().enabled ~= false and (r.song or 0) ~= 0) or E.preview ~= nil then return end
        if env.paused and env.paused() then return end
        local _, playing = env.read()
        if playing ~= nil and playing ~= r.song then return end
        E.elapsed = E.elapsed + dt
        if E.elapsed >= E.length(r.song) then
            E.elapsed = 0
            if r.mode == 'next' or r.mode == 'shuffle' then E.next(1) end
        end
    end

    return E
end
