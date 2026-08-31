require "PlayableGuitar_Theory"
require "PlayableGuitar_Instruments"

PlayableGuitarTestServer = PlayableGuitarTestServer or {}

local performanceCountByPlayer = {}
local testPianoSquareByPlayer = {}

local TEST_INSTRUMENTS = {
    "Base.GuitarAcoustic", "Base.GuitarElectric", "Base.GuitarElectricBass",
    "Base.Banjo", "Base.Keytar", "Base.Violin", "Base.Flute", "Base.Saxophone",
    "Base.Trumpet", "Base.Harmonica", "Base.Whistle", "Base.Whistle_Bone",
}

local function addInstrumentsAuthoritatively(player)
    local inventory = player:getInventory()
    for _, fullType in ipairs(TEST_INSTRUMENTS) do
        if inventory:getItemCount(fullType, true) < 1 then
            local instrument = inventory:AddItem(fullType)
            if instrument then sendAddItemToContainer(inventory, instrument) end
        end
    end
end

local function findVanillaPianoSprite()
    if not getSprite then return nil end
    for index = 0, 127 do
        local spriteName = "recreational_01_" .. tostring(index)
        local sprite = getSprite(spriteName)
        local properties = sprite and sprite:getProperties()
        local customName = properties and properties:has("CustomName")
            and properties:get("CustomName") or nil
        if customName == "Piano" or customName == "Grand Piano" then
            return spriteName
        end
    end
    return nil
end

local function spawnPianoAuthoritatively(player)
    local origin = player:getCurrentSquare()
    local spriteName = findVanillaPianoSprite()
    if not origin or not spriteName then return end
    local square = getCell():getGridSquare(origin:getX() + 2, origin:getY(), origin:getZ())
    if not square then return end
    local piano = nil
    local objects = square:getObjects()
    for index = 0, objects:size() - 1 do
        local object = objects:get(index)
        local properties = object and object:getProperties()
        local customName = properties and properties:has("CustomName")
            and properties:get("CustomName") or nil
        if customName == "Piano" or customName == "Grand Piano" then piano = object break end
    end
    if not piano then
        piano = IsoObject.new(square, spriteName, "PlayableGuitarTest", false)
        square:AddTileObject(piano)
        piano:transmitCompleteItemToClients()
    end
    testPianoSquareByPlayer[tostring(player:getOnlineID())] = square
    print("[PlayableGuitarTest] Spawned vanilla piano test component " .. tostring(spriteName) .. ".")
end

local function getPerformanceSource(player)
    local instrument, definition = PlayableGuitarInstruments.getHeld(player)
    if instrument then
        return instrument, definition, instrument:getFullType(), player:getCurrentSquare()
    end
    local piano, square = PlayableGuitarInstruments.findNearbyPiano(player, 2)
    if piano then
        return piano, PlayableGuitarInstruments.getById("piano"), "World.Piano", square
    end
    return nil, nil, nil, nil
end

local function verifyRealPerformance(player, args)
    if not player or not args then return end
    local instrument, definition, fullType, sourceSquare = getPerformanceSource(player)
    local resolved = PlayableGuitarTheory.resolvePerformance(args.performance)
    if not instrument or args.instrument ~= definition.id
            or not PlayableGuitarInstruments.supportsPerformance(definition, resolved) then return end
    local x = tonumber(args.x)
    local y = tonumber(args.y)
    local z = tonumber(args.z)
    if not x or not y or not z then return end
    if not sourceSquare or x ~= sourceSquare:getX() or y ~= sourceSquare:getY()
            or z ~= sourceSquare:getZ() then return end
    local dx = player:getX() - x
    local dy = player:getY() - y
    if dx * dx + dy * dy > 4 or math.abs(player:getZ() - z) > 0.1 then return end

    local playerId = tostring(player:getOnlineID())
    local count = (performanceCountByPlayer[playerId] or 0) + 1
    performanceCountByPlayer[playerId] = count
    sendServerCommand(player, "PlayableGuitarTest", "performanceVerified", {
        performance = args.performance,
        instrument = definition.id,
        fullType = fullType,
        count = count,
    })
    print("[PlayableGuitarTest][REAL] Server independently verified performance #"
        .. tostring(count) .. " from " .. tostring(player:getUsername())
        .. " (" .. tostring(fullType) .. ", "
        .. tostring(args.performance) .. ").")
end

function PlayableGuitarTestServer.onClientCommand(module, command, player, args)
    if module == "PlayableGuitar" and command == "playPerformance" then
        verifyRealPerformance(player, args)
        return
    end
    if module ~= "PlayableGuitarTest" or command ~= "requestSetup" or not player then return end

    addInstrumentsAuthoritatively(player)
    spawnPianoAuthoritatively(player)
    player:setGodMod(true)
    player:setGhostMode(true)
    sendServerCommand(player, "PlayableGuitarTest", "setupGranted", {})
    print("[PlayableGuitarTest] Granted authoritative setup to " .. tostring(player:getUsername()) .. ".")
end

function PlayableGuitarTestServer.onServerStarted()
    local pianoSprite = findVanillaPianoSprite()
    if pianoSprite then
        print("[PlayableGuitarTest][REAL][PASS] Located vanilla piano component "
            .. tostring(pianoSprite) .. " from live B42 tile properties.")
    else
        print("[PlayableGuitarTest][REAL][FAIL] No vanilla Piano/Grand Piano sprite was discoverable.")
    end
end

Events.OnClientCommand.Add(PlayableGuitarTestServer.onClientCommand)
Events.OnServerStarted.Add(PlayableGuitarTestServer.onServerStarted)
