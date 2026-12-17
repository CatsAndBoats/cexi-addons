--[[
The icon VanaSort is minimised to: a small button that stays on the screen while the window is put away. A click opens
the window again; a drag moves the icon, and where it's left is kept (cfg.icon_x, cfg.icon_y: -1 until it's moved, the
right edge a third of the way down). How it looks is cfg.icon, set on the Settings page (settings.lua): its picture, the
picture's colour and size, its background (on or off, colour, opacity), its shape, the ring round it and its opacity.

I.make(V) (V: what vanasort.lua shares) returns draw(t, fade), drawn each frame while the icon is up; I.paint draws it
anywhere (the Settings page's preview).
--]]

local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local P, T, S = U.P, U.sizes(), U.S

local I = {}

-- The pictures to pick from (Font Awesome code points), and the colours beside the theme's
I.ICONS = {
    { id = 'list', cp = 0xF0CA, name = 'List' }, { id = 'sort', cp = 0xF160, name = 'Sort' },
    { id = 'filter', cp = 0xF0B0, name = 'Filter' }, { id = 'layers', cp = 0xF5FD, name = 'Layers' },
    { id = 'bag', cp = 0xF290, name = 'Bag' }, { id = 'box', cp = 0xF187, name = 'Box' },
    { id = 'bars', cp = 0xF0C9, name = 'Menu' }, { id = 'magic', cp = 0xF0D0, name = 'Wand' },
    { id = 'star', cp = 0xF005, name = 'Star' }, { id = 'bolt', cp = 0xF0E7, name = 'Bolt' },
    { id = 'gem', cp = 0xF3A5, name = 'Gem' }, { id = 'crown', cp = 0xF521, name = 'Crown' },
    { id = 'shield', cp = 0xF3ED, name = 'Shield' }, { id = 'flask', cp = 0xF0C3, name = 'Flask' },
    { id = 'scroll', cp = 0xF70E, name = 'Scroll' }, { id = 'book', cp = 0xF02D, name = 'Book' },
    { id = 'wizard', cp = 0xF6E8, name = 'Wizard hat' }, { id = 'dragon', cp = 0xF6D5, name = 'Dragon' },
}
I.ICON = {}
for _, icon in ipairs(I.ICONS) do I.ICON[icon.id] = icon end
I.COLORS = { '#FFFFFF', '#7C8CFF', '#5BE0FF', '#35E08C', '#FFD166', '#FF7A45', '#FF5C7A', '#B07CFF', '#0B0D14' }
I.SHAPES = { { 'round', 'Round' }, { 'square', 'Rounded square' } }
I.SIZE, I.EDGE = 52, 24 -- units: the icon at 100%, and its room from the screen's edge where it starts

I.DEFAULTS = { glyph = 'list', color = 'theme', size = 100, bg = true, bg_color = 'theme', bg_opacity = 96, shape = 'round',
               ring = true, opacity = 100 }

-- cfg.icon as it should be: what's missing or wrong is the default's
function I.check(look)
    look = type(look) == 'table' and look or {}
    local function color(v) return v == 'theme' or (type(v) == 'string' and v:match('^#%x%x%x%x%x%x$') ~= nil) end
    local function number(v, lo, hi, default) return type(v) == 'number' and math.max(lo, math.min(hi, v)) or default end
    local D = I.DEFAULTS
    if I.ICON[look.glyph] == nil then look.glyph = D.glyph end
    if not color(look.color) then look.color = D.color end
    if not color(look.bg_color) then look.bg_color = D.bg_color end
    look.size = number(look.size, 50, 200, D.size)
    look.bg_opacity = number(look.bg_opacity, 0, 100, D.bg_opacity)
    look.opacity = number(look.opacity, 20, 100, D.opacity)
    if type(look.bg) ~= 'boolean' then look.bg = D.bg end
    if type(look.ring) ~= 'boolean' then look.ring = D.ring end
    if look.shape ~= 'round' and look.shape ~= 'square' then look.shape = D.shape end
    return look
end

