# Project Zomboid B42 real multiplayer regression

- Game: Project Zomboid 42.20.4 (`b0bbce05d5`)
- Server: local dedicated `servertest`, non-Steam transport
- Client: macOS arm64, official `-debug` mode used only to bypass the loading screen for unattended testing
- Candidate release mod: `PlayableDrums`
- Development-only harness: `PlayableDrumsTest` (not included in the release package)

| Check | Result | Authoritative evidence |
|---|---|---|
| Server-authoritative grant | PASS | Server logged `Granted authoritative setup`; client logged replication acknowledgement. |
| Initial equip | PASS | Client queued the vanilla timed action for item `1636385623` and then logged `Initial auto-equip completed through the vanilla timed-action path`. |
| Unequip | PASS | Client logged `Vanilla unequip cleared the hand`. |
| No forced re-equip | PASS | The hand stayed empty beyond the former 180-tick retry window. |
| Manual re-equip | PASS | Client logged completion with the replicated inventory object. |
| Real drum interaction | PASS | Client queued a snare interaction; server independently verified and accepted the beat. |
| Shared timed-action reconstruction | PASS | The final dedicated-server log contains no `no such function`, `ISPlayDrumAction.new`, or `LuaManager.getFunctionObject` error after accepting the beat. |
| Clean reconnect | PASS | The same server-authoritative held item returned with no duplicate grant. |
| Reconnect stability | PASS | State remained stable for 360 ticks; client logged the full cycle as passed. |

The save contains two pre-existing chunk CRC warnings at `(1506,847)` and `(1509,855)`, plus vanilla map/mannequin warnings. They occurred before and during the run but did not prevent the server-authoritative equipment and drum interaction checks from completing.

Artifacts:

- `b42-real-multiplayer-final-pass.png`: visible live-client capture from the real multiplayer regression.
- `client-console-shared-final.txt`: complete client console for the final run with the timed action in shared Lua.
- `server-debug-shared-final.txt`: complete dedicated-server debug log for that final run.
- `automation-shared-final.ini`: terminal automation marker (`phase=done`).

The screenshot was captured during the preceding live-client pass. The final shared-action fix was then exercised in a fresh complete run; the two `shared-final` logs are the authoritative evidence for that final candidate.

SHA-256:

- client console: `e6b31bbdc66e05cef2d3989c95edcd2ed42b2cef5c6dc4f20ad1d109176a161e`
- server log: `76b7b2baaf62bc24f78d52be1d70d3020edb18b6e8931b28d5d4321a68506b2f`
- automation marker: `78f1cbfdb952cba5cfaca69de2e6a8b92961aaebb5a63363223d210682503e5f`
- screenshot: `7a3f73f0996133945fa5b44c5a314082228e5854adcd5e3cc6fa86a2daa5e874`
