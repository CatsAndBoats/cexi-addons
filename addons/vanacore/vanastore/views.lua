-- The store's pages: the toolbar over a list, the list with its featured card, an addon's own page, the settings and
-- the footer. Loaded by vanastore.lua with the table every part shares (C).
local imgui = vana.imgui

return function (C)
    local U, G, L, D, PAD = C.U, C.G, C.L, C.D, C.PAD
    local TB = require('mdtable')
    local P, F, T = U.P, U.fonts(), U.sizes()
    local S, u32, mix = U.S, U.u32, U.mix
    local cfg, st = C.cfg, C.st

    local V = {}

    local function hover_of(key) return U.anim.hover[key] or 0 end

    ---------------------------------------------------------------------------
    -- The one control an addon has: Install, Update, or its switch
    ---------------------------------------------------------------------------

    local JOB_LABEL = { download = 'Downloading', verify = 'Checking', install = 'Installing' }

    local FOREIGN = "Installed by the launcher or by hand, so it's updated there, not by the store."
    local FOREIGN_TAKE = 'Installed by the launcher or by hand. VanaStore can take it over and keep it updated.'
    local function switch_tip(a)
        if a.foreign then return a.takeover and FOREIGN_TAKE or FOREIGN end
        return a.loaded and 'Loaded, and at every start' or 'Installed, not loaded'
    end

    -- a job's progress for a button: how far, or -1 while that isn't known (a band sweeps across it)
    local function progress_of(job) return job.progress or -1 end

    -- what an addon's control says and does now
    local function state_of(a)
        local job = C.jobs[a.slug]
        if job and JOB_LABEL[job.state] then return 'busy', job end
        -- (an addon the store doesn't install: its page on the site for a new one, the switch alone for one that's here)
        if a.have == nil then return a.locked and 'locked' or 'install', job end
        if a.update and not a.locked then return 'update', job end
        if a.mod then return 'installed', job end -- (game files: nothing to load)
        -- (a copy the store didn't install, behind the site's: taking it over is how it's brought up to date)
        if a.takeover and a.behind then return 'takeover', job end
        return 'switch', job
    end

    -- why the store doesn't install an addon: a badge's words (none where the card says it another way), and a sentence
    local LOCKED = {
        denied = { 'NOT APPROVED', "FFXIPS reviewed this addon and did not approve it, so the store doesn't install it." },
        hosted = { 'ON THE SITE ONLY', "FFXIPS doesn't host this file itself, so the store can't check it. Its page on the site has the link." },
        package = { 'ON THE SITE ONLY', "The catalog gives no checksum for this file, so the store can't check it. Its page on the site has the link." },
        plugin = { 'NATIVE CODE', "It holds a native program (a plugin, a DLL or the like), which the store installs only once FFXIPS has reviewed and approved that very file. Its page on the site has it." },
        reserved = { nil, "It carries the name of one of VanaCore's own addons or libraries, which no package may replace." },
        scan = { 'NOT SCANNED', "The site's virus scan hasn't passed this file, so the store doesn't install it." },
        core = { 'NEEDS A NEWER VANACORE', 'It needs a newer VanaCore than this one.' },
        framework = { nil, "This VanaCore can't install this kind of addon. Its page on the site has the file." },
    }
    local UNREVIEWED = "FFXIPS hasn't reviewed this addon. Install it only if you trust its author."

    -- a copy of the same name in another framework's folder (the launcher keeps some addons under another framework
    -- than the site lists them for): said, so a second copy is never installed unawares
    local function elsewhere_of(a)
        if a.have ~= nil or a.elsewhere == nil or #a.elsewhere == 0 then return nil end
        return 'addons\\' .. table.concat(a.elsewhere, ', addons\\')
    end
    local function elsewhere_text(a)
        local where = elsewhere_of(a)
        if where == nil then return nil end
        return 'A copy of this addon is already in ' .. where .. '. The site lists it for ' .. a.framework_name
            .. ', so installing puts a second copy in addons\\' .. tostring(a.dir) .. '.'
    end
    V.elsewhere_text = elsewhere_text

    -- an addon the store offers as it offers the reviewed ones: reviewed, and no copy of it elsewhere
    local function plain(a) return a.trusted and elsewhere_of(a) == nil end

    -- "View on FFXIPS", its right edge at `right`: where an addon the store doesn't install is had; returns its left edge
    local function page_link(dl, a, key, right, cy, tip)
        if a.page == nil then return right end
        local label = 'View on FFXIPS'
        local x = right - U.measure(label, F.semi, T.small) - S(T.small) - S(4)
        if L.link(dl, key, x, cy, label, { icon = L.CP.link, icon_after = true, size = T.small, font = F.semi, tip = tip }) then
            C.open_page(a.page)
        end
        return x
    end

    -- a switch and its On or Off, its right edge at `right`; returns its left edge
    local function addon_switch(dl, key, right, cy, on, tip, flip)
        local label = on and 'On' or 'Off'
        local w = S(G.SWITCH_W) + S(8) + U.measure(label, F.text, T.small)
        local _, changed = G.switch(dl, key, right - w, cy, label, on, true, tip)
        if changed then flip(not on) end
        return right - w
    end

    -- a DAT mod's Enable or Disable: as wide as the longer
    local function mod_switch_w(min, font, size) return math.max(L.action_w('Disable', min, font, size), L.action_w('Enable', min, font, size)) end

    -- the card's: an outlined button or the switch, its right edge at `right`. An addon the site hasn't reviewed has the
    -- same button in dim ink, not the accent: it can be had, and isn't offered as the reviewed ones are. `fill`: a width
    -- every button takes (the list's column), nil for each its own. Returns its left edge.
    local function card_action(dl, a, key, right, cy, fill)
        local kind, job = state_of(a)
        local col = plain(a) and P.accent or P.dim
        local function button(label, tip, min)
            local bw = fill or L.action_w(label, min)
            return L.action(dl, key, right - bw, cy, bw, label, { kind = 'ghost', color = col, tip = tip }), right - bw
        end
        if kind == 'locked' then
            if a.locked ~= 'denied' and a.locked ~= 'scan' and a.page then return page_link(dl, a, key, right, cy, LOCKED[a.locked][2]) end
            return right
        elseif kind == 'busy' then
            local bw = fill or S(104)
            L.action(dl, key, right - bw, cy, bw, JOB_LABEL[job.state], { progress = progress_of(job), disabled = true })
            return right - bw
        elseif kind == 'install' then
            local pressed, left = button('Install')
            if pressed then C.install(a) end
            return left
        elseif kind == 'update' then
            local pressed, left = button('Update', 'You have ' .. tostring(a.have))
            if pressed then C.install(a) end
            return left
        elseif kind == 'takeover' then
            local pressed, left = button('Take over', FOREIGN_TAKE)
            if pressed then C.ask_takeover(a) end
            return left
        elseif kind == 'installed' then -- (a DAT mod: on or off, [datmods] in VanaCore's settings)
            local on = C.DM.enabled(a)
            local bw = fill or mod_switch_w()
            if L.action(dl, key, right - bw, cy, bw, on and 'Disable' or 'Enable', { kind = 'ghost', color = on and P.dim or P.accent }) then C.DM.switch(a, not on) end
            return right - bw
        end
        return addon_switch(dl, key, right, cy, a.loaded, switch_tip(a), function (on) C.switch(a, on) end)
    end

    -- the main one, on the featured card and an addon's own page (`big` there): filled in gold for a reviewed addon,
    -- outlined in gold for one that isn't. Its left edge at x, its middle on cy; returns the width it took.
    local PRIMARY = { h = 26, min = 120, big_h = 36, big_min = 170 }
    local function primary_opts(a, big)
        return { h = big and PRIMARY.big_h or PRIMARY.h, kind = plain(a) and 'solid' or 'ghost', color = P.gold,
            font = big and F.semi or nil, size = big and T.body or nil }
    end
    local function primary_action(dl, a, key, x, cy, big)
        local kind, job = state_of(a)
        local opts = primary_opts(a, big)
        local function button(label)
            local w = L.action_w(label, big and PRIMARY.big_min or PRIMARY.min, opts.font, opts.size)
            return L.action(dl, key, x, cy, w, label, opts), w
        end
        if kind == 'locked' then
            return 0 -- (nothing to press: the page says why in a sentence)
        elseif kind == 'busy' then
            local w = S(big and PRIMARY.big_min or 140)
            L.action(dl, key, x, cy, w, JOB_LABEL[job.state], { h = opts.h, size = opts.size, color = P.gold, progress = progress_of(job), disabled = true })
            return w
        elseif kind == 'install' or kind == 'update' then
            local pressed, w = button(kind == 'install' and 'Install' or 'Update')
            if pressed then C.install(a) end
            return w
        elseif kind == 'takeover' then
            local pressed, w = button('Take over')
            if pressed then C.ask_takeover(a) end
            return w
        end
        local cw, ch = L.installed_size()
        L.installed(dl, x + cw, cy - ch / 2)
        if kind == 'installed' then
            local on = C.DM.enabled(a)
            local w = mod_switch_w(big and PRIMARY.big_min or PRIMARY.min, opts.font, opts.size)
            opts.kind = on and 'ghost' or 'solid'
            if on then opts.color = P.dim end
            if L.action(dl, key, x + cw + S(14), cy, w, on and 'Disable' or 'Enable', opts) then C.DM.switch(a, not on) end
            return cw + S(14) + w
        end
        local sx = x + cw + S(14)
        local label = a.loaded and 'On' or 'Off'
        local sw = S(G.SWITCH_W) + S(8) + U.measure(label, F.text, T.small)
        addon_switch(dl, key, sx + sw, cy, a.loaded, switch_tip(a), function (on) C.switch(a, on) end)
        return cw + S(14) + sw
    end

    -- how wide primary_action will be, to place it from the right
    local function primary_width(a, big)
        local kind, job = state_of(a)
        local o = primary_opts(a, big)
        local min = big and PRIMARY.big_min or PRIMARY.min
        if kind == 'locked' then return 0 end
        if kind == 'busy' then return S(big and PRIMARY.big_min or 140) end
        if kind == 'install' or kind == 'update' then return L.action_w(kind == 'install' and 'Install' or 'Update', min, o.font, o.size) end
        if kind == 'takeover' then return L.action_w('Take over', min, o.font, o.size) end
        if kind == 'installed' then return (L.installed_size()) + S(14) + mod_switch_w(min, o.font, o.size) end
        local label = a.loaded and 'On' or 'Off'
        return (L.installed_size()) + S(14) + S(G.SWITCH_W) + S(8) + U.measure(label, F.text, T.small)
    end

    -- an addon made for another server than the one the game is on, said in a sentence
    local function other_text(a)
        return 'Made for ' .. D.server_name(a.server_key) .. ". You're playing on " .. tostring(D.here and D.here.name or 'another server')
            .. ', so it may not work here.'
    end

    -- How it stands on the site, as a badge. A card marks only what isn't the usual: not approved, a native plugin, on
    -- the site only, can't work on retail (while the game is on it; its own page has a banner), not reviewed, or updated
    -- elsewhere (a reviewed addon has its small shield by its name instead). An addon's own page says Trusted as well.
    -- Returns the badge's width, 0 for none.
    local function status_of(a, on_card)
        if a.locked and LOCKED[a.locked][1] then return LOCKED[a.locked][1], LOCKED[a.locked][2], 'faint' end
        if on_card and a.no_retail then return 'NOT FOR RETAIL', D.NO_RETAIL, 'warn' end
        if not a.trusted and a.locked ~= 'denied' then return 'NOT REVIEWED', UNREVIEWED, 'faint' end
        if on_card and a.behind and not a.takeover then return 'UPDATES ELSEWHERE', FOREIGN, 'faint' end
        if not on_card and a.trusted then return 'TRUSTED', nil, 'quiet' end
        return nil
    end
    local function status_chip(dl, x, y, a, on_card, key)
        local label, tip, kind = status_of(a, on_card)
        if label == nil then return 0 end
        local w, h = L.chip(dl, x, y, label, kind)
        if key and tip then
            imgui.SetCursorScreenPos({ x, y })
            local _, hovered = U.hit(key, w, h, h / 2)
            if hovered then G.tip(tip) end
        end
        return w
    end

    -- a reviewed addon's mark: a small shield after its name
    local function shield(dl, a, x, cy, alpha)
        if not a.trusted then return end
        G.icon(dl, x + S(10), cy, L.CP.shield, P.ok, T.tiny, alpha)
    end

    -- who made it, and which framework it is for
    local function by_line(a)
        local by = a.author ~= '' and ('by ' .. a.author) or ''
        if a.framework_name ~= '' then by = by .. (by ~= '' and '  ·  ' or '') .. a.framework_name end
        return by
    end

    -- The server an addon is made for, as its by-line ends: the one the game is on in the theme's cyan, another's faint,
    -- and one named while VanaCore can't say where the game is in the by-line's own ink. Nil for an addon for any server.
    local function server_tag(a)
        if a.server == nil then return nil end
        local name = D.server_name(a.server_key)
        if a.fit == 'here' then return name, P.cyan, F.semi end
        if a.fit == 'other' then return name, P.faint, F.text end
        return name, P.dim, F.text
    end

    -- who made it, which framework, and which server, from (x, y): drawn in at most `w`, the server's name kept whole;
    -- returns the width drawn
    local function by_row(dl, a, x, y, w, size)
        local by = by_line(a)
        local tag, col, font = server_tag(a)
        if tag == nil then
            local fitted = U.fit(by, F.text, size, w)
            U.text(dl, x, y, fitted, P.dim, F.text, size)
            return U.measure(fitted, F.text, size)
        end
        local sep = by ~= '' and '  ·  ' or ''
        local sw, tw = U.measure(sep, F.text, size), U.measure(tag, font, size)
        local fitted = U.fit(by, F.text, size, math.max(0, w - sw - tw))
        U.text(dl, x, y, fitted, P.dim, F.text, size)
        local tx = x + U.measure(fitted, F.text, size)
        U.text(dl, tx, y, sep, P.dim, F.text, size)
        U.text(dl, tx + sw, y, tag, col, font, size)
        return tx + sw + tw - x
    end

    -- text in at most `max` lines; a longer one ends at a whole word, with an ellipsis
    local function clamp(text, font, size, w, max)
        local lines = U.wrap(text, font, size, w)
        if #lines <= max then return lines end
        local out = {}
        for i = 1, max do out[i] = lines[i] end
        local last = out[max]
        while last ~= '' and U.measure(last .. '…', font, size) > w do last = last:match('^(.*)%s+%S+$') or '' end
        out[max] = (last:gsub('[%s,;:%.]+$', '')) .. '…'
        return out
    end

    -- v1.0.2, and what you have when it's older: in the accent when the store can update it, dim when it's another's
    local function version_text(a)
        local ver = a.version ~= '' and ('v' .. a.version) or ''
        if a.update then
            -- (the same version, another file: the site's copy changed since the store installed it)
            if a.have == '?' or D.compare_versions(a.have, a.version) >= 0 then return ver, a.mod and 'new file' or 'changed on the site', P.accent end
            return ver, 'you have ' .. tostring(a.have), P.accent
        end
        if a.behind then return ver, 'you have ' .. tostring(a.have), a.takeover and P.accent or P.faint end
        local where = elsewhere_of(a)
        if where then return ver, 'in ' .. where, P.faint end
        return ver, nil, P.accent
    end

    -- What a card says on its bottom row, after any badge: how many downloads, and, when the list is in that order, when
    -- the addon was added or last updated. The figure the list is ordered by is lit (its icon in the accent). Words are
    -- shortened (12 downloads, 12; 12,345, 12k) before anything is left out, and the order's own figure is the last to
    -- go. Returns the width drawn.
    local function meta(dl, a, x, cy, room)
        local by = C.sort_now()
        local items = {}
        if a.downloads then
            items[#items + 1] = { cp = L.CP.download, full = D.downloads_text(a.downloads), short = D.count_text(a.downloads),
                tiny = D.compact_count(a.downloads), lit = by == 'downloads' }
        end
        -- when it was last updated: within the hour "Just updated!", within a day its hours ago, older its date (lit
        -- under the Recently updated order); under Newest, the day it was added as well
        local ago, hours = D.updated_ago(a)
        if ago == 'just' then
            items[#items + 1] = { cp = L.CP.clock, full = 'Just updated!', short = 'Just updated!', tiny = 'Just now', lit = true, gold = true }
        elseif ago == 'hours' then
            local n = math.max(1, hours)
            local unit = n == 1 and 'hr' or 'hrs'
            items[#items + 1] = { cp = L.CP.clock, full = 'Last update: ' .. n .. unit .. ' ago', short = n .. unit .. ' ago',
                tiny = n .. 'h', lit = true }
        elseif by ~= 'newest' then
            local day = D.short_date(a.updated_at)
            if day then items[#items + 1] = { cp = L.CP.clock, full = 'Updated ' .. day, short = day, tiny = day, lit = by == 'updated' } end
        end
        if by == 'newest' then
            local day = D.short_date(a.created_at)
            if day then items[#items + 1] = { cp = L.CP.cal_plus, full = 'Added ' .. day, short = day, tiny = day, lit = true } end
        end
        if #items == 0 or room <= 0 then return 0 end
        local size, iw, gap = T.tiny, S(15), S(12)
        local function width(list, form)
            local w = 0
            for i, it in ipairs(list) do w = w + (i > 1 and gap or 0) + iw + U.measure(it[form], it.gold and F.semi or F.text, size) end
            return w
        end
        local key_item = items[1]
        for _, it in ipairs(items) do if it.lit then key_item = it break end end
        local tries = { { items, 'full' }, { items, 'short' }, { items, 'tiny' }, { { key_item }, 'full' }, { { key_item }, 'short' },
            { { key_item }, 'tiny' } }
        for _, try in ipairs(tries) do
            local list, form = try[1], try[2]
            local w = width(list, form)
            if w <= room then
                local cx = x
                for _, it in ipairs(list) do
                    G.icon(dl, cx + S(5), cy, it.cp, it.gold and P.gold or it.lit and P.accent or P.faint, T.tiny * 0.9)
                    U.text_mid(dl, cx + iw, cy, it[form], it.gold and P.gold or it.lit and mix(P.dim, P.text, 0.35) or P.faint,
                        it.gold and F.semi or F.text, size)
                    cx = cx + iw + U.measure(it[form], it.gold and F.semi or F.text, size) + gap
                end
                return w
            end
        end
        return 0
    end

    -- an addon's picture (its nth), or the stand-in; fades in as its texture arrives
    local function picture(dl, a, n, x, y, w, h, thumb, alpha, rounding, corners)
        local shot = a.shots[n or 1]
        local tex, at = nil, nil
        local iw, ih
        if shot then tex, at, iw, ih = D.picture(thumb and shot.thumb or shot.url, shot.stamp) end
        if tex then
            local fade = U.ease((U.clock() - at) / 0.25)
            if fade < 1 then L.placeholder(dl, x, y, w, h, a.title, alpha, rounding, corners) end
            L.cover(dl, tex, iw or shot.w, ih or shot.h, x, y, w, h, (alpha or 1) * fade, rounding, corners)
        else
            L.placeholder(dl, x, y, w, h, a.title, alpha, rounding, corners)
        end
    end

    -- a card's ground and edge, the accent's under the pointer
    local function card_ground(dl, x, y, w, h, r, hv)
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(mix(P.card, P.card_hi, 0.5 * hv)), r)
    end
    local function card_edge(dl, x, y, w, h, r, hv)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(mix(P.line, P.accent, 0.8 * hv), 0.95), r, 15, 1)
    end

    ---------------------------------------------------------------------------
    -- Which list is shown, and the toolbar over it: the server, the framework, the order
    ---------------------------------------------------------------------------

    local function set_view(view, compat)
        if st.view ~= view or st.compat ~= compat or st.detail then
            st.view, st.compat, st.detail = view, compat, nil
            st.grid_at = U.clock()
            st.scroll_top = true
            cfg.view = view
        end
        st.settings_open = false
    end
    V.set_view = set_view

    local SORT = {
        recommended = { name = 'Recommended' },
        downloads = { name = 'Most downloaded', hint = 'The most downloads on FFXIPS first' },
        newest = { name = 'Newest', hint = 'The latest added to FFXIPS first' },
        updated = { name = 'Recently updated', hint = 'The latest new versions first' },
        name = { name = 'Name A–Z', hint = 'By name, in alphabetical order' },
    }
    local function sort_hint(id)
        if id ~= 'recommended' then return SORT[id].hint end
        local here = D.here
        return here and ('Reviewed first, then made for ' .. here.name) or "Reviewed first, in the site's order"
    end

    -- whether the toolbar is over the page: a list of the site's addons
    function V.toolbar_shown()
        return not st.settings_open and not st.detail and st.view ~= 'bundled' and st.view ~= 'downloads'
    end

    local FRAMEWORKS = { { id = 'all', name = 'All frameworks' }, { id = 'vanacore', name = 'VanaCore' }, { id = 'ashita', name = 'Ashita' },
        { id = 'windower', name = 'Windower' } }
    local KINDS = { { 'all', 'All' }, { 'addon', 'Addons' }, { 'plugin', 'Plugins' }, { 'dat', 'DAT Mods' } }

    -- The toolbar, its first row's middle on cy: what kind of thing is listed, then the server's and the framework's
    -- dropdowns, the order's on the right. Where the window is too narrow for them all, the kinds have a row of their
    -- own. Returns how tall it is.
    function V.toolbar(dl, x, cy, w)
        local row, tall = S(24), S(24)
        local kw = -S(5)
        for _, k in ipairs(KINDS) do kw = kw + U.measure(k[2], F.semi, T.tiny) + S(21) end
        local kind = G.chips(dl, '##vs_kind', x, cy, w, KINDS, st.kind or 'all')
        if kind and kind ~= (st.kind or 'all') then
            st.kind = kind ~= 'all' and kind or nil
            st.grid_at = U.clock()
            st.scroll_top = true
        end
        local dat = st.kind == 'dat' -- (a DAT mod has no server and no framework: only the order is picked)
        if w - kw >= S(dat and 360 or 600) then
            x, w = x + kw + S(14), w - kw - S(14)
        else
            cy, tall = cy + row + S(8), tall + row + S(8)
        end
        -- the servers: every addon, or one server's (those made for it, and those for any server)
        local servers = { { id = 'all', name = 'All servers' } }
        for _, sv in ipairs(D.servers()) do servers[#servers + 1] = { id = sv.key, name = sv.name } end
        local sw = math.min(S(200), (w - S(16)) / 3)
        local now = st.compat or 'all'
        local pick, changed = now, false
        if not dat then pick, changed = G.dropdown(dl, '##vs_server', x, cy, sw, servers, now) end
        if changed and pick ~= now then set_view(st.view, pick ~= 'all' and pick or nil) end
        if not dat and G.over(x, cy - S(12), sw, S(24)) and not G.picking() then
            G.tip('A server shows the addons made for it, and those for any server.')
        end
        local fx, fw = x + sw + S(8), math.min(S(150), (w - S(16)) / 3)
        local fnow, fpick, fchanged = st.framework or 'all', nil, false
        if not dat then fpick, fchanged = G.dropdown(dl, '##vs_framework', fx, cy, fw, FRAMEWORKS, fnow) end
        if fchanged and fpick ~= fnow then
            st.framework = fpick ~= 'all' and fpick or nil
            st.detail, st.settings_open = nil, false
            st.grid_at = U.clock()
            st.scroll_top = true
        end
        local right = x + w
        if D.state == 'ready' then
            local orders = {}
            for _, id in ipairs(D.SORTS) do orders[#orders + 1] = { id = id, name = SORT[id].name } end
            local ow = math.min(S(170), (w - S(16)) / 3)
            local ox = x + w - ow
            local lead = 'Sort'
            right = ox - S(8) - U.measure(lead, F.text, T.small)
            U.text_mid(dl, right, cy, lead, P.faint, F.text, T.small)
            local opick, ochanged = G.dropdown(dl, '##vs_sort', ox, cy, ow, orders, C.sort_now())
            if ochanged then C.set_sort(opick) end
            if G.over(ox, cy - S(12), ow, S(24)) and not G.picking() then G.tip(sort_hint(C.sort_now())) end
            right = right - S(14)
        end
        -- grid or list: two small buttons, the one in use lit
        local size, gap = math.floor(S(24) + 0.5), math.floor(S(4) + 0.5)
        local list = cfg.mode == 'list'
        local bx = math.floor(right + 0.5) - size
        if G.icon_button(dl, '##vs_mode_list', bx, cy - size / 2, size, L.CP.list, list and P.accent or P.dim, 'Show as a list', list) and not list then
            C.set_mode('list')
        end
        bx = bx - size - gap
        if G.icon_button(dl, '##vs_mode_grid', bx, cy - size / 2, size, L.CP.grid, (not list) and P.accent or P.dim, 'Show as cards', not list) and list then
            C.set_mode('grid')
        end
        return tall
    end

    ---------------------------------------------------------------------------
    -- Cards
    ---------------------------------------------------------------------------

    local CARD = { min_w = 200, gap = 10, text_h = 118, wide_h = 120, row_h = 54 }

    -- the featured card: the one addon the store puts first, its picture beside its words and the main button
    -- why the day's featured addon was picked, after FEATURED ADDON
    local FEATURED_WHY = { new = 'NEW', updated = 'JUST UPDATED', popular = 'MOST DOWNLOADED', hidden = 'HIDDEN GEM' }
    local function featured(dl, a, x, y, w, why)
        local h = S(168)
        local key = '##vs_feat_' .. a.slug
        local hv = hover_of(key)
        local r = S(10)
        card_ground(dl, x, y, w, h, r, hv)
        local pw = math.min(math.floor((h - 2) * 1.6), math.floor(w * 0.44))
        picture(dl, a, 1, x + 1, y + 1, pw, h - 2, false, 1, r - 1, 80) -- (80: the left corners)
        dl:AddLine({ x + 1 + pw, y + 1 }, { x + 1 + pw, y + h - 1 }, u32(P.line), 1)
        dl:AddRect({ x, y }, { x + w, y + h }, u32(mix(mix(P.accent, P.line, 0.45), P.accent, hv), 0.95), r, 15, 1)
        local tx, tw = x + pw + S(20), w - pw - S(38)
        local lw = L.label(dl, tx, y + S(18), 'FEATURED ADDON', P.accent2)
        if FEATURED_WHY[why] then
            L.label(dl, tx + lw + S(8), y + S(18), '·  ' .. FEATURED_WHY[why], P.gold)
        end
        local ftitle = U.fit(a.title, F.dispb, T.h1, tw - S(24))
        U.text(dl, tx, y + S(28), ftitle, P.text, F.dispb, T.h1)
        shield(dl, a, tx + U.measure(ftitle, F.dispb, T.h1), y + S(41))
        local cy = y + S(58)
        local ver, have, have_col = version_text(a)
        local vw = U.measure(ver, F.text, T.small)
        local hw = have and (U.measure(have, F.text, T.small) + S(10)) or 0
        local bw = by_row(dl, a, tx, cy, tw - vw - hw - S(12), T.small)
        local vx = tx + (bw > 0 and (bw + S(12)) or 0)
        U.text(dl, vx, cy, ver, P.faint, F.text, T.small)
        if have then U.text(dl, vx + vw + S(10), cy, have, have_col, F.text, T.small) end
        cy = cy + S(22)
        for _, line in ipairs(clamp(a.summary, F.text, T.small, tw, 2)) do
            U.text(dl, tx, cy, line, mix(P.text, P.dim, 0.3), F.text, T.small)
            cy = cy + S(18)
        end
        -- the bottom row: the button, then how it stands on the site
        local by = y + h - S(24)
        local used = primary_action(dl, a, key .. '_act', tx, by)
        local job = C.jobs[a.slug]
        if job and job.state == 'refused' then
            -- why it wasn't installed, beside the button
            U.text_mid(dl, tx + used + S(14), by, U.fit(job.why, F.text, T.small, tw - used - S(14)), P.danger, F.text, T.small)
        else
            local mx = tx + (used > 0 and (used + S(16)) or 0)
            if a.locked or a.no_retail then
                local cw = status_chip(dl, mx, by - S(9), a, true, key .. '_why')
                mx = mx + (cw > 0 and (cw + S(12)) or 0)
            end
            meta(dl, a, mx, by, tx + tw - mx)
        end
        imgui.SetCursorScreenPos({ x, y })
        if U.hit(key, w, h, r) then C.open_detail(a) end
        return h
    end

    -- a card in the grid: its picture over its words, its control at the bottom right
    local function card(dl, a, x, y, w, h)
        local key = '##vs_card_' .. a.slug
        local hv = hover_of(key)
        local r = S(10)
        card_ground(dl, x, y, w, h, r, hv)
        local th = math.floor(w * 9 / 16)
        picture(dl, a, 1, x + 1, y + 1, w - 2, th, true, 1, r - 1, 48) -- (48: the top corners)
        dl:AddLine({ x + 1, y + th + 1 }, { x + w - 1, y + th + 1 }, u32(P.line), 1)
        card_edge(dl, x, y, w, h, r, hv)
        if a.have ~= nil then L.installed(dl, x + w - S(8), y + S(8)) end
        if D.updated_ago(a) == 'just' then L.just_updated(dl, x + S(8), y + S(8)) end
        local px, pw = x + S(12), w - S(24)
        local cy = y + th + S(8)
        local ver, have, have_col = version_text(a)
        local vw = U.measure(ver, F.text, T.tiny)
        local ctitle = U.fit(a.title, F.semi, T.body, pw - vw - S(30))
        U.text(dl, px, cy, ctitle, mix(P.text, P.accent, 0.35 * hv), F.semi, T.body)
        shield(dl, a, px + U.measure(ctitle, F.semi, T.body), cy + S(9))
        U.text(dl, px + pw - vw, cy + S(3), ver, P.faint, F.text, T.tiny)
        cy = cy + S(20)
        local hw = have and (U.measure(have, F.text, T.tiny) + S(10)) or 0
        by_row(dl, a, px, cy, pw - hw, T.tiny)
        if have then U.text(dl, px + pw - hw + S(10), cy, have, have_col, F.text, T.tiny) end
        cy = cy + S(18)
        for _, line in ipairs(clamp(a.summary, F.text, T.small, pw, 2)) do
            U.text(dl, px, cy, line, mix(P.text, P.dim, 0.45), F.text, T.small)
            cy = cy + S(16)
        end
        -- the bottom row: a badge if it needs one and the downloads, then its control
        local by = y + h - S(19)
        local job = C.jobs[a.slug]
        local left = card_action(dl, a, key .. '_act', x + w - S(10), by)
        if job and job.state == 'refused' then
            U.text_mid(dl, px, by, U.fit(job.why, F.text, T.tiny, left - S(8) - px), P.danger, F.text, T.tiny)
        else
            local cw = status_chip(dl, px, by - S(9), a, true, key .. '_why')
            local mx = px + (cw > 0 and (cw + S(8)) or 0)
            meta(dl, a, mx, by, left - S(10) - mx)
        end
        imgui.SetCursorScreenPos({ x, y })
        if U.hit(key, w, h, r) then C.open_detail(a) end
    end

    -- A card laid on its side, as wide as the page: the picture on the left, the words beside it. For a short list
    -- (fewer addons than a row of cards holds), so two addons fill the page instead of sitting in its corner.
    local function wide_card(dl, a, x, y, w, h)
        local key = '##vs_card_' .. a.slug
        local hv = hover_of(key)
        local r = S(10)
        card_ground(dl, x, y, w, h, r, hv)
        local pw = math.floor(math.min((h - 2) * 16 / 10, w * 0.34))
        picture(dl, a, 1, x + 1, y + 1, pw, h - 2, true, 1, r - 1, 80) -- (80: the left corners)
        dl:AddLine({ x + 1 + pw, y + 1 }, { x + 1 + pw, y + h - 1 }, u32(P.line), 1)
        card_edge(dl, x, y, w, h, r, hv)
        if a.have ~= nil then L.installed(dl, x + 1 + pw - S(8), y + S(8)) end
        if D.updated_ago(a) == 'just' then L.just_updated(dl, x + S(8), y + S(8)) end
        local px, tw = x + pw + S(16), w - pw - S(30)
        local cy = y + S(12)
        local ver, have, have_col = version_text(a)
        local vw = U.measure(ver, F.text, T.tiny)
        local ctitle = U.fit(a.title, F.semi, T.body, tw - vw - S(30))
        U.text(dl, px, cy, ctitle, mix(P.text, P.accent, 0.35 * hv), F.semi, T.body)
        shield(dl, a, px + U.measure(ctitle, F.semi, T.body), cy + S(9))
        U.text(dl, px + tw - vw, cy + S(3), ver, P.faint, F.text, T.tiny)
        cy = cy + S(20)
        local hw = have and (U.measure(have, F.text, T.tiny) + S(10)) or 0
        by_row(dl, a, px, cy, tw - hw, T.tiny)
        if have then U.text(dl, px + tw - hw + S(10), cy, have, have_col, F.text, T.tiny) end
        cy = cy + S(20)
        for _, line in ipairs(clamp(a.summary, F.text, T.small, math.min(tw, S(560)), 2)) do
            U.text(dl, px, cy, line, mix(P.text, P.dim, 0.45), F.text, T.small)
            cy = cy + S(16)
        end
        local by = y + h - S(20)
        local job = C.jobs[a.slug]
        local left = card_action(dl, a, key .. '_act', x + w - S(14), by)
        if job and job.state == 'refused' then
            U.text_mid(dl, px, by, U.fit(job.why, F.text, T.small, left - S(10) - px), P.danger, F.text, T.small)
        else
            local cw = status_chip(dl, px, by - S(9), a, true, key .. '_why')
            local mx = px + (cw > 0 and (cw + S(10)) or 0)
            meta(dl, a, mx, by, left - S(12) - mx)
        end
        imgui.SetCursorScreenPos({ x, y })
        if U.hit(key, w, h, r) then C.open_detail(a) end
    end

    -- A row of the list view: a small picture, the name and who made it, a line of its summary, its figures, and its
    -- control at the right.
    local function list_row(dl, a, x, y, w, h)
        local key = '##vs_card_' .. a.slug
        local hv = hover_of(key)
        local r = S(8)
        card_ground(dl, x, y, w, h, r, hv)
        card_edge(dl, x, y, w, h, r, hv)
        local ph = h - S(10)
        local pw = math.floor(ph * 16 / 10)
        picture(dl, a, 1, x + S(5), y + S(5), pw, ph, true, 1, S(6))
        local tx = x + S(5) + pw + S(12)
        local cy = y + h / 2
        local job = C.jobs[a.slug]
        -- the right of the row in fixed columns, so every row's line up: the control (with the Installed badge before a
        -- switch), then the figures
        local act_w = S(150)
        local act_left = x + w - S(14) - act_w
        local meta_w = S(176)
        local meta_x = act_left - S(20) - meta_w
        if meta_x - S(16) - tx < S(150) then
            -- (a narrow window: the figures take what room there is, down to their shortest)
            meta_w = math.max(0, act_left - S(20) - (tx + S(150) + S(16)))
            meta_x = act_left - S(20) - meta_w
        end
        if meta_w <= S(30) then meta_x = act_left - S(4) end
        -- a soft shade behind the figures and the control, darkening to the row's right edge
        local fx = math.max(tx, meta_x - S(28))
        local edge = x + w - r
        if edge > fx then
            local dark = u32(P.ink, 0.34)
            dl:AddRectFilledMultiColor({ fx, y + 1 }, { edge, y + h - 1 }, u32(P.ink, 0), dark, dark, u32(P.ink, 0))
            dl:AddRectFilled({ edge, y + 1 }, { x + w - 1, y + h - 1 }, dark, r - 1, 160) -- (the right corners, rounded)
        end
        local ctrl_left = card_action(dl, a, key .. '_act', act_left + act_w, cy, act_w)
        if a.have ~= nil and ctrl_left - act_left >= (L.installed_size()) then L.installed(dl, ctrl_left - S(10), cy - S(9)) end
        if meta_w > S(30) then meta(dl, a, meta_x, cy, meta_w) end
        local text_right = meta_x - S(16)
        local room = math.max(S(40), text_right - tx)
        local line1 = room
        -- the first line: its name (and shield), its version, who made it
        local ver = a.version ~= '' and ('v' .. a.version) or ''
        local name = U.fit(a.title, F.semi, T.body, math.min(line1 * 0.6, line1 - S(40)))
        U.text(dl, tx, y + S(8), name, mix(P.text, P.accent, 0.35 * hv), F.semi, T.body)
        local nx = tx + U.measure(name, F.semi, T.body)
        if a.trusted then
            shield(dl, a, nx, y + S(17))
            nx = nx + S(20)
        else
            nx = nx + S(8)
        end
        if ver ~= '' and nx + U.measure(ver, F.text, T.tiny) < tx + line1 then
            U.text(dl, nx, y + S(11), ver, P.faint, F.text, T.tiny)
            nx = nx + U.measure(ver, F.text, T.tiny) + S(10)
        end
        if tx + line1 - nx > S(40) then by_row(dl, a, nx, y + S(11), tx + line1 - nx, T.tiny) end
        -- the second line: a badge if it needs one, then a line of its summary (or why it wasn't installed)
        local sx = tx
        if job and job.state == 'refused' then
            U.text(dl, sx, y + S(30), U.fit(job.why, F.text, T.small, room), P.danger, F.text, T.small)
        else
            local cw = status_chip(dl, sx, y + S(29), a, true, key .. '_why')
            if cw > 0 then sx = sx + cw + S(8) end
            local _, have, have_col = version_text(a)
            if have then
                local hw = U.measure(have, F.text, T.small)
                if sx + hw < tx + room then
                    U.text(dl, sx, y + S(30), have, have_col, F.text, T.small)
                    sx = sx + hw + S(10)
                end
            end
            if tx + room - sx > S(30) then
                local line = clamp(a.summary, F.text, T.small, tx + room - sx, 1)[1] or ''
                U.text(dl, sx, y + S(30), line, mix(P.text, P.dim, 0.45), F.text, T.small)
            end
        end
        imgui.SetCursorScreenPos({ x, y })
        if U.hit(key, w, h, r) then C.open_detail(a) end
    end

    -- nothing to show, said plainly
    local function empty(dl, x, y, w, line, sub)
        G.icon(dl, x + w / 2, y + S(24), L.CP.box, P.faint, T.h1, 0.7)
        U.text_center(dl, x, y + S(56), w, line, P.dim, F.semi, T.body)
        if sub then U.text_center(dl, x, y + S(78), w, sub, P.faint, F.text, T.small) end
    end

    -- a list fades in as it's shown, each card a moment after the one before
    local function fade_in(i, step)
        return U.ease((U.clock() - (st.grid_at or 0) - 0.04 - (i - 1) * (step or 0.03)) / 0.25)
    end

    ---------------------------------------------------------------------------
    -- The Bundled page
    ---------------------------------------------------------------------------

    -- VanaCore's own addons, the ones it ships with: a plain list, each with what it says of itself and its switch.
    -- They aren't the site's: nothing here is fetched, installed or updated, and the catalog needn't have come.
    local function bundled_row(dl, b, x, y, w, h)
        local key = '##vs_bund_' .. b.name
        local hv = hover_of(key)
        local r = S(10)
        card_ground(dl, x, y, w, h, r, hv)
        card_edge(dl, x, y, w, h, r, hv)
        local px, right = x + S(14), x + w - S(14)
        local room = w - S(28) - S(110)
        local title = U.fit(b.title, F.semi, T.body, room * 0.6)
        U.text(dl, px, y + S(8), title, mix(P.text, P.accent, 0.35 * hv), F.semi, T.body)
        local tx = px + U.measure(title, F.semi, T.body) + S(10)
        if b.version ~= '' then
            U.text(dl, tx, y + S(11), 'v' .. b.version, P.faint, F.text, T.tiny)
            tx = tx + U.measure('v' .. b.version, F.text, T.tiny) + S(10)
        end
        if b.author ~= '' then U.text(dl, tx, y + S(11), 'by ' .. b.author, P.faint, F.text, T.tiny) end
        local desc = clamp(b.desc, F.text, T.small, room, 1)[1] or ''
        U.text(dl, px, y + S(29), desc, mix(P.text, P.dim, 0.45), F.text, T.small)
        -- the row is one thing to point at (its hint: the whole description); the switch sits on it
        imgui.SetCursorScreenPos({ x, y })
        local _, hovered = U.hit(key, w - S(110), h, r, { x = x, y = y, w = w, h = h })
        if hovered and desc ~= b.desc then G.tip(b.desc) end
        local cy = y + h / 2
        if b.fixed then
            local label = 'Always on'
            U.text_mid(dl, right - U.measure(label, F.semi, T.small), cy, label, P.faint, F.semi, T.small)
        else
            addon_switch(dl, key .. '_sw', right, cy, b.loaded, b.loaded and 'Loaded, and at every start' or 'Not loaded',
                function (on) C.I.switch_bundled(b, on) end)
        end
    end

    local function bundled_page(dl, ox, oy, w)
        local room = w - S(4)
        local words = {}
        for word in (st.query[1] or ''):lower():gmatch('%S+') do words[#words + 1] = word end
        local list = {}
        for _, b in ipairs(D.bundled or {}) do
            local keep = true
            for _, word in ipairs(words) do
                if not b.search:find(word, 1, true) then keep = false break end
            end
            if keep then list[#list + 1] = b end
        end
        local at = L.heading(dl, ox + S(2), oy, room, 'BUNDLED WITH VANACORE', #list == 1 and '1 addon' or (#list .. ' addons'))
        U.text(dl, ox + S(2), oy + at, "These come with VanaCore and update with it. They aren't on FFXIPS: here they are only switched on and off.",
            P.dim, F.text, T.small)
        at = at + S(26)
        if #list == 0 then
            empty(dl, ox, oy + at + S(20), room, (#words > 0) and ('Nothing matches "' .. st.query[1] .. '".') or 'None of them is in this VanaCore.', nil)
            return at + S(160)
        end
        local row_h, gap = S(52), S(8)
        for i, b in ipairs(list) do
            C.fade(fade_in(i))
            local ok, err = pcall(bundled_row, dl, b, ox + S(2), oy + at, room, row_h)
            if not ok then C.fail('bundled', err) end
            C.fade(1)
            at = at + row_h + gap
        end
        return at
    end

    ---------------------------------------------------------------------------
    -- The list pages: Browse, Installed and Updates
    ---------------------------------------------------------------------------

    -- a heading over a block of cards (its icon before it, if any), and how many on the right; returns where the cards go
    local function section_heading(dl, ox, oy, at, w, label, count, color, icon)
        return at + L.heading(dl, ox + S(2), oy + at, w - S(4), label, count, color, icon) + S(4)
    end

    -- the cards of a list, from `at` down: a grid, or a short list as rows as wide as the page; `i0`: how many came
    -- before them on the page (their fading in follows on). Returns where the page goes on.
    local function card_rows(dl, list, ox, oy, at, w, view_h, scroll, i0)
        local gap = S(CARD.gap)
        local room = w - S(4)
        local cols = math.max(1, math.floor((room + gap) / (S(CARD.min_w) + gap)))
        local card_w = math.floor((room - gap * (cols - 1)) / cols)
        local card_h = math.floor(card_w * 9 / 16) + S(CARD.text_h)
        if cfg.mode == 'list' then
            -- the list: a short row each, only those in view drawn
            local row_h, rgap = S(CARD.row_h), S(6)
            for i, a in ipairs(list) do
                local cy = oy + at + (i - 1) * (row_h + rgap)
                if cy + row_h >= oy + scroll - S(40) and cy <= oy + scroll + view_h + S(40) then
                    C.fade(fade_in(i0 + i, 0.02))
                    local ok, err = pcall(list_row, dl, a, ox + S(2), cy, room, row_h)
                    if not ok then C.fail('row', err) end
                    C.fade(1)
                end
            end
            return at + #list * (row_h + rgap)
        end
        if #list < cols then
            -- a short list: each addon a row as wide as the page
            local row_h = S(CARD.wide_h)
            for i, a in ipairs(list) do
                C.fade(fade_in(i0 + i, 0.05))
                local ok, err = pcall(wide_card, dl, a, ox + S(2), oy + at + (i - 1) * (row_h + gap), room, row_h)
                if not ok then C.fail('card', err) end
                C.fade(1)
            end
            return at + #list * (row_h + gap)
        end
        for i, a in ipairs(list) do
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            local cx, cy = ox + S(2) + col * (card_w + gap), oy + at + row * (card_h + gap)
            if cy + card_h >= oy + scroll - S(40) and cy <= oy + scroll + view_h + S(40) then
                C.fade(fade_in(i0 + i, 0.03))
                local ok, err = pcall(card, dl, a, cx, cy, card_w, card_h)
                if not ok then C.fail('card', err) end
                C.fade(1)
            end
        end
        return at + math.ceil(#list / cols) * (card_h + gap)
    end

    local function grid_page(dl, ox, oy, w, view_h, scroll)
        local at = 0
        local query = st.query[1] or ''
        if st.view == 'bundled' then return bundled_page(dl, ox, oy, w) end
        if st.view == 'downloads' then return C.DL.page(dl, ox, oy, w, st.query[1]) end
        if D.state ~= 'ready' then
            -- no catalog yet: on its way, or it couldn't be had
            if D.fetching then empty(dl, ox, oy + S(70), w - S(4), 'Looking for addons...', D.origin:gsub('^%a+://', ''))
            else empty(dl, ox, oy + S(70), w - S(4), "The catalog couldn't be read.", tostring(D.why or D.fetch_why or '')) end
            return S(240)
        end
        local by = C.sort_now()
        local kind = st.kind
        local framework = kind ~= 'dat' and st.framework or nil
        local list = D.filter(st.view, st.compat, query, framework, by, kind)
        local searching = query:gsub('%s', '') ~= ''
        local front = st.view == 'all' and kind == nil and st.compat == nil and st.framework == nil and not searching and by == 'recommended'
        -- (the store's front, with its featured card, is the recommended order's: in another the featured addon is in its
        -- place among the rest)
        local feat, why = nil, nil
        if front then feat, why = D.featured() end
        if feat then
            -- (the featured addon has the large card: it isn't shown again among the cards under it)
            for i = #list, 1, -1 do if list[i] == feat then table.remove(list, i) end end
            C.fade(fade_in(1))
            local ok, h = pcall(featured, dl, feat, ox + S(2), oy + at, w - S(4), why)
            if not ok then C.fail('featured', h) h = S(168) end
            at = at + h + S(16)
            C.fade(1)
        end
        local noun = kind == 'dat' and 'DAT mod' or kind == 'plugin' and 'plugin' or 'addon'
        local function count_of(n) return n .. ' ' .. noun .. (n == 1 and '' or 's') end
        -- the heading over the cards: what is shown, and how many
        local heading = st.view == 'installed' and 'INSTALLED' or st.view == 'updates' and 'UPDATES' or (feat and 'MORE ADDONS' or 'ALL ' .. noun:upper() .. 'S')
        local heading_col, heading_icon = nil, nil
        local server = st.compat and D.server_name(st.compat) or nil
        if server and st.view == 'all' then heading, heading_icon = 'FOR ' .. server:upper(), L.CP.server end
        if searching then heading, heading_col, heading_icon = 'SEARCH', nil, L.CP.search end
        local count = count_of(#list) -- (the cards under this heading)
        if server and heading_icon ~= L.CP.server then count = count .. ', for ' .. server end -- (said once: a heading may name it)
        if framework then count = count .. ', ' .. (framework == 'vanacore' and 'VanaCore' or framework == 'ashita' and 'Ashita' or 'Windower') end
        at = section_heading(dl, ox, oy, at, w, heading, count, heading_col, heading_icon)
        if #list == 0 and feat then return at end
        if #list == 0 then
            local line, sub = 'No ' .. noun .. 's here yet.', nil
            if searching then line, sub = 'Nothing matches "' .. query .. '".', 'Try a shorter word, or look in Browse.'
            elseif st.view == 'updates' then line, sub = 'Everything is up to date.', nil
            elseif st.view == 'installed' then line, sub = 'Nothing from the store is installed yet.', kind ~= 'dat' and 'Addons you install show here, with their switches.' or nil
            elseif server and kind ~= 'dat' then line, sub = 'Nothing on FFXIPS for ' .. server .. ' yet.', nil end
            empty(dl, ox, oy + at + S(20), w - S(4), line, sub)
            return at + S(160)
        end
        return card_rows(dl, list, ox, oy, at, w, view_h, scroll, 0)
    end

    ---------------------------------------------------------------------------
    -- An addon's own page
    ---------------------------------------------------------------------------

    local function fact(dl, x, y, w, name, value, color)
        U.text(dl, x, y, name, P.faint, F.text, T.small)
        U.text(dl, x + w - U.measure(value, F.semi, T.small), y, value, color or P.text, F.semi, T.small)
        return S(25)
    end

    -- the description: paragraphs, lines that start with "- " as a list with small round bullets, and tables
    local function description(dl, x, y, w, text)
        local cy = y
        local lines, n = {}, 1
        for line in (text .. '\n'):gmatch('(.-)\n') do lines[#lines + 1] = line end
        while lines[n] do
            local para = lines[n]
            local grid, after = TB.read(lines, n)
            if grid then
                cy = cy + S(2) + TB.draw(dl, x, cy + S(2), w, grid) + S(6)
                n = after - 1
            elseif para:match('^%s*$') then
                cy = cy + S(8)
            else
                local bullet = para:match('^%s*[-*]%s+(.*)$')
                local tx, tw = x, w
                if bullet then
                    tx, tw = x + S(14), w - S(14)
                    dl:AddCircleFilled({ x + S(4), cy + S(9) }, S(2), u32(P.accent), 12)
                end
                for _, line in ipairs(U.wrap(bullet or para, F.text, T.small, tw)) do
                    U.text(dl, tx, cy, line, mix(P.text, P.dim, 0.2), F.text, T.small)
                    cy = cy + S(19)
                end
                cy = cy + S(3)
            end
            n = n + 1
        end
        return cy - y
    end

    -- a few lines of small print in the right column; returns where they end
    local function note(dl, x, y, w, text, color)
        for _, line in ipairs(U.wrap(text, F.text, T.small, w)) do
            U.text(dl, x, y, line, color or P.dim, F.text, T.small)
            y = y + S(17)
        end
        return y
    end

    -- the banner on the page of an addon that can't work on retail; returns how tall it is
    local function retail_banner(dl, x, y, w)
        local lines = U.wrap(D.NO_RETAIL, F.semi, T.small, w - S(58))
        local h = #lines * S(18) + S(20)
        dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.warn, 0.12), S(10))
        dl:AddRect({ x, y }, { x + w, y + h }, u32(P.warn, 0.7), S(10), 15, 1)
        G.icon(dl, x + S(24), y + h / 2, L.CP.warn, P.warn, T.body)
        for i, line in ipairs(lines) do U.text_mid(dl, x + S(44), y + S(10) + (i - 0.5) * S(18), line, P.text, F.semi, T.small) end
        return h
    end

    local function detail_page(dl, a, ox, oy, w)
        local room = w - S(4)
        local x = ox + S(2)
        local at = 0
        local back = st.view == 'installed' and 'Installed' or st.view == 'updates' and 'Updates' or 'Browse'
        if L.link(dl, '##vs_back', x, oy + at + S(9), back, { icon = L.CP.back, size = T.small, font = F.semi }) then C.close_detail() end
        at = at + S(26)
        -- the picture, as a banner the page's width and of one height whatever the picture's shape, over a dim copy of
        -- itself that fills what it leaves. A click shows the next one.
        local n = math.max(1, math.min(st.shot or 1, math.max(1, #a.shots)))
        local shot = a.shots[n]
        local tex, tex_at, tex_w, tex_h = nil, nil, nil, nil
        if shot then tex, tex_at, tex_w, tex_h = D.picture(shot.url, shot.stamp) end
        local iw, ih = tex and (tex_w or shot.w), tex and (tex_h or shot.h)
        local px, py, pw, ph = x, oy + at, room, math.floor(math.min(S(300), room * 9 / 16) + 0.5)
        local r = S(12)
        local hkey = '##vs_hero'
        local hv = hover_of(hkey)
        dl:AddRectFilled({ px, py }, { px + pw, py + ph }, u32(P.well), r)
        if tex then
            local fade = U.ease((U.clock() - math.max(tex_at, st.shot_at or 0)) / 0.25)
            local fits = math.abs((iw / math.max(1, ih)) / ((pw - 2) / math.max(1, ph - 2)) - 1) < 0.04
            if fits then
                -- (its shape is the banner's: drawn to its rounded corners)
                L.cover(dl, tex, iw, ih, px + 1, py + 1, pw - 2, ph - 2, fade, r - 1)
            else
                L.cover(dl, tex, iw, ih, px + 1, py + 1, pw - 2, ph - 2, 0.22 * fade, r - 1)
                dl:AddRectFilled({ px, py }, { px + pw, py + ph }, u32(P.well, 0.35), r)
                L.contain(dl, tex, iw, ih, px + 1, py + 1, pw - 2, ph - 2, fade)
            end
        else
            L.placeholder(dl, px, py, pw, ph, a.title, 1, r)
        end
        dl:AddRect({ px, py }, { px + pw, py + ph }, u32(mix(P.line, P.accent, #a.shots > 1 and 0.7 * hv or 0)), r, 15, 1)
        if #a.shots > 1 then
            -- where it is among them: a dot each, the one shown lit, on a dark pill at the bottom
            local dot, gap = S(6), S(7)
            local dw = #a.shots * dot + (#a.shots - 1) * gap + S(16)
            local dx, dy = px + (pw - dw) / 2, py + ph - S(12) - S(16)
            dl:AddRectFilled({ dx, dy }, { dx + dw, dy + S(16) }, u32(P.ink, 0.7), S(8))
            for i = 1, #a.shots do
                local cx = dx + S(8) + (i - 1) * (dot + gap) + dot / 2
                dl:AddCircleFilled({ cx, dy + S(8) }, dot / 2, u32(i == n and P.accent or P.dim, i == n and 1 or 0.7), 12)
            end
            imgui.SetCursorScreenPos({ px, py })
            local pressed, hovered = U.hit(hkey, pw, ph, r)
            if hovered then G.tip('Picture ' .. n .. ' of ' .. #a.shots .. '. Click for the next.') end
            if pressed then st.shot, st.shot_at = n % #a.shots + 1, U.clock() end
        end
        at = at + ph + S(18)
        -- a bar under it: which server, its name and who made it on the left; its badge and its button on the right
        -- (on a pane of the tabs' glass: the accent fading left to right, a shine over its top)
        local gy, gh, gr = oy + at, S(68), S(12)
        L.glass(dl, x, gy, room, gh, gr)
        local x0 = x
        x = x + S(18)
        local by_ = gy + S(11)
        local bcy = gy + gh / 2
        local right = x0 + room - S(18)
        local aw_ = primary_width(a, true)
        if aw_ > 0 then primary_action(dl, a, '##vs_detail_act', right - aw_, bcy, true) right = right - aw_ - S(14) end
        local slabel, stip, skind = status_of(a, false)
        if slabel then
            local cw, ch = L.chip_size(slabel)
            status_chip(dl, right - cw, bcy - ch / 2, a, false, '##vs_detail_why')
            right = right - cw - S(14)
        end
        if a.server_key then
            local col = a.fit == 'here' and P.cyan or nil
            G.icon(dl, x + S(6), by_ + S(9), L.CP.server, col or P.accent2, T.tiny)
            L.label(dl, x + S(17), by_ + S(9), 'FOR ' .. D.server_name(a.server_key):upper(), col)
        else
            L.label(dl, x, by_ + S(9), a.no_retail and 'PRIVATE SERVERS' or 'ANY SERVER')
        end
        local tw_ = right - x - S(10)
        -- after the name, on the middle of its letters: who made it (a small figure before the name) and its framework
        -- as a pill
        local fw_label = a.framework_name ~= '' and a.framework_name:upper() or nil
        local fw_w = fw_label and (L.chip_size(fw_label)) or 0
        local au_w = a.author ~= '' and (S(16) + U.measure(a.author, F.semi, T.small)) or 0
        local meta_w = au_w + fw_w + ((au_w > 0 and fw_w > 0) and S(14) or 0)
        if meta_w > tw_ * 0.5 then au_w, meta_w = 0, fw_w end -- (no room: the framework alone)
        local title = U.fit(a.title, F.dispb, T.title, tw_ - (meta_w > 0 and meta_w + S(18) or 0))
        U.text(dl, x, by_ + S(16), title, P.text, F.dispb, T.title)
        local mx, mcy = x + U.measure(title, F.dispb, T.title) + S(18), by_ + S(32)
        if au_w > 0 then
            G.icon(dl, mx + S(5), mcy, L.CP.user, P.faint, T.tiny)
            U.text_mid(dl, mx + S(16), mcy, a.author, P.dim, F.semi, T.small)
            mx = mx + au_w + S(14)
        end
        if fw_label then
            local _, ch = L.chip_size(fw_label)
            L.chip(dl, mx, mcy - ch / 2, fw_label, 'quiet')
        end
        x = x0
        at = at + gh + S(20)
        if a.no_retail then at = at + retail_banner(dl, x, oy + at, room) + S(18) end
        -- under it, split: its notes and facts on the left, about it on the right
        local side = math.max(S(240), math.floor(room * 0.34))
        local sx, sw = x, side
        py = oy + at
        L.label(dl, sx, py + S(8), 'DETAILS')
        local cy = py + S(26)
        local job = C.jobs[a.slug]
        local refused = job and job.state == 'refused'
        if a.locked and a.have == nil then
            -- why there is no button, said once
            cy = note(dl, sx, cy, sw, LOCKED[a.locked][2]) + S(8)
        end
        if refused then
            cy = note(dl, sx, cy, sw, job.why, P.danger) + S(8)
        elseif a.foreign then
            cy = note(dl, sx, cy, sw, a.takeover and FOREIGN_TAKE or FOREIGN, P.faint)
            if a.takeover and not a.behind and not job then
                -- (up to date already: the takeover is offered all the same, quietly; behind, it is the button above)
                cy = cy + S(6)
                local bw = L.action_w('Take over', 96)
                if L.action(dl, '##vs_detail_take', sx, cy + S(12), bw, 'Take over', { kind = 'ghost' }) then C.ask_takeover(a) end
                cy = cy + S(24)
            end
            cy = cy + S(12)
        end
        local second = elsewhere_text(a)
        if second and not refused then cy = note(dl, sx, cy, sw, second) + S(8) end
        if a.unreviewed and not refused then
            -- (said once here, plainly; the badge above names it, and the warning comes before any download)
            cy = note(dl, sx, cy, sw, UNREVIEWED, P.faint) + S(10)
        end
        if a.fit == 'other' and D.here and not refused and not a.no_retail then cy = note(dl, sx, cy, sw, other_text(a)) + S(10) end
        if not a.trusted and a.locked ~= 'denied' and not refused then
            -- what the site's scan found in an addon nobody has reviewed: the one to notice in brighter ink
            local strong, rest = D.flag_lines(a)
            if strong then cy = note(dl, sx, cy, sw, strong, P.dim) + S(6) end
            if rest then cy = note(dl, sx, cy, sw, rest, P.faint) + S(6) end
            if strong or rest then cy = cy + S(4) end
        end
        cy = cy + fact(dl, sx, cy, sw, 'Version', a.version ~= '' and a.version or '-')
        if a.have then cy = cy + fact(dl, sx, cy, sw, 'You have', tostring(a.have), a.update and P.accent or P.cyan) end
        if a.framework_name ~= '' then cy = cy + fact(dl, sx, cy, sw, a.mod and 'Type' or 'Framework', a.framework_name) end
        if a.package.size > 0 then cy = cy + fact(dl, sx, cy, sw, 'Size', D.size_text(a.package.size)) end
        local added = a.created_at:sub(1, 10)
        if added ~= '' and added ~= a.updated then cy = cy + fact(dl, sx, cy, sw, 'Added', D.date_text(added)) end
        if a.updated ~= '' then cy = cy + fact(dl, sx, cy, sw, 'Updated', D.date_text(a.updated)) end
        if a.github then
            -- where a mirrored listing came from: the repository, then its release and commit under it
            local g = a.github
            local second_line = (g.tag or '') .. ((g.tag and g.commit) and '  ' or '') .. (g.commit or '')
            U.text(dl, sx, cy, 'Source', P.faint, F.text, T.small)
            local first = U.fit(g.repo or second_line, F.semi, T.small, sw - S(60))
            U.text(dl, sx + sw - U.measure(first, F.semi, T.small), cy, first, P.dim, F.semi, T.small)
            if g.repo and second_line ~= '' then
                cy = cy + S(17)
                second_line = U.fit(second_line, F.text, T.tiny, sw)
                U.text(dl, sx + sw - U.measure(second_line, F.text, T.tiny), cy, second_line, P.faint, F.text, T.tiny)
            end
            cy = cy + S(25)
        end
        if a.update_in_review then cy = cy + fact(dl, sx, cy, sw, 'In review', a.pending_version or 'a new version', P.dim) end
        if a.downloads then cy = cy + fact(dl, sx, cy, sw, 'Downloads', D.count_text(a.downloads)) end
        if a.page and L.link(dl, '##vs_page', sx, cy + S(10), 'View on FFXIPS', { icon = L.CP.link, icon_after = true, size = T.small, font = F.semi,
            color = P.accent, tip = a.page }) then C.open_page(a.page) end
        cy = cy + S(24)
        -- about it, beside them
        local ax = x + side + S(28)
        local aw = math.min(room - side - S(28), S(720))
        L.label(dl, ax, py + S(8), 'ABOUT')
        local ay = py + S(26)
        ay = ay + description(dl, ax, ay, aw, a.description)
        if (a.notes or '') ~= '' then
            L.label(dl, ax, ay + S(20), 'PATCH NOTES')
            ay = ay + S(38)
            ay = ay + description(dl, ax, ay, aw, a.notes)
        end
        return math.max(cy, ay) - oy + S(12)
    end

    ---------------------------------------------------------------------------
    -- The main area: one scrolling page
    ---------------------------------------------------------------------------

    function V.main(dl, x, y, w, h, t, dt)
        imgui.SetCursorScreenPos({ x, y })
        -- 256: NavFlattened, so the controller's focus moves through the cards as through the window's own
        if imgui.BeginChild('##vs_main', { w, h }, 256, 0) then
            local ok, err = pcall(function ()
                local cdl = imgui.GetWindowDrawList()
                local ox, oy = imgui.GetCursorScreenPos()
                if st.scroll_top then
                    imgui.SetScrollY(0)
                    st.scroll_top = nil
                elseif st.scroll_to then
                    imgui.SetScrollY(S(st.scroll_to)) -- (a test's: how far down the page, in the window's own units)
                    st.scroll_to = nil
                end
                local scroll = imgui.GetScrollY()
                local inner = w - S(10)
                local used
                local a = st.detail and D.by_slug[st.detail] or nil
                if a then
                    C.fade(U.ease((U.clock() - (st.detail_at or 0)) / 0.2))
                    used = detail_page(cdl, a, ox, oy, inner)
                    C.fade(1)
                else
                    used = grid_page(cdl, ox, oy, inner, h, scroll)
                end
                imgui.SetCursorScreenPos({ ox, oy + used })
                imgui.Dummy({ 1, S(6) })
                -- the page slips under a soft edge at the top and the bottom, where there is more of it
                local top, edge = oy + scroll, S(14)
                local more = math.max(0, math.min(1, (used + S(6) - scroll - h) / edge))
                local over = math.max(0, math.min(1, scroll / edge))
                C.fade(1)
                if over > 0 then
                    cdl:AddRectFilledMultiColor({ x, top }, { x + inner + S(4), top + edge }, u32(P.bg, over), u32(P.bg, over), u32(P.bg, 0), u32(P.bg, 0))
                end
                if more > 0 then
                    cdl:AddRectFilledMultiColor({ x, top + h - edge }, { x + inner + S(4), top + h }, u32(P.bg, 0), u32(P.bg, 0), u32(P.bg, more), u32(P.bg, more))
                end
                if C.pad_on then
                    local _, _, _, ry = PAD.stick()
                    if math.abs(ry) > 0 then imgui.SetScrollY(math.max(0, scroll - ry * S(900) * dt)) end
                end
            end)
            if not ok then C.fail('page', err) end
        end
        imgui.EndChild()
        C.fade(1)
    end

    ---------------------------------------------------------------------------
    -- Settings
    ---------------------------------------------------------------------------

    local ROW, LBL = 28, 110 -- (a row's height, and where its control starts after its name)

    -- The main menu's Addons button, which opens the store: VanaCore's [client] mainmenu.addons, on unless it's 0 (looked
    -- at once a second while the settings are open)
    local menu_at, menu_on
    local function menu_button()
        local now = vana.time.clock()
        if menu_at == nil or now - menu_at > 1 or now < menu_at then
            local ok, v = pcall(vana.config.get, 'client', 'mainmenu.addons')
            menu_at, menu_on = now, not (ok and tonumber(v or '') == 0)
        end
        return menu_on
    end
    local function set_menu_button(on)
        pcall(vana.config.set, 'client', 'mainmenu.addons', on and '1' or '0')
        menu_at, menu_on = vana.time.clock(), on
    end

    function V.settings(dl, x, y, w, h)
        U.panel(dl, x, y, w, h, P.glass, 1, S(10), P.line)
        local cx, cw = x + S(16), math.min(w - S(32), S(520))
        local col = cx + S(LBL)
        local cy = G.section(dl, cx, y + S(10), cw, 'LOOK', L.CP.sliders)
        local function label(text, ry) U.text_mid(dl, cx, ry + S(ROW) / 2, text, P.dim, F.text, T.small) end
        label('Theme', cy)
        local themes = {}
        for _, th in ipairs(U.THEMES) do themes[#themes + 1] = { id = th.id, name = th.name } end
        local pick = G.dropdown(dl, '##vs_theme', col, cy + S(ROW) / 2, S(200), themes, cfg.theme)
        if pick ~= cfg.theme then
            cfg.theme = pick
            L.apply(pick)
            C.save()
        end
        cy = cy + S(ROW)
        label('Size', cy)
        local auto = (cfg.scale or 0) == 0
        local auto_w = S(G.SWITCH_W) + S(8) + U.measure('Fit the screen', F.text, T.small)
        local track = cw - S(LBL) - auto_w - S(16)
        local v, moved, released = G.slider(dl, '##vs_scale', col, cy + S(ROW) / 2, track, st.scale_edit or C.scale_now(), 60, 250, '%.0f%%', 5)
        if moved then st.scale_edit = v end
        if released and st.scale_edit then
            cfg.scale = st.scale_edit
            st.scale_edit = nil
            C.save()
        end
        local on = G.switch(dl, '##vs_auto', cx + cw - auto_w, cy + S(ROW) / 2, 'Fit the screen', auto)
        if on ~= auto then
            cfg.scale = on and 0 or C.scale_now()
            C.save()
        end
        cy = cy + S(ROW)
        label('Opacity', cy)
        local ov, omoved, oreleased = G.slider(dl, '##vs_opacity', col, cy + S(ROW) / 2, track, cfg.opacity, 40, 100, '%.0f%%', 1)
        if omoved then cfg.opacity = math.floor(ov + 0.5) end
        if oreleased then C.save() end
        cy = cy + S(ROW) + S(8)
        cy = G.section(dl, cx, cy, cw, 'CONTROLLER', L.CP.gamepad)
        local pad_on = PAD.enabled()
        local nv = G.switch(dl, '##vs_pad', cx, cy + S(ROW) / 2, 'Move through the store with a controller (every addon window)', pad_on)
        if nv ~= pad_on then PAD.set_enabled(nv) end
        cy = cy + S(ROW) + S(8)
        cy = G.section(dl, cx, cy, cw, 'MAIN MENU', L.CP.list)
        local menu_on = menu_button()
        local mv = G.switch(dl, '##vs_menu', cx, cy + S(ROW) / 2, 'Addons button in the main menu, under Config', menu_on)
        if mv ~= menu_on then set_menu_button(mv) end
        cy = cy + S(ROW) + S(8)
        cy = G.section(dl, cx, cy, cw, 'ABOUT', L.CP.info) + S(4)
        local about = 'VanaStore ' .. tostring(C.version) .. '. Addons are listed, checked and hosted by ffxiprivateservers.com; '
            .. 'the store installs only what that list names, and only when the download matches its checksum.'
        note(dl, cx, cy, cw, about, P.dim)
    end

    ---------------------------------------------------------------------------
    -- The footer
    ---------------------------------------------------------------------------

    function V.footer(dl, x, y, w, h)
        local cy = y + h / 2
        local a = st.detail and D.by_slug[st.detail] or nil
        local url = (a and a.page) or 'https://ffxiprivateservers.com/addons'
        if L.link(dl, '##vs_powered', x, cy, 'Powered by FFXIPrivateServers.com', { size = T.tiny, color = P.faint, tip = url }) then C.open_page(url) end
        local status
        if D.fetching then status = 'Looking for addons...'
        elseif D.state ~= 'ready' then status = "Couldn't read the catalog"
        elseif D.source == 'kept' then status = 'Offline: catalog of ' .. D.date_text((D.generated or ''):sub(1, 10))
        else status = 'Catalog of ' .. D.date_text((D.generated or ''):sub(1, 10)) end
        local sw = U.measure(status, F.text, T.tiny)
        U.text_mid(dl, x + w - sw - S(16), cy, status, (D.state ~= 'ready' and not D.fetching) and P.danger or P.faint, F.text, T.tiny)
    end

    return V
end
