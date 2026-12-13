-- VanaMaps' own drawing, beside the Vana addons' shared controls (gfx.lua): the map's markers (the player's arrow, pins, party
-- dots, the target's reticle, the ways out), its glass buttons, and buttons of any size. Returns G with them in it.
local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix

-- Font Awesome code points the window uses, beside gfx.lua's
for name, cp in pairs({
    locate = 0xF601, crosshairs = 0xF05B, map = 0xF279, thumbtack = 0xF08D, share = 0xF1E0, copy = 0xF0C5,
    pen = 0xF304, trash = 0xF2ED, back = 0xF060, forward = 0xF061, plus = 0xF067, minus = 0xF068, expand = 0xF065,
    compass = 0xF14E, bookmark = 0xF02E, bars = 0xF0C9, save = 0xF0C7, plane = 0xF1D8, comment = 0xF075,
    gamepad = 0xF11B, globe = 0xF0AC, pin = 0xF3C5, inbox = 0xF01C, chev_left = 0xF053, user = 0xF007, users = 0xF0C0,
    keyboard = 0xF11C, eye = 0xF06E, grip = 0xF58E, signs = 0xF277, image = 0xF03E, clock = 0xF017, bell = 0xF0F3,
    rotate = 0xF2F9, arrows = 0xF0B2, zoom_in = 0xF00E, zoom_out = 0xF010, link = 0xF0C1, bullhorn = 0xF0A1,
    sliders = 0xF1DE, refresh = 0xF021, paw = 0xF1B0, map_pin = 0xF5A0, maximize = 0xF2D0,
}) do G.CP[name] = cp end
G.PICK_W = 210 -- ("Map 12 of 18, you are here" whole)

-- the kit's button, w by h, with one of those icons before its label (cp, or none): the kit draws the button, this its words
function G.box_button(dl, key, x, y, w, h, label, color, kind, cp, size)
    size = size or T.small
    local pressed, hovered = U.button(dl, key, x, y, w, h, '', color, kind, nil, F.semi, size)
    local cy = y + h / 2
    if kind == 'solid' then cy = cy - S(1.5) * (U.A.hover[key] or 0) end -- (it rises under the pointer)
    local fg = kind == 'solid' and P.ink or color
    local tw, th = U.measure(label, F.semi, size)
    local iw = cp and th + S(5) or 0
    local sx = x + (w - tw - iw) / 2
    if cp then G.icon(dl, sx + th / 2, cy, cp, fg, size - 1) end
    U.text(dl, sx + iw, cy - th / 2, label, fg, F.semi, size)
    return pressed, hovered
end

-- a square glass button for the map's own controls (zoom, floors): dark, so it reads over any map
function G.map_button(dl, key, x, y, w, h, cp, label, on, tip)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, hovered, hv = U.hit(key, w, h, S(8))
    local col = on and P.accent or P.text
    if cp and not label then
        local cx, cy = G.icon_spot(x + w / 2, y + h / 2, cp, T.small)
        x, y = cx - w / 2, cy - h / 2
    end
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.bg, 0.86), S(8))
    if on then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.accent, 0.26), S(8)) end
    if hv > 0 then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.text, 0.08 * hv), S(8)) end
    dl:AddRect({ x, y }, { x + w, y + h }, u32(on and P.accent or P.line, on and 0.95 or (0.9 + 0.1 * hv)), S(8), 15, 1)
    if cp then
        G.icon(dl, x + (label and S(14) or w / 2), y + h / 2, cp, mix(col, P.text, hv * 0.4), T.small)
    end
    if label then
        local lx = x + (cp and S(26) or 0)
        U.text_center(dl, lx, y + h / 2, w - (cp and S(30) or 0), label, on and P.text or mix(P.dim, P.text, hv), F.semi, T.small)
    end
    if hovered and tip then G.tip(tip) end
    return pressed, hovered
end

