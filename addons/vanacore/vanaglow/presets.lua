--[[
A preset: how each weapon and piece of armour glows, and the trails, light saber and sparks. What one holds, the ones
VanaGlow starts with, and a preset as text to share.

Nothing here touches the game (tools/vanaglow_test.lua runs it alone). What comes from outside, a file someone sent or
text off the clipboard, goes through PR.clean: each value is one VanaGlow knows, in its range, or its default.
--]]

local PR = {}

-- What can glow, in the window's order: VanaCore's name for it (vana.world.glow), and which kind it is
PR.PIECES = {
    { id = 'main', name = 'Main weapon', kind = 'weapon' }, { id = 'sub', name = 'Off-hand weapon', kind = 'weapon' },
    { id = 'ranged', name = 'Ranged weapon', kind = 'weapon' }, { id = 'shield', name = 'Shield', kind = 'weapon' },
    { id = 'head', name = 'Head', kind = 'armor' }, { id = 'body', name = 'Body', kind = 'armor' },
    { id = 'hands', name = 'Hands', kind = 'armor' }, { id = 'legs', name = 'Legs', kind = 'armor' },
    { id = 'feet', name = 'Feet', kind = 'armor' }, { id = 'face', name = 'Face and hair', kind = 'armor' },
}
PR.PIECE = {}
for _, piece in ipairs(PR.PIECES) do PR.PIECE[piece.id] = piece end
PR.HELD = { PR.PIECE.main, PR.PIECE.sub } -- what can have a trail
PR.HAND = { main = true, sub = true } -- ... by id: they've a start and an end

