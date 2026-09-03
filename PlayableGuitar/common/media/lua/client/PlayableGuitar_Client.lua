require "PlayableGuitar_Theory"
require "PlayableGuitar_Instruments"
require "TimedActions/ISPlayGuitarAction"
require "ISUI/ISGuitarUI"

PlayableGuitar = PlayableGuitar or {}
PlayableGuitar.KEY_BINDING = "Play Instrument"

if keyBinding and not PlayableGuitar.keyBindingRegistered then
    table.insert(keyBinding, { value = "[Playable Instruments]" })
    table.insert(keyBinding, {
        value = PlayableGuitar.KEY_BINDING,
        key = Keyboard.KEY_K,
    })
    PlayableGuitar.keyBindingRegistered = true
end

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

    local session = PlayableGuitar.performanceAction
    if session and session.character == player and session.instrumentId == definition.id then
        session:resumeFor(1000)
        return session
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

function PlayableGuitar.isOpenKey(key)
    return getCore():isKey(PlayableGuitar.KEY_BINDING, key)
end

function PlayableGuitar.openUI(player)
    if not player or player:isDead() or player:getVehicle() or player:hasTimedActions() then
        return false
    end
    local instrument, definition, square = PlayableGuitar.getPerformanceSource(player)
    if not instrument then
        return false
    end

    if PlayableGuitar.activeUI then
        PlayableGuitar.activeUI:close()
    end
    PlayableGuitar.activeUI = ISGuitarUI.open(player, instrument, definition, square)
    if PlayableGuitar.activeUI and definition.actionAnim == "PlayGuitar" then
        local action = ISPlayGuitarAction:new(player, nil, definition.id, true)
        PlayableGuitar.performanceAction = action
        PlayableGuitar.activeUI.performanceAction = action
        ISTimedActionQueue.add(action)
    end
    return PlayableGuitar.activeUI ~= nil
end

function PlayableGuitar.stopPerformanceSession(action)
    action = action or PlayableGuitar.performanceAction
    if not action or PlayableGuitar.performanceAction ~= action then return end
    PlayableGuitar.performanceAction = nil
    if action.action then action:forceStop() end
end

function PlayableGuitar.onPerformanceActionStopped(action)
    if PlayableGuitar.performanceAction ~= action then return end
    PlayableGuitar.performanceAction = nil
    local ui = PlayableGuitar.activeUI
    if ui then
        PlayableGuitar.activeUI = nil
        ui:setVisible(false)
        ui:removeFromUIManager()
    end
end

function PlayableGuitar.toggleUI(player)
    if PlayableGuitar.activeUI then
        PlayableGuitar.activeUI:close()
        return true
    end
    return PlayableGuitar.openUI(player)
end

-- Kept as a direct-call compatibility alias for the development automation.
-- It is no longer registered to the vanilla Interact/E event.
function PlayableGuitar.onContextKey(player, timePressedContext)
    return PlayableGuitar.openUI(player)
end

function PlayableGuitar.onKeyStartPressed(key)
    if not PlayableGuitar.isOpenKey(key) then return end
    local player = getSpecificPlayer(0)
    PlayableGuitar.toggleUI(player)
    if GameKeyboard and GameKeyboard.eatKeyPress then
        GameKeyboard.eatKeyPress(key)
    end
end

function PlayableGuitar.getShortcutName()
    local key = getCore():getKey(PlayableGuitar.KEY_BINDING)
    if not key or key == Keyboard.KEY_NONE then
        return getText("UI_PlayableGuitar_Unbound")
    end
    return getKeyName(key)
end

local function findSupportedInventoryItem(items)
    for _, entry in ipairs(items or {}) do
        if entry and entry.getFullType
                and PlayableGuitarInstruments.getByFullType(entry:getFullType()) then
            return entry
        end
        if entry and entry.items then
            for _, item in ipairs(entry.items) do
                if item and PlayableGuitarInstruments.getByFullType(item:getFullType()) then
                    return item
                end
            end
        end
    end
    return nil
end

function PlayableGuitar.onInventoryContextPlay(item, playerNum)
    local player = getSpecificPlayer(playerNum)
    local held = PlayableGuitar.getHeldInstrument(player)
    if held == item then
        PlayableGuitar.toggleUI(player)
    end
end

function PlayableGuitar.onFillInventoryContextMenu(playerNum, context, items)
    local item = findSupportedInventoryItem(items)
    if not item then return end
    local player = getSpecificPlayer(playerNum)
    local held = PlayableGuitar.getHeldInstrument(player)
    local shortcut = PlayableGuitar.getShortcutName()
    local textKey = held == item and "ContextMenu_PlayableGuitar_Play"
        or "ContextMenu_PlayableGuitar_EquipFirst"
    local option = context:addOption(
        getText(textKey, shortcut), item,
        PlayableGuitar.onInventoryContextPlay, playerNum
    )
    if held ~= item then option.notAvailable = true end
end

function PlayableGuitar.onWorldContextPlay(playerNum)
    PlayableGuitar.toggleUI(getSpecificPlayer(playerNum))
end

function PlayableGuitar.onFillWorldContextMenu(playerNum, context, worldObjects, test)
    if test then return true end
    for _, object in ipairs(worldObjects or {}) do
        if PlayableGuitarInstruments.isPianoObject(object) then
            context:addOption(
                getText("ContextMenu_PlayableGuitar_Play", PlayableGuitar.getShortcutName()),
                playerNum, PlayableGuitar.onWorldContextPlay
            )
            return
        end
    end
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
    Events.OnKeyStartPressed.Add(PlayableGuitar.onKeyStartPressed)
    Events.OnFillInventoryObjectContextMenu.Add(PlayableGuitar.onFillInventoryContextMenu)
    Events.OnFillWorldObjectContextMenu.Add(PlayableGuitar.onFillWorldContextMenu)
end

Events.OnServerCommand.Add(PlayableGuitar.onServerCommand)
Events.OnGameStart.Add(PlayableGuitar.onGameStart)
