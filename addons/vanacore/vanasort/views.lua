--[[
The window: a tab for each page. Items, Magic, Trusts and Abilities have their choices on the left and a preview of the
character's own on the right; Main Menu and Action Menu have their buttons, each dragged to its place and switched off.

Called with what vanasort.lua shares (its V): the settings, the pages and what changes them.
--]]

local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local I = require('items')
local L = require('lists')
local O = require('order')
local draw_icon -- icon.lua's, made with V
local P, F, T, S = U.P, U.fonts(), U.sizes(), U.S
local CP = G.CP

local W = { w = 640, h = 660, pad = 12, left = 310, tabs = 30, foot = 30, row = 25, button = 21.5 }
local SORT_ICON, PEN = 0xF160, 0xF304
local TAB_ICONS = { items = 0xF290, magic = 0xF0D0, trusts = 0xF0C0, abilities = 0xF0E7, menu = 0xF0C9, action = 0xF05B }
local MENU_NOTES = {
    menu = {
        "While this is on, the game's two pages are one list, as with VanaCore's Single Main Menu.",
        'Drag a button, or use its arrows, to put it where you want it. Its switch hides it. Your own buttons '
            .. '(/vana > Game Options > Menus) are placed here too.',
    },
    action = {
        'The game shows only the commands that fit what you target, in this order.',
        'Drag a command, or use its arrows, to put it where you want it. Its switch hides it. Your own buttons '
            .. '(/vana > Game Options > Menus) are placed here too.',
    },
}
local MENU_SWITCH = { menu = 'Sort my main menu', action = 'Sort my Action Menu' }

