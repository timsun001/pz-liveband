require "ISUI/ISInventoryPaneContextMenu"

PlayableGuitarTestAutomation = PlayableGuitarTestAutomation or {}

local CONFIG_FILE = "PlayableGuitarTest_Automation.ini"
local WAIT_READY = "waiting-for-ready"
local WAIT_UNEQUIP = "waiting-for-unequip"
local VERIFY_UNEQUIPPED = "verifying-unequipped"
local WAIT_REEQUIP = "waiting-for-reequip"
local WAIT_CHORDS = "waiting-for-chords"
local WAIT_TRANSPOSE = "waiting-for-transpose"
local WAIT_NOTES = "waiting-for-notes"
local WAIT_REPEAT = "waiting-for-repeat"
local WAIT_INSTRUMENT_EQUIP = "waiting-for-instrument-equip"
local WAIT_INSTRUMENT_ENDPOINTS = "waiting-for-instrument-endpoints"
local WAIT_INSTRUMENT_REPEAT = "waiting-for-instrument-repeat"
local WAIT_RECONNECT = "waiting-for-reconnect"
local DONE = "done"
local FAILED = "failed"

local config = nil
local connectAttempted = false
local connectCooldown = 0

PlayableGuitarTestAutomation.state = WAIT_READY
PlayableGuitarTestAutomation.ticks = 0
PlayableGuitarTestAutomation.deadline = 0
PlayableGuitarTestAutomation.stableUntil = 0
PlayableGuitarTestAutomation.performanceCount = 0
PlayableGuitarTestAutomation.performancesSeen = {}
PlayableGuitarTestAutomation.animationSeen = false
PlayableGuitarTestAutomation.repeatBaseline = 0
PlayableGuitarTestAutomation.repeatSecondAt = 0
PlayableGuitarTestAutomation.repeatSecondSent = false
PlayableGuitarTestAutomation.instrumentIndex = 0

local loadingContinuationArmed = false
local professionAdvanceAttempted = false
local characterAdvanceAttempted = false

local TEST_CASES = {
    { fullType = "Base.GuitarAcoustic", id = "acoustic_guitar", polyphonic = true },
    { fullType = "Base.GuitarElectric", id = "electric_guitar", polyphonic = true },
    { fullType = "Base.GuitarElectricBass", id = "electric_bass", polyphonic = false },
    { fullType = "Base.Banjo", id = "banjo", polyphonic = true },
    { fullType = "Base.Keytar", id = "keytar", polyphonic = true },
    { fullType = "Base.Violin", id = "violin", polyphonic = false },
    { fullType = "Base.Flute", id = "flute", polyphonic = false },
    { fullType = "Base.Saxophone", id = "saxophone", polyphonic = false },
    { fullType = "Base.Trumpet", id = "trumpet", polyphonic = false },
    { fullType = "Base.Harmonica", id = "harmonica", polyphonic = false },
    { fullType = "Base.Whistle", id = "whistle", polyphonic = false },
    { fullType = "Base.Whistle_Bone", id = "whistle", polyphonic = false },
    { fullType = "World.Piano", id = "piano", polyphonic = true, worldObject = true },
}

local function trim(value)
    return value and value:match("^%s*(.-)%s*$") or ""
end

local function readConfig()
    local values = {}
    local reader = getFileReader(CONFIG_FILE, false)
    if not reader then return values end
    while true do
        local line = reader:readLine()
        if not line then break end
        local key, value = line:match("^([^=]+)=(.*)$")
        if key then values[trim(key)] = trim(value) end
    end
    reader:close()
    return values
end

local function writePhase(phase)
    if not config then return end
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
    if not config then config = readConfig() end
    return config.enabled == "true" and config.phase ~= "done" and config.phase ~= "failed"
end

