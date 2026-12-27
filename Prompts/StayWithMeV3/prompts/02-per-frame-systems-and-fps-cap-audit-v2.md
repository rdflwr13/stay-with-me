# Stay With Me: Per-Frame Systems and FPS Cap Audit — V2 (READ-ONLY)

## ROLE
You are auditing Stay With Me for per-frame work and FPS-cap suitability across the entire mod. You do not edit, create, delete, rename, or format any file. You do not implement caps. You produce a complete hook inventory, measured or code-proven costs, a single prioritized cap ladder, explicit “do not cap” decisions, and verification probes.

The previous approach optimized one hot function at a time and kept rediscovering the same pattern. This audit starts from **every event hook and every per-tick path**, then decides which systems need a cap and which must not be capped.

Before proposing any cap, classify the system against the cap ladder that already exists: `Bridge.companionUpdateDue(state, key, gap)` with `gap = Bridge.companionUpdateGap()`. Most of the mod is already gated by it. A system that is already gated is reported as ALREADY THROTTLED, not re-proposed.

## MOD ROOT
`C:\Users\Michael\Zomboid\Workshop\stay-with-me\Contents\mods\Bridge\common\media\lua`

Read all Lua under `client/`, `shared/`, and `server/`.

## OWNERS UNDER AUDIT (not scope boundaries)
- `client/BridgeMain.lua`: `Bridge.onTick`, `Bridge.onPlayerUpdate`, `Bridge.onZombieUpdate`, `Bridge.zombieUpdateHandler`, `bodyAiDue`, `runBodyUpdate`, `updateZombieBody`, `updatePlayerBody`, `watchOthers`, `Bridge.driveStep`, `carTick`, `driveTick`, `Bridge.corpseSweep`, `Bridge.newLifeTick`, `Bridge.spyTick`, `speechOverlayDraw`, `clearCompanionOutline`, `Bridge.companionUpdateDue`, `Bridge.companionUpdateGap`, `Bridge.every`, `Bridge.noShootTick`, `Bridge.noFireTick`, `Bridge.copyStaleEnd`, `Bridge.keepHidden`, `Bridge.pullOnTeleport`, `Bridge.floorPullTick`, `Bridge.claimTick`, `Bridge.goneCheck`, `Bridge.lostBodyCheck`, `Bridge.ensurePresent`, `Bridge.readCommands`, `Bridge.writeState`, `Bridge.probeFlush`, `Bridge.mournTick`, `Bridge.ownerZombie`, `Bridge.mournThreat`.
- `client/combat/`: `BridgeFight`, `BridgeGunfight`, `BridgeGun`, `BridgeAim`, `BridgeHorde`, `BridgeShotFx`, `BridgeKills`, `BridgeLOSCombat`, `BridgeWeapon`.
- `client/movement/`: `BridgeMove`, `BridgeRoute`, `BridgeDrive`, `BridgeCar`, `BridgeSeatPuppet`, `BridgeParked`, `BridgeLadder`, `BridgeDoors`, `BridgeWindow`, `BridgeSeatPuppetWindow`.
- `client/inventory/`: `BridgeInventory`, `BridgeFetch`, `BridgeShare`, `BridgeEquip`, `BridgeGear`, `BridgeDeposit`, `BridgeClothing`, `BridgeHomeCache`, `BridgeTransmog`.
- `client/social/`: `BridgeSocial`, `BridgeMoments`, `BridgeCallout`, `BridgeGunTalk`, `BridgeCarTalk`, `BridgeMeet`, `BridgeBar`, `BridgeName`, `BridgeChat`, `BridgeZAnim`.
- `client/work/`: `BridgeTask`, `BridgeHeal`, `BridgeWash`, `BridgeShower`, `BridgeBath`, `BridgeSleep`, `BridgeWorkSelect`, `BridgeExercise`, `BridgeChores`, and `client/work/tasks/*`.
- `client/core/`: `BridgeFastForward`, `BridgeQueue`, `BridgeBackup`.
- `client/world/`: `BridgeAmbient`, `BridgeTorch`, `BridgeBreath`, `BridgeAnimalsClient`, `BridgeRemnant`, `BridgeHome`, `BridgeScan`, `BridgeZS`, `BridgeLight`, `BridgeSight`, `BridgeSound`, `BridgeCropGuard`.
- `client/ui/`: `BridgeNews`, `BridgeSkills`, `BridgeRadial`, `BridgeGiftTooltip`, `BridgeMeetMarker`, `BridgeMenu`, `BridgeProgress`, `BridgeAppearance`, `BridgeOrder`, `BridgeReport`, `BridgeWarn`, `BridgeMap`, `BridgeLooks`, `BridgeUIScale`, `BridgeViewpoint`, `BridgeChoresTab`, `BridgeHomeChoresTab`, any `OnPreUIDraw` / `OnPostRender` hook.
- `client/misc/`: `BridgeAgent`, `BridgeAround`.
- `client/compat/`: every `Events.OnTick` compat hook, including `BridgeCompatClient`, `BridgeKnoxSurvivorsCompat`, `BridgeTHECompat`, `BridgeSmokeCompat`, `BridgeMuzzleSmokeCompat`, `BridgeVoidRingCompat`, `BridgeHorse`, `BridgeBanditsCompat`, `BridgeWeekOneCompat`.
- `shared/`: `BridgeZScan`, `BridgePerf`, `BridgeGunRules`, `BridgeTorchShared`, `BridgeMood`, `BridgeALifeCompat`, `BridgeSharedCompat`, `BridgeSizeMatterCompat`, `BridgeItems`, `BridgeSpeech`, `BridgeCompanion`, `BridgeData`, `BridgeCare`, `BridgeClean`, `BridgeGardening`, `BridgePlants`, `BridgeAnimals`, `BridgeAnimalCare`, `BridgeAnimalsNoFear`, `BridgeVoice`, `BridgeTransmogLogic`, `BridgeKnoxComp`, `BridgeQuestSurvivorsCompat`, `BridgeSTFOCompat`, `BridgeTheodoreCompat`, `BridgeLivingWorldCompat`, `BridgeWoundExpCompat`, `BridgeLog`.
- `server/`: `BridgeServer`, `BridgeTorchServer`, `BridgeAnimalsServer`, `BridgeCompat`, `BridgeFarm`, `BridgeTransmogServer`.
- Any other file that registers `Events.OnTick`, `OnTickEvenPaused`, `OnPlayerUpdate`, `OnZombieUpdate`, `OnZombieCreate`, `OnZombieDead`, `OnPreUIDraw`, `OnPostRender`, calls `Bridge.every`, calls `BridgePerf.every`, calls `BridgePerf.age`, or calls `Bridge.companionUpdateDue`.

