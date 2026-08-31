# Playable Guitar real-game verification

- Verified: 2026-08-30 (Asia/Shanghai)
- Installed build: `42.20.4 b0bbce05d5`, pzbullet `1.0.0.28`
- Topology: non-Steam dedicated server and a separate B42 debug client
- Server: isolated `guitarverify` save on `127.0.0.1:17261`
- Mods: `PlayableGuitar;PlayableGuitarTest`
- Automation terminal state: `phase=done`

## Passed matrix

1. Server-authoritative acoustic-guitar grant replicated to the client.
2. Vanilla two-handed equip completed with the replicated inventory object.
3. Vanilla unequip cleared both hands and stayed clear for 360 ticks; the helper did not force re-equip.
4. Manual vanilla re-equip restored the same replicated object.
5. The E interaction opened the guitar UI.
6. C-major functional chords I, ii, and vii° reached the server and ran a visible timed action.
7. Switching to G major transposed functional V to D and reached the server.
8. Single-note endpoints C4 and B4 reached the server.
9. Two C4 notes six ticks apart were independently accepted.
10. A clean quit/reconnect restored exactly one guitar and remained stable for 360 ticks.
11. Final evidence hold opened the G-major functional-chord UI.

The dedicated-server log contains eight independent performance confirmations. Fresh client/server logs contain no `ISPlayGuitarAction.new` lookup failure, guitar-specific Lua exception, or checksum mismatch. The recurring vanilla mannequin/map/fluid warnings were present without this mod and are not attributed to Playable Guitar.

See `client-real-markers.log` and `server-real-markers.log` in this directory for the curated authoritative markers.
