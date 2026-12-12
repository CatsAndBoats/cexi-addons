-- An addon's newest version, from CatsAndBoats/cexi-addons' own lists, for updater.lua: addons.json says each addon's
-- version and manifests\<id>.json its files, a size and a hash each. No GitHub release and no API: plain files on
-- raw.githubusercontent.com. VanaCore installs a package (vana.addons.package_update_self), so one is made here from those
-- files: a zip, nothing in it compressed, of addon.json and the addon's folder.
-- VanaStore's and VanaRadio's release.lua are the same file: change one, copy it to the other (tools/vanaradio_update_test.lua
-- checks).
--
--   R.newest(catalogue, name)         { version, manifest, folder }, or nil and why
--   R.files(manifest, name)           { { path, hash, size }, ... }, or nil and why
--   R.matches(file, data[, pause])    whether `data` is that file: its size and hash
--   R.version_of(lua)                 the addon.version in a main file's text
--   R.pack(out, name, version)        a package being written to the open file `out`: :add(path, data[, pause]), :finish()
-- `pause` is called every so many bytes, for a task to give the game its frame back.
local bit = require('bit')
local band, bor, bxor, bnot = bit.band, bit.bor, bit.bxor, bit.bnot
local rshift, lshift, rol, tobit = bit.rshift, bit.lshift, bit.rol, bit.tobit

local REPO = 'CatsAndBoats/cexi-addons'
local MAX_FILE, MAX_TOTAL, MAX_FILES = 33554432, 67108864, 5000 -- (32 MB, 64 MB)
local PIECE = 16384                                             -- the bytes hashed between two looks at the time

local R = {}

-- a path under a folder, plain: no "..", no drive, nothing an address or Windows would read another way
local function plain(path)
    if type(path) ~= 'string' or #path == 0 or #path > 160 or path:find("[^%w%._%-%+ @%(%)/]") then return false end
    for part in (path .. '/'):gmatch('([^/]*)/') do
        if part == '' or part:find('[%. ]$') then return false end
    end
    return true
end

function R.url(path) -- (its characters as an address has them)
    return (path:gsub('[^%w%._%-/]', function (c) return ('%%%02X'):format(c:byte()) end))
end

function R.newest(catalogue, name)
    if type(catalogue) ~= 'table' or type(catalogue.addons) ~= 'table' then return nil, "addons.json isn't the list of addons" end
    for _, e in pairs(catalogue.addons) do
        if type(e) == 'table' and e.install == name and type(e.source) == 'table' and e.source.repo == REPO and type(e.targets) == 'table' then
            for _, target in ipairs(e.targets) do
                if target == 'vanacore' then
                    local version = type(e.launcher) == 'table' and e.launcher.v or nil
                    if type(version) ~= 'string' or not version:match('^%d+[%.%d]*$') then return nil, 'addons.json gives no version' end
                    if not plain(e.manifest) or not plain(e.source.path) then return nil, 'addons.json gives no files' end
                    return { version = version, manifest = e.manifest, folder = e.source.path }
                end
            end
        end
    end
    return nil, 'addons.json has no ' .. tostring(name)
end

