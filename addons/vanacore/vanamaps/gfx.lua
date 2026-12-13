-- Drawing that the kit (ui.lua) hasn't got: icons by code point, the map's markers (the player's arrow, pins, party
-- dots, the target's reticle), and VanaCam's and VanaRadio's look: the tabs, the compact controls, the text box and the window's
-- background.
local imgui = vana.imgui
local U = require('ui')
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix

local G = {}

-- Font Awesome code points the windows use (the pins' own are in pins.lua)
G.CP = {
    locate = 0xF601, crosshairs = 0xF05B, map = 0xF279, thumbtack = 0xF08D, share = 0xF1E0, copy = 0xF0C5, pen = 0xF304,
    trash = 0xF2ED, layers = 0xF5FD, back = 0xF060, forward = 0xF061, plus = 0xF067, minus = 0xF068, expand = 0xF065,
    compass = 0xF14E, search = 0xF002, bookmark = 0xF02E, bars = 0xF0C9, gear = 0xF013, xmark = 0xF00D, check = 0xF00C,
    save = 0xF0C7, plane = 0xF1D8, comment = 0xF075, gamepad = 0xF11B, info = 0xF05A, globe = 0xF0AC, pin = 0xF3C5,
    inbox = 0xF01C, chev_right = 0xF054, chev_down = 0xF078, chev_left = 0xF053, user = 0xF007, users = 0xF0C0,
    keyboard = 0xF11C, eye = 0xF06E, grip = 0xF58E, signs = 0xF277, image = 0xF03E, clock = 0xF017, bell = 0xF0F3,
    rotate = 0xF2F9, arrows = 0xF0B2, zoom_in = 0xF00E, zoom_out = 0xF010, link = 0xF0C1, bullhorn = 0xF0A1,
    sliders = 0xF1DE, refresh = 0xF021, paw = 0xF1B0, map_pin = 0xF5A0, minimize = 0xF2D1, maximize = 0xF2D0,
}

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
-- (the font's ascent), and scaled down. (Kept by size in pixels: the map and the monster card have scales of their own.)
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

-- (cx, cy) moved to where an icon there really has its middle, half a pixel at most, for the box or circle round it. The
-- height is the same for every icon, so a row of them keeps its line.
function G.icon_spot(cx, cy, cp, size)
    local gx = icon_mid(cp, size)
    local _, gy = icon_mid(G.CP.gear, size)
    return math.floor(cx - gx + 0.5) + gx, math.floor(cy - gy + 0.5) + gy
end

-- values eased between frames, by key (a switch's knob, a tab's pill)
local eased, frame_dt = {}, 0.016
function G.frame(dt) frame_dt = dt end
local function ease(key, target)
    local v = eased[key]
    if v == nil then v = target end
    v = v + (target - v) * math.min(1, frame_dt * 14)
    if math.abs(target - v) < 0.002 then v = target end
    eased[key] = v
    return v
end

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

-- A hint by the pointer for the thing it is on: said while drawing, drawn by G.draw_tip at the frame's end over
-- everything (ImGui's own tooltip comes without its background in this theme).
local TIP = { text = nil, shown = nil, since = 0, alpha = 0 }
function G.tip(text) if not G.no_tips then TIP.text, TIP.x, TIP.y = text, CORNER.x, CORNER.y end end
function G.draw_tip(dt)
    local text = TIP.text
    TIP.text = nil
    if text ~= TIP.shown then TIP.shown, TIP.since = text, U.clock() end
    if text == nil then TIP.alpha = 0 return end
    -- (a moment's rest on the thing first, so a pointer crossing the window doesn't trail hints)
    if U.clock() - TIP.since < 0.35 then return end
    TIP.alpha = math.min(1, TIP.alpha + dt * 8)
    local tw, th = U.measure(text, F.text, T.small)
    local w, h = tw + S(20), th + S(12)
    local a = TIP.alpha
    tip_box(TIP.x or 0, TIP.y or 0, w, h, function (dl, x, y)
        dl:AddRectFilled({ x, y + S(2) }, { x + w, y + h + S(2) }, u32('#000000', 0.35 * a), S(8))
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.glass, 0.98 * a), S(8))
        dl:AddRect({ x, y }, { x + w, y + h }, u32(mix(P.accent, P.line, 0.5), 0.95 * a), S(8), 15, 1)
        U.text(dl, x + S(10), y + S(6), text, P.text, F.text, T.small, a)
    end)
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

-- the kit's button, with one of those icons before its label (cp, or none): the kit draws the button, this its words
function G.button(dl, key, x, y, w, h, label, color, kind, cp, size)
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

-- a row of small pills, one of them picked: items { { id, label }... }. Wraps to the width. Returns the id pressed (or
-- nil) and the y its last line ends at.
function G.chips(dl, key, x, cy, w, items, value)
    local cx, picked, h = x, nil, S(20)
    for i, item in ipairs(items) do
        local cw = U.measure(item[2], F.semi, T.tiny) + S(16)
        if cx > x and cx + cw > x + w then cx, cy = x, cy + S(24) end
        local y = cy - h / 2
        imgui.SetCursorScreenPos({ cx, y })
        local pressed, _, hv = U.hit(key .. i, cw, h, h / 2)
        local on = item[1] == value
        dl:AddRectFilled({ cx, y }, { cx + cw, y + h }, u32(P.accent, on and 0.28 or 0.05 + 0.1 * hv), h / 2)
        dl:AddRect({ cx, y }, { cx + cw, y + h }, u32(P.accent, on and 0.95 or 0.22 + 0.4 * hv), h / 2, 15, 1)
        U.text_center(dl, cx, cy, cw, item[2], on and mix(P.accent, P.text, 0.35) or mix(P.accent, P.dim, 0.45 - 0.3 * hv), F.semi, T.tiny)
        if pressed then picked = item[1] end
        cx = cx + cw + S(5)
    end
    return picked, cy + S(13)
end

-- a switch, and its words after it (a click on them is one on the switch). Returns its state.
function G.switch(dl, key, x, cy, label, on)
    local w, h = S(30), S(16)
    local lw = U.measure(label, F.text, T.small)
    imgui.SetCursorScreenPos({ x, cy - S(11) })
    local pressed, _, hv = U.hit(key, w + S(8) + lw, S(22), h / 2, { x = x, y = cy - h / 2, w = w, h = h })
    if pressed then on = not on end
    local t = ease(key, on and 1 or 0)
    dl:AddRectFilled({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(mix(P.well, P.accent, t)), h / 2)
    dl:AddRect({ x, cy - h / 2 }, { x + w, cy + h / 2 }, u32(mix(P.line, P.accent, math.max(t, hv * 0.6))), h / 2, 15, 1)
    local kx = x + h / 2 + (w - h) * t
    dl:AddCircleFilled({ kx, cy + 1 }, h / 2 - S(2.5), u32(P.ink, 0.5), 20)
    dl:AddCircleFilled({ kx, cy }, h / 2 - S(2.5), u32(mix('#C9CEDB', '#FFFFFF', t)), 20)
    U.text_mid(dl, x + w + S(8), cy, label, mix(P.dim, P.text, 0.5 + 0.5 * math.max(t, hv)), F.text, T.small)
    return on
end

-- a slider, its value after it, `w` wide with it. Returns the value, whether it moved, and whether it was let go.
function G.slider(dl, key, x, cy, w, value, min, max, fmt, step)
    local tw = math.max(S(30), w - S(44))
    imgui.SetCursorScreenPos({ x - S(6), cy - S(11) })
    local _, _, hv = U.hit(key, tw + S(12), S(22))
    local active, released, moved = imgui.IsItemActive(), imgui.IsItemDeactivated(), false
    if active then
        local mx = imgui.GetMousePos()
        local v = min + (max - min) * math.max(0, math.min(1, (mx - x) / tw))
        if step then v = math.max(min, math.min(max, math.floor(v / step + 0.5) * step)) end
        if math.abs(v - value) > 1e-6 then value, moved = v, true end
    end
    local f = math.max(0, math.min(1, (value - min) / (max - min)))
    local th = S(4)
    dl:AddRectFilled({ x, cy - th / 2 }, { x + tw, cy + th / 2 }, u32(P.well), th / 2)
    dl:AddRect({ x, cy - th / 2 }, { x + tw, cy + th / 2 }, u32(P.line), th / 2, 15, 1)
    if f > 0 then
        dl:AddRectFilledMultiColor({ x, cy - th / 2 }, { x + tw * f, cy + th / 2 }, u32(P.accent), u32(P.cyan), u32(P.cyan), u32(P.accent))
    end
    local kx, grab = x + tw * f, math.max(hv, active and 1 or 0)
    local kr = S(5.5) + S(1.5) * grab
    if grab > 0 then dl:AddCircleFilled({ kx, cy }, kr + S(4), u32(P.cyan, 0.18 * grab), 24) end
    dl:AddCircleFilled({ kx, cy + 1 }, kr, u32(P.ink, 0.5), 24)
    dl:AddCircleFilled({ kx, cy }, kr, u32(active and P.cyan or '#F4F6FB'), 24)
    local label = string.format(fmt, value)
    U.text_mid(dl, x + w - U.measure(label, F.semi, T.tiny), cy, label, active and P.cyan or P.dim, F.semi, T.tiny)
    return value, moved, released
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

-- A list to pick from, with a search box over it (VanaCam's and VanaRadio's): G.dropdown draws its pick and opens it, and
-- G.draw_picker, once the window is drawn, draws the list in a window of its own under it.
local PICK = nil   -- the one open: { key, rect, options, value, query, focus, search, at, frame }
local PICKED = nil -- what was just picked, for its G.dropdown to say next frame: { key, value, frame }
local PICK_ROW = 25

-- options { { id, name }... }, centred on cy; returns the pick
function G.dropdown(dl, key, x, cy, w, options, value)
    local h, r = S(24), S(7)
    local y, frame = cy - h / 2, imgui.GetFrameCount()
    if PICKED ~= nil and PICKED.key == key then
        if frame - PICKED.frame <= 1 then value = PICKED.value end
        PICKED = nil
    end
    imgui.SetCursorScreenPos({ x, y })
    local pressed, _, hv = U.hit(key, w, h, r)
    local open = PICK ~= nil and PICK.key == key
    if pressed then
        open = not open
        PICK = open and { key = key, query = { '' }, last = '', focus = 3, search = true, at = U.clock() } or nil
    end
    if open then
        PICK.rect, PICK.options, PICK.value, PICK.frame = { x = x, y = y, w = w, h = h }, options, value, frame
        PICK.rect.sx, PICK.rect.sy = G.drawn(x, y)
    end
    local name = '?'
    for _, o in ipairs(options) do if o.id == value then name = o.name end end
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(P.well, P.card_hi, 0.4 * hv)), r)
    dl:AddRect({ x, y }, { x + w, y + h }, u32(open and P.cyan or mix(P.line, P.accent, hv), open and 0.95 or 1), r, 15, 1)
    U.text_mid(dl, x + S(9), cy, U.fit(name, F.text, T.small, w - S(32)), P.text, F.text, T.small)
    G.icon(dl, x + w - S(12), cy, G.CP.chev_down, mix(P.faint, P.text, math.max(hv, open and 1 or 0)), T.tiny * 0.8)
    return value
end

function G.picking() return PICK ~= nil end
function G.close_picker() PICK = nil end

local function picker_row(dl, i, o, x, y, w, h, chosen)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, _, hv = U.hit('##vm_pick_' .. i, w, h, S(7))
    if chosen then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.accent, 0.2), S(7))
    elseif hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.text, 0.06 * hv), S(7)) end
    local font = chosen and F.semi or F.text
    U.text_mid(dl, x + S(10), y + h / 2, U.fit(o.name, font, T.small, w - S(chosen and 36 or 18)), chosen and P.text or mix(P.dim, P.text, 0.55 + 0.45 * hv), font, T.small)
    if chosen then G.icon(dl, x + w - S(16), y + h / 2, G.CP.check, P.cyan, T.tiny) end
    return pressed
