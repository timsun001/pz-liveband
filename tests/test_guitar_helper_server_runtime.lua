local function assertEqual(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
    end
end

local function event()
    local value = { handlers = {} }
    function value.Add(handler) table.insert(value.handlers, handler) end
    return value
end
Events = { OnClientCommand = event(), OnServerStarted = event() }
function require() return true end

dofile("PlayableGuitar/common/media/lua/shared/PlayableGuitar_Theory.lua")
dofile("PlayableGuitar/common/media/lua/shared/PlayableGuitar_Instruments.lua")

local inventory = { items = {} }
function inventory:getItemCount(fullType)
    local count = 0
    for _, item in ipairs(self.items) do
        if item.fullType == fullType then count = count + 1 end
    end
    return count
end
function inventory:AddItem(fullType)
    local item = { fullType = fullType }
    table.insert(self.items, item)
    return item
end

local replicated = {}
function sendAddItemToContainer(target, item)
    assertEqual(target, inventory, "replicated target inventory")
    table.insert(replicated, item)
end
local serverCommands = {}
function sendServerCommand(player, module, command, args)
    table.insert(serverCommands, { player = player, module = module, command = command, args = args })
end

local guitar = { getFullType = function() return "Base.GuitarAcoustic" end }
local currentSquare = {
    getX = function() return 100 end,
    getY = function() return 200 end,
    getZ = function() return 0 end,
}
local player = {
    getInventory = function() return inventory end,
    setGodMod = function(self, value) self.god = value end,
    setGhostMode = function(self, value) self.ghost = value end,
    getPrimaryHandItem = function() return guitar end,
    getSecondaryHandItem = function() return guitar end,
    getOnlineID = function() return 42 end,
    getUsername = function() return "tester" end,
    getX = function() return 100 end,
    getY = function() return 200 end,
    getZ = function() return 0 end,
    getCurrentSquare = function() return currentSquare end,
}

dofile("dev/PlayableGuitarTest/common/media/lua/server/PlayableGuitar_TestServer.lua")

PlayableGuitarTestServer.onClientCommand("Other", "requestSetup", player, {})
assertEqual(#inventory.items, 0, "unrelated setup ignored")
PlayableGuitarTestServer.onClientCommand("PlayableGuitarTest", "requestSetup", player, {})
assertEqual(inventory:getItemCount("Base.GuitarAcoustic"), 1, "one authoritative guitar granted")
assertEqual(#inventory.items, 12, "all authoritative instruments granted")
assertEqual(#replicated, 12, "all instruments replicated")
assertEqual(player.god, true, "god mode enabled")
assertEqual(player.ghost, true, "ghost mode enabled")
assertEqual(serverCommands[1].module, "PlayableGuitarTest", "setup acknowledged")

PlayableGuitarTestServer.onClientCommand("PlayableGuitarTest", "requestSetup", player, {})
assertEqual(#inventory.items, 12, "repeated setup is idempotent")
assertEqual(#replicated, 12, "no duplicate instruments transmitted")

PlayableGuitarTestServer.onClientCommand("PlayableGuitar", "playPerformance", player, {
    performance = "c:0:1", instrument = "acoustic_guitar", x = 100, y = 200, z = 0,
})
assertEqual(serverCommands[3].command, "performanceVerified", "valid chord independently verified")
assertEqual(serverCommands[3].args.count, 1, "first performance count")
PlayableGuitarTestServer.onClientCommand("PlayableGuitar", "playPerformance", player, {
    performance = "n:23", instrument = "acoustic_guitar", x = 100, y = 200, z = 0,
})
assertEqual(serverCommands[4].args.count, 2, "valid note independently verified")
PlayableGuitarTestServer.onClientCommand("PlayableGuitar", "playPerformance", player, {
    performance = "n:24", instrument = "acoustic_guitar", x = 100, y = 200, z = 0,
})
assertEqual(#serverCommands, 4, "invalid note rejected by test oracle")

print("PlayableGuitarTest server authority tests passed")
