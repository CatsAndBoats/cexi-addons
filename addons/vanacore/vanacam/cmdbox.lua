-- The box a Commands key's command is typed in: a small window of its own by the key on the timeline. Enter, Done or a
-- press anywhere else keeps what's typed, Escape what was there before.
return function (C)
    local imgui = vana.imgui
    local U, G = C.U, C.G
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, mix = U.S, U.mix
    local B = {}

    local KEY = '##vanacam_command'
    local W, H, PAD, MOST = 340, 70, 10, 200 -- its size, and the longest command
    local box = nil -- the one open: { key, was, buf, focus, start, frame, x, y, h }

    function B.is_open() return box ~= nil end

    -- shut, what's typed kept (or with `undo`, what the key had)
    function B.close(undo)
        local b = box
        box = nil
        if b == nil then return end
        if undo then b.key.text = b.was end
        if b.key.text ~= b.was then C.SQ.save() end
    end

    function B.open(key)
        B.close()
        box = { key = key, was = key.text, buf = { key.text }, focus = 3, start = true, frame = imgui.GetFrameCount() }
    end

    -- where the timeline has just drawn a key: its middle, and its row's top and height
    function B.place(key, x, y, h)
        if box == nil or box.key ~= key then return end
        box.frame, box.h = imgui.GetFrameCount(), h
        box.x, box.y = G.drawn(x, y)
    end

    -- drawn after the window, as the dropdown's list is (gfx.lua); alpha: the window's own
    function B.draw(alpha)
        local b = box
        if b == nil then return end
        -- (its key wasn't drawn: deleted, another sequence or tab)
        if b.frame ~= imgui.GetFrameCount() then return B.close() end
        if b.x == nil then return end -- (opened after the timeline was drawn: placed from the next frame)
        local w, h, pad = S(W), S(H), S(PAD)
        local gw, gh, k = G.display()
        local x = math.max(S(8), math.min(gw - w * k - S(8), b.x - w * k / 2))
        local y = b.y + (b.h + S(4)) * k
        if y + h * k > gh - S(8) then y = math.max(S(8), b.y - (h + S(4)) * k) end
        imgui.SetNextWindowPos({ x, y }, U.ALWAYS)
        imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
        if b.focus > 0 then
            imgui.SetNextWindowFocus()
            b.focus = b.focus - 1
        end
        local ok, err, done = true, nil, false
        U.set_window_alpha(alpha)
        U.push_theme()
        if imgui.Begin(KEY, nil, U.WINDOW_FLAGS + U.NO_SAVE) then
            ok, err = pcall(function ()
                G.begun()
                local dl = imgui.GetWindowDrawList()
                local mg = S(30)
                dl:PushClipRect({ x - mg, y - mg }, { x + w + mg, y + h + mg }, false)
                U.shadow(dl, x, y, w, h, S(10), 1.3)
                dl:PopClipRect()
                U.panel(dl, x, y, w, h, P.glass, 1, S(10), mix(P.accent, P.line, 0.35))
                local cy = y + pad + S(8)
                G.icon(dl, x + pad + S(7), cy, G.CP.terminal, P.accent2, T.tiny)
                U.text_mid(dl, x + pad + S(20), cy, string.format('Command at %.2f s', b.key.t), P.text, F.semi, T.small)
                local done_w = G.button_w('Done')
                local ry = y + h - pad - S(24)
                imgui.SetCursorScreenPos({ x + pad, ry })
                if b.start then
                    imgui.SetKeyboardFocusHere()
                    b.start = nil
                end
                local _, _, entered, left = G.field(KEY .. '_text', 'Such as /jump', b.buf, w - pad * 2 - done_w - S(6), T.small, MOST)
                b.key.text = C.TR.command(b.buf[1])
                local pressed = G.button(dl, KEY .. '_done', x + w - pad - done_w, ry + S(12), 'Done', nil, 'solid', P.accent, true, nil, done_w)
                -- (a press on the box itself, beside the text, leaves it open)
                local inside = imgui.IsWindowHovered(1 + 2 + 128)
                local away = (imgui.IsMouseClicked(0) or imgui.IsMouseClicked(1)) and not inside
                done = pressed or entered or away or (left and not (inside and imgui.IsMouseDown(0)))
            end)
        end
        imgui.End()
        U.pop_theme()
        U.set_window_alpha(1)
        if not ok then
            B.close()
            error(err, 0)
        end
        if imgui.IsKeyPressed(U.KEY_ESCAPE) then B.close(true) elseif done then B.close() end
    end

    return B
end
