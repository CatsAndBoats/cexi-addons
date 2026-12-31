-- A map that comes with a ride: a zone's file whose land goes past a train or a boat that stands still, as the ferries'
-- does, but along a way of its own the game's map table knows nothing of. Its map is a file in rides\ here (the picture a
-- DAT beside it, as the game keeps a map), and it's shown only while that ride's own zone file is what the game has loaded.
--
-- Where the ride has got to is the clock of one of its pieces of land: an effect of the game's that lives a whole round and
-- counts down what it has left. The game keeps every file's pieces in a list for each kind, newest first; the piece is
-- found there by its name. A ride that waits for a call starts copies of its pieces ("clon", naming the one they're of),
-- and has none while it stands. Nothing is written.
--   a resource:  +0x10 the one before it of its kind    +0x20 its name    +0x28 what it's in, or a copy of
--   (each through a slot: the address of the address)
--   an effect:   +0xB0 its newest element               an element:  +0x110 frames left    +0x114 frames in all
local mem = vana.memory
local LIST_SIG = '8B 44 24 04 C7 00 00 00 00 00 C2 0C 00 8B 04 85 ?? ?? ?? ?? 85 C0 74 04 8B 00 EB 02 33 C0 85 C0 74 DE'
local EFFECT = 5 -- the kind
local MOST = 6000 -- (a zone has under two thousand)

local M = { zone = nil, ride = nil, looked = -1 }

-- every ride there's a file for: { zone = { ride, ... } }
local function files()
    if M.files then return M.files end
    M.files = {}
    local dir = vana.paths.addon .. '\\rides'
    if not vana.fs.is_dir(dir) then return M.files end
    local ok, names = pcall(vana.fs.list, dir, '.+\\.[lL][uU][aA]', 'files')
    for _, name in ipairs(ok and names or {}) do
        local f = io.open(dir .. '\\' .. name, 'rb')
        local chunk, why = loadstring(f and f:read('*a') or '', '=' .. name)
        if f then f:close() end
        local good, r = pcall(chunk and setfenv(chunk, {}) or function () error(why, 0) end)
        if good and type(r) == 'table' and type(r.effect) == 'string' and #r.effect == 4 and r.zones and r.rounds and r.stop then
            r.floor = { floor = 1000, place = 0, scale = r.scale, ox = 0, oy = 0, file = 'ride ' .. name,
                sources = { { path = dir .. '\\' .. r.picture, from = 'ride' } } }
            for _, zone in ipairs(r.zones) do
                M.files[zone] = M.files[zone] or {}
                table.insert(M.files[zone], r)
            end
        else
            vana.log('vanamaps: rides\\' .. name .. " can't be used: " .. tostring(good and "it isn't a ride" or r))
        end
    end
    return M.files
end

local function at(slot) return slot ~= 0 and mem.read_uint32(slot) or 0 end
local function name_of(res) return res ~= 0 and mem.read_bytes(res + 0x20, 4) or nil end

-- the newest element of an effect: how many frames it has been there, and how many it lives
local function clock(res)
    local e = mem.read_uint32(res + 0xB0)
    if e == 0 then return nil end
    local left, whole = mem.read_float(e + 0x110), mem.read_float(e + 0x114)
    if left == nil or whole == nil or not (whole > 0 and left >= 0 and left <= whole) then return nil end
    return whole - left, whole
end

-- the ride's piece, and the copy of it that's running: their slots
local function look(name)
    if M.list == nil then
        local a = mem.find('FFXiMain.dll', 0, LIST_SIG, 0, 0)
        M.list = a ~= nil and a ~= 0 and mem.read_uint32(a + 16) or 0
    end
    if M.list == 0 then return nil end
    local slot, copies = mem.read_uint32(M.list + EFFECT * 4), {}
    for _ = 1, MOST do
        local res = at(slot)
        if res == 0 then return nil end
        local head = mem.read_bytes(res + 0x20, 4)
        if head == name then
            for _, c in ipairs(copies) do if c.of == slot then return slot, c.slot end end
            return slot, nil
        elseif head == 'clon' and clock(res) then
            copies[#copies + 1] = { slot = slot, of = mem.read_uint32(res + 0x28) }
        end
        slot = mem.read_uint32(res + 0x10)
    end
end

-- Which ride `zone` is, if it is one, and its clock: the ride, frames since the round began, frames a piece lives (nil,
-- nil while it stands).
local function now(zone)
    local list = files()[zone]
    if list == nil then return nil end
    local t = vana.time.clock()
    if M.ride ~= nil and M.slot ~= nil and name_of(at(M.slot)) == M.ride.effect then
        local base = at(M.slot)
        local gone, whole = clock(base)
        if gone then return M.ride, gone, whole end
        local copy = M.copy and at(M.copy) or 0
        if copy ~= 0 and name_of(copy) == 'clon' and mem.read_uint32(copy + 0x28) == M.slot then
            gone, whole = clock(copy)
            if gone then return M.ride, gone, whole end
        end
        M.copy = nil
        if t - M.looked < 0.5 then return M.ride end
    elseif t - M.looked < 1 and t >= M.looked then
        return nil
    end
    M.looked, M.ride, M.slot, M.copy = t, nil, nil, nil
    for _, r in ipairs(list) do
        local slot, copy = look(r.effect)
        if slot then
            M.ride, M.slot, M.copy = r, slot, copy
            local gone, whole = clock(at(slot))
            if gone == nil and copy then gone, whole = clock(at(copy)) end
            return r, gone, whole
        end
    end
    return nil
end

-- where on the map it is so many frames into a round, and the way the track goes there (right and up)
function M.spot(r, gone, whole)
    local sx, sy, sdx, sdy = r.stop[1], r.stop[2], r.stop[3], -r.stop[4]
    local round, off = nil, 2.5
    if gone then
        for life, row in pairs(r.rounds) do if math.abs(life - whole) < off then round, off = row, math.abs(life - whole) end end
    end
    if round == nil then return sx, sy, sdx, sdy end
    local n = #round / 2
    local function place(t)
        t = math.max(0, math.min(n - 1, t))
        local i = math.min(n - 2, math.floor(t))
        local f, k = t - i, i * 2
        return round[k + 1] + (round[k + 3] - round[k + 1]) * f, round[k + 2] + (round[k + 4] - round[k + 2]) * f
    end
    local t = gone / 60
    local x, y = place(t)
    local ax, ay = place(t - 3)
    local bx, by = place(t + 3)
    local dx, dy = bx - ax, ay - by
    if dx * dx + dy * dy < 0.25 then dx, dy = sdx, sdy end
    return x, y, dx, dy
end

-- With you in `zone`: when it's a ride, its map is the zone's (put back as it was once it isn't), and what comes back is
-- how the places round you are to be read for it, as DATA.boat's. nil anywhere else.
function M.aboard(DATA, zone)
    -- (a read of what the game has just let go of is an error: not a ride this frame)
    local ok, r, gone, whole = pcall(now, zone)
    if not ok then M.ride, M.slot, M.copy, r = nil, nil, nil, nil end
    if M.put and (r ~= M.put.ride or zone ~= M.put.zone) then
        DATA.zones[M.put.zone], M.put = M.put.was, nil
    end
    if r == nil then return nil end
    if M.put == nil then
        M.put = { zone = zone, ride = r, was = DATA.zones[zone] }
        DATA.zones[zone] = { id = zone, name = r.name, floors = { r.floor }, by_floor = { [r.floor.floor] = r.floor } }
    end
    local mx, my, dx, dy = M.spot(r, gone, whole)
    local b = M.boat or { px = 0, py = 0 }
    M.boat = b
    b.x, b.y = DATA.to_world(r.floor, mx, my)
    -- the turn that takes the ride's front to the way the track goes
    local turn = math.atan2(dy, dx) - math.atan2(r.front[2], r.front[1])
    local c, s = math.cos(turn), math.sin(turn)
    b.rx, b.ry, b.ux, b.uy = c, s, -s, c
    return b
end

return M
