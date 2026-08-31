local handlers = {}

Events = {
    OnFETick = { Add = function(fn) handlers.frontend = fn end },
    OnPreUIDraw = { Add = function(fn) handlers.preUIDraw = fn end },
    OnPlayerUpdate = { Add = function(fn) handlers.player = fn end },
    OnServerCommand = { Add = function(fn) handlers.server = fn end },
    OnGameTimeLoaded = { Add = function(fn) handlers.gameTime = fn end },
}

local configLines = {
    "enabled=true",
    "host=127.0.0.1",
    "port=16261",
    "username=tester",
    "password=test-password",
    "phase=1",
}

function getFileReader()
    local index = 0
    return {
        readLine = function()
            index = index + 1
            return configLines[index]
        end,
        close = function() end,
    }
end

function require()
    return true
end

function getCore()
    return { getDebug = function() return true end }
end

dofile("dev/PlayableDrumsTest/common/media/lua/client/PlayableDrums_TestAutomation.lua")

assert(type(handlers.frontend) == "function", "frontend automation handler not registered")
assert(type(handlers.player) == "function", "player automation handler not registered")
assert(type(handlers.server) == "function", "server automation handler not registered")
assert(type(handlers.gameTime) == "function", "game-time automation handler not registered")

local loadingState = { forceDone = false }
local stateMachine = { current = loadingState }
local currentField = {
    getName = function()
        return "current"
    end,
}
local forceDoneField = {
    getName = function()
        return "forceDone"
    end,
    setBoolean = function(_, target, value)
        target.forceDone = value
    end,
}

GameWindow = { states = stateMachine }
function getClassSimpleName(value)
    assert(value == loadingState, "automation inspected the wrong game state")
    return "GameLoadingState"
end
function getNumClassFields(value)
    assert(value == stateMachine or value == loadingState, "automation enumerated fields on the wrong object")
    return 1
end
function getClassField(value, index)
    assert(index == 0, "automation requested the wrong reflected field index")
    if value == stateMachine then
        return currentField
    end
    assert(value == loadingState, "automation requested a field on the wrong object")
    return forceDoneField
end
function getClassFieldVal(value, field)
    assert(value == stateMachine and field == currentField, "automation read the wrong reflected field")
    return loadingState
end

handlers.gameTime()
assert(loadingState.forceDone == true, "loading-state continuation was not armed")

handlers = {}
loadingState.forceDone = false
dofile("dev/PlayableGuitarTest/common/media/lua/client/PlayableGuitar_TestAutomation.lua")

assert(type(handlers.frontend) == "function", "guitar frontend automation handler not registered")
assert(type(handlers.preUIDraw) == "function", "guitar pre-UI automation handler not registered")
assert(type(handlers.player) == "function", "guitar player automation handler not registered")
assert(type(handlers.server) == "function", "guitar server automation handler not registered")
assert(type(handlers.gameTime) == "function", "guitar game-time automation handler not registered")
handlers.gameTime()
assert(loadingState.forceDone == true, "guitar loading-state continuation was not armed")

print("PlayableDrumsTest and PlayableGuitarTest real-game automation load tests passed")