end

-- alpha: the window's own
function G.draw_picker(alpha)
    local d = PICK
    if d == nil then return end
    -- (what opened it wasn't drawn: the settings left, the window shut)
    if d.frame ~= imgui.GetFrameCount() then PICK = nil return end
    local sw, sh = vana.ui.screen()
    local r = d.rect
    local w = math.max(r.w, S(210)) -- ("Map 12 of 18, you are here" whole)
    local h = math.min(S(380), sh - S(40), S(50) + math.max(#d.options * S(PICK_ROW), S(60)))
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
    if imgui.Begin('##vanamaps_pick', nil, U.WINDOW_FLAGS + U.NO_SAVE) then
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
            G.field('##vm_pick_search', 'Search', d.query, w - S(14), T.small, 48)
            local text = d.query[1]:lower():gsub('^%s+', ''):gsub('%s+$', '')
            if d.query[1] == '' then G.icon(dl, x + w - S(21), y + S(19), G.CP.search, P.faint, T.tiny) end
            imgui.SetCursorScreenPos({ x + S(5), y + S(37) })
            local lw, lh, rh = w - S(7), h - S(43), S(PICK_ROW)
            if imgui.BeginChild('##vm_pick_list', { lw, lh }, 256, 0) then -- (256: NavFlattened)
                ok, err = pcall(function ()
                    local cdl = imgui.GetWindowDrawList()
                    local ox, oy = imgui.GetCursorScreenPos()
                    local at = 0
                    for i, o in ipairs(d.options) do
                        if text == '' or o.name:lower():find(text, 1, true) then
                            local chosen = o.id == d.value
                            -- (opened on the one chosen now, in the middle)
                            if chosen and d.focus > 0 then imgui.SetScrollY(math.max(0, at + rh / 2 - lh / 2)) end
                            if picker_row(cdl, i, o, ox, oy + at, lw - S(12), rh - S(2), chosen) then
                                picked, PICKED = true, { key = d.key, value = o.id, frame = imgui.GetFrameCount() }
                            end
                            at = at + rh
                        end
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
    local mx, my = imgui.GetMousePos()
    local function over(bx, by, bw, bh) return mx >= bx and mx < bx + bw and my >= by and my < by + bh end
    -- (a hint of the window's own, under the list, isn't said over it)
    if hovered then TIP.text = nil end
    -- closed by a pick, by Escape, or by a click away from it and its own box
    if picked or imgui.IsKeyPressed(U.KEY_ESCAPE) then
        PICK = nil
    elseif (imgui.IsMouseClicked(0) or imgui.IsMouseClicked(1)) and U.clock() - d.at > 0.15
        and not hovered and not over(r.x, r.y, r.w, r.h) then
        PICK = nil
    end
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
-- { { id, label, cp, dot }... } (dot: a mark on the icon, something new there). Returns the pick.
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
    local pad, tx = (w - sum) / #tabs, x
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.well, 0.7), S(9))
    dl:AddRect({ x, y }, { x + w, y + h }, u32(P.line, 0.8), S(9), 15, 1)
    for i, tab in ipairs(tabs) do
        local cw = widths[i] + pad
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
        if tab[4] then dl:AddCircleFilled({ tx + pad / 2 + S(12), y + h / 2 - S(6) }, S(3), u32('#FFD166'), 12) end
        tx = tx + cw
    end
    return value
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

-------------------------------------------------------------------------------
-- The text box (the Auction House's: a gold ring, and a caret drawn here, since ImGui's is one pixel wide however
-- large the screen)
-------------------------------------------------------------------------------

local FIELD = { InputTextCursor = 33, TextDisabled = 1, TextSelectedBg = 53, active_frame = -10, state = {}, GOLD = '#FFD166', PAD = 9 }
G.FIELD = FIELD

-- returns changed, active, submitted (Enter)
function G.field(id, hint, buf, width, size, max, height)
    local im = imgui
    local fs = FIELD.state[id]
    if fs == nil then fs = { trust = false, last = buf[1] or '', edit_at = 0 } FIELD.state[id] = fs end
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
            changed = im.InputTextWithHint(id, hint, buf, max or 48, 64) -- 64: EnterReturnsTrue (ImGui 1.92)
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
    local active, hovered = im.IsItemActive(), im.IsItemHovered()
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
    return changed, active, submitted and active
end

-- whether a text box had the keyboard this frame or the last (Escape and the open key are the box's then)
function G.typing()
    return imgui.GetFrameCount() - FIELD.active_frame <= 1
end

-- how far in a rounded corner starts, `dy` down (a gradient's rectangle has square ones, so there it goes by the pixel)
local function corner(r, dy)
    local yc = r - dy - 0.5
    return r - math.sqrt(r * r - yc * yc)
end

-- A header's colour, fading down to the glass `h` below (the kit's aurora without its grid and its moving lights). `r`: the
-- rounding of the panel it's on.
function G.glow(dl, x, y, w, h, t, r)
    local c1 = mix(P.accent, P.cyan, 0.5 + 0.5 * math.sin(t * 0.6))
    local c2 = mix(P.accent2, P.accent, 0.5 + 0.5 * math.sin(t * 0.9 + 2))
    local function lc(f) return u32(mix(c1, P.glass, f), 0.32 * (1 - f)) end
    local function rc(f) return u32(mix(c2, P.glass, f), 0.18 * (1 - f)) end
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

return G