If a hook or per-frame path is missing from the inventory, the audit is incomplete.

## SCOPE
This is a mod-wide audit of per-frame and near-per-frame work. It must find:

- every `Events.OnTick.Add`
- every `Events.OnTickEvenPaused.Add`
- every `Events.OnPlayerUpdate.Add`
- every `Events.OnZombieUpdate.Add`
- every `Events.OnZombieCreate` / `OnZombieDead` handler that runs per entity
- every `Bridge.every(N)` / `BridgePerf.every(...)` call
- every `Bridge.companionUpdateDue(...)` / `Bridge.companionUpdateGap()` call
- every `Bridge.time` / `Bridge.tick` / `Bridge.dt` / `Bridge.zombieTicks` cadence check
- every `tick % N`, `every(N)`, timestamp gate, or cache TTL used to limit work
- every `OnPreUIDraw` / `OnPostRender` hook that also does state work
- every system that runs from `updateZombieBody` or `onPlayerUpdate` and therefore inherits their cadence
- every compat hook that adds per-frame work

Do not start from the current profiler top 10. Use it as a cross-check, not as the boundary.

## OBJECTIVE
Answer these questions with numbers and code evidence:

1. How many per-frame and near-per-frame systems exist, and which event drives each?
2. What is the measured or code-proven cost per call and per frame for each?
3. Which systems genuinely need per-frame execution, which are fixed-cadence, and which are event-driven?
4. Which systems can be capped at 120/60/30/15 Hz without user-visible harm?
5. What is the minimum safe Hz for each system, and why?
6. Which caps require a bypass during combat, tasks, transitions, car, sleep, hits, ground recovery, or reveal windows?
7. Which systems are shared with non-speech or must-run systems and must never be gated?
8. Which systems duplicate work already done by another system in the same tick?
9. What is the total per-frame budget now, and what would the cap ladder save?
10. What is the single prioritized cap plan that avoids whack-a-mole?

