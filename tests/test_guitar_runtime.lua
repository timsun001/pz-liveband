local function assertEqual(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
    end
end

local function event()
    local value = { handlers = {} }
    function value.Add(handler)
        table.insert(value.handlers, handler)
    end
    return value
end

Events = {
    OnServerCommand = event(),
    OnClientCommand = event(),
    OnKeyStartPressed = event(),
    OnContextKey = event(),
    OnGameStart = event(),
}

local moduleLoaders = {}
function require(name)
    local loader = moduleLoaders[name]
    if not loader then error("mock module not found: " .. tostring(name)) end
    return loader()
end

moduleLoaders["TimedActions/ISBaseTimedAction"] = function() return true end
moduleLoaders["ISUI/ISGuitarUI"] = function() return true end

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
function ISBaseTimedAction:setOverrideHandModels(primary, secondary)
    self.primaryModel = primary
    self.secondaryModel = secondary
end

dofile("PlayableGuitar/common/media/lua/shared/PlayableGuitar_Theory.lua")
moduleLoaders["PlayableGuitar_Theory"] = function() return PlayableGuitarTheory end
dofile("PlayableGuitar/common/media/lua/shared/TimedActions/ISPlayGuitarAction.lua")
moduleLoaders["TimedActions/ISPlayGuitarAction"] = function() return ISPlayGuitarAction end

local function javaList(values)
    return {
        size = function() return #values end,
        get = function(_, index) return values[index + 1] end,
    }
end

local function square(x, y, z)
    return {
        getX = function() return x end,
        getY = function() return y end,
        getZ = function() return z end,
    }
end

local guitar = { getFullType = function() return "Base.GuitarAcoustic" end }
local currentSquare = square(10, 20, 0)
local localPlayer = {
    primary = nil,
    getPrimaryHandItem = function(self) return self.primary end,
    getSecondaryHandItem = function() return nil end,
    getCurrentSquare = function() return currentSquare end,
    getPlayerNum = function() return 0 end,
    isDead = function() return false end,
    getVehicle = function() return nil end,
    hasTimedActions = function(self) return self.busy or false end,
    isTimedActionInstant = function() return false end,
    getOnlineID = function() return 1 end,
    getX = function() return 10 end,
    getY = function() return 20 end,
    getZ = function() return 0 end,
}

local openedUI = nil
ISGuitarUI = {
    open = function(player)
        openedUI = { player = player, close = function() end }
        return openedUI
    end,
}

local playedSounds = {}
local emitter = {
    playSoundImpl = function(_, soundName, targetSquare)
        table.insert(playedSounds, { sound = soundName, square = targetSquare })
    end,
}
function getWorld() return { getFreeEmitter = function() return emitter end } end
function getCore()
    return { isKey = function(_, name, key) return name == "Interact" and key == 18 end }
end

local clientMode = false
function isClient() return clientMode end
local clientCommands = {}
function sendClientCommand(player, module, command, args)
    table.insert(clientCommands, { player = player, module = module, command = command, args = args })
end
local worldSounds = {}
function addSound(player, x, y, z, radius, volume)
    table.insert(worldSounds, { player = player, x = x, y = y, z = z, radius = radius, volume = volume })
end

ISTimedActionQueue = {
    queued = {},
    add = function(action) table.insert(ISTimedActionQueue.queued, action) end,
}

local cellSquares = { ["10:20:0"] = currentSquare }
function getCell()
    return { getGridSquare = function(_, x, y, z)
        return cellSquares[tostring(x) .. ":" .. tostring(y) .. ":" .. tostring(z)]
    end }
end

dofile("PlayableGuitar/common/media/lua/client/PlayableGuitar_Client.lua")

assertEqual(#Events.OnGameStart.handlers, 1, "input registration deferred")
Events.OnGameStart.handlers[1]()
assertEqual(#Events.OnContextKey.handlers, 1, "context key registered")

PlayableGuitar.sawContextKey = false
PlayableGuitar.onContextKey(localPlayer, 0)
assertEqual(openedUI, nil, "E requires held guitar")
localPlayer.primary = guitar
PlayableGuitar.sawContextKey = false
PlayableGuitar.onContextKey(localPlayer, 0)
assertEqual(openedUI.player, localPlayer, "E opens guitar UI")

local cMajor = PlayableGuitarTheory.getChord(0, 1)
assertEqual(cMajor.functionalName, "I", "tonic function")
assertEqual(cMajor.chordName, "C", "C major chord label")
assertEqual(cMajor.notes[1], 0, "C major root")
assertEqual(cMajor.notes[2], 4, "C major third")
assertEqual(cMajor.notes[3], 7, "C major fifth")
local gDominant = PlayableGuitarTheory.getChord(7, 5)
assertEqual(gDominant.chordName, "D", "G major dominant transposes to D")
assertEqual(PlayableGuitarTheory.getChord(5, 4).chordName, "Bb", "F major uses diatonic flat spelling")
assertEqual(PlayableGuitarTheory.getChord(6, 7).chordName, "E#\194\176", "F-sharp leading tone keeps scale spelling")
assertEqual(PlayableGuitarTheory.getChord(11, 7).chordName, "A#\194\176", "B leading-tone chord")
assertEqual(PlayableGuitarTheory.resolvePerformance("n:24"), nil, "out-of-range note rejected")
assertEqual(PlayableGuitarTheory.resolvePerformance("c:12:1"), nil, "out-of-range key rejected")

clientMode = true
local action = PlayableGuitar.playChord(localPlayer, 0, 1)
assertEqual(#playedSounds, 3, "chord emits three simultaneous notes")
assertEqual(playedSounds[1].sound, "PlayableGuitar_Note_C3", "chord root sound")
assertEqual(playedSounds[2].sound, "PlayableGuitar_Note_E3", "chord third sound")
assertEqual(playedSounds[3].sound, "PlayableGuitar_Note_G3", "chord fifth sound")
assertEqual(clientCommands[1].args.performance, "c:0:1", "chord command uses functional identity")
assertEqual(action.maxTime, 14, "short visual action duration")

action:start()
assertEqual(action.animation, "Loot", "guitar action has visible animation")
assertEqual(action.primaryModel, guitar, "primary guitar model preserved")
assertEqual(action.secondaryModel, guitar, "two-handed guitar model preserved")

localPlayer.busy = true
PlayableGuitar.playNote(localPlayer, 23)
assertEqual(#ISTimedActionQueue.queued, 1, "busy player does not queue visual action")
assertEqual(playedSounds[#playedSounds].sound, "PlayableGuitar_Note_B4", "busy input still sounds immediately")
assertEqual(#clientCommands, 2, "busy input still reaches server")
localPlayer.busy = false

clientMode = false
PlayableGuitar.playNote(localPlayer, 12)
assertEqual(#worldSounds, 1, "single-player performance attracts zombies")

-- Server validation and replication.
local now = 1000
function getTimestampMs() return now end
local listener = {
    getOnlineID = function() return 2 end,
    DistTo = function() return 4 end,
}
function getOnlinePlayers() return javaList({ localPlayer, listener }) end
local serverCommands = {}
function sendServerCommand(target, module, command, args)
    table.insert(serverCommands, { target = target, module = module, command = command, args = args })
end

dofile("PlayableGuitar/common/media/lua/server/PlayableGuitar_Server.lua")
worldSounds = {}
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "c:7:5", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 1, "server accepts valid functional chord")
assertEqual(serverCommands[1].args.performance, "c:7:5", "server forwards validated chord")

now = 1100
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "n:23", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 2, "server accepts valid single note")

now = 1200
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "c:99:1", x = 10, y = 20, z = 0,
})
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "n:1", x = 30, y = 20, z = 0,
})
assertEqual(#worldSounds, 2, "server rejects malformed and remote performances")

localPlayer.primary = nil
now = 1300
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "n:1", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 2, "server requires authoritative held guitar")

print("PlayableGuitar core, theory, action, and server runtime tests passed")
