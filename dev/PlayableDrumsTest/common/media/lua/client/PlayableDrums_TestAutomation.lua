require "ISUI/ISInventoryPaneContextMenu"

PlayableDrumsTestAutomation = PlayableDrumsTestAutomation or {}

local CONFIG_FILE = "PlayableDrumsTest_Automation.ini"
local STATE_WAITING_FOR_READY = "waiting-for-ready"
local STATE_WAITING_FOR_UNEQUIP = "waiting-for-unequip"
local STATE_VERIFYING_UNEQUIPPED = "verifying-unequipped"
local STATE_WAITING_FOR_REEQUIP = "waiting-for-reequip"
local STATE_WAITING_FOR_MANUAL_BEATS = "waiting-for-manual-beats"
local STATE_WAITING_FOR_RAPID_REPEAT = "waiting-for-rapid-repeat"
local STATE_WAITING_FOR_AUTO_LOOP = "waiting-for-auto-loop"
local STATE_WAITING_FOR_RECONNECT_STABILITY = "waiting-for-reconnect-stability"
local STATE_DONE = "done"
local STATE_FAILED = "failed"

local config = nil
local connectAttempted = false
local connectCooldown = 0
local professionAdvanceAttempted = false
local characterAdvanceAttempted = false

PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_READY
PlayableDrumsTestAutomation.ticks = 0
PlayableDrumsTestAutomation.deadline = 0
PlayableDrumsTestAutomation.stableUntil = 0
PlayableDrumsTestAutomation.beatCount = 0
PlayableDrumsTestAutomation.soundsSeen = {}
PlayableDrumsTestAutomation.manualAnimationSeen = false
PlayableDrumsTestAutomation.manualStartedAt = 0
PlayableDrumsTestAutomation.manualRepeatBaseline = 0
PlayableDrumsTestAutomation.manualRepeatSecondAt = 0
PlayableDrumsTestAutomation.manualRepeatSecondSent = false
PlayableDrumsTestAutomation.autoAnimationSeen = false
PlayableDrumsTestAutomation.firstAutoAction = nil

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

local function beginReconnect()
    pass("First session completed; requesting a clean quit-to-menu for reconnect verification.")
    writePhase("2")
    getCore():quit()
end