local function heldGuitar(player)
    local primary = player:getPrimaryHandItem()
    if primary and primary:getFullType() == "Base.GuitarAcoustic" then return primary end
    local secondary = player:getSecondaryHandItem()
    if secondary and secondary:getFullType() == "Base.GuitarAcoustic" then return secondary end
    return nil
end

local function heldInstrument(player)
    return PlayableGuitar.getHeldInstrument(player)
end

local function performanceKey(fullType, performance)
    return tostring(fullType) .. "|" .. tostring(performance)
end

local function fail(message)
    PlayableGuitarTestAutomation.state = FAILED
    print("[PlayableGuitarTest][REAL][FAIL] " .. tostring(message))
    writePhase("failed")
end

local function pass(message)
    print("[PlayableGuitarTest][REAL][PASS] " .. tostring(message))
end

local function beginReconnect()
    pass("First guitar session passed; requesting a clean reconnect.")
    writePhase("2")
    getCore():quit()
end

function PlayableGuitarTestAutomation.onServerCommand(module, command, args)
    if module ~= "PlayableGuitarTest" or command ~= "performanceVerified" then return end
    PlayableGuitarTestAutomation.performanceCount = math.max(
        PlayableGuitarTestAutomation.performanceCount,
        tonumber(args and args.count) or 0
    )
    if args and args.performance and args.fullType then
        PlayableGuitarTestAutomation.performancesSeen[
            performanceKey(args.fullType, args.performance)
        ] = true
    end
end

local function queueInstrumentCase(player)
    local case = TEST_CASES[PlayableGuitarTestAutomation.instrumentIndex]
    if not case then
        beginReconnect()
        PlayableGuitarTestAutomation.state = DONE
        return
    end
    if PlayableGuitar.activeUI then PlayableGuitar.activeUI:close() end
    if case.worldObject then
        local held = heldInstrument(player)
        if held then ISInventoryPaneContextMenu.unequipItem(held, player:getPlayerNum()) end
        PlayableGuitarTestAutomation.state = WAIT_INSTRUMENT_EQUIP
        PlayableGuitarTestAutomation.deadline = PlayableGuitarTestAutomation.ticks + 900
        return
    end
    local item = player:getInventory():getFirstTypeRecurse(case.fullType)
    if not item then
        fail("Missing replicated test instrument " .. tostring(case.fullType) .. ".")
        return
    end
    local held = heldInstrument(player)
    if held ~= item then
        local definition = PlayableGuitarInstruments.getByFullType(case.fullType)
        ISInventoryPaneContextMenu.equipWeapon(
            item, true, definition.twoHanded, player:getPlayerNum()
        )
    end
    PlayableGuitarTestAutomation.state = WAIT_INSTRUMENT_EQUIP
    PlayableGuitarTestAutomation.deadline = PlayableGuitarTestAutomation.ticks + 900
end

