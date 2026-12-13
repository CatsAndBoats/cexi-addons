-- The window's pages: the header, what is playing, the songs, the swaps, the zones, the settings, and the dropdown the
-- swaps and zones ask with.
return function (C)
    local imgui = vana.imgui
    local U, G, PAD, E, SONGS, ZONES = C.U, C.G, C.PAD, C.E, C.SONGS, C.ZONES
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32, mix, CP = U.S, U.u32, U.mix, G.CP
    local cfg, st = C.cfg, C.st

    local V = {}
    local GOLD = '#FFD166'

    -- a marked row's background: the accent, with a sheen on its left that fades out along the row
    local function marked(dl, x, y, w, h, alpha)
        local r = math.floor(S(7))
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.accent, alpha), r)
        local reach, shine = math.min(w * 0.6, S(150)), mix(P.cyan, '#FFFFFF', 0.35)
        local function strip(y0, y1, ins)
            -- (brightest at the top left; inside the corners it starts as far along the fade as it starts along the row)
            local function c(at) return u32(shine, (0.28 - 0.17 * (at - y) / h) * (1 - ins / reach)) end
            local none = u32(shine, 0)
            dl:AddRectFilledMultiColor({ x + ins, y0 }, { x + reach, y1 }, c(y0), none, none, c(y1))
        end
        -- the rounded corners a pixel at a time, as a gradient's rectangle has square ones
        for dy = 0, r - 1 do
            local yc = r - dy - 0.5
            local ins = r - math.sqrt(r * r - yc * yc)
            strip(y + dy, y + dy + 1, ins)
            strip(y + h - dy - 1, y + h - dy, ins)
        end
        strip(y + r, y + h - r, 0)
    end

    local function time_text(seconds)
        if seconds == nil or seconds <= 0 then return '' end
        return C.time_text(seconds)
    end

    -- the bars of a song that is playing
    local function bars(dl, cx, cy, size, t, color)
        local n, w = 4, size / 7
        for i = 1, n do
            local f = 0.3 + 0.7 * math.abs(math.sin(t * (2.1 + i * 0.7) + i * 1.9))
            local bx = cx - size / 2 + (i - 1) * (w * 2)
            dl:AddRectFilled({ bx, cy + size / 2 - size * f }, { bx + w, cy + size / 2 }, u32(color), w / 2)
        end
    end

    -- A scrolling list of rows, only the ones in view drawn. rows: { { units = , draw = function (dl, x, y, w, h) }, ... }
    local function list(id, x, y, w, h, rows, top)
        imgui.SetCursorScreenPos({ x, y })
        -- 256: NavFlattened, so the controller's focus moves through the rows as through the window's own
        if imgui.BeginChild(id, { w, h }, 256, 0) then
            local ok, err = pcall(function ()
                local dl = imgui.GetWindowDrawList()
                local ox, oy = imgui.GetCursorScreenPos()
                local scroll = imgui.GetScrollY()
                local margin = S(90)
                local at, inner = 0, w - S(12)
                for _, row in ipairs(rows) do
                    local rh = S(row.units)
                    if at + rh >= scroll - margin and at <= scroll + h + margin then row.draw(dl, ox, oy + at, inner, rh) end
                    at = at + rh
                end
                imgui.SetCursorScreenPos({ ox, oy + at })
                imgui.Dummy({ 1, S(4) })
                if top then imgui.SetScrollY(0) end
                if C.pad_on then
                    local _, _, _, ry = PAD.stick()
                    if math.abs(ry) > 0 then imgui.SetScrollY(math.max(0, scroll - ry * S(900) * imgui.GetIO().DeltaTime)) end
                end
            end)
            if not ok then C.fail('list', err) end
        end
        imgui.EndChild()
    end

    local function nothing(text)
        return { units = 60, draw = function (dl, x, y, w, h) U.text_center(dl, x, y + h / 2, w, text, P.faint, F.text, T.small) end }
    end

    -- the search box, its glass at its end; true when what it holds changed
    local function search(dl, id, hint, buf, x, y, w)
        imgui.SetCursorScreenPos({ x, y })
        local changed = G.field(id, hint, buf, w, T.small, 48)
        if (buf[1] or '') == '' then G.icon(dl, x + w - S(14), y + S(12), CP.search, P.faint, T.tiny) end
        return changed
    end
    local function words(buf) return ((buf[1] or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')) end

    ---------------------------------------------------------------------------
    -- The header, and what is playing
    ---------------------------------------------------------------------------

    function V.header(dl, x, y, w, win_h, t)
        local h = S(44)
        G.backdrop(dl, x, y, w, win_h, h + S(16), t, S(14))
        -- the logo, the title's letters and the buttons share a middle (the title's box has more room under its letters than
        -- over them, so it starts lower than a centred box would); the zone's name sits on the title's line
        local mid = y + S(23)
        G.icon(dl, x + S(24), mid, CP.radio, mix(P.accent, P.cyan, 0.5 + 0.5 * math.sin(t * 1.3)), T.h2)
        local tw = U.gradient_text(dl, x + S(41), mid - S(10.5), 'VanaRadio', P.text, mix(P.accent, P.text, 0.35), F.dispb, T.h1)
        local where = E.zone and C.zone_name(E.zone) or ''
        if where ~= '' then
            local zx = x + S(41) + tw + S(16)
            G.icon(dl, zx, mid + S(1), CP.pin, P.dim, T.tiny)
            U.text_mid(dl, zx + S(9), mid + S(1), U.fit(where, F.text, T.small, w - tw - S(211)), P.dim, F.text, T.small)
        end
        local size, gap = math.floor(S(26) + 0.5), math.floor(S(5) + 0.5) -- (whole pixels, so they're spaced alike)
        local ix, iy = math.floor(x + w - S(12) + 0.5) - size, mid - size / 2
        if G.icon_button(dl, '##vr_close', ix, iy, size, CP.xmark, P.dim, G.close_hint()) then C.open(false) end
        ix = ix - size - gap
        if G.icon_button(dl, '##vr_settings', ix, iy, size, CP.gear, st.settings_open and P.accent or P.dim, 'Settings', st.settings_open) then
            st.settings_open = not st.settings_open
        end
        ix = ix - size - gap
        if G.icon_button(dl, '##vr_min', ix, iy, size, CP.minimize, P.dim, 'Minimize to the song\'s name') then C.minimize() end
        ix = ix - size - gap
        if G.icon_button(dl, '##vr_power', ix, iy, size, CP.power, cfg.enabled and P.ok or P.danger,
            cfg.enabled and 'On: click for the server\'s own music' or 'Off: click for your choices', cfg.enabled) then
            C.enable(not cfg.enabled)
        end
        return h
    end

    local MODES = { ['repeat'] = { CP.rep, 'Loop', 'next' }, next = { CP.ordered, 'In Order', 'shuffle' },
        shuffle = { CP.shuffle, 'Randomise', 'repeat' } }

    -- what the mode is called: Loop, In Order, Randomise; heard as a playlist: Loop song, Loop playlist, Shuffle playlist
    local function playlist_heard() return cfg.radio.list ~= nil and E.pl(cfg.radio.list) ~= nil end
    local function mode_names()
        if playlist_heard() then return { ['repeat'] = 'Loop Song', next = 'Loop Playlist', shuffle = 'Shuffle Playlist' } end
        return { ['repeat'] = 'Loop', next = 'In Order', shuffle = 'Randomise' }
    end

    -- the place in the song: a bar to drag along, and its time and length after it
    local SEEK = { drag = nil }
    local function seek_bar(dl, x, cy, w)
        local at, length, movable = C.progress()
        local known = at ~= nil and length ~= nil and length > 0
        local share = known and at / length or 0
        local times_w = U.measure('00:00 / 00:00', F.semi, T.tiny) + S(12)
        local bx, bw = x, w - times_w
        imgui.SetCursorScreenPos({ bx - S(6), cy - S(8) })
        local _, over, hv = U.hit('##vr_seek', bw + S(12), S(16))
        local held = imgui.IsItemActive() and known and movable
        if held then
            local mx = imgui.GetMousePos()
            SEEK.drag = math.max(0, math.min(1, (mx - bx) / bw))
            share = SEEK.drag
        end
        if imgui.IsItemDeactivated() and SEEK.drag ~= nil then
            -- (drawn there from this frame on: C.progress says so until the song has started again)
            if C.seek(SEEK.drag) then share = SEEK.drag end
            SEEK.drag = nil
        end
        share = math.max(0, math.min(1, share))
        local active = held or (hv > 0.02 and movable)
        local th = S(4) + (active and S(1) or 0)
        dl:AddRectFilled({ bx, cy - th / 2 }, { bx + bw, cy + th / 2 }, u32(P.line, 0.9), th / 2)
        if known then
            if share > 0 then
                dl:AddRectFilled({ bx, cy - th / 2 }, { bx + math.max(th, bw * share), cy + th / 2 }, u32(P.accent), th / 2)
            end
            if movable and (active or hv > 0.02) then
                local kr = S(5) + (held and S(1) or 0)
                dl:AddCircleFilled({ bx + bw * share, cy }, kr, u32(held and P.cyan or '#F4F6FB'), 24)
            end
            if over and movable and not held then
                local mx = imgui.GetMousePos()
                G.tip(C.time_text(math.max(0, math.min(1, (mx - bx) / bw)) * length))
            end
        end
        local label = known and (C.time_text(share * length) .. ' / ' .. C.time_text(length)) or '-:-- / -:--'
        U.text_mid(dl, x + w - U.measure(label, F.semi, T.tiny), cy, label, held and P.cyan or P.dim, F.semi, T.tiny)
    end

    -- a button that is its icon alone: brighter, and a touch larger, under the pointer
    -- the song's name at the top: the window's own regular face
    local function title_font() return F.text, T.h2 - 1 end

    local function bare_button(dl, key, cx, cy, size, cp, color, tip, scale)
        imgui.SetCursorScreenPos({ cx - size / 2, cy - size / 2 })
        local pressed, over, hv = U.hit(key, size, size, size / 2)
        local down = over and imgui.IsMouseDown(0)
        G.icon(dl, cx, cy, cp, mix(color, '#FFFFFF', 0.45 * hv), (T.body - 1) * (scale or 1) * (1 + 0.12 * hv - (down and 0.08 or 0)))
        if over and tip then G.tip(tip) end
        return pressed
    end

    function V.now_bar(dl, x, y, w, t)
        local full = S(52)
        U.panel(dl, x, y, w, full, P.glass, 0.94, S(10), P.line)
        -- a shade darker at the left, fading out to the right: in smooth slices (fine ones at the rounded corners, which they follow)
        do
            local radius, strongest = S(10), 0.72
            local function shade(px) return strongest * (1 - px / w) ^ 1.2 end
            local stops, step = {}, math.max(2, S(2))
            local px = 0
            while px < radius do stops[#stops + 1] = px; px = px + step end
            while px < w - radius do stops[#stops + 1] = px; px = px + S(40) end
            px = math.max(px - S(40) + step, radius)
            while px < w do stops[#stops + 1] = px; px = px + step end
            stops[#stops + 1] = w
            for i = 1, #stops - 1 do
                local a, b = stops[i], stops[i + 1]
                local mid = (a + b) / 2
                local edge = math.min(mid, w - mid)
                local drop = S(1)
                if edge < radius then drop = drop + radius - math.sqrt(math.max(0, radius * radius - (radius - edge) * (radius - edge))) end
                local x0, x1 = math.floor(x + a), math.floor(x + b)
                if x1 > x0 then
                    local ca, cb = u32(P.ink, shade(a)), u32(P.ink, shade(b))
                    dl:AddRectFilledMultiColor({ x0, y + drop }, { x1, y + full - drop }, ca, cb, cb, ca)
                end
            end
            -- (the panel's edge again, over the shade: it keeps its own colour)
            dl:AddRect({ x, y }, { x + w, y + full }, u32(P.line, 0.9 * 0.94), radius, 15, 1)
            dl:AddRect({ x + 1, y + 1 }, { x + w - 1, y + full - 1 }, u32('#FFFFFF', 0.035 * 0.94), radius, 15, 1)
        end
        local song = C.now()
        local r = cfg.radio
        local on = r.on and cfg.enabled
        local heard = song ~= nil and song ~= 0
        -- two lines: the song's name and the buttons, then the place in the song and the volume
        local row1, row2 = y + S(17), y + S(38)
        local right = x + w - S(10)

        -- the shuffle and the favourite at the right of the first line, over the volume
        local size = S(24)
        local bx = right - size / 2
        local star = heard and song or (r.song ~= 0 and r.song or nil)
        local loved = star ~= nil and cfg.favs[star] == true
        if star and bare_button(dl, '##vr_fav', bx, row1, size, CP.star, loved and GOLD or P.dim, loved and 'A favourite: click to drop it' or 'Add to favourites') then
            C.favourite(star)
        end
        bx = bx - size - S(2)
        if star then
            local pkey = '##vr_pdnow'
            local open = st.dd ~= nil and st.dd.key == pkey
            if bare_button(dl, pkey, bx, row1, size, CP.circle_plus, open and P.cyan or P.accent2, 'Add to a playlist') then
                V.open_dd('playlist', pkey, star, function (v)
                    if v.new then C.pl_new(v.new, star) else C.pl_toggle(v.id, star) end
                end, bx - size / 2, row1 - size / 2, size, size, C.song_name(star))
            end
            bx = bx - size - S(2)
        end
        local mode = MODES[r.mode] or MODES['repeat']
        if bare_button(dl, '##vr_mode', bx, row1, size, mode[1], P.accent2, mode_names()[r.mode] or mode_names()['repeat']) then C.set_mode(mode[3]) end

        -- the game's Music Volume, at the right of the second line (its end under the buttons' end): the speaker mutes it
        local bar_end = right
        local volume = C.volume()
        if volume ~= nil then
            local muted = volume == 0
            local lw = U.measure('100%', F.semi, T.tiny)
            local sw = S(80)
            local sx = right - lw - S(10) - sw
            -- (thin, as the place in the song beside it: the knob only under the pointer)
            imgui.SetCursorScreenPos({ sx - S(6), row2 - S(8) })
            local _, over, hv = U.hit('##vr_volume', sw + S(12), S(16))
            local held = imgui.IsItemActive()
            if held then
                local px = imgui.GetMousePos()
                local v = math.floor(math.max(0, math.min(1, (px - sx) / sw)) * 100 + 0.5)
                if v ~= volume then
                    C.set_volume(v)
                    volume = v
                end
            end
            if imgui.IsItemDeactivated() then C.save() end
            if over and not held then G.tip('The game\'s Music Volume') end
            local th = S(4) + ((held or hv > 0.02) and S(1) or 0)
            local f = volume / 100
            dl:AddRectFilled({ sx, row2 - th / 2 }, { sx + sw, row2 + th / 2 }, u32(P.line, 0.9), th / 2)
            if f > 0 then dl:AddRectFilled({ sx, row2 - th / 2 }, { sx + math.max(th, sw * f), row2 + th / 2 }, u32(P.accent), th / 2) end
            if held or hv > 0.02 then dl:AddCircleFilled({ sx + sw * f, row2 }, S(5) + (held and S(1) or 0), u32(held and P.cyan or '#F4F6FB'), 24) end
            local label = tostring(math.floor(volume + 0.5)) .. '%'
            U.text_mid(dl, right - U.measure(label, F.semi, T.tiny), row2, label, muted and P.danger or P.dim, F.semi, T.tiny)
            local mx = sx - S(10) - S(11)
            if bare_button(dl, '##vr_mute', mx, row2, S(22), muted and CP.mute or CP.volume, muted and P.danger or mix(P.dim, P.text, 0.6),
                muted and 'Muted: click to hear the game\'s music' or 'Mute the game\'s music', 0.85) then
                C.toggle_mute()
                C.save()
            end
            bar_end = mx - S(11) - S(12)
        end

        -- the song's controls first on the first line (small), then its name, as far as the shuffle
        local tx = x + S(13)
        local mode_left = bx - size / 2
        local small = S(22)
        local dim = mix(P.dim, P.text, 0.6)
        bx = tx + small / 2 - S(4)
        if bare_button(dl, '##vr_prev', bx, row1, small, CP.prev, dim, 'The song before', 0.8) then C.step(-1) end
        bx = bx + small + S(1)
        local paused = C.PL.paused ~= nil
        if on and paused then
            if bare_button(dl, '##vr_resume', bx, row1, small, CP.play, P.ok, 'Go on', 1.05) then C.resume() end
        elseif on then
            if bare_button(dl, '##vr_pause', bx, row1, small, CP.pause, P.cyan, 'Pause', 1.05) then C.pause() end
        else
            if bare_button(dl, '##vr_play', bx, row1, small, CP.play, P.ok, 'Play ' .. C.title(r.song), 1.05) then C.play(r.song, r.list) end
        end
        bx = bx + small + S(1)
        if bare_button(dl, '##vr_next', bx, row1, small, CP.next, dim, 'Next song', 0.8) then C.step(1) end
        bx = bx + small + S(1)
        if bare_button(dl, '##vr_stop', bx, row1, small, CP.stop, on and dim or P.faint, on and 'Stop: back to the music of the place' or nil, 0.75) and on then C.stop() end
        -- (a hairline between the controls and the name)
        local div = bx + small / 2 + S(4)
        dl:AddLine({ div, row1 - S(8) }, { div, row1 + S(8) }, u32(P.line), 1)
        local title = song ~= nil and C.song_name(song) or (E.zone and 'Nothing known to be playing' or 'Known from your next zone')
        local tf, ts = title_font()
        local nx = div + S(10)
        U.text_mid(dl, nx, row1, U.fit(title, tf, ts, mode_left - S(10) - nx), P.text, tf, ts)
        seek_bar(dl, tx, row2, bar_end - tx)
        return full
    end

    ---------------------------------------------------------------------------
    -- Songs
    ---------------------------------------------------------------------------

    local L = { songs = nil, songs_key = nil, zones = nil, zones_key = nil, swaps = nil, swaps_key = nil }

    -- a song's row. opts: prefix (of its buttons' names), click(id), on(id) (marked), preview (a button before it plays it)
    local function song_row(id, opts)
        local s = SONGS[id]
        return { units = 28, draw = function (dl, x, y, w, h)
            local bh = h - S(2)
            local mid = y + bh / 2
            local playing = opts.on(id)
            local left, star_w = opts.preview and S(32) or 0, S(24)
            local list_w = opts.lists == false and 0 or S(20)
            -- the row itself, between the button before it and the buttons after it
            imgui.SetCursorScreenPos({ x + left, y })
            local pressed, _, hv = U.hit('##' .. opts.prefix .. id, w - left - star_w - list_w, bh, S(7))
            dl:AddRectFilled({ x, y }, { x + w, y + bh }, u32(P.card, 0.45 + 0.35 * hv), S(7))
            if playing then
                marked(dl, x, y, w, bh, 0.2)
            end
            local tx = x + S(32)
            if opts.preview then
                imgui.SetCursorScreenPos({ x + S(3), y + S(2) })
                local heard = E.preview == id or E.preview_wanted == id
                local tapped, over, phv = U.hit('##' .. opts.prefix .. 'p' .. id, S(26), bh - S(4), S(7))
                G.icon(dl, x + S(16), mid, heard and CP.stop or CP.play, heard and P.cyan or mix(P.dim, P.text, phv), T.tiny)
                if over then G.tip(heard and 'Stop listening' or 'Listen') end
                if tapped then E.set_preview(not heard and id or nil) end
            elseif playing then
                bars(dl, x + S(17), mid, S(12), imgui.GetTime(), P.cyan)
            else
                G.icon(dl, x + S(17), mid, hv > 0.3 and CP.play or CP.music, mix(P.faint, P.text, hv), T.tiny)
            end
            -- from the right: the star, the length, the number
            imgui.SetCursorScreenPos({ x + w - star_w, y })
            local loved = cfg.favs[id] == true
            local starred, sover, shv = U.hit('##' .. opts.prefix .. 's' .. id, star_w, bh, S(7))
            G.icon(dl, x + w - S(14), mid, CP.star, loved and GOLD or mix(playing and P.dim or P.line, GOLD, shv), T.tiny + 1)
            if sover then G.tip(loved and 'Drop from favourites' or 'Add to favourites') end
            if starred then C.favourite(id) end
            if list_w > 0 then
                -- (the playlists: in a playlist's own list the button takes the song out of it)
                local bx0 = x + w - star_w - list_w
                imgui.SetCursorScreenPos({ bx0, y })
                local tapped, lover, lhv = U.hit('##' .. opts.prefix .. 'l' .. id, list_w, bh, S(7))
                local inside = opts.playlist ~= nil
                local used = false
                for _, p in ipairs(E.playlists()) do if E.pl_has(p.id, id) then used = true end end
                local open = st.dd ~= nil and st.dd.key == '##vr_pd' .. id
                local tint = (inside and mix(playing and P.dim or P.line, P.danger, lhv)) or (used and P.accent2 or mix(playing and P.dim or P.line, P.accent2, math.max(lhv, open and 1 or 0)))
                G.icon(dl, bx0 + list_w / 2, mid, inside and CP.circle_minus or CP.circle_plus, tint, T.tiny + 1)
                if lover and not open then G.tip(inside and 'Take it out of this playlist' or 'Add to a playlist') end
                if tapped then
                    if inside then C.pl_toggle(opts.playlist, id)
                    else
                        V.open_dd('playlist', '##vr_pd' .. id, id, function (v)
                            if v.new then C.pl_new(v.new, id) else C.pl_toggle(v.id, id) end
                        end, bx0, y, list_w, bh, SONGS[id][1])
                    end
                end
            end
            local right = x + w - star_w - list_w - S(6)
            local length = time_text(s[3])
            U.text_mid(dl, right - U.measure(length, F.text, T.tiny), mid, length, P.dim, F.text, T.tiny)
            right = right - S(40)
            local number = id < 1024 and tostring(id) or ''
            U.text_mid(dl, right - U.measure(number, F.text, T.tiny), mid, number, P.faint, F.text, T.tiny)
            right = right - S(34)
            if w > S(560) then
                local g = C.kind_name(id) or ''
                U.text_mid(dl, right - U.measure(g, F.text, T.tiny), mid, g, P.faint, F.text, T.tiny)
                right = right - S(150)
            end
            U.text_mid(dl, tx, mid, U.fit(s[1], playing and F.semi or F.text, T.small, right - tx), playing and P.text or mix(P.dim, P.text, 0.6 + 0.4 * hv),
                playing and F.semi or F.text, T.small)
            if pressed then opts.click(id) end
        end }
    end

    -- the songs of a group ('all', 'favs', 'recent', songs.lua's or a Pivot folder) that match what is typed: by title, a folder's by file
    local function songs_of(group, text)
        local out = {}
        local from = group == 'all' and E.all_songs() or group == 'favs' and E.favourites() or group == 'recent' and E.recent() or E.group_songs(group)
        for _, id in ipairs(from) do
            local s = SONGS[id]
            if text == '' or s[1]:lower():find(text, 1, true) or tostring(id) == text then out[#out + 1] = id end
        end
        -- (a playlist's songs stay in the order it has them, the last played the latest first)
        if group == 'recent' or group:sub(1, 3) == 'pl:' then return out end
        table.sort(out, function (a, b)
            local ta, tb = SONGS[a][1]:lower(), SONGS[b][1]:lower()
            if ta ~= tb then return ta < tb end
            return a < b
        end)
        return out
    end

    local counts, counts_rev = nil, nil
    local function group_counts()
        if counts == nil or counts_rev ~= C.rev then
            counts, counts_rev = { all = #E.all_songs(), favs = #E.favourites(), recent = #E.recent() }, C.rev
            for _, s in pairs(SONGS) do
                counts[s[2]] = (counts[s[2]] or 0) + 1
            end
        end
        return counts
    end

    local function rail_row(g, count)
        return { units = g.heading and 26 or 24, draw = function (dl, x, y, w, h)
            if g.indent then x, w = x + S(10), w - S(10) end
            if g.heading then y, h = y + S(2), h - S(2) end
            local rh = h - S(2)
            imgui.SetCursorScreenPos({ x, y })
            local pressed, over, hv = U.hit('##vr_g_' .. g.id, w, rh, S(7))
            local on = cfg.group == g.id
            if on then
                marked(dl, x, y, w, rh, 0.22)
            elseif hv > 0.01 then
                dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.text, 0.06 * hv), S(7))
            end
            local tint = g.id == 'favs' and GOLD or (on and P.cyan or (g.heading and P.accent2 or P.dim))
            G.icon(dl, x + S(14), y + rh / 2, g.icon, tint, T.tiny)
            local label = tostring(count)
            local lw = U.measure(label, F.semi, T.tiny)
            U.text_mid(dl, x + w - lw - S(8), y + rh / 2, label, P.faint, F.semi, T.tiny)
            local font = (on or g.heading) and F.semi or F.text
            local name = U.fit(g.name, font, T.small, w - lw - S(40))
            local color = on and P.text or (g.heading and mix(P.accent2, P.text, 0.35 + 0.4 * hv) or mix(P.dim, P.text, hv))
            U.text_mid(dl, x + S(26), y + rh / 2, name, color, font, T.small)
            if over and name ~= g.name then G.tip(g.name) end
            if pressed and not on then
                cfg.group = g.id
                st.songs_top = true
                C.save()
            end
        end }
    end
    -- the playlists: a heading, then each as a branch that opens on its songs
    local function pl_heading()
        return { units = 22, draw = function (dl, x, y, w, h)
            G.icon(dl, x + S(14), y + h / 2 + S(1), CP.ordered, P.accent2, T.tiny)
            U.text_mid(dl, x + S(26), y + h / 2 + S(1), 'PLAYLISTS', P.accent2, F.disp, T.small)
            local n = tostring(#E.playlists())
            U.text_mid(dl, x + w - U.measure(n, F.semi, T.tiny) - S(8), y + h / 2 + S(1), n, P.faint, F.semi, T.tiny)
        end }
    end
    local function pl_empty()
        return { units = 20, draw = function (dl, x, y, w, h)
            U.text_mid(dl, x + S(14), y + h / 2, U.fit('None yet: use the + beside a song', F.text, T.tiny, w - S(20)), P.faint, F.text, T.tiny)
        end }
    end
    local function pl_row(p)
        return { units = 24, draw = function (dl, x, y, w, h)
            local rh = h - S(2)
            local group = 'pl:' .. p.id
            local on = cfg.group == group
            local heard = cfg.radio.on and cfg.enabled and cfg.radio.list == p.id
            local count = #E.pl_songs(p.id)
            local open = cfg.pl_open[p.id] == true
            local play_w, chev_w = S(24), S(22)
            if on then
                marked(dl, x, y, w, rh, 0.22)
            end
            -- the branch: a click opens and closes it
            imgui.SetCursorScreenPos({ x, y })
            local toggled, _, chv = U.hit('##vr_plc' .. p.id, chev_w, rh, S(7))
            G.icon(dl, x + S(12), y + rh / 2, open and CP.chev_down or CP.chev_right, mix(P.faint, P.text, chv), T.tiny * 0.8)
            if toggled then C.pl_open(p.id, not open) end
            -- the playlist: its songs on the right
            imgui.SetCursorScreenPos({ x + chev_w, y })
            local picked, over, hv = U.hit('##vr_plg' .. p.id, w - chev_w - play_w, rh, S(7))
            if hv > 0.01 and not on then dl:AddRectFilled({ x + chev_w, y }, { x + w - play_w, y + rh }, u32(P.text, 0.06 * hv), S(7)) end
            local label = tostring(count)
            local lw = U.measure(label, F.semi, T.tiny)
            U.text_mid(dl, x + w - play_w - lw - S(4), y + rh / 2, label, P.faint, F.semi, T.tiny)
            local font = (on or heard) and F.semi or F.text
            local name = U.fit(p.name, font, T.small, w - chev_w - play_w - lw - S(14))
            U.text_mid(dl, x + chev_w + S(4), y + rh / 2, name, heard and P.cyan or (on and P.text or mix(P.dim, P.text, hv)), font, T.small)
            if over and name ~= p.name then G.tip(p.name) end
            if picked and not on then
                cfg.group = group
                st.songs_top = true
                C.save()
            end
            -- play it
            imgui.SetCursorScreenPos({ x + w - play_w, y })
            local played, pover, phv = U.hit('##vr_plp' .. p.id, play_w, rh, S(7))
            G.icon(dl, x + w - play_w / 2, y + rh / 2, CP.play, count == 0 and P.line or (heard and P.cyan or mix(P.faint, P.ok, phv)), T.tiny)
            if pover then G.tip(count == 0 and 'Empty' or 'Play the playlist') end
            if played and count > 0 then C.pl_play(p.id) end
        end }
    end
    local function pl_track(p, id)
        return { units = 21, draw = function (dl, x, y, w, h)
            local rh = h - S(1)
            local heard = cfg.radio.on and cfg.enabled and cfg.radio.song == id and cfg.radio.list == p.id
            imgui.SetCursorScreenPos({ x + S(20), y })
            local pressed, over, hv = U.hit('##vr_plt' .. p.id .. '_' .. id, w - S(20), rh, S(6))
            if hv > 0.01 then dl:AddRectFilled({ x + S(20), y }, { x + w, y + rh }, u32(P.text, 0.06 * hv), S(6)) end
            -- (a line down the branch)
            dl:AddLine({ x + S(12), y }, { x + S(12), y + h }, u32(P.line), 1)
            if heard then bars(dl, x + S(30), y + rh / 2, S(10), imgui.GetTime(), P.cyan)
            else G.icon(dl, x + S(30), y + rh / 2, CP.music, mix(P.line, P.dim, hv), T.tiny * 0.85) end
            local name = U.fit(C.song_name(id), heard and F.semi or F.text, T.tiny, w - S(48))
            U.text_mid(dl, x + S(41), y + rh / 2, name, heard and P.text or mix(P.dim, P.text, 0.5 + 0.5 * hv), heard and F.semi or F.text, T.tiny)
            if over and name ~= C.song_name(id) then G.tip(C.song_name(id)) end
            if pressed then C.pl_play(p.id, id) end
        end }
    end
    local function pl_none()
        return { units = 20, draw = function (dl, x, y, w, h)
            dl:AddLine({ x + S(12), y }, { x + S(12), y + h }, u32(P.line), 1)
            U.text_mid(dl, x + S(24), y + h / 2, 'Nothing in it yet', P.faint, F.text, T.tiny)
        end }
    end
    local function rail_line()
        return { units = 7, draw = function (dl, x, y, w, h)
            dl:AddLine({ x + S(8), y + S(3) }, { x + w - S(8), y + S(3) }, u32(P.line), 1)
        end }
    end

    -- a playlist's panel above its songs: the name and size, Play, and Delete (a second click, within a few seconds, sure)
    local function pl_header(p)
        return { units = 46, draw = function (dl, x, y, w, h)
            local rh = h - S(6)
            U.panel(dl, x, y, w, rh, P.glass, 0.9, S(9), P.line)
            local songs = E.pl_songs(p.id)
            local total = 0
            for _, id in ipairs(songs) do total = total + (SONGS[id][3] or 0) end
            local line = #songs .. (#songs == 1 and ' song' or ' songs') .. (total > 0 and ('  ·  ' .. time_text(total)) or '')
            local mid = y + rh / 2
            local sure = st.pl_sure ~= nil and st.pl_sure.id == p.id and U.clock() - st.pl_sure.at < 4
            if st.pl_sure ~= nil and not sure then st.pl_sure = nil end
            -- (Delete keeps its width while it asks)
            local dw, pw = G.button_w('Delete', CP.trash), G.button_w('Play', CP.play)
            local rx = x + w - S(8) - dw
            local room = rx - S(6) - pw - S(10) - (x + S(12))
            U.text_mid(dl, x + S(12), mid - S(7), U.fit(p.name, F.semi, T.body, room), P.text, F.semi, T.body)
            U.text_mid(dl, x + S(12), mid + S(9), line, P.faint, F.text, T.tiny)
            if G.button(dl, '##vr_pldel', rx, mid, sure and 'Sure?' or 'Delete', CP.trash, sure and 'solid' or 'ghost', P.danger, true, nil, dw) then
                if sure then
                    st.pl_sure = nil
                    C.pl_delete(p.id)
                else
                    st.pl_sure = { id = p.id, at = U.clock() }
                end
            end
            if sure then G.tip('Click again to delete the playlist (the songs stay)') end
            if G.button(dl, '##vr_plplay', rx - S(6) - pw, mid, 'Play', CP.play, 'solid', P.accent, true, nil, pw) and #songs > 0 then C.pl_play(p.id) end
        end }
    end

    local function songs_page(dl, x, y, w, h)
        local rail = S(190)
        -- (a folder that has gone: all the songs)
        if L.group_rev ~= C.rev then
            L.group_rev = C.rev
            local known = cfg.group == 'all' or cfg.group == 'favs' or cfg.group == 'recent' or (cfg.group:sub(1, 3) == 'pl:' and E.pl(cfg.group:sub(4)) ~= nil)
            for _, g in ipairs(C.groups()) do if g.id == cfg.group then known = true end end
            if not known then cfg.group = 'all' end
            local n = group_counts()
            local rows = { rail_row({ id = 'all', name = 'All songs', icon = CP.music }, n.all), rail_row({ id = 'favs', name = 'Favourites', icon = CP.star }, n.favs),
                rail_row({ id = 'recent', name = 'Last Played', icon = CP.history }, n.recent), rail_line() }
            -- (the playlists, under those)
            rows[#rows + 1] = pl_heading()
            if #E.playlists() == 0 then rows[#rows + 1] = pl_empty() end
            for _, p in ipairs(E.playlists()) do
                rows[#rows + 1] = pl_row(p)
                if cfg.pl_open[p.id] then
                    local songs = E.pl_songs(p.id)
                    for _, id in ipairs(songs) do rows[#rows + 1] = pl_track(p, id) end
                    if #songs == 0 then rows[#rows + 1] = pl_none() end
                end
            end
            rows[#rows + 1] = rail_line()
            for _, g in ipairs(C.GROUPS) do rows[#rows + 1] = rail_row({ id = g.id, name = g.name, icon = CP.list }, n[g.id] or 0) end
            if #C.K.list > 0 then rows[#rows + 1] = rail_line() end
            for i, g in ipairs(C.K.list) do
                if i > 1 then rows[#rows + 1] = rail_line() end
                -- the folder: a heading that lists all its songs, its parts under it
                rows[#rows + 1] = rail_row({ id = g.id, name = g.album, icon = CP.folder, heading = true }, g.count)
                for _, sub in ipairs(g.subs or {}) do
                    -- (a custom folder's own songs are the heading's: its folders under it are listed)
                    if not sub.root then rows[#rows + 1] = rail_row({ id = sub.id, name = sub.name, icon = CP.list, indent = true }, sub.count) end
                end
            end
            L.rail = rows
        end
        list('##vr_rail', x, y, rail, h, L.rail)

        local lx, lw = x + rail + S(10), w - rail - S(10)
        if search(dl, '##vr_search', 'Search songs by title or number', st.query.songs, lx, y, lw) then st.songs_top = true end
        local text = words(st.query.songs)
        local key = cfg.group .. '|' .. text .. '|' .. ((cfg.group == 'favs' or cfg.group == 'recent' or cfg.group:sub(1, 6) == 'pivot:' or cfg.group:sub(1, 7) == 'custom:' or cfg.group:sub(1, 3) == 'pl:') and C.rev or 0)
        if L.songs_key ~= key then
            local rows = {}
            local pl = cfg.group:sub(1, 3) == 'pl:' and E.pl(cfg.group:sub(4)) or nil
            if pl then rows[1] = pl_header(pl) end
            local found = songs_of(cfg.group, text)
            local heard = function (n2) return cfg.radio.on and cfg.enabled and cfg.radio.song == n2 end
            for _, id in ipairs(found) do
                if pl then
                    rows[#rows + 1] = song_row(id, { prefix = 'vr_pl', playlist = pl.id, click = function (n2) C.pl_play(pl.id, n2) end, on = heard })
                else
                    rows[#rows + 1] = song_row(id, { prefix = 'vr_so', click = function (n2) C.play(n2) end, on = heard })
                end
            end
            if #found == 0 then
                local why = 'No song matches'
                if text == '' and cfg.group == 'favs' then why = 'Star a song and it is kept here'
                elseif text == '' and cfg.group == 'recent' then why = 'The last ' .. E.RECENT .. ' songs you play are kept here'
                elseif text == '' and pl then why = 'Nothing in it yet: add songs with the + beside any song' end
                rows[#rows + 1] = nothing(why)
            end
            L.songs, L.songs_key = rows, key
        end
        list('##vr_songs', lx, y + S(30), lw, h - S(30), L.songs, st.songs_top)
        st.songs_top = nil
    end

    ---------------------------------------------------------------------------
    -- Custom: your own folders of music, as a tree (custom.lua)
    ---------------------------------------------------------------------------

    local CUSTOM = { rows = nil, key = nil }
    local function bytes_text(n)
        if n >= 1073741824 then return ('%.1f GB'):format(n / 1073741824) end
        return ('%d MB'):format(math.floor(n / 1048576 + 0.5))
    end

    -- a folder: its arrow opens it; the top one has its path and a Remove button
    local function tree_row(node, depth, top)
        return { units = top and 38 or 26, draw = function (dl, x, y, w, h)
            local ind = S(16) * depth
            local rh = h - S(2)
            local mid = y + rh / 2
            local open = C.CU.is_open(node.id)
            local bw = G.button_w('Remove', CP.trash)
            local right_w = top and (bw + S(14)) or 0
            imgui.SetCursorScreenPos({ x + ind, y })
            local pressed, over, hv = U.hit('##vr_cn_' .. node.id, w - ind - right_w, rh, S(8))
            if top then U.panel(dl, x, y, w, rh, P.glass, 0.9, S(8), P.line) end
            dl:AddRectFilled({ x + ind, y }, { x + w, y + rh }, u32(P.card, (top and 0.25 or 0.35) + 0.3 * hv), S(8))
            G.icon(dl, x + ind + S(12), mid, open and CP.chev_down or CP.chev_right, mix(P.faint, P.text, hv), T.tiny * 0.85)
            G.icon(dl, x + ind + S(29), mid, CP.folder, top and GOLD or P.accent2, top and T.small or T.tiny)
            local tx = x + ind + S(42)
            local count = node.count .. (node.count == 1 and ' song' or ' songs')
            local room = w - ind - S(42) - right_w - S(10)
            if top then
                U.text_mid(dl, tx, mid - S(7), U.fit(node.name, F.semi, T.small, room), P.text, F.semi, T.small)
                local sub = node.missing and ('Not found: ' .. node.path .. '  (Rescan once it\'s back)') or (count .. '  ·  ' .. node.path)
                U.text_mid(dl, tx, mid + S(7), U.fit(sub, F.text, T.tiny, room), node.missing and P.warn or P.faint, F.text, T.tiny)
                local sure = st.cu_sure ~= nil and st.cu_sure.id == node.id and U.clock() - st.cu_sure.at < 4
                if st.cu_sure ~= nil and st.cu_sure.id == node.id and not sure then st.cu_sure = nil end
                if G.button(dl, '##vr_cdel' .. node.id, x + w - S(7) - bw, mid, sure and 'Sure?' or 'Remove', CP.trash, sure and 'solid' or 'ghost', P.danger, true, nil, bw) then
                    if sure then
                        st.cu_sure = nil
                        C.CU.remove(node.f)
                    else
                        st.cu_sure = { id = node.id, at = U.clock() }
                    end
                end
                if sure then G.tip('Click again to take the folder out of VanaRadio (its files stay where they are)') end
            else
                U.text_mid(dl, tx, mid, U.fit(node.name, F.semi, T.small, room - S(90)), P.text, F.semi, T.small)
                U.text_mid(dl, x + w - S(12) - U.measure(count, F.text, T.tiny), mid, count, P.faint, F.text, T.tiny)
            end
            if over then G.tip(open and 'Close' or 'Open') end
            if pressed then C.CU.toggle_open(node.id) end
        end }
    end

    -- a song in the tree: a song's row, moved in under its folder
    local function tree_song(id, depth)
        local heard = function (n2) return cfg.radio.on and cfg.enabled and cfg.radio.song == n2 end
        local row = song_row(id, { prefix = 'vr_cu', preview = true, click = function (n2) C.play(n2) end, on = heard })
        local ind = S(16) * depth
        return { units = row.units, draw = function (dl, x, y, w, h) row.draw(dl, x + ind, y, w - ind, h) end }
    end

    local function custom_rows()
        local rows = {}
        local function add(node, depth)
            rows[#rows + 1] = tree_row(node, depth, depth == 0)
            if not C.CU.is_open(node.id) then return end
            for _, d in ipairs(node.dirs) do add(d, depth + 1) end
            for _, id in ipairs(node.songs) do rows[#rows + 1] = tree_song(id, depth + 1) end
            if depth == 0 and node.count == 0 then rows[#rows + 1] = nothing(node.missing and 'The folder isn\'t there' or 'No .mp3, .ogg, .wav or .bgw in it') end
        end
        for i, node in ipairs(C.CU.tree) do
            if i > 1 then rows[#rows + 1] = { units = 6, draw = function () end } end
            add(node, 0)
        end
        if #rows == 0 then
            rows[1] = { units = 170, draw = function (dl, x, y, w, h)
                G.icon(dl, x + w / 2, y + S(40), CP.folder, P.faint, T.h2 * 1.6)
                U.text_center(dl, x, y + S(84), w, 'Your own music', P.text, F.semi, T.h2)
                local ty = y + S(110)
                for _, line in ipairs(U.wrap('Add a folder of .mp3, .ogg, .wav, .flac or .m4a files, or the game\'s own .bgw. Its songs, and those of the folders in it, are listed here as a tree, and can be played, starred, put in playlists and chosen in the swaps like any of the game\'s.', F.text, T.small, math.min(w - S(40), S(560)))) do
                    U.text_center(dl, x, ty, w, line, P.dim, F.text, T.small)
                    ty = ty + S(19)
                end
            end }
        end
        return rows
    end

    local function custom_page(dl, x, y, w, h)
        local CU = C.CU
        if not CU.ok then
            list('##vr_custom', x, y, w, h, { nothing(CU.why or 'Songs of your own can\'t be played here') })
            return
        end
        -- the bar: Add Folder (Windows' dialog) and Rescan, the same size (a path typed in: /radio custom add <folder>)
        local cy = y + S(12)
        local add_w, re_w = G.button_w('Add Folder', CP.plus), G.button_w('Rescan', CP.rotate)
        if G.button(dl, '##vr_cadd', x, cy, 'Add Folder', CP.plus, 'solid', P.accent, true, nil, add_w) then C.add_folder() end
        if G.button(dl, '##vr_cre', x + add_w + S(6), cy, 'Rescan', CP.rotate, 'ghost', P.accent, true, nil, re_w) then
            CU.rescan()
            U.toast('ok', 'Looked again', 'Your folders\' songs are up to date', 3, 'circle-check')
        end
        -- Clear Cache, at the bar's end: the converted files of songs nothing uses (a swap, a playlist, the favourites)
        local songs = 0
        for _, node in ipairs(CU.tree) do songs = songs + node.count end
        local bytes, made, spare = CU.usage()
        if spare > 0 then
            local label = 'Clear Cache (' .. bytes_text(spare) .. ')'
            local cw = G.button_w(label, CP.trash)
            local sure = st.cu_clear ~= nil and U.clock() - st.cu_clear < 4
            if not sure then st.cu_clear = nil end
            local pressed, over = G.button(dl, '##vr_cclear', x + w - cw, cy, sure and 'Sure?' or label, CP.trash, sure and 'solid' or 'ghost', P.danger, true, nil, cw)
            if pressed then
                if sure then
                    st.cu_clear = nil
                    CU.clear()
                else
                    st.cu_clear = U.clock()
                end
            end
            if over then
                G.tip(sure and 'Click again to delete them' or 'This deletes BGW converted files that are not being used in a swap, playlist or your favourites.')
            end
        end
        -- the line under it: what there is, what's ready, and what's being made ready
        local info = #CU.tree .. (#CU.tree == 1 and ' folder' or ' folders') .. '  ·  ' .. songs .. (songs == 1 and ' song' or ' songs')
        if made > 0 then info = info .. '  ·  ' .. made .. ' ready to play (' .. bytes_text(bytes) .. ')' end
        local doing = CU.working_on()
        if doing then
            local _, share = CU.state(doing)
            info = info .. '  ·  getting ' .. C.title(doing) .. ' ready ' .. math.floor((share or 0) * 100) .. '%'
            if CU.waiting() > 1 then info = info .. ' (' .. (CU.waiting() - 1) .. ' more)' end
        end
        U.text_mid(dl, x + S(2), y + S(36), U.fit(info, F.text, T.tiny, w - S(4)), doing and P.cyan or P.dim, F.text, T.tiny)
        local key = C.rev
        if CUSTOM.key ~= key then
            CUSTOM.rows, CUSTOM.key = custom_rows(), key
        end
        local top = y + S(48)
        list('##vr_custom', x, top, w, y + h - top, CUSTOM.rows)
    end

    ---------------------------------------------------------------------------
    -- The dropdown: a song (or the server's) for a cell, or a place for a new row
    ---------------------------------------------------------------------------

    -- st.dd, while one is open: { kind = 'song' | 'where', key (its cell's), value, set(value), rect (its cell), query, open
    -- (the categories shown open), title }
    local function open_dd(kind, key, value, set, x, y, w, h, title)
        if st.dd and st.dd.key == key then
            V.close_dd()
            return
        end
        if st.dd and (E.preview ~= nil or E.preview_wanted ~= nil) then E.set_preview(nil) end
        local open = {}
        -- (the category of the song chosen now starts open)
        if kind == 'song' and type(value) == 'number' and SONGS[value] then open[SONGS[value][2]] = true end
        if kind == 'song' then open.swap_pls = true end -- (the playlists: a few, and easy to miss closed)
        if kind == 'where' then open.places, open.silent, open.zones = true, true, true end
        local sx, sy = G.drawn(x, y) -- (its box, where it is drawn)
        st.dd = { kind = kind, key = key, value = value, set = set, rect = { x = x, y = y, w = w, h = h, sx = sx, sy = sy }, query = { '' }, open = open,
            focus = 2, search = true, at = U.clock(), title = title, top = true, rev = 0 }
    end
    V.open_dd = open_dd
    function V.close_dd()
        if E.preview ~= nil or E.preview_wanted ~= nil then E.set_preview(nil) end
        st.dd = nil
    end

    -- A cell: its choice (or Server), and a click opens the dropdown under it
    local function cell(dl, key, x, y, w, h, value, set, title)
        imgui.SetCursorScreenPos({ x, y })
        local pressed, over, hv = U.hit(key, w, h, S(7))
        local mine = value ~= nil
        local open = st.dd ~= nil and st.dd.key == key
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mine and P.accent or P.well, mine and (0.14 + 0.1 * hv) or 0.85), S(7))
        local edge = open and P.cyan or (mine and P.accent or mix(P.line, P.accent, hv))
        dl:AddRect({ x, y }, { x + w, y + h }, u32(edge, open and 0.95 or (mine and 0.5 + 0.4 * hv or 0.9)), S(7), 15, 1)
        local cp = not mine and CP.server or (value == 0 and CP.mute or (value == E.MIX and CP.dice or (E.pl_of(value) and CP.ordered or CP.music)))
        G.icon(dl, x + S(11), y + h / 2, cp, mine and P.cyan or P.faint, T.tiny)
        local name = mine and C.choice_name(value) or 'Server'
        local font = mine and F.semi or F.text
        local shown = U.fit(name, font, T.tiny, w - S(38))
        U.text_mid(dl, x + S(21), y + h / 2, shown, mine and P.text or mix(P.faint, P.dim, hv), font, T.tiny)
        G.icon(dl, x + w - S(9), y + h / 2, CP.chev_down, mix(P.faint, P.text, math.max(hv, open and 1 or 0)), T.tiny * 0.7)
        if over and not open and shown ~= name then G.tip(name) end
        if pressed then open_dd('song', key, value, set, x, y, w, h, title) end
    end

    -- A setting's choice from a list: the same cell, the same dropdown window (options: { id, name })
    local function choice(dl, key, x, cy, w, options, value, set, title)
        local h = S(24)
        local y = cy - h / 2
        imgui.SetCursorScreenPos({ x, y })
        local pressed, _, hv = U.hit(key, w, h, S(7))
        local open = st.dd ~= nil and st.dd.key == key
        local name = '?'
        for _, o in ipairs(options) do if o.id == value then name = o.name end end
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(P.well, P.card_hi, 0.4 * hv)), S(7))
        dl:AddRect({ x, y }, { x + w, y + h }, u32(open and P.cyan or mix(P.line, P.accent, hv), open and 0.95 or 1), S(7), 15, 1)
        U.text_mid(dl, x + S(9), cy, U.fit(name, F.text, T.small, w - S(32)), P.text, F.text, T.small)
        G.icon(dl, x + w - S(12), cy, CP.chev_down, mix(P.faint, P.text, math.max(hv, open and 1 or 0)), T.tiny * 0.8)
        if pressed then
            open_dd('list', key, value, set, x, y, w, h, title)
            if st.dd ~= nil then st.dd.options = options end -- (none: the click shut the one that was open)
        end
    end

    ---------------------------------------------------------------------------
    -- Places: a zone, a kind of place, the silent ones, or every zone
    ---------------------------------------------------------------------------

    local KIND = { town = { CP.city, 'Town' }, field = { CP.field, 'Field' }, dungeon = { CP.dungeon, 'Dungeon' }, other = { CP.globe, 'Other' } }
    local PLACES = {
        all = { 'Every zone', 'Unless a closer row says otherwise', CP.globe },
        town = { 'Towns', 'Every town', CP.city }, field = { 'Fields', 'Every field', CP.field },
        dungeon = { 'Dungeons', 'Every dungeon', CP.dungeon }, other = { 'Everywhere else', 'Every other zone', CP.globe },
        ['silent:all'] = { 'Silent zones', 'Every zone the server has no music for', CP.mute },
        ['silent:town'] = { 'Silent towns', 'Towns the server has no music for', CP.mute },
        ['silent:field'] = { 'Silent fields', 'Fields the server has no music for', CP.mute },
        ['silent:dungeon'] = { 'Silent dungeons', 'Dungeons the server has no music for', CP.mute },
        ['silent:other'] = { 'Silent elsewhere', 'Other zones the server has no music for', CP.mute },
        mog = { 'Mog House', 'In your Mog House, in any zone', CP.house },
        fishing = { 'Fishing', 'While you fish, in any zone', CP.fish },
        dead = { 'Defeat', 'While you are knocked out, in any zone', CP.skull },
    }
    local SPECIAL_PLACES = { 'mog', 'fishing', 'dead' }
    local GROUP_PLACES = { 'all', 'town', 'field', 'dungeon', 'other' }
    local SILENT_PLACES = { 'silent:all', 'silent:town', 'silent:field', 'silent:dungeon', 'silent:other' }

    -- its name, what it covers, its icon
    local function place(where)
        if type(where) == 'number' then
            local kind = KIND[ZONES[where] and ZONES[where][1] or 'other']
            return C.zone_name(where), where == E.zone and 'The zone you are in' or kind[2], where == E.zone and CP.pin or kind[1]
        end
        local p = PLACES[where]
        if p then return p[1], p[2], p[3] end
        return tostring(where), '', CP.globe
    end
    V.place = place

    local function zone_order()
        if L.order == nil then
            L.order = {}
            for id in pairs(ZONES) do L.order[#L.order + 1] = id end
            table.sort(L.order, function (a, b)
                local na, nb = C.zone_name(a):lower(), C.zone_name(b):lower()
                if na ~= nb then return na < nb end
                return a < b
            end)
        end
        return L.order
    end

    -- the server's own song for a zone: as it said when you came in, for the one you are in
    local function server_song(zone)
        if zone == E.zone and E.base[0] ~= nil then return E.base[0] end
        local z = ZONES[zone]
        return z and z[3] or 0
    end

    ---------------------------------------------------------------------------
    -- Swaps: a row for each place, a song (or the server's) for each part of the day
    ---------------------------------------------------------------------------

    local COLS = { { 'day', 'Day', CP.sun }, { 'night', 'Night', CP.moon }, { 'solo', 'Battle', CP.swords }, { 'party', 'Party', CP.users }, { 'mount', 'Mount', CP.horse } }
    local RANK = { all = 1, town = 2, field = 2, dungeon = 2, other = 2 }
    local function rank(where)
        if E.is_special(where) then return 0 end
        if type(where) == 'number' then return 4 end
        if tostring(where):sub(1, 7) == 'silent:' then return 3 end
        return RANK[where] or 2
    end

    -- the table's columns: the place, five cells, and the button that takes the row out
    local function columns(w)
        local place_w = math.max(S(158), math.floor(w * 0.24))
        local del_w, gap = S(22), S(4)
        local cw = (w - place_w - del_w - gap * 6) / 5
        return place_w, cw, gap, del_w
    end

    local function swap_row(r)
        return { units = 36, draw = function (dl, x, y, w, h)
            local rh = h - S(3)
            local place_w, cw, gap = columns(w)
            local name, sub, icon = place(r.where)
            local flash = st.flash == r.where and math.max(0, 1 - (U.clock() - (st.flash_at or 0)) / 1.6) or 0
            dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.card, 0.55), S(8))
            dl:AddRect({ x, y }, { x + w, y + rh }, u32(flash > 0 and P.cyan or P.line, flash > 0 and flash or 0.6), S(8), 15, flash > 0 and S(1.5) or 1)
            -- (a click changes the place)
            local pkey = '##vr_p' .. tostring(r.where)
            imgui.SetCursorScreenPos({ x + S(4), y + S(3) })
            local pressed, over, phv = U.hit(pkey, place_w - S(4), rh - S(6), S(7))
            local open = st.dd ~= nil and st.dd.key == pkey
            if open or phv > 0.01 then
                dl:AddRectFilled({ x + S(4), y + S(3) }, { x + place_w, y + rh - S(3) }, u32(P.text, open and 0.08 or 0.05 * phv), S(7))
            end
            G.icon(dl, x + S(16), y + rh / 2, icon, r.where == E.zone and P.cyan or P.accent2, T.tiny + 1)
            -- (the name and what it covers, centred on the row together)
            U.text_mid(dl, x + S(29), y + rh / 2 - S(6), U.fit(name, F.semi, T.small, place_w - S(46)), P.text, F.semi, T.small)
            U.text_mid(dl, x + S(29), y + rh / 2 + S(7), U.fit(sub, F.text, T.tiny, place_w - S(46)), P.faint, F.text, T.tiny)
            G.icon(dl, x + place_w - S(9), y + rh / 2, CP.chev_down, mix(P.faint, P.text, math.max(phv, open and 1 or 0)), T.tiny * 0.7)
            if over and not open then G.tip('Change the place') end
            if pressed then
                open_dd('where', pkey, r.where, function (where) C.move_row(r, where) end, x + S(4), y + S(3), place_w - S(4), rh - S(6))
            end
            local cx = x + place_w + gap
            if E.is_special(r.where) then
                -- (one song, across the columns)
                cell(dl, '##vr_c' .. tostring(r.where) .. 'song', cx, y + S(4.5), cw * 5 + gap * 4, rh - S(9), r.song, function (v) r.song = v end, name)
            else
                for _, c in ipairs(COLS) do
                    local field = c[1]
                    cell(dl, '##vr_c' .. tostring(r.where) .. field, cx, y + S(4.5), cw, rh - S(9), r[field], function (v) r[field] = v end, name .. ': ' .. c[2])
                    cx = cx + cw + gap
                end
            end
            if bare_button(dl, '##vr_x' .. tostring(r.where), x + w - S(13), y + rh / 2, S(22), CP.xmark, P.dim, 'Take this row out', 0.85) then
                C.remove_row(r.where)
            end
        end }
    end

    local function swaps_page(dl, x, y, w, h)
        -- what the table does, and the button that adds a row
        local bw = G.button_w('Add swap', CP.plus)
        U.text_mid(dl, x + S(2), y + S(12), U.fit('The closest row wins: the zone, its silent kind, its kind, then every zone.', F.text, T.small, w - bw - S(14)),
            P.dim, F.text, T.small)
        if G.button(dl, '##vr_add', x + w - bw, y + S(12), 'Add swap', CP.plus, 'solid', P.accent, true, nil, bw) then
            -- (the zone you are in, at once; it has one already: a place to choose)
            if E.zone and E.row(E.zone) == nil then
                C.add_row(E.zone)
            else
                open_dd('where', '##vr_add', nil, function (where) C.add_row(where) end, x + w - bw, y, bw, S(24))
            end
        end
        -- the header
        local hy = y + S(39)
        local place_w, cw, gap = columns(w - S(12))
        U.text_mid(dl, x + S(10), hy, 'PLACE', P.faint, F.disp, T.tiny)
        local cx = x + place_w + gap
        for _, c in ipairs(COLS) do
            G.icon(dl, cx + S(11), hy, c[3], P.faint, T.tiny)
            U.text_mid(dl, cx + S(20), hy, c[2]:upper(), P.faint, F.disp, T.tiny)
            cx = cx + cw + gap
        end
        -- the rows: every zone, the kinds, the silent ones, then zones by name
        local key = C.rev .. '|' .. #(cfg.rows or {})
        if L.swaps_key ~= key then
            local list_rows = {}
            local sorted = {}
            for _, r in ipairs(cfg.rows or {}) do sorted[#sorted + 1] = r end
            table.sort(sorted, function (a, b)
                local ra, rb = rank(a.where), rank(b.where)
                if ra ~= rb then return ra < rb end
                local na, nb = place(a.where), place(b.where)
                return na:lower() < nb:lower()
            end)
            for _, r in ipairs(sorted) do list_rows[#list_rows + 1] = swap_row(r) end
            if #sorted == 0 then
                list_rows[1] = { units = 60, draw = function (rdl, rx, ry, rw, rh)
                    U.text_center(rdl, rx, ry + rh / 2, rw, 'No swaps yet. Add swap picks a zone, a kind of place, or every zone.', P.faint, F.text, T.small)
                end }
            end
            L.swaps, L.swaps_key = list_rows, key
        end
        list('##vr_swaps', x, hy + S(11), w, y + h - hy - S(11), L.swaps)
    end

    ---------------------------------------------------------------------------
    -- Settings
    ---------------------------------------------------------------------------

    -- VanaCam's rows: a name, then its control, 26 units apart
    local ROW, LBL = 26, 66
    local SET = {}
    local SETTINGS = { { units = 640 } } -- (as tall as what was last drawn in it)
    SETTINGS[1].draw = function (dl, x, y, w)
        local m, radio = cfg.mini, cfg.radio
        local gap = S(22)
        local col = (w - gap) / 2 - S(1)
        local lx, rx = x + S(2), x + S(2) + col + gap

        local function switch(tx, ty, key, label, value, set, keep)
            local on = G.switch(dl, key, tx, ty + S(ROW) / 2, label, value)
            if on ~= value then
                set(on)
                if keep then C.keep() else C.save() end
            end
            return ty + S(ROW)
        end
        local function label(tx, ty, text) U.text_mid(dl, tx, ty + S(ROW) / 2, text, mix(P.dim, P.text, 0.45), F.text, T.small) end
        local function lines(tx, ty, text, width, color)
            for _, line in ipairs(U.wrap(text, F.text, T.tiny, width)) do
                U.text(dl, tx, ty, line, color or P.faint, F.text, T.tiny)
                ty = ty + S(14)
            end
            return ty
        end

        -- left: what plays
        local ly = G.section(dl, lx, y, col, 'MUSIC', CP.music)
        ly = switch(lx, ly, '##vr_on', 'VanaRadio on', cfg.enabled, function (on) cfg.enabled = on end, true)
        ly = switch(lx, ly, '##vr_respect', 'Let the server\'s special songs through', cfg.respect, function (on) cfg.respect = on end, true)
        ly = lines(lx + S(38), ly, 'A battlefield\'s or an event\'s song is heard in place of your swaps, until it ends. The radio plays over it.', col - S(38))
        ly = G.section(dl, lx, ly + S(8), col, 'THE RADIO IS HEARD', CP.volume)
        ly = switch(lx, ly, '##vr_rb', 'In battle', radio.battle, function (on) radio.battle = on end, true)
        ly = switch(lx, ly, '##vr_re', 'Mounted, fishing, defeated, Mog House', radio.elsewhere, function (on) radio.elsewhere = on end, true)
        ly = G.section(dl, lx, ly + S(8), col, 'AFTER A SONG', CP.rotate)
        local names = mode_names()
        local mode, chips_end = G.chips(dl, '##vr_modes', lx, ly + S(ROW) / 2, col,
            { { 'repeat', names['repeat'] }, { 'next', names.next }, { 'shuffle', names.shuffle } }, radio.mode)
        if mode ~= nil then C.set_mode(mode) end
        ly = chips_end
        label(lx, ly, 'Played from')
        local from = { { id = 'all', name = 'All songs' }, { id = 'favs', name = 'Favourites' } }
        for _, g in ipairs(C.groups()) do from[#from + 1] = { id = g.id, name = g.name } end
        choice(dl, '##vr_fromd', lx + S(82), ly + S(ROW) / 2, col - S(82), from, radio.from, function (v) radio.from = v end, 'Played from')
        ly = G.section(dl, lx, ly + S(ROW + 8), col, 'GOOD TO KNOW', CP.info)
        for _, text in ipairs({
            'Only you hear it: nothing is sent to the server.',
            'The volume at the top is the game\'s own Music Volume (Config > Gameplay).',
            'Cutscenes keep their own music.',
            'Songs in Pivot folders are listed whether the folder is switched on or not.',
        }) do
            ly = lines(lx, ly + S(2), text, col, P.dim) + S(2)
        end

        -- right: the window
        local cx, cw = rx + S(LBL), col - S(LBL)
        local ry = G.section(dl, rx, y, col, 'WINDOW', CP.sliders)
        label(rx, ry, 'Theme')
        local themes = {}
        for _, th in ipairs(U.THEMES) do themes[#themes + 1] = { id = th.id, name = th.name } end
        choice(dl, '##vr_theme', cx, ry + S(ROW) / 2, cw, themes, cfg.theme, function (v)
            cfg.theme = v
            U.apply_theme(v)
        end, 'Theme')
        ry = ry + S(ROW)
        label(rx, ry, 'Size')
        local auto = cfg.scale == 0
        local auto_w = S(38) + U.measure('Auto', F.text, T.small)
        local v, moved, released = G.slider(dl, '##vr_scale', cx, ry + S(ROW) / 2, cw - auto_w - S(12), SET.scale or C.scale_now(), 60, 250, '%.0f%%')
        if moved then SET.scale = math.floor(v / 5 + 0.5) * 5 end
        if released and SET.scale then
            cfg.scale, SET.scale = SET.scale, nil
            C.save()
        end
        ry = switch(rx + col - auto_w, ry, '##vr_auto', 'Auto', auto, function (on) cfg.scale = on and 0 or C.scale_now() end)
        label(rx, ry, 'Opacity')
        v, moved, released = G.slider(dl, '##vr_opacity', cx, ry + S(ROW) / 2, cw, cfg.opacity, 40, 100, '%.0f%%')
        if moved then cfg.opacity = math.floor(v + 0.5) end
        if released then C.save() end
        -- the mini player
        ry = G.section(dl, rx, ry + S(ROW + 8), col, 'MINI PLAYER', CP.radio)
        -- as it will look, over a dark and a light half
        local ph = S(36)
        ry = ry + S(2)
        dl:AddRectFilled({ rx, ry }, { rx + col, ry + ph }, u32('#1B2230'), S(7))
        dl:AddRectFilledMultiColor({ rx + col * 0.5, ry + 1 }, { rx + col - S(4), ry + ph - 1 }, u32('#1B2230'), u32('#8FA0A8'), u32('#8FA0A8'), u32('#1B2230'))
        dl:AddRect({ rx, ry }, { rx + col, ry + ph }, u32(P.line), S(7), 15, 1)
        local sample = C.M.text()
        local sw2, sh2 = C.M.draw_text(nil, 0, 0, sample, 1)
        dl:PushClipRect({ rx + S(6), ry }, { rx + col - S(6), ry + ph }, true)
        local sx = (m.align == 'right' and sw2 < col - S(20)) and rx + col - S(10) - sw2 or rx + S(10)
        C.M.draw_text(dl, sx, ry + ph / 2 - sh2 / 2, sample, 1)
        dl:PopClipRect()
        ry = ry + ph + S(4)
        local third = col / 3
        switch(rx, ry, '##vr_mi', 'Icon', m.icon, function (on) m.icon = on end)
        switch(rx + third, ry, '##vr_mt', 'Timer', m.timer, function (on) m.timer = on end)
        ry = switch(rx + third * 2, ry, '##vr_ms', 'Shadow', m.shadow, function (on) m.shadow = on end)
        label(rx, ry, 'Align')
        local align = G.chips(dl, '##vr_ma', cx, ry + S(ROW) / 2, cw, { { 'left', 'Left' }, { 'right', 'Right' } }, m.align)
        if align ~= nil then
            C.M.set_align(align)
            C.save()
        end
        ry = ry + S(ROW)
        label(rx, ry, 'Font')
        choice(dl, '##vr_mf', cx, ry + S(ROW) / 2, cw, C.M.FONTS, m.font, function (f) m.font = f end, 'Font')
        ry = ry + S(ROW)
        label(rx, ry, 'Text size')
        v, moved, released = G.slider(dl, '##vr_msz', cx, ry + S(ROW) / 2, cw, m.size, 10, 40, '%.0f')
        if moved then m.size = math.floor(v + 0.5) end
        if released then C.save() end
        ry = ry + S(ROW)
        label(rx, ry, 'Colour')
        local cy = ry + S(ROW) / 2
        local dot = math.min(S(20), (cw - S(22)) / #C.M.COLORS)
        for i, color in ipairs(C.M.COLORS) do
            local dx = cx + dot * (i - 0.5)
            imgui.SetCursorScreenPos({ dx - dot / 2, cy - S(10) })
            local tapped, _, chv = U.hit('##vr_mc' .. i, dot, S(20), S(10))
            dl:AddCircleFilled({ dx, cy }, S(6) + S(1) * chv, u32(color), 24)
            if m.color == color then dl:AddCircle({ dx, cy }, S(8), u32(P.text), 28, S(1.5)) end
            if tapped then
                m.color = color
                C.save()
            end
        end
        -- any other: ImGui's own picker
        imgui.SetCursorScreenPos({ cx + dot * #C.M.COLORS + S(2), cy - S(9.5) })
        local rgb = U.rgba(m.color)
        local picked = { rgb[1], rgb[2], rgb[3] }
        imgui.PushStyleVar(11, { S(3), S(3) })
        local okc, changed = pcall(U.with_font, F.text, T.small, imgui.ColorEdit3, '##vr_mcolor', picked, 32 + 128) -- no inputs, no label
        imgui.PopStyleVar(1)
        if okc and changed then
            local function b(c) return math.floor(math.max(0, math.min(1, c)) * 255 + 0.5) end
            m.color = string.format('#%02X%02X%02X', b(picked[1]), b(picked[2]), b(picked[3]))
        end
        if imgui.IsItemDeactivatedAfterEdit and imgui.IsItemDeactivatedAfterEdit() then C.save() end
        ry = lines(rx, ry + S(ROW + 2), 'Minimize from the top of the window. Click it to open the window again; Shift + drag moves it.', col)

        -- right, at the end: VanaRadio's own updates
        ry = G.section(dl, rx, ry + S(8), col, 'UPDATES', CP.rotate)
        label(rx, ry, 'VanaRadio ' .. C.version)
        local busy = C.UP.busy()
        local uw = G.button_w('Check for updates', CP.rotate)
        if G.button(dl, '##vr_upd', rx + col - uw, ry + S(ROW) / 2, busy and 'Looking...' or 'Check for updates', CP.rotate, 'ghost', P.accent, true, nil, uw) and not busy then
            C.UP.check(true)
        end
        ry = ry + S(ROW)
        local line, kind = C.UP.status()
        local tone = kind == 'ok' and P.ok or (kind == 'warn' and P.warn or (kind == 'busy' and P.cyan or P.faint))
        ry = lines(rx, ry + S(2), line, col, tone)
        local upd = C.update.data
        local on = G.switch(dl, '##vr_upauto', rx, ry + S(ROW) / 2, 'Update itself when the game starts', upd.on ~= false)
        if on ~= (upd.on ~= false) then
            upd.on = on
            C.update:save()
        end
        ry = ry + S(ROW)
        SETTINGS[1].units = (math.max(ly, ry) - y) / S(1)
    end
    local function settings_page(dl, x, y, w, h) list('##vr_settings', x, y, w, h, SETTINGS) end

    ---------------------------------------------------------------------------
    -- The dropdown's window: over everything, under the cell it belongs to
    ---------------------------------------------------------------------------

    local function choose(value)
        local d = st.dd
        if d == nil then return end
        V.close_dd()
        d.set(value)
        C.keep()
    end

    -- a heading: a category, opened and closed by a click (always open while searching)
    local function dd_heading(d, id, name, count, icon, searching)
        return { units = 25, draw = function (dl, x, y, w, h)
            local rh = h - S(2)
            local open = searching or d.open[id]
            imgui.SetCursorScreenPos({ x, y })
            local pressed, _, hv = U.hit('##vr_ddh' .. id, w, rh, S(7))
            if hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.text, 0.05 * hv), S(7)) end
            G.icon(dl, x + S(10), y + rh / 2, open and CP.chev_down or CP.chev_right, P.faint, T.tiny * 0.8)
            G.icon(dl, x + S(25), y + rh / 2, icon, P.accent2, T.tiny)
            U.text_mid(dl, x + S(38), y + rh / 2, U.fit(name, F.semi, T.small, w - S(78)), mix(P.accent2, P.text, 0.3 + 0.4 * hv), F.semi, T.small)
            local label = tostring(count)
            U.text_mid(dl, x + w - S(10) - U.measure(label, F.semi, T.tiny), y + rh / 2, label, P.faint, F.semi, T.tiny)
            if pressed and not searching then
                d.open[id] = not d.open[id] or nil
                d.rev = d.rev + 1
            end
        end }
    end

    -- an option that isn't a song (the server's, silence, a surprise), or a place
    local function dd_option(d, key, value, name, sub, icon, chosen, extra)
        return { units = 34, draw = function (dl, x, y, w, h)
            local rh = h - S(2)
            imgui.SetCursorScreenPos({ x, y })
            local pressed, _, hv = U.hit('##vr_ddo' .. key, w, rh, S(7))
            if chosen then dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.accent, 0.2), S(7))
            elseif hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.text, 0.06 * hv), S(7)) end
            G.icon(dl, x + S(16), y + rh / 2, icon, chosen and P.cyan or P.accent2, T.small)
            U.text_mid(dl, x + S(30), y + rh / 2 - S(6), U.fit(name, F.semi, T.small, w - S(80)), P.text, F.semi, T.small)
            U.text_mid(dl, x + S(30), y + rh / 2 + S(7), U.fit(sub, F.text, T.tiny, w - S(80)), P.faint, F.text, T.tiny)
            if extra then
                U.text_mid(dl, x + w - S(10) - U.measure(extra, F.semi, T.tiny), y + rh / 2, extra, P.faint, F.semi, T.tiny)
            elseif chosen then
                G.icon(dl, x + w - S(16), y + rh / 2, CP.check, P.cyan, T.tiny)
            end
            if pressed then choose(value) end
        end }
    end

    -- a plain choice of a setting
    local function dd_plain(d, key, value, name)
        return { units = 25, draw = function (dl, x, y, w, h)
            local rh = h - S(2)
            local chosen = d.value == value
            imgui.SetCursorScreenPos({ x, y })
            local pressed, _, hv = U.hit('##vr_ddl' .. key, w, rh, S(7))
            if chosen then dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.accent, 0.2), S(7))
            elseif hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.text, 0.06 * hv), S(7)) end
            U.text_mid(dl, x + S(10), y + rh / 2, U.fit(name, chosen and F.semi or F.text, T.small, w - S(50)),
                chosen and P.text or mix(P.dim, P.text, 0.55 + 0.45 * hv), chosen and F.semi or F.text, T.small)
            if chosen then G.icon(dl, x + w - S(16), y + rh / 2, CP.check, P.cyan, T.tiny) end
            if pressed then choose(value) end
        end }
    end

    -- a song: a click chooses it, its play button lets it be heard first
    local function dd_song(d, id, indent)
        local s = SONGS[id]
        return { units = 25, draw = function (dl, x, y, w, h)
            local rh = h - S(2)
            local chosen = d.value == id
            local heard = E.preview == id or E.preview_wanted == id
            local pw = S(24)
            imgui.SetCursorScreenPos({ x, y })
            local pressed, _, hv = U.hit('##vr_dds' .. id, w - pw, rh, S(7))
            if chosen then dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.accent, 0.2), S(7))
            elseif hv > 0.01 then dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.text, 0.06 * hv), S(7)) end
            local tx = x + S(indent)
            if chosen then G.icon(dl, tx - S(10), y + rh / 2, CP.check, P.cyan, T.tiny * 0.85) end
            local length = time_text(s[3])
            local lw = U.measure(length, F.text, T.tiny)
            U.text_mid(dl, tx, y + rh / 2, U.fit(s[1], chosen and F.semi or F.text, T.small, w - S(indent) - pw - lw - S(20)),
                chosen and P.text or mix(P.dim, P.text, 0.55 + 0.45 * hv), chosen and F.semi or F.text, T.small)
            U.text_mid(dl, x + w - pw - S(6) - lw, y + rh / 2, length, P.faint, F.text, T.tiny)
            imgui.SetCursorScreenPos({ x + w - pw, y })
            local tapped, over, phv = U.hit('##vr_ddp' .. id, pw, rh, S(7))
            G.icon(dl, x + w - pw / 2, y + rh / 2, heard and CP.stop or CP.play, heard and P.cyan or mix(P.faint, P.text, phv), T.tiny)
            if over then G.tip(heard and 'Stop listening' or 'Listen first') end
            if tapped then E.set_preview(not heard and id or nil) end
            if pressed then choose(id) end
        end }
    end

    local function dd_rows(d)
        local text = words(d.query)
        local searching = text ~= ''
        local rows = {}
        local function matches(...)
            if not searching then return true end
            for _, v in ipairs({ ... }) do
                if tostring(v):lower():find(text, 1, true) then return true end
            end
            return false
        end
        if d.kind == 'song' then
            if matches('server', 'default') then
                rows[#rows + 1] = dd_option(d, 'server', nil, 'Server', 'The server\'s own music', CP.server, d.value == nil)
            end
            if matches('silence', 'none', 'mute') then
                rows[#rows + 1] = dd_option(d, 'silence', 0, 'Silence', 'No music', CP.mute, d.value == 0)
            end
            if matches('surprise', 'random', 'mix') then
                rows[#rows + 1] = dd_option(d, 'mix', E.MIX, 'Surprise me', 'A random favourite', CP.dice, d.value == E.MIX)
            end
            -- (a playlist: its songs shuffled, the next as one ends)
            local pls = {}
            for _, p in ipairs(E.playlists()) do
                if matches(p.name, 'playlist') then pls[#pls + 1] = p end
            end
            if #pls > 0 then
                rows[#rows + 1] = dd_heading(d, 'swap_pls', 'Playlists', #pls, CP.ordered, searching)
                if searching or d.open.swap_pls then
                    for _, p in ipairs(pls) do
                        local n = #E.pl_songs(p.id)
                        local value = 'pl:' .. p.id
                        rows[#rows + 1] = dd_option(d, value, value, p.name,
                            n == 0 and "Empty: the server's music until it has a song" or (n .. (n == 1 and ' song' or ' songs') .. ', shuffled: the next as one ends'),
                            CP.ordered, d.value == value)
                    end
                end
            end
            local cats = {}
            if #E.favourites() > 0 then cats[#cats + 1] = { id = 'favs', name = 'Favourites', icon = CP.star, songs = E.favourites() } end
            for _, g in ipairs(C.GROUPS) do cats[#cats + 1] = { id = g.id, name = g.name, icon = CP.list, songs = E.group_songs(g.id) } end
            for _, pack in ipairs(C.K.list) do
                for _, sub in ipairs(pack.subs or {}) do
                    cats[#cats + 1] = { id = sub.id, name = sub.root and pack.album or (pack.album .. '  ·  ' .. sub.name), icon = CP.folder, songs = E.group_songs(sub.id) }
                end
            end
            for _, cat in ipairs(cats) do
                local found = {}
                for _, id in ipairs(cat.songs) do
                    local song = SONGS[id]
                    if song and matches(song[1], id) then found[#found + 1] = id end
                end
                table.sort(found, function (a, b) return SONGS[a][1]:lower() < SONGS[b][1]:lower() end)
                if #found > 0 then
                    rows[#rows + 1] = dd_heading(d, cat.id, cat.name, #found, cat.icon, searching)
                    if searching or d.open[cat.id] then
                        for _, id in ipairs(found) do rows[#rows + 1] = dd_song(d, id, 28) end
                    end
                end
            end
        elseif d.kind == 'playlist' then
            local typed = (d.query[1] or ''):gsub('^%s+', ''):gsub('%s+$', '')
            local exact = false
            for _, p in ipairs(E.playlists()) do
                if p.name:lower() == typed:lower() then exact = true end
                if matches(p.name) then
                    local n = #E.pl_songs(p.id)
                    local has = E.pl_has(p.id, d.value)
                    rows[#rows + 1] = dd_option(d, p.id, { id = p.id }, p.name,
                        n .. (n == 1 and ' song' or ' songs') .. (has and '  ·  click to take it out' or ''), CP.ordered, has)
                end
            end
            if typed ~= '' and not exact then
                rows[#rows + 1] = dd_option(d, 'new', { new = typed }, 'New playlist "' .. typed .. '"', 'Make it, with this song in it', CP.plus, false)
            end
            if #rows == 0 then rows[1] = nothing('Type a name to start a playlist') end
        elseif d.kind == 'list' then
            for _, o in ipairs(d.options or {}) do
                if matches(o.name) then rows[#rows + 1] = dd_plain(d, tostring(o.id), o.id, o.name) end
            end
        else
            local function add(where)
                local name, sub, icon = place(where)
                if matches(name, sub) then
                    local chosen = d.value == where
                    rows[#rows + 1] = dd_option(d, tostring(where), where, name, sub, icon, chosen, (not chosen and E.row(where)) and 'Added' or nil)
                end
            end
            -- (the Mog House, fishing and defeat first, then the zone you are in)
            for _, where in ipairs(SPECIAL_PLACES) do add(where) end
            if E.zone then add(E.zone) end
            -- a group's heading; true when its places are to be listed (it's open, or a search is on)
            local function heading(id, name, icon, list_of)
                local n = 0
                for _, where in ipairs(list_of) do
                    local name2, sub2 = place(where)
                    if matches(name2, sub2) then n = n + 1 end
                end
                if n == 0 then return false end
                rows[#rows + 1] = dd_heading(d, id, name, n, icon, searching)
                return searching or d.open[id] == true
            end
            if heading('places', 'Kinds of place', CP.globe, GROUP_PLACES) then for _, where in ipairs(GROUP_PLACES) do add(where) end end
            if heading('silent', 'Where the server has no music', CP.mute, SILENT_PLACES) then for _, where in ipairs(SILENT_PLACES) do add(where) end end
            local zones = {}
            for _, zone in ipairs(zone_order()) do
                if zone ~= E.zone then zones[#zones + 1] = zone end
            end
            if heading('zones', 'Zones', CP.pin, zones) then for _, zone in ipairs(zones) do add(zone) end end
        end
        if #rows == 0 then rows[1] = nothing(d.kind == 'song' and 'No song matches' or (d.kind == 'list' and 'Nothing matches' or 'No place matches')) end
        return rows
    end

    function V.dropdown(t, dt)
        local d = st.dd
        if d == nil then return end
        if not st.open then
            V.close_dd()
            return
        end
        local sw, sh = vana.ui.screen()
        local r = d.rect
        local w = math.max(r.w, S((d.kind == 'where' and 290) or (d.kind == 'list' and 170) or (d.kind == 'playlist' and 270) or 340))
        local h = math.min(S(380), sh - S(40))
        if d.kind == 'playlist' then h = math.min(h, math.max(S(115), S(50) + #(d.rows or { 1, 2, 3 }) * S(34))) end
        if d.kind == 'list' then h = math.min(h, S(50) + #(d.options or {}) * S(25)) end
        -- (by where its box is drawn, and as big as it is drawn: G.drawn)
        local gw, gh, k = G.display()
        local x = math.max(S(8), math.min(gw - w * k - S(8), r.sx))
        local y = r.sy + (r.h + S(4)) * k
        if y + h * k > gh - S(8) then y = math.max(S(8), r.sy - (h + S(4)) * k) end
        local hovered = false -- the pointer is on the list
        imgui.SetNextWindowPos({ x, y }, U.ALWAYS)
        imgui.SetNextWindowSize({ w, h }, U.ALWAYS)
        if d.focus > 0 then
            imgui.SetNextWindowFocus()
            d.focus = d.focus - 1
        end
        U.set_window_alpha(C.alpha)
        U.push_theme()
        if imgui.Begin('##vanaradio_dd', nil, U.WINDOW_FLAGS + U.NO_SAVE) then
            local ok, err = pcall(function ()
                G.begun()
                hovered = imgui.IsWindowHovered(1 + 2 + 128) -- (the window and the list in it, with the search box held too)
                local dl = imgui.GetWindowDrawList()
                local mg = S(30)
                dl:PushClipRect({ x - mg, y - mg }, { x + w + mg, y + h + mg }, false)
                U.shadow(dl, x, y, w, h, S(10), 1.3)
                dl:PopClipRect()
                U.panel(dl, x, y, w, h, P.glass, 1, S(10), mix(P.accent, P.line, 0.35))
                imgui.SetCursorScreenPos({ x + S(7), y + S(7) })
                if d.search then
                    imgui.SetKeyboardFocusHere()
                    d.search = nil
                end
                local hint = d.kind == 'song' and 'Search songs' or (d.kind == 'list' and 'Search') or (d.kind == 'playlist' and 'Find a playlist, or name a new one') or 'Search zones and places'
                local changed, _, entered = G.field('##vr_dd_search', hint, d.query, w - S(14), T.small, 48)
                if entered and d.kind == 'playlist' then
                    -- (Enter: the playlist of that name, or a new one by it)
                    local typed = (d.query[1] or ''):gsub('^%s+', ''):gsub('%s+$', '')
                    if typed ~= '' then
                        local found = nil
                        for _, p in ipairs(E.playlists()) do if p.name:lower() == typed:lower() then found = p end end
                        choose(found and { id = found.id } or { new = typed })
                        return
                    end
                end
                if (d.query[1] or '') == '' then G.icon(dl, x + w - S(21), y + S(19), CP.search, P.faint, T.tiny) end
                if changed then d.top = true end
                local key = (d.query[1] or '') .. '|' .. d.rev .. '|' .. C.rev .. '|' .. tostring(E.preview)
                if d.rows_key ~= key then
                    d.rows, d.rows_key = dd_rows(d), key
                end
                list('##vr_dd_list', x + S(5), y + S(37), w - S(7), h - S(43), d.rows, d.top)
                d.top = nil
            end)
            if not ok then
                C.fail('dropdown', err)
                st.dd = nil
            end
        end
        imgui.End()
        U.pop_theme()
        U.set_window_alpha(1)
        -- closed by Escape, or a click away from it and its cell
        if st.dd == nil then return end
        if imgui.IsKeyPressed(U.KEY_ESCAPE) then
            V.close_dd()
            return
        end
        if (imgui.IsMouseClicked(0) or imgui.IsMouseClicked(1)) and U.clock() - d.at > 0.15 then
            local mx, my = imgui.GetMousePos()
            local function inside(bx, by, bw, bh) return mx >= bx and mx <= bx + bw and my >= by and my <= by + bh end
            if not hovered and not inside(r.x, r.y, r.w, r.h) then V.close_dd() end
        end
    end

    ---------------------------------------------------------------------------
    -- The pages
    ---------------------------------------------------------------------------

    local DRAW = { songs = songs_page, swaps = swaps_page, custom = custom_page }

    function V.body(dl, x, y, w, h, t, dt)
        -- (none of the tabs in the settings: any of them leads out)
        local now = nil
        if not st.settings_open then now = cfg.page end
        local page = G.tabs(dl, '##vr_page', x, y, w, S(26), C.PAGES, now)
        if page ~= now then
            cfg.page, st.settings_open = page, false
            C.save()
        end
        local draw = st.settings_open and settings_page or DRAW[cfg.page] or songs_page
        draw(dl, x, y + S(34), w, h - S(34))
    end

    return V
end
