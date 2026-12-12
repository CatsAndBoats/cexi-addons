-- Drawing that the kit (ui.lua) hasn't got: icons by code point, hints, the text box (VanaRadio's), and VanaCam's own
-- controls, which are the kit's made smaller: a row here is 26 units tall, so a page of sliders stays a small window
-- beside the picture being taken.
local imgui = vana.imgui
local U = require('ui')
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix

local G = {}

-- Font Awesome code points the window uses
G.CP = {
    camera = 0xF030, video = 0xF03D, film = 0xF008, play = 0xF04B, pause = 0xF04C, stop = 0xF04D, rewind = 0xF048,
    power = 0xF011, xmark = 0xF00D, minimize = 0xF2D1, gear = 0xF013, sliders = 0xF1DE, eye = 0xF06E, eye_off = 0xF070,
    magnet = 0xF076, sun = 0xF185, moon = 0xF186, palette = 0xF53F, cube = 0xF1B2, layers = 0xF5FD, gauge = 0xF3FD,
    tag = 0xF02B, tree = 0xF1BB, seedling = 0xF4D8, folder = 0xF07B, pen = 0xF304, plus = 0xF067, trash = 0xF2ED,
    info = 0xF05A, wind = 0xF72E, loop = 0xF363, pin = 0xF3C5, curve = 0xF55B, route = 0xF4D7, clock = 0xF017,
    hourglass = 0xF252, locate = 0xF601, ease = 0xF1FE, cloud_sun = 0xF6C4, bullseye = 0xF140, crosshairs = 0xF05B,
    arrows_h = 0xF07E, droplet = 0xF043, fire = 0xF06D, water = 0xF773, lightbulb = 0xF0EB, person = 0xF183,
    list = 0xF03A, half = 0xF042, star = 0xF005, check = 0xF00C, undo = 0xF0E2, chev_down = 0xF078,
    chev_right = 0xF054, chev_left = 0xF053, image = 0xF03E, grid = 0xF00A, expand = 0xF065, bookmark = 0xF02E,
    keyboard = 0xF11C, orbit = 0xF021, user = 0xF007, magic = 0xF0D0, crop = 0xF125, stopwatch = 0xF2F2,
    walking = 0xF554, warn = 0xF071, lens = 0xF002,
}
local CP = G.CP

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end
G.clamp = clamp

local glyphs = { str = {}, mid = {}, scale = nil }
local function utf8(c)
    local s = glyphs.str[c]
    if s == nil then
        s = string.char(224 + math.floor(c / 4096), 128 + math.floor(c / 64) % 64, 128 + c % 64)
        glyphs.str[c] = s
    end
    return s
end

-- an icon centred on (cx, cy); size in the kit's units
function G.icon(dl, cx, cy, cp, color, size, alpha)
    if glyphs.scale ~= U.scale() then glyphs.mid, glyphs.scale = {}, U.scale() end
    local px = S(size)
    local key = cp * 4096 + math.floor(px * 4 + 0.5)
    local c = glyphs.mid[key]
    if c == nil then
        local gx, gy
        local ok, baked = pcall(F.icons.GetFontBaked, F.icons, px)
        if ok and baked then
            local ok2, g = pcall(baked.FindGlyph, baked, cp)
            if ok2 and g and g.X1 > g.X0 then gx, gy = (g.X0 + g.X1) / 2, (g.Y0 + g.Y1) / 2 end
        end
        if gx == nil then
            local w, h = U.measure(utf8(cp), F.icons, size)
            gx, gy = w / 2, h / 2
        end
        c = { gx, gy }
        glyphs.mid[key] = c
    end
    dl:AddText(F.icons, px, { cx - c[1], cy - c[2] }, u32(color, alpha), utf8(cp))
end

-- values eased between frames, by key (a switch's knob, a tab's pill)
local eased, frame_dt = {}, 0.016
function G.frame(dt) frame_dt = dt end
local function ease(key, target, rate)
    local v = eased[key]
    if v == nil then v = target end
    v = v + (target - v) * math.min(1, frame_dt * (rate or 14))
    if math.abs(target - v) < 0.002 then v = target end
    eased[key] = v
    return v
end
G.ease = ease

