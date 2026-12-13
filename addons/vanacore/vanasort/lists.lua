--[[
Magic, Trusts and Abilities: what each spell and ability is, what they can be sorted by, and the rank each one gets.
Read from VanaCore's game data (vana.gamedata); trusts.lua says each trust's job. order.lua does the bags' items.

Ids are the game's own, as vana.sort takes them: a spell's (a trust is a spell to the game), and for abilities a weapon
skill's id, a job ability's or pet command's id + 512, a trait's id + 1536.

An entry is { name, group, kind, element, mp, recast, jobs, job, level }; what a list has no use for is left out.
--]]

local O = require('order')

local L = { ready = false }

local ABILITY, TRAIT = 512, 1536
local LAST = 1023 -- (a key's numbers go from 0 to this)

local ELEMENTS = { fire = 1, ice = 2, wind = 3, earth = 4, lightning = 5, water = 6, light = 7, dark = 8 }
local ELEMENT_NAMES = { 'Fire', 'Ice', 'Wind', 'Earth', 'Lightning', 'Water', 'Light', 'Dark' }

local LEVEL = { id = 'level', name = 'Level, low to high' }
local LEVEL_DOWN = { id = 'level_down', name = 'Level, high to low' }
local NAME = { id = 'name', name = 'Name only' }

-- The three pages. `groups` (in the order they come in until the player moves them) are what `group_key` sorts by.
L.PAGES = {
    magic = {
        group_key = 'skill', group_title = 'Magic skills',
        keys = {
            { id = 'skill', name = 'Magic skill' }, { id = 'element', name = 'Element' }, LEVEL, LEVEL_DOWN,
            { id = 'mp', name = 'MP cost, low to high' }, { id = 'mp_down', name = 'MP cost, high to low' }, NAME,
        },
        groups = {
            { id = 'healing_magic', name = 'Healing' }, { id = 'enhancing_magic', name = 'Enhancing' },
            { id = 'divine_magic', name = 'Divine' }, { id = 'enfeebling_magic', name = 'Enfeebling' },
            { id = 'elemental_magic', name = 'Elemental' }, { id = 'dark_magic', name = 'Dark' },
            { id = 'ninjutsu', name = 'Ninjutsu' }, { id = 'singing', name = 'Songs' },
            { id = 'blue_magic', name = 'Blue magic' }, { id = 'summoning_magic', name = 'Summoning' },
            { id = 'geomancy', name = 'Geomancy' }, { id = 'none', name = 'Everything else' },
        },
        views = {
            { id = 'all', name = 'All your magic' }, { id = 'white', name = 'White Magic' }, { id = 'black', name = 'Black Magic' },
            { id = 'song', name = 'Songs' }, { id = 'ninjutsu', name = 'Ninjutsu' }, { id = 'summoning', name = 'Summoning' },
            { id = 'blue', name = 'Blue Magic' }, { id = 'geomancy', name = 'Geomancy' },
        },
    },
    trusts = {
        group_key = 'role', group_title = 'Roles',
        keys = { { id = 'role', name = 'Role' }, { id = 'job', name = 'Job' }, { id = 'newest', name = 'Newest first' }, { id = 'oldest', name = 'Oldest first' }, NAME },
        groups = {
            { id = 'tank', name = 'Tanks' }, { id = 'healer', name = 'Healers' }, { id = 'support', name = 'Support' },
            { id = 'melee', name = 'Melee' }, { id = 'ranged', name = 'Ranged' }, { id = 'caster', name = 'Casters' },
            { id = 'other', name = 'Everyone else' },
        },
    },
    abilities = {
        keys = { { id = 'job', name = 'Your main job first' }, LEVEL, LEVEL_DOWN, { id = 'recast', name = 'Recast, short to long' }, { id = 'recast_down', name = 'Recast, long to short' }, NAME },
        groups = {},
        views = {
            { id = 'ability', name = 'Job abilities' }, { id = 'pet', name = 'Pet commands' },
            { id = 'weapon', name = 'Weapon skills' }, { id = 'trait', name = 'Job traits' },
        },
    },
}
for id, page in pairs(L.PAGES) do
    page.id, page.entries, page.KEY, page.GROUP = id, {}, {}, {}
    for _, key in ipairs(page.keys) do page.KEY[key.id] = key end
    for i, group in ipairs(page.groups) do page.GROUP[group.id] = i end
end

-- A trust's role, by its job: WAR 1, MNK 2, WHM 3, BLM 4, RDM 5, THF 6, PLD 7, DRK 8, BST 9, BRD 10, RNG 11, SAM 12, NIN 13,
-- DRG 14, SMN 15, BLU 16, COR 17, PUP 18, DNC 19, SCH 20, GEO 21, RUN 22
local ROLES = {
    'melee', 'melee', 'healer', 'caster', 'support', 'melee', 'tank', 'melee', 'melee', 'support', 'ranged', 'melee', 'tank',
    'melee', 'caster', 'melee', 'support', 'melee', 'melee', 'caster', 'support', 'tank',
}
local ROLE_OF = { [999] = 'healer' } -- Monberaux: a PLD to the server, but there to heal

local function clean(name, id) return (tostring(name or id):gsub('[\t\r\n]', ' ')) end

-- Read once, a table at a time with a few frames between (run as a task), then fn()
function L.load(fn)
    local data, trusts = vana.gamedata, require('trusts')
    local magic, trust, abilities = L.PAGES.magic, L.PAGES.trusts, L.PAGES.abilities
    for id, row in pairs(data.spells) do
        if row.type == 'trust' then
            local job = trusts[id]
            trust.entries[id] = { name = clean(row.name, id), job = job or 0, group = trust.GROUP[ROLE_OF[id] or ROLES[job or 0] or 'other'] }
        else
            magic.entries[id] = {
                name = clean(row.name, id), group = magic.GROUP[row.skill_name] or #magic.groups, kind = row.type,
                element = ELEMENTS[row.element], mp = row.mp or 0, jobs = row.jobs or {},
            }
        end
    end
    coroutine.sleepf(5)
    for id, row in pairs(data.weapon_skills) do
        abilities.entries[id] = { name = clean(row.name, id), kind = 'weapon', level = row.skill_level or 0, recast = 0 }
    end
    for id, row in pairs(data.abilities) do
        abilities.entries[id + ABILITY] = {
            name = clean(row.name, id), kind = id >= ABILITY and 'pet' or 'ability', job = row.job, level = row.level or 0, recast = row.recast or 0,
        }
    end
    coroutine.sleepf(5)
    for id, row in pairs(data.traits) do
        local jobs = {}
        for _, step in ipairs(row.levels or {}) do jobs[step.job] = math.min(jobs[step.job] or LAST, step.level or 0) end
        abilities.entries[id + TRAIT] = { name = clean(row.name, id), kind = 'trait', jobs = jobs, recast = 0 }
    end
    L.ready = true
    fn()
end

-------------------------------------------------------------------------------
-- The ranks
-------------------------------------------------------------------------------

-- The level a spell, ability or trait comes at for jobs = { main, sub }: the main job's, else the support job's, else
-- the first any job has it
local function level_of(entry, jobs)
    if entry.jobs == nil then return entry.level or 0 end
    local level = entry.jobs[jobs[1]] or entry.jobs[jobs[2]]
    if level ~= nil then return level end
    for _, any in pairs(entry.jobs) do level = math.min(level or any, any) end
    return level or LAST
end

-- 1 the main job's, 2 the support job's, 3 neither's (a weapon skill is no job's: 1, so they stay as they tie)
local function job_place(entry, jobs)
    if entry.kind == 'weapon' then return 1 end
    for i = 1, 2 do
        if entry.job == jobs[i] or (entry.jobs ~= nil and entry.jobs[jobs[i]] ~= nil) then return i end
    end
    return 3
