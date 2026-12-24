-- Markdown tables in an addon's description: finding one among its lines, and drawing it. A table is a row of names, a
-- row of dashes under it, and the rows after; its columns share the width there is, and a long cell wraps in its own.
local U = require('ui')
local P, F, T = U.P, U.fonts(), U.sizes()
local S, u32, mix = U.S, U.u32, U.mix

local M = {}

local PAD_X, PAD_Y, LINE = 10, 5, 19 -- (round a cell's words, and a line of them)

-------------------------------------------------------------------------------
-- Reading one
-------------------------------------------------------------------------------

local function trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end

-- a row's cells: what is between its bars (the ones at its ends may be left out; "\|" is a bar in the words)
local function split(line)
    line = trim(line):gsub('\\|', '\1'):gsub('^|', ''):gsub('|$', '')
    local cells = {}
    for cell in (line .. '|'):gmatch('([^|]*)|') do
        cells[#cells + 1] = trim((cell:gsub('\1', '|'):gsub('<[bB][rR]%s*/?>', '\n')))
    end
    return cells
end

-- the row of dashes: each column's side ("---" and ":--" left, ":-:" the middle, "--:" right), or nil if it isn't one
local function sides(line)
    if not line or not line:find('|', 1, true) or not line:find('-', 1, true) or line:find('[^|:%-%s]') then return nil end
    local out = split(line)
    for i, cell in ipairs(out) do
        local left, right = cell:match('^(:?)%-+(:?)$')
        if not left then return nil end
        out[i] = right == '' and 'left' or left == '' and 'right' or 'center'
    end
    return out
end

-- The table that starts at lines[at], and the line after it; nil if none does. Every row comes out as long as the
-- widest of the first two: a short one is filled with empty cells, and what a long one has over stays in its last (a
-- bar the author meant as a word, "on|off").
function M.read(lines, at)
    if not lines[at]:find('|', 1, true) then return nil end
    local side = sides(lines[at + 1])
    if not side then return nil end
    local head = split(lines[at])
    local cols = math.max(#head, #side)
    local function even(row)
        for i = #row + 1, cols do row[i] = '' end
        if #row > cols then
            row[cols] = table.concat(row, ' | ', cols)
            for i = #row, cols + 1, -1 do row[i] = nil end
        end
        return row
    end
    local t = { cols = cols, side = side, head = even(head), rows = {} }
    if table.concat(t.head) == '' then t.head = nil end -- (names left empty: no row for them)
    at = at + 2
    -- (a line with no bar is a row of one cell between two rows, and after the last one what follows the table)
    local function row_at(n) return lines[n] ~= nil and lines[n]:find('|', 1, true) ~= nil end
    while row_at(at) or (row_at(at + 1) and lines[at]:match('%S') and not sides(lines[at + 2])) do
        t.rows[#t.rows + 1] = even(split(lines[at]))
        at = at + 1
    end
    return t, at
end

-------------------------------------------------------------------------------
-- Laying it out
-------------------------------------------------------------------------------

-- a cell's lines, none wider than w: wrapped at its spaces, and a word too long for a line cut between letters
local function cell_lines(text, font, w)
    local out = {}
    for part in (text .. '\n'):gmatch('(.-)\n') do
        for _, line in ipairs(U.wrap(part, font, T.small, w)) do
            if U.measure(line, font, T.small) > w then
                local piece = ''
                for letter in line:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
                    if piece ~= '' and U.measure(piece .. letter, font, T.small) > w then
                        out[#out + 1] = piece
                        piece = ''
                    end
                    piece = piece .. letter
                end
                line = piece
            end
            out[#out + 1] = line
        end
    end
    return out
end

-- The columns' widths, `room` in all. Each has what its longest cell needs if that fits, the last taking what's over.
-- If not, the wide ones are brought down to one width between them and wrap, none narrower than its longest word while
-- the words fit (a word that would take most of the table, a web address, is cut instead).
local function share(low, high, room)
    local function widths(cap)
        local out, sum = {}, 0
        for i = 1, #high do
            out[i] = math.max(low[i], math.min(high[i], cap))
            sum = sum + out[i]
        end
        return out, sum
    end
    local a, b = 0, room
    for _ = 1, 24 do
        local mid = (a + b) / 2
        local _, sum = widths(mid)
        if sum > room then b = mid else a = mid end
    end
    return (widths(a))
end
local function columns(t, room)
    local words, whole, none = {}, {}, {}
    local words_w, whole_w = 0, 0
    local function look(row, font)
        for i, cell in ipairs(row) do
            for part in cell:gmatch('[^\n]+') do whole[i] = math.max(whole[i], math.ceil(U.measure(part, font, T.small))) end
            for word in cell:gmatch('%S+') do words[i] = math.max(words[i], math.ceil(U.measure(word, font, T.small))) end
        end
    end
    for i = 1, t.cols do words[i], whole[i], none[i] = S(8), S(8), 0 end
    if t.head then look(t.head, F.semi) end
    for _, row in ipairs(t.rows) do look(row, F.text) end
    local most = room * math.max(0.4, 1 / t.cols)
    for i = 1, t.cols do
        words[i] = math.min(words[i], most)
        words_w, whole_w = words_w + words[i], whole_w + whole[i]
    end
    if whole_w <= room then
        whole[t.cols] = whole[t.cols] + room - whole_w
        return whole
    end
    if words_w <= room then return share(words, whole, room) end
    return share(none, words, room)
end

-------------------------------------------------------------------------------
-- Drawing it
-------------------------------------------------------------------------------

-- Draws a table w wide with its top left at x, y; returns how tall it is.
function M.draw(dl, x, y, w, t)
    local pad = math.min(S(PAD_X), w / t.cols / 8) -- (many columns in a narrow window: less between them)
    local widths = columns(t, w - pad * 2 * t.cols)
    local rows, h = {}, 0
    local function add(row, font, color)
        local r = { font = font, color = color, cells = {}, top = h }
        local most = 1
        for i, cell in ipairs(row) do
            r.cells[i] = cell_lines(cell, font, widths[i])
            most = math.max(most, #r.cells[i])
        end
        h = h + most * S(LINE) + S(PAD_Y) * 2
        r.bottom = h
        rows[#rows + 1] = r
    end
    if t.head then add(t.head, F.semi, P.text) end
    for _, row in ipairs(t.rows) do add(row, F.text, mix(P.text, P.dim, 0.2)) end

    local round = S(8)
    dl:AddRectFilled({ x, y }, { x + w, y + h }, u32(P.card, 0.45), round)
    if t.head then
        local corners = #rows == 1 and 240 or 48 -- (all of them, or the top two)
        dl:AddRectFilled({ x, y }, { x + w, y + rows[1].bottom }, u32(P.card_hi, 0.9), round, corners)
    end
    for n, r in ipairs(rows) do
        if n > 1 then dl:AddLine({ x, y + r.top }, { x + w, y + r.top }, u32(P.line), 1) end
        local cx = x
        for i, lines in ipairs(r.cells) do
            for k, line in ipairs(lines) do
                local over = widths[i] - U.measure(line, r.font, T.small)
                local tx = cx + pad + (t.side[i] == 'right' and over or t.side[i] == 'center' and over / 2 or 0)
                U.text_mid(dl, tx, y + r.top + S(PAD_Y) + (k - 0.5) * S(LINE), line, r.color, r.font, T.small)
            end
            cx = cx + widths[i] + pad * 2
        end
    end
    dl:AddRect({ x, y }, { x + w, y + h }, u32(P.line), round, 15, 1)
    return h
end

return M