-------------------------------------------------------------------------------
-- A hint by the pointer for the thing it is on: said while drawing, drawn by G.draw_tip at the frame's end over
-- everything (ImGui's own tooltip comes without its background in this theme). Long ones wrap.
-------------------------------------------------------------------------------

local TIP = { text = nil, shown = nil, since = 0, alpha = 0, lines = nil, scale = nil, w = 0 }
function G.tip(text) TIP.text = text end
function G.draw_tip(dt)
    local text = TIP.text
    TIP.text = nil
    if text ~= TIP.shown then TIP.shown, TIP.since, TIP.lines = text, U.clock(), nil end
    if text == nil then TIP.alpha = 0 return end
    -- (a moment's rest on the thing first, so a pointer crossing the window doesn't trail hints)
    if U.clock() - TIP.since < 0.4 then return end
    TIP.alpha = math.min(1, TIP.alpha + dt * 8)
    if TIP.lines == nil or TIP.scale ~= U.scale() then
        TIP.lines, TIP.scale, TIP.w = {}, U.scale(), 0
        for para in (text .. '\n'):gmatch('(.-)\n') do
            for _, line in ipairs(U.wrap(para, F.text, T.small, S(300))) do
                TIP.lines[#TIP.lines + 1] = line
                TIP.w = math.max(TIP.w, (U.measure(line, F.text, T.small)))
            end
        end
    end
    local dl = imgui.GetForegroundDrawList()
    local mx, my = imgui.GetMousePos()
    local lh = S(17)
    local w, h = TIP.w + S(20), #TIP.lines * lh + S(10)
    local sw, sh = vana.ui.screen()
    local x, y = mx + S(14), my + S(20)
    if x + w > sw - S(6) then x = mx - w - S(8) end
    if y + h > sh - S(6) then y = my - h - S(10) end
    local a = TIP.alpha
    dl:AddRectFilled({ x, y + S(2) }, { x + w, y + h + S(2) }, u32('#000000', 0.35 * a), S(8))
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.glass, 0.98 * a), S(8))
    dl:AddRect({ x, y }, { x + w, y + h }, u32(mix(P.accent, P.line, 0.5), 0.95 * a), S(8), 15, 1)
    for i, line in ipairs(TIP.lines) do
        U.text(dl, x + S(10), y + S(5) + (i - 1) * lh, line, P.text, F.text, T.small, a)
    end
end

-- whether the pointer is in a rectangle
function G.over(x, y, w, h)
    local mx, my = imgui.GetMousePos()
    return mx >= x and mx < x + w and my >= y and my < y + h
end

-------------------------------------------------------------------------------
-- Buttons
-------------------------------------------------------------------------------

-- a round button with one of those icons
function G.icon_button(dl, key, x, y, size, cp, color, tip, on)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, hovered, hv = U.hit(key, size, size, size / 2)
    local cx, cy = x + size / 2, y + size / 2
    dl:AddCircleFilled({ cx, cy }, size / 2, u32(color, (on and 0.2 or 0.08) + 0.16 * hv), 32)
    if hv > 0 or on then dl:AddCircle({ cx, cy }, size / 2, u32(color, on and 0.7 or 0.55 * hv), 32, 1) end
    G.icon(dl, cx, cy, cp, mix(color, P.text, 0.35 * hv), T.small)
    if hovered and tip then G.tip(tip) end
    return pressed, hovered
end

-- an icon alone, no box, that is on or off: the accent's while on, grey while it isn't. Returns whether it was pressed.
G.TOOL_W = 26
function G.tool(dl, key, x, cy, cp, on, enabled, tip)
    enabled = enabled ~= false
    local w, h = S(G.TOOL_W), S(24)
    imgui.SetCursorScreenPos({ x, cy - h / 2 })
    local pressed, hovered, hv = U.hit(key, w, h, S(7))
    if not enabled then hv = 0 end
    local lit = ease(key .. '.on', on and 1 or 0)
    if lit > 0.01 then dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(P.accent, 0.16 * lit), S(7)) end
    if hv > 0 then dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(P.accent, 0.45 * hv), S(7), 15, 1) end
    G.icon(dl, x + w / 2, cy, cp, mix(mix(P.faint, P.text, hv), mix(P.accent, P.cyan, hv), lit), T.small, enabled and 1 or 0.4)
    if hovered and tip then G.tip(tip) end
    return pressed and enabled
