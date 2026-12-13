-- What Bestiary knows about a monster, and where it gets it.
--
--   * catseyexi.com's API, /api/mob/spawn/<in-game id>: the spawn's level range, HP, respawn, aggro and senses, link,
--     the drop table with the server's own rates, and an NM's lottery (placeholders, chance, cooldown). One request per
--     monster, ever: the answer is kept in memory and on disk (settings\addons\bestiary\cache\<zone>.json), served at
--     once from there, and asked again in the background once it is a few days old.
--   * The game itself: the monster's name, HP percent and claim (vana.game.entity), its exact HP when CatsEyeXI's server
--     answers vana.game.request_max_hp, and its exact level from the server's reply to /check (0x029, read as it comes
--     in, whoever sent the /check).
--   * The EXP table (exp.lua): how a level range reads against your own level, as /check would word it.
local D = {}

local EXP = require('bestiary.exp')

D.SITE = 'https://catseyexi.com'
local FRESH = 3 * 24 * 3600   -- seconds an answer is used without asking again
local NONE_FRESH = 24 * 3600  -- an id the site doesn't know (a dynamic or instance monster): asked again a day later
local CAMP_NONE_FRESH = 3600  -- the same for a camp's (a dynamic entity's id holds for one boot of the server)
local RETRY = 20              -- seconds before a failed request is tried again
local MAX_ZONE_ENTRIES = 600  -- per zone file; the oldest go first

