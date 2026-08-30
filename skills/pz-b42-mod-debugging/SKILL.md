---
name: pz-b42-mod-debugging
description: Diagnose and verify Project Zomboid Build 42 Lua mods against an installed game, especially client/server authority, timed actions, inventory/equipment synchronization, require paths, and real-game smoke tests. Use for B42 mod bugs or release-readiness checks; do not use for general Lua projects.
---

# Project Zomboid B42 mod debugging

Use the installed game and the active save as authoritative evidence. Confirm the exact game build from `Zomboid/version.txt` and locate the matching vanilla Lua under the installation before choosing an API or `require` path.

## Workflow

1. Reproduce from current `console.txt`, `coop-console.txt`, and the dated debug logs. Separate mod errors from unrelated vanilla warnings.
2. Trace the nearest vanilla implementation end to end. Match its execution side (`client`, `server`, or `shared`), action lifecycle, network calls, and item identity checks.
3. For every static `require`, run `scripts/check_requires.py` against the installed `media` directory and the mod roots. A class name is not necessarily its module filename.
4. Add a Kahlua test for state transitions and failure cases. Prefer the game's own `projectzomboid.jar` and bundled JRE so Lua syntax and semantics match B42.
5. Install the candidate mod into `Zomboid/mods`, restart the game when Lua caching applies, and verify the behavior in a real save. Capture both the visible result and the corresponding fresh log markers.
6. Do not declare a multiplayer bug fixed from client-only mocks. Verify server authority, replication, reconnect behavior, and the inverse operation (for example equip and unequip).

## Non-obvious invariants

- Inventory creation and persistent world mutations in multiplayer are server-authoritative. Pair server-side `AddItem` with the appropriate transmit function.
- Equipment is a timed-action workflow. Do not use direct hand setters as a client-side shortcut for ordinary equip/unequip behavior.
- B42 timed actions may commit state in `complete()` rather than `perform()`; mocks must exercise the lifecycle being relied upon.
- A custom multiplayer timed-action class must be available to the dedicated server. Put its module under `media/lua/shared`, require it from server startup, and keep client-only effects out of server-side `update()` calls.
- An automated helper must have a terminal state. Once setup succeeds, it must not reapply equipment after the player intentionally removes it.
- Keep development helpers out of the release mod and Workshop package.

For any inventory, hand-equipment, or replication issue, read [references/equipment-networking.md](references/equipment-networking.md) before editing.
