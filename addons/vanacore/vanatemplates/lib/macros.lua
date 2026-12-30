--[[
The macros of the book and set the player is on.

  macros.ready()          false when they can't be read on this version of the game
  macros.held()           'ctrl' or 'alt' while the game has that bar up, nil for neither
  macros.name('ctrl', 1)  a macro's name, '' for none. 1 to 10: the keys 1 to 9, then 0
  macros.lines('alt', 3)  its lines that aren't empty

The keys stay the game's: it runs the macro whether or not its own bar is drawn.
--]]

local macros = {}

-- The game keeps the set in one block: 4 bytes, then 20 macros (Ctrl's ten, then Alt's) of 380 bytes. Each is 4 bytes,
-- six lines of 61, then its name. The function that makes the block (it asks for 2360h bytes) says where it is.
local MAKER = 'A1 ?? ?? ?? ?? 85 C0 75 26 68 60 23 00 00 E8'
local HEAD, SIZE, LINE_AT, LINE_SIZE, LINES, NAME_AT, NAME_SIZE = 4, 380, 4, 61, 6, 370, 9
local WINDOWS = { mcr1pall = 'ctrl', mcr1long = 'ctrl', mcr2pall = 'alt', mcr2long = 'alt' }

local holder -- the address that holds the block's address; false when it wasn't found

local function block()
    if holder == nil then
        local at = vana.memory.find('FFXiMain.dll', 0, MAKER, 1)
        holder = at ~= 0 and vana.memory.read_uint32(at) or false
        if not holder then vana.log('the macros weren\'t found: the game\'s own macro bar stays') end
    end
    local address = holder and vana.memory.read_uint32(holder) or 0
    return address ~= 0 and address or nil
end

local function macro(bar, key)
    local at = block()
    return at and at + HEAD + ((bar == 'alt' and 10 or 0) + key - 1) * SIZE
end

local function text(at, size)
    return vana.encoding.from_shift_jis(vana.memory.read_string(at, size) or '')
end

function macros.ready()
    return block() ~= nil
end

function macros.held()
    for _, name in ipairs(vana.gameui.windows()) do
        if WINDOWS[name] then return WINDOWS[name] end
    end
end

function macros.name(bar, key)
    local at = macro(bar, key)
    return at and text(at + NAME_AT, NAME_SIZE) or ''
end

function macros.lines(bar, key)
    local at, lines = macro(bar, key), {}
    for i = 0, at and LINES - 1 or -1 do
        local line = text(at + LINE_AT + i * LINE_SIZE, LINE_SIZE)
        if line ~= '' then lines[#lines + 1] = line end
    end
    return lines
end

return macros
