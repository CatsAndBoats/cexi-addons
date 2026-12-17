-- The Vana addons' look: their window's background and header, icons set on their true middle, hints, and the compact
-- controls (buttons, pills, switches, sliders, tabs, the text box and the dropdown). ui.lua under it has the fonts, the
-- themes and the shapes. The one source is tools/gfx.lua: edit it there, then run tools/make_ui.py, which copies it into each
-- addon that uses it (each folder stands alone).
local imgui = vana.imgui
local U = require('ui')
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix

local G = {}

-- Font Awesome code points; an addon adds its own (G.CP.fish = 0xF578)
G.CP = {
    xmark = 0xF00D, gear = 0xF013, minimize = 0xF2D1, power = 0xF011, search = 0xF002, check = 0xF00C, info = 0xF05A,
    chev_down = 0xF078, chev_right = 0xF054, caret_up = 0xF0D8, caret_down = 0xF0D7, list = 0xF0CA, layers = 0xF5FD,
    undo = 0xF0E2,
}

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end
G.clamp = clamp

local glyphs = { str = {}, mid = {} }
local function utf8(c)
    local s = glyphs.str[c]
    if s == nil then
        s = string.char(224 + math.floor(c / 4096), 128 + math.floor(c / 64) % 64, 128 + c % 64)
        glyphs.str[c] = s
    end
    return s
end

-- Where an icon's middle is, from where its text is put. A glyph's box is rounded out to whole pixels, up to half a pixel off
-- its shape on each side: it's measured at a large size, where that hardly counts, from the text's left and the baseline
-- (the font's ascent), and scaled down. (Kept by size in pixels: VanaMaps' map and monster card have scales of their own.)
local MEASURE = 96
local function icon_mid(cp, size)
    local px = S(size)
    local key = cp * 4096 + math.floor(px * 4 + 0.5)
    local c = glyphs.mid[key]
    if c == nil then
        local ok, gx, gy = pcall(function ()
            local baked, big = F.icons:GetFontBaked(px), F.icons:GetFontBaked(MEASURE)
            local glyph, k = big:FindGlyph(cp), px / big.Size
            return (glyph.X0 + glyph.X1) / 2 * k, baked.Ascent * px / baked.Size - (big.Ascent - (glyph.Y0 + glyph.Y1) / 2) * k
        end)
        if not ok then
            local w, h = U.measure(utf8(cp), F.icons, size)
            gx, gy = w / 2, h / 2
        end
        c = { gx, gy }
        glyphs.mid[key] = c
    end
    return c[1], c[2]
end

-- an icon centred on (cx, cy); size in the kit's units. ImGui puts text on whole pixels by dropping the fraction, up to a
-- pixel left and up of where it was asked: the nearest whole pixel is asked for instead.
function G.icon(dl, cx, cy, cp, color, size, alpha)
    local gx, gy = icon_mid(cp, size)
    dl:AddText(F.icons, S(size), { math.floor(cx - gx + 0.5), math.floor(cy - gy + 0.5) }, u32(color, alpha), utf8(cp))
end

-- (cx, cy) moved to where an icon there really has its middle, half a pixel at most, for the circle round it. The height is
-- the same for every icon, so a row of them keeps its line.
function G.icon_spot(cx, cy, cp, size)
    local gx = icon_mid(cp, size)
    local _, gy = icon_mid(G.CP.power, size)
    return math.floor(cx - gx + 0.5) + gx, math.floor(cy - gy + 0.5) + gy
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

-- VanaCore draws a window bigger or smaller from its top-left corner while the interface's pixels aren't the game's (its
-- window sized up or down since the game started), and the pointer over it is in the window's own pixels. G.begun, just
-- after a window's Begin, notes that corner; G.drawn is where a point of that window is on ImGui's screen, for another
-- window placed by it; G.display is ImGui's screen and the scale.
local CORNER = { x = 0, y = 0 }
function G.begun() CORNER.x, CORNER.y = imgui.GetWindowPos() end
function G.display()
    local sw, sh = vana.ui.screen()
    local io = imgui.GetIO()
    local w, h = io.DisplaySize.x, io.DisplaySize.y
    if not (w > 0 and h > 0 and sw > 0 and sh > 0) then return sw, sh, 1 end
    return w, h, math.sqrt((w / sw) * (h / sh))
