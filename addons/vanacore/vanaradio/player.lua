-- The game's music as it plays: how far through a song it is, going to another place in it, starting it again, and letting
-- it open a song of a Pivot folder's (packs.lua). All found by the game's own code; what isn't found isn't offered.
--
-- A pack's song has a number of its own: the file's (music108.bgw: 108) and 1024 for each pack before it. The game tells
-- two songs apart by the whole number and names the file by the low ten bits, looking for it in a list of sixteen folders.
-- So while it changes over to a pack's song, and only then, the first of those folders is the pack's.
return function (C)
    local bit = require('bit')
    local ffi = require('ffi')
    local mem = vana.memory
    local PL = { seek_ok = false, packs_ok = false }
    local A = {} -- what was found

    local function find(pattern)
        local ok, at = pcall(mem.find, 'FFXiMain.dll', 0, pattern)
        return ok and at ~= nil and at ~= 0 and at or nil
    end

    function PL.find()
        local base, size = mem.module('FFXiMain.dll')
        local function inside(address) return base ~= nil and address >= base and address + 16 <= base + size end
        local function global(at, offset)
            local address = at and mem.read_uint32(at + offset) or 0
            return inside(address) and address or nil
        end
        -- mov ecx,[the music]; mov eax,[ecx+94h] (its song's own id); kept as where to go on from
        A.music = global(find('8B 0D ?? ?? ?? ?? 8B 81 94 00 00 00 85 C0 7C 16 3D 00 04 00 00 7D 0F 8B 15'), 2)
        -- a song started at once (__cdecl, the song): a change under way dropped, the song asked for set, and opened
        local now = find('8B 0D ?? ?? ?? ?? 85 C9 74 11 8B 01 6A 01 FF 50 18 C7 05 ?? ?? ?? ?? 00 00 00 00 A1 ?? ?? ?? ?? 56 8B 74 24 08 57 3B C6 74 13')
        A.asked = global(now, 28) -- the song asked for; the one opened is the dword before it
        A.change = global(now, 2)  -- the change under way
        if now then A.play = ffi.cast('void (__cdecl *)(int32_t)', now) end
        -- the music stopped (__stdcall, a song or -1): the sound thread's command 6
        local stop = find('8B 44 24 04 8B 0D ?? ?? ?? ?? 6A 00 6A 00 6A 00 6A 00 6A 00 6A 00 50 6A 06 E8 ?? ?? ?? ?? C2 04 00')
        if stop then A.stop = ffi.cast('void (__stdcall *)(int32_t)', stop) end
        -- where the next song starts (a float, its share of the song; 0 the beginning, and 0 again once used)
        A.from = global(find('D9 05 ?? ?? ?? ?? D8 1D ?? ?? ?? ?? DF E0 25 00 41 00 00 75 2A DB 43 18 D8 0D'), 2)
        -- the folders songs are looked for in: sixteen names of 108h bytes, 4 into what this points at
        -- the places songs were left at, to go on from when they're heard again: mov edx,[the table]; mov eax,[edx+song*4]
        A.left = global(find('8B 15 ?? ?? ?? ?? 8B 04 82 89 85 98 00 00 00 89 85 88 00 00 00 89 85 B0 00 00 00'), 2)
        A.folders = global(find('A1 ?? ?? ?? ?? 83 EC 40 53 8D 58 04 55 56 80 3B 00 0F 84 ?? ?? ?? ?? 8B 74 24 50 68 04 01 00 00 81 E6 FF 03 00 00'), 1)
        PL.seek_ok = A.music ~= nil and A.asked ~= nil and A.play ~= nil and A.stop ~= nil and A.from ~= nil
        PL.packs_ok = A.asked ~= nil and A.folders ~= nil and PL.first_folder() ~= nil
        if PL.packs_ok then PL.put(nil) end
    end

    -- What is playing: { song (nil while it changes over), playing, at, length (seconds) }, or nil when it can't be told.
    local w = {}
    function PL.where()
        if A.music == nil or A.asked == nil then return nil end
        local m = mem.read_uint32(A.music)
        if m == 0 then return nil end
        local asked, opened = mem.read_int32(A.asked), mem.read_int32(A.asked - 4)
        w.song = (asked == opened and asked >= 0) and asked or nil
        w.playing = mem.read_uint32(m + 4) ~= 0 and mem.read_int32(m + 0x94) >= 0
        -- the file's header, from m+8: its blocks, its rate (two halves), a block's samples (0: the blocks are samples)
        local rate = bit.tobit(mem.read_int32(m + 0x28) + mem.read_int32(m + 0x2C))
        local unit = math.max(1, mem.read_uint8(m + 0x37))
        if rate < 4000 or rate > 200000 then return nil end
        w.at = math.max(0, mem.read_int32(m + 0x98)) * unit / rate
        w.length = math.max(0, mem.read_int32(m + 0x20)) * unit / rate
        return w
    end

    -------------------------------------------------------------------------------
    -- A pack's folder in the first place, while a song of its is opened
    -------------------------------------------------------------------------------

    local FOLDER = 0x108
    local function folders() return mem.read_uint32(A.folders) + 4 end
    -- the game's own first folder, worked out from its second (so it is right whatever is in the first now)
    function PL.first_folder()
        local at = mem.read_uint32(A.folders)
        if at == 0 then return nil end
        local second = mem.read_string(at + 4 + FOLDER, 260)
        local start = second and second:match('^(.+\\)sound2\\win\\music\\data$')
        return start and (start .. 'sound\\win\\music\\data') or nil
    end
    local put = nil -- the pack's folder there now
    function PL.put(dir)
        if not A.folders or dir == put and dir ~= nil then return end
        local own = PL.first_folder()
        if own == nil then return end
        local wanted = dir or own
        if #wanted > 240 then return end
        if mem.read_string(folders(), 260) ~= wanted then mem.write_string(folders(), wanted) end
        put = dir
    end

    -------------------------------------------------------------------------------
    -- Where a song starts
    -------------------------------------------------------------------------------

    -- The game keeps where each song was left and goes on from there when it comes back, as the zone's music does after a
    -- battle. It files that under the id inside the song's file (14h of its header), as the song stops: after the next one
    -- was asked for. Pivot folders' files often have one id between them, so a song that stops leaves its place to the next.
    -- So where a song starts is set here (A.from, which the game takes over the place it kept) while the game changes over:
    --   a song picked to play   its beginning
    --   a song with another's id in its file   where it was left itself since the zone-in, or its beginning
    --   any other               the game's own doing
    local START = 0.000001 -- (the beginning: none at all is "not set")
    local want = nil       -- the song picked: { song, seen (the game was changing to it), opened (when) }
    local mine = nil       -- what was set here: { song, share, opened }
    local ids = {}         -- song -> the id inside its file (false: can't be told)
    local places = {}      -- song -> the share of it it was left at
    local settled = { song = nil, at = 0 }

    local function clear_left(id)
        local at = A.left and mem.read_uint32(A.left) or 0
        if at ~= 0 and id and id >= 0 and id < 1024 then mem.write_int32(at + id * 4, 0) end
    end
    -- the id inside a song's file: a Pivot folder's is read, the game's own is seen once the song plays
    local function file_id(song)
        if ids[song] == nil then
            local s = C.SONGS[song]
            if s == nil or s.dir == nil then return nil end
            ids[song] = false
            local f = io.open(('%s\\music%03d.bgw'):format(s.dir, bit.band(song, 0x3FF)), 'rb')
            if f then
                local head = f:read(0x18) or ''
                f:close()
                if #head >= 0x18 and head:sub(1, 9) == 'BGMStream' then
                    local a, b, c, d = head:byte(0x15, 0x18)
                    ids[song] = a + b * 256 + c * 65536 + d * 16777216
                end
            end
        end
        return ids[song] or nil
    end
    local function wrong_id(song)
        local id = file_id(song)
        return id ~= nil and id < 1024 and id ~= bit.band(song, 0x3FF)
    end

    function PL.fresh(song)
        if song == nil or song <= 0 then return end
        clear_left(bit.band(song, 0x3FF))
        clear_left(file_id(song))
        want = { song = song }
    end
    -- another zone: every song from its beginning again
    function PL.zoned() places = {} end

    -- (a start set here that wasn't used: a song that comes later mustn't take it)
    local function unset()
        if mine == nil then return end
        if math.abs(mem.read_float(A.from) - mine.share) < 0.0000005 then mem.write_float(A.from, 0) end
        mine = nil
    end
    local function watch_start()
        if A.from == nil or A.asked == nil then return end
        local asked, opened = mem.read_int32(A.asked), mem.read_int32(A.asked - 4)
        local now = C.U.clock()
        if mine and mine.song ~= asked then unset() end
        if asked ~= opened then
            settled.song = nil
            if want and want.seen and want.song ~= asked then want = nil end
            if asked <= 0 or asked >= 65535 then return end
            local share = nil
            if want and want.song == asked then
                want.seen = true
                share = START
            elseif wrong_id(asked) then
                share = math.max(START, places[asked] or 0)
            end
            if share and mem.read_float(A.from) == 0 then
                mem.write_float(A.from, share)
                mine = { song = asked, share = share }
            end
            return
        end
        if want and want.song == asked then
            want.opened = want.opened or now
            if now - want.opened > 2 then want = nil end
        elseif want and want.seen then
            want = nil
        end
        if mine then
            mine.opened = mine.opened or now
            if now - mine.opened > 2 then unset() end
        end
        -- the song playing, once it has for a second: the id in its file, and how far through it is
        if settled.song ~= asked then settled.song, settled.at = asked, now end
        if asked > 0 and now - settled.at > 1 and A.music then
            local m = mem.read_uint32(A.music)
            local id = m ~= 0 and mem.read_int32(m + 0x94) or -1
            if asked < 1024 and id >= 0 then ids[asked] = id end
            local here = PL.where()
            if here and here.playing and here.song == asked and here.length > 0 then places[asked] = math.min(0.99, here.at / here.length) end
        end
    end

    -- every frame: a change takes half a second at least before the file is opened
    function PL.frame()
        watch_start()
        if not PL.packs_ok then return end
        local asked, opened = mem.read_int32(A.asked), mem.read_int32(A.asked - 4)
        if asked >= 1024 and asked < 65535 and asked ~= opened then
            local s = C.SONGS[asked]
            PL.put(s and s.dir or nil)
        elseif put ~= nil then
            PL.put(nil)
        end
    end

    function PL.release()
        if A.from then unset() end
        if PL.packs_ok then PL.put(nil) end
    end

    -------------------------------------------------------------------------------
    -- Going to a place in the song
    -------------------------------------------------------------------------------

    -- The song stopped and started again from a share of it (0 to 1). False when it can't be: nothing is playing, or the game
    -- is changing over to another song.
    function PL.seek(share)
        if not PL.seek_ok then return false end
        PL.paused = nil
        local asked, opened = mem.read_int32(A.asked), mem.read_int32(A.asked - 4)
        if asked ~= opened or asked <= 0 or mem.read_uint32(A.change) ~= 0 then return false end
        local s = C.SONGS[asked]
        if asked >= 1024 and (s == nil or not PL.packs_ok) then return false end
        A.stop(-1)
        mine = nil -- (the start is the seek's now)
        mem.write_float(A.from, math.max(0.000001, math.min(0.995, share)))
        if s and s.dir then PL.put(s.dir) end
        A.play(asked)
        if s and s.dir then PL.put(nil) end
        return true
    end

    -- The song takes a moment to start again after a seek, and its place is the old one, none or the beginning meanwhile. Until
    -- the game is heard to be where it was sent (or two seconds are up), the place is worked out from the seek.
    -- at, length: what the game says now (nil: nothing); song: the one playing (nil: not known). Returns the two to show.
    local jump = nil -- { song, at, length (seconds), from (when), agreed (since when the game says the same) }
    function PL.jumped(song, at, length) jump = { song = song, at = at, length = length, from = C.U.clock() } end
    function PL.settle(song, at, length)
        local j = jump
        if j == nil then return at, length end
        local now = C.U.clock()
        if now - j.from > 2 or (song ~= nil and song ~= j.song) then
            jump = nil
            return at, length
        end
        local there = math.min(j.length, j.at + now - j.from)
        if at ~= nil and math.abs(at - there) < 1 then
            j.agreed = j.agreed or now
            -- (its count stands still for the first third of a second: taken once it has caught up, so the time never steps back)
            if now - j.agreed > 0.3 and at > there - 0.1 then
                jump = nil
                return at, length
            end
        else
            j.agreed = nil
        end
        return there, j.length
    end

    -------------------------------------------------------------------------------
    -- Pause: the song stopped where it is, the game's songs left as they are; going on starts it there again
    -------------------------------------------------------------------------------

    PL.paused = nil -- { song, share, length, at (when) }
    function PL.pause()
        if not PL.seek_ok or PL.paused then return false end
        local w = PL.where()
        if w == nil or w.song == nil or w.song <= 0 or not w.playing or w.length <= 0 then return false end
        PL.paused = { song = w.song, share = math.min(0.99, w.at / w.length), length = w.length, at = C.U.clock() }
        A.stop(-1)
        return true
    end
    function PL.resume()
        local p = PL.paused
        if p == nil then return false end
        return PL.seek(p.share)
    end
    -- (every frame) another song asked for, or the game started it again by itself: paused no more
    function PL.watch_pause()
        local p = PL.paused
        if p == nil or A.asked == nil then return end
        if mem.read_int32(A.asked) ~= p.song then PL.paused = nil return end
        if C.U.clock() - p.at > 2 then
            local w = PL.where()
            if w and w.playing then PL.paused = nil end
        end
    end

    return PL
end
