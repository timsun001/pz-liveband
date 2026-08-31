PlayableDrumsTestServer = PlayableDrumsTestServer or {}

local TEST_ITEMS = {
    { fullType = "Base.Drumstick", count = 2 },
    { fullType = "Base.TreeBranch2", count = 1 },
    { fullType = "Base.HuntingKnife", count = 1 },
}

local TEST_DRUMS = {
    { dx = 2, dy = -1, sprite = "recreational_01_64" },
    { dx = 2, dy = 0, sprite = "recreational_01_65" },
    { dx = 2, dy = 1, sprite = "recreational_01_69" },
}

local ALLOWED_TEST_SOUNDS = {
    PlayableDrums_Kick = true,
    PlayableDrums_Tom = true,
    PlayableDrums_Snare = true,
    PlayableDrums_Hat = true,
}

local VERIFIED_DRUM_SPRITES = {
    recreational_01_64 = true,
    recreational_01_65 = true,
    recreational_01_69 = true,
}

local beatCountByPlayer = {}

local function squareHasSprite(square, spriteName)
    if not square then
        return false
    end

    local objects = square:getObjects()
    for index = 0, objects:size() - 1 do
        local object = objects:get(index)
        local sprite = object and object:getSprite()
        if sprite and sprite:getName() == spriteName then
            return true
        end
    end
    return false
end

local function addItemsAuthoritatively(player)
    local inventory = player:getInventory()
    for _, itemSpec in ipairs(TEST_ITEMS) do
        local count = inventory:getItemCount(itemSpec.fullType, true)
        while count < itemSpec.count do
            local item = inventory:AddItem(itemSpec.fullType)
            if not item then
                break
            end
            sendAddItemToContainer(inventory, item)
            count = count + 1
        end
    end
end

local function hasHeldDrumstick(player)
    local primary = player:getPrimaryHandItem()
    if primary and primary:getFullType() == "Base.Drumstick" then
        return true
    end
    local secondary = player:getSecondaryHandItem()
    return secondary and secondary:getFullType() == "Base.Drumstick"
end

local function hasVerifiedDrumAt(x, y, z)
    local square = getCell():getGridSquare(x, y, z)
    if not square then
        return false
    end
    local objects = square:getObjects()
    for index = 0, objects:size() - 1 do
        local object = objects:get(index)
        local sprite = object and object:getSprite()
        local spriteName = sprite and sprite:getName()
        if spriteName and VERIFIED_DRUM_SPRITES[spriteName] then
            return true
        end
    end
    return false
end

local function verifyRealBeat(player, args)
    if not player or not args or not ALLOWED_TEST_SOUNDS[args.sound] or not hasHeldDrumstick(player) then
        return
    end
    local x = tonumber(args.x)
    local y = tonumber(args.y)
    local z = tonumber(args.z)
    if not x or not y or not z or not hasVerifiedDrumAt(x, y, z) then
        return
    end
    local dx = player:getX() - x
    local dy = player:getY() - y
    if dx * dx + dy * dy > 16 or math.abs(player:getZ() - z) > 1 then
        return
    end

    local playerId = tostring(player:getOnlineID())
    local beatCount = (beatCountByPlayer[playerId] or 0) + 1
    beatCountByPlayer[playerId] = beatCount
    sendServerCommand(player, "PlayableDrumsTest", "beatVerified", {
        sound = args.sound,
        x = x,
        y = y,
        z = z,
        count = beatCount,
    })
    print("[PlayableDrumsTest][REAL] Server independently verified beat #"
        .. tostring(beatCount) .. " from " .. tostring(player:getUsername())
        .. " (" .. tostring(args.sound) .. ").")
end

local function spawnDrumsAuthoritatively(player)
    local origin = player:getCurrentSquare()
    if not origin then
        return
    end

    for _, drum in ipairs(TEST_DRUMS) do
        local square = getCell():getGridSquare(
            origin:getX() + drum.dx,
            origin:getY() + drum.dy,
            origin:getZ()
        )
        if square and not squareHasSprite(square, drum.sprite) then
            local object = IsoObject.new(square, drum.sprite, "PlayableDrumsTest", false)
            square:AddTileObject(object)
            object:transmitCompleteItemToClients()
        end
    end
end

function PlayableDrumsTestServer.onClientCommand(module, command, player, args)
    if module == "PlayableDrums" and command == "playBeat" then
        verifyRealBeat(player, args)
        return
    end
    if module ~= "PlayableDrumsTest" or command ~= "requestSetup" or not player then
        return
    end

    addItemsAuthoritatively(player)
    spawnDrumsAuthoritatively(player)

    if player:getPerkLevel(Perks.Carving) < 1 then
        player:setPerkLevelDebug(Perks.Carving, 1)
        player:getXp():setXPToLevel(Perks.Carving, 1)
    end

    player:setGodMod(true)
    player:setGhostMode(true)

    sendServerCommand(player, "PlayableDrumsTest", "setupGranted", {})
    print("[PlayableDrumsTest] Granted authoritative setup to " .. tostring(player:getUsername()) .. ".")
end

Events.OnClientCommand.Add(PlayableDrumsTestServer.onClientCommand)