-- The icon, `size` across with its middle on (cx, cy): hv how much the pointer is on it (0 to 1), moving while it's dragged
function I.paint(dl, cx, cy, size, t, look, fade, hv, moving)
    local a = fade * look.opacity / 100
    local r = size / 2 - S(4)
    local pulse = 0.5 + 0.5 * math.sin(t * 1.3)
    local theme = U.mix(P.accent, P.cyan, pulse)
    local square = look.shape == 'square'
    local round = square and r * 0.45 or r
    local function shape(grow, color, alpha, filled, thick)
        local x0, y0, x1, y1 = cx - r - grow, cy - r - grow, cx + r + grow, cy + r + grow
        if square then
            if filled then dl:AddRectFilled({ x0, y0 }, { x1, y1 }, U.u32(color, alpha), round + grow)
            else dl:AddRect({ x0, y0 }, { x1, y1 }, U.u32(color, alpha), round + grow, 15, thick) end
        elseif filled then dl:AddCircleFilled({ cx, cy }, r + grow, U.u32(color, alpha), 32)
        else dl:AddCircle({ cx, cy }, r + grow, U.u32(color, alpha), 32, thick) end
    end
    if look.bg then
        for i = 3, 1, -1 do
            local x0, y0 = cx - r - S(i), cy - r - S(i) + S(i)
            if square then dl:AddRectFilled({ x0, y0 }, { cx + r + S(i), cy + r + S(i) + S(i) }, U.u32('#000000', 0.1 * a), round + S(i))
            else dl:AddCircleFilled({ cx, cy + S(i) }, r + S(i), U.u32('#000000', 0.1 * a), 32) end
        end
        shape(0, look.bg_color == 'theme' and P.bg or look.bg_color, look.bg_opacity / 100 * a, true)
    end
    if look.ring then shape(0, theme, (0.55 + 0.45 * hv) * a, false, S(1.5)) end
    if moving then shape(S(4), P.cyan, 0.5 * a, false, S(1.5)) end
    local glyph = (I.ICON[look.glyph] or I.ICONS[1]).cp
    local color = look.color == 'theme' and theme or look.color
    local isize = T.h2 * look.size / 100
    local ix, iy = G.icon_spot(cx, cy, glyph, isize)
    G.icon(dl, ix, iy, glyph, U.mix(color, P.text, 0.3 * hv), isize, a)
end

function I.make(V)
    local cfg = V.cfg
    local drag = nil -- { x, y, mx, my, moved }: a press on the icon, a drag once it moves more than a few pixels
    local hover = 0

    -- where it is: the saved place, else its starting place; always all of it on the screen
    local function place(size)
        local sw, sh = vana.ui.screen()
        local x = cfg.icon_x >= 0 and cfg.icon_x or (sw - size - S(I.EDGE))
        local y = cfg.icon_y >= 0 and cfg.icon_y or math.floor(sh / 3)
        return math.max(0, math.min(sw - size, x)), math.max(0, math.min(sh - size, y))
    end

    return function (t, fade)
        local sw, sh = vana.ui.screen()
        local size = math.floor(S(I.SIZE) * cfg.icon.size / 100 + 0.5)
        local x, y = place(size)
        if drag ~= nil then
            local mx, my = imgui.GetMousePos()
            if imgui.IsMouseDown(0) then
                if math.abs(mx - drag.mx) + math.abs(my - drag.my) > S(5) then drag.moved = true end
                if drag.moved then
                    x = math.max(0, math.min(sw - size, drag.x + (mx - drag.mx)))
                    y = math.max(0, math.min(sh - size, drag.y + (my - drag.my)))
                    drag.cx, drag.cy = x, y
                end
            else
                if drag.moved then
                    x, y = drag.cx or x, drag.cy or y
                    cfg.icon_x, cfg.icon_y = math.floor(x), math.floor(y)
                    V.config:save()
                else
                    V.restore()
                end
                drag = nil
            end
        end
        imgui.SetNextWindowPos({ x, y }, U.ALWAYS)
        imgui.SetNextWindowSize({ size, size }, U.ALWAYS)
        U.set_window_alpha(fade)
        -- + NoMove (4): the drag is the icon's own, so a click that hardly moves still opens the window
        if imgui.Begin('##vanasort_icon', nil, U.WINDOW_FLAGS + U.NO_SAVE + 4) then
            G.begun()
            local dl = imgui.GetWindowDrawList()
            local wx, wy = imgui.GetWindowPos()
            imgui.SetCursorScreenPos({ wx, wy })
            local _, hovered, hv = U.hit('##vanasort_icon_hit', size, size, size / 2)
            hover = hv
            if hovered and drag == nil and imgui.IsMouseClicked(0) then
                local mx, my = imgui.GetMousePos()
                drag = { x = x, y = y, mx = mx, my = my, moved = false }
            end
            -- (the shade and the ring reach past the window's square: drawn with room round it, so they aren't cut square)
            local m = S(12)
            dl:PushClipRect({ wx - m, wy - m }, { wx + size + m, wy + size + m }, false)
            local ok, err = pcall(I.paint, dl, wx + size / 2, wy + size / 2, size, t, cfg.icon, fade, hover, drag ~= nil and drag.moved)
            dl:PopClipRect()
            if not ok then V.fail('icon', err) end -- (logged once; End below still runs)
            if hovered and drag == nil then G.tip('VanaSort: click to open it, drag to move it') end
        end
        imgui.End()
        U.set_window_alpha(1)
    end
end

return I
