--[[
vanaradio (VanaRadio): the game's music as you like it. Play any of its songs, swap the ones it plays (in towns, in the
field, in dungeons, in battle, in your Mog House, mounted, fishing, defeated), and give music to the zones that have none.

In game (/vanaradio works as well as /radio):
  /radio                        the window on or off
  /radio play <name or number>  plays a song wherever you go, until it is stopped
  /radio pause                  pauses the song, or goes on with it
  /radio stop                   back to the music of the place (and of your swaps)
  /radio next | prev            the next song, the one before
  /radio shuffle | repeat | order   what comes after a song
  /radio mute                   no music at all, until /radio stop
  /radio on | off               VanaRadio's choices, or the server's own music everywhere
  /radio zone <name or number>  a song for the zone you are in; /radio zone clear takes it back
  /radio now                    what is playing, and why
  /radio volume [slider] <0-100>   the game's Music Volume, or another of its sliders: music, effects, action, ambient,
                                interface, or all (volume.lua); +5 and -5 move it, /radio volume alone says them all
  /radio volume mute            mutes the game, and again puts its volumes back (/radio volume music mute: just the one)
  /radio mini                   the mini player: the song's name on the screen in place of the window
  /radio scale <pct|auto>       the window's size, 60 to 250
  /radio settings               the settings
  /radio custom add [folder]    a folder of your own music (the Custom page; custom.lua, vorbis.lua for .ogg)
  /radio help                   this list

How: the server names a zone's songs as you enter it (packet 0x00A) and changes them now and then (0x05F); VanaRadio puts
your choices in as those packets reach the game, and sets the game's song itself, where the 0x05F's own handler does, when you
change one in between. Nothing is sent to the server, and only you hear it. engine.lua has the rules; player.lua the place in a song and the
Pivot folders' songs (packs.lua); mini.lua the mini player; songs.lua and zones.lua are written by tools/make_vanaradio_data.py.

Settings: settings\addons\vanaradio\<Character>\settings.json.
--]]

addon.name    = 'vanaradio'
addon.author  = 'vekien'
addon.version = '1.4.3'
addon.desc    = 'VanaRadio: play any of the game\'s songs, swap its music, and give music to silent zones.'

local imgui = vana.imgui
if imgui == nil then
    print('vanaradio needs a newer VanaCore.Core.dll (vana.imgui)')
    return
end