return function (V)
    local cfg = V.cfg
    local E = require('catviews')(V) -- the player's own categories of items
    local st = { said = nil, drag = nil, step = nil, preview = {}, preview_of = nil, preview_at = nil, icon = 0 }
    draw_icon = require('icon').make(V)
    local draw_settings = require('settings')(V) -- the gear's page

    ---------------------------------------------------------------------------
    -- Rows the player puts in order
    ---------------------------------------------------------------------------

    local function moved(list, from, to)
        to = G.clamp(to, 1, #list)
        if from == to then return false end
        table.insert(list, to, table.remove(list, from))
        return true
    end

    -- The held row follows the mouse. True once it's let go away from where it was.
    local function follow_drag(list, y, rh)
        local _, my = imgui.GetMousePos()
        local at
        for i, id in ipairs(list) do at = id == st.drag.id and i or at end
        local to = G.clamp(math.floor((my - y) / rh) + 1, 1, #list)
        if at ~= nil then moved(list, at, to) end
        if imgui.IsMouseDown(0) then return false end
        local done = at ~= nil and to ~= st.drag.was
        st.drag = nil
        return done
    end

    -- `list` (ids) from the top, each dragged to its place or moved a step by its arrows; list is changed as they move.
    -- o: name_of(id) -> its name, whether it's greyed; extra(id, right x, middle y) draws at a row's end, `room` units wide;
    -- count_of(id) -> how many are in it, for a row with a pen to edit it by, or nil.
    -- True when the player has put one somewhere else (a dragged one once it's let go), and the id whose pen was pressed.
    local function draw_order(dl, key, x, y, w, row_h, list, o)
        local rh, arrows, done, edited = S(row_h), x + w - S(o.room or 0), false, nil
        for i, id in ipairs(list) do
            local ry, h = y + (i - 1) * rh, rh - S(3)
            local count = o.count_of ~= nil and o.count_of(id) or nil
            local grip = arrows - S(count ~= nil and 72 or 50)
            imgui.SetCursorScreenPos({ x, ry })
            local _, _, hv = U.hit(key .. id, grip - x, h, S(6)) -- (by its id: the row stays held as it moves)
            if imgui.IsItemActive() and imgui.IsMouseDragging(0, 3) and st.drag == nil then st.drag = { key = key, id = id, was = i } end
            local lit = st.drag ~= nil and st.drag.key == key and st.drag.id == id and 1 or hv
            local name, grey = o.name_of(id)
            dl:AddRectFilled({ x, ry }, { x + w, ry + h }, U.u32(U.mix(P.card, P.card_hi, lit), grey and 0.45 or 1), S(6))
            dl:AddRect({ x, ry }, { x + w, ry + h }, U.u32(U.mix(P.line, P.accent, lit)), S(6), 15, 1)
            local cy, size = math.floor(ry + h / 2 + 0.5), math.floor(S(math.min(18, row_h - 4)) + 0.5)
            U.text_mid(dl, x + S(9), cy, tostring(i), P.dim, F.semi, T.tiny)
            if count ~= nil then
                local said = tostring(count)
                local said_w = U.measure(said, F.text, T.tiny)
                G.icon(dl, x + S(36), cy, E.TAG, P.accent2, T.tiny)
                U.text_mid(dl, x + S(47), cy, U.fit(name, F.text, T.small, grip - x - said_w - S(57)), P.text, F.text, T.small)
                U.text_mid(dl, grip - said_w - S(4), cy, said, P.dim, F.text, T.tiny)
                if G.icon_button(dl, key .. 'edit_' .. id, arrows - S(69), cy - size / 2, size, PEN, P.accent, "Its name and what's in it") then edited = id end
            else
                U.text_mid(dl, x + S(30), cy, name, grey and P.faint or P.text, F.text, T.small)
            end
            if G.icon_button(dl, key .. 'up_' .. id, arrows - S(46), cy - size / 2, size, CP.caret_up, i > 1 and P.text or P.faint) then
                st.step = { i, i - 1 }
            end
            if G.icon_button(dl, key .. 'down_' .. id, arrows - S(24), cy - size / 2, size, CP.caret_down, i < #list and P.text or P.faint) then
                st.step = { i, i + 1 }
            end
            if o.extra ~= nil then o.extra(id, x + w, cy) end
        end
        -- (moved once the rows are drawn, not under the loop)
        if st.step ~= nil then
            done = moved(list, st.step[1], st.step[2])
            st.step = nil
        end
        if st.drag ~= nil and st.drag.key == key then done = follow_drag(list, y, rh) or done end
        return done, edited
    end

    ---------------------------------------------------------------------------
    -- Items, Magic, Trusts, Abilities
    ---------------------------------------------------------------------------

    local function draw_groups(dl, page, x, y, w)
        local top = G.section(dl, x, y, w, page.group_title .. ': drag to reorder', CP.layers)
        local list = V.groups[page.id]
        local function name_of(id) return page.groups[page.GROUP[id]].name end
        if draw_order(dl, '##vs_' .. page.id .. '_group_', x, top + S(4), w, W.row, list, { name_of = name_of }) then V.set_groups(page, list) end
    end

    -- A drag held at the list's top or bottom scrolls it
    local function scroll_drag(top, h)
        if st.drag == nil then return end
        local _, my = imgui.GetMousePos()
        local step = my < top + S(12) and -S(4) or my > top + h - S(12) and S(4) or 0
        if step ~= 0 then imgui.SetScrollY(math.max(0, imgui.GetScrollY() + step)) end
    end

    -- The item types and the player's categories. By type they're one list; by anything else the categories come first, and
    -- the types are under them when they're the second order. (Both are kept in the one order: O.merged.)
    local function type_lists(page)
        local set, all = cfg.items, V.groups.items
        if set.first == 'type' then return { { key = '##vs_items_group_', list = all } } end
        local own, types = {}, {}
        for _, id in ipairs(all) do
            local into = O.GROUP[id] == nil and own or types
            into[#into + 1] = id
        end
        local lists = { { key = '##vs_items_own_', list = own } }
        if set.first ~= 'name' and set.second == 'type' then lists[2] = { key = '##vs_items_group_', list = types, title = 'Item types' } end
        return lists
    end

    local function draw_type_lists(page, lists, w)
        local dl = imgui.GetWindowDrawList()
        local ox, oy = imgui.GetCursorScreenPos()
        local at, edit = 0, nil
        local o = {
            name_of = function (id) return page.groups[page.GROUP[id]].name end,
            count_of = function (id) return O.GROUP[id] == nil and #page.groups[page.GROUP[id]].items or nil end,
        }
        for _, each in ipairs(lists) do
            if each.title ~= nil then
                U.text_mid(dl, ox + S(4), oy + at + S(12), each.title, P.accent2, F.disp, T.small)
                at = at + S(24)
            end
            local list = each.list
            if st.drag ~= nil and st.drag.key == each.key and st.drag.list ~= nil then list = st.drag.list end
            local done, edited = draw_order(dl, each.key, ox, oy + at, w, W.row, list, o)
            if st.drag ~= nil and st.drag.key == each.key then st.drag.list = list end -- (as it's being dragged)
            if done then V.set_groups(page, O.merged(V.groups.items, list)) end
            edit = edited or edit
            at = at + #list * S(W.row)
        end
        imgui.SetCursorScreenPos({ ox, oy })
        imgui.Dummy({ 1, at })
        if edit ~= nil then E.edit(page.groups[page.GROUP[edit]]) end
    end

    local function draw_types(dl, page, x, y, w, bottom)
        if E.editing() then
            E.draw(dl, x, y, w, bottom)
            return
        end
        local by_type = cfg.items.first == 'type'
        local new_w = G.button_w('New category', E.TAG)
        local top = G.section(dl, x, y, w - new_w - S(8), by_type and 'Item types: drag to reorder' or 'My categories: always first', CP.layers) + S(6)
        if G.button(dl, '##vs_items_new', x + w - new_w, y + S(13), 'New category', E.TAG, 'ghost', P.accent, E.room(), 'Items you pick, together in their own place') then
            E.create()
            return
        end
        local lists, tall = type_lists(page), 0
        for _, each in ipairs(lists) do tall = tall + #each.list * S(W.row) + (each.title ~= nil and S(24) or 0) end
        if tall == 0 then
            for i, line in ipairs(U.wrap('Make a category, put the items you want in it, and they stay together above everything else.', F.text, T.small, w)) do
                U.text_mid(dl, x, top + S(18) * i - S(6), line, P.dim, F.text, T.small)
            end
            return
        end
        local h = bottom - top
        imgui.SetCursorScreenPos({ x, top })
        if imgui.BeginChild('##vs_items_types', { w, h }, 0, 0) then
            local drew, err = pcall(function ()
                draw_type_lists(page, lists, tall > h and w - S(12) or w)
                scroll_drag(top, h)
            end)
            if not drew then V.fail('item types', err) end
        end
        imgui.EndChild()
    end

    local function draw_choices(dl, page, x, y, w, bottom)
        local set, key = cfg[page.id], '##vs_' .. page.id .. '_'
        local label_w, cy = S(62), y + S(12)
        local on = G.switch(dl, key .. 'on', x, cy, 'Sort my ' .. page.what, set.on)
        if on ~= set.on then V.set_on(page, on) end
        cy = cy + S(32)
        U.text_mid(dl, x, cy, 'Sort by', P.dim, F.text, T.small)
        local first = G.dropdown(dl, key .. 'first', x + label_w, cy, w - label_w, page.keys, set.first)
        if first ~= set.first then V.set_first(page, first) end
        cy = cy + S(30)
        if set.first == 'name' then
            U.text_mid(dl, x, cy, page.id == 'items' and #set.own > 0 and 'A to Z, after your categories.' or 'A to Z, and nothing else.', P.dim, F.text, T.small)
            if page.id == 'items' then draw_types(dl, page, x, cy + S(18), w, bottom) end
            return
        end
        local options = { { id = 'none', name = 'Nothing else' } }
        for _, other in ipairs(page.keys) do
            if other.id ~= 'name' and other.id ~= set.first then options[#options + 1] = other end
        end
        U.text_mid(dl, x, cy, 'Then by', P.dim, F.text, T.small)
        local second = G.dropdown(dl, key .. 'second', x + label_w, cy, w - label_w, options, set.second)
        if second ~= set.second then V.set_second(page, second) end
        cy = cy + S(30)
        U.text_mid(dl, x, cy, 'And last', P.dim, F.text, T.small)
        local last = G.chips(dl, key .. 'last', x + label_w, cy, w - label_w, { { 'az', 'A to Z' }, { 'game', "Game's order" } }, set.by_name and 'az' or 'game')
        if last ~= nil and (last == 'az') ~= set.by_name then V.set_by_name(page, last == 'az') end
        if page.id == 'items' then
            draw_types(dl, page, x, cy + S(18), w, bottom)
        elseif page.group_key ~= nil and (set.first == page.group_key or set.second == page.group_key) then
            draw_groups(dl, page, x, cy + S(18), w)
        end
    end

    -- What the preview lists: { name, count, heading, id (an item's) }, in the page's order
    local function bag_rows(page)
        local slots, rows = {}, {}
        local bag = vana.game.container(cfg.items.view)
        for i = 1, type(bag) == 'table' and (bag.capacity or 1) - 1 or 0 do
            local slot = bag[i]
            if slot ~= nil and (slot.id or 0) > 0 then slots[#slots + 1] = { id = slot.id, count = slot.count or 1 } end
        end
        local any = false -- one of the player's categories is in it
        for i, slot in ipairs(O.sorted(slots, V.ranks.items, I.names, V.by_name(page))) do
            local category = V.own[slot.id]
            any = any or category ~= nil
            rows[i] = {
                id = slot.id, name = I.names[slot.id] or ('Item ' .. slot.id), count = slot.count,
                heading = category ~= nil and category.name or O.heading(I.items[slot.id], cfg.items.first) or any and 'The rest' or nil,
                group = category ~= nil and category.id or nil,
            }
        end
        return rows
    end
    local function known_rows(page)
        local set, rows = cfg[page.id], {}
        local jobs, levels = V.jobs()
        local bits
        if page.id == 'abilities' then bits = vana.game.abilities() else bits = vana.game.spells() end
        for i, entry in ipairs(L.known(page, set.view, V.ranks[page.id], bits, jobs, page.id == 'magic' and levels or nil)) do
            rows[i] = { name = entry.name, count = 1, heading = L.heading(page, entry.id, set.first, jobs) }
        end
        return rows
    end

    -- Made again once a second, and at once for a new order, page or view
    local function refresh_preview(page)
        local now, of = U.clock(), page.id .. ' ' .. tostring(cfg[page.id].view) .. ' ' .. V.made
        if of == st.preview_of and now >= st.preview_at and now - st.preview_at < 1 then return end
        st.preview_of, st.preview_at = of, now
        local ok, rows = pcall(page.id == 'items' and bag_rows or known_rows, page)
        if not ok then V.fail('preview', rows) end
        st.preview = ok and rows or {}
    end

    local function draw_rows(w)
        local dl = imgui.GetWindowDrawList()
        local ox, oy = imgui.GetCursorScreenPos()
        local rh, at, last = S(19), 0, nil
        for i, row in ipairs(st.preview) do
            local heading = row.heading ~= nil and (row.group or '') .. row.heading or nil -- (two categories can have one name)
            if heading ~= nil and heading ~= last then
                at = at + (last ~= nil and S(5) or 0)
                U.text_mid(dl, ox + S(4), oy + at + rh / 2, row.heading, P.accent2, F.semi, T.tiny)
                at = at + rh
            end
            last = heading
            local cy = oy + at + rh / 2
            if row.id ~= nil then
                imgui.SetCursorScreenPos({ ox, oy + at })
                local pressed, hovered, hv = U.hit('##vs_item_' .. i, w, rh, S(5))
                if hv > 0.01 then dl:AddRectFilled({ ox, oy + at }, { ox + w, oy + at + rh }, U.u32(P.text, 0.07 * hv), S(5)) end
                -- (the right button on its release: a press would have ImGui shut the menu again)
                if pressed or hovered and imgui.IsMouseReleased(1) then E.open_menu(row.id) end
            end
            U.text_mid(dl, ox + S(10), cy, U.fit(row.name, F.text, T.small, w - S(44)), P.text, F.text, T.small)
            if row.count > 1 then
                local count = tostring(row.count)
                U.text_mid(dl, ox + w - U.measure(count, F.text, T.small), cy, count, P.dim, F.text, T.small)
            end
            at = at + rh
        end
        imgui.SetCursorScreenPos({ ox, oy })
        imgui.Dummy({ 1, at + S(4) })
    end

    local function draw_preview(dl, page, x, y, w, h)
        local set = cfg[page.id]
        if page.views ~= nil then
            local view = G.dropdown(dl, '##vs_' .. page.id .. '_view', x, y + S(12), w, page.views, set.view)
            if view ~= set.view then
                set.view = view
                V.config:save()
            end
            y, h = y + S(32), h - S(32)
        end
        if page.id == 'items' then
            h = h - S(22)
            U.text_center(dl, x, y + h + S(13), w, 'Right-click an item to put it in a category', P.dim, F.text, T.tiny)
        end
        U.panel(dl, x, y, w, h, P.well, 1, S(9))
        local ready = V.ready(page)
        if ready then refresh_preview(page) end
        if not ready or #st.preview == 0 then
            U.text_center(dl, x, y + h / 2, w, ready and 'Nothing here' or 'Reading the game data', P.dim, F.text, T.small)
            return
        end
        imgui.SetCursorScreenPos({ x + S(6), y + S(6) })
        if imgui.BeginChild('##vs_preview_' .. page.id, { w - S(10), h - S(12) }, 0, 0) then
            local drew, err = pcall(draw_rows, w - S(26))
            if not drew then V.fail('preview rows', err) end
        end
        imgui.EndChild()
    end

    ---------------------------------------------------------------------------
    -- Main Menu
    ---------------------------------------------------------------------------

    local function draw_menu_choices(dl, page, x, y, w)
        local set, label_w, cy, key = cfg[page.id], S(62), y + S(12), '##vs_' .. page.id
        local on = G.switch(dl, key .. '_on', x, cy, MENU_SWITCH[page.id], set.on)
        if on ~= set.on then V.set_on(page, on) end
        cy = cy + S(32)
        U.text_mid(dl, x, cy, 'Order', P.dim, F.text, T.small)
        local first = G.dropdown(dl, key .. '_first', x + label_w, cy, w - label_w, page.keys, set.first)
        if first ~= set.first then V.set_first(page, first) end
        cy = cy + S(34)
        for _, note in ipairs(MENU_NOTES[page.id]) do
            for _, line in ipairs(U.wrap(note, F.text, T.small, w)) do
                U.text_mid(dl, x, cy, line, P.dim, F.text, T.small)
                cy = cy + S(18)
            end
            cy = cy + S(8)
        end
    end

    -- (a button added to the menu has no switch: it's taken out where it was added, in /vana or its addon)
    local function draw_buttons(dl, page, x, y, w, h)
        local list, hidden = V.buttons(page)
        local row = math.min(W.button, h / S(1) / math.max(#list, 1)) -- (the rows a little closer when the player has added many)
        if st.drag ~= nil and st.drag.list ~= nil then list = st.drag.list end
        local room, flip, key, menu = G.SWITCH_W + 8, nil, '##vs_' .. page.id .. '_', page.menu
        local function name_of(id) return menu.BUTTON[id] ~= nil and menu.BUTTON[id].name or id, hidden[id] end
        local function draw_switch(id, right, cy)
            if menu.BUTTON[id] ~= nil and menu.BUTTON[id].added then return end
            local _, pressed = G.switch(dl, key .. 'show_' .. id, right - S(room), cy, nil, not hidden[id])
            if pressed then flip = id end
        end
        local done = draw_order(dl, key, x, y, w, row, list, { name_of = name_of, room = room, extra = draw_switch })
        if st.drag ~= nil then st.drag.list = list end -- (as it's being dragged: the settings' changes once it's let go)
        if done then V.set_buttons(page, list) end
        if flip ~= nil then V.hide_button(page, flip, not hidden[flip]) end
    end

    ---------------------------------------------------------------------------
    -- The window
    ---------------------------------------------------------------------------

    local function draw_tabs(dl, x, y, w)
        local tabs = {}
        for i, page in ipairs(V.pages) do tabs[i] = { page.id, page.label, TAB_ICONS[page.id] } end
        local picked = G.tabs(dl, '##vs_tab', x, y, w, S(W.tabs), tabs, cfg.page)
        if picked ~= cfg.page then
            cfg.page, st.drag = picked, nil
            V.config:save()
        end
    end

    local function draw_body(x, y, w, h, t, fade)
        local dl = imgui.GetWindowDrawList()
        local margin = S(40)
        dl:PushClipRect({ x - margin, y - margin }, { x + w + margin, y + h + margin }, false)
        U.shadow(dl, x, y, w, h, S(14), fade)
        dl:PopClipRect()
        U.panel(dl, x, y, w, h, P.bg, 1, S(14), P.line)
        local head, pressed = G.header(dl, x, y, w, h, t, CP.list, 'VanaSort', {
            { 'close', CP.xmark, P.dim, G.close_hint() },
            { 'mini', CP.minimize, P.dim, 'Minimise to a small icon: click it to open VanaSort again, drag it to move it' },
            { 'settings', CP.gear, P.dim, st.settings and 'Back to sorting' or 'Settings', st.settings },
            { 'now', SORT_ICON, P.dim, 'Sort now' },
        }, W.pad)
        if pressed == 'close' then V.close() end
        if pressed == 'mini' then V.minimise() end
        if pressed == 'settings' then st.settings, st.drag = not st.settings, nil end
        if pressed == 'now' then
            local text, color = V.sort_now()
            st.said = { text = text, color = color, till = t + 4 }
        end
        local pad, top, foot = S(W.pad), y + head + S(4), S(W.foot)
        if st.settings then
            draw_settings(dl, x + pad, top + S(4), w - pad * 2, y + h - foot - top - S(8), t)
            G.icon(dl, x + pad + S(7), y + h - foot / 2, CP.info, P.dim, T.tiny)
            U.text_mid(dl, x + pad + S(20), y + h - foot / 2, 'Changes are saved as you make them', P.text, F.text, T.small)
            return
        end
        draw_tabs(dl, x + pad, top, w - pad * 2)
        top = top + S(W.tabs + 10)

        local page = V.page[cfg.page]
        local px = x + pad + S(W.left) + S(16)
        if page.menu ~= nil then
            V.check_added()
            draw_menu_choices(dl, page, x + pad, top, S(W.left) - S(10))
            draw_buttons(dl, page, px, top, x + w - pad - px, y + h - foot - top)
        else
            draw_choices(dl, page, x + pad, top, S(W.left), y + h - foot)
            draw_preview(dl, page, px, top, x + w - pad - px, y + h - foot - top)
        end
        local line, color = V.status(page)
        if st.said ~= nil then
            if t < st.said.till then line, color = st.said.text, st.said.color else st.said = nil end
        end
        G.icon(dl, x + pad + S(7), y + h - foot / 2, CP.info, color, T.tiny)
        U.text_mid(dl, x + pad + S(20), y + h - foot / 2, U.fit(line, F.text, T.small, w - pad * 2 - S(20)), P.text, F.text, T.small)
        E.draw_menu()
    end

    -- Escape goes back from a category's page, else shuts the window where the player's setting has it so. (With a list or an
    -- item's menu open it's theirs.)
    local function escape(in_menu)
        if not imgui.IsWindowFocused(3) or not imgui.IsKeyPressed(U.KEY_ESCAPE) or G.typing() or G.picking() or in_menu then return end
        if st.settings then
            st.settings = false
        elseif cfg.page == 'items' and E.editing() then
            E.leave()
        elseif G.esc_closes() then
            V.close()
        end
    end

    local function auto_scale()
        local _, sh = vana.ui.screen()
        return G.clamp(math.floor((sh or 1080) / 1080 * 100 / 5 + 0.5) * 5, 60, 250)
    end
    local function scale_now() return cfg.scale > 0 and G.clamp(cfg.scale, 60, 250) or auto_scale() end

    local function draw_window(t)
        local sw, sh = vana.ui.screen()
        local w, h = math.floor(S(W.w)), math.floor(S(W.h))
        imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
        imgui.SetNextWindowPos({ math.floor((sw - w) / 2), math.floor((sh - h) / 3) }, U.FIRST_USE_EVER)
        local fade = U.ease(V.anim)
        U.set_window_alpha(fade)
        U.push_theme()
        if imgui.Begin('##vanasort', nil, U.WINDOW_FLAGS) then
            -- drawn under pcall so an error can't skip End and the theme's pop
            local drew, err = pcall(function ()
                G.begun()
                local x, y = imgui.GetWindowPos()
                local kx, ky = math.max(0, math.min(x, sw - w)), math.max(0, math.min(y, sh - h)) -- kept on the screen
                if (kx ~= x or ky ~= y) and not imgui.IsMouseDown(0) then imgui.SetWindowPos({ kx, ky }) end
                local in_menu = E.in_menu()
                draw_body(x, y + (1 - fade) * S(14), w, h, t, fade)
                escape(in_menu)
            end)
            if not drew then
                V.fail('window', err)
                V.errors = V.errors + 1
                if V.errors > 30 then
                    V.errors = 0
                    V.close()
                    V.tell('the window had a problem and was closed; see logs\\vanacore.log')
                end
            end
        end
        imgui.End()
        U.pop_theme()
        U.set_window_alpha(1)
    end

    vana.events.on('present', function ()
        local dt = math.max(0.001, math.min(0.1, imgui.GetIO().DeltaTime or 0.016))
        V.anim = U.lerp(V.anim, V.open and 1 or 0, math.min(1, dt * 12))
        -- the icon fades in as the window goes, and out as it comes back
        st.icon = U.lerp(st.icon, (cfg.mini and not V.open) and 1 or 0, math.min(1, dt * 10))
        local shut = V.anim < 0.02 and not V.open
        if shut then
            if V.anim > 0 then E.closed() end
            V.anim, st.drag = 0, nil
        end
        if st.icon < 0.02 then st.icon = cfg.mini and not V.open and st.icon or 0 end
        if shut and st.icon == 0 then return end
        if not shut then V.check_held() end
        if not U.frame(dt, scale_now() / 100, imgui.GetTime()) then return end -- (the fonts are ready from the next frame)
        G.frame(dt)
        if st.icon > 0 then
            local ok, err = pcall(draw_icon, imgui.GetTime(), U.ease(st.icon))
            if not ok then V.fail('icon', err) end
        end
        if shut then
            pcall(G.draw_tip, dt)
            return
        end
        draw_window(imgui.GetTime())
        local ok, err = pcall(G.draw_picker, U.ease(V.anim))
        if not ok then V.fail('dropdown', err) end
        pcall(G.draw_tip, dt)
    end)
end
