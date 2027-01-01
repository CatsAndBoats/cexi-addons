--[[
vanamaps (VanaMaps): the game's maps as a window you can use. Drag to move the map, turn the wheel to zoom
about the pointer, double-click to centre; your arrow, your party and your target are on it; any zone's map opens from
anywhere through the zone browser; and you can drop pins with an icon, a colour, a title and a note, kept per
character, and share one in chat as a line anyone can read:

    [Map: West Ronfaure G-10 "Orcish camp" #8S00EMTFGT5]

A player with VanaMaps who sees that line gets a card offering to open it, and finds it in the map's Shared list.

In game (/vmap works as well as /vanamaps):
  /vmap                     the map on or off (the M key does the same while the chat line is closed)
  /vmap mini                the minimap on or off: the map alone on the screen, no window round it, following you
                            (Shift+M does the same; M from it goes to the whole window, and back)
  /vmap mini disable        no minimap at all (its key is the game's again); /vmap mini enable brings it back
  /vmap here                the zone and floor you are in, centred on you, following you
  /vmap zone <name or id>   any zone's map
  /vmap pin [title]         a pin where you stand
  /vmap share [channel]     the selected pin (or where you stand) to chat: s, p, l, l2, sh, or t <name>; no channel
                            copies the line instead
  /vmap open <code or line> opens a shared pin (what a chat addon runs when its link is clicked)
  /vmap last                opens the pin shared with you most lately
  /vmap key <key>           the key that opens the map, as /bind spells it: m, ^m (Ctrl+M), f9; none for no key
  /vmap barekey <key>       the same for the minimap (+m is Shift+M)
  /vmap scale <pct|auto>    the window's size, 50 to 250
  /vmap settings            the settings
  /vmap help                this list

The map: drag to pan, wheel to zoom, double-click to centre and zoom in, right-click for a menu (pin here, share this
spot, centre). Click a pin to open its card. A crystal over three lights marks each way into a neighbouring zone: click it and that zone's
map opens, with a ring where you would come out. The crosshair button on the map finds you again. With a controller: the left stick moves the pointer, the right stick the
map, the triggers zoom, Confirm drops or opens a pin, Cancel backs out, the bumpers change floors.

While your character moves, either map fades (to the strength set) so the world shows through it, and lets your clicks
and camera drags through to the game; it comes back as you stop. Your arrow, your party and your pins stay clear.

The maps themselves are read from the player's own files, never shipped: the XICombinedMaps pack's 2048 and 1024 pixel
maps when the launcher's Combined Maps is installed (RadialArcana, the FFXI Remapster Project, Moops' Remapster
Labeled), else the game's own. Which map a zone and floor has, and where a position lands on it, come from the game's
own map table, read from the client as it runs (found the way the Ashita Minimap plugin by atom0s finds it).

Settings: settings\addons\vanamaps\settings.json; pins: settings\addons\vanamaps\<Character>\pins.json.
--]]

addon.name    = 'vanamaps'
addon.author  = 'Carver'
addon.version = '1.6.7'
addon.desc    = 'VanaMaps: interactive maps of every zone, with pins you can share in chat; on CatsEyeXI, every zone\'s monsters and a card for the one you target.'

local imgui = vana.imgui
if imgui == nil then
    print('vanamaps needs a newer VanaCore.Core.dll (vana.imgui)')
    return
end

local U = require('ui') -- Party Finder's drawing kit (tools/make_ui.py)
local P, F, T = U.P, U.fonts(), U.sizes()
local S = U.S
local PAD = require('pad')
local bit = require('bit')
local G = require('controls') -- the Vana addons' shared controls (gfx.lua) and the map's own markers
local DATA = require('mapdata')
local TEX = require('maptex')
local REG = require('regions')
local K = require('pins')

-- in the kit's units: the lists' width and the gap after them, and the window's size with them shown (the map is square then)
local SIDE, GAP = 264, 8
local DEFAULT_W, DEFAULT_H = 900, 660
local DEFAULTS = {
    key = 'm', scale = 0, theme = 'aurora', opacity = 100, quality = 2048, size = { w = DEFAULT_W, h = DEFAULT_H }, sidebar = true, side_tab = 'zones',
    follow = true, party = true, target = true, rulers = true, names = true, cards = true, pin_size = 100,
    collapsed = {}, last = { zone = 0, floor = 0 }, layout_checked = false,
    exits = true, crystals = true,
    -- what else is near you, as the game has it about you (dots, as the Minimap plugin's): monsters (coloured by who has
    -- claimed them), NPCs and other players; on 'both' maps, or the 'mini' or the 'main' one alone; their size
    -- and opacity, on each map
    dots_mobs = true, dots_npcs = false, dots_players = false, dots_where = 'both',
    dots_size = 100, dots_alpha = 100, bare_dots_size = 100, bare_dots_alpha = 100,
    menu_map = false, -- (Map in the game's main menu opens the window, not the game's map)
    home_map = false, home_size = { w = 440, h = 440 }, -- (a Home Point's teleport list shows its places here, not on the game's map; the preview's size)
    bare_key = '+m', pad_key = 'none', bare_pad_key = 'none', bare_size = 40, bare_x = 0.9, bare_y = 0.28, bare_tip = false, move_alpha = 40, move_pass = true,
    -- the minimap's own (minimap.lua; its name here is the bare map): its strips 'off', 'hover' or 'always'; bare_turn: the
    -- way you face is up; bare_opacity 0: as the window's
    bare_shape = 'square', bare_opacity = 0, bare_bar = 'hover', bare_floors = 'hover', bare_turn = false,
    bare_bar_at = 'bottom', -- (the side of the map its status bar is on: 'bottom', 'top', 'left' or 'right')
    arrow_size = 100, arrow_color = 'theme', bare_arrow_size = 100, bare_arrow_color = 'theme', -- (your arrow, on each map)
    bare_letters = 'n', bare_north_color = 'theme', bare_letter_font = 'rajdhani', bare_letter_size = 100, -- (the compass: 'off', 'n' or 'all' four; N's colour)
    bare_turn_by = 'me', -- (what it turns with: 'me' or 'camera')
    bare_line = false, bare_border_w = 3, bare_border_color = 'theme', bare_border_alpha = 100,
    bare_soft = false, bare_soft_w = 35, -- (the edge fade: how far in it goes, a share of the way to the middle)
    bare_ground = true, bare_ground_color = 'theme', bare_ground_alpha = 80,
    bare_glow = false, bare_glow_size = 12, bare_glow_color = 'theme', bare_glow_alpha = 100, bare_shadow = false, bare_hide = false, -- (bare_hide: put away while the window is open)
    bare_fade = false, bare_move_alpha = 40, bare_move_pass = true,
    bare_start = true, mini_rev = 0, -- (bare_start: it comes up as a character enters the game)
    bare_enabled = true, -- (off: no minimap at all: nothing opens it, and its key and button are the game's again)
    -- your position on it: your square, in one of eight places round its edge (bare_pos_at: 'tl', 't', 'tr', 'l', 'r',
    -- 'bl', 'b', 'br'), on a background (bare_pos_shape, its corners: 'rounded', 'pill' or 'square') or none
    bare_pos = false, bare_pos_at = 'br', bare_pos_font = 'rajdhani', bare_pos_size = 100, bare_pos_color = 'theme',
    bare_pos_bg = true, bare_pos_shape = 'rounded', bare_pos_pad = 3, bare_pos_off = 0, bare_pos_bg_color = 'theme', bare_pos_bg_alpha = 75,
}
local config = vana.settings.register({ defaults = DEFAULTS })
local pins_store = vana.settings.register({ name = 'pins', scope = 'character', defaults = { pins = {}, shared = {}, next_id = 1 } })
-- (the floors of zones' ways out that the game was asked about on this PC: see the ways, below)
local learned = vana.settings.register({ name = 'floors', defaults = { exits = {} } })
-- (the minimap's zoom in each zone, times the fit: { z<the zone's id> = it })
local zooms = vana.settings.register({ name = 'zooms', defaults = { zones = {} } })

-- what every part of the addon shares (canvas.lua, sidebar.lua)
local C = {
    U = U, G = G, PAD = PAD, DATA = DATA, TEX = TEX, REG = REG, K = K,
    cfg = config.data,
    st = {
        open = false, anim = 0, zone = nil, floor = 0, history = {}, hist_i = 0, follow = false, sel = nil,
        settings_open = false, pad_mode = 'map', query = { zones = { '' }, pins = { '' } }, ping = nil, cards = {},
        last_wheel = 0,
    },
    me = { ok = false }, party = {}, target = nil,
    zone_names = {},
}
local cfg, st = C.cfg, C.st
-- The minimap: a second view of the same things. Its context is C but for what it shows (its own zone, floor and pin
-- picked), its canvas and how solid it is drawn; canvas.lua is made once for each.
local N = setmetatable({
    st = { open = false, anim = 0, zone = nil, floor = 0, history = {}, hist_i = 0, follow = true, sel = nil, pad_mode = 'map' },
    pad_on = false, -- (the controller stays the game's: the minimap is for walking by)
}, { __index = C })
local ns = N.st
C.mini = N
-- The size of the window before the compact one (1.1 and earlier: w and h). One the player had sized keeps its map's size,
-- with the smaller header, lists and edges round it and its controls on it; one never touched is the new size.
if cfg.w ~= nil or cfg.h ~= nil then
    local w, h = tonumber(cfg.w) or 1030, tonumber(cfg.h) or 834
    if (cfg.layout_rev or 0) < 2 then h = h + 34 end -- (older still: before the strip under the map)
    if not cfg.sidebar then w = w + 298 end
    if w ~= 1030 or (h ~= 834 and h ~= 800) then cfg.size.w, cfg.size.h = w - 34, h - 82 end
    if not cfg.sidebar then cfg.size.w = cfg.size.w - SIDE - GAP end
    cfg.w, cfg.h, cfg.layout_rev = nil, nil, nil
    config:save()
end
-- The minimap before it came up on its own (1.1 and earlier: most of the screen, in its middle): one never moved or sized
-- takes the new corner.
if cfg.mini_rev < 1 then
    if cfg.bare_size == 80 and cfg.bare_x == 0.5 and cfg.bare_y == 0.5 then
        cfg.bare_size, cfg.bare_x, cfg.bare_y = DEFAULTS.bare_size, DEFAULTS.bare_x, DEFAULTS.bare_y
        cfg.mini_rev = 2
    end
end
-- Its size was a percentage of 1024 pixels before it was one of the largest it goes: one that was set stays as large as it
-- was, up to that.
if cfg.mini_rev < 2 then
    cfg.bare_size = math.max(15, math.min(100, math.floor((tonumber(cfg.bare_size) or 25) / 0.6 + 0.5)))
    cfg.mini_rev = 2
    config:save()
end
-- Its border was one of none, line, double and glow (a line with a glow round it) before they had a switch each.
if cfg.mini_rev < 3 then
    local was = cfg.bare_border
    cfg.bare_line = was ~= nil and was ~= 'none'
    if was == 'glow' then
        cfg.bare_glow, cfg.bare_glow_color, cfg.bare_glow_alpha = true, cfg.bare_border_color, cfg.bare_border_alpha
        cfg.bare_glow_size = math.max(4, math.min(40, math.floor(5 + (tonumber(cfg.bare_border_w) or 3) * 1.5 + 0.5)))
    end
    cfg.bare_border, cfg.mini_rev = nil, 3
    config:save()
end
-- Its dots were sized with the window's before they had a size of their own.
if cfg.mini_rev < 4 then
    cfg.bare_dots_size, cfg.mini_rev = cfg.dots_size, 4
    config:save()
end
-- The minimap's lock went (right-click > Center Player puts it back on you): one that was locked isn't held to it.
if cfg.bare_lock ~= nil then
    cfg.bare_lock = nil
    config:save()
end
VANAMAPS = C -- (this addon's own Lua state: for a test's eyes, through VanaCore's MCP)

local function clock() return vana.time.clock() end
local function say(text) vana.chat.write(vana.encoding.to_shift_jis('[VanaMaps] ' .. text), 106) end -- (a Japanese zone's name is in it)
local function fail(where, err) vana.log('vanamaps ' .. where .. ': ' .. tostring(err)) end
C.say, C.fail = say, fail

function C.save() config:save() end
-- The minimap's zoom in a zone, as it was left there; and a new one, written once the wheel has been still a moment (or
-- as the minimap closes, at logout, and as the addon unloads).
local ZOOM = { due = nil }
-- (under 'z245': the settings read "245" back as the number)
local function zoom_key(zone) return 'z' .. zone end
function C.kept_zoom(zone)
    local z = tonumber(zooms.data.zones[zoom_key(zone)])
    return z and z > 0.1 and z < 1000 and z or nil
end
function C.keep_zoom(zone, times_fit)
    local z = math.floor(times_fit * 1000 + 0.5) / 1000
    if zooms.data.zones[zoom_key(zone)] == z then return end
    zooms.data.zones[zoom_key(zone)] = z
    ZOOM.due = clock() + 1
end
function ZOOM.save(now)
    if ZOOM.due and (now or clock() > ZOOM.due) then ZOOM.due = nil zooms:save() end
end
function C.pins() return pins_store.data.pins end
function C.shared() return pins_store.data.shared end
-- how many of those haven't been looked at
function C.unseen()
    local n = 0
    for _, e in ipairs(C.shared()) do if not e.seen then n = n + 1 end end
    return n
end
-- the lists beside the map, shown or not: the window grows by their width, so the map keeps its size
function C.show_side(on)
    if on == cfg.sidebar then return end
    cfg.sidebar = on
    cfg.size.w = cfg.size.w + (on and SIDE + GAP or -(SIDE + GAP))
end
function C.save_pins()
    C.pins_rev = (C.pins_rev or 0) + 1
    pins_store:save()
end

-------------------------------------------------------------------------------
-- Zones
-------------------------------------------------------------------------------

-- A Japanese client: its zone names are kana and kanji, so the fonts are chosen to have them (F.want_japanese, ui.lua).
-- Decided as the kit loads its fonts, whichever draws first: the map or the Bestiary's card.
local kit_frame = U.frame
function U.frame(...)
    if F.loaded then return kit_frame(...) end
    local ok, s = pcall(vana.ashita.string, 'zones.names', 100) -- (West Ronfaure)
    F.want_japanese = ok and type(s) == 'string' and s:find('[\129-\159\224-\252]') ~= nil
    local ready = kit_frame(...)
    -- no Japanese font on this PC (Windows has them; Wine may not): the names in English rather than as question marks
    if F.want_japanese and not F.japanese_font then C.names_in, C.zone_names = 2, {} end
    return ready
end

function C.zone_name(id)
    local ride = DATA.zones[id]
    if ride and ride.name then return ride.name end -- (rides.lua's)
    local n = C.zone_names[id]
    if n then return n end
    -- the game's own name first (it has the apostrophes: "Chateau d'Oraguille"), then VanaCore's table
    local ok, s = pcall(vana.ashita.string, 'zones.names', id, C.names_in)
    n = ok and type(s) == 'string' and s ~= '' and vana.encoding.from_shift_jis(s) or nil
    if n == nil or n == '' then
        local ok2, row = pcall(function () return vana.gamedata.zones[id] end)
        n = ok2 and type(row) == 'table' and row.name or nil
    end
    n = (n ~= nil and n ~= '') and n or ('Zone ' .. id)
    C.zone_names[id] = n
    return n
end

-- a zone's region, and the name it goes by in full ("Grand Duchy of Jeuno")
function C.region_name(zone)
    local r = REG.of_zone[zone]
    if r == nil then return nil, nil end
    return REG.names[r], REG.titles[r] or REG.names[r]
end

-- a zone by what a player types: its id, its name, or the start or a part of its name
function C.find_zone(text)
    text = tostring(text or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' then return nil end
    local id = tonumber(text)
    if id and DATA.zones[id] then return id end
    local starts, has = nil, nil
    for _, z in ipairs(DATA.order) do
        local name = C.zone_name(z):lower()
        if name == text then return z end
        if starts == nil and name:sub(1, #text) == text then starts = z end
        if has == nil and name:find(text, 1, true) then has = z end
    end
    return starts or has
end

-------------------------------------------------------------------------------
-- Where things are: you, your party, your target
-------------------------------------------------------------------------------

local function in_world()
    local ok, id, zone = pcall(vana.game.self)
    if not ok or id == nil then return false end
    return true, zone
end

local TRACK = { floors_at = 0, floors = {} }

-- the floor an entity of this zone is on, asked of the game now and then (it casts a line at the zone's collision)
-- (an answer that isn't one of the zone's floors, as over a gap in the collision or in mid-air, leaves the last good one)
local function floor_of(key, e, refresh)
    local hit = TRACK.floors[key]
    if hit ~= nil and not refresh then return hit end
    local f = DATA.floor_at(e.x, e.y, e.z)
    local z = DATA.zones[TRACK.zone or -1]
    if f ~= nil and (z == nil or z.by_floor[f] ~= nil) then TRACK.floors[key] = f end
    return TRACK.floors[key]
end

-- The way the camera looks over the map, as a heading (0 the map's right, clockwise, as yours is), from the view the game
-- draws with: read from the device, nothing written. The last one known where it looks straight down, or can't be read.
local ffi = require('ffi')
local CAM = { heading = nil }
local function camera_heading()
    if CAM.off then return CAM.heading end
    local ok = pcall(function ()
        local dev = vana.ashita.object('device')
        if dev == nil then return end
        if CAM.view == nil then
            pcall(ffi.cdef, [[
                typedef struct { float m[16]; } vmaps_matrix;
                typedef long (__stdcall *vmaps_gettransform)(void*, int, vmaps_matrix*);
            ]])
            CAM.view, CAM.proj = ffi.new('vmaps_matrix'), ffi.new('vmaps_matrix')
        end
        local get = ffi.cast('vmaps_gettransform', ffi.cast('void***', dev)[0][38])
        if get(dev, 2, CAM.view) ~= 0 or get(dev, 3, CAM.proj) ~= 0 then return end
        -- (which way along its own axis the view looks is the projection's to say)
        local way = CAM.proj.m[11] < 0 and -1 or 1
        local x, y = CAM.view.m[2] * way, CAM.view.m[10] * way
        if x == x and y == y and x * x + y * y > 0.0025 and x * x + y * y < 1.1 then CAM.heading = math.atan2(-y, x) end
    end)
    if not ok then CAM.off = true end
    return CAM.heading
end
function C.camera_heading() return DATA.aboard_heading(TRACK.boat, camera_heading()) end

-- What else is near you, for the dots: the monsters, NPCs and other players the game has about you now and would let you
-- target (nothing it keeps hidden), within 60 yalms; you and your party aren't among them (they have their own marks).
-- Looked over ten times a second, not every frame; in a zone of several maps each one's floor is asked of the game again
-- only once it has moved a few yalms.
local NEAR = { at = -1, list = {}, floors = {} }
C.nearby = NEAR.list
local function dots_wanted()
    if not (cfg.dots_mobs or cfg.dots_npcs or cfg.dots_players) then return false end
    return (cfg.dots_where ~= 'mini' and st.open) or (cfg.dots_where ~= 'main' and C.mini_shown())
end
local function nearby(t, zone, me, party)
    if t - NEAR.at < 0.1 then return end
    NEAR.at = t
    if NEAR.zone ~= zone then NEAR.zone, NEAR.floors = zone, {} end
    local list = {}
    NEAR.list, C.nearby = list, list
    local okc, count = pcall(vana.game.entity_count)
    if not okc or type(count) ~= 'number' then return end
    -- you and your party (by their entities), and who counts as you for a claim (by their ids, whole or the low half)
    local skip, ours = {}, {}
    for i = 1, 18 do
        local m = party.members[i]
        if m and (i == 1 or m.active) then
            if (m.target_index or 0) ~= 0 then skip[m.target_index] = true end
            if (m.id or 0) ~= 0 then ours[m.id], ours[bit.band(m.id, 0xFFFF)] = true, true end
        end
    end
    local z = DATA.zones[zone]
    local floors = z ~= nil and #z.floors > 1
    local mobs, npcs, pcs = cfg.dots_mobs, cfg.dots_npcs, cfg.dots_players
    local started = clock()
    -- (the game keeps players at 0x400 to 0x6FF, monsters and NPCs below and above: only the ranges asked for are read)
    local i, last = 0, count - 1
    if not (mobs or npcs) then i, last = 0x400, math.min(last, 0x6FF) end
    while i <= last do
        if i == 0x400 and not pcs then i = 0x700 end
        local e = i <= last and not skip[i] and vana.game.entity(i) or nil
        if e and e.valid_target and (e.distance or 1e9) <= 3600 and not (e.x == 0 and e.y == 0) then
            local kind
            if bit.band(e.spawn_flags or 0, 0x10) ~= 0 then
                if mobs and (e.hpp or 0) > 0 then kind = 'mob' end
            elseif i >= 0x400 and i < 0x700 then
                if pcs then kind = 'pc' end
            elseif npcs then kind = 'npc' end
            if kind then
                local f = me.floor
                if floors then
                    local c = NEAR.floors[i]
                    local moved = c == nil or c.id ~= e.id or (e.x - c.x) ^ 2 + (e.y - c.y) ^ 2 + (e.z - c.z) ^ 2 > 9
                    if moved then
                        local got = DATA.floor_at(e.x, e.y, e.z)
                        if got == nil or z.by_floor[got] == nil then got = c and c.id == e.id and c.floor or me.floor end
                        c = { id = e.id, x = e.x, y = e.y, z = e.z, floor = got }
                        NEAR.floors[i] = c
                    end
                    f = c.floor
                end
                local cid = kind == 'mob' and (e.claim_id or 0) or 0
                local x, y = DATA.aboard(TRACK.boat, e.x, e.y)
                list[#list + 1] = { kind = kind, x = x, y = y, floor = f, name = e.name,
                    claim = cid ~= 0 and (ours[cid] and 'you' or 'other') or nil }
            end
        end
        i = i + 1
    end
    -- (what a look costs: /vmap stats)
    local ms = (clock() - started) * 1000
    NEAR.ms = NEAR.ms and (NEAR.ms + (ms - NEAR.ms) * 0.1) or ms
end

local function track(t)
    local me = C.me
    me.ok = false
    C.target = nil
    local here, zone = in_world()
    if not here or vana.game.zoning() then
        C.party = {}
        NEAR.list, C.nearby = {}, {}
        return
    end
    local okp, party = pcall(vana.game.party)
    if not okp or party == nil or party.members == nil then return end
    local m1 = party.members[1]
    if m1 == nil or (m1.target_index or 0) == 0 then return end
    local e = vana.game.entity(m1.target_index)
    if e == nil then return end
    local refresh = t - TRACK.floors_at > 0.3
    if refresh then TRACK.floors_at = t end
    if TRACK.zone ~= zone then TRACK.zone, TRACK.floors = zone, {} end
    -- (on a boat the zone slides past you: every place and heading from here on is as the map has it, see DATA.boat)
    local boat = DATA.boat(zone, e.x, e.y)
    TRACK.boat = boat
    me.ok, me.zone, me.z, me.heading, me.name = true, zone, e.z, DATA.aboard_heading(boat, e.heading or 0), m1.name
    me.x, me.y = DATA.aboard(boat, e.x, e.y)
    -- moving: your place changed since the last frame, with a moment's grace so a pause between steps doesn't flicker
    -- (a jump of twenty yalms in one frame is a warp, not a walk)
    if TRACK.px ~= nil and TRACK.pzone == zone then
        local dx, dy = e.x - TRACK.px, e.y - TRACK.py
        local d2 = dx * dx + dy * dy
        if d2 > 0.0004 and d2 < 400 then TRACK.moved_at = t end
    end
    TRACK.px, TRACK.py, TRACK.pzone = e.x, e.y, zone
    -- (C.pretend_moving: a test's switch, for looking at the faded map without walking)
    me.moving = t - (TRACK.moved_at or -10) < 0.4 or C.pretend_moving == true
    local z = DATA.zones[zone]
    local f = floor_of('me', e, refresh)
    -- (a zone of one map has that map whatever the collision says; a floor the table hasn't got falls to the first)
    if z ~= nil then
        if #z.floors == 1 or f == nil or z.by_floor[f] == nil then
            -- between floors (a stair's own collision) the last floor known stands
            if #z.floors > 1 and me.floor ~= nil and z.by_floor[me.floor] ~= nil and me.floor_zone == zone then f = me.floor
            else f = z.floors[1].floor end
        end
    end
    me.floor, me.floor_zone = f or 0, zone
    if TRACK.floors.me ~= nil and C.learn_ways then C.learn_ways(zone) end

    if not (st.open or ns.anim > 0 or ns.open) then return end
    local list = {}
    if cfg.party then
        for i = 2, 18 do
            local m = party.members[i]
            if m and m.active and m.zone == zone and (m.target_index or 0) ~= 0 then
                local pe = vana.game.entity(m.target_index)
                if pe ~= nil and not (pe.x == 0 and pe.y == 0) then
                    local px, py = DATA.aboard(boat, pe.x, pe.y)
                    list[#list + 1] = { name = m.name or '?', job = m.main_job, x = px, y = py, group = math.floor((i - 1) / 6),
                        floor = floor_of('p' .. i, pe, refresh) or me.floor, hpp = m.hpp }
                end
            end
        end
    end
    C.party = list
    if cfg.target then
        local okt, tg = pcall(vana.game.target)
        if okt and tg and tg.active and (tg.index or 0) ~= 0 and tg.index ~= m1.target_index then
            local te = vana.game.entity(tg.index)
            if te ~= nil then
                local tx, ty = DATA.aboard(boat, te.x, te.y)
                C.target = { name = te.name and vana.encoding.from_shift_jis(te.name) or '', x = tx, y = ty,
                    floor = floor_of('t' .. tg.index, te, refresh) or me.floor }
            end
        end
    end
    if dots_wanted() then
        local okn, errn = pcall(nearby, t, zone, me, party)
        if not okn then fail('nearby', errn) end
    elseif #NEAR.list > 0 then
        NEAR.list, C.nearby = {}, {}
    end
end

-------------------------------------------------------------------------------
-- Showing a map
-------------------------------------------------------------------------------

-- Shows `zone`'s map at `floor` (its first with none) in `view` (C the window, N the minimap). opts: at = { mx, my } to
-- centre there, zoom (times the fit), keep_zoom (with `at`: the zoom as it is), follow, keep_history (a step back or
-- forward: nothing is added).
local function show(view, zone, floor, opts)
    opts = opts or {}
    local s, cv = view.st, rawget(view, 'CV')
    local z = DATA.zones[zone]
    if z == nil then return false end
    local f = (floor ~= nil and z.by_floor[floor]) or z.floors[1]
    local changed = s.zone ~= zone or s.floor ~= f.floor
    if changed and s.zone ~= nil and cv then cv.leave() end
    s.zone, s.floor = zone, f.floor
    s.follow = opts.follow == true
    if changed then
        if s.sel and (s.sel.zone ~= zone or s.sel.floor ~= f.floor) then s.sel = nil end
        if not opts.keep_history then
            for i = #s.history, s.hist_i + 1, -1 do s.history[i] = nil end
            s.history[#s.history + 1] = { zone = zone, floor = f.floor }
            if #s.history > 60 then table.remove(s.history, 1) end
            s.hist_i = #s.history
        end
    end
    if cv then cv.arrive(changed, opts) end
    if view == C then cfg.last.zone, cfg.last.floor = zone, f.floor end
    return true
end
function C.show(zone, floor, opts) return show(C, zone, floor, opts) end
function N.show(zone, floor, opts) return show(N, zone, floor, opts) end

function C.step_history(by)
    local i = st.hist_i + by
    local h = st.history[i]
    if h == nil then return false end
    st.hist_i = i
    return C.show(h.zone, h.floor, { keep_history = true, view = h.view })
end

-- the zone and floor you are in, centred on you, at `zoom` (times the fit; as it is with none)
local function here(view, zoom, follow)
    local me = C.me
    if not me.ok or DATA.zones[me.zone] == nil then
        U.toast('warn', 'No map here', 'The game has no map for this area', 4, 'triangle-exclamation')
        return false
    end
    local f = DATA.floor(me.zone, me.floor)
    local mx, my = DATA.to_map(f, me.x, me.y)
    return view.show(me.zone, me.floor, { at = { mx, my }, follow = follow, zoom = zoom, keep_zoom = true })
end
function C.here(zoom, follow) return here(C, zoom, follow == true or cfg.follow) end
function N.here(zoom) return here(N, zoom, true) end

-- the game's maps, read when they're first wanted
local function ready()
    if DATA.ready then return true end
    local ok, why = DATA.load()
    if not ok then say("can't read the game's maps: " .. tostring(why)) end
    return ok
end

-- Opens or closes the window.
function C.open(on)
    if on == nil then on = not st.open end
    if on and not ready() then return end
    if on then
        local was = st.open
        track(imgui.GetTime())
        st.open = true
        st.pad_mode = 'map'
        if not was then
            st.opened_at = clock()
            -- (at the zoom it was left at; the whole map the first time)
            if not C.here() then
                local z = DATA.zones[cfg.last.zone] and cfg.last.zone or DATA.order[1]
                C.show(z, cfg.last.floor, { at = { DATA.SIZE / 2, DATA.SIZE / 2 }, keep_zoom = true })
            end
        end
    else
        st.open = false
        st.settings_open = false
        config:save()
    end
end

-- Opens or closes the minimap: the map alone, no window round it, for finding your way. It opens on you and follows you.
function C.open_mini(on)
    if on == nil then on = not ns.open end
    if on and not cfg.bare_enabled then
        say('the minimap is turned off: Settings > Minimap > Enable On-Screen Minimap, or /vmap mini enable, turns it on')
        return
    end
    if on and not ready() then return end
    if on then
        if not ns.open then ns.follow = true end
        ns.open = true
        if not cfg.bare_tip then
            cfg.bare_tip = true
            U.toast('accent', 'The minimap', 'Shift + drag moves it, Shift + wheel sizes it; its key again closes it', 9, 'circle-info')
        end
    else
        ns.open, ns.sel = false, nil
        config:save()
        ZOOM.save(true)
    end
end

-- Whether the minimap is on the screen: open, and not put away for the window (a setting) unless the settings are up.
-- (Its own page opens it for real: see mini_page. A minimap seen only while the settings were up went with them, and
-- looked switched on when it wasn't.)
function C.mini_shown()
    if not cfg.bare_enabled or not ns.open then return false end
    return not (st.open and cfg.bare_hide and not st.settings_open)
end
-- the minimap's page in the settings, up: the minimap is opened, so what's set there is seen on it, and it stays once
-- they close
local function mini_page()
    if st.open and st.settings_open and st.set_tab == 'mini' and cfg.bare_enabled and not ns.open then C.open_mini(true) end
end
-- it comes up: on you, unless it was left looking at somewhere else
local function seat_mini()
    local me = C.me
    if ns.zone ~= nil and not ns.follow then return end
    if me.ok and DATA.zones[me.zone] then N.here()
    elseif ns.zone == nil then N.show(DATA.zones[cfg.last.zone] and cfg.last.zone or DATA.order[1], cfg.last.floor) end
end

-- what the two keys do: each opens and closes its own map. (With the minimap put away for the window, its key changes the
-- one for the other.)
function C.toggle(bare)
    if not bare then C.open()
    elseif not cfg.bare_enabled then C.open_mini(true) -- (says how to turn it on)
    elseif st.open and cfg.bare_hide then C.minimize()
    else C.open_mini() end
end
function C.minimize()
    C.open_mini(true)
    C.open(false)
end
-- the window, showing what the minimap does
function C.maximize()
    local V = N.CV.view
    if not st.open then C.open(true) end
    if ns.zone == nil then return end
    C.show(ns.zone, ns.floor, { at = { V.tx, V.ty }, zoom = math.max(1, V.tz / math.max(0.0001, V.fit)), follow = ns.follow and cfg.follow })
end
-- the settings, at the minimap's page
function C.mini_settings()
    if not st.open then C.open(true) end
    if st.open then st.set_tab, st.settings_open = 'mini', true end
end
-- a pin's card, in the window (a small minimap hasn't the room)
function C.open_pin(pin)
    if not st.open then C.open(true) end
    st.settings_open = false
    C.show(pin.zone, pin.floor, { at = { pin.mx, pin.my }, keep_zoom = true })
    C.CV.select(pin)
end

-------------------------------------------------------------------------------
-- Pins
-------------------------------------------------------------------------------

function C.add_pin(zone, floor, mx, my, fields)
    local data = pins_store.data
    local pin = { id = data.next_id, zone = zone, floor = floor, mx = mx, my = my, icon = 'pin', color = 1, title = '', note = '',
        at = os.time() }
    for k, v in pairs(fields or {}) do pin[k] = v end
    data.next_id = data.next_id + 1
    data.pins[#data.pins + 1] = pin
    pin.born = clock() -- (the fall-in; not saved as anything that matters)
    C.save_pins()
    return pin
end

function C.remove_pin(pin)
    local list = C.pins()
    for i, p in ipairs(list) do
        if p == pin or (p.id == pin.id and pin.id ~= nil) then table.remove(list, i) break end
    end
    if st.sel == pin then st.sel = nil end
    if ns.sel == pin then ns.sel = nil end
    C.save_pins()
end

-- the square a pin is in, as the game names it
function C.square(pin)
    local sq = DATA.grid_of_map(pin.mx, pin.my)
    return sq
end

function C.token(pin)
    -- (in English: the token is plain ASCII, and a Japanese name would leave nothing of itself in it)
    local ok, name = pcall(vana.ashita.string, 'zones.names', pin.zone, 2)
    return K.token(pin, ok and type(name) == 'string' and name ~= '' and name or C.zone_name(pin.zone), C.square(pin))
end

local CHANNELS = {
    { id = 's', name = 'Say', cmd = '/s ' }, { id = 'p', name = 'Party', cmd = '/p ' }, { id = 'l', name = 'Linkshell', cmd = '/l ' },
    { id = 'l2', name = 'Linkshell 2', cmd = '/l2 ' }, { id = 'sh', name = 'Shout', cmd = '/sh ' }, { id = 't', name = 'Tell', cmd = '/t ' },
}
C.CHANNELS = CHANNELS

-- Puts a pin on a chat line: channel 's', 'p', 'l', 'l2', 'sh', 't' (with a name), or nil for the clipboard.
function C.share(pin, channel, name)
    local token = C.token(pin)
    if channel == nil or channel == 'copy' then
        vana.system.set_clipboard(token)
        U.toast('ok', 'Copied', 'Paste the pin into any chat line', 3, 'circle-check')
        return true
    end
    for _, ch in ipairs(CHANNELS) do
        if ch.id == channel then
            if ch.id == 't' then
                name = tostring(name or ''):gsub('[^%a]', '')
                if name == '' then say('share by tell needs a name: /vmap share t <name>') return false end
                vana.chat.run(ch.cmd .. name .. ' ' .. token)
            else
                vana.chat.run(ch.cmd .. token)
            end
            U.toast('ok', 'Pin shared', ch.name .. (ch.id == 't' and (' to ' .. name) or ''), 3, 'paper-plane')
            -- (the game's own copy of what you say isn't a packet: your share is noted here)
            local sent = K.find(token)[1]
            if sent then C.receive(sent, C.me.name or 'You', true) end
            return true
        end
    end
    say('no such channel: ' .. tostring(channel) .. ' (s, p, l, l2, sh, t <name>)')
    return false
end

-- A pin that came through chat: kept in the Shared list (the newest first, the same code once), and offered on a card.
function C.receive(pin, from, own)
    if DATA.ready and DATA.zones[pin.zone] == nil then return end
    local list = C.shared()
    for i, s in ipairs(list) do
        if s.code == pin.code then table.remove(list, i) break end
    end
    local entry = { code = pin.code, zone = pin.zone, floor = pin.floor, mx = pin.mx, my = pin.my, icon = pin.icon, color = pin.color,
        title = pin.title or '', from = from or '', at = os.time(), seen = own == true, own = own == true }
    table.insert(list, 1, entry)
    while #list > 40 do table.remove(list) end
    C.save_pins()
    if not own and cfg.cards then
        st.cards[#st.cards + 1] = { entry = entry, at = clock() }
        if #st.cards > 3 then table.remove(st.cards, 1) end
    end
    return entry
end

-- Opens a shared pin on its map, with a ring spreading from it
function C.open_shared(entry)
    if not DATA.ready and not DATA.load() then return false end
    if DATA.zones[entry.zone] == nil then
        say('that pin is in a zone this client has no map for')
        return false
    end
    if not st.open then
        st.open, st.opened_at = true, clock()
        track(imgui.GetTime())
    end
    entry.seen = true
    C.show(entry.zone, entry.floor, { at = { entry.mx, entry.my }, zoom = 2.2 })
    if C.CV then C.CV.select(entry) else st.sel = entry end -- (with its card: Save pin, Share)
    st.pings = { { mx = entry.mx, my = entry.my, at = clock() } }
    return true
end

-------------------------------------------------------------------------------
-- Marks another addon asks for (vana.addons.send): Bestiary's "Show on map"
-------------------------------------------------------------------------------

-- 'mark': { zone, title, sub, color, points = { { x, y, z }, ... } in the server's order (y the height), from = {...} }
-- puts them on the zone's map (each on its floor when you are in that zone, so the game can say which), opens the map
-- there, fitted to them, and rings them. 'clear' takes them off, as does the sender going. A click on a mark sends
-- 'open' back to the sender with `from`.
C.marks = nil

function C.mark(sender, d)
    if type(d) ~= 'table' or type(d.points) ~= 'table' then return false end
    if not DATA.ready and not DATA.load() then return false end
    local zone = tonumber(d.zone)
    local z = zone and DATA.zones[zone]
    if not z then
        say(tostring(d.title or 'That') .. ' is in a zone this client has no map for')
        return false
    end
    local here = C.me.ok and C.me.zone == zone
    local pts = {}
    for _, p in ipairs(d.points) do
        local x, h, y = tonumber(p.x), tonumber(p.y), tonumber(p.z)
        if x and y and not (x == 0 and y == 0 and (h or 0) == 0) then
            local floor = nil
            if #z.floors > 1 and here then
                floor = DATA.floor_at(x, y, h or 0)
                if floor ~= nil and z.by_floor[floor] == nil then floor = nil end
            end
            pts[#pts + 1] = { x = x, y = y, h = h, floor = floor }
        end
    end
    if #pts == 0 then return false end
    C.marks = {
        sender = sender, zone = zone, title = tostring(d.title or ''), sub = d.sub and tostring(d.sub) or nil,
        color = type(d.color) == 'string' and d.color or '#FF9F43', points = pts, from = d.from, at = clock(),
    }
    -- the map on them: the first point's floor, centred on their middle, as close as fits them all
    local f = DATA.floor(zone, pts[1].floor)
    local minx, miny, maxx, maxy = math.huge, math.huge, -math.huge, -math.huge
    for _, p in ipairs(pts) do
        if p.floor == nil or p.floor == f.floor then
            local mx, my = DATA.to_map(f, p.x, p.y)
            minx, miny = math.min(minx, mx), math.min(miny, my)
            maxx, maxy = math.max(maxx, mx), math.max(maxy, my)
        end
    end
    if minx == math.huge then minx, miny, maxx, maxy = 256, 256, 256, 256 end
    local span = math.max(maxx - minx, maxy - miny, 40)
    if not st.open then C.open(true) end
    C.show(zone, f.floor, { at = { (minx + maxx) / 2, (miny + maxy) / 2 }, zoom = math.max(1, math.min(3, 340 / span)),
        reserve_right = tonumber(d.reserve_right) })
    st.follow = false
    -- the areas they make: points within about a grid square of each other are one, highlighted as a whole (calmer
    -- than a ring for each, and it stays): its middle and a radius taking them all in, in map units, per floor
    local groups = {}
    for _, p in ipairs(pts) do
        local pf = DATA.floor(zone, p.floor) or f
        local mx, my = DATA.to_map(pf, p.x, p.y)
        p.mx, p.my, p.mfloor = mx, my, p.floor
        local home = nil
        for _, g in ipairs(groups) do
            if g.floor == p.floor and (g.sx / g.n - mx) ^ 2 + (g.sy / g.n - my) ^ 2 <= 36 * 36 then home = g break end
        end
        if home then
            home.sx, home.sy, home.n = home.sx + mx, home.sy + my, home.n + 1
            home.pts[#home.pts + 1] = p
        else
            groups[#groups + 1] = { sx = mx, sy = my, n = 1, floor = p.floor, pts = { p } }
        end
    end
    local areas = {}
    for _, g in ipairs(groups) do
        local cx, cy = g.sx / g.n, g.sy / g.n
        local r = 0
        for _, p in ipairs(g.pts) do r = math.max(r, math.sqrt((p.mx - cx) ^ 2 + (p.my - cy) ^ 2)) end
        areas[#areas + 1] = { mx = cx, my = cy, r = math.max(10, r + 7), floor = g.floor }
    end
    C.marks.areas = areas
    st.pings = nil
    return true
end

-- a mark clicked: its sender opens its page
function C.mark_click()
    local mk = C.marks
    if mk and mk.sender == nil and C.BT then
        C.BT.mark_clicked(mk.from) -- (ours: the Monsters tab's)
    elseif mk and mk.sender and vana.addons and vana.addons.send then
        pcall(vana.addons.send, mk.sender, 'open', mk.from or { zone = mk.zone, name = mk.title })
    end
end

-------------------------------------------------------------------------------
-- On CatsEyeXI: the monster card and the Monsters tab (bestiary/: once the Bestiary addon). The card is its own window
-- with its own settings (settings\addons\vanamaps\bestiary.json); the tab and its pages live in this window.
-------------------------------------------------------------------------------

C.BESTIARY = require('bestiary.card')(C)
C.BT = require('bestiary.tab')(C)

if vana.addons and vana.addons.send then
    vana.events.on('addon_message', function (e)
        if e.topic == 'mark' then
            local ok, err = pcall(C.mark, e.from, e.data)
            if not ok then fail('mark', err) end
        elseif e.topic == 'clear' and C.marks and C.marks.sender == e.from then
            C.marks = nil
        end
    end)
    vana.events.on('addon_unloaded', function (e)
        if C.marks and C.marks.sender == e.name then C.marks = nil end
    end)
end

-------------------------------------------------------------------------------
-- Ways into the neighbouring zones, and the teleport crystals
-------------------------------------------------------------------------------

-- exits.lua has each zone's ways out (the middle of the box you walk into, from the zone's own file). Which map of a zone with several one is on is the game's to say: exits.lua carries what it said when
-- the zones were visited, and one it hasn't got is asked of the game the first time you are in that zone, and kept.
local EXITS = require('exits')
-- crystals.lua has each zone's Home Points and Telepoints, their floors known or learnt the same way.
local CRYSTALS = require('crystals')
local WAYS = { cache = {}, crystals = {}, rev = 0, tried = {}, done = nil }
local function way_key(zone, e) return string.format('%d:%.1f:%.1f', zone, e[1], e[2]) end

-- the floor of a spot of zone `z`: the file's, what the game has said, or the only one there is; nil while it isn't known
local function spot_floor(z, key, floor)
    if floor == nil or z.by_floor[floor] == nil then floor = learned.data.exits[key] end
    if #z.floors == 1 then floor = z.floors[1].floor end
    if floor ~= nil and z.by_floor[floor] == nil then floor = nil end
    return floor
end

-- a zone's ways out: { x, y, h, to, floor, zone, key, id }, floor nil while it isn't known
function C.ways(zone)
    local hit = WAYS.cache[zone]
    if hit and hit.rev == WAYS.rev then return hit.list end
    local z = DATA.zones[zone]
    local list = {}
    if z then
        for i, e in ipairs(EXITS[zone] or {}) do
            if DATA.zones[e[4]] then
                local key = way_key(zone, e)
                list[#list + 1] = { x = e[1], y = e[2], h = e[3], to = e[4], floor = spot_floor(z, key, e[5]), zone = zone, key = key, id = zone .. '/' .. i }
            end
        end
    end
    WAYS.cache[zone] = { rev = WAYS.rev, list = list }
    return list
end

-- the one floor of the zone whose map a spot is on at all (inside its grid), nil when it's on several
local function only_floor(z, x, y)
    local found = nil
    for _, f in ipairs(z.floors) do
        local mx, my = DATA.to_map(f, x, y)
        if mx >= 16 and mx <= 496 and my >= 16 and my <= 496 then
            if found ~= nil then return nil end
            found = f.floor
        end
    end
    return found
end

-- a zone's teleport crystals: { x, y, h, name, floor, key, id }, floor nil while it isn't known
function C.crystals(zone)
    local hit = WAYS.crystals[zone]
    if hit and hit.rev == WAYS.rev then return hit.list end
    local z = DATA.zones[zone]
    local list = {}
    if z then
        for i, c in ipairs(CRYSTALS[zone] or {}) do
            local key = way_key(zone, c)
            list[#list + 1] = { x = c[1], y = c[2], h = c[3], name = c[4] > 0 and 'Home Point #' .. c[4] or 'Telepoint',
                floor = spot_floor(z, key, c[5]) or only_floor(z, c[1], c[2]), zone = zone, key = key, id = zone .. '/' .. i }
        end
    end
    WAYS.crystals[zone] = { rev = WAYS.rev, list = list }
    return list
end

-- In the zone you are in: the floor of one way out or crystal that isn't known yet, asked of the game (one a frame; the answer
-- is the collision's under that spot). Returns how many it has learnt this time round.
local function learn_ways(zone)
    local z = DATA.zones[zone]
    if z == nil or #z.floors < 2 or WAYS.done == zone then return 0 end
    for _, list in ipairs({ C.ways(zone), C.crystals(zone) }) do
        for _, w in ipairs(list) do
            if w.floor == nil and not WAYS.tried[w.key] then
                WAYS.tried[w.key] = true
                local f = DATA.floor_at(w.x, w.y, w.h)
                if f ~= nil and z.by_floor[f] ~= nil then
                    learned.data.exits[w.key] = f
                    WAYS.rev = WAYS.rev + 1
                    WAYS.save = true
                    return 1
                end
                return 0
            end
        end
    end
    WAYS.done = zone
    if WAYS.save then WAYS.save = nil learned:save() end
    return 0
end
C.learn_ways = learn_ways

-- Opens the neighbour a way leads to: its whole map, on the floor you would come out on, a ring spreading from each
-- place you could come out
local function go_way(view, w)
    local s = view.st
    local out, floor = {}, nil
    for _, o in ipairs(C.ways(w.to)) do
        if o.to == w.zone then
            out[#out + 1] = o
            if floor == nil and o.floor ~= nil then floor = o.floor end
        end
    end
    if not view.show(w.to, floor, { follow = false }) then return false end
    local f = DATA.floor(w.to, s.floor)
    s.pings = {}
    for _, o in ipairs(out) do
        if o.floor == nil or o.floor == s.floor then
            local mx, my = DATA.to_map(f, o.x, o.y)
            s.pings[#s.pings + 1] = { mx = mx, my = my, at = clock() }
        end
    end
    return true
end
function C.go_way(w) return go_way(C, w) end
function N.go_way(w) return go_way(N, w) end

-------------------------------------------------------------------------------
-- The key
-------------------------------------------------------------------------------

local KEYS = { capture = false, note = nil }
C.KEYS = KEYS

-- cfg.key is the key as /bind spells it, modifiers first ('m', '^m' for Ctrl+M, '!f5'); the bind adds '%': only while
-- the chat line is closed
local function split_key(key)
    key = tostring(key or ''):lower()
    local mods, name = key:match('^([%^!@#%+~]*)(.-)$')
    return mods or '', name or ''
end
local function spec_of(key) return '%' .. key end

function KEYS.label(key)
    local mods, name = split_key(key)
    if name == '' or name == 'none' then return 'No key' end
    local out = {}
    if mods:find('^', 1, true) then out[#out + 1] = 'Ctrl' end
    if mods:find('!', 1, true) then out[#out + 1] = 'Alt' end
    if mods:find('+', 1, true) or mods:find('~', 1, true) then out[#out + 1] = 'Shift' end
    if mods:find('@', 1, true) then out[#out + 1] = 'Win' end
    out[#out + 1] = name:upper()
    return table.concat(out, ' + ')
end

-- ' (Shift + M)' for a button that does what a key does; nothing with no key set
function KEYS.hint(field)
    local label = KEYS.label(cfg[field])
    return label ~= 'No key' and ' (' .. label .. ')' or ''
end

-- the two keys: the window's, and the minimap's
local SLOTS = { { id = 'main', cfg = 'key', pad = 'pad_key', cmd = '/vanamaps toggle' },
    { id = 'bare', cfg = 'bare_key', pad = 'bare_pad_key', cmd = '/vanamaps bare' } }
local SLOT = { main = SLOTS[1], bare = SLOTS[2] }
KEYS.bound, KEYS.notes = {}, {}

function KEYS.unbind()
    for _, key in pairs(KEYS.bound) do pcall(vana.binds.remove, spec_of(key)) end
    KEYS.bound = {}
end

function KEYS.bind()
    KEYS.unbind()
    KEYS.notes = {}
    local ok, list = pcall(vana.binds.list)
    for _, slot in ipairs(SLOTS) do
        local key = tostring(cfg[slot.cfg] or ''):lower()
        local mods, name = split_key(key)
        if slot.id == 'bare' and not cfg.bare_enabled then name = '' end -- (the minimap turned off: its key is free)
        if name ~= '' and name ~= 'none' then
            local note = nil
            -- a key the player (or another addon) already gave a job keeps it
            if ok and type(list) == 'table' then
                local ctrl, alt, shift = mods:find('^', 1, true) ~= nil, mods:find('!', 1, true) ~= nil, (mods:find('+', 1, true) or mods:find('~', 1, true)) ~= nil
                for _, b in ipairs(list) do
                    local same = (b.ctrl == true) == ctrl and (b.alt == true) == alt and (b.shift == true) == shift and not b.win and not b.apps
                    if same and tostring(b.key):lower() == name and not tostring(b.command):find('/vanamaps', 1, true) then
                        note = KEYS.label(key) .. ' already runs ' .. tostring(b.command)
                    end
                end
            end
            for _, other in pairs(KEYS.bound) do
                if other == key then note = KEYS.label(key) .. ' is the other key already' end
            end
            if note == nil then
                local made, why = vana.binds.add(spec_of(key), slot.cmd)
                if made then KEYS.bound[slot.id] = key else note = tostring(why) end
            end
            KEYS.notes[slot.id] = note
        end
    end
    KEYS.note = KEYS.notes.main
end

-- The minimap turned on or off. Off, there's none: it closes, nothing opens it (the key, the controller button, the
-- window's minimize button, game start), and its key and button go back to the game.
function C.use_mini(on)
    on = on == true
    if cfg.bare_enabled == on then return end
    if not on then C.open_mini(false) end
    cfg.bare_enabled = on
    if not KEYS.capture then KEYS.bind() end
    config:save()
    if on then C.open_mini(true) end -- (turned on, it's on the screen)
end

-- While one of our text boxes has the keyboard, the keys type their letter instead of closing the map
function KEYS.frame()
    local typing = G.typing()
    if typing and next(KEYS.bound) ~= nil then
        KEYS.held = true
        KEYS.unbind()
    elseif not typing and KEYS.held then
        KEYS.held = nil
        KEYS.bind()
    end
end

-- "Press a key or a button": one capture for both. VanaCore's capture, once a key has answered it, keeps every key from
-- the game until it is ended, so it is ended whatever way the settings page goes (the window closed by B, Escape, the
-- close button or the key, a zone change, the addon unloaded): the page marks each frame it draws the row, and a
-- capture whose row went undrawn is ended at the next frame.
function KEYS.end_capture()
    if KEYS.capture then
        pcall(vana.binds.capture_end)
        KEYS.quiet_until = math.max(KEYS.quiet_until or -1, clock() + 0.25) -- (Escape, B: the window doesn't take them too)
    end
    KEYS.capture = false
    KEYS.bind()
end

-- while a press of the controller's was taken (a capture's answer or a bound button), the window's own controller
-- handling rests a moment: the same press is in the controller's read the window works from (PAD), and Start would
-- open the settings, B close the window
KEYS.quiet_until, KEYS.taken = -1, {}
function KEYS.quiet() return KEYS.capture ~= false or clock() < KEYS.quiet_until end

-- a controller button: 'pad:start' (XInput), 'joy:7' (a DirectInput controller's eighth button)
local PAD_NAME = { [0] = 'up', [1] = 'down', [2] = 'left', [3] = 'right', [4] = 'start', [5] = 'back', [6] = 'l3', [7] = 'r3',
    [8] = 'l1', [9] = 'r1', [12] = 'a', [13] = 'b', [14] = 'x', [15] = 'y', [16] = 'l2', [17] = 'r2' }
local PAD_LABEL = { up = 'D-pad up', down = 'D-pad down', left = 'D-pad left', right = 'D-pad right', start = 'Start', back = 'Back',
    l3 = 'L3', r3 = 'R3', l1 = 'LB (L1)', r1 = 'RB (R1)', a = 'A (Cross)', b = 'B (Circle)', x = 'X (Square)', y = 'Y (Triangle)',
    l2 = 'LT (L2)', r2 = 'RT (R2)' }
function KEYS.pad_label(id)
    id = tostring(id or '')
    local kind, name = id:match('^(%a+):(.+)$')
    if kind == 'pad' then return PAD_LABEL[name] or name end
    if kind == 'joy' and tonumber(name) then return 'Button ' .. (tonumber(name) + 1) end
    return nil
end

-- a press or release of a control; true keeps it from the game (and from ImGui: VanaCore feeds ImGui what the game gets)
local function pad_control(id, down, rest)
    if KEYS.taken[id] then
        -- a press that was ours stays ours until the control is at rest again: the game never sees half of it
        if rest then KEYS.taken[id] = nil return false end
        return true
    end
    if not down then return false end
    if KEYS.capture then
        local slot = SLOT[KEYS.capture]
        KEYS.taken[id] = true
        KEYS.quiet_until = clock() + 0.4
        if slot then
            cfg[slot.pad] = id
            for _, other in ipairs(SLOTS) do
                if other ~= slot and cfg[other.pad] == id then cfg[other.pad] = 'none' end
            end
            config:save()
        end
        KEYS.end_capture()
        return true
    end
    for _, slot in ipairs(SLOTS) do
        if cfg[slot.pad] == id and (slot.id ~= 'bare' or cfg.bare_enabled) then
            local okw, world = pcall(vana.game.world)
            if (okw and world and world.chat_open) or G.typing() then return false end
            KEYS.taken[id] = true
            KEYS.quiet_until = clock() + 0.4
            KEYS.fire = slot.id
            return true
        end
    end
    return false
end

local TRIGGER_DOWN = 100
function KEYS.on_xinput_button(e)
    local control, v = tonumber(e.button) or -1, tonumber(e.state) or 0
    local name = PAD_NAME[control]
    if name == nil then return false end
    local down = control >= 16 and v > TRIGGER_DOWN or (control < 16 and v ~= 0)
    return pad_control('pad:' .. name, down, v == 0)
end

function KEYS.on_dinput_button(e)
    local off, v = tonumber(e.button) or -1, tonumber(e.state) or 0
    if off == 32 and KEYS.capture then
        return v >= 0 and v < 36000 -- the hat (the D-pad) waits while a button is asked for
    end
    if off < 48 or off >= 48 + 128 then return false end
    local down = bit.band(v, 0x80) ~= 0
    return pad_control('joy:' .. (off - 48), down, not down)
end

-- A keyboard that types straight into the chat line (the game's full-keyboard layout: any letter opens the line with
-- that letter in it) would lose the letter M to a bare M bind. It can't be asked of the game, so it is watched for:
-- when plain letters keep opening the chat line (four different ones: a compact keyboard has only a shortcut or two
-- that do), the map's key becomes Ctrl+M, once, and the player is told. A key the player then picks is theirs.
local LAYOUT = { at = -1, letter = 0, seen = {}, count = 0 }
local ffi_ok, ffi = pcall(require, 'ffi')
if ffi_ok then pcall(ffi.cdef, 'short __stdcall GetKeyState(int key);') end
local function modifier_down()
    if not ffi_ok then return false end
    local ok, down = pcall(function ()
        local u = ffi.load('user32')
        return u.GetKeyState(0x11) < 0 or u.GetKeyState(0x12) < 0 or u.GetKeyState(0x5B) < 0
    end)
    return ok and down
end

vana.events.on('key', function (wparam, lparam, blocked)
    if cfg.layout_checked or blocked or wparam < 0x41 or wparam > 0x5A then return end
    if lparam < 0 or lparam >= 0x80000000 then return end -- a release
    -- only a letter on its own, or with Shift (a capital), can swallow typing
    local risky = false
    for _, field in ipairs({ 'key', 'bare_key' }) do
        local mods, name = split_key(cfg[field])
        if #name == 1 and not mods:find('[%^!@#]') then risky = true end
    end
    if not risky then return end
    local okw, world = pcall(vana.game.world)
    if okw and world and world.chat_open then return end
    if modifier_down() then return end
    LAYOUT.at, LAYOUT.letter = clock(), wparam
end)

vana.events.on('chat_input_open', function ()
    if cfg.layout_checked or clock() - LAYOUT.at > 0.15 then return end
    LAYOUT.at = -1
    if not LAYOUT.seen[LAYOUT.letter] then
        LAYOUT.seen[LAYOUT.letter] = true
        LAYOUT.count = LAYOUT.count + 1
    end
    if LAYOUT.count >= 4 then
        local was = KEYS.label(cfg.key)
        cfg.layout_checked = true
        for _, field in ipairs({ 'key', 'bare_key' }) do
            local mods, name = split_key(cfg[field])
            if #name == 1 and not mods:find('[%^!@#]') then cfg[field] = '^' .. mods .. name end
        end
        KEYS.bind()
        config:save()
        U.toast('accent', 'VanaMaps: the key is ' .. KEYS.label(cfg.key) .. ' now', 'Your keyboard types into chat, so ' .. was .. ' alone would swallow the letter', 9, 'circle-info')
        say('your keyboard types straight into the chat line, so the map now opens with ' .. KEYS.label(cfg.key) .. ' instead of ' .. was ..
            ' alone (change it in /vmap settings)')
    end
end)

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

-- (in the kit's units; min_side: the least width with the lists shown; min_preview: a teleport list's preview's least side; pad: from the window's edge to what's in it)
local W = { min_w = 580, min_side = 740, min_h = 420, min_preview = 280, pad = 12, radius = 14 }

local function auto_scale()
    local _, sh = vana.ui.screen()
    return math.max(60, math.min(250, math.floor((sh or 1080) / 1080 * 100 / 5 + 0.5) * 5))
end
C.auto_scale = auto_scale

local function scale_now()
    return (cfg.scale and cfg.scale > 0) and cfg.scale or auto_scale()
end
C.scale_now = scale_now -- (the Bestiary's settings are drawn at the map's size, not the card's)

local function draw_header(dl, x, y, w, win_h, t)
    local h = S(44)
    G.backdrop(dl, x, y, w, win_h, h + S(16), t, S(W.radius))
    local mid = y + S(23)
    G.icon(dl, x + S(25), mid - S(1.5), G.CP.map_pin, U.mix(P.accent, P.cyan, 0.5 + 0.5 * math.sin(t * 1.3)), T.h2)

    local size, gap = math.floor(S(26) + 0.5), math.floor(S(5) + 0.5) -- (whole pixels, so they're spaced alike)
    local ix, iy = math.floor(x + w - S(W.pad) + 0.5) - size, mid - size / 2
    local right = ix - (size + gap) * (st.preview and 0 or 7) - S(10)

    -- one line: the zone's name, cut to the room there is, then its region and whether you are there where they fit
    local zone = st.zone
    local name = zone and C.zone_name(zone) or 'VanaMaps'
    local sx = x + S(43)
    local room = right - sx
    local title = U.fit(name, F.dispb, T.h1, math.max(S(20), room))
    if title == name and not title:find('[\128-\255]') then
        U.gradient_text(dl, sx, mid - S(10.5), title, P.text, U.mix(P.accent, P.text, 0.35), F.dispb, T.h1)
    else
        U.text(dl, sx, mid - S(10.5), title, P.text, F.dispb, T.h1) -- (the gradient goes by the byte, and would break the ellipsis or a Japanese name)
    end
    local tw = U.measure(title, F.dispb, T.h1)
    sx, room = sx + tw + S(14), room - tw - S(14)
    if zone then
        local short, region = C.region_name(zone)
        region = region or 'Uncharted'
        local rw = U.measure(region, F.text, T.small)
        if rw > room and short then region, rw = short, U.measure(short, F.text, T.small) end
        if rw <= room then
            U.text_mid(dl, sx, mid + S(1), region, P.dim, F.text, T.small)
            sx, room = sx + rw + S(14), room - rw - S(14)
        end
        if C.me.ok and C.me.zone == zone then
            local here = 'You are here'
            if U.measure(here, F.text, T.small) + S(11) <= room then
                dl:AddCircleFilled({ sx + S(3), mid + S(1) }, S(2.5), U.u32(P.cyan), 12)
                U.text_mid(dl, sx + S(11), mid + S(1), here, P.dim, F.text, T.small)
            end
        end
    end

    if G.icon_button(dl, '##vm_close', ix, iy, size, G.CP.xmark, P.dim, G.close_hint()) then C.open(false) end
    if st.preview then return h end -- (a teleport list's: the place is the list's to pick)
    ix = ix - size - gap
    if G.icon_button(dl, '##vm_settings', ix, iy, size, G.CP.gear, st.settings_open and P.accent or P.dim, 'Settings', st.settings_open) then
        st.settings_open = not st.settings_open
    end
    if cfg.bare_enabled then
        ix = ix - size - gap
        if G.icon_button(dl, '##vm_min', ix, iy, size, G.CP.minimize, P.dim, 'Minimize to the minimap' .. KEYS.hint('bare_key')) then KEYS.fire = 'min' end
    end
    ix = ix - size - gap
    if G.icon_button(dl, '##vm_side', ix, iy, size, G.CP.bars, cfg.sidebar and P.accent or P.dim, 'Zones, pins and shared pins', cfg.sidebar) then
        C.show_side(not cfg.sidebar)
        st.settings_open = false
    end
    ix = ix - size - gap
    local unseen = C.unseen()
    if G.icon_button(dl, '##vm_inbox', ix, iy, size, G.CP.inbox, unseen > 0 and '#FFD166' or P.dim, 'Pins shared with you') then
        C.show_side(true)
        cfg.side_tab, st.settings_open = 'shared', false
    end
    if unseen > 0 then
        dl:AddCircleFilled({ ix + size - S(3), iy + S(3) }, S(6), U.u32('#FFD166'), 16)
        U.text_center(dl, ix + size - S(10), iy + S(3), S(14), tostring(unseen), P.ink, F.bold, T.tiny - 2)
    end
    ix = ix - size - gap
    local here = C.me.ok and st.zone == C.me.zone and st.floor == C.me.floor and st.follow
    if G.icon_button(dl, '##vm_here', ix, iy, size, G.CP.locate, here and P.ok or P.dim, 'Where am I?', here) then
        st.settings_open = false
        C.here()
    end
    ix = ix - size - gap
    local fwd = st.history[st.hist_i + 1] ~= nil
    if G.icon_button(dl, '##vm_fwd', ix, iy, size, G.CP.forward, fwd and P.text or P.faint, fwd and 'Forward' or nil) and fwd then C.step_history(1) end
    ix = ix - size - gap
    local back = st.history[st.hist_i - 1] ~= nil
    if G.icon_button(dl, '##vm_back', ix, iy, size, G.CP.back, back and P.text or P.faint, back and 'Back' or nil) and back then C.step_history(-1) end
    return h
end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------

local SET = { scale_edit = nil, tabs = { { 'main', 'Main Viewer', G.CP.map }, { 'mini', 'Minimap', G.CP.compass } } }
local ROW, LBL = 26, 92 -- (a row's height, and where its control starts after its name)

-- what both pages are built of: a row's name, small print (returns where it ends), and a key's row
local KIT = { ROW = ROW, LBL = LBL }
function KIT.key_name(field) return KEYS.label(cfg[field]) end
function KIT.label(dl, x, y, text) U.text_mid(dl, x, y + S(ROW) / 2, text, P.dim, F.text, T.small) end
function KIT.small(dl, x, y, text, w, color)
    for _, line in ipairs(U.wrap(text, F.text, T.tiny, w)) do
        U.text(dl, x, y, line, color or P.faint, F.text, T.tiny)
        y = y + S(14)
    end
    return y
end

-- Returns where the row ends, and whether a setting changed
function KIT.key_row(dl, rx, ry, col, slot, field, text)
    local changed = false
    local pad_field = SLOT[slot].pad
    KIT.label(dl, rx, ry, text)
    -- (its buttons start at the column, or after a name longer than it)
    local cx = math.max(S(LBL), U.measure(text, F.text, T.small) + S(12))
    local capturing = KEYS.capture == slot
    if capturing then KEYS.drawn_at = imgui.GetFrameCount() end
    local shown = capturing and 'Press a key or button…' or KEYS.label(cfg[field])
    if G.box_button(dl, '##vm_key_' .. slot, rx + cx, ry + S(1), S(156), S(24), shown, capturing and '#FFD166' or P.accent, 'ghost') then
        if KEYS.capture then
            KEYS.end_capture()
        else
            KEYS.unbind()
            vana.binds.capture_begin()
            KEYS.capture = slot
            KEYS.drawn_at = imgui.GetFrameCount()
        end
    end
    if G.box_button(dl, '##vm_nokey_' .. slot, rx + cx + S(162), ry + S(1), S(52), S(24), 'None', P.dim, 'ghost') then
        if KEYS.capture then KEYS.end_capture() end
        cfg[field] = 'none'
        cfg[pad_field] = 'none'
        cfg.layout_checked = true
        KEYS.bind()
        changed = true
    end
    if capturing then
        local cap = vana.binds.capture()
        if cap and cap.done and cap.key then
            cfg[field] = (cap.ctrl and '^' or '') .. (cap.alt and '!' or '') .. (cap.shift and '+' or '') .. tostring(cap.key):lower()
            cfg.layout_checked = true -- (the player's own pick stands)
            KEYS.end_capture()
            changed = true
        elseif cap and (cap.cancelled or not cap.active) then
            KEYS.end_capture()
        end
    end
    ry = ry + S(ROW + 3)
    local pad = KEYS.pad_label(cfg[pad_field])
    if pad then ry = KIT.small(dl, rx + cx, ry, 'Controller: ' .. pad, col - cx, P.dim) + S(3) end
    if KEYS.notes[slot] then ry = KIT.small(dl, rx, ry, 'Not bound: ' .. KEYS.notes[slot], col, P.warn) + S(3) end
    return ry, changed
end

-- the Main Viewer's page, in two columns (one under the other where the window is narrow). Returns where it ends, and
-- whether a setting changed.
local function settings_page(dl, x, y, w)
    local changed = false
    local one = w < S(700)
    local col = one and w or (w - S(24)) / 2
    local cx, cw = x + S(LBL), col - S(LBL)
    local function label(lx, ly, text) KIT.label(dl, lx, ly, text) end
    local function small(lx, ly, text, lw, color) return KIT.small(dl, lx, ly, text, lw, color) end

    -- left: the look
    local ly = G.section(dl, x, y, col, 'LOOK', G.CP.sliders)
    label(x, ly, 'Theme')
    local themes = {}
    for _, th in ipairs(U.THEMES) do themes[#themes + 1] = { id = th.id, name = th.name } end
    local pick = G.dropdown(dl, '##vm_theme', cx, ly + S(ROW) / 2, cw, themes, cfg.theme)
    if pick ~= cfg.theme then cfg.theme = pick U.apply_theme(pick) changed = true end
    ly = ly + S(ROW)
    label(x, ly, 'Size')
    local auto = cfg.scale == 0
    local auto_w = S(38) + U.measure('Auto', F.text, T.small)
    local v, moved, released = G.slider(dl, '##vm_scale', cx, ly + S(ROW) / 2, cw - auto_w - S(12), SET.scale_edit or scale_now(), 50, 250, '%.0f%%', 5)
    if moved then SET.scale_edit = v end
    if released and SET.scale_edit then cfg.scale = SET.scale_edit SET.scale_edit = nil changed = true end
    local on = G.switch(dl, '##vm_auto', x + col - auto_w, ly + S(ROW) / 2, 'Auto', auto)
    if on ~= auto then cfg.scale = on and 0 or scale_now() changed = true end
    ly = ly + S(ROW)
    label(x, ly, 'Opacity')
    local ov, omoved = G.slider(dl, '##vm_opacity', cx, ly + S(ROW) / 2, cw, cfg.opacity, 40, 100, '%.0f%%', 5)
    if omoved then cfg.opacity = ov changed = true end
    ly = ly + S(ROW)
    label(x, ly, 'Pins')
    local pv, pmoved = G.slider(dl, '##vm_pinsize', cx, ly + S(ROW) / 2, cw, cfg.pin_size, 60, 200, '%.0f%%', 5)
    if pmoved then cfg.pin_size = pv changed = true end
    ly = ly + S(ROW + 8)

    ly = G.section(dl, x, ly, col, 'MAPS', G.CP.layers)
    local packs = DATA.packs()
    label(x, ly, 'Quality')
    local q = G.chips(dl, '##vm_quality', cx, ly + S(ROW) / 2, cw, { { 2048, 'Best' }, { 1024, '1024' }, { 0, "Game's own" } }, cfg.quality)
    if q ~= nil then cfg.quality = q TEX.release_all() changed = true end
    ly = ly + S(ROW + 2)
    ly = small(x, ly, #packs > 0 and ('Map pack found: ' .. table.concat(packs, ' and ') .. ' px') or 'No map pack: the game\'s own maps are shown', col,
        #packs > 0 and P.ok or P.warn) + S(2)
    ly = small(x, ly, 'The HD maps are the XICombinedMaps pack (RadialArcana, the FFXI Remapster Project, Moops\' Remapster Labeled), ' ..
        'installed by the launcher\'s Combined Maps. VanaMaps reads them from your own files.', col)

    ly = G.section(dl, x, ly + S(8), col, 'WHILE YOU MOVE', G.CP.eye)
    label(x, ly, 'Fades to')
    local mv, mmoved = G.slider(dl, '##vm_move', cx, ly + S(ROW) / 2, cw, cfg.move_alpha, 10, 100, '%.0f%%', 5)
    if mmoved then cfg.move_alpha = math.floor(mv / 5 + 0.5) * 5 changed = true end
    ly = ly + S(ROW)
    local pass = G.switch(dl, '##vm_pass', x, ly + S(ROW) / 2, 'Let clicks and camera drags through it', cfg.move_pass)
    if pass ~= cfg.move_pass then cfg.move_pass = pass changed = true end
    ly = ly + S(ROW)

    -- the monster card and the Monsters tab, on CatsEyeXI
    if C.on_cexi and C.on_cexi() and C.BESTIARY then
        local bcfg = C.BESTIARY.cfg
        ly = G.section(dl, x, ly + S(8), col, 'MONSTERS', G.CP.paw)
        local b = G.switch(dl, '##vm_bcard', x, ly + S(ROW) / 2, 'Enable Bestiary Card', bcfg.auto)
        if b ~= bcfg.auto then bcfg.auto = b C.BESTIARY.save() end
        ly = ly + S(ROW)
        b = G.switch(dl, '##vm_bfight', x, ly + S(ROW) / 2, 'Hide during combat', bcfg.hide_engaged)
        if b ~= bcfg.hide_engaged then bcfg.hide_engaged = b C.BESTIARY.save() end
        ly = ly + S(ROW + 2)
        if G.box_button(dl, '##vm_bset', x, ly, S(150), S(24), 'The card\'s settings', P.accent, 'ghost', G.CP.sliders) then
            C.BESTIARY.st.settings = true
        end
        ly = ly + S(ROW + 2)
    end

    -- right: the map's behaviour
    local rx, ry = x + col + S(24), y
    if one then rx, ry = x, ly + S(8) end
    ry = G.section(dl, rx, ry, col, 'ON THE MAP', G.CP.pin)
    local function tog(key, text, field)
        local val = G.switch(dl, key, rx, ry + S(ROW) / 2, text, cfg[field])
        if val ~= cfg[field] then cfg[field] = val changed = true end
        ry = ry + S(ROW)
    end
    tog('##vm_follow', 'Follow me when the map opens', 'follow')
    tog('##vm_party', 'Party and alliance members', 'party')
    tog('##vm_names', 'Their names', 'names')
    tog('##vm_target', 'My target', 'target')
    tog('##vm_dots_mobs', 'Monsters near me (red, orange: yours, purple: another\'s)', 'dots_mobs')
    tog('##vm_dots_npcs', 'NPCs near me (green)', 'dots_npcs')
    tog('##vm_dots_players', 'Other players near me (blue)', 'dots_players')
    if cfg.dots_mobs or cfg.dots_npcs or cfg.dots_players then
        label(rx, ry, 'Dots on')
        local where = G.chips(dl, '##vm_dots_where', rx + S(LBL), ry + S(ROW) / 2, cw, { { 'both', 'Both maps' }, { 'mini', 'Minimap' },
            { 'main', 'Main Viewer' } }, cfg.dots_where or 'both')
        if where ~= nil and where ~= cfg.dots_where then cfg.dots_where = where changed = true end
        ry = ry + S(ROW)
        if cfg.dots_where ~= 'mini' then -- (the minimap's are on its own page)
            label(rx, ry, 'Dot size')
            local dv, dmoved = G.slider(dl, '##vm_dots_size', rx + S(LBL), ry + S(ROW) / 2, cw, cfg.dots_size or 100, 25, 250, '%.0f%%', 5)
            if dmoved then cfg.dots_size = dv changed = true end
            ry = ry + S(ROW)
            label(rx, ry, 'Dot opacity')
            dv, dmoved = G.slider(dl, '##vm_dots_alpha', rx + S(LBL), ry + S(ROW) / 2, cw, cfg.dots_alpha or 100, 10, 100, '%.0f%%', 5)
            if dmoved then cfg.dots_alpha = dv changed = true end
            ry = ry + S(ROW)
        end
        ry = small(rx, ry, 'What the game has about you (about 50 yalms), as it would let you target it. Point at a dot for its name.', col) + S(2)
    end
    tog('##vm_rulers', 'Grid letters and numbers along the edges', 'rulers')
    tog('##vm_exits', 'Ways into neighbouring zones (click one to open its map)', 'exits')
    tog('##vm_crystals', 'Teleport crystals: Home Points and Telepoints', 'crystals')
    ry = G.section(dl, rx, ry + S(8), col, 'YOUR ARROW', G.CP.locate)
    local recoloured
    ry, recoloured = C.MM.color_row(dl, rx, ry, cw, KIT, 'arrow_color')
    changed = changed or recoloured
    label(rx, ry, 'Size')
    local av, amoved = G.slider(dl, '##vm_arrow_size', rx + S(LBL), ry + S(ROW) / 2, cw, cfg.arrow_size or 100, 50, 250, '%.0f%%', 5)
    if amoved then cfg.arrow_size = av changed = true end
    ry = ry + S(ROW)
    ry = G.section(dl, rx, ry + S(8), col, 'SHARED PINS', G.CP.plane)
    tog('##vm_cards', 'A card when someone shares a pin', 'cards')

    ry = G.section(dl, rx, ry + S(8), col, 'KEY AND CONTROLLER', G.CP.gamepad)
    local picked
    ry, picked = KIT.key_row(dl, rx, ry, col, 'main', 'key', 'The map')
    changed = changed or picked
    ry = small(rx, ry + S(2), 'Only while the chat line is closed. /vmap opens it too.', col)
    ry = small(rx, ry, 'A controller button you pick is the map\'s alone: the game no longer gets it.', col) + S(2)
    tog('##vm_menu_map', 'Override Map Menu Button', 'menu_map')
    ry = small(rx + S(38), ry, 'Map in the game\'s main menu opens this window. Pick it again with this open for the game\'s own map and its Wide Scan.', col - S(38)) + S(2)
    tog('##vm_home_map', 'Override Home Point Map', 'home_map')
    ry = small(rx + S(38), ry, 'A Home Point\'s teleport list shows the one you\'re on here, not on the game\'s map.', col - S(38)) + S(2)
    local pad_on = PAD.enabled()
    local pv2 = G.switch(dl, '##vm_pad', rx, ry + S(ROW) / 2, 'Controller in addon windows', pad_on)
    if pv2 ~= pad_on then PAD.set_enabled(pv2) end
    ry = ry + S(ROW)

    -- how the map is worked, across the bottom
    local hy = G.section(dl, x, math.max(ly, ry) + S(8), w, 'HOW IT WORKS', G.CP.info) + S(4)
    local tips = {
        { 'Drag', 'moves the map' }, { 'Wheel', 'zooms about the pointer' }, { 'Double-click', 'centres there and zooms in' },
        { 'Right-click', 'a menu: pin here, share this spot, centre' }, { 'Click a pin', 'its card: title, note, icon, colour, share' },
        { 'Click a zone line', 'opens the neighbouring zone\'s map; the crosshair finds you again' },
        { 'Left stick', 'the pointer; the right stick moves the map' }, { 'Triggers', 'zoom; the bumpers change floors' },
        { 'Confirm', 'drops a pin, or opens the one under the pointer' }, { 'Options', 'the lists: zones, pins, shared pins' },
        { '/vmap share p', 'the selected pin (or where you stand) to party chat' },
        { KEYS.label(cfg.bare_key), 'the minimap: the map alone, following you' },
    }
    local half = one and #tips or math.ceil(#tips / 2)
    for i, tip in ipairs(tips) do
        local tx = i <= half and x or rx
        local ty = hy + ((i - 1) % half) * S(18)
        U.text(dl, tx, ty, tip[1], P.text, F.semi, T.tiny)
        U.text(dl, tx + S(LBL), ty, U.fit(tip[2], F.text, T.tiny, col - S(LBL)), P.dim, F.text, T.tiny)
    end
    return hy + half * S(18), changed
end

local function settings_body(dl, x, y, w, h)
    U.panel(dl, x, y, w, h, P.glass, 1, S(10), P.line)
    local fy = y + h - S(36)
    local changed = false
    local mini = st.set_tab == 'mini'
    st.set_tab = G.tabs(dl, '##vm_set_tab', x + S(14), y + S(10), math.min(w - S(28), S(340)), S(26), SET.tabs, mini and 'mini' or 'main')
    local py = y + S(40)
    -- (the page scrolls where the window is too short for it; 256: NavFlattened, so the controller's focus goes in)
    imgui.SetCursorScreenPos({ x + S(14), py })
    if imgui.BeginChild(mini and '##vm_settings_mini' or '##vm_settings_page', { w - S(18), fy - py - S(2) }, 256, 0) then
        local ok, err = pcall(function ()
            local ox, oy = imgui.GetCursorScreenPos()
            local bottom
            if mini then bottom, changed = C.MM.page(imgui.GetWindowDrawList(), ox, oy, w - S(28), KIT)
            else bottom, changed = settings_page(imgui.GetWindowDrawList(), ox, oy, w - S(28)) end
            imgui.SetCursorScreenPos({ ox, bottom })
            imgui.Dummy({ 1, S(6) })
        end)
        if not ok then fail('settings', err) end
    end
    imgui.EndChild()

    -- the foot
    dl:AddLine({ x + S(14), fy }, { x + w - S(14), fy }, U.u32(P.line), 1)
    U.text_mid(dl, x + S(14), fy + S(18), 'VanaMaps ' .. addon.version .. '   ·   /vmap help lists the commands', P.faint, F.text, T.tiny)
    -- (this tab's settings alone)
    if G.box_button(dl, '##vm_defaults', x + w - S(14) - S(122), fy + S(6), S(122), S(24), 'Reset this tab', P.dim, 'ghost', G.CP.rotate) then
        for k, val in pairs(DEFAULTS) do
            if k ~= 'last' and k ~= 'collapsed' and k ~= 'sidebar' and k ~= 'side_tab' and k ~= 'layout_checked' and k ~= 'bare_tip' and k ~= 'size' and k ~= 'home_size' and k ~= 'mini_rev'
                and (k:sub(1, 5) == 'bare_') == mini then cfg[k] = val end
        end
        if not mini then
            cfg.size.w, cfg.size.h = DEFAULT_W - (cfg.sidebar and 0 or SIDE + GAP), DEFAULT_H
            cfg.home_size.w, cfg.home_size.h = 440, 440
            U.apply_theme(cfg.theme)
            TEX.release_all()
        end
        KEYS.bind()
        changed = true
    end
    if changed then config:save() end
end

-------------------------------------------------------------------------------
-- The controller
-------------------------------------------------------------------------------

local LEGEND = {
    map = { { 'lstick', 'Pointer' }, { 'rstick', 'Map' }, { 'l2 r2', 'Zoom' }, { 'confirm', 'Pin' }, { 'l1 r1', 'Floor' }, { 'menu', 'Where am I' },
        { 'options', 'Lists' }, { 'cancel', 'Close' } },
    list = { { 'updown', 'Move' }, { 'confirm', 'Open' }, { 'l1 r1', 'Tab' }, { 'options', 'Map' }, { 'cancel', 'Back' } },
    card = { { 'updown left right', 'Move' }, { 'confirm', 'Choose' }, { 'cancel', 'Done' } },
}

local function draw_legend(dl, x, y, w)
    local items = LEGEND[st.pad_mode] or LEGEND.map
    local lw = PAD.legend(dl, -10000, -10000, items, 0)
    PAD.legend(dl, x + (w - lw) / 2, y + S(14), items, 1)
end

local function pad_buttons()
    if G.picking() then
        if PAD.pressed('cancel') then G.close_picker() end
        return
    end
    if st.pad_mode == 'map' then
        if PAD.pressed('options') then
            C.show_side(true)
            st.pad_mode, st.pad_seat = 'list', true
        end
        if PAD.pressed('menu') then C.here() end
        if PAD.pressed('cancel') then
            if st.sel then st.sel = nil elseif st.settings_open then st.settings_open = false else C.open(false) end
        end
        if PAD.pressed('start') then st.settings_open = not st.settings_open end
    elseif st.pad_mode == 'list' then
        if PAD.pressed('options') or PAD.pressed('cancel') then st.pad_mode = 'map' end
        local turn = (PAD.pressed('r1') and 1 or 0) - (PAD.pressed('l1') and 1 or 0)
        if turn ~= 0 and C.SB then C.SB.turn(turn) end
    elseif st.pad_mode == 'card' then
        if PAD.pressed('cancel') then
            st.pad_mode = 'map'
            C.CV.close_card()
        end
    end
end

-------------------------------------------------------------------------------
-- The frame
-------------------------------------------------------------------------------

-- How solid the map is drawn this frame, and whether the mouse goes through it. While you move it fades to the
-- strength set (eased both ways) so the world shows behind it; what's on the map (your arrow, pins, the party) stays
-- nearly solid (C.mark_alpha). Clicks go through only once it has faded, and never in the middle of a drag of ours.
-- `view`: C the window, N the minimap, which has a fade of its own, off unless it's asked for.
function C.fade_now(view, fade)
    local opacity, to, through = cfg.opacity, cfg.move_alpha, cfg.move_pass
    local f = view.st.show_fade and 1 or U.ease(st.move_f or 0)
    if view == N then
        opacity, to, through = C.MM.opacity(), cfg.bare_fade and cfg.bare_move_alpha or 100, cfg.bare_move_pass
    end
    to = to or 40
    local base = fade * math.max(0.4, math.min(1, (opacity or 100) / 100))
    if to >= 100 then f = 0 end
    local alpha = base * U.lerp(1, math.max(0.1, math.min(1, to / 100)), f)
    view.win_alpha = alpha
    view.mark_alpha = math.max(alpha, fade * U.lerp(1, 0.92, f))
    view.pass = through and to < 100 and (st.move_f or 0) > 0.5 and not (view.CV and view.CV.busy())
    return alpha, view.pass
end

local function draw_main(t, dt)
    local sw, sh = vana.ui.screen()
    local legend_h = (PAD.shown() and st.pad_focused and not st.preview) and S(28) or 0
    -- the Monsters tab's pane (CatsEyeXI): the window grows by it, the map keeps its size
    local preview = st.preview == true
    local pane_w = (C.BT and not preview and not st.settings_open and C.BT.pane_shown()) and C.BT.pane_width(dt) or 0
    local extra = pane_w > 0 and (pane_w + S(GAP)) or 0
    local size, min_w, min_h = cfg.size, cfg.sidebar and W.min_side or W.min_w, W.min_h
    if preview then size, min_w, min_h = cfg.home_size, W.min_preview, W.min_preview end
    size.w = math.max(min_w, math.min(size.w, (sw - extra) / U.scale() - 8))
    size.h = math.max(min_h, math.min(size.h, sh / U.scale() - 8 - legend_h / U.scale()))
    local w, h = math.floor(S(size.w) + extra), math.floor(S(size.h) + legend_h)
    imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
    -- (a teleport list's preview is a window of its own to ImGui, so it keeps a place of its own: at first right of the
    -- middle, clear of the game's list at the left)
    local px = preview and math.min(sw - w - S(24), math.floor(sw * 0.5) + S(20)) or math.floor((sw - w) / 2)
    local py = preview and math.floor(sh * 0.12) or math.floor((sh - h) / 2)
    imgui.SetNextWindowPos({ px, py }, U.FIRST_USE_EVER)
    if st.focus_frames and st.focus_frames > 0 then
        imgui.SetNextWindowFocus()
        st.focus_frames = st.focus_frames - 1
    end
    local fade = U.ease(st.anim)
    local alpha, pass = C.fade_now(C, fade)
    U.set_window_alpha(alpha)
    U.push_theme()
    -- (512: no mouse input, while you move: your clicks and camera drags are the game's)
    if imgui.Begin(preview and '##vanamaps_home' or '##vanamaps', nil, U.WINDOW_FLAGS + (pass and 512 or 0) + (st.preview and U.NO_FOCUS or 0)) then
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
            C.window_rect = { x, y, w, h }
            st.pad_focused = imgui.IsWindowFocused(3) or G.picking() -- (a list of its open is a window of its own)
            C.pad_on = PAD.capturing() and st.pad_focused and not KEYS.quiet()
            if C.pad_on then
                pad_buttons()
                PAD.claim()
                if st.pad_mode == 'map' and imgui.Shortcut and not G.picking() then
                    -- Confirm and Cancel are the map's while the pointer is on it, not ImGui's "press the focused thing"
                    pcall(imgui.Shortcut, 637, 4096)
                    pcall(imgui.Shortcut, 635, 4096)
                end
            end
            if PAD.shown() and st.pad_focused and st.pad_mode ~= 'map' and imgui.SetNavCursorVisible then imgui.SetNavCursorVisible(true) end
            -- the header's buttons are the mouse's: the controller has buttons of its own for them
            local no_nav = C.pad_on and imgui.PushItemFlag ~= nil
            if no_nav then imgui.PushItemFlag(2, true) end
            local hy = draw_header(dl, x, y, w, h, t)
            if no_nav then imgui.PopItemFlag() end
            local by = y + hy
            local bh = y + h - by - S(W.pad) - legend_h
            local bx, bw = x + S(W.pad), w - S(W.pad * 2)
            if legend_h > 0 then draw_legend(dl, x, y + h - legend_h - S(4), w) end
            if st.settings_open then
                settings_body(dl, bx, by, bw, bh)
            else
                if cfg.sidebar and not preview then
                    local sbw = S(SIDE)
                    C.SB.draw(dl, bx, by, sbw, bh, t, dt)
                    bx, bw = bx + sbw + S(GAP), bw - sbw - S(GAP)
                end
                local mw = bw - extra
                C.CV.draw(dl, bx, by, mw, bh, t, dt, false)
                if no_nav then imgui.PushItemFlag(2, true) end
                C.CV.floating(dl)
                if no_nav then imgui.PopItemFlag() end
                if pane_w > 0 then C.BT.draw_pane(dl, bx + mw + S(GAP), by, pane_w, bh, t) end
            end
            -- the corner that sizes the window
            local gs = S(14)
            imgui.SetCursorScreenPos({ x + w - gs, y + h - gs })
            imgui.InvisibleButton('##vm_grip', { gs, gs })
            local hot = imgui.IsItemHovered() or imgui.IsItemActive()
            if hot then imgui.SetMouseCursor(6) end
            if imgui.IsItemActive() then
                local mx, my = imgui.GetMousePos()
                size.w = math.max(min_w, (mx - x + S(4) - extra) / U.scale())
                size.h = math.max(min_h, (my - y + S(4) - legend_h) / U.scale())
            end
            for i = 1, 3 do
                local o = S(3) * i
                dl:AddLine({ x + w - S(4), y + h - S(4) - o }, { x + w - S(4) - o, y + h - S(4) }, U.u32(hot and P.accent or P.dim, hot and 0.9 or 0.5), 1)
            end
            if imgui.IsItemDeactivated() then config:save() end
            if imgui.IsWindowFocused(3) and imgui.IsKeyPressed(U.KEY_ESCAPE) and not G.typing() and not G.picking() and not KEYS.quiet() then
                if st.sel then st.sel = nil elseif st.settings_open then st.settings_open = false elseif G.esc_closes() then C.open(false) end
            end
        end)
        if not drew then
            fail('window', err)
            st.errors = (st.errors or 0) + 1
            if st.errors > 30 then
                st.open = false
                say('the map window had a problem and was closed; see logs\\vanacore.log')
            end
        end
    end
    imgui.End()
    U.pop_theme()
    U.set_window_alpha(1)
end

-- The cards for pins that came through chat: a small window of their own by the screen's right edge, so they can be
-- clicked whether or not the map is open
local function draw_cards(t, dt)
    local now = clock()
    for i = #st.cards, 1, -1 do
        if now - st.cards[i].at > 14 or st.cards[i].gone then table.remove(st.cards, i) end
    end
    if #st.cards == 0 then return end
    local sw, sh = vana.ui.screen()
    local w, ch = S(340), S(86)
    local h = (#st.cards) * (ch + S(10))
    local x, y = sw - w - S(24), math.floor(sh * 0.30)
    imgui.SetNextWindowPos({ x - S(10), y - S(10) }, U.ALWAYS)
    imgui.SetNextWindowSize({ w + S(20), h + S(20) }, U.ALWAYS)
    U.push_theme()
    if imgui.Begin('##vanamaps_cards', nil, U.WINDOW_FLAGS + U.NO_SAVE + U.NO_FOCUS) then
        local ok, err = pcall(function ()
            G.begun()
            local dl = imgui.GetWindowDrawList()
            local mg = S(40)
            dl:PushClipRect({ x - mg, y - mg }, { x + w + mg, y + h + mg }, false)
            local cy = y
            for i, card in ipairs(st.cards) do
                local e = card.entry
                local age = now - card.at
                local a = U.ease(math.min(1, age * 4)) * (age > 13 and math.max(0, 14 - age) or 1)
                local cx = x + (1 - U.ease(math.min(1, age * 4))) * S(60)
                local color = K.COLORS[e.color] or K.COLORS[1]
                U.shadow(dl, cx, cy, w, ch, S(14), a)
                U.panel(dl, cx, cy, w, ch, P.glass, 0.97 * a, S(14), U.mix(color, P.line, 0.3), true)
                G.pin(dl, cx + S(32), cy + S(58), S(13), (K.ICON_BY_ID[e.icon] or K.ICONS[1]).cp, color, 1, a, false, t)
                local who = (e.from ~= '' and e.from or 'Someone') .. ' shared a pin'
                U.text(dl, cx + S(60), cy + S(10), U.fit(who, F.disp, T.h2, w - S(100)), color, F.disp, T.h2, a)
                local where = C.zone_name(e.zone) .. ' (' .. C.square(e) .. ')'
                if e.title ~= '' then where = e.title .. '  ·  ' .. where end
                U.text(dl, cx + S(60), cy + S(34), U.fit(where, F.text, T.small, w - S(76)), P.dim, F.text, T.small, a)
                if U.button(dl, '##vm_card_open' .. i, cx + S(60), cy + S(54), S(112), S(24), 'Open map', color, 'ghost', nil, F.semi, T.tiny) then
                    card.gone = true
                    C.open_shared(e)
                    st.focus_frames = 2
                end
                imgui.SetCursorScreenPos({ cx + w - S(30), cy + S(6) })
                local closed, _, hv = U.hit('##vm_card_x' .. i, S(24), S(24), S(12))
                G.icon(dl, cx + w - S(18), cy + S(18), G.CP.xmark, U.mix(P.dim, P.text, hv), T.small, a)
                if closed then card.gone = true end
                local left = math.max(0, 1 - age / 14)
                dl:AddRectFilled({ cx + S(14), cy + ch - S(3) }, { cx + S(14) + (w - S(28)) * left, cy + ch - S(1) }, U.u32(color, 0.5 * a), S(1))
                cy = cy + ch + S(10)
            end
            dl:PopClipRect()
        end)
        if not ok then fail('cards', err) st.cards = {} end
    end
    imgui.End()
    U.pop_theme()
end

-- The game's main menu: its Map opens the window instead (a setting). VanaCore keeps the choice from the game, so it's
-- asked for only while the window can open and isn't: with it up (or the maps unread) Map is the game's own, which is the
-- way to its Wide Scan. The menu is then backed out of, as the player would, so they can walk with the map up.
local MENU = { id = nil, close = nil }
local function menu_map()
    local want = cfg.menu_map and not st.open and DATA.ready and not MENU.failed
    if want and MENU.id == nil then
        local ok, id = pcall(function ()
            return vana.gameui.catch('main_menu', 'select', 'map', function (e)
                C.open(true)
                st.settings_open = false
                MENU.close = { menu = e.menu, till = clock() + 0.6 }
            end)
        end)
        if ok and id then MENU.id = id
        else
            MENU.failed = true
            fail('map button', id or 'not caught')
        end
    elseif not want and MENU.id ~= nil then
        pcall(vana.gameui.off, MENU.id)
        MENU.id = nil
    end
    if MENU.close then
        -- (a menu still marking the choice takes no keys: asked again until it does)
        local ok, done = pcall(vana.gameui.press, MENU.close.menu, nil, 'cancel')
        if not ok or done or clock() > MENU.close.till then MENU.close = nil end
    end
end

-- A Home Point crystal's teleport list: the game shows the place under its cursor on its own map; with the setting on the
-- window shows it instead, and goes back to how it was as the list closes. The list keeps the keys and the controller
-- meanwhile (st.preview). The game's map is hidden, not stopped: it has the place to read (teleports.lua).
local TP = require('teleports')
local HOME = { hidden = false, kind = nil, number = nil, was = nil }

local function home_hide(on)
    if HOME.hidden == on then return end
    local ok, err = pcall(on and vana.gameui.hide or vana.gameui.show, 'mapframe')
    if not ok then
        HOME.failed = true
        fail('home point map', err)
    end
    HOME.hidden = on and ok
end

-- the crystal of ours a place is (its name, and the same picture on the map), or nil
local function crystal_at(p)
    for _, c in ipairs(C.crystals(p.zone)) do
        if (c.x - p.x) ^ 2 + (c.y - p.y) ^ 2 < 36 and math.abs((c.h or 0) - p.h) < 12 then return c end
    end
end

local function home_show(p)
    local z = DATA.zones[p.zone]
    if z == nil then return false end
    local c = crystal_at(p)
    local f = DATA.floor(p.zone, z.by_floor[p.floor] and p.floor or (c and c.floor))
    local first = HOME.was == nil
    if first then
        local V = C.CV.view
        HOME.was = { open = st.open, settings = st.settings_open, zone = st.zone, floor = st.floor, follow = st.follow, sel = st.sel,
            view = { V.tx, V.ty, V.tz / math.max(0.0001, V.fit) }, last = { zone = cfg.last.zone, floor = cfg.last.floor } }
    end
    if not st.open then st.open, st.opened_at = true, clock() end
    st.settings_open, st.preview = false, true
    local mx, my = DATA.to_map(f, p.x, p.y)
    -- (close enough to see what's round it; the next ones at whatever zoom the player has since given it)
    C.show(p.zone, f.floor, { at = { mx, my }, zoom = first and 1.8 or nil, keep_zoom = true, keep_history = true })
    st.sel = nil
    st.spot = { zone = p.zone, floor = f.floor, mx = mx, my = my, name = c and c.name or 'Home Point', crystal = c and c.id, at = clock() }
    return true
end

local function home_end()
    local was = HOME.was
    st.spot, st.preview = nil, nil
    HOME.kind, HOME.number, HOME.was = nil, nil, nil
    if was == nil then return end
    if not was.open then
        cfg.last.zone, cfg.last.floor = was.last.zone, was.last.floor
        if st.open then C.open(false) end
        -- (the list's zoom was its own: the window opens next at the one it was left at)
        local V = C.CV.view
        V.tz = V.fit * was.view[3]
        st.anim = 0 -- (gone at once, as the list is: what fades out would be the window itself, in its own place)
    elseif st.open and was.zone ~= nil then
        C.show(was.zone, was.floor, { view = was.view, follow = was.follow, keep_history = true })
        st.sel, st.settings_open = was.sel, was.settings
    end
end

local function home_map()
    local kind, number = nil, nil
    if cfg.home_map and DATA.ready and not HOME.failed and in_world() then kind, number = TP.shown() end
    if kind == TP.NONE then
        -- none shown yet: a Home Point's list if that's what was spoken to (so the game's map isn't seen first)
        local ok, tg = pcall(vana.game.target)
        local e = ok and tg and tg.active and (tg.index or 0) ~= 0 and vana.game.entity(tg.index) or nil
        if HOME.was ~= nil or (e and tostring(e.name):find('^Home Point')) then home_hide(true) end
        st.spot, HOME.kind, HOME.number = nil, nil, nil
        return
    end
    if kind == TP.HOME_POINT then
        if kind ~= HOME.kind or number ~= HOME.number then
            HOME.kind, HOME.number = kind, number
            local p = TP.place(kind, number)
            -- (a zone this client has no map for: the game's own has nothing better, but it's the game's to say so)
            local shown = p ~= nil and home_show(p)
            if not shown then st.spot = nil end
            home_hide(shown)
        end
        return
    end
    -- no list, or another kind's: the game's map is put back once the one it had up for the list is gone (it fades out)
    if HOME.was ~= nil or st.preview then home_end() end
    if HOME.hidden then
        local ok, w = pcall(vana.gameui.window, 'mapframe')
        if kind ~= nil or not ok or w == nil then home_hide(false) end
    end
end

-- A character is in the world (since the addon was loaded, or since the title screen): the maps are read, and the
-- minimap comes up if it's to.
local START = { due = true, tries = 0, at = 0 }
local function game_start()
    if not START.due or clock() < START.at or not in_world() then return end
    if not DATA.ready then pcall(DATA.load) end
    START.tries, START.at = START.tries + 1, clock() + 1
    if not DATA.ready and START.tries < 5 then return end -- (the client may still be reading its tables: a few more looks)
    START.due = false
    if cfg.bare_start and cfg.bare_enabled and DATA.ready then C.open_mini(true) end
end

vana.events.on('present', function ()
    local t = imgui.GetTime()
    local dt = math.max(0.001, math.min(0.1, imgui.GetIO().DeltaTime or 0.016))
    -- a key capture whose settings row wasn't drawn (the window or the page closed) is ended: see KEYS.end_capture
    if KEYS.capture and imgui.GetFrameCount() - (KEYS.drawn_at or -100) > 2 then KEYS.end_capture() end
    if KEYS.fire then
        local slot = KEYS.fire
        KEYS.fire = nil
        if slot == 'min' then C.minimize() elseif slot == 'max' then C.maximize() elseif slot == 'mini_settings' then C.mini_settings() else C.toggle(slot == 'bare') end
    end
    game_start()
    menu_map()
    local okh, errh = pcall(home_map)
    if not okh then
        fail('home point map', errh)
        HOME.failed = true
        pcall(home_end)
        home_hide(false)
    end
    ZOOM.save()
    mini_page()
    local mini = C.mini_shown()
    for s, on in pairs({ [st] = st.open, [ns] = mini }) do
        s.anim = U.lerp(s.anim, on and 1 or 0, math.min(1, dt * (on and 9 or 14)))
        if s.anim < 0.02 and not on then s.anim = 0 end
    end
    local busy = st.open or st.anim > 0 or ns.anim > 0 or #st.cards > 0 or #U.anim.toasts > 0
    if not busy then
        -- nothing of ours on the screen: the textures go after a while, and nothing else is done
        if st.idle_since == nil then st.idle_since = t end
        if st.idle_since and t - st.idle_since > 45 and TEX.bytes > 0 then TEX.release_all() end
        return
    end
    st.idle_since = nil
    local started = clock()
    st.kit = U.frame(dt, scale_now() / 100, t)
    if not st.kit then return end
    G.frame(dt)
    -- (the minimap leaves the controller to the game: it's for walking by)
    PAD.frame(t, { id = 'vanamaps', capture = function () return st.open and not st.preview end, hold = (st.open and st.pad_mode == 'map') and 'all' or false })
    U.anim.pad_shown = PAD.shown()
    G.no_tips = PAD.shown() -- (a hint by the mouse's pointer says nothing of what the controller is on)
    KEYS.frame()
    local ok, err = pcall(track, t)
    if not ok then fail('track', err) end
    if mini and not ns.up then seat_mini() end
    ns.up = mini
    local any = st.open or mini
    if any or st.anim > 0 or ns.anim > 0 then
        -- following you onto another floor, or into another zone
        local me = C.me
        if me.ok and DATA.zones[me.zone] then
            if st.open and st.follow and (me.zone ~= st.zone or me.floor ~= st.floor) then C.here(nil, true) end
            if mini and ns.follow and (me.zone ~= ns.zone or me.floor ~= ns.floor) then N.here() end
        end
        local moving = any and me.ok and me.moving
        st.move_f = U.lerp(st.move_f or 0, moving and 1 or 0, math.min(1, dt * (moving and 6 or 4)))
        if st.move_f < 0.01 then st.move_f = 0 end
        -- the game's own windows (the main menu, shops, an NPC's choices) go over the minimap, as over the rest of the HUD;
        -- not while the window is up, which is the map you're looking at
        local under = ns.anim > 0 and st.anim <= 0
        if under ~= st.game_on_top and vana.ui and vana.ui.game_on_top then
            st.game_on_top = under
            pcall(vana.ui.game_on_top, under)
        end
        -- (the minimap lies under the window)
        if ns.anim > 0 then C.MM.draw(t, dt) end
        if st.anim > 0 then draw_main(t, dt) else C.window_rect = nil end
        local okd, errd = pcall(G.draw_picker, st.anim > 0 and C.win_alpha or N.win_alpha or 1)
        if not okd then fail('dropdown', errd) end
    end
    draw_cards(t, dt)
    pcall(G.draw_tip, dt)
    local okt, errt = pcall(U.draw_toasts, t)
    if not okt then fail('toasts', errt) end
    -- what a frame of the map costs (/vmap stats)
    local ms = (clock() - started) * 1000
    st.cost = st.cost and (st.cost + (ms - st.cost) * 0.05) or ms
    st.cost_max = math.max((st.cost_max or 0) * 0.995, ms)
end)

-------------------------------------------------------------------------------
-- Chat: pins coming in
-------------------------------------------------------------------------------

-- The chat packet (0x017): its kind at 0x04, the sender's name at 0x08 (15 bytes), the line from 0x17. The game's own
-- copy of what you say isn't a packet, so your own shares are noted as they're sent (text_out).
vana.events.on('packet_in', function (e)
    if e.id ~= 0x017 then return end
    local data = e.data
    if data == nil or #data < 0x18 or not data:find('[Map:', 0x18, true) then return end
    local from = data:sub(0x09, 0x17):match('^[%a]+') or ''
    local line = data:sub(0x18):match('^[^%z]*') or ''
    local me = C.me.name or (vana.game.character())
    for _, pin in ipairs(K.find(line)) do
        local ok, err = pcall(C.receive, pin, from, from ~= '' and from == me)
        if not ok then fail('receive', err) end
    end
end)

vana.events.on('text_out', function (e)
    local line = e.message_modified or e.message
    if type(line) ~= 'string' or not line:find('[Map:', 1, true) then return end
    for _, pin in ipairs(K.find(line)) do pcall(C.receive, pin, C.me.name or 'You', true) end
end)

-------------------------------------------------------------------------------
-- Zoning
-------------------------------------------------------------------------------

vana.events.on('zone_change', function ()
    TRACK.floors = {}
    C.me.floor = nil
    WAYS.done = nil
end)

vana.events.on('logout', function ()
    if st.open then vana.log('logout: the map closes') end
    st.open, ns.open = false, false
    st.sel, ns.sel = nil, nil
    START.due, START.tries = true, 0
    ZOOM.save(true)
end)

-------------------------------------------------------------------------------
-- Commands
-------------------------------------------------------------------------------

local HELP = {
    '/vmap  ·  the map on or off (' .. 'the key in /vmap settings does the same)',
    '/vmap mini  ·  the minimap: the map alone, no window round it, following you (' .. 'its own key does the same)',
    '/vmap mini disable  ·  no minimap at all, its key free for the game;  /vmap mini enable  ·  it back',
    '/vmap here  ·  the zone and floor you are in, centred on you',
    '/vmap zone <name or id>  ·  any zone\'s map',
    '/vmap pin [title]  ·  a pin where you stand',
    '/vmap share [s|p|l|l2|sh|t <name>]  ·  the selected pin, or where you stand, to chat (no channel: copied)',
    '/vmap open <code or line>  ·  opens a shared pin;  /vmap last  ·  the newest one',
    '/vmap key <key|none>  ·  /vmap barekey <key|none>  ·  /vmap scale <pct|auto>  ·  /vmap settings',
}

local function pin_here(title)
    local me = C.me
    if not me.ok or DATA.zones[me.zone] == nil then return nil end
    local f = DATA.floor(me.zone, me.floor)
    local mx, my = DATA.to_map(f, me.x, me.y)
    return { zone = me.zone, floor = f.floor, mx = mx, my = my, icon = 'pin', color = 1, title = title or '', note = '' }
end
C.pin_here = pin_here

vana.events.on('command', function (e)
    local args = {}
    for word in e.command:gmatch('%S+') do args[#args + 1] = word end
    local cmd = (args[1] or ''):lower()
    if cmd ~= '/vanamaps' and cmd ~= '/vmap' and cmd ~= '/vmaps' then return end
    local what = (args[2] or 'toggle'):lower()
    local rest = vana.encoding.from_shift_jis(e.command:match('^%S+%s+%S+%s+(.-)%s*$') or '')
    if not in_world() then
        say('log a character in first')
        return true
    end
    if not DATA.ready then
        local ok, why = DATA.load()
        if not ok then say("can't read the game's maps: " .. tostring(why)) return true end
    end
    pcall(track, imgui.GetTime())
    if what == 'toggle' then C.toggle(false)
    elseif what == 'bare' or what == 'plain' or what == 'mini' or what == 'minimap' then
        local sub = (args[3] or ''):lower()
        if sub == 'enable' or sub == 'disable' then
            C.use_mini(sub == 'enable')
            say(cfg.bare_enabled and ('the minimap is turned on: ' .. KEYS.label(cfg.bare_key) .. ' or /vmap mini opens it')
                or 'the minimap is turned off: nothing opens it, and its key is the game\'s again (/vmap mini enable turns it back on)')
        else C.toggle(true) end
    elseif what == 'on' or what == 'show' then C.open(true)
    elseif what == 'off' or what == 'hide' or what == 'close' then C.open(false)
    elseif what == 'here' or what == 'where' then
        if st.open then C.here() elseif ns.open then N.here() else C.open(true) end
    elseif what == 'zone' or what == 'z' then
        local z = C.find_zone(rest)
        if z == nil then say('no zone with a map matches "' .. rest .. '"') return true end
        if not st.open then st.open, st.opened_at = true, clock() end
        C.show(z)
    elseif what == 'pin' then
        local p = pin_here(rest)
        if p == nil then say('the game has no map for where you stand') return true end
        local pin = C.add_pin(p.zone, p.floor, p.mx, p.my, { title = rest })
        say('pinned ' .. C.zone_name(pin.zone) .. ' (' .. C.square(pin) .. ')' .. (rest ~= '' and (': ' .. rest) or ''))
        if st.open then st.sel = pin end
    elseif what == 'share' then
        local pin = (st.open and st.sel) or (ns.open and ns.sel) or pin_here('')
        if pin == nil then say('nothing to share: the game has no map for where you stand') return true end
        C.share(pin, args[3] and args[3]:lower() or nil, args[4])
    elseif what == 'open' or what == 'link' then
        local pin = K.parse(rest)
        if pin == nil then say('that isn\'t a VanaMaps pin: ' .. rest) return true end
        local entry = nil
        for _, s in ipairs(C.shared()) do if s.code == pin.code then entry = s end end
        entry = entry or C.receive(pin, '', true)
        if entry then C.open_shared(entry) st.focus_frames = 2 end
    elseif what == 'clear' then
        C.marks = nil
        say('marks cleared')
    elseif what == 'monsters' or what == 'bestiary' then
        if C.on_cexi and C.on_cexi() then C.BT.show({}) else say('the Monsters tab is for CatsEyeXI') end
    elseif what == 'last' then
        local entry = C.shared()[1]
        if entry == nil then say('nobody has shared a pin with you yet') return true end
        C.open_shared(entry)
        st.focus_frames = 2
    elseif what == 'key' then
        local key = (args[3] or ''):lower()
        if key == '' then say('the key is ' .. KEYS.label(cfg.key) .. (KEYS.note and (' (not bound: ' .. KEYS.note .. ')') or '')) return true end
        cfg.key = key
        cfg.layout_checked = true
        KEYS.bind()
        config:save()
        say(KEYS.bound.main and ('the map opens with ' .. KEYS.label(key)) or (key == 'none' and 'no key opens the map now' or ('not bound: ' .. tostring(KEYS.note))))
    elseif what == 'barekey' then
        local key = (args[3] or ''):lower()
        if key == '' then say('the minimap\'s key is ' .. KEYS.label(cfg.bare_key) .. (KEYS.notes.bare and (' (not bound: ' .. KEYS.notes.bare .. ')') or '')) return true end
        cfg.bare_key = key
        cfg.layout_checked = true
        KEYS.bind()
        config:save()
        say(KEYS.bound.bare and ('the minimap opens with ' .. KEYS.label(key)) or (key == 'none' and 'no key opens the minimap now' or ('not bound: ' .. tostring(KEYS.notes.bare))))
    elseif what == 'scale' then
        local v = (args[3] or ''):lower()
        if v == 'auto' or v == '0' then cfg.scale = 0
        elseif tonumber(v) then cfg.scale = math.max(50, math.min(250, math.floor(tonumber(v))))
        else say('/vmap scale <50 to 250, or auto>') return true end
        config:save()
    elseif what == 'settings' or what == 'config' then
        -- (asked for with only the minimap up, its own tab)
        if ns.open and not st.open then st.set_tab = 'mini' end
        if not st.open then C.open(true) end
        st.settings_open = true
    elseif what == 'pad' then
        -- a controller's buttons, pretended (testing without one): /vmap pad a | lx=0.8 ly=-0.5 r2 ...
        local names, frames = {}, 4
        for i = 3, #args do
            local k, v = args[i]:match('^(%w+)=([%-%.%d]+)$')
            if k == 'frames' then frames = tonumber(v) or 4
            elseif k then names[k] = tonumber(v)
            else names[args[i]:lower()] = true end
        end
        if next(names) == nil then say(PAD.describe()) else PAD.inject(names, frames) end
    elseif what == 'stats' then
        local s = TEX.stats()
        say(string.format('%d zones with maps, %d maps; %d textures (%.1f MB), %d loaded, last in %.1f ms; a frame of the map takes %.2f ms (%.2f at most lately)',
            #DATA.order, DATA.count, s.textures, s.bytes / 1048576, s.loads, s.last_ms, st.cost or 0, st.cost_max or 0))
        if NEAR.ms then say(string.format('%d dots near you; a look for them takes %.2f ms, ten times a second', #NEAR.list, NEAR.ms)) end
    else
        for _, line in ipairs(HELP) do vana.chat.write(line, 106) end
    end
    return true
end)

vana.events.on('load', function ()
    U.apply_theme(cfg.theme)
    PAD.setup('vanamaps', U)
    vana.events.on('xinput_button', KEYS.on_xinput_button, 'vm_keys_x')
    vana.events.on('dinput_button', KEYS.on_dinput_button, 'vm_keys_d')
    C.MM = require('minimap')(N)
    C.CV = require('canvas')(C)
    N.CV = require('canvas')(N)
    C.SB = require('sidebar')(C)
    KEYS.bind()
end)

vana.events.on('unload', function ()
    if KEYS.capture then pcall(vana.binds.capture_end) end
    KEYS.capture = false
    KEYS.unbind()
    pcall(ZOOM.save, true)
    pcall(PAD.teardown, 'vanamaps')
    pcall(TEX.release_all)
    pcall(U.release_textures)
end)
