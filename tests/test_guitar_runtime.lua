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
    OnFillInventoryObjectContextMenu = event(),
    OnFillWorldObjectContextMenu = event(),
    OnGameStart = event(),
}

Keyboard = { KEY_NONE = 0, KEY_K = 37 }
keyBinding = {}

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
function ISBaseTimedAction:setOverrideHandModelsString(primary, secondary)
    self.primaryModelString = primary
    self.secondaryModelString = secondary
end
function ISBaseTimedAction:forceStop() self.forcedStop = true end

dofile("PlayableGuitar/common/media/lua/shared/PlayableGuitar_Theory.lua")
moduleLoaders["PlayableGuitar_Theory"] = function() return PlayableGuitarTheory end
dofile("PlayableGuitar/common/media/lua/shared/PlayableGuitar_Instruments.lua")
moduleLoaders["PlayableGuitar_Instruments"] = function() return PlayableGuitarInstruments end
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
        getObjects = function() return javaList({}) end,
    }
end

local function instrument(fullType, displayName)
    return {
        getFullType = function() return fullType end,
        getDisplayName = function() return displayName end,
    }
end
local guitar = instrument("Base.GuitarAcoustic", "Acoustic Guitar")
local bass = instrument("Base.GuitarElectricBass", "Electric Bass")
local trumpet = instrument("Base.Trumpet", "Trumpet")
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
    setVariable = function(self, key, value) self.variables[key] = value end,
    clearVariable = function(self, key) self.variables[key] = nil end,
    getOnlineID = function() return 1 end,
    getX = function() return 10 end,
    getY = function() return 20 end,
    getZ = function() return 0 end,
}
localPlayer.variables = {}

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
local core = {
    isKey = function(_, name, key)
        return name == "Play Instrument" and key == Keyboard.KEY_K
    end,
    getKey = function(_, name)
        return name == "Play Instrument" and Keyboard.KEY_K or Keyboard.KEY_NONE
    end,
}
function getCore() return core end
function getKeyName(key) return key == Keyboard.KEY_K and "K" or "NONE" end
function getText(key, value) return value and (key .. " [" .. value .. "]") or key end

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

local now = 1000
function getTimestampMs() return now end

local cellSquares = { ["10:20:0"] = currentSquare }
function getCell()
    return { getGridSquare = function(_, x, y, z)
        return cellSquares[tostring(x) .. ":" .. tostring(y) .. ":" .. tostring(z)]
    end }
end

dofile("PlayableGuitar/common/media/lua/client/PlayableGuitar_Client.lua")

