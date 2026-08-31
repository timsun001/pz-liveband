require "PlayableGuitar_Theory"
require "PlayableGuitar_Instruments"
require "TimedActions/ISPlayGuitarAction"
require "ISUI/ISGuitarUI"

PlayableGuitar = PlayableGuitar or {}

function PlayableGuitar.getHeldInstrument(player)
    return PlayableGuitarInstruments.getHeld(player)
end

PlayableGuitar.getHeldGuitar = PlayableGuitar.getHeldInstrument

function PlayableGuitar.getPerformanceSource(player)
    local instrument, definition = PlayableGuitar.getHeldInstrument(player)
    if instrument then return instrument, definition, player:getCurrentSquare() end
    local piano, square = PlayableGuitarInstruments.findNearbyPiano(player, 2)
    if piano then return piano, PlayableGuitarInstruments.getById("piano"), square end
    return nil, nil, nil
end

function PlayableGuitar.playLocalPerformance(performance, square, instrumentId)
    local resolved = PlayableGuitarTheory.resolvePerformance(performance)
    local definition = PlayableGuitarInstruments.getById(instrumentId or "acoustic_guitar")
    if not resolved or not square
            or not PlayableGuitarInstruments.supportsPerformance(definition, resolved) then
        return false
    end

    local emitter = getWorld():getFreeEmitter()
    for index = 1, #resolved.notes do
        emitter:playSoundImpl(
            PlayableGuitarTheory.getSoundName(resolved.notes[index], definition.voice), square
        )
    end
    return true
end

function PlayableGuitar.playPerformance(player, performance)
    local instrument, definition, square = PlayableGuitar.getPerformanceSource(player)
    local resolved = PlayableGuitarTheory.resolvePerformance(performance)
    if not instrument or not square
            or not PlayableGuitarInstruments.supportsPerformance(definition, resolved) then
        return nil
    end

    PlayableGuitar.playLocalPerformance(performance, square, definition.id)

    if isClient() then
        sendClientCommand(player, "PlayableGuitar", "playPerformance", {
            performance = performance,
            instrument = definition.id,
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
    local action = ISPlayGuitarAction:new(player, performance, definition.id)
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
    local instrument, definition, square = PlayableGuitar.getPerformanceSource(player)
    if not instrument then
        return
    end

    if PlayableGuitar.activeUI then
        PlayableGuitar.activeUI:close()
    end
    PlayableGuitar.activeUI = ISGuitarUI.open(player, instrument, definition, square)
end

function PlayableGuitar.onServerCommand(module, command, args)
    if module ~= "PlayableGuitar" or command ~= "playPerformance" or not args then
        return
    end
    local square = getCell():getGridSquare(tonumber(args.x), tonumber(args.y), tonumber(args.z))
    if square then
        PlayableGuitar.playLocalPerformance(args.performance, square, args.instrument)
    end
end

function PlayableGuitar.onGameStart()
    PlayableGuitar.sawContextKey = false
    Events.OnKeyStartPressed.Add(PlayableGuitar.onKeyStartPressed)
    Events.OnContextKey.Add(PlayableGuitar.onContextKey)
end

Events.OnServerCommand.Add(PlayableGuitar.onServerCommand)
Events.OnGameStart.Add(PlayableGuitar.onGameStart)
