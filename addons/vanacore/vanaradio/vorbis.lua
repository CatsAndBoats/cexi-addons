-- Ogg Vorbis, decoded in LuaJIT (custom.lua's .ogg files: Windows has no decoder of its own for them). After the Vorbis I
-- specification (xiph.org), with stb_vorbis's (public domain) codeword assignment and FFmpeg's way of doing the inverse
-- MDCT with a quarter-size FFT. The first logical stream of the file only; floor type 0 (no encoder has written it since
-- 2000) isn't read.
--
--   local d, why = V.open(buf, size)   -- the whole file in memory (a uint8_t*); nil and why when it isn't Ogg Vorbis
--   d.channels, d.rate, d.total        -- total: frames, from the last page (nil when it can't be told)
--   d.step(until_at, clock, emit)      -- decodes until clock() >= until_at; emit(chans, count) is handed each piece of
--                                         sound (chans[0..channels-1], doubles of -1 to 1). Returns true at the end.
local ffi = require('ffi')
local bit = require('bit')
local band, bor, rshift, lshift = bit.band, bit.bor, bit.rshift, bit.lshift
local floor, sin, cos, pi, exp, log, abs, min = math.floor, math.sin, math.cos, math.pi, math.exp, math.log, math.abs, math.min

local V = {}
local FAST = 10
local FASTN = 1024
local RANGE = { 256, 128, 86, 64 }

-- floor 1's amplitudes (the specification's table: a step of 0.5469 dB from 1.0649863e-07 to 1)
local INV_DB = ffi.new('double[256]')
do
    local step = -log(1.0649863e-07) / 255
    for i = 0, 255 do INV_DB[i] = exp((i - 255) * step) end
end

local function ilog(x)
    local n = 0
    while x > 0 do
        n = n + 1
        x = floor(x / 2)
    end
    return n
end
V.ilog = ilog

local function float32(x)
    local mantissa = x % 2097152
    local exponent = floor(x / 2097152) % 1024
    if x >= 2147483648 then mantissa = -mantissa end
    return mantissa * 2 ^ (exponent - 788)
end
V.float32 = float32

local function lookup1_values(entries, dim)
    local r = floor(exp(log(entries) / dim))
    while (r + 1) ^ dim <= entries do r = r + 1 end
    while r > 0 and r ^ dim > entries do r = r - 1 end
    return r
end
V.lookup1_values = lookup1_values

local function reverse(n, bits)
    local r = 0
    for _ = 1, bits do
        r = r * 2 + n % 2
        n = floor(n / 2)
    end
    return r
end

---------------------------------------------------------------------------
-- The inverse MDCT (FFmpeg's ff_imdct_calc: a quarter-size complex FFT between two rotations)
---------------------------------------------------------------------------

local function fft(re, im, n, wr, wi)
    local size = 2
    while size <= n do
        local half = size / 2
        local tstep = n / size
        for start = 0, n - 1, size do
            local t = 0
            for j = start, start + half - 1 do
                local k = j + half
                local cr, ci = wr[t], wi[t]
                local kr, ki = re[k], im[k]
                local tr = kr * cr - ki * ci
                local ti = kr * ci + ki * cr
                local jr, ji = re[j], im[j]
                re[k], im[k] = jr - tr, ji - ti
                re[j], im[j] = jr + tr, ji + ti
                t = t + tstep
            end
        end
        size = size * 2
    end
end

-- y[i] = sum over k of x[k] cos(2pi/n (i + 1/2 + n/4)(k + 1/2)), i from 0 to n - 1, from x[0 .. n/2 - 1]
function V.imdct(n)
    local n2, n4, n8 = n / 2, n / 4, n / 8
    local tcos, tsin = ffi.new('double[?]', n4), ffi.new('double[?]', n4)
    for i = 0, n4 - 1 do
        local a = 2 * pi * (i + 0.125) / n
        tcos[i], tsin[i] = -cos(a), -sin(a)
    end
    local bits = ilog(n4) - 1
    local rev = ffi.new('int32_t[?]', n4)
    for k = 0, n4 - 1 do rev[k] = reverse(k, bits) end
    local zr, zi = ffi.new('double[?]', n4), ffi.new('double[?]', n4)
    local wr, wi = ffi.new('double[?]', n4), ffi.new('double[?]', n4)
    for j = 0, n4 - 1 do
        wr[j], wi[j] = cos(2 * pi * j / n4), sin(2 * pi * j / n4) -- (an inverse FFT)
    end
    return function (x, y)
        local i1, i2 = 0, n2 - 1
        for k = 0, n4 - 1 do
            local j = rev[k]
            local are, aim = x[i2], x[i1]
            local bre, bim = tcos[k], tsin[k]
            zr[j] = are * bre - aim * bim
            zi[j] = are * bim + aim * bre
            i1, i2 = i1 + 2, i2 - 2
        end
        fft(zr, zi, n4, wr, wi)
        for k = 0, n8 - 1 do
            local a, b = n8 - k - 1, n8 + k
            local ar, ai, br, bi = zr[a], zi[a], zr[b], zi[b]
            local r0 = ai * tsin[a] - ar * tcos[a]
            local i1v = ai * tcos[a] + ar * tsin[a]
            local r1 = bi * tsin[b] - br * tcos[b]
            local i0 = bi * tcos[b] + br * tsin[b]
            zr[a], zi[a] = r0, i0
            zr[b], zi[b] = r1, i1v
        end
        for k = 0, n4 - 1 do
            y[n4 + 2 * k] = -zr[k] -- (FFmpeg's way gives the negative of it)
            y[n4 + 2 * k + 1] = -zi[k]
        end
        for k = 0, n4 - 1 do
            y[k] = -y[n2 - k - 1]
            y[n - k - 1] = y[n2 + k]
        end
    end
end

-- (the same, the slow way: for the test)
function V.imdct_slow(n, x, y)
    for i = 0, n - 1 do
        local s = 0
        for k = 0, n / 2 - 1 do s = s + x[k] * cos(2 * pi / n * (i + 0.5 + n / 4) * (k + 0.5)) end
        y[i] = s
    end
end

---------------------------------------------------------------------------
-- A file
---------------------------------------------------------------------------

function V.open(buf, size)
    local D = {}

    -- Ogg pages and packets ---------------------------------------------------
    local function u32(at) return buf[at] + buf[at + 1] * 256 + buf[at + 2] * 65536 + buf[at + 3] * 16777216 end
    local function is_page(at)
        return at + 27 <= size and buf[at] == 0x4F and buf[at + 1] == 0x67 and buf[at + 2] == 0x67 and buf[at + 3] == 0x53
    end
    local serial = nil
    local page_at = 0
    local seg_at, nsegs, seg_i, body_at = 0, 0, 0, 0
    local function next_page()
        while page_at + 27 <= size do
            if is_page(page_at) then
                local at = page_at
                local ns = buf[at + 26]
                local blen = 0
                for i = 0, ns - 1 do blen = blen + buf[at + 27 + i] end
                local body = at + 27 + ns
                if body + blen > size then return false end
                page_at = body + blen
                local s = u32(at + 14)
                serial = serial or s
                if s == serial then
                    seg_at, nsegs, seg_i, body_at = at + 27, ns, 0, body
                    return true
                end
            else
                page_at = page_at + 1 -- (lost: found again at the next page)
            end
        end
        return false
    end
    local cap = 65536
    local pkt = ffi.new('uint8_t[?]', cap)
    local function next_packet()
        local len = 0
        while true do
            if seg_i >= nsegs then
                if not next_page() then return nil end
            end
            while seg_i < nsegs do
                local l = buf[seg_at + seg_i]
                seg_i = seg_i + 1
                if len + l > cap then
                    local bigger = ffi.new('uint8_t[?]', cap * 2)
                    ffi.copy(bigger, pkt, len)
                    pkt, cap = bigger, cap * 2
                end
                ffi.copy(pkt + len, buf + body_at, l)
                len, body_at = len + l, body_at + l
                if l < 255 then return len end
            end
        end
    end

    -- the frames there are: the last page's granule position (of the first stream)
    do
        local at, first, last = 0, nil, nil
        while at + 27 <= size do
            if is_page(at) then
                local ns = buf[at + 26]
                local blen = 0
                for i = 0, ns - 1 do blen = blen + buf[at + 27 + i] end
                local s = u32(at + 14)
                first = first or s
                if s == first then
                    local lo, hi = u32(at + 6), u32(at + 10)
                    if hi < 2147483648 and not (lo == 4294967295 and hi == 4294967295) then last = hi * 4294967296 + lo end
                end
                at = at + 27 + ns + blen
            else
                at = at + 1
            end
        end
        D.total = last
    end

    -- bits, the first of a byte first ------------------------------------------
    local plen, ppos, acc, nb, eop = 0, 0, 0, 0, false
    local function begin(len) plen, ppos, acc, nb, eop = len, 0, 0, 0, false end
    local function fill()
        while nb <= 24 and ppos < plen do
            acc = bor(acc, lshift(pkt[ppos], nb))
            ppos, nb = ppos + 1, nb + 8
        end
    end
    local function read(n) -- (n up to 24)
        if n == 0 then return 0 end
        if nb < n then
            fill()
            if nb < n then
                eop, acc, nb = true, 0, 0
                return 0
            end
        end
        local v = band(acc, lshift(1, n) - 1)
        acc, nb = rshift(acc, n), nb - n
        return v
    end
    local function read32() local lo = read(16) return lo + read(16) * 65536 end

    -- a codebook's entry from the packet (-1 at the end of it)
    local function decode(cb)
        if nb < 24 then fill() end
        local e = cb.fast[band(acc, FASTN - 1)]
        if e >= 0 then
            local l = cb.len[e]
            if l <= nb then
                acc, nb = rshift(acc, l), nb - l
                return e
            end
            eop, acc, nb = true, 0, 0
            return -1
        end
        for l = FAST + 1, cb.maxlen do
            if l > nb then break end
            local m = cb.slow[l]
            if m then
                local e2 = m[acc % 2 ^ l]
                if e2 then
                    if l >= 32 then acc = 0 else acc = rshift(acc, l) end
                    nb = nb - l
                    return e2
                end
            end
        end
        eop, acc, nb = true, 0, 0
        return -1
    end

    -- the headers -----------------------------------------------------------------
    local function header(kind)
        local len = next_packet()
        if len == nil then return false end
        begin(len)
        if read(8) ~= kind then return false end
        for _, c in ipairs({ 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73 }) do -- "vorbis"
            if read(8) ~= c then return false end
        end
        return true
    end
    if not header(1) then return nil, 'Not an Ogg Vorbis file' end
    if read32() ~= 0 then return nil, 'Not a Vorbis this reads' end
    local channels = read(8)
    local rate = read32()
    read32() read32() read32()
    local bs0, bs1 = 2 ^ read(4), 2 ^ read(4)
    if channels < 1 or rate < 1000 or bs0 < 64 or bs1 < bs0 or bs1 > 8192 or read(1) ~= 1 then return nil, 'A Vorbis header this doesn\'t read' end
    D.channels, D.rate = channels, rate
    if not header(3) then return nil, 'No Vorbis comment header' end
    if not header(5) then return nil, 'No Vorbis setup header' end

    local books = {}
    local function build_codes(cb)
        local lens, entries = cb.len, cb.entries
        local fast = ffi.new('int32_t[?]', FASTN)
        for i = 0, FASTN - 1 do fast[i] = -1 end
        cb.fast, cb.slow, cb.maxlen = fast, {}, 0
        local count, only = 0, nil
        for i = 0, entries - 1 do
            if lens[i] > 0 then count, only = count + 1, i end
        end
        if count == 0 then return true end
        local function add(e, code, len)
            if len <= FAST then
                for hi = 0, 2 ^ (FAST - len) - 1 do fast[code + hi * 2 ^ len] = e end
            else
                cb.slow[len] = cb.slow[len] or {}
                cb.slow[len][code] = e
            end
            if len > cb.maxlen then cb.maxlen = len end
        end
        if count == 1 then
            -- (one entry: its code is all there is, whatever the bit)
            for i = 0, FASTN - 1 do fast[i] = only end
            cb.maxlen = lens[only]
            return true
        end
        local avail = {}
        for i = 0, 32 do avail[i] = 0 end
        local first = true
        for i = 0, entries - 1 do
            local z = lens[i]
            if z > 0 then
                local res
                if first then
                    res = 0
                    for k = 1, z do avail[k] = 2 ^ (32 - k) end
                    first = false
                else
                    local at = z
                    while at > 0 and avail[at] == 0 do at = at - 1 end
                    if at == 0 then return false end
                    res = avail[at]
                    avail[at] = 0
                    for y = z, at + 1, -1 do avail[y] = res + 2 ^ (32 - y) end
                end
                add(i, reverse(res, 32), z)
            end
        end
        return true
    end
    local function read_book()
        if read(24) ~= 0x564342 then return nil end
        local dim, entries = read(16), read(24)
        if dim == 0 or entries == 0 then return nil end
        local lens = ffi.new('uint8_t[?]', entries)
        if read(1) == 0 then
            local sparse = read(1) == 1
            for i = 0, entries - 1 do
                if not sparse or read(1) == 1 then lens[i] = read(5) + 1 end
            end
        else
            local at, len = 0, read(5) + 1
            while at < entries do
                local num = read(ilog(entries - at))
                if at + num > entries or len > 32 then return nil end
                for i = at, at + num - 1 do lens[i] = len end
                at, len = at + num, len + 1
            end
        end
        local cb = { dim = dim, entries = entries, len = lens }
        local kind = read(4)
        if kind == 1 or kind == 2 then
            local least, delta = float32(read32()), float32(read32())
            local vbits, seq = read(4) + 1, read(1) == 1
            local nvals = kind == 1 and lookup1_values(entries, dim) or entries * dim
            if entries * dim > 4194304 then return nil end
            local mult = ffi.new('double[?]', nvals)
            for i = 0, nvals - 1 do mult[i] = read(vbits) end
            local vq = ffi.new('double[?]', entries * dim)
            for e = 0, entries - 1 do
                local last, div = 0, 1
                for k = 0, dim - 1 do
                    local off = kind == 1 and (floor(e / div) % nvals) or (e * dim + k)
                    local v = mult[off] * delta + least + last
                    if seq then last = v end
                    vq[e * dim + k] = v
                    div = div * nvals
                end
            end
            cb.vq = vq
        elseif kind ~= 0 then
            return nil
        end
        if eop or not build_codes(cb) then return nil end
        return cb
    end
    local nbooks = read(8) + 1
    for i = 0, nbooks - 1 do
        books[i] = read_book()
        if books[i] == nil then return nil, 'A Vorbis codebook this doesn\'t read' end
    end
    local function book(i) return books[i] end
    for _ = 1, read(6) + 1 do
        if read(16) ~= 0 then return nil, 'A Vorbis setup this doesn\'t read' end
    end

    local floors = {}
    for i = 0, read(6) do
        local kind = read(16)
        if kind ~= 1 then return nil, kind == 0 and 'An old Vorbis (floor 0) this doesn\'t read' or 'A Vorbis setup this doesn\'t read' end
        local f = { pclass = {}, cdim = {}, csub = {}, cmaster = {}, subbooks = {} }
        f.partitions = read(5)
        local maxc = -1
        for p = 0, f.partitions - 1 do
            f.pclass[p] = read(4)
            if f.pclass[p] > maxc then maxc = f.pclass[p] end
        end
        for c = 0, maxc do
            f.cdim[c], f.csub[c] = read(3) + 1, read(2)
            if f.csub[c] > 0 then
                f.cmaster[c] = read(8)
                if not book(f.cmaster[c]) then return nil, 'A Vorbis floor this doesn\'t read' end
            end
            f.subbooks[c] = {}
            for j = 0, 2 ^ f.csub[c] - 1 do
                f.subbooks[c][j] = read(8) - 1
                if f.subbooks[c][j] >= 0 and not book(f.subbooks[c][j]) then return nil, 'A Vorbis floor this doesn\'t read' end
            end
        end
        f.multiplier = read(2) + 1
        local rangebits = read(4)
        local X = { [0] = 0, [1] = 2 ^ rangebits }
        local values = 2
        for p = 0, f.partitions - 1 do
            for _ = 1, f.cdim[f.pclass[p]] do
                X[values] = read(rangebits)
                values = values + 1
            end
        end
        if values > 65 then return nil, 'A Vorbis floor this doesn\'t read' end
        f.X, f.values, f.lo, f.hi = X, values, {}, {}
        for p = 2, values - 1 do
            local lv, hv, lo, hi = -1, 1e9, 0, 1
            for j = 0, p - 1 do
                if X[j] < X[p] and X[j] > lv then lv, lo = X[j], j end
                if X[j] > X[p] and X[j] < hv then hv, hi = X[j], j end
            end
            f.lo[p], f.hi[p] = lo, hi
        end
        local order = {}
        for p = 0, values - 1 do order[p + 1] = p end
        table.sort(order, function (a, b) return X[a] < X[b] end)
        f.sorted = {}
        for k = 1, values do f.sorted[k - 1] = order[k] end
        floors[i] = f
    end

    local residues = {}
    for i = 0, read(6) do
        local kind = read(16)
        if kind > 2 then return nil, 'A Vorbis residue this doesn\'t read' end
        local r = { kind = kind, books = {} }
        r.first, r.last, r.psize = read(24), read(24), read(24) + 1
        r.classes, r.classbook = read(6) + 1, read(8)
        if not book(r.classbook) then return nil, 'A Vorbis residue this doesn\'t read' end
        local casc = {}
        for c = 0, r.classes - 1 do
            local low, high = read(3), 0
            if read(1) == 1 then high = read(5) end
            casc[c] = high * 8 + low
        end
        for c = 0, r.classes - 1 do
            r.books[c] = {}
            for pass = 0, 7 do
                local b = -1
                if band(casc[c], lshift(1, pass)) ~= 0 then
                    b = read(8)
                    if not book(b) or not books[b].vq then return nil, 'A Vorbis residue this doesn\'t read' end
                end
                r.books[c][pass] = b
            end
        end
        residues[i] = r
    end

    local mappings = {}
    for i = 0, read(6) do
        if read(16) ~= 0 then return nil, 'A Vorbis mapping this doesn\'t read' end
        local m = { submaps = 1, steps = 0, mag = {}, ang = {}, mux = {}, sfloor = {}, sres = {} }
        if read(1) == 1 then m.submaps = read(4) + 1 end
        if read(1) == 1 then
            m.steps = read(8) + 1
            local b = ilog(channels - 1)
            for j = 0, m.steps - 1 do
                m.mag[j], m.ang[j] = read(b), read(b)
                if m.mag[j] >= channels or m.ang[j] >= channels or m.mag[j] == m.ang[j] then return nil, 'A Vorbis mapping this doesn\'t read' end
            end
        end
        if read(2) ~= 0 then return nil, 'A Vorbis mapping this doesn\'t read' end
        for c = 0, channels - 1 do m.mux[c] = m.submaps > 1 and read(4) or 0 end
        for s = 0, m.submaps - 1 do
            read(8)
            m.sfloor[s], m.sres[s] = read(8), read(8)
            if not floors[m.sfloor[s]] or not residues[m.sres[s]] then return nil, 'A Vorbis mapping this doesn\'t read' end
        end
        mappings[i] = m
    end

    local modes = {}
    local nmodes = read(6) + 1
    for i = 0, nmodes - 1 do
        local flag = read(1)
        read(16) read(16)
        modes[i] = { long = flag == 1, mapping = read(8) }
        if not mappings[modes[i].mapping] then return nil, 'A Vorbis mode this doesn\'t read' end
    end
    if read(1) ~= 1 or eop then return nil, 'A Vorbis setup this doesn\'t read' end
    local mode_bits = ilog(nmodes - 1)

    -- what decoding needs, made once ------------------------------------------------
    local half1 = bs1 / 2
    local vec, fbuf, out, prev, used, nores = {}, {}, {}, {}, {}, {}
    for c = 0, channels - 1 do
        vec[c] = ffi.new('double[?]', half1)
        fbuf[c] = ffi.new('double[?]', half1)
        out[c] = ffi.new('double[?]', bs1)
        prev[c] = ffi.new('double[?]', half1)
    end
    local emitted = {}
    for c = 0, channels - 1 do emitted[c] = ffi.new('double[?]', bs1) end
    local tmp = ffi.new('double[?]', half1 * channels)
    local imdct = { [bs0] = V.imdct(bs0), [bs1] = V.imdct(bs1) }
    local slopes = {}
    for _, len in ipairs({ bs0 / 2, bs1 / 2 }) do
        local w = ffi.new('double[?]', len)
        for i = 0, len - 1 do
            local s = sin((i + 0.5) / len * pi / 2)
            w[i] = sin(pi / 2 * s * s)
        end
        slopes[len] = w
    end
    local fy, flags, Y = {}, {}, {}
    local cls = {}
    for c = 0, channels - 1 do cls[c + 1] = {} end
    local sub_vec, sub_dnd = {}, {}

    -- floor 1: rendered into fv (n2 values); false when the channel has none
    local function render_line(x0, y0, x1, y1, fv, n2)
        local dy, adx = y1 - y0, x1 - x0
        local ady = abs(dy)
        local base = floor(ady / adx)
        if dy < 0 then base = -base end
        local sy = dy < 0 and base - 1 or base + 1
        ady = ady - abs(base) * adx
        local y, err = y0, 0
        if x0 < n2 then fv[x0] = INV_DB[y < 0 and 0 or (y > 255 and 255 or y)] end
        for x = x0 + 1, min(x1, n2) - 1 do
            err = err + ady
            if err >= adx then
                err = err - adx
                y = y + sy
            else
                y = y + base
            end
            fv[x] = INV_DB[y < 0 and 0 or (y > 255 and 255 or y)]
        end
    end
    local function floor1(f, fv, n2)
        if read(1) == 0 then return false end
        local range = RANGE[f.multiplier]
        local rb = ilog(range - 1)
        Y[0], Y[1] = read(rb), read(rb)
        local at = 2
        for p = 0, f.partitions - 1 do
            local c = f.pclass[p]
            local cbits = f.csub[c]
            local mask = lshift(1, cbits) - 1
            local cval = 0
            if cbits > 0 then
                cval = decode(books[f.cmaster[c]])
                if cval < 0 then return false end
            end
            local subs = f.subbooks[c]
            for j = 0, f.cdim[c] - 1 do
                local b = subs[band(cval, mask)]
                cval = rshift(cval, cbits)
                if b >= 0 then
                    local v = decode(books[b])
                    if v < 0 then return false end
                    Y[at + j] = v
                else
                    Y[at + j] = 0
                end
            end
            at = at + f.cdim[c]
        end
        if eop then return false end
        local X = f.X
        fy[0], fy[1], flags[0], flags[1] = Y[0], Y[1], true, true
        for i = 2, f.values - 1 do
            local lo, hi = f.lo[i], f.hi[i]
            local x0, y0, x1, y1 = X[lo], fy[lo], X[hi], fy[hi]
            local dy = y1 - y0
            local off = floor(abs(dy) * (X[i] - x0) / (x1 - x0))
            local predicted = dy < 0 and y0 - off or y0 + off
            local val = Y[i]
            local highroom, lowroom = range - predicted, predicted
            local room = (highroom < lowroom and highroom or lowroom) * 2
            if val ~= 0 then
                flags[lo], flags[hi], flags[i] = true, true, true
                if val >= room then
                    if highroom > lowroom then fy[i] = val - lowroom + predicted
                    else fy[i] = predicted - val + highroom - 1 end
                elseif val % 2 == 1 then
                    fy[i] = predicted - (val + 1) / 2
                else
                    fy[i] = predicted + val / 2
                end
            else
                flags[i], fy[i] = false, predicted
            end
        end
        local mult = f.multiplier
        local sorted = f.sorted
        local lx, ly, hx, hy = 0, fy[sorted[0]] * mult, 0, 0
        for k = 1, f.values - 1 do
            local i = sorted[k]
            if flags[i] then
                hx, hy = X[i], fy[i] * mult
                render_line(lx, ly, hx, hy, fv, n2)
                lx, ly = hx, hy
            end
        end
        if hx < n2 then render_line(hx, hy, n2, hy, fv, n2) end
        return true
    end

    -- residues 0 and 1, into vs[1..nv] (each `size` long); 2 is 1 over the channels interleaved
    local function residue_into(r, vs, nv, dnd, size, format)
        local first, last = min(r.first, size), min(r.last, size)
        local psize = r.psize
        local parts = floor((last - first) / psize)
        if parts <= 0 then return end
        local cb = books[r.classbook]
        local per = cb.dim
        local nclass = r.classes
        for pass = 0, 7 do
            local p = 0
            while p < parts do
                if pass == 0 then
                    for j = 1, nv do
                        if not dnd[j] then
                            local temp = decode(cb)
                            if temp < 0 then return end
                            local cl = cls[j]
                            for i = per - 1, 0, -1 do
                                cl[i + p] = temp % nclass
                                temp = floor(temp / nclass)
                            end
                        end
                    end
                end
                local i = 0
                while i < per and p < parts do
                    for j = 1, nv do
                        if not dnd[j] then
                            local bi = r.books[cls[j][p]][pass]
                            if bi >= 0 then
                                local b = books[bi]
                                local dim, vq = b.dim, b.vq
                                local off = first + p * psize
                                local v = vs[j]
                                if format == 0 then
                                    local step = floor(psize / dim)
                                    for s = 0, step - 1 do
                                        local e = decode(b)
                                        if e < 0 then return end
                                        local base = e * dim
                                        for k = 0, dim - 1 do
                                            local at = off + s + k * step
                                            v[at] = v[at] + vq[base + k]
                                        end
                                    end
                                else
                                    local s = 0
                                    while s < psize do
                                        local e = decode(b)
                                        if e < 0 then return end
                                        local base = e * dim
                                        for k = 0, dim - 1 do
                                            v[off + s] = v[off + s] + vq[base + k]
                                            s = s + 1
                                        end
                                    end
                                end
                            end
                        end
                    end
                    i, p = i + 1, p + 1
                end
            end
        end
    end
    local one_vec, one_dnd = {}, { false }
    local function residue(r, vs, nv, dnd, n2)
        if r.kind ~= 2 then return residue_into(r, vs, nv, dnd, n2, r.kind) end
        local any = false
        for j = 1, nv do if not dnd[j] then any = true end end
        if not any then return end
        ffi.fill(tmp, n2 * nv * 8)
        one_vec[1] = tmp
        residue_into(r, one_vec, 1, one_dnd, n2 * nv, 1)
        for j = 1, nv do
            local v = vs[j]
            for i = 0, n2 - 1 do v[i] = tmp[i * nv + j - 1] end
        end
    end

    -- the audio --------------------------------------------------------------------
    local prev_n = nil
    local done_frames = 0
    D.frames = 0

    -- one packet: false when the stream has ended
    local function packet(emit)
        local len = next_packet()
        if len == nil then return false end
        begin(len)
        if read(1) ~= 0 then return true end
        local mode = modes[read(mode_bits)]
        if mode == nil then return true end
        local n = mode.long and bs1 or bs0
        local prevflag, nextflag = 1, 1
        if mode.long then prevflag, nextflag = read(1), read(1) end
        if eop then return true end
        local n2 = n / 2
        local map = mappings[mode.mapping]
        for c = 0, channels - 1 do
            used[c] = floor1(floors[map.sfloor[map.mux[c]]], fbuf[c], n2)
            nores[c] = not used[c]
            ffi.fill(vec[c], n2 * 8)
        end
        for j = 0, map.steps - 1 do
            local a, b = map.mag[j], map.ang[j]
            if not nores[a] or not nores[b] then nores[a], nores[b] = false, false end
        end
        for s = 0, map.submaps - 1 do
            local k = 0
            for c = 0, channels - 1 do
                if map.mux[c] == s then
                    k = k + 1
                    sub_vec[k], sub_dnd[k] = vec[c], nores[c]
                end
            end
            residue(residues[map.sres[s]], sub_vec, k, sub_dnd, n2)
        end
        for j = map.steps - 1, 0, -1 do
            local M, A = vec[map.mag[j]], vec[map.ang[j]]
            for i = 0, n2 - 1 do
                local m, a = M[i], A[i]
                if m > 0 then
                    if a > 0 then M[i], A[i] = m, m - a
                    else M[i], A[i] = m + a, m end
                else
                    if a > 0 then M[i], A[i] = m, m + a
                    else M[i], A[i] = m - a, m end
                end
            end
        end
        -- the window: its rising and falling sides, short where the block beside it is short
        local lws, lwe, ln, rws, rwe, rn
        if mode.long and prevflag == 0 then lws, lwe, ln = n / 4 - bs0 / 4, n / 4 + bs0 / 4, bs0 / 2
        else lws, lwe, ln = 0, n2, n2 end
        if mode.long and nextflag == 0 then rws, rwe, rn = n * 3 / 4 - bs0 / 4, n * 3 / 4 + bs0 / 4, bs0 / 2
        else rws, rwe, rn = n2, n, n2 end
        local wl, wr = slopes[ln], slopes[rn]
        local transform = imdct[n]
        for c = 0, channels - 1 do
            local o = out[c]
            if used[c] then
                local v, fv = vec[c], fbuf[c]
                for i = 0, n2 - 1 do v[i] = v[i] * fv[i] end
                transform(v, o)
                for i = 0, lws - 1 do o[i] = 0 end
                for i = lws, lwe - 1 do o[i] = o[i] * wl[i - lws] end
                for i = rws, rwe - 1 do o[i] = o[i] * wr[rn - 1 - (i - rws)] end
                for i = rwe, n - 1 do o[i] = 0 end
            else
                ffi.fill(o, n * 8)
            end
        end
        -- from the last block's middle to this one's: the two overlapped
        if prev_n then
            local count = prev_n / 4 + n / 4
            local shift = n / 4 - prev_n / 4
            local ph = prev_n / 2
            for c = 0, channels - 1 do
                local e, p, o = emitted[c], prev[c], out[c]
                for k = 0, count - 1 do
                    local s = k < ph and p[k] or 0
                    local ci = k + shift
                    if ci >= 0 and ci < n2 then s = s + o[ci] end
                    e[k] = s
                end
            end
            -- (the end of the stream, as its last page has it)
            if D.total and done_frames + count > D.total then count = math.max(0, D.total - done_frames) end
            if count > 0 then emit(emitted, count) end
            done_frames = done_frames + count
            D.frames = done_frames
        end
        for c = 0, channels - 1 do ffi.copy(prev[c], out[c] + n2, n2 * 8) end
        prev_n = n
        return not (D.total and done_frames >= D.total)
    end

    function D.step(until_at, clock, emit)
        repeat
            if not packet(emit) then return true end
        until clock() >= until_at
        return false
    end

    return D
end

return V
