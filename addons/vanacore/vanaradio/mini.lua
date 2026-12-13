-- The mini player: the song's name on the screen, with a little radio before it, while the window is minimized. A click opens
-- the window again; Shift and a drag move it. Its looks are cfg.mini (the Settings page).
return function (C)
    local imgui = vana.imgui
    local U, G, E = C.U, C.G, C.E
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32 = U.S, U.u32
    local cfg, st = C.cfg, C.st

    local M = { hover = 0, dragging = false }

    -- the faces: the addon's own, and those Windows has
    M.FONTS = {
        { id = 'inter', name = 'Inter', file = 'Inter-Regular.ttf' }, { id = 'inter_semi', name = 'Inter SemiBold', file = 'Inter-SemiBold.ttf' },
        { id = 'inter_bold', name = 'Inter Bold', file = 'Inter-Bold.ttf' }, { id = 'rajdhani', name = 'Rajdhani', file = 'Rajdhani-SemiBold.ttf' },
        { id = 'rajdhani_bold', name = 'Rajdhani Bold', file = 'Rajdhani-Bold.ttf' },
    }
    for _, w in ipairs({ { 'arial', 'Arial', 'arial.ttf' }, { 'calibri', 'Calibri', 'calibri.ttf' }, { 'comic', 'Comic Sans', 'comic.ttf' },
        { 'consolas', 'Consolas', 'consola.ttf' }, { 'georgia', 'Georgia', 'georgia.ttf' }, { 'impact', 'Impact', 'impact.ttf' },
        { 'segoe', 'Segoe UI', 'segoeui.ttf' }, { 'tahoma', 'Tahoma', 'tahoma.ttf' }, { 'times', 'Times New Roman', 'times.ttf' },
        { 'trebuchet', 'Trebuchet', 'trebuc.ttf' }, { 'verdana', 'Verdana', 'verdana.ttf' } }) do
        local path = 'C:\\Windows\\Fonts\\' .. w[3]
        if vana.fs.exists(path) then M.FONTS[#M.FONTS + 1] = { id = w[1], name = w[2], path = path } end
    end
    local loaded = {}
    -- called before anything draws: a face picked now is there from the next frame
    function M.prepare()
        local id = cfg.mini.font
        if loaded[id] ~= nil then return end
        loaded[id] = false
        for _, f in ipairs(M.FONTS) do
            if f.id == id then
                local path = f.path or (vana.paths.addon .. '\\fonts\\' .. f.file)
                local ok, font = pcall(imgui.AddFontFromFileTTF, path, 18)
                if ok and font then loaded[id] = { font = font, frame = imgui.GetFrameCount() } end
            end
        end
    end
    local function face()
        local l = loaded[cfg.mini.font]
        return l and l.frame < imgui.GetFrameCount() and l.font or F.semi
    end

    M.COLORS = { '#FFFFFF', '#C9CEDB', '#FFD166', '#FFB36B', '#FF6B6B', '#FF8AD6', '#C98BFF', '#7C8CFF', '#5BE0FF', '#5EE39A' }

    -- what it says: the song, and its time when asked for
    function M.text()
        local song = C.now()
        local title = song ~= nil and C.full_title(song) or 'VanaRadio'
        if cfg.mini.timer and song ~= nil and song ~= 0 then
            local at, length = C.progress()
            if at then title = title .. '   ' .. C.time_text(at) .. ' / ' .. C.time_text(length) end
        end
        if C.PL.paused then title = title .. '   (paused)' end
        return title
    end

    -- the text (and its icon) drawn with its top left at (x, y), or measured with no list; returns its size
    function M.draw_text(dl, x, y, text, alpha)
        local m = cfg.mini
        local size, font = m.size or 18, face()
        local tw, th = U.measure(text, font, size)
        local iw = m.icon and (th + S(6)) or 0
        if dl then
            local function put(dx, dy, color, a)
                if m.icon then G.icon(dl, x + th / 2 + dx, y + th / 2 + dy, G.CP.radio, color, size * 0.86, a) end
                U.text(dl, x + iw + dx, y + dy, text, color, font, size, a)
            end
            if m.shadow then
                local d = math.max(1, S(size / 16))
                put(d, d, '#000000', 0.85 * alpha)
                put(0, d, '#000000', 0.45 * alpha)
            end
            put(0, 0, m.color, alpha)
        end
        return iw + tw, th
    end

    -- left or right: the text stays where it is, and grows the other way from now on
    function M.set_align(align)
        local m = cfg.mini
        if align == m.align then return end
        local sw = vana.ui.screen()
        local w = M.rect and M.rect.w or M.draw_text(nil, 0, 0, M.text(), 1)
        m.x = m.x + (align == 'right' and w or -w) / sw
        m.align = align
    end

    function M.visible() return cfg.mini.on and not st.open and E.zone ~= nil and not vana.game.zoning() end

    function M.draw(dt)
        local m = cfg.mini
        local sw, sh = vana.ui.screen()
        local text = M.text()
        local w, h = M.draw_text(nil, 0, 0, text, 1)
        local pad = S(6)
        local x = m.x * sw - (m.align == 'right' and w or 0)
        local y = m.y * sh
        x = math.floor(math.max(pad, math.min(sw - w - pad, x)))
        y = math.floor(math.max(pad, math.min(sh - h - pad, y)))
        M.rect = { x = x, y = y, w = w, h = h }
        imgui.SetNextWindowPos({ x - pad, y - pad }, U.ALWAYS)
        imgui.SetNextWindowSize({ w + pad * 2, h + pad * 2 }, U.ALWAYS)
        U.set_window_alpha(1)
        U.push_theme()
        -- (4: ImGui doesn't move it; 4096: it doesn't take the focus as it appears)
        if imgui.Begin('##vanaradio_mini', nil, U.WINDOW_FLAGS + U.NO_SAVE + U.NO_FOCUS + 4) then
            local ok, err = pcall(function ()
                G.begun()
                local dl = imgui.GetWindowDrawList()
                imgui.SetCursorScreenPos({ x - pad, y - pad })
                imgui.InvisibleButton('##vr_mini', { w + pad * 2, h + pad * 2 })
                local io = imgui.GetIO()
                local over, held = imgui.IsItemHovered(), imgui.IsItemActive()
                if imgui.IsItemActivated() then M.dragging, M.shift = false, io.KeyShift end
                if held and M.shift then
                    local dx, dy = io.MouseDelta.x, io.MouseDelta.y
                    if dx ~= 0 or dy ~= 0 then
                        M.dragging = true
                        m.x = math.max(0, math.min(1, m.x + dx / sw))
                        m.y = math.max(0, math.min(1, m.y + dy / sh))
                    end
                    imgui.SetMouseCursor(2)
                end
                if imgui.IsItemDeactivated() then
                    if M.shift then C.save()
                    elseif over then M.clicked = true end
                end
                M.hover = U.lerp(M.hover, (over or held) and 1 or 0, math.min(1, dt * 12))
                if M.hover > 0.02 then
                    dl:AddRectFilled({ x - pad, y - pad }, { x + w + pad, y + h + pad }, u32(P.bg, 0.5 * M.hover), S(8))
                    dl:AddRect({ x - pad, y - pad }, { x + w + pad, y + h + pad }, u32(P.accent, 0.5 * M.hover), S(8), 15, 1)
                end
                M.draw_text(dl, x, y, text, 1)
                if over and not held then G.tip('Click to open VanaRadio  ·  Shift + drag to move') end
            end)
            if not ok then C.fail('mini', err) end
        end
        imgui.End()
        U.pop_theme()
        if M.clicked then
            M.clicked = nil
            C.open(true)
        end
    end

    return M
end