end
function G.drawn(x, y)
    local _, _, k = G.display()
    return CORNER.x + (x - CORNER.x) * k, CORNER.y + (y - CORNER.y) * k
end

-- The hint's box, w by h, by the pointer: draw(dl, x, y) in a tooltip of ImGui's with nothing of its own, which VanaCore
-- draws at the scale of the window the pointer is in (on the foreground list it was left where that window isn't scaled).
local function tip_box(cx, cy, w, h, draw)
    local gw, gh, k = G.display()
    local mx, my = imgui.GetMousePos()
    local x, y = mx + S(14), my + S(20)
    -- (the screen's right and bottom, in that window's own pixels)
    if x + w > cx + (gw - cx) / k - S(6) then x = mx - w - S(8) end
    if y + h > cy + (gh - cy) / k - S(6) then y = my - h - S(10) end
    imgui.PushStyleVar(2, { 0, 0 }) -- WindowPadding
    imgui.PushStyleVar(4, 0)        -- WindowBorderSize
    imgui.PushStyleVar(10, 0)       -- PopupBorderSize (a tooltip goes by this one: a square outline round ours)
    imgui.SetNextWindowPos({ x, y }, U.ALWAYS)
    imgui.SetNextWindowBgAlpha(0)
    if imgui.BeginTooltip() then
        local dl = imgui.GetWindowDrawList()
        dl:PushClipRect({ x - S(4), y - S(4) }, { x + w + S(4), y + h + S(6) }, false)
        pcall(draw, dl, x, y)
        dl:PopClipRect()
        imgui.Dummy({ w, h })
        imgui.EndTooltip()
    end
    imgui.PopStyleVar(3)
end

-- A hint by the pointer for the thing it is on: said while drawing, drawn by G.draw_tip at the frame's end over
-- everything (ImGui's own tooltip comes without its background in this theme). Long ones wrap. G.no_tips: none are said.
local TIP = { text = nil, shown = nil, since = 0, alpha = 0, lines = nil, scale = nil, w = 0 }
function G.tip(text) if not G.no_tips then TIP.text, TIP.x, TIP.y = text, CORNER.x, CORNER.y end end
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
    local lh = S(17)
    local w, h = TIP.w + S(20), #TIP.lines * lh + S(10)
    local a = TIP.alpha
    tip_box(TIP.x or 0, TIP.y or 0, w, h, function (dl, x, y)
        dl:AddRectFilled({ x, y + S(2) }, { x + w, y + h + S(2) }, u32('#000000', 0.35 * a), S(8))
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.glass, 0.98 * a), S(8))
        dl:AddRect({ x, y }, { x + w, y + h }, u32(mix(P.accent, P.line, 0.5), 0.95 * a), S(8), 15, 1)
        for i, line in ipairs(TIP.lines) do
            U.text(dl, x + S(10), y + S(5) + (i - 1) * lh, line, P.text, F.text, T.small, a)
        end
    end)
end

-- whether the pointer is in a rectangle
function G.over(x, y, w, h)
    local mx, my = imgui.GetMousePos()
    return mx >= x and mx < x + w and my >= y and my < y + h
end

