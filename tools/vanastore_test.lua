-- VanaStore with no game: luajit tools/vanastore_test.lua (from the repository's root)
-- The whole addon loads against stand-ins for vana and ImGui; its pages are drawn, and a DAT mod is listed, installed,
-- updated and refused into a folder of its own under TEMP. (DRAW, LOOK: a caller's draw list and its look at each page.)
local failed, total = 0, 0
local function check(what, got, want)
    total = total + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

local DIR = 'addons/vanacore/vanastore'
package.path = DIR .. '/?.lua;' .. package.path
local SHA = require('sha256')
local function sha(data) local h = SHA.new() h:update(data) return h:hex() end
local function read(path) local f = io.open(path, 'rb') if not f then return nil end local t = f:read('*a') f:close() return t end
local function put(path, data) local f = io.open(path, 'wb') if not f then return false end f:write(data) f:close() return true end

local root = (os.getenv('TEMP') or '.'):gsub('/', '\\') .. '\\vanastore_test_' .. os.time()
local function mkdir(path) os.execute('mkdir "' .. path .. '" 2>nul') return true end
mkdir(root)

-- time, tasks and what the web answers
local now, tasks, web, asked, log, hashed = 1000, {}, {}, {}, {}, 0
coroutine.sleep = function (s) local till = now + s while now < till do coroutine.yield() end end
local function async(fn) tasks[#tasks + 1] = coroutine.create(fn) end
local function step(seconds)
    now = now + (seconds or 0.02)
    local list = tasks
    tasks = {}
    for _, co in ipairs(list) do
        local ok, err = coroutine.resume(co)
        if not ok then check('a task', err, nil) end
        if coroutine.status(co) ~= 'dead' then tasks[#tasks + 1] = co end
    end
end
local function settle() for _ = 1, 60 do step() end end
local function promise(work)
    local p = {}
    local done, ok, value = false, nil, nil
    local function finish() if not done then done = true ok, value = pcall(work) end end
    function p:await() coroutine.yield() finish() if ok then return value end error(value, 0) end
    function p:next(good, bad) async(function () coroutine.yield() finish() if ok then good(value) elseif bad then bad(value) end end) return p end
    return p
end
local function answer(url)
    url = url:gsub('%?.*$', '')
    asked[#asked + 1] = url
    if web[url] == nil then error({ status = 404 }, 0) end
    return web[url]
end

-- a start of JSON: what the store keeps on disk goes through it, and comes back the same
local json = {}
function json.encode(v)
    if type(v) == 'table' then
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = '[' .. (type(k) == 'number' and k or ('%q'):format(k)) .. ']=' .. json.encode(x) end
        return '{' .. table.concat(parts, ',') .. '}'
    end
    return type(v) == 'string' and ('%q'):format(v) or tostring(v)
end
function json.decode(t) local f = loadstring('return ' .. t) return f and f() end

local pressed, frame, cursor = nil, 0, { 0, 0 }
local item, seen = nil, {}
local drawlist = DRAW or setmetatable({}, { __index = function (_, name)
    return function (_, ...)
        if name == 'AddText' then seen[#seen + 1] = (select(5, ...)) end
    end
end })
local font = { GetFontBaked = function () return nil end }
local imgui = setmetatable({
    GetIO = function () return { DeltaTime = 0.1, DisplaySize = { x = 1920, y = 1080 } } end, GetFont = function () return font end, GetTime = function () return now end,
    AddFontFromFileTTF = function (path) return { path = path } end, CalcTextSize = function (s) return #s * 6, 13 end,
    GetWindowDrawList = function () return drawlist end, GetForegroundDrawList = function () return drawlist end, GetWindowPos = function () return 100, 50 end,
    GetMousePos = function () return 0, 0 end, IsMouseDown = function () return false end, GetScrollY = function () return 0 end,
    SetCursorScreenPos = function (p) cursor = p end, GetCursorScreenPos = function () return cursor[1], cursor[2] end,
    GetItemRectMin = function () return 0, 0 end, GetItemRectSize = function () return 100, 24 end,
    InvisibleButton = function (key) item = key seen['key:' .. key] = true return key == pressed end,
    IsItemHovered = function () return false end, IsItemActive = function () return false end, IsItemFocused = function () return false end,
    IsItemDeactivated = function () return false end, GetFrameCount = function () return frame end, IsWindowFocused = function () return true end,
    IsKeyPressed = function () return false end, IsMouseClicked = function () return false end, InputText = function () return false end,
    Begin = function () return true end, BeginChild = function () return true end, BeginTooltip = function () return true end,
}, { __index = function () return function () end end })
if IMGUI then for k, v in pairs(IMGUI) do imgui[k] = v end end

local events, kept, ini = {}, {}, {}
_G.addon = { name = 'vanastore' }
_G.print = print
_G.vana = {
    version = '0.9.113', imgui = imgui, json = json, async = async,
    log = function (t) log[#log + 1] = t end, chat = { write = function () end, run = function () end },
    paths = { addon = DIR:gsub('/', '\\'), addons = root .. '\\addons', install = root },
    time = { clock = function () return now end }, ui = { screen = function () return 1920, 1080 end },
    ashita = { object = function () end }, graphics = { dat_mods = function () return DATS or 'on' end },
    config = { get = function (section, key) return ini[section .. '.' .. key] end, set = function (section, key, v) ini[section .. '.' .. key] = v end },
    game = { server = function () return { name = 'CatsEyeXI', host = 'x' } end }, system = {}, plugins = { loaded = function () return {} end },
    addons = { loaded = function () return {} end, package_frameworks = { vanacore = true, ['ashita-addon'] = true, windower = true } },
    events = { on = function (name, fn) events[name] = fn end },
    settings = {
        register = function (o) return { data = o.defaults, save = function () end } end,
        read = function (name) return kept[name] end, write = function (name, text) kept[name] = text end,
    },
    fs = {
        exists = function (p) return read(p) ~= nil end, create_dir = mkdir, remove = os.remove, write = put, list = function () return {} end,
        can_sha256 = true, sha256 = function (path) hashed = hashed + 1 return promise(function () return sha(read(path)) end) end,
    },
    http = {
        json = function (url) return promise(function () return answer(url) end) end,
        download = function (url, path) return promise(function () put(path, answer(url)) return { url = url } end) end,
    },
}
package.loaded.pad = setmetatable({ shown = function () return false end, capturing = function () return false end,
    enabled = function () return false end, pressed = function () return false end }, { __index = function () return function () end end })

-- what the site lists, and the repository's list of DAT mods
local function listed(slug, more)
    local a = { slug = slug, packageName = slug, name = slug:upper(), version = '1.0', framework = 'vanacore', trusted = true, reviewStatus = 'approved',
        virusScanned = true, description = 'An addon.', sha256 = ('a'):rep(64), downloadUrl = 'https://ffxiprivateservers.com/x', sizeBytes = 9,
        updatedAt = '2026-12-01T00:00:00Z', createdAt = '2026-12-01T00:00:00Z' }
    for k, v in pairs(more or {}) do a[k] = v end
    return a
end
web['https://ffxiprivateservers.com/api/addons'] = { schema = 1, generatedAt = '2027-01-01T00:00:00Z', addons = {
    listed('alpha'), listed('beta', { framework = 'windower' }),
    listed('gamma', { framework = 'ashita-plugin', layout = { rootFolders = { 'gamma' } } }),
} }
local LIST = 'https://raw.githubusercontent.com/CatsAndBoats/cexi-addons/main/datmods.json'
local FILE = 'https://example.com/files/20.DAT'
local ONE, TWO = ('one\0'):rep(5000), ('two\0'):rep(5000) -- (the same size: only the hash tells them apart)
local function mod(data, more)
    local m = { id = 'train', name = 'The Train', author = 'CatsEyeXI', version = '1.0', updated = '2027-01-01T12:00:00Z',
        description = 'A train for your Mog House.', notes = '- First version', thumbnail = 'mods/train/thumb.jpg', previews = { 'https://example.com/a.jpg', 'mods/train/b.jpg', '../c.jpg' },
        files = { { path = 'ROM/1/20.DAT', url = FILE, size = #data, sha256 = sha(data) } } }
    for k, v in pairs(more or {}) do m[k] = v end
    return m
end
local function publish(...) web[LIST] = { schema = 1, mods = { ... } } end
publish(mod(ONE))
web[FILE] = ONE

dofile(DIR .. '/vanastore.lua')
local C = VANASTORE
events.load()
local D = C.D

-- a page drawn: the words on it, as one text
local function draw(key)
    for _ = 1, 12 do step(0.1) frame = frame + 1 events.present() end
    pressed, seen = key, {}
    frame = frame + 1
    events.present()
    pressed = nil
    local page = table.concat(seen, '\n')
    if LOOK then LOOK(key) end
    return page, seen
end
local function has(what, page, words) check(what .. ': ' .. words, page:find(words, 1, true) ~= nil, true) end
local function slugs(kind, view)
    local out = {}
    for _, a in ipairs(D.filter(view or 'all', nil, '', nil, 'name', kind)) do out[#out + 1] = a.slug end
    return table.concat(out, ' ')
end
local DAT = root .. '\\datmods\\train\\ROM\\1\\20.DAT'

-- as the store loads: the list is asked for, and no file
settle()
check('nothing is asked for at once', #asked, 0)
step(11) settle()
check('the list, a while after', asked[1], LIST)
check('and only that', #asked, 1)

C.open(true) settle()
check('everything', slugs(nil), 'alpha beta gamma dat:train')
check('addons', slugs('addon'), 'alpha beta')
check('plugins', slugs('plugin'), 'gamma')
check('DAT mods', slugs('dat'), 'dat:train')
local a = D.by_slug['dat:train']
check('not installed', a.have, nil)
check('a picture beside the list', a.shots[1].thumb, (LIST:gsub('datmods.json', 'mods/train/thumb.jpg')))
check('none from outside the repository', #a.shots, 2)
check('the preview first', a.shots[1].url, 'https://example.com/a.jpg')

-- the toolbar's choice
local page, keys = draw()
for _, words in ipairs({ 'All', 'Addons', 'Plugins', 'DAT Mods', 'All frameworks', 'The Train', 'ALPHA' }) do has('browse', page, words) end
draw('##vs_kind4')
check('DAT Mods is picked', C.st.kind, 'dat')
page = draw()
has('the DAT mods', page, 'ALL DAT MODS') has('the DAT mods', page, '1 DAT mod') has('the DAT mods', page, 'Install')
check('no addons among them', page:find('ALPHA', 1, true), nil)
check('no framework to pick', page:find('All frameworks', 1, true), nil)
check('nor a server', page:find('All servers', 1, true), nil)
C.cfg.mode = 'list' has('as rows', draw(), 'The Train') C.cfg.mode = 'grid'
C.cfg.w = 640 has('in a narrow window', draw(), 'DAT Mods') C.cfg.w = 900

-- its page, and the install from it
C.open_detail(a)
page = draw()
for _, words in ipairs({ 'The Train', 'DAT MOD', 'PATCH NOTES', 'First version', 'A train for your Mog House.', 'Install' }) do has('its page', page, words) end
check('no file before Install is pressed', read(DAT), nil)
draw('##vs_detail_act') settle()
check('installed', read(DAT), ONE)
check('and switched on', ini['datmods.train'], '1')
check('and says when it shows', C.U.A.toasts[#C.U.A.toasts].body, "It's on: you see it the next time you enter the area.")
local function mark() return json.decode(read(root .. '\\datmods\\train\\mod.json')) end
check('what /vana shows: its author', mark().author, 'CatsEyeXI')
check('no picture to be had yet', mark().picture, nil)
web[(LIST:gsub('datmods.json', 'mods/train/thumb.jpg'))] = 'a picture'
C.refresh() settle()
check('its picture, at the next look', read(root .. '\\datmods\\train\\' .. tostring(mark().picture)), 'a picture')
check('with its checksums kept', #mark().files, 1)
has('a button to turn it off', draw(), 'Disable')
draw('##vs_detail_act')
check('which does', ini['datmods.train'], '0')
has('and then one to turn it on', draw(), 'Enable')
check('as its version', a.have, '1.0')
check('up to date', a.update, false)
check('nothing going', C.jobs[a.slug], nil)
page = draw()
has('installed, on its page', page, 'Installed')
C.close_detail() draw()
check('under Installed', slugs('dat', 'installed'), 'dat:train')

-- a new file: an update, and nothing down until it's pressed
publish(mod(TWO, { version = '1.1' }))
web[FILE] = TWO
C.refresh() settle()
a = D.by_slug['dat:train']
check('an update', a.update, true)
check('counted', D.counts.updates, 1)
check('not downloaded by itself', read(DAT), ONE)
has('the update', draw(), 'Update')
C.install(a) settle()
check('updated', read(DAT), TWO)
check('left off, as it was', ini['datmods.train'], '0')
check('which says only that', C.U.A.toasts[#C.U.A.toasts].title, 'Updated')
check('to its version', a.have, '1.1')
check('no update left', a.update, false)

-- the card's button, in both kinds of list
for _, mode in ipairs({ 'grid', 'list' }) do
    C.cfg.mode = mode
    has('on its card, ' .. mode, draw(), 'Enable')
end
C.cfg.mode = 'grid'
events.command({ command = '/store mods' })
check('/store mods', C.st.kind, 'dat')

-- its colours, for /vana's card
check('the look kept for /vana', json.decode(kept['look.json']).accent, '#7C8CFF')
C.L.apply('ninja')
check('and a theme picked', json.decode(kept['look.json']).accent, '#5B8CFF')
C.L.apply('aurora')

-- every 15 minutes, by itself: the lists again
local looked = #asked
step(8 * 60) settle()
check('not before', #asked, looked)
step(8 * 60) settle()
check('the lists are asked for again', #asked > looked, true)

-- a file that isn't the list's: left as it was
publish(mod(ONE, { version = '1.2' }))
C.refresh() settle()
a = D.by_slug['dat:train']
C.install(a) settle()
check('a wrong file is refused', C.jobs[a.slug] and C.jobs[a.slug].state, 'refused')
check('and not kept', read(DAT), TWO)
check('nor left behind', read(root .. '\\cache\\vanastore\\train-1.dat'), nil)
has('and it says so', draw(), "doesn't match")
C.jobs[a.slug] = nil

-- a file that's gone: the same, and the list is asked for again
web[FILE] = nil
C.install(D.by_slug['dat:train']) settle()
check('a missing file is refused', C.jobs['dat:train'] and C.jobs['dat:train'].state, 'refused')
check('with what was there kept', read(DAT), TWO)
check('and the list asked for', asked[#asked], LIST)
C.jobs['dat:train'] = nil
web[FILE] = ONE

-- the file changed on this PC: found by its own hash, as the store loads
publish(mod(TWO, { version = '1.1' }))
put(DAT, ONE)
D.by_slug['dat:train'].sha = {}
C.refresh() settle()
a = D.by_slug['dat:train']
check('another file there is an update', a.update, true)
local before = hashed
C.refresh() settle()
check('hashed once', hashed, before)

-- no list: no update, no error
web[FILE] = TWO
C.install(a) settle()
web[LIST] = nil
C.refresh() settle()
check('with no list the last one stands', slugs('dat'), 'dat:train')
check('and no update', D.by_slug['dat:train'].update, false)
D.set_mods({})
C.refresh() settle()
check('or the kept one', slugs('dat'), 'dat:train')

-- what a list may not do
publish(mod(ONE, { files = { { path = '../../x.DAT', url = FILE, size = 1, sha256 = ('a'):rep(64) } } }),
    mod(ONE, { id = 'b', files = { { path = 'ROM/1/x.dll', url = FILE, size = 1, sha256 = ('a'):rep(64) } } }),
    mod(ONE, { id = 'c', files = { { path = 'ROM/1/1.DAT', url = 'http://example.com/x', size = 1, sha256 = ('a'):rep(64) } } }),
    mod(ONE, { id = '../d' }), mod(ONE, { id = 'e', needs = '9.0' }))
C.refresh() settle()
check('only the good one', slugs('dat'), 'dat:e')
check('which needs a newer VanaCore', D.by_slug['dat:e'].locked, 'core')
has('and says so', draw(), 'NEEDS A NEWER VANACORE')
publish()
C.refresh() settle()
has('none', draw(), 'No DAT mods here yet.')

-- the checksum where VanaCore has none to give: Windows', and the same as sha256.lua's
vana.fs.can_sha256 = nil
for i, data in ipairs({ '', 'abc', ('moogle'):rep(50000) }) do
    local path, got = root .. '\\hash' .. i, nil
    put(path, data)
    async(function () got = C.I.sha256(path, {}, #data) end)
    settle()
    check('Windows\' checksum ' .. i, got, sha(data))
end
check('quick', C.I.quick(), true)

for _, line in ipairs(log) do
    if line:find('.lua:', 1, true) then check('no errors in the log', line, nil) end
end
os.execute('rmdir /s /q "' .. root .. '"')
print(('%d checks, %d failed'):format(total, failed))
if not LOOK then os.exit(failed == 0 and 0 or 1) end
