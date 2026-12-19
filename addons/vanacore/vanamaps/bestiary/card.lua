-- The monster card (VanaMaps on CatsEyeXI; once the Bestiary addon): target a monster and a card tells you what it is.
-- Its level against yours, whether it will come for you and how it notices you, whether it links, its HP, what it drops
-- and how often, and for a notorious monster what it pops from, with the server's own numbers. Its map button opens
-- VanaMaps at the monster: its spawn points marked and its page beside them (the Monsters tab, bestiary/tab.lua).
--
-- In game (/bes works as well as /bestiary): the card on or off, settings, scale, dock, close/open, clear; /bes help.
--
-- Where the numbers come from: catseyexi.com's database (/api/mob/spawn/<id>), one request per monster, kept on disk
-- (settings\addons\vanamaps\bestiary\cache\) and refreshed in the background every few days; the game itself for the
-- name, HP percent and claim; CatsEyeXI's server for the exact HP (vana.game.request_max_hp); and the server's answer to
-- /check for the exact level, whenever you /check (data.lua). Drop rates are base rates, before Treasure Hunter.
--
-- Only on CatsEyeXI (vana.game.server().name): elsewhere there is no card and /bes says why.
return function (C)
local imgui = vana.imgui
if imgui == nil then
    print('bestiary needs a newer VanaCore.Core.dll (vana.imgui)')
    return
end

