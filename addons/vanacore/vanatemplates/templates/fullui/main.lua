--[[
fullui: a whole UI in place of the game's main menu, macro bar and inventory. Basic on purpose: it's here to be changed.

  style.lua      colours and sizes
  menu.lua       the main menu
  bag.lua        the inventory
  macrobar.lua   the Ctrl and Alt bar

To remake another screen: write it like bag.lua, add it to VIEWS below, and point its line in menu.lua at it
({ 'Magic', view = 'magic' } in place of open = 'magic').
--]]

local game = require('lib.gamemenu')
local keys = require('lib.keys')
local bar = require('templates.fullui.macrobar')

local VIEWS = {
    menu = require('templates.fullui.menu'),
    bag = require('templates.fullui.bag'),
}
local view = 'menu'

local function show(name)
    view = name
    if VIEWS[name].opened then VIEWS[name].opened() end
end

local template = {}

function template.start()
    view = 'menu'
    game.start()
end

function template.stop()
    keys.capture(false)
    game.stop()
    bar.stop()
end

function template.frame()
    game.frame()
    bar.draw()
    local up = game.up()
    keys.capture(up)
    if up then VIEWS[view].draw(show) else view = 'menu' end
end

template.key = keys.take

return template
