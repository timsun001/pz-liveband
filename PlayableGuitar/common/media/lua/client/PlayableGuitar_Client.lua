require "PlayableGuitar_Theory"
require "TimedActions/ISPlayGuitarAction"
require "ISUI/ISGuitarUI"

PlayableGuitar = PlayableGuitar or {}

PlayableGuitar.SupportedGuitars = PlayableGuitar.SupportedGuitars or {
    ["Base.GuitarAcoustic"] = true,
    ["Base.GuitarElectric"] = true,
    ["Base.GuitarElectricBass"] = true,
}

function PlayableGuitar.getHeldGuitar(player)
    local primary = player and player:getPrimaryHandItem()
    if primary and PlayableGuitar.SupportedGuitars[primary:getFullType()] then
        return primary
    end
    local secondary = player and player:getSecondaryHandItem()
    if secondary and PlayableGuitar.SupportedGuitars[secondary:getFullType()] then
        return secondary
    end
    return nil
end

function PlayableGuitar.playLocalPerformance(performance, square)
    local resolved = PlayableGuitarTheory.resolvePerformance(performance)
    if not resolved or not square then
        return false
    end

    local emitter = getWorld():getFreeEmitter()
    for index = 1, #resolved.notes do
        emitter:playSoundImpl(PlayableGuitarTheory.getSoundName(resolved.notes[index]), square)
    end
    return true
end

function PlayableGuitar.playPerformance(player, performance)
    local guitar = PlayableGuitar.getHeldGuitar(player)
    local resolved = PlayableGuitarTheory.resolvePerformance(performance)
    local square = player and player:getCurrentSquare()
    if not guitar or not resolved or not square then
        return nil
    end

    PlayableGuitar.playLocalPerformance(performance, square)

    if isClient() then
        sendClientCommand(player, "PlayableGuitar", "playPerformance", {
            performance = performance,
            x = square:getX(),
            y = square:getY(),
            z = square:getZ(),
        })
    else
        addSound(player, square:getX(), square:getY(), square:getZ(), 24, 15)
    end

    if player:hasTimedActions() then
        return nil
    end
    local action = ISPlayGuitarAction:new(player, performance)
    ISTimedActionQueue.add(action)
    return action
end

function PlayableGuitar.playChord(player, keyIndex, degree)
    local performance = PlayableGuitarTheory.chordPerformance(keyIndex, degree)
    return performance and PlayableGuitar.playPerformance(player, performance) or nil
end

function PlayableGuitar.playNote(player, noteIndex)
    local performance = PlayableGuitarTheory.notePerformance(noteIndex)
    return performance and PlayableGuitar.playPerformance(player, performance) or nil
end

PlayableGuitar.sawContextKey = false

function PlayableGuitar.onKeyStartPressed(key)
    if getCore():isKey("Interact", key) then
        PlayableGuitar.sawContextKey = false
    end
end

function PlayableGuitar.onContextKey(player, timePressedContext)
    if PlayableGuitar.sawContextKey then
        return
    end
    PlayableGuitar.sawContextKey = true

    if not player or player:isDead() or player:getVehicle() or player:hasTimedActions() then
        return
    end
    if not PlayableGuitar.getHeldGuitar(player) then
        return
    end

    if PlayableGuitar.activeUI then
        PlayableGuitar.activeUI:close()
    end
    PlayableGuitar.activeUI = ISGuitarUI.open(player)
end

function PlayableGuitar.onServerCommand(module, command, args)
    if module ~= "PlayableGuitar" or command ~= "playPerformance" or not args then
        return
    end
    local square = getCell():getGridSquare(tonumber(args.x), tonumber(args.y), tonumber(args.z))
    if square then
        PlayableGuitar.playLocalPerformance(args.performance, square)
    end
end

function PlayableGuitar.onGameStart()
    PlayableGuitar.sawContextKey = false
    Events.OnKeyStartPressed.Add(PlayableGuitar.onKeyStartPressed)
    Events.OnContextKey.Add(PlayableGuitar.onContextKey)
end

Events.OnServerCommand.Add(PlayableGuitar.onServerCommand)
Events.OnGameStart.Add(PlayableGuitar.onGameStart)
