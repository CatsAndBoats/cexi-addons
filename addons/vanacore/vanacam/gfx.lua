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
    tag = 0xF02B, tree = 0xF1BB, seedling = 0xF4D8, folder = 0xF07B, pen = 0xF304, copy = 0xF0C5, plus = 0xF067, trash = 0xF2ED,
    info = 0xF05A, wind = 0xF72E, loop = 0xF363, pin = 0xF3C5, curve = 0xF55B, route = 0xF4D7, clock = 0xF017,
    hourglass = 0xF252, locate = 0xF601, ease = 0xF1FE, cloud_sun = 0xF6C4, cloud = 0xF0C2, bullseye = 0xF140, crosshairs = 0xF05B,
    arrows_h = 0xF07E, droplet = 0xF043, fire = 0xF06D, water = 0xF773, lightbulb = 0xF0EB, person = 0xF183,
    list = 0xF03A, half = 0xF042, star = 0xF005, check = 0xF00C, undo = 0xF0E2, chev_down = 0xF078,
    chev_right = 0xF054, chev_left = 0xF053, image = 0xF03E, grid = 0xF00A, expand = 0xF065, bookmark = 0xF02E,
    keyboard = 0xF11C, orbit = 0xF021, user = 0xF007, magic = 0xF0D0, crop = 0xF125, stopwatch = 0xF2F2,
    walking = 0xF554, warn = 0xF071, lens = 0xF002, snowflake = 0xF2DC, compass = 0xF14E,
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