PR.EFFECTS = {
    { 'steady', 'Steady', 'Always as bright' }, { 'breathe', 'Breathe', 'Slowly brighter and dimmer' },
    { 'flicker', 'Flicker', 'Like a flame' }, { 'rainbow', 'Rainbow', 'Through every colour' },
}
PR.HANDS = { { 'main', 'Main hand' }, { 'sub', 'Off hand' }, { 'both', 'Both' } }
PR.SHAPES = {
    { 'default', 'Default', 'A plain light saber' }, { 'dagger', 'Dagger' }, { 'sword', 'Sword' }, { 'greatsword', 'Great Sword' },
    { 'axe', 'Axe' }, { 'greataxe', 'Great Axe' }, { 'scythe', 'Scythe' }, { 'polearm', 'Polearm' }, { 'katana', 'Katana' },
    { 'greatkatana', 'Great Katana' }, { 'club', 'Club' }, { 'staff', 'Staff', 'A blade out of each end' }, { 'claws', 'Claws' },
}
PR.HILTS = {
    { 'classic', 'Classic', 'Steel, with a control box and rubber grips' }, { 'curved', 'Curved', 'Slim and bent, chrome and black' },
    { 'necked', 'Thin neck', 'A copper neck behind a wide mouth' }, { 'dark', 'Dark', 'Black, with long teeth round the blade' },
    { 'ancient', 'Ancient', 'Brass and wound leather' }, { 'cross', 'Crossguard', 'Rough steel, with a short blade to each side' },
}
PR.TRAIL_STYLES = {
    { 'soft', 'Soft', 'A soft sheet of light' }, { 'edge', 'Edge', 'A clear sheet with a thin bright edge' },
    { 'flame', 'Flame', 'Solid at the blade, torn like a flame behind it' }, { 'brush', 'Brush', 'Strokes of a dry brush' },
    { 'stars', 'Stars', 'Points of light left hanging in the air' }, { 'mirror', 'Mirror', 'The world around you, as in a mirror' },
    { 'ice', 'Ice', 'Ice that cracks and breaks away' }, { 'wind', 'Wind', 'Streaks of wind' }, { 'stone', 'Stone', 'Stones and dust that fall' },
    { 'lightning', 'Lightning', 'Bolts from place to place' }, { 'water', 'Water', 'A wave you see through' }, { 'light', 'Light', 'Bright rays and stars' },
    { 'shadow', 'Shadow', 'Dark smoke with a glowing edge' },
}
PR.TRAIL_STYLE = {}
for _, each in ipairs(PR.TRAIL_STYLES) do PR.TRAIL_STYLE[each[1]] = each end
-- The elements a weapon can have on it all the time, each with the trail that goes with it (its style and its two colours)
PR.ELEMENTS = {
    { 'fire', 'Fire', 'Flames and embers', color = '#FF6A20', trail = { 'flame', '#FFB040', '#E02808' } },
    { 'ice', 'Ice', 'Cold mist, ice crystals and snowflakes', color = '#6FD8FF', trail = { 'ice', '#C8F0FF', '#4090FF' } },
    { 'wind', 'Wind', 'Wind and leaves going round it', color = '#5CE08A', trail = { 'wind', '#B8FFC0', '#30C070' } },
    { 'earth', 'Earth', 'Stones and falling dust', color = '#C89858', trail = { 'stone', '#9C8260', '#5C4630' } },
    { 'lightning', 'Lightning', 'Crackling light, bolts and sparks', color = '#9A7CFF', trail = { 'lightning', '#B8A8FF', '#6038FF' } },
    { 'water', 'Water', 'Water running down it and dripping off', color = '#3A90FF', trail = { 'water', '#90D8FF', '#2070E8' } },
    { 'light', 'Light', 'Rising rays and stars', color = '#FFE08A', trail = { 'light', '#FFF0B8', '#FFB040' } },
    { 'dark', 'Dark', 'Black smoke and violet flames', color = '#8A3CFF', trail = { 'shadow', '#B060FF', '#5010C0' } },
}
PR.ELEMENT = {}
for _, each in ipairs(PR.ELEMENTS) do PR.ELEMENT[each[1]] = each end
-- What a preset from before each piece had an element of its own says it's on
local ELEMENT_WHERE = {
    main = { main = true }, sub = { sub = true }, both = { main = true, sub = true },
    armor = { head = true, body = true, hands = true, legs = true, feet = true },
    all = { main = true, sub = true, head = true, body = true, hands = true, legs = true, feet = true },
}
-- What a footprint is, and what rises from it (vana.world.footprints)
PR.PRINTS = {
    { 'boots', 'Boots' }, { 'feet', 'Bare feet' }, { 'paws', 'Paws' }, { 'chocobo', 'Chocobo' }, { 'claws', 'Claws' }, { 'hooves', 'Hooves' },
    { 'hearts', 'Hearts' }, { 'stars', 'Stars' }, { 'flowers', 'Flowers' }, { 'skulls', 'Skulls' }, { 'snowflakes', 'Snowflakes' },
    { 'notes', 'Music notes' }, { 'crystals', 'Crystals' }, { 'moons', 'Moons' },
}
PR.PRINT_EFFECTS = {
    { 'none', 'None', 'The print alone' }, { 'fire', 'Fire', 'Flames rise from each step' }, { 'ice', 'Ice', 'Ice grows out of each step' },
    { 'lightning', 'Lightning', 'Each step crackles' }, { 'water', 'Water', 'Each step splashes, with rings round it' },
    { 'flowers', 'Flowers', 'Flowers open round each step' }, { 'stars', 'Stars', 'Lights rise from each step' },
    { 'smoke', 'Smoke', 'Dark smoke rises from each step' },
}
PR.PRINT_LOOKS = { { false, 'Light', 'It glows' }, { true, 'Paint', 'Paint on the ground, as light or dark as the ground is' } }
PR.PRINT_COLORS = {
    { 'own', 'One colour' }, { 'glow', 'Same as your glow', 'The colour your feet glow in, else your light saber or main weapon' },
    { 'rainbow', 'Rainbow', 'Each step in the next colour' },
}
PR.TRAIL_WHEN = { { 'battle', 'In battle' }, { 'always', 'Always' } }