end

-- how wide a button of that label (and icon) is
function G.button_w(label, cp)
    local tw = label ~= '' and (U.measure(label, F.semi, T.small)) or 0
    return tw + (cp and S(13) + (label ~= '' and S(6) or 0) or 0) + S(20)
end

-- a button, 24 units tall, its middle on cy: 'solid' (filled with `color`), 'ghost' (outlined in it) or plain.
-- Returns whether it was pressed, and its width.
function G.button(dl, key, x, cy, label, cp, kind, color, enabled, tip, w)
    enabled = enabled ~= false
    color = color or P.accent
    w = w or G.button_w(label, cp)
    local h, r = S(24), S(8)
    local y = cy - h / 2
    imgui.SetCursorScreenPos({ x, y })
    local pressed, hovered, hv = U.hit(key, w, h, r)
    if not enabled then hv = 0 end
    local a = enabled and 1 or 0.4
    if kind == 'solid' then
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(color, a), r)
        dl:AddRectFilledMultiColor({ x + r / 2, y }, { x + w - r / 2, y + h }, u32('#FFFFFF', 0.14 * a), u32('#FFFFFF', 0.08 * a), u32(P.ink, 0.12 * a), u32(P.ink, 0.06 * a))
        dl:AddRect({ x, y }, { x + w, y + h }, u32('#FFFFFF', (0.18 + 0.2 * hv) * a), r, 15, 1)
        if hv > 0 then dl:AddRect({ x - S(2), y - S(2) }, { x + w + S(2), y + h + S(2) }, u32(color, 0.45 * hv), r + S(2), 15, S(2)) end
    elseif kind == 'ghost' then
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(color, (0.07 + 0.12 * hv) * a), r)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(color, (0.35 + 0.5 * hv) * a), r, 15, 1)
    else
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(P.card, P.card_hi, hv), a), r)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(P.line, a), r, 15, 1)
    end
    if enabled then U.draw_ripples(dl, key, x, y, w, h, kind == 'solid' and '#FFFFFF' or color) end
    local fg = kind == 'solid' and P.ink or (kind == 'ghost' and color or P.text)
    local tw, th = 0, S(T.small)
    if label ~= '' then tw, th = U.measure(label, F.semi, T.small) end
    local iw = cp and (S(13) + (label ~= '' and S(6) or 0)) or 0
    local sx = x + (w - tw - iw) / 2
    if cp then G.icon(dl, sx + S(6.5), cy, cp, fg, T.tiny, a) end
    if label ~= '' then U.text(dl, sx + iw, cy - th / 2, label, fg, F.semi, T.small, a) end
    if pressed and enabled then U.ripple_at(key) end
    if hovered and tip then G.tip(tip) end
    return pressed and enabled, w
end

-- a small pill that is picked or not (a preset, a choice among a few). Returns whether it was pressed, and its width.
function G.chip(dl, key, x, cy, label, on, color, enabled, tip)
    enabled = enabled ~= false
    color = color or P.accent
    local tw = U.measure(label, F.semi, T.tiny)
    local w, h = tw + S(16), S(20)
    local y = cy - h / 2
    imgui.SetCursorScreenPos({ x, y })
    local pressed, hovered, hv = U.hit(key, w, h, h / 2)
    if not enabled then hv = 0 end
    local a = enabled and 1 or 0.4
    if on then
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(color, 0.28 * a), h / 2)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(color, 0.95 * a), h / 2, 15, 1)
    else
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(color, (0.05 + 0.1 * hv) * a), h / 2)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(color, (0.22 + 0.4 * hv) * a), h / 2, 15, 1)
    end
    U.text_center(dl, x, cy, w, label, on and mix(color, P.text, 0.35) or mix(color, P.dim, 0.45 - 0.3 * hv), F.semi, T.tiny, a)
    if hovered and tip then G.tip(tip) end
    return pressed and enabled, w
end