-- Where an icon's middle is, from where its text is put. A glyph's box is rounded out to whole pixels, up to half a pixel off
-- its shape on each side: it's measured four times as large, where that hardly counts, from the text's left and the
-- baseline (the font's ascent), and scaled down.
local function icon_mid(cp, size)
    if glyphs.scale ~= U.scale() then glyphs.mid, glyphs.scale = {}, U.scale() end
    local px = S(size)
    local key = cp * 4096 + math.floor(px * 4 + 0.5)
    local c = glyphs.mid[key]
    if c == nil then
        local ok, gx, gy = pcall(function ()
            local baked, big = F.icons:GetFontBaked(px), F.icons:GetFontBaked(math.max(64, px * 4))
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

-- (cx, cy) moved to where an icon there really has its middle, half a pixel at most, for the box or circle round it. The
-- height is the same for every icon, so a row of them keeps its line.
function G.icon_spot(cx, cy, cp, size)
    local gx = icon_mid(cp, size)
    local _, gy = icon_mid(CP.camera, size)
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
    imgui.PopStyleVar(2)
end

-------------------------------------------------------------------------------
-- A hint by the pointer for the thing it is on: said while drawing, drawn by G.draw_tip at the frame's end over
-- everything (ImGui's own tooltip comes without its background in this theme). Long ones wrap.
-------------------------------------------------------------------------------

local TIP = { text = nil, shown = nil, since = 0, alpha = 0, lines = nil, scale = nil, w = 0 }
function G.tip(text) TIP.text, TIP.x, TIP.y = text, CORNER.x, CORNER.y end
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

-------------------------------------------------------------------------------
-- Buttons
-------------------------------------------------------------------------------

-- a round button with one of those icons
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

-- an icon alone, no box, that is on or off: the accent's while on, grey while it isn't. Returns whether it was pressed.
G.TOOL_W = 26
function G.tool(dl, key, x, cy, cp, on, enabled, tip)
    enabled = enabled ~= false
    local w, h = S(G.TOOL_W), S(24)
    imgui.SetCursorScreenPos({ x, cy - h / 2 })
    local pressed, hovered, hv = U.hit(key, w, h, S(7))
    if not enabled then hv = 0 end
    local lit = ease(key .. '.on', on and 1 or 0)
    local mx
    mx, cy = G.icon_spot(x + w / 2, cy, cp, T.small)
    x = mx - w / 2
    if lit > 0.01 then dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(P.accent, 0.16 * lit), S(7)) end
    if hv > 0 then dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(P.accent, 0.45 * hv), S(7), 15, 1) end
    G.icon(dl, x + w / 2, cy, cp, mix(mix(P.faint, P.text, hv), mix(P.accent, P.cyan, hv), lit), T.small, enabled and 1 or 0.4)
    if hovered and tip then G.tip(tip) end
    return pressed and enabled
end

-- the record button of a timeline's row: red, its middle on cy, `w` wide. It's dim while there's nothing it could record,
-- and still pressed then (what it calls says why).
G.REC = '#E5484D'
function G.record(dl, key, x, cy, w, h, ready, tip)
    local y, r = cy - h / 2, S(6)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, hovered, hv = U.hit(key, w, h, r)
    local a = ready and 1 or 0.35
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(G.REC, '#FFFFFF', 0.14 * hv), a), r)
    if hv > 0 then dl:AddRect({ x - S(1.5), y - S(1.5) }, { x + w + S(1.5), y + h + S(1.5) }, u32(G.REC, 0.5 * hv * a), r + S(1.5), 15, S(1.5)) end
    U.draw_ripples(dl, key, x, y, w, h, '#FFFFFF')
    -- a record dot and KF (the dot drawn, as the font's bullet sits low beside capitals)
    local label, dot, gap = 'KF', S(2.5), S(3.5)
    local lx = x + (w - dot * 2 - gap - U.measure(label, F.semi, T.tiny)) / 2
    dl:AddCircleFilled({ lx + dot, cy }, dot, u32('#FFFFFF', ready and 1 or 0.6), 16)
    U.text_mid(dl, lx + dot * 2 + gap, cy, label, '#FFFFFF', F.semi, T.tiny, ready and 1 or 0.6)
    if pressed then U.ripple_at(key) end
    if hovered and tip then G.tip(tip) end
    return pressed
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
-- { { id, label, cp }... }. Returns the pick and the middle of `value`'s cell (the sub-tabs point at it).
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
        U.text_mid(dl, tx + pad / 2 + S(18), y + h / 2, tab[2], color, font, size)
        tx = tx + cw
    end
    return value, mid
end

-- a tab's own tabs: a bar of buttons under it, pointing up at it (`from`: that tab's middle), each as wide as its word and
-- an even share of what's left over, the picked one filled; tabs { { id, label, short }... }, the short
-- labels where the window is too narrow for the full ones. Returns the pick.
function G.subtabs(dl, key, x, y, w, h, tabs, value, from)
    local font, size, inset, gap = F.semi, T.small, S(2.5), S(2)
    local room = w - inset * 2 - gap * (#tabs - 1)
    local widths, sum
    local labels
    for _, try in ipairs({ { T.small }, { T.small, true }, { T.tiny, true } }) do
        size, widths, sum, labels = try[1], {}, 0, {}
        for i, tab in ipairs(tabs) do
            labels[i] = try[2] and tab[3] or tab[2]
            widths[i] = (U.measure(labels[i], font, size))
            sum = sum + widths[i]
        end
        if room - sum >= S(10) * #tabs then break end
    end
    local pad = math.max(0, (room - sum) / #tabs)
    local fill, edge = mix(P.bg, P.accent, 0.12), mix(P.line, P.accent, 0.55)
    -- the bar and its pointer
    local at = from
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(fill), S(8))
    dl:AddRect({ x, y }, { x + w, y + h }, u32(edge, 0.8), S(8), 15, 1)
    dl:AddTriangleFilled({ at - S(7), y + 1 }, { at, y - S(6) }, { at + S(7), y + 1 }, u32(edge, 0.8))
    dl:AddTriangleFilled({ at - S(5.5), y + S(1) }, { at, y - S(4.5) }, { at + S(5.5), y + S(1) }, u32(fill))
    local tx, top, bottom = x + inset, y + inset, y + h - inset
    for i, tab in ipairs(tabs) do
        local cw = widths[i] + pad
        imgui.SetCursorScreenPos({ tx, top })
        local pressed, _, hv = U.hit(key .. i, cw, bottom - top, S(6))
        if pressed then value = tab[1] end
        local t = ease(key .. i, value == tab[1] and 1 or 0)
        dl:AddRectFilled({ tx, top }, { tx + cw, bottom }, u32(mix(mix(P.card_hi, P.accent, 0.12 + 0.22 * hv), P.accent, t)), S(6))
        U.text_mid(dl, tx + pad / 2, y + h / 2, labels[i], mix(mix(P.text, P.dim, 0.35 * (1 - hv)), P.ink, t), font, size)
        tx = tx + cw + gap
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

-------------------------------------------------------------------------------
-- A list to pick from, with a search box over it (VanaRadio's dropdown): G.select draws its pick and opens it, and
-- G.draw_picker, once the window is drawn, draws the list in a window of its own under it
-------------------------------------------------------------------------------

local PICK = nil   -- the one open: { key, rect, options, value, query, focus, search, at, frame }
local PICKED = nil -- what was just picked, for its G.select to say next frame: { key, value, frame }

-- options { { id, name } | { header = name }... }. Returns the pick, and whether one was picked (the same again too).
function G.select(dl, key, x, cy, w, options, value, enabled)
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
    for _, o in ipairs(options) do if o.header == nil and o[1] == value then name = o[2] end end
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(P.well, P.card_hi, 0.4 * hv), a), r)
    dl:AddRect({ x, y }, { x + w, y + h }, u32(open and P.cyan or mix(P.line, P.accent, hv), open and 0.95 or a), r, 15, 1)
    U.text_mid(dl, x + S(9), cy, U.fit(name, F.text, T.small, w - S(32)), P.text, F.text, T.small, a)
    G.icon(dl, x + w - S(12), cy, CP.chev_down, mix(P.faint, P.text, math.max(hv, open and 1 or 0)), T.tiny * 0.8, a)
    return value, changed
