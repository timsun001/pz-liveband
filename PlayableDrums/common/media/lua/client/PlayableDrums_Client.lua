require "TimedActions/ISPlayDrumAction"
require "ISUI/ISDrumKitUI"

PlayableDrums = PlayableDrums or {}

PlayableDrums.DrumSprites = PlayableDrums.DrumSprites or {
    ["recreational_01_64"] = "kick",
    ["recreational_01_65"] = "tom",
    ["recreational_01_69"] = "snare",
}

PlayableDrums.SoundNames = PlayableDrums.SoundNames or {
    kick = "PlayableDrums_Kick",
    tom = "PlayableDrums_Tom",
    snare = "PlayableDrums_Snare",
    hat = "PlayableDrums_Hat",
}

local INTERACTION_RADIUS = 3
local SESSION_RADIUS_SQUARED = 25

function PlayableDrums.registerDrumSprite(spriteName, drumKind)
    if spriteName and PlayableDrums.SoundNames[drumKind] then
        PlayableDrums.DrumSprites[spriteName] = drumKind
        return true
    end
    return false
end

function PlayableDrums.getHeldDrumstick(player)
    local primary = player:getPrimaryHandItem()
    if primary and primary:getFullType() == "Base.Drumstick" then
        return primary
    end

    local secondary = player:getSecondaryHandItem()
    if secondary and secondary:getFullType() == "Base.Drumstick" then
        return secondary
    end

    return nil
end

function PlayableDrums.playLocalSound(soundName, square)
    if not soundName or not square then
        return
    end

    local emitter = getWorld():getFreeEmitter()
    emitter:playSoundImpl(soundName, square)
end

function PlayableDrums.playBeat(character, square, soundKind)
    local soundName = PlayableDrums.SoundNames[soundKind]
    if not soundName or not square then
        return
    end

    PlayableDrums.playLocalSound(soundName, square)

    if isClient() then
        sendClientCommand(character, "PlayableDrums", "playBeat", {
            sound = soundName,
            x = square:getX(),
            y = square:getY(),
            z = square:getZ(),
        })
    else
        addSound(character, square:getX(), square:getY(), square:getZ(), 30, 20)
    end
end

local function objectDrumKind(object)
    local sprite = object and object:getSprite()
    local spriteName = sprite and sprite:getName()
    return spriteName and PlayableDrums.DrumSprites[spriteName] or nil
end

function PlayableDrums.findNearbyDrumKit(player, radius)
    local playerSquare = player and player:getCurrentSquare()
    if not playerSquare then
        return nil
    end

    radius = radius or INTERACTION_RADIUS
    local px = playerSquare:getX()
    local py = playerSquare:getY()
    local pz = playerSquare:getZ()
    local kit = { objects = {}, distanceByKind = {} }

    for x = px - radius, px + radius do
        for y = py - radius, py + radius do
            local distanceSquared = (px - x) * (px - x) + (py - y) * (py - y)
            if distanceSquared <= radius * radius then
                local square = getCell():getGridSquare(x, y, pz)
                if square then
                    for index = 0, square:getObjects():size() - 1 do
                        local object = square:getObjects():get(index)
                        local drumKind = objectDrumKind(object)
                        if drumKind and (not kit.distanceByKind[drumKind]
                                or distanceSquared < kit.distanceByKind[drumKind]) then
                            kit.objects[drumKind] = object
                            kit.distanceByKind[drumKind] = distanceSquared
                        end
                        if drumKind and (not kit.anchorDistance or distanceSquared < kit.anchorDistance) then
                            kit.anchor = object
                            kit.anchorKind = drumKind
                            kit.anchorDistance = distanceSquared
                        end
                    end
                end
            end
        end
    end

    return kit.anchor and kit or nil
end

function PlayableDrums.isKitValid(player, kit)
    if not player or not kit or not kit.anchor or kit.anchor:getObjectIndex() == -1 then
        return false
    end

    local playerSquare = player:getCurrentSquare()
    local drumSquare = kit.anchor:getSquare()
    if not playerSquare or not drumSquare or playerSquare:getZ() ~= drumSquare:getZ() then
        return false
    end

    local dx = playerSquare:getX() - drumSquare:getX()
    local dy = playerSquare:getY() - drumSquare:getY()
    return dx * dx + dy * dy <= SESSION_RADIUS_SQUARED
end

