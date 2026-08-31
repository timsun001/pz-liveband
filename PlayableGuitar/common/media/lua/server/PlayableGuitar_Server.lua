require "PlayableGuitar_Theory"
require "TimedActions/ISPlayGuitarAction"

PlayableGuitarServer = PlayableGuitarServer or {}

local SUPPORTED_GUITARS = {
    ["Base.GuitarAcoustic"] = true,
    ["Base.GuitarElectric"] = true,
    ["Base.GuitarElectricBass"] = true,
}
local lastPerformanceByPlayer = {}

local function hasHeldGuitar(player)
    local primary = player:getPrimaryHandItem()
    if primary and SUPPORTED_GUITARS[primary:getFullType()] then
        return true
    end
    local secondary = player:getSecondaryHandItem()
    return secondary and SUPPORTED_GUITARS[secondary:getFullType()] or false
end

local function isRateLimited(player, performance)
    local playerId = tostring(player:getOnlineID())
    local now = getTimestampMs()
    local playerPerformances = lastPerformanceByPlayer[playerId]
    if not playerPerformances then
        playerPerformances = {}
        lastPerformanceByPlayer[playerId] = playerPerformances
    end
    local previous = playerPerformances[performance] or 0
    if now - previous < 45 then
        return true
    end
    playerPerformances[performance] = now
    return false
end

function PlayableGuitarServer.onClientCommand(module, command, player, args)
    if module ~= "PlayableGuitar" or command ~= "playPerformance" then
        return
    end
    if not player or not args or not hasHeldGuitar(player) then
        return
    end
    if not PlayableGuitarTheory.resolvePerformance(args.performance) then
        return
    end

    local x = tonumber(args.x)
    local y = tonumber(args.y)
    local z = tonumber(args.z)
    if not x or not y or not z then
        return
    end
    local dx = player:getX() - x
    local dy = player:getY() - y
    if dx * dx + dy * dy > 4 or math.abs(player:getZ() - z) > 0.1
            or isRateLimited(player, args.performance) then
        return
    end

    addSound(player, x, y, z, 24, 15)

    local connectedPlayers = getOnlinePlayers()
    for index = 0, connectedPlayers:size() - 1 do
        local listener = connectedPlayers:get(index)
        if listener:getOnlineID() ~= player:getOnlineID() and listener:DistTo(x, y) <= 45 then
            sendServerCommand(listener, "PlayableGuitar", "playPerformance", {
                performance = args.performance,
                x = x,
                y = y,
                z = z,
            })
        end
    end
end

Events.OnClientCommand.Add(PlayableGuitarServer.onClientCommand)
