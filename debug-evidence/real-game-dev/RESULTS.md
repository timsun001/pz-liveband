# PlayableDrums v1.1.0 dev real-game verification

Tested on 2026-08-30 with the installed Project Zomboid `42.20.4 b0bbce05d5` client and a real local `servertest` dedicated server.

## Result

PASS. The release mod and the separate development test helper completed the following checks:

- The `dev` branch started from the same commit as `main`: `f78fee8dffcf73a163ac89195fd06b2ef056a437`.
- The gameplay input handlers are registered at B42 `OnGameStart`, following the vanilla context-key lifecycle.
- A nearby kick, tom, or snare opens the drum-kit interface through the Interact/E path; the old right-click entry is absent.
- Manual keys 1-4 produced kick, snare, tom, and hi-hat sounds verified independently by the dedicated server.
- Manual sound emission is immediate and decoupled from the short visual action. All four distinct notes were server-verified in 18 ticks.
- Two kick inputs six ticks apart were both server-verified while the first visual strike was still active, proving the second note did not wait in the animation queue.
- The `SmithingHammer` action exposed a visible striking animation with drumsticks in both hands.
- Automatic Basic Beat completed and queued a second loop without user input; the evidence hold also ran Rock Beat continuously.
- Quit-to-menu and reconnect restored the same authoritative held drumstick without duplicate grants and remained stable for 360 ticks.
- The final client log contains no `Lua fail`, `MOD:Playable Drums` stack trace, `ISDrumKitUI`, or `ISPlayDrumAction` error.
- Cleanup restored `timsun001` to user access, shut down the server normally, freed UDP 16261, disabled automation, and removed stored credentials.

## Evidence

- `final-ui-and-animation.jpg`: translated automatic-mode UI beside the character and live drum kit.
- `client-console-responsive.txt`: final client pass, including the 18-tick four-note result and six-tick same-key repeat.
- `server-responsive.txt`: dedicated-server authority and beat verification log.

The test-only `PlayableDrumsTest` helper and its automation configuration are under `dev/` and are excluded from the release archive.

Release candidate: `PlayableDrums-B42.20-v1.1.0.zip`

SHA-256: `f283394a04b2bed4af8ae478a73bbd286ae6237ebe65aea78a2238379970a96c`
