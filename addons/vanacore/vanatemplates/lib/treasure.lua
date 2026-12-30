--[[
The treasure pool.

  treasure.list()             what's in it, the oldest first: { slot, id, name, left, mine, lot, lot_name }
                              left: seconds until it's given out. mine: your lot, 'pass', or nil for neither
  treasure.lot(item)          lots on one, treasure.pass(item) passes. true, or false and why
  treasure.pass_all()         passes on everything you've neither lotted nor passed on, one a second. How many
  treasure.lot_all()          the same, lotting

A lot or a pass can't be taken back, so none is sent without the player asking for it.
--]]

local send = require('lib.send')
local items = require('lib.items')
local treasure = {}

local LOT, PASS = 0x041, 0x042
local LASTS = 300 -- seconds an item stays in the pool

local function my_lots()
    local party = vana.game.party()
    local me = party and party.members[1]
    return me and me.lots or {}
end

function treasure.list()
    local out, lots, now, budget = {}, my_lots(), vana.game.world().server_time, { parts = 1 }
    for slot, item in pairs(vana.game.treasure()) do
        local row = items.about(item.item_id, budget)
        out[#out + 1] = {
            slot = slot, id = item.item_id, dropped = item.timestamp, name = row and row.name or '...',
            left = math.max(0, math.min(LASTS, item.timestamp + LASTS - now)),
            mine = lots[slot], lot = item.lot, lot_name = item.lot_name,
        }
    end
    table.sort(out, function (a, b)
        if a.dropped ~= b.dropped then return a.dropped < b.dropped end
        return a.slot < b.slot
    end)
    return out
end

-- Whether the slot still holds that item: once it's given out, the next one to drop takes its slot
local function still_there(item)
    local now = vana.game.treasure()[item.slot]
    return now ~= nil and now.item_id == item.id and now.timestamp == item.dropped
end

local function one(packet, item)
    if not still_there(item) then return false, 'It\'s gone' end
    return send.now(packet, string.char(item.slot, 0, 0, 0))
end

local function all(packet)
    local count = 0
    if send.left() > 0 then return 0 end -- still on the last lot
    for _, item in ipairs(treasure.list()) do
        if item.mine == nil then
            count = count + 1
            send.later(function ()
                if still_there(item) and my_lots()[item.slot] == nil then return packet, string.char(item.slot, 0, 0, 0) end
            end)
        end
    end
    return count
end

function treasure.lot(item) return one(LOT, item) end
function treasure.pass(item) return one(PASS, item) end
function treasure.lot_all() return all(LOT) end
function treasure.pass_all() return all(PASS) end

return treasure