-- a round button with one of those icons (the kit's icon_button takes its own names only)
function G.icon_button(dl, key, x, y, size, cp, color, tip, on)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, hovered, hv = U.hit(key, size, size, size / 2)
    local cx, cy = G.icon_spot(x + size / 2, y + size / 2, cp, T.small)
    dl:AddCircleFilled({ cx, cy }, size / 2, u32(color, (on and 0.2 or 0.08) + 0.16 * hv), 32)
    if hv > 0 or on then dl:AddCircle({ cx, cy }, size / 2, u32(color, on and 0.7 or 0.55 * hv), 32, 1) end
    G.icon(dl, cx, cy, cp, mix(color, P.text, 0.35 * hv), T.small)
    if hovered and tip then G.tip(tip) end
    return pressed, hovered
end

-- how wide a button of that label (and icon) is
function G.button_w(label, cp)
    local tw = label ~= '' and (U.measure(label, F.semi, T.small)) or 0
    return tw + (cp and S(13) + (label ~= '' and S(6) or 0) or 0) + S(20)
end

-- a button, 24 units tall, its middle on cy: 'solid' (filled with `color`), 'ghost' (outlined in it) or plain.
-- Returns whether it was pressed, and whether the pointer is on it.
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
    return pressed and enabled, hovered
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

-- A switch, and its words after it where it has any (a click on them is one on the switch). Returns its state, and whether
-- it was pressed.
G.SWITCH_W = 30
function G.switch(dl, key, x, cy, label, on, enabled, tip)
    enabled = enabled ~= false
    local w, h = S(G.SWITCH_W), S(16)
    local hit_w = label and w + S(8) + U.measure(label, F.text, T.small) or w
    imgui.SetCursorScreenPos({ x, cy - S(11) })
    local pressed, hovered, hv = U.hit(key, hit_w, S(22), h / 2, { x = x, y = cy - h / 2, w = w, h = h })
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
    if label then U.text_mid(dl, x + w + S(8), cy, label, mix(P.dim, P.text, 0.5 + 0.5 * math.max(t, hv)), F.text, T.small, a) end
    if hovered and tip then G.tip(tip) end
    return on, changed
end

-- A slider: the track, its value after it and (o.reset not nil) a reset arrow, lit while o.reset is true. o: step,
-- text (what the value reads) or fmt, enabled, marks (values ticked on the track), alpha. Returns the value, whether it
-- moved, whether it was let go, and whether reset was pressed. (o a string: its fmt, and step after it.)
G.VALUE_W, G.RESET_W = 44, 18
function G.slider(dl, key, x, cy, w, value, min, max, o, step)
    if type(o) ~= 'table' then o = { fmt = o, step = step } end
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
        G.icon(dl, rx + reset_w / 2, cy, G.CP.undo, can and mix(P.accent, P.cyan, rv) or P.faint, T.tiny - 1, can and 1 or 0.35)
        if hovered and can then G.tip(o.reset_tip or 'Put it back') end
        reset = pressed and can
    end
    return value, changed, released, reset
end

-- a part's heading: its icon, its name, and a hairline to the right. Returns the y its rows start at.
function G.section(dl, x, y, w, label, cp)
    local h = S(24)
    local cy = y + h / 2 + S(1)
    G.icon(dl, x + S(6), cy, cp, P.accent2, T.tiny)
    U.text_mid(dl, x + S(17), cy, label, P.accent2, F.disp, T.small)
    local from = x + S(27) + U.measure(label, F.disp, T.small)
    if from < x + w then dl:AddLine({ from, cy }, { x + w, cy }, u32(P.line), 1) end
    return y + h
end

-- A picked tab's pill, as /vana's (Game Options, Buttons) and its banners' glass: shaded left to right, lit from above, with
-- a thin edge of the accent and a glint along its top and, weaker, its bottom. On whole pixels, one rectangle for each pixel
-- row of the corners and one for the rest, so there's no seam. `a` its alpha.
local function glass_pill(dl, x, y, w, h, radius, a)
    x, y, w, h = math.floor(x + 0.5), math.floor(y + 0.5), math.floor(w + 0.5), math.floor(h + 0.5)
    local r = math.max(1, math.floor(radius + 0.5))
    local from, to = mix(P.bg, P.accent, 0.46), mix(P.bg, P.accent, 0.15)
    local deep = math.max(r + 1, math.floor(h * 0.5))
    local function shade(top, bottom, inset)
        local l, rr = u32(mix(from, to, inset / w), a), u32(mix(from, to, 1 - inset / w), a)
        dl:AddRectFilledMultiColor({ x + inset, top }, { x + w - inset, bottom }, l, rr, rr, l)
    end
    local function light(k) return u32('#FFFFFF', 0.13 * math.max(0, 1 - k / deep) * a) end
    for k = 0, r - 1 do
        local inset = r - math.sqrt(r * r - (r - k - 0.5) ^ 2)
        shade(y + k, y + k + 1, inset)
        shade(y + h - k - 1, y + h - k, inset)
        dl:AddRectFilled({ x + inset, y + k }, { x + w - inset, y + k + 1 }, light(k))
    end
    shade(y + r, y + h - r, 0)
    dl:AddRectFilledMultiColor({ x, y + r }, { x + w, y + deep }, light(r), light(r), light(deep), light(deep))
    dl:AddRect({ x, y }, { x + w, y + h }, u32(P.accent, 0.5 * a), r, 15, 1)
    local glint = mix(P.accent, '#FFFFFF', 0.6)
    local none = u32(glint, 0)
    local function line(top, peak, strength)
        local lit, x1, x2 = u32(glint, strength * a), x + r, x + w - r
        local at = math.floor(x1 + (x2 - x1) * peak + 0.5)
        dl:AddRectFilledMultiColor({ x1, top }, { at, top + 1 }, none, lit, lit, none)
        dl:AddRectFilledMultiColor({ at, top }, { x2, top + 1 }, lit, none, none, lit)
    end
    line(y, 0.3, 0.95)
    line(y + h - 1, 0.7, 0.6)
end

-- the tabs: a sunken bar, in it a cell for each, its icon and words and an even share of what's left over; tabs
-- { { id, label, cp, dot }... } (dot: a mark on the icon, something new there). Returns the pick, and where its middle is.
function G.tabs(dl, key, x, y, w, h, tabs, value)
    local font, size, widths, sum = F.semi, T.small, nil, 0
    for _, try in ipairs({ T.small, T.tiny }) do -- (smaller words where the window is narrow)
        size, widths, sum = try, {}, 0
        for i, tab in ipairs(tabs) do
            widths[i] = U.measure(tab[2], font, size) + S(18)
            sum = sum + widths[i]
        end
        if w - sum >= S(12) * #tabs then break end
    end
    local pad, tx, mid = (w - sum) / #tabs, x, x + w / 2
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.well, 0.7), S(9))
    dl:AddRect({ x, y }, { x + w, y + h }, u32(P.line, 0.8), S(9), 15, 1)
    for i, tab in ipairs(tabs) do
        local cw = widths[i] + pad
        if value == tab[1] then mid = tx + cw / 2 end
        imgui.SetCursorScreenPos({ tx, y })
        local pressed, _, hv = U.hit(key .. i, cw, h, S(7))
        if pressed then value = tab[1] end
        local t = ease(key .. i, value == tab[1] and 1 or 0)
        if t > 0.01 then
            glass_pill(dl, tx + S(2), y + S(2), cw - S(4), h - S(4), S(7), t)
        end
        if hv > 0 and t < 0.99 then
            dl:AddRectFilled({ tx + S(2), y + S(2) }, { tx + cw - S(2), y + h - S(2) }, u32(P.card_hi, 0.6 * hv * (1 - t)), S(7))
        end
        local color = mix(mix(P.dim, P.text, hv), mix(P.cyan, P.text, 0.25), t)
        G.icon(dl, tx + pad / 2 + S(6), y + h / 2, tab[3], color, size)
        if tab[4] then dl:AddCircleFilled({ tx + pad / 2 + S(12), y + h / 2 - S(6) }, S(3), u32('#FFD166'), 12) end
        U.text_mid(dl, tx + pad / 2 + S(18), y + h / 2, tab[2], color, font, size)
        tx = tx + cw
    end
    return value, mid
