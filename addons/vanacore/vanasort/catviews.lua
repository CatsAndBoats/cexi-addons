--[[
The player's own categories in the window (categories.lua): the page one is edited on, which takes the place of the list of
item types, and the menu an item in the preview opens.

Called with vanasort.lua's V, as views.lua is; returns what views.lua draws with.
--]]

local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local I = require('items')
local C = require('categories')
local O = require('order')
local P, F, T, S = U.P, U.fonts(), U.sizes(), U.S
local CP = G.CP

local TAG, PLUS, BACK, TRASH = 0xF02B, 0xF055, 0xF060, 0xF2ED
local MOST_FOUND = 60
local MENU_W, MENU_ROW, MENU_ROWS = 230, 27, 9 -- the menu's width, a row's height, and how many categories before it scrolls
local ARMED = 3 -- seconds a first press of the bin waits for the second

return function (V)
    local E = { TAG = TAG }
    local st = { edit = nil, name = nil, find = nil, focus = false, armed = nil, found = nil, menu = nil }

    local function categories() return V.cfg.items.own end
    local function item_name(id) return I.names[id] or ('Item ' .. id) end

    ---------------------------------------------------------------------------
    -- The page for one
    ---------------------------------------------------------------------------

    -- fresh: its name is what's typed first
    function E.edit(category, fresh)
        st.edit, st.name, st.find = category, { category.name }, { '' }
        st.focus, st.armed, st.found = fresh or false, nil, nil
    end
    function E.editing() return st.edit ~= nil end
    function E.room() return #categories() < C.MOST end
    function E.leave()
        if st.edit ~= nil then V.config:save() end
        st.edit, st.armed = nil, nil
    end
    function E.create(item)
        local category = V.new_category(item)
        if category ~= nil then E.edit(category, true) end
    end

    -- the category's items, in the order they're sorted in
    local function items_in(category)
        local slots = {}
        for i, id in ipairs(category.items) do slots[i] = { id = id, count = 1 } end
        return O.sorted(slots, V.ranks.items or {}, I.names, V.by_name(V.page.items))
    end

    -- what the search finds: looked for again when the text or the orders change
    local function found()
        local text = st.find[1]
        if st.found == nil or st.found.text ~= text or st.found.made ~= V.made then
            local ids, count = C.find(I.names, text, MOST_FOUND)
            st.found = { text = text, made = V.made, ids = ids, count = count }
        end
        return st.found
    end

    local function draw_note(dl, x, y, w, text)
        for _, line in ipairs(U.wrap(text, F.text, T.small, w)) do
            U.text_mid(dl, x, y, line, P.dim, F.text, T.small)
            y = y + S(18)
        end
    end

    -- A found item: a press puts it in, or takes it out again. At its right, its level and the category it's in now.
    local function draw_found(dl, id, x, y, w, rh)
        imgui.SetCursorScreenPos({ x, y })
        local pressed, _, hv = U.hit('##vs_own_found_' .. id, w, rh, S(5))
        if hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + rh }, U.u32(P.text, 0.07 * hv), S(5)) end
        local cy, now = y + rh / 2, V.own[id]
        local mine = now == st.edit
        G.icon(dl, x + S(10), cy, mine and CP.check or PLUS, mine and P.ok or P.accent, T.tiny)
        local item = I.items[id]
        local tail = now ~= nil and not mine and now.name or item ~= nil and item.level > 0 and ('Lv ' .. item.level) or ''
        tail = U.fit(tail, F.text, T.tiny, w * 0.4)
        local tail_w = tail ~= '' and U.measure(tail, F.text, T.tiny) or 0
        U.text_mid(dl, x + S(22), cy, U.fit(item_name(id), F.text, T.small, w - tail_w - S(34)), mine and P.dim or P.text, F.text, T.small)
        U.text_mid(dl, x + w - tail_w - S(4), cy, tail, P.faint, F.text, T.tiny)
        if pressed then V.put(id, not mine and st.edit or nil) end
    end

    local function draw_items(w)
        local dl = imgui.GetWindowDrawList()
        local ox, oy = imgui.GetCursorScreenPos()
        local rh, at = S(22), 0
        local search = found()
        if #search.text:gsub('%s', '') >= 2 then
            for _, id in ipairs(search.ids) do
                draw_found(dl, id, ox, oy + at, w, rh)
                at = at + rh
            end
            if search.count == 0 then
                draw_note(dl, ox + S(6), oy + S(12), w - S(12), 'No item has that in its name.')
            elseif search.count > #search.ids then
                U.text_mid(dl, ox + S(6), oy + at + rh / 2, ('and %d more: type more of its name'):format(search.count - #search.ids), P.faint, F.text, T.tiny)
                at = at + rh
            end
        else
            for _, slot in ipairs(items_in(st.edit)) do
                local cy, size = oy + at + rh / 2, math.floor(S(16) + 0.5)
                U.text_mid(dl, ox + S(6), cy, U.fit(item_name(slot.id), F.text, T.small, w - S(34)), P.text, F.text, T.small)
                if G.icon_button(dl, '##vs_own_out_' .. slot.id, ox + w - size - S(4), cy - size / 2, size, CP.xmark, P.dim, 'Take it out') then
                    V.put(slot.id, nil)
                end
                at = at + rh
            end
            if at == 0 then
                draw_note(dl, ox + S(6), oy + S(12), w - S(12), 'Nothing in it yet. Search for an item above, or right-click one in the preview.')
            end
        end
        imgui.SetCursorScreenPos({ ox, oy })
        imgui.Dummy({ 1, math.max(at, S(40)) + S(4) })
    end

    local function draw_name(dl, x, y, w)
        local category, size, cy = st.edit, math.floor(S(22) + 0.5), y + S(12)
        if G.icon_button(dl, '##vs_own_back', x, cy - size / 2, size, BACK, P.dim, 'Back to the list') then return 'back' end
        imgui.SetCursorScreenPos({ x + S(28), y })
        if st.focus then
            imgui.SetKeyboardFocusHere()
            st.focus = false
        end
        local changed, _, entered, left = G.field('##vs_own_name_' .. category.id, 'Its name', st.name, w - S(56), T.small, C.NAME)
        if changed then V.rename_category(category, st.name[1]) end
        if entered or left then V.config:save() end
        local armed = st.armed ~= nil and U.clock() - st.armed < ARMED
        if G.icon_button(dl, '##vs_own_delete', x + w - size, cy - size / 2, size, TRASH, armed and P.danger or P.dim,
            armed and 'Press again to delete it' or 'Delete this category. Its items go back to their own types.', armed) then
            if armed or #category.items == 0 then return 'delete' end
            st.armed = U.clock()
        end
    end

    function E.draw(dl, x, y, w, bottom)
        local top = G.section(dl, x, y, w, 'My category', TAG) + S(4)
        local pressed = draw_name(dl, x, top, w)
        imgui.SetCursorScreenPos({ x, top + S(31) })
        G.field('##vs_own_find_' .. st.edit.id, 'Search for an item to add', st.find, w, T.small, 48)
        if st.find[1] == '' then G.icon(dl, x + w - S(13), top + S(43), CP.search, P.faint, T.tiny) end
        local ly = top + S(62)
        U.panel(dl, x, ly, w, bottom - ly, P.well, 1, S(9))
        imgui.SetCursorScreenPos({ x + S(5), ly + S(5) })
        if imgui.BeginChild('##vs_own_items', { w - S(8), bottom - ly - S(10) }, 0, 0) then
            local drew, err = pcall(draw_items, w - S(20))
            if not drew then V.fail('category items', err) end
        end
        imgui.EndChild()
        if pressed == 'delete' then
            V.delete_category(st.edit)
            st.edit = nil
        elseif pressed == 'back' then
            E.leave()
        end
    end

    ---------------------------------------------------------------------------
    -- An item's menu
    ---------------------------------------------------------------------------

    function E.open_menu(id) st.menu = { id = id, open = true } end
    function E.in_menu() return st.menu ~= nil end

    local function menu_row(dl, key, x, y, w, cp, label, color)
        local h = S(MENU_ROW - 2)
        imgui.SetCursorScreenPos({ x, y })
        local pressed, _, hv = U.hit(key, w, h, S(7))
        if hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + h }, U.u32(P.text, 0.08 * hv), S(7)) end
        G.icon(dl, x + S(14), y + h / 2, cp, color, T.tiny)
        U.text_mid(dl, x + S(28), y + h / 2, U.fit(label, F.text, T.small, w - S(36)), P.text, F.text, T.small)
        if pressed then imgui.CloseCurrentPopup() end
        return pressed
    end

    local function draw_menu_rows(w, h, list_h)
        local dl = imgui.GetWindowDrawList()
        local x, y = imgui.GetWindowPos()
        local id = st.menu.id
        local now = V.own[id]
        dl:AddRect({ x, y }, { x + w, y + h }, U.u32(U.mix(P.accent, P.line, 0.45), 0.95), S(10), 15, 1)
        U.text_mid(dl, x + S(14), y + S(16), U.fit(item_name(id), F.semi, T.small, w - S(28)), P.accent2, F.semi, T.small)
        local ry, rw = y + S(30), w - S(12)
        if list_h > 0 then
            imgui.SetCursorScreenPos({ x + S(6), ry })
            if imgui.BeginChild('##vs_menu_list', { rw + S(4), list_h }, 0, 0) then
                local cdl = imgui.GetWindowDrawList()
                local cx, cy = imgui.GetCursorScreenPos()
                local row_w = #categories() > MENU_ROWS and rw - S(8) or rw
                for i, category in ipairs(categories()) do
                    if menu_row(cdl, '##vs_menu_' .. category.id, cx, cy + (i - 1) * S(MENU_ROW), row_w, now == category and CP.check or TAG, category.name, now == category and P.ok or P.accent) then
                        st.menu.put = category
                    end
                end
                imgui.SetCursorScreenPos({ cx, cy })
                imgui.Dummy({ 1, #categories() * S(MENU_ROW) })
            end
            imgui.EndChild()
            ry = ry + list_h
        end
        if menu_row(dl, '##vs_menu_new', x + S(6), ry, rw, PLUS, 'New category with this', P.cyan) then st.menu.new = true end
        if now ~= nil and menu_row(dl, '##vs_menu_out', x + S(6), ry + S(MENU_ROW), rw, CP.xmark, 'Take it out of ' .. now.name, P.dim) then
            st.menu.out = true
        end
        if imgui.IsKeyPressed(U.KEY_ESCAPE) then imgui.CloseCurrentPopup() end
    end

    -- In the window, over everything in it (the popup is the window's own, so not from inside a list's)
    function E.draw_menu()
        local menu = st.menu
        if menu == nil then return end
        if menu.open then imgui.OpenPopup('##vs_menu') end
        local list_h = math.min(#categories(), MENU_ROWS) * S(MENU_ROW)
        local w, h = S(MENU_W), S(36) + list_h + S(MENU_ROW) * (V.own[menu.id] ~= nil and 2 or 1)
        imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
        local alive = imgui.BeginPopup('##vs_menu', 8 + 16) -- (no scrolling but the list's)
        if alive then
            local drew, err = pcall(draw_menu_rows, w, h, list_h)
            if not drew then V.fail('item menu', err) end
            imgui.EndPopup()
        end
        -- (what was picked, once it's drawn: it changes the lists it's drawn from)
        if menu.new then E.create(menu.id)
        elseif menu.out then V.put(menu.id, nil)
        elseif menu.put ~= nil then V.put(menu.id, menu.put) end
        if not alive and not menu.open or menu.new or menu.out or menu.put ~= nil then st.menu = nil end
        menu.open = false
    end

    function E.closed() -- the window was shut
        E.leave()
        st.menu = nil
    end

    return E
end