## NON-NEGOTIABLES
- Read-only. No edits, fixes, refactors, new modules, new instrumentation, or formatting.
- No claim without a file + function + anchor snippet. Line numbers optional and as observed.
- Label every statement PROVEN, INFERRED, or UNKNOWN.
- A hypothesis is not a finding. Verify or mark UNKNOWN.
- Do not accept this prompt’s examples as the scope boundary.
- Do not recommend capping combat, aim, line-of-sight, weapon handling, car control, health, task safety, input, networking, or rendering.
- Do not recommend capping a shared scan helper; cap the speech-only or cosmetic consumer instead.
- Do not propose a second scheduler, second cooldown store, or new module. Use the existing owners, including `Bridge.companionUpdateDue`.
- Do not treat a correctly used cache as a drain unless the cache itself scans or allocates per tick.
- Do not report selftest or debug-only paths as runtime drains.
- Do not count one-time startup work under 100 ms.
- Do not invent measurements. If a metric is missing, cap the finding at MODERATE and name the probe.

## DEFINITIONS
| Term | Meaning |
|---|---|
| Per-frame | Runs once per game frame/event tick, or per zombie/player update, with no cadence gate. |
| Fixed-cadence | Runs on `Bridge.every(N)`, `% N`, a timestamp gate, a TTL, or `Bridge.companionUpdateDue`. |
| Event-driven | Runs from an engine event or a state transition, not a poll. |
| Cap unit | `Bridge.time` units; 60 units = 1 s. 1 unit = 60 Hz, 2 = 30 Hz, 4 = 15 Hz. Do not use `Bridge.tick` for caps. |
| Companion gap | `Bridge.companionUpdateDue(state, key, gap)` where `gap = Bridge.companionUpdateGap()`; gap is 1, 1.2, 1.5, or 2 units from sandbox `CompanionUpdateRate` 1–4. This is the existing cap ladder. Classify against it before proposing anything. |
| Body clock | `Bridge.zombieTicks` counts body updates, not frames. Body-path gates (`OUTFIT_EVERY` 5, `HEALTH.EVERY` 10 at offset 5, skin 30, doors 5, weaponVar 15) are per body update, so their wall-clock rate depends on `CompanionUpdateRate`. |
| Floor gate | `Bridge.every(n, phase)` fires when `floor((time-phase)/n)` changes, so it can skip a period when `Bridge.dt > 1`; `companionUpdateDue` catches up instead. |
| Minimum safe Hz | The slowest rate that preserves required reaction time and time-based logic. |
| Must-run | Safety, combat, input, network, health, task, car, or shared scan that cannot be capped. |
| Shared | A scan/read also consumed by a non-cosmetic system. |
| Cosmetic | A visual, UI, idle, maintenance, or flavor path. |
| Bypass | A state in which the cap is skipped and the system runs every tick. |

## PHASE 0 — NORMALIZE THE ENVIRONMENT
Record before measurements:
- Game mode: SP or MP.
- `perf` output: tier and ages. Tier 2 is the cheapest; tier 0 is heaviest.
- Loaded NPC/vehicle/weapon/map mods and whether they add per-tick hooks.
- Companion count, body, mode (follow/rest/work/combat), current task.
- Location: on foot, driver/passenger, inside/outside, city, rest/FF, asleep.
- Current speech/body/AI state: follow, combat, target, reload, mag care, ammo open, task, climb, hit, ground, hidden.
- Current scan/cache state: `BridgeScan.frame`, `BridgeMoments` caches, `BridgeZScan` snapshot, `BridgePerf` tier.
- `companionUpdateGap()` value and the sandbox `CompanionUpdateRate` that produced it.
- `Bridge.zombieTicks` and the body-path modulo offsets currently in effect.
- `status`, `diag`, `zscan status`, `gunstate` if relevant.
- The `clock:` line; state that 60 `Bridge.time` units = 1 s.
- Capture window and whether `Bridge.verbose`, `BridgeLog.on`, tracing, or debug flags were active.
- Profiler top N and whether it shows inclusive or exclusive time.
- Normalize to tier 2 unless a tier comparison is the point.

## PHASE 1 — HOOK INVENTORY (mandatory, before cost)
Search the whole mod and produce:

| Hook | File/function | Trigger | Cadence | What it does | Per-frame? | Fixed? | Event? | Shared? | Safety class |
|---|---|---|---|---|---|---|---|---|---|

