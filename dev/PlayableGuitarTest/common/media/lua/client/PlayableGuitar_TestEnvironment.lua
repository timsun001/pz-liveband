require "ISUI/ISInventoryPaneContextMenu"
require "PlayableGuitar_Instruments"

PlayableGuitarTestClient = PlayableGuitarTestClient or {}

local STATE_WAITING_FOR_PLAYER = "waiting-for-player"
local STATE_WAITING_FOR_SERVER = "waiting-for-server"
local STATE_WAITING_FOR_ITEMS = "waiting-for-items"
local STATE_EQUIP_QUEUED = "equip-queued"
local STATE_READY = "ready"

PlayableGuitarTestClient.state = STATE_WAITING_FOR_PLAYER
PlayableGuitarTestClient.equipRetryAt = 0
PlayableGuitarTestClient.setupRetryAt = 0
PlayableGuitarTestClient.updateCount = 0

local function isInstrument(item)
    return item and PlayableGuitarInstruments.getByFullType(item:getFullType()) ~= nil
end

local function heldInstrument(player)
    local primary = player:getPrimaryHandItem()
    if isInstrument(primary) then return primary end
    local secondary = player:getSecondaryHandItem()
    if isInstrument(secondary) then return secondary end
    return nil
end

local function queueVanillaEquip(player, guitar)
    ISInventoryPaneContextMenu.equipWeapon(guitar, true, true, player:getPlayerNum())
    PlayableGuitarTestClient.state = STATE_EQUIP_QUEUED
    PlayableGuitarTestClient.equipRetryAt = PlayableGuitarTestClient.updateCount + 180
    print("[PlayableGuitarTest] Vanilla two-handed equip queued for item " .. tostring(guitar:getID()) .. ".")
end

local function requestServerSetup(player, retrying)
    sendClientCommand(player, "PlayableGuitarTest", "requestSetup", {})
    PlayableGuitarTestClient.state = STATE_WAITING_FOR_SERVER
    PlayableGuitarTestClient.setupRetryAt = PlayableGuitarTestClient.updateCount + 300
    if retrying then
        print("[PlayableGuitarTest] Retried server-authoritative test setup request.")
    else
        print("[PlayableGuitarTest] Requested server-authoritative test setup.")
    end
end

function PlayableGuitarTestClient.onServerCommand(module, command, args)
    if module == "PlayableGuitarTest" and command == "setupGranted" then
        PlayableGuitarTestClient.state = STATE_WAITING_FOR_ITEMS
        print("[PlayableGuitarTest] Server-authoritative guitar granted; waiting for replication.")
    end
end

function PlayableGuitarTestClient.onPlayerUpdate(player)
    if not player or PlayableGuitarTestClient.state == STATE_READY then return end
    PlayableGuitarTestClient.updateCount = PlayableGuitarTestClient.updateCount + 1

    if PlayableGuitarTestClient.state == STATE_WAITING_FOR_PLAYER then
        if isClient() then
            if player:getOnlineID() < 0 then return end
            requestServerSetup(player, false)
            return
        end
        PlayableGuitarTestClient.state = STATE_WAITING_FOR_ITEMS
    end

    if PlayableGuitarTestClient.state == STATE_WAITING_FOR_SERVER then
        if PlayableGuitarTestClient.updateCount >= PlayableGuitarTestClient.setupRetryAt then
            requestServerSetup(player, true)
        end
        return
    end

    if heldInstrument(player) then
        PlayableGuitarTestClient.state = STATE_READY
        print("[PlayableGuitarTest] Ready: a replicated test instrument is held.")
        return
    end

    local guitar = player:getInventory():getFirstTypeRecurse("Base.GuitarAcoustic")
    if not guitar then return end
    if PlayableGuitarTestClient.state == STATE_WAITING_FOR_ITEMS then
        queueVanillaEquip(player, guitar)
    elseif PlayableGuitarTestClient.state == STATE_EQUIP_QUEUED
            and PlayableGuitarTestClient.updateCount >= PlayableGuitarTestClient.equipRetryAt then
        queueVanillaEquip(player, guitar)
    end
end

Events.OnServerCommand.Add(PlayableGuitarTestClient.onServerCommand)
Events.OnPlayerUpdate.Add(PlayableGuitarTestClient.onPlayerUpdate)
