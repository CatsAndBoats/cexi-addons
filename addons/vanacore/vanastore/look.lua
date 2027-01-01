-- The store's own pieces, over the Vana addons' look (gfx.lua) and kit (ui.lua): its icons, the small badges a card
-- wears, a heading over a block of cards, the compact action button (with a bar for a download's progress), a text link,
-- and its pictures. Everything is in the theme's colours (P) and the family's faces: Inter for what is read, Rajdhani
-- for headings.
local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix

local L = {}

-- the theme in use, and the colours the store adds to it
-- The theme's colours are also kept in a file, for /vana's VanaStore card to have them (Mods > DAT Mods).
local LOOK, told = 'look.json', nil
function L.apply(theme)
    U.apply_theme(theme)
    local colours, line = {}, ''
    for _, name in ipairs({ 'glass', 'line', 'accent', 'accent2', 'cyan', 'text', 'dim', 'ink' }) do
        colours[name] = P[name]
        line = line .. tostring(P[name])
    end
    if line ~= told then
        told = line
        pcall(function () vana.settings.write(LOOK, vana.json.encode(colours)) end)
    end
end

-------------------------------------------------------------------------------
-- Icons (Font Awesome code points, drawn by G.icon on their true middle)
-------------------------------------------------------------------------------

L.CP = {
    search = 0xF002, gear = 0xF013, xmark = 0xF00D, check = 0xF00C, rotate = 0xF2F9, back = 0xF060, forward = 0xF061,
    link = 0xF35D, download = 0xF019, shield = 0xF3ED, clock = 0xF017, box = 0xF466, cubes = 0xF1B3, globe = 0xF0AC,
    server = 0xF233, arrow_up = 0xF062, chev_left = 0xF053, chev_right = 0xF054, image = 0xF03E, warn = 0xF071,
    circle_up = 0xF0AA, layers = 0xF5FD, power = 0xF011, copy = 0xF0C5, user = 0xF007, store = 0xF54E,
    star = 0xF005, cal_plus = 0xF271, az = 0xF15D, sort = 0xF160, chev_down = 0xF078, chev_up = 0xF077,
    compass = 0xF14E, sliders = 0xF1DE, info = 0xF05A, gamepad = 0xF11B, list = 0xF03A, grid = 0xF009,
}

-------------------------------------------------------------------------------
-- Badges and headings
-------------------------------------------------------------------------------

-- A small badge: a few words on a pill. `kind`: 'ok' (installed), 'accent', 'red' (a refusal), 'quiet' (an outline:
-- Trusted), 'faint' (an outline, dimmer: Not reviewed), 'warn' (yellow: Not for retail).
local CHIP_H = 18
function L.chip_size(label) return U.measure(label, F.semi, T.tiny) + S(14), S(CHIP_H) end
function L.chip(dl, x, y, label, kind, alpha)
    local w, h = L.chip_size(label)
    local fill = (kind == 'ok' and P.cyan) or (kind == 'red' and P.danger) or (kind == 'accent' and P.accent) or (kind == 'warn' and P.warn) or nil
    if fill then
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(fill, 0.2 * (alpha or 1)), h / 2)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(fill, 0.8 * (alpha or 1)), h / 2, 15, 1)
        U.text_center(dl, x, y + h / 2, w, label, mix(fill, P.text, 0.3), F.semi, T.tiny, alpha)
    else
        local col = kind == 'faint' and P.faint or P.dim
        dl:AddRect({ x, y }, { x + w, y + h }, u32(col, 0.6 * (alpha or 1)), h / 2, 15, 1)
        U.text_center(dl, x, y + h / 2, w, label, col, F.semi, T.tiny, alpha)
    end
    return w, h
end

