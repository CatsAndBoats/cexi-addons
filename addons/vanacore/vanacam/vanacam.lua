--[[
vanacam (VanaCam): VanaCore's free camera with a photo studio round it. The camera leaves your character and flies; the
window beside it sets the lens, the weather and the hour, the picture's colour and focus, your character's pose, and
flies the camera along paths of keyframes.

In game (/vanacam and /freecam work as well as /photo):
  /photo                        the camera, and its window, on or off
  /photo on | off               the camera on, or off
  /photo window | open | close  the window alone
  /photo shot [seconds]         takes a photo, after a countdown if one is given (or set)
  /photo key [track]            records a key of the path where the camera is (R while the camera is on), or of a
                                scene track from what is set now: lock, fov, sun, weather, time, dof, anim or cmd
  /photo play | stop | rewind   the path (P while the camera is on)
  /photo seq <number or name>   picks a sequence
  /photo weather <name|0-19|off>     any weather, on your screen only
  /photo weather save [name]         keeps the weather and time on your screen now as a preset
  /photo time <hour|hh:mm|word|off>  any hour of the day, held on your screen only
  /photo orbit [off]            the camera circles your character or your target
  /photo spot [name]            keeps where the camera is, for this zone; /photo spot go <number or name> goes back
  /photo look <name|off>        a look: the picture's colour and focus under a name
  /photo npcs record|stop|clear|on|off  NPCs recorded as you pass them, shown wherever the camera is
  /photo grid <name> | frame <name>  the framing guides
  /photo scale <pct|auto>       the window's size, 60 to 250
  /photo help                   this list

How: vana.camera is the camera itself (VanaCore's /freecam); this addon is its window and what goes with it. seq.lua has
the paths, tracks.lua their scene tracks; fx.lua what it changes of /vana's picture settings (each put back when the camera goes off); tools.lua Orbit, the
spots, the guides, the shutter and the timelapse; weather.lua, daytime.lua and anim.lua the weather, the hour and the
animations, on this screen alone (nothing goes to the server); lockon.lua the point a path looks at; views.lua the window's pages; gfx.lua its controls.

Settings: settings\addons\vanacam\settings.json, and sequences.json beside it.
--]]

addon.name    = 'vanacam'
addon.author  = 'vekien'
addon.version = '1.10.0'
addon.desc    = 'VanaCam: the free camera as a photo studio. Lens, weather, time, looks, poses and camera paths.'

local imgui = vana.imgui
if imgui == nil or vana.camera == nil then
    print('vanacam needs a newer VanaCore.Core.dll (vana.imgui, vana.camera)')
    return
end
local camera = vana.camera

local U = require('ui') -- the family's drawing kit (tools/make_ui.py)
local P, F, T = U.P, U.fonts(), U.sizes()
local S = U.S
local G = require('controls') -- the Vana addons' shared controls (gfx.lua) and VanaCam's own
local clamp = G.clamp

local DEFAULTS = {
    scale = 0, opacity = 100, theme = 'aurora', page = 'sequencer', w = 520,
    sub = {},            -- the tabs' own tabs: tab -> the one picked
    dim = true,          -- the window fades while the pointer is off it and the camera is on
    hide_ui = false,     -- a path hides the interface while it plays
    snap = true,         -- the timeline's playhead and keys land on every 0.25 s
    keyed_only = false,  -- the timeline shows only the rows with keys (and the camera's)
    space_play = false,  -- Space plays and stops the path while the camera is on
    key_add = 'r', key_play = 'p', key_shot = 'off', -- binds that exist while the camera is on
    guides = { grid = 'off', frame = 'off', alpha = 60 },
    orbit = { around = 'me', radius = 6, height = 1.5, speed = 20 },
    shot = { clean = true, timer = 0 },
    lapse_rate = 30,     -- the timelapse: Vana'diel minutes a second
    lock_occlude = false, -- the lock-on's marker is hidden by floors and walls (lockon.lua)
    fold = {},           -- the parts of a page that are folded: id -> true
    looks = {},          -- your own looks: { name, v = { key -> text } }
    favs = {},           -- starred animation clips: { race, cat, entry, stem, name }
    spots = {},          -- camera spots by zone: zone -> { { name, x, y, z, yaw, tilt, roll, fov } }
    presets = {},        -- weathers and hours kept: { name, zone, weather, time, snow, rain, sun, clouds, speed } (tools.lua)
    npcs_show = true,    -- recorded NPCs shown while the camera is on (npcs.lua)
    npcs_most = 500,     -- the most characters and NPCs drawn at once while the camera is on
    seeded = false,      -- the freecam addon's keys taken over, once
}
local config = vana.settings.register({ defaults = DEFAULTS })

local C = {
    U = U, G = G, cfg = config.data, name = addon.name, version = addon.version, alpha = 1,
    st = {
        open = false, auto = false, hidden = false, shown = false, anim = 0, seen = 0, dim = 1,
        -- the path: the playhead, playing, the timeline's drag
        head = 0, playing = false, pending_play = false, rate = 1, last = 0, scrub = false, drag = nil, driving = false,
        selected = 1, sel_track = nil, sel_tkey = 1, we_hid = false, quiet_on = false, binds_on = false, bound = {}, confirm_delete = 0,
        key_time = { 0 }, name_buf = { '' }, spot_buf = { '' }, preset_buf = { '' }, catch = nil, key_taken = nil,
        -- the pose
        anim_cat = 0, anim_entry = 0, anim_stem = '', anim_loop = true, anim_speed = 1, anim_loaded = true,
        weather_changing = 0, page_h = {}, typing = false,
    },
}
local cfg, st = C.cfg, C.st
VANACAM = C -- (this addon's own Lua state: for a test's eyes, through VanaCore's MCP)

local function clock() return vana.time.clock() end
local function fail(where, err)
    -- (each place once: a failure in a frame's drawing would otherwise fill the log)
    st.failed = st.failed or {}
    if st.failed[where] then return end
    st.failed[where] = true
    vana.log('vanacam ' .. where .. ': ' .. tostring(err))
end
local function tell(text) vana.chat.write('[VanaCam] ' .. text, 106) end
local function visible() return st.open and not st.hidden end
-- a line under the window's page for a few seconds
local function note(text) st.note, st.note_at = tostring(text), clock() end
-- said: in the window while it's there to be read, else in the chat log
local function say(text)
    if visible() then note(text) else tell(text) end
end
C.say, C.note, C.fail, C.tell = say, note, fail, tell
function C.keep() config:save() end

-- your character's entity, or nil (its index looked up once a second)
local me = { at = -10, index = nil }
function C.me()
    local now = clock()
    if now - me.at > 1 or now < me.at then
        me.at = now
        local ok, party = pcall(vana.game.party)
        local first = ok and type(party) == 'table' and type(party.members) == 'table' and party.members[1] or nil
        local index = type(first) == 'table' and first.active and tonumber(first.target_index) or nil
        me.index = (index ~= nil and index > 0) and index or nil
    end
    if me.index == nil then return nil end
    local ok, entity = pcall(vana.game.entity, me.index)
    return ok and type(entity) == 'table' and entity or nil
end

-- (settings of an earlier version, or edited by hand: every table the pages index is one)
for _, key in ipairs({ 'sub', 'guides', 'orbit', 'shot', 'fold', 'looks', 'favs', 'spots', 'presets' }) do
    if type(cfg[key]) ~= 'table' then
        cfg[key] = {}
        for k, v in pairs(DEFAULTS[key]) do cfg[key][k] = v end
    end
end

-- The weather, the hour and the animations: each a file of its own that can fail to find what it needs in a client
-- (its page's rows are greyed then) without taking the camera's window with it
local function part(name)
    local ok, mod = pcall(require, name)
    if ok and type(mod) == 'table' then return mod end
    fail(name .. '.lua', mod)
    return nil
end
C.W, C.T, C.A = part('weather'), part('daytime'), part('anim')
C.AD = C.A ~= nil and part('animdata') or nil
if C.AD == nil then C.A = nil end

local LK = require('lockon')(C) -- (before seq.lua: a sequence's lock-on is kept with it)
C.LK = LK
C.TR = require('tracks')(C) -- (before seq.lua: a sequence's tracks are kept with it)
local SQ = require('seq')(C)
C.SQ = SQ
local FX = require('fx')(C)
C.FX = FX
local TL = require('tools')(C)
C.TL = TL
local NP = require('npcs')(C)
C.NP = NP
local SN = require('scene')(C)
C.SN = SN
local CB = require('cmdbox')(C) -- (before views.lua, which opens it)
C.CB = CB
local V = nil

-------------------------------------------------------------------------------
-- The weather, the hour, the pose
-------------------------------------------------------------------------------

-- Weather: shows `id` (0 to 19) on this screen alone, or (nil or under 0) puts the zone's own back. Says what it did,
-- unless `quiet` (the picker: Changing: 3, 2, 1 beside it instead). Returns whether it did it.
function C.set_weather(id, quiet)
    local W = C.W
    if W == nil then
        say("Weather couldn't load (vanacore.log says why).")
        return false
    end
    if id == nil or id < 0 then
        if W.off(true) then
            if quiet then st.weather_changing = clock() + 3 else say("Weather: the zone's own again, fading back.") end
        end
        return true
    end
    local ok, why = W.set(id)
    if ok then FX.weather_picked(id) end
    if ok and quiet then
        st.weather_changing = clock() + 3
    elseif ok then
        say('Weather: ' .. W.name(id) .. ", on your screen only. /photo weather off puts the zone's own back.")
    else
        say("The weather can't be shown: " .. tostring(why) .. '.')
    end
    return ok
end

-- Time: holds the day at `minute` (0 to 1439) on this screen alone, or (nil or under 0) brings the zone's own hour back
function C.set_daytime(minute, quiet)
    local D = C.T
    if D == nil then
        say("Time couldn't load (vanacore.log says why).")
        return false
    end
    if minute == nil or minute < 0 then
        TL.lapse(false)
        if D.off() and not quiet then say("Time: the zone's own again.") end
        return true
    end
    local ok, why = D.set(minute)
    if not ok then
        say("The time can't be held: " .. tostring(why) .. '.')
    elseif not quiet then
        say('Time: ' .. D.name(minute) .. ", held on your screen only. /photo time off brings the zone's own back.")
    end
    return ok
end

-- the Character page's animation off: the game's own motion back, the files it added taken off, your character facing as it did
local function anim_off()
    local A = C.A
    if A ~= nil then
        if st.facing_was ~= nil then
            pcall(A.facing, st.facing_was)
            st.facing_was = nil
        end
        local ok, err = pcall(A.off)
        if not ok then fail('animation off', err) end
    end
    st.anim_cat, st.anim_entry, st.anim_stem, st.anim_clips, st.anim_clips_for, st.anim_pending = 0, 0, '', nil, nil, nil
end
C.anim_off = anim_off

-------------------------------------------------------------------------------
-- The camera and the window
-------------------------------------------------------------------------------

local function finish_drag()
    if st.drag ~= nil and V ~= nil then V.finish_drag((SQ.current())) end
end

function C.power(on, stay)
    local cs = camera.state()
    if stay then st.auto = false end
    if on == cs.on then
        if on then st.open, st.hidden = true, false end
        return
    end
    local ok, why = camera.free(on)
    if on and ok == false then say("The camera couldn't turn on: " .. tostring(why or 'not here')) end
end

-- the header's X: out of the camera (the game's own back) and the window shut with it; with the camera off, the window
function C.exit()
    st.open, st.auto, st.hidden = false, false, false
    finish_drag()
    if camera.state().on then camera.free(false) end
end

-- the header's minus, there while the camera is on: the window is left open and not drawn till Escape (the key event
-- below), /photo window or the camera going off
function C.hide()
    st.hidden = true
    finish_drag()
    if not st.hide_told then
        st.hide_told = true
        tell('Press Escape to bring the VanaCam window back.')
    end
end

-- everything VanaCam put on the picture and the character taken off again: the camera has gone off. Gone off to store
-- NPCs (st.npc_return), the picture stays as it is for the camera coming back; only the pose goes, so your character runs.
local function camera_off()
    st.hidden = false -- (Escape shows a hidden window only with the camera on)
    st.lag_value, st.fov_value = nil, nil
    SQ.camera_off()
    TL.camera_off()
    NP.release()
    anim_off()
    if st.npc_return ~= nil then return end
    FX.restore()
    if C.W ~= nil and C.W.held() ~= nil then C.set_weather(nil, true) end
    if C.T ~= nil and C.T.held() ~= nil then C.set_daytime(nil, true) end
end

-- Record NPCs: your character has to run past them, so with the camera on it goes off while recording (the window, the
-- weather, the hour and the look stay), and Stop recording, or the camera coming on again (/photo), ends it with the camera
-- back where it was.
function C.npcs_store(on)
    if on == nil then on = not NP.storing() end
    local cs = camera.state()
    if on then
        if NP.storing() then return end
        NP.store(true)
        if cs.on then
            local x, y, z, yaw, tilt, roll = camera.pose()
            st.npc_return = { auto = st.auto, pose = x ~= nil and { x = x, y = y, z = z, yaw = yaw, tilt = tilt, roll = roll } or nil }
            st.auto = false -- (the window stays, for Stop recording)
            camera.free(false)
            say('Recording NPCs: your character is yours again. Run past them, then Stop recording brings the camera back.')
        else
            say('Recording NPCs: run past them, and each one is kept for this zone.')
        end
        return
    end
    local back = st.npc_return
    st.npc_return = nil
    if NP.storing() then
        NP.store(false)
        say(NP.count() .. ' NPCs recorded for this zone.')
    end
    if back == nil then return end
    st.auto = back.auto
    if not cs.on then
        local ok, why = camera.free(true)
        if ok == false then
            say("The camera couldn't turn on: " .. tostring(why or 'not here'))
            return
        end
    end
    st.pending_spot = back.pose -- (once the camera has taken its pose from the game's: tools.lua)
end

-- The freecam addon, which this one replaces: a VanaCore that still has it loads it at /freecam. Two windows on one camera
-- (and two sets of the same binds) is one too many, so it's unloaded; its binds were the same keys, so ours are made again.
local function drop_old(now)
    local ok, list = pcall(vana.addons.loaded)
    if not ok or type(list) ~= 'table' then return end
    for _, a in ipairs(list) do
        if type(a) == 'table' and tostring(a.name):lower() == 'freecam' then
            vana.chat.run('/addon unload freecam')
            st.rebind_at = now + 0.5
            if not st.old_logged then
                st.old_logged = true
                vana.log('vanacam: the freecam addon was loaded as well; unloaded, VanaCam is the free camera\'s window now')
            end
            return
        end
    end
end

-- the whole view as ImGui draws on it: the game's own frame, which is shown at another size when the two differ (a window
-- with a title bar: 1600 high shown 1498), and how wide a unit of it looks beside its height (1 when they don't)
local function view()
    local w, h, gw, gh = vana.ui.screen()
    if (gw or 0) <= 0 or (gh or 0) <= 0 or (w or 0) <= 0 or (h or 0) <= 0 then return w, h, 1 end
    return gw, gh, (w / gw) / (h / gh)
end

local function auto_scale()
    local _, sh = vana.ui.screen()
    return math.max(60, math.min(250, math.floor((sh or 1080) / 1080 * 100 / 5 + 0.5) * 5))
end
function C.scale_now() return (cfg.scale and cfg.scale > 0) and cfg.scale or auto_scale() end

local WIN = { min_w = 470, pad = 12, tabs_h = 26, subs_h = 26, note_h = 20, note_for = 4 }

local function draw_window(t, now, cs)
    local sw, sh = vana.ui.screen()
    local max_w = math.max(WIN.min_w, sw / U.scale() - 8) -- (as wide as the screen)
    cfg.w = clamp(tonumber(cfg.w) or DEFAULTS.w, WIN.min_w, max_w)
    local page = st.settings_open and 'settings' or cfg.page
    local subs, sub = V.SUBS[page], V.sub(page)
    local shown = sub ~= nil and page .. '.' .. sub or page
    local noted = st.note ~= nil and now - (st.note_at or 0) < WIN.note_for
    local w = math.floor(S(cfg.w))
    local top = S(V.HEADER) + S(WIN.tabs_h) + S(8) + (subs ~= nil and S(WIN.subs_h) + S(8) or 0)
    local h = top + S(st.page_h[shown] or 300) + (noted and S(WIN.note_h) or 0) + S(WIN.pad)
    h = math.floor(math.min(h, sh - S(8)))
    imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
    imgui.SetNextWindowPos({ math.floor(sw - w - S(40)), math.floor(S(110)) }, U.FIRST_USE_EVER)
    C.alpha = U.ease(st.anim) * clamp((tonumber(cfg.opacity) or 100) / 100, 0.4, 1) * st.dim
    U.set_window_alpha(C.alpha)
    U.push_theme()
    if imgui.Begin('##vanacam', nil, U.WINDOW_FLAGS) then
        -- drawn under pcall so an error can't skip End and the theme's pop
        local drew, err = pcall(function ()
            G.begun()
            local dl = imgui.GetWindowDrawList()
            local x, y = imgui.GetWindowPos()
            local kx, ky = math.max(0, math.min(x, sw - w)), math.max(0, math.min(y, sh - h))
            if (kx ~= x or ky ~= y) and not imgui.IsMouseDown(0) then imgui.SetWindowPos({ kx, ky }) end
            -- the pointer on it (or a list of its open, or a slider held): it's read, so it's whole
            if G.over(x - S(10), y - S(10), w + S(20), h + S(20)) or imgui.IsAnyItemActive() or G.picking() or CB.is_open() then
                st.seen = now
            end
            local mg = S(40)
            dl:PushClipRect({ x - mg, y - mg }, { x + w + mg, y + h + mg }, false)
            U.shadow(dl, x, y, w, h, S(14), C.alpha)
            dl:PopClipRect()
            U.panel(dl, x, y, w, h, P.bg, 1, S(14), P.line)
            local hy = V.header(dl, x, y, w, h, t, cs)
            local lx, lw = x + S(WIN.pad), w - S(WIN.pad) * 2
            -- the tabs (none of them, in the settings: any leads out): the one picked shows from the next frame (the window is
            -- as tall as this one's page)
            local picked, from = G.tabs(dl, '##vc_tabs', lx, y + hy, lw, S(WIN.tabs_h), V.TABS, page)
            if picked ~= page then
                finish_drag()
                cfg.page, st.settings_open = picked, false
                C.keep()
            end
            if subs ~= nil then
                local under = G.subtabs(dl, '##vc_sub_' .. page, lx, y + hy + S(WIN.tabs_h) + S(8), lw, S(WIN.subs_h), subs, sub, from)
                if under ~= sub then
                    cfg.sub[page] = under
                    C.keep()
                end
            end
            local py = y + top
            local ended = V.page(page, sub, dl, lx, py, lw, { now = now, t = t, cs = cs })
            st.page_h[shown] = math.max(40, (ended - py) / U.scale())
            if noted then
                local a = clamp((WIN.note_for - (now - st.note_at)) / 0.5, 0, 1)
                local ny = y + h - S(WIN.pad) - S(WIN.note_h) / 2 + S(2)
                G.icon(dl, lx + S(7), ny, G.CP.info, P.accent, T.tiny, a)
                U.text_mid(dl, lx + S(20), ny, U.fit(st.note, F.text, T.small, lw - S(40)), P.text, F.text, T.small, a)
            end
            -- the corner that makes it wider
            local gs = S(14)
            imgui.SetCursorScreenPos({ x + w - gs, y + h - gs })
            imgui.InvisibleButton('##vc_grip', { gs, gs })
            local hot = imgui.IsItemHovered() or imgui.IsItemActive()
            if hot then imgui.SetMouseCursor(5) end -- ResizeEW
            if imgui.IsItemActive() then
                local px = imgui.GetMousePos()
                cfg.w = math.floor(clamp((px - x + S(4)) / U.scale(), WIN.min_w, max_w))
            end
            if imgui.IsItemDeactivated() then C.keep() end
            for i = 1, 2 do
                local o = S(4) * i
                dl:AddLine({ x + w - S(5), y + h - S(5) - o }, { x + w - S(5) - o, y + h - S(5) }, U.u32(hot and P.accent or P.dim, hot and 0.9 or 0.45), 1)
            end
        end)
        if not drew then
            fail('window', err)
            st.errors = (st.errors or 0) + 1
            if st.errors > 30 then
                st.open, st.errors = false, 0
                tell('the window had a problem and was closed; see logs\\vanacore.log')
            end
        end
    end
    imgui.End()
    U.pop_theme()
    U.set_window_alpha(1)
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

vana.events.on('present', function ()
    if V == nil then return end
    local now = clock()
    local cs = camera.state()
    local dt = math.max(0.001, math.min(0.1, imgui.GetIO().DeltaTime or 0.016))
    local ok, err = pcall(function ()
        local on = cs.on == true
        if on ~= st.binds_on then
            SQ.set_binds(on)
            -- the window comes with the camera and goes with it, unless Play turned the camera on
            if on and not st.open and not st.quiet_on then
                st.open, st.auto = true, true
            elseif not on and st.auto then
                st.open, st.auto = false, false
            end
            st.quiet_on = false
            if not on then camera_off() end
            if on and st.npc_return ~= nil then C.npcs_store(false) end -- (/photo while recording: done)
            st.old_until = now + 2
        end
        -- the window opens shown, not hidden; shut with the camera off, it takes what it changed with it (and at the
        -- start, what a game that ended with the camera on left in vanacore.ini)
        if st.open and not st.shown then
            st.hidden, st.settings_open = false, false
            st.seen = now
        elseif not st.open and not on and st.npc_return == nil then
            if FX.changed() then FX.restore() end
            if C.A ~= nil and (C.A.active() or st.facing_was ~= nil) then anim_off() end
        end
        st.shown = st.open
        if st.old_until ~= nil then
            if now > st.old_until then st.old_until = nil
            elseif now >= (st.old_next or 0) then
                st.old_next = now + 0.25
                drop_old(now)
            end
        end
        if st.rebind_at ~= nil and now >= st.rebind_at then
            st.rebind_at = nil
            if st.binds_on then SQ.set_binds(true) end
        end
        -- an animation's files as they finish loading; a starred clip waits for them
        local A = C.A
        st.anim_loaded = A == nil or not A.active() or A.loaded()
        if st.anim_pending ~= nil and A ~= nil and st.anim_loaded then
            local stem = st.anim_pending
            st.anim_pending = nil
            A.play(stem, st.anim_loop, st.anim_speed)
        end
        SQ.update(now, cs)
        TL.update(now, dt, cs)
        NP.tick()
        SN.update(on)
    end)
    if not ok then fail('present', err) end
    -- a key being asked for whose page wasn't drawn (the window or the settings shut): the keys are the game's again
    if st.catch ~= nil and imgui.GetFrameCount() - (st.catch_frame or -100) > 2 then V.end_catch() end

    local t = imgui.GetTime()
    local show = visible() and not TL.hiding()
    st.anim = U.lerp(st.anim, show and 1 or 0, math.min(1, dt * (show and 10 or 16)))
    if st.anim < 0.02 and not show then st.anim = 0 end
    -- out of the picture's way while the pointer is off it
    local idle = cs.on and cfg.dim ~= false and now - st.seen > 1.5
    st.dim = U.lerp(st.dim, idle and 0.3 or 1, math.min(1, dt * (idle and 3 or 14)))
    local guides = cs.on and (cfg.guides.grid ~= 'off' or cfg.guides.frame ~= 'off')
    local marked = LK.marked(cs, show and not st.settings_open and cfg.page == 'camera' and V.sub('camera') == 'lock')
        and not TL.hiding() and not (vana.ui.interface_hidden ~= nil and vana.ui.interface_hidden())
    if not marked then LK.clear() end
    if show or st.anim > 0 or guides or marked or TL.shooting() then
        if U.frame(dt, C.scale_now() / 100, t) then
            G.frame(dt)
            if guides and not TL.hiding() then
                ok, err = pcall(TL.draw_guides, view())
                if not ok then fail('guides', err) end
            end
            if marked then
                local vw, vh = view()
                ok, err = pcall(LK.draw, vw, vh)
                if not ok then fail('lock-on', err) end
            end
            if (show or st.anim > 0) and not TL.hiding() then
                draw_window(t, now, cs)
                ok, err = pcall(G.draw_picker, C.alpha)
                if not ok then fail('dropdown', err) end
                ok, err = pcall(CB.draw, C.alpha)
                if not ok then fail('command box', err) end
            end
            local sw, sh = view()
            ok, err = pcall(TL.draw_countdown, sw, sh, now)
            if not ok then fail('countdown', err) end
            pcall(G.draw_tip, dt)
        end
    end
    -- the Look tab's changes this frame, taken up by the renderer at once
    FX.flush()
    local got, io = pcall(imgui.GetIO)
    st.typing = G.typing() or (got and io ~= nil and io.WantTextInput == true)
end)

-- Escape with the camera on and the window hidden (its minus) or shut: the window again. Not while typing (the chat line,
-- a text box) or with a game menu open: Escape is the game's then. Taken, so the game doesn't also have it.
-- Ctrl+S: the picked sequence's scene saved (scene.lua), with the camera on or the window up
vana.events.on('key', function (wparam, lparam, blocked)
    if wparam ~= 0x53 or blocked or bit.band(lparam, 0xC0000000) ~= 0 then return false end
    if st.typing or not (visible() or camera.state().on) then return false end
    local io = imgui.GetIO()
    if io == nil or not io.KeyCtrl or io.KeyShift or io.KeyAlt then return false end
    local world = vana.game.world()
    if world ~= nil and world.chat_open then return false end
    SN.save()
    return true
end)

vana.events.on('key', function (wparam, lparam, blocked)
    if wparam ~= 0x1B or blocked or bit.band(lparam, 0xC0000000) ~= 0 then return false end -- (a release, or a repeat)
    if visible() or st.typing or not camera.state().on then return false end
    local world, target = vana.game.world(), vana.game.target()
    if (world ~= nil and world.chat_open) or (target ~= nil and target.menu_open) then return false end
    if not st.open then st.open, st.auto = true, true end
    st.hidden = false
    return true
end)

-------------------------------------------------------------------------------
-- Commands
-------------------------------------------------------------------------------

local HELP = {
    '/photo: the camera and its window on or off (/vanacam and /freecam are the same)',
    '/photo on, off: the camera  |  /photo window, open, close: the window alone',
    '/photo shot [seconds]: takes a photo, after a countdown if one is given',
    '/photo key: records a key of the path  |  /photo play, stop, rewind  |  /photo seq <number or name>',
    '/photo key <lock, fov, sun, weather, time, dof, anim or cmd>: a key of that scene track, from what is set now',
    '/photo weather <name, 0 to 19, or off>  |  /photo time <hour, hh:mm, a word, or off>: on your screen only',
    '/photo weather save [name]: keeps the weather and time on your screen now as a preset',
    '/photo orbit [off]: the camera circles your character or your target',
    '/photo spot [name]: keeps where the camera is  |  /photo spot go <number or name>  |  /photo spot list',
    '/photo look <name or off>  |  /photo grid <name>  |  /photo frame <name>  |  /photo scale <pct or auto>',
    '/photo npcs record, stop: records the NPCs you pass  |  /photo npcs clear  |  /photo npcs on, off: shown with the camera',
}

local OFF_WORDS = { off = true, zone = true, real = true, reset = true, none = true }

local function pick_of(list, word)
    word = word:lower()
    for _, item in ipairs(list) do
        if tostring(item[1]):lower() == word or tostring(item[2]):lower() == word then return item[1] end
    end
    return nil
end
local function names_of(list)
    local out = {}
    for i, item in ipairs(list) do out[i] = tostring(item[2]):lower() end
    return table.concat(out, ', ')
end

local function command_weather(wanted)
    local W = C.W
    local word, name = wanted:match('^(%S+)%s*(.*)$')
    if W == nil then
        tell("Weather couldn't load (vanacore.log says why).")
    elseif word ~= nil and word:lower() == 'save' then
        TL.preset_save(name)
    elseif wanted == '' then
        local held, has = W.held(), W.now()
        tell('the weather is ' .. (has ~= nil and W.name(has) or 'not known yet')
            .. (held ~= nil and (" on your screen (the zone's own is " .. W.name(W.zone()) .. ')') or " (the zone's own)")
            .. '. Weathers: ' .. W.list() .. ' (or 0 to 19), or off.')
    elseif OFF_WORDS[wanted:lower()] then
        if W.held() == nil then tell("the weather is already the zone's own.") end
        C.set_weather(nil)
    else
        local id, why = W.find(wanted)
        if id == nil then
            tell(tostring(why) .. '. Weathers: ' .. W.list() .. ' (or 0 to 19), or off.')
        elseif C.set_weather(id) then
            local set = W.in_zone(W.zone_id())
            if set ~= nil and not set[id] then
                tell("this zone's files have no look for " .. W.name(id) .. ': it may look like clear skies here, or like another weather.')
            end
        end
    end
end

local function command_time(wanted)
    local D = C.T
    if D == nil then
        tell("Time couldn't load (vanacore.log says why).")
    elseif wanted == '' then
        local held = D.held()
        tell('the time is ' .. D.name(D.now())
            .. (held ~= nil and (", held on your screen (the zone's own is " .. D.name(D.zone()) .. ')') or " (the zone's own)")
            .. '. /photo time <' .. D.words() .. '>, or off.')
    elseif OFF_WORDS[wanted:lower()] then
        if D.held() == nil then tell("the time is already the zone's own.") end
        C.set_daytime(nil)
    else
        local minute, why = D.find(wanted)
        if minute == nil then
            tell(tostring(why) .. '. Times: ' .. D.words() .. ', or off.')
        elseif C.set_daytime(minute) then
            TL.lapse_from(minute)
        end
    end
end

local function command_spot(words)
    local sub = (words[3] or ''):lower()
    if sub == 'go' then
        local which = table.concat(words, ' ', 4)
        TL.spot_go(tonumber(which) or which)
    elseif sub == 'list' then
        local names = {}
        for i, spot in ipairs((TL.spots())) do names[i] = i .. ' ' .. tostring(spot.name) end
        tell(#names == 0 and 'no spots in this zone yet: /photo spot <name> keeps where the camera is' or ('spots here: ' .. table.concat(names, ', ')))
    elseif sub == 'delete' or sub == 'del' then
        local index = tonumber(words[4] or '')
        if index ~= nil and (TL.spots())[index] ~= nil then
            TL.spot_delete(index)
            tell('spot ' .. index .. ' deleted.')
        else
            tell('/photo spot delete <number> (/photo spot list has them)')
        end
    else
        TL.spot_save(table.concat(words, ' ', 3))
    end
end

local function command_look(wanted)
    local word = wanted:lower()
    if word == '' then
        local names = {}
        for _, look in ipairs(FX.LOOKS) do names[#names + 1] = look.name:lower() end
        for _, look in ipairs(cfg.looks) do names[#names + 1] = tostring(look.name) end
        tell('looks: ' .. table.concat(names, ', ') .. ', or off.')
        return
    end
    if OFF_WORDS[word] or word == 'yours' then
        FX.clear_look()
        return
    end
    if not FX.running() then
        tell('looks need DirectX 11 or 12: /vana, Graphics, Renderer.')
        return
    end
    for _, look in ipairs(FX.LOOKS) do
        if look.id == word or look.name:lower() == word then
            FX.apply_look(look)
            return
        end
    end
    for _, look in ipairs(cfg.looks) do
        if tostring(look.name):lower() == word and type(look.v) == 'table' then
            FX.apply_own(look)
            return
        end
    end
    tell('no look called "' .. wanted .. '" (/photo look lists them)')
end

vana.events.on('command', function (e)
    local words = {}
    for word in e.command:gmatch('%S+') do words[#words + 1] = word end
    local command = (words[1] or ''):lower()
    if command ~= '/photo' and command ~= '/vanacam' and command ~= '/freecam' then return false end
    if V == nil then return false end
    local what = (words[2] or ''):lower()
    local rest = table.concat(words, ' ', 3)
    -- a bind's line (R, P, the shutter's key) while a text box has the keyboard: the key was a letter typed
    local typed_over = e.injected and st.typing
    if what == '' then
        -- the camera and its window together: off, the window goes too (one opened by hand as well)
        if camera.state().on then C.exit() else C.power(true) end
    elseif what == 'on' then
        C.power(true)
    elseif what == 'off' then
        C.power(false)
    elseif what == 'float' then
        camera.float(not camera.state().float)
    elseif what == 'window' then
        st.auto = false -- the player's own: the camera going off doesn't take it away
        if st.open and st.hidden then st.hidden = false else st.open = not st.open end
    elseif what == 'open' or what == 'show' then
        st.auto, st.open, st.hidden = false, true, false
    elseif what == 'close' or what == 'hide' then
        st.auto, st.open = false, false
    elseif what == 'shot' or what == 'shoot' or what == 'snap' then
        if not typed_over then TL.shoot(tonumber(rest)) end
    elseif what == 'key' or what == 'add' then
        if typed_over then
            return true
        elseif rest == '' or rest:lower() == 'camera' or rest:lower() == 'path' then
            SQ.add_key()
        else
            local id = C.TR.find(rest)
            if id ~= nil then
                C.TR.add_key(id)
            else
                tell('no track "' .. rest .. '": lock, fov, sun, weather, time, dof, anim or cmd (or none, for the camera)')
            end
        end
    elseif what == 'play' then
        if not typed_over then
            TL.orbit_stop()
            SQ.toggle_play()
        end
    elseif what == 'stop' then
        SQ.stop()
        TL.orbit_stop()
    elseif what == 'rewind' then
        SQ.rewind()
    elseif what == 'seq' then
        local list = SQ.sequences()
        local index = tonumber(rest)
        if index == nil then
            for i, s in ipairs(list) do
                if type(s.name) == 'string' and s.name:lower() == rest:lower() then index = i end
            end
        end
        if index ~= nil and list[math.floor(index)] ~= nil then
            SQ.pick(math.floor(index))
            say('Sequence: ' .. SQ.name(list[math.floor(index)], math.floor(index)) .. '.')
        else
            tell('no sequence "' .. rest .. '" (1 to ' .. #list .. ')')
        end
    elseif what == 'weather' then
        command_weather(rest)
    elseif what == 'time' then
        command_time(rest)
    elseif what == 'orbit' then
        if OFF_WORDS[rest:lower()] or rest:lower() == 'stop' or (rest == '' and TL.orbiting()) then
            TL.orbit_stop()
        else
            if rest:lower() == 'me' or rest:lower() == 'target' then cfg.orbit.around = rest:lower() end
            TL.orbit_start()
        end
    elseif what == 'spot' or what == 'spots' then
        command_spot(words)
    elseif what == 'npcs' or what == 'npc' then
        local word = rest:lower()
        if word == 'store' or word == 'record' then
            C.npcs_store(true)
        elseif word == 'stop' then
            C.npcs_store(false)
        elseif word == 'clear' then
            NP.clear()
        elseif word == 'on' or word == 'off' then
            cfg.npcs_show = word == 'on'
            C.keep()
            say(cfg.npcs_show and 'Recorded NPCs are shown while the camera is on.' or 'Recorded NPCs are not shown.')
        else
            tell(NP.count() .. ' NPCs recorded for this zone' .. (NP.storing() and ', recording' or '') .. '. /photo npcs record, stop, clear, on, off')
        end
    elseif what == 'look' or what == 'looks' then
        command_look(rest)
    elseif what == 'grid' or what == 'frame' then
        local list = what == 'grid' and TL.GRIDS or TL.FRAMES
        local id = pick_of(list, rest)
        if id == nil then
            tell('/photo ' .. what .. ' <' .. names_of(list) .. '>')
        else
            cfg.guides[what] = id
            C.keep()
        end
    elseif what == 'scale' or what == 'size' then
        local n = tonumber((rest:gsub('%%', '')))
        if rest:lower() == 'auto' then
            cfg.scale = 0
        elseif n then
            cfg.scale = math.max(60, math.min(250, math.floor(n + 0.5)))
        else
            tell('the size is ' .. C.scale_now() .. '%' .. (cfg.scale == 0 and ' (fits the screen)' or ''))
            return true
        end
        C.keep()
    else
        for _, line in ipairs(HELP) do vana.chat.write(line, 106) end
    end
    return true
end)

-------------------------------------------------------------------------------
-- Loading and unloading
-------------------------------------------------------------------------------

vana.events.on('load', function ()
    U.apply_theme(cfg.theme)
    -- the freecam addon's own keys ([freecam] key.add and key.play in vanacore.ini), taken over once
    if not cfg.seeded then
        cfg.seeded = true
        for name, key in pairs({ key_add = 'key.add', key_play = 'key.play' }) do
            local ok, value = pcall(vana.config.get, 'freecam', key)
            value = ok and type(value) == 'string' and value:lower():gsub('%s', '') or ''
            if value ~= '' then cfg[name] = value end
        end
        C.keep()
    end
    local valid = false
    V = require('views')(C)
    C.V = V
    -- (the page open when an earlier version was last used: where it is now)
    local moved = V.MOVED[cfg.page]
    if moved ~= nil then
        local under = cfg.sub[cfg.page] or moved[2]
        cfg.sub[cfg.page] = nil
        cfg.page = moved[1]
        if under ~= nil then cfg.sub[cfg.page] = under end
    end
    for _, tab in ipairs(V.TABS) do valid = valid or tab[1] == cfg.page end
    if not valid then cfg.page = 'sequencer' end
    st.old_until = clock() + 3
end)

vana.events.on('unload', function ()
    if V ~= nil then pcall(V.end_catch) end
    pcall(CB.close)
    pcall(SQ.stop)
    pcall(FX.restore)
    pcall(anim_off)
    if C.W ~= nil then pcall(C.W.off, true) end
    if C.T ~= nil then pcall(C.T.off) end
    if st.driving or TL.orbiting() then
        pcall(camera.hold, false)
        st.driving = false
    end
    pcall(TL.unload)
    pcall(LK.clear)
    pcall(NP.unload)
    pcall(SQ.set_binds, false)
    pcall(U.release_textures)
    config:save()
end)