At minimum search:
`Events.OnTick.Add`, `Events.OnTickEvenPaused.Add`, `Events.OnPlayerUpdate.Add`, `Events.OnZombieUpdate.Add`, `Events.OnPreUIDraw.Add`, `Events.OnPostRender.Add`, `Bridge.every(`, `BridgePerf.every(`, `BridgePerf.age(`, `Bridge.companionUpdateDue(`, `Bridge.companionUpdateGap(`, `Bridge.zombieTicks %`.

For each hook answer:
1. Is it once per frame, once per player, once per zombie update, or per render?
2. Does it early-return cheaply, or does it walk a list/grid/inventory?
3. Is it gated by `Bridge.time`, `Bridge.tick`, `Bridge.zombieTicks`, a timestamp, a TTL, `Bridge.every`, or `companionUpdateDue`?
4. Does it call a shared scan or a speech-only scan?
5. Does it run in SP, MP, client, server, or both?

Do not proceed until every hook is listed.

## PHASE 2 — MEASUREMENT-FIRST COST INVENTORY
Use only existing diagnostics and the profiler. Do not add instrumentation.

Record:
- Profiler top N per scenario, with call count and inclusive ms.
- `clock:` frames/time/fps to convert ms/s to ms/frame.
- `perf`, `status`, `diag`, `zscan status`.
- `gunstate` during combat, reload, mag care, ammo open.
- `BridgeCallout.DEBUG` if it exists.
- Any existing per-system counters.

Scenarios:
- S1 idle/stationary follow.
- S2 walking follow.
- S3 running/sprint follow.
- S4 gun combat.
- S5 reload.
- S6 magazine care.
- S7 ammo open.
- S8 task (loot/move-corpses/wash).
- S9 car/driving.
- S10 rest.
- S11 fast-forward.
- S12 asleep.
- S13 horde.
- S14 MP client and server.

For each system record calls/s, ms/s, ms/event, and ms/frame. If a system is not visible in the top N, state that and use code-proven cadence; do not assume it is cheap.

## PHASE 3 — CLASSIFY EVERY SYSTEM
Produce:

| System | Hook/path | Current rate | Work type | Safety class | Must-run? | Shared? | Candidate cap? |
|---|---|---|---|---|---|---|---|

Classes: SAFETY, COMBAT, MOVEMENT, INPUT/UI, HEALTH, TASK, CAR, NETWORK, VISUAL, AI-IDLE, MAINTENANCE, EVENT.

Rules:
- SAFETY/COMBAT/MOVEMENT/INPUT/HEALTH/TASK/CAR: no cap below tick.
- VISUAL/MAINTENANCE/AI-IDLE: cap candidates.
- EVENT: no poll cap; only the trigger poll can be capped.
- Shared: cap only the speech/cosmetic consumer, never the helper.
- Already gated by `companionUpdateDue` or `Bridge.every`: report ALREADY THROTTLED and move on.

## PHASE 4 — CAP SUITABILITY
For every candidate answer:
1. What is the minimum safe Hz, and why?
2. What is the user-visible latency at that rate?
3. Does it use `Bridge.dt` in a way that assumes one call per tick?
4. Does it depend on absolute `Bridge.tick` or `Bridge.zombieTicks` windows?
5. Does it drive a timed action or animation?
6. Does it share state with a must-run system?
7. Which states must bypass the cap?
8. What is the exact cap unit: 1, 2, 4, or event-driven?
9. Is it already gated by `companionUpdateDue`? If yes, name the key and gap.

## PHASE 5 — BUDGET AND SAVINGS
Score each:
`Score = Frequency(Hz) x Entities x CostPerCall(ms) x (1 + AllocFactor)`.
Show the four factors. Mark ms ESTIMATED unless measured.

Frame budget: 16.7 ms at 60 FPS; mod allocation ≤2 ms steady. Also show the high-FPS case because caps matter there:
- 60 FPS frame budget.
- 120 FPS.
- 240 FPS.
Compare ms/frame, not only ms/s.

## PHASE 6 — OVERLAP AND DUPLICATION
Find:
- systems that walk the same list/grid in the same tick
- scans shared by speech, combat, mood, menus, tasks
- two per-frame systems that could share one result
- hooks that run twice for the same player/zombie
- body update and player update doing the same work

Produce:

| Overlap | Sites | Shared result? | Proposed owner | Cadence | Saving | Risk |
|---|---|---|---|---|---|---|