-- The green "Installed" badge, a tick before the word, on a dark ground so it reads over a picture. Its right edge at
-- `right`, its top at `top`; returns its width and height.
local function badge_size(label) return S(8) + S(11) + S(4) + U.measure(label, F.semi, T.tiny) + S(9), S(CHIP_H) end
local function badge(dl, x, top, label, col, cp, alpha)
    alpha = alpha or 1
    local w, h = badge_size(label)
    dl:AddRectFilled({ x, top }, { x + w, top + h }, u32(P.ink, 0.82 * alpha), h / 2)
    dl:AddRectFilled({ x, top }, { x + w, top + h }, u32(col, 0.16 * alpha), h / 2)
    dl:AddRect({ x, top }, { x + w, top + h }, u32(col, 0.85 * alpha), h / 2, 15, 1)
    G.icon(dl, x + S(8) + S(5.5), top + h / 2, cp, col, T.tiny, alpha)
    U.text_mid(dl, x + S(8) + S(11) + S(4), top + h / 2, label, col, F.semi, T.tiny, alpha)
    return w, h
end
function L.installed_size() return badge_size('Installed') end
function L.installed(dl, right, top, alpha)
    local w = badge_size('Installed')
    return badge(dl, right - w, top, 'Installed', P.ok, L.CP.check, alpha)
end
-- the gold "Just updated!" badge, for an addon updated within the hour; its left edge at x
function L.just_updated(dl, x, top, alpha) return badge(dl, x, top, 'Just updated!', P.gold, L.CP.clock, alpha) end

-- A pane of the tabs' glass (gfx.lua's glass_pill), toned down to sit behind words: the accent fading left to right, a
-- light over its top that fades down, and a glint along its top and bottom edges.
function L.glass(dl, x, y, w, h, radius, a)
    a = a or 1
    x, y, w, h = math.floor(x + 0.5), math.floor(y + 0.5), math.floor(w + 0.5), math.floor(h + 0.5)
    local r = math.max(1, math.floor(radius + 0.5))
    local from, to = mix(P.bg, P.accent, 0.30), mix(P.bg, P.accent, 0.05)
    local deep = math.max(r + 1, math.floor(h * 0.55))
    local function shade(top, bottom, inset)
        local l, rr = u32(mix(from, to, inset / w), a), u32(mix(from, to, 1 - inset / w), a)
        dl:AddRectFilledMultiColor({ x + inset, top }, { x + w - inset, bottom }, l, rr, rr, l)
    end
    local function light(k) return u32('#FFFFFF', 0.09 * math.max(0, 1 - k / deep) * a) end
    for k = 0, r - 1 do
        local inset = r - math.sqrt(r * r - (r - k - 0.5) ^ 2)
        shade(y + k, y + k + 1, inset)
        shade(y + h - k - 1, y + h - k, inset)
        dl:AddRectFilled({ x + inset, y + k }, { x + w - inset, y + k + 1 }, light(k))
    end
    shade(y + r, y + h - r, 0)
    dl:AddRectFilledMultiColor({ x, y + r }, { x + w, y + deep }, light(r), light(r), light(deep), light(deep))
    dl:AddRect({ x, y }, { x + w, y + h }, u32(P.accent, 0.28 * a), r, 15, 1)
    local glint = mix(P.accent, '#FFFFFF', 0.6)
    local none = u32(glint, 0)
    local function line(top, peak, strength)
        local lit, x1, x2 = u32(glint, strength * a), x + r, x + w - r
        local at = math.floor(x1 + (x2 - x1) * peak + 0.5)
        dl:AddRectFilledMultiColor({ x1, top }, { at, top + 1 }, none, lit, lit, none)
        dl:AddRectFilledMultiColor({ at, top }, { x2, top + 1 }, lit, none, none, lit)
    end
    line(y, 0.25, 0.75)
    line(y + h - 1, 0.75, 0.4)
end

-- a heading's words, in the display face; returns how wide
function L.label(dl, x, cy, label, color, alpha)
    U.text_mid(dl, x, cy, label, color or P.accent2, F.disp, T.small, alpha)
    return U.measure(label, F.disp, T.small)
end

