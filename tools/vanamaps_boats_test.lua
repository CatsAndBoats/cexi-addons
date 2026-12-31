-- VanaMaps' boats on their own, no game: luajit tools/vanamaps_boats_test.lua (from the repository's root). Rides each way of
-- every ferry, barge and airship with a made-up zone matrix, and checks you stay on the drawn line, facing along it.
local dir = 'addons/vanacore/vanamaps/'
package.path = dir .. '?.lua;' .. package.path
local ffi = require('ffi')
local m, found = ffi.new('float[16]'), true
local function identity() ffi.fill(m, 64) m[0], m[5], m[10], m[15] = 1, 1, 1, 1 end
vana = { paths = { addon = '.' }, fs = { is_dir = function () return false end }, config = {}, memory = {
    find = function () return found and 0x1000 or 0 end,
    read_uint32 = function () return 0x2000 end,
    read_bytes = function (_, n) return ffi.string(m, n) end,
} }
local DATA, ROUTES = require('mapdata'), require('boats')

local failed, ran = 0, 0
local function check(what, ok, got)
    ran = ran + 1
    if not ok then failed = failed + 1 if failed < 20 then print('FAIL ' .. what .. ': ' .. tostring(got)) end end
end
local function wrap(a) return math.atan2(math.sin(a), math.cos(a)) end
-- the zone slid so the deck's middle is at x, y of it, the deck's right pointing the way a (anticlockwise from east)
local function ride(x, y, a)
    identity()
    m[0], m[8], m[2], m[10] = math.cos(a), math.sin(a), -math.sin(a), math.cos(a)
    m[12], m[14] = -(x * m[0] + y * m[8]), -(x * m[2] + y * m[10])
end

local zones = {}
for zone in pairs(ROUTES) do zones[#zones + 1] = zone end
table.sort(zones)
for _, zone in ipairs(zones) do
    local f = { scale = zone == 3 and 1 or 2, ox = 0, oy = 0 }
    DATA.zones[zone] = { floors = { f } }
    for n, r in ipairs(ROUTES[zone]) do
        local px, py, off, jump, side = nil, nil, 0, 0, {}
        DATA.boat(-1, 0, 0) -- ashore between rides
        for i = 1, #r - 5, 5 do
            local a = math.atan2(r[i + 6] - r[i + 1], r[i + 5] - r[i])
            for k = 0, 9 do
                local t = k / 10
                ride(r[i] + (r[i + 5] - r[i]) * t, r[i + 1] + (r[i + 6] - r[i + 1]) * t, a)
                local b = DATA.boat(zone, 5, -8)
                check(zone .. '/' .. n .. ' aboard', b ~= nil, b)
                if b then
                    local mx, my = DATA.to_map(f, DATA.aboard(b, 5, -8))
                    off = math.max(off, math.sqrt((mx - r[i + 2] - (r[i + 7] - r[i + 2]) * t) ^ 2 + (my - r[i + 3] - (r[i + 8] - r[i + 3]) * t) ^ 2))
                    if px then jump = math.max(jump, math.sqrt((mx - px) ^ 2 + (my - py) ^ 2)) end
                    px, py = mx, my
                    local h = DATA.aboard_heading(b, 0)
                    side[#side + 1] = math.abs(math.deg(wrap(h - math.atan2(r[i + 8] - r[i + 3], r[i + 7] - r[i + 2]))))
                    -- someone two yalms ahead of you is ahead of you on the map
                    local ax, ay = DATA.to_map(f, DATA.aboard(b, 7, -8))
                    check(zone .. '/' .. n .. ' ahead', math.abs(wrap(math.atan2(ay - my, ax - mx) - h)) < 0.01, h)
                end
            end
        end
        table.sort(side)
        check(zone .. '/' .. n .. ' on its line', off < 4, off)
        check(zone .. '/' .. n .. ' no jumps', jump < 4, jump)
        check(zone .. '/' .. n .. ' facing along it', side[math.floor(#side / 2)] < 15, side[math.floor(#side / 2)])
        print(('zone %d way %d: off the line %.1f, largest step %.1f, facing off by %.0f degrees (middle), %.0f (nine in ten)'):format(
            zone, n, off, jump, side[math.floor(#side / 2)], side[math.floor(#side * 0.9)]))
    end
end

-- a ride as it was read from the game, on the Phanauet Channel
DATA.boat(-1, 0, 0)
identity()
m[0], m[2], m[8], m[10], m[12], m[13], m[14] = 0.297851, -0.954612, 0.954612, 0.297851, 686.287, 0, -35.6424
local mx, my = DATA.to_map(DATA.zones[1].floors[1], DATA.aboard(DATA.boat(1, -1.24, 11.14), -1.24, 11.14))
check('the ride read from the game', math.abs(mx - 217.4) < 1 and math.abs(my - 314.4) < 1, mx .. ', ' .. my)
-- docked: it stays where it was; ashore, and in a client without the matrix: places are as they are
identity()
local sx, sy = DATA.to_map(DATA.zones[1].floors[1], DATA.aboard(DATA.boat(1, 0, 0), 0, 0))
check('docked', math.abs(sx - mx) < 0.01 and math.abs(sy - my) < 0.01, sx .. ', ' .. sy)
check('ashore', DATA.boat(2, 10, 20) == nil)
check('as they are', select(2, DATA.aboard(nil, 10, 20)) == 20 and DATA.aboard_heading(nil, 1) == 1)

print(('%d checks, %d failed'):format(ran, failed))
if failed > 0 then os.exit(1) end