end

-------------------------------------------------------------------------------
-- The text box (the Auction House's: a gold ring, and a caret drawn here, since ImGui's is one pixel wide however
-- large the screen)
-------------------------------------------------------------------------------

local FIELD = { InputTextCursor = 33, TextDisabled = 1, TextSelectedBg = 53, active_frame = -10, state = {}, GOLD = '#FFD166', PAD = 9 }
G.FIELD = FIELD

-- At the cursor (SetCursorScreenPos first); `height` for one of several lines; fits(text), what's typed past it taken back
-- as it's typed (the letters before the caret). Returns changed, active, submitted (Enter), and whether it was just left.
function G.field(id, hint, buf, width, size, max, height, fits)
    local im = imgui
    local fs = FIELD.state[id]
    if fs == nil then fs = { trust = false, last = buf[1] or '', edit_at = 0 } FIELD.state[id] = fs end
    if fits ~= nil and fs.keep == nil then
        fs.keep = function (data)
            while data.BufTextLen > 0 and not fits(data.Buf) do
                data:DeleteChars(data.CursorPos > 0 and data.CursorPos - 1 or data.BufTextLen - 1, 1)
            end
            return 0
        end
    end
    im.SetNextItemWidth(width)
    im.PushStyleColor(FIELD.InputTextCursor, U.rgba(FIELD.GOLD))
    im.PushStyleColor(FIELD.TextDisabled, U.rgba(P.faint))
    im.PushStyleColor(FIELD.TextSelectedBg, U.rgba(FIELD.GOLD, 0.28))
    im.PushStyleVar(11, { S(FIELD.PAD), (S(24) - S(size)) / 2 }) -- FramePadding: 24 units tall, as the buttons
    im.PushStyleVar(12, S(7)) -- FrameRounding
    local changed, caret_x, submitted
    local ok, err = pcall(U.with_font, F.text, size, function ()
        if height then
            changed = im.InputTextMultiline(id, buf, max or 200, { width, height }, 0)
        else
            -- 64: EnterReturnsTrue; 8388608: CallbackEdit (ImGui 1.92)
            changed = im.InputTextWithHint(id, hint, buf, max or 48, 64 + (fs.keep ~= nil and 8388608 or 0), fs.keep)
            submitted = changed
            caret_x = im.CalcTextSize(buf[1] or '')
        end
    end)
    im.PopStyleVar(2)
    im.PopStyleColor(3)
    if not ok then error(err, 0) end
    local x0, y0 = im.GetItemRectMin()
    local w, h = im.GetItemRectSize()
    local dl = im.GetWindowDrawList()
    local active, hovered, left = im.IsItemActive(), im.IsItemHovered(), im.IsItemDeactivated()
    local now = U.clock()
    local text_now = buf[1] or ''
    if height == nil then
        -- (with EnterReturnsTrue the box says "changed" only on Enter: the text is compared instead)
        changed = text_now ~= fs.last
    end
    if im.IsItemActivated() then
        fs.trust = text_now == ''
        fs.edit_at = now
    elseif active then
        for _, k in ipairs({ 513, 514, 519, 520 }) do -- Left, Right, Home, End
            if im.IsKeyPressed(k) then fs.trust = false end
        end
        if im.IsMouseClicked(0) and hovered then fs.trust = false end
    end
    if text_now ~= fs.last then fs.last, fs.edit_at = text_now, now end
    local r = S(7)
    if active then
        FIELD.active_frame = im.GetFrameCount()
        for i = 3, 1, -1 do
            local g = S(2) * i
            dl:AddRect({ x0 - g, y0 - g }, { x0 + w + g, y0 + h + g }, u32(FIELD.GOLD, 0.07 * (4 - i)), r + g, 0, S(2))
        end
        dl:AddRect({ x0, y0 }, { x0 + w, y0 + h }, u32(FIELD.GOLD, 0.9), r, 0, math.max(1, S(1.5)))
        if fs.trust and height == nil then
            local since = now - fs.edit_at
            if since < 0.5 or (since % 1.0) < 0.55 then
                local cx = x0 + S(FIELD.PAD) + (tonumber(caret_x) or 0) + 1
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
    if height and text_now == '' and not active and hint then
        U.text(dl, x0 + S(FIELD.PAD), y0 + S(5.5), hint, P.faint, F.text, size)
    end
    return changed, active, submitted and active, left
