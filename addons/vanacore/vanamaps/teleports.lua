-- The place under the cursor in a teleport list (a Home Point crystal's, and the game's others): the game shows it on its
-- own map as you go down the list. Read from the client as it runs, nothing written.
--
-- The game's map window has, only while such a list is up, the table of every place there is to teleport to (+0x6BC: 20
-- lists of 32 rows of 20 bytes), and the one shown (+0x6C0 its kind, +0x6C2 its number; 0xFFFF with none). A row:
--   +0 uint16 number    +2 uint16 kind (0: Home Points)    +4 uint16 zone (0: an empty row)    +6 uint8 floor
--   +8 int32 x, +12 int32 y (the map plane), +16 int32 height, each in thousandths
local mem = vana.memory

local M = { HOME_POINT = 0, NONE = 0xFFFF }

-- what the list calls as its cursor moves: mov ecx,[the map window]; test ecx,ecx; je; mov eax,[esp+4]; mov dx,[eax+2];
-- mov ax,[eax]; push edx; push eax; call <show it>
local SIG = '8B 0D ?? ?? ?? ?? 85 C9 74 12 8B 44 24 04 66 8B 50 02 66 8B 00 52 50 E8'
local TABLE, KIND, NUMBER = 0x6BC, 0x6C0, 0x6C2
local ROWS, ROW = 20 * 32, 20

local window_at = nil -- where the game keeps its map window's address (false: this client isn't the one this was written for)

-- whether the client has what this reads
function M.ready()
    if window_at == nil then
        local at = mem.find('FFXiMain.dll', 0, SIG, 0, 0)
        window_at = at ~= nil and at ~= 0 and mem.read_uint32(at + 2) or false
        if window_at == 0 then window_at = false end
    end
    return window_at ~= false
end

-- The kind and number of the place shown (M.NONE with none), or nil with no teleport list up
function M.shown()
    if not M.ready() then return nil end
    local window = mem.read_uint32(window_at)
    if window == nil or window == 0 then return nil end
    local rows = mem.read_uint32(window + TABLE)
    if rows == nil or rows == 0 then return nil end
    return mem.read_uint16(window + KIND), mem.read_uint16(window + NUMBER)
end

-- That place: { zone, floor, x, y, h }, or nil
function M.place(kind, number)
    if not M.ready() then return nil end
    local window = mem.read_uint32(window_at)
    local rows = window ~= nil and window ~= 0 and mem.read_uint32(window + TABLE) or 0
    if rows == nil or rows == 0 then return nil end
    for i = 0, ROWS - 1 do
        local row = rows + i * ROW
        local zone = mem.read_uint16(row + 4)
        if zone ~= 0 and mem.read_uint16(row) == number and mem.read_uint16(row + 2) == kind then
            return { zone = zone, floor = mem.read_uint8(row + 6), x = mem.read_int32(row + 8) / 1000, y = mem.read_int32(row + 12) / 1000,
                h = mem.read_int32(row + 16) / 1000 }
        end
    end
    return nil
end

return M
