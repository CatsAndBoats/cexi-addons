-- The window's pages: the header, what is playing, the songs, the swaps, the zones, the settings, and the song picker the
-- swaps and zones ask with.
return function (C)
    local imgui = vana.imgui
    local U, G, PAD, E, SONGS, ZONES = C.U, C.G, C.PAD, C.E, C.SONGS, C.ZONES
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32, mix, CP = U.S, U.u32, U.mix, G.CP
    local cfg, st = C.cfg, C.st

    local V = {}
    local GOLD = '#FFD166'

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
        return { units = 80, draw = function (dl, x, y, w, h) U.text_center(dl, x, y + h / 2, w, text, P.faint, F.text, T.small) end }
    end

    -- the search box, its glass at its end; true when what it holds changed
    local function search(dl, id, hint, buf, x, y, w)
        imgui.SetCursorScreenPos({ x, y })
        local changed = G.field(id, hint, buf, w, T.small, 48)
        if (buf[1] or '') == '' then G.icon(dl, x + w - S(18), y + S(13.5), CP.search, P.faint, T.small) end
        return changed
    end
    local function words(buf) return ((buf[1] or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')) end

    ---------------------------------------------------------------------------
    -- The header, and what is playing
    ---------------------------------------------------------------------------

    function V.header(dl, x, y, w, t)
        local h = S(62)
        U.aurora(dl, x, y, w, h + S(30), t, S(16))
        -- the logo, the title's letters and the buttons share a middle (the title's box has more room under its letters than
        -- over them, so it starts lower than a centred box would); the zone's name sits on the title's line
        local mid = y + S(32)
        G.icon(dl, x + S(38), mid, CP.radio, mix(P.accent, P.cyan, 0.5 + 0.5 * math.sin(t * 1.3)), T.h1)
        local tw = U.gradient_text(dl, x + S(60), mid - S(13.6), 'VanaRadio', P.text, mix(P.accent, P.text, 0.35), F.dispb, T.title)
        local where = E.zone and C.zone_name(E.zone) or ''
        if where ~= '' then
            G.icon(dl, x + S(60) + tw + S(22), y + h / 2 + S(3), CP.pin, P.dim, T.tiny)
            U.text_mid(dl, x + S(60) + tw + S(32), y + h / 2 + S(3), U.fit(where, F.text, T.small, w - tw - S(440)), P.dim, F.text, T.small)
        end
        local size = S(32)
        local ix, iy = x + w - S(22) - size, mid - size / 2
        if G.icon_button(dl, '##vr_close', ix, iy, size, CP.xmark, P.dim, 'Close (Esc)') then C.open(false) end
        ix = ix - size - S(6)
        if G.icon_button(dl, '##vr_min', ix, iy, size, CP.minimize, P.dim, 'Minimize to the song\'s name') then C.minimize() end
        ix = ix - size - S(6)
        if G.icon_button(dl, '##vr_power', ix, iy, size, CP.power, cfg.enabled and P.ok or P.danger,
            cfg.enabled and 'On: click for the server\'s own music' or 'Off: click for your choices', cfg.enabled) then
            C.enable(not cfg.enabled)
        end
        -- the game's Music Volume: the speaker mutes, the slider sets it
        local volume = C.volume()
        if volume ~= nil then
            local muted = volume == 0
            local sw = S(110)
            local sx = ix - S(22) - S(44) - sw
            local v, moved, released = U.slider(dl, '##vr_volume', sx, mid, sw, volume, 0, 100, '%.0f%%')
            if imgui.IsItemHovered() then G.tip('The game\'s Music Volume') end
            if moved then C.set_volume(v) end
            if released then C.save() end
            if G.icon_button(dl, '##vr_mute', sx - S(18) - size, iy, size, muted and CP.mute or CP.volume, muted and P.danger or P.dim,
                muted and 'Muted: click to hear the game\'s music' or 'Mute the game\'s music', muted) then
                C.toggle_mute()
                C.save()
            end
        end
        return h
    end

    local MODES = { ['repeat'] = { CP.rep, 'After a song: the same again', 'next' }, next = { CP.ordered, 'After a song: the next on the list', 'shuffle' },
        shuffle = { CP.shuffle, 'After a song: any other', 'repeat' } }

    -- the place in the song: the time, a bar to drag along, the length
    local SEEK = { drag = nil, share = nil, at = -1e9 }
    local function seek_bar(dl, x, cy, w)
        local at, length, movable = C.progress()
        local now = U.clock()
        -- (just let go of: the song takes a moment to start again there)
        if SEEK.share ~= nil then
            if now - SEEK.at > 2 or (at ~= nil and now - SEEK.at > 0.3 and math.abs(at / length - SEEK.share) < 0.02) then SEEK.share = nil end
        end
        if at == nil and SEEK.share ~= nil then at, length, movable = SEEK.share * SEEK.length, SEEK.length, false end
        local known = at ~= nil and length ~= nil and length > 0
        local share = known and at / length or 0
        if SEEK.share ~= nil then share = SEEK.share end
        local tw = S(46)
        local bx, bw = x + tw, w - tw * 2
        imgui.SetCursorScreenPos({ bx - S(6), cy - S(9) })
        local _, over, hv = U.hit('##vr_seek', bw + S(12), S(18))
        local held = imgui.IsItemActive() and known and movable
        if held then
            local mx = imgui.GetMousePos()
            SEEK.drag = math.max(0, math.min(1, (mx - bx) / bw))
            SEEK.length = length
        end
        if imgui.IsItemDeactivated() and SEEK.drag ~= nil then
            if C.seek(SEEK.drag) then SEEK.share, SEEK.at = SEEK.drag, now end
            SEEK.drag = nil
        end
        if held and SEEK.drag then share = SEEK.drag end
        share = math.max(0, math.min(1, share))
        local active = held or (hv > 0.02 and movable)
        local th = S(5) + (active and S(1) or 0)
        dl:AddRectFilled({ bx, cy - th / 2 }, { bx + bw, cy + th / 2 }, u32(P.well), th / 2)
        dl:AddRect({ bx, cy - th / 2 }, { bx + bw, cy + th / 2 }, u32(P.line), th / 2, 15, 1)
        if known then
            if share > 0 then
                dl:AddRectFilled({ bx, cy - th / 2 }, { bx + math.max(th, bw * share), cy + th / 2 }, u32(P.accent), th / 2)
            end
            local kr = S(5) + S(2) * (movable and hv or 0) + (held and S(1) or 0)
            if movable then
                dl:AddCircleFilled({ bx + bw * share, cy + 1 }, kr, u32(P.ink, 0.5), 24)
                dl:AddCircleFilled({ bx + bw * share, cy }, kr, u32(held and P.cyan or '#F4F6FB'), 24)
            end
            if over and movable and not held then
                local mx = imgui.GetMousePos()
                G.tip(C.time_text(math.max(0, math.min(1, (mx - bx) / bw)) * length))
            end
        end
        local left, right = known and C.time_text(share * length) or '-:--', known and C.time_text(length) or '-:--'
        U.text_mid(dl, bx - S(12) - U.measure(left, F.semi, T.tiny), cy, left, held and P.cyan or P.dim, F.semi, T.tiny)
        U.text_mid(dl, bx + bw + S(12), cy, right, P.dim, F.semi, T.tiny)
    end

    function V.now_bar(dl, x, y, w, t)
        local full = S(100)
        U.panel(dl, x, y, w, full, P.glass, 0.94, S(12), P.line)
        local h = S(74)
        local song, slot, why = C.now()
        local r = cfg.radio
        local on = r.on and cfg.enabled
        local heard = song ~= nil and song ~= 0
        local cx, cy = x + S(40), y + h / 2
        dl:AddCircleFilled({ cx, cy }, S(24), u32(P.accent, on and 0.26 or 0.12), 40)
        dl:AddCircle({ cx, cy }, S(24), u32(P.accent, on and 0.9 or 0.4), 40, S(1.4))
        if heard then bars(dl, cx + S(1), cy, S(20), t, on and P.cyan or P.accent)
        else G.icon(dl, cx, cy, song == 0 and CP.mute or CP.music, P.dim, T.h2) end

        -- the buttons, from the right
        local size = S(34)
        local bx, by = x + w - S(16) - size, y + (h - size) / 2
        local star = heard and song or (r.song ~= 0 and r.song or nil)
        local loved = star ~= nil and cfg.favs[star] == true
        if star and G.icon_button(dl, '##vr_fav', bx, by, size, CP.star, loved and GOLD or P.dim, loved and 'A favourite: click to drop it' or 'Add to favourites', loved) then
            C.favourite(star)
        end
        bx = bx - size - S(6)
        local mode = MODES[r.mode] or MODES['repeat']
        if G.icon_button(dl, '##vr_mode', bx, by, size, mode[1], P.accent2, mode[2]) then C.set_mode(mode[3]) end
        bx = bx - size - S(14)
        if G.icon_button(dl, '##vr_next', bx, by, size, CP.next, P.text, 'Next song') then C.step(1) end
        bx = bx - size - S(6)
        if on then
            if G.icon_button(dl, '##vr_stop', bx, by, size, CP.stop, P.cyan, 'Stop: back to the music of the place', true) then C.stop() end
        else
            if G.icon_button(dl, '##vr_play', bx, by, size, CP.play, P.ok, 'Play ' .. C.title(r.song)) then C.play(r.song) end
        end
        bx = bx - size - S(6)
        if G.icon_button(dl, '##vr_prev', bx, by, size, CP.prev, P.text, 'The song before') then C.step(-1) end

        local tx, room = x + S(78), bx - (x + S(78)) - S(16)
        local title = song ~= nil and C.full_title(song) or (E.zone and 'Nothing known to be playing' or 'Known from your next zone')
        U.text(dl, tx, y + S(13), U.fit(title, F.disp, T.h1, room), P.text, F.disp, T.h1)
        local under = song ~= nil and (C.playing_for(slot) .. '  ·  ' .. why) or ''
        if not cfg.enabled then under = 'VanaRadio is off: the server\'s own music' end
        -- (what plays can't be heard: said where it's looked for)
        local muted = C.volume() == 0
        if muted then under = 'The game\'s Music Volume is 0: click the speaker above to hear it' end
        U.text(dl, tx, y + S(43), U.fit(under, F.text, T.small, room), muted and P.warn or P.dim, F.text, T.small)
        seek_bar(dl, x + S(14), y + S(82), w - S(28))
        return full
    end

    ---------------------------------------------------------------------------
    -- Songs
    ---------------------------------------------------------------------------

    local L = { songs = nil, songs_key = nil, zones = nil, zones_key = nil, pick = nil, pick_key = nil }

    -- a song's row. opts: prefix (of its buttons' names), click(id), on(id) (marked), preview (a button before it plays it)
    local function song_row(id, opts)
        local s = SONGS[id]
        return { units = 36, draw = function (dl, x, y, w, h)
            local bh = h - S(3)
            local mid = y + bh / 2
            local playing = opts.on(id)
            local left, star_w = opts.preview and S(38) or 0, S(38)
            -- the row itself, between the button before it and the star after it
            imgui.SetCursorScreenPos({ x + left, y })
            local pressed, _, hv = U.hit('##' .. opts.prefix .. id, w - left - star_w, bh, S(8))
            dl:AddRectFilled({ x, y }, { x + w, y + bh }, u32(P.card, 0.45 + 0.35 * hv), S(8))
            if playing then
                dl:AddRectFilled({ x, y }, { x + w, y + bh }, u32(P.accent, 0.2), S(8))
                dl:AddRectFilled({ x, y + S(6) }, { x + S(3), y + bh - S(6) }, u32(P.cyan), S(2))
            end
            local tx = x + S(40)
            if opts.preview then
                imgui.SetCursorScreenPos({ x + S(4), y + S(2) })
                local heard = E.preview == id
                local tapped, over, phv = U.hit('##' .. opts.prefix .. 'p' .. id, S(30), bh - S(4), S(8))
                G.icon(dl, x + S(19), mid, heard and CP.stop or CP.play, heard and P.cyan or mix(P.dim, P.text, phv), T.small)
                if over then G.tip(heard and 'Stop listening' or 'Listen') end
                if tapped then E.set_preview(not heard and id or nil) end
            elseif playing then
                bars(dl, x + S(21), mid, S(14), imgui.GetTime(), P.cyan)
            else
                G.icon(dl, x + S(20), mid, hv > 0.3 and CP.play or CP.music, mix(P.faint, P.text, hv), T.small)
            end
            -- from the right: the star, the length, the number
            imgui.SetCursorScreenPos({ x + w - star_w, y })
            local loved = cfg.favs[id] == true
            local starred, sover, shv = U.hit('##' .. opts.prefix .. 's' .. id, star_w, bh, S(8))
            G.icon(dl, x + w - star_w / 2, mid, CP.star, loved and GOLD or mix(playing and P.dim or P.line, GOLD, shv), T.small)
            if sover then G.tip(loved and 'Drop from favourites' or 'Add to favourites') end
            if starred then C.favourite(id) end
            local right = x + w - star_w - S(6)
            local length = time_text(s[3])
            U.text_mid(dl, right - U.measure(length, F.text, T.small), mid, length, P.dim, F.text, T.small)
            right = right - S(52)
            local number = id < 1024 and tostring(id) or ''
            U.text_mid(dl, right - U.measure(number, F.text, T.tiny), mid, number, P.faint, F.text, T.tiny)
            right = right - S(40)
            if w > S(560) then
                local g = C.album(id) or ''
                U.text_mid(dl, right - U.measure(g, F.text, T.tiny), mid, g, P.faint, F.text, T.tiny)
                right = right - S(170)
            end
            U.text_mid(dl, tx, mid, U.fit(s[1], playing and F.semi or F.text, T.body, right - tx), playing and P.text or mix(P.dim, P.text, 0.6 + 0.4 * hv),
                playing and F.semi or F.text, T.body)
            if pressed then opts.click(id) end
        end }
    end

    -- the songs of a group ('all', 'favs', songs.lua's or a Pivot folder) that match what is typed: by title, a folder's by file
    local function songs_of(group, text)
        local out = {}
        local from = group == 'all' and E.all_songs() or group == 'favs' and E.favourites() or E.group_songs(group)
        for _, id in ipairs(from) do
            local s = SONGS[id]
            if text == '' or s[1]:lower():find(text, 1, true) or tostring(id) == text then out[#out + 1] = id end
        end
        if group:sub(1, 6) ~= 'pivot:' then
            table.sort(out, function (a, b)
                local ta, tb = SONGS[a][1]:lower(), SONGS[b][1]:lower()
                if ta ~= tb then return ta < tb end
                return a < b
            end)
        end
        return out
    end

    local counts, counts_rev = nil, nil
    local function group_counts()
        if counts == nil or counts_rev ~= C.rev then
            counts, counts_rev = { all = #E.all_songs(), favs = #E.favourites() }, C.rev
            for _, s in pairs(SONGS) do
                counts[s[2]] = (counts[s[2]] or 0) + 1
            end
        end
        return counts
    end

    local function rail_row(g, count)
        return { units = 28, draw = function (dl, x, y, w, h)
            local rh = h - S(2)
            imgui.SetCursorScreenPos({ x, y })
            local pressed, over, hv = U.hit('##vr_g_' .. g.id, w, rh, S(7))
            local on = cfg.group == g.id
            if on then
                dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.accent, 0.22), S(7))
                dl:AddRectFilled({ x, y + S(5) }, { x + S(3), y + rh - S(5) }, u32(P.cyan), S(2))
            elseif hv > 0.01 then
                dl:AddRectFilled({ x, y }, { x + w, y + rh }, u32(P.text, 0.06 * hv), S(7))
            end
            G.icon(dl, x + S(18), y + rh / 2, g.icon, g.id == 'favs' and GOLD or (on and P.cyan or P.dim), T.tiny)
            local label = tostring(count)
            local lw = U.measure(label, F.semi, T.tiny)
            U.text_mid(dl, x + w - lw - S(8), y + rh / 2, label, P.faint, F.semi, T.tiny)
            local font = on and F.semi or F.text
            local name = U.fit(g.name, font, T.small, w - lw - S(52))
            U.text_mid(dl, x + S(34), y + rh / 2, name, on and P.text or mix(P.dim, P.text, hv), font, T.small)
            if over and name ~= g.name then G.tip(g.name) end
            if pressed and not on then
                cfg.group = g.id
                st.songs_top = true
                C.save()
            end
        end }
    end
    local function rail_line()
        return { units = 9, draw = function (dl, x, y, w, h)
            dl:AddLine({ x + S(8), y + S(3) }, { x + w - S(8), y + S(3) }, u32(P.line), 1)
        end }
    end

    local function songs_page(dl, x, y, w, h)
        local rail = S(214)
        -- (a folder that has gone: all the songs)
        if L.group_rev ~= C.rev then
            L.group_rev = C.rev
            local known = cfg.group == 'all' or cfg.group == 'favs'
            for _, g in ipairs(C.groups()) do if g.id == cfg.group then known = true end end
            if not known then cfg.group = 'all' end
            local n = group_counts()
            local rows = { rail_row({ id = 'all', name = 'All songs', icon = CP.music }, n.all), rail_row({ id = 'favs', name = 'Favourites', icon = CP.star }, n.favs), rail_line() }
            for _, g in ipairs(C.GROUPS) do rows[#rows + 1] = rail_row({ id = g.id, name = g.name, icon = CP.list }, n[g.id] or 0) end
            if #C.K.list > 0 then rows[#rows + 1] = rail_line() end
            for _, g in ipairs(C.K.list) do rows[#rows + 1] = rail_row({ id = g.id, name = g.name, icon = CP.folder }, n[g.id] or 0) end
            L.rail = rows
        end
        list('##vr_rail', x, y, rail, h - S(42), L.rail)
        local ry = y + h - S(42)
        -- what Next goes through
        ry = ry + S(8)
        do
            local here = cfg.radio.from == cfg.group
            if U.button(dl, '##vr_from', x, ry, rail, S(34), here and 'Next plays from here' or 'Let Next play from here', here and P.ok or P.accent, 'ghost',
                here and 'circle-check' or nil, F.semi, T.small) and not here then
                cfg.radio.from = cfg.group
                C.save()
            end
        end

        local lx, lw = x + rail + S(14), w - rail - S(14)
        if search(dl, '##vr_search', 'Search songs by title or number', st.query.songs, lx, y, lw) then st.songs_top = true end
        local text = words(st.query.songs)
        local key = cfg.group .. '|' .. text .. '|' .. ((cfg.group == 'favs' or cfg.group:sub(1, 6) == 'pivot:') and C.rev or 0)
        if L.songs_key ~= key then
            local rows = {}
            for _, id in ipairs(songs_of(cfg.group, text)) do
                rows[#rows + 1] = song_row(id, { prefix = 'vr_so', click = C.play, on = function (n2) return cfg.radio.on and cfg.enabled and cfg.radio.song == n2 end })
            end
            if #rows == 0 then rows[1] = nothing(cfg.group == 'favs' and text == '' and 'Star a song and it is kept here' or 'No song matches') end
            L.songs, L.songs_key = rows, key
        end
        list('##vr_songs', lx, y + S(42), lw, h - S(42), L.songs, st.songs_top)
        st.songs_top = nil
    end

    ---------------------------------------------------------------------------
    -- A choice: a button that names it and asks for another
    ---------------------------------------------------------------------------

    -- choice: what is set (nil the server's); set(choice) keeps it; empty: what the button says with none
    local function choice_button(dl, key, x, y, w, h, title, choice, set, empty, opts)
        imgui.SetCursorScreenPos({ x, y })
        local clear_w = choice ~= nil and S(30) or 0
        local pressed, _, hv = U.hit(key, w - clear_w, h, S(8))
        local mine = choice ~= nil
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mine and P.accent or P.well, mine and 0.16 + 0.1 * hv or 0.9), S(8))
        dl:AddRect({ x, y }, { x + w, y + h }, u32(mine and P.accent or mix(P.line, P.accent, hv), mine and 0.6 + 0.4 * hv or 0.9), S(8), 15, 1)
        local cp = not mine and CP.server or (choice == 0 and CP.mute or (choice == E.MIX and CP.dice or CP.music))
        G.icon(dl, x + S(16), y + h / 2, cp, mine and P.cyan or P.faint, T.tiny)
        local name = mine and C.choice_name(choice) or empty or 'The server\'s'
        U.text_mid(dl, x + S(30), y + h / 2, U.fit(name, mine and F.semi or F.text, T.small, w - clear_w - S(38)), mine and P.text or mix(P.dim, P.text, hv), mine and F.semi or F.text, T.small)
        if mine then
            imgui.SetCursorScreenPos({ x + w - clear_w, y })
            local cleared, over, chv = U.hit(key .. 'x', clear_w, h, S(8))
            G.icon(dl, x + w - clear_w / 2 - S(1), y + h / 2, CP.xmark, mix(P.dim, P.danger, chv), T.small)
            if over then G.tip('The server\'s again') end
            if cleared then
                set(nil)
                C.keep()
            end
        end
        if pressed then C.pick(title, choice, set, opts) end
    end

    ---------------------------------------------------------------------------
    -- Swaps
    ---------------------------------------------------------------------------

    local function swap_rows()
        local rows = {}
        local function head(label, icon, note)
            rows[#rows + 1] = { units = note and 50 or 32, draw = function (dl, x, y, w)
                local ny = U.section(dl, x, y + S(6), w, label, icon)
                if note then U.text(dl, x, ny, U.fit(note, F.text, T.small, w), P.faint, F.text, T.small) end
            end }
        end
        local function pair(a, b)
            rows[#rows + 1] = { units = 44, draw = function (dl, x, y, w, h)
                local col = (w - S(20)) / 2
                for i, item in ipairs({ a, b }) do
                    local ix = x + (i - 1) * (col + S(20))
                    G.icon(dl, ix + S(12), y + S(17), item.icon, P.accent2, T.small)
                    U.text_mid(dl, ix + S(28), y + S(17), U.fit(item.label, F.text, T.small, S(112)), P.text, F.text, T.small)
                    choice_button(dl, '##vr_sw_' .. item.where .. item.key, ix + S(146), y, col - S(146), S(34), item.title or item.label, cfg[item.where][item.key],
                        function (choice) cfg[item.where][item.key] = choice end, item.empty)
                end
            end }
        end
        local function kinds(where, title, empty)
            local k = C.KINDS
            local function item(n) return { where = where, key = k[n][1], label = k[n][2], icon = CP[k[n][3]], title = k[n][2] .. title, empty = empty } end
            pair(item(1), item(2))
            pair(item(3), item(4))
        end
        head('WHERE THE ZONE HAS MUSIC', 'compass')
        kinds('swaps', ', in place of their music')
        head('WHERE THE ZONE HAS NONE', 'volume-xmark', 'A song for every silent zone of a kind. One zone\'s own is on the Zones page.')
        kinds('silent', ' without music', 'Silent')
        local function item(key, label, icon, title, empty) return { where = 'swaps', key = key, label = label, icon = CP[icon], title = title, empty = empty } end
        head('IN BATTLE', 'khanda')
        pair(item('solo', 'On your own', 'swords', 'Battle on your own'), item('party', 'In a party', 'users', 'Battle in a party'))
        head('AND ELSEWHERE', 'star')
        pair(item('mog', 'Mog House', 'house'), item('fishing', 'Fishing', 'fish', nil, 'None of its own'))
        pair(item('chocobo', 'Chocobos', 'horse', 'On a chocobo'), item('mount', 'Other mounts', 'paw', 'On other mounts'))
        pair(item('dead', 'Defeat', 'skull'))
        return rows
    end

    local function swaps_page(dl, x, y, w, h)
        L.swaps = L.swaps or swap_rows()
        list('##vr_swaps', x, y, w, h, L.swaps)
    end

    ---------------------------------------------------------------------------
    -- Zones
    ---------------------------------------------------------------------------

    local FILTERS = { { 'all', 'All' }, { 'silent', 'Silent' }, { 'mine', 'Mine' }, { 'town', 'Towns' }, { 'field', 'Fields' }, { 'dungeon', 'Dungeons' }, { 'other', 'Other' } }
    local KIND = { town = { CP.city, 'Town' }, field = { CP.field, 'Field' }, dungeon = { CP.dungeon, 'Dungeon' }, other = { CP.globe, 'Other' } }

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

    local function zone_row(zone)
        local open = st.zone == zone
        return { units = open and 130 or 44, draw = function (dl, x, y, w, h)
            local bh = S(40)
            local z = cfg.zones[zone] or {}
            local full = open and (h - S(4)) or bh
            local bw = math.min(S(300), w * 0.4)
            imgui.SetCursorScreenPos({ x, y })
            local pressed, _, hv = U.hit('##vr_z' .. zone, w - bw - S(12), bh, S(9))
            dl:AddRectFilled({ x, y }, { x + w, y + full }, u32(P.card, 0.45 + 0.35 * hv), S(9))
            if open then dl:AddRect({ x, y }, { x + w, y + full }, u32(P.accent, 0.5), S(9), 15, 1) end
            local here = zone == E.zone
            local kind = KIND[ZONES[zone] and ZONES[zone][1] or 'other']
            G.icon(dl, x + S(20), y + bh / 2, here and CP.pin or kind[1], here and P.cyan or P.accent2, T.small)
            G.icon(dl, x + w - bw - S(26), y + bh / 2, open and CP.chev_down or CP.chev_right, mix(P.faint, P.text, hv), T.tiny)
            local room = w - bw - S(86)
            U.text(dl, x + S(40), y + S(4), U.fit(C.zone_name(zone), F.semi, T.body, room), here and P.cyan or P.text, F.semi, T.body)
            local song = server_song(zone)
            U.text(dl, x + S(40), y + S(22), U.fit(song == 0 and 'Silent' or C.title(song), F.text, T.tiny, room), song == 0 and P.warn or P.dim, F.text, T.tiny)
            local function set(field) return function (choice) C.zone_choice(zone, field, choice) end end
            local name = C.zone_name(zone)
            choice_button(dl, '##vr_zm' .. zone, x + w - bw - S(6), y + S(4), bw, S(32), name, z.music, set('music'), 'Choose a song')
            if open then
                local ry = y + bh + S(8)
                local col = (w - S(52)) / 2
                local function cell(i, label, field, icon, empty)
                    local cx = x + S(16) + (i - 1) * (col + S(20))
                    G.icon(dl, cx + S(8), ry + S(10), icon, P.dim, T.tiny)
                    U.text_mid(dl, cx + S(22), ry + S(10), label, P.dim, F.text, T.small)
                    choice_button(dl, '##vr_z' .. field .. zone, cx, ry + S(24), col, S(34), name .. ': ' .. label:lower(), z[field], set(field), empty)
                end
                cell(1, 'At night (18:00 to 6:00)', 'night', CP.moon, 'The same as by day')
                cell(2, 'In battle here', 'battle', CP.swords, 'The usual')
            end
            if pressed then st.zone = not open and zone or nil end
        end }
    end

    local function zones_page(dl, x, y, w, h)
        local sw = S(250)
        local _, fw, clicked = U.segments(dl, '##vr_zf', x, y, S(32), FILTERS, cfg.filter)
        if clicked ~= nil and clicked ~= cfg.filter then
            cfg.filter = clicked
            st.zones_top = true
            C.save()
        end
        local sx = x + math.max(fw + S(12), w - sw)
        if search(dl, '##vr_zsearch', 'Search zones', st.query.zones, sx, y, x + w - sx) then st.zones_top = true end
        local text = words(st.query.zones)
        local key = table.concat({ cfg.filter, text, tostring(st.zone), tostring(E.zone), cfg.filter == 'mine' and C.rev or 0 }, '|')
        if L.zones_key ~= key then
            local rows = {}
            local function fits(zone)
                local f = cfg.filter
                if f == 'silent' and server_song(zone) ~= 0 then return false end
                if f == 'mine' and cfg.zones[zone] == nil then return false end
                if KIND[f] and (ZONES[zone] == nil or ZONES[zone][1] ~= f) then return false end
                return text == '' or C.zone_name(zone):lower():find(text, 1, true) ~= nil
            end
            -- the zone you are in first
            if E.zone and fits(E.zone) then rows[#rows + 1] = zone_row(E.zone) end
            for _, zone in ipairs(zone_order()) do
                if zone ~= E.zone and fits(zone) then rows[#rows + 1] = zone_row(zone) end
            end
            if #rows == 0 then rows[1] = nothing(cfg.filter == 'mine' and 'No zone has a song of yours yet' or 'No zone matches') end
            L.zones, L.zones_key = rows, key
        end
        list('##vr_zones', x, y + S(44), w, h - S(44), L.zones, st.zones_top)
        st.zones_top = nil
    end

    ---------------------------------------------------------------------------
    -- Settings
    ---------------------------------------------------------------------------

    local SET = {}
    local function settings_body(dl, x, y, w, h)
        U.panel(dl, x, y, w, h, P.glass, 1, S(12), P.line)
        local col = (w - S(72)) / 2
        local lx, rx = x + S(24), x + S(48) + col
        local function tog(tx, ty, key, label, value, set)
            local on = U.toggle(dl, key, tx, ty + S(12), label, value)
            if on ~= value then
                set(on)
                C.keep()
            end
            return ty + S(34)
        end
        -- left: what plays
        local ly = U.section(dl, lx, y + S(22), col, 'MUSIC', 'sliders')
        ly = tog(lx, ly, '##vr_on', 'VanaRadio on', cfg.enabled, function (on) cfg.enabled = on end)
        ly = tog(lx, ly, '##vr_respect', 'Let the server\'s special songs through', cfg.respect, function (on) cfg.respect = on end)
        for _, line in ipairs(U.wrap('A battlefield\'s or an event\'s song is heard in place of your swaps, until it ends. The radio plays over it.', F.text, T.tiny, col - S(50))) do
            U.text(dl, lx + S(50), ly - S(6), line, P.faint, F.text, T.tiny)
            ly = ly + S(15)
        end
        ly = U.section(dl, lx, ly + S(16), col, 'THE RADIO IS HEARD', 'volume-high')
        ly = tog(lx, ly, '##vr_rb', 'In battle', cfg.radio.battle, function (on) cfg.radio.battle = on end)
        ly = tog(lx, ly, '##vr_re', 'Mounted, fishing, defeated and in the Mog House', cfg.radio.elsewhere, function (on) cfg.radio.elsewhere = on end)
        ly = U.section(dl, lx, ly + S(12), col, 'AFTER A SONG', 'arrows-rotate')
        local _, _, mode = U.segments(dl, '##vr_modes', lx, ly + S(2), S(32), { { 'repeat', 'The same' }, { 'next', 'The next' }, { 'shuffle', 'Any other' } }, cfg.radio.mode)
        if mode ~= nil then C.set_mode(mode) end
        ly = ly + S(44)
        U.text_mid(dl, lx, ly + S(14), 'Played from', P.dim, F.text, T.small)
        local from = { { id = 'all', name = 'All songs' }, { id = 'favs', name = 'Favourites' } }
        for _, g in ipairs(C.groups()) do from[#from + 1] = { id = g.id, name = g.name } end
        local pick = U.dropdown(dl, '##vr_fromd', lx + S(110), ly + S(14), col - S(110), from, cfg.radio.from)
        if pick ~= cfg.radio.from then
            cfg.radio.from = pick
            C.save()
        end

        -- right: the window
        local ry = U.section(dl, rx, y + S(22), col, 'WINDOW', 'sliders')
        U.text_mid(dl, rx, ry + S(14), 'Theme', P.dim, F.text, T.small)
        local themes = {}
        for _, th in ipairs(U.THEMES) do themes[#themes + 1] = { id = th.id, name = th.name } end
        local theme = U.dropdown(dl, '##vr_theme', rx + S(80), ry + S(14), col - S(80), themes, cfg.theme)
        if theme ~= cfg.theme then
            cfg.theme = theme
            U.apply_theme(theme)
            C.save()
        end
        ry = ry + S(44)
        U.text_mid(dl, rx, ry + S(12), 'Size', P.dim, F.text, T.small)
        local auto = cfg.scale == 0
        local v, moved, released = U.slider(dl, '##vr_scale', rx + S(80), ry + S(12), col - S(80) - S(120), SET.scale or C.scale_now(), 60, 250, '%.0f%%')
        if moved then SET.scale = math.floor(v / 5 + 0.5) * 5 end
        if released and SET.scale then
            cfg.scale, SET.scale = SET.scale, nil
            C.save()
        end
        local on = U.toggle(dl, '##vr_auto', rx + col - S(64), ry + S(12), 'Auto', auto)
        if on ~= auto then
            cfg.scale = on and 0 or C.scale_now()
            C.save()
        end
        ry = ry + S(40)
        U.text_mid(dl, rx, ry + S(12), 'Opacity', P.dim, F.text, T.small)
        local ov, omoved, oreleased = U.slider(dl, '##vr_opacity', rx + S(80), ry + S(12), col - S(80) - S(56), cfg.opacity, 40, 100, '%.0f%%')
        if omoved then cfg.opacity = math.floor(ov + 0.5) end
        if oreleased then C.save() end
        ry = ry + S(44)
        -- the mini player
        local m = cfg.mini
        ry = U.section(dl, rx, ry, col, 'MINI PLAYER', 'window-minimize')
        -- as it will look, over a dark and a light half
        dl:AddRectFilled({ rx, ry }, { rx + col, ry + S(44) }, u32('#1B2230'), S(8))
        dl:AddRectFilledMultiColor({ rx + col * 0.5, ry + 1 }, { rx + col - S(4), ry + S(43) }, u32('#1B2230'), u32('#8FA0A8'), u32('#8FA0A8'), u32('#1B2230'))
        dl:AddRect({ rx, ry }, { rx + col, ry + S(44) }, u32(P.line), S(8), 15, 1)
        local sample = C.M.text()
        local sw2, sh2 = C.M.draw_text(nil, 0, 0, sample, 1)
        dl:PushClipRect({ rx + S(6), ry }, { rx + col - S(6), ry + S(44) }, true)
        local sx = (m.align == 'right' and sw2 < col - S(24)) and rx + col - S(12) - sw2 or rx + S(12)
        C.M.draw_text(dl, sx, ry + S(22) - sh2 / 2, sample, 1)
        dl:PopClipRect()
        ry = ry + S(54)
        local half = col / 2
        local function mtog(tx, ty, key, label, field)
            local on2 = U.toggle(dl, key, tx, ty + S(12), label, m[field])
            if on2 ~= m[field] then
                m[field] = on2
                C.save()
            end
        end
        mtog(rx, ry, '##vr_mi', 'Radio icon', 'icon')
        mtog(rx + half, ry, '##vr_mt', 'Timer', 'timer')
        ry = ry + S(32)
        mtog(rx, ry, '##vr_ms', 'Text shadow', 'shadow')
        U.text_mid(dl, rx + half, ry + S(12), 'Align', P.dim, F.text, T.small)
        local _, _, align = U.segments(dl, '##vr_ma', rx + half + S(44), ry - S(2), S(28), { { 'left', 'Left' }, { 'right', 'Right' } }, m.align)
        if align ~= nil then
            C.M.set_align(align)
            C.save()
        end
        ry = ry + S(40)
        U.text_mid(dl, rx, ry + S(12), 'Font', P.dim, F.text, T.small)
        local font = U.dropdown(dl, '##vr_mf', rx + S(80), ry + S(12), col - S(80), C.M.FONTS, m.font)
        if font ~= m.font then
            m.font = font
            C.save()
        end
        ry = ry + S(38)
        U.text_mid(dl, rx, ry + S(12), 'Text size', P.dim, F.text, T.small)
        local ms, mmoved, mreleased = U.slider(dl, '##vr_msz', rx + S(80), ry + S(12), col - S(80) - S(56), m.size, 10, 40, '%.0f')
        if mmoved then m.size = math.floor(ms + 0.5) end
        if mreleased then C.save() end
        ry = ry + S(38)
        U.text_mid(dl, rx, ry + S(12), 'Colour', P.dim, F.text, T.small)
        local cx2 = rx + S(80)
        for i, color in ipairs(C.M.COLORS) do
            imgui.SetCursorScreenPos({ cx2, ry + S(2) })
            local tapped, _, chv = U.hit('##vr_mc' .. i, S(20), S(20), S(10))
            dl:AddCircleFilled({ cx2 + S(10), ry + S(12) }, S(8) + S(1) * chv, u32(color), 24)
            if m.color == color then dl:AddCircle({ cx2 + S(10), ry + S(12) }, S(10), u32(P.text), 28, S(1.5)) end
            if tapped then
                m.color = color
                C.save()
            end
            cx2 = cx2 + S(23)
        end
        -- any other: ImGui's own picker
        imgui.SetCursorScreenPos({ cx2 + S(2), ry + S(1) })
        local rgb = U.rgba(m.color)
        local picked = { rgb[1], rgb[2], rgb[3] }
        imgui.PushStyleVar(11, { S(3), S(3) })
        local okc, changed = pcall(imgui.ColorEdit3, '##vr_mcolor', picked, 32 + 128) -- no inputs, no label
        imgui.PopStyleVar(1)
        if okc and changed then
            local function b(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
            m.color = string.format('#%02X%02X%02X', b(picked[1]), b(picked[2]), b(picked[3]))
        end
        if imgui.IsItemDeactivatedAfterEdit and imgui.IsItemDeactivatedAfterEdit() then C.save() end
        ry = ry + S(34)
        for _, line in ipairs(U.wrap('Minimize from the top of the window. Click it to open the window again; Shift + drag moves it.', F.text, T.tiny, col)) do
            U.text(dl, rx, ry, line, P.faint, F.text, T.tiny)
            ry = ry + S(15)
        end

        -- left, at the end
        ly = U.section(dl, lx, ly + S(46), col, 'GOOD TO KNOW', 'circle-info')
        for _, text in ipairs({
            'Only you hear it: nothing is sent to the server.',
            'The volume at the top is the game\'s own Music Volume (Config > Gameplay).',
            'Cutscenes keep their own music.',
            'Songs in Pivot folders are listed whether the folder is switched on or not.',
        }) do
            for _, line in ipairs(U.wrap(text, F.text, T.small, col)) do
                U.text(dl, lx, ly, line, P.dim, F.text, T.small)
                ly = ly + S(19)
            end
            ly = ly + S(5)
        end
    end
    local SETTINGS = { { units = 580, draw = settings_body } }
    local function settings_page(dl, x, y, w, h) list('##vr_settings', x, y, w, h, SETTINGS) end

    ---------------------------------------------------------------------------
    -- The picker
    ---------------------------------------------------------------------------

    local function picker_page(dl, x, y, w, h)
        local p = st.pick
        if U.button(dl, '##vr_pback', x, y, S(92), S(34), 'Back', P.dim, 'ghost', 'chevron-left', F.semi, T.small) then
            C.close_picker()
            return
        end
        U.text_mid(dl, x + S(106), y + S(17), U.fit('A song for ' .. p.title, F.disp, T.h2, w - S(400)), P.text, F.disp, T.h2)
        local sw = S(270)
        if search(dl, '##vr_psearch', 'Search songs', st.query.pick, x + w - sw, y, sw) then st.pick_top = true end
        local text = words(st.query.pick)
        -- the choices that aren't a song
        local oy = y + S(46)
        local options = {
            { nil, 'The server\'s', CP.server, 'No choice of yours' }, { 0, 'Silence', CP.mute, 'No music' },
            { E.MIX, 'Surprise me', CP.dice, 'A favourite, another at each zone' },
        }
        local ow = (w - S(24)) / 3
        for i = 1, 3 do
            local o = options[i]
            local ox = x + (i - 1) * (ow + S(12))
            imgui.SetCursorScreenPos({ ox, oy })
            local pressed, _, hv = U.hit('##vr_po' .. i, ow, S(50), S(9))
            local on = p.choice == o[1]
            dl:AddRectFilled({ ox, oy }, { ox + ow, oy + S(50) }, u32(on and P.accent or P.card, on and 0.22 or 0.6 + 0.4 * hv), S(9))
            dl:AddRect({ ox, oy }, { ox + ow, oy + S(50) }, u32(on and P.accent or mix(P.line, P.accent, hv)), S(9), 15, 1)
            G.icon(dl, ox + S(24), oy + S(25), o[3], on and P.cyan or P.accent2, T.body)
            U.text(dl, ox + S(46), oy + S(8), o[2], P.text, F.semi, T.body)
            U.text(dl, ox + S(46), oy + S(28), U.fit(o[4], F.text, T.tiny, ow - S(54)), P.dim, F.text, T.tiny)
            if pressed then
                C.close_picker(o[1], true)
                return
            end
        end
        local key = text .. '|' .. tostring(p) .. '|' .. (text == '' and C.rev or 0)
        if L.pick_key ~= key then
            local rows = {}
            local opts = { prefix = 'vr_pk', preview = true, click = function (id) C.close_picker(id, true) end, on = function (id) return p.choice == id end }
            local favs = text == '' and songs_of('favs', '') or {}
            local function head(label)
                rows[#rows + 1] = { units = 28, draw = function (rdl, rx, ry, rw) U.section(rdl, rx, ry + S(8), rw, label) end }
            end
            if #favs > 0 then
                head('FAVOURITES')
                -- (a favourite is in the list below too: its buttons need names of their own)
                local fopts = {}
                for k, v in pairs(opts) do fopts[k] = v end
                fopts.prefix = 'vr_pf'
                for _, id in ipairs(favs) do rows[#rows + 1] = song_row(id, fopts) end
                head('ALL SONGS')
            end
            for _, id in ipairs(songs_of('all', text)) do rows[#rows + 1] = song_row(id, opts) end
            for _, g in ipairs(C.K.list) do
                local songs = songs_of(g.id, text)
                if #songs > 0 then head(g.name:upper()) end
                for _, id in ipairs(songs) do rows[#rows + 1] = song_row(id, opts) end
            end
            if #rows == 0 then rows[1] = nothing('No song matches') end
            L.pick, L.pick_key = rows, key
        end
        list('##vr_pick', x, oy + S(60), w, h - S(106), L.pick, st.pick_top)
        st.pick_top = nil
    end

    ---------------------------------------------------------------------------
    -- The pages
    ---------------------------------------------------------------------------

    local DRAW = { songs = songs_page, swaps = swaps_page, zones = zones_page, settings = settings_page }

    function V.body(dl, x, y, w, h, t, dt)
        if st.pick then
            picker_page(dl, x, y, w, h)
            return
        end
        local _, _, clicked = U.segments(dl, '##vr_page', x, y, S(34), C.PAGES, cfg.page, nil, F.semi, T.body)
        if clicked ~= nil and clicked ~= cfg.page then
            cfg.page = clicked
            C.save()
        end
        local draw = DRAW[cfg.page] or songs_page
        draw(dl, x, y + S(46), w, h - S(46))
    end

    return V
end
