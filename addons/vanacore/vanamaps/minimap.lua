-- The minimap (the bare map: the map alone on the screen, no window round it): its place and size, its shape and border,
-- the turning picture, its two strips, and its page in the settings. The map on it is canvas.lua's, as in the window; `C` is
-- the minimap's own context (vanamaps.lua's N).
return function (C)
    local imgui = vana.imgui
    local U, G, DATA = C.U, C.G, C.DATA
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32, mix = U.S, U.u32, U.mix
    local cfg, st = C.cfg, C.st
    local SIZE = DATA.SIZE
    local BEHIND = 8192 -- ImGui's NoBringToFrontOnFocus

    local MM = { strips = {}, lim = nil }
    -- (the first two borders there were)
    if cfg.bare_border == 'thin' or cfg.bare_border == 'thick' then cfg.bare_border = 'line' end
    -- its size: a percentage of 1024 pixels square, whatever the screen's (100 is 1024, 200 is 2048)
    MM.SMALLEST, MM.LARGEST, MM.FULL = 10, 200, 1024

    -- the widest it can be drawn on this screen, with its strips, in pixels; and the size setting that comes to
    function MM.room()
        local sw, sh = vana.ui.screen()
        return math.min(sw, sh - math.floor(S(40)) * 2 - 8)
    end
    function MM.largest()
        return math.max(MM.SMALLEST, math.min(MM.LARGEST, math.floor(MM.room() / MM.FULL * 100 / 5) * 5))
    end
    -- the setting as it's drawn here (one made on a larger screen is kept, and held to this one)
    function MM.size() return math.max(MM.SMALLEST, math.min(MM.largest(), cfg.bare_size or 80)) end

    local function round_map() return cfg.bare_shape == 'circle' end
    -- round, or turning with you: you are always at its middle, whatever of the map's outside that shows (a map held to
    -- its edges would leave its corners where a circle can't show them)
    function MM.free() return round_map() or cfg.bare_turn == true end
    function MM.radius(side)
        if round_map() then return side / 2 end
        return cfg.bare_shape == 'rounded' and math.min(S(18), side / 2) or 0
    end
    -- whether the window lies over it at a place on the screen: what's there is the window's
    function MM.covered(mx, my)
        local r = C.window_rect
        return r ~= nil and mx >= r[1] and mx <= r[1] + r[3] and my >= r[2] and my <= r[2] + r[4]
    end
    -- how strongly it's drawn: its own setting once it has one, the window's till then
    function MM.opacity() return (cfg.bare_opacity or 0) > 0 and cfg.bare_opacity or cfg.opacity or 100 end

    -- whether a place on the screen is on it, `inset` in from its edge
    function MM.inside(r, sx, sy, inset)
        inset = inset or 0
        if round_map() then
            local dx, dy, reach = sx - r.x - r.w / 2, sy - r.y - r.h / 2, r.w / 2 - inset
            return reach > 0 and dx * dx + dy * dy <= reach * reach
        end
        return sx >= r.x + inset and sx <= r.x + r.w - inset and sy >= r.y + inset and sy <= r.y + r.h - inset
    end

    ---------------------------------------------------------------------------
    -- The picture, cut to the shape and turned
    ---------------------------------------------------------------------------

    -- the shape's outline about its middle: xs, ys, how many
    local shape = {}
    local function outline(side)
        local radius = MM.radius(side)
        if shape.side == side and shape.radius == radius then return shape.xs, shape.ys, shape.n end
        local xs, ys, n, half = {}, {}, 0, side / 2
        local function add(px, py) n = n + 1 xs[n], ys[n] = px, py end
        if radius <= 0 then
            add(-half, -half) add(half, -half) add(half, half) add(-half, half)
        else
            local steps = round_map() and 20 or 8
            for corner = 0, 3 do
                local cx = (corner == 0 or corner == 3) and half - radius or radius - half
                local cy = corner < 2 and half - radius or radius - half
                for i = 0, steps - (round_map() and 1 or 0) do
                    local a = (corner + i / steps) * math.pi / 2
                    add(cx + math.cos(a) * radius, cy + math.sin(a) * radius)
                end
            end
        end
        shape = { side = side, radius = radius, xs = xs, ys = ys, n = n }
        return xs, ys, n
    end

    -- what of a shape (convex) lies on one side of a line: where `axis` is at least `bound` (sign 1) or at most (-1)
    local function cut(xs, ys, n, axis, bound, sign)
        local ox, oy, m = {}, {}, 0
        for i = 1, n do
            local j = i % n + 1
            local x0, y0, x1, y1 = xs[i], ys[i], xs[j], ys[j]
            local d0 = ((axis == 'x' and x0 or y0) - bound) * sign
            local d1 = ((axis == 'x' and x1 or y1) - bound) * sign
            if d0 >= 0 then m = m + 1 ox[m], oy[m] = x0, y0 end
            if (d0 >= 0) ~= (d1 >= 0) then
                local k = d0 / (d0 - d1)
                m = m + 1
                ox[m], oy[m] = x0 + (x1 - x0) * k, y0 + (y1 - y0) * k
            end
        end
        return ox, oy, m
    end

    -- The map's picture on the minimap at `r`: (cx, cy) of the map at its middle, `z` pixels to a map unit, turned by
    -- `angle`. The shape is cut to the map, in the map's own measure, and drawn as a fan of triangles.
    function MM.picture(dl, tex, r, cx, cy, z, angle, alpha)
        local color = u32('#FFFFFF', alpha)
        local half = r.w / 2
        if angle == 0 and cx * z >= half and cy * z >= half and (SIZE - cx) * z >= half and (SIZE - cy) * z >= half then
            -- (upright and filled to its edges: ImGui's own rounded picture, with smooth edges)
            local reach = half / z
            dl:AddImageRounded(tex, { r.x, r.y }, { r.x + r.w, r.y + r.h }, { (cx - reach) / SIZE, (cy - reach) / SIZE },
                { (cx + reach) / SIZE, (cy + reach) / SIZE }, color, MM.radius(r.w), 240)
            return
        end
        local c, s = math.cos(angle), math.sin(angle)
        local ox, oy, n = outline(r.w)
        local xs, ys = {}, {}
        for i = 1, n do
            xs[i], ys[i] = cx + (ox[i] * c + oy[i] * s) / z, cy + (oy[i] * c - ox[i] * s) / z
        end
        xs, ys, n = cut(xs, ys, n, 'x', 0, 1)
        xs, ys, n = cut(xs, ys, n, 'x', SIZE, -1)
        xs, ys, n = cut(xs, ys, n, 'y', 0, 1)
        xs, ys, n = cut(xs, ys, n, 'y', SIZE, -1)
        if n < 3 then return end
        local at, uv, mx, my = {}, {}, r.x + half, r.y + r.h / 2
        for i = 1, n do
            local dx, dy = (xs[i] - cx) * z, (ys[i] - cy) * z
            at[i] = { mx + dx * c - dy * s, my + dx * s + dy * c }
            uv[i] = { xs[i] / SIZE, ys[i] / SIZE }
        end
        for i = 2, n - 1, 2 do
            local l = math.min(n, i + 2)
            dl:AddImageQuad(tex, at[1], at[i], at[i + 1], at[l], uv[1], uv[i], uv[i + 1], uv[l], color)
        end
    end

    -- behind the picture, where the map's outside shows
    function MM.backdrop(dl, r)
        if cfg.bare_shape == 'square' and not cfg.bare_turn and cfg.bare_border == 'none' then return end
        dl:AddRectFilled({ r.x, r.y }, { r.x + r.w, r.y + r.h }, u32(P.well, 0.8), MM.radius(r.w))
    end

    -- a ring along its edge, `inset` in from it
    local function rim(dl, r, inset, thick, color)
        if round_map() then
            dl:AddCircle({ r.x + r.w / 2, r.y + r.h / 2 }, r.w / 2 - inset, color, 96, thick)
        else
            dl:AddRect({ r.x + inset, r.y + inset }, { r.x + r.w - inset, r.y + r.h - inset }, color, math.max(0, MM.radius(r.w) - inset), 15, thick)
        end
    end

    -- Its border and, on a map that turns, north: over everything on the map. A border's outer edge is a hair past the
    -- map's own, so none of the map shows outside it.
    MM.BORDERS = { { 'none', 'None' }, { 'line', 'Line' }, { 'double', 'Double' }, { 'glow', 'Glow' } }
    MM.THINNEST, MM.WIDEST = 1, 12
    local function border_width() return S(math.max(MM.THINNEST, math.min(MM.WIDEST, cfg.bare_border_w or 3))) end
    local function border_color()
        local own = cfg.bare_border_color
        return type(own) == 'string' and own:match('^#%x%x%x%x%x%x$') or mix(P.accent, P.text, 0.2)
    end
    -- how far past the map it reaches
    local function border_reach() return cfg.bare_border == 'glow' and S(5) + border_width() * 1.5 or S(2) end
    function MM.frame(dl, r, angle, turning)
        local kind, w, inner = cfg.bare_border, border_width(), 0
        local color, strength = border_color(), math.max(0.1, math.min(1, (cfg.bare_border_alpha or 100) / 100))
        -- a band from `from` to `to` in from the edge
        local function band(from, to, col, alpha) rim(dl, r, (from + to) / 2, to - from, u32(col, alpha * strength)) end
        if kind == 'line' or kind == 'glow' then
            if kind == 'glow' then
                local reach = border_reach()
                for i = 8, 1, -1 do rim(dl, r, -reach * i / 8, reach / 8 + 1, u32(color, 0.42 * (1 - i / 9) ^ 1.5 * strength)) end
            end
            band(w - 1, w + S(1), '#000000', 0.35) -- (a faint dark edge inside: a pale line is lost on parchment)
            band(-1, w, kind == 'glow' and mix(color, '#FFFFFF', 0.25) or color, 1)
            inner = w
        elseif kind == 'double' then
            local thin = math.max(S(1), w * 0.4)
            inner = w + math.max(S(1.5), w * 0.6) + thin
            band(w - 1, inner + S(1), P.bg, 0.9)
            band(-1, w, color, 1)
            band(inner - thin, inner, color, 1)
        elseif cfg.bare_shape ~= 'square' or turning then
            rim(dl, r, 0, S(1.5), u32('#000000', 0.45)) -- (a cut or turned picture's own edge is rough)
        end
        if turning then
            local s, c = math.sin(angle), math.cos(angle)
            local reach = r.w / 2 - S(11) - math.max(S(2), inner)
            if not round_map() then reach = reach / math.max(math.abs(s), math.abs(c)) end
            local nx, ny = r.x + r.w / 2 + s * reach, r.y + r.h / 2 - c * reach
            dl:AddCircleFilled({ nx, ny }, S(9), u32(P.bg, 0.9), 24)
            dl:AddCircle({ nx, ny }, S(9), u32(kind == 'none' and P.accent or color, 0.95), 24, S(1.2))
            U.text_center(dl, nx - S(9), ny, S(18), 'N', '#FFFFFF', F.bold, T.tiny)
        end
    end

    -- a filled circle, and a ring, that stay on the minimap: a round one has no straight edge to clip them at
    function MM.disc(dl, r, sx, sy, radius, color)
        if not round_map() then dl:AddCircleFilled({ sx, sy }, radius, color, 48) return end
        local mx, my, big = r.x + r.w / 2, r.y + r.h / 2, r.w / 2
        local far = math.sqrt((sx - mx) ^ 2 + (sy - my) ^ 2)
        if far >= big + radius then return end
        if far + radius <= big then dl:AddCircleFilled({ sx, sy }, radius, color, 48) return end
        local pts, sumx, sumy = {}, 0, 0
        local function gather(cx, cy, cr, ox, oy, other)
            for i = 0, 63 do
                local a = i / 64 * math.pi * 2
                local px, py = cx + math.cos(a) * cr, cy + math.sin(a) * cr
                if (px - ox) ^ 2 + (py - oy) ^ 2 <= other * other then
                    pts[#pts + 1] = { px, py }
                    sumx, sumy = sumx + px, sumy + py
                end
            end
        end
        gather(sx, sy, radius, mx, my, big)
        gather(mx, my, big, sx, sy, radius)
        if #pts < 3 then return end
        local ax, ay = sumx / #pts, sumy / #pts
        for _, p in ipairs(pts) do p.a = math.atan2(p[2] - ay, p[1] - ax) end
        table.sort(pts, function (a, b) return a.a < b.a end)
        for _, p in ipairs(pts) do dl:PathLineTo(p) end
        dl:PathFillConvex(color)
    end
    function MM.ring(dl, r, sx, sy, radius, color, thick)
        local far = math.sqrt((sx - r.x - r.w / 2) ^ 2 + (sy - r.y - r.h / 2) ^ 2)
        if not round_map() or far + radius <= r.w / 2 then dl:AddCircle({ sx, sy }, radius, color, 48, thick) return end
        if far >= r.w / 2 + radius then return end
        local last
        for i = 0, 64 do
            local a = i / 64 * math.pi * 2
            local p = { sx + math.cos(a) * radius, sy + math.sin(a) * radius }
            if not MM.inside(r, p[1], p[2]) then p = nil end
            if p and last then dl:AddLine(last, p, color, thick) end
            last = p
        end
    end

    ---------------------------------------------------------------------------
    -- On the screen
    ---------------------------------------------------------------------------

    -- A square, so many pixels across (MM.size), where it was last put; the floors' strip over it and the status
    -- bar under it, each off, shown while the pointer is here, or always.
    function MM.draw(t, dt)
        local sw, sh = vana.ui.screen()
        local strip = math.floor(S(40))
        local top, bottom = cfg.bare_floors ~= 'off' and strip or 0, cfg.bare_bar ~= 'off' and strip or 0
        local side = math.floor(math.min(MM.room(), MM.FULL * MM.size() / 100))
        local y0, y1 = top > 0 and top + 4 or 0, sh - side - (bottom > 0 and bottom + 4 or 0)
        local x = math.floor(math.max(0, math.min(sw - side, sw * (cfg.bare_x or 0.5) - side / 2)))
        local y = math.floor(math.max(y0, math.min(y1, sh * (cfg.bare_y or 0.5) - side / 2)))
        -- (how far its middle goes: a drag past the screen's edge doesn't have to be undone first)
        MM.lim = { x0 = side / 2 / sw, x1 = 1 - side / 2 / sw, y0 = (y0 + side / 2) / sh, y1 = (y1 + side / 2) / sh }

        -- the strips: as wide as the map, or under a round one (or a map smaller than they are) their own width, on its
        -- middle
        local th, strips = S(32), {}
        local zone = DATA.zones[st.zone or -1]
        local function place(width, ty)
            local sx = (round_map() or width > side) and x + (side - width) / 2 or x
            return { math.floor(math.max(0, math.min(sw - width, sx))), ty, width, th }
        end
        if top > 0 and zone and #zone.floors > 1 then strips.floors = place(C.CV.floor_width() + S(54), y - th - S(4)) end
        if bottom > 0 then strips.bar = place(round_map() and S(236) or math.max(side, S(228)), y + side + S(4)) end

        local edge = math.ceil(border_reach() + S(2)) -- (room for the border's glow)
        local wx0, wx1 = x, x + side
        for _, s in pairs(strips) do wx0, wx1 = math.min(wx0, s[1]), math.max(wx1, s[1] + s[3]) end
        imgui.SetNextWindowPos({ wx0 - edge, y - top - edge }, U.ALWAYS)
        imgui.SetNextWindowSize({ wx1 - wx0 + edge * 2, side + top + bottom + edge * 2 }, U.ALWAYS)
        local fade = U.ease(st.anim)
        local alpha, pass = C.fade_now(C, fade)
        -- the mouse is the game's where nothing of ours is seen: a round map's corners, a strip that isn't shown
        local mx, my = imgui.GetMousePos()
        if not pass and not C.CV.busy() and not C.CV.on_card(mx, my) and not MM.inside({ x = x, y = y, w = side, h = side }, mx, my) then
            pass = true
            for name, s in pairs(strips) do
                if (MM.strips[name] or 0) > 0.03 and mx >= s[1] and mx <= s[1] + s[3] and my >= s[2] and my <= s[2] + s[4] then pass = false end
            end
        end
        U.set_window_alpha(alpha)
        U.push_theme()
        -- (it stays under the window, and takes no focus as it comes up)
        if imgui.Begin('##vanamaps_bare', nil, U.WINDOW_FLAGS + U.NO_SAVE + U.NO_FOCUS + BEHIND + (pass and 512 or 0)) then
            local drew, err = pcall(function ()
                local dl = imgui.GetWindowDrawList()
                C.CV.draw(dl, x, y, side, side, t, dt, true)
                local near = C.CV.ui_alpha(x, y - top, side, side + top + bottom, dt)
                local function bar(name, mode, body)
                    local s = strips[name]
                    local a = mode == 'always' and 1 or near
                    MM.strips[name] = s and a or 0
                    if s == nil or a <= 0.03 then return end
                    U.set_window_alpha(alpha * a)
                    dl:AddRectFilled({ s[1], s[2] }, { s[1] + s[3], s[2] + s[4] }, u32(P.bg, 0.9), S(10))
                    dl:AddRect({ s[1], s[2] }, { s[1] + s[3], s[2] + s[4] }, u32(P.line, 0.9), S(10), 15, 1)
                    body(s[1], s[2], s[3])
                    U.set_window_alpha(alpha)
                end
                bar('floors', cfg.bare_floors, function (bx, by)
                    U.text_mid(dl, bx + S(12), by + th / 2, 'Map', P.dim, F.text, T.small)
                    C.CV.floor_control(dl, bx + S(44), by + th / 2)
                end)
                bar('bar', cfg.bare_bar, function (bx, by, bw) C.CV.toolbar(dl, bx + S(6), by + S(2), bw - S(12), th - S(4)) end)
            end)
            if not drew then
                C.fail('minimap', err)
                st.errors = (st.errors or 0) + 1
                if st.errors > 30 then
                    st.open = false
                    C.say('the minimap had a problem and was closed; see logs\\vanacore.log')
                end
            end
        end
        imgui.End()
        U.pop_theme()
        U.set_window_alpha(1)
    end

    ---------------------------------------------------------------------------
    -- Its page in the settings
    ---------------------------------------------------------------------------

    local SHOWN = { { 'off', 'Off' }, { 'hover', 'On hover' }, { 'always', 'Always' } }

    -- kit: vanamaps.lua's rows (label, small, key_row) and their measures. Returns where the page ends, and whether a
    -- setting changed.
    function MM.page(dl, x, y, w, kit)
        local ROW, LBL = kit.ROW, kit.LBL
        local changed = false
        local one = w < S(620)
        local col = one and w or (w - S(24)) / 2
        local cw = col - S(LBL)
        local function chips(px, py, name, field, items)
            kit.label(dl, px, py, name)
            local pick, bottom = G.chips(dl, '##vm_' .. field, px + S(LBL), py + S(ROW) / 2, cw, items, cfg[field])
            if pick ~= nil and pick ~= cfg[field] then cfg[field] = pick changed = true end
            return math.max(py + S(ROW), bottom)
        end
        -- (moves by `step`: every 5% unless it's told otherwise)
        local function slider(px, py, name, field, value, lo, hi, fmt, step)
            kit.label(dl, px, py, name)
            local v, moved = G.slider(dl, '##vm_' .. field, px + S(LBL), py + S(ROW) / 2, cw, value, lo, hi, fmt or '%.0f%%', step or 5)
            local held = imgui.IsItemActive()
            if moved then cfg[field] = v changed = true end
            return py + S(ROW), held
        end
        -- the border's colour: the theme's, the pins' eight, or any other
        local function colors(px, py)
            kit.label(dl, px, py, 'Colour')
            local dot, cy = math.min(S(26), cw / 10), py + S(ROW) / 2
            local now = cfg.bare_border_color
            for i = 0, #C.K.COLORS do
                local id = i == 0 and 'theme' or C.K.COLORS[i]
                local dx = px + S(LBL) + dot * (i + 0.5)
                imgui.SetCursorScreenPos({ dx - dot / 2, cy - S(10) })
                local tapped, over, hv = U.hit('##vm_bc' .. i, dot, S(20), S(10))
                dl:AddCircleFilled({ dx, cy }, S(6.5) + S(1) * hv, u32(i == 0 and mix(P.accent, P.text, 0.2) or id), 24)
                if i == 0 then G.icon(dl, dx, cy, G.CP.palette or G.CP.sliders, P.ink, T.tiny - 2) end
                if now == id then dl:AddCircle({ dx, cy }, S(9), u32(P.text), 28, S(1.5)) end
                if over then G.tip(i == 0 and 'The theme\'s' or C.K.COLOR_NAMES[i]) end
                if tapped then cfg.bare_border_color = id changed = true end
            end
            -- any other: ImGui's own picker (no inputs, no label)
            imgui.SetCursorScreenPos({ px + S(LBL) + dot * 9 + S(2), cy - S(9.5) })
            local rgb = U.rgba(border_color())
            local picked = { rgb[1], rgb[2], rgb[3] }
            imgui.PushStyleVar(11, { S(3), S(3) })
            local ok, edited = pcall(U.with_font, F.text, T.small, imgui.ColorEdit3, '##vm_bc_any', picked, 32 + 128)
            imgui.PopStyleVar(1)
            if ok and edited then
                local function b(c) return math.floor(math.max(0, math.min(1, c)) * 255 + 0.5) end
                cfg.bare_border_color = string.format('#%02X%02X%02X', b(picked[1]), b(picked[2]), b(picked[3]))
                MM.unsaved = true -- (saved when the picker is let go, not at each step of a drag)
            end
            if MM.unsaved and not imgui.IsMouseDown(0) then MM.unsaved, changed = nil, true end
            return py + S(ROW)
        end
        local function switch(px, py, text, field)
            local v = G.switch(dl, '##vm_' .. field, px, py + S(ROW) / 2, text, cfg[field] == true)
            if v ~= (cfg[field] == true) then cfg[field] = v changed = true end
            return py + S(ROW)
        end

        -- left: how it looks (the minimap itself is on the screen while this page is up, and shows it)
        y = kit.small(dl, x, y + S(2), 'The minimap is on your screen while this page is open, just as it will be. Shift + drag moves it, Shift + wheel sizes it.', w, P.dim) + S(4)
        local ly = G.section(dl, x, y, col, 'LOOK', G.CP.sliders)
        ly = chips(x, ly, 'Shape', 'bare_shape', { { 'square', 'Square' }, { 'rounded', 'Rounded' }, { 'circle', 'Circle' } })
        ly = slider(x, ly, 'Size', 'bare_size', MM.size(), MM.SMALLEST, MM.largest())
        ly = slider(x, ly, 'Opacity', 'bare_opacity', MM.opacity(), 40, 100)
        ly = G.section(dl, x, ly + S(8), col, 'BORDER', G.CP.pen)
        ly = chips(x, ly, 'Style', 'bare_border', MM.BORDERS)
        if cfg.bare_border ~= 'none' then
            ly = colors(x, ly)
            ly = slider(x, ly, 'Thickness', 'bare_border_w', cfg.bare_border_w or 3, MM.THINNEST, MM.WIDEST, '%.0f px', 1)
            ly = slider(x, ly, 'Opacity', 'bare_border_alpha', cfg.bare_border_alpha or 100, 10, 100)
        end
        ly = G.section(dl, x, ly + S(8), col, 'WHILE YOU MOVE', G.CP.eye)
        ly = switch(x, ly, 'Fade it while I move', 'bare_fade')
        st.show_fade = nil
        if cfg.bare_fade then
            local held
            ly, held = slider(x, ly, 'Fades to', 'bare_move_alpha', cfg.bare_move_alpha or 40, 10, 100)
            st.show_fade = held or nil -- (seen as it's set)
            ly = switch(x, ly, 'Let clicks and camera drags through it then', 'bare_move_pass')
        end

        -- right: how it behaves
        local rx, ry = x + col + S(24), y
        if one then rx, ry = x, ly + S(8) end
        ry = G.section(dl, rx, ry, col, 'THE MAP', G.CP.compass)
        local turn = G.chips(dl, '##vm_bare_turn', rx + S(LBL), ry + S(ROW) / 2, cw, { { 'north', 'Keep north up' }, { 'me', 'Turn with me' } },
            cfg.bare_turn and 'me' or 'north')
        kit.label(dl, rx, ry, 'Rotation')
        if turn ~= nil then cfg.bare_turn = turn == 'me' changed = true end
        ry = ry + S(ROW)
        ry = switch(rx, ry, 'Lock the minimap', 'bare_lock')
        ry = kit.small(dl, rx + S(38), ry, 'It stays on you, and only Shift + drag moves it (Shift + wheel sizes it).', col - S(38))
        ry = switch(rx, ry + S(2), 'Hide it while the main viewer is open', 'bare_hide')
        ry = G.section(dl, rx, ry + S(8), col, 'AROUND THE MAP', G.CP.layers)
        ry = chips(rx, ry, 'Status bar', 'bare_bar', SHOWN)
        ry = kit.small(dl, rx, ry, 'Your square (or the pointer\'s), find me, zoom and Maximize Map, under the map.', col) + S(4)
        ry = chips(rx, ry, 'Map buttons', 'bare_floors', SHOWN)
        ry = kit.small(dl, rx, ry, 'A button for each of the zone\'s maps, over it, where a zone has more than one.', col)
        ry = G.section(dl, rx, ry + S(8), col, 'KEY AND CONTROLLER', G.CP.gamepad)
        local moved
        ry, moved = kit.key_row(dl, rx, ry, col, 'bare', 'bare_key', 'The minimap')
        changed = changed or moved
        ry = kit.small(dl, rx, ry + S(2), 'Only while the chat line is closed. /vmap mini opens it too. The controller is left to the game while it is up.', col)

        local by = math.max(ly, ry) + S(10)
        by = kit.small(dl, x, by, 'The theme, the maps\' quality and what is on the map (pins, party, names, ways out) are the Main Viewer\'s, for both.', w)
        return by, changed
    end

    return MM
end