end

-- whether a text box had the keyboard this frame or the last (Escape and the open key are the box's then)
function G.typing()
    return imgui.GetFrameCount() - FIELD.active_frame <= 1
end

-- Whether Escape closes the window: /vana > Game Options > Settings > Close Vana Addons with ESCAPE ([addons] close.escape,
-- off by default; looked at once a second). Off, it still goes back from a settings page, a list or a pick.
local esc = { at = -1, on = false }
function G.esc_closes()
    local now = U.clock()
    if esc.at < 0 or now - esc.at > 1 or now < esc.at then
        local ok, v = pcall(vana.config.get, 'addons', 'close.escape')
        esc.at, esc.on = now, ok and (tonumber(v or '') or 0) ~= 0
    end
    return esc.on
end
-- the X's hint
function G.close_hint() return G.esc_closes() and 'Close (Esc)' or 'Close' end

-------------------------------------------------------------------------------
-- The dropdown
-------------------------------------------------------------------------------

-- A list to pick from, with a search box over it: G.dropdown draws its pick and opens it, and G.draw_picker, once the window is
-- drawn, draws the list in a window of its own under it.
local PICK = nil   -- the one open: { key, rect, options, value, query, focus, search, at, frame }
local PICKED = nil -- what was just picked, for its G.dropdown to say next frame: { key, value, frame }

G.PICK_W = 170 -- the list's least width
local KEY = '##' .. addon.name .. '_pick'
local function option(o) -- its id and name
    if o.id ~= nil then return o.id, o.name end
    return o[1], o[2]
end

-- options { { id, name } or { id = id, name = name } or { header = name }... }, centred on cy. Returns the pick, and whether
-- one was picked (the same again too).
function G.dropdown(dl, key, x, cy, w, options, value, enabled)
    enabled = enabled ~= false
    local h, r = S(24), S(7)
    local y, frame = cy - h / 2, imgui.GetFrameCount()
    local changed = false
    if PICKED ~= nil and PICKED.key == key then
        if enabled and frame - PICKED.frame <= 1 then value, changed = PICKED.value, true end
        PICKED = nil
    end
    imgui.SetCursorScreenPos({ x, y })
    local pressed, _, hv = U.hit(key, w, h, r)
    local open = PICK ~= nil and PICK.key == key
    if not enabled then
        hv = 0
        if open then PICK, open = nil, false end
    elseif pressed then
        open = not open
        PICK = open and { key = key, query = { '' }, last = '', focus = 3, search = true, at = U.clock() } or nil
    end
    if open then
        PICK.rect, PICK.options, PICK.value, PICK.frame = { x = x, y = y, w = w, h = h }, options, value, frame
        PICK.rect.sx, PICK.rect.sy = G.drawn(x, y)
    end
    local a = enabled and 1 or 0.4
    local name = '-'
    for _, o in ipairs(options) do
        local id, words = option(o)
        if o.header == nil and id == value then name = words end
    end
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(P.well, P.card_hi, 0.4 * hv), a), r)
    dl:AddRect({ x, y }, { x + w, y + h }, u32(open and P.cyan or mix(P.line, P.accent, hv), open and 0.95 or a), r, 15, 1)
    U.text_mid(dl, x + S(9), cy, U.fit(name, F.text, T.small, w - S(32)), P.text, F.text, T.small, a)
    G.icon(dl, x + w - S(12), cy, G.CP.chev_down, mix(P.faint, P.text, math.max(hv, open and 1 or 0)), T.tiny * 0.8, a)
    return value, changed
