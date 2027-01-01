--[[
vanaglow (VanaGlow): a glow on your weapons and armour, trails after your weapons, light sabers, footprints, and sparks when you hit.

How it all looks is a preset: a look for each weapon and piece of armour, the trail, the light saber and the sparks. There's a
Default, and rules put another on by what's going on: in battle, on a mount, in a party, by day or night, indoors, by job, by the
weapon you have in hand. A rule for a weapon or a piece of armour gives that piece alone its preset's look. A preset can be written to a file or copied as text for somebody else, and theirs read in.

Only your own game shows it. Nothing is sent to the server.

In game:
  /vanaglow              the window, on or off (/glow for short)
  /vanaglow mini         the window minimised to a small icon, or back (the icon: click it, drag it)
  /vanaglow on | off     all of it
  /vanaglow <preset>     that preset as the Default
  /vanaglow list         the presets
  /vanaglow export <preset>    its file, to share
  /vanaglow import             the text on the clipboard as a new preset
  /vanaglow status       what's on now and why
  /vanaglow help         this list

How: presets.lua is what a preset holds and the ones there are at first, situations.lua the rules, gear.lua what the player has and
wears, action.lua the hits in the
server's packets, apply.lua what's handed to VanaCore (vana.world.glow, trail, saber, sparks), framing.lua the camera button,
views.lua the window; this file is the settings, the commands and what's going on now.

Settings: settings\addons\vanaglow\<Character>\settings.json; the presets, every character's, are a file each in
settings\addons\vanaglow\presets\, what's exported goes to settings\addons\vanaglow\shared\, and the player's own pictures for
footprints are in settings\addons\vanaglow\pictures\.
--]]

addon.name    = 'vanaglow'
addon.author  = 'vekien'
addon.version = '1.3.1'
addon.desc    = 'VanaGlow: glowing weapons and armour, fire, ice and other elements, weapon trails, light sabers, footprints and sparks, with presets that change by what you are doing.'

if vana.imgui == nil then
    print('vanaglow needs a newer VanaCore.Core.dll (vana.imgui)')
    return
end

local U = require('ui') -- the family's drawing kit (tools/make_ui.py)
local PR = require('presets')
local SI = require('situations')
local I = require('icon')

local V = {
    presets = {}, -- by id
    list = {},    -- { id, preset }, by name
    now = {},     -- what's going on (situations.lua)
    pieces = {},  -- which of the player's pieces have a look of their own (SI.gear)
    id = nil,     -- the player's
    rev = 0,      -- goes up with each change to a preset or setting that shows
    open = false, anim = 0, errors = 0, failed = {},
    picked = nil, -- the preset the window is on
    try = false,  -- the window's preset worn while it's open, whatever the rules say
}

V.SIZE = { w = 710, h = 640, min_w = 664, min_h = 400, most = 4000 } -- the window's: the usual, and the least that all of it fits in

local config = vana.settings.register({
    scope = 'character',
    defaults = {
        enabled = true, default = 'ember', rules = {}, picked = 'ember', page = 'glow', try = true,
        party = 'off',  -- the party's members: 'off', 'same' (what you have on), or a preset's id
        resolution = 2, -- the glow's, 1 to 4
        theme = 'aurora', scale = 0, -- percent; 0 fits the screen
        w = V.SIZE.w, h = V.SIZE.h, -- the window's size, before the scale (its corner is dragged)
        mini = false, icon_x = -1, icon_y = -1, -- minimised to its icon (icon.lua), and where the icon is (-1: not moved)
        icon = {},                               -- how the icon looks
        main_button = false, main_label = 'VanaGlow', -- VanaGlow's button in the game's main menu, and its name there
    },
    changed = function () V.loaded() V.put_main_button() end,
})
local cfg = config.data
V.cfg, V.config = cfg, config

