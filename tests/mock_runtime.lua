-- Offline behavioral tests for the PZ-facing Lua code.
-- Run with a standard Lua interpreter from the repository root.

local assertionCount = 0

local function assertEqual(actual, expected, label)
    assertionCount = assertionCount + 1
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
    end
end

local function makeEvent()
    return {
        handlers = {},
        Add = function(selfOrHandler, maybeHandler)
            local handler = maybeHandler or selfOrHandler
            table.insert(Events._lastEvent.handlers, handler)
        end,
    }
end

local function event()
    local value = { handlers = {} }
    function value.Add(handler)
        table.insert(value.handlers, handler)
    end
    return value
end

Events = {
    OnFillWorldObjectContextMenu = event(),
    OnServerCommand = event(),
    OnClientCommand = event(),
    OnKeyStartPressed = event(),
    OnContextKey = event(),
    OnPlayerUpdate = event(),
    OnGameStart = event(),
}

local moduleLoaders = {}
function require(name)
    local loader = moduleLoaders[name]
    if not loader then error("mock module not found: " .. tostring(name)) end
    return loader()
end

moduleLoaders["TimedActions/ISBaseTimedAction"] = function() return true end
moduleLoaders["ISUI/ISDrumKitUI"] = function() return true end

ISBaseTimedAction = {}
function ISBaseTimedAction:derive(name)
    local derived = { Type = name }
    derived.__index = derived
    setmetatable(derived, { __index = self })
    return derived
end
function ISBaseTimedAction.new(class, character)
    return setmetatable({ character = character }, class)
end
function ISBaseTimedAction:stop() self.stopped = true end
function ISBaseTimedAction:perform() self.performed = true end
function ISBaseTimedAction:setActionAnim(name) self.animation = name end
function ISBaseTimedAction:setOverrideHandModelsString(primary, secondary)
    self.primaryModel = primary
    self.secondaryModel = secondary
end

local function javaList(values)
    return {
        values = values,
        size = function(self) return #self.values end,
        get = function(self, index) return self.values[index + 1] end,
    }
end

local function item(fullType)
    return { getFullType = function() return fullType end }
end

local function square(x, y, z, objects)
    return {
        getX = function() return x end,
        getY = function() return y end,
        getZ = function() return z end,
        getObjects = function() return javaList(objects or {}) end,
    }
end

local function drumObject(spriteName, drumSquare)
    return {
        getSquare = function() return drumSquare end,
        getObjectIndex = function() return 1 end,
        getSprite = function()
            return { getName = function() return spriteName end }
        end,
    }
end

local function player(primary, secondary)
    local currentSquare = square(9, 10, 0, {})
    return {
        primary = primary,
        secondary = secondary,
        getPrimaryHandItem = function(self) return self.primary end,
        getSecondaryHandItem = function(self) return self.secondary end,
        getCurrentSquare = function() return currentSquare end,
        getPlayerNum = function() return 0 end,
        isDead = function() return false end,
        getVehicle = function() return nil end,
        hasTimedActions = function(self) return self.timedActions or false end,
        faceThisObject = function() end,
        shouldBeTurning = function() return false end,
        SetVariable = function() end,
        reportEvent = function() end,
        isTimedActionInstant = function() return false end,
        Say = function(self, text) self.said = text end,
    }
end

ISTimedActionQueue = {
    queued = {},
    add = function(action)
        table.insert(ISTimedActionQueue.queued, action)
        action.inQueue = true
    end,
    hasAction = function(action) return action and action.inQueue or false end,
    clear = function()
        for _, action in ipairs(ISTimedActionQueue.queued) do
            action.inQueue = false
        end
        ISTimedActionQueue.queued = {}
    end,
}

local localPlayer = nil
function getSpecificPlayer() return localPlayer end
function getText(key) return key end
function getCore()
    return { isKey = function(_, name, key) return name == "Interact" and key == 18 end }
end