function R.files(manifest, name)
    if type(manifest) ~= 'table' or type(manifest.files) ~= 'table' then return nil, "its list of files can't be read" end
    local list, seen, total = {}, {}, 0
    for path, f in pairs(manifest.files) do
        local hash, size = type(f) == 'table' and f.h, type(f) == 'table' and f.s
        if not plain(path) or type(hash) ~= 'string' or not hash:match('^%x%x%x%x%x%x$') or type(size) ~= 'number' or size < 0
                or size > MAX_FILE or size % 1 ~= 0 or seen[path:lower()] then
            return nil, "its list of files has one that can't be used: " .. tostring(path)
        end
        seen[path:lower()] = true
        total = total + size
        list[#list + 1] = { path = path, hash = hash:lower(), size = size }
    end
    if total > MAX_TOTAL or #list > MAX_FILES then return nil, 'its list of files is too long' end
    if not seen[name:lower() .. '.lua'] then return nil, 'its list of files has no ' .. name .. '.lua' end
    table.sort(list, function (a, b) return a.path < b.path end)
    return list
end

-- SHA-1 (FIPS 180-4), what the manifests hash with ----------------------------------------------------------------------

local W = {}
local K1, K2, K3, K4 = tobit(0x5a827999), tobit(0x6ed9eba1), tobit(0x8f1bbcdc), tobit(0xca62c1d6)

local function block(H, s, at)
    for i = 0, 15 do
        local a, b, c, d = s:byte(at + i * 4, at + i * 4 + 3)
        W[i] = bor(lshift(a, 24), lshift(b, 16), lshift(c, 8), d)
    end
    for i = 16, 79 do W[i] = rol(bxor(W[i - 3], W[i - 8], W[i - 14], W[i - 16]), 1) end
    local a, b, c, d, e = H[1], H[2], H[3], H[4], H[5]
    for i = 0, 79 do
        local f, k
        if i < 20 then f, k = bxor(d, band(b, bxor(c, d))), K1
        elseif i < 40 then f, k = bxor(b, c, d), K2
        elseif i < 60 then f, k = bor(band(b, c), band(d, bor(b, c))), K3
        else f, k = bxor(b, c, d), K4 end
        local t = tobit(rol(a, 5) + f + e + k + W[i])
        e, d, c, b, a = d, c, rol(b, 30), a, t
    end
    H[1], H[2], H[3], H[4], H[5] = tobit(H[1] + a), tobit(H[2] + b), tobit(H[3] + c), tobit(H[4] + d), tobit(H[5] + e)
end

local function big(v)
    return string.char(band(rshift(v, 24), 255), band(rshift(v, 16), 255), band(rshift(v, 8), 255), band(v, 255))
end

function R.sha1(s, pause)
    local H = { tobit(0x67452301), tobit(0xefcdab89), tobit(0x98badcfe), tobit(0x10325476), tobit(0xc3d2e1f0) }
    local whole, next_pause = #s - #s % 64, PIECE
    for at = 1, whole, 64 do
        block(H, s, at)
        if pause and at > next_pause then
            next_pause = next_pause + PIECE
            pause()
        end
    end
    -- the padding: a 1 bit, zeros to 56 of 64, then the length in bits as 64 bits (a file here is far under 512 MB)
    local tail = s:sub(whole + 1) .. '\128'
    tail = tail .. ('\0'):rep((56 - #tail % 64) % 64) .. big(0) .. big(#s * 8)
    for at = 1, #tail, 64 do block(H, tail, at) end
    local out = {}
    for i = 1, 5 do out[i] = bit.tohex(H[i], 8) end
    return table.concat(out)
end

-- (the manifests keep a hash's first 6 digits)
function R.matches(file, data, pause)
    return type(data) == 'string' and #data == file.size and R.sha1(data, pause):sub(1, 6) == file.hash
end

function R.version_of(lua)
    return ('\n' .. lua):match('\n[ \t]*addon%.version[ \t]*=[ \t]*[\'"]([^\'"]*)[\'"]')
end

-- the package ------------------------------------------------------------------------------------------------------------

local CRC = {}
for i = 0, 255 do
    local c = i
    for _ = 1, 8 do c = band(c, 1) ~= 0 and bxor(tobit(0xedb88320), rshift(c, 1)) or rshift(c, 1) end
    CRC[i] = tobit(c)
end

function R.crc32(s, pause)
    local c = tobit(-1)
    for from = 1, #s, PIECE do
        for i = from, math.min(from + PIECE - 1, #s) do c = bxor(CRC[band(bxor(c, s:byte(i)), 255)], rshift(c, 8)) end
        if pause then pause() end
    end
    return bnot(c)
end

local function u16(v) return string.char(band(v, 255), band(rshift(v, 8), 255)) end
local function u32(v) return string.char(band(v, 255), band(rshift(v, 8), 255), band(rshift(v, 16), 255), band(rshift(v, 24), 255)) end

local Pack = {}
Pack.__index = Pack

local function put(p, bytes)
    local ok, why = p.out:write(bytes)
    if not ok then error("the package can't be written: " .. tostring(why), 0) end
    p.at = p.at + #bytes
end

-- one file, stored as it is: its header and its bytes, and its line in the list at the zip's end
local function entry(p, name, data, pause)
    local same = u16(0) .. u16(0) .. u16(0) .. u16(33) .. u32(R.crc32(data, pause)) .. u32(#data) .. u32(#data) .. u16(#name) .. u16(0)
    p.list[#p.list + 1] = 'PK\1\2' .. u16(20) .. u16(20) .. same .. u16(0) .. u16(0) .. u16(0) .. u32(0) .. u32(p.at) .. name
    put(p, 'PK\3\4' .. u16(20) .. same .. name)
    put(p, data)
end

function R.pack(out, name, version)
    local p = setmetatable({ out = out, name = name, at = 0, list = {} }, Pack)
    entry(p, 'addon.json', ('{ "format": 1, "kind": "vanacore", "name": "%s", "version": "%s" }\n'):format(name, version))
    return p
end

function Pack:add(path, data, pause) entry(self, self.name .. '/' .. path, data, pause) end

function Pack:finish()
    local at, list = self.at, table.concat(self.list)
    put(self, list)
    put(self, 'PK\5\6' .. u16(0) .. u16(0) .. u16(#self.list) .. u16(#self.list) .. u32(#list) .. u32(at) .. u16(0))
end

return R