local U = require('ui') -- the family's drawing kit (tools/make_ui.py)
local P, F, T = U.P, U.fonts(), U.sizes()
local S = U.S
local G = require('gfx') -- the Vana addons' window and controls (tools/gfx.lua)
-- (Font Awesome code points, beside gfx.lua's own)
for name, cp in pairs({
    music = 0xF001, radio = 0xF8D7, play = 0xF04B, stop = 0xF04D, next = 0xF051, prev = 0xF048, shuffle = 0xF074,
    rep = 0xF363, ordered = 0xF0CB, star = 0xF005, city = 0xF64F, field = 0xF6FC, dungeon = 0xF6D9, swords = 0xF66D,
    users = 0xF0C0, house = 0xF015, horse = 0xF6F0, paw = 0xF1B0, fish = 0xF578, skull = 0xF54C, mute = 0xF6A9,
    volume = 0xF028, moon = 0xF186, sun = 0xF185, globe = 0xF0AC, pin = 0xF3C5, rotate = 0xF2F9, dice = 0xF522,
    pen = 0xF304, pause = 0xF04C, folder = 0xF07B, server = 0xF233, list = 0xF03A, plus = 0xF067, trash = 0xF2ED,
    circle_plus = 0xF055, circle_minus = 0xF056, swap = 0xF362, sliders = 0xF1DE, history = 0xF1DA,
}) do G.CP[name] = cp end
local PAD = require('pad')
local SONGS, ZONES = require('songs'), require('zones')

-- A choice is a song's number, 0 for silence, or 'mix' (one of the favourites at each zone-in); none is the server's.
-- (radio.mode: 'repeat', 'next' or 'shuffle'; radio.from: 'all', 'favs' or a group of songs.lua's)
local DEFAULTS = {
    scale = 0, opacity = 100, size = { w = 760, h = 580 }, theme = 'bard', page = 'songs', group = 'all',
    enabled = true, -- VanaRadio's choices at all
    respect = true, -- the server's special songs (a battle's, an event's) win over the swaps
    radio = { on = false, song = 109, mode = 'repeat', from = 'all', battle = true, elsewhere = true },
    -- the swaps: { where, day, night, solo, party, mount } (engine.lua's E.order: a zone, a kind of place, the silent ones, or
    -- every zone), a choice or nothing (the server's) in each
    rows = {},
    swaps = {},  -- (settings of an earlier VanaRadio: now rows)
    favs = {},   -- song -> true
    recent = {}, -- the last songs played, the latest first (engine.lua's E.recent)
    -- the player's playlists: { id, name, songs = { song, ... } } (engine.lua); pl_open: the ones opened in the list on the left
    playlists = {}, pl_next = 1, pl_open = {},
    unmute = 50, -- the Music Volume the speaker goes back to
    vol_last = {}, vol_muted = {}, -- the other volumes', and what a mute put to 0 (volume.lua)
    -- the mini player: where it is (shares of the screen; x its left or right edge, by align) and how it looks
    mini = { on = false, x = 0.02, y = 0.06, icon = true, color = '#FFFFFF', font = 'inter_semi', size = 18, shadow = true, align = 'left', timer = true },
}
local config = vana.settings.register({ scope = 'character', defaults = DEFAULTS, changed = function () if VANARADIO then VANARADIO.changed() end end })
-- the server's songs as they were when the addon was last unloaded, for a reload in the middle of a zone
-- VanaRadio updating itself (updater.lua): on, from (a test copy of addons.json), skip, pending, checked. The same for every
-- character: it's read as the addon loads, which can be before one is in
local updates = vana.settings.register({ name = 'update',
    defaults = { on = true, from = '', skip = '', skip_core = '', pending = '', pending_version = '', checked = 0 } })
local session = vana.settings.register({ name = 'session', defaults = { at = 0, zone = 0, base = {}, server = {} } })

local C = {
    U = U, G = G, PAD = PAD, SONGS = SONGS, ZONES = ZONES,
    cfg = config.data, update = updates, name = addon.name, version = addon.version,
    st = { open = false, anim = 0, query = { songs = { '' }, pick = { '' } }, pick = nil, zone = nil },
    zone_names = {}, rev = 0, alpha = 1,
}
local cfg, st = C.cfg, C.st
VANARADIO = C -- (this addon's own Lua state: for a test's eyes, through VanaCore's MCP)

local function clock() return vana.time.clock() end
local function say(text) vana.chat.write('[VanaRadio] ' .. text, 106) end
local function fail(where, err) vana.log('vanaradio ' .. where .. ': ' .. tostring(err)) end
C.say, C.fail = say, fail

-------------------------------------------------------------------------------
-- The game's own music: its eight songs, the one playing and its slot
-------------------------------------------------------------------------------

-- The game's handler of the music packet: word [packet+4] is the slot (under 8), word [packet+6] the song; the song playing
-- is set to none (so the game looks again this frame), then songs[slot] = song. One byte past the two of the song playing is
-- the slot it plays for.
local READ = { pattern = '8B 4C 24 0C 66 8B 41 04 66 3D 08 00 73 1A 66 8B 49 06 25 FF FF 00 00 66 C7 05 ?? ?? ?? ?? FF FF 66 89 0C 45 ?? ?? ?? ?? B0 01 C3' }
local function find_music()
    local ok, at = pcall(vana.memory.find, 'FFXiMain.dll', 0, READ.pattern)
    if not ok or at == nil or at == 0 then return end
    local playing, songs = vana.memory.read_uint32(at + 26), vana.memory.read_uint32(at + 36)
    -- (written to, so they must be FFXiMain's own)
    local base, size = vana.memory.module('FFXiMain.dll')
    local function inside(address) return base ~= nil and address >= base and address + 16 <= base + size end
    if inside(playing) and inside(songs) then READ.playing, READ.songs = playing, songs end
end
local has = {}
local function read_music()
    if READ.songs == nil then return nil end
    for slot = 0, 7 do has[slot] = vana.memory.read_uint16(READ.songs + slot * 2) end
    local song = vana.memory.read_uint16(READ.playing)
    if song == 0xFFFF then song = nil end
    return has, song, vana.memory.read_uint8(READ.playing + 3)
end
C.read_music = read_music

-- The game's volumes (Config > Gameplay: its options 10 and 9, 0 to 100), read and set with the game's own calls, as its Config
-- menu does: heard at once, and kept by the game with the character's other settings. nil while they can't be read.
local OPTION = { get = nil, set = nil }
local function find_volume()
    local ffi = require('ffi')
    local get = vana.memory.find('FFXiMain.dll', 0, '8B 0D ?? ?? ?? ?? 85 C9 74 0B 8B 44 24 04 50 E8 ?? ?? ?? ?? C3 83 C8 FF C3')
    local set = vana.memory.find('FFXiMain.dll', 0, '8B 0D ?? ?? ?? ?? 85 C9 74 10 8B 44 24 08 8B 54 24 04 50 52 E8 ?? ?? ?? ?? C3 83 C8 FF C3')
    if (get or 0) == 0 or (set or 0) == 0 then return end
    OPTION.get = ffi.cast('int32_t (__cdecl *)(int32_t)', get)
    OPTION.set = ffi.cast('int32_t (__cdecl *)(int32_t, int32_t)', set)
end
local VOL = require('volume')({
    cfg = function () return cfg end,
    option = function (id, v)
        if OPTION.get == nil then return nil end
        if v ~= nil then OPTION.set(id, v) end
        return tonumber(OPTION.get(id))
    end,
    -- (VanaCore's own sliders: it takes a change up within half a second)
    ini = function (key, v)
        if v ~= nil then vana.config.set('client', key, tostring(v)) end
        return vana.config.get('client', key)
    end,
    changed = function () C.rev = C.rev + 1 end,
})
function C.volume() return VOL.get('music') end
function C.set_volume(v) return VOL.set('music', v) end
function C.toggle_mute() return VOL.toggle({ 'music' }) end

local function u16(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function word(data, at) return data:byte(at + 1) + data:byte(at + 2) * 256 end -- at: from 0

local function in_world()
    local ok, id, zone, _, _, _, _, status = pcall(vana.game.self)
    if not ok or id == nil then return false end
    return true, zone, status
end

local EVENT_STATUS = 4
local E = require('engine')({
    songs = SONGS, zones = ZONES,
    cfg = function () return config.data end,
    clock = clock,
    -- Set in the game at once: it compares the song playing with its slot's every frame and changes over by itself. (A packet
    -- of ours would go in with the server's next, which in a quiet place is a minute away: only where the songs weren't found.)
    send = function (slot, song)
        if READ.songs ~= nil then vana.memory.write_uint16(READ.songs + slot * 2, song)
        else vana.packets.inject(true, 0x05F, '\0\0\0\0' .. u16(slot) .. u16(song)) end
    end,
    read = read_music,
    busy = function (what)
        local here, _, status = in_world()
        if not here or vana.game.zoning() then return true end
        return what == 'event' and status == EVENT_STATUS
    end,
    random = function (n) return math.random(n) end,
    where = function () return C.PL and C.PL.where() end,
    restart = function () if C.PL then C.PL.seek(0) end end,
    fresh = function (song) if C.PL then C.PL.fresh(song) end end,
    paused = function () return C.PL ~= nil and C.PL.paused ~= nil end,
    need = function (song, fn) if C.CU then C.CU.need(song, fn) end end,
})
C.E = E
C.PL = require('player')(C)
C.K = require('packs')(C)
C.CU = require('custom')(C)

local saved_plays = 0 -- (E.plays at the last save)
function C.save()
    C.rev = C.rev + 1
    saved_plays = E.plays
    config:save()
    -- (a song of your own folders newly chosen: made ready)
    if C.CU.ok then pcall(C.CU.want_used) end
end
-- another character's choices came in
function C.changed()
    E.migrate(cfg)
    U.apply_theme(cfg.theme)
    C.rev = C.rev + 1
    E.apply()
end
-- a choice was made: kept, and heard
function C.keep()
    C.save()
    E.apply()
end

-------------------------------------------------------------------------------
-- Names
-------------------------------------------------------------------------------

C.GROUPS = {
    { id = 'original', name = 'Base Game' }, { id = 'zilart', name = 'Rise of the Zilart' },
    { id = 'promathia', name = 'Chains of Promathia' }, { id = 'urhgan', name = 'Treasures of Aht Urhgan' },
    { id = 'goddess', name = 'Wings of the Goddess' }, { id = 'addons', name = 'Add-on scenarios' },
    { id = 'adoulin', name = 'Seekers of Adoulin' }, { id = 'later', name = 'Later years' },
}
-- the groups, the Pivot folders' after the game's own
function C.groups()
    local out = {}
    for _, g in ipairs(C.GROUPS) do out[#out + 1] = g end
    for _, g in ipairs(C.K.list) do
        out[#out + 1] = g
        for _, sub in ipairs(g.subs or {}) do out[#out + 1] = { id = sub.id, name = sub.full } end
    end
    return out
end
-- the part of the game a song came with, or its Pivot folder
function C.album(song)
    local s = SONGS[song or -1]
    if s == nil then return nil end
    if s.pack then
        for _, g in ipairs(C.K.list) do if g.id == s.pack then return g.album end end
        return nil
    end
    for _, g in ipairs(C.GROUPS) do if g.id == s[2] then return g.name end end
    return nil
end
-- the part of the game a song is of (a Pivot folder's too)
function C.kind_name(song)
    local s = SONGS[song or -1]
    -- (one of your own folders': how it's getting on, else the folder under it)
    if s and s.custom then
        local note = C.CU.note(song)
        if note then return note end
        return (s.folder or '') ~= '' and (s.folder:match('([^\\]+)$')) or nil
    end
    local kind = s and (s.kind or s[2])
    for _, g in ipairs(C.GROUPS) do if g.id == kind then return g.name end end
    return nil
end
C.KINDS = { { 'town', 'Towns', 'city' }, { 'field', 'Fields', 'field' }, { 'dungeon', 'Dungeons', 'dungeon' }, { 'other', 'Everywhere else', 'globe' } }

function C.title(song)
    if song == 0 then return 'Silence' end
    local s = SONGS[song or -1]
    return s and s[1] or ('Song ' .. tostring(song))
end
-- the song's own name alone: a Pivot file's without its file name ("music107 - The Kingdom of San d'Oria": the kingdom)
function C.song_name(song)
    local title = C.title(song)
    return title:match('^music%d+ %- (.+)$') or title
end
-- "Later years - All Smiles"
function C.full_title(song)
    local album = C.album(song)
    return album and (album .. ' - ' .. C.title(song)) or C.title(song)
end
function C.time_text(seconds)
    seconds = math.max(0, seconds or 0)
    return ('%d:%02d'):format(math.floor(seconds / 60), math.floor(seconds % 60))
end
function C.choice_name(choice)
    if choice == nil then return nil end
    if choice == E.MIX then return 'Surprise me' end
    local pl = E.pl_of(choice)
    if pl ~= nil then
        local p = E.pl(pl)
        return p and p.name or 'A playlist'
    end
    if type(choice) ~= 'number' then return tostring(choice) end
    return choice >= 1024 and C.full_title(choice) or C.title(choice)
end

function C.zone_name(id)
    if id == nil then return '' end
    local n = C.zone_names[id]
    if n then return n end
    -- the game's own name first (it has the apostrophes: "Chateau d'Oraguille"), then the table's
    local ok, s = pcall(vana.ashita.string, 'zones.names', id)
    n = ok and type(s) == 'string' and s ~= '' and vana.encoding.from_shift_jis(s) or nil
    if n == nil or n == '' then n = ZONES[id] and ZONES[id][2] end
    n = (n ~= nil and n ~= '') and n or ('Zone ' .. id)
    C.zone_names[id] = n
    return n
end

-- a song by what a player types: its number, its title, or the start or a part of it
function C.find_song(text)
    text = tostring(text or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' then return nil end
    local id = tonumber(text)
    if id and SONGS[id] then return id end
    local starts, part = nil, nil
    for _, n in ipairs(E.all_songs()) do
        local title = SONGS[n][1]:lower()
        if title == text then return n end
        if starts == nil and title:sub(1, #text) == text then starts = n end
        if part == nil and title:find(text, 1, true) then part = n end
    end
    if starts == nil and part == nil then
        -- a Pivot folder's, by its file
        for _, g in ipairs(C.K.list) do
            for _, n in ipairs(E.group_songs(g.id)) do
                if SONGS[n][1]:lower():find(text, 1, true) or (g.album .. ' ' .. SONGS[n][1]):lower():find(text, 1, true) then return n end
            end
        end
    end
    return starts or part
end

-- what is playing, its slot and why; nil while it isn't known
local WHY = { preview = 'a preview', radio = 'the radio', special = 'the server\'s, for now', choice = 'your choice', server = 'the server\'s' }
function C.now()
    local _, song, slot = read_music()
    if E.zone == nil then return nil end
    if song == nil or slot == nil or slot > 7 then
        local r = cfg.radio
        if r.on and cfg.enabled then return r.song, 0, WHY.radio end
        return nil
    end
    local want, why = E.want(slot)
    -- (what plays isn't what was asked for: a cutscene's, or the change is on its way)
    return song, slot, want == song and WHY[why] or 'the game\'s'
end

-- how far through the song heard is, and how long it is (seconds), and whether it can be moved; nil when it isn't known
function C.progress()
    local p = C.PL.paused
    if p then return p.share * p.length, p.length, true end
    local w = C.PL.where()
    local here = w ~= nil and w.song ~= nil and w.playing and w.length > 0
    -- (just sent to another place: that place, until the game is there)
    local at, length = C.PL.settle(w and w.song, here and math.min(w.at, w.length) or nil, here and w.length or nil)
    if at then return at, length, C.PL.seek_ok end
    local r = cfg.radio
    if w == nil and r.on and cfg.enabled and r.song ~= 0 then return math.min(E.elapsed, E.length(r.song)), E.length(r.song), false end
    return nil
end
function C.seek(share)
    local _, length = C.progress()
    local w = C.PL.where()
    local song = w and w.song
    if C.PL.seek(share) then
        if song and length then C.PL.jumped(song, share * length, length) end
        E.jumped()
        return true
    end
    return false
end

-- what a song is playing for, in words. (The game moves to another slot only when the song there is another, so with the same
-- in both it goes on saying day at night.)
function C.playing_for(slot)
    if slot <= 1 and E.sent[0] == E.sent[1] then return 'Zone' end
    return E.SLOT_NAME[slot]
end

-------------------------------------------------------------------------------
-- What the window does
-------------------------------------------------------------------------------

function C.open(on)
    if on == nil then on = not st.open end
    if on == st.open then return end
    st.open = on
    if on then
        st.focus_frames, st.settings_open = 2, false
        C.scan()
    else
        if V then V.close_dd() end
        -- (closed is what ends the mini player, not opened from it: a game left with the window open starts minimized again)
        cfg.mini.on = false
        config:save()
    end
end

-- the window away, the song's name on the screen in its place
function C.minimize()
    C.open(false)
    cfg.mini.on = true
    C.save()
end
function C.scan()
    if not C.PL.packs_ok then return end
    local ok, err = pcall(C.K.scan)
    if not ok then fail('packs', err) end
end

-- A folder of your own music: Windows' folder dialog with none given. Says how it went.
function C.add_folder(path)
    if not C.CU.ok then
        U.toast('warn', 'Not here', C.CU.why or 'Songs of your own can\'t be played', 6, 'triangle-exclamation')
        return false
    end
    if path == nil then
        local okp, picked = pcall(C.CU.pick_folder)
        if not okp then fail('folder dialog', picked) end
        if not okp or picked == nil then return false end
        path = picked
    end
    local ok, added, more = pcall(C.CU.add, path)
    if not ok then
        fail('custom add', added)
        added, more = nil, 'That folder couldn\'t be read'
    end
    if not added then
        if st.open then U.toast('warn', 'Not added', more, 6, 'triangle-exclamation') else say(more) end
        return false
    end
    local text = more == 0 and 'No .mp3, .ogg, .wav or .bgw in it (yet): Rescan once there are'
        or (more .. (more == 1 and ' song' or ' songs') .. ', ready to choose anywhere')
    if st.open then U.toast(more == 0 and 'warn' or 'ok', 'Folder added', text, 5, 'circle-check') else say('added ' .. path .. ': ' .. text) end
    return true
end

-- (`list`: the playlist it is played as part of, and so the playlist heard as a whole; none: a song of its own)
function C.play(song, list)
    local p = C.PL.paused
    if not E.pl(list or '') then list = nil end
    local before = cfg.radio.list
    cfg.radio.list = list
    if E.waiting(song) and st.open then U.toast('info', 'Getting it ready', C.title(song) .. ' plays in a moment', 3, 'hourglass-half') end
    if not E.play(song) then
        cfg.radio.list = before
        return false
    end
    C.save()
    -- (the paused song asked for again: from its beginning)
    if p and p.song == song then C.PL.seek(0) end
    if song ~= 0 and C.volume() == 0 then
        if st.open then U.toast('warn', 'The game\'s music is muted', 'Click the speaker at the top to hear it', 5, 'volume-xmark')
        else say('the game\'s Music Volume is 0: /radio volume 50 to hear it') end
    end
    return true
end
function C.stop()
    local p = C.PL.paused
    C.PL.paused = nil
    E.stop()
    C.save()
    -- (where the place's own song is the one paused, it goes on: nothing else would start it)
    if p then C.PL.seek(p.share) end
end
function C.pause()
    return C.PL.pause()
end
function C.resume()
    local p = C.PL.paused
    if C.PL.resume() then
        C.PL.jumped(p.song, p.share * p.length, p.length)
        E.jumped()
        return true
    end
    return false
end
function C.toggle_pause()
    if C.PL.paused then return C.resume() end
    return C.pause()
end
function C.step(by)
    E.next(by)
    C.save()
end
function C.set_mode(mode)
    cfg.radio.mode = mode
    C.save()
end
-- Playlists: made (with a song, or empty), a song in or out of one, one played, one deleted
function C.pl_new(name, song)
    local id = E.pl_new(name, song)
    if id == nil then return nil end
    cfg.pl_open[id] = true
    C.save()
    return id
end
function C.pl_toggle(id, song)
    local p = E.pl(id)
    if p == nil then return end
    local added = E.pl_toggle(id, song)
    C.save()
    if st.open then U.toast('ok', added and 'Added to ' .. p.name or 'Taken out of ' .. p.name, C.title(song), 3, 'circle-check') end
end
function C.pl_play(id, song)
    if not E.pl_play(id, song) then return false end
    C.save()
    return true
end
function C.pl_delete(id)
    if not E.pl_delete(id) then return end
    if cfg.group == 'pl:' .. id then cfg.group = 'favs' end
    C.save()
end
function C.pl_open(id, on)
    cfg.pl_open[id] = on or nil
    C.save()
end
function C.favourite(song)
    cfg.favs[song] = not cfg.favs[song] or nil
    C.save()
end
function C.enable(on)
    cfg.enabled = on
    C.keep()
end

-- The swaps' rows: one added (or, there already, shown), one taken out, fields of one set
function C.add_row(where)
    if E.row(where) == nil then
        cfg.rows[#cfg.rows + 1] = { where = where }
        C.save()
    end
    st.flash, st.flash_at = where, U.clock()
end
-- a row moved to another place (one that has a row already is shown instead)
function C.move_row(r, where)
    if where == r.where then return end
    if E.row(where) then
        st.flash, st.flash_at = where, U.clock()
        U.toast('warn', 'That place has a row', 'It\'s shown in the table', 3, 'circle-info')
        return
    end
    -- (a special place keeps one song, the others a song for each part of the day: what was chosen doesn't carry over)
    if (E.is_special(r.where) ~= E.is_special(where)) then
        for k in pairs(r) do if k ~= 'where' then r[k] = nil end end
    end
    r.where = where
    C.keep()
    st.flash, st.flash_at = where, U.clock()
end
function C.remove_row(where)
    local _, i = E.row(where)
    if i then
        table.remove(cfg.rows, i)
        C.keep()
    end
end
function C.set_row(where, fields)
    local r = E.row(where)
    if r == nil then
        r = { where = where }
        cfg.rows[#cfg.rows + 1] = r
    end
    for k, v in pairs(fields) do r[k] = v end
    C.keep()
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

-- (in the kit's units; pad: from the window's edge to what's in it)
local W = { min_w = 660, min_h = 420, pad = 12, radius = 14 }
local V = nil
local PAGES = { { 'songs', 'Songs', G.CP.music }, { 'swaps', 'Swaps', G.CP.swap }, { 'custom', 'Custom', G.CP.folder } }
C.PAGES = PAGES

local function auto_scale()
    local _, sh = vana.ui.screen()
    return math.max(60, math.min(250, math.floor((sh or 1080) / 1080 * 100 / 5 + 0.5) * 5))
end
function C.scale_now() return (cfg.scale and cfg.scale > 0) and cfg.scale or auto_scale() end

-- (stay: the window isn't closed by it, as Escape doesn't unless it's set to)
local function back(stay)
    if st.dd then V.close_dd()
    elseif st.settings_open then st.settings_open = false
    elseif not stay then C.open(false) end
end

local function pad_buttons()
    if PAD.pressed('cancel') then back() return end
    if st.dd then return end
    local turn = (PAD.pressed('r1') and 1 or 0) - (PAD.pressed('l1') and 1 or 0)
    if turn ~= 0 and st.settings_open then st.settings_open = false
    elseif turn ~= 0 then
        local i = 1
        for n, page in ipairs(PAGES) do if page[1] == cfg.page then i = n end end
        cfg.page = PAGES[(i - 1 + turn) % #PAGES + 1][1]
    end
    if PAD.pressed('y') then
        if cfg.radio.on and cfg.enabled then C.toggle_pause() else C.play(cfg.radio.song, cfg.radio.list) end
    end
    if PAD.pressed('x') then C.step(1) end
    if PAD.pressed('start') then st.settings_open = not st.settings_open end
    -- the triggers: the volume
    local louder = (PAD.repeating('r2') and 5 or 0) - (PAD.repeating('l2') and 5 or 0)
    if louder ~= 0 and C.volume() then C.set_volume(C.volume() + louder) end
end

local function draw_legend(dl, x, y, w)
    local items = { { 'confirm', 'Select' }, { 'cancel', (st.dd or st.settings_open) and 'Back' or 'Close' } }
    if not st.dd then
        items[#items + 1] = { 'l1 r1', 'Pages' }
        items[#items + 1] = { 'start', 'Settings' }
        items[#items + 1] = { 'y', cfg.radio.on and 'Stop' or 'Play' }
        items[#items + 1] = { 'x', 'Next' }
        if C.volume() then items[#items + 1] = { 'l2 r2', 'Volume' } end
    end
    items[#items + 1] = { 'rstick', 'Scroll' }
    local lw = PAD.legend(dl, -10000, -10000, items, 0)
    PAD.legend(dl, x + (w - lw) / 2, y + S(14), items, 1)
end

local function draw_main(t, dt)
    local sw, sh = vana.ui.screen()
    local legend_h = (PAD.shown() and st.pad_focused) and S(28) or 0
    local size = cfg.size
    size.w = math.max(W.min_w, math.min(size.w, sw / U.scale() - 8))
    size.h = math.max(W.min_h, math.min(size.h, sh / U.scale() - 8 - legend_h / U.scale()))
    local w, h = math.floor(S(size.w)), math.floor(S(size.h) + legend_h)
    imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
    imgui.SetNextWindowPos({ math.floor((sw - w) / 2), math.floor((sh - h) / 2) }, U.FIRST_USE_EVER)
    if st.focus_frames and st.focus_frames > 0 then
        imgui.SetNextWindowFocus()
        st.focus_frames = st.focus_frames - 1
    end
    local fade = U.ease(st.anim)
    C.alpha = fade * math.max(0.4, math.min(1, (cfg.opacity or 100) / 100))
    U.set_window_alpha(C.alpha)
    U.push_theme()
    if imgui.Begin('##vanaradio', nil, U.WINDOW_FLAGS) then
        -- drawn under pcall so an error can't skip End and the theme's pop
        local drew, err = pcall(function ()
            G.begun()
            local dl = imgui.GetWindowDrawList()
            local x, y = imgui.GetWindowPos()
            local kx, ky = math.max(0, math.min(x, sw - w)), math.max(0, math.min(y, sh - h))
            if (kx ~= x or ky ~= y) and not imgui.IsMouseDown(0) then imgui.SetWindowPos({ kx, ky }) end
            y = y + (1 - fade) * S(14)
            local mg = S(40)
            dl:PushClipRect({ x - mg, y - mg }, { x + w + mg, y + h + mg }, false)
            U.shadow(dl, x, y, w, h, S(W.radius), fade)
            dl:PopClipRect()
            U.panel(dl, x, y, w, h, P.bg, 1, S(W.radius), P.line)
            st.pad_focused = imgui.IsWindowFocused(3)
            C.pad_on = PAD.capturing() and st.pad_focused
            if C.pad_on then
                pad_buttons()
                PAD.claim()
            end
            if PAD.shown() and st.pad_focused and imgui.SetNavCursorVisible then imgui.SetNavCursorVisible(true) end
            -- the header's buttons are the mouse's: the controller has buttons of its own for them
            local no_nav = C.pad_on and imgui.PushItemFlag ~= nil
            if no_nav then imgui.PushItemFlag(2, true) end
            local hy = V.header(dl, x, y, w, h, t)
            hy = hy + V.now_bar(dl, x + S(W.pad), y + hy, w - S(W.pad * 2), t)
            if no_nav then imgui.PopItemFlag() end
            local bx, by = x + S(W.pad), y + hy + S(8)
            local bw, bh = w - S(W.pad * 2), y + h - by - S(W.pad) - legend_h
            if legend_h > 0 then draw_legend(dl, x, y + h - legend_h - S(4), w) end
            V.body(dl, bx, by, bw, bh, t, dt)
            -- the corner that sizes the window
            local gs = S(14)
            imgui.SetCursorScreenPos({ x + w - gs, y + h - gs })
            imgui.InvisibleButton('##vr_grip', { gs, gs })
            local hot = imgui.IsItemHovered() or imgui.IsItemActive()
            if hot then imgui.SetMouseCursor(6) end
            if imgui.IsItemActive() then
                local px, py = imgui.GetMousePos()
                size.w = math.max(W.min_w, (px - x + S(4)) / U.scale())
                size.h = math.max(W.min_h, (py - y + S(4) - legend_h) / U.scale())
            end
            for i = 1, 3 do
                local o = S(3) * i
                dl:AddLine({ x + w - S(4), y + h - S(4) - o }, { x + w - S(4) - o, y + h - S(4) }, U.u32(hot and P.accent or P.dim, hot and 0.9 or 0.5), 1)
            end
            if imgui.IsItemDeactivated() then config:save() end
            if imgui.IsWindowFocused(3) and imgui.IsKeyPressed(U.KEY_ESCAPE) and not G.typing() then back(not G.esc_closes()) end
        end)
        if not drew then
            fail('window', err)
            st.errors = (st.errors or 0) + 1
            if st.errors > 30 then
                st.open = false
                say('the window had a problem and was closed; see logs\\vanacore.log')
            end
        end
    end
    imgui.End()
    U.pop_theme()
    U.set_window_alpha(1)
end

local ticked = 0
vana.events.on('present', function ()
    local now = clock()
    pcall(C.PL.frame)
    pcall(C.PL.watch_pause)
    local okc, errc = pcall(C.CU.frame)
    if not okc and not st.custom_failed then
        st.custom_failed = true
        fail('custom', errc)
    end
    -- the music: four times a second is plenty
    if now - ticked >= 0.25 then
        local dt = math.min(1, now - ticked)
        ticked = now
        local ok, err = pcall(function ()
            E.observe()
            E.apply()
            local was = cfg.radio.song
            E.tick(dt)
            if cfg.radio.song ~= was then C.rev = C.rev + 1 end
            -- (a song that came on by itself: Last Played has it, and keeps it)
            if E.plays ~= saved_plays then C.save() end
        end)
        if not ok and not st.engine_failed then
            st.engine_failed = true
            fail('engine', err)
        end
    end
    local t = imgui.GetTime()
    local dt = math.max(0.001, math.min(0.1, imgui.GetIO().DeltaTime or 0.016))
    st.anim = U.lerp(st.anim, st.open and 1 or 0, math.min(1, dt * (st.open and 9 or 14)))
    if st.anim < 0.02 and not st.open then st.anim = 0 end
    local mini = C.M ~= nil and C.M.visible()
    if not (st.open or st.anim > 0 or mini or #U.anim.toasts > 0) then return end
    if not U.frame(dt, C.scale_now() / 100, t) then return end
    G.frame(dt)
    if C.M then C.M.prepare() end
    PAD.frame(t, { id = 'vanaradio', capture = function () return st.open end })
    U.anim.pad_shown = PAD.shown()
    G.no_tips = PAD.shown()
    if st.open or st.anim > 0 then draw_main(t, dt) end
    if st.dd and V then V.dropdown(t, dt) end
    if mini then C.M.draw(dt) end
    pcall(G.draw_tip, dt)
    local okt, errt = pcall(U.draw_toasts, t)
    if not okt then fail('toasts', errt) end
end)

-------------------------------------------------------------------------------
-- Packets
-------------------------------------------------------------------------------

-- 0x00A, the zone-in: the zone (dword) at 0x30, five songs (words) at 0x56. 0x05F: the slot (word) at 4, the song at 6.
-- (what another addon has made of it is what is read: a song it took out stays out)
local SONGS_AT = 0x56
local function zone_in(data)
    local five = {}
    for i = 1, 5 do five[i] = word(data, SONGS_AT + (i - 1) * 2) end
    return word(data, 0x30), five
end

vana.events.on('packet_in', function (e)
    if e.id ~= 0x00A and e.id ~= 0x05F then return end
    if e.injected or e.blocked then return end
    local ok, err = pcall(function ()
        local data = e.data_modified or e.data
        if e.id == 0x00A then
            if #data < 0x60 then return end
            local zone, five = zone_in(data)
            if C.PL and zone ~= E.zone then C.PL.zoned() end
            local out = E.zone_in(zone, five)
            local bytes, changed = {}, false
            for i = 1, 5 do
                bytes[i] = u16(out[i])
                if out[i] ~= five[i] then changed = true end
            end
            if changed then e.data_modified = data:sub(1, SONGS_AT) .. table.concat(bytes) .. data:sub(SONGS_AT + 11) end
            C.rev = C.rev + 1
        else
            if #data < 8 then return end
            local slot, song = word(data, 4), word(data, 6)
            local want = E.music(slot, song)
            if want ~= song then e.data_modified = data:sub(1, 6) .. u16(want) .. data:sub(9) end
        end
    end)
    if not ok then fail('packet', err) end
end)

vana.events.on('logout', function ()
    E.forget()
    st.open, st.dd = false, nil
end)

-------------------------------------------------------------------------------
-- Commands
-------------------------------------------------------------------------------

local HELP = {
    '/radio: the window on or off (/vanaradio is the same)',
    '/radio play <name or number>: a song wherever you go; /radio stop: back to the place\'s own',
    '/radio pause: pauses the song, or goes on with it',
    '/radio next, prev, shuffle, repeat, order: what comes after',
    '/radio mute: no music, until /radio stop',
    '/radio on, off: your choices, or the server\'s own music',
    '/radio zone <name or number>: a song for this zone; /radio zone clear: taken back',
    '/radio volume <0-100>: the game\'s Music Volume  |  /radio volume: says every volume',
    '/radio volume <music, effects, action, ambient, interface or all> <0-100, +5 or -5>: any of the game\'s volumes',
    '/radio volume mute: mutes the game, and again puts its volumes back (/radio volume music mute: just the one)',
    '/radio mini: the song\'s name on the screen in place of the window',
    '/radio now: what is playing  |  /radio scale <pct or auto>  |  /radio settings',
    '/radio playlist <name>: plays a playlist (/radio playlist alone lists them)',
    '/radio custom add <folder>: a folder of your own music (also: /radio custom rescan, /radio custom list)',
    '/radio update: look for a newer VanaRadio (/radio update off, on: whether it looks by itself at start)',
}

vana.events.on('command', function (e)
    local args = {}
    for part in e.command:gmatch('%S+') do args[#args + 1] = part end
    local cmd = (args[1] or ''):lower()
    if cmd ~= '/radio' and cmd ~= '/vanaradio' then return end
    local what = (args[2] or 'toggle'):lower()
    local rest = e.command:match('^%S+%s+%S+%s+(.-)%s*$') or ''
    if what == 'help' then
        for _, line in ipairs(HELP) do vana.chat.write(line, 106) end
        return true
    end
    if not in_world() then
        say('log a character in first')
        return true
    end
    if what == 'toggle' then C.open()
    elseif what == 'open' or what == 'show' then C.open(true)
    elseif what == 'close' or what == 'hide' then C.open(false)
    elseif what == 'play' then
        local song = rest == '' and cfg.radio.song or C.find_song(rest)
        if song == nil then say('no song matches "' .. rest .. '"') return true end
        C.play(song)
        say('playing ' .. C.title(song))
    elseif what == 'pause' or what == 'resume' then
        if C.PL.paused then
            if C.resume() then say('going on') end
        elseif C.pause() then
            say('paused: /radio pause again to go on')
        else
            say('nothing to pause')
        end
    elseif what == 'stop' then
        C.stop()
        say('stopped: back to the music of the place')
    elseif what == 'mute' or what == 'silence' then
        C.play(0)
        say('no music until /radio stop')
    elseif what == 'next' or what == 'skip' then C.step(1) say('playing ' .. C.title(cfg.radio.song))
    elseif what == 'prev' or what == 'previous' or what == 'back' then C.step(-1) say('playing ' .. C.title(cfg.radio.song))
    elseif what == 'shuffle' then C.set_mode('shuffle') say('after a song: any other')
    elseif what == 'repeat' then C.set_mode('repeat') say('after a song: the same again')
    elseif what == 'order' then C.set_mode('next') say('after a song: the next on the list')
    elseif what == 'on' then C.enable(true) say('on')
    elseif what == 'off' then C.enable(false) say('off: the server\'s own music')
    elseif what == 'now' then
        local song, slot, why = C.now()
        if song == nil then say('nothing known to be playing yet: it will be at the next zone')
        else say(C.full_title(song) .. (song ~= 0 and song < 1024 and (' (' .. song .. ')') or '') .. ': ' .. C.playing_for(slot) .. ', ' .. why) end
    elseif what == 'mini' or what == 'minimize' then
        if cfg.mini.on and not st.open then C.open(true) else C.minimize() end
    elseif what == 'volume' or what == 'vol' then
        local text, set = VOL.command(rest)
        if set then C.save() end
        say(text)
    elseif what == 'zone' then
        if E.zone == nil then say('the zone isn\'t known yet: try again after the next one') return true end
        if rest:lower() == 'clear' or rest:lower() == 'none' then
            C.remove_row(E.zone)
            say(C.zone_name(E.zone) .. ': the server\'s own music')
            return true
        end
        local song = C.find_song(rest)
        if song == nil then say(rest == '' and '/radio zone <song name or number>, or clear' or ('no song matches "' .. rest .. '"')) return true end
        C.set_row(E.zone, { day = song, night = song })
        say(C.zone_name(E.zone) .. ': ' .. C.title(song))
    elseif what == 'playlist' or what == 'playlists' then
        local key = rest:lower()
        local found = nil
        for _, p in ipairs(E.playlists()) do
            if p.name:lower() == key then found = p end
        end
        if key == '' then
            local names = {}
            for _, p in ipairs(E.playlists()) do names[#names + 1] = p.name .. ' (' .. #E.pl_songs(p.id) .. ')' end
            say(#names == 0 and 'no playlists yet: add a song to one with the list button beside it' or ('playlists: ' .. table.concat(names, ', ')))
        elseif found == nil then say('no playlist called ' .. rest)
        elseif C.pl_play(found.id) then say('playing ' .. found.name .. ': ' .. C.title(cfg.radio.song))
        else say(found.name .. ' has no songs yet') end
    elseif what == 'custom' or what == 'folder' then
        local sub, path = rest:match('^(%S*)%s*(.-)$')
        sub = (sub or ''):lower()
        if not C.CU.ok then say(C.CU.why or 'songs of your own can\'t be played here')
        elseif sub == 'add' then C.add_folder(path ~= '' and path or nil)
        elseif sub == 'rescan' then
            C.CU.rescan()
            say('looked at your folders again')
        else
            local lines = {}
            for _, node in ipairs(C.CU.tree) do lines[#lines + 1] = node.path .. ' (' .. node.count .. ')' end
            say(#lines == 0 and 'no folders of your own: /radio custom add <folder>' or ('your folders: ' .. table.concat(lines, ', ')))
        end
    elseif what == 'update' or what == 'selfupdate' then
        C.UP.command(rest)
    elseif what == 'settings' or what == 'config' then
        C.open(true)
        st.settings_open = true
    elseif what == 'scale' or what == 'size' then
        local n = tonumber((rest:gsub('%%', '')))
        if rest:lower() == 'auto' then cfg.scale = 0
        elseif n then cfg.scale = math.max(60, math.min(250, math.floor(n + 0.5)))
        else say('the size is ' .. C.scale_now() .. '%' .. (cfg.scale == 0 and ' (fits the screen)' or '')) return true end
        config:save()
    elseif what == 'pad' then
        -- a controller's buttons, for a test without one: /radio pad down a
        local names, frames = {}, nil
        for i = 3, #args do
            if tonumber(args[i]) then frames = tonumber(args[i]) else names[args[i]:lower()] = true end
        end
        if next(names) == nil then say(PAD.describe()) else PAD.inject(names, frames) end
    else
        for _, line in ipairs(HELP) do vana.chat.write(line, 106) end
    end
    return true
end)

-------------------------------------------------------------------------------
-- Loading and unloading
-------------------------------------------------------------------------------

-- Loaded in the middle of a zone: the zone's songs are the last zone-in's. Those were changed on their way if an earlier run
-- of the addon was there, which left the server's own in its session file.
local function resume()
    if not in_world() then return end
    local data, at = vana.packets.last(true, 0x00A)
    if data == nil or #data < 0x60 then return end
    local zone, five = zone_in(data)
    local base, server = {}, {}
    for i = 1, 5 do base[i - 1] = five[i] end
    local s = session.data
    if math.abs((s.at or 0) - at) < 0.01 and s.zone == zone then
        for slot = 0, 7 do base[slot], server[slot] = s.base[slot + 1], s.server[slot + 1] end
    end
    E.resume(zone, base, server, read_music())
end

-- (a login whose zone-in came before the last character's logout was seen)
vana.events.on('login', function ()
    if E.zone ~= nil then return end
    local ok, err = pcall(resume)
    if not ok then fail('resume', err) end
end)

vana.events.on('load', function ()
    math.randomseed(os.time())
    U.apply_theme(cfg.theme)
    PAD.setup('vanaradio', U)
    find_music()
    local okv, errv = pcall(find_volume)
    if not okv then fail('volume', errv) end
    if READ.songs == nil then vana.log('the game\'s songs weren\'t found in this FFXiMain.dll: a change waits for the server\'s next packet, what is playing is guessed, and cutscenes\' songs aren\'t seen') end
    local okp, errp = pcall(C.PL.find)
    if not okp then fail('player', errp) end
    local okc, errc = pcall(C.CU.start)
    if not okc then
        C.CU.ok = false
        fail('custom', errc)
    end
    C.scan()
    C.M = require('mini')(C)
    E.migrate(cfg)
    if cfg.page == 'settings' then cfg.page = 'songs' end -- (a page no more: it's behind the header's gear)
    if cfg.page == 'zones' then cfg.page = 'swaps' end -- (the Zones page is gone: its rows are in the Swaps table)
    C.UP = require('updater')(C)
    V = require('views')(C)
    C.V = V
    local oku, erru = pcall(C.UP.start)
    if not oku then fail('update', erru) end
    local ok, err = pcall(resume)
    if not ok then fail('resume', err) end
end)

vana.events.on('unload', function ()
    if E.zone ~= nil then
        local _, at = vana.packets.last(true, 0x00A)
        local s = session.data
        s.at, s.zone, s.base, s.server = at or 0, E.zone, {}, {}
        for slot = 0, 7 do
            s.base[slot + 1] = E.base[slot] or 0
            s.server[slot + 1] = E.server[slot] or 0
        end
        session:save()
        pcall(E.restore)
    end
    if C.PL.paused then pcall(C.PL.resume) end
    pcall(C.PL.release)
    pcall(C.CU.release)
    pcall(PAD.teardown, 'vanaradio')
    pcall(U.release_textures)
end)