local openedUI = nil
ISDrumKitUI = {
    open = function(targetPlayer, kit)
        openedUI = { player = targetPlayer, kit = kit, close = function() end }
        return openedUI
    end,
}

local emitterPlays = {}
local emitter = { playSoundImpl = function(_, soundName, targetSquare)
    table.insert(emitterPlays, { sound = soundName, square = targetSquare })
end }
function getWorld() return { getFreeEmitter = function() return emitter end } end

local clientMode = false
function isClient() return clientMode end
local serverMode = false
function isServer() return serverMode end
local clientCommands = {}
function sendClientCommand(character, module, command, args)
    table.insert(clientCommands, { character = character, module = module, command = command, args = args })
end
local worldSounds = {}
function addSound(source, x, y, z, radius, volume)
    table.insert(worldSounds, { source = source, x = x, y = y, z = z, radius = radius, volume = volume })
end

local cells = {}
function getCell()
    return { getGridSquare = function(_, x, y, z) return cells[x .. ":" .. y .. ":" .. z] end }
end

dofile("PlayableDrums/common/media/lua/shared/TimedActions/ISPlayDrumAction.lua")
moduleLoaders["TimedActions/ISPlayDrumAction"] = function() return ISPlayDrumAction end
dofile("PlayableDrums/common/media/lua/client/PlayableDrums_Client.lua")