local function now() return os.time() end            -- (wall time: what is kept on disk)
local function mono() return vana.time.clock() end   -- (this session's clock: retries and pauses)
local function log(msg) vana.log('bestiary: ' .. msg) end

-------------------------------------------------------------------------------
-- The /check words
-------------------------------------------------------------------------------

-- charutils' EMobDifficulty, in order, with the colours the card gives them (code: what the card says beside the level)
D.DIFFICULTY = {
    [0] = { name = 'Too Weak', code = 'TW', short = 'Too weak', color = '#8F97AD' },
    [1] = { name = 'Incredibly Easy Prey', code = 'IEP', short = 'Inc. easy', color = '#7FD4FF' },
    [2] = { name = 'Easy Prey', code = 'EP', short = 'Easy prey', color = '#5BA8FF' },
    [3] = { name = 'Decent Challenge', code = 'DC', short = 'Decent', color = '#5EE39A' },
    [4] = { name = 'Even Match', code = 'EM', short = 'Even match', color = '#F1F3F9' },
    [5] = { name = 'Tough', code = 'T', short = 'Tough', color = '#FFD166' },
    [6] = { name = 'Very Tough', code = 'VT', short = 'Very tough', color = '#FF9F43' },
    [7] = { name = 'Incredibly Tough', code = 'IT', short = 'Inc. tough', color = '#FF5C6C' },
}

function D.difficulty(mine, theirs)
    if not mine or mine < 1 or mine > 99 or not theirs then return nil end
    local row = EXP[math.max(0, math.min(59, theirs - mine + 44)) + 1]
    local exp = row and row[math.floor((mine - 1) / 5) + 1] or 0
    if exp >= 400 then return 7 end
    if exp >= 350 then return 6 end
    if exp >= 220 then return 5 end
    if exp >= 200 then return 4 end
    if exp >= 160 then return 3 end
    if exp >= 60 then return 2 end
    if exp >= 1 and theirs > 55 then return 1 end
    return 0
end

-------------------------------------------------------------------------------
-- What /check said (0x029), per monster id, until you zone
-------------------------------------------------------------------------------

D.checked = {} -- id -> { level, difficulty, def, eva, at } or { itg = true, at }

local function u16(s, at) local a, b = s:byte(at + 1, at + 2) return (a or 0) + (b or 0) * 256 end
local function u32(s, at)
    local a, b, c, d = s:byte(at + 1, at + 4)
    return (a or 0) + (b or 0) * 256 + (c or 0) * 65536 + (d or 0) * 16777216
end

-- A battle message: the /check answers are 170..178 (174 is even defence and evasion; one either side is the
-- defence, three either side the evasion), with the level in Data and 64 + the difficulty in Data2; 249 is "impossible
-- to gauge" (a notorious monster).
function D.on_battle_message(data)
    if #data < 0x1A then return nil end
    local msg = u16(data, 0x18)
    local target = u32(data, 0x08)
    if msg >= 170 and msg <= 178 then
        local off = msg - 174
        local eva = (off >= 2 and 1) or (off <= -2 and -1) or 0       -- +3 / -3: low / high evasion
        local def = off - eva * 3                                    -- +1 / -1: low / high defence
        D.checked[target] = {
            level = u32(data, 0x0C), difficulty = math.max(0, math.min(7, u32(data, 0x10) - 64)),
            def = def, eva = eva, at = now(),
        }
        return target
    elseif msg == 249 then
        D.checked[target] = { itg = true, at = now() }
        return target
    end
    return nil
end

-------------------------------------------------------------------------------
-- The API's answer, made into what the card draws
-------------------------------------------------------------------------------

local function is_table(v) return type(v) == 'table' end
local function num(v) return type(v) == 'number' and v or tonumber(v) end
local function pretty(name)
    if type(name) ~= 'string' or name == '' then return nil end
    return (name:gsub('_', ' '))
end
function D.pretty(name) return pretty(name) end

function D.item_name(id, fallback)
    local ok, it = pcall(function () return vana.gamedata.items[id] end)
    if ok and it and it.name and it.name ~= '' then return it.name end
    local s = pretty(fallback)
    if s then s = s:gsub('^%l', string.upper) end
    return s or ('Item ' .. tostring(id))
end

local function zone_name(id, fallback)
    local ok, z = pcall(function () return vana.gamedata.zones[id] end)
    if ok and z and z.name and z.name ~= '' then return z.name end
    return pretty(fallback) or ('Zone ' .. tostring(id))
end

local function family_name(id)
    local ok, f = pcall(function () return vana.gamedata.monster_families[id] end)
    if ok and is_table(f) then
        local key = type(f.super_family) == 'string' and f.super_family:lower() or nil
        -- (the game's own `name` is often '.'; the server's names are the ones people use)
        for _, n in ipairs({ f.super_family, f.server_name, f.name }) do
            if type(n) == 'string' and n:match('%a') then return pretty(n), key end
        end
    end
    return nil
end

-- dropType: 0 a drop of its own, 1 one of a group (groupRate is the group's chance, itemRate the item's share of it),
-- 2 steal, 4 despoil. Rates are per thousand.
local function shape_drops(list)
    local out = { normal = {}, groups = {}, steal = {}, despoil = {}, count = 0, best = 0 }
    local groups = {}
    for _, d in ipairs(is_table(list) and list or {}) do
        local id = num(d.itemid) or 0
        local kind = num(d.dropType) or 0
        local rate = num(d.rate) or 0
        if kind == 1 then
            local gid = num(d.groupId) or 0
            local g = groups[gid]
            if g == nil then
                g = { id = gid, rate = (num(d.groupRate) or 0) / 10, items = {}, weight = 0 }
                groups[gid] = g
                out.groups[#out.groups + 1] = g
            end
            g.weight = g.weight + rate
            if id > 0 then g.items[#g.items + 1] = { id = id, name = D.item_name(id, d.name), share = rate } end
        elseif id > 0 then
            local row = { id = id, name = D.item_name(id, d.name), chance = rate / 10 }
            if kind == 2 then out.steal[#out.steal + 1] = row
            elseif kind == 4 then out.despoil[#out.despoil + 1] = row
            else out.normal[#out.normal + 1] = row end
        end
    end
    -- a group's items: each its own chance, the group's times its share of the group's weight. The server rolls the
    -- item against the weights' own total (mobentity.cpp), "nothing" rows (item 0) included, whatever that total is.
    for _, g in ipairs(out.groups) do
        local total = g.weight > 0 and g.weight or 1
        for _, it in ipairs(g.items) do it.chance = g.rate * it.share / total end
        table.sort(g.items, function (a, b) return a.chance > b.chance end)
    end
    table.sort(out.normal, function (a, b) return a.chance > b.chance end)
    out.count = #out.normal + #out.steal + #out.despoil
    for _, g in ipairs(out.groups) do out.count = out.count + #g.items end
    for _, r in ipairs(out.normal) do out.best = math.max(out.best, r.chance) end
    return out
end

local function shape_nm(sc)
    if not is_table(sc) then return nil end
    local nm = { name = pretty(sc.nmName), chance = num(sc.chance), immediate = sc.immediate == true, placeholders = {} }
    if is_table(sc.cooldown) then nm.cooldown = { min = num(sc.cooldown.min), max = num(sc.cooldown.max) } end
    local seen = {}
    for _, ph in ipairs(is_table(sc.placeholders) and sc.placeholders or {}) do
        local n = pretty(ph.name)
        if n and not seen[n] then
            seen[n] = true
            nm.placeholders[#nm.placeholders + 1] = { name = n, respawn = num(ph.respawntime), chance = num(ph.chance) }
        end
    end
    return nm
end

-- the mob as the card wants it, from the API's JSON
function D.shape(j)
    local detects = num(j.detects) or 0
    local min_l, max_l = num(j.minLevel), num(j.maxLevel)
    if min_l and max_l and min_l > max_l then min_l, max_l = max_l, min_l end
    local family, family_key = family_name(num(j.family))
    return {
        family = family, family_key = family_key,
        mobid = num(j.mobid), poolid = num(j.poolid), zone = num(j.zoneid),
        zone_name = zone_name(num(j.zoneid), j.zone_name),
        name = pretty(j.name), family_id = num(j.family), job = num(j.job),
        min_level = min_l or max_l, max_level = max_l or min_l,
        hp = (num(j.HP) or 0) > 0 and num(j.HP) or nil,
        respawn = num(j.respawntime), spawntype = num(j.spawntype),
        aggro = j.aggro == true, true_detection = j.trueDetection == true, link = j.link == true,
        detects = detects,
        senses = {
            sight = j.detect and j.detect.sight == true or bit.band(detects, 0x01) ~= 0,
            sound = j.detect and j.detect.sound == true or bit.band(detects, 0x02) ~= 0,
            low_hp = j.detect and (j.detect.lowHP == true or j.detect.lowHp == true) or bit.band(detects, 0x04) ~= 0,
            magic = j.detect and j.detect.magic == true or bit.band(detects, 0x20) ~= 0,
            weaponskill = j.detect and j.detect.weaponskill == true or bit.band(detects, 0x40) ~= 0,
            ability = j.detect and j.detect.jobAbility == true or bit.band(detects, 0x80) ~= 0,
            scent = j.detect and j.detect.scent == true or bit.band(detects, 0x100) ~= 0,
        },
        drops = shape_drops(j.drops),
        nm = shape_nm(j.spawnConditions)
            or (is_table(j.dynamic) and j.dynamic.nm == true and { placeholders = {} } or nil), -- a camp's NM: no lottery
        -- a standing camp the server makes as it runs (the site's dynamic_mob_spawns): its kind and what made it
        camp = is_table(j.dynamic) and { kind = j.dynamic.kind, source = j.dynamic.source } or nil,
        pos = is_table(j.pos) and { x = num(j.pos.x), y = num(j.pos.y), z = num(j.pos.z) } or nil,
    }
end

-- two names for one monster? ("Magic_Jar", "Magic Jar")
local function same_name(a, b)
    local function norm(n) return tostring(n or ''):gsub('_', ' '):lower() end
    return norm(a) == norm(b)
end

-------------------------------------------------------------------------------
-- The cache: memory, then the zone's file, then the site
-------------------------------------------------------------------------------

D.mem = {}         -- id -> { at, json } or { at, none = true }
D.state = {}       -- id -> 'loading' | 'error' | 'none' | 'ready'
D.err = {}         -- id -> { at, why }
local zones_read = {}
local dirty = {}   -- zone -> true
local inflight = 0
D.pause_until = 0  -- the site said "too many" (429): nothing is asked before this
D.requests = 0     -- (for the settings page and the tests)

local function zone_of(id) return bit.band(bit.rshift(id, 12), 0xFFF) end
local function file_of(zone) return 'bestiary/cache/' .. zone .. '.json' end

local function read_zone(zone)
    if zones_read[zone] then return end
    zones_read[zone] = true
    local text = vana.settings.read(file_of(zone))
    if not text then return end
    local ok, t = pcall(vana.json.decode, text)
    if not ok or not is_table(t) or not is_table(t.mobs) then return end
    for k, v in pairs(t.mobs) do
        local id = tonumber(k)
        if id and is_table(v) and D.mem[id] == nil then D.mem[id] = v end
    end
end

function D.save()
    for zone in pairs(dirty) do
        local mobs, list = {}, {}
        for id, v in pairs(D.mem) do
            if zone_of(id) == zone then list[#list + 1] = { id, v } end
        end
        table.sort(list, function (a, b) return (a[2].at or 0) > (b[2].at or 0) end)
        for i = 1, math.min(#list, MAX_ZONE_ENTRIES) do mobs[tostring(list[i][1])] = list[i][2] end
        local text = vana.json.encode({ v = 1, mobs = mobs }, true)
        if text then
            local ok, why = vana.settings.write(file_of(zone), text)
            if not ok then log('cache not written: ' .. tostring(why)) end
        end
    end
    dirty = {}
end

function D.clear()
    D.mem, D.state, D.err, zones_read, dirty, D.shaped = {}, {}, {}, {}, {}, {}
    local folder = vana.settings.path('bestiary/cache')
    if folder and vana.fs.is_dir(folder) then
        for _, f in ipairs(vana.fs.list(folder, '.*\\.json', 'files') or {}) do vana.settings.remove('bestiary/cache/' .. f) end
    end
end

D.shaped = {} -- id -> the shaped mob, made once per answer
local function remember(id, entry)
    D.mem[id] = entry
    D.shaped[id] = nil
    dirty[zone_of(id)] = true
end

-- a request that failed is not tried again for RETRY seconds, whether or not there is an older answer to show
local function waiting(e) return e ~= nil and mono() - e.at < RETRY end

local asking = {} -- id -> true while its request is out: one at a time for each monster
local function ask(id)
    if asking[id] or inflight >= 3 or mono() < D.pause_until then return false end
    asking[id] = true
    inflight = inflight + 1
    D.requests = D.requests + 1
    D.state[id] = D.state[id] == 'ready' and 'ready' or 'loading'
    local url = D.SITE .. '/api/mob/spawn/' .. tostring(id)
    local ok, err = pcall(vana.http.get, url, { timeout = 10, max_time = 20, headers = { Accept = 'application/json' } },
        function (res, e)
            asking[id] = nil
            inflight = inflight - 1
            if e or not res then
                D.err[id] = { at = mono(), why = e and (e.code or tostring(e)) or 'no answer' }
                if D.state[id] ~= 'ready' then D.state[id] = 'error' end
                return
            end
            if res.status == 404 then
                remember(id, { at = now(), none = true, name = D.asked_name[id] })
                D.state[id] = 'none'
                return
            end
            if res.status == 429 then
                D.pause_until = mono() + 60
                D.err[id] = { at = mono(), why = 'busy' }
                if D.state[id] ~= 'ready' then D.state[id] = 'error' end
                return
            end
            if not res.ok then
                D.err[id] = { at = mono(), why = 'site ' .. tostring(res.status) }
                if D.state[id] ~= 'ready' then D.state[id] = 'error' end
                return
            end
            local okj, j = pcall(res.json, res)
            if not okj or not is_table(j) or j.mobid == nil then
                D.err[id] = { at = mono(), why = 'bad answer' }
                if D.state[id] ~= 'ready' then D.state[id] = 'error' end
                return
            end
            remember(id, { at = now(), json = j })
            D.err[id] = nil
            D.state[id] = 'ready'
        end)
    if not ok then
        asking[id] = nil
        inflight = inflight - 1
        D.err[id] = { at = mono(), why = tostring(err) }
        D.state[id] = 'error'
        return false
    end
    return true
end

-- What is known about monster `id` now: the shaped mob (or nil) and the state ('ready', 'loading', 'none', 'error').
-- Asks the site when there's nothing, when what there is has gone stale, and again after a failure.
-- The mob for in-game id `id`, its state ('ready', 'loading', 'none', 'error') and, for an error, why. `name` and
-- `camp` (an index of 0x700 or more: a dynamic entity) for a camp's id, which holds for one boot only: an answer for
-- another name is asked again.
D.asked_name = {}
D.since = os.time() -- answers from before this session (the disk cache) may be another boot's camp
function D.get(id, name, camp)
    if not id or id == 0 then return nil, 'none' end
    read_zone(zone_of(id))
    local entry = D.mem[id]
    if camp and name then
        D.asked_name[id] = name
        -- (only an answer from before this session: a fresh one stands, whatever its name, so nothing asks again and again)
        if entry and (entry.at or 0) < D.since
            and not same_name(entry.none and entry.name or (entry.json and entry.json.name), name) then
            D.mem[id], D.shaped[id], entry = nil, nil, nil -- another camp had this id at another boot
        end
    end
    local age = entry and (now() - (entry.at or 0)) or nil
    local state = D.state[id]
    if entry and entry.none then
        if age > (camp and CAMP_NONE_FRESH or NONE_FRESH) and not waiting(D.err[id]) then ask(id) end
        return nil, 'none'
    end
    if entry and entry.json then
        if age > FRESH and not waiting(D.err[id]) and ask(id) then D.state[id] = 'ready' end
        local s = D.shaped[id]
        if s == nil then
            local ok, shaped = pcall(D.shape, entry.json)
            if not ok then log('shape ' .. id .. ': ' .. tostring(shaped)) return nil, 'error' end
            s = shaped
            D.shaped[id] = s
        end
        return s, 'ready'
    end
    if state == 'loading' then return nil, 'loading' end
    local e = D.err[id]
    if waiting(e) then return nil, 'error', e.why end
    if not ask(id) then return nil, e and 'error' or 'loading', e and e.why end
    return nil, 'loading'
end

function D.forget_zone()
    D.checked = {}
end

-- (for tests)
D._zone_of = zone_of
D.family_name = family_name
D.zone_name = zone_name

-------------------------------------------------------------------------------
-- The browser's data: a zone's monsters, who drops an item, and item names
-------------------------------------------------------------------------------

-- A GET of the site's API under the same limits as the cards' (three at a time, the pause after a 429). done(status,
-- json or nil, why) is called once; false if it couldn't be asked now (ask again later).
local function fetch(path, done)
    if inflight >= 3 or mono() < D.pause_until then return false end
    inflight = inflight + 1
    D.requests = D.requests + 1
    local ok, err = pcall(vana.http.get, D.SITE .. path, { timeout = 10, max_time = 20, headers = { Accept = 'application/json' } },
        function (res, e)
            inflight = inflight - 1
            if e or not res then return done(nil, nil, e and (e.code or tostring(e)) or 'no answer') end
            if res.status == 429 then
                D.pause_until = mono() + 60
                return done(429, nil, 'busy')
            end
            if res.status == 404 then return done(404, nil) end
            if not res.ok then return done(res.status, nil, 'site ' .. tostring(res.status)) end
            local okj, j = pcall(res.json, res)
            if not okj or not is_table(j) then return done(res.status, nil, 'bad answer') end
            done(res.status, j)
        end)
    if not ok then
        inflight = inflight - 1
        log('fetch ' .. path .. ': ' .. tostring(err))
        return false
    end
    return true
end
D.fetch = fetch

-- A zone's monsters: /api/zone/<id>/mobs, kept on disk (zones\<id>.json) like the cards. Returns the zone ({ zoneid,
-- zone_name, mobs = { ... } }) and its state: 'ready', 'loading', 'none' (the site lists nothing there) or 'error' (why).
D.zone_mem, D.zone_state, D.zone_err = {}, {}, {}
local zone_files_read = {}

local function zone_file(z) return 'bestiary/zones/' .. z .. '.json' end

local asking_zone = {} -- zone -> true while its request is out
local function ask_zone(z)
    if asking_zone[z] then return false end
    -- ('loading' only once it's asked: a request the limits held back is asked again next time)
    local asked = fetch('/api/zone/' .. z .. '/mobs', function (status, j, why)
        asking_zone[z] = nil
        if status == 404 then
            D.zone_mem[z] = { at = now(), none = true }
            D.zone_state[z] = 'none'
        elseif j and is_table(j.mobs) then
            D.zone_mem[z] = { at = now(), data = j }
            D.zone_state[z] = 'ready'
            D.zone_err[z] = nil
        else
            D.zone_err[z] = { at = mono(), why = why or 'no answer' }
            if D.zone_state[z] ~= 'ready' then D.zone_state[z] = 'error' end
            return
        end
        local text = vana.json.encode(D.zone_mem[z])
        if text then pcall(vana.settings.write, zone_file(z), text) end
    end)
    if asked then
        asking_zone[z] = true
        if D.zone_state[z] ~= 'ready' then D.zone_state[z] = 'loading' end
    end
    return asked
end

function D.zone(z)
    if not z or z <= 0 then return nil, 'none' end
    if not zone_files_read[z] then
        zone_files_read[z] = true
        local text = vana.settings.read(zone_file(z))
        local ok, t = pcall(function () return text and vana.json.decode(text) end)
        if ok and is_table(t) and (t.data or t.none) then D.zone_mem[z] = t end
    end
    local entry = D.zone_mem[z]
    local state = D.zone_state[z]
    local age = entry and (now() - (entry.at or 0)) or nil
    if entry and entry.none then
        if age > NONE_FRESH and not waiting(D.zone_err[z]) then ask_zone(z) end
        return nil, 'none'
    end
    if entry and entry.data then
        if age > FRESH and not waiting(D.zone_err[z]) then ask_zone(z) end
        return entry.data, 'ready'
    end
    if state == 'loading' then return nil, 'loading' end
    local e = D.zone_err[z]
    if waiting(e) then return nil, 'error', e.why end
    if not ask_zone(z) then return nil, e and 'error' or 'loading', e and e.why end
    return nil, 'loading'
end

-- Who drops an item: /api/item/<id>/drops, kept for the session (a day at most). Each row: { poolid, name, zone,
-- zone_name, chance (percent), kind ('Normal', 'Steal', 'Despoil', ...), group_rate }. Returns the rows and a state.
D.item_mem, D.item_state, D.item_err = {}, {}, {}

function D.item_drops(id)
    if not id or id <= 0 then return nil, 'none' end
    local entry = D.item_mem[id]
    if entry and now() - entry.at < NONE_FRESH then return entry.rows, #entry.rows > 0 and 'ready' or 'none' end
    if D.item_state[id] == 'loading' then return nil, 'loading' end
    local e = D.item_err[id]
    if e and mono() - e.at < RETRY then return nil, 'error', e.why end
    local asked = fetch('/api/item/' .. id .. '/drops', function (status, j, why)
        if status == 404 or (j and is_table(j.drops)) then
            local rows = {}
            for _, r in ipairs(j and j.drops or {}) do
                if is_table(r) then
                    rows[#rows + 1] = {
                        poolid = num(r.mobid), name = pretty(r.mob_name), zone = num(r.zoneid),
                        zone_name = zone_name(num(r.zoneid), r.zone_name),
                        chance = num(r.drop_rate), kind = r.drop_type or 'Normal', group_rate = num(r.group_rate),
                    }
                end
            end
            table.sort(rows, function (a, b) return (a.chance or 0) > (b.chance or 0) end)
            D.item_mem[id] = { at = now(), rows = rows }
            D.item_state[id] = 'ready'
            D.item_err[id] = nil
        else
            D.item_err[id] = { at = mono(), why = why or 'no answer' }
            D.item_state[id] = 'error'
        end
    end)
    if asked then D.item_state[id] = 'loading' end
    return nil, 'loading'
end

-- Item names, searched here (VanaCore's item table; nothing is asked of the site). The index is made at the first
-- search: { { id, name, low }, ... }.
local item_index = nil
local function build_index()
    item_index = {}
    local ok, all = pcall(vana.gamedata.all, 'items')
    if not ok or not is_table(all) then return end
    for id, row in pairs(all) do
        local nid = num(id)
        if nid and nid > 0 and is_table(row) and type(row.name) == 'string' and row.name ~= '' and row.name ~= '.' then
            item_index[#item_index + 1] = { id = nid, name = row.name, low = row.name:lower(), log = type(row.log_name) == 'string' and row.log_name:lower() or nil }
        end
    end
    table.sort(item_index, function (a, b) return a.name < b.name end)
end

-- The items whose name has every word of `text` (or the item of that id), names starting with it first; at most `most`.
function D.find_items(text, most)
    text = tostring(text or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')
    if #text < 2 then return {} end
    if not item_index then build_index() end
    most = most or 80
    local id = tonumber(text)
    local words = {}
    for w in text:gmatch('%S+') do words[#words + 1] = w end
    -- (the name starting with it first, then a word of the name starting with it, then anywhere: "tail" finds Lizard
    -- Tail before Bluetail)
    local first, words_start, rest = {}, {}, {}
    local esc = text:gsub('%p', '%%%0')
    for _, it in ipairs(item_index) do
        local hit = id and it.id == id
        if not hit then
            hit = true
            for _, w in ipairs(words) do
                if not it.low:find(w, 1, true) and not (it.log and it.log:find(w, 1, true)) then hit = false break end
            end
        end
        if hit then
            if it.low:sub(1, #text) == text or (id and it.id == id) then first[#first + 1] = it
            elseif it.low:find('%f[%w]' .. esc) then words_start[#words_start + 1] = it
            else rest[#rest + 1] = it end
            if #first >= most then break end
        end
    end
    for _, list in ipairs({ words_start, rest }) do
        for _, it in ipairs(list) do
            if #first >= most then break end
            first[#first + 1] = it
        end
    end
    return first
end

return D
