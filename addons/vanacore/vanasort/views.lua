--[[
The window: a tab for each page. Items, Magic, Trusts and Abilities have their choices on the left and a preview of the
character's own on the right; Main Menu has its buttons, each dragged to its place and switched off.

Called with what vanasort.lua shares (its V): the settings, the pages and what changes them.
--]]

local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local I = require('items')
local L = require('lists')
local O = require('order')
local M = require('mainmenu')
local P, F, T, S = U.P, U.fonts(), U.sizes(), U.S
local CP = G.CP

local W = { w = 640, h = 660, pad = 12, left = 310, tabs = 30, foot = 30, row = 25, button = 21.5 }
local SORT_ICON = 0xF160
local TAB_ICONS = { items = 0xF290, magic = 0xF0D0, trusts = 0xF0C0, abilities = 0xF0E7, menu = 0xF0C9 }
local MENU_NOTES = {
    "While this is on, the game's two pages are one list, as with VanaCore's Single Main Menu.",
    'Drag a button, or use its arrows, to put it where you want it. Its switch hides it.',
}

return function (V)
    local cfg = V.cfg
    local st = { said = nil, drag = nil, step = nil, preview = {}, preview_of = nil, preview_at = nil }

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
    -- name_of(id) -> its name, whether it's greyed; extra(id, right x, middle y) draws at a row's end, `room` units wide.
    -- True when the player has put one somewhere else (a dragged one once it's let go).
    local function draw_order(dl, key, x, y, w, row_h, list, name_of, room, extra)
        local rh, arrows, done = S(row_h), x + w - S(room or 0), false
        for i, id in ipairs(list) do
            local ry, h = y + (i - 1) * rh, rh - S(3)
            imgui.SetCursorScreenPos({ x, ry })
            local _, _, hv = U.hit(key .. id, arrows - x - S(50), h, S(6)) -- (by its id: the row stays held as it moves)
            if imgui.IsItemActive() and imgui.IsMouseDragging(0, 3) and st.drag == nil then st.drag = { key = key, id = id, was = i } end
            local lit = st.drag ~= nil and st.drag.key == key and st.drag.id == id and 1 or hv
            local name, grey = name_of(id)
            dl:AddRectFilled({ x, ry }, { x + w, ry + h }, U.u32(U.mix(P.card, P.card_hi, lit), grey and 0.45 or 1), S(6))
            dl:AddRect({ x, ry }, { x + w, ry + h }, U.u32(U.mix(P.line, P.accent, lit)), S(6), 15, 1)
            local cy, size = math.floor(ry + h / 2 + 0.5), math.floor(S(math.min(18, row_h - 4)) + 0.5)
            U.text_mid(dl, x + S(9), cy, tostring(i), P.dim, F.semi, T.tiny)
            U.text_mid(dl, x + S(30), cy, name, grey and P.faint or P.text, F.text, T.small)
            if G.icon_button(dl, key .. 'up_' .. id, arrows - S(46), cy - size / 2, size, CP.caret_up, i > 1 and P.text or P.faint) then
                st.step = { i, i - 1 }
            end
            if G.icon_button(dl, key .. 'down_' .. id, arrows - S(24), cy - size / 2, size, CP.caret_down, i < #list and P.text or P.faint) then
                st.step = { i, i + 1 }
            end
            if extra ~= nil then extra(id, x + w, cy) end
        end
        -- (moved once the rows are drawn, not under the loop)
        if st.step ~= nil then
            done = moved(list, st.step[1], st.step[2])
            st.step = nil
        end
        if st.drag ~= nil and st.drag.key == key then done = follow_drag(list, y, rh) or done end
        return done
    end

    ---------------------------------------------------------------------------
    -- Items, Magic, Trusts, Abilities
    ---------------------------------------------------------------------------

    local function draw_groups(dl, page, x, y, w)
        local top = G.section(dl, x, y, w, page.group_title .. ': drag to reorder', CP.layers)
        local list = V.groups[page.id]
        local function name_of(id) return page.groups[page.GROUP[id]].name end
        if draw_order(dl, '##vs_' .. page.id .. '_group_', x, top + S(4), w, W.row, list, name_of) then V.set_groups(page, list) end
    end

    local function draw_choices(dl, page, x, y, w)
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
            U.text_mid(dl, x, cy, 'A to Z, and nothing else.', P.dim, F.text, T.small)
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
        if page.group_key ~= nil and (set.first == page.group_key or set.second == page.group_key) then draw_groups(dl, page, x, cy + S(18), w) end
    end

    -- What the preview lists: { name, count, heading }, in the page's order
    local function bag_rows(page)
        local slots, rows = {}, {}
        local bag = vana.game.container(cfg.items.view)
        for i = 1, type(bag) == 'table' and (bag.capacity or 1) - 1 or 0 do
            local slot = bag[i]
            if slot ~= nil and (slot.id or 0) > 0 then slots[#slots + 1] = { id = slot.id, count = slot.count or 1 } end
        end
        for i, slot in ipairs(O.sorted(slots, V.ranks.items, I.names, V.by_name(page))) do
            rows[i] = { name = I.names[slot.id] or ('Item ' .. slot.id), count = slot.count, heading = O.heading(I.items[slot.id], cfg.items.first) }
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
        for _, row in ipairs(st.preview) do
            if row.heading ~= nil and row.heading ~= last then
                at = at + (last ~= nil and S(5) or 0)
                U.text_mid(dl, ox + S(4), oy + at + rh / 2, row.heading, P.accent2, F.semi, T.tiny)
                at = at + rh
            end
            last = row.heading
            local cy = oy + at + rh / 2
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
        local set, label_w, cy = cfg.menu, S(62), y + S(12)
        local on = G.switch(dl, '##vs_menu_on', x, cy, 'Sort my main menu', set.on)
        if on ~= set.on then V.set_on(page, on) end
        cy = cy + S(32)
        U.text_mid(dl, x, cy, 'Order', P.dim, F.text, T.small)
        local first = G.dropdown(dl, '##vs_menu_first', x + label_w, cy, w - label_w, page.keys, set.first)
        if first ~= set.first then V.set_first(page, first) end
        cy = cy + S(34)
        for _, note in ipairs(MENU_NOTES) do
            for _, line in ipairs(U.wrap(note, F.text, T.small, w)) do
                U.text_mid(dl, x, cy, line, P.dim, F.text, T.small)
                cy = cy + S(18)
            end
            cy = cy + S(8)
        end
        if #set.hidden > 0 and G.button(dl, '##vs_menu_show_all', x, cy + S(8), ('Show all (%d hidden)'):format(#set.hidden)) then V.show_buttons() end
    end

    local function draw_buttons(dl, x, y, w)
        local list, hidden = V.buttons()
        if st.drag ~= nil and st.drag.list ~= nil then list = st.drag.list end
        local room, flip = G.SWITCH_W + 8, nil
        local function name_of(id) return M.BUTTON[id].name, hidden[id] end
        local function draw_switch(id, right, cy)
            local _, pressed = G.switch(dl, '##vs_menu_show_' .. id, right - S(room), cy, nil, not hidden[id])
            if pressed then flip = id end
        end
        local done = draw_order(dl, '##vs_menu_', x, y, w, W.button, list, name_of, room, draw_switch)
        if st.drag ~= nil then st.drag.list = list end -- (as it's being dragged: the settings' changes once it's let go)
        if done then V.set_buttons(list) end
        if flip ~= nil then V.hide_button(flip, not hidden[flip]) end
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
            { 'close', CP.xmark, P.dim, G.close_hint() }, { 'now', SORT_ICON, P.dim, 'Sort now' },
        }, W.pad)
        if pressed == 'close' then V.open = false end
        if pressed == 'now' then
            local text, color = V.sort_now()
            st.said = { text = text, color = color, till = t + 4 }
        end
        local pad, top, foot = S(W.pad), y + head + S(4), S(W.foot)
        draw_tabs(dl, x + pad, top, w - pad * 2)
        top = top + S(W.tabs + 10)

        local page = V.page[cfg.page]
        local px = x + pad + S(W.left) + S(16)
        if page.id == 'menu' then
            draw_menu_choices(dl, page, x + pad, top, S(W.left) - S(10))
            draw_buttons(dl, px, top, x + w - pad - px)
        else
            draw_choices(dl, page, x + pad, top, S(W.left))
            draw_preview(dl, page, px, top, x + w - pad - px, y + h - foot - top)
        end
        local line, color = V.status(page)
        if st.said ~= nil then
            if t < st.said.till then line, color = st.said.text, st.said.color else st.said = nil end
        end
        G.icon(dl, x + pad + S(7), y + h - foot / 2, CP.info, color, T.tiny)
        U.text_mid(dl, x + pad + S(20), y + h - foot / 2, U.fit(line, F.text, T.small, w - pad * 2 - S(20)), P.text, F.text, T.small)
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
                draw_body(x, y + (1 - fade) * S(14), w, h, t, fade)
                -- (Escape with a list open is the list's: G.draw_picker)
                if imgui.IsWindowFocused(3) and imgui.IsKeyPressed(U.KEY_ESCAPE) and not G.typing() and not G.picking() and G.esc_closes() then V.open = false end
            end)
            if not drew then
                V.fail('window', err)
                V.errors = V.errors + 1
                if V.errors > 30 then
                    V.open, V.errors = false, 0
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
        if V.anim < 0.02 and not V.open then
            V.anim, st.drag = 0, nil
            return
        end
        V.check_held()
        if not U.frame(dt, scale_now() / 100, imgui.GetTime()) then return end -- (the fonts are ready from the next frame)
        G.frame(dt)
        draw_window(imgui.GetTime())
        local ok, err = pcall(G.draw_picker, U.ease(V.anim))
        if not ok then V.fail('dropdown', err) end
        pcall(G.draw_tip, dt)
    end)
end