function PlayableGuitarTestAutomation.onPlayerUpdate(player)
    if not isEnabled() or not player or player:getPlayerNum() ~= 0 then return end
    PlayableGuitarTestAutomation.ticks = PlayableGuitarTestAutomation.ticks + 1
    local ticks = PlayableGuitarTestAutomation.ticks
    local state = PlayableGuitarTestAutomation.state
    if state == DONE or state == FAILED then return end

    if state == WAIT_READY then
        if not PlayableGuitarTestClient or PlayableGuitarTestClient.state ~= "ready" then return end
        local equipped = config.phase == "2" and heldInstrument(player) or heldGuitar(player)
        if not equipped then return end
        if player:getInventory():getItemWithID(equipped:getID()) ~= equipped then
            fail("Held test instrument is not the replicated inventory object.")
            return
        end

        if config.phase == "2" then
            for _, case in ipairs(TEST_CASES) do
                if not case.worldObject then
                    local count = player:getInventory():getItemCount(case.fullType, true)
                    if count ~= 1 then
                        fail("Reconnect inventory contains " .. tostring(count) .. " copies of "
                            .. tostring(case.fullType) .. "; expected one.")
                        return
                    end
                end
            end
            pass("Reconnect restored exactly one of every authoritative instrument without duplicates.")
            PlayableGuitarTestAutomation.state = WAIT_RECONNECT
            PlayableGuitarTestAutomation.stableUntil = ticks + 360
            return
        end

        pass("Initial two-handed equip completed through the vanilla action path.")
        ISInventoryPaneContextMenu.unequipItem(equipped, player:getPlayerNum())
        PlayableGuitarTestAutomation.state = WAIT_UNEQUIP
        PlayableGuitarTestAutomation.deadline = ticks + 600
        return
    end

    if state == WAIT_UNEQUIP then
        if not heldGuitar(player) then
            pass("Vanilla unequip cleared the guitar from both hands.")
            PlayableGuitarTestAutomation.state = VERIFY_UNEQUIPPED
            PlayableGuitarTestAutomation.stableUntil = ticks + 360
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("Vanilla unequip did not clear the guitar before timeout.")
        end
        return
    end

    if state == VERIFY_UNEQUIPPED then
        if heldGuitar(player) then
            fail("Test helper forced the guitar back into a hand after unequip.")
            return
        end
        if ticks >= PlayableGuitarTestAutomation.stableUntil then
            pass("Guitar stayed unequipped beyond the helper retry window.")
            local guitar = player:getInventory():getFirstTypeRecurse("Base.GuitarAcoustic")
            if not guitar then
                fail("Replicated guitar disappeared after unequip.")
                return
            end
            ISInventoryPaneContextMenu.equipWeapon(guitar, true, true, player:getPlayerNum())
            PlayableGuitarTestAutomation.state = WAIT_REEQUIP
            PlayableGuitarTestAutomation.deadline = ticks + 600
        end
        return
    end

    if state == WAIT_REEQUIP then
        local guitar = heldGuitar(player)
        if guitar and not player:hasTimedActions() then
            if player:getInventory():getItemWithID(guitar:getID()) ~= guitar then
                fail("Manual re-equip selected a stale guitar object.")
                return
            end
            pass("Manual two-handed re-equip completed with the replicated object.")
            PlayableGuitar.onContextKey(player, 0)
            local ui = PlayableGuitar.activeUI
            if not ui then
                fail("Instrument shortcut path did not open the guitar interface.")
                return
            end
            pass("Instrument shortcut path opened the guitar interface.")
            PlayableGuitarTestAutomation.performanceCount = 0
            PlayableGuitarTestAutomation.performancesSeen = {}
            PlayableGuitarTestAutomation.instrumentIndex = 1
            queueInstrumentCase(player)
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("Manual guitar re-equip did not complete before timeout.")
        end
        return
    end

    if state == WAIT_INSTRUMENT_EQUIP then
        local case = TEST_CASES[PlayableGuitarTestAutomation.instrumentIndex]
        local instrument, definition = heldInstrument(player)
        if case.worldObject and not instrument and not player:hasTimedActions() then
            instrument, definition = PlayableGuitar.getPerformanceSource(player)
        end
        local correctSource = instrument and definition and definition.id == case.id
            and (case.worldObject or instrument:getFullType() == case.fullType)
        if correctSource and not player:hasTimedActions() then
            if not case.worldObject
                    and player:getInventory():getItemWithID(instrument:getID()) ~= instrument then
                fail("Equipped " .. tostring(case.fullType) .. " is not the replicated inventory object.")
                return
            end
            PlayableGuitar.onContextKey(player, 0)
            local ui = PlayableGuitar.activeUI
            if not ui or ui.definition.id ~= case.id then
                fail("Shortcut did not open the correct UI for " .. tostring(case.fullType) .. ".")
                return
            end
            if case.polyphonic then
                ui:setMode("chord")
                if ui.mode ~= "chord" then
                    fail(tostring(case.fullType) .. " did not expose chord mode.")
                    return
                end
                ui.keySelector:setSelectedData(0)
                ui:onKeyPress(Keyboard.KEY_1)
            else
                ui:setMode("chord")
                if ui.mode ~= "note" then
                    fail(tostring(case.fullType) .. " incorrectly exposed chord mode.")
                    return
                end
                if PlayableGuitar.playChord(player, 0, 1) ~= nil then
                    fail(tostring(case.fullType) .. " accepted a forbidden chord.")
                    return
                end
            end
            ui:setMode("note")
            ui.octaveSelector:setSelectedData(3)
            ui:onKeyPress(Keyboard.KEY_1)
            ui.octaveSelector:setSelectedData(4)
            ui:onKeyPress(Keyboard.KEY_EQUALS)
            PlayableGuitarTestAutomation.animationSeen = false
            PlayableGuitarTestAutomation.state = WAIT_INSTRUMENT_ENDPOINTS
            PlayableGuitarTestAutomation.deadline = ticks + 900
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("Vanilla equip did not complete for " .. tostring(case.fullType) .. ".")
        end
        return
    end

    if state == WAIT_INSTRUMENT_ENDPOINTS then
        local case = TEST_CASES[PlayableGuitarTestAutomation.instrumentIndex]
        local definition = PlayableGuitarInstruments.getById(case.id)
        if definition and player:getVariableString("PerformingAction") == definition.actionAnim then
            PlayableGuitarTestAutomation.animationSeen = true
        end
        local seen = PlayableGuitarTestAutomation.performancesSeen
        local endpointsSeen = seen[performanceKey(case.fullType, "n:0")]
            and seen[performanceKey(case.fullType, "n:23")]
        local chordSeen = not case.polyphonic
            or seen[performanceKey(case.fullType, "c:0:1")]
        if endpointsSeen and chordSeen and PlayableGuitarTestAutomation.animationSeen
                and not player:hasTimedActions() then
            local ui = PlayableGuitar.activeUI
            if not ui then
                fail("Instrument UI closed before rapid-repeat test for " .. tostring(case.fullType) .. ".")
                return
            end
            PlayableGuitarTestAutomation.repeatBaseline = PlayableGuitarTestAutomation.performanceCount
            PlayableGuitarTestAutomation.repeatSecondAt = ticks + 6
            PlayableGuitarTestAutomation.repeatSecondSent = false
            ui.octaveSelector:setSelectedData(3)
            ui:onKeyPress(Keyboard.KEY_1)
            PlayableGuitarTestAutomation.state = WAIT_INSTRUMENT_REPEAT
            PlayableGuitarTestAutomation.deadline = ticks + 240
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("Server did not verify endpoints, chord policy, or animation for "
                .. tostring(case.fullType) .. ".")
        end
        return
    end

    if state == WAIT_INSTRUMENT_REPEAT then
        local case = TEST_CASES[PlayableGuitarTestAutomation.instrumentIndex]
        local ui = PlayableGuitar.activeUI
        if not ui then
            fail("Instrument UI closed during rapid repeat for " .. tostring(case.fullType) .. ".")
            return
        end
        if not PlayableGuitarTestAutomation.repeatSecondSent
                and ticks >= PlayableGuitarTestAutomation.repeatSecondAt then
            PlayableGuitarTestAutomation.repeatSecondSent = true
            ui:onKeyPress(Keyboard.KEY_1)
        end
        if PlayableGuitarTestAutomation.repeatSecondSent
                and PlayableGuitarTestAutomation.performanceCount
                    >= PlayableGuitarTestAutomation.repeatBaseline + 2
                and not player:hasTimedActions() then
            pass(tostring(case.fullType)
                .. " passed equip, UI mode, endpoints, animation, server verification, and 6-tick repeat.")
            PlayableGuitarTestAutomation.instrumentIndex =
                PlayableGuitarTestAutomation.instrumentIndex + 1
            queueInstrumentCase(player)
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("Rapid repeat was not independently verified for " .. tostring(case.fullType) .. ".")
        end
        return
    end

    if state == WAIT_CHORDS then
        if player:getVariableString("PerformingAction") == "PlayGuitar" then
            PlayableGuitarTestAutomation.animationSeen = true
        end
        local seen = PlayableGuitarTestAutomation.performancesSeen
        if seen["c:0:1"] and seen["c:0:2"] and seen["c:0:7"]
                and PlayableGuitarTestAutomation.animationSeen and not player:hasTimedActions() then
            pass("C major I, ii, and vii\194\176 functions were server-verified with a visible action.")
            local ui = PlayableGuitar.activeUI
            ui.keySelector:setSelectedData(7)
            ui:onKeyPress(Keyboard.KEY_5)
            PlayableGuitarTestAutomation.state = WAIT_TRANSPOSE
            PlayableGuitarTestAutomation.deadline = ticks + 600
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("Functional C-major chords or visible animation were not verified.")
        end
        return
    end

    if state == WAIT_TRANSPOSE then
        if PlayableGuitarTestAutomation.performancesSeen["c:7:5"] and not player:hasTimedActions() then
            pass("Changing to G major transposed functional V to a server-verified D chord.")
            local ui = PlayableGuitar.activeUI
            ui:setMode("note")
            ui.octaveSelector:setSelectedData(4)
            ui:onKeyPress(Keyboard.KEY_1)
            ui:onKeyPress(Keyboard.KEY_EQUALS)
            PlayableGuitarTestAutomation.state = WAIT_NOTES
            PlayableGuitarTestAutomation.deadline = ticks + 600
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("G-major dominant was not server-verified after key change.")
        end
        return
    end

    if state == WAIT_NOTES then
        local seen = PlayableGuitarTestAutomation.performancesSeen
        if seen["n:12"] and seen["n:23"] and not player:hasTimedActions() then
            pass("Single-note mode server-verified both C4 and B4 endpoints.")
            local ui = PlayableGuitar.activeUI
            PlayableGuitarTestAutomation.repeatBaseline = PlayableGuitarTestAutomation.performanceCount
            PlayableGuitarTestAutomation.repeatSecondAt = ticks + 6
            PlayableGuitarTestAutomation.repeatSecondSent = false
            ui:onKeyPress(Keyboard.KEY_1)
            PlayableGuitarTestAutomation.state = WAIT_REPEAT
            PlayableGuitarTestAutomation.deadline = ticks + 180
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("Single-note endpoints were not server-verified.")
        end
        return
    end

    if state == WAIT_REPEAT then
        local ui = PlayableGuitar.activeUI
        if not ui then
            fail("Guitar UI closed during rapid-repeat test.")
            return
        end
        if not PlayableGuitarTestAutomation.repeatSecondSent
                and ticks >= PlayableGuitarTestAutomation.repeatSecondAt then
            PlayableGuitarTestAutomation.repeatSecondSent = true
            ui:onKeyPress(Keyboard.KEY_1)
        end
        if PlayableGuitarTestAutomation.repeatSecondSent
                and PlayableGuitarTestAutomation.performanceCount
                    >= PlayableGuitarTestAutomation.repeatBaseline + 2
                and not player:hasTimedActions() then
            pass("Two C4 notes six ticks apart were independently server-verified.")
            ui:close()
            beginReconnect()
            PlayableGuitarTestAutomation.state = DONE
        elseif ticks >= PlayableGuitarTestAutomation.deadline then
            fail("Rapid repeated single notes did not both reach the server.")
        end
        return
    end

    if state == WAIT_RECONNECT then
        local instrument = heldInstrument(player)
        if not instrument or player:getInventory():getItemWithID(instrument:getID()) ~= instrument then
            fail("Reconnect instrument became missing or stale during stability window.")
            return
        end
        if ticks >= PlayableGuitarTestAutomation.stableUntil then
            pass("Reconnect remained stable for 360 ticks; full instrument suite passed.")
            PlayableGuitar.sawContextKey = false
            PlayableGuitar.onContextKey(player, 0)
            local ui = PlayableGuitar.activeUI
            if ui then
                print("[PlayableGuitarTest][REAL] Evidence hold: final instrument UI is open.")
            end
            writePhase("done")
            PlayableGuitarTestAutomation.state = DONE
        end
    end