-- a row of chips, one of them picked: items { { id, label[, tip] }... }. Wraps to the width. Returns the id pressed (or
-- nil) and the y its last line ends at.
function G.chips(dl, key, x, cy, w, items, value, color, enabled)
    local cx, picked = x, nil
    for i, item in ipairs(items) do
        local cw = U.measure(item[2], F.semi, T.tiny) + S(16)
        if cx > x and cx + cw > x + w then
            cx, cy = x, cy + S(24)
        end
        if G.chip(dl, key .. i, cx, cy, item[2], item[1] == value, color, enabled, item[3]) then picked = item[1] end
        cx = cx + cw + S(5)
    end
    return picked, cy + S(13)
end

-------------------------------------------------------------------------------
-- A row's name, and the controls beside it
-------------------------------------------------------------------------------

-- the name: its icon (the accent's when `lit`) and its words; `tip` over them
function G.label(dl, x, cy, cp, label, lit, enabled, tip, w)
    local a = enabled == false and 0.45 or 1
    if cp then G.icon(dl, x + S(7), cy, cp, lit and P.accent or P.faint, T.tiny, a) end
    U.text_mid(dl, x + S(20), cy, label, lit and P.text or mix(P.dim, P.text, 0.45), F.text, T.small, a)
    if tip and G.over(x, cy - S(12), w or S(100), S(24)) then G.tip(tip) end
end

-- A slider: the track, its value after it and (o.reset not nil) a reset arrow, lit while o.reset is true. o: step,
-- text (what the value reads) or fmt, enabled, marks (values ticked on the track), alpha. Returns the value, whether it
-- moved, whether it was let go, and whether reset was pressed.
G.VALUE_W, G.RESET_W = 44, 18
function G.slider(dl, key, x, cy, w, value, min, max, o)
    o = o or {}
    local enabled = o.enabled ~= false
    local a = (enabled and 1 or 0.4) * (o.alpha or 1)
    local reset_w = o.reset ~= nil and S(G.RESET_W) or 0
    local tw = math.max(S(30), w - S(G.VALUE_W) - reset_w - S(6))
    imgui.SetCursorScreenPos({ x - S(6), cy - S(11) })
    local _, _, hv = U.hit(key, tw + S(12), S(22))
    local active = enabled and imgui.IsItemActive()
    local released = enabled and imgui.IsItemDeactivated()
    local changed = false
    if active then
        local mx = imgui.GetMousePos()
        local v = min + (max - min) * clamp((mx - x) / tw, 0, 1)
        if o.step then v = min + math.floor((v - min) / o.step + 0.5) * o.step end
        v = clamp(v, min, max)
        if math.abs(v - value) > 1e-9 then value, changed = v, true end
    end
    if not enabled then hv = 0 end
    local f = max > min and clamp((value - min) / (max - min), 0, 1) or 0
    local th = S(4)
    dl:AddRectFilled({ x, cy - th / 2 }, { x + tw, cy + th / 2 }, u32(P.well, a), th / 2)
    dl:AddRect({ x, cy - th / 2 }, { x + tw, cy + th / 2 }, u32(P.line, a), th / 2, 15, 1)
    if o.marks then
        for _, m in ipairs(o.marks) do
            local mx = x + tw * clamp((m - min) / (max - min), 0, 1)
            dl:AddLine({ mx, cy - S(6) }, { mx, cy + S(6) }, u32(P.faint, 0.7 * a), 1)
        end
    end
    if f > 0 then
        dl:AddRectFilledMultiColor({ x, cy - th / 2 }, { x + tw * f, cy + th / 2 }, u32(P.accent, a), u32(P.cyan, a), u32(P.cyan, a), u32(P.accent, a))
    end
    local kx = x + tw * f
    local grab = math.max(hv, active and 1 or 0)
    local kr = S(5.5) + S(1.5) * grab
    if grab > 0 then dl:AddCircleFilled({ kx, cy }, kr + S(4), u32(P.cyan, 0.18 * grab), 24) end
    dl:AddCircleFilled({ kx, cy + 1 }, kr, u32(P.ink, 0.5 * a), 24)
    dl:AddCircleFilled({ kx, cy }, kr, u32(active and P.cyan or '#F4F6FB', a), 24)
    local label = o.text or string.format(o.fmt or '%.2f', value)
    local lw = U.measure(label, F.semi, T.tiny)
    U.text_mid(dl, x + tw + S(6) + S(G.VALUE_W) - lw - S(2), cy, label, active and P.cyan or P.dim, F.semi, T.tiny, a)
    local reset = false
    if o.reset ~= nil then
        local rx = x + w - reset_w
        imgui.SetCursorScreenPos({ rx, cy - S(10) })
        local pressed, hovered, rv = U.hit(key .. '.reset', reset_w, S(20), S(6))
        local can = o.reset == true and enabled
        G.icon(dl, rx + reset_w / 2, cy, CP.undo, can and mix(P.accent, P.cyan, rv) or P.faint, T.tiny - 1, can and 1 or 0.35)
        if hovered and can then G.tip(o.reset_tip or 'Put it back') end
        reset = pressed and can
    end
    return value, changed, released, reset
end

-- a switch: returns its state, and whether it was pressed
G.SWITCH_W = 30
function G.switch(dl, key, x, cy, on, enabled, tip)
    enabled = enabled ~= false
    local w, h = S(G.SWITCH_W), S(16)
    imgui.SetCursorScreenPos({ x, cy - S(11) })
    local pressed, hovered, hv = U.hit(key, w, S(22), h / 2, { x = x, y = cy - h / 2, w = w, h = h })
    local changed = pressed and enabled
    if changed then on = not on end
    if not enabled then hv = 0 end
    local a = enabled and 1 or 0.4
    local t = ease(key, on and 1 or 0)
    dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(mix(P.well, P.accent, t), a), h / 2)
    dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(mix(P.line, P.accent, math.max(t, hv * 0.6)), a), h / 2, 15, 1)
    local kx = x + h / 2 + (w - h) * t
    dl:AddCircleFilled({ kx, cy + 1 }, h / 2 - S(2.5), u32(P.ink, 0.5 * a), 20)
    dl:AddCircleFilled({ kx, cy }, h / 2 - S(2.5), u32(mix('#C9CEDB', '#FFFFFF', t), a), 20)
    if hovered and tip then G.tip(tip) end
    return on, changed
