--[[
vanatemplates (VanaTemplates): starting points for a UI of your own, made to be copied and changed.

A template is a folder in templates\ with a main.lua. The first one, fullui, takes the place of the game's main menu,
macro bar and inventory. lib\ has what any template can use: the game's main menu, macros, items, keys and the controller.
README.md says how to make your own.

An example is one file in examples\: a small window that shows one job, made to be copied into a template. Any number can
be up, with a template or without. GUIDE.md has a recipe for each job.

In game:
  /vanatemplates            what's on, and the templates there are
  /vanatemplates on | off   the template, or the game's own interface
  /vanatemplates <name>     use that template
  /vanatemplates example <name>   opens an example, or closes it

What it changes in the game's interface is put back when it's turned off or unloaded.
Settings: settings\addons\vanatemplates\settings.json.
--]]

addon.name    = 'vanatemplates'
addon.author  = 'vekien'
addon.version = '0.1.0'
addon.desc    = 'VanaTemplates: starting points for a UI of your own. The first replaces the main menu, macro bar and inventory.'

if vana.imgui == nil or vana.gameui == nil or vana.gameui.press == nil then
    print('vanatemplates needs a newer VanaCore')
    return
end

local send = require('lib.send')
local keys = require('lib.keys')
local config = vana.settings.register({ defaults = { on = true, template = 'fullui', examples = {} } })
local current -- the template running now, nil while it's off
local examples = {} -- those open: name -> { example, open = { true } (its close button makes it false) }

-- The folders in templates\
local function names()
    return vana.fs.list(addon.path .. '\\templates', nil, 'folders') or {}
end

local function stop()
    local was = current
    current = nil
    if was ~= nil then
        local ok, err = pcall(was.stop)
        if not ok then vana.log('stopping the template: ' .. tostring(err)) end
    end
end

-- A template that breaks is turned off: the game's menu is hidden while one runs, so the player gets it back
local function broke(err)
    vana.log(tostring(err))
    stop()
    print('[VanaTemplates] The template stopped on an error and the game\'s own menus are back. /vanatemplates on tries again.')
end

local function start()
    stop()
    local ok, template = xpcall(function () return require('templates.' .. config.data.template .. '.main') end, debug.traceback)
    if not ok then return broke(template) end
    current = template
    local started, err = xpcall(template.start, debug.traceback)
    if not started then broke(err) end
end

-- The files in examples\, without their .lua
local function example_names()
    local out = {}
    for _, file in ipairs(vana.fs.list(addon.path .. '\\examples', '.*\\.lua', 'files') or {}) do out[#out + 1] = (file:gsub('%.lua$', '')) end
    return out
end

-- `keep`: it's only closing with the addon, and opens again with it
local function close_example(name, keep)
    local was = examples[name]
    examples[name] = nil
    if was ~= nil and was.example.close then
        local ok, err = pcall(was.example.close)
        if not ok then vana.log('closing the example ' .. name .. ': ' .. tostring(err)) end
    end
    if not keep then
        config.data.examples[name] = nil
        config:save()
    end
end

local function example_broke(name, err)
    vana.log(tostring(err))
    close_example(name)
    print('[VanaTemplates] The example ' .. name .. ' stopped on an error. It\'s in the VanaCore log.')
end

local function open_example(name)
    local ok, example = xpcall(function () return require('examples.' .. name) end, debug.traceback)
    if not ok then return example_broke(name, example) end
    examples[name] = { example = example, open = { true } }
    config.data.examples[name] = true
    config:save()
    if example.open then
        local opened, err = xpcall(example.open, debug.traceback)
        if not opened then example_broke(name, err) end
    end
end

local function draw_examples()
    local names_open = {}
    for name in pairs(examples) do names_open[#names_open + 1] = name end
    for _, name in ipairs(names_open) do
        local each = examples[name]
        local ok, err = xpcall(function () each.example.draw(each.open) end, debug.traceback)
        if not ok then example_broke(name, err) elseif not each.open[1] then close_example(name) end
    end
end

local function example_command(what)
    local there = example_names()
    for _, name in ipairs(there) do
        if name:lower() == what then
            if examples[name] ~= nil then close_example(name) else open_example(name) end
            return
        end
    end
    print('[VanaTemplates] /vanatemplates example <name>: ' .. table.concat(there, ', '))
end

vana.on('load', function ()
    if config.data.on then start() end
    for _, name in ipairs(example_names()) do
        if config.data.examples[name] then open_example(name) end
    end
end)

vana.on('present', function ()
    local sent, why = xpcall(send.frame, debug.traceback)
    if not sent then
        send.clear()
        vana.log(tostring(why))
    end
    if current ~= nil then
        local ok, err = xpcall(current.frame, debug.traceback)
        if not ok then broke(err) end
    end
    draw_examples()
end)

vana.on('key', function (key, state, blocked)
    if current == nil or blocked then return end
    local ok, taken = xpcall(function () return current.key(key, state) end, debug.traceback)
    if not ok then return broke(taken) end
    if taken then return true end
end)

vana.on('xinput_button', function (e) keys.button(true, e.button, e.state) end)
vana.on('dinput_button', function (e) keys.button(false, e.button, e.state) end)

vana.on('command', function (e)
    local command, what, which = e.command:lower():match('^(%S+)%s*(%S*)%s*(%S*)')
    if command ~= '/vanatemplates' then return end
    if what == 'example' or what == 'examples' then
        example_command(which)
        return true
    end
    if what == 'on' or what == 'off' then
        config.data.on = what == 'on'
        config:save()
        if config.data.on then start() else stop() end
    elseif what ~= '' then
        local found
        for _, name in ipairs(names()) do
            if name:lower() == what then found = name end
        end
        if found == nil then
            print('[VanaTemplates] No template called ' .. what .. '. There are: ' .. table.concat(names(), ', '))
            return true
        end
        config.data.template, config.data.on = found, true
        config:save()
        start()
    end
    print(('[VanaTemplates] %s is %s. Templates: %s'):format(config.data.template, current ~= nil and 'on' or 'off', table.concat(names(), ', ')))
    return true
end)

vana.on('unload', function ()
    send.clear()
    for _, name in ipairs(example_names()) do close_example(name, true) end
    stop()
end)
