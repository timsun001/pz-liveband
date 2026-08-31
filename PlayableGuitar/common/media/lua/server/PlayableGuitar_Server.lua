require "PlayableGuitar_Theory"
require "PlayableGuitar_Instruments"
require "TimedActions/ISPlayGuitarAction"

PlayableGuitarServer = PlayableGuitarServer or {}

local lastPerformanceByPlayer = {}

local function getHeldInstrument(player)
    return PlayableGuitarInstruments.getHeld(player)
end

local function getPerformanceSource(player)
    local instrument, definition = getHeldInstrument(player)
    if instrument then return instrument, definition, player:getCurrentSquare() end
    local piano, square = PlayableGuitarInstruments.findNearbyPiano(player, 2)
    if piano then return piano, PlayableGuitarInstruments.getById("piano"), square end
    return nil, nil, nil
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
    if not player or not args then
        return
    end
    local instrument, definition, sourceSquare = getPerformanceSource(player)
    local resolved = PlayableGuitarTheory.resolvePerformance(args.performance)
    if not instrument or not PlayableGuitarInstruments.supportsPerformance(definition, resolved)
            or args.instrument ~= definition.id then
        return
    end

    local x = tonumber(args.x)
    local y = tonumber(args.y)
    local z = tonumber(args.z)
    if not x or not y or not z then
        return
    end
    if not sourceSquare or x ~= sourceSquare:getX() or y ~= sourceSquare:getY()
            or z ~= sourceSquare:getZ() then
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
                instrument = definition.id,
                x = x,
                y = y,
                z = z,
            })
        end
    end
end

Events.OnClientCommand.Add(PlayableGuitarServer.onClientCommand)