local U = C.U -- VanaMaps' drawing kit (the family's, tools/make_ui.py)
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix
local GFX = require('gfx') -- (G here is the card's glyphs)
local D = require('bestiary.data')
local I = require('bestiary.items')

-- x, y: where the floating card was dragged, as fractions of the screen; -1 = beside the target window.
-- docked: the card is a drawer on a side of the screen (edge), its tab at tab_y (a fraction of the screen's height);
-- open: the drawer is pulled out; tab: its tab shows at the side while it's shut
local DEFAULTS = {
    auto = true, scale = 0, opacity = 100, bg_opacity = 100, rows = 6, theme = 'aurora', drops = true, nm = true, compact = false,
    x = -1, y = -1, docked = false, open = true, edge = 'right', tab_y = -1, tab = true,
    hide_engaged = true, -- the card goes while you fight (your weapon drawn), and comes back after
}
local config = vana.settings.register({ name = 'bestiary', defaults = DEFAULTS })
local cfg = config.data
if cfg.tucked ~= nil then -- (0.1's first tuck: tucked was a drawer shut)
    if cfg.tucked then cfg.docked, cfg.open = true, false end
    cfg.tucked = nil
    config:save()
end

-- everything the card keeps between frames
local st = {
    want = false, anim = 0, id = nil, index = nil, last = nil, swap = 1, swap_at = 0, h = 0, content_h = 0,
    expanded = false, settings = false, settings_anim = 0, hp = {}, zone = nil, save_at = 0, rect = nil,
    drag = nil, hover = 0, px = nil, py = nil, out = 0, dock_drag = nil, tab = nil, tab_show = cfg.docked and 1 or 0,
    tab_hover = 0, edge_hint = 0, edge_side = nil,
}
BESTIARY = { st = st, D = D, cfg = cfg, save = function () config:save() end } -- (VanaMaps' Lua state: for a test's eyes, through VanaCore's MCP)

-- (on CatsEyeXI only: its database is the one the card reads)
local function on_cexi()
    local ok, s = pcall(vana.game.server)
    return ok and type(s) == 'table' and s.name == 'CatsEyeXI'
end
C.on_cexi = on_cexi

local function clock() return vana.time.clock() end
local function say(text) vana.chat.write('[Bestiary] ' .. text, 106) end
local function fail(where, err) vana.log('bestiary ' .. where .. ': ' .. tostring(err)) end

local function auto_scale()
    local _, sh = vana.ui.screen()
    return math.max(60, math.min(250, math.floor((sh or 1080) / 1080 * 100 / 5 + 0.5) * 5))
end
local function scale_now() return (cfg.scale and cfg.scale > 0) and cfg.scale or auto_scale() end
-- the card's background alone (0 to 100): what's on it keeps the card's own opacity
local function bg_opacity() return math.max(0, math.min(100, tonumber(cfg.bg_opacity) or 100)) end

-------------------------------------------------------------------------------
-- Glyphs: Font Awesome code points in VanaCore's own font (the kit's icon() knows only Party Finder's names)
-------------------------------------------------------------------------------

local G = {
    eye = 0xF06E, ear = 0xF2A2, droplet = 0xF043, magic = 0xE2CA, fist = 0xF6DE, bolt = 0xF0E7, scent = 0xF72E,
    link = 0xF0C1, crown = 0xF521, skull = 0xF54C, paw = 0xF1B0, leaf = 0xF06C, clock = 0xF017, gem = 0xF3A5,
    ninja = 0xF504, binoculars = 0xF1E5, up = 0xF077, down = 0xF078, gear = 0xF013, xmark = 0xF00D, out = 0xF08E,
    warn = 0xF071, ghost = 0xF6E2, dice = 0xF522, flag = 0xF024, check = 0xF00C, heart = 0xF21E, user = 0xF007,
    lock = 0xF023, rotate = 0xF021, sack = 0xF81D, box = 0xF466, search = 0xF002, pin = 0xF3C5, hourglass = 0xF252,
    left = 0xF053, right = 0xF054, to_left = 0xF100, to_right = 0xF101, undock = 0xF2D2, book = 0xF02D,
}
-- a monster family's sigil (by the server's super family); anything not listed keeps the paw
local FAMILY_GLYPH = {}
for glyph_code, names in pairs({
    [0xF6D5] = 'Dragon Wyvern Wyrm Hydra Amphiptere Zilant Pteraketos Wivre Raptor Lizard Eft Cockatrice',
    [0xF520] = 'Bird Greater_Bird Colibri Hippogryph Harpeia Apkallu Tulfaire Bat Bat_Trio',
    [0xF578] = 'Pugil Orobon Rockfin Crab Cracklaw Uragnite Clionid Sea_Monk Murex Limule',
    [0xF717] = 'Spider Diremite Scorpion Antlion Chigoe',
    [0xE599] = 'Worm Sandworm Leech Slug Crawler Gorger',
    [0xF6E2] = 'Ghost Skeleton Corse Qutrub Shadow Doomed Weeper Corpselights Dullahan Vampyr',
    [0xF188] = 'Bee Beetle Fly Gnat Ladybug Mantid Moth Wamoura Chapuli Bztavian Craver',
    [0xF6D3] = 'Hound Cerberus Gnole Fenrir',
    [0xF6BE] = 'Coeurl Tiger Manticore Khimaira CaitSith Behemoth',
    [0xF52E] = 'frog-toad Matamata Adamantoise',
    [0xF6F0] = 'Dhalmel Buffalo Ram Sheep Bugard Monoceros Tauri',
    [0xF4D8] = 'Sapling Treant Mandragora Morbol Funguar Flytrap Snapweed Rafflesia Belladonna Leafkin Sabotender Goobbue Yggdreant',
    [0xF043] = 'Slime Flan Amoeban',
    [0xF544] = 'Doll Golem Gear Automaton Iron_Giant Statue Spheroid Biotech Siege_Engine Chariot Rampart Magic_Pot',
    [0xF7E4] = 'Elemental Hybrid_Elemental Bomb Bomb-Cluster Ifrit Shiva Garuda Titan Ramuh Leviathan Carbuncle Diabolos Odin Alexander Atomos',
    [0xF3ED] = 'Orc Quadav Yagudo Goblin Sahagin Tonberry Antica Lamiae Lamiae-Merrow Mamool_Ja Troll Gigas Bugbear Moogle Qiqirn Kindred Imp Gargouille',
    [0xF06E] = 'Ahriman Hecteyes Panopt Euvhi',
}) do
    for name in names:gmatch('%S+') do FAMILY_GLYPH[name:lower()] = glyph_code end
end

-- whether VanaCore's font has the glyph (a newer Font Awesome name might not be in it)
local has_cache = {}
local function has_glyph(code)
    local h = has_cache[code]
    if h == nil then
        h = true
        local ok, baked = pcall(F.icons.GetFontBaked, F.icons, 16)
        if ok and baked then
            local ok2, g = pcall(baked.FindGlyph, baked, code)
            if ok2 then h = g ~= nil and g.Codepoint == code end
        end
        has_cache[code] = h
    end
    return h
end

local glyph = GFX.icon

-------------------------------------------------------------------------------
-- Words and colours
-------------------------------------------------------------------------------

-- a drop's chance, as people say it, and the colour of how rare it is (rarer is brighter, as loot tables go)
local TIERS = {
    { min = 24, name = 'Very common', color = '#C9D1E0' },
    { min = 10, name = 'Common', color = '#5EE39A' },
    { min = 5, name = 'Uncommon', color = '#5BA8FF' },
    { min = 1, name = 'Rare', color = '#B07CFF' },
    { min = 0, name = 'Very rare', color = '#FFB347' },
}
local function tier(chance)
    for _, t in ipairs(TIERS) do if chance >= t.min then return t end end
    return TIERS[#TIERS]
end
local function percent(chance)
    if chance >= 10 then return string.format('%d%%', math.floor(chance + 0.5)) end
    if chance >= 0.1 then
        local s = string.format('%.1f', chance):gsub('%.0$', '')
        return s .. '%'
    end
    if chance > 0 then return '<0.1%' end
    return '—'
end
local function duration(seconds)
    if not seconds or seconds <= 0 then return nil end
    if seconds < 90 then return math.floor(seconds + 0.5) .. 's' end
    local m = seconds / 60
    if m < 90 then return math.floor(m + 0.5) .. 'm' end
    local h = m / 60
    if h < 36 then
        local s = string.format('%.1f', h):gsub('%.0$', '')
        return s .. 'h'
    end
    return math.floor(h / 24 + 0.5) .. 'd'
end
local function long_duration(seconds)
    local d = duration(seconds)
    if not d then return nil end
    return (d:gsub('s$', ' seconds'):gsub('m$', ' minutes'):gsub('h$', ' hours'):gsub('d$', ' days'))
end

local function hp_color(f)
    if f > 0.5 then return mix(P.warn, P.ok, (f - 0.5) * 2) end
    return mix(P.danger, P.warn, f * 2)
end

local function tip(text)
    if text and text ~= '' then U.with_font(F.text, T.small, imgui.SetTooltip, text) end
end

-- a round button with a glyph in it, and what it does
local function icon_button(dl, key, x, y, size, code, color, text)
    local pressed, hovered = GFX.icon_button(dl, key, x, y, size, code, color)
    if hovered then tip(text) end
    return pressed
end

local function open_page(url)
    local ok, opened = pcall(vana.system.open_url, url)
    if ok and opened then
        U.toast('info', 'Opened in your browser', url:gsub('^https?://', ''), 3, 'arrow-right')
    else
        pcall(vana.system.set_clipboard, url)
        U.toast('info', 'Link copied', url:gsub('^https?://', ''), 4, 'circle-check')
    end
end

-------------------------------------------------------------------------------
-- What's targeted
-------------------------------------------------------------------------------

local function me()
    local ok, id, zone, job, level, _, _, status = pcall(vana.game.self)
    if not ok then return {} end
    return { id = id, zone = zone, job = job, level = level, status = status }
end

-- the monster you have targeted now: its entity, or nil
local function target_monster()
    local ok, t = pcall(vana.game.target)
    if not ok or not t or not t.active or (t.index or 0) == 0 then return nil end
    local e = vana.game.entity(t.index)
    if not e or bit.band(e.spawn_flags or 0, 0x10) == 0 then return nil end
    return e
end

-- the exact maximum HP: CatsEyeXI's server answers vana.game.request_max_hp. VanaCore keeps the answer on the entity
-- for a minute only, so the card keeps its own, and asks again after two (a monster that respawns rolls its level again).
-- A dynamic entity (a camp the server makes as it runs) has an index of 0x700 or more; its id holds for one boot
local function is_camp(e) return (e.index or 0) >= 0x700 end

-- The site's monster for entity e (and its state), a camp's checked against its name
local function lookup(e) return D.get(e.id, e.name, is_camp(e)) end

local function want_hp(e)
    if vana.game.request_max_hp == nil then return end
    local have = st.hp[e.id]
    if e.hp_max and e.hp_max_source == 'server' then
        if not have or have.hp_max ~= e.hp_max then st.hp[e.id] = { status = 'ok', hp_max = e.hp_max, at = clock() } end
        return
    end
    if have and (have.status == 'asking' or clock() - have.at < 120) then return end
    st.hp[e.id] = { status = 'asking', at = clock(), hp_max = have and have.hp_max }
    local ok, sent = pcall(vana.game.request_max_hp, e.id, function (answers)
        local a = answers and answers[1]
        if a then
            local keep = st.hp[e.id] and st.hp[e.id].hp_max
            st.hp[e.id] = { status = a.status, hp_max = (a.status == 'ok' and a.hp_max) or (a.status ~= 'hidden' and keep) or nil, at = clock() }
        end
    end)
    if not ok or not sent then st.hp[e.id] = { status = 'unsent', at = clock() } end
end

-- who holds the claim: 'you' (you or your party and alliance), 'other', or nil
local function claim_of(e, self_id)
    local cid = e.claim_id or 0
    if cid == 0 then return nil end
    if cid == bit.band(self_id or 0, 0xFFFF) or cid == self_id then return 'you' end
    local ok, party = pcall(vana.game.party)
    if ok and party and party.members then
        for _, m in pairs(party.members) do
            if m and m.active and m.id and (m.id == cid or bit.band(m.id, 0xFFFF) == cid) then return 'you' end
        end
    end
    return 'other'
end

-------------------------------------------------------------------------------
-- The card's parts. Each draws at (x, y), w wide, and returns the y under it.
-------------------------------------------------------------------------------

local PAD_X = 16
local HEAD_H = 42 -- (the card's head; the drawer's tab has its top where the card's is)

local function chip(dl, key, x, y, label, color, glyphs, tooltip, strong, pulse)
    local th = S(T.tiny + 9)
    local lw = label ~= '' and U.measure(label, F.semi, T.tiny) or 0
    local gw = #glyphs * S(T.tiny + 4)
    local w = S(9) + gw + (label ~= '' and (lw + (gw > 0 and S(5) or 0)) or 0) + S(9)
    imgui.SetCursorScreenPos({ x, y })
    local _, hovered, hv = U.hit(key, w, th, th / 2)
    dl:AddRectFilled({ x, y }, { x + w, y + th }, u32(color, (strong and 0.2 or 0.11) + 0.08 * hv), th / 2)
    dl:AddRect({ x, y }, { x + w, y + th }, u32(color, (strong and 0.65 or 0.35) + 0.3 * hv), th / 2, 15, 1)
    if pulse then
        -- a slow breath round it: this one matters
        local p = 0.5 + 0.5 * math.sin(imgui.GetTime() * 3)
        dl:AddRect({ x - S(2), y - S(2) }, { x + w + S(2), y + th + S(2) }, u32(color, 0.12 + 0.25 * p), th / 2 + S(2), 15, S(1.5))
    end
    local gx = x + S(9)
    for _, g in ipairs(glyphs) do
        glyph(dl, gx + S(T.tiny) / 2, y + th / 2, g, color, T.tiny)
        gx = gx + S(T.tiny + 4)
    end
    if label ~= '' then
        U.text_mid(dl, gx + (gw > 0 and S(1) or 0), y + th / 2, label, mix(color, P.text, 0.25), F.semi, T.tiny)
    end
    if hovered then tip(tooltip) end
    return w, th
end

-- the chips in a row that wraps: { label, color, glyphs, tooltip, strong }
local function chips(dl, x, y, w, list)
    local cx, row_h = x, 0
    for i, c in ipairs(list) do
        local th = S(T.tiny + 9)
        local lw = c[1] ~= '' and U.measure(c[1], F.semi, T.tiny) or 0
        local gw = #c[3] * S(T.tiny + 4)
        local cw = S(18) + gw + (c[1] ~= '' and (lw + (gw > 0 and S(5) or 0)) or 0)
        if cx > x and cx + cw > x + w then
            cx, y = x, y + row_h + S(6)
        end
        chip(dl, '##bes_chip' .. i, cx, y, c[1], c[2], c[3], c[4], c[5], c[6])
        cx = cx + cw + S(6)
        row_h = th
    end
    return y + row_h
end

local function level_text(mob, checked)
    if checked and checked.level then return 'Lv ' .. checked.level, true end
    if checked and checked.itg then return 'Lv ??', true end
    if not mob or not mob.min_level then return nil end
    if mob.min_level == mob.max_level then return 'Lv ' .. mob.min_level end
    return 'Lv ' .. mob.min_level .. '–' .. mob.max_level
end

-- the difficulty to colour by: /check's when there is one, else the worse end of the level range
local function difficulty(mob, checked, my_level)
    if checked and checked.difficulty then return checked.difficulty, checked.difficulty end
    if checked and checked.itg then return 7, 7 end
    if not mob or not mob.max_level or not my_level then return nil end
    return D.difficulty(my_level, mob.min_level), D.difficulty(my_level, mob.max_level)
end

local CLOSE = 24 -- (room for the close button, right of the level)

local function draw_header(dl, x, y, w, e, mob, t, my)
    local h = S(HEAD_H)
    local mid = y + h / 2
    local bg = bg_opacity() / 100 -- (the head's gradient is the background's: it fades with it)
    if bg > 0 then GFX.glow(dl, x, y, w, h, t, S(14), bg) end
    local checked = D.checked[e.id]
    local d_lo, d_hi = difficulty(mob, checked, my.level)
    local dcol = d_hi and D.DIFFICULTY[d_hi].color or P.dim
    local is_nm = mob and mob.nm ~= nil or (checked and checked.itg)

    -- the sigil, plain, in the difficulty's colour; a crown for a notorious monster
    local sigil = (mob and mob.family_key and FAMILY_GLYPH[mob.family_key]) or G.paw
    if sigil ~= G.paw and not has_glyph(sigil) then sigil = G.paw end
    glyph(dl, x + S(PAD_X + 8), mid, is_nm and G.crown or (e.hpp == 0 and G.skull or sigil), is_nm and P.gold or dcol, T.body)

    -- the level and the /check, at the right, in the difficulty's colour: "Lv 72–74 - DC"
    local lv, exact = level_text(mob, checked)
    local level_w = 0
    if lv then
        local code = d_hi and (d_lo ~= d_hi and (D.DIFFICULTY[d_lo].code .. '–' .. D.DIFFICULTY[d_hi].code) or D.DIFFICULTY[d_hi].code)
        if checked and checked.itg then code = 'ITG' end
        local label = code and (lv .. ' - ' .. code) or lv
        local tw, th = U.measure(label, F.dispb, T.h2)
        local pw, ph = tw + (exact and S(16) or 0), th + S(6)
        local px, py = x + w - S(PAD_X) - S(CLOSE) - pw, mid - ph / 2
        imgui.SetCursorScreenPos({ px, py })
        local _, hovered = U.hit('##bes_level', pw, ph, S(9))
        U.text_mid(dl, px, mid, label, dcol, F.dispb, T.h2)
        if exact then glyph(dl, px + pw - S(6), mid, G.check, dcol, T.tiny, 0.9) end
        level_w = pw
        if hovered then
            local lines = {}
            if checked and checked.level then
                lines[#lines + 1] = 'Level ' .. checked.level .. ', from your /check'
                local bits = {}
                if checked.def ~= 0 then bits[#bits + 1] = checked.def < 0 and 'high defense' or 'low defense' end
                if checked.eva ~= 0 then bits[#bits + 1] = checked.eva < 0 and 'high evasion' or 'low evasion' end
                if #bits > 0 then lines[#lines + 1] = 'It has ' .. table.concat(bits, ' and ') .. ' for you' end
            elseif checked and checked.itg then
                lines[#lines + 1] = '/check: impossible to gauge (a notorious monster)'
            elseif mob and mob.min_level then
                lines[#lines + 1] = 'This spawn is level ' .. lv:sub(4) .. '. /check it for the exact level'
            end
            if d_hi and my.level then
                lines[#lines + 1] = (d_lo ~= d_hi and (D.DIFFICULTY[d_lo].name .. ' to ' .. D.DIFFICULTY[d_hi].name) or D.DIFFICULTY[d_hi].name)
                    .. ' for you (level ' .. my.level .. ')'
            end
            tip(table.concat(lines, '\n'))
        end
    end

    -- close: into the edge of the screen (its tab brings it back)
    local cs = S(22)
    if icon_button(dl, '##bes_close', x + w - S(PAD_X) - cs + S(7), mid - cs / 2, cs, G.xmark, P.dim,
        'Close: it slides into the edge of the screen, and its tab there brings it back') then
        st.act = 'close'
    end
    level_w = level_w + S(CLOSE)

    -- the name
    local nx = x + S(PAD_X + 23)
    local name_w = w - (nx - x) - level_w - S(PAD_X) - S(10)
    local name = (mob and mob.name) or D.pretty(e.name) or '?'
    U.text_mid(dl, nx, mid, U.fit(name, F.dispb, T.h1, name_w), P.text, F.dispb, T.h1)
    return y + h, { x = x, y = y, w = w - level_w - S(PAD_X) - S(8), h = h }
end

local function draw_hp(dl, x, y, w, e, mob, my)
    local px = x + S(PAD_X)
    local bw = w - S(PAD_X) * 2
    local hpp = math.max(0, math.min(100, e.hpp or 0))
    want_hp(e)
    local info = st.hp[e.id]
    local max = (info and info.hp_max) or (e.hp_max_source ~= 'estimate' and e.hp_max) or nil
    local left
    if max and max > 0 then
        left = string.format('%d / %d', math.floor(max * hpp / 100 + 0.5), max)
    elseif info and info.status == 'hidden' then
        left = 'Hidden'
    elseif mob and mob.hp then
        left = '~' .. mob.hp .. ' max'
    end
    local cy = y + S(10)
    U.text_mid(dl, px, cy, 'HP', P.faint, F.semi, T.tiny)
    local lx = px + U.measure('HP', F.semi, T.tiny) + S(8)
    if left then U.text_mid(dl, lx, cy, left, P.text, F.semi, T.small) end
    local claim = claim_of(e, my.id)
    local right = tostring(hpp) .. '%'
    local rw = U.measure(right, F.dispb, T.body)
    U.text_mid(dl, px + bw - rw, cy, right, hp_color(hpp / 100), F.dispb, T.body)
    if claim then
        local label = claim == 'you' and 'Yours' or 'Claimed'
        local col = claim == 'you' and P.ok or P.danger
        local cw = U.measure(label, F.semi, T.tiny)
        local cx = px + bw - rw - S(12) - cw - S(14)
        glyph(dl, cx + S(4), cy, G.flag, col, T.tiny)
        U.text_mid(dl, cx + S(14), cy, label, col, F.semi, T.tiny)
    end
    local by = y + S(22)
    local bh = S(6)
    dl:AddRectFilled({ px, by }, { px + bw, by + bh }, u32(P.well), bh / 2)
    local f = hpp / 100
    if f > 0 then
        local c = hp_color(f)
        dl:AddRectFilled({ px, by }, { px + bw * f, by + bh }, u32(c, 0.9), bh / 2)
        dl:AddRectFilled({ px + S(2), by + 1 }, { px + math.max(S(2), bw * f - S(2)), by + bh / 2 }, u32('#FFFFFF', 0.18), bh / 4)
    end
    dl:AddRect({ px, by }, { px + bw, by + bh }, u32(P.line, 0.8), bh / 2, 15, 1)
    return by + bh + S(12)
end

local SENSE = {
    { 'sight', G.eye, 'sight' }, { 'sound', G.ear, 'sound' }, { 'low_hp', G.droplet, 'low HP' },
    { 'magic', G.magic, 'magic' }, { 'weaponskill', G.fist, 'weapon skills' }, { 'ability', G.bolt, 'job abilities' },
    { 'scent', G.scent, 'scent' },
}

local CAMP_KIND = {
    manaburn = { 'Manaburn camp', '#7FB8FF', 'A manaburn camp of the ventures' },
    venture  = { 'Venture camp', '#E3B25E', 'A camp of the ventures' },
    camp     = { 'Camp', '#9FD3B8', 'A camp' },
}

-- with_family: the family as the first pill (the card; the Monsters tab's page says it under the name)
local function draw_behaviour(dl, x, y, w, mob, e, my, with_family)
    local list = {}
    if with_family and mob.family then
        list[#list + 1] = { mob.family, P.accent2, {}, 'What kind of monster it is.' }
    end
    if mob.camp then
        local k = CAMP_KIND[mob.camp.kind] or CAMP_KIND.camp
        local from = mob.camp.source and mob.camp.source ~= '' and mob.camp.source ~= 'custom_mob'
            and (' (' .. tostring(mob.camp.source):gsub('_', ' ') .. ')') or ''
        list[#list + 1] = { k[1], k[2], { G.flag }, k[3] .. from .. ', made by the server as it runs.' }
    end
    if mob.aggro then
        local gl, words = {}, {}
        for _, s in ipairs(SENSE) do
            if mob.senses[s[1]] then gl[#gl + 1] = s[2] words[#words + 1] = s[3] end
        end
        local how = #words > 0 and ('It notices you by ' .. table.concat(words, ', '):gsub(', ([^,]+)$', ' and %1') .. '.') or ''
        -- the server leaves you alone while it checks Too Weak for you (zone_entities.cpp), unless you rest
        local d_lo, d_hi = difficulty(mob, D.checked[e.id], my.level)
        if d_hi == 0 then
            list[#list + 1] = { "Won't aggro you", mix(P.danger, P.dim, 0.55), gl,
                'An aggressive monster, but it checks Too Weak for you, so it leaves you alone unless you rest. ' .. how }
        else
            local note = (d_lo == 0) and '\nThe lowest levels of this spawn check Too Weak for you and leave you be.' or ''
            list[#list + 1] = { 'Aggressive', P.danger, gl, 'Attacks you on its own. ' .. how .. note, true, true }
        end
    else
        list[#list + 1] = { 'Passive', P.ok, { G.leaf }, 'Leaves you alone unless you attack it.' }
    end
    if mob.link then
        list[#list + 1] = { 'Links', P.warn, { G.link }, 'Others of its kind nearby join in when it fights.' }
    end
    if mob.true_detection then
        list[#list + 1] = { 'True sight', '#C98BFF', { G.binoculars }, 'Sees and hears through Sneak and Invisible.' }
    end
    if not mob.nm and mob.respawn and mob.respawn > 0 and (mob.spawntype or 0) == 0 then
        list[#list + 1] = { duration(mob.respawn), P.dim, { G.rotate }, 'Comes back about ' .. long_duration(mob.respawn) .. ' after it dies.' }
    end
    return chips(dl, x + S(PAD_X), y, w - S(PAD_X) * 2, list) + S(14)
end

local function section(dl, x, y, w, label, count, color)
    local px = x + S(PAD_X)
    U.text_mid(dl, px, y + S(7), label, color or P.accent2, F.disp, T.tiny)
    local lw = U.measure(label, F.disp, T.tiny)
    local ex = px + lw + S(8)
    if count then
        local cs = tostring(count)
        local cw = U.measure(cs, F.semi, T.tiny)
        dl:AddRectFilled({ ex, y }, { ex + cw + S(10), y + S(14) }, u32(color or P.accent2, 0.16), S(7))
        U.text_center(dl, ex, y + S(7), cw + S(10), cs, color or P.accent2, F.semi, T.tiny)
        ex = ex + cw + S(18)
    end
    dl:AddLine({ ex, y + S(7) }, { x + w - S(PAD_X), y + S(7) }, u32(P.line), 1)
    return y + S(22)
end

-- one item row: the icon in its well, the name, and the chance (or a word) with a bar of how likely it is
-- what a click on a drop does: nil opens it on catseyexi.com; the browser sets its own (who else drops it)
local item_click = nil

local function drop_row(dl, key, x, y, w, item, right_word, indent)
    local rh = S(30)
    local px = x + S(PAD_X) + (indent or 0)
    local rw = w - (px - x) - S(PAD_X) + S(6)
    imgui.SetCursorScreenPos({ px - S(6), y })
    local pressed, hovered, hv = U.hit(key, rw, rh, S(8))
    if hv > 0.01 then dl:AddRectFilled({ px - S(6), y }, { px - S(6) + rw, y + rh }, u32(P.card_hi, 0.85 * hv), S(8)) end
    local isz = S(24)
    local ix, iy = px, y + (rh - isz) / 2
    dl:AddRectFilled({ ix - 1, iy - 1 }, { ix + isz + 1, iy + isz + 1 }, u32(P.well), S(6))
    local tex = I.icon(item.id)
    if tex then
        dl:AddImage(tex, { ix, iy }, { ix + isz, iy + isz }, { 0, 0 }, { 1, 1 }, u32('#FFFFFF'))
    else
        glyph(dl, ix + isz / 2, iy + isz / 2, G.box, P.faint, T.small)
    end
    local t = item.chance and tier(item.chance) or nil
    local word = right_word or (item.chance and percent(item.chance)) or ''
    local ww = U.measure(word, F.dispb, T.body)
    local nx = ix + isz + S(10)
    local name_w = (x + w - S(PAD_X)) - nx - ww - S(10)
    U.text_mid(dl, nx, y + rh / 2 - S(1), U.fit(item.name, F.text, T.small, name_w), mix(P.text, '#FFFFFF', 0.3 * hv), F.text, T.small)
    U.text_mid(dl, x + w - S(PAD_X) - ww, y + rh / 2 - S(1), word, t and t.color or P.dim, F.dispb, T.body)
    if t and item.chance > 0 then
        local bx0, bx1 = nx, x + w - S(PAD_X)
        local by = y + rh - S(3)
        dl:AddRectFilled({ bx0, by }, { bx1, by + S(2) }, u32(P.line, 0.45), S(1))
        local f = math.sqrt(math.min(100, item.chance) / 100)
        dl:AddRectFilledMultiColor({ bx0, by }, { bx0 + (bx1 - bx0) * f, by + S(2) }, u32(t.color, 0.35), u32(t.color, 0.95), u32(t.color, 0.95), u32(t.color, 0.35))
    end
    if hovered then
        local lines = { item.name }
        if item.chance and item.chance > 0 then lines[#lines + 1] = percent(item.chance) .. ' base chance  ·  ' .. t.name end
        if item.note then lines[#lines + 1] = item.note end
        local desc = I.description(item.id)
        if desc then lines[#lines + 1] = '' lines[#lines + 1] = desc end
        lines[#lines + 1] = ''
        lines[#lines + 1] = item_click and 'Click: every monster that drops it' or 'Click: open it on catseyexi.com'
        tip(table.concat(lines, '\n'))
    end
    if pressed then
        if item_click then item_click(item.id) else open_page(D.SITE .. '/item/' .. item.id) end
    end
    return y + rh
end

-- what a thief can take: one line, "STEAL" and "DESPOIL" each with their items as small chips (icon and name)
local function thief_line(dl, x, y, w, drops)
    local px, right = x + S(PAD_X), x + w - S(PAD_X)
    local cx, cy = px, y
    local ch = S(24)
    local function label(word, color)
        local lw = U.measure(word, F.disp, T.tiny)
        if cx > px and cx + lw + S(60) > right then cx, cy = px, cy + ch + S(5) end
        glyph(dl, cx + S(6), cy + ch / 2, G.ninja, color, T.tiny)
        U.text_mid(dl, cx + S(16), cy + ch / 2, word, color, F.disp, T.tiny)
        cx = cx + S(16) + lw + S(8)
    end
    local function item(key, it, color, how)
        local nw = U.measure(it.name, F.text, T.tiny)
        local iw = S(18)
        local cw = S(4) + iw + S(6) + nw + S(9)
        if cx > px and cx + cw > right then cx, cy = px, cy + ch + S(5) end
        imgui.SetCursorScreenPos({ cx, cy })
        local pressed, hovered, hv = U.hit(key, cw, ch, ch / 2)
        dl:AddRectFilled({ cx, cy }, { cx + cw, cy + ch }, u32(color, 0.08 + 0.12 * hv), ch / 2)
        dl:AddRect({ cx, cy }, { cx + cw, cy + ch }, u32(color, 0.3 + 0.4 * hv), ch / 2, 15, 1)
        local tex = I.icon(it.id)
        local ix, iy = cx + S(4), cy + (ch - iw) / 2
        if tex then dl:AddImage(tex, { ix, iy }, { ix + iw, iy + iw }, { 0, 0 }, { 1, 1 }, u32('#FFFFFF'))
        else glyph(dl, ix + iw / 2, iy + iw / 2, G.box, P.faint, T.tiny) end
        U.text_mid(dl, ix + iw + S(6), cy + ch / 2, it.name, mix(P.text, '#FFFFFF', 0.3 * hv), F.text, T.tiny)
        if hovered then
            local lines = { it.name, how }
            local desc = I.description(it.id)
            if desc then lines[#lines + 1] = '' lines[#lines + 1] = desc end
            lines[#lines + 1] = ''
            lines[#lines + 1] = 'Click: open it on catseyexi.com'
            tip(table.concat(lines, '\n'))
        end
        if pressed then
            if item_click then item_click(it.id) else open_page(D.SITE .. '/item/' .. it.id) end
        end
        cx = cx + cw + S(5)
    end
    if #drops.steal > 0 then
        label('STEAL', P.cyan)
        for i, it in ipairs(drops.steal) do item('##bes_steal' .. i, it, P.cyan, 'A thief can Steal it (or Mug it)') end
    end
    if #drops.despoil > 0 then
        if #drops.steal > 0 then cx = cx + S(6) end
        label('DESPOIL', '#C98BFF')
        for i, it in ipairs(drops.despoil) do item('##bes_despoil' .. i, it, '#C98BFF', 'A thief can take it with Despoil') end
    end
    return cy + ch + S(4)
end

local function draw_drops(dl, x, y, w, mob, all)
    local drops = mob.drops
    local thief = #drops.steal + #drops.despoil
    local n = drops.count - thief
    y = section(dl, x, y, w, 'DROPS', n > 0 and n or nil)
    if n == 0 then
        U.text(dl, x + S(PAD_X), y - S(2), 'Drops nothing.', P.faint, F.text, T.small)
        y = y + S(20)
        if thief > 0 then y = thief_line(dl, x, y, w, drops) end
        return y + S(10)
    end
    -- the rows in order: its own drops by chance, then each group, then steal and despoil
    local rows = {}
    for _, r in ipairs(drops.normal) do rows[#rows + 1] = { item = r } end
    for gi, g in ipairs(drops.groups) do
        if #g.items > 0 then
            rows[#rows + 1] = { group = g, gi = gi }
            for _, it in ipairs(g.items) do rows[#rows + 1] = { item = it, in_group = gi } end
        end
    end
    local limit = (all or st.expanded or cfg.rows >= 30) and 1e9 or cfg.rows
    local shown, hidden = 0, 0
    local group_top = {}
    for i, row in ipairs(rows) do
        if row.group then
            if shown < limit then
                group_top[row.gi] = y + S(6)
                local label = 'ONE OF THESE  ·  ' .. percent(row.group.rate)
                U.text_mid(dl, x + S(PAD_X) + S(14), y + S(10), label, P.dim, F.semi, T.tiny)
                y = y + S(20)
            end
        elseif shown < limit then
            y = drop_row(dl, '##bes_drop' .. i, x, y, w, row.item, nil, row.in_group and S(14) or 0)
            shown = shown + 1
            if row.in_group then
                -- the group's bracket, drawn down to here
                local gx = x + S(PAD_X) + S(4)
                dl:AddLine({ gx, group_top[row.in_group] }, { gx, y - S(6) }, u32(P.accent2, 0.5), S(1.5))
                dl:AddLine({ gx, y - S(6) }, { gx + S(5), y - S(6) }, u32(P.accent2, 0.5), S(1.5))
            end
        else
            hidden = hidden + 1
        end
    end
    if #drops.steal + #drops.despoil > 0 then y = thief_line(dl, x, y + S(6), w, drops) end
    if not all and (hidden > 0 or st.expanded) then
        local label = st.expanded and 'Show fewer' or ('Show ' .. hidden .. ' more')
        local lw = U.measure(label, F.semi, T.small)
        local bw, bh = lw + S(34), S(24)
        local bx = x + (w - bw) / 2
        y = y + S(4)
        imgui.SetCursorScreenPos({ bx, y })
        local pressed, _, hv = U.hit('##bes_more', bw, bh, bh / 2)
        dl:AddRectFilled({ bx, y }, { bx + bw, y + bh }, u32(P.accent, 0.06 + 0.12 * hv), bh / 2)
        dl:AddRect({ bx, y }, { bx + bw, y + bh }, u32(P.accent, 0.3 + 0.4 * hv), bh / 2, 15, 1)
        U.text_mid(dl, bx + S(12), y + bh / 2, label, mix(P.accent, P.text, 0.3 + 0.4 * hv), F.semi, T.small)
        glyph(dl, bx + bw - S(14), y + bh / 2, st.expanded and G.up or G.down, P.accent, T.tiny)
        if pressed then st.expanded = not st.expanded end
        y = y + bh
    end
    return y + S(12)
end

local function draw_nm(dl, x, y, w, mob)
    local nm = mob.nm
    local px, pw = x + S(PAD_X) - S(4), w - S(PAD_X) * 2 + S(8)
    local lines = {}
    local phs = {}
    for _, ph in ipairs(nm.placeholders) do
        local every = ph.respawn and ph.respawn > 0 and duration(ph.respawn) or nil
        phs[#phs + 1] = ph.name .. (every and (' (respawns ' .. every .. ')') or '')
    end
    if #phs > 0 then
        lines[#lines + 1] = { 'Pops from', table.concat(phs, ', ') }
    end
    if nm.chance then lines[#lines + 1] = { 'Chance', percent(nm.chance) .. ' each time one dies' } end
    if nm.cooldown and nm.cooldown.min then
        local lo, hi = nm.cooldown.min, nm.cooldown.max or nm.cooldown.min
        local when
        if hi < 60 then when = 'None'
        elseif math.abs(hi - lo) < 60 then when = long_duration(lo) .. ' after it dies'
        else when = duration(lo) .. '–' .. duration(hi) .. ' after it dies' end
        lines[#lines + 1] = { 'Cooldown', when }
    end
    if #lines == 0 then lines[1] = { 'Spawn', 'by its own conditions' } end
    local wrap_w = pw - S(110)
    local rows = {}
    local h = S(34)
    for _, l in ipairs(lines) do
        local wrapped = U.wrap(l[2], F.text, T.small, wrap_w)
        rows[#rows + 1] = { l[1], wrapped }
        h = h + #wrapped * S(17) + S(4)
    end
    h = h + S(6)
    dl:AddRectFilled({ px, y }, { px + pw, y + h }, u32(P.gold, 0.06), S(10))
    dl:AddRect({ px, y }, { px + pw, y + h }, u32(P.gold, 0.35), S(10), 15, 1)
    dl:AddRectFilledMultiColor({ px + S(10), y }, { px + pw - S(10), y + 1 }, u32(P.gold, 0), u32(P.gold, 0.7), u32(P.gold, 0.7), u32(P.gold, 0))
    glyph(dl, px + S(16), y + S(16), G.crown, P.gold, T.small)
    U.text_mid(dl, px + S(30), y + S(16), 'NOTORIOUS MONSTER', P.gold, F.disp, T.tiny)
    local ly = y + S(32)
    for _, r in ipairs(rows) do
        U.text(dl, px + S(14), ly, r[1], mix(P.gold, P.dim, 0.45), F.semi, T.tiny)
        for i, line in ipairs(r[2]) do
            U.text(dl, px + S(100), ly - S(1) + (i - 1) * S(17), line, P.text, F.text, T.small)
        end
        ly = ly + #r[2] * S(17) + S(4)
    end
    return y + h + S(12)
end

local function shimmer(dl, x, y, w, h, t, r)
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.card_hi, 0.6), r or S(6))
    local f = (t * 0.7) % 1.4 - 0.2
    local sx = x + w * f
    dl:PushClipRect({ x, y }, { x + w, y + h }, true)
    dl:AddRectFilledMultiColor({ sx - S(60), y }, { sx, y + h }, u32('#FFFFFF', 0), u32('#FFFFFF', 0.06), u32('#FFFFFF', 0.06), u32('#FFFFFF', 0))
    dl:AddRectFilledMultiColor({ sx, y }, { sx + S(60), y + h }, u32('#FFFFFF', 0.06), u32('#FFFFFF', 0), u32('#FFFFFF', 0), u32('#FFFFFF', 0.06))
    dl:PopClipRect()
end

local function draw_waiting(dl, x, y, w, state, why, t, e)
    local px = x + S(PAD_X)
    if state == 'loading' then
        shimmer(dl, px, y, S(92), S(20), t, S(10))
        shimmer(dl, px + S(100), y, S(70), S(20), t, S(10))
        y = y + S(34)
        for i = 1, 3 do
            shimmer(dl, px, y, S(24), S(24), t)
            shimmer(dl, px + S(34), y + S(6), w - S(PAD_X) * 2 - S(34) - S(50) - i * S(18), S(12), t)
            shimmer(dl, x + w - S(PAD_X) - S(34), y + S(5), S(34), S(14), t)
            y = y + S(32)
        end
        return y + S(8)
    end
    local g, col, line1, line2
    if state == 'none' and e and is_camp(e) then
        g, col = G.flag, P.dim
        line1 = 'A camp monster'
        line2 = 'The server makes it as it runs (a venture, manaburn or custom camp); catseyexi.com has nothing on it yet. Its HP and your /check still show.'
    elseif state == 'none' then
        g, col = G.search, P.dim
        line1 = 'Not in the bestiary'
        line2 = 'An event, instance or battlefield monster: the database has no spawn for it.'
    else
        g, col = G.warn, P.warn
        line1 = "Can't reach catseyexi.com"
        line2 = 'Trying again in a moment' .. (why and (' (' .. why .. ')') or '') .. '.'
    end
    glyph(dl, px + S(10), y + S(10), g, col, T.body)
    U.text_mid(dl, px + S(28), y + S(10), line1, col, F.semi, T.small)
    local lines = U.wrap(line2, F.text, T.tiny, w - S(PAD_X) * 2 - S(28))
    for i, l in ipairs(lines) do U.text(dl, px + S(28), y + S(20) + (i - 1) * S(15), l, P.faint, F.text, T.tiny) end
    return y + S(26) + #lines * S(15) + S(10)
end

local function draw_footer(dl, x, y, w, mob, t)
    local h = S(30)
    dl:AddLine({ x + S(PAD_X), y }, { x + w - S(PAD_X), y }, u32(P.line, 0.7), 1)
    local a = 0.45 + 0.55 * st.hover
    local cy = y + h / 2
    -- left: the monster's page on the site
    if mob and mob.poolid then
        local label = 'catseyexi.com'
        local lw = U.measure(label, F.semi, T.tiny)
        imgui.SetCursorScreenPos({ x + S(PAD_X) - S(4), cy - S(10) })
        local pressed, hovered, hv = U.hit('##bes_site', lw + S(26), S(20), S(6))
        local col = mix(P.dim, P.accent, hv)
        glyph(dl, x + S(PAD_X) + S(5), cy, G.out, col, T.tiny, a)
        U.text_mid(dl, x + S(PAD_X) + S(16), cy, label, col, F.semi, T.tiny, a)
        if hovered then tip('Open this monster on catseyexi.com: every spawn, its abilities, the full drop table') end
        if pressed then open_page(D.SITE .. '/mob/' .. mob.poolid) end
    else
        U.text_mid(dl, x + S(PAD_X), cy, 'Bestiary', P.faint, F.semi, T.tiny, a)
    end
    -- right: settings, and the card small or whole
    local size = S(22)
    local bx = x + w - S(PAD_X) - size + S(4)
    if icon_button(dl, '##bes_gear', bx, cy - size / 2, size, G.gear, P.dim, 'Settings') then st.settings = not st.settings end
    -- the map at this monster: where it spawns, and its page
    if mob then
        bx = bx - size - S(2)
        imgui.SetCursorScreenPos({ bx, cy - size / 2 })
        local pressed, hovered, hv = U.hit('##bes_map', size, size, size / 2)
        local gx, gy = GFX.icon_spot(bx + size / 2, cy, G.pin, T.tiny)
        dl:AddCircleFilled({ gx, gy }, size / 2, u32(P.dim, 0.08 + 0.16 * hv), 24)
        glyph(dl, gx, gy, G.pin, mix(P.dim, P.text, hv), T.tiny, a)
        if hovered then tip('Show Spawn Points') end
        if pressed then st.act = 'book' end
    end
    bx = bx - size - S(2)
    imgui.SetCursorScreenPos({ bx, cy - size / 2 })
    local pressed, hovered, hv = U.hit('##bes_fold', size, size, size / 2)
    local fold = cfg.compact and G.down or G.up
    local gx, gy = GFX.icon_spot(bx + size / 2, cy, fold, T.tiny)
    dl:AddCircleFilled({ gx, gy }, size / 2, u32(P.dim, 0.08 + 0.16 * hv), 24)
    glyph(dl, gx, gy, fold, mix(P.dim, P.text, hv), T.tiny, a)
    if hovered then tip(cfg.compact and 'Expand' or 'Minimize') end
    if pressed then
        cfg.compact = not cfg.compact
        config:save()
    end
    -- docked: undock it (the close button, or dragging it past a side, docks it again)
    if cfg.docked then
        bx = bx - size - S(2)
        imgui.SetCursorScreenPos({ bx, cy - size / 2 })
        local p, hov, v = U.hit('##bes_undock', size, size, size / 2)
        local out = has_glyph(G.undock) and G.undock or G.out
        local ux, uy = GFX.icon_spot(bx + size / 2, cy, out, T.tiny)
        dl:AddCircleFilled({ ux, uy }, size / 2, u32(P.dim, 0.08 + 0.16 * v), 24)
        glyph(dl, ux, uy - S(1) * v, out, mix(P.dim, P.text, v), T.tiny, a)
        if hov then tip('Undock: let the card float. Drag it anywhere; close docks it again') end
        if p then st.act = 'undock' end
    end
    return y + h
end

-------------------------------------------------------------------------------
-- The card
-------------------------------------------------------------------------------

local W = 340

local function anchor(w, h)
    local sw, sh = vana.ui.screen()
    if cfg.x and cfg.x >= 0 and cfg.y and cfg.y >= 0 then
        return math.max(0, math.min(sw - w, cfg.x * sw)), math.max(0, math.min(sh - h, cfg.y * sh))
    end
    local ok, l, top, r = pcall(vana.gameui.rect, 'target_window')
    if ok and l and top and r then
        local x = math.max(S(8), math.min(sw - w - S(8), r - w))
        local y = top - h - S(10)
        if y < S(8) then y = top + S(70) end
        return x, y
    end
    return sw - w - S(24), sh * 0.62 - h
end

local TAB_W, TAB_H = 34, 106

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- the card's head's middle on its edge (the tab's top is the card's): dragged, or kept, or by the
-- target window
local function tab_mid()
    local _, sh = vana.ui.screen()
    if st.tab then return st.tab.y end
    if st.dock_drag and st.dock_drag.mid then return st.dock_drag.mid end
    if cfg.tab_y and cfg.tab_y >= 0 then return cfg.tab_y * sh end
    local _, y = anchor(math.floor(S(W)), S(200))
    return y + S(HEAD_H / 2)
end

local function nearer_side()
    local sw = vana.ui.screen()
    local cx = st.px and (st.px + S(W) / 2) or select(1, anchor(math.floor(S(W)), S(200))) + S(W) / 2
    return cx < sw / 2 and 'left' or 'right'
end

-- dock to a side, as a drawer (open or shut), level with at_y
local function dock(side, at_y, open)
    local _, sh = vana.ui.screen()
    cfg.docked, cfg.edge, cfg.open = true, side or nearer_side(), open ~= false
    if at_y then cfg.tab_y = clamp(at_y / sh, 0, 1) end
    config:save()
end

-- float again, from where it is (a little off the edge), or by the target window if the drawer was shut
local function undock()
    if not cfg.docked then return end
    local sw, sh = vana.ui.screen()
    local w = S(W)
    if cfg.open and st.px and st.out > 0.5 then
        local x = cfg.edge == 'left' and S(24) or (sw - w - S(24))
        cfg.x, cfg.y = clamp(x / sw, 0, 1), clamp((st.py or 0) / sh, 0, 1)
    else
        cfg.x, cfg.y = -1, -1
    end
    cfg.docked = false
    config:save()
end

local function set_open(v)
    cfg.open = v
    config:save()
end

local function draw_card(t, dt, e)
    local my = me()
    local mob, state, why = lookup(e)
    local w = math.floor(S(W))
    st.h = st.h > 0 and U.lerp(st.h, st.content_h, math.min(1, dt * 16)) or st.content_h
    if math.abs(st.h - st.content_h) < 0.5 then st.h = st.content_h end
    local h = math.max(S(100), math.floor(st.h + 0.5))

    -- where it goes: docked, against its side (out) or past it (shut); floating, its spot or by the target window
    local sw, sh = vana.ui.screen()
    local right = cfg.edge ~= 'left'
    local off = right and (sw + S(28)) or (-w - S(28))
    local tx, ty
    if cfg.docked then
        tx = cfg.open and (right and sw - w or 0) or off
        ty = clamp(tab_mid() - S(HEAD_H / 2), S(8), math.max(S(8), sh - h - S(8)))
    else
        tx, ty = anchor(w, h)
        if st.drag then tx, ty = st.drag.x, st.drag.y end
    end
    -- and it glides there (docking, undocking, the drawer in and out); a drag, or a card just appearing, is there at once
    if not st.px or st.drag or st.anim < 0.05 then
        st.px, st.py = tx, ty
    else
        local k = math.min(1, dt * 13)
        st.px, st.py = U.lerp(st.px, tx, k), (st.dock_drag or st.tab) and ty or U.lerp(st.py, ty, k)
        if math.abs(st.px - tx) < 0.5 then st.px = tx end
        if math.abs(st.py - ty) < 0.5 then st.py = ty end
    end
    -- how far a docked card is out of its side (the tab rides on its front)
    st.out = cfg.docked and clamp(right and (sw - st.px) / w or (st.px + w) / w, 0, 1) or 1
    if cfg.docked and st.out <= 0 then return end -- shut: only the tab shows
    local x, y = st.px, st.py
    local slide = (1 - U.ease(st.anim)) * S(12)
    imgui.SetNextWindowPos({ x, y + slide }, U.ALWAYS)
    imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
    local alpha = U.ease(st.anim) * math.max(0.35, math.min(1, (cfg.opacity or 100) / 100))
        * (cfg.docked and (0.4 + 0.6 * st.out) or 1)
    U.set_window_alpha(alpha)
    U.push_theme()
    -- NoMove (the header drags it), NoFocusOnAppearing, NoBringToFrontOnFocus: the game keeps the keyboard
    if imgui.Begin('##bestiary_card', nil, U.WINDOW_FLAGS + 4 + U.NO_SAVE + U.NO_FOCUS + 8192) then
        local ok, err = pcall(function ()
            local dl = imgui.GetWindowDrawList()
            local wx, wy = imgui.GetWindowPos()
            st.rect = { x = wx, y = wy, w = w, h = h }
            st.hover = U.lerp(st.hover, imgui.IsWindowHovered(0) and 1 or 0, math.min(1, dt * 10))
            local m = S(40)
            dl:PushClipRect({ wx - m, wy - m }, { wx + w + m, wy + h + m }, false)
            -- docked: the panel runs on past its side, so only the corners facing the screen are round
            local ext = cfg.docked and S(22) or 0
            local px0 = (cfg.docked and not right) and wx - ext or wx
            local bg = bg_opacity() / 100
            if bg > 0 then
                U.shadow(dl, px0, wy, w + ext, h, S(14), U.ease(st.anim) * bg)
                U.panel(dl, px0, wy, w + ext, h, P.bg, 0.96 * bg, S(14), P.line)
            end
            dl:PopClipRect()
            dl:PushClipRect({ wx, wy }, { wx + w, wy + h }, true)

            -- the swap to another monster: the content fades through
            local ca = U.ease(math.min(1, (t - st.swap_at) / 0.22))
            U.set_window_alpha(alpha * (0.25 + 0.75 * ca))

            local cy, head = draw_header(dl, wx, wy, w, e, mob, t, my)
            -- the header drags the card. Floating: anywhere (past a side docks it), and a double-click puts it back by
            -- the target window. Docked: up and down its side, and pulled well away from the side it floats again
            imgui.SetCursorScreenPos({ head.x, head.y })
            imgui.InvisibleButton('##bes_drag', { math.max(1, head.w), head.h })
            local active = imgui.IsItemActive()
            if imgui.IsItemHovered() and imgui.IsMouseDoubleClicked(0) then
                if not cfg.docked then
                    cfg.x, cfg.y = -1, -1
                    config:save()
                end
                st.drag = nil
            elseif active and imgui.IsMouseDragging(0, 3) and cfg.docked then
                local dx, dy = imgui.GetMouseDragDelta(0)
                if not st.dock_drag then st.dock_drag = { mid0 = tab_mid(), x0 = wx, y0 = wy - slide } end
                st.dock_drag.mid = clamp(st.dock_drag.mid0 + dy, S(48), sh - S(48))
                if (right and -dx or dx) > S(90) then
                    -- pulled away from its side: it floats, and the drag goes on
                    cfg.docked = false
                    config:save()
                    st.drag = { x0 = st.dock_drag.x0, y0 = st.dock_drag.y0, x = wx, y = wy }
                    st.dock_drag = nil
                end
            elseif active and imgui.IsMouseDragging(0, 3) then
                if not st.drag then st.drag = { x0 = wx, y0 = wy - slide } end
                local dx, dy = imgui.GetMouseDragDelta(0)
                st.drag.x = clamp(st.drag.x0 + dx, 0, sw - w)
                st.drag.y = clamp(st.drag.y0 + dy, 0, sh - h)
                -- the pointer at a side of the screen: that side lights up, and letting go there docks the card to it
                -- (the pointer, not the card: wherever the head was grabbed, the screen's side stops the pointer)
                local mx = imgui.GetMousePos()
                local side = mx < sw / 2 and 'left' or 'right'
                local d = side == 'left' and mx or (sw - mx)
                local zone = S(32)
                st.drag.side = d <= zone and side or nil
                if d < zone + S(120) then st.edge_side = side end
                st.edge_target = d <= zone and 1 or clamp(1 - (d - zone) / S(120), 0, 1) * 0.3
                st.edge_y = st.drag.y + S(HEAD_H / 2)
            elseif st.dock_drag and not active then
                cfg.tab_y = st.dock_drag.mid / sh
                config:save()
                st.dock_drag = nil
            elseif st.drag and not active then
                cfg.x, cfg.y = st.drag.x / sw, st.drag.y / sh
                config:save()
                if st.drag.side then dock(st.drag.side, st.drag.y + S(HEAD_H / 2), true) end
                st.drag = nil
                st.edge_target = 0
            end

            cy = draw_hp(dl, wx, cy, w, e, mob, my)
            if mob then
                cy = draw_behaviour(dl, wx, cy, w, mob, e, my, true)
                if not cfg.compact then
                    if cfg.drops then cy = draw_drops(dl, wx, cy, w, mob) end
                    if cfg.nm and mob.nm then cy = draw_nm(dl, wx, cy, w, mob) end
                end
            else
                cy = draw_waiting(dl, wx, cy, w, state, why, t, e)
            end
            U.set_window_alpha(alpha)
            cy = draw_footer(dl, wx, cy, w, mob, t)
            dl:PopClipRect()
            st.content_h = cy - wy + S(2)
            if st.act then
                local act = st.act
                st.act = nil
                if act == 'close' then
                    if cfg.docked then set_open(false)
                    else dock((wx + w / 2 < sw / 2) and 'left' or 'right', wy + S(HEAD_H / 2), false) end
                    -- (no tab to click: say how it comes back)
                    if not cfg.tab then U.toast('info', 'Bestiary Card closed', '/bes open brings it back', 4, 'circle-check') end
                elseif act == 'undock' then undock()
                elseif act == 'book' then st.book_req = { mob = mob, e = e } end
            end
        end)
        if not ok then fail('card', err) end
    end
    imgui.End()
    U.pop_theme()
    U.set_window_alpha(1)
end

-------------------------------------------------------------------------------
-- Docked: the drawer's tab
-------------------------------------------------------------------------------

-- a level range as a % sign is set: the lowest up on the left, a slash, the highest down on the right
local function draw_level_range(dl, cx, cy, lo, hi, color)
    lo, hi = tostring(lo), tostring(hi)
    local size = (#lo > 2 or #hi > 2) and T.small or T.body
    local lw = U.measure(lo, F.dispb, size)
    cx = cx + S(1.5) -- (on its true middle it looks left of what's over and under it)
    U.text_mid(dl, cx - S(1.5) - lw, cy - S(6), lo, color, F.dispb, size)
    U.text_mid(dl, cx + S(1.5), cy + S(6), hi, color, F.dispb, size)
    dl:AddLine({ cx - S(6), cy + S(10.5) }, { cx + S(6), cy - S(10.5) }, u32(color, 0.6), S(1.2))
end

-- While the drawer is shut, the tab sits on the screen's side with the monster's sigil, /check and level: a click pulls
-- the card out (its × puts it away again), a drag moves the drawer up or down. Out, the tab gives way to the card. Its
-- background is the card's (the panel, the head's glow, both opacities).
local function draw_tab(t, dt, e)
    if not cfg.tab then st.tab, st.tab_hover = nil, 0 return end
    local show = U.ease(st.tab_show) * U.ease(st.anim)
    if show < 0.01 then return end
    local sw, sh = vana.ui.screen()
    local my = me()
    local mob = lookup(e)
    local checked = D.checked[e.id]
    local _, d_hi = difficulty(mob, checked, my.level)
    local dcol = d_hi and D.DIFFICULTY[d_hi].color or P.dim
    local is_nm = mob and mob.nm ~= nil or (checked and checked.itg)
    local right = cfg.edge ~= 'left'
    -- the card coming out: the tab slips back into the side as it does
    show = show * clamp(1 - (st.out or 0) * 2.5, 0, 1)
    if show < 0.01 then st.tab_hover = 0 return end

    local tw, th = math.floor(S(TAB_W)), math.floor(S(TAB_H))
    local poke = S(5) * st.tab_hover
    local hidden = (1 - show) * (tw + S(14))
    local vx = right and (sw - tw - poke + hidden) or (poke - hidden)
    local y = clamp(tab_mid() - S(HEAD_H / 2), S(8), sh - th - S(8)) -- (its top is the card's, so one gives way to the other in place)

    imgui.SetNextWindowPos({ vx - S(12), y - S(10) }, U.ALWAYS)
    imgui.SetNextWindowSize({ tw + S(24), th + S(20) }, U.ALWAYS)
    U.set_window_alpha(show * math.max(0.35, math.min(1, (cfg.opacity or 100) / 100)))
    U.push_theme()
    if imgui.Begin('##bestiary_tab', nil, U.WINDOW_FLAGS + 4 + U.NO_SAVE + U.NO_FOCUS + 8192) then
        local ok, err = pcall(function ()
            local dl = imgui.GetWindowDrawList()
            -- (as the docked card: the panel runs on past its side, so only the corners facing the screen are round)
            local ext, m = S(22), S(14)
            local px0, pw = right and vx or vx - ext, tw + ext
            local bg = bg_opacity() / 100
            if bg > 0 then
                dl:PushClipRect({ vx - m, y - m }, { vx + tw + m, y + th + m }, false)
                U.shadow(dl, px0, y, pw, th, S(14), bg)
                U.panel(dl, px0, y, pw, th, P.bg, 0.96 * bg, S(14), P.line)
                GFX.glow(dl, px0, y, pw, S(HEAD_H), t, S(14), bg)
                dl:PopClipRect()
            end

            -- down the tab, the same gap between each: the sigil, the /check, the level, the arrow
            local cx = vx + tw / 2
            do
                -- shut: the sigil, and the level (exact once /checked; else the range, or its top)
                local sigil = (mob and mob.family_key and FAMILY_GLYPH[mob.family_key]) or G.paw
                if sigil ~= G.paw and not has_glyph(sigil) then sigil = G.paw end
                glyph(dl, cx, y + S(19.5), is_nm and G.crown or (e.hpp == 0 and G.skull or sigil), is_nm and P.gold or dcol, T.h2)
                -- the /check it would give, as the card's head says it (a range's harder end, the colour's); LV with none
                local code = checked and checked.itg and 'ITG' or (d_hi and D.DIFFICULTY[d_hi].code)
                U.text_center(dl, vx, y + S(41), tw, code or 'LV', code and dcol or P.dim, F.semi, T.tiny)
                local lv = checked and checked.level and tostring(checked.level) or (checked and checked.itg and '??')
                if not lv and mob and mob.min_level and mob.max_level and mob.min_level ~= mob.max_level then
                    draw_level_range(dl, cx, y + S(65), mob.min_level, mob.max_level, dcol)
                else
                    lv = lv or (mob and mob.max_level and tostring(mob.max_level))
                    U.text_center(dl, vx, y + S(65), tw, lv or '…', lv and dcol or P.faint, F.dispb, T.h2)
                end
            end
            -- the arrow: out of the side
            local hv = st.tab_hover
            glyph(dl, cx + (right and -1 or 1) * S(2) * hv, y + S(90), right and G.left or G.right, mix(P.dim, P.text, hv), T.tiny)

            -- a click: the card out; a drag: up and down the side
            imgui.SetCursorScreenPos({ vx, y })
            local pressed = imgui.InvisibleButton('##bes_tab', { tw, th })
            local hovered = imgui.IsItemHovered()
            st.tab_hover = U.lerp(st.tab_hover, (hovered or st.tab) and 1 or 0, math.min(1, dt * 14))
            if imgui.IsItemActive() and imgui.IsMouseDragging(0, 3) then
                local _, dy = imgui.GetMouseDragDelta(0)
                if not st.tab then st.tab = { y0 = tab_mid() } st.tab.y = st.tab.y0 end
                st.tab.y = clamp(st.tab.y0 + dy, S(48), sh - S(48))
            elseif st.tab and not imgui.IsItemActive() then
                cfg.tab_y = st.tab.y / sh
                config:save()
                st.tab = nil
            elseif pressed and cfg.docked then
                set_open(true)
            end
            if hovered and not st.tab then
                local name = (e.name or ''):gsub('_', ' ')
                local lt = level_text(mob, checked)
                tip(name .. (lt and ('  ·  ' .. lt) or '') .. '\nClick to pull the card out; drag to move the tab along the edge')
            end
        end)
        if not ok then fail('tab', err) end
    end
    imgui.End()
    U.pop_theme()
    U.set_window_alpha(1)
end

-- while a dragged card's pointer nears a side of the screen: that side glows, fully where letting go docks it
local function draw_edge_hint(dt)
    st.edge_hint = U.lerp(st.edge_hint, st.edge_target or 0, math.min(1, dt * 12))
    if st.edge_hint < 0.02 or not st.edge_side then return end
    local dl = imgui.GetForegroundDrawList()
    local sw, sh = vana.ui.screen()
    local a = st.edge_hint
    local right = st.edge_side == 'right'
    local gw = S(70)
    local y0, y1 = math.max(0, (st.edge_y or sh / 2) - S(220)), math.min(sh, (st.edge_y or sh / 2) + S(220))
    local x0 = right and sw - gw or 0
    local c_in, c_out = u32(P.accent, 0), u32(P.accent, 0.30 * a)
    local l, r = right and c_in or c_out, right and c_out or c_in
    dl:AddRectFilledMultiColor({ x0, y0 }, { x0 + gw, y1 }, l, r, r, l)
end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------

local SET = {}
-- the card's size: the slider's while it's dragged (the card follows it), else the one kept
local function card_scale() return SET.scale or scale_now() end
local function draw_settings(t, dt)
    local w, h = math.floor(S(400)), math.floor(S(330))
    U.set_window_alpha(U.ease(st.settings_anim))
    U.push_theme()
    U.dialog('##bestiary_settings', w, h, 0, function (dl, x, y)
        U.shadow(dl, x, y, w, h, S(14), 1)
        U.panel(dl, x, y, w, h, P.bg, 1, S(14), P.line)
        GFX.backdrop(dl, x, y, w, h, S(60), t, S(14))
        local mid = y + S(23)
        glyph(dl, x + S(24), mid, G.paw, P.accent, T.h2)
        local tw = U.gradient_text(dl, x + S(41), mid - S(10.5), 'Bestiary', P.text, mix(P.accent, P.text, 0.35), F.dispb, T.h1)
        U.text_mid(dl, x + S(41) + tw + S(12), mid + S(1), 'Settings', P.dim, F.text, T.small)
        local size = math.floor(S(26) + 0.5)
        if icon_button(dl, '##bes_set_close', math.floor(x + w - S(12) + 0.5) - size, mid - size / 2, size, G.xmark, P.dim, GFX.close_hint()) then st.settings = false end

        local ROW, LBL = 26, 100
        local cx, cy = x + S(14), y + S(46)
        local cw = w - S(28)
        local changed = false
        local function switch(key, sx, text, field)
            local v = GFX.switch(dl, key, sx, cy + S(ROW) / 2, text, cfg[field])
            if v ~= cfg[field] then cfg[field] = v changed = true end
        end
        local function slider(key, text, value, min, max, fmt, step, tip_text)
            U.text_mid(dl, cx, cy + S(ROW) / 2, text, P.dim, F.text, T.small)
            if tip_text then
                imgui.SetCursorScreenPos({ cx, cy })
                imgui.InvisibleButton(key .. '_tip', { S(LBL - 6), S(ROW) })
                if imgui.IsItemHovered() then GFX.tip(tip_text) end
            end
            return GFX.slider(dl, key, cx + S(LBL), cy + S(ROW) / 2, cw - S(LBL), value, min, max, fmt, step)
        end
        cy = GFX.section(dl, cx, cy, cw, 'THE CARD', G.paw)
        switch('##bes_auto', cx, 'Enable Bestiary Card', 'auto')
        switch('##bes_tab_on', cx + cw / 2, 'Side tab when closed', 'tab')
        cy = cy + S(ROW)
        switch('##bes_engaged', cx, 'Hide during combat', 'hide_engaged')
        cy = cy + S(ROW)
        switch('##bes_drops', cx, 'Drops', 'drops')
        switch('##bes_nm', cx + cw / 2, 'Notorious monster pops', 'nm')
        cy = cy + S(ROW + 4)
        local rows, moved, released = slider('##bes_rows', 'Drops shown', SET.rows or cfg.rows, 3, 30,
            ((SET.rows or cfg.rows) >= 30) and 'all' or '%.0f', 1, 'How many drops the card lists before "Show more"')
        if moved then SET.rows = math.floor(rows + 0.5) end
        if released and SET.rows then cfg.rows = SET.rows SET.rows = nil changed = true end
        cy = cy + S(ROW)
        -- (the card's size alone: this window keeps the map's; the card follows the slider as it moves)
        local sv
        sv, moved, released = slider('##bes_scale', 'Card size', SET.scale or card_scale(), 60, 250, (cfg.scale == 0 and not SET.scale) and 'auto' or '%.0f%%', 5)
        if moved then SET.scale = math.floor(sv / 5 + 0.5) * 5 end
        if released and SET.scale then cfg.scale = SET.scale SET.scale = nil changed = true end
        cy = cy + S(ROW)
        local ov
        ov, moved, released = slider('##bes_opacity', 'Opacity', SET.opacity or cfg.opacity, 35, 100, '%.0f%%', 5, 'The whole card: its background, words and pictures')
        if moved then SET.opacity = math.floor(ov / 5 + 0.5) * 5 cfg.opacity = SET.opacity end
        if released and SET.opacity then SET.opacity = nil changed = true end
        cy = cy + S(ROW)
        local bv
        bv, moved, released = slider('##bes_bg_opacity', 'Background', SET.bg_opacity or bg_opacity(), 0, 100, '%.0f%%', 5, 'The card\'s background alone: what it says stays as clear')
        if moved then SET.bg_opacity = math.floor(bv / 5 + 0.5) * 5 cfg.bg_opacity = SET.bg_opacity end
        if released and SET.bg_opacity then SET.bg_opacity = nil changed = true end
        cy = cy + S(ROW + 8)

        local bw = (cw - S(12)) / 3
        if GFX.box_button(dl, '##bes_reset', cx, cy, bw, S(24), 'Reset spot', P.accent, 'ghost', G.pin) then
            cfg.x, cfg.y = -1, -1
            cfg.docked, cfg.tab_y = false, -1
            changed = true
            U.toast('info', 'Back in its spot', 'The card floats by the target window again', 3, 'circle-check')
        end
        if GFX.box_button(dl, '##bes_clear', cx + bw + S(6), cy, bw, S(24), 'Refetch', P.accent, 'ghost', G.rotate) then
            D.clear()
            U.toast('info', 'Cache cleared', 'Monsters are fetched again as you target them', 3, 'circle-check')
        end
        if GFX.box_button(dl, '##bes_done', cx + (bw + S(6)) * 2, cy, bw, S(24), 'Done', P.accent, 'solid') then st.settings = false end
        cy = cy + S(33)
        U.text(dl, cx, cy, D.requests .. ' fetched this session  ·  rates before Treasure Hunter', P.faint, F.text, T.tiny)
        if imgui.IsKeyPressed(U.KEY_ESCAPE) and GFX.esc_closes() then st.settings = false end
        if changed then config:save() end
    end)
    U.pop_theme()
    U.set_window_alpha(1)
end

-------------------------------------------------------------------------------
-- The map at a monster (VanaMaps' Monsters tab, bestiary/tab.lua): its zone, its spawn points, its page
-------------------------------------------------------------------------------

local function book_at(mob, e)
    if not C.BT then return end
    local z = (mob and mob.zone) or me().zone
    C.BT.show({ zone = z, poolid = mob and mob.poolid, name = (mob and mob.name) or (e and e.name) })
end
-- (what the card shares with the tab and its pages)
C.BK = {
    D = D, I = I, G = G, PAD_X = PAD_X, FAMILY_GLYPH = FAMILY_GLYPH, glyph = glyph, has_glyph = has_glyph, tip = tip,
    fail = fail, me = me, open_page = open_page, percent = percent, tier = tier, long_duration = long_duration,
    chips = chips, section = section, draw_behaviour = draw_behaviour, draw_drops = draw_drops, draw_nm = draw_nm,
    set_item_click = function (fn) item_click = fn end, level_text = level_text, difficulty = difficulty,
}

-------------------------------------------------------------------------------
-- Every frame
-------------------------------------------------------------------------------

vana.events.on('present', function ()
    if not on_cexi() then st.anim = 0 return end
    local t = imgui.GetTime()
    local dt = math.max(0.001, math.min(0.1, imgui.GetIO().DeltaTime or 0.016))
    local now = clock()

    -- the zone: a new one forgets the /check answers (levels roll again) and writes the cache
    if now - st.save_at > 10 then
        st.save_at = now
        local z = me().zone
        if z ~= st.zone then
            st.zone = z
            D.forget_zone()
            st.hp = {}
        end
        pcall(D.save)
    end

    local e = target_monster()
    local my_status = me().status
    local busy_scene = my_status == 4 -- in an event
    local fighting = cfg.hide_engaged and (my_status == 1 or my_status == 3) -- engaged (3: engaged and dead)
    -- (the map window open: its Monsters tab says it all, so the card steps aside until the map closes)
    local map_open = C.st.open
    local want = e ~= nil and (cfg.auto or st.forced == (e and e.id)) and not busy_scene and not fighting and not map_open
    if e and e.id ~= st.id then
        if st.id ~= nil and st.anim > 0.5 then st.swap_at = t end
        st.id, st.index = e.id, e.index
        st.expanded = false
        want_hp(e)
        if cfg.auto or st.forced == e.id then pcall(lookup, e) end -- (asked now, not when the fonts are in)
    end
    if want then st.last = e end
    st.anim = U.lerp(st.anim, want and 1 or 0, math.min(1, dt * (want and 10 or 14)))
    if not want and st.anim < 0.02 then
        st.anim = 0
        st.last = nil
        st.id = nil
    end
    st.settings_anim = U.lerp(st.settings_anim, st.settings and 1 or 0, math.min(1, dt * 12))
    st.tab_show = U.lerp(st.tab_show, cfg.docked and 1 or 0, math.min(1, dt * 12))
    if math.abs(st.tab_show - (cfg.docked and 1 or 0)) < 0.002 then st.tab_show = cfg.docked and 1 or 0 end
    if st.book_req then
        book_at(st.book_req.mob, st.book_req.e)
        st.book_req = nil
    end
    local any = st.anim > 0 or st.settings or st.settings_anim > 0.02 or st.edge_hint > 0.02
    if not any then return end
    if not U.frame(dt, card_scale() / 100, t) then return end
    GFX.frame(dt)

    if st.anim > 0 and st.last then
        -- the entity again (it moves, its HP changes): the one we drew last, while it fades out
        local cur = e or vana.game.entity(st.last.index)
        if cur and cur.id == st.last.id then st.last = cur end
        draw_card(t, dt, st.last)
        if st.tab_show > 0.01 then draw_tab(t, dt, st.last) end
    end
    draw_edge_hint(dt)
    if st.settings or st.settings_anim > 0.02 then
        -- (at the map's size: the card's own is what this window sets)
        U.frame(dt, (C.scale_now and C.scale_now() or auto_scale()) / 100, t)
        draw_settings(t, dt)
    end
end)

-- /check's answer: the exact level (and defense, evasion), for whoever sent the /check
vana.events.on('packet_in', function (e)
    if e.id == 0x029 then pcall(D.on_battle_message, e.data) end
end)

-------------------------------------------------------------------------------
-- Commands
-------------------------------------------------------------------------------

local HELP = {
    '/bestiary: the card on or off (/bes is the same)',
    '/bestiary settings: size, opacity, theme, what the card shows',
    '/bestiary scale <pct|auto>: the card\'s size, 60 to 250',
    '/bestiary dock: dock the card to the edge of the screen, as a drawer',
    '/bestiary undock: let it float again (/bestiary reset: by the target window)',
    '/bestiary close / open: slide the card into the edge of the screen, or back out',
    '/bestiary clear: forget what was fetched',
    '/bestiary book: the map\'s Monsters tab (at your target\'s monster); /bestiary zone <name>, /bestiary item <name>',
}

vana.events.on('command', function (e)
    local args = {}
    for word in e.command:gmatch('%S+') do args[#args + 1] = word end
    local cmd = (args[1] or ''):lower()
    if cmd ~= '/bestiary' and cmd ~= '/bes' then return end
    if not on_cexi() then say('the monster card and the Monsters tab are for CatsEyeXI') return true end
    local what = (args[2] or 'toggle'):lower()
    local rest = e.command:match('^%S+%s+%S+%s+(.-)%s*$') or ''
    if what == 'toggle' then
        cfg.auto = not cfg.auto
        config:save()
        say('the card is ' .. (cfg.auto and 'on: target a monster' or 'off (/bestiary show shows it for your target)'))
    elseif what == 'on' then cfg.auto = true config:save() say('the card is on')
    elseif what == 'off' then cfg.auto = false config:save() say('the card is off')
    elseif what == 'show' then
        local t = target_monster()
        if t then st.forced = t.id else say('target a monster first') end
    elseif what == 'settings' or what == 'config' then st.settings = true
    elseif what == 'close' or what == 'tuck' or what == 'hide' or what == 'open' or what == 'untuck' then
        local out = what == 'open' or what == 'untuck'
        if not cfg.docked then dock(nil, st.px and st.py and st.py + S(HEAD_H / 2), out)
        elseif what == 'tuck' then set_open(not cfg.open)
        else set_open(out) end
    elseif what == 'dock' then
        local side = (rest == 'left' or rest == 'right') and rest or nil
        dock(side, st.px and st.py and st.py + S(HEAD_H / 2), true)
        say('the card is docked to the ' .. cfg.edge .. ' edge' .. (cfg.tab and ': its tab slides it in and out' or ''))
    elseif what == 'undock' then
        undock()
        say('the card floats: drag it by its head')
    elseif what == 'reset' then
        cfg.docked, cfg.x, cfg.y, cfg.tab_y = false, -1, -1, -1
        config:save()
        say('the card is back by the target window')
    elseif what == 'clear' or what == 'refetch' then
        D.clear()
        say('cache cleared')
    elseif what == 'scale' or what == 'size' then
        local n = tonumber((rest:gsub('%%', '')))
        if rest:lower() == 'auto' then cfg.scale = 0
        elseif n then cfg.scale = math.max(60, math.min(250, math.floor(n / 5 + 0.5) * 5))
        else say('the size is ' .. scale_now() .. '%' .. (cfg.scale == 0 and ' (fits the screen)' or '')) return true end
        config:save()
    elseif what == 'book' or what == 'browse' or what == 'b' then
        local t = target_monster()
        if t and rest == '' then book_at(lookup(t), t)
        elseif C.BT then C.BT.show({}) end
    elseif what == 'zone' then
        local z = nil
        if rest ~= '' then
            local okf, id = pcall(vana.gamedata.find, 'zones', rest)
            z = okf and id or nil
            if not z then
                local low = rest:lower()
                for id2, row in pairs(vana.gamedata.all('zones') or {}) do
                    if type(row) == 'table' and type(row.name) == 'string' and row.name:lower():find(low, 1, true) then z = tonumber(id2) break end
                end
            end
            if not z then say('no zone called ' .. rest) return true end
        end
        if C.BT then C.BT.show({ zone = z or me().zone }) end
    elseif what == 'item' or what == 'drops' then
        local okf, id = pcall(vana.gamedata.find, 'items', rest)
        id = (okf and id) or tonumber(rest)
        if not id then
            local hits = D.find_items(rest, 1)
            id = hits[1] and hits[1].id
        end
        if not id then say('no item called ' .. rest) return true end
        if C.BT then C.BT.show({ item = id }) end
    elseif what == 'site' then
        -- a developer's: the data from a copy of the site; "default" is catseyexi.com again
        D.SITE = (rest == '' or rest:lower() == 'default') and 'https://catseyexi.com' or rest:gsub('/+$', '')
        say('monsters come from ' .. D.SITE)
    else
        for _, line in ipairs(HELP) do vana.chat.write(line, 106) end
    end
    return true
end)

vana.events.on('unload', function ()
    pcall(D.save)
    pcall(I.release)
end)

return BESTIARY
end
