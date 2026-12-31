-- VanaMaps' rides on their own, no game: luajit tools/vanamaps_rides_test.lua <folder of ride files> (from the repository's
-- root). Lays the game's list of effects out in made-up memory, runs each ride's round through it, and checks its map comes
-- and goes, the mark keeps to the way without a jump, and the train faces along it.
local rides = assert(arg[1], 'which folder?')
local dir = 'addons/vanacore/vanamaps/'
package.path = dir .. '?.lua;' .. package.path
local ffi = require('ffi')
local M, clock_now, NAMES = ffi.new('uint8_t[65536]'), 0, {}
for n in io.popen('ls "' .. rides .. '"'):lines() do if n:find('%.lua$') then NAMES[#NAMES + 1] = n end end
local function w32(a, v) ffi.cast('uint32_t*', M + a)[0] = v end
local function wf(a, v) ffi.cast('float*', M + a)[0] = v end
local function u32(a) assert(a > 0 and a < 65532, 'a read outside') return ffi.cast('uint32_t*', M + a)[0] end
local open = io.open
io.open = function (p, m) return open((p:gsub('^ADDON\\rides\\', function () return rides .. '/' end)), m) end
vana = { paths = { addon = 'ADDON' }, config = {}, log = function (s) print('LOG ' .. s) end, time = { clock = function () return clock_now end },
    fs = { is_dir = function () return true end, list = function () return NAMES end, exists = function () return true end },
    memory = {
        find = function (_, _, sig) return sig:find('^8B 44 24 04 C7') and 0x100 or 0 end,
        read_uint32 = u32, read_float = function (a) return ffi.cast('float*', M + a)[0] end,
        read_bytes = function (a, n) assert(a > 0 and a + n < 65536) return ffi.string(M + a, n) end } }
local DATA = require('mapdata')
local failed, ran = 0, 0
local function check(what, ok, got) ran = ran + 1 if not ok then failed = failed + 1 if failed < 20 then print('FAIL ' .. what .. ': ' .. tostring(got)) end end end
local function wrap(a) return math.atan2(math.sin(a), math.cos(a)) end

-- the list: { { name, of = index of what it's a copy of, left, whole } } oldest first
local function lay(list)
    ffi.fill(M, 65536)
    w32(0x110, 0x200)
    local before = 0
    for i, g in ipairs(list) do
        local slot, res = 0x400 + i * 4, 0x1000 + i * 0x200
        w32(slot, res) w32(res + 0x10, before) ffi.copy(M + res + 0x20, g[1], 4)
        w32(res + 0x28, g.of and 0x400 + g.of * 4 or 0)
        if g.whole then w32(res + 0xB0, res + 0x8000) wf(res + 0x8000 + 0x110, g.left) wf(res + 0x8000 + 0x114, g.whole) end
        before = slot
    end
    w32(0x200 + 5 * 4, before)
end

for _, name in ipairs(NAMES) do
    local r = assert(loadfile(rides .. '/' .. name))()
    local zone, was = r.zones[1], { floors = { { floor = 0, scale = 1, ox = 0, oy = 0 } }, by_floor = {} }
    DATA.zones[zone] = was
    lay({ { 'aaaa' }, { 'bbbb', left = 5, whole = 10 } })
    check(name .. ' another file: no ride', DATA.boat(zone, 0, 0) == nil and DATA.zones[zone] == was)
    clock_now = clock_now + 2
    lay({ { 'aaaa' }, { r.effect }, { 'bbbb' } })
    local b = DATA.boat(zone, 3, 4)
    check(name .. ' stands', b ~= nil and DATA.zones[zone].name == r.name, b)
    local f = DATA.floor(zone, 0)
    local mx, my = DATA.to_map(f, DATA.aboard(b, 0, 0))
    check(name .. ' at the stop', math.abs(mx - r.stop[1]) + math.abs(my - r.stop[2]) < 0.01, mx .. ',' .. my)
    check(name .. ' its picture', DATA.sources(f)[1].path:find(r.picture, 1, true) ~= nil)
    for life in pairs(r.rounds) do
        for _, copy in ipairs({ true, false }) do
            local px, py, jump, far, ph, bend, lowx, highx, lowy, highy = nil, nil, 0, 0, nil, 0, 999, 0, 999, 0
            for t = 0, life - 1, 7 do
                clock_now = clock_now + 7 / 60
                if copy then lay({ { r.effect }, { 'cccc' }, { 'clon', of = 1, left = life - t, whole = life }, { 'clon', of = 2, left = 3, whole = 9 } })
                else lay({ { 'cccc' }, { r.effect, left = life - t, whole = life } }) end
                if t < 7 then clock_now = clock_now + 1 end
                b = DATA.boat(zone, 3, 4)
                if b == nil then check(name .. ' there', false, t) break end
                mx, my = DATA.to_map(f, DATA.aboard(b, 0, 0))
                if px then jump = math.max(jump, math.sqrt((mx - px) ^ 2 + (my - py) ^ 2)) end
                -- the train's front, as an arrow on the map (down is up there), against the way the mark went
                local h = DATA.aboard_heading(b, math.atan2(-r.front[2], r.front[1]))
                if px and (mx - px) ^ 2 + (my - py) ^ 2 > 0.01 then far = math.max(far, math.abs(wrap(h - math.atan2(my - py, mx - px)))) end
                if ph then bend = math.max(bend, math.abs(wrap(h - ph))) end
                px, py, ph = mx, my, h
                lowx, highx, lowy, highy = math.min(lowx, mx), math.max(highx, mx), math.min(lowy, my), math.max(highy, my)
            end
            check(name .. ' no jumps', jump < 1, jump)
            check(name .. ' faces along it', math.deg(far) < 12, math.deg(far))
            check(name .. ' turns gently', math.deg(bend) < 5, math.deg(bend))
            check(name .. ' ends where it began', math.abs(mx - r.stop[1]) + math.abs(my - r.stop[2]) < 0.5, mx .. ',' .. my)
            print(name, life, copy and 'copies' or 'itself', ('jump %.2f  off %.1f  bend %.1f  x %.0f-%.0f  y %.0f-%.0f'):format(jump, math.deg(far), math.deg(bend), lowx, highx, lowy, highy))
            clock_now = clock_now + 2
        end
    end
    -- a player walking up the train's right side: on the map's right of the way it goes
    b = DATA.boat(zone, 0, 0)
    local rx, ry = r.front[2], -r.front[1]
    local ax, ay = DATA.to_map(f, DATA.aboard(b, rx * 40, ry * 40))
    local fx, fy = DATA.to_map(f, DATA.aboard(b, r.front[1] * 40, r.front[2] * 40))
    local ox, oy = DATA.to_map(f, DATA.aboard(b, 0, 0))
    check(name .. ' right is right', (fx - ox) * (ay - oy) - (fy - oy) * (ax - ox) > 0)
    DATA.boat(zone + 1, 0, 0)
    check(name .. ' put back', DATA.zones[zone] == was)
    clock_now = clock_now + 2
    lay({ { r.effect } }) DATA.boat(zone, 0, 0)
    clock_now = clock_now + 2
    lay({ { 'aaaa' } })
    check(name .. ' gone with its file', DATA.boat(zone, 0, 0) == nil and DATA.zones[zone] == was)
end
print(ran .. ' checks, ' .. failed .. ' failed')
os.exit(failed == 0 and 0 or 1)
