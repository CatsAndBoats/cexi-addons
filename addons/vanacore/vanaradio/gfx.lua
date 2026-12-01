-- Drawing that the kit (ui.lua) hasn't got: icons by code point, hints, and the text box (VanaMaps' own, less the map's
-- markers).
local imgui = vana.imgui
local U = require('ui')
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix

local G = {}

-- Font Awesome code points the window uses
G.CP = {
    music = 0xF001, radio = 0xF8D7, play = 0xF04B, stop = 0xF04D, next = 0xF051, prev = 0xF048, shuffle = 0xF074, rep = 0xF363,
    ordered = 0xF0CB, star = 0xF005, power = 0xF011, city = 0xF64F, field = 0xF6FC, dungeon = 0xF6D9, swords = 0xF66D,
    users = 0xF0C0, house = 0xF015, horse = 0xF6F0, paw = 0xF1B0, fish = 0xF578, skull = 0xF54C, mute = 0xF6A9,
    volume = 0xF028, moon = 0xF186, sun = 0xF185, globe = 0xF0AC, pin = 0xF3C5, search = 0xF002, gear = 0xF013, xmark = 0xF00D,
    check = 0xF00C, rotate = 0xF2F9, chev_right = 0xF054, chev_down = 0xF078, dice = 0xF522, info = 0xF05A, pen = 0xF304,
    pause = 0xF04C, minimize = 0xF2D1, folder = 0xF07B, server = 0xF233, list = 0xF03A,
    plus = 0xF067, trash = 0xF2ED, circle_plus = 0xF055, circle_minus = 0xF056,
}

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

-- A hint by the pointer for the thing it is on: said while drawing, drawn by G.draw_tip at the frame's end over
-- everything (ImGui's own tooltip comes without its background in this theme).
local TIP = { text = nil, shown = nil, since = 0, alpha = 0 }
function G.tip(text) if not G.no_tips then TIP.text = text end end
function G.draw_tip(dt)
    local text = TIP.text
    TIP.text = nil
    if text ~= TIP.shown then TIP.shown, TIP.since = text, U.clock() end
    if text == nil then TIP.alpha = 0 return end
    -- (a moment's rest on the thing first, so a pointer crossing the window doesn't trail hints)
    if U.clock() - TIP.since < 0.35 then return end
    TIP.alpha = math.min(1, TIP.alpha + dt * 8)
    local dl = imgui.GetForegroundDrawList()
    local mx, my = imgui.GetMousePos()
    local tw, th = U.measure(text, F.text, T.small)
    local w, h = tw + S(20), th + S(12)
    local sw, sh = vana.ui.screen()
    local x, y = mx + S(14), my + S(20)
    if x + w > sw - S(6) then x = mx - w - S(8) end
    if y + h > sh - S(6) then y = my - h - S(10) end
    local a = TIP.alpha
    dl:AddRectFilled({ x, y + S(2) }, { x + w, y + h + S(2) }, u32('#000000', 0.35 * a), S(8))
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.glass, 0.98 * a), S(8))
    dl:AddRect({ x, y }, { x + w, y + h }, u32(mix(P.accent, P.line, 0.5), 0.95 * a), S(8), 15, 1)
    U.text(dl, x + S(10), y + S(6), text, P.text, F.text, T.small, a)
end

-- a round button with one of those icons (the kit's icon_button takes its own names only)
function G.icon_button(dl, key, x, y, size, cp, color, tip, on)
    imgui.SetCursorScreenPos({ x, y })
    local pressed, hovered, hv = U.hit(key, size, size, size / 2)
    local cx, cy = x + size / 2, y + size / 2
    dl:AddCircleFilled({ cx, cy }, size / 2, u32(color, (on and 0.2 or 0.08) + 0.16 * hv), 32)
    if hv > 0 or on then dl:AddCircle({ cx, cy }, size / 2, u32(color, on and 0.7 or 0.55 * hv), 32, 1) end
    G.icon(dl, cx, cy, cp, mix(color, P.text, 0.35 * hv), T.body)
    if hovered and tip then G.tip(tip) end
    return pressed, hovered
end

-------------------------------------------------------------------------------
-- The text box (the Auction House's: a gold ring, and a caret drawn here, since ImGui's is one pixel wide however
-- large the screen)
-------------------------------------------------------------------------------

local FIELD = { InputTextCursor = 33, TextDisabled = 1, TextSelectedBg = 53, active_frame = -10, state = {}, GOLD = '#FFD166' }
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
    local r = S(9)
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
                local cx = x0 + S(12) + (tonumber(caret_x) or 0) + 1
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
        U.text(dl, x0 + S(12), y0 + S(7), hint, P.faint, F.text, size)
    end
    return changed, active, submitted and active
end

-- whether a text box had the keyboard this frame or the last (Escape and the open key are the box's then)
function G.typing()
    return imgui.GetFrameCount() - FIELD.active_frame <= 1
end

return G