-- A heading over a block: its icon (if any), its name, a hairline, and `count` at the right. Returns how tall it is.
L.HEADING = 24
function L.heading(dl, x, y, w, label, count, color, cp)
    local cy = y + S(L.HEADING) / 2
    color = color or P.accent2
    local lx = x
    if cp then
        G.icon(dl, x + S(6), cy, cp, color, T.tiny)
        lx = x + S(17)
    end
    local lw = L.label(dl, lx, cy, label, color)
    local right = x + w
    if count and count ~= '' then
        local cw = U.measure(count, F.text, T.tiny)
        right = x + w - cw
        U.text_mid(dl, right, cy, count, P.faint, F.text, T.tiny)
        right = right - S(10)
    end
    if lx + lw + S(10) < right then dl:AddLine({ lx + lw + S(10), cy }, { right, cy }, u32(P.line), 1) end
    return S(L.HEADING)
end

-------------------------------------------------------------------------------
-- The action button and the text link
-------------------------------------------------------------------------------

-- A button, its middle on cy: 'solid' in `color` (the theme's accent by default), or 'ghost' (outlined in it). opts:
-- kind, color, disabled, tip, h, and progress (0..1 a bar fills it from the left; below 0, how far isn't known: a band
-- sweeps across it). Returns whether it was pressed, and whether the pointer is on it.
function L.action(dl, key, x, cy, w, label, opts)
    opts = opts or {}
    local h, r = S(opts.h or 24), S(opts.h and opts.h > 30 and 10 or 8)
    local font, size = opts.font or F.semi, opts.size or T.small
    local y = cy - h / 2
    local col = opts.color or P.accent
    imgui.SetCursorScreenPos({ x, y })
    local pressed, hovered, hv = U.hit(key, w, h, r)
    if opts.disabled then pressed, hv = false, 0 end
    if opts.progress then
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(col, 0.10), r)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(col, 0.6), r, 15, 1)
        if opts.progress < 0 then
            local at = (U.clock() * 0.9) % 1.4 - 0.2
            dl:PushClipRect({ x + w * math.max(0, at - 0.2), y }, { x + w * math.min(1, at + 0.2), y + h }, true)
            dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(col, 0.28), r)
            dl:PopClipRect()
            U.text_center(dl, x, cy, w, label, col, font, size)
        else
            local split = x + w * math.max(0.03, math.min(1, opts.progress))
            dl:PushClipRect({ split, y }, { x + w, y + h }, true)
            U.text_center(dl, x, cy, w, label, col, font, size)
            dl:PopClipRect()
            dl:PushClipRect({ x, y }, { split, y + h }, true)
            dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(col), r)
            U.text_center(dl, x, cy, w, label, P.ink, font, size)
            dl:PopClipRect()
        end
        if hovered and opts.tip then G.tip(opts.tip) end
        return false, hovered
    end
    local a = opts.disabled and 0.45 or 1
    local fg
    if (opts.kind or 'solid') == 'solid' then
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(col, a), r)
        dl:AddRectFilledMultiColor({ x + r / 2, y }, { x + w - r / 2, y + h }, u32('#FFFFFF', 0.14 * a), u32('#FFFFFF', 0.08 * a),
            u32(P.ink, 0.12 * a), u32(P.ink, 0.06 * a))
        dl:AddRect({ x, y }, { x + w, y + h }, u32('#FFFFFF', (0.18 + 0.2 * hv) * a), r, 15, 1)
        if hv > 0 then dl:AddRect({ x - S(2), y - S(2) }, { x + w + S(2), y + h + S(2) }, u32(col, 0.45 * hv), r + S(2), 15, S(2)) end
        fg = P.ink
    else
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(col, (0.07 + 0.14 * hv) * a), r)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(col, (0.4 + 0.5 * hv) * a), r, 15, 1)
        fg = mix(col, P.text, 0.3 * hv)
    end
    U.draw_ripples(dl, key, x, y, w, h, opts.kind == 'ghost' and col or '#FFFFFF')
    U.text_center(dl, x, cy, w, label, fg, font, size, a)
    if pressed then U.ripple_at(key) end
    if hovered and opts.tip then G.tip(opts.tip) end
    return pressed, hovered