end

function G.picking() return PICK ~= nil end

-- what's in the list: the options a search finds, by their names or their heading's, under the headings that have any
local ROW_H, HEAD_H = 25, 22
local function picker_rows(options, text)
    local rows, head, whole = {}, nil, false
    for i, o in ipairs(options) do
        if o.header ~= nil then
            head, whole = o, text ~= '' and o.header:lower():find(text, 1, true) ~= nil
        elseif text == '' or whole or o[2]:lower():find(text, 1, true) then
            if head ~= nil then rows[#rows + 1], head = head, nil end
            rows[#rows + 1] = { i, o }
        end
    end
    return rows
end

local function picker_row(dl, i, o, x, y, w, h, chosen)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, _, hv = U.hit('##vc_pick_' .. i, w, h, S(7))
    if chosen then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.accent, 0.2), S(7))
    elseif hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.text, 0.06 * hv), S(7)) end
    local font = chosen and F.semi or F.text
    U.text_mid(dl, x + S(10), y + h / 2, U.fit(o[2], font, T.small, w - S(chosen and 36 or 18)), chosen and P.text or mix(P.dim, P.text, 0.55 + 0.45 * hv), font, T.small)
    if chosen then G.icon(dl, x + w - S(16), y + h / 2, CP.check, P.cyan, T.tiny) end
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
    local w = math.max(r.w, S(170))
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
    if imgui.Begin('##vanacam_pick', nil, U.WINDOW_FLAGS + U.NO_SAVE) then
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
            G.field('##vc_pick_search', 'Search', d.query, w - S(14), T.small, 48)
            local text = d.query[1]:lower():gsub('^%s+', ''):gsub('%s+$', '')
            if d.query[1] == '' then G.icon(dl, x + w - S(21), y + S(19), CP.lens, P.faint, T.tiny) end
            imgui.SetCursorScreenPos({ x + S(5), y + S(37) })
            local lw = w - S(7)
            if imgui.BeginChild('##vc_pick_list', { lw, h - S(43) }, 256, 0) then -- (256: NavFlattened)
                ok, err = pcall(function ()
                    local cdl = imgui.GetWindowDrawList()
                    local ox, oy = imgui.GetCursorScreenPos()
                    local scroll, at = imgui.GetScrollY(), 0
                    for _, row in ipairs(picker_rows(d.options, text)) do
                        local rh = S(row.header ~= nil and HEAD_H or ROW_H)
                        local chosen = row.header == nil and row[2][1] == d.value
                        -- (opened on the one chosen now, in the middle)
                        if chosen and d.focus > 0 then imgui.SetScrollY(math.max(0, at + rh / 2 - (h - S(43)) / 2)) end
                        if at + rh >= scroll - S(90) and at <= scroll + h + S(90) then -- (only those in view, and near it)
                            if row.header ~= nil then
                                U.text_mid(cdl, ox + S(10), oy + at + rh / 2 + S(1), row.header, P.accent2, F.disp, T.small)
                            elseif picker_row(cdl, row[1], row[2], ox, oy + at, lw - S(12), rh - S(2), chosen) then
                                picked, PICKED = true, { key = d.key, value = row[2][1], frame = imgui.GetFrameCount() }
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

-- The window's background, over its panel: the header's colour, `head` tall, fading down to the glass (the kit's aurora
-- without its grid and its moving lights), and a soft shade in the window's top-left corner. `r`: the panel's rounding.
local SHADE, SHADE_A = 256, 0.5
function G.backdrop(dl, x, y, w, h, head, t, r)
    local c1 = mix(P.accent, P.cyan, 0.5 + 0.5 * math.sin(t * 0.6))
    local c2 = mix(P.accent2, P.accent, 0.5 + 0.5 * math.sin(t * 0.9 + 2))
    local function lc(f) return u32(mix(c1, P.glass, f), 0.32 * (1 - f)) end
    local function rc(f) return u32(mix(c2, P.glass, f), 0.18 * (1 - f)) end
    r = math.floor(r)
    -- how far in the rounded corner starts, `dy` down (a gradient's rectangle has square ones, so there it goes by the pixel)
    local function inset(dy)
        local yc = r - dy - 0.5
        return r - math.sqrt(r * r - yc * yc)
    end
    dl:PushClipRect({ x, y }, { x + w, y + h }, true)
    for dy = 0, r - 1 do
        local ins, f0, f1 = inset(dy), dy / head, (dy + 1) / head
        dl:AddRectFilledMultiColor({ x + ins, y + dy }, { x + w - ins, y + dy + 1 }, lc(f0), rc(f0), rc(f1), lc(f1))
    end
    dl:AddRectFilledMultiColor({ x, y + r }, { x + w, y + head }, lc(r / head), rc(r / head), u32(P.glass, 0), u32(P.glass, 0))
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
    for dy = 0, r - 1 do row(dy, dy + 1, inset(dy)) end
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

return G
