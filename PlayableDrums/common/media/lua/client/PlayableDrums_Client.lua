require "ISUI/ISWorldObjectContextMenu"
require "TimedActions/WalkToTimedAction"
require "TimedActions/ISPlayDrumAction"
require "Util/AdjacentFreeTileFinder"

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

local DRUM_LABELS = {
    kick = "ContextMenu_PlayableDrums_PlayKick",
    tom = "ContextMenu_PlayableDrums_PlayTom",
    snare = "ContextMenu_PlayableDrums_PlaySnare",
}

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

function PlayableDrums.onPlay(player, drum, drumKind, patternName)
    if not player or not drum or not PlayableDrums.getHeldDrumstick(player) then
        return
    end

    local drumSquare = drum:getSquare()
    if not drumSquare then
        return
    end

    if not AdjacentFreeTileFinder.isTileOrAdjacent(player:getCurrentSquare(), drumSquare) then
        local adjacent = AdjacentFreeTileFinder.Find(drumSquare, player)
        if not adjacent then
            player:Say(getText("ContextMenu_PlayableDrums_NoPath"))
            return
        end
        ISTimedActionQueue.add(ISWalkToTimedAction:new(player, adjacent))
    end

    ISTimedActionQueue.add(ISPlayDrumAction:new(player, drum, drumKind, patternName))
end

local function addPatternMenu(context, player, drum, drumKind)
    local root = context:addOption(getText(DRUM_LABELS[drumKind]), nil, nil)
    local submenu = ISContextMenu:getNew(context)
    context:addSubMenu(root, submenu)

    submenu:addOption(
        getText("ContextMenu_PlayableDrums_SingleHit"),
        player,
        PlayableDrums.onPlay,
        drum,
        drumKind,
        "single"
    )
    submenu:addOption(
        getText("ContextMenu_PlayableDrums_BasicBeat"),
        player,
        PlayableDrums.onPlay,
        drum,
        drumKind,
        "basic"
    )
    submenu:addOption(
        getText("ContextMenu_PlayableDrums_RockBeat"),
        player,
        PlayableDrums.onPlay,
        drum,
        drumKind,
        "rock"
    )
    submenu:addOption(
        getText("ContextMenu_PlayableDrums_Fill"),
        player,
        PlayableDrums.onPlay,
        drum,
        drumKind,
        "fill"
    )
end

function PlayableDrums.onFillWorldObjectContextMenu(playerNum, context, worldObjects, test)
    if test then
        return false
    end

    local player = getSpecificPlayer(playerNum)
    if not player then
        return
    end

    local seen = {}
    local hasStick = PlayableDrums.getHeldDrumstick(player) ~= nil

    for _, worldObject in ipairs(worldObjects) do
        local square = worldObject:getSquare()
        if square then
            for index = 0, square:getObjects():size() - 1 do
                local object = square:getObjects():get(index)
                local sprite = object:getSprite()
                if sprite then
                    local spriteName = sprite:getName()
                    if spriteName then
                        local drumKind = PlayableDrums.DrumSprites[spriteName]
                        local objectKey = tostring(square:getX()) .. ":" .. tostring(square:getY()) .. ":" .. spriteName

                        if drumKind and not seen[objectKey] then
                            seen[objectKey] = true
                            if hasStick then
                                addPatternMenu(context, player, object, drumKind)
                            else
                                local option = context:addOption(
                                    getText("ContextMenu_PlayableDrums_NeedStick"),
                                    nil,
                                    nil
                                )
                                option.notAvailable = true
                            end
                        end
                    end
                end
            end
        end
    end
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

Events.OnFillWorldObjectContextMenu.Add(PlayableDrums.onFillWorldObjectContextMenu)
Events.OnServerCommand.Add(PlayableDrums.onServerCommand)
