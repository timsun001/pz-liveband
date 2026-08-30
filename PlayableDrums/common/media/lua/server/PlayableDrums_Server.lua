require "TimedActions/ISPlayDrumAction"

PlayableDrumsServer = PlayableDrumsServer or {}

local ALLOWED_SOUNDS = {
    PlayableDrums_Kick = true,
    PlayableDrums_Tom = true,
    PlayableDrums_Snare = true,
    PlayableDrums_Hat = true,
}

local DRUM_SPRITES = {
    recreational_01_64 = true,
    recreational_01_65 = true,
    recreational_01_69 = true,
}

local lastBeatByPlayer = {}

local function hasHeldDrumstick(player)
    local primary = player:getPrimaryHandItem()
    if primary and primary:getFullType() == "Base.Drumstick" then
        return true
    end

    local secondary = player:getSecondaryHandItem()
    return secondary and secondary:getFullType() == "Base.Drumstick"
end

local function hasDrumAt(x, y, z)
    local square = getCell():getGridSquare(x, y, z)
    if not square then
        return false
    end

    for index = 0, square:getObjects():size() - 1 do
        local object = square:getObjects():get(index)
        local sprite = object:getSprite()
        if sprite and sprite:getName() and DRUM_SPRITES[sprite:getName()] then
            return true
        end
    end
    return false
end

local function isRateLimited(player, soundName)
    local playerId = tostring(player:getOnlineID())
    local now = getTimestampMs()
    local playerBeats = lastBeatByPlayer[playerId]
    if not playerBeats then
        playerBeats = {}
        lastBeatByPlayer[playerId] = playerBeats
    end

    local lastBeat = playerBeats[soundName] or 0
    if now - lastBeat < 45 then
        return true
    end
    playerBeats[soundName] = now
    return false
end

function PlayableDrumsServer.onClientCommand(module, command, player, args)
    if module ~= "PlayableDrums" or command ~= "playBeat" then
        return
    end
    if not player or not args or not ALLOWED_SOUNDS[args.sound] then
        return
    end
    if not hasHeldDrumstick(player) then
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
    if (dx * dx + dy * dy) > 16 or math.abs(player:getZ() - z) > 1 then
        return
    end
    if not hasDrumAt(x, y, z) or isRateLimited(player, args.sound) then
        return
    end

    addSound(player, x, y, z, 30, 20)

    local connectedPlayers = getOnlinePlayers()
    for index = 0, connectedPlayers:size() - 1 do
        local listener = connectedPlayers:get(index)
        if listener:getOnlineID() ~= player:getOnlineID() and listener:DistTo(x, y) <= 45 then
            sendServerCommand(listener, "PlayableDrums", "playBeat", {
                sound = args.sound,
                x = x,
                y = y,
                z = z,
            })
        end
    end
end

Events.OnClientCommand.Add(PlayableDrumsServer.onClientCommand)
