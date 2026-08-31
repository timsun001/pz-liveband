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
Events = { OnServerCommand = event(), OnPlayerUpdate = event() }

function require(name)
    if name == "ISUI/ISInventoryPaneContextMenu" then return true end
    if name == "PlayableGuitar_Instruments" then return PlayableGuitarInstruments end
    error("mock module not found: " .. tostring(name))
end

dofile("PlayableGuitar/common/media/lua/shared/PlayableGuitar_Instruments.lua")

local queuedEquips = {}
ISInventoryPaneContextMenu = {
    equipWeapon = function(item, primary, twoHands, playerNum)
        table.insert(queuedEquips, {
            item = item, primary = primary, twoHands = twoHands, playerNum = playerNum,
        })
    end,
}

local clientCommands = {}
function sendClientCommand(player, module, command, args)
    table.insert(clientCommands, { player = player, module = module, command = command, args = args })
end
function isClient() return true end

local guitar = {
    getFullType = function() return "Base.GuitarAcoustic" end,
    getID = function() return 81 end,
}
local inventoryItem = nil
local primaryItem = nil
local player = {
    onlineID = -1,
    getOnlineID = function(self) return self.onlineID end,
    getPlayerNum = function() return 0 end,
    getPrimaryHandItem = function() return primaryItem end,
    getSecondaryHandItem = function() return nil end,
    getInventory = function()
        return { getFirstTypeRecurse = function() return inventoryItem end }
    end,
    setPrimaryHandItem = function() error("helper must not directly mutate hand state") end,
}

dofile("dev/PlayableGuitarTest/common/media/lua/client/PlayableGuitar_TestEnvironment.lua")

PlayableGuitarTestClient.onPlayerUpdate(player)
assertEqual(#clientCommands, 0, "setup waits for online player")
player.onlineID = 7
PlayableGuitarTestClient.onPlayerUpdate(player)
assertEqual(#clientCommands, 1, "setup requested from server")

for _ = 1, 299 do PlayableGuitarTestClient.onPlayerUpdate(player) end
assertEqual(#clientCommands, 1, "setup is not retried early")
PlayableGuitarTestClient.onPlayerUpdate(player)
assertEqual(#clientCommands, 2, "setup retries after grace period")

PlayableGuitarTestClient.onServerCommand("PlayableGuitarTest", "setupGranted", {})
PlayableGuitarTestClient.onPlayerUpdate(player)
assertEqual(#queuedEquips, 0, "equip waits for replication")
inventoryItem = guitar
PlayableGuitarTestClient.onPlayerUpdate(player)
assertEqual(#queuedEquips, 1, "vanilla equip queued")
assertEqual(queuedEquips[1].primary, true, "guitar equips in primary hand")
assertEqual(queuedEquips[1].twoHands, true, "guitar equips two-handed")

primaryItem = guitar
PlayableGuitarTestClient.onPlayerUpdate(player)
assertEqual(PlayableGuitarTestClient.state, "ready", "helper reaches terminal ready state")
primaryItem = nil
for _ = 1, 360 do PlayableGuitarTestClient.onPlayerUpdate(player) end
assertEqual(#queuedEquips, 1, "terminal helper does not force re-equip")

print("PlayableGuitarTest client state-machine tests passed")
