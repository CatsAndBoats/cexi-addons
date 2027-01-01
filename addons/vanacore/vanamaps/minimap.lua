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
    -- its size: a percentage of the largest it goes, 614 pixels square, whatever the screen's
    MM.SMALLEST, MM.LARGEST, MM.FULL = 15, 100, 614

    -- the widest it can be drawn on this screen, with its strips, in pixels; and the size setting that comes to
    function MM.room()
        local sw, sh = vana.ui.screen()
        local at, kept = MM.bar_at(), MM.bar_kept()
        return math.min(sw - ((at == 'left' or at == 'right') and kept or 0), sh - MM.strip_room() * 2 - 8)
    end
    function MM.largest()
        return math.max(MM.SMALLEST, math.min(MM.LARGEST, math.floor(MM.room() / MM.FULL * 100 / 5) * 5))
    end
    -- the setting as it's drawn here (one made on a larger screen is kept, and held to this one)
    function MM.size() return math.max(MM.SMALLEST, math.min(MM.largest(), cfg.bare_size or 40)) end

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

    -- The soft edge: how far in from its edge it starts (a share of the way to the middle), and how much of the map is
    -- there at a place `t` of that way in (0 its edge, 1 and on all of it).
    local RINGS = 6
    function MM.soft() return cfg.bare_soft == true end
    local function soft_width() return math.max(0.05, math.min(1, (tonumber(cfg.bare_soft_w) or 35) / 100)) end
    local function shown(t) t = math.max(0, math.min(1, t)) return t * t * (3 - 2 * t) end
    -- how much of something at a place on the screen is there: what sits on the map goes with the map under it
    function MM.edge(r, sx, sy)
        if not MM.soft() then return 1 end
        local dx, dy, half = math.abs(sx - r.x - r.w / 2), math.abs(sy - r.y - r.h / 2), r.w / 2
        local far = round_map() and math.sqrt(dx * dx + dy * dy) or math.max(dx, dy)
        return shown((1 - far / half) / soft_width())
    end

    -- what of a shape is inside the picture (its corners' uv from 0 to 1), each corner { p, uv, a }
    local function cut_uv(pts, axis, bound, sign)
        local out = {}
        for i = 1, #pts do
            local a, b = pts[i], pts[i % #pts + 1]
            local d0, d1 = (a.uv[axis] - bound) * sign, (b.uv[axis] - bound) * sign
            if d0 >= 0 then out[#out + 1] = a end
            if (d0 >= 0) ~= (d1 >= 0) then
                local k = d0 / (d0 - d1)
                local function mid(p, q) return { p[1] + (q[1] - p[1]) * k, p[2] + (q[2] - p[2]) * k } end
                local uv = mid(a.uv, b.uv)
                uv[axis] = bound
                out[#out + 1] = { p = mid(a.p, b.p), uv = uv, a = a.a + (b.a - a.a) * k }
            end
        end
        return out
    end
    -- The minimap's shape with its soft edge, in a colour or (with `tex`) the map's picture: rings from its edge in, each
    -- corner as strong as the map is there, and the middle whole. (cx, cy), z and angle as for MM.picture.
    local function soft_shape(dl, tex, r, color, alpha, cx, cy, z, angle)
        local xs, ys, n = outline(r.w)
        local every, width = round_map() and 2 or 1, soft_width()
        local x0, y0, half = r.x + r.w / 2, r.y + r.h / 2, r.w / 2
        local c, s = math.cos(angle or 0), math.sin(angle or 0)
        local white, inside = nil, true
        if not tex then
            local u, v = imgui.GetFontTexUvWhitePixel()
            white = type(u) == 'table' and { u[1] or u.x, u[2] or u.y } or { u, v }
        end
        local rows = {}
        for k = 0, RINGS do
            local t = k / RINGS
            -- (a colour goes under the picture: it thins sooner, or the two together make a dark ring)
            local scale, a = 1 - width * t, alpha * shown(t) ^ (tex and 1 or 4)
            local row, col = {}, u32(color, a)
            for i = 1, n, every do
                local ox, oy = xs[i] * scale, ys[i] * scale
                local uv = white
                if tex then
                    uv = { (cx + (ox * c + oy * s) / z) / SIZE, (cy + (oy * c - ox * s) / z) / SIZE }
                    if uv[1] < 0 or uv[1] > 1 or uv[2] < 0 or uv[2] > 1 then inside = false end
                end
                row[#row + 1] = { p = { x0 + ox, y0 + oy }, uv = uv, a = a, col = col }
            end
            rows[k] = row
        end
        local function fill(pts)
            if not inside then
                pts = cut_uv(cut_uv(cut_uv(cut_uv(pts, 1, 0, 1), 1, 1, -1), 2, 0, 1), 2, 1, -1)
            end
            local m = #pts
            if m < 3 then return end
            dl:PrimReserve((m - 2) * 3, (m - 2) * 3)
            for i = 2, m - 1 do
                for _, q in ipairs({ pts[1], pts[i], pts[i + 1] }) do dl:PrimVtx(q.p, q.uv, q.col or u32(color, q.a)) end
            end
        end
        if tex then dl:PushTexture(tex) end
        local ok, err = pcall(function ()
            local m = #rows[0]
            for k = 0, RINGS - 1 do
                local out, inn = rows[k], rows[k + 1]
                for i = 1, m do
                    local j = i % m + 1
                    fill({ out[i], out[j], inn[j], inn[i] })
                end
            end
            if width < 1 then fill(rows[RINGS]) end
        end)
        if tex then dl:PopTexture() end
        if not ok then error(err, 0) end
    end

    -- The map's picture on the minimap at `r`: (cx, cy) of the map at its middle, `z` pixels to a map unit, turned by
    -- `angle`. The shape is cut to the map, in the map's own measure, and drawn as a fan of triangles.
    function MM.picture(dl, tex, r, cx, cy, z, angle, alpha)
        if MM.soft() then soft_shape(dl, tex, r, '#FFFFFF', alpha or 1, cx, cy, z, angle) return end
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

    -- a ring along its edge, `inset` in from it (and `down` from where it is, for the shadow)
    local function rim(dl, r, inset, thick, color, down)
        down = down or 0
        if round_map() then
            dl:AddCircle({ r.x + r.w / 2, r.y + r.h / 2 + down }, r.w / 2 - inset, color, 96, thick)
        else
            dl:AddRect({ r.x + inset, r.y + inset + down }, { r.x + r.w - inset, r.y + r.h - inset + down }, color, math.max(0, MM.radius(r.w) - inset), 15, thick)
        end
    end
    -- a colour going out to nothing, from `from` in from its edge to `reach` past it: rings side by side
    local function halo(dl, r, from, reach, color, strength, down)
        local span = from + reach
        local n = math.max(6, math.min(28, math.floor(span / 1.5 + 0.5)))
        local step = span / n
        for k = 0, n - 1 do
            local out = -from + (k + 0.5) * step
            local a = strength * (1 - math.max(0, out) / reach) ^ 2
            if a > 0.004 then rim(dl, r, -out, step, u32(color, a), down) end
        end
    end

    -- What goes round it, each on its own switch: a line along its edge, a drop shadow, and a glow.
    MM.THINNEST, MM.WIDEST = 1, 12
    MM.GLOW_LEAST, MM.GLOW_MOST = 4, 40
    local SHADOW = { reach = 12, down = 4 }
    local function held_to(v, lo, hi, plain) return math.max(lo, math.min(hi, tonumber(v) or plain)) end
    local function line_width() return S(held_to(cfg.bare_border_w, MM.THINNEST, MM.WIDEST, 3)) end
    local function glow_size() return S(held_to(cfg.bare_glow_size, MM.GLOW_LEAST, MM.GLOW_MOST, 12)) end
    -- a colour of the player's own, or the theme's
    local function theme_color(field)
        if field == 'arrow_color' or field == 'bare_arrow_color' then return P.cyan end
        if field == 'bare_north_color' or field == 'bare_pos_color' then return P.text end
        if field == 'bare_pos_bg_color' then return P.bg end
        return field == 'bare_ground_color' and P.well or mix(P.accent, P.text, 0.2)
    end
    local function own_color(field)
        local own = cfg[field]
        return type(own) == 'string' and own:match('^#%x%x%x%x%x%x$') or theme_color(field)
    end
    -- the compass: none, N, or all four (bare_letters 'off', 'n' or 'all'), whichever way the map turns
    local LETTER = 21
    local POINTS = { { 'N', 0, -1 }, { 'E', 1, 0 }, { 'S', 0, 1 }, { 'W', -1, 0 } }
    local function lettered() return cfg.bare_letters ~= 'off' end
    local function letter_scale() return held_to(cfg.bare_letter_size, 50, 250, 100) / 100 end
    -- how far a letter and its shadow reach from the map's edge
    local function letter_reach() return S(6 + 11 * letter_scale()) end
    -- the room over or under the map for its status bar, and the gap between (it stays clear of the compass letters)
    function MM.strip_room()
        local gap = lettered() and letter_reach() or S(4)
        return math.floor(S(36) + gap), gap
    end
    -- The status bar: which side of the map it's on, how thick it is there, and the room kept for it between the map and
    -- the screen's edge. Only one that's always shown keeps any: one that comes with the pointer lies over the map's
    -- edge where there's no room past it.
    local SIDES = { bottom = true, top = true, left = true, right = true }
    local BAR, COLUMN = 32, 42 -- (lying, and standing at a side)
    function MM.bar_at() return SIDES[cfg.bare_bar_at] and cfg.bare_bar_at or 'bottom' end
    function MM.bar_kept()
        if cfg.bare_bar ~= 'always' then return 0 end
        local at, room, gap = MM.bar_at(), MM.strip_room()
        return (at == 'left' or at == 'right') and math.floor(S(COLUMN + 4) + gap) + 4 or room + 4
    end
    -- Its fonts: the addon's own two, those in VanaCore's fonts folder ('vanacore:<file>'), and the ones Windows comes with
    -- that suit it ('windows:<file>'), as far as they are on this PC. Only the one picked is loaded.
    local WINDOWS = {
        { 'ariblk.ttf', 'Arial Black' }, { 'bahnschrift.ttf', 'Bahnschrift' }, { 'ANTQUAB.TTF', 'Book Antiqua Bold' }, { 'comicbd.ttf', 'Comic Sans Bold' },
        { 'constanb.ttf', 'Constantia Bold' }, { 'framd.ttf', 'Franklin Gothic' }, { 'Gabriola.ttf', 'Gabriola' }, { 'GARABD.TTF', 'Garamond Bold' },
        { 'georgiab.ttf', 'Georgia Bold' }, { 'impact.ttf', 'Impact' }, { 'palab.ttf', 'Palatino Bold' }, { 'seguibl.ttf', 'Segoe UI Black' },
        { 'timesbd.ttf', 'Times New Roman Bold' }, { 'trebucbd.ttf', 'Trebuchet Bold' }, { 'verdanab.ttf', 'Verdana Bold' },
    }
    local OWN = { rajdhani = 'Rajdhani-Bold.ttf', inter = 'Inter-Bold.ttf' }
    local loaded = {}
    local function font_path(id)
        if OWN[id] then return vana.paths.addon .. '\\fonts\\' .. OWN[id] end
        local from, file = tostring(id):match('^(%a+):([^\\/:]+)$')
        if from == 'vanacore' then return vana.paths.install .. '\\fonts\\' .. file end
        if from == 'windows' then return (os.getenv('WINDIR') or 'C:\\Windows') .. '\\Fonts\\' .. file end
        return nil
    end
    function MM.letter_font(id)
        -- (on a Japanese client the window's faces are all the Japanese font: the addon's own two are loaded for these)
        if OWN[id] and not F.japanese_font then return id == 'inter' and F.bold or F.dispb end
        if loaded[id or ''] == nil then
            local path = font_path(id)
            local ok, font = false, nil
            if path and vana.fs.exists(path) then ok, font = pcall(imgui.AddFontFromFileTTF, path, 24) end
            loaded[id or ''] = ok and font or false
        end
        return loaded[id or ''] or F.dispb or F.bold -- (a font that's gone: the plain one)
    end
    -- what there is to pick from (looked for again each time the settings come up)
    local function letter_fonts()
        local now = U.clock()
        if MM.faces and now - MM.faces_seen < 1 then MM.faces_seen = now return MM.faces end
        local out = { { id = 'rajdhani', name = 'Rajdhani' }, { id = 'inter', name = 'Inter' } }
        local ok, files = pcall(vana.fs.list, vana.paths.install .. '\\fonts', '.*', 'files')
        for _, file in ipairs(ok and files or {}) do
            local name, kind = file:match('^(.+)%.(%a+)$')
            kind = kind and kind:lower()
            if (kind == 'ttf' or kind == 'otf') and not name:lower():find('symbol') and not name:lower():find('icon') then
                out[#out + 1] = { id = 'vanacore:' .. file, name = (name:gsub('[-_]', ' ')) }
            end
        end
        for _, w in ipairs(WINDOWS) do
            if vana.fs.exists(font_path('windows:' .. w[1])) then out[#out + 1] = { id = 'windows:' .. w[1], name = w[2] } end
        end
        MM.faces, MM.faces_seen = out, now
        return out
    end
    -- how far past the map they reach
    local function edge_reach()
        return math.max(S(2), lettered() and letter_reach() or 0, cfg.bare_glow and glow_size() or 0, cfg.bare_shadow and S(SHADOW.reach + SHADOW.down) or 0)
    end

    -- your arrow on this map or the window's: its colour, and how big it is (1 as it comes)
    function MM.arrow(bare)
        local pre = bare and 'bare_' or ''
        return own_color(pre .. 'arrow_color'), held_to(cfg[pre .. 'arrow_size'], 50, 250, 100) / 100
    end

    -- behind the picture: its shadow, and its background, where the map's outside (or its torn edge) shows
    function MM.backdrop(dl, r)
        if cfg.bare_shadow then halo(dl, r, S(SHADOW.down), S(SHADOW.reach), '#000000', 0.5, S(SHADOW.down)) end
        if cfg.bare_ground == false then return end
        local color, alpha = own_color('bare_ground_color'), held_to(cfg.bare_ground_alpha, 10, 100, 80) / 100
        if MM.soft() then soft_shape(dl, nil, r, color, alpha)
        else dl:AddRectFilled({ r.x, r.y }, { r.x + r.w, r.y + r.h }, u32(color, alpha), MM.radius(r.w)) end
    end

    -- a compass letter with its middle at (x, y): no plate under it, a heavy soft shadow instead, so it reads over anything
    local SHADE = { { 4, 0.07, 16 }, { 3, 0.12, 12 }, { 2, 0.22, 12 }, { 1, 0.55, 8 } }
    local function letter(dl, x, y, char, color)
        local font, size = MM.letter_font(cfg.bare_letter_font), LETTER * letter_scale()
        -- (centred by the letter itself: fonts leave different room over and under their capitals)
        local x0, y0
        local ok = pcall(function ()
            local glyph = font:GetFontBaked(S(size)):FindGlyph(char:byte())
            x0, y0 = (glyph.X0 + glyph.X1) / 2, (glyph.Y0 + glyph.Y1) / 2
        end)
        if not ok or x0 == nil or y0 == nil then
            local w, h = U.measure(char, font, size)
            x0, y0 = w / 2, h / 2
        end
        x, y = math.floor(x - x0 + 0.5), math.floor(y - y0 + 0.5)
        local spread = math.max(0.75, math.min(1.6, letter_scale()))
        for _, ring in ipairs(SHADE) do
            local far = math.max(1, S(ring[1]) * spread)
            for i = 0, ring[3] - 1 do
                local a = i / ring[3] * math.pi * 2
                U.text(dl, x + math.cos(a) * far, y + S(1) + math.sin(a) * far, char, '#000000', font, size, ring[2])
            end
        end
        U.text(dl, x, y, char, color, font, size)
    end

    -- Its glow, its line and its compass letters: over everything on the map. The line's outer edge is a hair past
    -- the map's own, so none of the map shows outside it.
    function MM.frame(dl, r, angle, turning)
        local color = own_color('bare_border_color')
        local glow = own_color('bare_glow_color')
        if cfg.bare_glow then halo(dl, r, 0, glow_size(), glow, 0.6 * held_to(cfg.bare_glow_alpha, 10, 100, 100) / 100) end
        if cfg.bare_line then
            local inner = line_width()
            rim(dl, r, (inner - 1) / 2, inner + 1, u32(color, held_to(cfg.bare_border_alpha, 10, 100, 100) / 100))
        elseif (cfg.bare_shape ~= 'square' or turning) and not MM.soft() then
            rim(dl, r, 0, S(1.5), u32(cfg.bare_glow and glow or '#000000', 0.45)) -- (a cut or turned picture's own edge is rough)
        end
        if not lettered() then return end
        -- (on its edge; on a soft one a little in from it, where the map is still seen)
        local half = r.w / 2 * (MM.soft() and 1 - 0.3 * soft_width() or 1)
        local s, c = math.sin(angle), math.cos(angle)
        local sw, sh = vana.ui.screen()
        local keep = S(10) * letter_scale()
        for i, pt in ipairs(POINTS) do
            if i == 1 or cfg.bare_letters == 'all' then
                local dx, dy = pt[2] * c - pt[3] * s, pt[2] * s + pt[3] * c
                local reach = round_map() and half or half / math.max(math.abs(dx), math.abs(dy))
                local lx, ly = r.x + r.w / 2 + dx * reach, r.y + r.h / 2 + dy * reach
                letter(dl, math.max(keep, math.min(sw - keep, lx)), math.max(keep, math.min(sh - keep, ly)), pt[1],
                    i == 1 and own_color('bare_north_color') or P.text)
            end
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
    -- Your position: your square, in one of eight places round its edge
    ---------------------------------------------------------------------------

    -- each place: how far across and down it is (0 the left or top, 1 the right or bottom), and its name
    MM.PLACES = {
        tl = { 0, 0, 'Top left' }, t = { 0.5, 0, 'Top' }, tr = { 1, 0, 'Top right' },
        l = { 0, 0.5, 'Left' }, r = { 1, 0.5, 'Right' },
        bl = { 0, 1, 'Bottom left' }, b = { 0.5, 1, 'Bottom' }, br = { 1, 1, 'Bottom right' },
    }
    local GRID = { 'tl', 't', 'tr', 'l', false, 'r', 'bl', 'b', 'br' } -- (as the settings lay them out; its middle is you)
    local POS_SIZE = 16
    local function pos_place() return MM.PLACES[cfg.bare_pos_at] and cfg.bare_pos_at or 'br' end
    local function pos_scale() return held_to(cfg.bare_pos_size, 50, 250, 100) / 100 end

    -- what it says: your square, as <pos> gives it; nil where the map has none
    local function pos_text()
        local me = C.me
        if not me.ok then return nil end
        local f = DATA.zones[me.zone] and DATA.floor(me.zone, me.floor)
        local sq = f and DATA.grid(f, me.x, me.y)
        return sq and sq ~= '?-?' and sq or nil
    end

    -- where the letters themselves are, from where the text is drawn (left, top, right, bottom), `px` pixels high: fonts
    -- leave different room round their letters, and the box is as far from them on every side whichever it is. A small
    -- letter's own measures take in a pixel it barely touches, so its edges come from a big one's.
    local BIG = 128
    local function pos_ink(text, font, px)
        local x0, y0, x1, y1
        local ok = pcall(function ()
            local baked, big, x = font:GetFontBaked(px), font:GetFontBaked(BIG), 0
            local k = px / big.Size
            for i = 1, #text do
                local g = big:FindGlyph(text:byte(i))
                if g.X1 > g.X0 then
                    local top, bottom = baked.Ascent + (g.Y0 - big.Ascent) * k, baked.Ascent + (g.Y1 - big.Ascent) * k
                    x0, y0 = math.min(x0 or math.huge, x + g.X0 * k), math.min(y0 or math.huge, top)
                    x1, y1 = math.max(x1 or -math.huge, x + g.X1 * k), math.max(y1 or -math.huge, bottom)
                end
                x = x + baked:FindGlyph(text:byte(i)).AdvanceX
            end
        end)
        if not ok or x0 == nil then
            local w, h = U.measure(text, font, px / U.scale())
            return 0, 0, math.ceil(w), math.ceil(h)
        end
        return math.floor(x0 + 0.5), math.floor(y0 + 0.5), math.floor(x1 + 0.5), math.floor(y1 + 0.5)
    end
    MM.ink = pos_ink -- (the floors' pills are measured the same way: canvas.lua)
    -- Its box, in the screen's own pixels: a line round it, then the same room on every side of the letters (bare_pos_pad,
    -- which grows with them, so it looks the same at any size). Its corners (bare_pos_shape) are 'rounded', 'pill' or
    -- 'square'; where there's too little room for a corner to clear the letters, a rounded one is made tighter, and a
    -- pill's ends go further out.
    local POS_LINE, POS_ROUND = 1, 6
    local function pos_box(text, font, scale)
        local px = math.max(6, math.floor(S(POS_SIZE) * scale + 0.5)) -- (whole pixels: the letters are drawn as they were made)
        local x0, y0, x1, y1 = pos_ink(text, font, px)
        local pad = POS_LINE + math.floor(S(held_to(cfg.bare_pos_pad, 0, 12, 3)) * scale + 0.5)
        local h = y1 - y0 + pad * 2
        -- how far in the letters have to start for their corners to clear a corner this round
        local function clear(round)
            if round <= pad then return 0 end
            return round - math.sqrt((round - math.min(pad, POS_LINE + 1)) ^ 2 - (round - pad) ^ 2)
        end
        local round, side = 0, pad
        if cfg.bare_pos_shape == 'pill' then
            round = h / 2
            side = math.max(pad, math.ceil(clear(round)))
        elseif cfg.bare_pos_shape ~= 'square' then
            round = math.min(S(POS_ROUND) * scale, h / 2)
            while clear(round) > pad do round = round - 0.5 end
        end
        -- (a 7 at the end only reaches the right with its top, and the room beside its stem looks like more padding: the
        -- edge comes in a tenth of its height, as far as its tip still clears the line and the corner)
        if text:sub(-1) == '7' then
            local tuck = math.min(math.floor((y1 - y0) * 0.1 + 0.5), pad - POS_LINE - 1, side - math.ceil(clear(round)))
            x1 = x1 - math.max(0, tuck)
        end
        return { size = px / U.scale(), w = x1 - x0 + side * 2, h = h, round = round, dx = side - x0, dy = pad - y0 }
    end

    -- whether a place on the screen is on it, `inset` in from its edge (a rounded one's corners too)
    local function within(r, px, py, inset)
        if round_map() then return MM.inside(r, px, py, inset) end
        if px < r.x + inset or px > r.x + r.w - inset or py < r.y + inset or py > r.y + r.h - inset then return false end
        local rad = MM.radius(r.w)
        if rad <= inset then return true end
        local cx = math.max(r.x + rad, math.min(r.x + r.w - rad, px))
        local cy = math.max(r.y + rad, math.min(r.y + r.h - rad, py))
        return (px - cx) ^ 2 + (py - cy) ^ 2 <= (rad - inset) ^ 2
    end

    -- Drawn over the map and its frame, at `r`: in its place, moved in until it's all on the map (a round one's, or a
    -- rounded one's corners), clear of the compass letters, and made smaller where the map is too narrow for it.
    function MM.position(dl, r)
        if not cfg.bare_pos then return end
        local text = pos_text()
        if text == nil then return end
        local font = MM.letter_font(cfg.bare_pos_font)
        local place = MM.PLACES[pos_place()]
        local ax, ay = place[1], place[2]
        -- how far in from each edge (left, top, right, bottom): the middle of an edge where a compass letter can be is
        -- in past it
        local margin = S(8)
        local inset = { margin, margin, margin, margin }
        if lettered() and (ax == 0.5) ~= (ay == 0.5) and (pos_place() == 't' or cfg.bare_letters == 'all' or cfg.bare_turn) then
            local side = ax == 0 and 1 or ay == 0 and 2 or ax == 1 and 3 or 4
            inset[side] = inset[side] + letter_reach() + (MM.soft() and r.w / 2 * 0.3 * soft_width() or 0)
        end
        local room_w, room_h = r.w - inset[1] - inset[3], r.h - inset[2] - inset[4]

        local k = pos_scale()
        local box = pos_box(text, font, k)
        if box.w > room_w and room_w > S(20) then
            box = pos_box(text, font, math.max(0.3, k * room_w / box.w))
        end
        local bw, bh = box.w, box.h
        local bx = r.x + inset[1] + ax * (room_w - bw)
        local by = r.y + inset[2] + ay * (room_h - bh)
        -- (one too big for its room still starts on the map)
        bx = math.max(r.x, math.min(r.x + r.w - bw, bx))
        by = math.max(r.y, math.min(r.y + r.h - bh, by))
        if cfg.bare_shape ~= 'square' then
            -- toward its middle, as little as fits it
            local tx, ty, keep = r.x + (r.w - bw) / 2, r.y + (r.h - bh) / 2, S(4)
            local function fits(f)
                local x0, y0 = bx + (tx - bx) * f, by + (ty - by) * f
                return within(r, x0, y0, keep) and within(r, x0 + bw, y0, keep) and within(r, x0, y0 + bh, keep) and within(r, x0 + bw, y0 + bh, keep)
            end
            if not fits(0) then
                local lo, hi = 0, 1
                for _ = 1, 12 do
                    local mid = (lo + hi) / 2
                    if fits(mid) then hi = mid else lo = mid end
                end
                bx, by = bx + (tx - bx) * hi, by + (ty - by) * hi
            end
        end
        -- its anchor offset (bare_pos_off): from there (0) out to its corner or side of the map's square (100), past the
        -- margin, the compass letters and a round map's edge
        local out = held_to(cfg.bare_pos_off, 0, 100, 0) / 100
        if out > 0 then
            local ox, oy = r.x + ax * (r.w - bw), r.y + ay * (r.h - bh)
            bx, by = bx + (ox - bx) * out, by + (oy - by) * out
        end
        bx, by = math.floor(bx + 0.5), math.floor(by + 0.5)

        local plate = cfg.bare_pos_bg ~= false
        if plate then
            local bg, a = own_color('bare_pos_bg_color'), held_to(cfg.bare_pos_bg_alpha, 10, 100, 75) / 100
            dl:AddRectFilled({ bx, by }, { bx + bw, by + bh }, u32(bg, a), box.round)
            dl:AddRect({ bx, by }, { bx + bw, by + bh }, u32(mix(bg, '#FFFFFF', 0.18), a * 0.8), box.round, 15, POS_LINE)
        end
        local tx, ty, size = bx + box.dx, by + box.dy, box.size
        if not plate then -- (no plate under it: a soft dark edge, so it reads over anything)
            local ring = math.max(1, S(1))
            for i = 0, 7 do
                local a = i / 8 * math.pi * 2
                U.text(dl, tx + math.cos(a) * ring, ty + S(0.5) + math.sin(a) * ring, text, '#000000', font, size, 0.45)
            end
        end
        U.text(dl, tx, ty, text, own_color('bare_pos_color'), font, size)
    end

    ---------------------------------------------------------------------------
    -- On the screen
    ---------------------------------------------------------------------------

    -- A square, so many pixels across (MM.size), where it was last put; the floors on it and the status bar beside it,
    -- each off, shown while the pointer is here, or always.
    function MM.draw(t, dt)
        local sw, sh = vana.ui.screen()
        local _, gap = MM.strip_room()
        local zone = DATA.zones[st.zone or -1]
        -- (the floors: a line of small pills, or past six a drop-down, on the map at its top, under N: they need no
        -- room over it)
        local many = zone and #zone.floors > 6
        local fh = math.floor(many and S(30) or C.CV.pill_h())
        local side = math.floor(math.min(MM.room(), MM.FULL * MM.size() / 100))
        local at, kept = MM.bar_at(), MM.bar_kept()
        local x0, x1 = at == 'left' and kept or 0, sw - side - (at == 'right' and kept or 0)
        local y0, y1 = at == 'top' and kept or 0, sh - side - (at == 'bottom' and kept or 0)
        local x = math.floor(math.max(x0, math.min(x1, sw * (cfg.bare_x or 0.5) - side / 2)))
        local y = math.floor(math.max(y0, math.min(y1, sh * (cfg.bare_y or 0.5) - side / 2)))
        -- (how far its middle goes: a drag past the screen's edge doesn't have to be undone first)
        MM.lim = { x0 = (x0 + side / 2) / sw, x1 = (x1 + side / 2) / sw, y0 = (y0 + side / 2) / sh, y1 = (y1 + side / 2) / sh }

        -- the strips, all of each on the screen. The bar is as long as the map's side, or by a round map (or one smaller
        -- than it is) its own length, on the side's middle.
        local strips = {}
        local function place(sx, sy, width, height)
            return { math.floor(math.max(0, math.min(sw - width, sx))), math.floor(math.max(0, math.min(sh - height, sy))), width, height }
        end
        if cfg.bare_bar ~= 'off' then
            local upright = at == 'left' or at == 'right'
            local least = S(upright and C.CV.COLUMN_H or round_map() and 236 or 228)
            local long, thick = round_map() and least or math.max(side, least), S(upright and COLUMN or BAR)
            local along, past = (side - long) / 2, (at == 'bottom' or at == 'right') and side + gap or -gap - thick
            strips.bar = upright and place(x + past, y + along, thick, long) or place(x + along, y + past, long, thick)
        end
        if cfg.bare_floors ~= 'off' and zone and #zone.floors > 1 then
            -- in from the top: past N (where north is up), and on a round map as far as its width there fits them
            local fw = C.CV.floor_width()
            local down = S(14)
            if lettered() and not cfg.bare_turn then down = S(10.5) * letter_scale() + S(16) end
            if round_map() then
                local rad, half_w = side / 2, fw / 2 + S(6)
                if half_w < rad then down = math.max(down, rad - math.sqrt(rad * rad - half_w * half_w) + S(2)) end
            end
            -- (and under the bar, where that lies over the map's top)
            if at == 'top' and strips.bar then down = math.max(down, strips.bar[2] + strips.bar[4] + S(4) - y) end
            strips.floors = place(x + (side - fw) / 2, y + down, fw, fh)
        end

        local edge = math.ceil(edge_reach() + S(2)) -- (room for its glow and shadow)
        local wx0, wy0, wx1, wy1 = x, y, x + side, y + side
        for _, s in pairs(strips) do
            wx0, wx1 = math.min(wx0, s[1]), math.max(wx1, s[1] + s[3])
            wy0, wy1 = math.min(wy0, s[2]), math.max(wy1, s[2] + s[4])
        end
        imgui.SetNextWindowPos({ wx0 - edge, wy0 - edge }, U.ALWAYS)
        imgui.SetNextWindowSize({ wx1 - wx0 + edge * 2, wy1 - wy0 + edge * 2 }, U.ALWAYS)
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
                G.begun()
                local dl = imgui.GetWindowDrawList()
                C.CV.draw(dl, x, y, side, side, t, dt, true)
                local near = C.CV.ui_alpha(wx0, wy0, wx1 - wx0, wy1 - wy0, dt)
                local seen = {} -- (the map leaves the pointer to those lying on it while they're seen)
                local function bar(name, mode, body, bare_strip)
                    local s = strips[name]
                    local a = mode == 'always' and 1 or near
                    MM.strips[name] = s and a or 0
                    if s == nil or a <= 0.03 then return end
                    seen[#seen + 1] = s
                    U.set_window_alpha(alpha * a)
                    if not bare_strip then
                        -- (a press on its ground isn't one on the map under it; its buttons lie over this)
                        imgui.SetCursorScreenPos({ s[1], s[2] })
                        imgui.SetNextItemAllowOverlap()
                        imgui.InvisibleButton('##vm_strip_' .. name, { s[3], s[4] })
                        dl:AddRectFilled({ s[1], s[2] }, { s[1] + s[3], s[2] + s[4] }, u32(P.bg, 0.9), S(10))
                        dl:AddRect({ s[1], s[2] }, { s[1] + s[3], s[2] + s[4] }, u32(P.line, 0.9), S(10), 15, 1)
                    end
                    body(s[1], s[2], s[3], s[4])
                    U.set_window_alpha(alpha)
                end
                -- (the floors' pills are on nothing: each has its own ground)
                bar('floors', cfg.bare_floors, function (bx, by, _, bh) C.CV.floor_control(dl, bx, by + bh / 2) end, true)
                bar('bar', cfg.bare_bar, function (bx, by, bw, bh)
                    if at == 'left' or at == 'right' then C.CV.toolbar_upright(dl, bx, by + S(6), bw, bh - S(12))
                    else C.CV.toolbar(dl, bx + S(6), by + S(2), bw - S(12), bh - S(4)) end
                end)
                C.CV.bare_floats(seen)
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
    local BAR_AT = { { 'bottom', 'Bottom' }, { 'top', 'Top' }, { 'left', 'Left' }, { 'right', 'Right' } }

    -- a colour's row (both pages): the theme's, the pins' eight, or any other. Returns the next row, and whether it changed.
    function MM.color_row(dl, px, py, cw, kit, field, name)
        local LBL, ROW, changed = kit.LBL, kit.ROW, false
        kit.label(dl, px, py, name or 'Colour')
        local dot, cy = math.min(S(26), cw / 10), py + S(ROW) / 2
        local now = cfg[field]
        for i = 0, #C.K.COLORS do
            local id = i == 0 and 'theme' or C.K.COLORS[i]
            local dx = px + S(LBL) + dot * (i + 0.5)
            imgui.SetCursorScreenPos({ dx - dot / 2, cy - S(10) })
            local tapped, over, hv = U.hit('##vm_' .. field .. i, dot, S(20), S(10))
            dl:AddCircleFilled({ dx, cy }, S(6.5) + S(1) * hv, u32(i == 0 and theme_color(field) or id), 24)
            local dark = field == 'bare_ground_color' or field == 'bare_pos_bg_color'
            if i == 0 then G.icon(dl, dx, cy, G.CP.palette or G.CP.sliders, dark and P.text or P.ink, T.tiny - 2) end
            if now == id then dl:AddCircle({ dx, cy }, S(9), u32(P.text), 28, S(1.5)) end
            if over then G.tip(i == 0 and 'The theme\'s' or C.K.COLOR_NAMES[i]) end
            if tapped then cfg[field] = id changed = true end
        end
        -- any other: ImGui's own picker (no inputs, no label)
        imgui.SetCursorScreenPos({ px + S(LBL) + dot * 9 + S(2), cy - S(9.5) })
        local rgb = U.rgba(own_color(field))
        local picked = { rgb[1], rgb[2], rgb[3] }
        imgui.PushStyleVar(11, { S(3), S(3) })
        local ok, edited = pcall(U.with_font, F.text, T.small, imgui.ColorEdit3, '##vm_' .. field .. '_any', picked, 32 + 128)
        imgui.PopStyleVar(1)
        if ok and edited then
            local function b(c) return math.floor(math.max(0, math.min(1, c)) * 255 + 0.5) end
            cfg[field] = string.format('#%02X%02X%02X', b(picked[1]), b(picked[2]), b(picked[3]))
            MM.unsaved = true -- (saved when the picker is let go, not at each step of a drag)
        end
        if MM.unsaved and not imgui.IsMouseDown(0) then MM.unsaved, changed = nil, true end
        return py + S(ROW), changed
    end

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
        local function colors(px, py, field, name)
            local ny, edited = MM.color_row(dl, px, py, cw, kit, field, name)
            changed = changed or edited
            return ny
        end
        local function switch(px, py, text, field)
            local v = G.switch(dl, '##vm_' .. field, px, py + S(ROW) / 2, text, cfg[field] == true)
            if v ~= (cfg[field] == true) then cfg[field] = v changed = true end
            return py + S(ROW)
        end
        -- where your position goes: the eight places round the minimap's edge, laid out as they are on it
        local function places(px, py)
            local cell, gap = S(16), S(4)
            local span = cell * 3 + gap * 2
            local gx, gy = px + S(LBL), py + S(6)
            kit.label(dl, px, gy + span / 2 - S(ROW) / 2, 'Where')
            local now = pos_place()
            dl:AddRectFilled({ gx - S(4), gy - S(4) }, { gx + span + S(4), gy + span + S(4) }, u32(P.well), S(7))
            dl:AddRect({ gx - S(4), gy - S(4) }, { gx + span + S(4), gy + span + S(4) }, u32(P.line), S(7), 15, 1)
            for i, id in ipairs(GRID) do
                local cx, cy = gx + ((i - 1) % 3) * (cell + gap), gy + math.floor((i - 1) / 3) * (cell + gap)
                if not id then
                    G.icon(dl, cx + cell / 2, cy + cell / 2, G.CP.locate, P.faint, T.tiny - 2) -- (you, at its middle)
                else
                    imgui.SetCursorScreenPos({ cx, cy })
                    local tapped, over, hv = U.hit('##vm_pos_at_' .. id, cell, cell, S(4))
                    local on = now == id
                    dl:AddRectFilled({ cx, cy }, { cx + cell, cy + cell }, u32(on and P.accent or P.text, on and 0.8 or 0.07 + 0.13 * hv), S(4))
                    dl:AddRect({ cx, cy }, { cx + cell, cy + cell }, u32(on and P.accent or P.line, 0.95), S(4), 15, 1)
                    if over then G.tip(MM.PLACES[id][3]) end
                    if tapped and not on then cfg.bare_pos_at = id changed = true end
                end
            end
            local nx, cy = gx + span + S(14), gy + span / 2
            U.text_mid(dl, nx, cy, MM.PLACES[now][3], P.dim, F.text, T.small)
            -- beside it, its anchor offset (past the longest place's name, so it doesn't move as the place does); in a
            -- row of its own under it where there's too little room
            local name_w = 0
            for _, p in pairs(MM.PLACES) do name_w = math.max(name_w, (U.measure(p[3], F.text, T.small))) end
            local sx = nx + name_w + S(18)
            local sw = px + S(LBL) + cw - sx
            local value = held_to(cfg.bare_pos_off, 0, 100, 0)
            if sw >= S(110) then
                U.text_mid(dl, sx, cy - S(11), 'Anchor offset', P.faint, F.text, T.tiny)
                local v, moved = G.slider(dl, '##vm_bare_pos_off', sx, cy + S(9), sw, value, 0, 100, '%.0f%%', 5)
                if moved then cfg.bare_pos_off = v changed = true end
                return gy + span + S(10)
            end
            local ny = gy + span + S(10)
            kit.label(dl, px, ny, 'Anchor offset')
            local v, moved = G.slider(dl, '##vm_bare_pos_off', px + S(LBL), ny + S(ROW) / 2, cw, value, 0, 100, '%.0f%%', 5)
            if moved then cfg.bare_pos_off = v changed = true end
            return ny + S(ROW)
        end

        -- the minimap at all: off, there's none, and this page is the switch alone
        local label = 'Enable On-Screen Minimap'
        local use = G.switch(dl, '##vm_bare_enabled', x, y + S(ROW) / 2, label, cfg.bare_enabled == true)
        if use ~= (cfg.bare_enabled == true) then C.use_mini(use) changed = true end
        if cfg.bare_enabled then -- (its controls, beside it)
            U.text_mid(dl, x + S(G.SWITCH_W + 8) + U.measure(label, F.text, T.small) + S(18), y + S(ROW) / 2,
                'Shift + drag moves it  ·  Shift + wheel sizes it', P.dim, F.text, T.small)
        end
        y = y + S(ROW)
        if not cfg.bare_enabled then
            y = kit.small(dl, x + S(38), y, 'Off: no minimap at all. Nothing opens it, the window has no minimize button, and its key ('
                .. kit.key_name('bare_key') .. ') and controller button are the game\'s again, free for another minimap. '
                .. 'The Main Viewer is unchanged. /vmap mini enable turns it back on.', w - S(38), P.dim)
            return y + S(4), changed
        end
        -- left: how it looks (the minimap itself is on the screen while this page is up, and shows it)
        y = y + S(6)
        local ly = G.section(dl, x, y, col, 'LOOK', G.CP.sliders)
        ly = chips(x, ly, 'Shape', 'bare_shape', { { 'square', 'Square' }, { 'rounded', 'Rounded' }, { 'circle', 'Circle' } })
        ly = slider(x, ly, 'Size', 'bare_size', MM.size(), MM.SMALLEST, MM.largest())
        ly = slider(x, ly, 'Opacity', 'bare_opacity', MM.opacity(), 40, 100)
        ly = switch(x, ly, 'Background', 'bare_ground')
        if cfg.bare_ground then
            ly = colors(x, ly, 'bare_ground_color')
            ly = slider(x, ly, 'Opacity', 'bare_ground_alpha', cfg.bare_ground_alpha or 80, 10, 100)
        end
        ly = G.section(dl, x, ly + S(8), col, 'EDGE', G.CP.pen)
        ly = switch(x, ly, 'Edge fade', 'bare_soft')
        if cfg.bare_soft then ly = slider(x, ly, 'Width', 'bare_soft_w', cfg.bare_soft_w or 35, 5, 100) + S(4) end
        ly = switch(x, ly, 'Line border', 'bare_line')
        if cfg.bare_line then
            ly = colors(x, ly, 'bare_border_color')
            ly = slider(x, ly, 'Thickness', 'bare_border_w', cfg.bare_border_w or 3, MM.THINNEST, MM.WIDEST, '%.0f px', 1)
            ly = slider(x, ly, 'Opacity', 'bare_border_alpha', cfg.bare_border_alpha or 100, 10, 100) + S(4)
        end
        ly = switch(x, ly, 'Glow', 'bare_glow')
        if cfg.bare_glow then
            ly = colors(x, ly, 'bare_glow_color')
            ly = slider(x, ly, 'Size', 'bare_glow_size', cfg.bare_glow_size or 12, MM.GLOW_LEAST, MM.GLOW_MOST, '%.0f px', 1)
            ly = slider(x, ly, 'Opacity', 'bare_glow_alpha', cfg.bare_glow_alpha or 100, 10, 100) + S(4)
        end
        ly = switch(x, ly, 'Drop shadow', 'bare_shadow')
        ly = G.section(dl, x, ly + S(8), col, 'COMPASS', G.CP.compass)
        ly = chips(x, ly, 'Letters', 'bare_letters', { { 'off', 'Off' }, { 'n', 'Show N' }, { 'all', 'Show N E S W' } })
        if lettered() then
            kit.label(dl, x, ly, 'Font')
            local face = G.dropdown(dl, '##vm_bare_letter_font', x + S(LBL), ly + S(ROW) / 2, cw, letter_fonts(), cfg.bare_letter_font or 'rajdhani')
            if face ~= (cfg.bare_letter_font or 'rajdhani') then cfg.bare_letter_font = face changed = true end
            ly = slider(x, ly + S(ROW), 'Size', 'bare_letter_size', cfg.bare_letter_size or 100, 50, 250)
            ly = colors(x, ly, 'bare_north_color', 'Colour of N')
        end

        -- right: how it behaves
        local rx, ry = x + col + S(24), y
        if one then rx, ry = x, ly + S(8) end
        ry = G.section(dl, rx, ry, col, 'THE MAP', G.CP.map)
        do -- (the layer buttons and the status bar, off, on hover or always, and its side: their buttons start after the longest name)
            local names = { 'Zone Layer Buttons:', 'Status Bar:', 'Status Bar Side:' }
            local cx = rx + math.max(S(LBL), U.measure(names[1], F.text, T.small) + S(12))
            for i, field in ipairs({ 'bare_floors', 'bare_bar', cfg.bare_bar ~= 'off' and 'bare_bar_at' or nil }) do
                kit.label(dl, rx, ry, names[i])
                local pick, bottom = G.chips(dl, '##vm_' .. field, cx, ry + S(ROW) / 2, rx + col - cx, i == 3 and BAR_AT or SHOWN, i == 3 and MM.bar_at() or cfg[field])
                if pick ~= nil and pick ~= cfg[field] then cfg[field] = pick changed = true end
                ry = math.max(ry + S(ROW), bottom)
            end
        end
        local turn = G.chips(dl, '##vm_bare_turn', rx + S(LBL), ry + S(ROW) / 2, cw, { { 'north', 'Keep north up' }, { 'me', 'Turn with me' },
            { 'camera', 'Turn with camera' } }, cfg.bare_turn and (cfg.bare_turn_by == 'camera' and 'camera' or 'me') or 'north')
        kit.label(dl, rx, ry, 'Rotation')
        if turn ~= nil then
            cfg.bare_turn = turn ~= 'north'
            if cfg.bare_turn then cfg.bare_turn_by = turn end
            changed = true
        end
        ry = ry + S(ROW)
        ry = switch(rx, ry, 'Open on Game Start', 'bare_start')
        ry = switch(rx, ry, 'Hide Minimap when viewing Main Map Viewer', 'bare_hide')
        ry = switch(rx, ry, 'Fade while moving', 'bare_fade')
        st.show_fade = nil
        if cfg.bare_fade then
            local held
            ry, held = slider(rx, ry, 'Fades to', 'bare_move_alpha', cfg.bare_move_alpha or 40, 10, 100)
            st.show_fade = held or nil -- (seen as it's set)
            ry = switch(rx, ry, 'Let clicks and camera drags through it then', 'bare_move_pass')
        end
        -- its key and controller button (only while the chat line is closed; /vmap mini opens it too)
        local moved
        ry, moved = kit.key_row(dl, rx, ry, col, 'bare', 'bare_key', 'Minimap Keybind')
        changed = changed or moved
        -- what is near you, as dots: the kinds are the window's too (its page can keep them off this map: one turned on
        -- here brings them back), the size and opacity the minimap's own
        ry = G.section(dl, rx, ry + S(8), col, 'NEAR ME', G.CP.paw)
        local here = cfg.dots_where ~= 'main'
        for _, d in ipairs({ { 'dots_mobs', 'Monsters' }, { 'dots_npcs', 'NPCs' }, { 'dots_players', 'Other players' } }) do
            local was = here and cfg[d[1]] == true
            local on = G.switch(dl, '##vm_bare_' .. d[1], rx, ry + S(ROW) / 2, d[2], was)
            if on ~= was then
                cfg[d[1]], changed = on, true
                if on and not here then cfg.dots_where = 'both' end
            end
            ry = ry + S(ROW)
        end
        if here and (cfg.dots_mobs or cfg.dots_npcs or cfg.dots_players) then
            ry = slider(rx, ry, 'Dot size', 'bare_dots_size', cfg.bare_dots_size or 100, 25, 250)
            ry = slider(rx, ry, 'Dot opacity', 'bare_dots_alpha', cfg.bare_dots_alpha or 100, 10, 100)
        end
        ry = G.section(dl, rx, ry + S(8), col, 'YOUR ARROW', G.CP.locate)
        ry = colors(rx, ry, 'bare_arrow_color')
        ry = slider(rx, ry, 'Size', 'bare_arrow_size', cfg.bare_arrow_size or 100, 50, 250)
        ry = G.section(dl, rx, ry + S(8), col, 'YOUR POSITION', G.CP.crosshairs)
        ry = switch(rx, ry, 'Show my square on the minimap', 'bare_pos')
        if cfg.bare_pos then
            ry = places(rx, ry)
            kit.label(dl, rx, ry, 'Font')
            local face = G.dropdown(dl, '##vm_bare_pos_font', rx + S(LBL), ry + S(ROW) / 2, cw, letter_fonts(), cfg.bare_pos_font or 'rajdhani')
            if face ~= (cfg.bare_pos_font or 'rajdhani') then cfg.bare_pos_font = face changed = true end
            ry = slider(rx, ry + S(ROW), 'Size', 'bare_pos_size', cfg.bare_pos_size or 100, 50, 250)
            ry = colors(rx, ry, 'bare_pos_color', 'Text')
            ry = switch(rx, ry, 'Background', 'bare_pos_bg')
            if cfg.bare_pos_bg then
                ry = chips(rx, ry, 'Corners', 'bare_pos_shape', { { 'rounded', 'Rounded' }, { 'pill', 'Pill' }, { 'square', 'Square' } })
                ry = slider(rx, ry, 'Padding', 'bare_pos_pad', cfg.bare_pos_pad or 3, 0, 12, '%.0f px', 1)
                ry = colors(rx, ry, 'bare_pos_bg_color')
                ry = slider(rx, ry, 'Opacity', 'bare_pos_bg_alpha', cfg.bare_pos_bg_alpha or 75, 10, 100)
            end
        end

        local by = math.max(ly, ry) + S(10)
        by = kit.small(dl, x, by, 'The theme, the maps\' quality and what is on the map (pins, party, names, nearby monsters, NPCs and players, ways out, crystals) are the Main Viewer\'s, for both.', w)
        return by, changed
    end

    return MM
end
