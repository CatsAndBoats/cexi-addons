-- What the store knows: the catalog (the addons ffxiprivateservers.com lists), what of it is on this PC
-- (installed, at which version, loaded or not), and the pictures.
--
-- The catalog (schema 1), in the site's own field names: { schema, generatedAt, addons = { ... } }, an addon being
--   slug, name (its title), packageName (the package's own name: its folder under addons\vanacore), version, author,
--   framework, targetServer (nil: any server), summary, description, trusted (reviewed, and the file is the one
--   reviewed), reviewStatus, scanStatus, hosted (the site serves the file itself), sizeBytes, sha256, downloadUrl,
--   pageUrl, screenshots { { url, thumbUrl, width, height } or a plain url }, featured, downloads, createdAt, updatedAt,
--   updateInReview and pendingVersion (a newer file waiting for review), source { type 'upload' | 'github', repo, tag, commit },
--   virusScanned (the site's virus scanner passed the file it serves), luaFlags (what its scan of the Lua noticed),
--   nativeCode (it holds native code the site hasn't approved), layout (where its files sit in the zip: its root files
--   say whether it's a plugin's package, plugin.json; hasNativeCode, whether it holds a DLL or the like)
-- It is asked of the site (GET /api/addons: every framework) and kept, so a start with no network still has one.
--
-- What may be installed is decided here, once (entry's `locked`): an addon of a framework this VanaCore can install
-- (D.installs: the one place that says which), whose file the site hosts itself, with a whole sha256 and
-- a download address on the site. Trusted or not: one the site hasn't reviewed is `unreviewed`, and the window asks
-- before it is fetched. Native code (a plugin's package, VanaCore installing its DLL into plugins\<vanacore|ashita|windower>\)
-- only when the site has reviewed and approved the very file, and says so (trusted, reviewStatus approved; nativeCode
-- says only that it holds native code). Never a file the
-- site's virus scan hasn't passed, never one the site's review turned down, never the store itself
-- (it ships with VanaCore and updates itself from GitHub, updater.lua, and isn't listed at all).
--
-- DAT mods are in the same list (D.addons), each an entry of the same shape with `mod` set. They aren't the site's: they
-- come from datmods.json in CatsAndBoats/cexi-addons, and datmods.lua reads, looks for and installs them.
local U = require('ui')

local D = {
    addons = {}, site = {}, mods = {}, by_slug = {}, by_name = {}, state = 'empty', source = nil, why = nil, loaded_at = 0,
    local_rev = 0, looked_at = -1e9,
}

local function clock() return vana.time.clock() end

local function read_file(path, limit)
    local f = io.open(path, 'rb')
    if f == nil then return nil end
    local text = f:read(limit or '*a')
    f:close()
    return text
end
D.read_file = read_file

-------------------------------------------------------------------------------
-- Words for figures
-------------------------------------------------------------------------------

function D.size_text(bytes)
    bytes = tonumber(bytes) or 0
    if bytes >= 1024 * 1024 then return string.format('%.1f MB', bytes / (1024 * 1024)) end
    return string.format('%d KB', math.max(1, math.floor((bytes + 1023) / 1024)))
end

local MONTHS = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }
function D.date_text(iso)
    local y, m, d = tostring(iso or ''):match('^(%d%d%d%d)-(%d%d)-(%d%d)')
    if y == nil then return tostring(iso or '') end
    return string.format('%s %d, %s', MONTHS[tonumber(m)] or m, tonumber(d), y)
end

-- Nov 20, with the year only when it isn't the catalog's
function D.short_date(iso)
    local y, m, d = tostring(iso or ''):match('^(%d%d%d%d)-(%d%d)-(%d%d)')
    if y == nil then return nil end
    local text = string.format('%s %d', MONTHS[tonumber(m)] or m, tonumber(d))
    if y ~= tostring(D.generated or ''):sub(1, 4) then text = text .. ', ' .. y end
    return text
end

-- seconds since an ISO time in UTC (2026-12-17T10:20:00Z), nil if it can't be read
function D.age(iso)
    local y, m, d, H, M, sec = tostring(iso or ''):match('^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)')
    if y == nil then return nil end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    -- (days since 1970-01-01, by the civil calendar: no time zone in it)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    local at = (era * 146097 + doe - 719468) * 86400 + tonumber(H) * 3600 + tonumber(M) * 60 + tonumber(sec)
    return os.time() - at
end

-- How long ago an addon was last updated, for its card: 'just' within the hour, its hours within a day, else nil
function D.updated_ago(a)
    local age = D.age(a.updated_at)
    if age == nil or age < -300 then return nil end
    if age < 3600 then return 'just', 0 end
    if age < 86400 then return 'hours', math.floor(age / 3600) end
    return nil
end

-- 1,234
function D.count_text(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return (out:gsub('^,', ''))
end

-- 950, 1.2k, 12k, 3.4M: a count in the least room
function D.compact_count(n)
    n = math.floor(tonumber(n) or 0)
    local function short(v, unit)
        local text = v < 10 and string.format('%.1f', math.floor(v * 10) / 10) or tostring(math.floor(v))
        return (text:gsub('%.0$', '')) .. unit
    end
    if n < 1000 then return tostring(n) end
    if n < 1000000 then return short(n / 1000, 'k') end
    return short(n / 1000000, 'M')
end

-- as the site says it: "1 download", "12 downloads"
function D.downloads_text(n)
    return D.count_text(n) .. (math.floor(tonumber(n) or 0) == 1 and ' download' or ' downloads')
end

-- this VanaCore is `version` or newer (vana.version, '0.9.57'); false where it doesn't say
function D.core_at_least(version)
    local v = tostring(vana.version or ''):match('^v?(%d[%d%.]*)')
    return v ~= nil and D.compare_versions(v, version) >= 0
end

-- 1.10 is newer than 1.9, 1.0.1 than 1.0; anything that isn't a number sorts as text after the numbers
function D.compare_versions(a, b)
    local pa, pb = {}, {}
    for part in tostring(a or ''):gmatch('[^%.%-%+%s]+') do pa[#pa + 1] = part end
    for part in tostring(b or ''):gmatch('[^%.%-%+%s]+') do pb[#pb + 1] = part end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or '0', pb[i] or '0'
        local nx, ny = tonumber(x), tonumber(y)
        if nx and ny then
            if nx ~= ny then return nx < ny and -1 or 1 end
        elseif x ~= y then
            if nx then return -1 elseif ny then return 1 end
            return x < y and -1 or 1
        end
    end
    return 0
end

-------------------------------------------------------------------------------
-- The catalog
-------------------------------------------------------------------------------

local function text_of(v, fallback) return type(v) == 'string' and v or fallback end

-- The frameworks the site lists: as a card says them, the rail's group each is under, and the folder of VanaCore's
-- that holds its addons (addons\vanacore, addons\ashita, addons\windower). A plugin is native code and has none: VanaCore
-- puts it in the plugins folder its plugin.json or its DLL says.
D.FRAMEWORKS = {
    vanacore = { name = 'VanaCore', family = 'vanacore', dir = 'vanacore' },
    ['vanacore-plugin'] = { name = 'VanaCore plugin', family = 'vanacore', plugin = true },
    ['ashita-addon'] = { name = 'Ashita', family = 'ashita', dir = 'ashita' },
    ['ashita-plugin'] = { name = 'Ashita plugin', family = 'ashita', plugin = true, host = 'ashita' },
    windower = { name = 'Windower', family = 'windower', dir = 'windower' },
}
D.DIRS = { 'vanacore', 'ashita', 'windower' }

-- Whether this VanaCore installs a framework's addons: the one place that says. Its own, always; Ashita's and
-- Windower's when it says it takes their plain zips (vana.addons.package_frameworks: nil on a VanaCore that doesn't,
-- and an entry of theirs then sends the player to its page on the site). Never a plugin or an unknown framework.
-- (`plain`: the entry is a zip as its author published it, with no addon.json, not a VanaCore package. A VanaCore
-- addon can come that way too, and then needs the same of the engine as Ashita's and Windower's.)
function D.installs(framework, plain)
    local kind = D.FRAMEWORKS[framework]
    if kind == nil or kind.plugin or kind.dir == nil then return false end
    if framework == 'vanacore' and not plain then return true end
    local can = vana.addons.package_frameworks
    return type(can) == 'table' and can[framework] == true
end
D.SELF = 'vanastore'

-- Where the catalog comes from, and the only place a package, a picture or a page may be: the site. (A developer's own
-- copy of the site for testing is named in settings.json's "origin": https anywhere, plain http on this PC only.)
local HOME = 'https://ffxiprivateservers.com'
D.origin = HOME
function D.set_origin(url)
    url = type(url) == 'string' and url:gsub('/+$', '') or ''
    local ok = url:match('^https://[%w%.%-]+:?%d*$') or url:match('^http://127%.0%.0%.1:?%d*$') or url:match('^http://localhost:?%d*$')
    D.origin = ok and url or HOME
    return D.origin
end
local function on_site(url) return type(url) == 'string' and url:sub(1, #D.origin + 1) == D.origin .. '/' end
D.on_site = on_site

-- a description as plain lines: the marks of markdown that would show as clutter are taken off ("- " lists stay)
local function plain(text)
    text = text:gsub('\r\n', '\n'):gsub('\r', '\n')
    text = text:gsub('%*%*(.-)%*%*', '%1'):gsub('__(.-)__', '%1'):gsub('`([^`\n]*)`', '%1')
    text = text:gsub('%[([^%]\n]+)%]%(([^%)\n]+)%)', '%1')
    local lines = {}
    for line in (text .. '\n'):gmatch('(.-)\n') do
        lines[#lines + 1] = (line:gsub('^%s*#+%s*', ''):gsub('%s+$', ''))
    end
    return (table.concat(lines, '\n'):gsub('\n\n\n+', '\n\n'):gsub('^%s+', ''):gsub('%s+$', ''))
end

D.plain = plain

-- a card's two lines, where the site gives none: the description's first sentences
local function summary_of(description, title)
    local first = description:match('^([^\n]+)') or ''
    -- (a first line that is only a heading - the addon's name again, no full stop - is passed over for what follows)
    if title and #first < 90 and first:lower():sub(1, #title) == title:lower() and not first:match('[%.!?]$') then
        local rest = description:sub(#first + 1):match('^%s*([^\n]+)')
        if rest then first = rest end
    end
    if #first <= 170 then return first end
    local cut = first:sub(1, 170):match('^(.*[%.!?])%s') or first:sub(1, 160):match('^(.*)%s') or first:sub(1, 160)
    return cut
end
D.summary_of = summary_of

-- What the site's scan of an addon's Lua found, in plain words (its `luaFlags`), for an addon nobody has reviewed.
-- The scan matches text in .lua files, so a flag is a sign, not proof: a comment can set one off. These seven are
-- all the site gives; one this store hasn't a phrase for is said by its own name.
D.FLAG_WORDS = {
    ['file-access'] = 'reads or writes files on this computer',
    ['dynamic-code'] = 'builds and runs code as it goes',
    ['http-lib'] = 'can call web addresses',
    ['socket-lib'] = 'can open network connections',
    ['ssl-lib'] = 'can make encrypted network connections',
    ['base64-blob'] = 'holds a long block of encoded data',
}
D.FLAG_ORDER = { 'file-access', 'dynamic-code', 'http-lib', 'socket-lib', 'ssl-lib', 'base64-blob' }

-- The scan's findings as sentences: `strong`, the one a player should notice (it can run other programs: said on its
-- own and not softened), and `rest`, the others in one sentence. nil for none.
function D.flag_lines(a)
    local has, said, known = {}, {}, { ['os-execute'] = true }
    for _, flag in ipairs(a.flags or {}) do has[flag] = true end
    for _, flag in ipairs(D.FLAG_ORDER) do
        known[flag] = true
        if has[flag] then said[#said + 1] = D.FLAG_WORDS[flag] end
    end
    for _, flag in ipairs(a.flags or {}) do
        if not known[flag] then said[#said + 1] = 'is flagged for ' .. flag:gsub('[-_]', ' ') end
    end
    local strong = has['os-execute'] and "The site's scan found code that can run other programs on this computer." or nil
    local rest = nil
    if #said > 0 then
        local list = #said == 1 and said[1] or (table.concat(said, ', ', 1, #said - 1) .. ' and ' .. said[#said])
        rest = "The site's scan " .. (strong and 'also ' or '') .. 'found signs that it ' .. list .. '. Many addons do.'
    end
    return strong, rest
end

-- one entry, checked: nil and why if it can't be shown
local function entry(raw)
    if type(raw) ~= 'table' then return nil, 'not an entry' end
    local slug = text_of(raw.slug)
    if slug == nil or not slug:match('^[%w_.%-]+$') then return nil, 'no slug' end
    local framework = text_of(raw.framework, 'unknown'):lower()
    local kind = D.FRAMEWORKS[framework]
    -- (a package's addon.json comes before the site's word: it's VanaCore's own format, so its addon is a VanaCore one and
    -- goes in addons\vanacore, whichever framework the site lists it under)
    local layout = type(raw.layout) == 'table' and raw.layout or nil
    local manifest = layout ~= nil and ((type(layout.addonJson) == 'string' and layout.addonJson ~= '') or layout.addonJson == true)
    if manifest and not (kind ~= nil and kind.plugin) then framework, kind = 'vanacore', D.FRAMEWORKS.vanacore end
    -- (the store ships with VanaCore and updates itself, updater.lua: it never lists itself)
    if slug:lower() == D.SELF or text_of(raw.packageName, ''):lower() == D.SELF then return nil, nil end
    -- (the package's own name is the folder it installs into: the same rule VanaCore holds a name to)
    local name = text_of(raw.packageName)
    if name ~= nil and (not name:match('^[%w_.%-]+$') or #name > 64 or name:find('..', 1, true)) then name = nil end
    local server = text_of(raw.targetServer)
    if server == '' then server = nil end
    local description = plain(text_of(raw.description, ''))
    local a = {
        slug = slug, name = name and name:lower() or nil, title = text_of(raw.name, slug), author = text_of(raw.author, ''),
        version = text_of(raw.version, tostring(raw.version or '')),
        framework = framework, framework_name = kind and kind.name or '', family = kind and kind.family or 'other',
        trusted = raw.trusted == true, hosted = raw.hosted ~= false,
        review = text_of(raw.reviewStatus, ''):lower(), scan = text_of(raw.scanStatus, ''):lower(),
        compatibility = server and 'server' or 'general', server = server, server_key = server and D.server_key(server) or nil,
        summary = text_of(raw.summary, ''), description = description,
        updated = text_of(raw.updatedAt, text_of(raw.createdAt, '')):sub(1, 10),
        -- (the whole times, for the order: the site's are UTC ISO 8601, which sort as text)
        created_at = text_of(raw.createdAt, ''), updated_at = text_of(raw.updatedAt, text_of(raw.createdAt, '')),
        downloads = tonumber(raw.downloads), featured = raw.featured == true, page = text_of(raw.pageUrl),
        package = { url = text_of(raw.downloadUrl), size = tonumber(raw.sizeBytes) or 0, sha256 = text_of(raw.sha256, ''):lower() },
        shots = {},
    }
    a.status = a.trusted and 'trusted' or 'pending'
    a.kind = 'addon' -- (what the toolbar's choice goes by: 'addon', 'plugin' or 'dat')
    -- native code (a plugin, or a package holding a DLL or the like): never installed from the store
    -- where the addon's files sit in the zip, for a framework whose zips come as their authors publish them
    local root = layout and text_of(layout.packageRoot, ''):gsub('[/\\]+$', '') or ''
    if root:find('..', 1, true) or root:find(':', 1, true) or root:match('^[/\\]') or #root > 200 then root = '' end
    a.root = root ~= '' and root or nil
    -- A package (the site found its addon.json) or a plain zip: the site's layout says, not the framework. With no
    -- layout given, VanaCore's are packages and the others plain.
    if layout ~= nil then
        a.plain = not manifest
    else
        a.plain = framework ~= 'vanacore'
    end
    a.dir = kind and kind.dir or nil
    -- A plugin's package: plugin.json at its root (VanaCore's format for an Ashita or Windower plugin, its DLL in the
    -- folder of its name). Its name is the manifest's; where the catalog gives no packageName, the package's one folder.
    if framework == 'vanacore' and layout ~= nil and type(layout.rootFiles) == 'table' then
        for _, f in ipairs(layout.rootFiles) do
            if type(f) == 'string' and f:lower() == 'plugin.json' then a.plugin = true end
        end
    end
    -- (or a plugin the site lists as one: an Ashita plugin's zip, its DLL in the folder of its name, whose host VanaCore
    -- reads from the DLL itself, or a plugin made for VanaCore)
    if kind ~= nil and kind.plugin == true then a.plugin, a.host = true, kind.host end
    if a.plugin then
        a.kind = 'plugin'
        a.plain, a.dir, a.framework_name = false, nil, kind and kind.plugin and kind.name or 'Plugin'
        local folders = layout ~= nil and type(layout.rootFolders) == 'table' and layout.rootFolders or {}
        local folder = text_of(raw.packageName) or (#folders == 1 and text_of(folders[1])) or nil
        if folder ~= nil and folder:match('^[%w_.%-]+$') and #folder <= 64 and not folder:find('..', 1, true) then
            a.name, a.plugin_name = folder:lower(), folder
        else
            a.name, a.plugin_name = nil, nil
        end
    end
    -- Native code: the site's word (nativeCode: native code it hasn't approved), or an Ashita plugin's own listing.
    -- Where the site says nothing, what its scan of the zip found. Never one the site hasn't reviewed, whatever it says.
    local holds_native = (layout ~= nil and layout.hasNativeCode == true) or a.plugin == true
    if raw.nativeCode ~= nil then a.native = raw.nativeCode == true else a.native = holds_native end
    if kind ~= nil and kind.plugin == true then a.native = true end
    if holds_native and not a.trusted then a.native = true end
    a.virus_scanned = raw.virusScanned == true
    a.flags = {}
    if type(raw.luaFlags) == 'table' then
        for _, flag in ipairs(raw.luaFlags) do
            if type(flag) == 'string' and flag:match('^[%w_%-]+$') and #flag <= 40 and #a.flags < 12 then a.flags[#a.flags + 1] = flag:lower() end
        end
    end
    -- a listing mirrored from GitHub onto the site: its repository (owner/name), release tag and short commit, for
    -- the page (the file and its checksum are the site's either way)
    local src = type(raw.source) == 'table' and raw.source or nil
    if src and text_of(src.type, ''):lower() == 'github' then
        local repo = text_of(src.repo, ''):gsub('%.git$', ''):gsub('/+$', ''):match('^https://github%.com/([%w%._%-]+/[%w%._%-]+)$')
        local commit = text_of(src.commit, ''):lower()
        local tag = text_of(src.tag)
        if tag == '' then tag = nil end
        if tag and #tag > 40 then tag = tag:sub(1, 40) end
        commit = (#commit == 40 and commit:match('^%x+$')) and commit:sub(1, 7) or nil
        if repo or tag or commit then a.github = { repo = repo, tag = tag, commit = commit } end
    end
    -- a newer file waiting for review on the site (the catalog goes on describing the approved one until it passes);
    -- it may come with no version of its own
    a.update_in_review = raw.updateInReview == true
    a.pending_version = text_of(raw.pendingVersion)
    if a.pending_version == '' then a.pending_version = nil end
    if a.summary == '' then a.summary = summary_of(description, a.title) end
    if not on_site(a.page) then a.page = nil end
    -- why it can't be installed from here, if it can't (see the top of this file)
    -- (from `trusted`, not from the review's word alone: an approval of a file since replaced comes as trusted = false)
    if not a.trusted and a.review == 'denied' then a.locked = 'denied'
    elseif a.native and not (a.trusted and a.review == 'approved') then a.locked = 'plugin'
    elseif not a.virus_scanned then a.locked = 'scan' -- (the site's virus scanner hasn't passed the file it serves)
    elseif not a.plugin and not D.installs(framework, a.plain) then a.locked = 'framework'
    elseif a.name ~= nil and (D.RESERVED[a.dir] or {})[a.name] then a.locked = 'reserved' -- (one of VanaCore's own, or a library)
    elseif a.plain and a.name == nil then a.locked = 'package' -- (no folder name to install it under)
    elseif a.plugin and a.name == nil then a.locked = 'package' -- (a plugin's package with no name to find it by)
    elseif not a.hosted then a.locked = 'hosted'
    elseif not on_site(a.package.url) or not a.package.sha256:match('^%x+$') or #a.package.sha256 ~= 64 then
        a.locked = 'package'
    end
    a.unreviewed = not a.trusted and a.locked == nil -- (installable, once the window's warning is answered)
    if type(raw.screenshots) == 'table' then
        for _, s in ipairs(raw.screenshots) do
            if type(s) == 'string' then s = { url = s } end
            if type(s) == 'table' and text_of(s.url) then
                a.shots[#a.shots + 1] = { url = s.url, thumb = text_of(s.thumbUrl, s.url), w = tonumber(s.width) or 16, h = tonumber(s.height) or 10,
                    stamp = a.updated }
            end
        end
    end
    a.search = (a.title .. ' ' .. a.author .. ' ' .. a.summary .. ' ' .. (a.name or '') .. ' ' .. a.framework_name .. ' ' .. (a.server or '')):lower()
    return a
end

-- the one list the window shows: the site's addons, then the DAT mods
local function join()
    local list, by_slug, by_name = {}, {}, {}
    for _, from in ipairs({ D.site, D.mods }) do
        for _, a in ipairs(from) do
            list[#list + 1] = a
            by_slug[a.slug] = a
            if a.name and by_name[a.name] == nil then by_name[a.name] = a end
        end
    end
    D.addons, D.by_slug, D.by_name = list, by_slug, by_name
    D.local_rev = D.local_rev + 1
    D.looked_at = -1e9
end
function D.set_mods(list)
    D.mods = list
    join()
end

local function take(doc, source)
    if type(doc) ~= 'table' or type(doc.addons) ~= 'table' then return false, 'not a catalog' end
    if tonumber(doc.schema) ~= 1 then return false, 'a newer catalog than this store reads: update VanaStore' end
    local list, seen = {}, {}
    for _, raw in ipairs(doc.addons) do
        local a, why = entry(raw)
        -- (listed as the site lists them: two entries may hold the same package name, and both are shown)
        if a and not seen[a.slug] then
            list[#list + 1] = a
            seen[a.slug] = true
        elseif why then
            vana.log('catalog: left out ' .. tostring(why))
        end
    end
    D.site = list
    join()
    D.generated = text_of(doc.generatedAt)
    D.state, D.source, D.why, D.loaded_at = 'ready', source, nil, clock()
    return true
end

-- The addons that can't work on retail: "no_retail" in an addon's flags in CatsAndBoats/cexi-addons' addons.json. Asked for
-- with the catalog, on retail only (PlayOnline as installed), and kept for a start with no network. By folder and name
-- ("vanacore/auctionhouse-vanacore"), a plugin's by "plugin/<name>".
D.NO_RETAIL = "This addon won't work on retail. Retail development is still a work in progress."
D.no_retail = {}
D.list_url = nil -- (a function: addons.json's address, updater.lua's)
local NO_RETAIL_KEPT = 'no_retail.json'

function D.on_retail()
    local ok, s = pcall(function () return vana.game.server() end)
    return ok and type(s) == 'table' and s.retail == true
end

-- addons.json's flagged addons, as a list of their keys
function D.read_no_retail(doc)
    if type(doc) ~= 'table' or type(doc.addons) ~= 'table' then return nil end
    local keys = {}
    for _, e in pairs(doc.addons) do
        local flags = type(e) == 'table' and type(e.flags) == 'table' and e.flags or {}
        if flags.no_retail == true and type(e.install) == 'string' and type(e.targets) == 'table' then
            for _, target in ipairs(e.targets) do
                keys[#keys + 1] = (flags.is_plugin == true and 'plugin' or tostring(target)) .. '/' .. e.install:lower()
            end
        end
    end
    return keys
end

local function set_no_retail(keys)
    D.no_retail = {}
    for _, key in ipairs(keys) do D.no_retail[key] = true end
    D.looked_at = -1e9
end

local function fetch_no_retail()
    if D.list_url == nil or not D.on_retail() then return end
    if next(D.no_retail) == nil then
        local ok, text = pcall(vana.settings.read, NO_RETAIL_KEPT)
        local kept = ok and type(text) == 'string' and vana.json.decode(text) or nil
        if type(kept) == 'table' then set_no_retail(kept) end
    end
    local ok, request = pcall(vana.http.json, D.list_url(), { timeout = 15, max_time = 40, max_size = 4 * 1024 * 1024, max_redirects = 2 })
    if not ok or type(request) ~= 'table' then return end
    request:next(function (doc)
        local keys = D.read_no_retail(doc)
        if keys == nil then return end
        set_no_retail(keys)
        local text = vana.json.encode(keys)
        if text then pcall(vana.settings.write, NO_RETAIL_KEPT, text) end
    end, function (err)
        vana.log("no list of what doesn't work on retail: " .. tostring(type(err) == 'table' and (err.status or err.message) or err))
    end)
end

-- The catalog as it was last fetched, kept for a start with no network (the site's own only: a test origin's isn't)
local KEPT = 'catalog.json'

-- no catalog from the site: the one in hand stays; else the kept copy; else the window says it couldn't be had
local function fall_back(why)
    D.fetch_why = tostring(why)
    vana.log('no catalog from ' .. D.origin .. ': ' .. D.fetch_why)
    if D.state == 'ready' then return end
    if D.origin == HOME then
        local ok, text = pcall(vana.settings.read, KEPT)
        local doc = ok and type(text) == 'string' and vana.json.decode(text) or nil
        if doc and take(doc, 'kept') then return end
    end
    D.state, D.why = 'failed', D.fetch_why
end

-- Asks the site for the catalog; nothing waits on it. D.fetching while it is out; D.on_catalog() when one is taken.
function D.fetch()
    if D.fetching then return end
    D.fetching, D.fetch_at, D.fetch_why = true, clock(), nil
    local function done()
        D.fetching = false
        if D.on_catalog then pcall(D.on_catalog) end
    end
    if D.site_servers == nil then D.fetch_servers() end
    D.fetch_daily()
    fetch_no_retail()
    if D.fetch_mods then D.fetch_mods() end
    local ok, request = pcall(vana.http.json, D.origin .. '/api/addons', {
        timeout = 15, max_time = 40, max_size = 4 * 1024 * 1024, max_redirects = 2,
    })
    if not ok or type(request) ~= 'table' then
        fall_back(request)
        return done()
    end
    request:next(function (doc)
        local good, why = take(doc, 'site')
        if good then
            if D.origin == HOME then
                local text = vana.json.encode(doc, true)
                if text then pcall(vana.settings.write, KEPT, text) end
            end
        else
            fall_back(why)
        end
        done()
    end, function (err)
        local why = type(err) == 'table' and (err.status and ('the site answered ' .. tostring(err.status)) or err.message) or err
        fall_back(why)
        done()
    end)
end

-------------------------------------------------------------------------------
-- This PC: what is installed, at which version, and what is loaded
-------------------------------------------------------------------------------

-- Names no package may install or take over, by folder (the engine's own lists): VanaCore's own addons and
-- CatsEyeXI's required one, Ashita's and Windower's libraries. The store itself is among VanaCore's.
D.RESERVED = {
    vanacore = { vana = true, keybinds = true, freecam = true, mcp = true, hello = true, libs = true, apiexplorer = true, plates = true,
        sendkey = true, minparty = true, loadscreen = true, customcolors = true, vanastore = true },
    ashita = { libs = true, customcolors = true },
    windower = { libs = true, res = true },
}

-- the store's record of an install is kept by the addon's name, with its folder before it for Ashita's and Windower's
function D.record_key(a)
    if a.plugin then return 'plugin/' .. tostring(a.name) end
    return (a.dir == nil or a.dir == 'vanacore') and a.name or (a.dir .. '/' .. tostring(a.name))
end

-- the version of the addon `name` in addons\<dir>, read from its main file's header; nil when it isn't there
local function installed_version(name, dir)
    if name == nil or dir == nil then return nil end -- (the catalog didn't say which folder it is)
    local path = vana.paths.addons .. '\\' .. dir .. '\\' .. name .. '\\' .. name .. '.lua'
    if not vana.fs.exists(path) then return nil end
    -- (the addon's header: its version line comes after an opening comment that can run long; Windower's is _addon)
    local text = read_file(path, 24 * 1024) or ''
    return text:match('_?addon%.version%s*=%s*[\'"]([^\'"]+)[\'"]') or '?'
end

D.version_of = installed_version

-- A plugin's package installs plugins\<host>\<Name>.dll and its folder plugins\<host>\<Name>\, the host (ashita or
-- windower) being the DLL's, which VanaCore reads from it; one whose plugin.json says it's VanaCore's goes in
-- plugins\vanacore, and loads as Ashita's. What's there: the version, from the .vcaddon.json VanaCore writes into the
-- folder ('?' for a plugin no package put there), its host, whether a package put it there, and the plugins folder.
-- Nil when none has it.
D.PLUGIN_PLACES = { 'vanacore', 'ashita', 'windower' }
function D.plugin_here(name)
    if name == nil then return nil end
    for _, place in ipairs(D.PLUGIN_PLACES) do
        local dir = vana.paths.install .. '\\plugins\\' .. place .. '\\' .. name
        if vana.fs.exists(dir .. '.dll') or vana.fs.exists(dir) then
            local marker = read_file(dir .. '\\.vcaddon.json', 16 * 1024)
            local ok, doc = pcall(function () return marker and vana.json.decode(marker) or nil end)
            local version = ok and type(doc) == 'table' and text_of(doc.version) or nil
            return (version ~= nil and version ~= '') and version or '?', place == 'windower' and 'windower' or 'ashita', marker ~= nil, place
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- VanaCore's own addons: the ones it ships in addons\vanacore (github.com/CatsAndBoats/VanaCore). They come and
-- update with VanaCore and are never on the site; the store only switches them on and off. Listed here by folder, with
-- a name to show; what each says of itself (version, author, description) is read from its own file.
--   fixed: VanaCore keeps it loaded (no switch).  config: it loads by itself unless vanacore.ini's [addons] says not.
-- Not listed: libs (a library), mcp (the MCP server's own Lua state, run by VanaCore), and the store itself.
-------------------------------------------------------------------------------

D.BUNDLED = {
    { name = 'vana', title = "VanaCore's window", config = true },
    { name = 'keybinds', title = 'Key binds', fixed = true },
    { name = 'freecam', title = 'Free camera' },
    { name = 'loadscreen', title = 'Loading screen' },
    { name = 'sendkey', title = 'Send key' },
    { name = 'apiexplorer', title = 'API explorer' },
    { name = 'example-hello', title = 'Example: hello' },
    { name = 'example-minparty', title = 'Example: a smaller party list' },
    { name = 'example-plates', title = 'Example: nameplates' },
}

-- a header line's text: addon.<field> = '...' or "...", with its escaped quotes
local function header_field(text, field)
    local quote, at = text:match('addon%.' .. field .. '%s*=%s*([\'"])()')
    if quote == nil then return nil end
    local out, i = {}, at
    while i <= #text do
        local c = text:sub(i, i)
        if c == '\\' then
            out[#out + 1] = text:sub(i + 1, i + 1)
            i = i + 2
        elseif c == quote or c == '\n' then
            break
        else
            out[#out + 1] = c
            i = i + 1
        end
    end
    return table.concat(out)
end

-- the bundled addons that are on this PC, each { name, title, version, author, desc, loaded, fixed, config }
function D.look_bundled(loaded)
    local out = {}
    for _, b in ipairs(D.BUNDLED) do
        local path = vana.paths.addons .. '\\vanacore\\' .. b.name .. '\\' .. b.name .. '.lua'
        if vana.fs.exists(path) then
            local text = read_file(path, 24 * 1024) or ''
            local desc = header_field(text, 'desc') or ''
            out[#out + 1] = {
                name = b.name, title = b.title or b.name, fixed = b.fixed, config = b.config,
                version = header_field(text, 'version') or '', author = header_field(text, 'author') or '', desc = desc,
                loaded = loaded['vanacore/' .. b.name] == true,
                search = (b.name .. ' ' .. (b.title or '') .. ' ' .. desc):lower(),
            }
        end
    end
    D.bundled = out
    return out
end

-------------------------------------------------------------------------------
-- The server the game is on (vana.game.server, VanaCore 0.9.5 on). An addon made for one server names it in the
-- catalog's targetServer, in its uploader's own spelling ('CatsEyeXI', 'CatsEyeXi', 'Catseye'), so names are matched
-- by their letters and digits alone, an XI at the end left off. The lobby names the server only once the player is past
-- the title screen; until then the name it gave last time at the same address stands in (D.known: the store's ledger),
-- shown as not yet confirmed.
-------------------------------------------------------------------------------

function D.server_key(name)
    local key = tostring(name or ''):lower():gsub('[^%w]', '')
    local short = key:gsub('xi$', '')
    if short ~= '' then key = short end
    return key ~= '' and key or nil
end

-- The servers the site lists (its /api/servers), for the Servers filter: { name, key }..., in the site's order. Asked
-- for with the catalog; until it comes (or if it can't be had), the servers the catalog's addons name stand in.
D.site_servers = nil
function D.fetch_servers()
    local ok, request = pcall(vana.http.json, D.origin .. '/api/servers', {
        timeout = 15, max_time = 30, max_size = 512 * 1024, max_redirects = 2,
    })
    if not ok or type(request) ~= 'table' then return end
    request:next(function (doc)
        if type(doc) ~= 'table' then return end
        local list, seen = {}, {}
        for _, s in ipairs(doc) do
            local name = type(s) == 'table' and text_of(s.name) or ''
            local key = D.server_key(name)
            if key and not seen[key] then
                seen[key] = true
                list[#list + 1] = { name = name, key = key }
            end
        end
        if #list > 0 then D.site_servers = list end
    end, function (err)
        vana.log('no server list from ' .. D.origin .. ': ' .. tostring(type(err) == 'table' and (err.status or err.message) or err))
    end)
end

-- the Servers filter's choices: the site's servers; until that list comes (or if it can't be had), the servers the
-- catalog's addons name. (An addon naming a server the site doesn't list is under All servers. Made again when the
-- list or the catalog is new.)
local SERVERS = { site = false, addons = false, list = {}, names = {} }
function D.servers()
    if SERVERS.site ~= D.site_servers or SERVERS.addons ~= D.addons then
        local list, names = {}, {}
        for _, s in ipairs(D.site_servers or {}) do
            list[#list + 1] = s
            names[s.key] = s.name
        end
        for _, a in ipairs(D.site_servers == nil and D.addons or {}) do
            if a.server_key and not names[a.server_key] then
                names[a.server_key] = a.server
                list[#list + 1] = { name = a.server, key = a.server_key }
            end
        end
        SERVERS.site, SERVERS.addons, SERVERS.list, SERVERS.names = D.site_servers, D.addons, list, names
    end
    return SERVERS.list
end
function D.server_name(key)
    D.servers()
    if SERVERS.names[key] then return SERVERS.names[key] end
    for _, a in ipairs(D.addons or {}) do if a.server_key == key then return a.server end end
    return tostring(key)
end

D.known = {}    -- address -> the name its lobby gave (vanastore.lua keeps it in the ledger, and saves on D.on_known)
D.here = nil    -- { name, key, host, live }: where the game is, or nil where VanaCore can't say

function D.where()
    local game = vana.game
    if type(game) ~= 'table' or type(game.server) ~= 'function' then return nil end
    local ok, s = pcall(game.server)
    if not ok or type(s) ~= 'table' then return nil end
    local host = type(s.host) == 'string' and s.host ~= '' and s.host:lower() or nil
    local name = type(s.name) == 'string' and (s.name:gsub('^%s+', ''):gsub('%s+$', '')) or ''
    if D.server_key(name) ~= nil then
        if host and D.known[host] ~= name then
            D.known[host] = name
            if D.on_known then pcall(D.on_known) end
        end
        return { name = name, key = D.server_key(name), host = host, live = true }
    end
    local last = host and D.known[host] or nil
    if type(last) == 'string' and D.server_key(last) then return { name = last, key = D.server_key(last), host = host, live = false } end
    return nil
end

-- looked at again every few seconds while the window is open, and at once after the store changes something
function D.look(force)
    local now = clock()
    if not force and now - D.looked_at < 3 then return end
    D.looked_at = now
    local loaded = {}
    local ok, list = pcall(vana.addons.loaded)
    if ok and type(list) == 'table' then
        for _, a in ipairs(list) do
            loaded[(a.source or 'vanacore') .. '/' .. tostring(a.name):lower()] = true
        end
    end
    -- the plugins loaded, by host and name (a VanaCore without vana.plugins: none known)
    local plugins = {}
    local okp, plist = pcall(function () return vana.plugins.loaded() end)
    if okp and type(plist) == 'table' then
        for _, p in ipairs(plist) do plugins[tostring(p.source or ''):lower() .. '/' .. tostring(p.name):lower()] = true end
    end
    local updates, installed = 0, 0
    local here = D.where()
    D.here = here
    local retail = D.on_retail()
    local fits = { here = 0, any = 0, other = 0, server = 0 }
    for _, a in ipairs(D.mods) do
        a.fit = 'any'
        fits.any = fits.any + 1
        D.look_mod(a)
        if a.have then installed = installed + 1 end
        if a.update then updates = updates + 1 end
    end
    for _, a in ipairs(D.site) do
        -- (where it works: 'here', made for the server the game is on; 'any' server; made for an 'other' one; or for
        -- one 'server' while VanaCore can't say which the game is on)
        if a.server_key == nil then a.fit = 'any'
        elseif here == nil then a.fit = 'server'
        else a.fit = a.server_key == here.key and 'here' or 'other' end
        fits[a.fit] = fits[a.fit] + 1
        a.no_retail = retail and a.name ~= nil and D.no_retail[(a.plugin and 'plugin' or tostring(a.dir)) .. '/' .. a.name] == true
        -- (what is installed is looked for only where the store installs: the framework's own folder, or for a
        -- plugin, its host's plugins folder)
        local dir = a.dir
        local have
        a.elsewhere = {}
        if a.plugin then
            local host, marked, place
            have, host, marked, place = D.plugin_here(a.plugin_name)
            a.host = host or a.host
            if place == 'vanacore' or a.framework == 'vanacore-plugin' then a.framework_name = 'VanaCore plugin'
            elseif a.host then a.framework_name = a.host == 'windower' and 'Windower plugin' or 'Ashita plugin' end
            a.have = have
            a.loaded = have ~= nil and plugins[tostring(host) .. '/' .. a.name] == true
            a.packaged = have ~= nil and marked == true
        else
            have = D.installs(a.framework, a.plain) and installed_version(a.name, dir) or nil
            a.have = have
            a.loaded = a.name ~= nil and dir ~= nil and loaded[dir .. '/' .. a.name] ~= nil
            -- the other frameworks' folders that hold an addon of this name: a copy the install wouldn't touch (the
            -- launcher keeps some addons under another framework than the site lists them for). Not one this store put
            -- there from the same listing, by the site's word, before addon.json came first: VanaCore moves that one out
            if a.name ~= nil and dir ~= nil and have == nil and not a.locked then
                for _, other in ipairs(D.DIRS) do
                    local old = D.records and D.records[other .. '/' .. a.name] or nil
                    local moves = dir == 'vanacore' and vana.addons.package_moves == true and old ~= nil and old.slug == a.slug
                        and vana.fs.exists(vana.paths.addons .. '\\' .. other .. '\\' .. a.name .. '\\.vcaddon.json')
                    if other ~= dir and not moves and installed_version(a.name, other) ~= nil then a.elsewhere[#a.elsewhere + 1] = other end
                end
            end
            -- VanaCore lets a package replace only what a package installed (the folder's .vcaddon.json): an addon the
            -- launcher keeps, or one copied in by hand, is another's to update, and the store offers its switch alone
            a.packaged = have ~= nil and vana.fs.exists(vana.paths.addons .. '\\' .. dir .. '\\' .. a.name .. '\\.vcaddon.json')
        end
        a.foreign = have ~= nil and not a.packaged
        -- an update: a newer version, or this listing's file changed on the site since the store installed it from
        -- there (the site keeps a listing's address and swaps its file when a new one is approved; the version's words
        -- are the uploader's, so the checksum is what tells). The store's record counts only while it is of what is
        -- installed now, and only for the listing it came from.
        local rec = D.records and a.name and D.records[D.record_key(a)] or nil
        local newer = have ~= nil and have ~= '?' and a.version ~= '' and D.compare_versions(have, a.version) < 0
        local changed = rec ~= nil and rec.version == have and rec.slug == a.slug and type(rec.sha256) == 'string'
            and rec.sha256 ~= a.package.sha256
        a.update = a.packaged and not a.locked and (newer or changed)
        -- (a newer version the store can't put in: the card says so, in place of an Update it would be refused)
        a.behind = a.foreign and not a.locked and newer
        -- the takeover: the store may put the site's reviewed package in place of a copy the launcher or a hand
        -- installed, where this VanaCore can do that (install.lua asks it). Never VanaCore's own addons, never an
        -- entry the store wouldn't install anyway.
        a.takeover = a.foreign and not a.locked and not (D.RESERVED[dir] or {})[a.name] and D.engine_adopts ~= nil and D.engine_adopts() == true
        -- (a plugin: VanaCore 0.9.55 on replaces the one of its name whatever put it there, keeping it in
        -- backups\plugins, so one copied in by hand can be handed to the store the same way)
        if a.plugin and a.foreign and not a.locked and D.core_at_least('0.9.55') then a.takeover = true end
        if have then installed = installed + 1 end
        if a.update then updates = updates + 1 end
    end
    D.look_bundled(loaded)
    D.counts = { all = #D.addons, installed = installed, updates = updates, bundled = #D.bundled,
                 here = fits.here, any = fits.any, other = fits.other, server = fits.server }
    D.local_rev = D.local_rev + 1
end

-- The orders a list can be in. 'recommended' is the store's own (below); the others are the player's pick, each with
-- the recommended order breaking its ties.
D.SORTS = { 'recommended', 'downloads', 'newest', 'updated', 'name' }
local SORT_BY = {
    downloads = function (a, b) return (a.downloads or -1) > (b.downloads or -1), (a.downloads or -1) == (b.downloads or -1) end,
    newest = function (a, b) return a.created_at > b.created_at, a.created_at == b.created_at end,
    updated = function (a, b) return a.updated_at > b.updated_at, a.updated_at == b.updated_at end,
    name = function (a, b)
        local x, y = a.title:lower(), b.title:lower()
        return x < y, x == y
    end,
}
function D.sort_known(by) return by == 'recommended' or SORT_BY[by] ~= nil end

-- the addons a view shows: view 'all' | 'installed' | 'updates'; `server` nil for every addon, or a server's key (D.servers)
-- for those made for it and those for any server; the search words. (`family`: the framework, nil for all.)
-- Recommended: reviewed addons first, and within each, those made for the server picked (or, with none picked, the one
-- the game is on), then those for any server, then other servers'; each kind in the site's order. `by`: one of
-- D.SORTS, recommended when nil. `kind`: 'addon', 'plugin' or 'dat', nil for all.
local RANK = { here = 1, any = 2, server = 2, other = 3 }
function D.filter(view, server, query, family, by, kind)
    local buckets = { {}, {}, {}, {}, {}, {} }
    local words = {}
    for word in tostring(query or ''):lower():gmatch('%S+') do words[#words + 1] = word end
    for _, a in ipairs(D.addons) do
        local keep = (view == 'all') or (view == 'installed' and a.have ~= nil) or (view == 'updates' and a.update)
        if keep and server then keep = a.server_key == nil or a.server_key == server end
        if keep and family then keep = a.family == family end
        if keep and kind then keep = a.kind == kind end
        if keep then
            for _, word in ipairs(words) do
                if not a.search:find(word, 1, true) then keep = false break end
            end
        end
        if keep then
            local rank = RANK[a.fit] or 2
            if server then rank = a.server_key == server and 1 or 2 end
            local b = buckets[(a.trusted and 0 or 3) + rank]
            b[#b + 1] = a
        end
    end
    local out = {}
    for _, b in ipairs(buckets) do
        for _, a in ipairs(b) do out[#out + 1] = a end
    end
    local before = SORT_BY[by]
    if before then
        local at = {}
        for i, a in ipairs(out) do at[a] = i end
        table.sort(out, function (a, b)
            local first, tie = before(a, b)
            if tie then return at[a] < at[b] end
            return first
        end)
    end
    return out
end

-- The day's featured addon: picked each day by the repository's VanaStore Featured workflow from the trusted addons (the
-- newest, the latest updated, the most and the least downloaded) and put beside the launcher's files. Asked for with
-- the catalog. Returns the addon and why it was picked ('new', 'updated', 'popular', 'hidden'); with no pick, or one
-- that isn't in the catalog or isn't trusted, the site's own featured addon (no reason).
local DAILY = 'https://launcher.catseyexi.com/vanastore/featured.json'
D.daily = nil
function D.fetch_daily()
    local day = os.date('!%Y-%m-%d')
    if D.daily_asked == day then return end
    D.daily_asked = day
    local ok, request = pcall(vana.http.json, DAILY .. '?d=' .. day, {
        timeout = 15, max_time = 30, max_size = 16 * 1024, max_redirects = 2,
    })
    if not ok or type(request) ~= 'table' then return end
    request:next(function (doc)
        if type(doc) == 'table' and type(doc.slug) == 'string' then
            D.daily = { slug = doc.slug, category = text_of(doc.category), date = text_of(doc.date) }
        end
    end, function (err)
        vana.log('no featured addon: ' .. tostring(type(err) == 'table' and (err.status or err.message) or err))
    end)
end
function D.featured()
    local pick = D.daily and D.by_slug and D.by_slug[D.daily.slug]
    -- (only a trusted addon with a picture: the panel is made around it)
    if pick and pick.trusted and #pick.shots > 0 then return pick, D.daily.category end
    for _, a in ipairs(D.addons) do if a.featured and #a.shots > 0 then return a end end
    return nil
end

-------------------------------------------------------------------------------
-- Pictures: fetched from the site into <VanaCore>\cache\vanastore once, textures made as they're first drawn (one a
-- frame), let go when the window has been shut a while
-------------------------------------------------------------------------------

local PIC = { by = {}, frame = -1, count = 0, fetching = 0 }
D.PIC = PIC

function D.cache_dir() return vana.paths.install .. '\\cache\\vanastore' end

-- a file name for a url (and the day its addon last changed, so a changed picture is fetched again)
local function cache_name(url, stamp)
    local h1, h2 = 5381, 52711
    local key = url .. '|' .. tostring(stamp or '')
    for i = 1, #key do
        local c = key:byte(i)
        h1 = (h1 * 33 + c) % 4294967296
        h2 = (h2 * 31 + c) % 4294967296
    end
    local ext = url:gsub('[?#].*$', ''):match('%.([%a]+)$')
    ext = ext and ext:lower() or 'jpg'
    if ext ~= 'png' and ext ~= 'jpg' and ext ~= 'jpeg' then ext = 'jpg' end
    return string.format('%08x%08x.%s', h1, h2, ext)
end

-- a JPG's or a PNG's width and height, read from its first bytes; nil if they aren't found
local function image_size(path)
    local data = read_file(path, 256 * 1024)
    if data == nil or #data < 24 then return nil end
    local function be16(at) local a, b = data:byte(at, at + 1) return a and b and a * 256 + b or nil end
    if data:sub(1, 8) == '\137PNG\r\n\26\n' then
        local w, h = be16(19), be16(23)
        return w, h
    end
    if data:byte(1) == 0xFF and data:byte(2) == 0xD8 then
        local at = 3
        while at + 9 <= #data do
            if data:byte(at) ~= 0xFF then return nil end
            local marker = data:byte(at + 1)
            if marker >= 0xC0 and marker <= 0xCF and marker ~= 0xC4 and marker ~= 0xC8 and marker ~= 0xCC then
                return be16(at + 7), be16(at + 5)
            end
            local len = be16(at + 2)
            if len == nil or len < 2 then return nil end
            at = at + 2 + len
        end
    end
    return nil
end

-- where a picture's file is, or will be; nil for one the store won't fetch
local function file_of(url, stamp)
    if not url:match('^https?://') then
        -- the preview catalog's, beside it in the addon's folder
        if url:find('..', 1, true) or url:match('^[/\\]') or url:find(':', 1, true) then return nil end
        return vana.paths.addon .. '\\' .. url:gsub('/', '\\'), true
    end
    if not on_site(url) and not (D.mod_pictures and D.mod_pictures[url]) then return nil end
    return D.cache_dir() .. '\\' .. cache_name(url, stamp), false
end

D.picture_file = file_of

-- a picture's texture, when it was made, and its width and height; nil while it isn't there (yet, or ever)
function D.picture(url, stamp)
    if url == nil then return nil end
    local p = PIC.by[url]
    if p == nil then
        p = { state = 'new' }
        PIC.by[url] = p
    end
    if p.state == 'new' then
        local path, here = file_of(url, stamp)
        p.path = path
        if path == nil then
            p.state = 'none'
        elseif here or vana.fs.exists(path) then
            p.state = 'file'
        elseif PIC.fetching < 4 then
            p.state = 'fetching'
            PIC.fetching = PIC.fetching + 1
            vana.fs.create_dir(D.cache_dir())
            local ok, request = pcall(vana.http.download, url, path, { timeout = 20, max_time = 90, max_redirects = 2 })
            if ok and type(request) == 'table' then
                request:next(function () p.state = 'file' PIC.fetching = PIC.fetching - 1 end,
                    function () p.state = 'none' PIC.fetching = PIC.fetching - 1 end)
            else
                p.state = 'none'
                PIC.fetching = PIC.fetching - 1
            end
        end
    end
    if p.state == 'file' then
        local frame = vana.imgui.GetFrameCount()
        if PIC.frame == frame then return nil end -- one a frame: a screenful of them never stalls the game
        PIC.frame = frame
        local tex = U.load_image('pic:' .. url, p.path)
        p.state = tex and 'ready' or 'none'
        p.tex = tex
        p.at = clock()
        if tex then
            PIC.count = PIC.count + 1
            p.w, p.h = image_size(p.path)
        end
    end
    return p.tex, p.at, p.w, p.h
end

function D.release_pictures()
    for url, p in pairs(PIC.by) do
        if p.tex then U.release_texture('pic:' .. url) end
    end
    -- (one still being fetched keeps its entry: its answer comes to it)
    local keep = {}
    for url, p in pairs(PIC.by) do if p.state == 'fetching' then keep[url] = p end end
    PIC.by, PIC.count = keep, 0
end

return D
