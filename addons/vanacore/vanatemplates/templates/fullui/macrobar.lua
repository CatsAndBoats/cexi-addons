--[[
The macro bar: up while Ctrl or Alt is held, where the game's would be. The game still runs the macros; this draws them.
--]]

local style = require('templates.fullui.style')
local macros = require('lib.macros')
local imgui = vana.imgui

local FLAGS = 1 + 2 + 8 + 32 + 128 + 256 + 512 + 4096 + 65536 + 131072 -- nothing but what's drawn, and the mouse goes through
local bar = {}
local hidden = false

local function hide(on)
    if hidden == on then return end
    hidden = on
    if on then vana.gameui.hide('macro_bar') else vana.gameui.show('macro_bar') end
end

local function key_box(list, x, y, label, name)
    local s, c = style.macros, style.colors
    list:AddRectFilled({ x, y }, { x + s.width, y + s.height }, style.u32(c.key), 6)
    list:AddRect({ x, y }, { x + s.width, y + s.height }, style.u32(name ~= '' and c.accent or c.border), 6)
    list:AddText({ x + 8, y + 4 }, style.u32(c.dim), label)
    list:AddText({ x + 8, y + 23 }, style.u32(c.text), name)
end

function bar.draw()
    if vana.game.self() == nil or not macros.ready() then return hide(false) end -- the game's own, when they can't be read
    hide(true)
    local held = macros.held()
    if held == nil then return end
    local s = style.macros
    local width, screen_width, screen_height = 10 * (s.width + s.gap), vana.ui.screen()
    imgui.SetNextWindowPos({ (screen_width - width) / 2, screen_height - s.bottom }, 4)
    imgui.SetNextWindowSize({ width + 20, s.height + 20 }, 1)
    if imgui.Begin('Macros###fullui_macros', nil, FLAGS) then
        local x, y = imgui.GetCursorScreenPos()
        local list = imgui.GetWindowDrawList()
        for key = 1, 10 do
            key_box(list, x + (key - 1) * (s.width + s.gap), y, (held == 'ctrl' and 'Ctrl ' or 'Alt ') .. key % 10, macros.name(held, key))
        end
    end
    imgui.End()
end

function bar.stop()
    hide(false)
end

return bar