-- The numbers: { least, most, default }
PR.RANGE = {
    strength = { 0.1, 4, 1.5 }, size = { 0.25, 3, 1 }, speed = { 0.25, 4, 1 },
    trail_length = { 0.3, 2.5, 1.1 }, -- only in presets from before a trail was as long as its weapon
    trail_time = { 0.1, 1, 0.3 }, trail_strength = { 0.1, 2, 1 },
    saber_length = { 0.4, 2, 1.1 }, saber_width = { 0.5, 2, 1 }, saber_strength = { 0.1, 4, 1.5 },
    element_amount = { 0.25, 3, 1 }, element_size = { 0.5, 2.5, 1 }, element_strength = { 0.1, 2, 1 }, element_speed = { 0.25, 2, 1 },
    start = { 0, 95, 0 }, finish = { 5, 100, 100 }, -- percent along the weapon, from the hand's end to its tip: of an element, a trail and a glow
    print_size = { 0.5, 4, 1.5 }, print_strength = { 0.1, 3, 1 }, print_life = { 1, 60, 8 },
    sparks_amount = { 4, 80, 28 }, sparks_size = { 0.5, 2.5, 1 },
}
PR.NAME_MOST, PR.PIECE_COLOR = 32, '#FF6A20'

function PR.color(v, default)
    return type(v) == 'string' and v:match('^#%x%x%x%x%x%x$') ~= nil and v:upper() or default
end
local function number(v, range)
    if type(v) ~= 'number' or v ~= v then return range[3] end
    return math.max(range[1], math.min(range[2], v))
end
local function flag(v, default)
    if type(v) ~= 'boolean' then return default end
    return v
end
local function one_of(v, list, default)
    for _, entry in ipairs(list) do if entry[1] == v then return v end end
    return default
end

-- A name on one line, without what a file's name can't have
function PR.name(v, default)
    v = type(v) == 'string' and v:gsub('[%c<>:"/\\|%?%*]', ' '):gsub('%s+', ' '):gsub('^ ', ''):sub(1, PR.NAME_MOST):gsub('[ %.]+$', '') or ''
    return v ~= '' and v or default
end

-- A picture's file: its name alone, in VanaGlow's pictures folder, never a path. '' none
function PR.picture(v)
    if type(v) ~= 'string' or #v > 80 or v:find('[%c<>:"/\\|%?%*]') or not v:lower():match('[^%.].*%.png$') then return '' end
    return v
end

-- What has a start and an end keeps them at least 5 apart: `moved`, the one of the two that gives way to the other
function PR.part(look, moved)
    if look.finish - look.start >= 5 then return end
    if moved == 'finish' then look.finish = look.start + 5 else look.start = look.finish - 5 end
end

local function piece(v)
    v = type(v) == 'table' and v or {}
    local R = PR.RANGE
    local out = {
        on = flag(v.on, false), color = PR.color(v.color, PR.PIECE_COLOR), match = flag(v.match, false),
        strength = number(v.strength, R.strength), size = number(v.size, R.size),
        effect = one_of(v.effect, PR.EFFECTS, 'steady'), speed = number(v.speed, R.speed),
        start = number(v.start, R.start), finish = number(v.finish, R.finish), -- the main and off hand's alone
    }
    PR.part(out, 'finish')
    return out
end

local function element(v)
    v = type(v) == 'table' and v or {}
    local R = PR.RANGE
    local out = {
        on = flag(v.on, false), kind = one_of(v.kind, PR.ELEMENTS, 'fire'), when = one_of(v.when, PR.TRAIL_WHEN, 'always'),
        own = flag(v.own, false), color = PR.color(v.color, PR.PIECE_COLOR), amount = number(v.amount, R.element_amount),
        size = number(v.size, R.element_size), strength = number(v.strength, R.element_strength), speed = number(v.speed, R.element_speed),
        start = number(v.start, R.start), finish = number(v.finish, R.finish),
    }
    PR.part(out, 'finish')
    return out
end

