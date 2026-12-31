-- VanaCam's own controls, beside the Vana addons' shared ones (gfx.lua): the timeline's tools and record button, the rows'
-- names, steppers, parts that fold, a tab's own tabs and key caps. Returns G with them in it.
local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix

-- Font Awesome code points the window uses, beside gfx.lua's
for name, cp in pairs({
    camera = 0xF030, video = 0xF03D, film = 0xF008, play = 0xF04B, pause = 0xF04C, stop = 0xF04D, rewind = 0xF048,
    sliders = 0xF1DE, eye = 0xF06E, eye_off = 0xF070, magnet = 0xF076, sun = 0xF185, moon = 0xF186, palette = 0xF53F,
    cube = 0xF1B2, gauge = 0xF3FD, tag = 0xF02B, tree = 0xF1BB, seedling = 0xF4D8, folder = 0xF07B, pen = 0xF304,
    copy = 0xF0C5, plus = 0xF067, trash = 0xF2ED, wind = 0xF72E, loop = 0xF363, pin = 0xF3C5, curve = 0xF55B,
    route = 0xF4D7, clock = 0xF017, hourglass = 0xF252, locate = 0xF601, ease = 0xF1FE, cloud_sun = 0xF6C4,
    cloud = 0xF0C2, bullseye = 0xF140, crosshairs = 0xF05B, arrows_h = 0xF07E, droplet = 0xF043, fire = 0xF06D,
    water = 0xF773, lightbulb = 0xF0EB, person = 0xF183, users = 0xF0C0, list = 0xF03A, half = 0xF042, star = 0xF005,
    chev_left = 0xF053, image = 0xF03E, grid = 0xF00A, expand = 0xF065, bookmark = 0xF02E, keyboard = 0xF11C,
    orbit = 0xF021, user = 0xF007, magic = 0xF0D0, crop = 0xF125, stopwatch = 0xF2F2, walking = 0xF554, warn = 0xF071,
    lens = 0xF002, snowflake = 0xF2DC, compass = 0xF14E, floppy = 0xF0C7, file_export = 0xF56E, folder_open = 0xF07C,
    download = 0xF019, zoom_in = 0xF00E, zoom_out = 0xF010, filter = 0xF0B0, terminal = 0xF120,
}) do G.CP[name] = cp end
local CP = G.CP

-- an icon alone, no box, that is on or off: the accent's while on, grey while it isn't. Returns whether it was pressed.
G.TOOL_W = 26
function G.tool(dl, key, x, cy, cp, on, enabled, tip)
    enabled = enabled ~= false
    local w, h = S(G.TOOL_W), S(24)
    imgui.SetCursorScreenPos({ x, cy - h / 2 })
    local pressed, hovered, hv = U.hit(key, w, h, S(7))
    if not enabled then hv = 0 end
    local lit = G.ease(key .. '.on', on and 1 or 0)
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

-- the name: its icon (the accent's when `lit`) and its words; `tip` over them
function G.label(dl, x, cy, cp, label, lit, enabled, tip, w)
    local a = enabled == false and 0.45 or 1
    if cp then G.icon(dl, x + S(7), cy, cp, lit and P.accent or P.faint, T.tiny, a) end
    U.text_mid(dl, x + S(20), cy, label, lit and P.text or mix(P.dim, P.text, 0.45), F.text, T.small, a)
    if tip and G.over(x, cy - S(12), w or S(100), S(24)) then G.tip(tip) end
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
function G.fold(dl, key, x, y, w, label, folded, right_w)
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
        local t = G.ease(key .. i, value == tab[1] and 1 or 0)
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

return G