function PlayableDrumsTestAutomation.onServerCommand(module, command, args)
    if module == "PlayableDrumsTest" and command == "beatVerified" then
        PlayableDrumsTestAutomation.beatCount = math.max(
            PlayableDrumsTestAutomation.beatCount,
            tonumber(args and args.count) or 0
        )
        if args and args.sound then
            PlayableDrumsTestAutomation.soundsSeen[args.sound] = true
        end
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
            if player:hasTimedActions() then
                return
            end
            if player:getInventory():getItemWithID(held:getID()) ~= held then
                fail("Manual re-equip selected a stale or ghost item reference.")
                return
            end
            pass("Manual vanilla re-equip completed with the replicated inventory object.")
            local kit = PlayableDrums.findNearbyDrumKit(player, 4)
            if not kit then
                fail("No replicated test drum kit was found within four tiles.")
                return
            end

            PlayableDrums.sawContextKey = false
            PlayableDrums.onContextKey(player, 0)
            local ui = PlayableDrums.activeUI
            if not ui or ui.kit ~= kit and not PlayableDrums.isKitValid(player, ui.kit) then
                fail("The E-key interaction did not open a valid drum-kit UI.")
                return
            end

            pass("E-key interaction opened the drum-kit interface from a nearby drum component.")
            ui:setMode("manual")
            PlayableDrumsTestAutomation.beatCount = 0
            PlayableDrumsTestAutomation.soundsSeen = {}
            PlayableDrumsTestAutomation.manualAnimationSeen = false
            PlayableDrumsTestAutomation.manualStartedAt = ticks
            ui:onKeyPress(Keyboard.KEY_1)
            ui:onKeyPress(Keyboard.KEY_2)
            ui:onKeyPress(Keyboard.KEY_3)
            ui:onKeyPress(Keyboard.KEY_4)
            PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_MANUAL_BEATS
            PlayableDrumsTestAutomation.deadline = ticks + 1800
            print("[PlayableDrumsTest][REAL] Manual keys 1-4 triggered immediate kick, snare, tom, and hi-hat hits.")
            return
        end
        if ticks >= PlayableDrumsTestAutomation.deadline then
            fail("Manual re-equip did not restore the held drumstick before the timeout.")
        end
        return
    end

    if state == STATE_WAITING_FOR_MANUAL_BEATS then
        if player:getVariableString("PerformingAction") == "SmithingHammer" then
            PlayableDrumsTestAutomation.manualAnimationSeen = true
        end

        local sounds = PlayableDrumsTestAutomation.soundsSeen
        local allManualSounds = sounds.PlayableDrums_Kick
            and sounds.PlayableDrums_Snare
            and sounds.PlayableDrums_Tom
            and sounds.PlayableDrums_Hat
        if allManualSounds and PlayableDrumsTestAutomation.manualAnimationSeen
                and not player:hasTimedActions() then
            local responseTicks = ticks - PlayableDrumsTestAutomation.manualStartedAt
            if responseTicks > 90 then
                fail("Rapid manual notes took " .. tostring(responseTicks)
                    .. " ticks to finish; expected no more than 90.")
                return
            end
            pass("Manual mode mapped keys 1-4 to all four server-verified drum sounds in "
                .. tostring(responseTicks) .. " ticks.")
            pass("Manual performance exposed the SmithingHammer striking animation in real gameplay.")

            local ui = PlayableDrums.activeUI
            if not ui then
                fail("Drum-kit UI closed before automatic-mode verification.")
                return
            end
            PlayableDrumsTestAutomation.manualRepeatBaseline = PlayableDrumsTestAutomation.beatCount
            PlayableDrumsTestAutomation.manualRepeatSecondAt = ticks + 6
            PlayableDrumsTestAutomation.manualRepeatSecondSent = false
            ui:onKeyPress(Keyboard.KEY_1)
            PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_RAPID_REPEAT
            PlayableDrumsTestAutomation.deadline = ticks + 90
            print("[PlayableDrumsTest][REAL] Rapid repeat test started: two kick inputs six ticks apart.")
            return
        end
        if ticks >= PlayableDrumsTestAutomation.deadline then
            fail("Manual mode did not produce all four server-verified sounds and a visible animation.")
        end
        return
    end

    if state == STATE_WAITING_FOR_RAPID_REPEAT then
        local ui = PlayableDrums.activeUI
        if not ui then
            fail("Drum-kit UI closed during the rapid manual repeat test.")
            return
        end
        if not PlayableDrumsTestAutomation.manualRepeatSecondSent
                and ticks >= PlayableDrumsTestAutomation.manualRepeatSecondAt then
            PlayableDrumsTestAutomation.manualRepeatSecondSent = true
            ui:onKeyPress(Keyboard.KEY_1)
        end
        if PlayableDrumsTestAutomation.manualRepeatSecondSent
                and PlayableDrumsTestAutomation.beatCount
                    >= PlayableDrumsTestAutomation.manualRepeatBaseline + 2
                and not player:hasTimedActions() then
            pass("Two same-key manual notes six ticks apart were both server-verified without animation-queue delay.")
            ui:setMode("auto")
            ui.loopSelector:selectData("basic")
            ui:onButton({ internal = "AUTO_TOGGLE" })
            PlayableDrumsTestAutomation.firstAutoAction = nil
            PlayableDrumsTestAutomation.autoAnimationSeen = false
            PlayableDrumsTestAutomation.autoStartBeatCount = PlayableDrumsTestAutomation.beatCount
            PlayableDrumsTestAutomation.state = STATE_WAITING_FOR_AUTO_LOOP
            PlayableDrumsTestAutomation.deadline = ticks + 3600
            print("[PlayableDrumsTest][REAL] Automatic basic loop started through the drum-kit interface.")
            return
        end
        if ticks >= PlayableDrumsTestAutomation.deadline then
            fail("Two same-key manual notes six ticks apart were not both server-verified.")
        end
        return
    end

    if state == STATE_WAITING_FOR_AUTO_LOOP then
        if player:getVariableString("PerformingAction") == "SmithingHammer" then
            PlayableDrumsTestAutomation.autoAnimationSeen = true
        end

        local session = PlayableDrums.autoSession
        local currentAction = session and session.currentAction
        if currentAction and not PlayableDrumsTestAutomation.firstAutoAction then
            PlayableDrumsTestAutomation.firstAutoAction = currentAction
        elseif currentAction
                and currentAction ~= PlayableDrumsTestAutomation.firstAutoAction
                and PlayableDrumsTestAutomation.autoAnimationSeen
                and PlayableDrumsTestAutomation.beatCount > PlayableDrumsTestAutomation.autoStartBeatCount then
            pass("Automatic mode completed one loop and queued the next without user input.")
            pass("Automatic loop beats were accepted by the dedicated server with the striking animation active.")
            local ui = PlayableDrums.activeUI
            if ui then
                ui:onButton({ internal = "AUTO_TOGGLE" })
                ui:close()
            else
                PlayableDrums.stopAuto(player)
            end
            beginReconnect()
            PlayableDrumsTestAutomation.state = STATE_DONE
            return
        end
        if ticks >= PlayableDrumsTestAutomation.deadline then
            fail("Automatic mode did not repeat a server-verified animated loop before the timeout.")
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
            local kit = PlayableDrums.findNearbyDrumKit(player, 4)
            if kit then
                PlayableDrums.sawContextKey = false
                PlayableDrums.onContextKey(player, 0)
                local ui = PlayableDrums.activeUI
                if ui then
                    if SurvivalGuide and SurvivalGuide.instance then
                        SurvivalGuide.instance:setVisible(false)
                    end
                    ui:setX(getPlayerScreenLeft(player:getPlayerNum())
                        + getPlayerScreenWidth(player:getPlayerNum()) - ui.width - 40)
                    ui:setY(getPlayerScreenTop(player:getPlayerNum()) + 60)
                    ui:setMode("auto")
                    ui.loopSelector:setSelectedData("rock")
                    PlayableDrums.startAuto(player, ui.kit, "rock")
                    print("[PlayableDrumsTest][REAL] Evidence hold: drum-kit UI is open with an animated rock loop running.")
                end
            end
            writePhase("done")
            PlayableDrumsTestAutomation.state = STATE_DONE
        end
    end
end

function PlayableDrumsTestAutomation.onFETick()
    if not isEnabled() then
        return
    end

    local professionScreen = CharacterCreationProfession and CharacterCreationProfession.instance
    if professionScreen and professionScreen:isVisible() and not professionAdvanceAttempted then
        professionAdvanceAttempted = true
        professionScreen.playButton:forceClick()
        print("[PlayableDrumsTest][REAL] Accepted the default occupation for a fresh test character.")
        return
    end

    local characterScreen = CharacterCreationMain and CharacterCreationMain.instance
    if characterScreen and characterScreen:isVisible() and not characterAdvanceAttempted then
        characterAdvanceAttempted = true
        characterScreen.playButton:forceClick()
        print("[PlayableDrumsTest][REAL] Created a fresh test character with the generated appearance.")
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
