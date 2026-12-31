-- VanaGlow on its own, no game: luajit tools/vanaglow_test.lua (from the repository's root).
-- The presets (what comes from outside made safe, sharing), the situations, the hits read out of the server's action packet,
-- then the whole addon with a game that isn't there: its files, its window, and what it hands to VanaCore.
local dir = 'addons/vanacore/vanaglow/'
package.path = dir .. '?.lua;' .. package.path
local failed, ran = 0, 0
local function check(what, got, want)
    ran = ran + 1
    if got ~= want then
        failed = failed + 1
        print(('FAIL %s: got %s, wanted %s'):format(what, tostring(got), tostring(want)))
    end
end

-- JSON's stand-in: Lua's own tables as text
local function encode(v)
    if type(v) == 'table' then
        local out = {}
        for k, each in pairs(v) do out[#out + 1] = ('[%s]=%s'):format(encode(k), encode(each)) end
        table.sort(out)
        return '{' .. table.concat(out, ',') .. '}'
    end
    return type(v) == 'string' and ('%q'):format(v) or tostring(v)
end
local function decode(text)
    local fn = loadstring('return ' .. text)
    if fn == nil then return nil, 'line 1: unexpected' end
    setfenv(fn, {})
    local ok, v = pcall(fn)
    return ok and v or nil
end

-------------------------------------------------------------------------------
-- Presets
-------------------------------------------------------------------------------
local PR = require('presets')
do
    local p = PR.clean(nil)
    check('nothing is a preset with nothing on', PR.shows(p), false)
    check('every piece is there', p.pieces.main ~= nil and p.pieces.feet ~= nil and p.pieces.face ~= nil, true)
    p = PR.clean({ name = '  a/b\\c:*?"<>|\n d.. ', pieces = { main = { on = true, color = 'red', strength = 1e9, size = -4, effect = 'explode', speed = 0 / 0 } },
        trail = 'x', saber = { on = 1, length = 'long' }, sparks = { amount = 12.7, on = true }, extra = { 1, 2 } })
    check('a name a file can have', p.name:find('[<>:"/\\|%?%*%c]'), nil)
    check('no dots at its end', p.name:sub(-1) ~= '.' and p.name:sub(-1) ~= ' ', true)
    check('a colour that is none is the usual', p.pieces.main.color, PR.PIECE_COLOR)
    check('strength at most', p.pieces.main.strength, PR.RANGE.strength[2])
    check('size at least', p.pieces.main.size, PR.RANGE.size[1])
    check('an effect there is not', p.pieces.main.effect, 'steady')
    check('not a number', p.pieces.main.speed, 1)
    check('on is true or false', p.saber.on, false)
    check('a whole number of sparks', p.sparks.amount, 13)
    check('nothing else comes in', p.extra, nil)
    check('a long name is cut', #PR.clean({ name = ('x'):rep(500) }).name, PR.NAME_MOST)
    p = PR.clean({ pieces = { main = { on = true } }, trail = { on = true, hands = 'main', style = 'sticky' } })
    check('a style there is not', p.trails.main.style, 'soft')
    check('a trail from before each hand had its own', tostring(p.trails.main.on) .. tostring(p.trails.sub.on), 'truefalse')
    p = PR.clean({ pieces = { main = { on = true } }, trail = { on = true, style = 'flame', color = '#102030' } })
    check('... on both', p.trails.main.style .. p.trails.sub.style .. p.trails.sub.color .. tostring(p.trails.main.on and p.trails.sub.on), 'flameflame#102030true')
    check('a trail in its own colours', PR.followed(p, 'main'), false)
    p.trails.main.follow, p.trails.sub.follow = true, true
    check("in the weapon's glow's", PR.followed(p, 'main'), true)
    check('... and starts in it', PR.trail_color(p, 'main', 0), PR.now(p.pieces.main, 0))
    check('not for a hand whose weapon has none', PR.followed(p, 'sub'), false)
    p.saber.on, p.saber.hands, p.saber.color2 = true, 'sub', '#00FF00'
    check("a light saber's is one", PR.followed(p, 'sub'), true)
    check("... that hand's", PR.trail_color(p, 'sub', 0), '#00FF00')
    p = PR.clean({ trails = { main = { on = true, style = 'ice' }, sub = { style = 'flame' }, body = { on = true } }, trail = { on = true, style = 'stars' } })
    check('a trail for each hand', p.trails.main.style .. p.trails.sub.style .. tostring(p.trails.sub.on) .. tostring(p.trails.body), 'iceflamefalsenil')
    check('a trail alone shows', PR.shows(p), true)
    for _, each in ipairs(PR.ELEMENTS) do
        local e = PR.clean({ elements = { sub = { on = true, kind = each[1], when = 'never', amount = 99 } } })
        local one = e.elements.sub
        check(each[1] .. ' alone shows', PR.shows(e), true)
        check(each[1] .. ' when there is not', one.when, 'always')
        check(each[1] .. ' at most', one.amount, PR.RANGE.element_amount[2])
        check(each[1] .. ' has no trail yet', PR.trail_matches(e, 'sub'), false)
        PR.match_trail(e, 'sub')
        check(each[1] .. ' has its trail', PR.trail_matches(e, 'sub') and not e.trails.main.on, true)
        check(each[1] .. "'s trail is a clean one", encode(PR.clean(e)), encode(e))
        one.own, one.color = true, '#123456'
        check(each[1] .. ' in another colour does not match', PR.trail_matches(e, 'sub'), false)
        PR.match_trail(e, 'sub')
        check(each[1] .. "'s trail in that colour", PR.trail_matches(e, 'sub') and e.trails.sub.color == '#123456', true)
    end
    p = PR.clean({ prints = { on = true, shape = 'wheels', effect = 'x', colors = 'x', paint = 1, size = 99, life = 0, picture = '..\\x.png' } })
    check('footprints alone show', PR.shows(p), true)
    check('as they are when what is saved is none', p.prints.shape .. p.prints.effect .. p.prints.colors .. tostring(p.prints.paint), 'bootsnoneownfalse')
    check('no larger, no shorter', p.prints.size .. ' ' .. p.prints.life, PR.RANGE.print_size[2] .. ' ' .. PR.RANGE.print_life[1])
    for name, want in pairs({ ['cat.png'] = 'cat.png', ['My cat.PNG'] = 'My cat.PNG', ['../cat.png'] = '', ['a\\b.png'] = '', ['c:cat.png'] = '', ['cat.jpg'] = '', ['.png'] = '',
        [('x'):rep(90) .. '.png'] = '' }) do
        check('a picture called ' .. name:sub(1, 20), PR.picture(name), want)
    end
    check('their own colour', (PR.print_color(p, 0)), '#40C0FF')
    p.prints.colors = 'glow'
    check("nothing glows: their own", (PR.print_color(p, 0)), '#40C0FF')
    p.pieces.main.on, p.pieces.main.color = true, '#111111'
    check("the main weapon's", (PR.print_color(p, 0)), '#111111')
    p.saber.on, p.saber.color, p.saber.color2 = true, '#222222', '#333333'
    check("the light saber's", (PR.print_color(p, 0)), '#222222')
    p.pieces.feet.on, p.pieces.feet.color = true, '#444444'
    check("the feet's", (PR.print_color(p, 0)), '#444444')
    p.prints.colors = 'rainbow'
    check('each in the next', select(2, PR.print_color(p, 0)), true)
    p.prints.picture = 'cat.png'
    check("a picture's own colours", (PR.print_color(p, 0)) .. tostring(select(2, PR.print_color(p, 0))), '#FFFFFFfalse')
    check('a shape there is not', PR.clean({ saber = { shape = 'x', shape2 = 'staff' } }).saber.shape, 'default')
    check('a hilt there is not', PR.clean({ saber = { design = 'x' } }).saber.design, 'classic')
    check('an element at its own speed when none is saved', PR.clean({}).elements.main.speed, 1)
    check('... and no faster than it goes', PR.clean({ elements = { main = { speed = 99 } } }).elements.main.speed, PR.RANGE.element_speed[2])
    local function on(element)
        local out, pieces = {}, PR.clean({ element = element }).elements
        for _, each in ipairs(PR.PIECES) do if pieces[each.id].on then out[#out + 1] = each.id end end
        return table.concat(out, ' ')
    end
    check('an element on both hands when nothing is saved', on({ on = true }), 'main sub')
    for where, each in pairs({ main = 'main', sub = 'sub', both = 'main sub', armor = 'head body hands legs feet', all = 'main sub head body hands legs feet', custard = 'main sub' }) do
        check('a preset from before each piece had its own: ' .. where, on({ on = true, where = where }), each)
    end
    check('the body and legs alone', on({ on = true, where = 'all', pieces = { body = true, legs = true, main = false, sub = 1, custard = true } }), 'body legs')
    check('on nothing at all', on({ on = true, pieces = {} }), '')
    check('an element that was off', on({ where = 'all' }), '')
    local before = PR.clean({ element = { on = true, kind = 'water', start = 30, pieces = { sub = true } } }).elements
    check('each piece as it was', before.sub.kind .. before.sub.start .. tostring(before.sub.on) .. before.body.kind .. tostring(before.body.on), 'water30truewaterfalse')
    local two = PR.clean({ elements = { main = { on = true, kind = 'lightning' }, sub = { on = true, kind = 'fire' }, custard = { on = true } }, element = { on = true, kind = 'ice' } }).elements
    check('two daggers, an element each', two.main.kind .. two.sub.kind .. tostring(two.custard) .. tostring(two.body.on), 'lightningfirenilfalse')
    local part = PR.clean({}).elements.main
    check('all of the weapon when nothing is saved', part.start .. ' ' .. part.finish, '0 100')
    part = PR.clean({ elements = { main = { start = 60, finish = 20 } } }).elements.main
    check('its end after its start', part.start .. ' ' .. part.finish, '60 65')
    part = PR.clean({ elements = { main = { start = 200, finish = -3 } } }).elements.main
    check('... wherever they are', part.start .. ' ' .. part.finish, '95 100')
    part = { start = 60, finish = 30 }
    PR.part(part, 'start')
    check('the start gives way to an end that moves', part.start, 25)
    -- a glow's and a trail's
    part = PR.clean({ pieces = { main = { on = true } } }).pieces.main
    check('all of the weapon glows when nothing is saved', part.start .. ' ' .. part.finish, '0 100')
    part = PR.clean({ pieces = { main = { start = 60, finish = 20 } } }).pieces.main
    check("a glow's end after its start", part.start .. ' ' .. part.finish, '60 65')
    part = PR.clean({ trail = { on = true, length = 1.1 } }).trails.main
    check('a trail from before: from the hand to the tip', tostring(part.hand) .. part.start .. ' ' .. part.finish, 'true0 100')
    check('... as long as the weapon', part.length, nil)
    part = PR.clean({ trails = { sub = { length = 1.4, hand = false, start = 50, finish = 80 } } }).trails
    check('a length that was changed is kept', part.sub.length, 1.4)
    check('... on that hand alone', part.main.length, nil)
    check('the part of a trail', tostring(part.sub.hand) .. part.sub.start .. ' ' .. part.sub.finish, 'false50 80')
    check('a length that is none', PR.clean({ trails = { main = { length = 'long' } } }).trails.main.length, nil)
    check('... or too long', PR.clean({ trails = { main = { length = 99 } } }).trails.main.length, PR.RANGE.trail_length[2])
    local shared = PR.clean({ pieces = { sub = { on = true, start = 40, finish = 70 } }, trails = { main = { on = true, hand = false, start = 20, length = 0.8 } } })
    check('shared and back', encode(PR.unpack(encode(PR.pack({ shared })), decode)[1]), encode(shared))
    check('an element there is not', PR.clean({ elements = { main = { kind = 'custard' } } }).elements.main.kind, 'fire')
    local ids = {}
    for _, each in ipairs(PR.STARTERS) do
        check(each.id .. ' is clean', encode(PR.clean(each.preset)), encode(each.preset))
        check(each.id .. ' shows, or is No glow', PR.shows(each.preset), each.id ~= 'no_glow')
        check(each.id .. ' is there once', ids[each.id], nil)
        ids[each.id] = true
        local text = encode(PR.pack({ each.preset }))
        check(each.id .. ' there and back', encode(PR.unpack(text, decode)[1]), encode(each.preset))
    end
    for _, text in ipairs({ '', '  \n', 'hello', '{}', '{["vanaglow"]="1"}', '{["vanaglow"]=1}', '{["vanaglow"]=1,["presets"]={3}}', '{["vanaglow"]=9,["presets"]={{}}}',
        ('x'):rep(PR.TEXT_MOST + 1) }) do
        local list, why = PR.unpack(text, decode)
        check('no preset in ' .. text:sub(1, 30), list == nil and type(why) == 'string', true)
    end
    check('a list of them', #PR.unpack(encode(PR.pack({ PR.STARTERS[1].preset, PR.STARTERS[2].preset })), decode), 2)
    check('an id', PR.new_id('Hello, World!', {}), 'hello_world')
    check('another id', PR.new_id('Hello, World!', { hello_world = 1 }), 'hello_world_2')
    check('an id for a name with no letters', PR.new_id('!!', {}), 'glow_')
    check('an id Windows can have', PR.new_id('CON', {}), 'glow_con')
    check('a name', PR.new_name('Ember', { ember = true, ['ember 2'] = true }), 'Ember 3')
    check('a numbered name', PR.new_name('Ember 2', { ember = true, ['ember 2'] = true }), 'Ember 3')
    check('red', PR.hue(0), '#FF0000')
    check('green', PR.hue(1 / 3), '#00FF00')
    check('blue', PR.hue(2 / 3), '#0000FF')
    for _, effect in ipairs(PR.EFFECTS) do
        local look, least, most = { color = '#FFFFFF', strength = 1, effect = effect[1], speed = 1 }, 9, 0
        for i = 0, 500 do
            local color, strength = PR.now(look, i / 25)
            check(effect[1] .. ' has a colour', PR.color(color), color)
            least, most = math.min(least, strength), math.max(most, strength)
        end
        check(effect[1] .. ' stays bright', least > 0.3 and most <= 1.0001, true)
    end
end

-- A preset with others' looks on some of its pieces
do
    local base = PR.clean({ pieces = { main = { on = true }, body = { on = true } }, trail = { on = true }, sparks = { on = true }, prints = { on = true } })
    local other = PR.clean({ name = 'Other', pieces = { main = { on = true, color = '#112233' } }, elements = { body = { on = true, kind = 'ice' } },
        saber = { on = true, length = 2, width = 0.5, strength = 3, hilt = false, lit = 'always', color = '#000001', color2 = '#000002' } })
    local was = encode(base) .. encode(other)
    local p = PR.dressed(base, { main = other })
    check('its glow', p.pieces.main.color, '#112233')
    check('not on the body', tostring(p.pieces.body == base.pieces.body) .. tostring(p.elements.body.on), 'truefalse')
    check('its trail, and the other hand its own', tostring(p.trails.main.on) .. tostring(p.trails.sub.on), 'falsetrue')
    check('its light saber in that hand alone', p.saber.hands, 'main')
    check('its sparks', tostring(PR.sparks_of(p, 'main').on) .. tostring(PR.sparks_of(p, 'sub').on) .. tostring(PR.sparks_of(p, nil).on), 'falsetruetrue')
    check('the feet as they were', p.prints.on, true)
    p = PR.dressed(base, { sub = other })
    check('the off hand', p.saber.hands .. p.saber.color2 .. PR.saber_length(p, 'sub'), 'sub#0000022')
    p = PR.dressed(base, { body = other, feet = other })
    check('armour: its element', p.elements.body.kind .. tostring(p.elements.body.on), 'icetrue')
    check('... and no light saber', p.saber.on, false)
    check("the feet's footprints", p.prints.on, false)
    local blue = PR.clean({ saber = { on = true } })
    p = PR.dressed(blue, { sub = other })
    check('two light sabers, each its own', p.saber.hands .. PR.saber_length(p, 'main') .. ' ' .. PR.saber_length(p, 'sub') .. p.saber.lit .. p.saber.lit2 .. tostring(p.saber.hilt)
        .. tostring(p.saber.hilt2), 'both1.1 2battlealwaystruefalse')
    p = PR.dressed(blue, { main = base })
    check('one taken out of a hand', p.saber.hands, 'sub')
    check('nothing of them changed', encode(base) .. encode(other), was)
    check('shows on the body', PR.shows_on(other, 'body'), true)
    check('and not on the head', PR.shows_on(other, 'head'), false)
end

-------------------------------------------------------------------------------
-- Situations
-------------------------------------------------------------------------------
local SI = require('situations')
do
    local now = { zone = 100, kind = 'field', mog = false, minute = 720, status = 0, hpp = 100, party = 1, job = 1, main = 16465, skill = 2 }
    local function fits(id, change, value)
        local with = {}
        for k, v in pairs(now) do with[k] = v end
        for k, v in pairs(change or {}) do with[k] = v end
        return SI.fits({ when = { { id = id, value = value } } }, with)
    end
    for _, each in ipairs({
        { 'battle', { status = 1 }, true }, { 'battle', nil, false }, { 'peace', nil, true }, { 'mount', { status = 5 }, true }, { 'mount', { status = 85 }, true },
        { 'resting', { status = 33 }, true }, { 'low_hp', { hpp = 49 }, true }, { 'low_hp', { hpp = 0 }, false }, { 'day', nil, true }, { 'night', nil, false },
        { 'night', { minute = 1080 }, true }, { 'night', { minute = 359 }, true }, { 'day', { minute = 360 }, true }, { 'party', { party = 2 }, true }, { 'alone', nil, true },
        { 'outdoors', nil, true }, { 'indoors', { kind = 'dungeon' }, true }, { 'outdoors', { kind = 'dungeon' }, false }, { 'outdoors', { kind = 'town', zone = 230 }, true },
        { 'indoors', { kind = 'town', zone = 233 }, true }, { 'indoors', { kind = 'town', zone = 230, mog = true }, true }, { 'town', { kind = 'town', mog = true }, false },
        { 'field', nil, true }, { 'dungeon', { kind = 'dungeon' }, true }, { 'mog', { mog = true }, true }, { 'zone', nil, true, 100 }, { 'zone', nil, false, 101 },
        { 'job', nil, true, 1 }, { 'job', nil, false, 2 }, { 'weapon', nil, true, 2 }, { 'item', nil, true, 16465 }, { 'item', { main = 0 }, false, 0 },
    }) do check(each[1] .. ' ' .. encode(each[2] or {}), fits(each[1], each[2], each[4]), each[3]) end
    fits('day', { minute = nil })
    for buff, value in pairs({ [94] = 1, [277] = 1, [95] = 2, [96] = 3, [97] = 4, [98] = 5, [281] = 5, [99] = 6, [274] = 7, [288] = 8, [487] = 9, [488] = 10 }) do
        local on = SI.enspells({ 33, buff, 255, -1 }, { [3] = true, [9] = true })
        local n = 0
        for _ in pairs(on) do n = n + 1 end
        check('enspell of status ' .. buff, tostring(on[value]) .. n, 'true1')
        check('and it fits', fits('enspell', { enspells = on }, value), true)
        check('any fits', fits('enspell', { enspells = on }, 0), true)
        check('another does not', fits('enspell', { enspells = on }, value % 10 + 1), false)
        check('to start with', SI.value('enspell', { enspells = on }), value)
    end
    check('no enspell: not any', fits('enspell', { enspells = SI.enspells({ 33, 416, 162, 255 }, {}) }, 0), false)
    check('no buffs known', fits('enspell', { enspells = SI.enspells(nil, {}) }, 0), false)
    check('nothing known yet', fits('enspell', nil, 1), false)
    check('any to start with', SI.value('enspell', {}), 0)
    -- runes: { what's on } after { what's on }..., and the one that leads
    for _, each in ipairs({
        { 1, { 523 } }, { 8, { 33, 530, 255, -1 } }, { 2, { 523 }, { 523, 524 } }, { 1, { 524 }, { 523, 524 } }, { 1, { 523, 523 }, { 523, 523, 524 } },
        { 3, { 523 }, { 523, 524 }, { 523, 524, 525 } }, { 2, { 523, 523 }, { 523, 523, 524 }, { 523, 524, 524 } }, { 3, { 525 }, { 525, 523 }, { 525 } },
        { 1, { 523, 523, 524 }, { 523, 524 } , { 523, 524, 523 } }, { nil, { 523 }, {} }, { nil, { 522, 531, 94 } }, { 4, { 523 }, {}, { 526 } },
        { 5, { 527, 527, 528 }, { 527, 528, 529 }, { 527, 527, 528 } },
    }) do
        local on = {}
        for n = 2, #each do on = SI.runes(each[n], on) end
        local what = 'runes ' .. encode({ select(2, unpack(each, 1, #each)) })
        check(what, on.lead, each[1])
        check(what .. ' any', fits('rune', { runes = on }, 0), each[1] ~= nil)
        for v = 1, 8 do check(what .. ' ' .. v, fits('rune', { runes = on }, v), v == each[1]) end
        check(what .. ' to start with', SI.value('rune', { runes = on }), each[1] or 0)
    end
    check('no buffs known: no rune', SI.runes(nil, {}).lead, nil)
    check('nothing known yet: no rune', fits('rune', nil, 0), false)
    check('no time yet: not day', SI.fits({ when = { { id = 'day' } } }, { kind = 'field' }), false)
    check('no time yet: not night', SI.fits({ when = { { id = 'night' } } }, { kind = 'field' }), false)
    local rules = SI.clean({
        { when = { { id = 'battle' }, { id = 'night' } }, preset = 'a' }, { on = false, when = { { id = 'alone' } }, preset = 'b' },
        { when = { { id = 'day' } }, preset = 'gone' }, { when = { { id = 'day' } }, preset = 'c' }, 'junk', { when = {}, preset = 'd' },
        { when = { { id = 'nonsense' }, { id = 'job', value = 'x' } }, preset = 'e' }, { when = { { id = 'day' } } },
    })
    check('junk rules left out', #rules, 4)
    local known = { a = 1, b = 1, c = 1 }
    check('the first that fits, past one off and one whose preset is gone', SI.pick(rules, 'd', now, known), 'c')
    now.status, now.minute = 1, 0
    check('all its conditions', SI.pick(rules, 'd', now, known), 'a')
    now.status = 0
    check('none: the Default', SI.pick(rules, 'd', now, known), 'd')

    -- for one piece alone
    local ITEMS = { [10] = { slots = 1, skill = 6 }, [11] = { slots = 3, skill = 3 }, [12] = { slots = 3, skill = 1 }, [20] = { slots = 2, shield_size = 3 },
        [21] = { slots = 2, skill = 0 }, [30] = { slots = 32 }, [31] = { slots = 8, skill = 26 }, [32] = { slots = 4, skill = 25 }, [33] = { slots = 512 } }
    local function item_of(id) return ITEMS[id] end
    for id, piece in pairs({ [10] = 'main', [11] = 'main', [12] = 'main', [20] = 'shield', [30] = 'body', [32] = 'ranged' }) do
        check('the piece item ' .. id .. ' is', SI.piece_of(ITEMS[id]), piece)
    end
    for _, id in ipairs({ 21, 31, 33, 99 }) do check('item ' .. id .. ' has nothing to glow', SI.piece_of(ITEMS[id]), nil) end
    check('a sword in each hand', encode(SI.worn({ [0] = 11, [1] = 11 }, item_of)), encode({ main = 11, sub = 11 }))
    check('a sword and a shield', encode(SI.worn({ [0] = 11, [1] = 20, [5] = 30 }, item_of)), encode({ main = 11, shield = 20, body = 30 }))
    check('a great axe and its grip, and arrows', encode(SI.worn({ [0] = 10, [1] = 21, [3] = 31 }, item_of)), encode({ main = 10 }))
    check('claws on both hands', encode(SI.worn({ [0] = 12, [1] = 0 }, item_of)), encode({ main = 12, sub = 12 }))
    check('nothing worn', next(SI.worn({}, item_of)), nil)
    now.worn = { main = 11, sub = 11, body = 30 }
    local mine = SI.clean({
        { when = { { id = 'gear', value = 11 }, { id = 'battle' } }, preset = 'a' }, { when = { { id = 'gear', value = 11 } }, preset = 'b' },
        { when = { { id = 'gear', value = 30 } }, preset = 'gone' }, { when = { { id = 'gear', value = 30 } }, preset = 'c' },
        { when = { { id = 'gear', value = 10 } }, preset = 'c' }, { when = { { id = 'gear', value = 0 } }, preset = 'c' }, { when = { { id = 'gear' } }, preset = 'c' },
        { when = { { id = 'alone' } }, preset = 'b' },
    })
    check('one without its piece left out', #mine, 7)
    local function own()
        local out = {}
        for piece, each in pairs(SI.gear(mine, now, known)) do out[piece] = each.preset .. each.rule end
        return encode(out)
    end
    check('each piece its own, both hands alike', own(), encode({ main = 'b2', sub = 'b2', body = 'c4' }))
    now.status = 1
    check('the higher one first, in battle', own(), encode({ main = 'a1', sub = 'a1', body = 'c4' }))
    check('and the rest by the others', SI.pick(mine, 'd', now, known), 'b')
    now.status, now.worn.body, now.worn.sub = 0, nil, nil
    check('taken off', own(), encode({ main = 'b2' }))
    check('to start with', SI.value('gear', { worn = { body = 30 } }), 30)
    check('nothing to start with', SI.value('gear', {}), 0)
    now.worn = nil
    check('not known yet', own(), encode({}))

    for _, each in ipairs(SI.CONDITIONS) do
        if each.id ~= nil then check(each.id .. ' has a value when it asks for one', SI.value(each.id, now) ~= nil, each.value ~= nil) end
    end
end

-------------------------------------------------------------------------------
-- The action packet, written as the server writes it
-------------------------------------------------------------------------------
local A = require('action')
local function action(actor, category, targets)
    local bits = {}
    local function put(v, n)
        for _ = 1, n do bits[#bits + 1] = v % 2 v = math.floor(v / 2) end
    end
    put(0, 40) put(actor, 32) put(#targets, 6) put(0, 4) put(category, 4) put(0, 32) put(0, 32)
    for _, target in ipairs(targets) do
        put(target.id, 32) put(#target, 4)
        for _, r in ipairs(target) do
            put(0, 5) put(r.animation or 0, 12) put(0, 7) put(0, 3) put(123, 17) put(r.message, 10) put(0, 31)
            put(r.added and 1 or 0, 1)
            if r.added then put(3, 6) put(1, 4) put(77, 17) put(163, 10) end
            put(r.spikes and 1 or 0, 1)
            if r.spikes then put(3, 6) put(1, 4) put(9, 14) put(44, 10) end
        end
    end
    while #bits % 8 ~= 0 do bits[#bits + 1] = 0 end
    local out = {}
    for i = 1, #bits, 8 do
        local b = 0
        for k = 7, 0, -1 do b = b * 2 + bits[i + k] end
        out[#out + 1] = string.char(b)
    end
    return table.concat(out)
end
local MOB = 17199999
do
    local got = A.read(action(4660000001 % 2 ^ 32, 1, { { id = MOB, { message = 1, added = true, spikes = true }, { message = 15 }, { message = 67, animation = 1 }, { message = 1, animation = 2 } } }))
    check('who', got.actor, 4660000001 % 2 ^ 32)
    check('melee', got.kind, 'melee')
    check('whom', got.hits[1].target, MOB)
    check('three of four landed', #got.hits, 3)
    check('the first', got.hits[1].blow .. got.hits[1].hand .. tostring(got.hits[1].critical), '1mainfalse')
    check('the third, a critical from the off hand', got.hits[2].blow .. got.hits[2].hand .. tostring(got.hits[2].critical), '3subtrue')
    check('a kick is no weapon', got.hits[3].blow .. got.hits[3].hand, '4ranged')
    check('a miss', A.read(action(5, 1, { { id = MOB, { message = 15 } } })), nil)
    check('a spell', A.read(action(5, 4, { { id = MOB, { message = 2 } } })), nil)
    check('a weapon skill', A.read(action(5, 3, { { id = MOB, { message = 185 } } })).kind, 'skill')
    check('a shot', A.read(action(5, 2, { { id = MOB, { message = 352 } } })).kind, 'shot')
    local two = A.read(action(5, 3, { { id = MOB, { message = 185, added = true } }, { id = MOB + 1, { message = 185 } } })).hits
    check('two monsters', #two, 2)
    check('the blows counted on through them', two[1].blow .. two[1].hand .. two[2].blow, '1main2')
    local whole = action(5, 1, { { id = MOB, { message = 1 } } })
    for n = 0, #whole - 1 do check('cut short at ' .. n .. ': no error', pcall(A.read, whole:sub(1, n)), true) end
end

-------------------------------------------------------------------------------
-- The addon
-------------------------------------------------------------------------------
do
    local files, chat, logs, events, saved = {}, {}, {}, {}, {}
    local clip, picked_file, opened = '', nil, 0
    local now, server = 100, 1009810800 + 86400 * 30
    local me = { id = 1001, zone = 100, job = 1, status = 0, hpp = 90, index = 1024 }
    local mates, entities, bag, item_skill = {}, {}, {}, 2
    local bags = {} -- by number, else `bag`
    local gear_of = nil -- gear.lua's
    local status_effects = {}
    local worn = { [0] = { container = 0, index = 0 } }
    local gear = { -- what those are; the rest are weapons of a kind
        [701] = { name = 'Iron Sword', slots = 3, skill = 3 }, [702] = { name = 'Red Robe', slots = 32 }, [703] = { name = 'Green Robe', slots = 32 },
        [704] = { name = 'Potion' }, [705] = { name = 'Leather Belt', slots = 1024 }, [706] = { name = 'Great Blade', slots = 1, skill = 4 },
    }
    local seen = { glow = {}, trail = {}, saber = {}, element = {}, footprints = {}, sparks = {} }

    local pressed, held, down, cursor, item, frame, key_down, typed, mouse = nil, nil, false, { 0, 0 }, nil, 0, nil, {}, { 0, 0 }
    local drawn, bad, camera, window_x = {}, {}, {}, 100
    local children, windows = 0, 0
    local furthest = 0 -- the rightmost thing to click on a page
    local dropped = nil -- the slider just let go of
    local sized = { 0, 0 } -- the window's size, as asked for
    local function look(name, v)
        if type(v) == 'number' and (v ~= v or math.abs(v) == math.huge) then bad[#bad + 1] = name end
        if type(v) == 'table' then for _, n in pairs(v) do look(name, n) end end
    end
    local drawlist = setmetatable({}, { __index = function (_, name)
        return function (_, ...)
            for i = 1, select('#', ...) do
                local v = select(i, ...)
                look(name, v)
                if name == 'AddText' and type(v) == 'string' then drawn[v] = true end
            end
        end
    end })
    local font = { GetFontBaked = function () return nil end }
    local right, menu = nil, nil -- the piece right-clicked, the menu that's open
    local imgui = setmetatable({
        GetIO = function () return { DeltaTime = 0.1, DisplaySize = { x = 1920, y = 1080 } } end, GetTime = function () return now end, GetFont = function () return font end,
        AddFontFromFileTTF = function () return font end, CalcTextSize = function (s) return #s * 7, 14 end, GetWindowDrawList = function () return drawlist end,
        GetWindowPos = function () return window_x, 100 end, GetMousePos = function () return mouse[1], mouse[2] end, IsMouseDown = function () return down end,
        SetNextWindowSize = function (size) if size[2] > 0 then sized = size end end,
        SetCursorScreenPos = function (p) look('cursor', p) cursor = p end, GetCursorScreenPos = function () return cursor[1], cursor[2] end,
        GetItemRectMin = function () return 0, 0 end, GetItemRectSize = function () return 100, 24 end,
        InvisibleButton = function (key, size) item = { key = key } if children > 0 then furthest = math.max(furthest, cursor[1] + size[1]) end return key == pressed end, IsItemHovered = function () return item ~= nil and item.key == pressed end,
        InputTextWithHint = function (id, _, buf)
            item = { key = id }
            if typed[id] ~= nil then buf[1], typed[id] = typed[id], nil return true end
            return false
        end,
        ColorEdit3 = function (id, c)
            item = { key = id }
            if typed[id] ~= nil then c[1], c[2], c[3], typed[id] = typed[id][1], typed[id][2], typed[id][3], nil return true end
            return false
        end,
        IsItemActive = function () return item ~= nil and item.key == held end, GetFrameCount = function () return frame end, GetScrollY = function () return 0 end,
        IsWindowFocused = function () return true end, IsKeyPressed = function (key) return key == key_down end, IsItemFocused = function () return false end,
        IsItemDeactivated = function () return item ~= nil and item.key == dropped end, IsMouseClicked = function () return false end,
        IsItemClicked = function (button) return button == 1 and item ~= nil and item.key == right end,
        OpenPopup = function (key) menu = key end, BeginPopup = function (key) return key == menu end,
        Selectable = function (key) if key == pressed then menu = nil return true end return false end,
        Begin = function () windows = windows + 1 return true end, End = function () windows = windows - 1 end,
        BeginChild = function () children = children + 1 return true end, EndChild = function () children = children - 1 end,
        BeginTooltip = function () return true end,
    }, { __index = function () return function () end end })

    local function world_fn(name) return function (index, o)
        if index == nil then seen[name] = {} else seen[name][index] = o ~= nil and decode(encode(o)) or nil end
    end end
    _G.addon = {}
    _G.vana = {
        imgui = imgui, log = function (line) logs[#logs + 1] = line end, json = { encode = encode, decode = decode },
        paths = { addon = 'nowhere', addons = 'root' },
        config = { get = function (_, name) return name == 'close.escape' and '1' or name == 'offset.y' and '-15' or nil end },
        camera = { preview = function (key, value) look('camera', value) camera[key] = value end },
        time = { clock = function () return now end },
        ui = { screen = function () return 1920, 1080 end, open_file = function () return picked_file end },
        chat = { write = function (line) chat[#chat + 1] = line end },
        events = { on = function (name, fn) events[name] = events[name] or {} table.insert(events[name], fn) end },
        system = { clipboard = function () return clip end, set_clipboard = function (text) clip = text return true end, open_folder = function () opened = opened + 1 end },
        encoding = { from_shift_jis = function (s) return s end },
        ashita = { object = function () end, string = function (_, id) return 'Zone of ' .. id end },
        packets = { last = function () return ('\0'):rep(0x80) .. (me.mog and '\1' or '\2') .. ('\0'):rep(40) end },
        gamedata = { zones = { [100] = { type_names = { 'outdoors' } }, [230] = { type_names = { 'city' } }, [140] = { type_names = { 'dungeon' } } } },
        game = {
            player = function () return { buffs = status_effects } end,
            self = function () if me.id == nil then return nil end return me.id, me.zone, me.job, 75, 2, 37, me.status, 0, 100, 100, 0, me.hpp, 100 end,
            party = function ()
                local members = { { active = true, id = me.id, target_index = me.index } }
                for i = 2, 18 do members[i] = mates[i - 1] or { active = false, id = 0, target_index = 0 } end
                return { members = members }
            end,
            entity = function (index) return entities[index] end,
            entity_by_id = function (id) for index, e in pairs(entities) do if e.id == id then return { index = index, id = id } end end end,
            equipment = function () return worn end, container = function (id) if bags[id] ~= nil then return bags[id] or nil end return bag end, world = function () return { server_time = server } end,
            item = function (id) return gear[id] or { id = id, name = 'Item ' .. id .. ' name', skill = item_skill } end,
        },
        world = { weapon_parts = true, glow = world_fn('glow'), trail = function (index, o)
            for _, each in pairs(o ~= nil and o.pieces or {}) do if each.style == 'none' then error('style') end end
            return world_fn('trail')(index, o)
        end, saber = world_fn('saber'), element = world_fn('element'), footprints = function (index, o)
            if o ~= nil and o.picture ~= nil and o.picture:find('broken') then error('picture') end
            return world_fn('footprints')(index, o)
        end, sparks = function (index, o) seen.sparks[#seen.sparks + 1] = { index, o } end },
        settings = {
            register = function (o)
                saved.data = saved.data or decode(encode(o.defaults))
                saved.save = function () saved.count = (saved.count or 0) + 1 return true end
                return saved
            end,
            folder = function () return 'settings' end, read = function (name) return files[name] end,
            write = function (name, text) files[name] = text return true end, remove = function (name) files[name] = nil return true end,
        },
        fs = { exists = function () return false end, list = function (folder)
            local out, part = {}, folder:match('([^\\]+)$')
            for name in pairs(files) do if name:match('^' .. part .. '/') then out[#out + 1] = name:match('/(.+)$') end end
            table.sort(out)
            return out
        end },
    }
    local function raise(name, ...) local r for _, fn in ipairs(events[name] or {}) do r = fn(...) end return r end
    local function start()
        for _, name in ipairs({ 'ui', 'gfx', 'presets', 'situations', 'gear', 'action', 'apply', 'framing', 'views', 'settings', 'icon' }) do package.loaded[name] = nil end
        events = {}
        local make = require('gear')
        package.loaded.gear = function (V) gear_of = make(V) return gear_of end
        dofile(dir .. 'vanaglow.lua')
        raise('load')
    end
    local function frames(n) for _ = 1, n or 1 do frame, now, server = frame + 1, now + 0.1, server + 0 drawn = {} raise('present') end end
    local function press(key) pressed = key frames() pressed = nil frames() end
    local function menu_of(page, id, what)
        local key = '##vg_' .. page .. '_menu_' .. id
        right = '##vg_' .. page .. '_piece_' .. id
        frames()
        right = nil
        press((what == 'copy' and 'Copy' or 'Paste') .. key .. '_' .. what)
    end
    local function command(line) return raise('command', { command = line }) end
    local function preset(id) return PR.unpack(files['presets/' .. id .. '.json'], decode)[1] end
    local function count() local n = 0 for name in pairs(files) do if name:match('^presets/') then n = n + 1 end end return n end

    me.id = nil
    start()
    check('the presets it starts with are files', count(), #PR.STARTERS)
    frames(5)
    check('nobody in the world: nothing glows', next(seen.glow), nil)
    me.id = 1001
    frames(4)
    check('the Default on the weapon', seen.glow[1024] ~= nil and seen.glow[1024].pieces.main.color, '#FF6A20')
    check('nothing on the body', seen.glow[1024].pieces.body, nil)
    check('the resolution', seen.glow[1024].resolution, 2)
    check('no trail out of battle', seen.trail[1024], nil)
    me.status = 1
    frames()
    check('a trail in battle, at once', seen.trail[1024] ~= nil and seen.trail[1024].pieces.main ~= nil and seen.trail[1024].pieces.sub ~= nil, true)
    check('no saber', seen.saber[1024], nil)

    -- hits
    entities[300] = { id = MOB, status = 0 }
    raise('packet_in', { id = 0x028, data = action(me.id, 1, { { id = MOB, { message = 1 } } }) })
    check('sparks at the monster', seen.sparks[1] and seen.sparks[1][1], 300)
    check('from the player', seen.sparks[1][2].from, 1024)
    raise('packet_in', { id = 0x028, data = action(me.id + 1, 1, { { id = MOB, { message = 1 } } }) })
    raise('packet_in', { id = 0x028, data = action(me.id, 1, { { id = MOB, { message = 15 } } }) })
    check("not for somebody else's, nor a miss", #seen.sparks, 1)
    check('which blow', seen.sparks[1][2].blow, 1)
    raise('packet_in', { id = 0x028, data = action(me.id, 1, { { id = MOB, { message = 15 }, { message = 1 }, { message = 1, animation = 1 } } }) })
    check('a burst for each that landed', #seen.sparks, 3)
    check('each its own hand', seen.sparks[2][2].blow .. seen.sparks[2][2].hand .. seen.sparks[3][2].blow .. seen.sparks[3][2].hand, '2main3sub')

    -- the window
    check('/glow is taken', command('/glow'), true)
    check('another command is not', command('/glowing'), false)
    frames(15)
    check('the window is up', drawn['VanaGlow'] ~= nil or next(drawn) ~= nil, true)
    press('##vg_glow_on_body')
    check('the body glows', seen.glow[1024].pieces.body ~= nil, true)
    check('and is in the file', preset('ember').pieces.body.on, true)
    press('##vg_look_color5')
    check('in the colour picked', preset('ember').pieces.body.color, '#4CE06A')
    press('##vg_look_match')
    check('or its own colours', preset('ember').pieces.body.match, true)
    typed['##vg_look_color_any'] = { 1, 0, 0.5 }
    down = true
    frames()
    check('a colour being picked shows', seen.glow[1024].pieces.body.color, '#FF0080')
    check("and isn't written yet", preset('ember').pieces.body.color, '#4CE06A')
    down = false
    frames()
    check('until the mouse is up', preset('ember').pieces.body.color, '#FF0080')
    press('##vg_all_armor')
    check('all armour', preset('ember').pieces.feet.on and preset('ember').pieces.feet.color, '#FF0080')
    check('but the face', preset('ember').pieces.face.on, false)
    press('##vg_look_effect4')
    check('an effect', preset('ember').pieces.body.effect, 'rainbow')
    local was = seen.glow[1024].pieces.body.color
    frames(3)
    check('that moves', seen.glow[1024].pieces.body.color ~= was, true)
    mouse, held, down = { 100000, 0 }, '##vg_look_strength', true
    frames(2)
    held, down = nil, false
    frames(2)
    check('a slider', preset('ember').pieces.body.strength, PR.RANGE.strength[2])
    press('##vg_look_strength.reset')
    check('put back', preset('ember').pieces.body.strength, PR.RANGE.strength[3])

    -- the character framed: to the side with room, the other, and the player's own camera again
    check('the camera left alone', next(camera), nil)
    press('##vanaglow_frame')
    check('to the right of a window on the left', camera['offset.x'] > 12 and camera['offset.x'] < 30, true)
    check('and level', camera['offset.y'], 0)
    camera = {}
    frames()
    check('kept there', camera['offset.x'] ~= nil and camera['offset.y'], 0)
    press('##vanaglow_frame')
    check('then the left', camera['offset.x'], -30)
    press('##vanaglow_frame')
    check("then the player's own", camera['offset.x'], 0)
    check('up and down too', camera['offset.y'], -15)
    camera = {}
    frames()
    check('and left alone', next(camera), nil)
    window_x = 1200
    press('##vanaglow_frame')
    check('a window on the right: the left first', camera['offset.x'] < -12, true)
    command('/glow')
    frames()
    check('closed: put back', camera['offset.y'], -15)
    command('/glow')
    frames(15)
    press('##vanaglow_frame')
    press('##vanaglow_mini')
    check('minimised: put back', camera['offset.y'], -15)
    command('/glow')
    frames(15)
    press('##vanaglow_frame')
    raise('unload')
    check('unloaded: put back', camera['offset.y'], -15)
    window_x = 100
    frames()

    -- the window sized by its corner, each page at its smallest and at its biggest
    check('the usual size', sized[1] .. 'x' .. sized[2], '710x640')
    local function drag(dx, dy)
        mouse, held, down = { 805, 735 }, '##vg_grip', true
        local before = sized[1] .. 'x' .. sized[2]
        frames(2)
        check('taking hold moves nothing', sized[1] .. 'x' .. sized[2], before)
        mouse = { mouse[1] + dx, mouse[2] + dy }
        frames(2)
        held, down = nil, false
        frames(2)
    end
    local saves = saved.count or 0
    drag(100, 50)
    check('dragged bigger', sized[1] .. 'x' .. sized[2], '810x690')
    check('kept, once', saved.count - saves, 1)
    drag(-900, -900)
    check('no smaller than what fits', sized[1] .. 'x' .. sized[2], '664x400')
    for i = 1, 6 do
        press('##vg_tab' .. i)
        furthest = 0
        frames(2)
        check('page ' .. i .. ' fits at its smallest', furthest > 0 and furthest <= window_x + 664 - 12 - 14 + 0.01, true) -- (the edge, the scroll bar)
    end
    drag(9000, 9000)
    check('no bigger than the screen', sized[1] .. 'x' .. sized[2], '1912x1072')
    for i = 1, 6 do press('##vg_tab' .. i) frames(2) end
    press('##vg_tab1')
    press('##vanaglow_settings')
    press('##vg_size_usual')
    frames(2)
    check('back to the usual', sized[1] .. 'x' .. sized[2], '710x640')
    press('##vanaglow_settings')

    -- a new preset, named, copied, deleted
    press('##vg_new')
    check('a new preset', saved.data.picked, 'ember_2')
    check('named after the first', preset('ember_2').name, 'Ember 2')
    frames(2)
    typed['##vg_name'] = 'My / own'
    held = '##vg_name'
    frames(2)
    held = nil
    frames(2)
    check('named', preset('ember_2').name, 'My own')
    press('##vg_copy')
    check('copied', PR.unpack(clip, decode)[1].name, 'My own')
    press('##vg_export')
    check('a file to share', files['shared/My own.json'] ~= nil and opened, 1)
    local n = count()
    press('##vg_paste')
    check('added again', count(), n + 1)
    check('under a name of its own', preset(saved.data.picked).name, 'My own 2')
    clip = 'nonsense'
    press('##vg_paste')
    check('nonsense adds none', count(), n + 1)
    press('##vg_delete')
    check('one click deletes nothing', count(), n + 1)
    press('##vg_delete')
    check('two do', count(), n)
    local temp = os.tmpname()
    local f = io.open(temp, 'wb')
    f:write(encode(PR.pack({ PR.STARTERS[2].preset, PR.STARTERS[3].preset })))
    f:close()
    picked_file = temp
    press('##vg_import')
    os.remove(temp)
    check('two from a file', count(), n + 2)
    picked_file = nil
    press('##vg_import')
    check('none picked, none added', count(), n + 2)
    saved.data.picked = 'saber_blue'
    frames(3)
    check('the saber on while its preset is open', seen.saber[1024] ~= nil and seen.saber[1024].color, '#2F80FF')
    check('and nothing glows under it', seen.glow[1024], nil)
    check('its blade out to be looked at', seen.saber[1024].lit, true)

    -- trails, hits and fun
    press('##vg_tab5')
    press('##vg_saber')
    check('the saber off', preset('saber_blue').saber.on, false)
    frames(2)
    check('and gone', seen.saber[1024], nil)
    press('##vg_saber')
    press('##vg_saber_hands1')
    frames(2)
    check('one hand', #seen.saber[1024].slots, 1)
    press('##vg_saber_hands3')
    check('the first hilt', seen.saber[1024].hilt .. seen.saber[1024].hilt2, 'classicclassic')
    press('##vg_saber_design2')
    press('##vg_saber_design_off6')
    frames(2)
    check('a hilt for each hand', seen.saber[1024].hilt .. seen.saber[1024].hilt2, 'curvedcross')
    press('##vg_saber_hilt')
    frames(2)
    check('and none', tostring(seen.saber[1024].hilt) .. tostring(seen.saber[1024].hilt2), 'falsefalse')
    press('##vg_saber_hilt')
    check('a plain blade first', seen.saber[1024].shape .. seen.saber[1024].shape2, 'defaultdefault')
    press('##vg_saber_shape5')
    press('##vg_saber_shape_off7')
    frames(2)
    check('a shape for each hand', seen.saber[1024].shape .. seen.saber[1024].shape2, 'axescythe')
    press('##vg_saber_shape1')
    press('##vg_saber_shape_off1')
    press('##vg_saber_lit2')
    frames(2)
    check('its blade always out', seen.saber[1024].lit, true)
    -- footprints
    local function prints() return seen.footprints[1024] or {} end
    check('no footprints yet', seen.footprints[1024], nil)
    press('##vg_prints')
    frames(2)
    check('boots, in light', tostring(prints().shape) .. tostring(prints().paint) .. tostring(prints().effect), 'bootsfalsenone')
    for i, each in ipairs(PR.PRINTS) do
        press('##vg_prints_shape' .. i)
        frames(2)
        check('footprints: ' .. each[1], prints().shape, each[1])
    end
    for i, each in ipairs(PR.PRINT_EFFECTS) do
        press('##vg_prints_effect' .. i)
        frames(2)
        check('footprints with ' .. each[1], prints().effect, each[1])
    end
    press('##vg_prints_paint2')
    press('##vg_prints_colors3')
    frames(2)
    check('paint, in a rainbow', tostring(prints().paint) .. tostring(prints().rainbow), 'truetrue')
    press('##vg_prints_colors2')
    frames(2)
    check("the light saber's colour", prints().color, preset('saber_blue').saber.color)
    press('##vg_prints_colors1')
    press('##vg_prints_color1')
    frames(2)
    check('one of its own', prints().color, '#FF3B30')
    local folders = opened
    press('##vg_prints_folder')
    check('a folder for pictures', opened == folders + 1 and files['pictures/How to.txt'] ~= nil, true)
    files['pictures/cat.png'], files['pictures/broken.png'] = 'x', 'x'
    files['pictures/How to.txt'] = nil
    press('##vg_prints_refresh')
    press('##vg_prints_picture2')
    frames(2)
    check('a picture of your own', prints().picture, 'settings\\pictures\\cat.png')
    check('in its own colours', prints().color, '#FFFFFF')
    press('##vg_prints_tint')
    frames(2)
    check('or in yours', prints().color, '#FF3B30')
    press('##vg_prints_picture1')
    frames(6)
    check('one that cannot be read: the shape', tostring(prints().picture) .. prints().shape .. prints().color, 'nilmoons#FF3B30')
    check('and saved', preset('saber_blue').prints.picture, 'broken.png')
    press('##vg_prints_shape1')
    check('a shape puts it away', preset('saber_blue').prints.picture, '')
    press('##vg_prints_on')
    frames(2)
    check('the footprints off', seen.footprints[1024], nil)
    check('the saber as it was', seen.saber[1024] ~= nil, true)
    press('##vg_tab3')
    local function trail(hand) local pieces = (seen.trail[1024] or {}).pieces or {} return pieces[hand] or {} end
    press('##vg_trails_piece_main')
    press('##vg_trail_when2')
    check('a trail always', preset('saber_blue').trails.main.when, 'always')
    check('in its own colours', trail('main').follow, false)
    check('a soft one', trail('main').style, 'soft')
    check('from the hand', tostring(trail('main').start) .. ' ' .. trail('main').finish, 'nil 1')
    press('##vg_trail_hand')
    frames(2)
    check('from where it is picked to', trail('main').start, 0)
    local function dragged(key)
        mouse, held, down = { 100000, 0 }, key, true
        frames(2)
        dropped, held, down = key, nil, false
        frames(1)
        dropped = nil
        frames(2)
    end
    dragged('##vg_trail_start')
    check('its start, pushing nothing past the end', trail('main').start .. ' ' .. trail('main').finish, '0.95 1')
    check('... saved', preset('saber_blue').trails.main.start, 95)
    press('##vg_trail_hand')
    frames(2)
    check('from the hand again', trail('main').start, nil)
    check('no length of its own to fit', drawn['Length'], nil)
    press('##vg_trail_style3')
    frames(2)
    check('a flame', trail('main').style, 'flame')
    check("the other hand's as it was", preset('saber_blue').trails.sub.style, 'soft')
    press('##vg_trail_follow')
    frames(2)
    check("in the glow's", trail('main').follow, true)
    press('##vg_trail_color1')
    check('its own colour is left alone then', preset('saber_blue').trails.main.color, '#7FC0FF')
    press('##vg_trail_follow')
    check('and its own again', preset('saber_blue').trails.main.follow, false)
    press('##vg_trail_all_weapon')
    frames(2)
    check('both hands like it', trail('sub').style, 'flame')
    press('##vg_trails_piece_sub')
    press('##vg_trail_style4')
    frames(2)
    check('and one of its own', trail('main').style .. trail('sub').style, 'flamebrush')
    menu_of('trails', 'main', 'copy')
    menu_of('trails', 'sub', 'paste')
    frames(2)
    check('pasted', trail('sub').style, 'flame')
    press('##vg_trails_on_sub')
    frames(2)
    check('off that hand', trail('sub').style, nil)
    press('##vg_tab1')
    press('##vg_glow_piece_main')
    press('##vg_glow_on_main')
    press('##vg_tab4')
    press('##vg_sparks')
    press('##vg_sparks')
    frames(2)
    check('all of the weapon glows', seen.glow[1024].pieces.main.start .. ' ' .. seen.glow[1024].pieces.main.finish, '0 1')
    press('##vg_tab1')
    dragged('##vg_look_start')
    check('the tip alone', seen.glow[1024].pieces.main.start .. ' ' .. seen.glow[1024].pieces.main.finish, '0.95 1')
    press('##vg_glow_on_main')
    press('##vg_tab2')
    check('no element yet', seen.element[1024], nil)
    menu_of('elements', 'body', 'paste')
    frames(2)
    check('nothing to paste yet', seen.element[1024], nil)
    press('##vg_elements_piece_main')
    press('##vg_element_on')
    frames(2)
    local function has(id) local pieces = (seen.element[1024] or {}).pieces or {} return pieces[id] and pieces[id].element end
    check('fire first', has('main'), 'fire')
    check('on that piece alone', has('sub'), nil)
    check('in its own colour', seen.element[1024].pieces.main.color, nil)
    check('at its own speed', seen.element[1024].pieces.main.speed, 1)
    check('all along the weapon', seen.element[1024].pieces.main.start .. ' ' .. seen.element[1024].pieces.main.finish, '0 1')
    press('##vg_element_kind5')
    press('##vg_elements_on_sub')
    press('##vg_elements_on_body')
    press('##vg_element_kind6')
    frames(2)
    check('two daggers and the body, an element each', has('main') .. ' ' .. has('sub') .. ' ' .. has('body'), 'lightning fire water')
    check('... as saved', preset('saber_blue').elements.main.kind .. preset('saber_blue').elements.body.kind, 'lightningwater')
    menu_of('elements', 'main', 'copy')
    menu_of('elements', 'legs', 'paste')
    frames(2)
    check('pasted on the legs, on', has('legs'), 'lightning')
    check('... a copy of its own', has('main') .. ' ' .. has('body'), 'lightning water')
    press('##vg_element_kind1')
    frames(2)
    check('changed there and not where it is from', has('legs') .. ' ' .. has('main'), 'fire lightning')
    local glows = encode(preset('saber_blue').pieces)
    press('##vg_tab1')
    menu_of('glow', 'feet', 'paste')
    check("an element isn't pasted as a glow", encode(preset('saber_blue').pieces), glows)
    press('##vg_glow_on_head')
    menu_of('glow', 'head', 'copy')
    menu_of('glow', 'feet', 'paste')
    check('a glow is copied too', preset('saber_blue').pieces.feet.on, true)
    press('##vg_glow_on_main')
    menu_of('glow', 'main', 'copy')
    menu_of('glow', 'sub', 'paste')
    frames(2)
    check('copied with it', seen.glow[1024].pieces.sub.start, 0.95)
    press('##vg_glow_on_main')
    press('##vg_glow_on_sub')
    press('##vg_glow_on_head')
    press('##vg_glow_on_feet')
    press('##vg_tab2')
    press('##vg_elements_piece_body')
    press('##vg_element_all_armor')
    frames(2)
    check('all armour like it', has('head') .. has('hands') .. has('legs') .. has('feet') .. tostring(has('face')), 'waterwaterwaterwaternil')
    check('and no weapon', has('main'), 'lightning')
    press('##vg_elements_piece_main')
    press('##vg_element_all_weapon')
    press('##vg_element_own')
    frames(2)
    check('all weapons like it', has('sub') .. has('ranged') .. has('shield'), 'lightninglightninglightning')
    check('in a colour picked', seen.element[1024].pieces.main.color, PR.PIECE_COLOR)
    press('##vg_element_own')
    press('##vg_element_trail')
    frames(2)
    check('its trail', trail('main').style, 'lightning')
    check('... on that hand alone', trail('sub').style, nil)
    press('##vg_element_when1')
    frames(2)
    check('in battle or not', preset('saber_blue').elements.main.when, 'battle')
    for _, id in ipairs({ 'main', 'sub', 'ranged', 'shield', 'head', 'body', 'hands', 'legs', 'feet' }) do press('##vg_elements_on_' .. id) end
    frames(2)
    check('and off', seen.element[1024], nil)

    -- situations
    press('##vg_tab6')
    press('##vg_add_rule')
    check('a situation', #saved.data.rules, 1)
    check('for the preset open', saved.data.rules[1].preset, 'saber_blue')
    press('##vg_rule1_and')
    check('and another condition', #saved.data.rules[1].when, 2)
    press('##vg_rule1_drop2')
    check('taken out', #saved.data.rules[1].when, 1)
    for _, id in ipairs({ 'job', 'weapon', 'item', 'zone' }) do
        saved.data.rules[1].when[1] = { id = id, value = require('situations').value(id, { job = 3, skill = 2, main = 5, zone = 100 }) }
        frames(2)
    end
    -- an enspell cast on the player, by whoever
    local before = saved.data.rules[1].preset
    local function status() command('/vanaglow status') return chat[#chat] end
    saved.data.rules[1].when[1], saved.data.rules[1].preset = { id = 'enspell', value = 1 }, 'saber_blue'
    status_effects = { 33, 95 }
    frames(40)
    check('Enblizzard is not Enfire', status():find('Enfire', 1, true), nil)
    status_effects = { 33, 277 }
    frames(40)
    check('Enfire is on', status():find('(Enfire)', 1, true) ~= nil, true)
    saved.data.rules[1].when[1] = { id = 'rune', value = 2 }
    status_effects = { 523 }
    frames(40)
    check('Ignis is not Gelus', status():find('Gelus', 1, true), nil)
    status_effects = { 523, 524 }
    frames(40)
    check('Gelus is on', status():find('(Gelus)', 1, true) ~= nil, true)
    saved.data.rules[1].when[1] = { id = 'enspell', value = 1 }
    status_effects = {}
    frames(40)
    check('and worn off', status():find('(Enfire)', 1, true), nil)
    saved.data.rules[1].when[1], saved.data.rules[1].preset = { id = 'zone', value = 1 }, before
    press('##vg_rule1_1_here')
    check('the zone in hand', saved.data.rules[1].when[1].value, 100)
    saved.data.rules[1].when = { { id = 'battle' } }
    press('##vg_add_rule')
    press('##vg_rule2_up')
    press('##vg_rule1_delete')
    check('one left', #saved.data.rules, 1)
    press('##vg_rule1_on')
    check('off', saved.data.rules[1].on, false)
    press('##vg_rule1_on')

    -- the settings page
    press('##vanaglow_settings')
    press('##vg_res4')
    check('the resolution picked', saved.data.resolution, 4)
    press('##vg_try')
    check('not worn while open', saved.data.try, false)
    press('##vg_scale_auto')
    check('a size of its own', saved.data.scale, 100)
    press('##vg_scale.reset')
    check('fits the screen again', saved.data.scale, 0)
    mouse, held, down = { 100000, 0 }, '##vg_scale', true
    frames(2)
    check('not under the mouse', saved.data.scale, 0)
    dropped, held, down = '##vg_scale', nil, false
    frames(1)
    dropped = nil
    frames(2)
    check('the scale dragged', saved.data.scale, 250)
    press('##vg_scale.reset')
    press('##vg_icon_fire')
    check('an icon', saved.data.icon.glyph, 'fire')
    key_down = 526
    frames()
    key_down = nil
    frames(2)
    press('##vanaglow_mini')
    check('minimised', saved.data.mini, true)
    frames(20)
    command('/vanaglow')
    check('and back', saved.data.mini, false)
    frames(15)
    key_down = 526
    frames()
    key_down = nil
    frames(30)

    -- by what's going on
    me.status = 1
    frames(4)
    check('in battle: the saber', seen.saber[1024] ~= nil, true)
    me.status = 0
    frames(2)
    check('out of it: the Default', seen.saber[1024] == nil and seen.glow[1024] ~= nil, true)
    saved.data.rules = { { on = true, when = { { id = 'indoors' } }, preset = 'frost' } }
    me.zone = 140
    frames(4)
    check('a dungeon is indoors', seen.glow[1024].pieces.main.color, '#6FD8FF')
    me.zone, me.mog = 230, true
    frames(4)
    check('so is the Mog House', seen.glow[1024].pieces.main.color, '#6FD8FF')
    me.mog = false
    frames(4)
    check('a town is not', seen.glow[1024].pieces.main.color, '#FF6A20')
    saved.data.rules = { { on = true, when = { { id = 'weapon', value = 2 } }, preset = 'frost' } }
    worn[0], bag[7] = { container = 0, index = 7 }, { id = 16465 }
    frames(4)
    check('by the kind of weapon', seen.glow[1024].pieces.main.color, '#6FD8FF')
    item_skill, bag[7] = 3, { id = 16500 }
    frames(4)
    check('another kind', seen.glow[1024].pieces.main.color, '#FF6A20')

    -- a weapon and a robe with looks of their own, the rest as it was
    saved.data.rules = {}
    local usual = PR.clean(preset('ember'))
    for _, id in ipairs({ 'body', 'head', 'hands', 'legs', 'feet' }) do usual.pieces[id].on = false end
    files['presets/ember.json'] = encode(PR.pack({ usual }))
    files['presets/red.json'] = encode(PR.pack({ { name = 'Red body', pieces = { body = { on = true, color = '#FF0000' }, head = { on = true } } } }))
    files['presets/bolt.json'] = encode(PR.pack({ { name = 'Bolt', pieces = { main = { on = true, color = '#0000FF' }, sub = { on = true, color = '#0000FE' } },
        elements = { main = { on = true, kind = 'lightning' }, body = { on = true } }, saber = { on = true, length = 2 } } }))
    for i = 1, 16 do bags[i] = false end
    bags[0] = { capacity = 81, [1] = { id = 701 }, [2] = { id = 701 }, [3] = { id = 702 }, [4] = { id = 704 }, [5] = { id = 705 } }
    bags[8] = { capacity = 81, [1] = { id = 703 }, [2] = { id = 706 }, [3] = { id = 703 } }
    worn = { [0] = { container = 0, index = 1 }, [1] = { container = 0, index = 0 }, [5] = { container = 0, index = 3 } }
    command('/glow')
    frames(15)
    press('##vg_tab6')
    press('##vg_add_rule')
    local rule = saved.data.rules[1]
    press('##vg_rule1_1_is')
    typed['##vanaglow_pick_search'] = 'specific'
    frames(2)
    for i, each in ipairs(require('situations').CONDITIONS) do if each.id == 'gear' then press('##vanaglow_pick_' .. i) end end
    local function offered(name)
        press('##vg_rule1_1_is')
        typed['##vanaglow_pick_search'] = 'main weapon'
        frames(2)
        local there = drawn[name] == true
        press('##vg_rule1_1_is')
        return there
    end
    local gear_rule = rule.when[1]
    check('the old one is not offered', offered('Nothing matches'), true)
    rule.when[1] = { id = 'item', value = 701 }
    frames(4)
    check('but one from before works', status(), '[VanaGlow] On now: ' .. preset(rule.preset).name .. ' (Iron Sword)')
    check('and is named', offered('Nothing matches'), false)
    rule.when[1] = gear_rule
    frames(2)
    check('for a piece', rule.when[1].id .. rule.when[1].value, 'gear701')
    frames(40)
    press('##vg_rule1_1_value')
    frames(2)
    local function options(value)
        local out = {}
        for i, each in ipairs(gear_of.options(value)) do out[i] = each.header ~= nil and '[' .. each.header .. ']' or each[2] end
        return table.concat(out, ' ')
    end
    check('all there is, what is worn first', options(701), '[Worn now] Iron Sword (Main hand) Red Robe (Body) [Weapons] Great Blade [Body] Green Robe')
    check('one that is gone is named', options(706), '[Worn now] Iron Sword (Main hand) Red Robe (Body) [Weapons] Great Blade [Body] Green Robe')
    check('none picked', options(0):sub(1, 12), 'Pick a piece')
    press('##vg_rule1_1_value')
    furthest = 0
    drag(-9000, -9000)
    furthest = 0
    frames(2)
    check('it fits at its smallest', furthest > 0 and furthest <= window_x + 664 - 12 - 14 + 0.01, true)
    press('##vg_rule1_and')
    press('##vg_rule1_drop2')
    drag(46, 240)
    rule.preset = 'red'
    frames(4)
    check('a look with nothing for it says so', drawn['Nothing on for this piece'], true)
    rule.preset = 'bolt'
    saved.data.rules[2] = { on = true, when = { { id = 'gear', value = 702 } }, preset = 'red' }
    saved.data.rules[3] = { on = true, when = { { id = 'battle' } }, preset = 'frost' }
    frames(4)
    check('and one that has, not', drawn['Nothing on for this piece'], nil)
    check('the line says which', status(), '[VanaGlow] On now: Ember (Default); Iron Sword: Bolt; Red Robe: Red body')
    command('/glow')
    frames(30)
    local glow = function (piece) local each = seen.glow[1024].pieces[piece] return each and each.color end
    check('the sword its own', glow('main'), '#0000FF')
    check('the off hand not', glow('sub'), '#FF6A20')
    check('the robe its own', glow('body'), '#FF0000')
    check('nothing else of theirs', tostring(glow('head')) .. tostring(seen.element[1024].pieces.body), 'nilnil')
    check('its element and light saber', seen.element[1024].pieces.main.element .. #seen.saber[1024].slots .. seen.saber[1024].slots[1], 'lightning1main')
    me.status = 1
    frames(4)
    check('in battle the rest changes', glow('main') .. glow('sub') .. glow('body'), '#0000FF#6FD8FF#FF0000')
    check("its trail none, the other hand's there", tostring(seen.trail[1024].pieces.main) .. tostring(seen.trail[1024].pieces.sub ~= nil), 'niltrue')
    seen.sparks = {}
    raise('packet_in', { id = 0x028, data = action(me.id, 1, { { id = MOB, { message = 1 }, { message = 1, animation = 1 }, { message = 1, animation = 2 } } }) })
    check("no sparks of its own, the other hand's and a kick's", #seen.sparks .. seen.sparks[1][2].hand, '2sub')
    me.status = 0
    worn[1] = { container = 0, index = 2 }
    frames(4)
    check('one in each hand: both', glow('main') .. glow('sub'), '#0000FF#0000FE')
    check('named once', status(), '[VanaGlow] On now: Ember (Default); Iron Sword: Bolt; Red Robe: Red body')
    worn[1], worn[5] = nil, { container = 8, index = 1 }
    frames(4)
    check('another robe: none', glow('body'), nil)
    worn[0] = { container = 8, index = 2 }
    frames(4)
    check('another weapon: as it was', glow('main') .. tostring(seen.saber[1024]) .. tostring(seen.element[1024]), '#FF6A20nilnil')
    worn, bags, saved.data.rules = { [0] = { container = 0, index = 7 } }, {}, {}
    frames(4)

    -- the party
    mates[1], entities[1025] = { active = true, id = 1002, target_index = 1025 }, { id = 1002, status = 0 }
    mates[2] = { active = true, id = 1003, target_index = 0 }
    frames(4)
    check("the party doesn't at first", seen.glow[1025], nil)
    saved.data.party = 'same'
    frames(4)
    check('the same as the player', seen.glow[1025] ~= nil and seen.glow[1025].pieces.main.color, '#FF6A20')
    saved.data.party = 'frost'
    frames(4)
    check('or a preset', seen.glow[1025].pieces.main.color, '#6FD8FF')
    entities[1025] = nil
    frames(4)
    check('out of range: gone', seen.glow[1025], nil)

    -- commands
    chat = {}
    command('/vanaglow frost')
    check('the Default by name', saved.data.default, 'frost')
    command('/vanaglow light saber, red')
    check('with spaces in it', saved.data.default, 'saber_red')
    saved.data.rules, me.status = {}, 0
    frames(4)
    check('its hilt alone while standing', seen.saber[1024] ~= nil and seen.saber[1024].lit, false)
    me.status = 1
    frames(2)
    check('its blade out in battle', seen.saber[1024].lit, true)
    me.status = 0
    frames(2)
    command('/vanaglow list') command('/vanaglow status') command('/vanaglow export ember') command('/vanaglow nonsense')
    check('each says something', #chat > 8, true)
    command('/vanaglow off')
    frames(3)
    check('off: nothing', next(seen.glow) == nil and next(seen.saber) == nil and next(seen.trail) == nil, true)
    command('/vanaglow on')
    frames(3)
    check('on again', next(seen.saber) ~= nil, true)
    raise('unload')
    check('unloaded: nothing', next(seen.saber), nil)

    -- again, with everything gone but one, and its settings spoilt
    for name in pairs(files) do if name ~= 'presets/frost.json' and name ~= 'given.json' then files[name] = nil end end
    saved.data.default, saved.data.picked, saved.data.rules, saved.data.icon, saved.data.resolution, saved.data.scale = 'gone', 5, 'x', 7, 'high', nil
    saved.data.w, saved.data.h = nil, 'tall'
    start()
    frames(4)
    check('the presets deleted stay deleted', count(), 1)
    check('one there is is the Default', saved.data.default, 'frost')

    -- presets from before No glow: given once, and not over one of theirs
    raise('unload')
    files['given.json'] = nil
    start()
    check('No glow is given', count(), 2)
    check('and shows nothing', PR.shows(preset('no_glow')), false)
    saved.data.default = 'no_glow'
    frames(10)
    check('nothing glows with it', next(seen.glow) == nil and next(seen.trail) == nil and next(seen.saber) == nil and next(seen.element) == nil, true)
    saved.data.default = 'frost'
    raise('unload')
    files['presets/no_glow.json'] = nil
    start()
    check('deleted, it stays deleted', count(), 1)
    raise('unload')
    files['given.json'], files['presets/mine.json'] = nil, encode(PR.pack({ { name = 'no GLOW' } }))
    start()
    check('one of that name already: none given', count(), 2)
    raise('unload')
    files['given.json'], files['presets/mine.json'], files['presets/no_glow.json'] = nil, nil, 'spoilt'
    start()
    check('a file of that name is left as it is', files['presets/no_glow.json'], 'spoilt')
    check('and the log says so', #logs == 1 and logs[1]:find('no_glow.json', 1, true) ~= nil, true)
    logs[1] = nil
    files['presets/no_glow.json'] = nil

    -- a trail with a length of its own from before, fitted to the weapon
    raise('unload')
    files['presets/frost.json'] = encode(PR.pack({ { name = 'Frost', trails = { main = { on = true, when = 'always', length = 1.4 } } } }))
    start()
    command('/vanaglow')
    frames(20)
    check('as long as it was', seen.trail[1024].pieces.main.length, 1.4)
    press('##vg_tab3')
    press('##vg_trails_piece_main')
    press('##vg_trail_fit')
    frames(2)
    check('as long as the weapon', seen.trail[1024].pieces.main.length, nil)
    check('... saved', preset('frost').trails.main.length, nil)

    -- a VanaCore from before a part of a weapon: the same as it was
    raise('unload')
    vana.world.weapon_parts = nil
    files['presets/frost.json'] = encode(PR.pack({ PR.STARTERS[2].preset }))
    start()
    command('/vanaglow')
    frames(20)
    press('##vg_tab3')
    check('and why', drawn['Start and End need a newer VanaCore.'], true)
    press('##vg_trail_hand')
    check('nothing to pick there', preset('frost').trails.main.hand, true)

    -- a VanaCore from before the elements: all the rest
    raise('unload')
    vana.world.element = nil
    start()
    command('/vanaglow')
    frames(20)
    press('##vg_tab2')
    press('##vg_elements_on_main')
    frames(2)
    check('no element there', preset('frost').elements.main.on, false)
    check('and why', drawn['Elements need a newer VanaCore.'], true)

    -- an older VanaCore: the weapons alone
    raise('unload')
    vana.world = { glow = world_fn('glow') }
    start()
    command('/vanaglow')
    frames(20)
    check('the old way of asking', seen.glow[1024] ~= nil and seen.glow[1024].slots ~= nil and seen.glow[1024].color, '#6FD8FF')
    press('##vg_tab2')
    press('##vg_tab6')
    raise('packet_in', { id = 0x028, data = action(me.id, 1, { { id = MOB, { message = 1 } } }) })
    raise('unload')
    vana.world = nil
    start()
    command('/vanaglow')
    frames(20)
    raise('unload')

    for _, line in ipairs(logs) do print('LOG ' .. line) end
    check('nothing went wrong on the way', #logs, 0)
    check('no number drawn that is none', bad[1], nil)
    check('every window ended', windows, 0)
    check('every box ended', children, 0)
end

print(('%d checks, %d failed'):format(ran, failed))
os.exit(failed == 0 and 0 or 1)
