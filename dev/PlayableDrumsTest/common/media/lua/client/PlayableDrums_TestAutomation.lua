require "ISUI/ISInventoryPaneContextMenu"

PlayableDrumsTestAutomation = PlayableDrumsTestAutomation or {}

local CONFIG_FILE = "PlayableDrumsTest_Automation.ini"
local STATE_WAITING_FOR_READY = "waiting-for-ready"
local STATE_WAITING_FOR_UNEQUIP = "waiting-for-unequip"
local STATE_VERIFYING_UNEQUIPPED = "verifying-unequipped"
local STATE_WAITING_FOR_REEQUIP = "waiting-for-reequip"
local STATE_WAITING_FOR_BEAT = "waiting-for-beat"
local STATE_WAITING_FOR_RECONNECT_STABILITY = "waiting-for-reconnect-stability"
local STATE_DONE = "done"
local STATE_FAILED = "failed"

local config = nil
local connectAttempted = false
local connectCooldown = 0

PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_READY
PlayableDrumsTestAutomation.ticks = 0
PlayableDrumsTestAutomation.deadline = 0
PlayableDrumsTestAutomation.stableUntil = 0
PlayableDrumsTestAutomation.beatVerified = false

local function trim(value)
    return value and value:match("^%s*(.-)%s*$") or ""
end

local function readConfig()
    local values = {}
    local reader = getFileReader(CONFIG_FILE, false)
    if not reader then
        return values
    end

    while true do
        local line = reader:readLine()
        if not line then
            break
        end
        local key, value = line:match("^([^=]+)=(.*)$")
        if key then
            values[trim(key)] = trim(value)
        end
    end
    reader:close()
    return values
end

local function writePhase(phase)
    if not config then
        return
    end
    local writer = getFileWriter(CONFIG_FILE, true, false)
    writer:write("enabled=true\r\n")
    writer:write("host=" .. tostring(config.host or "127.0.0.1") .. "\r\n")
    writer:write("port=" .. tostring(config.port or "16261") .. "\r\n")
    writer:write("username=" .. tostring(config.username or "timsun001") .. "\r\n")
    writer:write("password=" .. tostring(config.password or "") .. "\r\n")
    writer:write("phase=" .. tostring(phase) .. "\r\n")
    writer:close()
    config.phase = phase
end

local function isEnabled()
    if not config then
        config = readConfig()
    end
    return config.enabled == "true" and config.phase ~= "done" and config.phase ~= "failed"
end

local function isDrumstick(item)
    return item and item:getFullType() == "Base.Drumstick"
end

local function heldDrumstick(player)
    local primary = player:getPrimaryHandItem()
    if isDrumstick(primary) then
        return primary
    end
    local secondary = player:getSecondaryHandItem()
    if isDrumstick(secondary) then
        return secondary
    end
    return nil
end

local function fail(message)
    PlayableDrumsTestAutomation.state = STATE_FAILED
    print("[PlayableDrumsTest][REAL][FAIL] " .. tostring(message))
    writePhase("failed")
end

local function pass(message)
    print("[PlayableDrumsTest][REAL][PASS] " .. tostring(message))
end

local function findNearbyDrum(player)
    local origin = player:getCurrentSquare()
    if not origin then
        return nil, nil
    end

    for radius = 0, 4 do
        for dx = -radius, radius do
            for dy = -radius, radius do
                if math.abs(dx) == radius or math.abs(dy) == radius then
                    local square = getCell():getGridSquare(
                        origin:getX() + dx,
                        origin:getY() + dy,
                        origin:getZ()
                    )
                    if square then
                        local objects = square:getObjects()
                        for index = 0, objects:size() - 1 do
                            local object = objects:get(index)
                            local sprite = object and object:getSprite()
                            local spriteName = sprite and sprite:getName()
                            local drumKind = spriteName and PlayableDrums.DrumSprites[spriteName]
                            if drumKind then
                                return object, drumKind
                            end
                        end
                    end
                end
            end
        end
    end
    return nil, nil
end

local function beginReconnect()
    pass("First session completed; requesting a clean quit-to-menu for reconnect verification.")
    writePhase("2")
    getCore():quit()