end

-- A list to pick from, shown as its pick: options { { id, name } | { header = name }... }. The list scrolls when it's
-- long (an animation's). Returns the pick, and whether it changed.
function G.select(dl, key, x, cy, w, options, value, enabled, tip)
    enabled = enabled ~= false
    local h, r = S(24), S(7)
    imgui.SetCursorScreenPos({ x, cy - h / 2 })
    local pressed, hovered, hv = U.hit(key, w, h, r)
    if not enabled then hv = 0 end
    local a = enabled and 1 or 0.4
    local name = '-'
    for _, o in ipairs(options) do
        if o.header == nil and o[1] == value then name = o[2] end
    end
    dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(mix(P.well, P.card_hi, 0.4 * hv), a), r)
    dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(mix(P.line, P.accent, hv), a), r, 15, 1)
    U.text_mid(dl, x + S(9), cy, U.fit(name, F.text, T.small, w - S(32)), P.text, F.text, T.small, a)
    G.icon(dl, x + w - S(12), cy, CP.chev_down, mix(P.dim, P.text, hv), T.tiny - 2, a)
    if hovered and tip then G.tip(tip) end
    if pressed and enabled then imgui.OpenPopup(key) end
    local changed = false
    local _, sh = vana.ui.screen()
    local list_w = math.max(w, S(150))
    local list_h = math.min(#options * S(21) + S(12), S(290))
    local py = cy + h / 2 + S(3)
    if py + list_h > sh - S(6) then py = math.max(S(6), cy - h / 2 - S(3) - list_h) end
    imgui.SetNextWindowPos({ x, py })
    imgui.SetNextWindowSize({ list_w, list_h })
    imgui.PushStyleVar(2, { S(6), S(6) }) -- WindowPadding
    imgui.PushStyleVar(14, { S(6), S(3) }) -- ItemSpacing
    if imgui.BeginPopup(key) then
        local ok, err = pcall(U.with_font, F.text, T.small, function ()
            for i, o in ipairs(options) do
                if o.header ~= nil then
                    imgui.TextDisabled(o.header)
                elseif imgui.Selectable(o[2] .. '##' .. key .. i, o[1] == value) then
                    value, changed = o[1], true
                end
            end
        end)
        imgui.EndPopup()
        if not ok then
            imgui.PopStyleVar(2)
            error(err, 0)
        end
    end
    imgui.PopStyleVar(2)
    return value, changed
end

-- a value between two arrows: returns -1, 0 or 1 (an arrow pressed; held, it repeats)
G.STEPPER_W = 104
function G.stepper(dl, key, x, cy, text, enabled, w)
    enabled = enabled ~= false
    w = w or S(G.STEPPER_W)
    local h, r, aw = S(24), S(7), S(22)
    local a = enabled and 1 or 0.4
    dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(P.well, a), r)
    dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(P.line, a), r, 15, 1)
    local by = 0
    for i, side in ipairs({ { x, CP.chev_left, -1 }, { x + w - aw, CP.chev_right, 1 } }) do
        imgui.SetCursorScreenPos({ side[1], cy - h / 2 })
        local pressed, _, hv = U.hit(key .. i, aw, h, r)
        if not enabled then hv = 0 end
        G.icon(dl, side[1] + aw / 2, cy, side[2], mix(P.dim, P.cyan, hv), T.tiny - 1, a)
        if pressed and enabled then by = side[3] end
    end
    U.text_center(dl, x + aw, cy, w - aw * 2, U.fit(text, F.semi, T.small, w - aw * 2), P.text, F.semi, T.small, a)
    return by