end

local function tryArmLoadingState()
    if loadingContinuationArmed or not isEnabled() then
        return loadingContinuationArmed
    end
    if not getCore or not getCore():getDebug() then
        return false, "debug client is required for loading-state reflection"
    end

    local ok, armedOrMessage = pcall(function()
        local stateMachine = GameWindow and GameWindow.states
        if not stateMachine then return false end
        local currentState = nil
        for index = 0, getNumClassFields(stateMachine) - 1 do
            local field = getClassField(stateMachine, index)
            if field and field:getName() == "current" then
                currentState = getClassFieldVal(stateMachine, field)
                break
            end
        end
        if not currentState or getClassSimpleName(currentState) ~= "GameLoadingState" then
            return false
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
        loadingContinuationArmed = true
        print("[PlayableGuitarTest][REAL] Armed loading-state continuation.")
        return true
    end
    return false, ok and "GameLoadingState is not current" or tostring(armedOrMessage)
end

function PlayableGuitarTestAutomation.onPreUIDraw()
    tryArmLoadingState()
end

function PlayableGuitarTestAutomation.onFETick()
    if not isEnabled() then return end
    tryArmLoadingState()
    local professionScreen = CharacterCreationProfession and CharacterCreationProfession.instance
    if professionScreen and professionScreen:isVisible() and not professionAdvanceAttempted then
        professionAdvanceAttempted = true
        professionScreen.playButton:forceClick()
        print("[PlayableGuitarTest][REAL] Accepted the default occupation for a fresh test character.")
        return
    end
    local characterScreen = CharacterCreationMain and CharacterCreationMain.instance
    if characterScreen and characterScreen:isVisible() and not characterAdvanceAttempted then
        characterAdvanceAttempted = true
        characterScreen.playButton:forceClick()
        print("[PlayableGuitarTest][REAL] Created a fresh test character with the generated appearance.")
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
    if connectAttempted then return end
    if not MainScreen or not MainScreen.instance or not ConnectToServer or not ConnectToServer.instance then return end

    local parent = ServerConnectPopup and ServerConnectPopup.instance or MainScreen.instance
    connectAttempted = true
    connectCooldown = 600
    local accountPassword = tostring(config.password or "")
    print("[PlayableGuitarTest][REAL] Auto-connecting to "
        .. tostring(config.host or "127.0.0.1") .. ":" .. tostring(config.port or "16261")
        .. " as " .. tostring(config.username or "timsun001")
        .. " (password length " .. tostring(#accountPassword) .. ").")
    ConnectToServer.instance:connect(
        parent, "", config.username or "timsun001", accountPassword,
        config.host or "127.0.0.1", "", config.port or "16261", "", false, true, 1
    )
end

function PlayableGuitarTestAutomation.onGameTimeLoaded()
    if not isEnabled() then return end
    tryArmLoadingState()
end

Events.OnFETick.Add(PlayableGuitarTestAutomation.onFETick)
Events.OnPreUIDraw.Add(PlayableGuitarTestAutomation.onPreUIDraw)
Events.OnPlayerUpdate.Add(PlayableGuitarTestAutomation.onPlayerUpdate)
Events.OnServerCommand.Add(PlayableGuitarTestAutomation.onServerCommand)
Events.OnGameTimeLoaded.Add(PlayableGuitarTestAutomation.onGameTimeLoaded)