-- a marked row's background: the accent, with a sheen on its left that fades out along the row
function G.marked(dl, x, y, w, h, alpha)
    local r = math.floor(S(7))
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.accent, alpha), r)
    local reach, shine = math.min(w * 0.6, S(150)), mix(P.cyan, '#FFFFFF', 0.35)
    local function strip(y0, y1, ins)
        -- (brightest at the top left; inside the corners it starts as far along the fade as it starts along the row)
        local function c(at) return u32(shine, (0.28 - 0.17 * (at - y) / h) * (1 - ins / reach)) end
        local none = u32(shine, 0)
        dl:AddRectFilledMultiColor({ x + ins, y0 }, { x + reach, y1 }, c(y0), none, none, c(y1))
    end
    -- the rounded corners a pixel at a time, as a gradient's rectangle has square ones
    for dy = 0, r - 1 do
        local yc = r - dy - 0.5
        local ins = r - math.sqrt(r * r - yc * yc)
        strip(y + dy, y + dy + 1, ins)
        strip(y + h - dy - 1, y + h - dy, ins)
    end
    strip(y + r, y + h - r, 0)
end

-- a point turned by an angle about (cx, cy)
local function turn(cx, cy, c, s, x, y) return { cx + x * c - y * s, cy + x * s + y * c } end

-- The player's arrow: a chevron pointing along `angle` (radians, 0 = the map's right, clockwise), over a soft pulse.
function G.arrow(dl, cx, cy, r, angle, color, t, alpha)
    alpha = alpha or 1
    local c, s = math.cos(angle), math.sin(angle)
    local pulse = (t * 0.7) % 1
    dl:AddCircle({ cx, cy }, r * (1.1 + 1.5 * pulse), u32(color, 0.5 * (1 - pulse) * alpha), 40, S(1.5))
    for i = 3, 1, -1 do dl:AddCircleFilled({ cx, cy }, r * (0.9 + 0.35 * i), u32(color, 0.07 * alpha), 32) end
    local tip, bl, notch, br = turn(cx, cy, c, s, r * 1.15, 0), turn(cx, cy, c, s, -r * 0.85, r * 0.78), turn(cx, cy, c, s, -r * 0.4, 0),
        turn(cx, cy, c, s, -r * 0.85, -r * 0.78)
    -- its shadow, a touch down
    local d = S(1.5)
    dl:AddTriangleFilled({ tip[1], tip[2] + d }, { bl[1], bl[2] + d }, { notch[1], notch[2] + d }, u32('#000000', 0.45 * alpha))
    dl:AddTriangleFilled({ tip[1], tip[2] + d }, { notch[1], notch[2] + d }, { br[1], br[2] + d }, u32('#000000', 0.45 * alpha))
    dl:AddTriangleFilled(tip, bl, notch, u32(mix(color, '#FFFFFF', 0.25), alpha))
    dl:AddTriangleFilled(tip, notch, br, u32(mix(color, '#000000', 0.12), alpha))
    local line = u32('#FFFFFF', 0.95 * alpha)
    local wdt = math.max(1.2, S(1.4))
    dl:AddLine(tip, bl, line, wdt) dl:AddLine(bl, notch, line, wdt) dl:AddLine(notch, br, line, wdt) dl:AddLine(br, tip, line, wdt)
end

