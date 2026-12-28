--[[
The Settings page (the gear in the window's header): whose glow is shown and how finely, the window, how the minimised icon
looks (icon.lua), and VanaGlow's button in the game's main menu.

Called with what vanaglow.lua shares (its V); returns draw(dl, x, y, w, h, t), the page in that box.
--]]

local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local I = require('icon')
local P, F, T, S = U.P, U.fonts(), U.sizes(), U.S
local CP = G.CP

local LBL, ROW = 150, 34 -- units: the labels' column, and a row

return function (V)
    local cfg = V.cfg
    local look = cfg.icon
    local sized = nil -- the window's size while its slider is held
    local held = false -- a colour picked in ImGui's picker, saved once it's let go
    local name = { cfg.main_label } -- the main menu button's name as it's typed

    local function save() V.config:save() end
    local function label(dl, x, y, text, enabled)
        U.text_mid(dl, x, y + S(ROW) / 2, text, enabled == false and P.faint or P.dim, F.text, T.small)
    end

    -- the pictures, each a tile to click
    local function glyph_row(dl, x, y, w)
        local tile, gap = S(30), S(6)
        local cx, cy = x, y + S(ROW) / 2
        for _, icon in ipairs(I.ICONS) do
            if cx + tile > x + w then cx, cy = x, cy + tile + gap end
            imgui.SetCursorScreenPos({ cx, cy - tile / 2 })
            local pressed, hovered, hv = U.hit('##vg_icon_' .. icon.id, tile, tile, S(8))
            local on = look.glyph == icon.id
            dl:AddRectFilled({ cx, cy - tile / 2 }, { cx + tile, cy + tile / 2 }, U.u32(on and P.accent or P.well, on and 0.28 or 1), S(8))
            dl:AddRect({ cx, cy - tile / 2 }, { cx + tile, cy + tile / 2 }, U.u32(on and P.accent or P.line, on and 0.95 or 0.6 + 0.4 * hv), S(8), 15, 1)
            local ix, iy = G.icon_spot(cx + tile / 2, cy, icon.cp, T.small)
            G.icon(dl, ix, iy, icon.cp, on and U.mix(P.accent, P.text, 0.4) or U.mix(P.dim, P.text, hv), T.small)
            if hovered then G.tip(icon.name) end
            if pressed and not on then look.glyph = icon.id save() end
            cx = cx + tile + gap
        end
        return cy + tile / 2 + (S(ROW) - tile) / 2
    end

    -- a colour: the theme's, the swatches, or any other (ImGui's own picker)
    local function colour_row(dl, x, y, field, enabled)
        local dot, cy = S(24), y + S(ROW) / 2
        for i = 0, #I.COLORS do
            local id = i == 0 and 'theme' or I.COLORS[i]
            local dx = x + dot * (i + 0.5)
            imgui.SetCursorScreenPos({ dx - dot / 2, cy - S(10) })
            local tapped, over, hv = U.hit('##vg_' .. field .. i, dot, S(20), S(10))
            local a = enabled and 1 or 0.35
            local shown = i > 0 and id or (field == 'bg_color' and P.bg or P.accent)
            dl:AddCircleFilled({ dx, cy }, S(7) + S(1) * hv, U.u32(shown, a), 24)
            dl:AddCircle({ dx, cy }, S(7), U.u32(P.line, a), 24, 1)
            if i == 0 then G.icon(dl, dx, cy, CP.check, field == 'bg_color' and P.dim or P.ink, T.tiny - 3, a * (look[field] == 'theme' and 1 or 0)) end
            if look[field] == id and i > 0 then dl:AddCircle({ dx, cy }, S(10), U.u32(P.text, a), 28, S(1.5)) end
            if look[field] == 'theme' and i == 0 then dl:AddCircle({ dx, cy }, S(10), U.u32(P.text, a), 28, S(1.5)) end
            if over and enabled then G.tip(i == 0 and "The theme's" or id) end
            if tapped and enabled and look[field] ~= id then look[field] = id save() end
        end
        imgui.SetCursorScreenPos({ x + dot * (#I.COLORS + 1) + S(4), cy - S(9.5) })
        local rgb = U.rgba(look[field] == 'theme' and (field == 'bg_color' and P.bg or P.accent) or look[field])
        local picked = { rgb[1], rgb[2], rgb[3] }
        imgui.BeginDisabled(not enabled)
        imgui.PushStyleVar(11, { S(3), S(3) })
        local ok, edited = pcall(U.with_font, F.text, T.small, imgui.ColorEdit3, '##vg_' .. field .. '_any', picked, 32 + 128) -- no inputs, no label
        imgui.PopStyleVar(1)
        imgui.EndDisabled()
        if ok and edited then
            local function b(c) return math.floor(math.max(0, math.min(1, c)) * 255 + 0.5) end
            look[field] = string.format('#%02X%02X%02X', b(picked[1]), b(picked[2]), b(picked[3]))
            held = true
        end
        return y + S(ROW)
    end

    local function slider_row(dl, x, y, w, key, field, lo, hi, fmt, step, enabled)
        local v, moved, released = G.slider(dl, key, x, y + S(ROW) / 2, w, look[field], lo, hi, { fmt = fmt, step = step, enabled = enabled })
        if moved then look[field] = v end
        if released then save() end
        return y + S(ROW)
    end

    local function switch_row(dl, x, y, key, on, text, enabled, tip)
        local now, pressed = G.switch(dl, key, x, y + S(ROW) / 2, text, on, enabled, tip)
        return y + S(ROW), pressed, now
    end

    local RESOLUTION = { { 1, 'Low', 'Softest, and the least work' }, { 2, 'Medium' }, { 3, 'High' }, { 4, 'Ultra', 'Finest, and the most work' } }
    local function glow_part(dl, x, y, w)
        y = G.section(dl, x, y, w, 'Glow', CP.info) + S(6)
        label(dl, x, y, 'Resolution')
        local picked = G.chips(dl, '##vg_res', x + S(LBL), y + S(ROW) / 2, w - S(LBL), RESOLUTION, cfg.resolution)
        if picked ~= nil and picked ~= cfg.resolution then cfg.resolution = picked V.changed() end
        y = y + S(ROW)
        label(dl, x, y, 'Party members')
        local who = { { 'off', "Don't glow" }, { 'same', 'The same as you' } }
        for _, each in ipairs(V.list) do who[#who + 1] = { each.id, each.preset.name } end
        local value, changed = G.dropdown(dl, '##vg_party', x + S(LBL), y + S(ROW) / 2, S(220), who, cfg.party)
        if changed then cfg.party = value V.changed() end
        y = y + S(ROW)
        local pressed, now
        y, pressed, now = switch_row(dl, x, y, '##vg_try', cfg.try, 'Wear the preset you have open while this window is up', true,
            'Off: your character keeps what your situations say')
        if pressed then cfg.try = now V.changed() end
        return y + S(10)
    end

    local function window_part(dl, x, y, w)
        y = G.section(dl, x, y, w, 'Window', CP.gear) + S(6)
        label(dl, x, y, 'Theme')
        local themes = {}
        for _, theme in ipairs(U.THEMES) do themes[#themes + 1] = { theme.id, theme.name } end
        local value, changed = G.dropdown(dl, '##vg_theme', x + S(LBL), y + S(ROW) / 2, S(220), themes, cfg.theme)
        if changed then
            cfg.theme = value
            U.apply_theme(value)
            save()
        end
        y = y + S(ROW)
        -- (the size shown while the slider is held is the one it had: at once would move the slider under the mouse)
        label(dl, x, y, 'Scale')
        local auto = cfg.scale == 0
        local v, moved, released, back = G.slider(dl, '##vg_scale', x + S(LBL), y + S(ROW) / 2, w - S(LBL), sized or V.scale_now(), 60, 250,
            { fmt = '%.0f%%', step = 5, reset = not auto, reset_tip = 'Fit the screen' })
        if moved then sized = v end
        if released and sized ~= nil then cfg.scale, sized = sized, nil save() end
        if back then cfg.scale = 0 save() end
        y = y + S(ROW)
        local pressed, now
        _, pressed, now = switch_row(dl, x + S(LBL), y, '##vg_scale_auto', auto, 'Fit the screen')
        if pressed then cfg.scale = now and 0 or V.scale_now() save() end
        y = y + S(ROW)
        label(dl, x, y, 'Size')
        local usual = math.abs(cfg.w - V.SIZE.w) < 0.5 and math.abs(cfg.h - V.SIZE.h) < 0.5
        if G.button(dl, '##vg_size_usual', x + S(LBL), y + S(ROW) / 2, 'Back to the usual size', CP.undo, usual and 'ghost' or nil, nil, not usual,
            "Drag the window's bottom right corner to make it bigger or smaller") then
            cfg.w, cfg.h = V.SIZE.w, V.SIZE.h
            save()
        end
        return y + S(ROW) + S(10)
    end

    local function icon_part(dl, x, y, w, t)
        y = G.section(dl, x, y, w, 'Minimised icon', CP.minimize) + S(6)
        -- the icon as it is now, beside the rows
        local pv = S(I.SIZE) * look.size / 100
        local px, pw = x + w - S(110), S(110)
        U.panel(dl, px, y, pw, S(110), P.well, 1, S(10))
        I.paint(dl, px + pw / 2, y + S(55), pv, t, look, 1, 0, false)
        local cx, cw = x + S(LBL), w - S(LBL) - S(126)
        label(dl, x, y, 'Icon')
        y = glyph_row(dl, cx, y, cw)
        label(dl, x, y, 'Icon colour')
        y = colour_row(dl, cx, y, 'color', true)
        label(dl, x, y, 'Icon size')
        y = slider_row(dl, cx, y, cw, '##vg_icon_size', 'size', 50, 200, '%.0f%%', 5, true)
        label(dl, x, y, 'Background')
        local pressed, now
        y, pressed, now = switch_row(dl, cx, y, '##vg_icon_bg', look.bg, nil)
        if pressed then look.bg = now save() end
        label(dl, x, y, 'Background colour', look.bg)
        y = colour_row(dl, cx, y, 'bg_color', look.bg)
        label(dl, x, y, 'Background opacity', look.bg)
        y = slider_row(dl, cx, y, w - S(LBL), '##vg_icon_bgo', 'bg_opacity', 0, 100, '%.0f%%', 5, look.bg)
        label(dl, x, y, 'Shape')
        local shape = G.chips(dl, '##vg_icon_shape', cx, y + S(ROW) / 2, w - S(LBL), I.SHAPES, look.shape)
        if shape ~= nil and shape ~= look.shape then look.shape = shape save() end
        y = y + S(ROW)
        label(dl, x, y, 'Ring')
        y, pressed, now = switch_row(dl, cx, y, '##vg_icon_ring', look.ring, nil, true, 'The glowing line round it')
        if pressed then look.ring = now save() end
        label(dl, x, y, 'Opacity')
        y = slider_row(dl, cx, y, w - S(LBL), '##vg_icon_opacity', 'opacity', 20, 100, '%.0f%%', 5, true)
        label(dl, x, y, 'Place')
        local moved = cfg.icon_x >= 0 or cfg.icon_y >= 0
        if G.button(dl, '##vg_icon_place', cx, y + S(ROW) / 2, 'Put it back', CP.undo, nil, nil, moved, 'Back at the right edge of the screen') then
            cfg.icon_x, cfg.icon_y = -1, -1
            save()
        end
        y = y + S(ROW)
        if G.button(dl, '##vg_icon_defaults', cx, y + S(ROW) / 2, 'Default look', CP.undo, nil, nil, true, 'The icon as it first was') then
            for k, v in pairs(I.DEFAULTS) do look[k] = v end
            save()
        end
        return y + S(ROW) + S(10)
    end

    local function menu_part(dl, x, y, w)
        y = G.section(dl, x, y, w, 'Main menu', CP.list) + S(6)
        local can = V.can_main_button()
        local pressed, now
        y, pressed, now = switch_row(dl, x, y, '##vg_main_button', cfg.main_button and can, 'VanaGlow button in the game\'s main menu', can,
            'Choose it to open this window')
        if pressed then V.set_main_button(now) end
        local on = cfg.main_button and can
        label(dl, x, y, 'Button name', on)
        if not imgui.IsItemActive() and not G.typing() then name[1] = cfg.main_label end
        imgui.SetCursorScreenPos({ x + S(LBL), y + (S(ROW) - S(24)) / 2 })
        imgui.BeginDisabled(not on)
        local _, _, entered, left = G.field('##vg_main_label', 'VanaGlow', name, S(160), T.small, 32, nil, V.label_fits)
        imgui.EndDisabled()
        if entered or left then
            V.set_main_label(name[1])
            name[1] = cfg.main_label
        end
        if G.over(x + S(LBL), y, S(160), S(ROW)) and on then G.tip('Letters, digits and spaces, as many as fit on the button') end
        y = y + S(ROW)
        if not can then U.text_mid(dl, x, y + S(9), 'Needs a newer VanaCore.', P.dim, F.text, T.small) y = y + S(18) end
        return y + S(10)
    end

    return function (dl, x, y, w, h, t)
        look = cfg.icon -- (the settings' table: checked, or put back, since the last frame)
        imgui.SetCursorScreenPos({ x, y })
        if imgui.BeginChild('##vg_settings', { w, h }, 0, 0) then
            local drew, err = pcall(function ()
                local cdl = imgui.GetWindowDrawList()
                local cx, cy = imgui.GetCursorScreenPos()
                local iw = w - S(14) -- (room for the scroll bar)
                local bottom = glow_part(cdl, cx, cy, iw)
                bottom = window_part(cdl, cx, bottom, iw)
                bottom = icon_part(cdl, cx, bottom, iw, t)
                bottom = menu_part(cdl, cx, bottom, iw)
                imgui.SetCursorScreenPos({ cx, bottom })
                imgui.Dummy({ 1, 1 })
            end)
            if not drew then V.fail('settings', err) end
        end
        imgui.EndChild()
        if held and not imgui.IsMouseDown(0) then held = false save() end
    end
end