assertEqual(#Events.OnGameStart.handlers, 1, "input registration deferred")
assertEqual(keyBinding[2].value, "Play Instrument", "instrument binding registered")
assertEqual(keyBinding[2].key, Keyboard.KEY_K, "instrument binding defaults to unused K")
Events.OnGameStart.handlers[1]()
assertEqual(#Events.OnKeyStartPressed.handlers, 1, "instrument shortcut registered")
assertEqual(#Events.OnContextKey.handlers, 0, "vanilla Interact/E is not intercepted")
assertEqual(#Events.OnFillInventoryObjectContextMenu.handlers, 1, "inventory menu registered")
assertEqual(#Events.OnFillWorldObjectContextMenu.handlers, 1, "world menu registered")

function getSpecificPlayer() return localPlayer end
PlayableGuitar.onKeyStartPressed(18)
assertEqual(openedUI, nil, "E no longer opens instrument UI")
localPlayer.primary = guitar
PlayableGuitar.onKeyStartPressed(Keyboard.KEY_K)
assertEqual(openedUI.player, localPlayer, "K opens guitar UI")
assertEqual(#ISTimedActionQueue.queued, 1, "K queues a persistent performance action")
local sessionAction = PlayableGuitar.performanceAction
assertEqual(sessionAction.maxTime, -1, "performance action remains active while UI is open")
assertEqual(sessionAction:isValid(), true, "performance session stays valid without a note payload")
sessionAction:start()
assertEqual(localPlayer.variables.GuitarAnimSpeed, 0.0, "K enters the frozen ready frame")

local inventoryContext = { options = {} }
function inventoryContext:addOption(title, target, callback, playerNum)
    local option = { title = title, target = target, callback = callback, playerNum = playerNum }
    table.insert(self.options, option)
    return option
end
Events.OnFillInventoryObjectContextMenu.handlers[1](0, inventoryContext, { guitar })
assertEqual(#inventoryContext.options, 1, "instrument inventory menu added")
assertEqual(inventoryContext.options[1].title, "ContextMenu_PlayableGuitar_Play [K]", "menu shows shortcut")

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
assertEqual(clientCommands[1].args.instrument, "acoustic_guitar", "command includes held instrument identity")
assertEqual(action, sessionAction, "playing reuses the persistent performance action")
assertEqual(localPlayer.variables.GuitarAnimSpeed, 1.0, "playing resumes the animation")
now = 1999
sessionAction:update()
assertEqual(localPlayer.variables.GuitarAnimSpeed, 1.0, "animation keeps running for one second")
now = 2000
sessionAction:update()
assertEqual(localPlayer.variables.GuitarAnimSpeed, 0.0, "animation freezes after one idle second")

assertEqual(action.animation, "PlayGuitar", "guitar uses custom standing performance animation")
assertEqual(action.primaryModelString, nil, "release guitar leaves the primary prop slot empty")
assertEqual(action.secondaryModelString, "PlayableGuitar_Acoustic_Play",
    "release guitar uses the PZ-verified R0 secondary-hand model")
assertEqual(PlayableGuitarInstruments.getById("violin").actionAnim, "CraftWeapon1H", "violin pose mapped")
assertEqual(PlayableGuitarInstruments.getById("flute").actionAnim, "BlowGlass", "wind pose mapped")
assertEqual(PlayableGuitarInstruments.getById("piano").actionAnim, "Craft", "piano pose mapped")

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
    performance = "c:7:5", instrument = "acoustic_guitar", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 1, "server accepts valid functional chord")
assertEqual(serverCommands[1].args.performance, "c:7:5", "server forwards validated chord")

now = 1100
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "n:23", instrument = "acoustic_guitar", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 2, "server accepts valid single note")

now = 1200
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "c:99:1", instrument = "acoustic_guitar", x = 10, y = 20, z = 0,
})
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "n:1", instrument = "acoustic_guitar", x = 30, y = 20, z = 0,
})
assertEqual(#worldSounds, 2, "server rejects malformed and remote performances")

localPlayer.primary = nil
now = 1300
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "n:1", instrument = "acoustic_guitar", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 2, "server requires authoritative held guitar")

-- Monophonic instruments use their own voices and reject chord payloads on both sides.
localPlayer.primary = bass
clientMode = true
local beforeBass = #playedSounds
PlayableGuitar.playNote(localPlayer, 0)
assertEqual(playedSounds[#playedSounds].sound, "PlayableGuitar_Bass_Note_C3", "bass uses its own voice")
assertEqual(clientCommands[#clientCommands].args.instrument, "electric_bass", "bass identity sent")
PlayableGuitar.playChord(localPlayer, 0, 1)
assertEqual(#playedSounds, beforeBass + 1, "bass rejects local chord")

clientMode = false
localPlayer.primary = trumpet
local trumpetAction = PlayableGuitar.playNote(localPlayer, 12)
assertEqual(playedSounds[#playedSounds].sound, "PlayableGuitar_Trumpet_Note_C4", "trumpet voice selected")
trumpetAction:start()
assertEqual(trumpetAction.primaryModel, trumpet, "one-handed instrument model preserved")
assertEqual(trumpetAction.secondaryModel, nil, "one-handed instrument does not duplicate hand model")
assertEqual(trumpetAction.animation, "BlowGlass", "brass uses closest blowing pose")

now = 1400
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "c:0:1", instrument = "trumpet", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 3, "server rejects trumpet chord")
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "n:12", instrument = "trumpet", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 4, "server accepts trumpet single note")

-- Piano furniture is a server-validated polyphonic world source.
local pianoObject = {
    getProperties = function()
        return {
            has = function(_, key) return key == "CustomName" or key == "GroupName" end,
            get = function(_, key)
            if key == "CustomName" then return "Piano" end
            if key == "GroupName" then return "Piano" end
            return nil
            end,
        }
    end,
}
local pianoSquare = square(11, 20, 0)
pianoSquare.getObjects = function() return javaList({ pianoObject }) end
cellSquares["11:20:0"] = pianoSquare
localPlayer.primary = nil
clientMode = true
local pianoAction = PlayableGuitar.playChord(localPlayer, 0, 1)
assertEqual(clientCommands[#clientCommands].args.instrument, "piano", "piano identity sent")
assertEqual(clientCommands[#clientCommands].args.x, 11, "piano sound originates at furniture square")
pianoAction:start()
assertEqual(pianoAction.animation, "Craft", "piano uses two-hand work pose")

now = 1500
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "c:0:1", instrument = "piano", x = 11, y = 20, z = 0,
})
assertEqual(#worldSounds, 5, "server accepts a chord from verified nearby piano furniture")
PlayableGuitarServer.onClientCommand("PlayableGuitar", "playPerformance", localPlayer, {
    performance = "c:0:2", instrument = "piano", x = 10, y = 20, z = 0,
})
assertEqual(#worldSounds, 5, "server rejects piano sound at a forged non-piano square")

print("PlayableGuitar core, theory, action, and server runtime tests passed")