-- Each piece's element. A preset from before had one, `element`, and the pieces it's on
local function elements(v)
    local out, old = {}, type(v.elements) ~= 'table' and type(v.element) == 'table' and v.element or nil
    local on = old and (type(old.pieces) == 'table' and old.pieces or ELEMENT_WHERE[old.where] or ELEMENT_WHERE.both)
    for _, each in ipairs(PR.PIECES) do
        out[each.id] = element(old or type(v.elements) == 'table' and v.elements[each.id])
        if old then out[each.id].on = out[each.id].on and on[each.id] == true end
    end
    return out
end

-- The length a trail was given before it was as long as its weapon: kept where it was changed, else nil
local function own_length(v)
    local usual = PR.RANGE.trail_length
    if type(v) ~= 'number' or v ~= v or math.abs(v - usual[3]) < 0.005 then return nil end
    return number(v, usual)
end

-- Each hand's trail. A preset from before had one, `trail`, and the hands it's on
local function trails(v)
    local R, out, old = PR.RANGE, {}, type(v.trails) ~= 'table' and type(v.trail) == 'table' and v.trail or nil
    for _, hand in ipairs(PR.HELD) do
        local t = old or type(v.trails) == 'table' and v.trails[hand.id]
        if type(t) ~= 'table' then t = {} end
        out[hand.id] = {
            on = flag(t.on, false) and (old == nil or old.hands ~= (hand.id == 'main' and 'sub' or 'main')), color = PR.color(t.color, '#FFB060'),
            color2 = PR.color(t.color2, '#FF3A10'), length = own_length(t.length), time = number(t.time, R.trail_time),
            strength = number(t.strength, R.trail_strength), when = one_of(t.when, PR.TRAIL_WHEN, 'battle'),
            style = one_of(t.style, PR.TRAIL_STYLES, 'soft'),
            follow = flag(t.follow, false), -- in the weapon's glow's colour, its own two where that has none
            hand = flag(t.hand, true), -- it starts at the hand, not at `start`
            start = number(t.start, R.start), finish = number(t.finish, R.finish),
        }
        PR.part(out[hand.id], 'finish')
    end
    return out
end

-- A preset as it should be, from anything: a new table, with nothing in it but what's below
function PR.clean(v)
    v = type(v) == 'table' and v or {}
    local R = PR.RANGE
    local pieces, saber, sparks = v.pieces, v.saber, v.sparks
    if type(pieces) ~= 'table' then pieces = {} end
    if type(saber) ~= 'table' then saber = {} end
    if type(sparks) ~= 'table' then sparks = {} end
    local out = { name = PR.name(v.name, 'My glow'), pieces = {} }
    for _, each in ipairs(PR.PIECES) do out.pieces[each.id] = piece(pieces[each.id]) end
    out.trails = trails(v)
    out.saber = {
        on = flag(saber.on, false), hands = one_of(saber.hands, PR.HANDS, 'both'), color = PR.color(saber.color, '#3FA0FF'),
        color2 = PR.color(saber.color2, '#3FA0FF'), length = number(saber.length, R.saber_length), width = number(saber.width, R.saber_width),
        strength = number(saber.strength, R.saber_strength), hilt = flag(saber.hilt, true),
        design = one_of(saber.design, PR.HILTS, 'classic'), design2 = one_of(saber.design2, PR.HILTS, 'classic'), -- each hand's hilt
        shape = one_of(saber.shape, PR.SHAPES, 'default'), shape2 = one_of(saber.shape2, PR.SHAPES, 'default'), -- ... and what it's shaped as
        lit = one_of(saber.lit, PR.TRAIL_WHEN, 'battle'), -- when the blade is out: else its hilt alone
    }
    out.elements = elements(v)
    local prints = type(v.prints) == 'table' and v.prints or {}
    out.prints = {
        on = flag(prints.on, false), shape = one_of(prints.shape, PR.PRINTS, 'boots'), picture = PR.picture(prints.picture),
        tint = flag(prints.tint, false), -- a picture of yours in the colour picked, not in its own
        color = PR.color(prints.color, '#40C0FF'), colors = one_of(prints.colors, PR.PRINT_COLORS, 'own'), paint = flag(prints.paint, false),
        effect = one_of(prints.effect, PR.PRINT_EFFECTS, 'none'), size = number(prints.size, R.print_size),
        strength = number(prints.strength, R.print_strength), life = number(prints.life, R.print_life),
    }
    out.sparks = {
        on = flag(sparks.on, false), color = PR.color(sparks.color, '#FFC060'), amount = math.floor(number(sparks.amount, R.sparks_amount) + 0.5),
        size = number(sparks.size, R.sparks_size),
    }
    return out