-- A pin: a drop standing on (x, y), its icon in the head. `grow` 1 is its usual size; `lift` raises it (the fall-in).
function G.pin(dl, x, y, r, cp, color, grow, alpha, selected, t, lift)
    alpha = alpha or 1
    r = r * (grow or 1)
    local hy = y - r * 1.55 - (lift or 0)
    -- its shadow on the ground
    dl:AddEllipseFilled({ x, y + r * 0.08 }, { r * 0.62, r * 0.22 }, u32('#000000', 0.38 * alpha), 0, 20)
    if selected then
        local pulse = 0.6 + 0.4 * math.sin((t or 0) * 4)
        for i = 3, 1, -1 do dl:AddCircleFilled({ x, hy }, r + S(2.5) * i, u32(color, 0.10 * pulse * alpha), 32) end
    end
    local dark = mix(color, '#000000', 0.35)
    dl:AddTriangleFilled({ x - r * 0.78, hy + r * 0.62 }, { x + r * 0.78, hy + r * 0.62 }, { x, y - (lift or 0) }, u32(dark, alpha))
    dl:AddCircleFilled({ x, hy }, r, u32(color, alpha), 32)
    dl:AddCircleFilled({ x, hy }, r * 0.74, u32(mix(color, '#000000', 0.55), alpha), 28)
    dl:AddCircle({ x, hy }, r, u32('#FFFFFF', (selected and 0.95 or 0.55) * alpha), 32, selected and S(1.8) or S(1.1))
    -- (the icon's size in the kit's units: r is in pixels already)
    G.icon(dl, x, hy, cp, '#FFFFFF', r * 0.92 / math.max(0.01, U.scale()), alpha)
    return hy
end

-- a party member's dot with its job's letters
function G.member(dl, x, y, r, color, label, alpha)
    alpha = alpha or 1
    dl:AddCircleFilled({ x, y + S(1.5) }, r, u32('#000000', 0.45 * alpha), 24)
    dl:AddCircleFilled({ x, y }, r, u32(mix(color, P.ink, 0.55), alpha), 24)
    dl:AddCircle({ x, y }, r, u32(color, alpha), 24, S(1.6))
    if label then U.text_center(dl, x - r, y, r * 2, label, color, F.bold, (r * 0.78) / math.max(0.01, U.scale()), alpha) end
end

-- the target's reticle
function G.reticle(dl, x, y, r, color, t, alpha)
    alpha = alpha or 1
    local a = t * 1.2
    dl:AddCircle({ x, y }, r, u32('#000000', 0.5 * alpha), 32, S(3.2))
    dl:AddCircle({ x, y }, r, u32(color, alpha), 32, S(1.6))
    for i = 0, 3 do
        local c, s = math.cos(a + i * math.pi / 2), math.sin(a + i * math.pi / 2)
        dl:AddLine({ x + c * r * 0.55, y + s * r * 0.55 }, { x + c * r * 1.45, y + s * r * 1.45 }, u32(color, alpha), S(1.6))
    end
    dl:AddCircleFilled({ x, y }, S(2), u32(color, alpha), 12)
end

-- a way into a neighbouring zone where its picture (icons\zone_line.png) can't be loaded: a small dark signpost badge
function G.way(dl, x, y, r, hv, t, alpha)
    alpha = alpha or 1
    r = r * (1 + 0.22 * hv)
    dl:AddCircleFilled({ x, y + S(1.5) }, r + S(1), u32('#000000', 0.4 * alpha), 24)
    dl:AddCircleFilled({ x, y }, r, u32(mix(P.bg, P.cyan, 0.12 + 0.2 * hv), 0.94 * alpha), 24)
    dl:AddCircle({ x, y }, r, u32(mix(P.cyan, '#FFFFFF', hv), (0.75 + 0.25 * hv) * alpha), 24, S(1.4))
    if hv > 0.02 then dl:AddCircle({ x, y }, r + S(3), u32(P.cyan, 0.35 * hv * alpha), 24, S(2)) end
    G.icon(dl, x, y, G.CP.signs, mix(P.cyan, '#FFFFFF', 0.3 + 0.7 * hv), r * 1.0 / math.max(0.01, U.scale()), alpha)
end

-- a name tag beside a marker: a dark pill, so it reads over a parchment map or a blue one
function G.tag(dl, x, cy, label, color, alpha, font, size)
    font, size = font or F.semi, size or T.tiny
    local tw, th = U.measure(label, font, size)
    local w, h = tw + S(12), th + S(6)
    dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(P.bg, 0.88 * (alpha or 1)), h / 2)
    dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(color or P.line, 0.7 * (alpha or 1)), h / 2, 15, 1)
    U.text(dl, x + S(6), cy - th / 2, label, color or P.text, font, size, alpha)
    return w, h
end

return G