end

function G.picking() return PICK ~= nil end
function G.close_picker() PICK = nil end

-- what's in the list: the options a search finds, by their names or their heading's, under the headings that have any
local ROW_H, HEAD_H = 25, 22
local function picker_rows(options, text)
    local rows, head, whole = {}, nil, false
    for i, o in ipairs(options) do
        if o.header ~= nil then
            head, whole = o, text ~= '' and o.header:lower():find(text, 1, true) ~= nil
        elseif text == '' or whole or select(2, option(o)):lower():find(text, 1, true) then
            if head ~= nil then rows[#rows + 1], head = head, nil end
            rows[#rows + 1] = { i, o }
        end
    end
    return rows
end

local function picker_row(dl, i, name, x, y, w, h, chosen)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, _, hv = U.hit(KEY .. '_' .. i, w, h, S(7))
    if chosen then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.accent, 0.2), S(7))
    elseif hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.text, 0.06 * hv), S(7)) end
    local font = chosen and F.semi or F.text
    U.text_mid(dl, x + S(10), y + h / 2, U.fit(name, font, T.small, w - S(chosen and 36 or 18)), chosen and P.text or mix(P.dim, P.text, 0.55 + 0.45 * hv), font, T.small)
    if chosen then G.icon(dl, x + w - S(16), y + h / 2, G.CP.check, P.cyan, T.tiny) end
    return pressed
end