end

function PlayableDrumsTestAutomation.onServerCommand(module, command, args)
    if module == "PlayableDrumsTest" and command == "beatVerified" then
        PlayableDrumsTestAutomation.beatVerified = true
        pass("Server accepted a beat with a replicated held drumstick and a real drum object.")
    end
end

function PlayableDrumsTestAutomation.onPlayerUpdate(player)
    if not isEnabled() or not player or player:getPlayerNum() ~= 0 then
        return
    end

    PlayableDrumsTestAutomation.ticks = PlayableDrumsTestAutomation.ticks + 1
    local ticks = PlayableDrumsTestAutomation.ticks
    local state = PlayableDrumsTestAutomation.state

    if state == STATE_DONE or state == STATE_FAILED then
        return
    end

    if state == STATE_WAITING_FOR_READY then
        if not PlayableDrumsTestClient or PlayableDrumsTestClient.state ~= "ready" then
            return
        end

        local held = heldDrumstick(player)
        if not held then
            return
        end
        local replicated = player:getInventory():getItemWithID(held:getID())
        if replicated ~= held then
            fail("Held drumstick is not the replicated inventory object.")
            return
        end

        if config.phase == "2" then
            local count = player:getInventory():getItemCount("Base.Drumstick", true)
            if count ~= 2 then
                fail("Reconnect inventory contains " .. tostring(count) .. " drumsticks; expected exactly 2.")
                return
            end
            pass("Reconnect restored the same server-authoritative held item with no duplicate grant.")
            PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_RECONNECT_STABILITY
            PlayableDrumsTestAutomation.stableUntil = ticks + 360
            return
        end

        pass("Initial auto-equip completed through the vanilla timed-action path.")
        ISInventoryPaneContextMenu.unequipItem(held, player:getPlayerNum())
        PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_UNEQUIP
        PlayableDrumsTestAutomation.deadline = ticks + 600
        print("[PlayableDrumsTest][REAL] Vanilla unequip action queued.")
        return
    end

    if state == STATE_WAITING_FOR_UNEQUIP then
        if not heldDrumstick(player) then
            pass("Vanilla unequip cleared the hand.")
            PlayableDrumsTestAutomation.state = STATE_VERIFYING_UNEQUIPPED
            PlayableDrumsTestAutomation.stableUntil = ticks + 360
            return
        end
        if ticks >= PlayableDrumsTestAutomation.deadline then
            fail("Vanilla unequip did not clear the hand before the timeout.")
        end
        return
    end

    if state == STATE_VERIFYING_UNEQUIPPED then
        if heldDrumstick(player) then
            fail("Test helper forced the drumstick back into a hand after a successful unequip.")
            return
        end
        if ticks >= PlayableDrumsTestAutomation.stableUntil then
            pass("Hand stayed empty beyond the former 180-tick retry window.")
            local drumstick = player:getInventory():getFirstTypeRecurse("Base.Drumstick")
            if not drumstick then
                fail("Replicated drumstick disappeared from inventory after unequip.")
                return
            end
            ISInventoryPaneContextMenu.equipWeapon(
                drumstick,
                true,
                false,
                player:getPlayerNum()
            )
            PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_REEQUIP
            PlayableDrumsTestAutomation.deadline = ticks + 600
            print("[PlayableDrumsTest][REAL] Manual vanilla re-equip action queued.")
        end
        return
    end

    if state == STATE_WAITING_FOR_REEQUIP then
        local held = heldDrumstick(player)
        if held then
            if player:getInventory():getItemWithID(held:getID()) ~= held then
                fail("Manual re-equip selected a stale or ghost item reference.")
                return
            end
            pass("Manual vanilla re-equip completed with the replicated inventory object.")
            local drum, drumKind = findNearbyDrum(player)
            if not drum then
                fail("No replicated test drum was found within four tiles.")
                return
            end
            PlayableDrumsTestAutomation.beatVerified = false
            PlayableDrums.onPlay(player, drum, drumKind, "single")
            PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_BEAT
            PlayableDrumsTestAutomation.deadline = ticks + 1200
            print("[PlayableDrumsTest][REAL] Real drum interaction queued for " .. tostring(drumKind) .. ".")
            return
        end
        if ticks >= PlayableDrumsTestAutomation.deadline then
            fail("Manual re-equip did not restore the held drumstick before the timeout.")
        end
        return
    end

    if state == STATE_WAITING_FOR_BEAT then
        if PlayableDrumsTestAutomation.beatVerified then
            beginReconnect()
            PlayableDrumsTestAutomation.state = STATE_DONE
            return
        end
        if ticks >= PlayableDrumsTestAutomation.deadline then
            fail("The queued drum interaction produced no server-verified beat.")
        end
        return
    end

    if state == STATE_WAITING_FOR_RECONNECT_STABILITY then
        local held = heldDrumstick(player)
        if not held then
            fail("Reconnect-held drumstick disappeared during the stability window.")
            return
        end
        if player:getInventory():getItemWithID(held:getID()) ~= held then
            fail("Reconnect-held item changed into a stale or ghost reference.")
            return
        end
        if ticks >= PlayableDrumsTestAutomation.stableUntil then
            pass("Reconnect remained stable for 360 ticks; full real-game equipment cycle passed.")
            writePhase("done")
            PlayableDrumsTestAutomation.state = STATE_DONE
        end
    end
