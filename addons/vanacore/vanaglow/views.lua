--[[
The window: the preset at the top, then a tab for each page. Glow has the weapons and armour on the left and the picked one's
look on the right, and Elements the same for its element; Trails the same for each hand's trail; Hits the sparks, Fun the same for the light saber and
footprints;
Situations the rules that put another preset on, or another look on one piece.

Called with what vanaglow.lua shares (its V): the settings, the presets and what changes them.
--]]

local imgui = vana.imgui
local U = require('ui')
local G = require('gfx')
local PR = require('presets')
local SI = require('situations')
local P, F, T, S = U.P, U.fonts(), U.sizes(), U.S
local CP = G.CP

-- (left: the pieces' width at most and at least; right: what the page beside them needs, the edges with it)
local W = { pad = 12, left = 246, left_min = 200, right = 464, tabs = 30, foot = 30, row = 34, label = 118 }
local GLOW, PLUS, PEN, TRASH, COPY, PASTE, SAVE, OPEN, STAR, UP, DOWN, SPOT, PERSON =
    0xF0EB, 0xF067, 0xF304, 0xF2ED, 0xF0C5, 0xF0EA, 0xF56E, 0xF56F, 0xF005, 0xF062, 0xF063, 0xF05B, 0xF183
local PAGES = { { 'glow', 'Glow', GLOW }, { 'elements', 'Elements', 0xF06D }, { 'trails', 'Trails', 0xF72E },
    { 'hits', 'Hits', 0xF0E7 }, { 'fun', 'Fun', 0xF0D0 }, { 'situations', 'Situations', CP.layers } }
local SWATCHES = { '#FF3B30', '#FF6A20', '#FFB020', '#FFE27A', '#4CE06A', '#40E0D0', '#4FB8FF', '#3A5CFF', '#9B5CFF', '#FF5CC8', '#FFFFFF' }

return function (V)
    local cfg = V.cfg
    local st = { said = nil, icon = 0, piece = 'main', fun = 'saber', naming = nil, name = { '' }, sure = 0, held = nil, copied = {} }
    local draw_icon = require('icon').make(V)
    local draw_settings = require('settings')(V)

    local function say(text, good)
        if text == nil then return end
        st.said = { text = text, color = good == false and '#FF6B6B' or P.accent, till = imgui.GetTime() + 6 }
    end
    local function label(dl, x, y, text, enabled)
        U.text_mid(dl, x, y + S(W.row) / 2, text, enabled == false and P.faint or P.dim, F.text, T.small)
    end
    -- the open preset changed: shown at once, its file written now or (a slider, a colour being picked) once the mouse is up
    local function edited(later)
        V.edited(cfg.picked, not later)
        if later then st.held = cfg.picked end
    end

    ---------------------------------------------------------------------------
    -- Rows
    ---------------------------------------------------------------------------

    -- a colour: the swatches, or any other (ImGui's own picker)
    local function colour(dl, x, y, key, look, field, enabled)
        enabled = enabled ~= false
        local dot, cy, a = S(24), y + S(W.row) / 2, enabled and 1 or 0.35
        for i, hex in ipairs(SWATCHES) do
            local dx = x + dot * (i - 0.5)
            imgui.SetCursorScreenPos({ dx - dot / 2, cy - S(10) })
            local tapped, over, hv = U.hit(key .. i, dot, S(20), S(10))
            dl:AddCircleFilled({ dx, cy }, S(7) + S(1) * hv, U.u32(hex, a), 24)
            dl:AddCircle({ dx, cy }, S(7), U.u32(P.line, a), 24, 1)
            if look[field] == hex then dl:AddCircle({ dx, cy }, S(10), U.u32(P.text, a), 28, S(1.5)) end
            if over and enabled then G.tip(hex) end
            if tapped and enabled and look[field] ~= hex then
                look[field] = hex
                edited()
            end
        end
        imgui.SetCursorScreenPos({ x + dot * #SWATCHES + S(4), cy - S(9.5) })
        local rgb = U.rgba(look[field])
        local picked = { rgb[1], rgb[2], rgb[3] }
        imgui.BeginDisabled(not enabled)
        imgui.PushStyleVar(11, { S(3), S(3) })
        local ok, changed = pcall(U.with_font, F.text, T.small, imgui.ColorEdit3, key .. '_any', picked, 32 + 128) -- no inputs, no label
        imgui.PopStyleVar(1)
        imgui.EndDisabled()
        if ok and changed then
            local function b(c) return math.floor(math.max(0, math.min(1, c)) * 255 + 0.5) end
            look[field] = string.format('#%02X%02X%02X', b(picked[1]), b(picked[2]), b(picked[3]))
            edited(true)
        end
        return y + S(W.row)
    end
    local function slider(dl, x, y, w, key, look, field, range, fmt, step, enabled)
        local reset = math.abs(look[field] - range[3]) > 1e-6
        local v, moved, _, back = G.slider(dl, key, x, y + S(W.row) / 2, w, look[field], range[1], range[2],
            { fmt = fmt, step = step, enabled = enabled, reset = reset, reset_tip = 'Back to the usual' })
        if back then
            look[field] = range[3]
            edited()
        elseif moved then
            look[field] = v
            edited(true)
        end
        return y + S(W.row)
    end
    local function switch(dl, x, y, key, look, field, text, enabled, tip)
        local on, pressed = G.switch(dl, key, x, y + S(W.row) / 2, text, look[field], enabled, tip)
        if pressed then
            look[field] = on
            edited()
        end
        return y + S(W.row)
    end
    local function chips(dl, x, y, w, key, items, look, field, enabled)
        local picked, bottom = G.chips(dl, key, x, y + S(W.row) / 2, w, items, look[field], nil, enabled)
        if picked ~= nil and picked ~= look[field] and enabled ~= false then
            look[field] = picked
            edited()
        end
        return math.max(y + S(W.row), bottom) -- (those that don't fit go on a line of their own)
    end
    -- a scrolling box; what's in it draws from (x, y), `w` wide, and says where it ended
    local function scroll(key, x, y, w, h, draw)
        imgui.SetCursorScreenPos({ x, y })
        if imgui.BeginChild(key, { w, h }, 0, 0) then
            local ok, err = pcall(function ()
                local cx, cy = imgui.GetCursorScreenPos()
                local bottom = draw(imgui.GetWindowDrawList(), cx, cy, w - S(14))
                imgui.SetCursorScreenPos({ cx, bottom })
                imgui.Dummy({ 1, 1 })
            end)
            if not ok then V.fail(key, err) end
        end
        imgui.EndChild()
    end

    ---------------------------------------------------------------------------
    -- The preset
    ---------------------------------------------------------------------------

    local function pick(id)
        cfg.picked, st.naming, st.sure = id, nil, 0
        V.changed()
    end

    local function draw_presets(dl, x, y, w, t)
        local cy, preset = y + S(14), V.presets[cfg.picked]
        local list_w = S(238)
        if st.naming == cfg.picked then
            imgui.SetCursorScreenPos({ x, cy - S(12) })
            local _, _, entered, left = G.field('##vg_name', 'Name', st.name, list_w, T.small, PR.NAME_MOST)
            if st.focus then
                imgui.SetKeyboardFocusHere(-1)
                st.focus = nil
            elseif entered or left then
                V.rename(cfg.picked, st.name[1])
                st.naming = nil
            end
        else
            local options = {}
            for i, each in ipairs(V.list) do
                options[i] = { each.id, each.preset.name .. (each.id == cfg.default and '  (Default)' or '') }
            end
            local value, changed = G.dropdown(dl, '##vg_preset', x, cy, list_w, options, cfg.picked)
            if changed and value ~= cfg.picked then pick(value) end
        end
        local size, gap = S(26), S(5)
        local bx = x + list_w + S(10)
        local function button(key, cp, tip, on, color)
            local pressed = G.icon_button(dl, '##vg_' .. key, bx, cy - size / 2, size, cp, color or P.dim, tip, on)
            bx = bx + size + gap
            return pressed
        end
        if button('new', PLUS, 'A new preset, started from this one') then
            pick(V.add(PR.copy(preset)))
            st.naming, st.name[1], st.focus = cfg.picked, V.presets[cfg.picked].name, true
        end
        if button('rename', PEN, 'Rename it', st.naming ~= nil) then
            st.naming = st.naming == nil and cfg.picked or nil
            st.name[1], st.focus = preset.name, st.naming ~= nil or nil
        end
        local sure = t < st.sure
        if button('delete', TRASH, #V.list == 1 and 'The last one stays' or sure and 'Click again to delete it' or 'Delete it', sure, sure and '#FF6B6B' or nil)
            and #V.list > 1 then
            if sure then
                local name = preset.name
                V.delete(cfg.picked)
                V.changed()
                st.sure = 0
                say(('"%s" deleted.'):format(name))
            else
                st.sure = t + 3
            end
        end
        bx = bx + S(10)
        if button('copy', COPY, 'Copy it, to paste to a friend') then say(V.copy(cfg.picked)) end
        if button('paste', PASTE, 'Add the preset you copied from a friend') then say(V.import_text()) end
        if button('export', SAVE, 'Save it as a file to share') then say(V.export(cfg.picked)) end
        if button('import', OPEN, 'Add a preset from a file') then say(V.import_file()) end
        local default = cfg.picked == cfg.default
        local text = default and 'Your Default' or 'Make Default'
        local bw = G.button_w(text, STAR)
        if G.button(dl, '##vg_default', x + w - bw, cy, text, STAR, default and 'ghost' or nil, nil, not default,
            'The preset that is on when no situation fits') then
            cfg.default = cfg.picked
            V.changed()
        end
    end

    ---------------------------------------------------------------------------
    -- Glow, Elements and Trails: the pieces on the left, each on or off, the picked one's look on the right
    ---------------------------------------------------------------------------

    -- the piece picked on that page: only the hands have a trail
    local function picked(page) return page == 'trails' and st.piece ~= 'sub' and 'main' or st.piece end

    -- one piece's look put on another, on
    local function put(looks, id, from)
        local look = PR.copy(from)
        look.on = true
        looks[id] = look
    end

    -- a piece's look put on every one of a kind
    local function spread(looks, from, kind)
        for _, piece in ipairs(PR.PIECES) do
            if piece.kind == kind and looks[piece.id] ~= nil and piece.id ~= 'face' and piece.id ~= from then put(looks, piece.id, looks[from]) end
        end
        looks[from].on = true
        edited()
    end
    local KINDS = { { 'weapon', 'All weapons' }, { 'armor', 'All armour' } }
    local function draw_spread(dl, looks, key, from, x, cx, y, kinds)
        label(dl, x, y, 'Use this look for')
        for _, each in ipairs(kinds or KINDS) do
            local bw = G.button_w(each[2])
            if G.button(dl, key .. each[1], cx, y + S(W.row) / 2, each[2], nil, nil, nil, each[1] == 'weapon' or not V.X.old) then
                spread(looks, from, each[1])
            end
            cx = cx + bw + S(6)
        end
        return y + S(W.row)
    end

    -- a right-click on the piece just drawn: its look copied, or the copied one put on it. A glow, an element and a trail
    -- each have their own copy, and it can go on a piece of another preset
    local function piece_menu(key, page, looks, id)
        if imgui.IsItemClicked(1) then
            st.piece = id
            imgui.OpenPopup(key)
        end
        imgui.SetNextWindowSize({ S(120), 0 })
        imgui.PushStyleVar(2, { S(8), S(8) }) -- (WindowPadding)
        local open = imgui.BeginPopup(key)
        imgui.PopStyleVar(1)
        if open then
            st.menu = imgui.GetFrameCount()
            local ok, err = pcall(U.with_font, F.text, T.small, function ()
                if imgui.Selectable('Copy' .. key .. '_copy') then st.copied[page] = PR.copy(looks[id]) end
                imgui.BeginDisabled(st.copied[page] == nil)
                if imgui.Selectable('Paste' .. key .. '_paste') and st.copied[page] ~= nil then
                    put(looks, id, st.copied[page])
                    edited()
                end
                imgui.EndDisabled()
            end)
            imgui.EndPopup()
            if not ok then error(err, 0) end
        end
    end

    -- on a page: the colour a piece's dot has, how strong it is, and the word beside its name
    local SHOWN = {
        glow = function (look, _, _, t) return PR.now(look, t) end,
        elements = function (look) return look.own and look.color or PR.ELEMENT[look.kind].color, look.strength, PR.ELEMENT[look.kind][2] end,
        trails = function (look, preset, id, t) return PR.trail_color(preset, id, t), look.strength, PR.TRAIL_STYLE[look.style][2] end,
    }
    -- a row of the list on the left: a dot in its colour, its name, a word beside it and its switch. Whether it was picked or switched
    local function row(dl, key, x, y, w, name, look, color, strength, word, chosen, can, menu)
        local rh, sw = S(30), S(G.SWITCH_W)
        imgui.SetCursorScreenPos({ x, y })
        local pressed, _, hv = U.hit(key.pick, w - sw - S(12), rh, S(8))
        if menu then menu() end
        if chosen or hv > 0 then
            dl:AddRectFilled({ x, y + S(1) }, { x + w, y + rh - S(1) }, U.u32(chosen and P.accent or P.card_hi, chosen and 0.18 or 0.6 * hv), S(8))
        end
        if chosen then dl:AddRect({ x, y + S(1) }, { x + w, y + rh - S(1) }, U.u32(P.accent, 0.7), S(8), 15, 1) end
        local cx, cy = x + S(15), y + rh / 2
        if look.on and can then dl:AddCircleFilled({ cx, cy }, S(5) + S(2) * math.min(1.6, strength), U.u32(color, 0.3), 24) end
        dl:AddCircleFilled({ cx, cy }, S(4.5), U.u32(look.on and color or P.faint, look.on and 1 or 0.5), 20)
        if look.match and look.on and look.effect ~= 'rainbow' then dl:AddCircle({ cx, cy }, S(6.5), U.u32(P.text, 0.8), 20, 1) end
        U.text_mid(dl, x + S(30), cy, name, look.on and P.text or P.dim, chosen and F.semi or F.text, T.small)
        if word ~= nil and look.on then
            U.text_mid(dl, x + w - sw - S(14) - U.measure(word, F.text, T.tiny), cy, word, P.dim, F.text, T.tiny)
        end
        local now, changed = G.switch(dl, key.switch, x + w - sw - S(8), cy, nil, look.on, can)
        if changed then
            look.on = now
            edited()
        end
        return pressed or changed, y + rh
    end
    local function draw_pieces(dl, page, preset, looks, x, y, w, t)
        local kind = nil
        for _, piece in ipairs(page == 'trails' and PR.HELD or PR.PIECES) do
            if piece.kind ~= kind then
                kind = piece.kind
                y = G.section(dl, x, y + S(2), w, kind == 'weapon' and 'Weapons' or 'Armour', kind == 'weapon' and 0xF0E7 or 0xF3ED) + S(4)
            end
            local look, key = looks[piece.id], '##vg_' .. page
            local color, strength, word = SHOWN[page](look, preset, piece.id, t)
            local tapped
            tapped, y = row(dl, { pick = key .. '_piece_' .. piece.id, switch = key .. '_on_' .. piece.id }, x, y, w, piece.name, look, color, strength, word,
                picked(page) == piece.id, page == 'elements' or piece.kind == 'weapon' or not V.X.old,
                function () piece_menu(key .. '_menu_' .. piece.id, page, looks, piece.id) end)
            if tapped then st.piece = piece.id end
        end
        return y
    end

    -- Which part of a weapon has it, `from` false when it starts somewhere of its own
    local function draw_part(dl, x, y, cx, cw, key, look, can, from)
        local start, R = look.start, PR.RANGE
        label(dl, x, y, 'Start', can and from ~= false)
        y = slider(dl, cx, y, cw, key .. '_start', look, 'start', R.start, '%.0f%%', 1, can and from ~= false)
        label(dl, x, y, 'End', can)
        y = slider(dl, cx, y, cw, key .. '_finish', look, 'finish', R.finish, '%.0f%%', 1, can)
        PR.part(look, look.start ~= start and 'finish' or 'start')
        if can then return y end
        label(dl, cx, y, 'Start and End need a newer VanaCore.')
        return y + S(W.row)
    end

    local function draw_look(dl, preset, x, y, w)
        local piece = PR.PIECE[st.piece]
        local look = preset.pieces[st.piece]
        local cx, cw = x + S(W.label), w - S(W.label)
        y = G.section(dl, x, y + S(2), w, piece.name, GLOW) + S(6)
        if piece.kind == 'armor' and V.X.old then
            label(dl, x, y, 'Needs a newer VanaCore.')
            return y + S(W.row)
        end
        local own = look.match and look.effect ~= 'rainbow'
        label(dl, x, y, 'Glow')
        y = switch(dl, cx, y, '##vg_look_on', look, 'on')
        label(dl, x, y, 'Colour', not own and look.effect ~= 'rainbow')
        y = colour(dl, cx, y, '##vg_look_color', look, 'color', not own and look.effect ~= 'rainbow')
        y = switch(dl, cx, y, '##vg_look_match', look, 'match', "Its own colours", look.effect ~= 'rainbow' and not V.X.old,
            'It glows in the colours it is painted in')
        if PR.HAND[piece.id] then y = draw_part(dl, x, y, cx, cw, '##vg_look', look, V.X.can_part) end
        label(dl, x, y, 'Strength')
        y = slider(dl, cx, y, cw, '##vg_look_strength', look, 'strength', PR.RANGE.strength, '%.1f', 0.1)
        label(dl, x, y, 'Size', not V.X.old)
        y = slider(dl, cx, y, cw, '##vg_look_size', look, 'size', PR.RANGE.size, '%.2f', 0.05, not V.X.old)
        label(dl, x, y, 'Effect')
        y = chips(dl, cx, y, cw, '##vg_look_effect', PR.EFFECTS, look, 'effect')
        label(dl, x, y, 'Speed', look.effect ~= 'steady')
        y = slider(dl, cx, y, cw, '##vg_look_speed', look, 'speed', PR.RANGE.speed, '%.2f', 0.05, look.effect ~= 'steady')
        y = y + S(8)
        return draw_spread(dl, preset.pieces, '##vg_all_', st.piece, x, cx, y)
    end

    local function draw_element(dl, preset, x, y, w)
        local piece, element, R = PR.PIECE[st.piece], preset.elements[st.piece], PR.RANGE
        local cx, cw = x + S(W.label), w - S(W.label)
        y = G.section(dl, x, y + S(2), w, piece.name, 0xF06D) + S(6)
        label(dl, x, y, 'Element')
        y = switch(dl, cx, y, '##vg_element_on', element, 'on')
        label(dl, x, y, 'Kind')
        y = chips(dl, cx, y, cw, '##vg_element_kind', PR.ELEMENTS, element, 'kind')
        label(dl, x, y, 'When')
        y = chips(dl, cx, y, cw, '##vg_element_when', PR.TRAIL_WHEN, element, 'when')
        y = switch(dl, cx, y, '##vg_element_own', element, 'own', 'Another colour', true, 'Your own colour, not the one it has')
        label(dl, x, y, 'Colour', element.own)
        y = colour(dl, cx, y, '##vg_element_color', element, 'color', element.own)
        if PR.HAND[piece.id] then y = draw_part(dl, x, y, cx, cw, '##vg_element', element, true) end
        label(dl, x, y, 'Amount')
        y = slider(dl, cx, y, cw, '##vg_element_amount', element, 'amount', R.element_amount, '%.2f', 0.05)
        label(dl, x, y, 'Size')
        y = slider(dl, cx, y, cw, '##vg_element_size', element, 'size', R.element_size, '%.2f', 0.05)
        label(dl, x, y, 'Strength')
        y = slider(dl, cx, y, cw, '##vg_element_strength', element, 'strength', R.element_strength, '%.1f', 0.1)
        label(dl, x, y, 'Speed')
        y = slider(dl, cx, y, cw, '##vg_element_speed', element, 'speed', R.element_speed, '%.2f', 0.05)
        if PR.HAND[piece.id] then
            label(dl, x, y, 'Trail')
            local matched = PR.trail_matches(preset, piece.id)
            if G.button(dl, '##vg_element_trail', cx, y + S(W.row) / 2, matched and 'Matches' or 'Match the trail', 0xF72E, matched and 'ghost' or nil, nil, not matched,
                'The trail of the weapon in this hand, in this element') then
                PR.match_trail(preset, piece.id)
                edited()
            end
            y = y + S(W.row)
        end
        return draw_spread(dl, preset.elements, '##vg_element_all_', st.piece, x, cx, y + S(8))
    end

    local function draw_trail(dl, preset, x, y, w)
        local hand = picked('trails')
        local trail, saber, R = preset.trails[hand], PR.saber_in(preset, hand), PR.RANGE
        local cx, cw = x + S(W.label), w - S(W.label)
        y = G.section(dl, x, y + S(2), w, PR.PIECE[hand].name, 0xF72E) + S(6)
        label(dl, x, y, 'Trail')
        y = switch(dl, cx, y, '##vg_trail_on', trail, 'on')
        label(dl, x, y, 'Style')
        y = chips(dl, cx, y, cw, '##vg_trail_style', PR.TRAIL_STYLES, trail, 'style')
        label(dl, x, y, 'When')
        y = chips(dl, cx, y, cw, '##vg_trail_when', PR.TRAIL_WHEN, trail, 'when')
        y = switch(dl, cx, y, '##vg_trail_follow', trail, 'follow', 'Follow glow colour', true,
            'The trail is the colour your weapon or light saber glows in')
        local own = not PR.followed(preset, hand)
        label(dl, x, y, 'Colour', own)
        y = colour(dl, cx, y, '##vg_trail_color', trail, 'color', own)
        label(dl, x, y, 'Fades to', own)
        y = colour(dl, cx, y, '##vg_trail_color2', trail, 'color2', own)
        y = switch(dl, cx, y, '##vg_trail_hand', trail, 'hand', 'Start at your hand', V.X.can_part, 'Turn it off to pick where on the weapon it starts')
        y = draw_part(dl, x, y, cx, cw, '##vg_trail', trail, V.X.can_part, not trail.hand)
        if trail.length ~= nil and not saber then
            label(dl, x, y, 'Length')
            if G.button(dl, '##vg_trail_fit', cx, y + S(W.row) / 2, 'Fit the weapon', nil, nil, nil, V.X.can_part,
                ('This trail has a length of its own, %.2f. Fit it to your weapon instead'):format(trail.length)) then
                trail.length = nil
                edited()
            end
            y = y + S(W.row)
        end
        label(dl, x, y, 'Lasts')
        y = slider(dl, cx, y, cw, '##vg_trail_time', trail, 'time', R.trail_time, '%.2f s', 0.05)
        label(dl, x, y, 'Strength')
        y = slider(dl, cx, y, cw, '##vg_trail_strength', trail, 'strength', R.trail_strength, '%.1f', 0.1)
        return draw_spread(dl, preset.trails, '##vg_trail_all_', hand, x, cx, y + S(8), { { 'weapon', 'Both hands' } })
    end

    ---------------------------------------------------------------------------
    -- Hits, and Fun
    ---------------------------------------------------------------------------

    -- a part's heading and its switch; where its rows start, and whether it's on
    local function part(dl, x, y, w, name, cp, look, key, tip)
        local can = not V.X.old
        y = G.section(dl, x, y, w, name, cp) + S(4)
        return switch(dl, x, y, '##vg_' .. key, look, 'on', tip, can), can and look.on
    end

    local EFFECTS = {} -- by page
    function EFFECTS.hits(dl, preset, x, y, w)
        local cx, cw, R = x + S(W.label), w - S(W.label), PR.RANGE
        local sparks, on = preset.sparks, nil
        y, on = part(dl, x, y, w, 'Sparks on hit', 0xF0E7, sparks, 'sparks', 'Sparks fly when you hit an enemy')
        if on then
            label(dl, x, y, 'Colour')
            y = colour(dl, cx, y, '##vg_sparks_color', sparks, 'color')
            label(dl, x, y, 'Amount')
            y = slider(dl, cx, y, cw, '##vg_sparks_amount', sparks, 'amount', R.sparks_amount, '%.0f', 1)
            label(dl, x, y, 'Size')
            y = slider(dl, cx, y, cw, '##vg_sparks_size', sparks, 'size', R.sparks_size, '%.1f', 0.1)
        end
        return y + S(6)
    end

    -- Fun: what there is on the left, the picked one on the right
    local FUN = { { 'saber', 'Light saber', 0xF0D0 }, { 'prints', 'Footprints', 0xF54B } }
    local function fun_can(id) return id == 'saber' and not V.X.old or id == 'prints' and V.X.can_print end
    local function draw_fun(dl, preset, x, y, w, t)
        y = G.section(dl, x, y + S(2), w, 'Fun', 0xF0D0) + S(4)
        for _, each in ipairs(FUN) do
            local id, color = each[1], nil
            if id == 'prints' then
                local rainbow
                color, rainbow = PR.print_color(preset, t)
                if rainbow then color = PR.hue(t * 0.15 % 1) end
            else
                color = preset.saber.hands == 'sub' and preset.saber.color2 or preset.saber.color
            end
            local tapped
            tapped, y = row(dl, { pick = '##vg_fun_' .. id, switch = '##vg_' .. id }, x, y, w, each[2], preset[id], color, 1, nil, st.fun == id, fun_can(id))
            if tapped then st.fun = id end
        end
        return y
    end

    local LOOKS = {} -- the page of each
    function LOOKS.saber(dl, preset, x, y, w)
        local cx, cw, R, saber = x + S(W.label), w - S(W.label), PR.RANGE, preset.saber
        label(dl, x, y, 'Light saber')
        y = switch(dl, cx, y, '##vg_saber_on', saber, 'on', nil, not V.X.old, 'Your weapon becomes a light saber')
        label(dl, x, y, 'Blade out')
        y = chips(dl, cx, y, cw, '##vg_saber_lit', PR.TRAIL_WHEN, saber, 'lit')
        label(dl, x, y, 'Hand')
        y = chips(dl, cx, y, cw, '##vg_saber_hands', PR.HANDS, saber, 'hands')
        if saber.hands ~= 'sub' then
            label(dl, x, y, 'Main shape')
            y = chips(dl, cx, y, cw, '##vg_saber_shape', PR.SHAPES, saber, 'shape')
        end
        if saber.hands ~= 'main' then
            label(dl, x, y, 'Off-hand shape')
            y = chips(dl, cx, y, cw, '##vg_saber_shape_off', PR.SHAPES, saber, 'shape2')
        end
        label(dl, x, y, 'Main hand')
        y = colour(dl, cx, y, '##vg_saber_color', saber, 'color', saber.hands ~= 'sub')
        label(dl, x, y, 'Off hand')
        y = colour(dl, cx, y, '##vg_saber_color2', saber, 'color2', saber.hands ~= 'main')
        label(dl, x, y, 'Length')
        y = slider(dl, cx, y, cw, '##vg_saber_length', saber, 'length', R.saber_length, '%.2f', 0.05)
        label(dl, x, y, 'Width')
        y = slider(dl, cx, y, cw, '##vg_saber_width', saber, 'width', R.saber_width, '%.2f', 0.05)
        label(dl, x, y, 'Glow')
        y = slider(dl, cx, y, cw, '##vg_saber_strength', saber, 'strength', R.saber_strength, '%.1f', 0.1)
        y = switch(dl, cx, y, '##vg_saber_hilt', saber, 'hilt', 'Show the hilt')
        if saber.hilt then
            if saber.hands ~= 'sub' then
                label(dl, x, y, 'Main hilt')
                y = chips(dl, cx, y, cw, '##vg_saber_design', PR.HILTS, saber, 'design')
            end
            if saber.hands ~= 'main' then
                label(dl, x, y, 'Off-hand hilt')
                y = chips(dl, cx, y, cw, '##vg_saber_design_off', PR.HILTS, saber, 'design2')
            end
        end
        return y + S(6)
    end

    -- what a footprint is: a shape, or a picture of the player's own. Picking a shape puts the picture away
    local function draw_shapes(dl, prints, x, cx, y, cw)
        local own = prints.picture ~= ''
        label(dl, x, y, 'Shape')
        local shape, bottom = G.chips(dl, '##vg_prints_shape', cx, y + S(W.row) / 2, cw, PR.PRINTS, not own and prints.shape or nil)
        if shape ~= nil and (own or shape ~= prints.shape) then
            prints.shape, prints.picture = shape, ''
            edited()
        end
        y = math.max(y + S(W.row), bottom)
        label(dl, x, y, 'Your pictures')
        if #V.pictures > 0 then
            local file, last = G.chips(dl, '##vg_prints_picture', cx, y + S(W.row) / 2, cw, V.pictures, prints.picture)
            if file ~= nil and file ~= prints.picture then
                prints.picture = file
                edited()
            end
            y = math.max(y + S(W.row), last)
        end
        local cy = y + S(W.row) / 2
        if G.button(dl, '##vg_prints_folder', cx, cy, 'Add pictures', OPEN, nil, nil, nil, 'Opens the folder they go in') then say(V.open_pictures()) end
        if G.button(dl, '##vg_prints_refresh', cx + G.button_w('Add pictures', OPEN) + S(6), cy, 'Refresh', 0xF021, nil, nil, nil,
            'Looks in the folder again') then
            V.read_pictures()
            V.changed()
        end
        return y + S(W.row)
    end

    function LOOKS.prints(dl, preset, x, y, w)
        local cx, cw, R, prints = x + S(W.label), w - S(W.label), PR.RANGE, preset.prints
        if not V.X.can_print then
            label(dl, x, y, 'Footprints need a newer VanaCore.')
            y = y + S(W.row)
        end
        label(dl, x, y, 'Footprints')
        y = switch(dl, cx, y, '##vg_prints_on', prints, 'on', nil, V.X.can_print, 'You leave a footprint at every step')
        y = draw_shapes(dl, prints, x, cx, y, cw)
        label(dl, x, y, 'Effect')
        y = chips(dl, cx, y, cw, '##vg_prints_effect', PR.PRINT_EFFECTS, prints, 'effect')
        label(dl, x, y, 'Look')
        y = chips(dl, cx, y, cw, '##vg_prints_paint', PR.PRINT_LOOKS, prints, 'paint')
        local own = prints.picture ~= ''
        if own then y = switch(dl, cx, y, '##vg_prints_tint', prints, 'tint', 'Colour my picture', true, 'In the colour below, not in its own') end
        local tinted = not own or prints.tint
        label(dl, x, y, 'Colours', tinted)
        y = chips(dl, cx, y, cw, '##vg_prints_colors', PR.PRINT_COLORS, prints, 'colors', tinted)
        label(dl, x, y, 'Colour', tinted and prints.colors == 'own')
        y = colour(dl, cx, y, '##vg_prints_color', prints, 'color', tinted and prints.colors == 'own')
        label(dl, x, y, 'Size')
        y = slider(dl, cx, y, cw, '##vg_prints_size', prints, 'size', R.print_size, '%.2f', 0.05)
        label(dl, x, y, 'Strength')
        y = slider(dl, cx, y, cw, '##vg_prints_strength', prints, 'strength', R.print_strength, '%.1f', 0.1)
        label(dl, x, y, 'Lasts')
        return slider(dl, cx, y, cw, '##vg_prints_life', prints, 'life', R.print_life, '%.0f s', 1) + S(6)
    end

    ---------------------------------------------------------------------------
    -- Situations
    ---------------------------------------------------------------------------

    local WHAT, WHAT_OLD = {}, {} -- the conditions as a dropdown's options, and with those that only a rule from before can have
    for _, each in ipairs(SI.CONDITIONS) do
        local option = each.id ~= nil and { each.id, each.name } or { header = each.header }
        WHAT_OLD[#WHAT_OLD + 1] = option
        if not each.old then WHAT[#WHAT + 1] = option end
    end
    local JOBS = {}
    for i, job in ipairs(SI.JOBS) do JOBS[i] = { i, job } end

    local PICKS = { job = JOBS, weapon = SI.WEAPONS, enspell = SI.ENSPELLS, rune = SI.RUNES } -- the values picked from a list

    -- a rule's columns: how wide the condition and its value are, and where its preset starts from the rule's left. The first two
    -- get what room there is past the least the third needs
    local function columns(w)
        local more = G.clamp(w - S(590), S(36), S(76))
        return S(150 + 36), S(104 - 36) + more, S(352) + more
    end

    -- one condition of a rule, its value beside it; true when it's to go
    local function draw_condition(dl, key, each, x, cy, iw, vw)
        local id, changed = G.dropdown(dl, key .. '_is', x, cy, iw, SI.CONDITION[each.id].old and WHAT_OLD or WHAT, each.id)
        if changed and id ~= each.id then
            each.id, each.value = id, SI.value(id, V.now)
            V.changed()
        end
        local kind, vx = SI.CONDITION[each.id].value, x + iw + S(6)
        if PICKS[kind] ~= nil or kind == 'gear' then
            local options = kind == 'gear' and V.gear.options(each.value) or PICKS[kind]
            local value, picked = G.dropdown(dl, key .. '_value', vx, cy, vw, options, each.value)
            if kind == 'gear' and not G.picking() and G.over(vx, cy - S(12), vw, S(24)) then G.tip(V.value_name(kind, each.value)) end
            if picked and value ~= each.value then
                each.value = value
                V.changed()
            end
        elseif kind ~= nil then
            U.text_mid(dl, vx + S(2), cy, U.fit(V.value_name(kind, each.value), F.text, T.small, vw - S(26)), P.text, F.text, T.small)
            if G.over(vx, cy - S(11), vw - S(24), S(22)) then G.tip(V.value_name(kind, each.value)) end
            if G.icon_button(dl, key .. '_here', vx + vw - S(22), cy - S(11), S(22), SPOT, P.dim,
                kind == 'zone' and 'Use the zone you are in' or 'Use the weapon you have in hand') then
                each.value = SI.value(each.id, V.now)
                V.changed()
            end
        end
    end

    -- why nothing would show on the piece a rule is for: its preset has something on, but not there
    local function nothing_on(rule)
        local preset, any = V.presets[rule.preset], false
        if preset == nil or not SI.of_gear(rule) or not PR.shows(preset) then return false end
        for _, each in ipairs(rule.when) do
            for piece in pairs(each.id == 'gear' and V.gear.on(each.value) or {}) do
                if PR.shows_on(preset, piece) then return false end
                any = true
            end
        end
        return any
    end

    local function draw_rule(dl, i, rule, x, y, w, options)
        local key, line = '##vg_rule' .. i, S(30)
        local more = #rule.when < SI.WHEN_MOST
        local h = line * (#rule.when + (more and 1 or 0)) + S(8)
        local on = V.rule == i
        for _, each in pairs(V.pieces) do on = on or each.rule == i end
        local iw, vw, px = columns(w)
        px = x + px
        U.panel(dl, x, y, w, h, on and P.card_hi or P.card, 1, S(10), on and P.accent or P.line)
        local cy = y + S(4) + line / 2
        local now, pressed = G.switch(dl, key .. '_on', x + S(10), cy, nil, rule.on, true, on and 'On now' or nil)
        if pressed then
            rule.on = now
            V.changed()
        end
        local cx, gone = x + S(52), nil
        for n, each in ipairs(rule.when) do
            local ly = cy + line * (n - 1)
            if n > 1 then U.text_mid(dl, x + S(22), ly, 'and', P.dim, F.text, T.small) end
            draw_condition(dl, key .. '_' .. n, each, cx, ly, iw, vw)
            if #rule.when > 1 and G.icon_button(dl, key .. '_drop' .. n, cx + iw + vw + S(12), ly - S(10), S(20), CP.xmark, P.faint, 'Take it out') then gone = n end
        end
        if more then
            local ly = cy + line * #rule.when
            if G.button(dl, key .. '_and', cx, ly, 'And also', PLUS, 'ghost') then
                rule.when[#rule.when + 1] = { id = rule.when[#rule.when].id == 'night' and 'battle' or 'night' }
                V.changed()
            end
        end
        if gone ~= nil then
            table.remove(rule.when, gone)
            V.changed()
        end
        -- the preset, and the rule's place
        local size = S(22)
        local bx = x + w - S(8) - size
        local what = nil
        if G.icon_button(dl, key .. '_delete', bx, cy - size / 2, size, TRASH, P.dim, 'Delete it') then what = 'delete' end
        if G.icon_button(dl, key .. '_down', bx - size - S(3), cy - size / 2, size, DOWN, P.dim, 'Lower: the first that fits is used') then what = 'down' end
        if G.icon_button(dl, key .. '_up', bx - (size + S(3)) * 2, cy - size / 2, size, UP, P.dim, 'Higher: the first that fits is used') then what = 'up' end
        local value, changed = G.dropdown(dl, key .. '_preset', px, cy, bx - (size + S(3)) * 2 - S(8) - px, options, rule.preset)
        if changed and value ~= rule.preset then
            rule.preset = value
            V.changed()
        end
        if more and nothing_on(rule) then
            local text, tw = 'Nothing on for this piece', x + w - S(8) - px
            U.text_mid(dl, px, cy + line * #rule.when, U.fit(text, F.text, T.small, tw), P.dim, F.text, T.small)
        end
        return y + h + S(6), what
    end

    local function draw_situations(dl, x, y, w)
        local options, gear = {}, false
        for _, rule in ipairs(cfg.rules) do gear = gear or SI.of_gear(rule) end
        if gear then V.gear.tick(vana.time.clock()) end
        for i, each in ipairs(V.list) do options[i] = { each.id, each.preset.name } end
        local at, what
        for i, rule in ipairs(cfg.rules) do
            local doing
            y, doing = draw_rule(dl, i, rule, x, y, w, options)
            if doing ~= nil then at, what = i, doing end
        end
        if what == 'delete' then
            table.remove(cfg.rules, at)
            V.changed()
        elseif what ~= nil then
            local to = G.clamp(at + (what == 'up' and -1 or 1), 1, #cfg.rules)
            table.insert(cfg.rules, to, table.remove(cfg.rules, at))
            V.changed()
        end
        local h, on = S(38), V.on ~= nil and V.rule == nil
        U.panel(dl, x, y, w, h, on and P.card_hi or P.card, 1, S(10), on and P.accent or P.line)
        U.text_mid(dl, x + S(52), y + h / 2, 'Default', P.text, F.semi, T.small)
        U.text_mid(dl, x + S(110), y + h / 2, 'when nothing above fits', P.dim, F.text, T.small)
        local _, _, px = columns(w)
        local value, changed = G.dropdown(dl, '##vg_default_preset', x + px, y + h / 2, w - S(8) - px, options, cfg.default)
        if changed and value ~= cfg.default then
            cfg.default = value
            V.changed()
        end
        y = y + h + S(20)
        if G.button(dl, '##vg_add_rule', x, y, 'Add a situation', PLUS, 'solid', nil, #cfg.rules < SI.RULES_MOST) then
            table.insert(cfg.rules, { on = true, when = { { id = 'battle' } }, preset = cfg.picked })
            V.changed()
        end
        return y + S(20)
    end

    ---------------------------------------------------------------------------
    -- The window
    ---------------------------------------------------------------------------

    local function draw_body(x, y, w, h, t, fade)
        local dl = imgui.GetWindowDrawList()
        local margin = S(40)
        dl:PushClipRect({ x - margin, y - margin }, { x + w + margin, y + h + margin }, false)
        U.shadow(dl, x, y, w, h, S(14), fade)
        dl:PopClipRect()
        U.panel(dl, x, y, w, h, P.bg, 1, S(14), P.line)
        local framing = V.framing
        local buttons = {
            { 'close', CP.xmark, P.dim, G.close_hint() },
            { 'mini', CP.minimize, P.dim, 'Minimise to a small icon: click it to open VanaGlow again, drag it to move it' },
            { 'settings', CP.gear, P.dim, st.settings and 'Back to your glow' or 'Settings', st.settings },
            { 'power', CP.power, cfg.enabled and P.accent or P.dim, cfg.enabled and 'Turn VanaGlow off' or 'Turn VanaGlow on', cfg.enabled },
        }
        if framing.can() then
            local on = framing.side ~= 0
            buttons[#buttons + 1] = { 'frame', PERSON, on and P.accent or P.dim, framing.tip(), on }
        end
        local head, pressed = G.header(dl, x, y, w, h, t, GLOW, 'VanaGlow', buttons, W.pad)
        if pressed == 'frame' then framing.click(x, w, (vana.ui.screen())) end
        if pressed == 'close' then V.close() end
        if pressed == 'mini' then V.minimise() end
        if pressed == 'settings' then st.settings = not st.settings end
        if pressed == 'power' then V.set_enabled(not cfg.enabled) end
        local pad, top, foot = S(W.pad), y + head + S(4), S(W.foot)
        local iw, bottom = w - pad * 2, y + h - foot
        local line, color = V.status(), cfg.enabled and not V.X.old and P.accent or P.dim
        if st.said ~= nil then
            if t < st.said.till then line, color = st.said.text, st.said.color else st.said = nil end
        end
        G.icon(dl, x + pad + S(7), y + h - foot / 2, CP.info, color, T.tiny)
        U.text_mid(dl, x + pad + S(20), y + h - foot / 2, U.fit(line, F.text, T.small, iw - S(34)), P.text, F.text, T.small)
        if st.settings then
            draw_settings(dl, x + pad, top + S(4), iw, bottom - top - S(8), t)
            return
        end
        draw_presets(dl, x + pad, top, iw, t)
        top = top + S(36)
        local page = G.tabs(dl, '##vg_tab', x + pad, top, iw, S(W.tabs), PAGES, cfg.page)
        if page ~= cfg.page then
            cfg.page = page
            V.config:save()
        end
        top = top + S(W.tabs + 8)
        local preset, left = V.presets[cfg.picked], G.clamp(w - S(W.right), S(W.left_min), S(W.left))
        local rx = x + pad + left + S(16)
        local function pieces(looks) -- (its scroll bar is in the room between the two)
            scroll('##vg_pieces_' .. page, x + pad, top, left + S(14), bottom - top, function (cdl, cx, cy, cw)
                return draw_pieces(cdl, page, preset, looks, cx, cy, cw, t)
            end)
        end
        if page == 'glow' then
            pieces(preset.pieces)
            scroll('##vg_look', rx, top, x + w - pad - rx, bottom - top, function (cdl, cx, cy, cw) return draw_look(cdl, preset, cx, cy, cw) end)
        elseif page == 'elements' and not V.X.can_element then
            U.text_mid(dl, x + pad, top + S(12), 'Elements need a newer VanaCore.', P.dim, F.text, T.small)
        elseif page == 'elements' then
            pieces(preset.elements)
            scroll('##vg_element', rx, top, x + w - pad - rx, bottom - top, function (cdl, cx, cy, cw) return draw_element(cdl, preset, cx, cy, cw) end)
        elseif page == 'trails' and not V.X.old then
            pieces(preset.trails)
            scroll('##vg_trail', rx, top, x + w - pad - rx, bottom - top, function (cdl, cx, cy, cw) return draw_trail(cdl, preset, cx, cy, cw) end)
        elseif page == 'trails' then
            U.text_mid(dl, x + pad, top + S(12), 'Trails need a newer VanaCore.', P.dim, F.text, T.small)
        elseif page == 'fun' then
            scroll('##vg_fun_list', x + pad, top, left + S(14), bottom - top, function (cdl, cx, cy, cw) return draw_fun(cdl, preset, cx, cy, cw, t) end)
            scroll('##vg_fun_look_' .. st.fun, rx, top, x + w - pad - rx, bottom - top, function (cdl, cx, cy, cw)
                for _, each in ipairs(FUN) do
                    if each[1] == st.fun then cy = G.section(cdl, cx, cy + S(2), cw, each[2], each[3]) + S(6) end
                end
                if V.X.old then
                    label(cdl, cx, cy, 'These need a newer VanaCore.')
                    return cy + S(W.row)
                end
                return LOOKS[st.fun](cdl, preset, cx, cy, cw)
            end)
        elseif EFFECTS[page] ~= nil then
            scroll('##vg_' .. page, x + pad, top, iw, bottom - top, function (cdl, cx, cy, cw)
                if V.X.old then
                    U.text_mid(cdl, cx, cy + S(12), 'These need a newer VanaCore.', P.dim, F.text, T.small)
                    cy = cy + S(26)
                end
                return EFFECTS[page](cdl, preset, cx, cy, cw)
            end)
        else
            scroll('##vg_situations', x + pad, top, iw, bottom - top, draw_situations)
        end
    end

    -- the bottom right corner: dragged, it sizes the window.
    local function draw_grip(dl, x, y, w, h)
        local size, inset = S(18), S(5)
        imgui.SetCursorScreenPos({ x + w - size, y + h - size })
        imgui.InvisibleButton('##vg_grip', { size, size })
        local held = imgui.IsItemActive()
        local hot = held or imgui.IsItemHovered()
        if held then
            local mx, my = imgui.GetMousePos()
            st.grip = st.grip or { x = x + w - mx, y = y + h - my } -- (where on the corner it was taken hold of)
            cfg.w = G.clamp((mx + st.grip.x - x) / U.scale(), V.SIZE.min_w, V.SIZE.most)
            cfg.h = G.clamp((my + st.grip.y - y) / U.scale(), V.SIZE.min_h, V.SIZE.most)
        elseif st.grip ~= nil then
            st.grip = nil
            V.config:save()
        end
        if hot then imgui.SetMouseCursor(6) end
        if hot and not held then G.tip('Drag to resize') end
        for i = 1, 3 do
            local o = S(3) * i
            dl:AddLine({ x + w - inset, y + h - inset - o }, { x + w - inset - o, y + h - inset }, U.u32(hot and P.accent or P.dim, hot and 0.9 or 0.5), 1)
        end
    end

    -- Escape goes back from the Settings page, else shuts the window where the player's setting has it so
    local function escape()
        if not imgui.IsWindowFocused(3) or not imgui.IsKeyPressed(U.KEY_ESCAPE) or G.typing() or G.picking()
            or (st.menu or -9) >= imgui.GetFrameCount() - 1 then return end -- (it shuts the pieces' menu first)
        if st.naming ~= nil then st.naming = nil
        elseif st.settings then st.settings = false
        elseif G.esc_closes() then V.close() end
    end

    local function auto_scale()
        local _, sh = vana.ui.screen()
        return G.clamp(math.floor((sh or 1080) / 1080 * 100 / 5 + 0.5) * 5, 60, 250)
    end
    function V.scale_now() return cfg.scale > 0 and G.clamp(cfg.scale, 60, 250) or auto_scale() end

    local function draw_window(t)
        local sw, sh = vana.ui.screen()
        -- no bigger than the screen (what was picked is kept, for a bigger one)
        local size, k = V.SIZE, U.scale()
        if st.grip ~= nil then cfg.w, cfg.h = math.min(cfg.w, math.max(size.min_w, sw / k - 8)), math.min(cfg.h, math.max(size.min_h, sh / k - 8)) end
        local w = math.floor(S(math.max(size.min_w, math.min(cfg.w, sw / k - 8))))
        local h = math.floor(S(math.max(size.min_h, math.min(cfg.h, sh / k - 8))))
        imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
        imgui.SetNextWindowPos({ math.floor((sw - w) / 2), math.floor((sh - h) / 3) }, U.FIRST_USE_EVER)
        local fade = U.ease(V.anim)
        U.set_window_alpha(fade)
        U.push_theme()
        if imgui.Begin('##vanaglow', nil, U.WINDOW_FLAGS) then
            -- drawn under pcall so an error can't skip End and the theme's pop
            local drew, err = pcall(function ()
                G.begun()
                local x, y = imgui.GetWindowPos()
                local kx, ky = math.max(0, math.min(x, sw - w)), math.max(0, math.min(y, sh - h)) -- kept on the screen
                if (kx ~= x or ky ~= y) and not imgui.IsMouseDown(0) then imgui.SetWindowPos({ kx, ky }) end
                draw_body(x, y + (1 - fade) * S(14), w, h, t, fade)
                draw_grip(imgui.GetWindowDrawList(), x, y + (1 - fade) * S(14), w, h)
                escape()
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
        if shut then V.anim, st.naming = 0, nil end
        if st.icon < 0.02 then st.icon = cfg.mini and not V.open and st.icon or 0 end
        if st.held ~= nil and (shut or not imgui.IsMouseDown(0)) then
            if V.presets[st.held] ~= nil then V.save_preset(st.held) end
            st.held = nil
        end
        if (shut and st.icon == 0) or V.presets[cfg.picked] == nil then return end
        if not U.frame(dt, V.scale_now() / 100, imgui.GetTime()) then return end -- (the fonts are ready from the next frame)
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