assertEqual(#Events.OnGameStart.handlers, 1, "gameplay input registration is deferred until OnGameStart")
Events.OnGameStart.handlers[1]()
assertEqual(#Events.OnKeyStartPressed.handlers, 1, "Interact key-start handler registered after game load")
assertEqual(#Events.OnContextKey.handlers, 1, "context-key handler registered after game load")

local targetSquare = square(10, 10, 0, {})
local snare = drumObject("recreational_01_69", targetSquare)
targetSquare = square(10, 10, 0, { snare })
snare = drumObject("recreational_01_69", targetSquare)

localPlayer = player(nil, nil)
cells["10:10:0"] = targetSquare
PlayableDrums.sawContextKey = false
PlayableDrums.onContextKey(localPlayer, 0)
assertEqual(openedUI, nil, "E interaction requires a held drumstick")
assertEqual(localPlayer.said, "ContextMenu_PlayableDrums_NeedStick", "missing-stick feedback")

localPlayer = player(item("Base.Drumstick"), nil)
PlayableDrums.sawContextKey = false
PlayableDrums.onContextKey(localPlayer, 0)
assertEqual(openedUI.player, localPlayer, "E opens drum-kit UI")
assertEqual(openedUI.kit.anchorKind, "snare", "nearby drum becomes kit anchor")
assertEqual(#Events.OnFillWorldObjectContextMenu.handlers, 0, "right-click drum menu is removed")

ISTimedActionQueue.queued = {}
clientMode = true
local manualAction = PlayableDrums.playManualHit(localPlayer, openedUI.kit, "kick")
assertEqual(#ISTimedActionQueue.queued, 1, "first manual key queues one visual strike")
assertEqual(manualAction.patternName, "manualVisual", "manual hit uses short silent animation")
assertEqual(manualAction.maxTime, 12, "manual visual action has a short duration")
assertEqual(manualAction.drumKind, "kick", "manual key selects its drum component")
assertEqual(emitterPlays[#emitterPlays].sound, "PlayableDrums_Kick", "manual note sounds immediately")
assertEqual(#clientCommands, 1, "manual note is sent to the server immediately")

localPlayer.timedActions = true
PlayableDrums.playManualHit(localPlayer, openedUI.kit, "snare")
assertEqual(#ISTimedActionQueue.queued, 1, "busy animation does not queue another visual action")
assertEqual(emitterPlays[#emitterPlays].sound, "PlayableDrums_Snare", "busy animation does not delay the next note")
assertEqual(#clientCommands, 2, "rapid manual note still reaches the server")
localPlayer.timedActions = false
clientMode = false
clientCommands = {}

ISTimedActionQueue.clear()
PlayableDrums.startAuto(localPlayer, openedUI.kit, "rock")
PlayableDrums.onPlayerUpdate(localPlayer)
assertEqual(#ISTimedActionQueue.queued, 1, "automatic mode queues its first loop")
assertEqual(ISTimedActionQueue.queued[1].patternName, "rock", "automatic mode selects requested loop")
ISTimedActionQueue.queued[1].inQueue = false
PlayableDrums.onPlayerUpdate(localPlayer)
assertEqual(#ISTimedActionQueue.queued, 2, "automatic mode repeats after a loop completes")
PlayableDrums.stopAuto(localPlayer)
assertEqual(#ISTimedActionQueue.queued, 0, "stopping automatic mode clears its current action")

clientMode = false
worldSounds = {}
PlayableDrums.playBeat(localPlayer, targetSquare, "kick")
assertEqual(emitterPlays[#emitterPlays].sound, "PlayableDrums_Kick", "local kick sound")
assertEqual(#worldSounds, 1, "single-player zombie sound")

clientMode = true
PlayableDrums.playBeat(localPlayer, targetSquare, "tom")
assertEqual(#clientCommands, 1, "multiplayer command sent")
assertEqual(clientCommands[1].args.sound, "PlayableDrums_Tom", "multiplayer sound payload")

local played = {}
local oldPlayBeat = PlayableDrums.playBeat
PlayableDrums.playBeat = function(_, _, kind) table.insert(played, kind) end
local action = ISPlayDrumAction:new(localPlayer, snare, "snare", "basic")
action:start()
assertEqual(action.animation, "SmithingHammer", "drum action uses visible striking animation")
assertEqual(action.primaryModel, "Drumstick", "animation displays primary drumstick")
assertEqual(action.secondaryModel, "Drumstick", "animation displays secondary drumstick")
action.getJobDelta = function() return 0.30 end
action:update()
assertEqual(#played, 5, "basic pattern scheduled beats through 30 percent")

serverMode = true
action:update()
assertEqual(#played, 5, "dedicated server reconstructs action without replaying client beats")
serverMode = false
PlayableDrums.playBeat = oldPlayBeat

-- Server command behavior.
local now = 1000
function getTimestampMs() return now end
local sourcePlayer = localPlayer
sourcePlayer.getOnlineID = function() return 1 end
sourcePlayer.getX = function() return 10 end
sourcePlayer.getY = function() return 10 end
sourcePlayer.getZ = function() return 0 end
local listener = {
    getOnlineID = function() return 2 end,
    DistTo = function() return 5 end,
}
function getOnlinePlayers() return javaList({ sourcePlayer, listener }) end
local serverCommands = {}
function sendServerCommand(target, module, command, args)
    table.insert(serverCommands, { target = target, module = module, command = command, args = args })
end

cells["10:10:0"] = targetSquare
dofile("PlayableDrums/common/media/lua/server/PlayableDrums_Server.lua")
worldSounds = {}
PlayableDrumsServer.onClientCommand("PlayableDrums", "playBeat", sourcePlayer, {
    sound = "PlayableDrums_Snare", x = 10, y = 10, z = 0,
})
assertEqual(#worldSounds, 1, "server creates zombie-attracting sound")
assertEqual(#serverCommands, 1, "server relays to nearby listener")

PlayableDrumsServer.onClientCommand("PlayableDrums", "playBeat", sourcePlayer, {
    sound = "PlayableDrums_Snare", x = 10, y = 10, z = 0,
})
assertEqual(#worldSounds, 1, "server rate limits duplicate hit")

now = now + 50
cells["10:10:0"] = square(10, 10, 0, {})
PlayableDrumsServer.onClientCommand("PlayableDrums", "playBeat", sourcePlayer, {
    sound = "PlayableDrums_Snare", x = 10, y = 10, z = 0,
})
assertEqual(#worldSounds, 1, "server rejects sound without a real drum")

print(string.format("OK: %d mocked runtime assertions passed", assertionCount))