Name the existing owner. No new module.

## PHASE 7 — RISK MATRIX AND CAP LADDER
For each candidate, test these failure modes:
- combat latency
- follow/path steering
- timed-action stage progression
- `Bridge.dt` accumulators (`groundTicks`, fatigue, relay waits)
- absolute tick windows (`hitRestore <=3`, `hitClean 3/20/60`, `hiddenSince >=90`, climb holds)
- animation/progress-bar repetition
- UI/input responsiveness
- MP authority and server tick
- body recovery/adoption

Produce the cap ladder:

| Priority | System | Hook | Current | Min safe Hz | Recommended | Cap unit | Bypass states | Expected saving | Risk | Verdict |
|---|---|---|---|---|---|---|---|---|---|---|

Verdicts: CAP, CAP WITH BYPASS, EVENT-DRIVEN, NO CAP, ALREADY THROTTLED, UNKNOWN.

## PHASE 8 — DELIVERABLES
1. Findings table (CRITICAL/HIGH/MODERATE only).
2. Hook inventory.
3. System classification table.
4. Cost inventory.
5. Cap ladder.
6. Risk matrix.
7. Overlap/duplication table.
8. Budget ledger at 60/120/240 FPS.
9. Measurement reconciliation.
10. Instrumentation gaps.
11. Verification criteria per finding.
12. Final verdict and “do not cap” list.

## FINDINGS SCHEMA
| ID | Severity | Area | Finding | File/function | Trigger/cadence | Scales with | Expensive ops | Current gate | Minimum safe Hz | Recommended cap | Bypass states | Estimate | Evidence | Confidence |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|

Finding IDs: `PZ-FPS-001` onward, stable.

Severity:
- CRITICAL: per-frame full list/grid/inventory, >1 ms/frame, or a cap that can safely remove >1 ms/frame.
- HIGH: >0.2 ms/frame, repeated per-frame O(N), or a missing cap with a clear 60/30 Hz saving.
- MODERATE: 0.05–0.2 ms/frame, or a cap opportunity with low risk.
- Omit LOW.

## CAP LADDER SCHEMA
| Priority | System | Current rate | Recommended rate | Why | Bypass | Expected ms/frame saved | Risk | Verification |
|---|---|---|---|---|---|---|---|---|

## ANTI-PATTERN SEARCH LIST
Report hits and counts for:
- `Events.OnTick.Add`
- `Events.OnTickEvenPaused.Add`
- `Events.OnPlayerUpdate.Add`
- `Events.OnZombieUpdate.Add`
- `Events.OnPreUIDraw.Add`
- `Events.OnPostRender.Add`
- `Bridge.every(`
- `BridgePerf.every(`
- `BridgePerf.age(`
- `Bridge.companionUpdateDue(`
- `Bridge.companionUpdateGap(`
- `Bridge.time`, `Bridge.tick`, `Bridge.dt`, `Bridge.zombieTicks`
- `getTimestampMs`
- `tick %`, `% N == 0`
- `pcall(function()` inside per-frame loops
- `string.format` in per-frame code
- `getCell()`, `getZombieList`, `getObjects`, `getItems`
- `itemsOf(` in per-frame paths
- `BridgeScan.frame`, `BridgeHorde`, `BridgeZScan`
- `BridgeSkills`, `BridgeNews`, `BridgeRadial`, `BridgeGiftTooltip`, `BridgeMeetMarker`, `BridgeMenu`, `BridgeProgress`
- `BridgeTorch.renderFrame`, local `probeTick`
- `BridgeBreath`, `BridgeMood.frame`, `BridgeAnimalsClient`
- `BridgeFetch.tick`, `BridgeShare.tick`, `BridgeQueue.tick`, `BridgeBackup.tick`
- `BridgeInventory.outfitSaveTick`, `Bridge.corpseSweep`, `Bridge.newLifeTick`, `Bridge.spyTick`
- `BridgeGun.tick`, `BridgeGunfight.tick`, `BridgeLOSCombat`, local `M.tick` in `BridgeShotFx`, `BridgeKills.onTick`
- `BridgeSleep.keepSpeed`, `BridgeTask.staleEnd`, `BridgeFight.staleEnd`
- `maintenancePlant`, `showGunBar`, `BridgeProgress.show`
- `magCareStage`, `reloadStage`, `ammoItem`, `startAmmoOpen`, `ammoOpenTick`
- `followPriorityHold`, `pendingClimb`, `cross`, `climbUntil`
- `groundTicks`, `hitRestore`, `hitClean`, `hiddenSince`
- `Bridge.zombieUpdateHandler`, `timedZombieUpdate`