-- alpha: the window's own
function G.draw_picker(alpha)
    local d = PICK
    if d == nil then return end
    -- (what opened it wasn't drawn: another tab, its part folded, the window shut)
    if d.frame ~= imgui.GetFrameCount() then PICK = nil return end
    local sw, sh = vana.ui.screen()
    local r = d.rect
    local w = math.max(r.w, S(G.PICK_W))
    local tall = 0
    for _, o in ipairs(d.options) do tall = tall + S(o.header ~= nil and HEAD_H or ROW_H) end
    local h = math.min(S(380), sh - S(40), S(50) + math.max(tall, S(60)))
    -- (by where its box is drawn, and as big as it is drawn: G.drawn)
    local gw, gh, k = G.display()
    local x = math.max(S(8), math.min(gw - w * k - S(8), r.sx))
    local y = r.sy + (r.h + S(4)) * k
    if y + h * k > gh - S(8) then y = math.max(S(8), r.sy - (h + S(4)) * k) end
    local hovered = false -- the pointer is on the list
    imgui.SetNextWindowPos({ x, y }, U.ALWAYS)
    imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
    if d.focus > 0 then
        imgui.SetNextWindowFocus()
        d.focus = d.focus - 1
    end
    local picked, ok, err = false, true, nil
    U.set_window_alpha(alpha)
    U.push_theme()
    if imgui.Begin(KEY, nil, U.WINDOW_FLAGS + U.NO_SAVE) then
        ok, err = pcall(function ()
            G.begun()
            hovered = imgui.IsWindowHovered(1 + 2 + 128) -- (the window and the list in it, with the search box held too)
            local dl = imgui.GetWindowDrawList()
            local mg = S(30)
            dl:PushClipRect({ x - mg, y - mg }, { x + w + mg, y + h + mg }, false)
            U.shadow(dl, x, y, w, h, S(10), 1.3)
            dl:PopClipRect()
            U.panel(dl, x, y, w, h, P.glass, 1, S(10), mix(P.accent, P.line, 0.35))
            imgui.SetCursorScreenPos({ x + S(7), y + S(7) })
            if d.search then
                imgui.SetKeyboardFocusHere()
                d.search = nil
            end
            G.field(KEY .. '_search', 'Search', d.query, w - S(14), T.small, 48)
            local text = d.query[1]:lower():gsub('^%s+', ''):gsub('%s+$', '')
            if d.query[1] == '' then G.icon(dl, x + w - S(21), y + S(19), G.CP.search, P.faint, T.tiny) end
            imgui.SetCursorScreenPos({ x + S(5), y + S(37) })
            local lw = w - S(7)
            if imgui.BeginChild(KEY .. '_list', { lw, h - S(43) }, 256, 0) then -- (256: NavFlattened)
                ok, err = pcall(function ()
                    local cdl = imgui.GetWindowDrawList()
                    local ox, oy = imgui.GetCursorScreenPos()
                    local scroll, at = imgui.GetScrollY(), 0
                    for _, row in ipairs(picker_rows(d.options, text)) do
                        local rh = S(row.header ~= nil and HEAD_H or ROW_H)
                        local id, name
                        if row.header == nil then id, name = option(row[2]) end
                        local chosen = row.header == nil and id == d.value
                        -- (opened on the one chosen now, in the middle)
                        if chosen and d.focus > 0 then imgui.SetScrollY(math.max(0, at + rh / 2 - (h - S(43)) / 2)) end
                        if at + rh >= scroll - S(90) and at <= scroll + h + S(90) then -- (only those in view, and near it)
                            if row.header ~= nil then
                                U.text_mid(cdl, ox + S(10), oy + at + rh / 2 + S(1), row.header, P.accent2, F.disp, T.small)
                            elseif picker_row(cdl, row[1], name, ox, oy + at, lw - S(12), rh - S(2), chosen) then
                                picked, PICKED = true, { key = d.key, value = id, frame = imgui.GetFrameCount() }
                            end
                        end
                        at = at + rh
                    end
                    if d.last ~= text then
                        d.last = text
                        imgui.SetScrollY(0)
                    end
                    if at == 0 then
                        U.text_center(cdl, ox, oy + S(30), lw - S(12), 'Nothing matches', P.faint, F.text, T.small)
                        at = S(60)
                    end
                    imgui.SetCursorScreenPos({ ox, oy + at })
                    imgui.Dummy({ 1, S(4) })
                end)
            end
            imgui.EndChild()
            if not ok then error(err, 0) end
        end)
    end
    imgui.End()
    U.pop_theme()
    U.set_window_alpha(1)
    if not ok then
        PICK = nil
        error(err, 0)
    end
    -- (a hint of the window's own, under the list, isn't said over it)
    if hovered then TIP.text = nil end
    if picked then
        PICK = nil
        return
    end
    -- closed by Escape, or a click away from it and its own box
    if imgui.IsKeyPressed(U.KEY_ESCAPE) then
        PICK = nil
    elseif (imgui.IsMouseClicked(0) or imgui.IsMouseClicked(1)) and U.clock() - d.at > 0.15
        and not hovered and not G.over(r.x, r.y, r.w, r.h) then
        PICK = nil
    end
end

-- how far in a rounded corner starts, `dy` down (a gradient's rectangle has square ones, so there it goes by the pixel)
local function corner(r, dy)
    local yc = r - dy - 0.5
    return r - math.sqrt(r * r - yc * yc)
end

-- A header's colour, fading down to the glass `h` below (the kit's aurora without its grid and its moving lights). `r`: the
-- rounding of the panel it's on.
function G.glow(dl, x, y, w, h, t, r, strength)
    local k = strength or 1 -- (how strong, 0 to 1: a see-through card's head is as faint as its background)
    local c1 = mix(P.accent, P.cyan, 0.5 + 0.5 * math.sin(t * 0.6))
    local c2 = mix(P.accent2, P.accent, 0.5 + 0.5 * math.sin(t * 0.9 + 2))
    local function lc(f) return u32(mix(c1, P.glass, f), 0.32 * (1 - f) * k) end
    local function rc(f) return u32(mix(c2, P.glass, f), 0.18 * (1 - f) * k) end
    r = math.floor(r)
    for dy = 0, r - 1 do
        local ins, f0, f1 = corner(r, dy), dy / h, (dy + 1) / h
        dl:AddRectFilledMultiColor({ x + ins, y + dy }, { x + w - ins, y + dy + 1 }, lc(f0), rc(f0), rc(f1), lc(f1))
    end
    dl:AddRectFilledMultiColor({ x, y + r }, { x + w, y + h }, lc(r / h), rc(r / h), u32(P.glass, 0), u32(P.glass, 0))
end

-- The window's background, over its panel: that colour, `head` tall, and a soft shade in the window's top-left corner.
local SHADE, SHADE_A = 256, 0.5
function G.backdrop(dl, x, y, w, h, head, t, r)
    r = math.floor(r)
    dl:PushClipRect({ x, y }, { x + w, y + h }, true)
    G.glow(dl, x, y, w, head, t, r)
    -- the shade: round the corner, in cells, as one rectangle's four colours would show its diagonal
    local size, cells = S(SHADE), 10
    local function shade(px, py)
        local d = math.min(1, math.sqrt(px * px + py * py) / size)
        return u32('#000000', SHADE_A * (1 - d) * (1 - d))
    end
    local function row(y0, y1, ins)
        local x0 = ins
        for i = 1, cells do
            local x1 = math.floor(size * i / cells)
            if x0 * x0 + y0 * y0 >= size * size then break end
            dl:AddRectFilledMultiColor({ x + x0, y + y0 }, { x + x1, y + y1 }, shade(x0, y0), shade(x1, y0), shade(x1, y1), shade(x0, y1))
            x0 = x1
        end
    end
    for dy = 0, r - 1 do row(dy, dy + 1, corner(r, dy)) end
    local y0 = r
    for i = 1, cells do
        local y1 = math.floor(size * i / cells)
        if y1 > y0 then
            row(y0, y1, 0)
            y0 = y1
        end
    end
    dl:PopClipRect()
end

-- The window's header over that background: the addon's icon and name, and its round buttons from the right, `pad` (units)
-- from the edge: buttons { { key, code point, color, hint, on }... }, the close button first. Returns its height, the key
-- of the button pressed (or nil), and where the name ends and the buttons start, for what else goes on the line.
G.HEADER = 44
function G.header(dl, x, y, w, win_h, t, cp, name, buttons, pad)
    local h = S(G.HEADER)
    G.backdrop(dl, x, y, w, win_h, h + S(16), t, S(14))
    -- (the title's box has more room under its letters than over them, so it starts lower than a centred box would)
    local mid, pressed = y + S(23), nil
    G.icon(dl, x + S(24), mid, cp, mix(P.accent, P.cyan, 0.5 + 0.5 * math.sin(t * 1.3)), T.h2)
    local tw = U.gradient_text(dl, x + S(41), mid - S(10.5), name, P.text, mix(P.accent, P.text, 0.35), F.dispb, T.h1)
    local size, gap = math.floor(S(26) + 0.5), math.floor(S(5) + 0.5) -- (whole pixels, so they're spaced alike)
    local ix, iy = math.floor(x + w - S(pad or 12) + 0.5) - size, mid - size / 2
    for _, b in ipairs(buttons) do
        if G.icon_button(dl, '##' .. addon.name .. '_' .. b[1], ix, iy, size, b[2], b[3], b[4], b[5]) then pressed = b[1] end
        ix = ix - size - gap
    end
    return h, pressed, x + S(41) + tw, ix + size
end

return G
