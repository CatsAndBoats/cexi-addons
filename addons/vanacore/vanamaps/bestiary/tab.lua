-- The Monsters tab (VanaMaps on CatsEyeXI; once the Bestiary addon's browser): every monster of the zone the map shows,
-- and, the other way round, every monster that drops an item. Picking a monster marks its spawn points on the map (the
-- marks layer, C.mark) and opens its page in a panel at the map's right: its levels, how it behaves, the whole drop
-- table, an NM's pops. A monster's drop opens that item's page; an item's dropper opens its zone's map at it.
--
-- The data is the site's (bestiary/data.lua): /api/zone/<id>/mobs, /api/mob/spawn/<id> (the card's own answer, so a page
-- and a card share their cache), /api/item/<id>/drops. Item names are searched here. Drawn with the card's pieces (C.BK).
return function (C)
    local U, K = C.U, C.BK
    local D, I, G = K.D, K.I, K.G
    local S, u32, mix = U.S, U.u32, U.mix
    local P, F, T = U.P, U.fonts(), U.sizes()
    local imgui = vana.imgui
    local cfg, st = C.cfg, C.st
    local glyph, tip, PAD_X = K.glyph, K.tip, K.PAD_X

    local BT = {}
    local L = {
        mode = 'zone',          -- 'zone' (the map's zone's monsters) or 'items'
        zone = nil,             -- the zone the list is of (the map's)
        sel = nil,              -- the monster picked: its key
        item = nil,             -- the item picked
        page = false,           -- the page panel open
        want = nil,             -- a monster to pick once its zone is in: { zone, poolid, name }
        q = { '' }, iq = { '' },
        only = { aggro = false, nm = false, drops = false },
        sort = 'name',
        seek = nil,
        marked = nil,           -- the monster whose spawns are on the map
    }
    BT.L = L

    ---------------------------------------------------------------------------
    -- Pieces
    ---------------------------------------------------------------------------

    local function field(id, hint, buf, x, y, w)
        imgui.SetCursorScreenPos({ x, y })
        return C.G.field(id, hint, buf, w, T.small, 48)
    end

    -- a scrolling list of rows, only those in view drawn
    local function list(id, x, y, w, h, rows, seek)
        imgui.SetCursorScreenPos({ x, y })
        if imgui.BeginChild(id, { w, h }, 0, 0) then
            local ok, err = pcall(function ()
                local dl = imgui.GetWindowDrawList()
                local ox, oy = imgui.GetCursorScreenPos()
                local scroll = imgui.GetScrollY()
                local at, inner, margin = 0, w - S(10), S(90)
                for _, row in ipairs(rows) do
                    if at + row.h >= scroll - margin and at <= scroll + h + margin then row.draw(dl, ox, oy + at, inner, row.h) end
                    at = at + row.h
                end
                imgui.SetCursorScreenPos({ ox, oy + at })
                imgui.Dummy({ 1, S(6) })
                if seek then imgui.SetScrollY(math.max(0, seek - h / 3)) end
            end)
            if not ok then K.fail('monsters list', err) end
        end
        imgui.EndChild()
    end

    local function panel(id, x, y, w, h, fn)
        imgui.SetCursorScreenPos({ x, y })
        if imgui.BeginChild(id, { w, h }, 0, 0) then
            local ok, err = pcall(function ()
                local dl = imgui.GetWindowDrawList()
                local ox, oy = imgui.GetCursorScreenPos()
                local bottom = fn(dl, ox, oy, w - S(10))
                imgui.SetCursorScreenPos({ ox, bottom })
                imgui.Dummy({ 1, S(8) })
            end)
            if not ok then K.fail('monster page', err) end
        end
        imgui.EndChild()
    end

    local function pill_toggle(dl, key, x, cy, label, on, color, g)
        local lw = U.measure(label, F.semi, T.tiny)
        local w, h = lw + S(g and 30 or 18), S(22)
        imgui.SetCursorScreenPos({ x, cy - h / 2 })
        local pressed, _, hv = U.hit(key, w, h, h / 2)
        dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(color, on and 0.24 or (0.04 + 0.08 * hv)), h / 2)
        dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(color, on and 0.9 or (0.25 + 0.35 * hv)), h / 2, 15, 1)
        local tx = x + S(9)
        if g then
            glyph(dl, tx + S(6), cy, g, on and color or mix(color, P.dim, 0.4), T.tiny)
            tx = tx + S(14)
        end
        U.text_mid(dl, tx, cy, label, on and P.text or P.dim, F.semi, T.tiny)
        return pressed, w
    end

    local function shimmer(dl, x, y, w, h, t)
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.card_hi, 0.6), S(6))
        local f = (t * 0.7) % 1.4 - 0.2
        local sx = x + w * f
        dl:PushClipRect({ x, y }, { x + w, y + h }, true)
        dl:AddRectFilledMultiColor({ sx - S(60), y }, { sx, y + h }, u32('#FFFFFF', 0), u32('#FFFFFF', 0.06), u32('#FFFFFF', 0.06), u32('#FFFFFF', 0))
        dl:AddRectFilledMultiColor({ sx, y }, { sx + S(60), y + h }, u32('#FFFFFF', 0.06), u32('#FFFFFF', 0), u32('#FFFFFF', 0), u32('#FFFFFF', 0.06))
        dl:PopClipRect()
    end

    local function empty(dl, x, y, w, h, g, line1, line2, color)
        local cy = y + h * 0.35
        glyph(dl, x + w / 2, cy - S(22), g, color or P.faint, T.title)
        U.text_center(dl, x, cy + S(8), w, line1, color or P.dim, F.semi, T.small)
        if line2 then
            local lines = U.wrap(line2, F.text, T.tiny, w - S(40))
            for i, l in ipairs(lines) do U.text_center(dl, x, cy + S(22) + i * S(15), w, l, P.faint, F.text, T.tiny) end
        end
    end

    local function key_of(m) return tostring(m.poolid) .. '-' .. tostring(m.groupid) .. '-' .. tostring(m.name) end

    local function level_color(hi)
        local my = K.me().level
        local d = my and hi and D.difficulty(my, hi)
        return d and D.DIFFICULTY[d].color or P.dim, d
    end

    local function level_words(lo, hi)
        if not lo and not hi then return nil end
        lo, hi = lo or hi, hi or lo
        return lo == hi and ('Lv ' .. lo) or ('Lv ' .. lo .. '–' .. hi)
    end

    local function sigil_of(family)
        local _, key = D.family_name(family)
        local g = key and K.FAMILY_GLYPH[key] or G.paw
        if g ~= G.paw and not K.has_glyph(g) then g = G.paw end
        return g
    end

    local function find_sel(data)
        for _, m in ipairs(data and data.mobs or {}) do
            if key_of(m) == L.sel then return m end
        end
    end

    ---------------------------------------------------------------------------
    -- The map: a picked monster's spawn points marked, the map fitted to them
    ---------------------------------------------------------------------------

    local function mark(m)
        if not m or not m.spawns or #m.spawns == 0 then C.marks = nil L.marked = nil return end
        local col = level_color(m.maxLevel)
        local n = #m.spawns
        local lv = level_words(m.minLevel, m.maxLevel)
        C.mark(nil, {
            zone = L.zone, title = D.pretty(m.name) or '?', color = col, points = m.spawns,
            sub = (lv and (lv .. '  ·  ') or '') .. n .. (n == 1 and ' spawn point' or ' spawn points'),
            from = { zone = L.zone, poolid = m.poolid, name = m.name },
        })
        L.marked = key_of(m)
    end

    local function pick(m)
        L.sel = key_of(m)
        L.page = true
        mark(m)
    end

    -- a mark of ours clicked on the map: its page
    function BT.mark_clicked(from)
        L.page = true
        if from and from.zone == L.zone then
            local data = D.zone(L.zone)
            for _, m in ipairs(data and data.mobs or {}) do
                if m.poolid == from.poolid and m.name == from.name then L.sel = key_of(m) end
            end
        end
    end

    ---------------------------------------------------------------------------
    -- Opening it from elsewhere (the card's map button, /bes book, zone, item)
    ---------------------------------------------------------------------------

    function BT.show(opts)
        opts = opts or {}
        if not st.open then C.open(true) end
        cfg.sidebar, cfg.side_tab = true, 'monsters'
        st.settings_open = false
        if opts.item then
            L.mode, L.item, L.page = 'items', opts.item, true
            L.iq[1] = D.item_name(opts.item)
        else
            L.mode = 'zone'
            local z = opts.zone or (C.me.ok and C.me.zone) or st.zone
            if z and z ~= st.zone then C.show(z) end
            if opts.poolid or opts.name then L.want = { zone = z, poolid = opts.poolid, name = opts.name } end
        end
    end

    ---------------------------------------------------------------------------
    -- The sidebar: the zone's monsters
    ---------------------------------------------------------------------------

    local function visible(data)
        local out = {}
        local q = (L.q[1] or ''):lower()
        for _, m in ipairs(data.mobs or {}) do
            local name = (D.pretty(m.name) or ''):lower()
            if (q == '' or name:find(q, 1, true)) and (not L.only.aggro or m.aggro) and (not L.only.nm or m.nm)
                and (not L.only.drops or (m.drops or 0) > 0) then
                out[#out + 1] = m
            end
        end
        if L.sort == 'level' then
            table.sort(out, function (a, b)
                local la, lb = a.minLevel or a.maxLevel or 0, b.minLevel or b.maxLevel or 0
                if la ~= lb then return la < lb end
                return (a.name or '') < (b.name or '')
            end)
        end
        return out
    end

    local function mob_row(m, i)
        return { h = S(46), draw = function (dl, x, y, w, h)
            local on = L.sel == key_of(m)
            imgui.SetCursorScreenPos({ x, y })
            local pressed, hovered, hv = U.hit('##vm_bm' .. i, w, h - S(4), S(8))
            if on then
                dl:AddRectFilled({ x, y }, { x + w, y + h - S(4) }, u32(P.accent, 0.20), S(8))
                dl:AddRectFilled({ x, y + S(8) }, { x + S(3), y + h - S(12) }, u32(P.accent), S(2))
            elseif hv > 0.01 then
                dl:AddRectFilled({ x, y }, { x + w, y + h - S(4) }, u32(P.text, 0.06 * hv), S(8))
            end
            local col = level_color(m.maxLevel)
            local cx, cy, r = x + S(21), y + (h - S(4)) / 2, S(13)
            dl:AddCircleFilled({ cx, cy }, r, u32(mix(col, P.ink, 0.8)), 24)
            dl:AddCircle({ cx, cy }, r, u32(col, 0.8), 24, S(1.2))
            glyph(dl, cx, cy, m.nm and G.crown or sigil_of(m.family), m.nm and P.gold or col, T.small)
            local rx = x + w - S(10)
            if (m.drops or 0) > 0 then
                local n = tostring(m.drops)
                local nw = U.measure(n, F.semi, T.tiny)
                U.text_mid(dl, rx - nw, cy, n, P.dim, F.semi, T.tiny)
                glyph(dl, rx - nw - S(9), cy, G.sack, P.faint, T.tiny)
                rx = rx - nw - S(22)
            end
            if m.link then glyph(dl, rx - S(6), cy, G.link, P.warn, T.tiny) rx = rx - S(17) end
            if m.aggro then glyph(dl, rx - S(6), cy, G.eye, P.danger, T.tiny) rx = rx - S(17) end
            if m.dynamic then glyph(dl, rx - S(6), cy, G.flag, '#7FB8FF', T.tiny) rx = rx - S(17) end
            local nx = x + S(42)
            local name = D.pretty(m.name) or '?'
            U.text(dl, nx, cy - S(14), U.fit(name, F.semi, T.small, rx - nx - S(4)), on and '#FFFFFF' or P.text, F.semi, T.small)
            local n = #(m.spawns or {})
            local sub = (level_words(m.minLevel, m.maxLevel) or 'Lv ?') .. (n > 0 and ('  ·  ' .. n .. (n == 1 and ' spawn' or ' spawns')) or '')
            U.text(dl, nx, cy + S(2), U.fit(sub, F.text, T.tiny, rx - nx - S(4)), mix(col, P.dim, 0.35), F.text, T.tiny)
            if hovered then
                local words = {}
                if m.aggro then words[#words + 1] = 'aggressive' end
                if m.link then words[#words + 1] = 'links' end
                if m.nm then words[#words + 1] = 'a notorious monster' end
                if m.dynamic then words[#words + 1] = (m.dynamic.kind or 'a') .. ' camp' end
                tip(name .. (#words > 0 and ('\n' .. table.concat(words, ', ')) or '') .. '\nClick: where it spawns, and its page')
            end
            if pressed then pick(m) end
        end }
    end

    local function zone_side(dl, x, y, w, h, t)
        local bottom = y + h
        local data, state, why = D.zone(L.zone)
        field('##vm_bq', 'Filter monsters', L.q, x, y, w)
        y = y + S(42)
        local px = x
        local function flag(key, label, color, g)
            local p, pw = pill_toggle(dl, '##vm_bf' .. key, px, y + S(11), label, L.only[key], color, g)
            if p then L.only[key] = not L.only[key] end
            px = px + pw + S(5)
        end
        flag('aggro', 'Aggro', P.danger, G.eye)
        flag('nm', 'NM', P.gold, G.crown)
        flag('drops', 'Drops', P.accent, G.sack)
        local sp = pill_toggle(dl, '##vm_bsort', x + w - S(50), y + S(11), L.sort == 'level' and 'Lv' or 'A–Z', true, P.dim)
        if sp then L.sort = L.sort == 'level' and 'name' or 'level' end
        y = y + S(30)
        local lh = bottom - y
        if state == 'loading' then
            for i = 1, 7 do
                shimmer(dl, x + S(8), y + (i - 1) * S(46) + S(8), S(26), S(26), t)
                shimmer(dl, x + S(42), y + (i - 1) * S(46) + S(10), w * 0.5, S(12), t)
            end
            return
        end
        if state == 'none' then
            empty(dl, x, y, w, lh, G.search, 'No monsters listed here', 'A town, or a zone whose monsters the server makes as it runs.')
            return
        end
        if state == 'error' then
            empty(dl, x, y, w, lh, G.warn, "Can't reach catseyexi.com", 'Trying again in a moment' .. (why and (' (' .. why .. ')') or '') .. '.', P.warn)
            return
        end
        if not data then return end
        local mobs = visible(data)
        if L.want and L.want.zone == L.zone then
            for _, m in ipairs(data.mobs or {}) do
                if (L.want.poolid and m.poolid == L.want.poolid) or (not L.want.poolid and L.want.name and D.pretty(m.name) == D.pretty(L.want.name)) then
                    L.only, L.q[1] = { aggro = false, nm = false, drops = false }, ''
                    mobs = visible(data)
                    pick(m)
                    for j, v in ipairs(mobs) do if key_of(v) == L.sel then L.seek = (j - 1) * S(46) end end
                    break
                end
            end
            L.want = nil
        end
        U.text(dl, x + S(2), y - S(2), #mobs .. (#mobs == 1 and ' monster' or ' monsters') .. ((#mobs ~= #(data.mobs or {})) and (' of ' .. #data.mobs) or ''), P.faint, F.semi, T.tiny)
        y = y + S(18)
        local rows = {}
        for i, m in ipairs(mobs) do rows[#rows + 1] = mob_row(m, i) end
        if #rows == 0 then
            empty(dl, x, y, w, lh - S(18), G.search, 'Nothing matches', 'Clear the filter to see every monster here.')
            return
        end
        list('##vm_bmobs', x, y, w, lh - S(18), rows, L.seek)
        L.seek = nil
    end

    ---------------------------------------------------------------------------
    -- The sidebar: items
    ---------------------------------------------------------------------------

    local found, found_for = {}, nil
    local function item_side(dl, x, y, w, h)
        local bottom = y + h
        field('##vm_biq', 'Search items (name or id)', L.iq, x, y, w)
        y = y + S(42)
        local q = L.iq[1] or ''
        if q ~= found_for then found, found_for = D.find_items(q, 120), q end
        local lh = bottom - y
        if #q < 2 then
            empty(dl, x, y, w, lh, G.search, 'Find an item', 'Every monster that drops it, where, and how often.')
            return
        end
        if #found == 0 then empty(dl, x, y, w, lh, G.search, 'No item by that name') return end
        local rows = {}
        for i, it in ipairs(found) do
            rows[#rows + 1] = { h = S(36), draw = function (rdl, rx, ry, rw, rh)
                imgui.SetCursorScreenPos({ rx, ry })
                local p, hov, hv = U.hit('##vm_bi' .. i, rw, rh - S(3), S(8))
                local on = L.item == it.id
                if on then
                    rdl:AddRectFilled({ rx, ry }, { rx + rw, ry + rh - S(3) }, u32(P.accent, 0.2), S(8))
                    rdl:AddRectFilled({ rx, ry + S(7) }, { rx + S(3), ry + rh - S(10) }, u32(P.accent), S(2))
                elseif hv > 0.01 then
                    rdl:AddRectFilled({ rx, ry }, { rx + rw, ry + rh - S(3) }, u32(P.text, 0.06 * hv), S(8))
                end
                local isz = S(24)
                local ix, iy = rx + S(8), ry + (rh - S(3) - isz) / 2
                rdl:AddRectFilled({ ix - 1, iy - 1 }, { ix + isz + 1, iy + isz + 1 }, u32(P.well), S(6))
                local tex = I.icon(it.id)
                if tex then rdl:AddImage(tex, { ix, iy }, { ix + isz, iy + isz }, { 0, 0 }, { 1, 1 }, u32('#FFFFFF'))
                else glyph(rdl, ix + isz / 2, iy + isz / 2, G.box, P.faint, T.small) end
                U.text_mid(rdl, ix + isz + S(9), ry + (rh - S(3)) / 2, U.fit(it.name, F.text, T.small, rw - isz - S(26)), on and '#FFFFFF' or P.text, F.text, T.small)
                if hov then
                    local d = I.description(it.id)
                    tip(it.name .. (d and ('\n\n' .. d) or ''))
                end
                if p then L.item, L.page = it.id, true end
            end }
        end
        list('##vm_bitems', x, y, w, lh, rows)
    end

    -- The tab's side of the sidebar
    function BT.draw_side(dl, x, y, w, h, t)
        if L.zone ~= st.zone then
            L.zone, L.sel, L.want = st.zone, nil, (L.want and L.want.zone == st.zone) and L.want or nil
            if C.marks and C.marks.sender == nil and C.marks.zone ~= st.zone then C.marks = nil end
        end
        local mode = U.segments(dl, '##vm_bmode', x, y, S(28), { { 'zone', 'Monsters' }, { 'items', 'Items' } }, L.mode)
        if mode ~= L.mode then L.mode = mode L.page = (mode == 'items' and L.item ~= nil) or (mode == 'zone' and L.sel ~= nil) end
        y = y + S(38)
        h = h - S(38)
        if L.mode == 'items' then item_side(dl, x, y, w, h) else zone_side(dl, x, y, w, h, t) end
    end

    ---------------------------------------------------------------------------
    -- The page, over the map's right side
    ---------------------------------------------------------------------------

    local KIND = { Steal = { 'STEAL', '#5BD1FF' }, Despoil = { 'DESPOIL', '#C98BFF' } }

    local function mob_page(dl, x, y, w, h, t)
        local data = D.zone(L.zone)
        local m = find_sel(data)
        if not m then return false end
        local first = m.spawns and m.spawns[1]
        local mob, state = nil, 'none'
        if first and first.mobid then mob, state = D.get(first.mobid, m.dynamic and m.name or nil, m.dynamic ~= nil) end
        panel('##vm_bpage', x, y, w, h, function (pdl, px, py, pw)
            local col, d = level_color(m.maxLevel)
            local hh = S(80)
            U.aurora(pdl, px, py, pw, hh, t, S(12))
            local cx, cy, r = px + S(38), py + hh / 2, S(22)
            for k = 3, 1, -1 do pdl:AddCircleFilled({ cx, cy }, r + S(3) * k, u32(col, 0.035), 32) end
            pdl:AddCircleFilled({ cx, cy }, r, u32(mix(col, P.ink, 0.78)), 32)
            pdl:AddCircle({ cx, cy }, r, u32(col, 0.85), 32, S(1.5))
            glyph(pdl, cx, cy, m.nm and G.crown or sigil_of(m.family), m.nm and P.gold or col, T.h2)
            local nx = px + S(72)
            local lv = level_words(m.minLevel, m.maxLevel)
            local pill_w = 0
            if lv then
                local tw, th = U.measure(lv, F.dispb, T.body)
                local pw2, ph = tw + S(16), th + S(8)
                local lx, ly = px + pw - S(12) - pw2, py + S(14)
                pdl:AddRectFilled({ lx, ly }, { lx + pw2, ly + ph }, u32(col, 0.16), ph / 2)
                pdl:AddRect({ lx, ly }, { lx + pw2, ly + ph }, u32(col, 0.75), ph / 2, 15, 1)
                U.text(pdl, lx + S(8), ly + (ph - th) / 2, lv, col, F.dispb, T.body)
                pill_w = pw2
                if d then
                    local word = D.DIFFICULTY[d].short
                    local ww = U.measure(word, F.semi, T.tiny)
                    U.text(pdl, lx + pw2 - ww, ly + ph + S(3), word, mix(col, P.dim, 0.25), F.semi, T.tiny)
                    pill_w = math.max(pw2, ww)
                end
            end
            local name_w = pw - (nx - px) - pill_w - S(22)
            U.text(pdl, nx, py + S(14), U.fit(D.pretty(m.name) or '?', F.dispb, T.h2, name_w), P.text, F.dispb, T.h2)
            local fam = D.family_name(m.family)
            U.text(pdl, nx, py + S(42), U.fit((fam and (fam .. '  ·  ') or '') .. C.zone_name(L.zone), F.text, T.small, name_w),
                m.nm and mix(P.gold, P.dim, 0.3) or P.dim, F.text, T.small)
            local yy = py + hh + S(8)
            if mob then
                yy = K.draw_behaviour(pdl, px, yy, pw, mob, { id = first.mobid }, K.me())
            else
                local chips = {}
                chips[#chips + 1] = m.aggro and { 'Aggressive', P.danger, { G.eye }, 'Attacks you on its own.' } or { 'Passive', P.ok, { G.leaf }, 'Leaves you alone unless you attack it.' }
                if m.link then chips[#chips + 1] = { 'Links', P.warn, { G.link }, 'Others of its kind nearby join in.' } end
                if m.trueDetection then chips[#chips + 1] = { 'True sight', '#C98BFF', { G.binoculars }, 'Sees through Sneak and Invisible.' } end
                yy = K.chips(pdl, px + S(PAD_X), yy, pw - S(PAD_X) * 2, chips) + S(14)
            end
            local n = #(m.spawns or {})
            local where = n .. (n == 1 and ' spawn point' or ' spawn points') .. ', marked on the map'
            if m.respawntime and m.respawntime > 0 and not m.nm then where = where .. '  ·  back about ' .. K.long_duration(m.respawntime) .. ' after it dies' end
            local lines = U.wrap(where, F.text, T.tiny, pw - S(PAD_X) * 2 - S(20))
            glyph(pdl, px + S(PAD_X) + S(6), yy + S(8), G.pin, col, T.tiny)
            for i, l in ipairs(lines) do U.text(pdl, px + S(PAD_X) + S(20), yy + (i - 1) * S(15), l, P.faint, F.text, T.tiny) end
            yy = yy + #lines * S(15) + S(14)
            if mob then
                K.set_item_click(function (id) L.mode, L.item, L.page = 'items', id, true L.iq[1] = D.item_name(id) end)
                local ok, err = pcall(function ()
                    yy = K.draw_drops(pdl, px, yy, pw, mob, true)
                    if mob.nm then yy = K.draw_nm(pdl, px, yy, pw, mob) end
                end)
                K.set_item_click(nil)
                if not ok then error(err, 0) end
            elseif state == 'loading' then
                for i = 1, 4 do
                    shimmer(pdl, px + S(PAD_X), yy + (i - 1) * S(32), S(24), S(24), t)
                    shimmer(pdl, px + S(PAD_X) + S(34), yy + (i - 1) * S(32) + S(6), pw * 0.45, S(12), t)
                end
                yy = yy + S(132)
            else
                local line = m.dynamic and "A camp the server makes as it runs: its drop table isn't on catseyexi.com yet."
                    or ((m.drops or 0) > 0 and ('It drops ' .. m.drops .. " things; catseyexi.com didn't answer for them just now.") or 'It drops nothing.')
                local wl = U.wrap(line, F.text, T.small, pw - S(PAD_X) * 2)
                for i, l in ipairs(wl) do U.text(pdl, px + S(PAD_X), yy + (i - 1) * S(18), l, P.faint, F.text, T.small) end
                yy = yy + #wl * S(18) + S(10)
            end
            if m.poolid then
                imgui.SetCursorScreenPos({ px + S(PAD_X) - S(4), yy })
                local label = 'Open it on catseyexi.com'
                local lw2 = U.measure(label, F.semi, T.tiny)
                local p, hov, hv = U.hit('##vm_bsite', lw2 + S(30), S(22), S(6))
                glyph(pdl, px + S(PAD_X) + S(5), yy + S(11), G.out, mix(P.dim, P.accent, hv), T.tiny)
                U.text_mid(pdl, px + S(PAD_X) + S(16), yy + S(11), label, mix(P.dim, P.accent, hv), F.semi, T.tiny)
                if hov then tip('Every spawn, its abilities, the full drop table') end
                if p then K.open_page(D.SITE .. '/mob/' .. m.poolid) end
                yy = yy + S(30)
            end
            return yy
        end)
        return true
    end

    local function item_page(dl, x, y, w, h, t)
        local id = L.item
        if not id then return false end
        local rows, state, why = D.item_drops(id)
        local name = D.item_name(id)
        panel('##vm_bipage', x, y, w, h, function (pdl, px, py, pw)
            local hh = S(80)
            U.aurora(pdl, px, py, pw, hh, t, S(12))
            local isz = S(40)
            local ix, iy = px + S(18), py + (hh - isz) / 2
            pdl:AddRectFilled({ ix - 2, iy - 2 }, { ix + isz + 2, iy + isz + 2 }, u32(P.well), S(8))
            local tex = I.icon(id)
            if tex then pdl:AddImage(tex, { ix, iy }, { ix + isz, iy + isz }, { 0, 0 }, { 1, 1 }, u32('#FFFFFF'))
            else glyph(pdl, ix + isz / 2, iy + isz / 2, G.box, P.faint, T.h1) end
            local nx = ix + isz + S(14)
            U.text(pdl, nx, py + S(16), U.fit(name, F.dispb, T.h2, pw - (nx - px) - S(30)), P.text, F.dispb, T.h2)
            local desc = I.description(id)
            if desc then
                U.text(pdl, nx, py + S(44), U.fit((desc:gsub('\n.*', '')), F.text, T.small, pw - (nx - px) - S(14)), P.dim, F.text, T.small)
            end
            local yy = py + hh + S(10)
            yy = K.section(pdl, px, yy, pw, 'DROPPED BY', rows and #rows > 0 and #rows or nil)
            if state == 'loading' then
                for i = 1, 4 do
                    shimmer(pdl, px + S(PAD_X), yy + (i - 1) * S(40), pw * 0.5, S(14), t)
                    shimmer(pdl, px + S(PAD_X), yy + (i - 1) * S(40) + S(20), pw * 0.3, S(10), t)
                end
                return yy + S(160)
            end
            if state == 'error' then
                U.text(pdl, px + S(PAD_X), yy, "Can't reach catseyexi.com" .. (why and (' (' .. why .. ')') or '') .. '.', P.warn, F.text, T.small)
                return yy + S(30)
            end
            if not rows or #rows == 0 then
                U.text(pdl, px + S(PAD_X), yy, 'No monster drops it.', P.faint, F.text, T.small)
                return yy + S(30)
            end
            for i, r in ipairs(rows) do
                local rh = S(42)
                local rx, rw = px + S(PAD_X) - S(6), pw - S(PAD_X) * 2 + S(12)
                imgui.SetCursorScreenPos({ rx, yy })
                local p, hov, hv = U.hit('##vm_bby' .. i, rw, rh - S(4), S(8))
                if hv > 0.01 then pdl:AddRectFilled({ rx, yy }, { rx + rw, yy + rh - S(4) }, u32(P.card_hi, 0.85 * hv), S(8)) end
                local chance = r.chance or 0
                local tr = K.tier(chance)
                local word = K.percent(chance)
                local ww = U.measure(word, F.dispb, T.body)
                local kind = KIND[r.kind]
                local tx = px + S(PAD_X)
                local name_w = pw - S(PAD_X) * 2 - ww - S(16) - (kind and S(66) or 0)
                U.text(pdl, tx, yy + S(3), U.fit(r.name or '?', F.semi, T.small, name_w), P.text, F.semi, T.small)
                U.text(pdl, tx, yy + S(21), U.fit(r.zone_name or '', F.text, T.tiny, name_w), P.faint, F.text, T.tiny)
                if kind then
                    local kw = U.measure(kind[1], F.semi, T.tiny) + S(14)
                    local kx = px + pw - S(PAD_X) - ww - S(12) - kw
                    pdl:AddRectFilled({ kx, yy + S(9) }, { kx + kw, yy + S(27) }, u32(kind[2], 0.14), S(9))
                    U.text_mid(pdl, kx + S(7), yy + S(18), kind[1], kind[2], F.semi, T.tiny)
                end
                U.text_mid(pdl, px + pw - S(PAD_X) - ww, yy + S(15), word, tr.color, F.dispb, T.body)
                local by = yy + rh - S(7)
                local bx0, bx1 = tx, px + pw - S(PAD_X)
                pdl:AddRectFilled({ bx0, by }, { bx1, by + S(2) }, u32(P.line, 0.45), S(1))
                local f = math.sqrt(math.min(100, chance) / 100)
                pdl:AddRectFilledMultiColor({ bx0, by }, { bx0 + (bx1 - bx0) * f, by + S(2) }, u32(tr.color, 0.35), u32(tr.color, 0.95), u32(tr.color, 0.95), u32(tr.color, 0.35))
                if hov then
                    local lines = { (r.name or '?') .. '  ·  ' .. (r.zone_name or ''), K.percent(chance) .. ' base chance  ·  ' .. tr.name }
                    if r.group_rate and r.group_rate < 100 then lines[#lines + 1] = 'One of a group that drops ' .. K.percent(r.group_rate) .. ' of the time' end
                    lines[#lines + 1] = ''
                    lines[#lines + 1] = 'Click: its zone\'s map, where it spawns'
                    tip(table.concat(lines, '\n'))
                end
                if p and r.zone then
                    L.mode = 'zone'
                    if r.zone ~= st.zone then C.show(r.zone) end
                    L.want = { zone = r.zone, poolid = r.poolid, name = r.name }
                end
                yy = yy + rh
            end
            return yy + S(10)
        end)
        return true
    end

    -- The page: a drawer docked to the map window's side (its right, or its left when the screen has no room there),
    -- its own window so the map keeps all of itself. It slides out when a monster or an item is picked.
    L.anim = 0
    function BT.draw_drawer(t, dt, r)
        C.page_rect = nil
        local want = L.page and cfg.sidebar and cfg.side_tab == 'monsters' and C.on_cexi()
            and ((L.mode == 'items' and L.item ~= nil) or (L.mode == 'zone' and L.sel ~= nil))
        L.anim = U.lerp(L.anim, want and 1 or 0, math.min(1, dt * (want and 11 or 15)))
        if L.anim < 0.02 then L.anim = 0 return end
        local sw = vana.ui.screen()
        local pw = math.floor(S(390))
        local right = r.x + r.w + pw <= sw
        local a = U.ease(L.anim)
        local seam = S(6) -- (it starts just under the window's edge)
        local px = right and (r.x + r.w - seam - (1 - a) * S(24)) or (r.x - pw + seam + (1 - a) * S(24))
        local py, ph = r.y + S(18), r.h - S(36)
        imgui.SetNextWindowPos({ px, py }, U.ALWAYS)
        imgui.SetNextWindowSize({ pw, ph }, U.ALWAYS)
        U.set_window_alpha(a * (r.alpha or 1))
        U.push_theme()
        if imgui.Begin('##vanamaps_drawer', nil, U.WINDOW_FLAGS + 4 + U.NO_SAVE) then
            local ok, err = pcall(function ()
                local dl = imgui.GetWindowDrawList()
                local corners = right and (32 + 128) or (16 + 64) -- (round only on its far side: it's attached)
                local m = S(30)
                dl:PushClipRect({ px - m, py - m }, { px + pw + m, py + ph + m }, false)
                for i = 4, 1, -1 do
                    dl:AddRectFilled({ px - (right and 0 or S(i)), py + S(i) }, { px + pw + (right and S(i) or 0), py + ph + S(i) * 1.5 }, u32('#000000', 0.08 * a), S(14), corners)
                end
                dl:PopClipRect()
                dl:AddRectFilled({ px, py }, { px + pw, py + ph }, u32(P.bg, 1), S(14), corners)
                dl:AddRect({ px, py }, { px + pw, py + ph }, u32(P.line, 1), S(14), corners, 1)
                -- its strip: what it is, and its close
                local sh = S(36)
                local ix = px + (right and S(10) or S(4))
                glyph(dl, ix + S(14), py + sh / 2 + S(2), L.mode == 'items' and G.sack or G.paw, P.accent2, T.tiny)
                U.text_mid(dl, ix + S(28), py + sh / 2 + S(2), L.mode == 'items' and 'WHO DROPS IT' or 'MONSTER', P.dim, F.semi, T.tiny)
                if U.icon_button(dl, '##vm_bclose', px + pw - S(36), py + S(8), S(24), 'xmark', P.dim, 'Close the page (the marks stay on the map)') then
                    L.page = false
                    return
                end
                local cy0, ch = py + sh + S(2), ph - sh - S(10)
                local cx0, cw = ix, pw - S(14)
                if L.mode == 'items' then item_page(dl, cx0, cy0, cw, ch, t) else mob_page(dl, cx0, cy0, cw, ch, t) end
            end)
            if not ok then K.fail('drawer', err) end
        end
        imgui.End()
        U.pop_theme()
        U.set_window_alpha(1)
    end

    function BT.typing() return C.G.typing() end

    return BT
end