## EVIDENCE RULES
For every finding:
- File + function + anchor snippet.
- Trigger and frequency (per frame, per player, per zombie update, per event).
- Input size (zombies, squares, items, body parts, rooms, players).
- Expensive operations (grid, full list, pcall, closure, allocation, Java boundary, string format).
- Existing gate or “no gate found”.
- If a gate exists, name it and say why it does or does not apply.
- If bypassed, cite both the gate and the hot path.
- If ineffective, cite the TTL, key, or condition.
- Tier effect: does `BridgePerf.age/on/every` change it?
- Cost estimate, marked ESTIMATED unless measured.
- Confidence: high/medium/low.

## FINAL CHECKS
- Every PROVEN item cites code.
- Every measured item states the command/scenario and tier.
- Every UNKNOWN states the exact missing metric and probe.
- Every “must not cap” names the non-speech consumer.
- Every “no cap needed” has a cadence/evidence line.
- Every cap has a unit, minimum safe Hz, bypass list, and risk.
- Every system already gated by `companionUpdateDue` or `Bridge.every` is marked ALREADY THROTTLED, not re-proposed.
- No edits were made.
- No new module, scheduler, or cooldown store was proposed.

## ACCEPTANCE CRITERIA
1. Every event hook is inventoried, including compat and UI/render hooks.
2. Every per-frame system is classified and costed or code-proven.
3. Every cap recommendation states current rate, minimum safe Hz, cap unit, and bypass states.
4. No combat/input/safety/health/task/car/network system is recommended for a sub-tick cap.
5. Every shared scan is marked must-not-gate.
6. Every “no cap” decision is justified.
7. The 60 FPS case is stated to be unchanged by a 60 Hz cap; high-FPS savings are shown separately.
8. Time units are documented and not mixed.
9. Missing metrics are named with probes; no invented numbers.
10. The deliverable is one prioritized cap ladder, not a list of isolated patches.
11. The existing `companionUpdateDue` ladder is named and used as the baseline for every candidate.

