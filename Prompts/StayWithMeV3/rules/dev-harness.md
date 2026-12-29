# PZ_DevHarness In-Game Test Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the PZ_DevHarness checkout, launcher/config, StayWithMeDev test modes, run commands, harness logs, and harness-only gotchas. Authorization and verification remain rules/edit-gate.md; the debug 200-local limit is rules/lua-locals.md; ZombieBuddy patch rules are rules/viewpoint-java.md; log analysis is rules/console-log.md; package artifacts are rules/diagnostic-package.md; test reporting is rules/git-changelog.md. -->

## Scope and paths

- Harness root: `C:\Users\Michael\Zomboid\Workshop\stay-with-me\PZ_DevHarness` (a separate git repository/checkout). The harness task authorizes reading and running this checkout and the `MOD_DIR`/`EXTRA_MODS` paths named by its active `dev\harness.conf`; it does not authorize editing the published Stay With Me mod. Running a harness is evidence, not edit permission.
- `dev\harness\` is the Windows/Git Bash checkout; `dev\harness.conf` is the active config. `dev\HarnessProbeDev\` and `mods\HarnessProbe\` are the original probe mods on disk and are not active.
- `dev\StayWithMeDev\` is `StayWithMeDevHarness`, test-only and never published. It contains `BridgeDev.lua` (registration and startup-popup suppression), `BridgeScenario.lua` (selection scenario and per-mode `startLoc`), and `BridgeTrial.lua` (trial modes: 1v3/1v5 open-ground and the 1v6 obstacle variants, with deterministic staging, `STAGE`/`RESULT`/`CHECK`/`DEVCHECK` output, scenario ablation config, and Lua RNG override), and `BridgeOutfitBagTrial.lua` (`--outfitbag` bag outfit save/restore item-count scenario), and `BridgeTombFitTrial.lua` (`--tombfit` Size Matters + Tomb's companion body-model/profile check with a fixed outfit and screenshot). Only the dev mod and harness checkout are test scaffolding; the published mod under test is `MOD_DIR`. `BridgeTrial.lua` installs the optional `SWMDevTrace` hook only while a trial is active; `BridgeMelee.lua` has guarded `SWMDevTrace` call sites (including `melee.swing_begin` and `melee.swing_end`) that are inert nil-global checks in normal play and add no combat behavior.
- Dev-only helpers (not game-loaded and no combat behavior): `dev\parse_bridge_log.py` (read-only `console.txt`/optional trace report), `dev\tools\melee_decision_test.lua` (standalone LuaJIT single- and multi-tick checks of the real `BridgeMelee.lua` decisions), `dev\tools\run_trial_repeat.py` (repeated `--trial` runs with optional scenario config, summaries, DEVCHECKs, and world summary), and `dev\tools\compare_runs.py` (read-only comparison of two logs/traces including DEVCHECKs, trace-end nav/smooth metrics, world summary, and decision sequences).
- Harness cache and logs: `C:\Users\Michael\AppData\Local\Temp\PzHarnessBridge-client\`; the script prints its `/tmp/...` path. `console.txt` in that cache is the game log for harness runs, not `C:\Users\Michael\Zomboid\console.txt`. The optional trial trace is `mod_storage\staywithmedevharness\trial-trace.txt`; the optional ablation config is `mod_storage\staywithmedevharness\trial-scenario.txt`. Run summaries are in `dev\.runs.log`, `dev\.runs-failed`, and `dev\.runs-tests.log`.

## Entry points and active config

Run from Git Bash (`C:\Program Files\Git\bin\bash.exe`):

```bash
cd /c/Users/Michael/Zomboid/Workshop/stay-with-me/PZ_DevHarness
bash dev/run-debug-client.sh --trial     # 1v3 open-ground trial; auto-quits; prints PASS/timings
bash dev/run-debug-client.sh --outfitbag  # companion bag outfit save/restore round trip
bash dev/run-debug-client.sh --tombfit   # Size Matters + Tomb's: companion profile/model + fixed outfit + screenshot (add mods with SWM_EXTRA_MODS=...)
bash dev/run-debug-client.sh --<mode>   # any mode listed in MODES below
bash dev/static-check.sh                 # light compile check: dev mod + harness mod Lua
bash dev/run-debug-client.sh --test      # runs T.test entries with bridge_ prefix (none active)
python dev/parse_bridge_log.py           # report from the last harness console.txt
python dev/parse_bridge_log.py --trace   # report plus trial-trace decision digest
python dev/tools/run_trial_repeat.py --runs 2 --seeds 12345,54321
python dev/tools/compare_runs.py <log_a> <log_b> --trace-a <trace_a> --trace-b <trace_b>
"/c/Users/Michael/AppData/Local/Programs/LuaJIT/bin/luajit.exe" dev/tools/melee_decision_test.lua
```

Parser, decision-test, repeat/compare, trace-schema, mode-reference, and scenario-evidence details live in `rules/dev-harness-trace.md`.

Active `dev\harness.conf` contract:

| Key | Current value / purpose |
|---|---|
| `PZ_APP` | `E:/Games/SteamLibrary/steamapps/common/ProjectZomboid` — game root containing jar, `media`, and the ZombieBuddy agent files |
| `MOD_DIR` | `../Workshop/stay-with-me/Contents/mods/Bridge` — published mod under test |
| `DEV_MOD_DIR` | `dev/StayWithMeDev` |
| `EXTRA_MODS` | Workshop ZombieBuddy, `stay-with-me/.../StayWithMeZombieTarget`, Workshop `Lugli_FastLoading`, and Workshop 2DimensionWardrobe (`108600/3497748766/mods/2DimensionWardrobe`), colon-separated |
| `CACHE_NAME` | `PzHarnessBridge` |
| `TAG` | `BridgeTest` for `--test`; `BridgeTrial` for `--trial` |
| `MODES` | `trial trial5 trialwall trialindoor trialindoorcornered trialindoorcornered2 trialindoorcornered3 trialindoorcornered45 trialindoorpinned trialindoorpinned2 trialindoorstairsbottom stairsdown surrounded trialfence trialfence2 trialcornered trialcorneredonewall trialcornered2 trialboxedin trialobstacles trialobstacles2 outfitbag tombfit`; exposes each `--<mode>` flag; `SWM_EXTRA_MODS` (colon-separated mod folders) appends optional mods to `EXTRA_MODS` for a run |
| `JVM_EXTRA` | `(-agentlib:zbNative=policy=allow-all)` — loads ZombieBuddy's game-folder agent and auto-approves Java mod jars for harness runs only (no approval dialogs; dev harness scope, not the user's normal launch config) |
| `RELOAD_FILES` | `42/media/lua/client/StayWithMe/BridgeTrial.lua` for `--stay` |
| `CLIENT_IGNORE` | `require\(".*"\) failed` — filters pre-existing Bridge optional-module require warnings from the Lua-error scan |

Windows/Git Bash port rules: `dev\harness\lib\harness.sh` resolves the Windows game root and JVM, maps classpath/cache paths with `cygpath`, adds `JVM_EXTRA`, supports `42/mod.info` or `common/mod.info`, copies dev mods instead of symlinking on MSYS, and uses portable stat/sed fallbacks. `bin\run-client.sh` uses the Windows paths, conditionally applies macOS-only flags, and applies `CLIENT_IGNORE` only to that warning pattern. `bin\static-check.sh` uses `GAME_DIR` for the jar, `GameProbe` cwd, and `check.py --game` path mapping.
- The full harness `static-check` reports about 176 pre-existing findings in this Bridge checkout (optional-module requires, sandbox vars, translations). `dev\static-check.sh` is deliberately the light check that compiles only the dev mod and harness mod with the game compiler; a full static-check finding is not a harness-run gate until those pre-existing findings are addressed. Do not widen `CLIENT_IGNORE` to hide a new runtime error.

## Dev-mod modes and popup suppression

- `BridgeDev.lua` registers the scenario/mode with `PZHarness.register({ scenario = "StayWithMeScenario", prefix = "bridge_", modes = { trial = ..., trialobstacles = ..., trialobstacles2 = ... } })`; new modes must be added to `modes` there, listed in `MODES` in `harness.conf`, and given a matching `startLoc` in `BridgeScenario.lua` (the player pin drives world loading).
- The trial is a harness **mode**, not a `T.test`: `T.waitUntil` uses the player's timed-action queue, and a player bump/queue clear fails with “the action queue was cleared.” A mode owns its own `Events.OnTick` loop and calls `done()`. The `--test` path uses dev-mod `*Tests.lua` files with `T.test("bridge_...", ...)`, `TAG=BridgeTest`, and the `bridge_` prefix; it requires the project git repo to have a `HEAD`.
- Popup suppression is dev-only and must not edit `Bridge` source. `BridgeDev.lua` sets `BridgeNews.DELAY_TICKS = 0`/`timer = 0` at load and in an `Events.OnGameStart` handler registered after Bridge's handler. `BridgeTrial.lua` also clears `BridgeNews`, sets `BridgePregame.gaveUp = true`, marks `BridgeWarn.shown.zombie = true`, clears `BridgeWarn.queue`, and sets `Bridge.store.pregameState = "applied"`/`Bridge.store.zombieWarned = true` before `Bridge.run("0 call")`. These suppress the changelog and no-zombies warning in the test world (`SandboxVars.Zombies = 6`).

## The trial modes

`BridgeTrial.lua` registers the mode family listed in `MODES` (and `--outfitbag` via `BridgeOutfitBagTrial.lua`); registration/wiring lives in `BridgeDev.lua`, `BridgeScenario.lua`, and `harness.conf`; each mode's `PINNED` coordinates/groups/tag live in `BridgeTrial.lua` (mode reference in `rules/dev-harness-trace.md`). Do not duplicate coordinate tables here; read the selected mode's `PINNED` entry from source.

1. Default open-ground modes (`--trial`, `--trial5`) use pinned staging: arena center `10821,10148`, player at `10817,10148` (`arena center − 4 W`); other modes use their `PINNED` coordinates in `BridgeTrial.lua`. `findArena` (radius-24 arena scan for center + 2N/2E/2S/4W free and clearance) is only the fallback when no pinned entry applies. Keep the player within about 4–6 tiles of the companion: Bridge auto-teleports her back to the player at 10 tiles, so a distant player prevents combat.

2. Suppresses popups as above, calls `Bridge.run("0 call")`, and waits up to 15 s for `Bridge.alive()`/`Bridge.body`.
3. Teleports the companion to the pinned bridge/arena center and places her exactly at `arena + 0.5,0.5` (overriding any drift from `Bridge.run("0 tp ...")`), adds `Base.BaseballBat` to her inventory if available (Bridge may still pick her own weapon), runs `Bridge.run("0 combat aggressive")` and `Bridge.run("0 verbose on")`, calls `BridgeMove.stopPath`, `BridgeRoute.reset`, `BridgeMelee.resetCombat`, and `BridgeFight.clearStepRecord`, sets endurance to `1.0`, and attempts `getBodyDamage():RestoreToFullHealth()` only when `getBodyDamage()` is non-nil (it is nil for the companion zombie body, so health restore is normally skipped). It then spawns `count` zombies via `addZombiesInOutfit`: when a pinned zombie point exists (`state.zx`/`state.zy`, e.g. `obstacles`, `obstacles2`, `wall`, `boxedin`, `fence`, `corneredonewall`, `cornered2`, `indoorcornered`, `indoorcornered2`, `indoorcornered3`, and `indoorcornered45`, all with `count=6`) all `count` spawn around that point; otherwise it spawns three at 2 N/2 E/2 S and repositions each to exact coordinates from `SPOTS`/`trialSpots` (`arena offset + 0.5`), clears `PathFindBehavior2` (`cancel`/`reset`), clears `setPath2(nil)`, resets state to `ZombieIdleState`, and faces each to the companion.
4. Runs `FIGHT_MS = 60000` real milliseconds. At staging it prints the mode tag `STAGE deterministic=1 ...` (`BRIDGE_1V3` default, `BRIDGE_1V5`, `BRIDGE_1V3_WALL`, `BRIDGE_1V3_INDOOR`, `BRIDGE_1V3_FENCE`, `BRIDGE_1V3_CORNERED`, `BRIDGE_1V3_CORNERED_ONEWALL`, `BRIDGE_1V3_CORNERED2`, `BRIDGE_1V3_BOXEDIN`, `BRIDGE_1V3_OBSTACLES`, `BRIDGE_1V3_OBSTACLES2`, `BRIDGE_1V3_INDOOR_CORNERED`, `BRIDGE_1V3_INDOOR_CORNERED2`, `BRIDGE_1V3_INDOOR_CORNERED3`, `BRIDGE_1V3_INDOOR_CORNERED45`) with scenario, arena, pinned display, player, body, hands, condition, endurance, added weapon, zombie ids/positions/speed/state/target. Every second it prints `SAMPLE ...`; it ends at 60 s, all zombies dead, first hit (trial cancel), or companion gone. Cleanup removes spawned zombies with `removeFromWorld`, prints tag-prefixed `RESULT ...`, `DIAG ...` from `Bridge.diagLines()`, and 14 diagnostic `CHECK name=... pass=... detail=...` lines; obstacle modes (`--trialobstacles`, `--trialobstacles2`) also print 12 `DEVCHECK` lines (5 nav + 7 smoothness rules in `BridgeTrial.lua`). It restores the Lua RNG, clears the dev `BridgeMelee.testShoveOnly` flag, and calls `done()` so the harness prints `BridgeTrial DONE` and quits. While the mode is active, `SWMDevTrace` also appends JSON lines to the optional trace file described below; this does not add console lines.
5. `EXTRA_MODS` loads StayWithMeZombieTarget/ZombieBuddy; the harness adds no test-side target switch. The plugin binds its patches on first zombie tick and zombies acquire the companion through `spotted(companion, false)`.

Extension points: scenario ablation config (`trial-scenario.txt`: `seed`, `crit=lcg|always|never`, `spots=tri|front|line|pincer`, `trace_every`, `multihit=0|1`, `shove_only=1`/`shoveonly=1`), `FIGHT_MS`, added weapon, combat mode, or `PINNED`/`SPOTS`/`trialSpots` staging. `shoveonly=1` is dev-only: it sets `BridgeMelee.testShoveOnly`, which blocks attack choices (`startAttack`/back-swing/floor attacks) while leaving shove, retreat, approach, and flee intact; it resets in trial cleanup and has no effect when false/nil. `--trialdefense` uses the `TRIALDEFENSE` selection as `<chance>[:<seconds>][:back]` (`100` default, `off` for production chance; `<seconds>` overrides the 120 s timeout; `back` pins the protected player 4E and keeps him stationary/ghosted, temporarily sets `BridgeMove.steerMode=false` and `BridgeMove.backActive=true`, and drives the companion west with `BridgeMove.goStraight(..., backwards=true)` plus `FollowWalkBwd`/`setAnimatingBackwards(true)` so the real movement/animation state backs away while she faces the zombie (the zombie chases naturally and is not repositioned in `back` mode); stages one passive `stayback` companion against one front zombie, and logs `BRIDGE_1V1_DEFENSE` rolls/checks; its `check` lines include attacker `hitreaction`, no attacker `staggerback`, and companion `hitreaction` when a success occurs, plus `backstep_started`, `attack_while_backward`, and `guard_while_backward` in `back` mode. `obstacles`/`obstacles2` modes default `multihit=1` through `loadScenarioConfig(obstacleMode)` (`multiHit = obstacles == true`). The scenario config is ablation-only: leave it absent for acceptance/clean runs and never use it to alter acceptance fields (`RESULT`/`DIAG` fields, `bridge_at_spot`, first-hit detection/end conditions) or the arena/player/zombie-spawn checks. `CHECK`/`DEVCHECK` lines are diagnostic only and do not make the harness `PASS` fail. Read results via the mode tag (`BRIDGE_1V3*`) or `BridgeTest|BridgeTrial` prefixes in the harness `console.txt`. Note `STAGE ... pinned=` is a display expression over `PINNED.trial`/`state.zx` and prints `false` for pinned obstacle modes (`--trialobstacles`, `--trialobstacles2`) even though staging is pinned.

## Optional dev trace and offline checks

Trace schemas, parser/decision-test/repeat/compare tools, trial scenario config, outfit-bag scenario, and archived trial evidence live in `rules/dev-harness-trace.md`.

## Evidence and PASS semantics

- `--trial` prints `PASS` when the run completes without Lua errors. It is **run-completion evidence, not behavioral acceptance**: it does not fail on `kills=0`, losing, or any unspoken threshold. Only explicit assertions in the mode (`validate`/checks before `done()`) or a `T.test` prove behavior. Apply the same no-proof/no-claim rule as `rules/edit-gate.md`.
- Preserve the test's actual result fields and logs in the report; do not turn one trial run (for example, 0 kills or a shove-lock observation) into a permanent harness invariant. Record current run observations in the changelog/report, not as a fixed rule.
- `--test` requires per-test PASS/FAIL; a failed test must be reported as failed. A test run's final PASS is not proof of a mode or path that was not exercised.

## Harness-only gotchas

- **Debug local budget:** the harness launches with `-debug`, so Kahlua's cumulative 200-local registration limit applies per function; a function that works in normal play can fail only here. The mechanism, scanner, and split fix are owned by `rules/lua-locals.md`. `client/core/BridgeBodyAI.lua`'s `updateZombieBody` was split into local `idleAnimTick` for this reason; re-run the local-budget scanner after editing near-limit functions.
- **ZombieBuddy agent:** without `-agentlib:zbNative` and `ZombieBuddy.jar` plus `zbNative.dll` in the game folder, `ZombieBuddy` is nil and its options handler throws on main-menu enter, leaving a blank screen. Patch/binding rules stay in `rules/viewpoint-java.md`; launcher setup is owned here.
- **One game at a time:** lock directory is `$TMPDIR/PZ_DevHarness-game.lock`. After an interrupted run, kill leftover `java.exe` and remove the lock directory before retrying; otherwise mod copy fails with “Device or resource busy.”
- **Keep the player near the arena:** Bridge's follow snapping overrides distant positioning; teleport the player to the mode's `PINNED.player` (for default `--trial`, `arena center − 4 W`; for `--trialobstacles`/`--trialobstacles2`/`--trialwall`/`--trialcorneredonewall`/`--trialcornered2`/`--trialboxedin`, the pinned player coordinate), not across the map.
- **Not exercised by this checkout:** `--mp`, `--stay`, `--failed`, `--changed`, `TEST_MAP`, the MFS BackpackSystem arm of `--outfitbag`, a real `BaseVehicle`/`ISEnterVehicle` trigger for `--outfitbag`, and the full harness static-check clean baseline. Do not report those as verified until run.
