--[[
The keyboard and the controller, for a menu of your own.

  keys.capture(true)      once a frame while your menu is up: the game gets no keys, and the controller is yours
  keys.take(key, state)   from the 'key' event: true for a key to keep from the game
  keys.pressed('down')    true in the frame it's pressed (and again while an arrow is held)
  keys.button(...)        from the controller's events (vanatemplates.lua does it)

Names: up down left right confirm cancel options menu previous next sort kind. Confirm, cancel and options (the game's +)
are the player's own buttons.
--]]

local keys = {}

-- ImGui's numbers for the keys (imgui.h's ImGuiKey), the controller's from 632
local KEYS = {
    up = { 515, 620, 640, 650 }, down = { 516, 614, 641, 651 }, left = { 513, 616, 638, 648 }, right = { 514, 618, 639, 649 },
    confirm = { 525, 627, 637 },          -- Enter, the controller's confirm
    cancel = { 526, 635 },                -- Escape, its cancel
    menu = { 598, 625, 632 },             -- the main menu's own key, -, and Start
    previous = { 517, 642 }, next = { 518, 643 }, -- Page Up and Page Down, LB and RB
    options = { 626, 602 },               -- the keypad's + and the one by Backspace; its button comes from keys.button
    sort = { 564 }, kind = { 551 },       -- S and F
}
local REPEATS = { up = true, down = true, left = true, right = true }

-- What the game (and Windows) keeps: Shift, Ctrl and Alt, the Windows keys, F1 to F12, Print Screen
local function left_alone(key)
    return (key >= 0x10 and key <= 0x12) or (key >= 0xA0 and key <= 0xA5) or key == 0x5B or key == 0x5C
        or (key >= 0x70 and key <= 0x7B) or key == 0x2C
end

local captured, since = false, 0
local button_next, button_now = false, false -- the options button: pressed since the last frame, and for this one

function keys.capture(on)
    if on and not captured then since = vana.tasks.frame() end
    captured = on
    button_now, button_next = button_next, false
    if on then vana.gamepad.nav(true) end
end

-- The game's own options button isn't one ImGui hears, so it's heard here. DirectInput's buttons count from 48.
function keys.button(xinput, button, state)
    if not captured or state == 0 then return end
    local game = vana.gamepad.bindings()
    if game.xinput ~= xinput or game.options < 0 then return end
    if button == game.options + (xinput and 0 or 48) then button_next = true end
end

-- Only presses: a key that was down when the menu came up is still let go in the game
function keys.take(key, state)
    return captured and state >= 0 and state < 0x80000000 and not left_alone(key)
end

function keys.pressed(name)
    if not captured or vana.tasks.frame() - since < 2 then return false end -- (the press that opened it isn't one)
    if name == 'options' and button_now then return true end
    for _, key in ipairs(KEYS[name]) do
        if vana.imgui.IsKeyPressed(key, REPEATS[name] == true) then return true end
    end
    return false
end

return keys
