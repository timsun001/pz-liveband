require "ISUI/ISInventoryPaneContextMenu"

PlayableDrumsTestClient = PlayableDrumsTestClient or {}

local STATE_WAITING_FOR_PLAYER = "waiting-for-player"
local STATE_WAITING_FOR_SERVER = "waiting-for-server"
local STATE_WAITING_FOR_ITEMS = "waiting-for-items"
local STATE_EQUIP_QUEUED = "equip-queued"
local STATE_READY = "ready"

PlayableDrumsTestClient.state = STATE_WAITING_FOR_PLAYER
PlayableDrumsTestClient.equipRetryAt = 0
PlayableDrumsTestClient.setupRetryAt = 0
PlayableDrumsTestClient.updateCount = 0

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

local function queueVanillaEquip(player, drumstick)
    -- B42 equipment is a timed, networked action. Never call
    -- setPrimaryHandItem() directly here: that creates a client-only hand
    -- state which the server later rejects or overwrites.
    ISInventoryPaneContextMenu.equipWeapon(
        drumstick,
        true,
        false,
        player:getPlayerNum()
    )
    PlayableDrumsTestClient.state = STATE_EQUIP_QUEUED
    PlayableDrumsTestClient.equipRetryAt = PlayableDrumsTestClient.updateCount + 180
    print("[PlayableDrumsTest] Vanilla equip action queued for item " .. tostring(drumstick:getID()) .. ".")
end

local function requestServerSetup(player, retrying)
    sendClientCommand(player, "PlayableDrumsTest", "requestSetup", {})
    PlayableDrumsTestClient.state = STATE_WAITING_FOR_SERVER
    PlayableDrumsTestClient.setupRetryAt = PlayableDrumsTestClient.updateCount + 300
    if retrying then
        print("[PlayableDrumsTest] Retried server-authoritative test setup request.")
    else
        print("[PlayableDrumsTest] Requested server-authoritative test setup.")
    end
end

function PlayableDrumsTestClient.onServerCommand(module, command, args)
    if module ~= "PlayableDrumsTest" or command ~= "setupGranted" then
        return
    end

    PlayableDrumsTestClient.state = STATE_WAITING_FOR_ITEMS
    print("[PlayableDrumsTest] Server-authoritative test setup granted; waiting for inventory replication.")
end

function PlayableDrumsTestClient.onPlayerUpdate(player)
    if not player or PlayableDrumsTestClient.state == STATE_READY then
        return
    end

    PlayableDrumsTestClient.updateCount = PlayableDrumsTestClient.updateCount + 1

    if PlayableDrumsTestClient.state == STATE_WAITING_FOR_PLAYER then
        if isClient() then
            if player:getOnlineID() < 0 then
                return
            end
            requestServerSetup(player, false)
            return
        end

        PlayableDrumsTestClient.state = STATE_WAITING_FOR_ITEMS
    end

    if PlayableDrumsTestClient.state == STATE_WAITING_FOR_SERVER then
        if PlayableDrumsTestClient.updateCount >= PlayableDrumsTestClient.setupRetryAt then
            requestServerSetup(player, true)
        end
        return
    end

    local held = heldDrumstick(player)
    if held then
        PlayableDrumsTestClient.state = STATE_READY
        print("[PlayableDrumsTest] Ready: server-authoritative drumstick is held; it may now be unequipped normally.")
        return
    end

    local drumstick = player:getInventory():getFirstTypeRecurse("Base.Drumstick")
    if not drumstick then
        return
    end

    if PlayableDrumsTestClient.state == STATE_WAITING_FOR_ITEMS then
        queueVanillaEquip(player, drumstick)
        return
    end

    if PlayableDrumsTestClient.state == STATE_EQUIP_QUEUED
            and PlayableDrumsTestClient.updateCount >= PlayableDrumsTestClient.equipRetryAt then
        print("[PlayableDrumsTest] Equip action did not complete; retrying through the vanilla action queue.")
        queueVanillaEquip(player, drumstick)
    end
end

Events.OnServerCommand.Add(PlayableDrumsTestClient.onServerCommand)
Events.OnPlayerUpdate.Add(PlayableDrumsTestClient.onPlayerUpdate)
