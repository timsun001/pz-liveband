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

Events = { OnClientCommand = event() }
Perks = { Carving = "Carving" }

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

local replicatedItems = {}
function sendAddItemToContainer(targetInventory, item)
    assertEqual(targetInventory, inventory, "replicated inventory")
    table.insert(replicatedItems, item)
end

local serverCommands = {}
function sendServerCommand(player, module, command, args)
    table.insert(serverCommands, { player = player, module = module, command = command, args = args })
end

local function javaList(values)
    return {
        size = function() return #values end,
        get = function(_, index) return values[index + 1] end,
    }
end

local origin = {
    getX = function() return 100 end,
    getY = function() return 200 end,
    getZ = function() return 0 end,
}
local squares = {}
for dy = -1, 1 do
    local objects = {}
    local square = {
        objects = objects,
        getObjects = function(self) return javaList(self.objects) end,
        AddTileObject = function(self, object) table.insert(self.objects, object) end,
    }
    squares["102:" .. tostring(200 + dy) .. ":0"] = square
end

function getCell()
    return {
        getGridSquare = function(_, x, y, z)
            return squares[tostring(x) .. ":" .. tostring(y) .. ":" .. tostring(z)]
        end,
    }
end

IsoObject = {
    new = function(square, spriteName)
        local object = {
            transmitted = false,
            getSprite = function()
                return { getName = function() return spriteName end }
            end,
            transmitCompleteItemToClients = function(self) self.transmitted = true end,
        }
        return object
    end,
}

local player = {
    god = false,
    ghost = false,
    getInventory = function() return inventory end,
    getCurrentSquare = function() return origin end,
    getPerkLevel = function() return 1 end,
    setGodMod = function(self, value) self.god = value end,
    setGhostMode = function(self, value) self.ghost = value end,
    getUsername = function() return "tester" end,
    getPrimaryHandItem = function()
        return { getFullType = function() return "Base.Drumstick" end }
    end,
    getSecondaryHandItem = function() return nil end,
    getOnlineID = function() return 42 end,
    getX = function() return 102 end,
    getY = function() return 200 end,
    getZ = function() return 0 end,
}

dofile("dev/PlayableDrumsTest/common/media/lua/server/PlayableDrums_TestServer.lua")

PlayableDrumsTestServer.onClientCommand("OtherModule", "requestSetup", player, {})
assertEqual(#inventory.items, 0, "unrelated command ignored")

PlayableDrumsTestServer.onClientCommand("PlayableDrumsTest", "requestSetup", player, {})
assertEqual(inventory:getItemCount("Base.Drumstick"), 2, "authoritative drumstick count")
assertEqual(inventory:getItemCount("Base.TreeBranch2"), 1, "authoritative branch count")
assertEqual(inventory:getItemCount("Base.HuntingKnife"), 1, "authoritative knife count")
assertEqual(#replicatedItems, 4, "all granted items replicated")
assertEqual(#serverCommands, 1, "grant acknowledgment count")
assertEqual(serverCommands[1].module, "PlayableDrumsTest", "grant acknowledgment module")
assertEqual(player.god, true, "god mode enabled")
assertEqual(player.ghost, true, "ghost mode enabled")
for _, square in pairs(squares) do
    assertEqual(#square.objects, 1, "one authoritative drum per target square")
    assertEqual(square.objects[1].transmitted, true, "spawned drum replicated")
end

PlayableDrumsTestServer.onClientCommand("PlayableDrumsTest", "requestSetup", player, {})
assertEqual(#inventory.items, 4, "repeated setup is idempotent")
assertEqual(#replicatedItems, 4, "repeated setup sends no duplicate items")
assertEqual(#serverCommands, 2, "repeated setup is acknowledged")
for _, square in pairs(squares) do
    assertEqual(#square.objects, 1, "repeated setup spawns no duplicate drums")
end

PlayableDrumsTestServer.onClientCommand("PlayableDrums", "playBeat", player, {
    sound = "PlayableDrums_Kick", x = 102, y = 200, z = 0,
})
PlayableDrumsTestServer.onClientCommand("PlayableDrums", "playBeat", player, {
    sound = "PlayableDrums_Snare", x = 102, y = 200, z = 0,
})
assertEqual(#serverCommands, 4, "every real beat receives a verification response")
assertEqual(serverCommands[3].args.count, 1, "first verified beat count")
assertEqual(serverCommands[4].args.count, 2, "second verified beat count")

print("PlayableDrumsTest server authority tests passed")