end

local function copy(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, each in pairs(v) do out[k] = copy(each) end
    return out
end
PR.copy = copy

-- Whether that hand has a light saber
function PR.saber_in(p, hand) return p.saber.on and (p.saber.hands == 'both' or p.saber.hands == hand) end

-- Whether a hand's trail is in its weapon's glow's colour, or its light saber's: its own two then show nowhere
function PR.followed(p, hand) return p.trails[hand].follow and (PR.saber_in(p, hand) or p.pieces[hand].on) end

-- The colour a hand's trail starts in now
function PR.trail_color(p, hand, t)
    if not PR.followed(p, hand) then return p.trails[hand].color end
    if PR.saber_in(p, hand) then return hand == 'sub' and p.saber.color2 or p.saber.color end
    return (PR.now(p.pieces[hand], t))
end

-- The colour its footprints are in t seconds in, and whether each is in the next of the rainbow's instead
function PR.print_color(p, t)
    local prints = p.prints
    if prints.picture ~= '' and not prints.tint then return '#FFFFFF', false end
    if prints.colors == 'glow' then
        if p.pieces.feet.on then return (PR.now(p.pieces.feet, t)), false end
        if p.saber.on then return p.saber.hands == 'sub' and p.saber.color2 or p.saber.color, false end
        if p.pieces.main.on then return (PR.now(p.pieces.main, t)), false end
    end
    return prints.color, prints.colors == 'rainbow'
end

-- The trail that goes with the element in a hand, on
function PR.match_trail(p, hand)
    local element, trail = p.elements[hand], p.trails[hand]
    local t = PR.ELEMENT[element.kind].trail
    trail.on, trail.follow, trail.style, trail.color, trail.color2 = true, false, t[1], t[2], t[3]
    if element.own then trail.color, trail.color2 = element.color, element.color end
end
function PR.trail_matches(p, hand)
    local element, trail = p.elements[hand], p.trails[hand]
    local t, own = PR.ELEMENT[element.kind].trail, element.own and element.color
    return trail.on and not trail.follow and trail.style == t[1] and trail.color == (own or t[2]) and trail.color2 == (own or t[3])
end

-- How long the light saber in that hand is. (length2 and the like are the off hand's own, where PR.dressed gave it another's)
function PR.saber_length(p, hand) return hand == 'sub' and p.saber.length2 or p.saber.length end

-- The sparks of a hit: those of the weapon it was struck with
function PR.sparks_of(p, hand) return p.sparks_by ~= nil and p.sparks_by[hand] or p.sparks end
function PR.has_sparks(p)
    for _, each in pairs(p.sparks_by or {}) do if each.on then return true end end
    return p.sparks.on
end

-- Whether anything in it shows on that piece
function PR.shows_on(p, id)
    if p.pieces[id].on or p.elements[id].on or id == 'feet' and p.prints.on then return true end
    if PR.HAND[id] and (p.trails[id].on or PR.saber_in(p, id)) then return true end
    return PR.PIECE[id].kind == 'weapon' and id ~= 'shield' and p.sparks.on
end

-- The light saber of one preset in the main hand and of another in the off hand
local function sabers(main, sub)
    local a, b = PR.saber_in(main, 'main'), PR.saber_in(sub, 'sub')
    if main == sub or not a and not b then return (a or b) and main.saber or { on = false } end
    local m, s = main.saber, sub.saber
    local out = copy(a and m or s)
    out.hands = a and b and 'both' or a and 'main' or 'sub'
    out.color2, out.design2, out.shape2 = s.color2, s.design2, s.shape2
    if a and b then out.length2, out.width2, out.strength2, out.hilt2, out.lit2 = s.length, s.width, s.strength, s.hilt, s.lit end
    return out
end

-- A preset with other presets' looks on some of its pieces, `looks` { [piece] = preset }: to be worn, never kept. A weapon brings its
-- glow, element, trail, light saber and sparks, armour its glow and element, and the feet their footprints too
function PR.dressed(p, looks)
    local out = { name = p.name, pieces = {}, elements = {}, trails = {}, sparks = p.sparks, sparks_by = {} }
    for _, piece in ipairs(PR.PIECES) do
        local from = looks[piece.id] or p
        out.pieces[piece.id], out.elements[piece.id], out.trails[piece.id] = from.pieces[piece.id], from.elements[piece.id], from.trails[piece.id]
        if looks[piece.id] ~= nil and piece.kind == 'weapon' then out.sparks_by[piece.id] = from.sparks end
    end
    out.saber = sabers(looks.main or p, looks.sub or p)
    out.prints = (looks.feet or p).prints
    return out
end

-- Whether anything in it shows
function PR.shows(p)
    for _, each in pairs(p.pieces) do if each.on then return true end end
    for _, each in pairs(p.elements) do if each.on then return true end end
    for _, each in pairs(p.trails) do if each.on then return true end end
    return p.saber.on or p.prints.on or p.sparks.on
end

-------------------------------------------------------------------------------
-- The ones VanaGlow starts with
-------------------------------------------------------------------------------

local function starter(id, name, pieces, more)
    local v = { name = name, pieces = {} }
    for _, each in ipairs(PR.PIECES) do
        local look = pieces[each.id] or pieces[each.kind]
        if look ~= nil and each.id ~= 'face' then
            look = copy(look)
            look.on = true
            v.pieces[each.id] = look
        end
    end
    for k, each in pairs(more or {}) do v[k] = each end
    return { id = id, preset = PR.clean(v) }
end
local function elemental(kind, name)
    local on, t, color = { on = true, kind = kind }, PR.ELEMENT[kind].trail, PR.ELEMENT[kind].color
    return starter('element_' .. kind, name, { weapon = { color = color, strength = 0.8 } },
        { elements = { main = on, sub = on }, trail = { on = true, style = t[1], color = t[2], color2 = t[3] }, sparks = { on = true, color = t[2] } })
end
PR.STARTERS = {
    starter('ember', 'Ember', { main = { color = '#FF6A20' }, sub = { color = '#FF6A20' }, ranged = { color = '#FF6A20' } },
        { trail = { on = true }, sparks = { on = true } }),
    starter('frost', 'Frost', { weapon = { color = '#6FD8FF', effect = 'breathe' } },
        { trail = { on = true, color = '#C8F4FF', color2 = '#2A6CFF' }, sparks = { on = true, color = '#A8E8FF' } }),
    starter('own', 'Own colours', { weapon = { match = true, strength = 1.2 }, armor = { match = true, strength = 0.6, size = 0.8 } }),
    starter('radiant', 'Radiant armour', { weapon = { color = '#FFE08A' }, armor = { color = '#FFD166', strength = 0.8, effect = 'breathe', speed = 0.5 } }),
    starter('rainbow', 'Rainbow', { weapon = { effect = 'rainbow', strength = 1.5 } }, { trail = { on = true, color = '#FF5CC8', color2 = '#5CC8FF' } }),
    starter('saber_blue', 'Light saber, blue', {}, { saber = { on = true, color = '#2F80FF', color2 = '#2F80FF' },
        trail = { on = true, color = '#7FC0FF', color2 = '#1A50FF', time = 0.2 }, sparks = { on = true, color = '#BFE0FF' } }),
    starter('saber_red', 'Light saber, red', {}, { saber = { on = true, color = '#FF2020', color2 = '#FF2020', design = 'dark', design2 = 'dark' },
        trail = { on = true, color = '#FF9080', color2 = '#FF1010', time = 0.2 }, sparks = { on = true, color = '#FFC0A0' } }),
    elemental('fire', 'Element: fire'), elemental('ice', 'Element: ice'), elemental('wind', 'Element: wind'),
    elemental('earth', 'Element: earth'), elemental('lightning', 'Element: lightning'), elemental('water', 'Element: water'),
    elemental('light', 'Element: light'), elemental('dark', 'Element: dark'),
    starter('no_glow', 'No glow', {}), -- nothing at all, for a situation or the Default
}
-- The ones that came after 1.0: who has presets already is given each once (vanaglow.lua)
PR.LATER = { no_glow = true }

-------------------------------------------------------------------------------
-- To share
-------------------------------------------------------------------------------

PR.FORMAT, PR.TEXT_MOST, PR.LIST_MOST = 1, 262144, 100

-- One preset or a list of them, as what's written: { vanaglow = 1, presets = { ... } }
function PR.pack(list)
    local out = { vanaglow = PR.FORMAT, presets = {} }
    for i, p in ipairs(list) do out.presets[i] = PR.clean(p) end
    return out
end

-- What decode (vana.json.decode) makes of the text as clean presets; nil and why when it has none
function PR.unpack(text, decode)
    if type(text) ~= 'string' or text:match('^%s*$') then return nil, 'There is nothing to import.' end
    if #text > PR.TEXT_MOST then return nil, "That is too big to be a preset." end
    local v = decode(text)
    if type(v) ~= 'table' or type(v.vanaglow) ~= 'number' then return nil, "That isn't a VanaGlow preset." end
    if v.vanaglow > PR.FORMAT then return nil, 'That preset is from a newer VanaGlow.' end
    local list = {}
    for i = 1, PR.LIST_MOST do
        local each = type(v.presets) == 'table' and v.presets[i] or nil
        if type(each) ~= 'table' then break end
        list[i] = PR.clean(each)
    end
    if #list == 0 then return nil, "That isn't a VanaGlow preset." end
    return list
end

-- An id no other has, from the name: a file's name (vanaglow.lua keeps each preset in a file of its own)
function PR.new_id(name, taken)
    local base = name:lower():gsub('[^%w]+', '_'):gsub('^_+', ''):gsub('_+$', ''):sub(1, 24)
    -- (one Windows keeps for itself is none a file can have)
    if base == '' or base:match('^com%d$') or base:match('^lpt%d$') or ({ con = 1, prn = 1, aux = 1, nul = 1 })[base] then base = 'glow_' .. base end
    local id, n = base, 1
    while taken[id] do
        n = n + 1
        id = base .. '_' .. n
    end
    return id
end

-- A name no other has: "Ember", "Ember 2", ...
function PR.new_name(name, taken)
    local base, out, n = name:gsub(' %d+$', ''), name, 1
    while taken[out:lower()] do
        n = n + 1
        out = base:sub(1, PR.NAME_MOST - 4) .. ' ' .. n
    end
    return out
end

-------------------------------------------------------------------------------
-- A piece's look at a moment
-------------------------------------------------------------------------------

local function hue(h) -- 0 to 1, full colours
    local function part(offset)
        local k = (h * 6 + offset) % 6
        return math.floor(255 * math.max(0, math.min(1, math.abs(k - 3) - 1)) + 0.5)
    end
    return ('#%02X%02X%02X'):format(part(0), part(4), part(2))
end
PR.hue = hue

-- Its colour and strength t seconds in, and whether they change with time
function PR.now(look, t)
    t = t * look.speed
    if look.effect == 'breathe' then return look.color, look.strength * (0.7 + 0.3 * math.sin(t * 2.5)), true end
    if look.effect == 'flicker' then
        local n = math.sin(t * 11) * 0.5 + math.sin(t * 17.3 + 1.7) * 0.3 + math.sin(t * 29.1 + 0.6) * 0.2
        return look.color, look.strength * (0.78 + 0.22 * n), true
    end
    if look.effect == 'rainbow' then return hue(t * 0.15 % 1), look.strength, true end
    return look.color, look.strength, false
end

return PR