end

function PlayableDrumsTestAutomation.onFETick()
    if not isEnabled() then
        return
    end
    if isClient() then
        connectAttempted = false
        return
    end
    if connectCooldown > 0 then
        connectCooldown = connectCooldown - 1
        return
    end
    if connectAttempted then
        return
    end
    if not MainScreen or not MainScreen.instance or not ConnectToServer or not ConnectToServer.instance then
        return
    end

    local parent = ServerConnectPopup and ServerConnectPopup.instance or MainScreen.instance
    connectAttempted = true
    connectCooldown = 600
    print("[PlayableDrumsTest][REAL] Auto-connecting to "
        .. tostring(config.host or "127.0.0.1") .. ":" .. tostring(config.port or "16261")
        .. " as " .. tostring(config.username or "timsun001") .. ".")
    ConnectToServer.instance:connect(
        parent,
        "",
        config.username or "timsun001",
        config.password or "",
        config.host or "127.0.0.1",
        "",
        config.port or "16261",
        "",
        false,
        true,
        1
    )
end

function PlayableDrumsTestAutomation.onGameTimeLoaded()
    if not isEnabled() then
        return
    end

    local ok, armedOrMessage = pcall(function()
        local stateMachine = GameWindow and GameWindow.states
        if not stateMachine then
            error("GameWindow.states is unavailable")
        end

        local currentState = nil
        for index = 0, getNumClassFields(stateMachine) - 1 do
            local field = getClassField(stateMachine, index)
            if field and field:getName() == "current" then
                currentState = getClassFieldVal(stateMachine, field)
                break
            end
        end
        if not currentState then
            error("GameStateMachine.current field is unavailable")
        end
        if getClassSimpleName(currentState) ~= "GameLoadingState" then
            error("current state is " .. tostring(getClassSimpleName(currentState)))
        end

        for index = 0, getNumClassFields(currentState) - 1 do
            local field = getClassField(currentState, index)
            if field and field:getName() == "forceDone" then
                field:setBoolean(currentState, true)
                return true
            end
        end
        error("GameLoadingState.forceDone field was not found")
    end)
    if ok and armedOrMessage then
        print("[PlayableDrumsTest][REAL] Armed the loading-state continuation; no manual Click to Start is required.")
    else
        fail("Could not arm the loading-state continuation: " .. tostring(armedOrMessage))
    end
end

Events.OnFETick.Add(PlayableDrumsTestAutomation.onFETick)
Events.OnPlayerUpdate.Add(PlayableDrumsTestAutomation.onPlayerUpdate)
Events.OnServerCommand.Add(PlayableDrumsTestAutomation.onServerCommand)
Events.OnGameTimeLoaded.Add(PlayableDrumsTestAutomation.onGameTimeLoaded)