end
function L.action_w(label, min, font, size) return math.max(S(min or 72), U.measure(label, font or F.semi, size or T.small) + S(24)) end

-- words that act as a link: dim, the accent under the pointer, with a rule under them then. opts: font, size, color,
-- icon (a code point), icon_after, tip. Returns whether it was pressed, hovered, and its width.
function L.link(dl, key, x, cy, label, opts)
    opts = opts or {}
    local font, size = opts.font or F.text, opts.size or T.small
    local tw, th = U.measure(label, font, size)
    local iw = opts.icon and (S(size) + S(4)) or 0
    imgui.SetCursorScreenPos({ x, cy - th / 2 - S(3) })
    local pressed, hovered, hv = U.hit(key, tw + iw, th + S(6), S(4))
    local col = mix(opts.color or P.dim, P.text, hv)
    local tx = x
    if opts.icon and not opts.icon_after then
        G.icon(dl, x + S(size) / 2, cy, opts.icon, col, size * 0.85)
        tx = x + iw
    end
    U.text_mid(dl, tx, cy, label, col, font, size)
    if opts.icon and opts.icon_after then G.icon(dl, tx + tw + S(4) + S(size) / 2, cy, opts.icon, col, size * 0.8) end
    if hv > 0.02 then dl:AddLine({ tx, cy + th / 2 + 1 }, { tx + tw * hv, cy + th / 2 + 1 }, u32(P.accent, 0.7 * hv), 1) end
    if hovered then
        imgui.SetMouseCursor(7)
        if opts.tip then G.tip(opts.tip) end
    end
    return pressed, hovered, tw + iw
end

-------------------------------------------------------------------------------
-- Pictures
-------------------------------------------------------------------------------

-- a picture filling a box, cropped to it about its top middle (a window's header is what tells it apart)
function L.cover(dl, tex, iw, ih, x, y, w, h, alpha, rounding, corners)
    local u0, v0, u1, v1 = 0, 0, 1, 1
    local ai, ab = iw / math.max(1, ih), w / math.max(1, h)
    if ai > ab then
        local f = ab / ai
        u0, u1 = (1 - f) / 2, (1 + f) / 2
    else
        v1 = ai / ab
    end
    local col = u32('#FFFFFF', alpha)
    if rounding and rounding > 0 and dl.AddImageRounded then
        dl:AddImageRounded(tex, { x, y }, { x + w, y + h }, { u0, v0 }, { u1, v1 }, col, rounding, corners or 15)
    else
        dl:AddImage(tex, { x, y }, { x + w, y + h }, { u0, v0 }, { u1, v1 }, col)
    end
end

-- a picture whole inside a box
function L.contain(dl, tex, iw, ih, x, y, w, h, alpha)
    local s = math.min(w / math.max(1, iw), h / math.max(1, ih))
    local dw, dh = iw * s, ih * s
    local dx, dy = x + (w - dw) / 2, y + (h - dh) / 2
    dl:AddImage(tex, { dx, dy }, { dx + dw, dy + dh }, { 0, 0 }, { 1, 1 }, u32('#FFFFFF', alpha))
    return dx, dy, dw, dh
end

-- what stands in for an addon with no picture: its initial, in the display face, on the well's colour
function L.placeholder(dl, x, y, w, h, title, alpha, rounding, corners)
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(P.well, P.card, 0.5), alpha), rounding or 0, corners or 15)
    local letter = (title or '?'):sub(1, 1):upper()
    local size = math.max(T.h2, math.min(56, h / U.scale() * 0.42))
    U.text_center(dl, x, y + h / 2, w, letter, mix(P.card_hi, P.dim, 0.35), F.dispb, size, alpha)
end

return L