end

-- A part's heading: a chevron that folds it, its name, a hairline to the right (short of `right_w`, where the part's own
-- switch goes). Returns the y its rows start at, and whether it was pressed.
G.SECTION_H = 24
function G.section(dl, key, x, y, w, label, folded, right_w)
    local h = S(G.SECTION_H)
    local cy = y + h / 2 + S(1)
    local hit_w = w - (right_w or 0)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, _, hv = U.hit(key, hit_w, h, S(6))
    G.icon(dl, x + S(6), cy, folded and CP.chev_right or CP.chev_down, mix(P.faint, P.accent2, 0.5 + 0.5 * hv), T.tiny - 2)
    U.text_mid(dl, x + S(16), cy, label, mix(P.accent2, P.text, 0.4 * hv), F.disp, T.small)
    local lw = U.measure(label, F.disp, T.small)
    local line_to = x + hit_w - (right_w and S(8) or 0)
    if x + S(16) + lw + S(10) < line_to then
        dl:AddLine({ x + S(16) + lw + S(10), cy }, { line_to, cy }, u32(P.line), 1)
    end
    return y + h, pressed
end

-- the tabs: cells of one width, each an icon and a word; tabs { { id, label, cp }... }. Returns the pick.
function G.tabs(dl, key, x, y, w, h, tabs, value)
    local cw = w / #tabs
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.well, 0.7), S(9))
    dl:AddRect({ x, y }, { x + w, y + h }, u32(P.line, 0.8), S(9), 15, 1)
    for i, tab in ipairs(tabs) do
        local tx = x + (i - 1) * cw
        imgui.SetCursorScreenPos({ tx, y })
        local pressed, _, hv = U.hit(key .. i, cw, h, S(7))
        if pressed then value = tab[1] end
        local t = ease(key .. i, value == tab[1] and 1 or 0)
        if t > 0.01 then
            dl:AddRectFilled({ tx + S(2), y + S(2) }, { tx + cw - S(2), y + h - S(2) }, u32(P.accent, 0.24 * t), S(7))
            dl:AddRect({ tx + S(2), y + S(2) }, { tx + cw - S(2), y + h - S(2) }, u32(P.accent, 0.85 * t), S(7), 15, 1)
        end
        local color = mix(mix(P.dim, P.text, hv), mix(P.accent, P.text, 0.55), t)
        local lw = tab[2] ~= '' and (U.measure(tab[2], F.semi, T.tiny)) or 0
        local iw = S(12) + (lw > 0 and S(5) or 0)
        local sx = tx + (cw - iw - lw) / 2
        G.icon(dl, sx + S(6), y + h / 2, tab[3], color, T.tiny)
        if lw > 0 then U.text_mid(dl, sx + iw, y + h / 2, tab[2], color, F.semi, T.tiny) end
    end
    return value
end