function PlayableDrums.queuePattern(player, kit, drumKind, patternName)
    if not PlayableDrums.getHeldDrumstick(player) or not PlayableDrums.isKitValid(player, kit) then
        return nil
    end

    local drum = kit.objects[drumKind] or kit.anchor
    local action = ISPlayDrumAction:new(player, drum, drumKind, patternName)
    ISTimedActionQueue.add(action)
    return action
end

function PlayableDrums.playManualHit(player, kit, drumKind)
    if not PlayableDrums.getHeldDrumstick(player) or not PlayableDrums.isKitValid(player, kit) then
        return nil
    end

    local drum = kit.objects[drumKind] or kit.anchor

    -- Manual input is an instrument control, so the note must not wait behind
    -- a timed-action animation. Emit it immediately; use a short, silent
    -- action only to keep the visible striking motion on the character.
    PlayableDrums.playBeat(player, drum:getSquare(), drumKind)
    if player:hasTimedActions() then
        return nil
    end

    local action = ISPlayDrumAction:new(player, drum, drumKind, "manualVisual")
    ISTimedActionQueue.add(action)
    return action
end

function PlayableDrums.isAutoPlaying(player)
    return PlayableDrums.autoSession and PlayableDrums.autoSession.player == player
end

function PlayableDrums.stopAuto(player)
    local session = PlayableDrums.autoSession
    if not session or (player and session.player ~= player) then
        return
    end

    PlayableDrums.autoSession = nil
    if session.currentAction and ISTimedActionQueue.hasAction(session.currentAction) then
        ISTimedActionQueue.clear(session.player)
    end
end

function PlayableDrums.startAuto(player, kit, patternName)
    PlayableDrums.stopAuto(player)
    PlayableDrums.autoSession = {
        player = player,
        kit = kit,
        patternName = patternName,
        currentAction = nil,
    }
end

function PlayableDrums.onPlayerUpdate(player)
    local session = PlayableDrums.autoSession
    if not session or session.player ~= player then
        return
    end

    if not PlayableDrums.getHeldDrumstick(player) or not PlayableDrums.isKitValid(player, session.kit) then
        PlayableDrums.stopAuto(player)
        if PlayableDrums.activeUI then
            PlayableDrums.activeUI:close()
        end
        return
    end

    if not session.currentAction or not ISTimedActionQueue.hasAction(session.currentAction) then
        if not player:hasTimedActions() then
            session.currentAction = PlayableDrums.queuePattern(
                player,
                session.kit,
                session.kit.anchorKind,
                session.patternName
            )
        end
    end
end

PlayableDrums.sawContextKey = false

function PlayableDrums.onKeyStartPressed(key)
    if getCore():isKey("Interact", key) then
        PlayableDrums.sawContextKey = false
    end
end

function PlayableDrums.onContextKey(player, timePressedContext)
    if PlayableDrums.sawContextKey then
        return
    end
    PlayableDrums.sawContextKey = true

    if not player or player:isDead() or player:getVehicle() or player:hasTimedActions() then
        return
    end

    local kit = PlayableDrums.findNearbyDrumKit(player, INTERACTION_RADIUS)
    if not kit then
        return
    end
    if not PlayableDrums.getHeldDrumstick(player) then
        player:Say(getText("ContextMenu_PlayableDrums_NeedStick"))
        return
    end

    if PlayableDrums.activeUI then
        PlayableDrums.activeUI:close()
    end
    PlayableDrums.activeUI = ISDrumKitUI.open(player, kit)
end

function PlayableDrums.onServerCommand(module, command, args)
    if module ~= "PlayableDrums" or command ~= "playBeat" or not args then
        return
    end

    local soundAllowed = false
    for _, soundName in pairs(PlayableDrums.SoundNames) do
        if soundName == args.sound then
            soundAllowed = true
            break
        end
    end
    if not soundAllowed then
        return
    end

    local square = getCell():getGridSquare(args.x, args.y, args.z)
    if square then
        PlayableDrums.playLocalSound(args.sound, square)
    end
end

function PlayableDrums.onGameStart()
    -- B42 rebuilds the client event tables while joining/rejoining a server.
    -- Register gameplay input only after that reload, matching vanilla's
    -- CFarming_Interact implementation, so a physical E press reaches us.
    PlayableDrums.sawContextKey = false
    Events.OnKeyStartPressed.Add(PlayableDrums.onKeyStartPressed)
    Events.OnContextKey.Add(PlayableDrums.onContextKey)
    Events.OnPlayerUpdate.Add(PlayableDrums.onPlayerUpdate)
end

Events.OnServerCommand.Add(PlayableDrums.onServerCommand)
Events.OnGameStart.Add(PlayableDrums.onGameStart)