function V.tell(text) vana.chat.write('[VanaGlow] ' .. text, 106) end
function V.fail(where, err)
    if V.failed[where] then return end -- (once each: a frame's failure would fill the log)
    V.failed[where] = true
    vana.log('vanaglow ' .. where .. ': ' .. tostring(err))
end

-------------------------------------------------------------------------------
-- The presets, each in a file of its own: two games open at once don't write over each other's
-------------------------------------------------------------------------------

local function relist()
    V.list = {}
    for id, preset in pairs(V.presets) do V.list[#V.list + 1] = { id = id, preset = preset } end
    table.sort(V.list, function (a, b)
        local x, y = a.preset.name:lower(), b.preset.name:lower()
        if x ~= y then return x < y end
        return a.id < b.id
    end)
    V.rev = V.rev + 1
end

local function file_of(id) return 'presets/' .. id .. '.json' end
function V.save_preset(id)
    local text = vana.json.encode(PR.pack({ V.presets[id] }))
    local ok, why = vana.settings.write(file_of(id), text)
    if not ok then V.fail('save ' .. id, why) end
    return ok
end

-- A preset VanaGlow has come to start with since these were made, given once: given.json says which were, so that one deleted
-- stays deleted
local function give_later(found, fresh)
    local text = vana.settings.read('given.json')
    local given = text ~= nil and vana.json.decode(text) or nil
    if type(given) ~= 'table' then given = {} end
    local add, names = {}, {}
    for _, preset in pairs(found) do names[preset.name:lower()] = true end
    for _, each in ipairs(PR.STARTERS) do
        if PR.LATER[each.id] and given[each.id] ~= true then
            given[each.id] = true
            add[#add + 1] = each
        end
    end
    if #add == 0 or not vana.settings.write('given.json', vana.json.encode(given)) or fresh then return end
    for _, each in ipairs(add) do
        if not names[each.preset.name:lower()] and vana.settings.read(file_of(each.id)) == nil then
            found[each.id] = PR.copy(each.preset)
            V.presets = found
            V.save_preset(each.id)
        end
    end
end

function V.read_presets()
    local folder = vana.settings.folder()
    local names = folder ~= nil and vana.fs.list(folder .. '\\presets', '[a-z0-9_]+\\.json') or {}
    local found, any = {}, false
    for _, name in ipairs(names or {}) do
        local id = name:lower():match('^([a-z0-9_]+)%.json$')
        local text = id ~= nil and vana.settings.read('presets/' .. name) or nil
        local list = text ~= nil and PR.unpack(text, vana.json.decode) or nil
        if list ~= nil then
            found[id], any = list[1], true
        elseif id ~= nil then
            V.fail('preset ' .. name, "it couldn't be read, and is left as it is")
        end
    end
    -- (the ones it starts with are written once: one deleted stays deleted)
    if not any then
        for _, each in ipairs(PR.STARTERS) do found[each.id] = PR.copy(each.preset) end
        V.presets = found
        for _, each in ipairs(PR.STARTERS) do V.save_preset(each.id) end
    end
    give_later(found, not any)
    V.presets = found
    relist()
end

local function taken_names()
    local out = {}
    for _, each in ipairs(V.list) do out[each.preset.name:lower()] = true end
    return out
end

-- A preset added, its name made one no other has. Its id.
function V.add(preset)
    preset = PR.clean(preset)
    preset.name = PR.new_name(preset.name, taken_names())
    local id = PR.new_id(preset.name, V.presets)
    V.presets[id] = preset
    V.save_preset(id)
    relist()
    return id
end
function V.delete(id)
    if V.presets[id] == nil or #V.list <= 1 then return false end
    V.presets[id] = nil
    vana.settings.remove(file_of(id))
    relist()
    if cfg.default == id then cfg.default = V.list[1].id end
    if cfg.picked == id then cfg.picked = cfg.default end
    if cfg.party == id then cfg.party = 'off' end
    config:save()
    return true
end
function V.rename(id, name)
    local preset = V.presets[id]
    name = PR.name(name, preset.name)
    if name == preset.name then return end
    local taken = taken_names()
    taken[preset.name:lower()] = nil
    preset.name = PR.new_name(name, taken)
    V.save_preset(id)
    relist()
end
-- A change made in the window: shown at once, written when `done`
function V.edited(id, done)
    V.rev = V.rev + 1
    if done then V.save_preset(id) end
end
function V.changed()
    V.rev = V.rev + 1
    config:save()
end

-------------------------------------------------------------------------------
-- Sharing
-------------------------------------------------------------------------------

-- The preset's file in the shared folder; what to say of it, and whether it went well
function V.export(id)
    local file = 'shared/' .. V.presets[id].name .. '.json'
    local ok, why = vana.settings.write(file, vana.json.encode(PR.pack({ V.presets[id] })))
    if not ok then return "It couldn't be written: " .. tostring(why), false end
    vana.system.open_folder(vana.settings.folder() .. '\\shared')
    return ('Saved as "%s.json" in the folder that just opened.'):format(V.presets[id].name), true
end
function V.copy(id)
    if vana.system.set_clipboard(vana.json.encode(PR.pack({ V.presets[id] }), true)) then return 'Copied: paste it anywhere to share it.', true end
    return "The clipboard couldn't be used.", false
end
local function import(text)
    local list, why = PR.unpack(text, vana.json.decode)
    if list == nil then return why, false end
    local first = nil
    for _, preset in ipairs(list) do
        local id = V.add(preset)
        first = first or id
    end
    cfg.picked = first
    config:save()
    if #list > 1 then return ('%d presets added.'):format(#list), true end
    return ('"%s" added.'):format(V.presets[first].name), true
end
function V.import_text() return import(vana.system.clipboard()) end
function V.import_file()
    local path = vana.ui.open_file('A VanaGlow preset', '*.json')
    if path == nil then return nil end
    local file = io.open(path, 'rb')
    if file == nil then return "That file couldn't be opened.", false end
    local text = file:read(PR.TEXT_MOST + 1)
    file:close()
    return import(text)
end

-------------------------------------------------------------------------------
-- The player's own pictures, for footprints: the PNGs in a folder of theirs
-------------------------------------------------------------------------------

V.pictures = {} -- { file, name }, by name
function V.read_pictures()
    local folder = vana.settings.folder()
    local files = folder ~= nil and vana.fs.list(folder .. '\\pictures', '.+\\.[pP][nN][gG]') or {}
    V.pictures = {}
    for _, file in ipairs(files or {}) do
        if PR.picture(file) ~= '' then V.pictures[#V.pictures + 1] = { file, file:sub(1, -5) } end
    end
    table.sort(V.pictures, function (a, b) return a[1]:lower() < b[1]:lower() end)
    V.X.look_again()
end
function V.picture_path(file)
    local folder = file ~= '' and vana.settings.folder() or nil
    return folder ~= nil and folder .. '\\pictures\\' .. file or nil
end
-- The folder shown, made the first time; what to say of it, and whether it went well
function V.open_pictures()
    local ok, why = vana.settings.write('pictures/How to.txt', 'Put .png pictures in this folder, 2048 pixels or less each way, then press Refresh in VanaGlow.\r\n'
        .. "A picture's top is where the toes point. What is clear in it stays clear.\r\n")
    if not ok then return "The folder couldn't be made: " .. tostring(why), false end
    vana.system.open_folder(vana.settings.folder() .. '\\pictures')
    return 'Put your .png pictures in the folder that just opened, then press Refresh.', true
end

-------------------------------------------------------------------------------
-- What's going on
-------------------------------------------------------------------------------

local KIND = { city = 'town', outdoors = 'field', dungeon = 'dungeon', dynamis = 'dungeon' }
local ZONE_IN, MOG_AT, MOG_GARDEN = 0x00A, 0x80, 280
local ahead = nil -- how far the server's clock is ahead of the PC's, seconds
local weapon = { id = -1, skill = 0 }

local function minute()
    local world = vana.game.world()
    local server, pc = world ~= nil and world.server_time or 0, os.time()
    if server > 0 and (ahead == nil or server - pc > ahead) then ahead = server - pc end
    if ahead == nil or math.abs(ahead) > 86400 then ahead = 0 end
    return math.floor((pc + ahead - 1009810800) * 25 / 60) % 1440
end

local function main_weapon()
    local worn = vana.game.equipment()
    local at = worn ~= nil and worn[0] or nil
    if at == nil or (at.index or 0) == 0 then return 0 end
    local bag = vana.game.container(at.container)
    return bag ~= nil and bag[at.index] ~= nil and bag[at.index].id or 0
end

local party = {} -- its members but the player, { index, id }
local function look_round(zone, job, status, hpp)
    local now = V.now
    if now.zone ~= zone then
        local row = vana.gamedata ~= nil and vana.gamedata.zones ~= nil and vana.gamedata.zones[zone] or nil
        now.kind = KIND[row ~= nil and row.type_names ~= nil and row.type_names[1] or ''] or 'other'
    end
    local packet = vana.packets.last(true, ZONE_IN)
    now.mog = packet ~= nil and zone ~= MOG_GARDEN and packet:byte(MOG_AT + 1) == 1
    now.zone, now.job, now.status, now.hpp, now.minute = zone, job, status, hpp, minute()
    now.main = main_weapon()
    if now.main ~= weapon.id then
        local item = now.main ~= 0 and vana.game.item(now.main) or nil
        weapon.id, weapon.skill = now.main, item ~= nil and item.skill or 0
    end
    now.skill = now.main == 0 and 1 or weapon.skill -- (bare hands are hand-to-hand)
    local asked = V.open
    for _, rule in ipairs(cfg.rules) do asked = asked or rule.on and SI.of_gear(rule) end
    now.worn = asked and V.gear.worn() or nil
    local player = vana.game.player()
    now.enspells = SI.enspells(player ~= nil and player.buffs or nil, now.enspells or {})
    now.runes = SI.runes(player ~= nil and player.buffs or nil, now.runes or {})
    party = {}
    local all = vana.game.party()
    now.party = 1
    for i = 2, 6 do
        local member = all ~= nil and all.members ~= nil and all.members[i] or nil
        if type(member) == 'table' and (member.id or 0) ~= 0 and member.active ~= false then
            now.party = now.party + 1
            if (member.target_index or 0) ~= 0 then party[#party + 1] = { index = member.target_index, id = member.id } end
        end
    end
end

local wearers, looked, quick = {}, -1, {}
function V.wearers() return wearers end

-- That preset with the looks of the pieces that have their own (V.pieces) on it, made again when any of them changes
local dressed = {}
local function with_pieces(id)
    if next(V.pieces) == nil or V.presets[id] == nil then return V.presets[id] end
    local key, looks = id .. ' ' .. V.rev, {}
    for _, piece in ipairs(PR.PIECES) do
        local each = V.pieces[piece.id]
        if each ~= nil then key, looks[piece.id] = ('%s %s=%s'):format(key, piece.id, each.preset), V.presets[each.preset] end
    end
    if dressed.key ~= key then dressed = { key = key, preset = PR.dressed(V.presets[id], looks) } end
    return dressed.preset
end

-- Who wears which preset: the player's by the rules, the party's by the setting (without the looks of the player's own pieces)
local function dress(id, index, status)
    wearers = {}
    V.pieces = {}
    if not cfg.enabled then V.on, V.rule = nil, nil return end
    local on, rule = SI.pick(cfg.rules, cfg.default, V.now, V.presets)
    V.on, V.rule, V.pieces = on, rule, SI.gear(cfg.rules, V.now, V.presets)
    local try = V.open and cfg.try and V.presets[cfg.picked] ~= nil
    local mine = V.presets[try and cfg.picked or on]
    if mine ~= nil and index ~= 0 then wearers[1] = { index = index, id = id, preset = try and mine or with_pieces(on), fighting = status == 1 or (V.open and cfg.try) } end
    local theirs = cfg.party == 'same' and mine or V.presets[cfg.party]
    if theirs == nil then return end
    for _, member in ipairs(party) do
        local entity = vana.game.entity(member.index)
        if entity ~= nil and entity.id == member.id then
            wearers[#wearers + 1] = { index = member.index, id = member.id, preset = theirs, fighting = entity.status == 1 }
        end
    end
end

-- Looked at four times a second, and at once when a fight starts or ends, the window opens or a setting changes
local my = { index = 0 }
function V.look(t)
    local id, zone, job, _, _, _, status, _, _, _, _, hpp = vana.game.self()
    V.id = id
    if id == nil then
        wearers, my.index = {}, 0
        return
    end
    local same = quick.status == status and quick.rev == V.rev and quick.open == V.open and quick.id == id and quick.zone == zone
    if same and t - looked < 0.25 and t >= looked then return end
    looked, quick.status, quick.rev, quick.open, quick.id, quick.zone = t, status, V.rev, V.open, id, zone
    local all = vana.game.party()
    local me = all ~= nil and all.members ~= nil and all.members[1] or nil
    my.index = me ~= nil and me.target_index or 0
    look_round(zone, job, status, hpp)
    dress(id, my.index, status)
end

-- What a condition's value is called: a zone, a job, a kind of weapon, an item
local names = {}
function V.value_name(kind, value)
    if kind == 'job' then return SI.JOBS[value] or '?' end
    local list = kind == 'weapon' and SI.WEAPONS or kind == 'enspell' and SI.ENSPELLS or kind == 'rune' and SI.RUNES or nil
    if list ~= nil then
        for _, each in ipairs(list) do if each[1] == value then return each[2] end end
        return '?'
    end
    if kind == 'gear' then return value == 0 and 'No piece picked' or V.gear.item(value).name end
    local key = kind .. value
    if names[key] == nil then
        if kind == 'zone' then
            local ok, s = pcall(vana.ashita.string, 'zones.names', value)
            s = ok and type(s) == 'string' and s ~= '' and vana.encoding.from_shift_jis(s) or nil
            names[key] = s or ('Zone ' .. value)
        else
            local item = value ~= 0 and vana.game.item(value) or nil
            names[key] = value == 0 and 'Bare hands' or item ~= nil and item.name or ('Item ' .. value)
        end
    end
    return names[key]
end
function V.rule_name(rule)
    local parts = {}
    for i, each in ipairs(rule.when) do
        local condition = SI.CONDITION[each.id]
        parts[i] = condition.value ~= nil and V.value_name(condition.value, each.value) or condition.name
    end
    return table.concat(parts, ', ')
end
-- What's on now and why, in a line
function V.status()
    if not cfg.enabled then return 'VanaGlow is off.' end
    if V.X.old then return 'This VanaCore can only make weapons glow. Update it for the rest.' end
    local on = V.presets[V.on or '']
    if on == nil then return 'It starts once a character is in the world.' end
    local rule, own, told = V.rule ~= nil and cfg.rules[V.rule] or nil, '', {}
    for _, piece in ipairs(PR.PIECES) do -- those with a look of their own, one in both hands once
        local each, id = V.pieces[piece.id], (V.now.worn or {})[piece.id]
        if each ~= nil and id ~= nil and V.presets[each.preset] ~= nil and not told[id] then
            told[id] = true
            own = ('%s; %s: %s'):format(own, V.value_name('gear', id), V.presets[each.preset].name)
        end
    end
    return ('On now: %s (%s)%s'):format(on.name, rule ~= nil and V.rule_name(rule) or 'Default', own)
end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------

local PAGES = { glow = true, elements = true, trails = true, hits = true, fun = true, situations = true }
-- Settings edited by hand, from another version, or another character's
function V.loaded()
    cfg.rules = SI.clean(cfg.rules)
    if type(cfg.enabled) ~= 'boolean' then cfg.enabled = true end
    if type(cfg.try) ~= 'boolean' then cfg.try = true end
    if #V.list > 0 then
        if V.presets[cfg.default] == nil then cfg.default = V.presets.ember ~= nil and 'ember' or V.list[1].id end
        if V.presets[cfg.picked] == nil then cfg.picked = cfg.default end
        if cfg.party ~= 'off' and cfg.party ~= 'same' and V.presets[cfg.party] == nil then cfg.party = 'off' end
    end
    if not PAGES[cfg.page] then cfg.page = 'glow' end
    if type(cfg.scale) ~= 'number' then cfg.scale = 0 end
    for _, side in ipairs({ 'w', 'h' }) do
        local v = cfg[side]
        if type(v) ~= 'number' or v ~= v then v = V.SIZE[side] end
        cfg[side] = math.max(V.SIZE['min_' .. side], math.min(V.SIZE.most, v))
    end
    if type(cfg.mini) ~= 'boolean' then cfg.mini = false end
    if type(cfg.main_button) ~= 'boolean' then cfg.main_button = false end
    if type(cfg.icon_x) ~= 'number' then cfg.icon_x = -1 end
    if type(cfg.icon_y) ~= 'number' then cfg.icon_y = -1 end
    cfg.icon, cfg.main_label = I.check(cfg.icon), V.clean_label(cfg.main_label)
    cfg.resolution = type(cfg.resolution) == 'number' and math.max(1, math.min(4, math.floor(cfg.resolution))) or 2
    U.apply_theme(cfg.theme)
    V.rev = V.rev + 1
end
function V.set_enabled(on)
    cfg.enabled = on
    V.changed()
end
function V.show()
    V.read_presets() -- (another game may have changed them)
    V.read_pictures()
    V.loaded()
    V.open = true
end
local function set_mini(on)
    if cfg.mini ~= on then
        cfg.mini = on
        config:save()
    end
end
function V.restore() V.show() set_mini(false) end
function V.minimise() V.open = false set_mini(true) end
function V.close() V.open = false set_mini(false) end

-- VanaGlow's button in the game's main menu, where this VanaCore can add one
function V.can_main_button()
    if vana.gameui == nil or vana.gameui.elements == nil then return false end
    local ok, elements = pcall(vana.gameui.elements)
    for _, element in ipairs(ok and type(elements) == 'table' and elements or {}) do
        if element.id == 'main_menu' then
            for _, action in ipairs(element.actions or {}) do
                if action == 'add' then return true end
            end
        end
    end
    return false
end
-- Whether it can have this name: letters, digits and spaces that fit on it (vana.gameui.label_fits; a VanaCore without it, 10
-- letters)
function V.label_fits(text)
    local gameui = vana.gameui
    if gameui ~= nil and gameui.label_fits ~= nil then return gameui.label_fits(text) end
    return text:find('%S') ~= nil and #text <= 10 and text:find('[^%w ]') == nil
end
function V.clean_label(text)
    text = type(text) == 'string' and text:gsub('[^%w ]', ''):gsub('^%s+', ''):gsub('%s+$', '') or ''
    while text ~= '' and not V.label_fits(text) do text = text:sub(1, -2):gsub('%s+$', '') end
    return text ~= '' and text or 'VanaGlow'
end
local function put_main_button()
    if vana.gameui == nil or vana.gameui.remove == nil then return end
    pcall(vana.gameui.remove, 'main_menu') -- (a new name: the button made again)
    if cfg.main_button and V.can_main_button() then pcall(vana.gameui.add, 'main_menu', cfg.main_label, function () V.restore() end) end
end
V.put_main_button = put_main_button
function V.set_main_button(on)
    cfg.main_button = on
    put_main_button()
    config:save()
end
function V.set_main_label(text)
    text = V.clean_label(text)
    if text == cfg.main_label then return end
    cfg.main_label = text
    put_main_button()
    config:save()
end

V.gear = require('gear')(V)
V.X = require('apply')(V)
V.framing = require('framing')(V)
require('views')(V)

-------------------------------------------------------------------------------
-- Commands
-------------------------------------------------------------------------------

local HELP = {
    '/vanaglow, or /glow for short: the window on or off',
    '/vanaglow mini: the window minimised to a small icon, or back',
    '/vanaglow on, off: all of it',
    '/vanaglow <preset>: that preset as your Default; /vanaglow list names them',
    '/vanaglow export <preset>: a file to share; /vanaglow import: the text on your clipboard as a new preset',
    '/vanaglow status: what is on now and why',
}

local function find(name)
    for _, each in ipairs(V.list) do
        if each.preset.name:lower() == name or each.id == name then return each.id end
    end
    return nil
end

local function run(what, rest)
    if what == '' then
        if V.open then V.close() else V.restore() end
    elseif what == 'mini' then
        if V.open or not cfg.mini then V.minimise() else V.restore() end
    elseif what == 'on' or what == 'off' then
        V.set_enabled(what == 'on')
        V.tell(what == 'on' and 'On.' or 'Off.')
    elseif what == 'list' then
        local out = {}
        for i, each in ipairs(V.list) do out[i] = each.preset.name end
        V.tell('Your presets: ' .. table.concat(out, ', ') .. '.')
    elseif what == 'status' then
        V.tell(V.status())
    elseif what == 'import' then
        V.tell((V.import_text()))
    elseif what == 'export' then
        local id = find(rest)
        V.tell(id ~= nil and (V.export(id)) or 'There is no preset of that name. /vanaglow list names them.')
    else
        local id = find(rest ~= '' and what .. ' ' .. rest or what)
        if id == nil then
            for _, line in ipairs(HELP) do vana.chat.write(line, 106) end
            return
        end
        cfg.default = id
        V.changed()
        V.tell('Your Default is ' .. V.presets[id].name .. ' now.')
    end
end

vana.events.on('command', function (e)
    local name, rest = e.command:match('^(%S+)%s*(.-)%s*$')
    name = name ~= nil and name:lower() or ''
    if name ~= '/vanaglow' and name ~= '/glow' then return false end
    local what, more = rest:lower():match('^(%S*)%s*(.*)$')
    run(what, more)
    return true
end)

-------------------------------------------------------------------------------
-- Loading and unloading
-------------------------------------------------------------------------------

vana.events.on('load', function ()
    V.read_presets()
    V.loaded()
    put_main_button()
end)

vana.events.on('packet_in', function (e)
    if e.id ~= 0x028 or not cfg.enabled then return end
    local ok, err = pcall(V.X.hit, e.data)
    if not ok then V.fail('hit', err) end
end)

vana.events.on('present', function ()
    local t = vana.time.clock()
    local ok, err = pcall(function ()
        V.look(t)
        V.X.tick(t)
        V.framing.tick()
    end)
    if not ok then V.fail('frame', err) end
end, 'vanaglow_apply')

vana.events.on('unload', function ()
    pcall(V.X.off)
    pcall(V.framing.stop)
    pcall(U.release_textures)
    config:save()
end)
