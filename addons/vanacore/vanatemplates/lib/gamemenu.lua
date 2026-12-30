--[[
The game's main menu, hidden but still working.

The player opens it as ever, with their own key or controller button. It's drawn into nothing, and the template draws its
own menu while it's up. Choosing something that hasn't been remade presses the game's own button, so the game's screen
opens; backing out of that screen comes back to the hidden menu, and so to the template's.

  menu.start() / menu.stop()   hide the game's menu, or give it back
  menu.frame()                 once a frame
  menu.up()                    true while the template's menu should be on the screen
  menu.open('equipment')       opens that screen of the game's (menu.SCREENS lists them)
  menu.close(fn)               closes the menu, then calls fn
  menu.greyed('trade')         true when the game has that button greyed out
--]]

local menu = {}

-- The game's buttons: which page, and which row on it
local FIRST, SECOND = 'menuwind', 'socialme'
menu.SCREENS = {
    status = { FIRST, 1 }, equipment = { FIRST, 2 }, magic = { FIRST, 3 }, items = { FIRST, 4 }, abilities = { FIRST, 5 },
    party = { FIRST, 6 }, trade = { FIRST, 7 }, search = { FIRST, 8 }, linkshell = { FIRST, 9 }, synthesis = { FIRST, 10 },
    region_info = { FIRST, 11 }, map = { FIRST, 12 },
    missions = { SECOND, 1 }, quests = { SECOND, 2 }, key_items = { SECOND, 3 }, view_house = { SECOND, 4 },
    set_bazaar = { SECOND, 5 }, macro_palette = { SECOND, 6 }, config = { SECOND, 7 }, help_desk = { SECOND, 8 },
    communication = { SECOND, 9 }, current_time = { SECOND, 10 }, shut_down = { SECOND, 11 }, log_out = { SECOND, 12 },
}
local ONE_LIST = 15    -- with VanaCore's Single Main Menu, the second page's rows are the first's from 16 on
local GIVE_UP = 2      -- seconds a choice may take
local PRESS_AGAIN = 0.25

local page             -- the page up now (vana.gameui.window's table), nil for none
local job              -- what's being done to it: { row, name } or { close = true }, till, done
local settle = 0       -- until then, a menu still up after a choice is only on its way out
local hidden, help_hidden = false, false
local greyed = {}

local function hide(on)
    if hidden == on then return end
    hidden = on
    for _, name in ipairs({ FIRST, SECOND }) do
        if on then vana.gameui.hide(name) else vana.gameui.show(name) end
    end
end

-- The game's line of help goes with its menu
local function hide_help(on)
    if help_hidden == on then return end
    help_hidden = on
    if on then vana.gameui.hide('helpwind') else vana.gameui.show('helpwind') end
end

local function read_page()
    for _, name in ipairs(vana.gameui.windows()) do
        if name == FIRST or name == SECOND then
            local window = vana.gameui.window(name)
            if window ~= nil and not window.closing then return window end
        end
    end
end

local function place_of(name)
    local at = menu.SCREENS[name]
    if at[1] == SECOND and page.name == FIRST and page.count > ONE_LIST then return FIRST, at[2] + ONE_LIST end
    return at[1], at[2]
end

local function note_greyed()
    for name in pairs(menu.SCREENS) do
        local on, id = place_of(name)
        if on == page.name then
            for _, row in ipairs(page.rows) do
                if row.id == id then greyed[name] = row.disabled end
            end
        end
    end
end

-- The next press the job needs. The game takes none while it's still moving, so one that isn't taken is tried again.
local function work(now)
    if job.close then
        if page == nil then
            local done = job.done
            job = nil
            if done then done() end
        elseif now >= job.next and vana.gameui.press(page.name, nil, 'cancel') then
            job.next = now + PRESS_AGAIN
        end
    elseif page == nil then
        job = nil -- it closed by itself (zoning, a cutscene)
    elseif now >= job.next then
        local on, row = place_of(job.screen)
        if on ~= page.name then
            if vana.gameui.press(page.name, nil, 'right') then job.next = now + PRESS_AGAIN end -- the other page
        elseif vana.gameui.press(page.name, row) then
            job, settle = nil, now + 0.5
        end
    end
end

function menu.start()
    hide(true)
end

function menu.stop()
    job, page = nil, nil
    hide(false)
    hide_help(false)
end

function menu.frame()
    local now = vana.time.clock()
    page = read_page()
    if page ~= nil then note_greyed() end
    if job ~= nil and now > job.till then
        -- Never leave the player in a menu they can't see: the game's shows until it's closed
        vana.log('the main menu took no more keys: the game\'s own is shown until it closes')
        job = nil
        hide(false)
    end
    if job ~= nil then work(now) end
    if not hidden and page == nil then hide(true) end
    hide_help(hidden and page ~= nil)
end

function menu.up()
    return hidden and page ~= nil and job == nil and vana.time.clock() >= settle
end

function menu.greyed(name)
    return greyed[name] == true
end

function menu.open(name)
    assert(menu.SCREENS[name], 'no screen of the game\'s called ' .. tostring(name))
    if page == nil or greyed[name] then return false end
    job = { screen = name, next = 0, till = vana.time.clock() + GIVE_UP }
    return true
end

function menu.close(done)
    job = { close = true, done = done, next = 0, till = vana.time.clock() + GIVE_UP }
end

return menu
