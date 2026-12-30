--[[
How the template looks: change this file first.

Colours are { red, green, blue, opacity }, each 0 to 1. Sizes are pixels; the player can move and scale every window
with VanaCore's own /hud addons.
--]]

local imgui = vana.imgui
local style = {}

style.colors = {
    window = { 0.06, 0.07, 0.11, 0.94 }, title = { 0.10, 0.12, 0.19, 1.00 }, border = { 0.35, 0.42, 0.62, 0.60 },
    text = { 0.92, 0.94, 1.00, 1.00 }, dim = { 0.58, 0.63, 0.75, 1.00 }, accent = { 0.98, 0.80, 0.42, 1.00 },
    warning = { 1.00, 0.48, 0.42, 1.00 }, cursor = { 0.28, 0.38, 0.66, 0.85 }, hover = { 0.28, 0.38, 0.66, 0.45 },
    field = { 0.13, 0.15, 0.23, 1.00 }, key = { 0.09, 0.11, 0.17, 0.90 },
}
style.menu = { width = 440, x = 60, y = 120 }
style.bag = { width = 760, height = 560, x = 60, y = 120, list = 420 }
style.macros = { width = 100, height = 46, gap = 6, bottom = 150 } -- one key's box, and how far up the screen the bar is

-- No resizing, no collapsing, no saved place (VanaCore keeps it), and ImGui's own keyboard navigation off: the cursor is ours
local FLAGS = 2 + 32 + 256 + 65536 + 131072
local ONCE = 4 -- ImGuiCond_FirstUseEver

-- A window: draw() fills it. Its height fits what's in it unless `size` has one. `open`, { true }, gives it a close
-- button, which makes it { false }. `size.fixed`: it's put at x and y every frame, and can't be dragged.
function style.window(id, title, size, draw, open)
    local c = style.colors
    local pushed = { [0] = c.text, [2] = c.window, [5] = c.border, [7] = c.field, [10] = c.title, [11] = c.title,
        [21] = c.field, [22] = c.hover, [23] = c.cursor, [24] = c.cursor, [25] = c.hover, [26] = c.cursor }
    local count = 0
    for at, color in pairs(pushed) do
        imgui.PushStyleColor(at, color)
        count = count + 1
    end
    imgui.PushStyleVar(3, 8)          -- round corners
    imgui.PushStyleVar(2, { 14, 12 }) -- room round the edge
    imgui.SetNextWindowPos({ size.x, size.y }, size.fixed and 1 or ONCE)
    imgui.SetNextWindowSize({ size.width, size.height or 0 }, 1)
    if imgui.Begin(title .. '###' .. id, open, FLAGS + (size.height and 0 or 64)) then draw() end
    imgui.End()
    imgui.PopStyleVar(2)
    imgui.PopStyleColor(count)
end

function style.text(text, color)
    imgui.PushStyleColor(0, color or style.colors.text)
    imgui.TextUnformatted(text)
    imgui.PopStyleColor(1)
end

function style.wrapped(text, color)
    imgui.PushStyleColor(0, color or style.colors.text)
    imgui.PushTextWrapPos(0)
    imgui.TextUnformatted(text)
    imgui.PopTextWrapPos()
    imgui.PopStyleColor(1)
end

-- One line of a list, lit when the cursor is on it. True when it's clicked.
function style.row(id, label, on, width, color)
    imgui.PushStyleColor(0, color or style.colors.text)
    local clicked = imgui.Selectable(label .. '##' .. id, on, 0, { width or 0, 0 })
    imgui.PopStyleColor(1)
    return clicked
end

-- A colour as the draw lists take them
function style.u32(color)
    local function part(i) return math.floor(color[i] * 255 + 0.5) end
    return part(4) * 0x1000000 + part(3) * 0x10000 + part(2) * 0x100 + part(1)
end

return style