-- a key's cap, its middle on cy; returns its width
function G.keycap(dl, x, cy, label)
    local w, h = U.measure(label, F.semi, T.tiny) + S(10), S(18)
    dl:AddRectFilled({ x, cy - h / 2 + 1 }, { x + w, cy + h / 2 + 1 }, u32(P.ink, 0.6), S(5))
    dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 - 1 }, u32(P.card_hi), S(5))
    dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 - 1 }, u32(P.line), S(5), 15, 1)
    U.text_center(dl, x, cy - S(0.5), w, label, P.text, F.semi, T.tiny)
    return w
end

-------------------------------------------------------------------------------
-- The text box (the Auction House's: a gold ring, and a caret drawn here, since ImGui's is one pixel wide however
-- large the screen)
-------------------------------------------------------------------------------

local FIELD = { InputTextCursor = 33, TextDisabled = 1, TextSelectedBg = 53, active_frame = -10, state = {}, GOLD = '#FFD166' }
G.FIELD = FIELD

-- at the cursor (SetCursorScreenPos first). Returns changed, active, submitted (Enter), and whether it was just left.
function G.field(id, hint, buf, width, size, max)
    local im = imgui
    local fs = FIELD.state[id]
    if fs == nil then fs = { trust = false, last = buf[1] or '', edit_at = 0 } FIELD.state[id] = fs end
    im.SetNextItemWidth(width)
    im.PushStyleColor(FIELD.InputTextCursor, U.rgba(FIELD.GOLD))
    im.PushStyleColor(FIELD.TextDisabled, U.rgba(P.faint))
    im.PushStyleColor(FIELD.TextSelectedBg, U.rgba(FIELD.GOLD, 0.28))
    im.PushStyleVar(11, { S(9), S(4) }) -- FramePadding: 24 units tall, as the buttons
    im.PushStyleVar(12, S(7)) -- FrameRounding
    local submitted, caret_x
    local ok, err = pcall(U.with_font, F.text, size, function ()
        submitted = im.InputTextWithHint(id, hint, buf, max or 48, 64) -- 64: EnterReturnsTrue (ImGui 1.92)
        caret_x = im.CalcTextSize(buf[1] or '')
    end)
    im.PopStyleVar(2)
    im.PopStyleColor(3)
    if not ok then error(err, 0) end
    local x0, y0 = im.GetItemRectMin()
    local w, h = im.GetItemRectSize()
    local dl = im.GetWindowDrawList()
    local active, hovered = im.IsItemActive(), im.IsItemHovered()
    local left = im.IsItemDeactivated()
    local now = U.clock()
    local text_now = buf[1] or ''
    -- (with EnterReturnsTrue the box says "changed" only on Enter: the text is compared instead)
    local changed = text_now ~= fs.last
    if im.IsItemActivated() then
        fs.trust = text_now == ''
        fs.edit_at = now
    elseif active then
        for _, k in ipairs({ 513, 514, 519, 520 }) do -- Left, Right, Home, End
            if im.IsKeyPressed(k) then fs.trust = false end
        end
        if im.IsMouseClicked(0) and hovered then fs.trust = false end
    end
    if changed then fs.last, fs.edit_at = text_now, now end
    local r = S(7)
    if active then
        FIELD.active_frame = im.GetFrameCount()
        dl:AddRect({ x0, y0 }, { x0 + w, y0 + h }, u32(FIELD.GOLD, 0.9), r, 0, math.max(1, S(1.5)))
        if fs.trust then
            local since = now - fs.edit_at
            if since < 0.5 or (since % 1.0) < 0.55 then
                local cx = x0 + S(9) + (tonumber(caret_x) or 0) + 1
                local fh = S(size)
                local cy = y0 + (h - fh) / 2
                dl:AddRectFilled({ cx, cy }, { cx + math.max(2, S(2)), cy + fh }, u32(FIELD.GOLD, 0.95), 1)
            end
        end
    elseif hovered then
        dl:AddRect({ x0, y0 }, { x0 + w, y0 + h }, u32(P.accent, 0.45), r, 0, math.max(1, S(1)))
        im.SetMouseCursor(1)
    else
        dl:AddRect({ x0, y0 }, { x0 + w, y0 + h }, u32(P.line, 0.9), r, 0, 1)
    end
    return changed, active, submitted and active, left
end

-- whether a text box had the keyboard this frame or the last (Escape and the binds are the box's then)
function G.typing()
    return imgui.GetFrameCount() - FIELD.active_frame <= 1
end

return G
