-- Offline behavioral tests for the PZ-facing Lua code.
-- Run with a standard Lua interpreter from the repository root.

local function assertEqual(actual, expected, label)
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
}

local moduleLoaders = {}
function require(name)
    local loader = moduleLoaders[name]
    if not loader then error("mock module not found: " .. tostring(name)) end
    return loader()
end

moduleLoaders["TimedActions/ISBaseTimedAction"] = function() return true end
moduleLoaders["ISUI/ISWorldObjectContextMenu"] = function() return true end
moduleLoaders["TimedActions/WalkToTimedAction"] = function() return true end
moduleLoaders["Util/AdjacentFreeTileFinder"] = function() return true end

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
        faceThisObject = function() end,
        shouldBeTurning = function() return false end,
        SetVariable = function() end,
        reportEvent = function() end,
        isTimedActionInstant = function() return false end,
        Say = function(self, text) self.said = text end,
    }
end

local function contextMenu()
    local context = { options = {} }
    function context:addOption(label, target, callback, ...)
        local option = { label = label, target = target, callback = callback, args = { ... } }
        table.insert(self.options, option)
        return option
    end
    function context:addSubMenu(option, submenu)
        option.submenu = submenu
    end
    return context
end

ISContextMenu = { getNew = function() return contextMenu() end }
ISWalkToTimedAction = { new = function(_, character, target) return { kind = "walk", character = character, target = target } end }
ISTimedActionQueue = {
    queued = {},
    add = function(action) table.insert(ISTimedActionQueue.queued, action) end,
}

local adjacentResult = false
AdjacentFreeTileFinder = {
    isTileOrAdjacent = function() return adjacentResult end,
    Find = function() return square(9, 10, 0, {}) end,
}

local localPlayer = nil
function getSpecificPlayer() return localPlayer end
function getText(key) return key end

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

local targetSquare = square(10, 10, 0, {})
local snare = drumObject("recreational_01_69", targetSquare)
targetSquare = square(10, 10, 0, { snare })
snare = drumObject("recreational_01_69", targetSquare)

localPlayer = player(nil, nil)
local menu = contextMenu()
PlayableDrums.onFillWorldObjectContextMenu(0, menu, { snare }, false)
assertEqual(#menu.options, 1, "no-stick menu option count")
assertEqual(menu.options[1].notAvailable, true, "no-stick menu is disabled")

localPlayer = player(item("Base.Drumstick"), nil)
menu = contextMenu()
PlayableDrums.onFillWorldObjectContextMenu(0, menu, { snare }, false)
assertEqual(#menu.options, 1, "held-stick root option count")
assertEqual(menu.options[1].label, "ContextMenu_PlayableDrums_PlaySnare", "snare label")
assertEqual(#menu.options[1].submenu.options, 4, "pattern submenu count")

ISTimedActionQueue.queued = {}
adjacentResult = false
PlayableDrums.onPlay(localPlayer, snare, "snare", "basic")
assertEqual(#ISTimedActionQueue.queued, 2, "walk plus play queue")
assertEqual(ISTimedActionQueue.queued[1].kind, "walk", "walk is queued first")
assertEqual(ISTimedActionQueue.queued[2].patternName, "basic", "selected pattern is queued")

clientMode = false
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

print("OK: 18 mocked runtime assertions passed")
