-- The map itself: the picture, moved and zoomed, with everything that sits on it (your arrow, your party, your
-- target, pins), its own controls (floors, zoom, the grid's letters along the edges), a pin's card, and the menus.
-- Made twice: for the window, and for the minimap with a context of its own (vanamaps.lua's N).
local PICTURES = {} -- the zone lines' and the teleport crystals', one of each for both maps (false: it couldn't be loaded)

return function (C)
    local imgui = vana.imgui
    local U, G, PAD, DATA, TEX, K = C.U, C.G, C.PAD, C.DATA, C.TEX, C.K
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32, mix = U.S, U.u32, U.mix
    local cfg, st = C.cfg, C.st

    local CV, MM = {}, C.MM
    -- the view: the map point at the canvas's middle and the pixels a map unit takes, as shown now and as wanted
    -- (a: how far the picture is turned, with its cosine and sine, on a minimap that turns with you; free: a minimap that
    -- keeps you at its middle rather than its edges on the map's)
    local V = { cx = 256, cy = 256, z = 1, tx = 256, ty = 256, tz = 1, fit = 1, vx = 0, vy = 0, rect = nil, fresh = true,
        a = 0, c = 1, s = 0, free = false }
    local M = { drag = false, moved = 0, hover_pin = nil, over_ui = false, ctx = nil, cursor = nil, old = nil, card_h = nil }
    local GROUP_COLOR = { [0] = '#5BE0FF', [1] = '#FFD166', [2] = '#C98BFF' }
    -- the dots of what's near you: a monster no one has claimed, yours (you or your party's), another's; NPCs; players
    local DOT = { mob = '#FF4D4D', you = '#FF9F1C', other = '#B072FF', npc = '#3DDC84', pc = '#4DA3FF' }
    local SIZE = DATA.SIZE

    -- (the two maps' controls are told apart by their keys: how a button glows is kept by its key)
    local MINI = rawget(C, 'mini') == nil
    local function key(k) return MINI and k .. '_m' or k end
    local function clock() return vana.time.clock() end
    local function to_screen(mx, my)
        local r = V.rect
        local dx, dy = (mx - V.cx) * V.z, (my - V.cy) * V.z
        return r.x + r.w / 2 + dx * V.c - dy * V.s, r.y + r.h / 2 + dx * V.s + dy * V.c
    end
    -- a way across the screen, as one across the map (the picture may be turned)
    local function unturn(dx, dy) return dx * V.c + dy * V.s, dy * V.c - dx * V.s end
    local function to_map(sx, sy)
        local r = V.rect
        local dx, dy = unturn(sx - r.x - r.w / 2, sy - r.y - r.h / 2)
        return V.cx + dx / V.z, V.cy + dy / V.z
    end
    CV.to_screen, CV.to_map, CV.view, CV.state = to_screen, to_map, V, M

    local function limits() return V.fit * (V.free and 0.65 or 0.8), math.max(V.fit * 10, 14) end

    -- The view stays on the map: an axis the whole map fits along is centred, and one it doesn't fit along stops with
    -- the map's edge a little inside the canvas's.
    local function clamp_target()
        local lo, hi = limits()
        V.tz = math.max(lo, math.min(hi, V.tz))
        local r = V.rect
        if r == nil then return end
        if V.free then
            V.tx, V.ty = math.max(0, math.min(SIZE, V.tx)), math.max(0, math.min(SIZE, V.ty))
            return
        end
        -- (the little way the map's edge may come inside the canvas's grows with the zoom: the whole map, at its fit,
        -- sits dead centre)
        local slack = 20 * math.max(0, math.min(1, (V.tz / V.fit - 1.05) / 0.3))
        local half_w, half_h = r.w / 2 / V.tz, r.h / 2 / V.tz
        if half_w * 2 >= SIZE + slack * 2 then V.tx = SIZE / 2
        else V.tx = math.max(half_w - slack, math.min(SIZE - half_w + slack, V.tx)) end
        if half_h * 2 >= SIZE + slack * 2 then V.ty = SIZE / 2
        else V.ty = math.max(half_h - slack, math.min(SIZE - half_h + slack, V.ty)) end
    end

    -- zoom by a factor, the map point under (sx, sy) staying under it
    local function zoom_about(factor, sx, sy)
        local r = V.rect
        if r == nil then return end
        local lo, hi = limits()
        local nz = math.max(lo, math.min(hi, V.tz * factor))
        local ox, oy = unturn(sx - r.x - r.w / 2, sy - r.y - r.h / 2)
        local mx, my = V.tx + ox / V.tz, V.ty + oy / V.tz
        V.tx, V.ty, V.tz = mx - ox / nz, my - oy / nz, nz
        clamp_target()
        st.follow = false
    end

    -- the minimap's zoom (times the fit, so it holds at any size of it) is kept for the zone it shows
    local function keep_zoom() if M.bare and st.zone then C.keep_zoom(st.zone, V.tz / math.max(0.0001, V.fit)) end end

    -- the minimap's zoom: while it follows you it stays on you (the window's goes by the pointer, and lets you go)
    local function zoom(factor, sx, sy)
        if M.bare and st.follow then
            V.tz = V.tz * factor
            clamp_target()
        else
            zoom_about(factor, sx, sy)
        end
        keep_zoom()
    end

    local function centre_on(mx, my, times_fit)
        V.tx, V.ty = mx, my
        if times_fit then V.tz = V.fit * times_fit end
        clamp_target()
    end
    CV.centre_on = centre_on

    function CV.fit()
        -- (a round map is small enough for the picture's corners to be in it)
        V.tx, V.ty, V.tz = SIZE / 2, SIZE / 2, V.fit * ((M.bare and cfg.bare_shape == 'circle') and 0.71 or 1)
        st.follow = false
        keep_zoom()
    end

    -- the map is about to change: its picture is kept a moment, to fade out under the new one; the view goes into
    -- the history, so stepping back comes back to it
    function CV.leave()
        local h = st.history[st.hist_i]
        if h and h.zone == st.zone and h.floor == st.floor then h.view = { V.tx, V.ty, V.tz / math.max(0.001, V.fit) } end
        if M.tex then M.old = { tex = M.tex, cx = V.cx, cy = V.cy, z = V.z, at = clock() } end
    end

    function CV.arrive(changed, opts)
        M.want = opts
        if changed then M.shown_at = clock() M.hover_pin = nil end
    end

    local function apply_want()
        local o = M.want
        if o == nil then return end
        M.want = nil
        -- the minimap in another zone (and as it first comes up): that zone's own zoom, or the one it has from the last
        -- zone, which is this one's from here on
        local came = M.bare and st.zone ~= nil and M.zoom_zone ~= st.zone
        local kept = came and C.kept_zoom(st.zone) or nil
        if o.view then
            V.tx, V.ty, V.tz = o.view[1], o.view[2], o.view[3] * V.fit
        elseif o.at then
            V.tx, V.ty = o.at[1], o.at[2]
            if o.zoom or kept or V.fresh or not o.keep_zoom then V.tz = V.fit * (o.zoom or kept or 1) end
            -- (a panel over the map's right side: the place is centred in what it leaves of the map)
            if o.reserve_right and o.reserve_right > 0 then V.tx = V.tx + (o.reserve_right / 2) / V.tz end
        else
            V.tx, V.ty, V.tz = SIZE / 2, SIZE / 2, V.fit * (kept or 1)
        end
        clamp_target()
        if came then
            M.zoom_zone = st.zone
            if kept == nil then keep_zoom() end
        end
        -- a map that just opened is shown where it's wanted at once: the glide is for moves within a map
        if V.fresh or (clock() - (M.shown_at or 0)) < 0.05 then V.cx, V.cy, V.z = V.tx, V.ty, V.tz end
        V.fresh = false
    end

    ---------------------------------------------------------------------------
    -- The picture
    ---------------------------------------------------------------------------

    -- the picture's part that the canvas shows, rounded where it meets the canvas's own corners
    local function draw_picture(dl, tex, cx, cy, z, alpha)
        local r = V.rect
        if M.bare and (V.a ~= 0 or cfg.bare_shape ~= 'square' or MM.soft()) then MM.picture(dl, tex, r, cx, cy, z, V.a, alpha) return end
        local ix0, iy0 = r.x + r.w / 2 + (0 - cx) * z, r.y + r.h / 2 + (0 - cy) * z
        local span = SIZE * z
        local x0, y0 = math.max(ix0, r.x), math.max(iy0, r.y)
        local x1, y1 = math.min(ix0 + span, r.x + r.w), math.min(iy0 + span, r.y + r.h)
        if x1 <= x0 or y1 <= y0 then return end
        local u0, v0, u1, v1 = (x0 - ix0) / span, (y0 - iy0) / span, (x1 - ix0) / span, (y1 - iy0) / span
        local flags = 0
        if x0 <= r.x + 0.5 and y0 <= r.y + 0.5 then flags = flags + 16 end
        if x1 >= r.x + r.w - 0.5 and y0 <= r.y + 0.5 then flags = flags + 32 end
        if x0 <= r.x + 0.5 and y1 >= r.y + r.h - 0.5 then flags = flags + 64 end
        if x1 >= r.x + r.w - 0.5 and y1 >= r.y + r.h - 0.5 then flags = flags + 128 end
        local col = u32('#FFFFFF', alpha)
        if flags ~= 0 then
            dl:AddImageRounded(tex, { x0, y0 }, { x1, y1 }, { u0, v0 }, { u1, v1 }, col, r.radius, flags)
        else
            dl:AddImage(tex, { x0, y0 }, { x1, y1 }, { u0, v0 }, { u1, v1 }, col)
        end
    end

    ---------------------------------------------------------------------------
    -- Pins on the map
    ---------------------------------------------------------------------------

    local function pin_radius() return S(12) * (cfg.pin_size or 100) / 100 end

    -- this floor's pins, yours and (while it's selected) one that was shared; rebuilt when the pins change
    local function floor_pins()
        if M.pins_rev ~= C.pins_rev or M.pins_zone ~= st.zone or M.pins_floor ~= st.floor then
            M.pins_rev, M.pins_zone, M.pins_floor = C.pins_rev, st.zone, st.floor
            local list = {}
            for _, p in ipairs(C.pins()) do
                if p.zone == st.zone and p.floor == st.floor then list[#list + 1] = p end
            end
            M.pins = list
        end
        return M.pins
    end

    local function mine(pin) return pin ~= nil and pin.code == nil end

    function CV.close_card() M.card_open = false end
    -- whether a pin's card is up under (mx, my)
    function CV.on_card(mx, my)
        local c = st.sel and M.card_open and M.card_rect
        return c and mx >= c[1] and mx <= c[1] + c[3] and my >= c[2] and my <= c[2] + c[4]
    end
    -- in the middle of something of the mouse's (a drag of the map, a menu, typing in a card): the map keeps the mouse
    function CV.busy() return M.drag == true or M.ctx ~= nil or G.typing() end

    function CV.select(pin, card)
        st.sel = pin
        M.card_title, M.card_note = nil, nil
        if pin and card ~= false then M.card_open = true end
    end

    local function new_pin(mx, my)
        local pin = C.add_pin(st.zone, st.floor, mx, my, { icon = cfg.last_icon or 'pin', color = cfg.last_color or 1 })
        CV.select(pin)
        M.focus_title = 2
        return pin
    end

    ---------------------------------------------------------------------------
    -- The share menu and the right-click menu
    ---------------------------------------------------------------------------

    local function menu_row(dl, key, x, y, w, cp, label, color, hint)
        local h = S(26)
        imgui.SetCursorScreenPos({ x, y })
        local pressed, _, hv = U.hit(key, w, h, S(7))
        if hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(color or P.accent, 0.16 * hv), S(7)) end
        G.icon(dl, x + S(16), y + h / 2, cp, mix(color or P.dim, P.text, hv * 0.5), T.small)
        U.text_mid(dl, x + S(34), y + h / 2, label, mix(P.text, '#FFFFFF', hv), F.text, T.small)
        if hint then
            local tw = U.measure(hint, F.text, T.tiny)
            U.text_mid(dl, x + w - tw - S(8), y + h / 2, hint, P.faint, F.text, T.tiny)
        end
        return pressed, y + h + S(2)
    end

    -- the popup's own window: sized by a Dummy, drawn on its draw list
    local function popup(id, w, h, body)
        imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
        if imgui.BeginPopup(id, 8 + 16) then
            local ok, err = pcall(function ()
                local dl = imgui.GetWindowDrawList()
                local x, y = imgui.GetWindowPos()
                dl:AddRect({ x, y }, { x + w, y + h }, u32(mix(P.accent, P.line, 0.45), 0.95), S(10), 15, 1)
                body(dl, x, y)
            end)
            if not ok then C.fail('menu', err) imgui.CloseCurrentPopup() end
            imgui.EndPopup()
        end
    end

    -- Where a pin goes: a chat line, or the clipboard. Called in the window that called OpenPopup(id).
    function CV.share_popup(id, pin)
        local tname = nil
        local okt, tg = pcall(vana.game.target)
        if okt and tg and tg.active and (tg.index or 0) ~= 0 then
            local te = vana.game.entity(tg.index)
            if te and te.type == 0 and te.name and te.name ~= (C.me.name or '') then tname = te.name end
        end
        local rows = #C.CHANNELS + 1
        popup(id, S(236), S(42) + rows * S(28), function (dl, x, y)
            U.text(dl, x + S(14), y + S(10), 'SHARE THIS PIN', P.accent2, F.disp, T.tiny)
            dl:AddLine({ x + S(12), y + S(28) }, { x + S(224), y + S(28) }, u32(P.line), 1)
            local ry = y + S(34)
            for _, ch in ipairs(C.CHANNELS) do
                local label, hint, able = ch.name, ch.cmd:gsub('%s+$', ''), true
                if ch.id == 't' then
                    label = tname and ('Tell ' .. tname) or 'Tell (target a player)'
                    able = tname ~= nil
                end
                local pressed
                pressed, ry = menu_row(dl, '##sh_' .. ch.id, x + S(8), ry, S(220), ch.id == 't' and G.CP.user or G.CP.comment, label,
                    able and P.accent or P.faint, hint)
                if pressed and able then
                    C.share(pin, ch.id, tname)
                    imgui.CloseCurrentPopup()
                end
            end
            local pressed = menu_row(dl, '##sh_copy', x + S(8), ry, S(220), G.CP.copy, 'Copy the line', P.cyan)
            if pressed then
                C.share(pin, 'copy')
                imgui.CloseCurrentPopup()
            end
        end)
    end

    local function context_menu()
        local m = M.ctx
        if m == nil then return end
        if m.open then imgui.OpenPopup('##vm_ctx') m.open = false end
        local on_pin = m.pin ~= nil
        local rows = (on_pin and 5 or 4) + (M.bare and 2 or 0)
        local alive = false
        imgui.SetNextWindowSize({ S(230), S(14) + rows * S(28) }, U.ALWAYS)
        if imgui.BeginPopup('##vm_ctx', 8 + 16) then
            alive = true
            local ok, err = pcall(function ()
                local dl = imgui.GetWindowDrawList()
                local x, y = imgui.GetWindowPos()
                dl:AddRect({ x, y }, { x + S(230), y + S(14) + rows * S(28) }, u32(mix(P.accent, P.line, 0.45), 0.95), S(10), 15, 1)
                local ry, pressed = y + S(8), false
                if on_pin then
                    pressed, ry = menu_row(dl, '##cx_open', x + S(6), ry, S(218), G.CP.pen, mine(m.pin) and 'Edit this pin' or 'Open this pin', P.accent)
                    if pressed then CV.select(m.pin) imgui.CloseCurrentPopup() end
                    pressed, ry = menu_row(dl, '##cx_share', x + S(6), ry, S(218), G.CP.share, 'Share this pin', P.cyan)
                    if pressed then m.share = m.pin end
                    if mine(m.pin) then
                        pressed, ry = menu_row(dl, '##cx_del', x + S(6), ry, S(218), G.CP.trash, 'Remove this pin', P.danger)
                        if pressed then C.remove_pin(m.pin) imgui.CloseCurrentPopup() end
                    end
                else
                    pressed, ry = menu_row(dl, '##cx_pin', x + S(6), ry, S(218), G.CP.pin, 'Drop a pin here', P.accent, m.square)
                    if pressed then new_pin(m.mx, m.my) imgui.CloseCurrentPopup() end
                    pressed, ry = menu_row(dl, '##cx_share', x + S(6), ry, S(218), G.CP.share, 'Share this spot', P.cyan)
                    if pressed then m.share = { zone = st.zone, floor = st.floor, mx = m.mx, my = m.my, icon = 'pin', color = 1, title = '' } end
                end
                pressed, ry = menu_row(dl, '##cx_centre', x + S(6), ry, S(218), G.CP.crosshairs, 'Centre the map here', P.dim)
                if pressed then centre_on(m.mx, m.my) st.follow = false imgui.CloseCurrentPopup() end
                -- back on you, your own map and floor, following you again (at the zoom it's at)
                pressed, ry = menu_row(dl, '##cx_me', x + S(6), ry, S(218), G.CP.locate, 'Center Player', P.dim)
                if pressed then C.here(nil, true) imgui.CloseCurrentPopup() end
                if M.bare then
                    pressed, ry = menu_row(dl, '##cx_main', x + S(6), ry, S(218), G.CP.maximize, 'Open Main Viewer', P.dim)
                    if pressed then C.KEYS.fire = 'max' imgui.CloseCurrentPopup() end
                    pressed, ry = menu_row(dl, '##cx_set', x + S(6), ry, S(218), G.CP.gear, 'Minimap Settings', P.dim)
                    if pressed then C.KEYS.fire = 'mini_settings' imgui.CloseCurrentPopup() end
                end
                if m.share then
                    if not m.share_open then imgui.OpenPopup('##vm_ctx_share') m.share_open = true end
                    CV.share_popup('##vm_ctx_share', m.share)
                    if m.share_open and not imgui.IsPopupOpen('##vm_ctx_share') then imgui.CloseCurrentPopup() end
                end
            end)
            if not ok then C.fail('menu', err) end
            imgui.EndPopup()
        end
        if not alive and not m.open then M.ctx = nil end
    end

    ---------------------------------------------------------------------------
    -- A pin's card
    ---------------------------------------------------------------------------

    local function draw_card(dl, t)
        local pin = st.sel
        if pin == nil or not M.card_open or pin.zone ~= st.zone or pin.floor ~= st.floor then
            if st.pad_mode == 'card' then st.pad_mode = 'map' end
            return
        end
        local r = V.rect
        local own = mine(pin)
        local w = S(308)
        local h = own and S(346) or S(166)
        -- (a minimap too small for it: the window has the room)
        local room = r.w * (cfg.bare_shape == 'circle' and 0.7 or 1) - S(16)
        if M.bare and (room < w or room < h) then
            st.sel, M.card_open = nil, false
            C.open_pin(pin)
            return
        end
        local sx, sy = to_screen(pin.mx, pin.my)
        local pr = pin_radius()
        -- beside the pin, on the side with the room, kept on the canvas
        local x = sx + pr + S(16)
        if x + w > r.x + r.w - S(8) then x = sx - pr - S(16) - w end
        x = math.max(r.x + S(8), math.min(x, r.x + r.w - w - S(8)))
        local y = math.max(r.y + S(8), math.min(sy - pr * 1.5 - h / 2, r.y + r.h - h - S(8)))
        local color = K.COLORS[pin.color] or K.COLORS[1]
        imgui.SetCursorScreenPos({ x, y })
        if imgui.BeginChild('##vm_card', { w, h }, 0, 8 + 16 + 128) then
            local ok, err = pcall(function ()
                local cdl = imgui.GetWindowDrawList()
                local mg = S(30)
                cdl:PushClipRect({ x - mg, y - mg }, { x + w + mg, y + h + mg }, false)
                U.shadow(cdl, x, y, w, h, S(14), 1)
                cdl:PopClipRect()
                U.panel(cdl, x, y, w, h, P.glass, 0.98, S(14), mix(color, P.line, 0.35), true)
                -- the head: the pin, its square, and where in the world that is
                local icon = K.ICON_BY_ID[pin.icon] or K.ICONS[1]
                G.pin(cdl, x + S(28), y + S(50), S(12), icon.cp, color, 1, 1, false, t)
                local f = DATA.floor(pin.zone, pin.floor)
                local wx, wy = DATA.to_world(f, pin.mx, pin.my)
                U.text(cdl, x + S(52), y + S(10), own and 'YOUR PIN' or (pin.own and 'YOU SHARED THIS' or ('FROM ' .. ((pin.from or '') ~= '' and pin.from:upper() or 'CHAT'))), color, F.disp, T.tiny)
                U.text(cdl, x + S(52), y + S(26), '(' .. C.square(pin) .. ')', P.text, F.dispb, T.h2)
                local sqw = U.measure('(' .. C.square(pin) .. ')', F.dispb, T.h2)
                U.text_mid(cdl, x + S(60) + sqw, y + S(37), string.format('X %.0f   Y %.0f', wx, wy), P.faint, F.text, T.tiny)
                imgui.SetCursorScreenPos({ x + w - S(34), y + S(8) })
                local closed, _, hv = U.hit('##vm_card_close', S(26), S(26), S(13))
                local xx, xy = G.icon_spot(x + w - S(21), y + S(21), G.CP.xmark, T.small)
                if hv > 0.01 then cdl:AddCircleFilled({ xx, xy }, S(12), u32(P.text, 0.1 * hv), 20) end
                G.icon(cdl, xx, xy, G.CP.xmark, mix(P.dim, P.text, hv), T.small)
                if closed then M.card_open = false end
                local cy = y + S(62)
                local ix, iw = x + S(16), w - S(32)
                if own then
                    M.card_title = M.card_title or { pin.title or '' }
                    M.card_note = M.card_note or { pin.note or '' }
                    imgui.SetCursorScreenPos({ ix, cy })
                    if M.focus_title and M.focus_title > 0 then
                        M.focus_title = M.focus_title - 1
                        if M.focus_title == 0 then imgui.SetKeyboardFocusHere() M.focus_title = nil end
                    end
                    local changed, _, entered = G.field('##vm_pin_title', 'Title', M.card_title, iw, T.small, 40)
                    if changed then pin.title = M.card_title[1] C.save_pins() end
                    if entered then M.card_open = false end
                    cy = cy + S(32)
                    imgui.SetCursorScreenPos({ ix, cy })
                    local nchanged = G.field('##vm_pin_note', 'A note for yourself', M.card_note, iw, T.small, 240, S(58))
                    if nchanged then pin.note = M.card_note[1] C.save_pins() end
                    cy = cy + S(66)
                    -- the icons, eight to a row
                    local cell = iw / 8
                    for i, ic in ipairs(K.ICONS) do
                        local gx = ix + ((i - 1) % 8) * cell
                        local gy = cy + math.floor((i - 1) / 8) * cell
                        imgui.SetCursorScreenPos({ gx, gy })
                        if i == 1 and M.seat_card then
                            M.seat_card = M.seat_card - 1
                            imgui.SetKeyboardFocusHere()
                            if M.seat_card <= 0 then M.seat_card = nil end
                        end
                        local pressed, hovered, ihv = U.hit('##vm_ic' .. i, cell, cell, S(7))
                        local on = pin.icon == ic.id
                        local mx, my = G.icon_spot(gx + cell / 2, gy + cell / 2, ic.cp, T.body)
                        gx, gy = mx - cell / 2, my - cell / 2
                        if on then
                            cdl:AddRectFilled({ gx + S(2), gy + S(2) }, { gx + cell - S(2), gy + cell - S(2) }, u32(color, 0.24), S(7))
                            cdl:AddRect({ gx + S(2), gy + S(2) }, { gx + cell - S(2), gy + cell - S(2) }, u32(color, 0.95), S(7), 15, 1)
                        elseif ihv > 0.01 then
                            cdl:AddRectFilled({ gx + S(2), gy + S(2) }, { gx + cell - S(2), gy + cell - S(2) }, u32(P.text, 0.08 * ihv), S(7))
                        end
                        G.icon(cdl, gx + cell / 2, gy + cell / 2, ic.cp, on and color or mix(P.dim, P.text, ihv), T.body)
                        if hovered then G.tip(ic.name) end
                        if pressed then pin.icon = ic.id cfg.last_icon = ic.id C.save_pins() end
                    end
                    cy = cy + cell * math.ceil(#K.ICONS / 8) + S(8)
                    -- the colours
                    local sw8 = iw / 8
                    for i, hex in ipairs(K.COLORS) do
                        local gx, gy = ix + (i - 1) * sw8 + sw8 / 2, cy + S(12)
                        imgui.SetCursorScreenPos({ gx - S(13), gy - S(13) })
                        local pressed, hovered, chv = U.hit('##vm_col' .. i, S(26), S(26), S(13))
                        local on = pin.color == i
                        if on then for k = 2, 1, -1 do cdl:AddCircleFilled({ gx, gy }, S(9) + S(3) * k, u32(hex, 0.14), 24) end end
                        cdl:AddCircleFilled({ gx, gy }, S(9) + S(1.5) * chv, u32(hex), 24)
                        cdl:AddCircle({ gx, gy }, S(9) + S(1.5) * chv, u32('#FFFFFF', on and 0.95 or 0.25), 24, on and S(2) or 1)
                        if hovered then G.tip(K.COLOR_NAMES[i]) end
                        if pressed then pin.color = i cfg.last_color = i C.save_pins() end
                    end
                    cy = cy + S(34)
                    local bw = (iw - S(8)) / 2
                    if G.box_button(cdl, '##vm_pin_share', ix, cy, bw, S(26), 'Share', color, 'solid', G.CP.plane) then
                        imgui.OpenPopup('##vm_card_share')
                    end
                    -- Remove asks once more (a pin with a note is a click away from gone)
                    local sure = M.sure_pin == pin and clock() - (M.sure_at or 0) < 3
                    if G.box_button(cdl, '##vm_pin_del', ix + bw + S(8), cy, bw, S(26), sure and 'Really?' or 'Remove', P.danger, sure and 'solid' or 'ghost', G.CP.trash) then
                        if sure then
                            M.sure_pin = nil
                            C.remove_pin(pin)
                            return
                        end
                        M.sure_pin, M.sure_at = pin, clock()
                    end
                else
                    local title = (pin.title or '') ~= '' and pin.title or 'A pin shared in chat'
                    U.text(cdl, ix, cy, U.fit(title, F.semi, T.body, iw), P.text, F.semi, T.body)
                    U.text(cdl, ix, cy + S(22), C.zone_name(pin.zone), P.dim, F.text, T.small)
                    cy = cy + S(56)
                    local bw = (iw - S(8)) / 2
                    if M.seat_card then
                        M.seat_card = M.seat_card - 1
                        imgui.SetCursorScreenPos({ ix, cy })
                        imgui.SetKeyboardFocusHere()
                        if M.seat_card <= 0 then M.seat_card = nil end
                    end
                    if G.box_button(cdl, '##vm_pin_keep', ix, cy, bw, S(26), 'Save pin', color, 'solid', G.CP.pin) then
                        local kept = C.add_pin(pin.zone, pin.floor, pin.mx, pin.my, { icon = pin.icon, color = pin.color, title = pin.title or '',
                            note = (pin.from or '') ~= '' and ('From ' .. pin.from) or '' })
                        CV.select(kept)
                        return
                    end
                    if G.box_button(cdl, '##vm_pin_share', ix + bw + S(8), cy, bw, S(26), 'Share', P.cyan, 'ghost', G.CP.plane) then
                        imgui.OpenPopup('##vm_card_share')
                    end
                end
                CV.share_popup('##vm_card_share', pin)
            end)
            if not ok then C.fail('card', err) M.card_open = false end
        end
        imgui.EndChild()
        M.card_rect = { x, y, w, h }
    end

    ---------------------------------------------------------------------------
    -- The controller on the map
    ---------------------------------------------------------------------------

    local function pad_map(dt, f)
        local r = V.rect
        local cur = M.cursor
        if cur == nil then cur = { x = r.x + r.w / 2, y = r.y + r.h / 2 } M.cursor = cur end
        local lx, ly, rx, ry = PAD.stick()
        local speed = S(620) * dt
        -- the left stick moves the pointer; at the canvas's edge it pushes the map along
        cur.x, cur.y = cur.x + lx * speed, cur.y - ly * speed
        local push = 0
        local inset = S(26)
        if cur.x < r.x + inset then V.tx = V.tx - (r.x + inset - cur.x) / V.z cur.x = r.x + inset push = 1 end
        if cur.x > r.x + r.w - inset then V.tx = V.tx + (cur.x - (r.x + r.w - inset)) / V.z cur.x = r.x + r.w - inset push = 1 end
        if cur.y < r.y + inset then V.ty = V.ty - (r.y + inset - cur.y) / V.z cur.y = r.y + inset push = 1 end
        if cur.y > r.y + r.h - inset then V.ty = V.ty + (cur.y - (r.y + r.h - inset)) / V.z cur.y = r.y + r.h - inset push = 1 end
        -- the right stick moves the map
        if math.abs(rx) + math.abs(ry) > 0 then
            V.tx, V.ty = V.tx + rx * speed * 1.1 / V.z, V.ty - ry * speed * 1.1 / V.z
            push = 1
        end
        if push == 1 then st.follow = false clamp_target() end
        -- the D-pad steps the pointer a grid square
        local step = 32 * V.z
        if PAD.repeating('left', 0.35, 0.09) then cur.x = cur.x - step end
        if PAD.repeating('right', 0.35, 0.09) then cur.x = cur.x + step end
        if PAD.repeating('up', 0.35, 0.09) then cur.y = cur.y - step end
        if PAD.repeating('down', 0.35, 0.09) then cur.y = cur.y + step end
        cur.x = math.max(r.x + S(4), math.min(r.x + r.w - S(4), cur.x))
        cur.y = math.max(r.y + S(4), math.min(r.y + r.h - S(4), cur.y))
        -- the triggers zoom about the pointer
        local zin = (PAD.down('r2') and 1 or 0) - (PAD.down('l2') and 1 or 0)
        if zin ~= 0 then zoom_about(math.exp(zin * dt * 1.5), cur.x, cur.y) end
        if PAD.pressed('r3') then CV.fit() end
        if PAD.pressed('l3') then C.here() end
        -- the bumpers change floors
        local z = DATA.zones[st.zone]
        local turn = (PAD.pressed('r1') and 1 or 0) - (PAD.pressed('l1') and 1 or 0)
        if turn ~= 0 and z and #z.floors > 1 then
            local at = 1
            for i, fl in ipairs(z.floors) do if fl.floor == st.floor then at = i end end
            local nf = z.floors[((at - 1 + turn) % #z.floors) + 1]
            C.show(st.zone, nf.floor)
        end
        if PAD.pressed('confirm') then
            local got = M.hover_pin
            if got then
                CV.select(got)
            elseif M.hover_way then
                C.go_way(M.hover_way)
            else
                local mx, my = to_map(cur.x, cur.y)
                if mx >= 0 and mx <= SIZE and my >= 0 and my <= SIZE then got = new_pin(mx, my) end
            end
            if got then
                -- the card is the controller's now: its icons, colours and buttons, with the D-pad (a title wants a
                -- keyboard, so the box isn't opened for typing)
                M.focus_title = nil
                st.pad_mode, M.seat_card = 'card', 3
            end
        end
        return cur
    end

    ---------------------------------------------------------------------------
    -- The canvas
    ---------------------------------------------------------------------------

    -- `bare`: the minimap: no well round the picture, its shape, border and turning its own (minimap.lua)
    function CV.draw(dl, x, y, w, h, t, dt, bare)
        M.bare = bare == true
        V.free = M.bare and MM.free()
        local radius = bare and MM.radius(w) or S(10)
        local rect = { x = x, y = y, w = w, h = h, radius = radius }
        local resized = V.rect == nil or V.rect.w ~= w or V.rect.h ~= h
        V.rect = rect
        local fit = math.min(w, h) / SIZE
        if resized and V.fit ~= fit then
            -- the window's size changed: the same part of the map stays in view
            local k = fit / math.max(0.0001, V.fit)
            V.tz, V.z = V.tz * k, V.z * k
        end
        V.fit = fit
        apply_want()

        -- the well the map lies in
        if bare then MM.backdrop(dl, rect) else dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.well), radius) end
        local zone = st.zone and DATA.zones[st.zone]
        local f = zone and DATA.floor(st.zone, st.floor)
        local entry, why = nil, nil
        if f then
            local sources = DATA.sources(f, cfg.quality)
            entry, why = TEX.get(sources)
        end
        -- (a picture let go while it was still fading out isn't drawn again)
        if M.tex_epoch ~= TEX.epoch then M.tex_epoch, M.old = TEX.epoch, nil end
        M.tex = entry and TEX.pick(entry, SIZE * V.z) or nil

        -- following you
        local me = C.me
        local me_here = me.ok and me.zone == st.zone and me.floor == st.floor and f ~= nil
        local mmx, mmy
        if me_here then
            mmx, mmy = DATA.to_map(f, me.x, me.y)
            if st.follow and not M.drag then V.tx, V.ty = mmx, mmy clamp_target() end
        end

        -- the glide
        local k = 1 - math.exp(-dt * 16)
        if not M.drag and (math.abs(V.vx) > 0.5 or math.abs(V.vy) > 0.5) then
            -- a thrown map slows to a stop
            V.tx, V.ty = V.tx + V.vx * dt, V.ty + V.vy * dt
            local decay = math.exp(-dt * 5)
            V.vx, V.vy = V.vx * decay, V.vy * decay
            clamp_target()
        end
        V.cx, V.cy = V.cx + (V.tx - V.cx) * k, V.cy + (V.ty - V.cy) * k
        V.z = V.z * (V.tz / V.z) ^ k
        -- the turn, the short way round: the way you face (or the camera looks) is up (your heading is 0 to the map's right, clockwise)
        local turning = M.bare and cfg.bare_turn == true and me_here
        if M.bare then
            local by_camera = cfg.bare_turn_by == 'camera'
            local up = turning and (by_camera and C.camera_heading() or me.heading) or 0
            local want = turning and -math.pi / 2 - up or 0
            local by = (want - V.a + math.pi) % (math.pi * 2) - math.pi
            if math.abs(by) < 0.002 then V.a = turning and want or 0 else V.a = V.a + by * (1 - math.exp(-dt * (by_camera and 30 or 12))) end
        else
            V.a = 0
        end
        V.c, V.s = math.cos(V.a), math.sin(V.a)

        -- the canvas takes the mouse (so a drag moves the map, not the window); the controls drawn after it lie over it
        imgui.SetCursorScreenPos({ x, y })
        imgui.SetNextItemAllowOverlap()
        imgui.InvisibleButton(key('##vm_canvas'), { w, h }, 1 + 2) -- left and right buttons
        local active = imgui.IsItemActive()
        local mx, my = imgui.GetMousePos()
        local hovered = imgui.IsItemHovered() and not M.over_ui and (not bare or MM.inside(rect, mx, my))
        local io = imgui.GetIO()
        local pad_cursor = nil
        if C.pad_on and st.pad_mode == 'map' and f then
            pad_cursor = pad_map(dt, f)
        elseif not PAD.shown() then
            M.cursor = nil
        end
        local px, py = mx, my -- the pointer: the mouse's, or the controller's
        if pad_cursor and PAD.shown() then px, py = pad_cursor.x, pad_cursor.y end
        local pointing = (hovered and not PAD.shown()) or (pad_cursor ~= nil and PAD.shown())
        local hmx, hmy = to_map(px, py)

        -- the pin under the pointer
        local pr = pin_radius()
        local pins = f and floor_pins() or {}
        local over, best = nil, nil
        if pointing then
            local function try(p)
                local sx, sy = to_screen(p.mx, p.my)
                local dx, dy = px - sx, py - (sy - pr * 1.55)
                local d = dx * dx + dy * dy
                -- (the head, or the point under it)
                if (d <= (pr * 1.25) ^ 2 or (math.abs(px - sx) < pr * 0.7 and py <= sy + S(3) and py >= sy - pr * 1.55)) and (best == nil or d < best) then
                    over, best = p, d
                end
            end
            for _, p in ipairs(pins) do try(p) end
            if st.sel and not mine(st.sel) and st.sel.zone == st.zone and st.sel.floor == st.floor then try(st.sel) end
        end
        M.hover_pin = over
        -- the way into a neighbouring zone under the pointer (a pin there comes first)
        local ways = (f and cfg.exits) and C.ways(st.zone) or {}
        local over_way = nil
        if pointing and not over then
            local reach, nearest = S(14) ^ 2, nil
            for _, wy in ipairs(ways) do
                if wy.floor == st.floor then
                    local wmx, wmy = DATA.to_map(f, wy.x, wy.y)
                    local sx, sy = to_screen(wmx, wmy)
                    local d = (px - sx) ^ 2 + (py - sy) ^ 2
                    if d <= reach and (nearest == nil or d < nearest) then over_way, nearest = wy, d end
                end
            end
        end
        M.hover_way = over_way
        -- the teleport crystals, and the one under the pointer (its name comes up; there's nothing to click)
        local crystals = (f and cfg.crystals) and C.crystals(st.zone) or {}
        local over_crystal = nil
        if pointing and not over and not over_way then
            local nearest = S(14) ^ 2
            for _, c in ipairs(crystals) do
                if c.floor == st.floor then
                    local sx, sy = to_screen(DATA.to_map(f, c.x, c.y))
                    local d = (px - sx) ^ 2 + (py - sy) ^ 2
                    if d <= nearest then over_crystal, nearest = c, d end
                end
            end
        end
        -- a mark another addon put here (Bestiary's spawn points) under the pointer (a pin or a way comes first)
        local mk = (f and C.marks and C.marks.zone == st.zone) and C.marks or nil
        local over_mark = nil
        if pointing and mk and not over and not over_way then
            local reach, nearest = (S(11)) ^ 2, nil
            for _, p in ipairs(mk.points) do
                if p.floor == nil or p.floor == st.floor then
                    local pmx, pmy = DATA.to_map(f, p.x, p.y)
                    local sx, sy = to_screen(pmx, pmy)
                    local d = (px - sx) ^ 2 + (py - sy) ^ 2
                    if d <= reach and (nearest == nil or d < nearest) then over_mark, nearest = p, d end
                end
            end
        end
        M.hover_mark = over_mark

        if hovered and not PAD.shown() then
            if io.MouseWheel ~= 0 then
                if bare and io.KeyShift then
                    cfg.bare_size = math.max(MM.SMALLEST, math.min(MM.largest(), math.floor(MM.size() / 5 + 0.5) * 5 + (io.MouseWheel > 0 and 5 or -5)))
                    M.save_soon = clock() + 1
                else
                    zoom(1.22 ^ io.MouseWheel, mx, my)
                end
            end
            if imgui.IsMouseDoubleClicked(0) and not over then
                local lo, hi = limits()
                local nz = math.min(hi, V.tz * 1.8)
                V.tx, V.ty, V.tz = hmx, hmy, nz
                clamp_target()
                keep_zoom()
                st.follow = false
                M.skip_click = true
            end
            if imgui.IsMouseClicked(1) then
                M.ctx = { open = true, mx = hmx, my = hmy, pin = over, square = DATA.grid_of_map(hmx, hmy) }
            end
            if over or over_way or over_mark then imgui.SetMouseCursor(7) end
        end
        if active and imgui.IsMouseDown(0) then
            local dx, dy = io.MouseDelta.x, io.MouseDelta.y
            if not M.drag then M.drag, M.moved = true, 0 end
            M.moved = M.moved + math.abs(dx) + math.abs(dy)
            if M.moved > S(4) and bare and (io.KeyShift or M.moving_window) then
                -- Shift + drag: the minimap itself goes with the hand
                local sw, sh = vana.ui.screen()
                local lim = MM.lim or { x0 = 0, x1 = 1, y0 = 0, y1 = 1 }
                cfg.bare_x = math.max(lim.x0, math.min(lim.x1, (cfg.bare_x or 0.5) + dx / sw))
                cfg.bare_y = math.max(lim.y0, math.min(lim.y1, (cfg.bare_y or 0.5) + dy / sh))
                M.moving_window, M.save_soon = true, clock() + 1
                imgui.SetMouseCursor(2)
            elseif M.moved > S(4) then
                dx, dy = unturn(dx, dy)
                V.tx, V.ty = V.tx - dx / V.z, V.ty - dy / V.z
                clamp_target()
                V.cx, V.cy = V.tx, V.ty -- the map under the hand, no glide
                if dt > 0 then
                    V.vx = U.lerp(V.vx, -dx / V.z / dt, 0.35)
                    V.vy = U.lerp(V.vy, -dy / V.z / dt, 0.35)
                end
                st.follow = false
                imgui.SetMouseCursor(2)
            end
        elseif M.drag then
            M.moving_window = nil
            -- let go: a click if it hardly moved
            if M.moved <= S(4) then
                V.vx, V.vy = 0, 0
                if M.skip_click then M.skip_click = false
                elseif M.press_pin then CV.select(M.press_pin)
                elseif M.press_way and M.press_way == over_way then C.go_way(M.press_way)
                elseif M.press_mark and M.press_mark == over_mark then C.mark_click()
                elseif st.sel then st.sel = nil end
            elseif math.abs(V.vx) + math.abs(V.vy) < 40 then
                V.vx, V.vy = 0, 0
            end
            M.drag = false
        end
        if imgui.IsItemActivated() then M.press_pin, M.press_way, M.press_mark = over, over_way, over_mark end

        -- the picture, and the one before it fading out. (After the mouse's part above: a drag moves the view there, and
        -- a picture drawn before it trailed what sits on the map by a frame's worth of the drag.)
        local born = math.min(1, (clock() - (M.shown_at or 0)) / 0.22)
        if M.old then
            local age = (clock() - M.old.at) / 0.25
            if age >= 1 then M.old = nil
            else draw_picture(dl, M.old.tex, M.old.cx, M.old.cy, M.old.z, (1 - age)) end
        end
        if M.tex then
            draw_picture(dl, M.tex, V.cx, V.cy, V.z, M.old and born or 1)
        else
            G.icon(dl, x + w / 2, y + h / 2 - S(20), G.CP.map, P.faint, 34)
            U.text_center(dl, x, y + h / 2 + S(20), w, zone and "This map's file couldn't be read" or 'No map', P.dim, F.semi, T.body)
            if why then U.text_center(dl, x, y + h / 2 + S(42), w, U.fit(tostring(why), F.text, T.tiny, w - S(40)), P.faint, F.text, T.tiny) end
        end
        -- a soft edge inside the well, and its rim
        if not bare then
            dl:AddRect({ x, y }, { x + w, y + h }, u32('#000000', 0.35), radius, 15, S(3))
            dl:AddRect({ x, y }, { x + w, y + h }, u32(P.line, 0.95), radius, 15, 1)
        end

        ---------------------------------------------------------------------
        -- what sits on the map
        ---------------------------------------------------------------------
        dl:PushClipRect({ x, y }, { x + w, y + h }, true)
        -- The names that come up over a zone line or a pin under the pointer are drawn last, over every marker (drawn
        -- with their marker they came out under whatever was drawn after it: a neighbouring zone line, a pin, your
        -- arrow), and are kept inside the map: over the marker where there's room, under it at the map's top edge.
        local labels = {}
        -- (the grid's letters go along straight, upright edges)
        local rulers = cfg.rulers and V.z > V.fit * 1.12 and (not bare or (cfg.bare_shape == 'square' and not cfg.bare_turn and V.a == 0 and not MM.soft()))
        -- (what's on the map stays clear while the map itself is faded for walking)
        U.set_window_alpha(C.mark_alpha or 1)
        -- (on a minimap with a soft edge each goes with the map under it; with no place: as strong as ever)
        local function soft(sx, sy)
            if bare and MM.soft() then U.set_window_alpha((C.mark_alpha or 1) * (sx and MM.edge(rect, sx, sy) or 1)) end
        end
        -- (a round minimap cuts these to its edge: the clipping is a rectangle's)
        local function disc(sx, sy, r, color)
            if bare then MM.disc(dl, rect, sx, sy, r, color) else dl:AddCircleFilled({ sx, sy }, r, color, 48) end
        end
        local function ring(sx, sy, r, color, thick)
            if bare then MM.ring(dl, rect, sx, sy, r, color, thick) else dl:AddCircle({ sx, sy }, r, color, 48, thick) end
        end
        -- one of the addon's own pictures (icons\), `r` out from its middle each way; false if it can't be loaded
        local function picture(name, sx, sy, r)
            if PICTURES[name] == nil then PICTURES[name] = U.load_image(name, vana.paths.addon .. '\\icons\\' .. name .. '.png') or false end
            if PICTURES[name] == false then return false end
            dl:AddImage(PICTURES[name], { sx - r, sy - r }, { sx + r, sy + r }, { 0, 0 }, { 1, 1 }, u32('#FFFFFF'))
            return true
        end
        if f and M.tex then
            -- the ways into neighbouring zones
            for _, wy in ipairs(ways) do
                if wy.floor == st.floor then
                    local wmx, wmy = DATA.to_map(f, wy.x, wy.y)
                    local sx, sy = to_screen(wmx, wmy)
                    if (not bare or MM.inside(rect, sx, sy, S(4))) and sx > x - S(20) and sx < x + w + S(20) and sy > y - S(20) and sy < y + h + S(20) then
                        local hv = U.A.hover[key('way' .. wy.id)] or 0
                        hv = U.lerp(hv, wy == over_way and 1 or 0, math.min(1, dt * 14))
                        U.A.hover[key('way' .. wy.id)] = hv
                        local r = S(bare and 8 or 10) * (1 + 0.22 * hv)
                        soft(sx, sy)
                        if not picture('zone_line', sx, sy, r) then
                            G.way(dl, sx, sy, S(10), hv, t, 1)
                        end
                        if hv > 0.05 then
                            labels[#labels + 1] = { cx = sx, above = sy - r - S(4), below = sy + r + S(4),
                                text = 'To ' .. C.zone_name(wy.to), color = P.cyan, alpha = hv }
                        end
                    end
                end
            end
            -- the teleport crystals (the one a teleport list is on is drawn over everything, below)
            local spot = st.spot and st.spot.zone == st.zone and st.spot.floor == st.floor and st.spot or nil
            for _, c in ipairs(crystals) do
                if c.floor == st.floor and not (spot and spot.crystal == c.id) then
                    local sx, sy = to_screen(DATA.to_map(f, c.x, c.y))
                    if bare and MM.inside(rect, sx, sy, S(6)) or not bare and sx > x - S(20) and sx < x + w + S(20) and sy > y - S(20) and sy < y + h + S(20) then
                        local hkey = key('cry' .. c.id)
                        local hv = U.lerp(U.A.hover[hkey] or 0, c == over_crystal and 1 or 0, math.min(1, dt * 14))
                        U.A.hover[hkey] = hv
                        local r = S(bare and 17 or 22) * (1 + 0.22 * hv) -- (a tall picture with room round it for its shadow)
                        soft(sx, sy)
                        if not picture('home_point', sx, sy, r) then dl:AddCircleFilled({ sx, sy }, r * 0.5, u32(P.cyan), 4) end
                        if hv > 0.05 then
                            labels[#labels + 1] = { cx = sx, above = sy - r - S(4), below = sy + r + S(4), text = c.name, color = P.cyan, alpha = hv }
                        end
                    end
                end
            end
            soft()
            -- what else is near you (vanamaps.lua's nearby): a dot each, under the pins; pointed at, its name
            local near = C.nearby
            if near and #near > 0 and me.ok and me.zone == st.zone
                and (cfg.dots_where ~= 'mini' or bare) and (cfg.dots_where ~= 'main' or not bare) then
                local size = math.max(0.25, math.min(2.5, (tonumber(bare and cfg.bare_dots_size or cfg.dots_size) or 100) / 100))
                local solid = math.max(0.1, math.min(1, (tonumber(bare and cfg.bare_dots_alpha or cfg.dots_alpha) or 100) / 100))
                local r, edge = S(bare and 3.5 or 4) * size, S(1.25) * math.min(1, size)
                local best, best_d, bx, by = nil, (r + S(6)) ^ 2, 0, 0
                for _, d in ipairs(near) do
                    if d.floor == st.floor then
                        local sx, sy = to_screen(DATA.to_map(f, d.x, d.y))
                        if bare and MM.inside(rect, sx, sy, S(1)) or not bare and sx > x - r and sx < x + w + r and sy > y - r and sy < y + h + r then
                            soft(sx, sy)
                            -- (a dark ring, not a disc under it: that would show through a see-through dot; half a
                            -- pixel of it is under the dot, so no gap shows between them)
                            dl:AddCircle({ sx, sy }, r + edge / 2 - 0.25, u32('#000000', 0.75 * solid), 16, edge + 0.5)
                            dl:AddCircleFilled({ sx, sy }, r, u32(DOT[d.kind == 'mob' and d.claim or d.kind] or DOT.mob, solid), 16)
                            if pointing then
                                local dd = (sx - px) ^ 2 + (sy - py) ^ 2
                                if dd < best_d then best, best_d, bx, by = d, dd, sx, sy end
                            end
                        end
                    end
                end
                soft()
                if best and best.name and best.name ~= '' then
                    if best.shown == nil then best.shown = vana.encoding.from_shift_jis(best.name) or best.name end
                    labels[#labels + 1] = { cx = bx, above = by - r - S(4), below = by + r + S(4), text = best.shown,
                        color = DOT[best.kind == 'mob' and best.claim or best.kind] or DOT.mob, alpha = 1 }
                end
            end
            -- pins, the hovered and the selected ones last
            local function draw_pin(p, sel)
                local sx, sy = to_screen(p.mx, p.my)
                if sx < x - pr * 3 or sx > x + w + pr * 3 or sy < y - pr or sy > y + h + pr * 4 then return end
                if bare and not MM.inside(rect, sx, sy) then return end
                local hkey = key('pin' .. tostring(p.id or p.code))
                local hv = U.A.hover[hkey] or 0
                hv = U.lerp(hv, (p == over or sel) and 1 or 0, math.min(1, dt * 14))
                U.A.hover[hkey] = hv
                local lift, grow = 0, 1 + 0.22 * hv
                if p.born then
                    local age = (clock() - p.born) / 0.45
                    if age < 1 then
                        lift = (1 - U.ease(age)) * S(46)
                        grow = grow * U.spring(age)
                    else
                        p.born = nil
                    end
                end
                local icon = K.ICON_BY_ID[p.icon] or K.ICONS[1]
                local color = K.COLORS[p.color] or K.COLORS[1]
                soft(sx, sy)
                local hy = G.pin(dl, sx, sy, pr, icon.cp, color, grow, 1, sel, t, lift)
                if (hv > 0.05 or sel) and (p.title or '') ~= '' and not (sel and M.card_open) then
                    labels[#labels + 1] = { cx = sx, above = hy - pr * grow - S(5), below = sy + S(7), text = p.title, color = color,
                        alpha = math.max(hv, sel and 1 or 0) }
                end
            end
            for _, p in ipairs(pins) do if p ~= over and p ~= st.sel then draw_pin(p, false) end end
            if over and over ~= st.sel then draw_pin(over, false) end
            if st.sel and st.sel.zone == st.zone and st.sel.floor == st.floor then draw_pin(st.sel, true) end
            soft()

            -- rings spreading from a place just opened: a shared pin, or where a way from the last map comes out
            if st.pings then
                local live = false
                for _, ping in ipairs(st.pings) do
                    local age = clock() - ping.at
                    if age <= 3.2 then
                        live = true
                        local sx, sy = to_screen(ping.mx, ping.my)
                        for i = 0, 2 do
                            local a = ((age * 0.9) + i / 3) % 1
                            -- (a dark ring under the gold one: gold alone is lost on a parchment map)
                            local fadeout = (1 - a) * math.min(1, 3.2 - age)
                            ring(sx, sy, S(10) + a * S(70), u32('#000000', 0.45 * fadeout), S(5))
                            ring(sx, sy, S(10) + a * S(70), u32('#FFD166', 0.95 * fadeout), S(2.5))
                        end
                    end
                end
                if not live then st.pings = nil end
            end

            -- the Home Point a crystal's teleport list is on: larger, named, with rings going out from it for as long as it is
            if spot then
                local sx, sy = to_screen(spot.mx, spot.my)
                local age = clock() - spot.at
                local grow = U.ease(math.min(1, age / 0.25))
                local r = S(30) * (0.7 + 0.3 * grow)
                disc(sx, sy, S(26) * grow, u32(P.cyan, 0.22))
                for i = 0, 1 do
                    local a = (age * 0.55 + i / 2) % 1
                    ring(sx, sy, S(16) + a * S(38), u32('#000000', 0.4 * (1 - a)), S(4.5))
                    ring(sx, sy, S(16) + a * S(38), u32(P.cyan, 0.95 * (1 - a)), S(2.5))
                end
                if not picture('home_point', sx, sy, r) then dl:AddCircleFilled({ sx, sy }, r * 0.5, u32(P.cyan), 4) end
                labels[#labels + 1] = { cx = sx, above = sy - r - S(4), below = sy + r + S(4), text = spot.name, color = P.cyan, alpha = grow }
            end

            -- marks another addon put here (Bestiary's spawn points): a glow in its colour, the name over them
            if mk then
                local col = mk.color
                -- the areas they make: a soft wash of their colour with a faint edge, faded in, then still
                local grow = U.ease(math.min(1, (clock() - (mk.at or 0)) / 0.5))
                for _, ar in ipairs(mk.areas or {}) do
                    if ar.floor == nil or ar.floor == st.floor then
                        local sx, sy = to_screen(ar.mx, ar.my)
                        local r = math.max(S(14), ar.r * V.z) * (0.85 + 0.15 * grow)
                        disc(sx, sy, r + S(10), u32(col, 0.05 * grow))
                        disc(sx, sy, r, u32(col, 0.16 * grow))
                        ring(sx, sy, r, u32('#000000', 0.25 * grow), S(3))
                        ring(sx, sy, r, u32(col, 0.75 * grow), S(1.5))
                    end
                end
                local sumx, sumy, n, top = 0, 0, 0, math.huge
                for _, p in ipairs(mk.points) do
                    if p.floor == nil or p.floor == st.floor then
                        local pmx, pmy = DATA.to_map(f, p.x, p.y)
                        local sx, sy = to_screen(pmx, pmy)
                        if not bare or MM.inside(rect, sx, sy, S(3)) then
                            local hot = p == over_mark
                            local r = S(hot and 8 or 6)
                            soft(sx, sy)
                            if hot then dl:AddCircleFilled({ sx, sy }, r + S(6), u32(col, 0.25), 24) end
                            dl:AddCircleFilled({ sx, sy }, r + S(2), u32('#000000', 0.6), 20)
                            dl:AddCircleFilled({ sx, sy }, r, u32(col, 0.95), 20)
                            dl:AddCircleFilled({ sx - r * 0.3, sy - r * 0.3 }, r * 0.35, u32('#FFFFFF', 0.45), 12)
                            sumx, sumy, n = sumx + sx, sumy + sy, n + 1
                            top = math.min(top, sy)
                        end
                    end
                end
                soft()
                if n > 0 and mk.title ~= '' then
                    local cxm = sumx / n
                    labels[#labels + 1] = { cx = cxm, above = top - S(22), below = top + S(22), text = mk.title, color = col, alpha = 1 }
                end
                if over_mark then
                    U.with_font(F.text, T.small, imgui.SetTooltip, mk.title .. (mk.sub and ('\n' .. mk.sub) or '')
                        .. (mk.sender and '\nClick: its page' or ''))
                end
            end

            -- your party and alliance
            -- (theirs are places in the zone you're in: none on another zone's map)
            local same_zone = me.ok and me.zone == st.zone
            for _, m in ipairs(C.party) do
                if same_zone and m.floor == st.floor then
                    local pmx, pmy = DATA.to_map(f, m.x, m.y)
                    local sx, sy = to_screen(pmx, pmy)
                    local col = GROUP_COLOR[m.group] or GROUP_COLOR[0]
                    if not bare or MM.inside(rect, sx, sy, S(2)) then
                        soft(sx, sy)
                        G.member(dl, sx, sy, S(10), col, U.JOBS[m.job], 1)
                        if cfg.names then G.tag(dl, sx + S(13), sy, m.name, col, 0.95) end
                    end
                end
            end
            soft()
            -- your target
            local tg = C.target
            local tsx, tsy
            if tg and same_zone and tg.floor == st.floor then tsx, tsy = to_screen(DATA.to_map(f, tg.x, tg.y)) end
            if tsx and (not bare or MM.inside(rect, tsx, tsy, S(2))) then
                local sx, sy = tsx, tsy
                -- (a party member targeted has their own dot and name: the ring goes round it)
                local member = false
                soft(sx, sy)
                for _, m in ipairs(C.party) do if m.name == tg.name then member = true end end
                G.reticle(dl, sx, sy, member and S(15) or S(9), P.danger, t, 1)
                if cfg.names and tg.name ~= '' and not member then G.tag(dl, sx + S(15), sy, tg.name, P.danger, 0.95) end
                soft()
            end
            -- you; out of view, a small arrow at the edge points the way to you
            if me_here then
                local sx, sy = to_screen(mmx, mmy)
                local inset = S(20)
                local seen
                local color, big = MM.arrow(bare)
                if bare then seen = MM.inside(rect, sx, sy, inset)
                else seen = sx >= x + inset and sx <= x + w - inset and sy >= y + inset and sy <= y + h - inset end
                if not seen then
                    local ex, ey = math.max(x + inset, math.min(x + w - inset, sx)), math.max(y + inset, math.min(y + h - inset, sy))
                    if bare and cfg.bare_shape == 'circle' then
                        local dx, dy = sx - x - w / 2, sy - y - h / 2
                        local reach = (w / 2 - inset) / math.max(1, math.sqrt(dx * dx + dy * dy))
                        ex, ey = x + w / 2 + dx * reach, y + h / 2 + dy * reach
                    end
                    -- (beside the controls and the floors, not under them)
                    local bar, fl = nil, nil
                    if not bare and M.floats then bar, fl = M.floats[1], M.floats[2] end
                    if bar and ex > bar[1] - S(16) and ey > bar[2] - S(16) then ey = bar[2] - S(18) end
                    if fl and ex > fl[1] - S(16) and ey < fl[2] + fl[4] + S(16) then ex = fl[1] - S(18) end
                    local ang = math.atan2(sy - ey, sx - ex)
                    dl:AddCircleFilled({ ex, ey }, S(14) * math.min(big, 1.4), u32(P.bg, 0.8), 24)
                    G.arrow(dl, ex, ey, S(8) * math.min(big, 1.4), ang, color, t, 1)
                else
                    G.arrow(dl, sx, sy, S(11) * big, me.heading + V.a, color, t, 1)
                end
            end
        end
        if #labels > 0 then
            local top = y + S(4) + (rulers and S(26) or 0)
            for _, lb in ipairs(labels) do
                local tw, th = U.measure(lb.text, F.semi, T.small)
                local lw, lh = tw + S(12), th + S(6)
                local lx = math.max(x + S(4), math.min(x + w - lw - S(4), lb.cx - lw / 2))
                local cy = lb.above - lh / 2
                if cy - lh / 2 < top then cy = lb.below + lh / 2 end
                G.tag(dl, lx, cy, lb.text, lb.color, lb.alpha, F.semi, T.small)
            end
        end
        -- the controller's pointer
        if pad_cursor and PAD.shown() then
            local cx, cy = pad_cursor.x, pad_cursor.y
            local col = over and '#FFD166' or '#FFFFFF'
            dl:AddCircle({ cx, cy }, S(11), u32('#000000', 0.6), 32, S(3.5))
            dl:AddCircle({ cx, cy }, S(11), u32(col, 0.95), 32, S(1.6))
            for i = 0, 3 do
                local c, s = math.cos(i * math.pi / 2), math.sin(i * math.pi / 2)
                dl:AddLine({ cx + c * S(5), cy + s * S(5) }, { cx + c * S(17), cy + s * S(17) }, u32(col, 0.95), S(1.6))
            end
        end

        U.set_window_alpha(C.win_alpha or 1)
        -- the grid's letters and numbers, along the edges while the map's own are out of view
        if rulers and f and M.tex then
            local band = S(18)
            dl:AddRectFilledMultiColor({ x, y }, { x + w, y + band * 1.6 }, u32('#000000', 0.55), u32('#000000', 0.55), u32('#000000', 0), u32('#000000', 0))
            dl:AddRectFilledMultiColor({ x, y }, { x + band * 1.8, y + h }, u32('#000000', 0.55), u32('#000000', 0), u32('#000000', 0), u32('#000000', 0.55))
            for c = 0, 14 do
                local sx = to_screen(16 + 32 * c + 16, 0)
                if sx > x + band * 1.8 and sx < x + w - S(10) then
                    U.text_center(dl, sx - S(10), y + band / 2 + S(2), S(20), string.char(65 + c), '#FFFFFF', F.bold, T.tiny, 0.9)
                end
            end
            for rw = 1, 15 do
                local _, sy = to_screen(0, 16 + 32 * (rw - 1) + 16)
                if sy > y + band * 1.6 and sy < y + h - S(10) then
                    U.text_center(dl, x + S(2), sy, S(20), tostring(rw), '#FFFFFF', F.bold, T.tiny, 0.9)
                end
            end
        end
        dl:PopClipRect()
        if bare then
            MM.frame(dl, rect, V.a, turning)
            -- (your position: as clear as your arrow while the map fades as you move)
            U.set_window_alpha(C.mark_alpha or C.win_alpha or 1)
            MM.position(dl, rect)
            U.set_window_alpha(C.win_alpha or 1)
        end

        local over_ui = false
        -- (the floors, the zoom buttons and the readout: CV.floor_control, CV.floating and CV.toolbar)
        M.read, M.read_pos = nil, nil
        if f and pointing and hmx >= 16 and hmx < SIZE - 16 and hmy >= 16 and hmy < SIZE - 16 then
            local wx, wy = DATA.to_world(f, hmx, hmy)
            M.read_pos = '(' .. DATA.grid_of_map(hmx, hmy) .. ')' -- (all the minimap shows)
            M.read = string.format('%s    X %.0f   Y %.0f', M.read_pos, wx, wy)
        end
        M.me_here = me_here
        M.me_pos = me_here and '(' .. DATA.grid_of_map(mmx, mmy) .. ')' or nil
        if M.save_soon and clock() > M.save_soon then M.save_soon = nil C.save() end

        draw_card(dl, t)
        if M.card_rect and st.sel and M.card_open then
            local c = M.card_rect
            if mx >= c[1] and mx <= c[1] + c[3] and my >= c[2] and my <= c[2] + c[4] then over_ui = true end
        end
        -- (the Monsters tab's page over the map's right side: the map leaves the pointer to it)
        local pr = not bare and C.page_rect
        if pr and mx >= pr[1] and mx <= pr[1] + pr[3] and my >= pr[2] and my <= pr[2] + pr[4] then over_ui = true end
        -- (and so it does to the controls floating on it)
        for _, b in ipairs((bare and M.bare_floats) or (not bare and M.floats) or {}) do
            if mx >= b[1] and mx <= b[1] + b[3] and my >= b[2] and my <= b[2] + b[4] then over_ui = true end
        end
        M.over_ui = over_ui
        context_menu()
    end

    ---------------------------------------------------------------------------
    -- The map's controls, in small panels floating over it: the zone's floors down its right side, the rest at its
    -- bottom right. The minimap's hang off its picture instead (minimap.lua).
    ---------------------------------------------------------------------------

    -- How strongly the minimap's strips show: they come with the pointer (anywhere over the map or the strips) and go
    -- with it, and never show while the map lets the mouse through
    function CV.ui_alpha(x, y, w, h, dt)
        local mx, my = imgui.GetMousePos()
        local inside = mx >= x and mx <= x + w and my >= y and my <= y + h and not C.pass and not MM.covered(mx, my)
        M.ui_f = U.lerp(M.ui_f or 0, inside and 1 or 0, math.min(1, dt * 10))
        return M.ui_f
    end

    -- the window's floors: buttons down its right side (CV.floating); the minimap's: small pills, a number each, on its
    -- picture (CV.floor_control)
    local FLOOR_W, FLOOR_H, FLOOR_GAP, FLOOR_LIST = 26, 22, 3, 170
    local function floors()
        local zone = st.zone and DATA.zones[st.zone]
        return zone and #zone.floors > 1 and zone.floors or nil
    end

    -- a floor picked: on the minimap your own is where you are, followed again; another is shown where it was last
    -- looked at (its middle the first time), at the zoom it was at (a floor is the same zone: its zoom isn't put back
    -- to the whole map). Where each floor was looked at is kept while the game runs.
    M.floor_at = M.floor_at or {}
    local function pick_floor(floor)
        local me = C.me
        if st.zone and st.floor then M.floor_at[st.zone .. ':' .. st.floor] = { V.tx, V.ty } end
        if M.bare and me.ok and me.zone == st.zone and me.floor == floor then C.here(nil, true) return end
        local was = M.floor_at[st.zone .. ':' .. floor]
        C.show(st.zone, floor, { at = was and { was[1], was[2] } or { SIZE / 2, SIZE / 2 }, keep_zoom = true })
    end

    -- The minimap's pill: its number with the same room on every side of the ink (3 px), on black at 90%, corners of 2 px,
    -- each as wide as the widest number, 2 px apart. Measured again only when the size it's drawn at changes.
    local PILL_PAD, PILL_ROUND, PILL_GAP = 3, 2, 2
    local function pill()
        local px = math.max(6, math.floor(S(T.small) + 0.5))
        local p = M.pill
        if p and p.px == px then return p end
        local function whole(n) return math.max(1, math.floor(S(n) + 0.5)) end
        local pad = whole(PILL_PAD)
        local ink, iw, y0, y1 = {}, 0, math.huge, -math.huge
        for d = 1, 9 do
            local a, b, c, e = MM.ink(tostring(d), F.semi, px)
            ink[d] = { a, c }
            iw = math.max(iw, c - a)
            y0, y1 = math.min(y0, b), math.max(y1, e)
        end
        p = { px = px, pad = pad, ink = ink, y0 = y0, w = iw + pad * 2, h = (y1 - y0) + pad * 2, gap = whole(PILL_GAP), round = whole(PILL_ROUND) }
        M.pill = p
        return p
    end
    function CV.pill_h() return pill().h end

    -- a floor's button: the window's, or (small) the minimap's pill
    local function floor_button(dl, i, fl, n, bx, by, small)
        local me = C.me
        local on = fl.floor == st.floor
        local mine = me.ok and me.zone == st.zone and me.floor == fl.floor
        local p = small and pill() or nil
        local bw, bh, round
        if p then bw, bh, round = p.w, p.h, p.round else bw, bh, round = S(FLOOR_W), S(FLOOR_H), S(7) end
        imgui.SetCursorScreenPos({ bx, by })
        local pressed, hovered, hv = U.hit(key('##vm_floor' .. i), bw, bh, round)
        if p then
            dl:AddRectFilled({ bx, by }, { bx + bw, by + bh }, u32('#000000', 0.9), round)
            if on then
                dl:AddRectFilled({ bx, by }, { bx + bw, by + bh }, u32(P.accent, 0.85), round)
            elseif hv > 0 then
                dl:AddRectFilled({ bx, by }, { bx + bw, by + bh }, u32(P.text, 0.15 * hv), round)
            end
            local ink = p.ink[i] or p.ink[1]
            local tx = math.floor(bx + (bw - (ink[2] - ink[1])) / 2 - ink[1] + 0.5)
            U.text(dl, tx, by + p.pad - p.y0, tostring(i), on and P.text or mix(P.dim, P.text, hv), F.semi, p.px / U.scale())
            if mine then -- (you're on this one: a dot on the middle of its bottom edge)
                local r = math.max(1.5, S(2))
                dl:AddCircleFilled({ bx + bw / 2, by + bh }, r + 1, u32('#000000', 0.9), 12)
                dl:AddCircleFilled({ bx + bw / 2, by + bh }, r, u32(P.cyan), 12)
            end
        else
            if on then
                dl:AddRectFilled({ bx, by }, { bx + bw, by + bh }, u32(P.accent, 0.32), round)
                dl:AddRect({ bx, by }, { bx + bw, by + bh }, u32(P.accent, 0.95), round, 15, 1)
            else
                dl:AddRectFilled({ bx, by }, { bx + bw, by + bh }, u32(P.text, 0.05 + 0.1 * hv), round)
                dl:AddRect({ bx, by }, { bx + bw, by + bh }, u32(P.line, 0.9 + 0.1 * hv), round, 15, 1)
            end
            U.text_center(dl, bx, by + bh / 2, bw, tostring(i), on and P.text or mix(P.dim, P.text, hv), F.semi, T.small)
            if mine then
                dl:AddCircleFilled({ bx + bw - S(4), by + S(4) }, S(3.5), u32(P.cyan), 12)
                dl:AddCircle({ bx + bw - S(4), by + S(4) }, S(3.5), u32(P.bg), 12, 1)
            end
        end
        if hovered then G.tip('Map ' .. i .. ' of ' .. n .. (mine and ' (you are here)' or '')) end
        if pressed and (not on or (M.bare and mine and not st.follow)) then pick_floor(fl.floor) end
    end

    -- the minimap's controls on its picture (its floors, and its status bar), as { x, y, w, h }s: the map leaves the pointer to them
    function CV.bare_floats(list) M.bare_floats = list end

    -- The minimap's floors, in a line: a pill each up to six, a drop-down past that (some zones have eighteen maps).
    -- How wide that is, 0 for a zone of one map.
    function CV.floor_width()
        local list = floors()
        if list == nil then return 0 end
        if #list > 6 then return S(FLOOR_LIST) end
        local p = pill()
        return #list * (p.w + p.gap) - p.gap
    end

    -- draws them, centred on cy from x
    function CV.floor_control(dl, x, cy)
        local list, me = floors(), C.me
        if list == nil then return end
        if #list <= 6 then
            local p = pill()
            for i, fl in ipairs(list) do floor_button(dl, i, fl, #list, x + (i - 1) * (p.w + p.gap), math.floor(cy - p.h / 2), true) end
            return
        end
        local options = {}
        for i, fl in ipairs(list) do
            local mine = me.ok and me.zone == st.zone and me.floor == fl.floor
            options[i] = { id = fl.floor, name = 'Map ' .. i .. ' of ' .. #list .. (mine and '  ·  you are here' or '') }
        end
        local pick = G.dropdown(dl, key('##vm_floor_pick'), x, cy, S(FLOOR_LIST), options, st.floor)
        if pick ~= st.floor then pick_floor(pick) end
    end

    -- the buttons themselves, each at a place
    local BTN, ZOOM_W, BTN_GAP = 22, 36, 3
    local function fit_button(dl, bx, by)
        if G.map_button(dl, key('##vm_zfit'), bx, by, S(BTN), S(BTN), G.CP.expand, nil, false, 'The whole map') then CV.fit() end
    end
    local function zoom_button(dl, bx, by, closer)
        local r = V.rect
        if G.map_button(dl, key(closer and '##vm_zin' or '##vm_zout'), bx, by, S(BTN), S(BTN), closer and G.CP.plus or G.CP.minus, nil, false,
            closer and 'Zoom in' or 'Zoom out') and r then zoom(closer and 1.5 or 1 / 1.5, r.x + r.w / 2, r.y + r.h / 2) end
    end
    local function zoom_text(dl, bx, cy)
        U.text_center(dl, bx, cy, S(ZOOM_W), string.format('%d%%', math.floor(V.tz / math.max(0.0001, V.fit) * 100 + 0.5)), P.dim, F.semi, T.tiny)
    end
    local function find_button(dl, bx, by, bare)
        local me = C.me
        if G.map_button(dl, key('##vm_findme'), bx, by, S(BTN), S(BTN), G.CP.locate, nil, M.me_here and st.follow, me.ok and 'Find me' or nil) and me.ok then
            C.here(nil, bare == true)
        end
    end
    local function max_button(dl, bx, by)
        if G.map_button(dl, key('##vm_max'), bx, by, S(BTN), S(BTN), G.CP.maximize, nil, false, 'Maximize Map' .. C.KEYS.hint('key')) then
            C.KEYS.fire = 'max'
        end
    end

    -- Find me, zoom and the whole map, in a line that ends at x1. Returns where it starts.
    local function controls(dl, x1, cy, bare)
        local bs = S(BTN)
        local by = cy - bs / 2
        local bx = x1 - bs
        fit_button(dl, bx, by)
        bx = bx - bs - S(BTN_GAP)
        zoom_button(dl, bx, by, true)
        bx = bx - S(ZOOM_W)
        zoom_text(dl, bx, cy)
        bx = bx - bs
        zoom_button(dl, bx, by, false)
        bx = bx - bs - S(BTN_GAP)
        find_button(dl, bx, by, bare)
        return bx
    end

    -- The minimap's status bar, under or over its picture: at the left the pointer's square, at the right the controls and, past a
    -- line, the way back to the window (its header's minimize button came here).
    function CV.toolbar(dl, x, y, w, h)
        local cy, bs = y + h / 2, S(BTN)
        max_button(dl, x + w - bs, cy - bs / 2)
        local lx = x + w - bs - S(6)
        dl:AddLine({ lx, cy - S(8) }, { lx, cy + S(8) }, u32(P.line, 0.9), 1)
        local bx = controls(dl, lx - S(6), cy, true)
        if M.read_pos then
            U.text_mid(dl, x + S(6), cy, M.read_pos, P.text, F.semi, T.small)
        elseif M.me_pos then -- (with the pointer elsewhere: yours)
            U.text_mid(dl, x + S(6), cy, M.me_pos, P.cyan, F.semi, T.small)
        elseif bx - x > S(430) then
            U.text_mid(dl, x + S(6), cy, 'Drag to move   ·   wheel to zoom   ·   right-click for a menu', P.faint, F.text, T.tiny)
        end
    end

    -- The same standing at its side: the square at the top (without its brackets, which there's no room for), the rest from
    -- the bottom up.
    CV.COLUMN_H = 184 -- (the least it takes, with 6 over and under it)
    function CV.toolbar_upright(dl, x, y, w, h)
        local cx, bs = x + w / 2, S(BTN)
        local bx, by = cx - bs / 2, y + h - bs
        max_button(dl, bx, by)
        local ly = by - S(6)
        dl:AddLine({ cx - S(8), ly }, { cx + S(8), ly }, u32(P.line, 0.9), 1)
        by = ly - S(6) - bs
        fit_button(dl, bx, by)
        by = by - S(BTN_GAP) - bs
        zoom_button(dl, bx, by, false)
        by = by - S(16)
        zoom_text(dl, cx - S(ZOOM_W) / 2, by + S(8))
        by = by - bs
        zoom_button(dl, bx, by, true)
        by = by - S(BTN_GAP) - bs
        find_button(dl, bx, by, true)
        local at = M.read_pos or M.me_pos
        if at then U.text_center(dl, x, y + S(9), w, at:sub(2, -2), M.read_pos and P.text or P.cyan, F.semi, T.small) end
    end

    -- A panel floating over the map. With a key it keeps the mouse from the map under it (what's drawn after lies over
    -- the panel), and the map knows it's there: M.floats.
    local function float(dl, key, x, y, w, h)
        if key then
            imgui.SetCursorScreenPos({ x, y })
            imgui.SetNextItemAllowOverlap()
            imgui.InvisibleButton(key, { w, h })
            M.floats[#M.floats + 1] = { x, y, w, h }
        end
        U.shadow(dl, x, y, w, h, S(10), 1)
        U.panel(dl, x, y, w, h, P.glass, 0.92, S(10), P.line)
    end

    -- What floats over the window's map: the controls at its bottom right, the zone's floors down its right side, and
    -- what the pointer is on at its bottom left.
    function CV.floating(dl)
        local r = V.rect
        if r == nil then return end
        M.floats = {}
        local pad, edge, h = S(6), S(10), S(BTN + 8)
        local w = S(BTN * 4 + BTN_GAP * 2 + ZOOM_W) + S(8)
        local x, y = r.x + r.w - edge - w, r.y + r.h - edge - h
        float(dl, '##vm_float', x, y, w, h)
        controls(dl, x + w - S(4), y + h / 2, false)

        -- (a column, or as many as the map's height asks for: a zone may have eighteen)
        local list = floors()
        if list then
            local step_x, step_y = S(FLOOR_W + FLOOR_GAP), S(FLOOR_H + FLOOR_GAP)
            local room = y - S(8) - (r.y + edge) - pad * 2 + S(FLOOR_GAP)
            local rows = math.max(1, math.min(#list, math.floor(room / step_y)))
            local cols = math.ceil(#list / rows)
            rows = math.ceil(#list / cols)
            local fw, fh = cols * step_x - S(FLOOR_GAP) + pad * 2, rows * step_y - S(FLOOR_GAP) + pad * 2
            local fx, fy = r.x + r.w - edge - fw, r.y + edge
            float(dl, '##vm_floors', fx, fy, fw, fh)
            for i, fl in ipairs(list) do
                floor_button(dl, i, fl, #list, fx + pad + math.floor((i - 1) / rows) * step_x, fy + pad + ((i - 1) % rows) * step_y)
            end
        end

        if M.read then
            local rh = S(26)
            local rw = U.measure(M.read, F.semi, T.tiny) + S(20)
            local rx, ry = r.x + edge, r.y + r.h - edge - rh
            if rx + rw + S(8) > x then ry = y - S(6) - rh end -- (over the controls, where the map is narrow)
            float(dl, nil, rx, ry, rw, rh)
            U.text_mid(dl, rx + S(10), ry + rh / 2, M.read, P.text, F.semi, T.tiny)
        end
    end

    return CV
end
