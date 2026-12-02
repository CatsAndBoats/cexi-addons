-- The player's own folders of music (the Custom page): .mp3, .ogg, .wav, .flac, .m4a, .wma and the game's own .bgw, in
-- folders and folders under them. Each folder is a group of its own, as a Pivot folder is (packs.lua), and its songs are
-- songs like any other: played, starred, in playlists, chosen in the swaps.
--
-- The game plays only its own .bgw (or a .wav inside one), named musicNNN.bgw, from a folder it looks in. So a song of a
-- custom folder is made ready before it is heard: a .bgw (or a plain 16-bit .wav) is copied, anything else is turned into a
-- 16-bit .wav by Windows' own Media Foundation, as musicNNN.bgw in settings\addons\vanaradio\tracks\<the folder's number>.
-- Only the songs used (played, listened to, in a swap, a playlist or the favourites) are made ready, a little each frame,
-- and kept for next time. The folder's number and each song's NNN are kept (custom.json), so a choice stays that song.
return function (C)
    local ffi = require('ffi')
    local bit = require('bit')
    local CU = { list = {}, ok = nil, why = nil }
    local EXT = { mp3 = true, ogg = true, oga = true, wav = true, bgw = true, flac = true, m4a = true, wma = true, aac = true }
    local MOST = 1023      -- songs in a folder (the game names the file by ten bits)
    local DEPTH = 8        -- folders under folders
    local BUDGET = 0.004   -- seconds of each frame spent making a song ready
    local ROOT = vana.paths.install .. '\\settings\\addons\\vanaradio\\tracks'
    local store = vana.settings.register({ name = 'custom', defaults = { folders = {}, open = {} } })
    CU.store = store

    ---------------------------------------------------------------------------
    -- Windows: wide paths, the folder dialog, Media Foundation
    ---------------------------------------------------------------------------

    pcall(ffi.cdef, [[
        typedef struct { uint32_t d1; uint16_t d2, d3; uint8_t d4[8]; } vr_GUID;
        typedef struct { uint16_t vt, r1, r2, r3; uint32_t lo, hi; } vr_PROPVARIANT;
        typedef struct { uint32_t attrs; uint32_t ct[2], at[2], wt[2]; uint32_t size_hi, size_lo, r0, r1; uint16_t name[260]; uint16_t alt[14]; } vr_FINDW;
        typedef struct { void* owner; void* root; uint16_t* display; const uint16_t* title; uint32_t flags; void* fn; intptr_t lparam; int32_t image; } vr_BROWSEINFOW;
    ]])
    pcall(ffi.cdef, [[
        int __stdcall MultiByteToWideChar(uint32_t, uint32_t, const char*, int, uint16_t*, int);
        int __stdcall WideCharToMultiByte(uint32_t, uint32_t, const uint16_t*, int, char*, int, const char*, int*);
        void* __stdcall FindFirstFileW(const uint16_t*, vr_FINDW*);
        int __stdcall FindNextFileW(void*, vr_FINDW*);
        int __stdcall FindClose(void*);
        void* __stdcall CreateFileW(const uint16_t*, uint32_t, uint32_t, void*, uint32_t, uint32_t, void*);
        int __stdcall ReadFile(void*, void*, uint32_t, uint32_t*, void*);
        int __stdcall CloseHandle(void*);
        int __stdcall CopyFileW(const uint16_t*, const uint16_t*, int);
        uint32_t __stdcall GetFileAttributesW(const uint16_t*);
        void* __stdcall GetForegroundWindow(void);
    ]])
    local K32 = ffi.C
    local INVALID = ffi.cast('void*', -1)

    local function wide(s, codepage)
        codepage = codepage or 65001
        local n = K32.MultiByteToWideChar(codepage, 0, s, #s, nil, 0)
        local out = ffi.new('uint16_t[?]', n + 1)
        if n > 0 then K32.MultiByteToWideChar(codepage, 0, s, #s, out, n) end
        out[n] = 0
        return out
    end
    local function utf8(w)
        local n = K32.WideCharToMultiByte(65001, 0, w, -1, nil, 0, nil, nil)
        if n <= 1 then return '' end
        local out = ffi.new('char[?]', n)
        K32.WideCharToMultiByte(65001, 0, w, -1, out, n, nil, nil)
        return ffi.string(out, n - 1)
    end
    CU.wide, CU.utf8 = wide, utf8

    -- COM on the game's thread: once (and never taken down: the game may use it too)
    local com = nil -- 'sta', 'mta' or false
    local function com_up()
        if com ~= nil then return com end
        com = false
        local ok, ole = pcall(ffi.load, 'ole32')
        if not ok then return com end
        pcall(ffi.cdef, 'int32_t __stdcall CoInitializeEx(void*, uint32_t); void __stdcall CoTaskMemFree(void*);')
        CU.ole = ole
        local hr = ole.CoInitializeEx(nil, 2) -- COINIT_APARTMENTTHREADED
        if hr == 0 or hr == 1 then com = 'sta'
        elseif hr == bit.tobit(0x80010106) then com = 'mta' -- (RPC_E_CHANGED_MODE: the thread's own; usable)
        end
        return com
    end

    -- Windows' folder dialog (the game's thread waits in it): the folder, or nil
    function CU.pick_folder()
        local mode = com_up()
        local ok, shell = pcall(ffi.load, 'shell32')
        if not ok or not mode then return nil end
        pcall(ffi.cdef, 'void* __stdcall SHBrowseForFolderW(vr_BROWSEINFOW*); int __stdcall SHGetPathFromIDListW(void*, uint16_t*);')
        local info = ffi.new('vr_BROWSEINFOW')
        local name = ffi.new('uint16_t[260]')
        local title = wide('A folder of music for VanaRadio (.mp3, .ogg, .wav, .bgw)')
        info.owner = K32.GetForegroundWindow()
        info.display = name
        info.title = title
        -- 1 only folders on disk; 0x40 the resizable dialog (an apartment's only); 0x200 no New Folder button
        info.flags = 0x1 + 0x200 + (mode == 'sta' and 0x40 or 0)
        local pidl = shell.SHBrowseForFolderW(info)
        if pidl == nil then return nil end
        local path = ffi.new('uint16_t[1024]')
        local got = shell.SHGetPathFromIDListW(pidl, path)
        CU.ole.CoTaskMemFree(pidl)
        if got == 0 then return nil end
        return utf8(path)
    end

    local function is_dir(path)
        local a = K32.GetFileAttributesW(wide(path))
        return a ~= 0xFFFFFFFF and bit.band(a, 0x10) ~= 0
    end
    CU.is_dir = is_dir

    -- the first bytes of a file (wide path)
    local function head_of(path, n)
        local h = K32.CreateFileW(wide(path), 0x80000000, 3, nil, 3, 0, nil)
        if h == INVALID or h == nil then return nil end
        local buf, got = ffi.new('uint8_t[?]', n), ffi.new('uint32_t[1]')
        local ok = K32.ReadFile(h, buf, n, got, nil)
        K32.CloseHandle(h)
        if ok == 0 then return nil end
        return ffi.string(buf, got[0])
    end

    -- a whole file (wide path) in memory: the buffer and its size, or nil
    pcall(ffi.cdef, 'int __stdcall GetFileSizeEx(void*, int64_t*);')
    local function read_all(path, most)
        local h = K32.CreateFileW(wide(path), 0x80000000, 3, nil, 3, 0, nil)
        if h == INVALID or h == nil then return nil end
        local size = ffi.new('int64_t[1]')
        local n = K32.GetFileSizeEx(h, size) ~= 0 and tonumber(size[0]) or -1
        if n <= 0 or n > (most or 268435456) then
            K32.CloseHandle(h)
            return nil
        end
        local buf, got = ffi.new('uint8_t[?]', n), ffi.new('uint32_t[1]')
        local ok = K32.ReadFile(h, buf, n, got, nil)
        K32.CloseHandle(h)
        if ok == 0 or got[0] ~= n then return nil end
        return buf, n
    end

    -- Sound as the game is given it, written to a .wav: 16-bit stereo at 44.1 kHz, from any number of channels at any rate
    -- (one: on both sides; more than two: the front left and right, as Vorbis orders them)
    local OUT_RATE = 44100
    local function wav_writer(f, rate, channels)
        local w = { bytes = 0 }
        local ratio = rate / OUT_RATE
        local pos = 0                   -- the next output frame's place, in input frames, from the last frame of the piece before
        local last_l, last_r = nil, nil -- that last frame
        local cap = 0
        local out = nil
        local right_of = channels == 1 and 0 or ((channels == 3 or channels >= 5) and 2 or 1)
        local function clip(v)
            v = math.floor(v * 32767 + 0.5)
            if v > 32767 then return 32767 elseif v < -32768 then return -32768 end
            return v
        end
        -- chans[0..channels-1]: count frames of doubles (-1 to 1)
        function w.put(chans, count)
            if count <= 0 then return end
            local L, R = chans[0], chans[right_of]
            local most = math.floor((count + 1) / ratio) + 4
            if most * 2 > cap then
                cap = most * 2
                out = ffi.new('int16_t[?]', cap)
            end
            local n = 0
            if ratio == 1 then
                for k = 0, count - 1 do
                    out[n], out[n + 1] = clip(L[k]), clip(R[k])
                    n = n + 2
                end
            else
                if last_l == nil then last_l, last_r = L[0], R[0] end
                -- frame -1 is the last of the piece before
                while pos < count - 1 do
                    local i = math.floor(pos)
                    local t = pos - i
                    local l0, r0
                    if i < 0 then l0, r0 = last_l, last_r else l0, r0 = L[i], R[i] end
                    out[n] = clip(l0 + (L[i + 1] - l0) * t)
                    out[n + 1] = clip(r0 + (R[i + 1] - r0) * t)
                    n = n + 2
                    pos = pos + ratio
                end
                pos = pos - count
                last_l, last_r = L[count - 1], R[count - 1]
            end
            if n > 0 then
                f:write(ffi.string(out, n * 2))
                w.bytes = w.bytes + n * 2
            end
        end
        return w
    end
    CU.wav_writer = wav_writer

    -- An .ogg (Ogg Vorbis: Windows reads none) turned into a .wav by vorbis.lua, a little at a time
    local VORBIS = nil
    local function ogg_decoder(src, dest)
        VORBIS = VORBIS or require('vorbis')
        local buf, size = read_all(src)
        if buf == nil then return nil, 'Can\'t read it' end
        local d, why = VORBIS.open(buf, size)
        if d == nil then return nil, why end
        local f = io.open(dest, 'wb')
        if f == nil then return nil, 'Can\'t write ' .. dest end
        f:write(CU.wav_header(2, OUT_RATE, 0))
        local w = wav_writer(f, d.rate, d.channels)
        local work = { length = nil }
        local keep = buf -- (the file stays in memory while it's read)
        function work.step(until_at)
            local done = d.step(until_at, C.U.clock, w.put)
            work.done_share = d.frames / d.rate
            if not done then return false end
            f:seek('set', 0)
            f:write(CU.wav_header(2, OUT_RATE, w.bytes))
            work.close()
            work.length = math.floor(w.bytes / (OUT_RATE * 4) + 0.5)
            if w.bytes == 0 then return true, 'No sound in it' end
            return true
        end
        function work.close()
            if f then f:close() f = nil end
            keep = nil
        end
        return work
    end
    -- an .ogg's length, from its last page
    local function ogg_length(path)
        VORBIS = VORBIS or require('vorbis')
        local buf, size = read_all(path)
        if buf == nil then return nil end
        local d = VORBIS.open(buf, size)
        return d and d.total and math.floor(d.total / d.rate + 0.5) or nil
    end

    -- Media Foundation, once: nil and why when it isn't there (Wine without it, a stripped Windows)
    local MF = nil
    local function guid(s)
        local g = ffi.new('vr_GUID')
        local a, b, c, d, e = s:match('^(%x+)%-(%x+)%-(%x+)%-(%x+)%-(%x+)$')
        g.d1, g.d2, g.d3 = tonumber(a, 16), tonumber(b, 16), tonumber(c, 16)
        local tail = d .. e
        for i = 0, 7 do g.d4[i] = tonumber(tail:sub(i * 2 + 1, i * 2 + 2), 16) end
        return g
    end
    local function mf()
        if MF ~= nil then return MF or nil, CU.mf_why end
        MF = false
        if not com_up() then CU.mf_why = 'Windows\' COM isn\'t there' return nil, CU.mf_why end
        local ok1, plat = pcall(ffi.load, 'mfplat')
        local ok2, rw = pcall(ffi.load, 'mfreadwrite')
        if not ok1 or not ok2 then CU.mf_why = 'Windows\' Media Foundation isn\'t there' return nil, CU.mf_why end
        pcall(ffi.cdef, [[
            int32_t __stdcall MFStartup(uint32_t, uint32_t);
            int32_t __stdcall MFCreateMediaType(void**);
            int32_t __stdcall MFCreateSourceReaderFromURL(const uint16_t*, void*, void**);
        ]])
        local hr = plat.MFStartup(0x00020070, 0)
        if hr < 0 then CU.mf_why = 'Media Foundation didn\'t start (' .. bit.tohex(hr) .. ')' return nil, CU.mf_why end
        MF = {
            plat = plat, rw = rw,
            MAJOR = guid('48eba18e-f8c9-4687-bf11-0a74c9f96a8f'), SUBTYPE = guid('f7e34c9a-42e8-4714-b74b-cb29d72c35e5'),
            AUDIO = guid('73647561-0000-0010-8000-00aa00389b71'), PCM = guid('00000001-0000-0010-8000-00aa00389b71'),
            CHANNELS = guid('37e48bf5-645e-4c5b-89de-ada9e29b696a'), RATE = guid('5faeeae7-0290-4c31-9e8a-c534f68d9dba'),
            BITS = guid('f2deb57f-40fa-4764-aa33-ed4f2d1ff669'), ALIGN = guid('322de230-9eeb-43bd-ab7a-ff412251541d'),
            BYTES = guid('1aab75c8-cfef-451c-ab95-ac034b8e1731'), DURATION = guid('6c990d33-bb8e-477a-8598-0d5d96fcd88a'),
        }
        return MF
    end

    -- a COM method: the object's vtable entry i, as the type given
    local SIG = {
        release = ffi.typeof('uint32_t (__stdcall *)(void*)'),
        set_guid = ffi.typeof('int32_t (__stdcall *)(void*, const vr_GUID*, const vr_GUID*)'),
        set_u32 = ffi.typeof('int32_t (__stdcall *)(void*, const vr_GUID*, uint32_t)'),
        get_u32 = ffi.typeof('int32_t (__stdcall *)(void*, const vr_GUID*, uint32_t*)'),
        select = ffi.typeof('int32_t (__stdcall *)(void*, uint32_t, int32_t)'),
        get_type = ffi.typeof('int32_t (__stdcall *)(void*, uint32_t, void**)'),
        set_type = ffi.typeof('int32_t (__stdcall *)(void*, uint32_t, uint32_t*, void*)'),
        read = ffi.typeof('int32_t (__stdcall *)(void*, uint32_t, uint32_t, uint32_t*, uint32_t*, int64_t*, void**)'),
        attribute = ffi.typeof('int32_t (__stdcall *)(void*, uint32_t, const vr_GUID*, vr_PROPVARIANT*)'),
        contiguous = ffi.typeof('int32_t (__stdcall *)(void*, void**)'),
        lock = ffi.typeof('int32_t (__stdcall *)(void*, uint8_t**, uint32_t*, uint32_t*)'),
        unlock = ffi.typeof('int32_t (__stdcall *)(void*)'),
    }
    local function method(obj, i, sig) return ffi.cast(SIG[sig], ffi.cast('void***', obj)[0][i]) end
    local function release(obj) if obj ~= nil then method(obj, 2, 'release')(obj) end end
    -- (IMFAttributes: GetUINT32 7, SetUINT32 21, SetGUID 24. IMFSourceReader: SetStreamSelection 4, GetCurrentMediaType 6,
    -- SetCurrentMediaType 7, ReadSample 9, GetPresentationAttribute 12. IMFSample: ConvertToContiguousBuffer 41.
    -- IMFMediaBuffer: Lock 3, Unlock 4.)
    local AUDIO, ALL, SOURCE = 0xFFFFFFFD, 0xFFFFFFFE, 0xFFFFFFFF

    local function open_reader(path)
        local m, why = mf()
        if not m then return nil, why end
        local out = ffi.new('void*[1]')
        local hr = m.rw.MFCreateSourceReaderFromURL(wide(path), nil, out)
        if hr < 0 or out[0] == nil then return nil, 'Windows can\'t read it (' .. bit.tohex(hr) .. ')' end
        return out[0]
    end

    -- the length of a file Media Foundation reads, in seconds (nil: it can't be told)
    local function mf_length(path)
        local reader = open_reader(path)
        if reader == nil then return nil end
        local pv = ffi.new('vr_PROPVARIANT')
        local hr = method(reader, 12, 'attribute')(reader, SOURCE, MF.DURATION, pv)
        release(reader)
        if hr < 0 or pv.vt ~= 21 then return nil end -- VT_UI8, in 100 ns
        return math.floor((pv.hi * 4294967296 + pv.lo) / 1e7 + 0.5)
    end

    -- A file turned into a 16-bit .wav, a little at a time: { step = function () -> done, why }
    local function wav_header(channels, rate, bytes)
        local function u32(n) return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256) end
        local function u16(n) return string.char(n % 256, math.floor(n / 256) % 256) end
        local align = channels * 2
        return 'RIFF' .. u32(36 + bytes) .. 'WAVE' .. 'fmt ' .. u32(16) .. u16(1) .. u16(channels) .. u32(rate) .. u32(rate * align)
            .. u16(align) .. u16(16) .. 'data' .. u32(bytes)
    end
    CU.wav_header = wav_header

    local function decoder(src, dest)
        local reader, why = open_reader(src)
        if reader == nil then return nil, why end
        local m = MF
        local function fail(text)
            release(reader)
            reader = nil
            return nil, text
        end
        method(reader, 4, 'select')(reader, ALL, 0)
        method(reader, 4, 'select')(reader, AUDIO, 1)
        -- 16-bit stereo at 44.1 kHz (the game's own rate), or 16-bit as the file has it where Windows won't change the rest
        local function ask(full)
            local t = ffi.new('void*[1]')
            if m.plat.MFCreateMediaType(t) < 0 then return -1 end
            local mt = t[0]
            method(mt, 24, 'set_guid')(mt, m.MAJOR, m.AUDIO)
            method(mt, 24, 'set_guid')(mt, m.SUBTYPE, m.PCM)
            method(mt, 21, 'set_u32')(mt, m.BITS, 16)
            if full then
                method(mt, 21, 'set_u32')(mt, m.CHANNELS, 2)
                method(mt, 21, 'set_u32')(mt, m.RATE, 44100)
                method(mt, 21, 'set_u32')(mt, m.ALIGN, 4)
                method(mt, 21, 'set_u32')(mt, m.BYTES, 176400)
            end
            local hr = method(reader, 7, 'set_type')(reader, AUDIO, nil, mt)
            release(mt)
            return hr
        end
        if ask(true) < 0 and ask(false) < 0 then return fail('Windows can\'t turn it into sound') end
        local t = ffi.new('void*[1]')
        if method(reader, 6, 'get_type')(reader, AUDIO, t) < 0 then return fail('Windows can\'t turn it into sound') end
        local v = ffi.new('uint32_t[1]')
        local function get(g) v[0] = 0 method(t[0], 7, 'get_u32')(t[0], g, v) return v[0] end
        local channels, rate, bits = get(m.CHANNELS), get(m.RATE), get(m.BITS)
        release(t[0])
        if bits ~= 16 or channels < 1 or channels > 2 or rate < 8000 then return fail(('Not a sound the game plays (%d ch, %d Hz, %d bit)'):format(channels, rate, bits)) end
        local f = io.open(dest, 'wb')
        if f == nil then return fail('Can\'t write ' .. dest) end
        f:write(wav_header(channels, rate, 0))
        local bytes = 0
        local index, flags, stamp, sample = ffi.new('uint32_t[1]'), ffi.new('uint32_t[1]'), ffi.new('int64_t[1]'), ffi.new('void*[1]')
        local buffer, ptr, len = ffi.new('void*[1]'), ffi.new('uint8_t*[1]'), ffi.new('uint32_t[1]')
        local work = { channels = channels, rate = rate }
        function work.step(until_at)
            while C.U.clock() < until_at do
                sample[0] = nil
                local hr = method(reader, 9, 'read')(reader, AUDIO, 0, index, flags, stamp, sample)
                if hr < 0 or bit.band(flags[0], 1) ~= 0 then
                    if sample[0] ~= nil then release(sample[0]) end
                    work.close()
                    return true, 'Windows stopped reading it part way'
                end
                local s = sample[0]
                if s ~= nil then
                    if method(s, 41, 'contiguous')(s, buffer) >= 0 then
                        local b = buffer[0]
                        if method(b, 3, 'lock')(b, ptr, nil, len) >= 0 then
                            f:write(ffi.string(ptr[0], len[0]))
                            bytes = bytes + len[0]
                            method(b, 4, 'unlock')(b)
                        end
                        release(b)
                    end
                    release(s)
                end
                if bit.band(flags[0], 2) ~= 0 then -- the end
                    f:seek('set', 0)
                    f:write(wav_header(channels, rate, bytes))
                    work.close()
                    work.length = math.floor(bytes / (rate * channels * 2) + 0.5)
                    if bytes == 0 then return true, 'No sound in it' end
                    return true
                end
            end
            work.done_share = tonumber(stamp[0]) / 1e7
            return false
        end
        function work.close()
            if f then f:close() f = nil end
            if reader then release(reader) reader = nil end
        end
        return work
    end

    ---------------------------------------------------------------------------
    -- The folders
    ---------------------------------------------------------------------------

    local function ext_of(name) return (name:match('%.([^%.\\]+)$') or ''):lower() end
    local function key_of(path) return path:lower():gsub('/', '\\'):gsub('\\+$', '') end
    local function stamp_of(size, mtime) return tostring(size) .. ':' .. tostring(mtime) end

    -- the folder's files of music, by their path under it: { rel, dir (its folder under the folder, '' the folder itself),
    -- name, ext, size, mtime }
    local function list_files(root)
        local out, data = {}, ffi.new('vr_FINDW')
        local function walk(rel, depth)
            if #out >= MOST then return end
            local base = rel == '' and root or (root .. '\\' .. rel)
            local h = K32.FindFirstFileW(wide(base .. '\\*'), data)
            if h == INVALID or h == nil then return end
            local dirs = {}
            repeat
                local name = utf8(data.name)
                local a = data.attrs
                -- (hidden and system ones, and links that may go round in a circle, left out)
                if name ~= '.' and name ~= '..' and bit.band(a, 0x406) == 0 then
                    local sub = rel == '' and name or (rel .. '\\' .. name)
                    if bit.band(a, 0x10) ~= 0 then
                        if depth < DEPTH then dirs[#dirs + 1] = sub end
                    elseif EXT[ext_of(name)] and #out < MOST then
                        out[#out + 1] = { rel = sub, dir = rel, name = name, ext = ext_of(name),
                            size = data.size_hi * 4294967296 + data.size_lo, mtime = data.wt[1] * 4294967296 + data.wt[0] }
                    end
                end
            until K32.FindNextFileW(h, data) == 0
            K32.FindClose(h)
            table.sort(dirs, function (a, b) return a:lower() < b:lower() end)
            for _, d in ipairs(dirs) do walk(d, depth + 1) end
        end
        walk('', 0)
        return out
    end

    local function folder_of(path)
        local key = key_of(path)
        for _, f in ipairs(store.data.folders) do
            if key_of(f.path) == key then return f end
        end
        return nil
    end
    local function cache_dir(f) return ROOT .. '\\' .. f.id end
    local function cache_file(f, n) return ('%s\\music%03d.bgw'):format(cache_dir(f), n) end
    CU.cache_file = cache_file

    -- what is known of each folder's files: f.tracks[key] = { n, len, made (the stamp of the file made from), bytes }
    local found = {} -- folder key -> its files, as last looked at
    local by_song = {} -- song -> { f, file, t }

    -- The songs, from what was found (no looking at the disk but for the made files): SONGS, the groups, the tree
    function CU.rebuild()
        for id, s in pairs(C.SONGS) do if s.custom then C.SONGS[id] = nil end end
        by_song = {}
        CU.list, CU.tree = {}, {}
        for _, f in ipairs(store.data.folders) do
            if not f.off then
                local files = found[key_of(f.path)] or {}
                local pack = 'custom:' .. f.id
                local album = f.path:match('([^\\]+)$') or f.path
                local subs, counts, used, next_n = {}, {}, {}, 1
                for _, t in pairs(f.tracks) do used[t.n] = true end
                local node = { path = f.path, id = pack, sub = pack .. ':', name = album, dirs = {}, songs = {}, f = f, count = 0 }
                local nodes = { [''] = node }
                local function node_for(dir)
                    if nodes[dir] then return nodes[dir] end
                    local parent = node_for(dir:match('^(.*)\\[^\\]+$') or '')
                    local n = { id = pack .. ':' .. dir:lower(), sub = pack .. ':' .. dir:lower(), name = dir:match('([^\\]+)$'), rel = dir, dirs = {}, songs = {}, count = 0 }
                    parent.dirs[#parent.dirs + 1] = n
                    nodes[dir] = n
                    return n
                end
                for _, file in ipairs(files) do
                    local key = file.rel:lower()
                    local t = f.tracks[key]
                    if t == nil then
                        while used[next_n] do next_n = next_n + 1 end
                        if next_n <= MOST then
                            t = { n = next_n }
                            used[next_n] = true
                            f.tracks[key] = t
                            CU.dirty = true
                        end
                    end
                    if t then
                        local id = f.id * 1024 + t.n
                        local sub = pack .. ':' .. file.dir:lower()
                        local stamp = stamp_of(file.size, file.mtime)
                        local ready = t.made == stamp and vana.fs.exists(cache_file(f, t.n))
                        C.SONGS[id] = { (file.name:gsub('%.[^%.]+$', '')), sub, t.len or 0, dir = cache_dir(f), pack = pack, custom = true,
                            ready = ready, src = f.path .. '\\' .. file.rel, ext = file.ext, stamp = stamp, folder = file.dir }
                        by_song[id] = { f = f, file = file, t = t }
                        counts[sub] = (counts[sub] or 0) + 1
                        local n = node_for(file.dir)
                        n.songs[#n.songs + 1] = id
                        local up = file.dir
                        while true do
                            nodes[up].count = nodes[up].count + 1
                            if up == '' then break end
                            up = up:match('^(.*)\\[^\\]+$') or ''
                        end
                    end
                end
                -- the groups: the folder, and each folder under it with songs in it, in the tree's order
                local function add_subs(n, depth)
                    if counts[n.sub] then
                        subs[#subs + 1] = { id = n.sub, name = n.rel and n.rel:gsub('\\', ' / ') or album, full = album .. (n.rel and (': ' .. n.rel:gsub('\\', ' / ')) or ''),
                            count = counts[n.sub], root = n.rel == nil }
                    end
                    table.sort(n.dirs, function (a, b) return a.name:lower() < b.name:lower() end)
                    table.sort(n.songs, function (a, b) return C.SONGS[a][1]:lower() < C.SONGS[b][1]:lower() end)
                    for _, d in ipairs(n.dirs) do add_subs(d, depth + 1) end
                end
                add_subs(node, 0)
                node.missing = files.missing
                CU.tree[#CU.tree + 1] = node
                CU.list[#CU.list + 1] = { id = pack, name = 'Custom: ' .. album, album = album, count = node.count, subs = subs, custom = true }
            end
        end
        if CU.dirty then
            CU.dirty = nil
            store:save()
        end
        C.E.songs_changed()
        if C.K.merge then C.K.merge() end
        C.rev = C.rev + 1
        CU.want_used()
    end

    -- Looks at a folder's files again (all of them with none given)
    function CU.rescan(f)
        if f == nil then CU.failed = {} end
        for _, g in ipairs(store.data.folders) do
            if not g.off and (f == nil or f == g) then
                local files = is_dir(g.path) and list_files(g.path) or { missing = true }
                found[key_of(g.path)] = files
            end
        end
        CU.rebuild()
    end

    -- A folder added: its number (with Pivot's, packs.lua) and its songs. true, or nil and why.
    function CU.add(path)
        path = tostring(path or ''):gsub('^%s+', ''):gsub('%s+$', ''):gsub('^"(.*)"$', '%1'):gsub('/', '\\'):gsub('\\+$', '')
        if path:match('^%a:$') then path = path .. '\\' end
        if path == '' then return nil, 'No folder given' end
        if not is_dir(path) then return nil, 'No such folder: ' .. path end
        local f = folder_of(path)
        if f and not f.off then return nil, 'That folder is there already' end
        if f == nil then
            local id = C.K.number_of('custom:' .. key_of(path))
            if id == nil then return nil, 'Too many folders: remove one first' end
            f = { path = path, id = id, tracks = {} }
            store.data.folders[#store.data.folders + 1] = f
        end
        f.off, f.path = nil, path
        store.data.open[('custom:' .. f.id)] = true
        store:save()
        vana.fs.create_dir(cache_dir(f))
        CU.rescan(f)
        local n = 0
        for _, node in ipairs(CU.tree) do if node.f == f then n = node.count end end
        return true, n
    end

    -- A folder taken out: its songs and the files made from them. (Its number and its songs' are kept, so that adding it
    -- again brings back the swaps and playlists that had them.)
    function CU.remove(f)
        f.off = true
        for _, t in pairs(f.tracks) do
            os.remove(cache_file(f, t.n))
            t.made, t.bytes = nil, nil
        end
        store:save()
        CU.cancel_folder(f)
        CU.rebuild()
    end

    -- the songs the player's choices use (song -> true): the swaps, the radio's song, the favourites and the playlists'.
    -- (want_used makes these ready again at every save, so a clear keeps them.)
    -- Also the same songs as a list, in that order (the swaps' first).
    function CU.used()
        local c, set, list = C.cfg, {}, {}
        local function use(song)
            if type(song) == 'number' and song >= 1024 and not set[song] then set[song] = true list[#list + 1] = song end
        end
        for _, r in ipairs(c.rows or {}) do
            use(r.day) use(r.night) use(r.solo) use(r.party) use(r.mount) use(r.song)
        end
        use(c.radio and c.radio.song)
        for id in pairs(c.favs or {}) do use(id) end
        for _, p in ipairs(c.playlists or {}) do for _, id in ipairs(p.songs or {}) do use(id) end end
        return set, list
    end

    -- the made files nothing uses, with what they hold: f, t, id (the song playing or heard is kept too)
    local function unused()
        local used, out = CU.used(), {}
        local playing = C.PL.where and C.PL.where()
        if playing and playing.song then used[playing.song] = true end
        if C.E and C.E.preview then used[C.E.preview] = true end
        for _, f in ipairs(store.data.folders) do
            for _, t in pairs(f.tracks) do
                local id = f.id * 1024 + t.n
                if t.made and not used[id] then out[#out + 1] = { f = f, t = t, id = id } end
            end
        end
        return out
    end

    -- Clear Cache: the made files of songs nothing uses deleted (they're made again when next played)
    function CU.clear()
        for _, u in ipairs(unused()) do
            os.remove(cache_file(u.f, u.t.n))
            u.t.made, u.t.bytes = nil, nil
        end
        store:save()
        CU.rebuild()
    end

    -- how much the files made ready take up (bytes), and how many; then how much of it Clear Cache would free, and how many
    function CU.usage()
        local bytes, n = 0, 0
        for _, f in ipairs(store.data.folders) do
            for _, t in pairs(f.tracks) do
                if t.made and t.bytes then bytes, n = bytes + t.bytes, n + 1 end
            end
        end
        local free, fn = 0, 0
        for _, u in ipairs(unused()) do free, fn = free + (u.t.bytes or 0), fn + 1 end
        return bytes, n, free, fn
    end

    function CU.is_open(id) return store.data.open[id] == true end
    function CU.toggle_open(id)
        store.data.open[id] = not store.data.open[id] or nil
        store:save()
        C.rev = C.rev + 1
    end

    ---------------------------------------------------------------------------
    -- Making songs ready
    ---------------------------------------------------------------------------

    local queue = {}       -- songs to make ready, the first next
    local job = nil        -- the one under way: { song, work (a decoder) }
    local action = nil     -- what waits for a song: { song, fn }
    CU.failed = {}         -- song -> why it can't be

    local function queued(song)
        if job and job.song == song then return true end
        for _, q in ipairs(queue) do if q == song then return true end end
        return false
    end

    -- the song is wanted: made ready (first, when `first`); `fn` is done once it is (one at a time: the newest wins)
    function CU.need(song, fn)
        local s = C.SONGS[song]
        if s == nil or not s.custom then return end
        if fn then action = { song = song, fn = fn } end
        if s.ready then
            if fn then action = nil pcall(fn) end
            return
        end
        if CU.failed[song] then
            if fn then
                action = nil
                if C.st.open then C.U.toast('warn', 'Can\'t play ' .. s[1], CU.failed[song], 6, 'triangle-exclamation') end
            end
            return
        end
        if not queued(song) then
            table.insert(queue, fn and 1 or #queue + 1, song)
        elseif fn then
            for i, q in ipairs(queue) do if q == song then table.remove(queue, i) table.insert(queue, 1, song) break end end
        end
    end

    -- every custom song the player's choices use, made ready
    function CU.want_used()
        local _, list = CU.used()
        for _, song in ipairs(list) do
            local s = C.SONGS[song]
            if s and s.custom and not s.ready then CU.need(song) end
        end
    end

    function CU.cancel_folder(f)
        local keep = {}
        for _, q in ipairs(queue) do
            local b = by_song[q]
            if not (b and b.f == f) then keep[#keep + 1] = q end
        end
        queue = keep
        if job and by_song[job.song] and by_song[job.song].f == f then
            if job.work then job.work.close() end
            job = nil
        end
    end

    -- how a song is getting on: 'ready', 'busy' (and the share done), 'queued', 'failed' (and why), or 'not'
    function CU.state(song)
        local s = C.SONGS[song]
        if s == nil or not s.custom then return nil end
        if s.ready then return 'ready' end
        if CU.failed[song] then return 'failed', CU.failed[song] end
        if job and job.song == song then
            local len = s[3] or 0
            return 'busy', (job.work and job.work.done_share and len > 0) and math.min(0.99, job.work.done_share / len) or 0
        end
        for _, q in ipairs(queue) do if q == song then return 'queued' end end
        return 'not'
    end
    function CU.busy() return job ~= nil or #queue > 0 end
    function CU.working_on() return job and job.song end
    function CU.waiting() return #queue + (job and 1 or 0) end

    -- what the songs list says beside one of these songs
    function CU.note(song)
        local state, more = CU.state(song)
        if state == 'busy' then return ('Getting ready %d%%'):format(math.floor((more or 0) * 100)) end
        if state == 'queued' then return 'Waiting to get ready' end
        if state == 'failed' then return 'Can\'t be played' end
        return nil
    end

    local function finish(song, why, length)
        local b, s = by_song[song], C.SONGS[song]
        job = nil
        if b == nil or s == nil then return end
        local part = cache_file(b.f, b.t.n) .. '.part'
        if why then
            os.remove(part)
            CU.failed[song] = why
            C.fail('custom ' .. s.src, why)
            if action and action.song == song then
                action = nil
                if C.st.open then C.U.toast('warn', 'Can\'t play ' .. s[1], why, 6, 'triangle-exclamation') end
            end
            C.rev = C.rev + 1
            return
        end
        local final = cache_file(b.f, b.t.n)
        os.remove(final)
        local ok = os.rename(part, final)
        if not ok then
            CU.failed[song] = 'Can\'t write ' .. final
            C.rev = C.rev + 1
            return
        end
        local f = io.open(final, 'rb')
        local size = f and f:seek('end') or 0
        if f then f:close() end
        if length == nil then
            f = io.open(final, 'rb')
            local head = f and f:read(0x30) or ''
            if f then f:close() end
            length = C.K.length(head, size)
        end
        b.t.made, b.t.bytes, b.t.len = s.stamp, size, length or b.t.len
        s.ready, s[3] = true, length or s[3]
        store:save()
        C.E.songs_changed()
        C.rev = C.rev + 1
        if action and action.song == song then
            local fn = action.fn
            action = nil
            pcall(fn)
        end
        pcall(C.E.apply)
    end

    -- a .bgw, or a plain 16-bit .wav the game plays as it is: copied. nil when it needs Media Foundation.
    local function plain(s)
        if s.ext == 'bgw' then return true end
        if s.ext ~= 'wav' then return false end
        local head = head_of(s.src, 44)
        if head == nil or #head < 44 or head:sub(1, 4) ~= 'RIFF' or head:sub(9, 16) ~= 'WAVEfmt ' or head:sub(37, 40) ~= 'data' then return false end
        local tag, channels, bits = head:byte(21) + head:byte(22) * 256, head:byte(23), head:byte(35)
        local rate = head:byte(25) + head:byte(26) * 256 + head:byte(27) * 65536
        return tag == 1 and bits == 16 and channels == 2 and rate == 44100
    end

    local function start(song)
        local b, s = by_song[song], C.SONGS[song]
        if b == nil or s == nil or s.ready then return nil end
        vana.fs.create_dir(cache_dir(b.f))
        local part = cache_file(b.f, b.t.n) .. '.part'
        if plain(s) then
            local okc = K32.CopyFileW(wide(s.src), wide(part, 0), 0)
            if okc == 0 then return finish(song, 'Can\'t copy it') end
            if s.ext == 'bgw' then
                local f = io.open(part, 'rb')
                local head = f and f:read(0x30) or ''
                if f then f:close() end
                if head:sub(1, 9) ~= 'BGMStream' and head:sub(1, 4) ~= 'RIFF' then return finish(song, 'Not a .bgw of the game\'s') end
            end
            return finish(song, nil)
        end
        local work, why
        if s.ext == 'ogg' or s.ext == 'oga' then work, why = ogg_decoder(s.src, part)
        else work, why = decoder(s.src, part) end
        if work == nil then return finish(song, why) end
        job.work = work
    end

    -- the lengths of songs not made ready yet, read a few at a time: { song, ... }
    local lengths = {}
    local function next_length()
        for id, b in pairs(by_song) do
            if b.t.len == nil and not b.t.no_len then return id end
        end
        return nil
    end
    local function measure(song)
        local b, s = by_song[song], C.SONGS[song]
        local len = nil
        if s.ext == 'bgw' or s.ext == 'wav' then
            local head = head_of(s.src, 0x30)
            if head then len = C.K.length(head, b.file.size) end
        end
        if len == nil and (s.ext == 'ogg' or s.ext == 'oga') then len = ogg_length(s.src)
        elseif len == nil and s.ext ~= 'bgw' then len = mf_length(s.src) end
        if len and len > 0 then
            b.t.len, s[3] = len, len
            lengths.dirty = true
        else
            b.t.no_len = true
        end
    end

    -- every frame
    function CU.frame()
        if not CU.ok then return end
        local until_at = C.U.clock() + BUDGET
        if job == nil and #queue > 0 then
            job = { song = table.remove(queue, 1), why = 'need' }
            local ok, err = pcall(start, job.song)
            if not ok then finish(job.song, tostring(err)) end
            return
        end
        if job and job.work then
            local ok, done, why = pcall(job.work.step, until_at)
            if not ok then
                job.work.close()
                return finish(job.song, tostring(done))
            end
            if done then
                local length = job.work.length
                return finish(job.song, why, length)
            end
            return
        end
        if job then job = nil return end
        -- nothing to make: a length or two, while the window is open
        if C.st.open then
            local id = next_length()
            if id then
                pcall(measure, id)
                if not next_length() or lengths.dirty and C.U.clock() - (lengths.at or 0) > 2 then
                    lengths.dirty, lengths.at = nil, C.U.clock()
                    store:save()
                    C.E.songs_changed()
                    C.rev = C.rev + 1
                end
            end
        end
    end

    function CU.release()
        if job and job.work then pcall(job.work.close) end
        if job then
            local b = by_song[job.song]
            if b then os.remove(cache_file(b.f, b.t.n) .. '.part') end
        end
        job, queue = nil, {}
    end

    -- at load (once the game's music folders are known): the folders looked at
    function CU.start()
        CU.ok = C.PL.packs_ok
        if not CU.ok then
            CU.why = 'This FFXiMain.dll\'s music folders weren\'t found, so songs of your own can\'t be played'
            return
        end
        vana.fs.create_dir(ROOT)
        CU.rescan()
    end

    return CU
end
