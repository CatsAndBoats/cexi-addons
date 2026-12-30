--[[
What's sent to the server, one packet at a time with a wait between, whichever part of the addon asks.

  send.now(id, bytes)   sends it: true, or false and why (too soon after the last, or zoning)
  send.later(fn)        in the queue. fn() is called when its turn comes and gives id, bytes, or nothing when there's no
                        need any more: look again there, since what it's about may have changed while it waited
  send.left()           how many are waiting
  send.clear()          forgets them
  send.frame()          once a frame (vanatemplates.lua does it)

The bytes are what comes after the packet's 4 byte header, which VanaCore fills in.
--]]

local send = {}

local WAIT = 1 -- seconds between two packets
local next_send, waiting = 0, {}

function send.now(id, bytes)
    local now = vana.time.clock()
    if vana.game.self() == nil or vana.game.zoning() then return false, 'Not while zoning' end
    if now < next_send then return false, 'Wait a moment' end
    next_send = now + WAIT
    vana.packets.inject(false, id, ('\0'):rep(4) .. bytes)
    return true
end

function send.later(fn) waiting[#waiting + 1] = fn end
function send.left() return #waiting end
function send.clear() waiting = {} end

function send.frame()
    if #waiting == 0 then return end
    if vana.game.self() == nil or vana.game.zoning() then return send.clear() end
    while #waiting > 0 and vana.time.clock() >= next_send do
        local id, bytes = table.remove(waiting, 1)()
        if id ~= nil then send.now(id, bytes) end
    end
end

return send
