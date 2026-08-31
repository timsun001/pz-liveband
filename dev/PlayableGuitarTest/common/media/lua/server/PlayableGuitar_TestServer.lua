require "PlayableGuitar_Theory"

PlayableGuitarTestServer = PlayableGuitarTestServer or {}

local performanceCountByPlayer = {}

local function addGuitarAuthoritatively(player)
    local inventory = player:getInventory()
    if inventory:getItemCount("Base.GuitarAcoustic", true) < 1 then
        local guitar = inventory:AddItem("Base.GuitarAcoustic")
        if guitar then sendAddItemToContainer(inventory, guitar) end
    end
end

local function hasHeldGuitar(player)
    local primary = player:getPrimaryHandItem()
    if primary and primary:getFullType() == "Base.GuitarAcoustic" then return true end
    local secondary = player:getSecondaryHandItem()
    return secondary and secondary:getFullType() == "Base.GuitarAcoustic" or false
end

local function verifyRealPerformance(player, args)
    if not player or not args or not hasHeldGuitar(player) then return end
    if not PlayableGuitarTheory.resolvePerformance(args.performance) then return end
    local x = tonumber(args.x)
    local y = tonumber(args.y)
    local z = tonumber(args.z)
    if not x or not y or not z then return end
    local dx = player:getX() - x
    local dy = player:getY() - y
    if dx * dx + dy * dy > 4 or math.abs(player:getZ() - z) > 0.1 then return end

    local playerId = tostring(player:getOnlineID())
    local count = (performanceCountByPlayer[playerId] or 0) + 1
    performanceCountByPlayer[playerId] = count
    sendServerCommand(player, "PlayableGuitarTest", "performanceVerified", {
        performance = args.performance,
        count = count,
    })
    print("[PlayableGuitarTest][REAL] Server independently verified performance #"
        .. tostring(count) .. " from " .. tostring(player:getUsername())
        .. " (" .. tostring(args.performance) .. ").")
end

function PlayableGuitarTestServer.onClientCommand(module, command, player, args)
    if module == "PlayableGuitar" and command == "playPerformance" then
        verifyRealPerformance(player, args)
        return
    end
    if module ~= "PlayableGuitarTest" or command ~= "requestSetup" or not player then return end

    addGuitarAuthoritatively(player)
    player:setGodMod(true)
    player:setGhostMode(true)
    sendServerCommand(player, "PlayableGuitarTest", "setupGranted", {})
    print("[PlayableGuitarTest] Granted authoritative setup to " .. tostring(player:getUsername()) .. ".")
end

Events.OnClientCommand.Add(PlayableGuitarTestServer.onClientCommand)