## APPENDIX A — TRAPS TO VERIFY (do not assume)
1. `OnZombieUpdate` fires per zombie update, and its rate changes with activity; the event count cannot be capped, only the expensive body update inside it.
2. `OnPlayerUpdate` fires per player, not per frame; MP with multiple players multiplies it.
3. `OnTick` and `OnTickEvenPaused` are different; paused work still costs.
4. `OnPreUIDraw`/`OnPostRender` run per render; state work there is a per-frame cost.
5. `Bridge.time` units are 60/s; `Bridge.tick` is frames; `Bridge.dt` is per-tick 1/60-like units; `speechBusy` is real ms.
6. `BridgePerf.every` uses `Bridge.time`; `BridgePerf.age` is tier-aware. Only one `BridgePerf.every` call site exists (`BridgeBackup`, tag `backup`); the tier lever is `age`, not `every`.
7. `bodyAiDue` already has urgent bypasses; do not double-cap a system that is already urgent or already throttled.
8. Movement has no independent cap. Follow/step/pathToCharacter inherits the body cadence. Only `BridgeMove.sitFlagTick` (`sitCapNext`, gap 2) and the `BridgeRoute` path retry (`Bridge.every(10)`) are gated.
9. Magazine care and reload are urgent and ungated: `BridgeGunfight.tick` sets `busy = reloadStage ~= nil or magCareStage ~= nil` and skips the gap when busy. Ammo open (`ammoItem`) is the gated one, at gap 2 (30 Hz).
10. `maintenancePlant` and `showGunBar` are gated by `U.careUiDue()` at `K.CARE_UI_EVERY = 4` (15 Hz) during mag care; the reload path calls them from the urgent reload tick. They are stage-gated UI repeats, not per-update.
11. `groundTicks` uses `Bridge.dt`; caps must accumulate dt.
12. `hitRestore` (<=3), `hitClean` (3/20/60 with a 60-tick window), `hiddenSince` (>=90), `climbUntil` use tick windows; force per tick while active.
13. `BridgeMove.followPriorityHold` is a sprint-follow bypass; do not cap it without testing.
14. `BridgeScan.frame` is consumed only by `BridgeCallout`, `BridgeMoments`, `BridgeSocial`, and `BridgeAmbient`. No fight, aim, GunRules, heal, or menu consumer exists. The helper is itself cached (`maxAge` 30 tier-2 / 15 base). Do not gate the helper; the consumers are already cadence-gated.
15. `BridgeHorde.count` is shared by gunfight reserve, drive safety, callout, and social; must not gate the helper.
16. `BridgeSocial.zombiesNear` and `BridgeMoments.zombiesNear` are file-local and used only inside their own modules; they do not feed menus or health.
17. `watch/mood`, `BridgeTask.dangerNear`, `BridgeHeal.threatNear`, `scanAhead` are safety/must-run.
18. `BridgeTorch.renderFrame` is already throttled by `companionUpdateDue(BridgeTorch, "renderNext", gap)`. Report ALREADY THROTTLED; render stays per frame.
19. `BridgeShotFx` `M.tick` is already throttled by `companionUpdateDue(M, "tickNext", gap)`. Report ALREADY THROTTLED; only the render path is per frame.
20. `BridgeKills` is already 1 s; `BridgeFetch` only when pending; `BridgeShare` uses `Bridge.every(15)`; `BridgeAnimalsClient` uses `% 30`; `BridgeBreath` uses `Bridge.every(5)`.
21. `BridgeSkills` say/xp are event-driven; run is 1 s; UI ticks are active-only.
22. `BridgeNews`, `BridgeGiftTooltip`, `BridgeMeetMarker`, `BridgeRadial`, `BridgeHome`, `BridgeWorkSelect`, `BridgeEquip`, `BridgeMenu`, `BridgeProgress` are active-UI-only.
23. `BridgeQueue` only when jobs exist; `BridgeBackup` only when active; `corpseSweep` only for a 3x3 watch; `newLifeTick` cheap.
24. Server and client do not share Lua state; do not cap the server tick based on client data.
25. A 60 FPS cap does nothing at 60 FPS; measure at the high FPS where the cost appears.
26. `Bridge.companionUpdateDue` is the existing cap ladder. `gap` is 1, 1.2, 1.5, or 2 units from sandbox `CompanionUpdateRate` 1–4. A system already using it is not a new cap candidate.
27. `Bridge.zombieTicks` is the body-path clock. Gates expressed in `zombieTicks` are per body update, not per frame, and their wall-clock rate scales with `CompanionUpdateRate`.
28. `Bridge.zombieUpdateHandler` is the registered handler (`timedZombieUpdate`), not `Bridge.onZombieUpdate`. It adds `probeAdd` and a `probeFlush` call inside the per-zombie path, and it is registered twice (initial add, then `Remove` + `Add` on `OnGameStart`).
29. `Bridge.every` is a floor-crossing gate. When `Bridge.dt > 1` (below 60 FPS) it can skip a period; `companionUpdateDue` catches up instead. Any minimum-safe-Hz math must account for this.
30. `OnPlayerUpdate` has more than two handlers: `Bridge.onPlayerUpdate`, `clearCompanionOutline`, `BridgeTorch.renderFrame`, `BridgeSleep.onPlayerUpdate`, `BridgeBar` ensure, and `BridgeVoidRingCompat.M.tick`. Inventory all of them.

## APPENDIX B — CAP DECISION RULES
1. Cap the expensive function, not the event registration.
2. Use `Bridge.time` units: 1 = 60 Hz, 2 = 30 Hz, 4 = 15 Hz.
3. Use an elapsed-dt accumulator when a capped function consumes `Bridge.dt`.
4. Force every tick while a tick-window state is active (hit, ground, hidden, climb, combat, task).
5. Keep one gate per system; do not add a second scheduler. The existing gate is `Bridge.companionUpdateDue`; cite it as the owner.
6. A visual/UI system can be 30–60 Hz; a maintenance system can be 10–15 Hz; an idle AI can be 30–60 Hz.
7. Combat, aim, line-of-sight, weapon, car, health, task, input, network, and rendering are not cap candidates.
8. Shared scans are not cap candidates; cap the cosmetic consumer.
9. If a system is already throttled, report it as such and move on.
10. The final deliverable is a single ordered cap ladder with expected cumulative savings and a “do not cap” list.

Deliver the audit and the cap ladder only. No code, no edits, no fixes.
