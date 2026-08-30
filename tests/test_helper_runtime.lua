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
    OnPlayerUpdate = event(),
    OnClientCommand = event(),
}

function require(name)
    if name == "ISUI/ISInventoryPaneContextMenu" then return true end
    error("mock module not found: " .. tostring(name))
end

local queuedEquips = {}
ISInventoryPaneContextMenu = {
    equipWeapon = function(item, primary, twoHands, playerNum)
        table.insert(queuedEquips, {
            item = item,
            primary = primary,
            twoHands = twoHands,
            playerNum = playerNum,
        })
    end,
}

local clientCommands = {}
function sendClientCommand(player, module, command, args)
    table.insert(clientCommands, { player = player, module = module, command = command, args = args })
end

function isClient() return true end

local drumstick = {
    getFullType = function() return "Base.Drumstick" end,
    getID = function() return 42 end,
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
        return {
            getFirstTypeRecurse = function() return inventoryItem end,
        }
    end,
    setPrimaryHandItem = function()
        error("client helper must not directly mutate hand state")
    end,
}

dofile("dev/PlayableDrumsTest/common/media/lua/client/PlayableDrums_TestEnvironment.lua")

PlayableDrumsTestClient.onPlayerUpdate(player)
assertEqual(#clientCommands, 0, "request waits for online player")

player.onlineID = 7
PlayableDrumsTestClient.onPlayerUpdate(player)
assertEqual(#clientCommands, 1, "setup request count")
assertEqual(clientCommands[1].module, "PlayableDrumsTest", "setup request module")

for _ = 1, 299 do
    PlayableDrumsTestClient.onPlayerUpdate(player)
end
assertEqual(#clientCommands, 1, "setup request is not retried early")
PlayableDrumsTestClient.onPlayerUpdate(player)
assertEqual(#clientCommands, 2, "setup request retries after network-ready grace period")

PlayableDrumsTestClient.onServerCommand("PlayableDrumsTest", "setupGranted", {})
PlayableDrumsTestClient.onPlayerUpdate(player)
assertEqual(#queuedEquips, 0, "equip waits for replicated inventory")

inventoryItem = drumstick
PlayableDrumsTestClient.onPlayerUpdate(player)
assertEqual(#queuedEquips, 1, "vanilla equip queued")
assertEqual(queuedEquips[1].primary, true, "equip primary")
assertEqual(queuedEquips[1].twoHands, false, "equip one hand")

primaryItem = drumstick
PlayableDrumsTestClient.onPlayerUpdate(player)
assertEqual(PlayableDrumsTestClient.state, "ready", "helper ready after held item")

primaryItem = nil
for _ = 1, 360 do
    PlayableDrumsTestClient.onPlayerUpdate(player)
end
assertEqual(#queuedEquips, 1, "helper does not re-equip after user unequips")

print("PlayableDrumsTest client state-machine tests passed")
