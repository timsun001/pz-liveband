# B42 equipment and multiplayer authority

## Vanilla call chain

The authoritative reference files in the installed B42 game are:

- `media/lua/client/ISUI/ISInventoryPaneContextMenu.lua`
- `media/lua/shared/TimedActions/ISEquipWeaponAction.lua`
- `media/lua/shared/TimedActions/ISUnequipAction.lua`

Normal inventory-menu equipment follows this chain:

1. `OnPrimaryWeapon` or `OnSecondWeapon` resolves the actual selected item.
2. `ISInventoryPaneContextMenu.equipWeapon` transfers the item into the main inventory when needed and queues `ISEquipWeaponAction`.
3. `ISEquipWeaponAction:isValid` replaces its reference with `inventory:getItemWithID(item:getID())`. A client-only or stale object identity fails here or at server validation.
4. In B42, `ISEquipWeaponAction:complete` changes the hand fields. The action lifecycle and networking must be allowed to finish.
5. Unequip is queued as `ISUnequipAction`; its `complete` clears the appropriate hand and calls `sendEquip`.

## Custom timed actions in multiplayer

B42 serializes a custom timed action and reconstructs it on the dedicated server by looking up the Lua constructor, for example `ISPlayDrumAction.new`. A class placed only in `media/lua/client` can appear to run locally while the server logs `no such function` and cannot validate the action.

Place networked action classes at a shared module path and load them on both sides:

```text
media/lua/shared/TimedActions/ISPlayDrumAction.lua
```

```lua
-- Client code that queues the action.
require "TimedActions/ISPlayDrumAction"

-- Server startup code, so reconstruction is deterministic.
require "TimedActions/ISPlayDrumAction"
```

The shared class must not replay client-only effects when the server executes its lifecycle. Guard local sound and `sendClientCommand` work, while leaving validation and constructor state available to the server:

```lua
function ISPlayDrumAction:update()
    self.character:faceThisObject(self.drum)
    if isServer() then
        return
    end
    -- client-owned beat scheduling here
end
```

Treat a server log such as `no such function "CustomAction.new"` as a failed multiplayer test even if a parallel client command or local sound appeared to succeed.

## Multiplayer inventory creation

Grant test items on the server:

```lua
local item = player:getInventory():AddItem("Base.Drumstick")
sendAddItemToContainer(player:getInventory(), item)
```

Wait on the client until that same inventory item has replicated, then use the vanilla queue:

```lua
ISInventoryPaneContextMenu.equipWeapon(item, true, false, player:getPlayerNum())
```

For a server-side replacement that must preserve held state, vanilla code changes hands on the server and calls `sendEquip(player)` after the replacement.

## Failure patterns

### Ghost equipment

Symptoms include an item that appears briefly in a hand, cannot be removed normally, disappears after synchronization, or remains in the inventory while equip actions do nothing.

Typical cause:

```lua
-- Incorrect for ordinary client-side multiplayer equipment.
player:getInventory():AddItem("Base.Drumstick")
player:setPrimaryHandItem(item)
```

This bypasses server-authoritative inventory creation and the timed action. A log message printed immediately after the setters proves only local assignment, not replicated equipment.

### Re-equipping loop

An `OnPlayerUpdate` helper that equips whenever the hand is empty makes intentional unequip impossible. Use explicit states such as:

```text
waiting-for-player -> waiting-for-server -> waiting-for-items
-> equip-queued -> ready
```

`ready` is terminal for auto-equipment. An unequip after `ready` must remain unequipped.

### Incorrect require path

Module paths follow filenames. In B42.20 the class `ISWalkToTimedAction` is defined by:

```lua
require "TimedActions/WalkToTimedAction"
```

Requiring `TimedActions/ISWalkToTimedAction` fails even though the global class uses that name.

## Minimum verification matrix

| Case | Required evidence |
|---|---|
| Server grant | Server log marker and client sees the replicated item |
| Auto-equip | Client queues vanilla action; visible primary hand changes |
| Manual unequip | Visible hand clears and stays clear beyond the helper retry window |
| Manual re-equip | Visible hand changes again using the inventory context menu |
| Reconnect | No ghost item, forced re-equip loop, or duplicate grants |
| Mod interaction | Held-item check, action execution, sound, and server validation all succeed |

Mocks should assert that direct hand setters are never called by the client helper and that a post-ready unequip does not queue a new equip. Real multiplayer verification remains required.