end

local function capped(v) return math.max(0, math.min(LAST, math.floor(v))) end

local function value_of(page, key, id, entry, places, jobs)
    if key == page.group_key then return places[entry.group] end
    if key == 'element' then return entry.element or LAST end
    if key == 'level' then return capped(level_of(entry, jobs)) end
    if key == 'level_down' then return LAST - capped(level_of(entry, jobs)) end
    if key == 'mp' then return capped(entry.mp) end
    if key == 'mp_down' then return LAST - capped(entry.mp) end
    if key == 'recast' then return capped(entry.recast / 4) end
    if key == 'recast_down' then return LAST - capped(entry.recast / 4) end
    if key == 'oldest' then return capped(id - 896) end
    if key == 'newest' then return LAST - capped(id - 896) end
    if key == 'job' then return page.id == 'abilities' and job_place(entry, jobs) or (entry.job > 0 and entry.job or LAST) end
    return 0 -- name, none: every one the same, so what comes after decides
end

-- choice: { first, second (a key's id, or 'none'), groups, by_name }; jobs: { main, sub }. -> { [id] = rank }, 1 the first.
-- What ties shares a rank, so the game's own order decides; with by_name it's A to Z and every rank is its own.
function L.ranks(page, choice, jobs)
    local places, rows = {}, {}
    for place, id in ipairs(O.group_list(choice.groups, page)) do places[page.GROUP[id]] = place end
    for id, entry in pairs(page.entries) do
        local value = value_of(page, choice.first, id, entry, places, jobs) * (LAST + 1) + value_of(page, choice.second, id, entry, places, jobs)
        rows[#rows + 1] = { id = id, value = value, name = entry.name:lower() }
    end
    local by_name = choice.by_name or choice.first == 'name'
    table.sort(rows, function (a, b)
        if a.value ~= b.value then return a.value < b.value end
        if by_name and a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    local ranks, rank, last = {}, 0, nil
    for _, row in ipairs(rows) do
        if by_name or row.value ~= last then rank = rank + 1 end
        ranks[row.id], last = rank, row.value
    end
    return ranks
end

-------------------------------------------------------------------------------
-- The preview
-------------------------------------------------------------------------------

local function has_bit(bits, n)
    local byte = type(bits) == 'string' and bits:byte(math.floor(n / 8) + 1) or nil
    return byte ~= nil and bit.band(byte, bit.lshift(1, n % 8)) ~= 0
end

-- What the character has, of `view` (a view's id; nil for a page without them), in the ranks' order: { id, name, rank }.
-- `levels` { main, sub }: only the spells those jobs can cast at those levels, as the game's lists have it.
function L.known(page, view, ranks, bits, jobs, levels)
    local out = {}
    for id, entry in pairs(page.entries) do
        local castable = entry.jobs == nil or levels == nil
        for i = 1, castable and 0 or 2 do castable = castable or (entry.jobs[jobs[i]] or LAST) <= levels[i] end
        if castable and (view == nil or view == 'all' or entry.kind == view) and has_bit(bits, id) then
            out[#out + 1] = { id = id, name = entry.name, rank = ranks[id] or math.huge }
        end
    end
    table.sort(out, function (a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.id < b.id
    end)
    return out
end

-- The heading an entry is under, for the first key; nil for a key without headings
function L.heading(page, id, key, jobs)
    local entry = page.entries[id]
    if key == page.group_key then return page.groups[entry.group].name end
    if key == 'element' then return ELEMENT_NAMES[entry.element] or 'No element' end
    if key == 'level' or key == 'level_down' then
        local level = level_of(entry, jobs)
        if entry.kind == 'weapon' then return level > 0 and ('Skill ' .. level) or 'No skill level' end
        return level == LAST and 'No job' or 'Level ' .. level
    end
    if key == 'mp' or key == 'mp_down' then return entry.mp .. ' MP' end
    if key == 'job' and page.id == 'trusts' then
        local job = vana.gamedata.jobs[entry.job]
        return entry.job > 0 and job ~= nil and job.name or 'No job'
    end
    if key == 'job' and entry.kind ~= 'weapon' then return ({ 'Main job', 'Support job', 'Other' })[job_place(entry, jobs)] end
    return nil
end

return L
