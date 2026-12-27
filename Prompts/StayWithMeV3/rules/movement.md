# Movement, Follow, Climb, Door, Stairs, Reload, and Ammo-Care Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Single owner of the movement contract, engine behavior, invariants, and edit blacklist. Do not create a second movement manual. -->

### Current combat footwork and pose ownership

Note on source alignment: the current `BridgeMelee.tick`/`retreatTick` source does not implement `rankThreats`, `crowdPressure`, `groupBackpedal`, or `needRetreat`, and `retreatTick` passes `directThreat = t` (not `escapeAsGoal`/`escapeRadii`) to `BridgeFight.resolveStepGoal`. The detailed paragraph below is older than the current source; treat `rules/combat.md` and the Lua source as authoritative until this section is rewritten. Current route-exit escape behavior: `retreatTick` calls the shared file-local `pinProbe(body, t, gz, bK0)` to compute the 1.4-tile cardinal near blocked-direction set via `BridgeMove.lineClear` (E/W/S/N) and derives `confined` (near blocked on both axes) and the near components of `pinBlocked` (blocked cardinal components of the away-from-target vector) from it; outdoors (`bK0 == -1`) `pinProbeRaw` also probes 2.8 tiles along the dominant away-from-target axis (`|pax| >= |pay|` chooses X, else Y), while indoors (`bK0 ~= -1`) single-axis near blocks are retained in `blocked`/`pinBlocked` and a 3.4-tile probe runs along the complementary axis to the near wall (X for N/S, Y for E/W, sign from the away vector); both fold a blocked result into `blocked`/`pinBlocked`, while `confined` stays near-only two-axis; `pinBlocked` is the wall-pin detector, and `retreatTick(..., pinOnly)` returns false before any action when `pinOnly` is set and neither `confined` nor `pinBlocked` applies. `BridgeMelee.tick` calls that same `pinOnly` entry before close-range shove/attack selection while `underAttack`, `targetAttackState`, or `pressing`; the duplicate pin probes that used to live in `tick` are removed, and `tick` uses `pinProbe` only for the trace-only transition-guarded `melee.pin_gate` diagnostic. The route-exit candidate search lives in the single `clearRetreatPoint(..., opts)` scorer (normal retreat probes/angles, and `opts.routeExit` 8 directions × `ROUTE_EXIT_RADII` 1.4/2.1/3.0/4.0 plus indoor-only `ROUTE_EXIT_INDOOR_EXTRA = 5.0` when no standard candidate passes, with `fitPin`, away-direction clearance, terrain `BridgeMove.lineClear` path at 0.35/0.65, destination `minE >= STAND_ATTACK_REACH` when `pinBlocked` else 1.5, a standing-zombie forward-cone count `frontN` from `getForwardDirectionX/Y` (range 3.8, dot 0.5), `openN >= 3`, and score `min(minE,3.2)*2.2 + openN*0.30 + crowdGain*0.60 + redGain*0.35 + rad*0.25 - frontN*4.0`); the `fitPin`, away-direction, and `openN` probes start from the candidate point (`BridgeMove.pointAt(cx, cy, bz)`), not from `body`; the old separate loop in `retreatTick` is gone. When a goal is found it sets `BridgeRoute.state.detour` and `stepWhy = "route_forward"`; the route-forward branch moves with `BridgeMove.goStraight(..., run=true, footClear, false, true)` (`forceStraight=true` bypasses the `F.pathUntil` hold so a prior approach stall cannot downgrade the pin-escape run; Run, with a Walk `goToward` fallback), outdoor (`bK0 == -1`) commits clear the stale `melee` pose token with `clearOwnedPose(body, true)` and pre-face the goal via `BridgeMove.pivotToward(body, gx, gy, 360)` when `BridgeMove.facingOff` is nil or over 30 degrees, the detour continuation checks terrain `BridgeMove.lineClear` at 0.35/0.65 and logs `route exit replan ... rd=... why=... stepWhy=...`, the `d > maxGap` guard is bypassed while that detour is live (`M.phase == "retreat_move"`, active `BridgeRoute.state.detour`), and `BridgeMelee.tick` continues it through `retreatTick` before close-range shove/attack selection while `routeKeep` is true. Chained escapes are capped by `M.pinEscapeHeld`/`M.pinEscapeFollow`/`M.pinEscapeAllow`: one immediate follow-up scan is allowed on detour arrival/abort while still pinned (outdoor non-confined arrival only when `S.crowded == true` or `d <= 1.6`; indoor keeps `(pinEscapeFollow or 0) < 1` unless still single-axis pinned, where `bK0 ~= -1 and not confined and pinBlocked ~= nil` sets `allowFollow=false`), the episode clears whenever `pinBlocked == nil and not confined and not detActive` (no crowd requirement), re-arms edge-triggered on entry into a new `confined` corner via `M.pinConfinedPrev`, and resets in `resetCombat`/`suspend`/fresh target. The indoor `d > maxGap` early return is bypassed for pinned/pressed bodies (`pinFar`), and the ordinary non-route melee retreat step passes `forceStraight=true` to `BridgeMove.goStraight` so a `follow stuck`/`F.pathUntil` hold cannot fall through to a zero-displacement `goToward` same-tile path. Pin/route diagnostics: `melee.pin`, `melee.pin_scan`, and `melee.route_exit` trace events plus transition-only `pin state` and `route exit none`/`replan`/`run fail` logs; `route exit start` includes `front=` and `safe=`; `melee.pin_scan` carries per-candidate `rows` (`dir:rad point|leash` or stage/metrics `fit`/`away`/`path`/`min`/`open`/`cand`), and `melee.pin_gate` records `blocked`/`confined`/`pin`/`d`/`approachGate`/`gate=far|close`/`pressN`/`phase`/`stepWhy` on transition. Fence escape in `retreatTick` uses `BridgeFight.stepWhy = "escape"`/step goal fields plus `M.escapePathAt/X/Y` (not the flee `M.fleeGoal*`/`M.fleePath*`/`M.fleeFails` fields); the `tick` fence-continuation block keys on `stepWhy == "escape"` and clears the step record with `BridgeFight.clearStepRecord()`.

Combat targeting, pose arbitration, and melee policy are owned by `rules/combat.md`; this section owns the `FOOT` executor, step lifecycle, backstep, and flee motion. `FOOT` is the file-local helper/constant table in `BridgeFight.lua`. `BridgeFight` owns the combat-pose token arbiter (`aim`, `melee`, `melee_step`, `gun_step`); `stepBump` is a pose-derived mirror, not an independent pose owner. Step fields live directly on `BridgeFight` (`state`, `info`, `stepOwner`, `stepBump`, `stepGoalX/Y/Z`, `stepTarget`, `stepWhy`, `stepThreatX/Y`, `stepStart`, `stepUntil`, `stepReadyAt`, `stepStallAt`, `stepLastCrowdDist`, `stepScan`/`stepScanBody`/`stepScanAt`). They are written by `FOOT.footStart`/`footTick`/`footEnd`, `BridgeMelee.retreatTick`, `BridgeFight.clearStepRecord`/handoff/reset paths, and pose cleanup. `BridgeFight.setCombatPose`/`clearCombatPose`/`resetCombatPose` own body pose writes; `BridgeMelee.publishFacade` copies only `state`, `target`, `info`, `targetInfo`, `swingLen`, `gunShoveSwing`, `flee`, and `lastSwingAt` to `BridgeFight` (no `publishMirror`/`MIRROR_KEYS`). `BridgeMelee.update` builds `combatSnapshot(body, red)` when `FLEE.ON` and not `mode.passive`; `BridgeFight.update` delegates to `BridgeMelee.update`. `BridgeMelee` owns `validTarget`, blacklist, `pickTarget`, `retreatTick`, `startAttack`, swing/flee state, and XP awards; `BridgeFight` owns weapon facts, hit/shove execution, pose/FOOT helpers, and snapshot facts. `BridgeAim.step` does not write `BridgeFight.approachStart` or `approachStuck`; approach fields belong to `BridgeMelee.s.pub`.

### Existing Movement, Follow, Reload, Magazine Care, and Ammo Care Systems

These systems already exist. Do not create a new follow system, movement module, player-motion tracker, second sprint/leash or reload/mag-care state machine.

Navigation decisions belong to `BridgeRoute`: `step` is the per-tick entry; `request`/`state`/`reset` own route state; `resolve`/`standFor` the destination; `followPolicy`/`followPath` follow; `jobPolicy`/`jobPath` task walks; `progress`/`stall`/`detour`/`openingWay`/`shouldCross`/`setGapWay`/`passInstead` route mechanics. `BridgeMove` keeps only executors and predicates; `BridgeTask.walkTo` is a facade over `BridgeRoute.request`/`step`.

#### Existing implementation

- `BridgeMove.followTarget` remains a target producer called by `BridgeRoute.followPolicy`. Follow state is `BridgeMove.follow`; follow mode is `Bridge.follow` / `Bridge.mode == "follow"`.
- Player movement is sampled by `BridgeRoute.step` into `redStep`, `redSpeed`, `redMoving`; `BridgeWeapon.redWalking` decides "player is walking" via `BridgeMove.redMoving` and `red:isPlayerMoving()`. `BridgeMove.forcedWalk` controls forced walk/run speed during weapon work.
- `BridgeRoute.step` order: `jobPolicy` and its early return, then `BridgeMove.climbStep`, `BridgeMove.crossStep`, `BridgeMove.doorStep`, `BridgeAim.step`, `BridgeMove.openAhead`, `BridgeRoute.seatStep`, `BridgeRoute.asideStep`, the tall-edge `shouldCross` block, then `followPolicy`/`followPath` (follow) or `jobPath` (non-follow). Aim runs after traversal; `jobPolicy` before it. `step` is a no-op twice in one tick: returns cached `lastStatus` when `stepTick == Bridge.tick`.
- `BridgeMove.followPriority` engages on `red:isSprinting()` or `BridgeMove.redSpeed >= FOLLOW_SPRINT_RATE` (0.08), after `FOLLOW_SPRINT_HOLD`; releases on a committed shot, `BridgeFight.state == "swing"`, `not sprinting and d <= FOLLOW_STOP + 0.5`, or `not Bridge.follow`/`Bridge.mode ~= "follow"`. Swing and shot return false without clearing `followPriorityHold`. `BridgeGunfight.followHold` is set only by `BridgeGunfight.releaseForFollow`, cleared by `endFollowHold`; `followPriority` never sets it; `BridgeFight` has no `followHold` field.
- `BridgeBodyAI` calls `BridgeFight.update` before `BridgeRoute.step`. While `followPriority` is true it calls `BridgeFight.releaseForFollow` and `BridgeGunfight.followTick` instead, so `BridgeGunfight.update` never runs during the hold (hard rule 4 preemption).
- `BridgeGunfight.followTick` is advance-only: it advances already-running `reloadStage`, `ammoItem`, or `magCareStage`; otherwise returns false. `BridgeGunfight.releaseForFollow` resets gun/standoff state and calls `BridgeMove.stopPath` only on hold entry; `BridgeFight.releaseForFollow` uses the same entry guard (rule 14).
- Wall/fence crossing is `BridgeMove.crossStep` + `BridgeMove.climbStep`. `crossStep` refuses unless `BridgeMove.pathing` or `BridgeMove.steering` is set, or a task is active. The follow tall-edge block in `BridgeRoute.step` sets `goal`, `forceCross`, `pathing`, `climbUntil` for the wall just crossed; those flags must survive to the next tick for `crossStep`.
- `GF._.climbTick` in `BridgeGunfightTarget.lua` sets `state = "climb"` during a gun-owned climb and `state = "idle"` when the climb hold expires and `climbOwner` is cleared.
- `GF._.magazineCare`/`GF._.advanceMagCare` in `BridgeGunfightReload.lua` exist; `magCareStage` skip-plant checks and `GF._.magCareBegin(..., reloadFleeMoving or standoffMoving)` exist. `GF._.magCareBegin` clears both hands and puts the magazine in the secondary; `GF._.magCareEnd` restores saved hands; starting care while the gun is drawn removes it for the duration.
- `GF._.startAmmoOpen`/`GF._.ammoOpenTick` in `BridgeGunfightFire.lua` and `GF._.startReload`/`GF._.reloadTick` in `BridgeGunfightReload.lua` exist; reload skips planting while a moving-reload state is active. `reloadFleeMoving` and `standoffMoving` are the existing moving-reload flags. `BridgeGunfight.update` (core) returns false during magazine care so the existing `BridgeRoute.step` follow path runs.
- Reload threat handling lives in `BridgeGunfight.update`'s reload and `ammoItem` branches: `GF._.cancelReload(body, "player far")` against `mode.leash`, and `GF._.cancelReload(body, "melee threat")` when `GF._.meleeThreat(body)` is non-nil, then existing stow and melee stance. `GF._.meleeThreat` uses `BridgeGunRules.MIN_RANGE` (3); traversals/teleports also interrupt reloads.
- Targeting bands are computed inside local `pickTarget` in `BridgeMelee.lua` (`mode.engageSelf`/`engageRed` scaled by `BridgeFight.nightRange`, `BridgeMeet.selfDefense` setting `engageSelf = 8.0`, `BridgeFight.guardOnly`); there is no `BridgeFight.context`. Snapshot entries carry `targetable`/`threatScore` facts used by selection and scoring. Cadence/scoring is owned by `rules\combat.md`. No other module may decide whether she targets while a reload stage is running.
- `GF._.magazineCare` threat gates in `BridgeGunfightReload.lua`: `BridgeFight.target ~= nil`, `BridgeFight.state == "swing"`, `reloadStage ~= nil or state ~= "idle"`, `BridgeTask.active`, `transferHoldsReload`. During a follow hold `BridgeFight.update` is not called, so `BridgeFight.target` is nil there.
- `BridgeFastForward` owns fast-forward near her: `tick` on `Events.OnTickEvenPaused`, `unsafe` (nil = safe), `flagged` (engaged), `setFlag`/`clear`, `fastForward(speed)` (`speed >= 2` or `getTrueMultiplier() > 1.01`). `setFlag` (only enabler near her) also drives `fastForwardTick` and reload/mag/ammo care. `BridgeMove.followDebug` logs follow state and `magCareStage`.
- `GF._.meleeReady`, `GF._.reloadFleeNeeded`, and `GF._.noMeleeFree` in `BridgeGunfightFire.lua`: `meleeReady` answers from `BridgeWeapon.bestOwn`, scanning containers only via `BridgeInventoryScan.items(body, { maxDepth = mainOnly and 0 or 2 })`, memoized for the tick. `reloadFleeNeeded` requires `noMeleeFree()`, `rounds <= 0`, `hasPrepAmmo(body)`; `noMeleeFree` is `gunMelee ~= true and ammoReserve == "free"`.
- The task walk owner is `BridgeRoute.jobPolicy` with `BridgeRoute.progress`/`stall`; destination state is `BridgeRoute.state` (**Task walk destination state**).

#### Read order for a task-walk symptom

`BridgeTask.kinds.<kind>.update` (in `client/work/tasks/BridgeTask<Kind>.lua`) → `BridgeTask.walkTo` (in `BridgeTask.lua`) → `BridgeRoute.request` → `BridgeRoute.step` → `BridgeRoute.jobPolicy` → `BridgeRoute.jobPath` → `BridgeRoute.openingWay` → `BridgeDoors.findOpening`/`canOpen`. Read all eight; the job kind is the entry point, not the symptom file.

#### Follow, door, and movement answer contract

For any follow, door, or movement behavior question, read owning function, call sites, runtime flags/defaults before answering; never answer from rules file, single guard, or memory. Trace caller, flags true/false, default option, user-visible effect. Yes/no starts yes/no naming function and exact condition. If user reports observed behavior contradicting the reading, treat it as correct and answer from the owning function in context; if a fact is missing, state uncertainty and ask one targeted question. Re-open that function at most once on explicit re-audit request or observed contradiction (**Retraction Rule**). Do not argue, blame backups, or invent explanations. If code and observation still conflict, state the exact code fact in one line and ask one targeted question (e.g., which option is enabled); do not repeat the claim. Edits follow the **Execution Order** in `rules/edit-gate.md`; plan authoring or a plan audit follows `rules/plan-audit.md`. At answer-only cap, deliver with `Unchecked:` (Part 0).

#### Movement output contract (Mode A/B/C)

**Movement/follow gate.** Applies only to symptoms of follow, trail following, window/fence crossing, climb, stairs, detour, path-away, stuck recovery, or steering. A `BridgeTask.kinds.*` job using `BridgeRoute.request`/`step`/`jobPolicy`/`jobPath` as walk facade is a job diagnosis, not movement: name the kind first (`pryDoor` in `BridgeTaskPryDoor.lua`, `openDoors` in `BridgeTaskOpenings.lua`, `fillWater` in `BridgeTaskFillWater.lua`, `lootArea` in `BridgeTaskLootArea.lua`); only if it survives without the kind is it movement. Any movement report is **Answer-only**, even with "fix this." A movement/follow fix request is **Plan/design** → Movement Change Request; only explicit approval of it authorizes edit.

The required output contract for movement/follow is:

- **Mode A — Movement Diagnosis (default).** Symptom, exact log frames, owner map for target/trail/window/detour/stuck per **Existing implementation** (`BridgeMove` executors named separately), old-vs-current baseline function diff, competing rules fighting, options. No edits, no edit plan, no new helper.
- **Mode B — Movement Change Request (required before any edit).** Named baseline backup/commit named by the user (never an unnamed archive; core **Stay With Me Target Ownership** item 7), exact function, the one owner/policy changed, the competing rule deleted, "new helper: none" or reject, test matrix, rollback plan. When the current message approves an existing Change Request, execute it without reproducing the card before editing.
- **Mode C — Movement Result (after the edit).** One owner changed, old rule deleted, baseline diff, test matrix results, revert if any row fails.

Hard refusals: no named baseline; no baseline diff; more than one owner/policy; any new helper, function, flag, or state; competing rule not deleted; second change before first PASS; unapproved Change Request.

#### Other movement owners

- `BridgeDoors.lua` (`client/movement/`) is the door/window owner: `findOpening`, `findInteriorPortal`, `enclosureKey`, `buildingOf`, `canReach`, `canClimbAcross`, `isClimbable`, `usableWindow`, `canOpen`, `hasKey`, `unlock`, `standNear`; `BridgeRoute.openingWay` wraps it.
- `BridgeLadder.lua` (`client/movement/`) is the ladder-follow owner: `tryFollowClimb`, `kind.available`/`missing`/`update`/`leave`, `findRoute`, `beginSegment`, `climbSegment`, `cleanupSegment`; driven from `BridgeSpawn` and `BridgeTask.walkLadder`.
- Seat/sit: `BridgeRoute.seatStep`/`seatAside`, `BridgeMove.seatZones`, `sitDownNear`, `findChair`, `seatSpot`, `sitFlagTick`/`sitFlagOff`, `staySitTick`, `sendSit`, `BridgeSeatPuppet`.
- Push/aside/narrow: `BridgeMove.passThrough`, `pushCheck`, `passTick`, `addTrail`, `trailPoint`, `onHisPath`, `stepAside`, `throughNarrow`, `inDoorway`, `doorwayCell`.
- Aim: `BridgeAim.refresh`, `BridgeAim.step`, `BridgeAim.inCone`, `BridgeAim.zone`.
- Gate inputs not documented elsewhere: `BridgeMove.steerMode` (followPolicy only runs when true), `BridgeMove.forceCross` (switches `shouldCross` from trail-cross to cost comparison), `BridgeMove.noClimb` (short-circuits `crossStep` and `handleObstacle`), `BridgeInventory.transferPending` (blocks `followPolicy`/`followGoal`).
- `BridgeWindow.lua` is the companion UI, not traversal; window crossing lives in `BridgeDoors` + `BridgeMove.beginWindow`/`toggleWindow`/`glassStep`/`crossStep`.

#### Combat footwork, backstep, and flee

Four independent systems produce backward motion. Combat poses share the token arbiter in `BridgeFight` (`aim`, `melee`, `melee_step`, `gun_step`; full contract in `rules\combat.md`), while follow backstep remains a `BridgeMove` bump (`FollowWalkBwd`) preserved by pose reset because it is not a combat-pose bump. Gun standoff trigger/band policy is owned by `rules\guns.md`; this section owns the `FOOT` executor, escape/flee motion, follow backstep, and combat swing backstep. Branch arbitration is in `rules\combat.md`.

| System | Trigger | Owner | Motion |
|---|---|---|---|
| Gun backstep | enemy inside the gun retreat band | `BridgeGunfightTarget.lua` `GF._.standoffTick` → `BridgeFight.footStepGun` → `FOOT.footStart`/`footTick` (`gun_step` token) | `BridgeMove.goStraight` to a straight-line goal |
| Melee backstep | target inside safe standoff gap, or crowd/danger pressure while recovering | `BridgeMelee.update` → `BridgeMelee.tick` → `BridgeMelee.retreatTick` (`melee_step` token) | `BridgeMove.goStraight` to a straight-line goal (`NA_Backstep1H`/`2H`, SpeedScale 0.80) |
| Follow backstep | player walks/runs into her while following | `BridgeRoute.followPolicy` → `BridgeMove.backStart`/`backTick`/`backEnd` | `BridgeMove.goStraight` along the player's push direction |
| Combat swing backstep | target attacking, `M.swingWasBwd`, or crowd pressure during an active swing | `BridgeMelee.swingTick` → local `swingBackStep` (reasserts the `melee` token; no new pose token) | `BridgeMove.goStraight` away from the target (`backwards=true`, `BridgeFight.footClear` 0.9/0.45 probe) |

**FOOT step lifecycle.** `FOOT.footStart` sets state to `"step"` through `setFightState` → `BridgeMelee.publishFacade({ state = "step" })`, sets `stepOwner = "gun"`, applies the pose through `BridgeFight.setCombatPose(body, "gun_step", bump, true)` (which updates the `stepBump` mirror), and writes straight-line `stepGoalX/Y/Z`, `stepTarget`, `stepStart`, `stepUntil = time + FOOT.STEP_MAX` (72), threat coordinates (`stepThreatX/Y`), `stepLastCrowdDist`, `stepScan`/`stepScanBody`/`stepScanAt`, and `info` via `publishFacade` (`step <how> <len>`). `FOOT.footTick` validates target, leash, optional gun `stopAt`, goal, arrival (`FOOT.ARRIVE` 0.35), timeout, then calls `BridgeMove.goStraight(..., FOOT.footClear)`; failure calls `FOOT.footFinish` → `FOOT.footEnd` (`blocked`). On success it reasserts `setCombatPose(body, "gun_step", stepBump, true)` instead of writing body pose APIs directly, faces the threat (`faceLocationF`), and sets `BridgeMove.walkType = "Walk"`. `FOOT.footFinish` checks crowd-distance gain (`FOOT.GAIN`) and stall before calling `FOOT.footEnd`. `FOOT.footEnd` clears the `gun_step` token via `BridgeFight.clearCombatPose`; only when `stepOwner ~= "melee"` does it clear the step record, set state to `"idle"` when needed, and set `stepReadyAt = time + FOOT.COOLDOWN` (15). `BridgeMelee.update` calls `FOOT.footEnd` when `stepOwner == "gun"` and `stepBump ~= nil` while `state ~= "step"` or `FOOTWORK_ON ~= true`. `BridgeFight.footStepGun`/`BridgeFight.endGunStep` are the gun-facing step wrappers. `FOOT.gunActive` and `BridgeFight.gunStepActive` do not exist; gun code reads `BridgeFight.stepOwner`/`stepBump` directly.

**Melee backstep (`BridgeMelee.tick` → `retreatTick`).** `FOOT.footStart`/`footTick` are gun-only (`opts.gun == true`); melee backstep is owned by `BridgeMelee`. `BridgeMelee.reachContext(range, selfDef)` returns a table: `standoff = min(r + 0.25, max(1.5, r - 0.05))`, `retreatGap = min(standoff, max(max(CRAWLER_ATTACK_REACH + 0.05, STAND_ATTACK_REACH + 0.35), standoff - 0.05))` (both floor arms equal 1.35), `gateGap = max(CRAWLER_DAMAGE_REACH, r + 0.25)` (1.5 vs `r + 0.25`), `personal` 1.5 (+0.4 selfDef), `alert` 2.6 (+1.0 selfDef), `shoveTrigger` 0.75, `shoveCrowdRange` 1.3, `attackGap` 0.1, and `approachStop` 0.35. In `tick`, retreat pressure is computed from `shoveBlocked`, `presserNear`, `crowdPressure`, `defend`, `groupBackpedal`, `tooClose`, and `needRetreat`: `tooClose = (not targetDowned) and d < ctx.retreatGap`; `needRetreat = tooClose or ((crowded or dangerNear or group >= 2) and (not ready or shoveBlocked or targetDowned))`; `groupBackpedal` forces retreat; `defend` retreats before the normal attack check. `want = clamp(standoff - d + 0.15, 0.4, 1.0)`. `retreatTick` selects the threat with `BridgeMelee.rankThreats(S, body, t, max(range + 1.0, ctx.alert))` (not `S.threats`/`pickRetreatThreat`), calls `BridgeFight.resolveStepGoal(body, red, rthreat, mode, S, { escapeAsGoal = true, escapeRadii = { want, max(0.4, want * 0.6) }, step = want, gateThreat = rthreat, maxGap = ctx.gateGap, fallbackT = rthreat, sideRef = rthreat, outRadius = want, outFit = ... })`; `gateToGap` is local in `BridgeFight.lua`, not `BridgeMelee.lua`. `retreatTick` calls `BridgeMove.goStraight` (`backwards=true`, `footClear`), applies the backstep pose with `BridgeFight.setCombatPose(body, "melee_step", bump, true)`, writes `BridgeFight.stepOwner = "melee"` and the step fields directly, publishes `state = "step"`/`info` through `publishFacade`, and sets phase `retreat_move`. `BridgeMelee.ownsMove()` returns true during swing or while the `melee_step` pose token exists; `ownsBump()` has the same condition, so `BridgeBodyAI` skips `BridgeRoute.step` while Melee owns the move.

**Combat swing backstep (`BridgeMelee.swingTick` → local `swingBackStep`).** This is not a `FOOT` executor; `FOOT_SWING_BACK`, `swingBack`, `swingDrift`, `FOOT.SWING_DRIFT`, and `BWD_NUDGE` still do not exist. `swingTick` computes `pressuredNow = targetAttackingNow or M.swingWasBwd or (S ~= nil and (S.crowded == true or ((S.pressN or 0) >= 2 and (S.n or 0) >= 2)))` and `backStepActive = pressuredNow and not P.floorSwing and P.anim ~= "NA_ShoveBwd" and t ~= nil`. While active and `BumpAnimFinished` is false, `swingBackStep` builds the away vector `body - target` (falling back to normalized `S.pushX/Y` when distance `< 0.001`), probes `BridgeFight.footClear` at 0.9 then 0.45, calls `BridgeMove.goStraight(body, gx, gy, bz, false, clearFn, true)` (`backwards=true`), and sets `BridgeMove.walkType = "Walk"`; `swingTick` then reasserts `BridgeFight.setCombatPose(body, "melee", P.anim, false)` and increments `M.swingMoveTicks`. `beginSwing` sets `M.swingWasBwd = opts.swingWasBwd == true` (true for `NA_Attack*Bwd` and `NA_ShoveBwd`); `resetCombat` clears it; `swingTick` records `M.bwdLearned` from end displacement and logs `swing end <anim> dx/dy/dist bump hit`; trace `melee.swing_end` carries `wasBwd` and `moveTicks`. Once `BumpAnimFinished` (`animFinished`) is true, `swingTick` skips the scripted backstep and pose reassertion, and ends a `backStepActive` swing at clip completion when `P.hit` is already true (`age >= swingLen or (backStepActive and animFinished and P.hit)`), preventing the backward swing from freezing on its final pose. `NA_ShoveBwd` is excluded because its clip root motion already provides backward displacement (`rules\combat.md`); `NA_Attack*Bwd` keeps scripted `swingBackStep` plus clip root motion. `swingMoveTicks` resets in `beginSwing` and on swing end.

**Follow backstep (`BridgeRoute.followPolicy` → `BridgeMove`).** `pushing` is `red:isPlayerMoving()` (or `redGoes`, using `redVx/redVy`); direction is `BridgeMove.pushDir(red)`; `coming` is the player's velocity toward her divided by speed×distance `> COMING_COS` (0.5). `backOk` requires `Bridge.backEnabled ~= false`, `backCalm` (`BridgeFight.state` nil/`"idle"` and `BridgeGunfight.state` nil/`"idle"`), `F.passing ~= true`, same floor (`|z diff| < 0.5`), `time >= F.backQuiet`, `F.pathUntil` nil/elapsed, and `BridgeMove.cross`, `F.cross`, `Bridge.pose` all nil. An active `F.asideTo` is handled first; otherwise backstep starts when `backOk`, `pushing and coming`, `pursuingKind(kind)`, `d <= ASIDE.AHEAD + ASIDE.PATH` (1.55), and `onRunLine` (running) or `onHisPath` (walking) is non-nil. `pursuingKind` strips a `-narrow` suffix and accepts `player`, `rope`, `trail`, `stuck-path`, or `path*`. An active `F.back` ends when `not backOk or not (pushing and coming)`, calling `backEnd(body, F, backOk and "player stopped" or "busy", d)`.

`BACK = { step = 1.2, leash = 2.5, max = 120, quiet = 12, stall = 20, gain = 0.05, bump = "FollowWalkBwd" }`. `BridgeMove.backGoal` tries lengths `BACK.step × {1, 0.6, 0.35}` along the normalized push direction, accepting a point when the new player distance is `>= d + 0.2*len`, `<= BACK.leash`, and `BridgeMove.backClear` passes. `backStart` refuses when `F.asideTo ~= nil` or no goal; it creates `F.back`, resets `F.backFlips`, clears `F.pushSeen`/`F.pushSince`, calls `BridgeCallout.bumpAside()`, and logs `follow back: d ...` when verbose. `backTick` checks every 4 ticks whether `d < lastD + BACK.gain` (adds 4 to `stall`; any gain resets it), ends on `d >= BACK.leash` (`leash`), `stall >= BACK.stall` (`stall`), or elapsed `BACK.max` (`timeout`), re-reads `pushDir` and counts reversals in `F.backFlips`, recomputes `backGoal` (`blocked` on nil), runs `goStraight(..., backClear)` (`no move` on failure), then sets `FollowWalkBwd`, `setAnimatingBackwards(true)`, faces the player, `BridgeMove.backActive = true`, `walkType = "Walk"`, `moving = true`, `F.kind = "back"`, `F.s = 1.0`, `F.want = 0`, `pathResult = "follow-back"`, and traces; logs `follow back: d ...` every 15 ticks when verbose. `backEnd` clears the bump if it is `FollowWalkBwd`, clears backwards unless `BridgeFight.state == "step"` and `BridgeFight.stepBump ~= nil`, clears `backActive`/`F.back`, sets `F.backQuiet = time + 12`, `moving = false`, and logs `follow back end: <why>, d ..., N flips`.

**Fallback chain.** With no active backstep (and after it ends): (1) an active `F.asideTo` runs `stepAside`; (2) a running player on `onRunLine` can trigger a side step (`ASIDE.STEP` 0.5, `ASIDE.MAX` 45); (3) a player climbing the barrier can trigger a cleared-tile aside; (4) sustained push for `ASIDE.PUSH` (10) ticks triggers `stepAside`, then `passThrough`; `PUSH_GRACE` is 12. `BridgeMove.runGuard` (called from `BridgeBodyAI`, not `followPolicy`) calls `passThrough` when the running player is about to collide. `ASIDE = { AHEAD = 1.0, PUSH = 10, PATH = 0.55, STEP = 0.5, MAX = 45, QUIET = 45 }` and `COMING_COS = 0.5` are defined in `BridgeRoute.lua`; `ASIDE` is mirrored in `BridgeMove.lua`.

**FOOT execution details.** Constants: `CROWD 3.5`, `STAND_SCAN 7.0`, `PRESS 1.2`, `AROUND 2.2`, `NEAR 1.1`, `REACH 0.3`, `GAP 0.75`, `STEP 1.2`, `OUT 2.0`, `GAIN 0.15`, `COOLDOWN 15`, `STEP_MAX 72`, `STALL 30`, `ARRIVE 0.35`. `FOOT.footBodyClear`/`FOOT.footClear` requires a clear line and a free destination square, no vehicle/stairs, and no other mover within `GAP`. `footCandidate` tries lengths `1.0`, `0.6`, and `0.35 × want` within the leash; `footStart` (gun-only) requires not swinging, `time >= stepReadyAt`, a valid live target, `S.standD <= gunScanRadius`, and `tooClose` (`d < opts.floor`), `crowded` (`otherNear >= 1` or `nearN >= 1 and pressN >= 2`), or `crowdDanger`. Step length comes from the deficit × scale clamped to `stepMin..stepMax`, limited by `ceiling`; direction tries `push` → `side` → 8-direction `out` using `pushX/pushY` or `escapePoint`. `footFinish` checks crowd-distance gain (`FOOT.GAIN`) and updates the stall timestamp before ending the step; `BridgeFight.clearStepRecord` and pose `clearCombatPose`/`resetCombatPose` clear the state; there is no `footReset` or `escapeReset` function. `escapePoint(body, red, S, mode, radii, leash)` scores 8 directions × radii, requires `footClear` and leash, and prefers farther from the crowd center with the push-direction dot product.

**Flee (`BridgeMelee.fleeStart`/`fleeTick`/`fleeEnd` + `BridgeFight.fleeTick`).** The flee state machine is owned by `BridgeMelee`; `BridgeMelee.update` enters flee from the snapshot sector/press gates (`FLEE.ON`, not passive, not `gunShoveSwing`/`reloadFlee`, `time >= fleeUntil`, and either panic or sector count ≥ `FLEE.ENTER_SECTORS` + `pressN >= ENTER_PRESS`; gun mode uses `FLEE.GUN_ENTER_SECTORS` with `FLEE.GUN_SECTOR_R`). `fleeStart` interrupts the gun assignment, hands off Melee, calls `BridgeFight.footEnd`/`BridgeMove.stopPath`, clears aim, publishes `flee = true`, resets flee counters, clears `HIT_VAR`, returns to `ZombieIdleState`, and breaks off with a callout. `BridgeMelee.fleeTick` owns exit and stuck detection: exit only when `panicHold == false` (`gunMode` and `g2 >= 2` and `pressN >= 2`), sector threats ≤ `EXIT_SECTORS` 3, and `nearN < EXIT_NEAR` 3 for `CLEAR_TICKS` 22; then `fleeEnd` clears `flee`/state, sets `fleeUntil = time + LOCKOUT` (60), stops the path, sets Walk, and resets gun aim if assigned. Moving < 0.4 over `STUCK` 30 ticks increments `fleeFails` and clears the goal; `fleeFails >= MAX_FAILS × 2` ends flee with `"stuck"`. Goal selection and motion are `BridgeFight.fleeTick` (`FOOT.fleeTick`): the player when forced (`fleeFails >= MAX_FAILS`) or within `leash × LEASH_MULT` (1.5) and safe (`S.cx == nil` or radial distance `rd > 2.0 and rd <= bd`), otherwise an `escapePoint` burst between `BURST_MIN + 1` and `BURST_MAX` (3..4), falling back to an 8-direction burst, capped at `BURST_MAX`, replanning every `FLEE.REPLAN` (20); move with `goStraight` Run when the straight line is clear, otherwise `goToward` Walk. `BridgeFight.escapePoint` is the exported scorer; there is no `escapeReset` function. `watchCrawlers` is debug-only in `BridgeMelee`.

**Indoor flee gate and committed indoor exit selection (`BridgeMelee.update`/`tick`/`retreatTick`).** `BridgeMelee.update` skips the outdoor `fleeStart` entry when the body square's `BridgeDoors.enclosureKey` is not `-1`; outdoor flee entry/tick are unchanged. Inside a building, `retreatTick`'s building-exit block (and the `T == nil` early indoor hook in `tick` using the nearest snapshot danger enemy) calls local `indoorDiag.goalFor`, which ranks usable exterior `door` openings (excluding kitchen-room doors) by distance from the snapshot threat center and body, rejecting doors with `towardDot > 0.25` (toward the threat). It stores the committed goal in `M.exitGoal` (`kind="exit"` or `"kitchen"`, key, x/y/z, bld, reason) and drives the existing `BridgeRoute.openingWay`/`goStraight` step flow with `how="exit"` or `how="kitchen"`; a back-door rejection (`toward_threat`/`not_clear`) triggers a one-shot `indoorDiag.fallbackKitchen` goal (room name containing `kitchen`, chosen standable square balancing threat distance and room center) and must not re-evaluate per tick. The goal is cleared in `BridgeMelee.suspend` (except `reason="drawing"`, which preserves an in-progress exit) and in `resetCombat` only for `trial stage`/`reset`. While `M.exitGoal ~= nil` or `bK0 ~= -1` (indoor/exit mode), `retreatTick` skips `tryFenceEscape` and the pin `route-exit` candidate search, and `tick`'s far early fence-escape hook is skipped; their outdoor paths are unchanged. Indoor cornered and last-resort exit rules: `pinProbeRaw` runs the 1.4-tile `BridgeMove.lineClear` probes indoors too, retains single-axis near blocks in `blocked`/`pinBlocked`, and adds a 3.4-tile complementary-axis probe (X for a near N/S block, Y for near E/W, sign from the away vector), while `confined` remains near-only two-axis (`(E or W) and (S or N)`). The building-exit block runs when `M.exitGoal ~= nil` or when `(S.n >= 2) and (confined or pinBlocked ~= nil) and (pressN >= 1 or nearN >= 1 or crowded) and (M.threat ~= nil or M.pub.target ~= nil)`, so an indoor exit is committed only after a target is engaged and the body is cornered/pressed. `indoorDiag.goalFor(..., cornered)` with `cornered=true` restricts selection to same-room doors within 3.5 tiles, allows `towardDot > 0.25` when `dThreat >= 2.5`, tags `reason="corner_door_close"`/`cornerClose=true`, computes exterior `standX`/`standY` beyond the outside cell (1.5/2.0/2.5/3.0/1.0), and returns nil instead of kitchen fallback when none fits. `how="exit"`/`"kitchen"` movement in `retreatTick` uses forward Run `goStraight` with `footClear` (Walk fallback, `forceStraight=true`) instead of backward `melee_step`, advances `BridgeMove.doorStep` while `doorAct` is active, and faces the exit goal. `towardThreat` is skipped for `cornerClose` goals; other exit goals compare the outside cell (`goalE.x/y`) and skip `retreatClear` while a usable door goal is open. A reached corner-close exit drives to `standX`/`standY` outside (`standDone`, 60-tick timeout) through `retreatTick`/`approachTick` (`exitStand`/`exitCommit`) and the tick close-range `exitPush`; `M.exitGoal` survives `suspend("drawing")`, and `M.exitGoal.cornerClose == true` also sets the flee gate `indoorBlocked` so outdoor flee does not trigger after the corner escape. While `M.exitGoal == nil`, `T == nil` threats > 1.6 tiles away and a player > 1.2 tiles away trigger an indoor fighting-retreat `step fallback` toward the player (staying inside the building, `footClear`, `stepWhy="fallback"`) so she gains line of sight/draws before committing to the door. Indoor `route-exit` candidates (`opts.indoor=true`) reject `frontN > 0` and `minE < 2.0` and retry a single `ROUTE_EXIT_INDOOR_EXTRA = 5.0` radius only when no standard candidate is accepted; `M.pinEscapeHeld` clears whenever `pinBlocked == nil and not confined and not detActive`, re-arms edge-triggered on entry into a new `confined` corner (`M.pinConfinedPrev`), and is reset on `resetCombat`/`suspend`/fresh target. The ordinary melee retreat step in `retreatTick` also passes `forceStraight=true` to `BridgeMove.goStraight` to prevent `follow stuck` freeze in `goToward` fallback. Ordinary combat retreat/backstep, swing/shove, and back-swing paths are unchanged. Ordinary combat retreat/backstep (`resolveStepGoal` push/side/out/around), swing/shove, and back-swing paths are unchanged. Transition-only logs/trace: `exit goal select/fallback/reached ...` and `melee.flee_gate`, `melee.indoor_approach`, `melee.exit_select`, `melee.exit_eval`, `melee.exit_commit`, `melee.exit_reached`, `melee.exit_replan`.

**Rules.** One step/pose owner at a time. `BridgeFight` owns the combat-pose arbiter (`POSE`): tokens `aim`, `melee`, `melee_step`, and `gun_step` carry `{ bump, backwards, seq }`; the highest `seq` wins. `setCombatPose(body, token, bump, backwards)` assigns/refreshes the token and applies the top pose; `clearCombatPose(body, token, bump)` removes it and restores the next top pose or clears the removed bump/backwards; `resetCombatPose(body)` clears all tokens, clears only combat-pose bumps (`AIM_BUMPS`, `NA_Backstep*`, `ATTACK_NODES`, `ShoveRifle`) while preserving non-combat bumps such as `FollowWalkBwd`, and clears backwards when needed. `poseTop` and `refreshPoseMirrors` apply/update the body pose and the `aimBump`/`stepBump` mirrors; `stepBump` is derived from the newest `melee_step`/`gun_step` token and also mirrored to `BridgeMelee.s.pub.stepBump`. `BridgeMelee.setPose`/`clearPose` are thin delegates to `setCombatPose`/`clearCombatPose` with default token `melee`; `retreatTick` uses token `melee_step`, `FOOT` uses `gun_step`, and aim bumps use `aim`. `BridgeMelee` local `clearOwnedPose(body, includeMelee)` clears the `melee`/`melee_step` tokens and, if `stepOwner == "melee"`, restores gun ownership when a `gun_step` token exists or calls `BridgeFight.clearStepRecord` and publishes idle; there is no `clearStepOwnership` helper. `BridgeFight.footEnd` clears the `gun_step` token and handles record cleanup only when `stepOwner ~= "melee"`. `BridgeMelee.update` chooses the combat branch; `FOOT.footStart`/`footTick` own gun-step pose fields and `retreatTick` owns melee-step pose fields; `publishFacade` only mirrors `state`, `target`, `info`, `targetInfo`, `swingLen`, `gunShoveSwing`, `flee`, and `lastSwingAt` (no `publishMirror`/`MIRROR_KEYS`/`setFacade`). `BridgeMove.backEnd` clears backwards unless `BridgeFight.state == "step"` and `BridgeFight.stepBump ~= nil`, and clears the bump only when it is `FollowWalkBwd`; follow-backstep `BridgeMove` code remains the direct `FollowWalkBwd` owner. `plantWalkAim` refuses while `actionBusy()` (door/window/cross/pendingClimb). Backstep bumps must be existing nodes (`rules\animation.md`); do not clear `FollowWalkBwd` except through `backEnd`/reset paths, and do not write combat body bumps/backwards outside the pose arbiter. Gun trigger/band/threat policy belongs to `rules\guns.md`; do not duplicate it here. `BridgeAim.step` executes relocation movement through `BridgeMove` and does not write `BridgeFight.approachStart`/`approachStuck`.

**Not verified:** `BridgeMove.pushDir`, `onHisPath`, `onRunLine`, `goStraight`, `goToward`, and `FOOT.footClear` internals; in-game verification of any backstep, aim, or fallback interaction.

#### Engine behavior (proven from source, build 42.20)

- Character displacement is animation root motion. `PathFindBehavior2.update()` reads `chr.getDeferredMovement()`; a zero vector gives `speed <= 0` and returns `BehaviorResult.Working` with zero displacement (`zombie/pathfind/PathFindBehavior2.java` ~L910–957). `Working` + `bMoving=true` + zero displacement means no locomotion clip, not a pathing failure.
- `PathFindState.enter()` sets `bPathfind=true`; `execute()` is the per-tick path driver (`zombie/ai/states/PathFindState.java`). This mod sets the `bPathfind` variable but never calls `changeState(PathFindState.instance())`; treat that call as untested here, not as a required pattern.
- `WalkingOnTheSpot.check()` fails after ~400 GameTime units (~4 s) of <0.1-tile movement; `PathFindBehavior2.reset()` clears `walkingOnTheSpot`, while `cancel()` only sets `isCancel`. SMW's stuck machinery resets it before it fires.
- `getDeferredMovement` returns zero when `hasAnimationPlayer()` is false (`zombie/characters/IsoGameCharacter.java` ~L1358). `isAnimationUpdatingThisFrame` (`IsoGameCharacter.java` ~L8841) is false only for characters invisible to all players (alpha < 0.03).
- Key engine files: `zombie/pathfind/PathFindBehavior2.java`, `zombie/ai/states/PathFindState.java`, `zombie/ai/states/ZombieIdleState.java`, `zombie/ai/states/WalkTowardState.java`, `zombie/ai/WalkingOnTheSpot.java`, `zombie/characters/IsoGameCharacter.java`, `zombie/characters/IsoZombie.java`, `zombie/ai/StateMachine.java`, `zombie/characters/component/StateMachineComponent.java`.
- Working NPC-movement reference: A-Life at `E:\Games\SteamLibrary\steamapps\workshop\content\108600\3803984183` (`mods\ProjectALifeNPCs\42.20\media\lua\server\ProjectALife\`): `Movement/ALifeMovement.lua` (path issuance + `PathFindState` + `setUseless` suppression), `ALifeDoorPolicy.lua`, `ALifeObstacleTraversal.lua`, `ALifeLadders.lua`, `ALifeVault.lua`, `ALifeBreaching.lua`, `ALifeWindowGuard.lua`, `ALifeWideRoute.lua`, `ALifeEntrances.lua`. Read it before porting; never copy it wholesale.

#### Fence landing safety and hop-back guard (current)

- `BridgeMove.fenceLandingThreat(px, py, S)` is the single fence-landing threat evaluator (standing, non-downed, non-dead/invalid, non-NPC enemies; nearest distance to the landing point, forward-cone count at `3.8` range / dot `0.5`, standing danger count). It is memoized per `(Bridge.tick, S, landing point)` in `fenceThreatCache`.
- `BridgeMove.fenceLandingCheck(px, py, S)` returns `(landSafe, why, nearD, coneN, dangerN)`; `landSafe` requires `nearD >= BridgeMove.FENCE_LAND_MIN` (`3.0`) and `coneN == 0` (`why` is `"near"`/`"cone"`/`"ok"`). `BridgeMove.fenceLandingUnsafe(toSq, body, S)` wraps it with an optional `BridgeFight.combatSnapshot` fallback when `S` is nil.
- Movement guards use that predicate: `crossStep` refuses a fence edge with an unsafe landing (`edge fence ahead, landing unsafe`), `handleObstacle` refuses the fence `askClimb` (`low fence: landing unsafe`), and `goToward`'s unstick nudge skips its 0.05 step when the new cell crosses a fence edge into an unsafe landing. `BridgeMelee` uses the same predicate via `BridgeMove.fenceLandingCheck` in `scanFenceEscape` and `vaultLandingSafe`, and `approachTick` holds (`fence landing unsafe`) instead of vaulting/advancing toward a target across an unsafe fence landing.
- This guard is combat/zombie-landing safety only; it does not remove follow-mode fence climbing when the landing is safe (invariant 11), and it does not add a time lockout. `BridgeMove.edgeOnLine`, `askClimb`, `handleObstacle`, `crossStep`, `climbStep`, and every climb path remain in the edit blacklist; `goToward` is the movement executor whose unstick nudge carries the guard.

#### Hard rules

1. Before changing follow, movement, leash, sprint behaviour, or combat-vs-follow priority, search every Lua file defining/calling the named function plus `BridgeDoors`/`BridgeLadder`: `Bridge.follow`, `Bridge.mode`, `BridgeRoute.step`/`followPolicy`/`followPath`/`jobPolicy`/`jobPath`/`resolve`, `followTarget`, `redMoving`, `redSpeed`, `redStep`, `forcedWalk`, `redWalking`, `BridgeAim.step`, `followDebug`, `BridgeFight.update`, `BridgeGunfight.update`.
2. Before changing reload, magazine care, ammo care, or follow, search likewise with `magCare`, `magazineCare`, `advanceMagCare`, `startAmmoOpen`, `ammoOpenTick`, `reloadStage`, `reloadTick`, `reloadFleeMoving`, `standoffMoving`, `redWalking`, `isPlayerMoving`, `forcedWalk`, `followDebug`.
3. Follow policy belongs in `BridgeRoute` (`followPolicy`/`followPath`), not `BridgeFight`/`BridgeGunfight`; no sprint timers, follow flags, or follow-priority decisions in combat modules.
4. To preempt combat, extend `BridgeMove.followPriority` (called from `BridgeBodyAI` before fight update); never gate inside `BridgeGunfight.update`/`BridgeFight.update`.
5. Combat exposes only small read-only/cleanup hooks: whether it yields to follow, and cleanup clearing target, aim, standoff; it must not own the sprint counter or follow decision.
6. Preserve reload/magazine-care/ammo-care return contracts; follow priority must not skip them; `followTick` advances a running stage as before.
7. Reuse `BridgeMove` state (`redMoving`, `redSpeed`, `forcedWalk`, `BridgeWeapon.redWalking`); no second position tracker, duplicate follow path, or separate reload/mag-care-while-following system.
8. `BridgeMove.followPriority` is the sprint follow priority; no melee-only branches, walking-based yields, proximity yields, or stance-dependent holds. Follow short-circuits on `BridgeGunfight.reposition`, `holdBand`, and `path-away`/`nav-hold`/`path-hold`/`yield`/`slow-wait`/`hold` kinds; add no new preemption.
9. Never add "reload/magazine care while following"; maintenance starts belong to `BridgeGunfight.update`.
10. Never change reload, magazine care, ammo care, targeting-while-reloading, or melee handoff to achieve follow behaviour.
**Fast-forward (permanent).**
- `BridgeFastForward.tick` evaluates `speed`, `ff`, `unsafe`, and `why == nil and flagged == nil` every frame; engagement only at `ff == true`; normal speed gives `why` "normal speed, no animals". Cadence cap only when `flagged ~= nil` or `ff == false`; `flagged == nil` is engagement, not "nothing to do".
- `BridgeMove.sitFlagTick` may set `setReanimatedForGrappleOnly(true)` only for its own seated state and clear only that state; `BridgeMain`/`BridgeMove` also clear on despawn/reset. Name any new caller.
- A job does not enable fast-forward and is not a test setup; it creates a sustained `ff` window hiding sampling bugs. Verify: spawn, stand within 8 tiles, press fast-forward once with no job, confirm engagement; despawn/respawn, repeat.
- `BridgeFastForward.HOLD_SKIP` includes `FollowWalkBwd`; an animation hold must not overwrite the follow-backstep bump.

#### Movement and climbing invariants (permanent)

11. Wall, fence, and window climbing while following is required. Never disable, gate, suppress, cancel, delay indefinitely, or make it conditional on combat, gun, ammo, magazine, melee, sprint, or follow priority. `BridgeMove.noClimb` is the only sanctioned suppression and must be named when used.
12. Follow priority may suppress only target acquisition and aiming; never movement, pathing, climbing, reloading, ammo opening, magazine care, or melee self-defence.
13. No code may call `BridgeMove.stopPath` or clear `pathing`, `steering`, `goal`, or `forceCross` per tick while following; `crossStep` needs `pathing`/`steering`. The existing exceptions are `followPolicy`'s own `nav-hold` branch and `followSpot`; do not add a third.
14. A follow hold resets state once, on entry. Guard the reset with `wasHold` and skip it while `BridgeMove.pendingClimb ~= nil` or `BridgeMove.cross ~= nil`.
15. Any traversal that owns `BridgeGunfight.state` must restore it on release; `climbTick` sets `"idle"` when the climb hold expires.
16. Never add per-tick logging. New logs fire on state transitions only.
17. Before reporting any follow/movement/gun/reload/magazine-care/ammo-care/climbing change complete, run: follow mode, gun-armed companion, player sprints at a tall wall/fence and climbs. Log: `edge tall ahead` then `cross tall start`; `[BridgeRoute] trace` shows `path=true` approaching edge; no `[Bridge] teleported to player`. After `cross tall ended`, empty magazines + loose ammo: `magazine care start` appears without respawn. Fail → reject and revert.

#### Maintenance and reload-targeting invariants (permanent)

18. Upkeep during a follow hold is advance-only. `BridgeGunfight.followTick` must not be reachable from any new start path for `magazineCare`, `startAmmoOpen` or `startReload`.
19. Magazine care and ammo open must never run while `followHold` is true, whether the gun is drawn or stowed; "the gun is stowed so her hands are free" is not permission.
20. Never change what is in her hands during a follow hold. `magCareBegin` and `startAmmoOpen` are combat-path only.
21. Do not add proximity predicates; `BridgeMove.followPriority` releases only on the conditions under **Existing implementation**.
22. Do not add hostile detection helpers for the purpose of yielding follow, starting upkeep, or changing hands. This explicitly forbids `hostileNear`, `contactThreat`, `meleeThreatRange`, `followMeleeStance`, `meleeRange`, crowd scans, and any equivalent.
23. Reload interruption and targeting while reloading belong to the `BridgeGunfight.update` reload and `ammoItem` branches; do not change when or how she targets during a reload without explicit permission naming the function and new rule. See **Existing implementation**.
24. If upkeep must resume after a traversal, fix the traversal state, never the maintenance path.
25. Check: gun-armed, follow mode, sprint away while a reload or magazine care runs. The log must show the stage continuing, no new `magazine care start`, `ammoOpen start` or `reload start` during the hold, and no `hand changed ... AK74 -> nil`.

#### Task walk destination state (permanent)

26. A job walking to multiple destination kinds must reset the whole `BridgeRoute.state` block (**State fields**) on every switch. `BridgeRoute.progress` has two timeouts: `progressAt` (no-progress, `BridgeTask.WALK_NO_PROGRESS`, 5 s) fires before `since` (20 s overall). A stale `since` makes the first tick of later walks return `"timeout"`, aborting the route and dropping remaining targets. `BridgeTask.spot` and other nav fields are compat mirrors written by `BridgeRoute.syncCompat`.
27. Extracting a walk body such as `fillRun` does not extract its state. The caller owns the switch and must reset the state.
28. Confirm a walk with a new `[BridgeRoute] trace`/`spot` log for that destination and a body displacement toward it. A body near the target square is not evidence of arrival.
29. An unreachable target is not retried generically: `BridgeTask.dropTarget` drops it immediately. The only retry-once path is the door fallback in `U.openingUpdate` (`farStand`). A job must not abort the rest of its queue on the first unreachable target.

#### State fields (permanent)

`BridgeMove.follow`: `kind`, `s`, `want`, `gap`, `tx`/`ty`, `cache`, `engineHold`, `asideTo`, `asideQuiet`, `back`, `backQuiet`, `backFlips`, `passing`, `cross`, `pathUntil`, `pathMin`, `stuckAt`, `stairsUntil`, `navHoldUntil`, `navHoldLog`, `navReason`, `navStatus`, `inSpot`, `spotOk`/`spotBad`, `spotX`/`spotY`, `spotStand`, `spotHx`/`spotHy`, `slowFrames`, `slowWait`, `noLine`, `detourFails`, `pushSeen`, `pushSince`, `pushWhy`, `stopWhy`, `awayUntil`, `passUntil`, `gapSum`/`gapWant`/`gapN`/`gapClose`/`gapNoLine`/`gapKind`/`gapLog`/`gapSwitch`, `pivotFrames`/`pivotTick`/`pivots`, `doorCells`/`doorCellsN`, `carCells`/`carCellsN`, `aimX`/`aimY`/`aimFrame`, `keepKey`/`keepSide`.

`BridgeRoute.state`: `owner`, `goal`, `stand`, `target`, `mode`, `stepTick`, `lastStatus`, `exitedBld`, `spot`, `bestD`, `progressAt`, `since`, `pathFails`, `pathFailTick`, `still`, `checkX`, `checkY`, `openingKey`/`openingSince`/`openingRef`/`openingTries`, `openingStalls`, `stallRefreshes`, `stuckRefreshes`, `refreshReason`, `detour`, `detourSide`, `reason`, `status`, `spec`, `aim`, `d`, `dSpot`.

Module flag: `BridgeMove.backActive` (follow backstep active).

#### Edit blacklist (explicit permission required, every time, naming the file and function)

30. Blacklisted unless the user's instruction names the exact file and function:
    - `client/movement/BridgeRoute.lua`: `request`, `resolve`, `standFor`, `step`, `followPolicy`, `followPath`, `jobPolicy`, `jobPath`, `enginePathGoal`, `enginePathNeed`, `shouldCross`, `opening`, `openingWay`, `viaDoor`, `gapGoal`, `setGapWay`, `passInstead`, `progress`, `stall`, `detour`, `notePathFail`, `blockedReason`, `arrived`, `reset`, `trace`, `seatAside`, `syncFromCompat`, `syncCompat`, and `state`.
    - `client/movement/BridgeMove.lua`: `followPriority`, `followTarget`, `crossStep`, `climbStep`, `askClimb`, `handleObstacle`, `edgeOnLine`, `edgeBetween`, `beyondEdge`, `vaultSafe`, `passNear`, `trailCrosses`, `walkReach`, `backGoal`, `backClear`, `backStart`, `backTick`, `backEnd`, `stopPath`, `beginWindow`, `toggleWindow`, `doorStep`, `openAhead`, `glassStep`, `shiftCross`, `crossEnd`, `passThrough`, `pushCheck`, `throughNarrow`, `setCollide`, `followBump`, `kickStep`, `holdEnginePath`, `addTrail`, the follow tall-edge block, and every climb path.
    - `client/combat/BridgeGunfight.lua`: `followTick` beyond its three advance branches; the reload and `ammoItem` branches in `update` (`GF._.cancelReload` on `player far` and `GF._.meleeThreat` on melee threat); `releaseForFollow`; `followHold`; `stow`; `draw`; `reset`; both `rounds <= 0` re-arm branches; shared `GF._` helpers (`hasMagProfile`, `clearAmmoPresence`, `plant`, `maintenancePlant`, presence helpers).
    - `client/combat/BridgeGunfightTarget.lua`: `GF._.climbTick` state handling; `GF._.reloadFleeTick`; `GF._.fenceApproachTick`; `GF._.standoffTick`; public `preferredBand`, `retreatDistance`, `holdBand`, `crowdDanger`; local `standoffDetourTick`, `standoffStop`, `standoffMeleeEligible`.
    - `client/combat/BridgeGunfightFire.lua`: `GF._.startAmmoOpen`; `GF._.ammoOpenTick`; `GF._.meleeThreat`; `GF._.meleeReleaseReady`; `GF._.meleeReady`; `GF._.reloadFleeNeeded`; `GF._.noMeleeFree`; `GF._.fire`; `GF._.outOfAmmo`; `GF._.homeAmmo`; local `applyGunHit`, `finishAmmoOpen`.
    - `client/combat/BridgeGunfightReload.lua`: `GF._.magazineCare`; `GF._.magCareBegin`/`GF._.magCareEnd`; `GF._.advanceMagCare`; `GF._.startReload`; `GF._.reloadTick`; `GF._.cancelReload`; public `magazineCareNow`, `interruptReload`, `finishManualEject`; local `finishMagCare`, `advanceReload`, `finishReload`. Permission must name the file and function; `GF._` functions are internal cross-file members, not public `BridgeGunfight.*`, and locals have no module member.
    - `client/core/BridgeBodyAI.lua`: the follow-priority branch (choosing `BridgeFight.update` vs `BridgeFight.releaseForFollow` + `BridgeGunfight.followTick`) and the `BridgeRoute.step` call sites. `BridgeFight.update` delegates to `BridgeMelee.update`, which calls `BridgeGunfight.update` (`client/combat/BridgeMelee.lua`).
    - `client/core/BridgeSpawn.lua`: the `BridgeRoute.reset` calls after `spawnSpot`, `teleportToRed`, and `floorPullTick`. `client/core/BridgeSettings.lua` also resets on a settings change.
    - `client/combat/BridgeWeapon.lua`: `update`, `assigned`, `bestOwn`, `draw`, `putAway`, `startMove`, and all hand management.
    - `client/combat/BridgeFight.lua`: `update`, `releaseForFollow`, `scan` (alias of `combatSnapshot`), `combatSnapshot`, `threat`, `classifyTarget`, `setCombatPose`/`clearCombatPose`/`resetCombatPose`/`poseToken`/`poseTop`/`refreshPoseMirrors`, `clearStepRecord`, `resolveStepGoal`, `shoveResolve`, `hitTarget`, `multiHit`, weapon facts, and pose/swing helpers. File-local `FOOT.footStart`, `FOOT.footTick`, `FOOT.footEnd`, `FOOT.footFinish`, `FOOT.footBump`, `FOOT.fleeTick`, and `FOOT.resolveStepGoal` are also protected.
    - `client/combat/BridgeMelee.lua`: `update`, `tick`, `publishFacade`, `validTarget`, `blacklistBan`/`blacklistCheck`, `rankThreats`, `reachContext`, `beginSwing`, `startShove`, `gunShove`, `awardHitXP`, `fleeStart`/`fleeTick`/`fleeEnd`, `setPose`/`clearPose`, and local `pickTarget`, `retreatTick`, `approachTick`, `startAttack`, `swingTick`, `pickShoveTarget`, and `clearOwnedPose`.
    - `client/core/BridgeFastForward.lua`: `tick`, `unsafe`, `setFlag`, `clear`, and the local fast-forward driver behind them; `setFlag` and the driver are file-local, so permission must name the file.
    - `client/compat/BridgeCompatClient.lua`: the ATY `tick` gate, beyond the approved `state == "step"` / `stepOwner == "gun"` addition.
    - `shared/combat/BridgeGunRules.lua`: `edgeStopsBullet`, `edgeWallSolid`, `edgeTallObject`, `tallFenceSeeThrough`, `edgeTallHoppable`, `fireLineClear`.
    - Any `FOLLOW_*` constant, scan radius, cooldown, TTL, `PICK_EVERY`, `RECHECK`, `OOA_RECHECK`, `FRIENDLY_TTL`, `REACH_TTL`, `REACH_NODES`, `MELEE.RELEASE_RANGE`, `MELEE.RELEASE_HOLD`.
    - Any save field, network message, or event registration.
    - The entire Viewpoint patch `3821721171` / `StayWithMeViewpointPatch`.

### Door Tracking and Closing System (Current Behavior)

Covers the door record, adoption, close-decision, and close-execution system in `client/movement/BridgeMove.lua`. It does not replace the existing `BridgeDoors` opening/route notes or the `doorStep`/`openAhead`/`glassStep` blacklist entries.

#### Current option and follow gate

Door modes: `off`, `opened`, `all` (`BridgeData.DOOR_MODES`). `followDoorModeOf(rec)` reads `rec.followDoorMode`; legacy `rec.followCloseDoors`: true → `opened`, false → `off`, absent → `DEFAULT_FOLLOW_DOOR_MODE` (`opened`). `workDoorModeOf(rec)` reads `rec.workDoorMode`, default `DEFAULT_WORK_DOOR_MODE` (`all`). F8 Settings `Doors` card has `OptDoorFollow`/`OptDoorWork` under `SettingsDoors`.

`BridgeMove.doorCloseMode()` returns `"all"` when `BridgeData == nil`, `BridgeData.followDoorModeOf(Bridge.store)` when `Bridge.follow == true`, otherwise `BridgeData.workDoorModeOf(Bridge.store)`.

`BridgeMove.closeBehind(body)` begins with:

```lua
local mode = BridgeMove.doorCloseMode()
if mode == "off" then
    BridgeMove.opened = {}
    BridgeMove.doorUse = {}
    BridgeMove.doorLoopDoor = nil
    BridgeMove.doorLoopUntil = nil
    return
end
if mode == "all" then BridgeMove.rememberDoorNear(body) end
```

- `off`: clears `opened`, `doorUse`, `doorLoopDoor`, `doorLoopUntil`; returns before `rememberDoorNear`; `keepOpenDoors`/`doorState` stay.
- `all`: calls `rememberDoorNear`; closes tracked doors only via `passed`; `back` disabled.
- `opened`: skips `rememberDoorNear`; removes `rec.byHer ~= true` as `left open: not her open`; closes her-opened via `passed`/`back`.
- Non-follow (`Bridge.follow == false`) uses work mode; `BridgeTask.start` sets false, so work/home/wait/rest use it.
- Defaults: follow `opened` (her-opened only); work `all` (her-opened and already-open walked-through doors).

#### Call sites

`BridgeMove.closeBehind(body)` is called from `BridgeRoute.jobPath`, `BridgeChores`, `BridgeTask.update`, and `BridgeBodyAI` every 5 zombie ticks (`zombieTicks % 5 == 0`); changes affect all four.

#### Door records

`BridgeMove.opened` is an array of records with a maximum of 4 entries; adding a fifth removes the oldest.

`BridgeMove.rememberDoor(body, door, kind, cells, north)` creates a record with:

| Field | Meaning |
|---|---|
| `door` | Door object. |
| `kind` | `single`, `double`, or `garage`. |
| `cells` | Door cells and opposite cells. |
| `north` | Whether the door edge is horizontal. |
| `tick` | `Bridge.time` when the record was created. |
| `keepOpen` | Whether the door is marked keep-open. |
| `edge` | `cells[1].y` for north doors, otherwise `cells[1].x`. |
| `side` | `DOOR.doorSide(rec, body:getX(), body:getY())` at creation. |
| `cx`, `cy` | Door center. For north doors `cy = edge`; otherwise `cx = edge`. |
| `byHer` | `true` when she opened the door through `BridgeMove.openDoor`; `false` when adopted already open by `rememberDoorNear`. |

Runtime fields added later: `retryAt` (time before which the record is not retried), `walkedLogged` (walked-away log written), `wait` (last `DOOR.closeWait` reason), `skipKind` (last skip reason), `ignoredLogged` (ignored log written).

#### rememberDoor

`BridgeMove.rememberDoor(body, door, kind, cells, north, byHer)`:

- Creates the record with `tick = Bridge.time` and `byHer = byHer == true`.
- Tracks `BridgeMove.doorUse[door]` in a 600-tick window; if the same door is remembered 4 or more times, sets `BridgeMove.doorLoopDoor`, sets `BridgeMove.doorLoopUntil = Bridge.time + 900`, and logs `door loop guard at x,y n=N`.
- Sets `keepOpen = true` when `BridgeMove.keepOpenDoors[door] == true`, or when `BridgeTask.active` and `BridgeTask.kind == "openDoors"`.
- Removes any existing record for the same door, appends the new record, trims the list to 4, and logs `door opened: <kind> at x,y, N parts`.

#### rememberDoorNear

`BridgeMove.rememberDoorNear(body)` scans only `body:getCurrentSquare()` on the same z. For each `DOOR.isDoor(object)` that `IsOpen()`, not already in `BridgeMove.opened`, and not `BridgeMove.doorIgnored(object)`, calls `BridgeMove.rememberDoor(body, anchor, kind, cells, north, false)` and logs `door adopt at x,y d=... body=...`.

Passive adoption: adopts open doors on her current square with `byHer = false`; runs inside `closeBehind` only in `all` mode.

#### openDoor

`BridgeMove.openDoor(body, object)`: if already open, returns true without `rememberDoor`. Otherwise checks barricade, lock, key, room, obstruction, calls `BridgeMove.toggleDoor`, and only after success records via `BridgeMove.rememberDoor(body, anchor, kind, cells, north, true)` when `doorCloseMode() ~= "off"`. `BridgeMove.doorStep` logs `door opened by hand after N ticks`.

#### Door constants

| Constant | Value | Meaning |
|---|---:|---|
| `DOOR.FORGET` | `6000` | Record timeout; older is removed as `left open: timeout`. |
| `DOOR.BACK` | `180` | Ticks before the `back` close path becomes eligible. |
| `DOOR.PASSED` | `0.5` | Minimum distance past the door edge to count as `passed`. |
| `DOOR.EDGE` | `0.4` | Used by `DOOR.doorwayBusy`. |
| `DOOR.REACH` | `4.5` | Maximum distance for the close path; not interaction range. |
| `DOOR.BACK_OFF` | `1.2` | Minimum distance from the door for the `back` path. |
| `DOOR.WAIT_PLAYER_BEHIND` | `1.0` | Player-behind wait radius. |
| `DOOR.WAIT_PLAYER_AT_DOOR` | `1.0` | Player-at-door wait radius. |
| `DOOR.WAIT_GOAL` | `2.0` | Goal-behind wait radius. |
| `DOOR.WAIT_OWN_BEHIND` | `2.0` | Other companion behind wait radius. |
| `DOOR.WAIT_OWN_AT_DOOR` | `1.5` | Other companion at-door wait radius. |
| `DOOR.RETRY` | `60` | Retry delay after walked-away or close-wait. |
| `DOOR.ACT_MAX` | `150` | Maximum door action lifetime. |
| `DOOR.SOUND_RADIUS` | `10` | Door sound radius. |
| `DOOR.SOUND_GAIN` | `0.7` | Door sound gain. |

Door action timing: single open 10 ticks / close 4 (`DOOR_HAND`); double or garage open 16 / close 8 (`DOOR_HAND_BIG`); after completion open 6 / close 4 (`DOOR_AFTER`).

#### closeBehind decision order

`mode = BridgeMove.doorCloseMode()` is resolved first. `off` clears `opened`, `doorUse`, `doorLoopDoor`, `doorLoopUntil` and returns. `all` calls `rememberDoorNear(body)`; `opened` skips it. Then for each record in `BridgeMove.opened`:

1. `open` is checked with `rec.door:IsOpen()`.
2. `side, off = DOOR.doorSide(rec, bx, by)`.
3. `passed = side ~= rec.side and off >= DOOR.PASSED`.
4. In `opened` mode, `rec.byHer ~= true` records are removed before the loop, logged `left open: not her open`.
5. Skip checks: `skipRoute` (`routeDoor == rec.door` and not `passed`); `skipJob` (`jobDoor == rec.door`); `skipKeep` (`rec.keepOpen == true` and open and `BridgeMove.doorStillNeeded`).
6. Removal checks: not open → `closed by someone else`; `Bridge.time - rec.tick > DOOR.FORGET` → `left open: timeout`; `abs(bz - rec.cells[1].z) >= 0.5` → `left open: other floor`; `DOOR.doorReach(rec, bx, by) > DOOR.REACH` → `retryAt = Bridge.time + 60`, log walked away once, keep record.
7. Close eligibility:

```lua
local back = false
if side == rec.side and off >= DOOR.BACK_OFF then
    if rec.byHer == true then
        back = (Bridge.time - rec.tick) >= DOOR.BACK
    else
        back = mode == "all"
    end
end
if (passed or back) and BridgeMove.doorAct == nil
    and Bridge.time >= (rec.retryAt or 0)
    and not BridgeMove.holdDoors then
```

8. Guards: `alone inside` — `passed` and player on `rec.side` within 2.5 tiles → remove as `left open: alone inside`; `last exit` — `BridgeMove.doorSealsHerIn(rec, body)` (bypassed when `Bridge.follow == true`) → remove as `left open: last exit`; `DOOR.closeWait` — if a reason returns, log once, set `rec.wait`, defer; else `BridgeMove.startDoorAct(body, "close", rec.door, rec, rec.cx, rec.cy, passed)`.

#### passed and back

`passed`: opposite side of the door from `rec.side`, at least 0.5 tiles off the door edge. `back`: same side as `rec.side`, at least 1.2 tiles off, within `DOOR.REACH`; it does not require passing through. `rec.byHer == true` requires at least 180 ticks since `rec.tick` in both `opened` and `all` modes. `rec.byHer == false` (adopted already-open door) is `all` mode only and closes immediately when same side and at least 1.2 tiles off. `opened` mode removes non-`byHer` records before the loop.

`BridgeMove.closeNow` logs `closed behind` when `passed` is true and `closed, did not go through` when `passed` is false (the `back` path).

#### DOOR.closeWait

`DOOR.closeWait(rec, body, passed)` returns a reason or nil: `player behind` (`passed`, player on `rec.side`, doorway or within 1.0); `player at door` (not `passed`, doorway or within 1.0); `goal behind` (`passed`, goal on `rec.side` within 2.0); `<companion> behind` (`passed`, another companion on `rec.side` within 2.0); `<companion> at door` (not `passed`, another companion within 1.5); `doorway busy` (`DOOR.doorwayBusy`). A reason defers; `closeNow` sets `rec.retryAt = Bridge.time + 30` during close.

#### doorSealsHerIn and roomExitCount

`BridgeMove.doorSealsHerIn(rec, body)` returns `BridgeAreaScan.roomExitCount(body, rec.door) == 0`. `BridgeAreaScan.roomExitCount(body, skipDoor)` reads `room.exits` from the body's current room, excludes `skipDoor` via `IsoRoomExit:getDoor(cell)` or matching square coordinates, and returns the count; `-1` if body square, room, or exits is missing. In `closeBehind`, the `doorSealsHerIn` guard is bypassed when `Bridge.follow == true`; it still runs in work mode.

#### closeNow

`BridgeMove.closeNow(body, rec, passed)` finds the record in `BridgeMove.opened`; ignored → removes/logs; not open → removes as `closed by someone else`; `DOOR.closeWait` again → on reason sets `rec.retryAt = Bridge.time + 30`, returns reason; single door obstructed → false; calls `BridgeMove.toggleDoor`; success logs `closed behind` if `passed` else `closed, did not go through`, increments `BridgeMove.closeStats.closed`, calls `BridgeDoors.relatch` if available; removes record; logs `door <why>: <kind> at x,y`.

#### toggleDoor

`BridgeMove.toggleDoor(body, door, kind)`: double doors reject on `IsoDoor.isDoubleDoorObstructed(door)`, use `IsoDoor.toggleDoubleDoor`; garage reject if a car is in the doorway, use `IsoDoor.toggleGarageDoor`; single unlock barricades if possible, use `door:ToggleDoor(actor)` if the player is near, else silent toggle plus `DirtySlice`, `RecalcLightTime`, `InvalidateSpecialObjectPaths`, `ToggleDoorSilent`, `RecalcProperties`, `syncIsoObject`, `OnContainerUpdate`, `invalidateRenderChunkLevel`. Plays door sound if state changed and the game did not already; logs `toggleDoor kind=... open=... wasOpen=... far=... engineSound=... sound=... at=x,y`; updates `BridgeMove.doorState[dkey] = { open = not wasOpen, at = Bridge.time }`; returns false if state unchanged.

#### startDoorAct and doorStep

`BridgeMove.startDoorAct(body, want, door, rec, fx, fy, passed)` refuses if `BridgeMove.doorAct ~= nil`, `door == nil`, or `BridgeFight.target ~= nil`; creates `BridgeMove.doorAct` with `want`, `door`, `kind`, `rec`, `fx`, `fy`, `passed`, `t0`, `lastFrame`.

`BridgeMove.doorStep(body)` times out after 10 frameless ticks or `DOOR.ACT_MAX`; stops path; faces door; waits hand delay (single open 10/close 4, double/garage 16/8); logs `door reach: <want> <door> reach=...` once; calls `openDoor`/`closeNow`; on wait reason sets `rec.retryAt = Bridge.time + 30`, clears `doorAct`, logs `close_wait`; waits `DOOR_AFTER` ticks before clearing `doorAct`.

#### Door mode transitions and stale state

For every mode switch (follow/work, `followDoorMode`/`workDoorMode`, despawn), before editing state, read the current owner and verify what happens to existing `BridgeMove.opened` records; fields cleared/preserved (`opened`, `keepOpenDoors`, `doorUse`, `doorLoopDoor`/`doorLoopUntil`, `doorState`, `closeStats`); removal order vs guards; and the exact log for each removal/close/skip. Verify despawn mode and whether `Bridge.follow` is valid there (despawn does not read it; `BridgeTask.closeOpenedDoors` reads `BridgeMove.doorCloseMode()`). Record the result in the final report; do not emit it before editing.

#### Current behavior matrix

| Situation | Current behavior |
|---|---|
| Follow `opened` (default) | No adoption; her-opened close via `passed`/`back`; non-`byHer` removed `left open: not her open`. |
| Follow `off` | Clears `opened`, `doorUse`, `doorLoopDoor/Until`; returns; no adoption/closing. |
| Follow `all` | Adopts open doors on her current square; closes her-opened via `passed` or `back` after 180 ticks, adopted via `passed` or immediate `back`. |
| Work/home/wait/rest/jobs | `Bridge.follow == false`; `workDoorMode` default `all`. |
| Opened by her / already open on her square | `openDoor` records `byHer=true` after `toggleDoor` (mode ≠ `off`); `rememberDoorNear` adopts `byHer=false` only in `all`. |
| Never passed through | `opened`: her-opened may `back` (180 ticks, same side, ≥1.2 off, ≤4.5); `all`: her-opened `back` after 180 ticks, adopted `back` immediately. |
| Passed through | Closes via `passed` from up to 4.5 tiles. |
| Closed by someone else / ignored | Record removed / removed and logged. |
| `skipRoute` / `skipJob` / `skipKeep` | Route door before passing / current job door / keep-open still needed. |
| `alone inside` / `last exit` / `closeWait` | Removed `left open: alone inside` / `left open: last exit` (work mode; follow bypasses `doorSealsHerIn`) / wait defers. |
| Explicit `closeDoors` job | Separate `BridgeTask` path; not `closeBehind`. |


#### Door invariants (hard rules)

1. Opener tracking is `rec.byHer` (`true` only via `BridgeMove.openDoor`; `false` when `rememberDoorNear` adopts an already-open door). Never add another source field or infer opener identity.
2. Defaults: follow `opened` (her-opened only); work `all` (her-opened and already-open passed doors); never describe one as the other.
3. `back`: `rec.byHer == true` in `opened` or `all` after 180 ticks; `rec.byHer == false` in `all` immediately; same side, ≥1.2 off, within `DOOR.REACH`. `opened` removes non-`byHer` records before the loop.
4. `doorSealsHerIn` is bypassed in follow mode (`Bridge.follow == true`); `alone inside` still runs whenever `closeBehind` runs. In work mode `doorSealsHerIn` still runs.
5. `door opened` is logged for hand-opened (`byHer=true`) and adopted (`byHer=false`) doors; `rec.byHer` distinguishes them. `closed behind` = `passed`; `closed, did not go through` = `back` (`opened` her-opened; `all` her-opened after 180 ticks or adopted immediately).
6. `BridgeMove.opened` holds at most 4 records; older linger until timeout/removal. `BridgeTask.start` sets `Bridge.follow=false`; `closeBehind` has four call sites.
7. Do not assume one open/close path covers all jobs. Direct toggle paths: `U.doorSpec.finishAct`, `BridgeTask.closeOpenedDoors`, `BridgeMove.closeNow`, `BridgeMove.openDoor`; each calls `BridgeMove.toggleDoor` without `passed`/`back`/guards. `holdDoors` is set by explicit `openDoors` jobs and `BridgeDeposit`; `lootArea` does not set it.
8. **Despawn sweep:** `Bridge.despawn` calls `BridgeTask.closeOpenedDoors` only when `not Bridge.mp` and `Bridge.alive()`. Modes via `doorCloseMode()`: `off` clears `opened`, returns 0; `opened` removes non-`byHer` unclosed, closes `byHer`; `all` close-all. Walks `opened` backward; keeps open/non-dead/non-obstructed/non-barricaded doors on the owner's square/opposite; removes dead/blocked/non-open records; toggles others via `toggleDoor`; logs `despawn close sweep n=%d kept=%d` (BridgeLog on) for non-off. Ignores `Bridge.follow`, `passed`, `back`, guards; only `opened` touched (`keepOpenDoors`, `doorUse`, `doorIgnore`, loop guard, `doorState`, `closeStats` untouched).

#### Window handling

Windows use the same `BridgeMove.doorCloseMode()` as doors; there is no separate window setting. `BridgeMove.noteWindowOpened(body, object, behind, byHer)` tracks in task mode, home mode, and follow mode when mode is not `off`; `opened` tracks only `byHer=true`, `all` tracks both; explicit `closeWindows` task tracks regardless. `BridgeMove.openWindows` records `byHer` and `behind`. `BridgeMove.closeWindows` clears on `off`, removes non-`byHer` without closing in `opened`, closes both in `all`, and bypasses the mode filter for explicit `closeWindows` tasks. Existing `crossed`/`near <= 2.0`/`goalAway`/`holdDoors`/`openingWay`/`pendingClimb`/`cross`/same-z guards remain. `BridgeBodyAI` calls `closeWindows` every 5 ticks; `BridgeRoute.jobPath` and `BridgeChores` also call it. `noteWindowOpened` is called with `byHer=true` when she opens a window (`handleObstacle`, `BridgeRoute` open path) and `byHer=false` when she climbs through an already-open window (`handleObstacle`, `BridgeRoute` reuse-arrived-window, `climbStep`).

#### Follow distance settings

`BridgeData.FOLLOW_CLOSE_MIN/MAX = 1.3/2.3`, `FOLLOW_FAR_MIN/MAX = 2.3/5.0`, `FOLLOW_DIST_STEP = 0.1`, defaults `DEFAULT_FOLLOW_CLOSE_DIST = 1.3` and `DEFAULT_FOLLOW_FAR_DIST = 2.3`. `cleanFollowDist(value, min, max, fallback)` clamps and rounds; `followCloseDistOf(rec)`/`followFarDistOf(rec)` read `rec.followCloseDist`/`rec.followFarDist` independently. `Bridge.setFollowDist(which, value)` writes the store, clamps, syncs MP, resets the spot, and logs `followCloseDist=...`/`followFarDist=...`; the local `applySettings(ctx)` handler in `server/state/BridgeStateServer.lua` handles both keys. `BridgeMove.followDist()` returns the active distance; `spotPoint` uses it as the lateral side offset; `keepExtra()` returns `max(0, far - close)` and `BridgeRoute` gap adds it when far. `SPOT.BACK = 0.35` stays fixed.

#### Door change pre-edit additions

Before editing any door code, in addition to **Edit blacklist** permission and the edit-gate **Execution Order** checks, verify from the current source and request: (1) current `doorCloseMode` resolution and defaults `followDoorMode="opened"`/`workDoorMode="all"`; (2) whether follow adopts/closes by default; (3) whether the change affects `passed`, `back`, or both; (4) `DOOR.REACH`; (5) `doorSealsHerIn` (follow bypass)/`alone inside`; (6) `rememberDoorNear` adoption; (7) all four `closeBehind` call sites; (8) explicit `closeDoors` jobs. If any item is unknown, stop and inspect. Put the answers in the final report, not before the edit.

#### Door regression additions

| Setup | Action | Expected state | Expected log line |
|---|---|---|---|
| real save legacy/default | open Settings/start follow | real default, no first-option fallback | existing save/settings log |
| direct job door target | `U.doorSpec.finishAct` open/close | toggle succeeds; no `closeBehind` cleanup | `toggleDoor kind=...` |
| follow `all`, open door on her square | walk away | adopted (`byHer=false`) | `door adopt at ...` |
| follow `all`, adopted door same side, ≥1.2 off, ≤`DOOR.REACH` | wait/walk away | immediate `back` closes unless guard blocks | `closed, did not go through` |
| follow `opened`, her-opened never passed, ≥180 ticks, ≥1.2 off, ≤`DOOR.REACH` | wait | `back` closes unless guard blocks | `closed, did not go through` |
| follow `opened`, non-`byHer` record | `closeBehind` | removed, not closed | `left open: not her open` |
| follow `all`, her-opened never passed, ≥180 ticks | wait | `back` closes unless guard blocks | `closed, did not go through` |
| guards (alone inside, last exit, closeWait, skipKeep, skipRoute, skipJob, ignored, timeout, other floor, reach) | approach/wait/close | guard outcome per section | matching `left open: ...` / skip / wait line |
| follow mode, single-exit room | close attempt | `doorSealsHerIn` bypassed; door closes | `closed behind` |
| work mode, single-exit room | close attempt | `last exit` guard keeps door open | `left open: last exit` |
| mode switch with existing records | follow→work / change mode | persist/guarded per rule | matching skip/close line |
| despawn SP alive (`all`/`opened`/`off`) | `Bridge.despawn` | sweep per mode; owner-square kept; `off` clears `opened` | `despawn close sweep n=... kept=...` (none for `off`) |
| despawn MP/not alive | `Bridge.despawn` | not called | (none) |
| MP settings sync | change door mode | server stores same value; clears legacy `followCloseDoors` | settings sync log |
| follow `opened`/`all` pass through; player closes→she opens→follows | run | closes via `passed`; `opened` skips adoption | `closed behind` |
| work mode / explicit `closeDoors` | run job | unchanged | existing job log |

### Strike Count (from core Two-Strike)

For movement/follow, the strike count is per owner, not per symptom. After two changes to the same decision (`BridgeRoute.followPolicy`/`followPath`/`step`/`jobPolicy`/`jobPath`/`shouldCross`/`stall`/`detour`, `BridgeMove.followTarget`/`crossStep`/`climbStep`/`walkReach`, or trail/window/detour/path-away/stuck logic), stop: revert the last local edit, instrument, and require explicit approval before a third change. A new symptom in the same owner is not a new strike.

### Movement Ownership and Regression Rules

- **Five-row policy card.** The approved plan's Ownership/Removal checks require Target, Trail, Window, Detour, Stuck. Each row names exactly one owner and one rule; the owner is `BridgeRoute` (`followPolicy`/`jobPolicy`/`resolve`/`openingWay`/`shouldCross`/`detour`/`stall`), with `BridgeMove` executors named separately. A row that adds a rule without deleting the competing rule in the same decision is a failed ledger.
- **Navigation owners.** Name all three before choosing: the stand selector (`BridgeRoute.standFor`, `BridgeTask.doorStand` in `BridgeTask.lua`, `BridgeTask.seatPlan`/`BridgeTask.bedPlan` in `client/work/tasks/BridgeTaskSeat.lua`), the target order (`BridgeRoute.resolve`/`BridgeRoute.request`), and the route opening (`BridgeRoute.openingWay`, `BridgeDoors.findOpening`). Do not fix one and call it the navigation system. For movement/follow the alternative to any new owner is the existing decision function, and naming it is mandatory.
- **Movement complaint diagnostic.** Start from `BridgeRoute.state` and `BridgeRoute.step`/`followPolicy`/`jobPolicy`: owner, status, goal, stand, `still`, `pathFails`, opening, detour. Then read `BridgeMove` executor state: `path`, `need`, `stall`, `bstep`, `rstep`, `holdPos`, `moving`, `steering`. A hold with `path=true` and `bstep=0`/`rstep=0` is a movement blocker; report it before any opening or target.
- **Movement/follow changes** are baseline-first (`BridgeRoute.lua`, `BridgeMove.lua`), one-in-one-out, and add no new helper; `crossedEdgeOnLine`, `windowShortcutSafe`, and `blockFollowArea`-style additions are rejected unless the user names them or the old owner is deleted. No baseline diff, no edit.
- **Movement/follow regression matrix.** A movement/follow fix is not reportable until it passes: player out the front door and around the house; player out a window and around; couch/table obstacle in the direct line; trail around a corner; long route beyond the trail gap; same-room follow; pause/unpause during a window climb; safe window with far side free, barricaded, and dangerous; genuinely unreachable target. If the matrix is not run, report "not verified."

### Movement search set

`follow`, `followTarget`, `followPolicy`, `followPath`, `request`, `resolve`, `standFor`, `step`, `jobPolicy`, `jobPath`, `enginePathGoal`, `enginePathNeed`, `trailCrosses`, `crossedEdgeOnLine`, `shouldCross`, `windowShortcutSafe`, `blockFollowArea`, `path-away`, `engineHold`, `holdEnginePath`, `stall`, `detour`, `setGapWay`, `passInstead`, `seatAside`, `opening`, `openingWay`, `viaDoor`, `gapGoal`, `progress`, `notePathFail`, `blockedReason`, `arrived`, `reset`, `trace`, `diag`, `syncFromCompat`, `syncCompat`, `stallKey`, `badSpots`, `lineClear`, `edgeOnLine`, `edgeBetween`, `walkReach`, `crossStep`, `climbStep`, `pendingClimb`, `climbUntil`, `stuck`, `teleport`, `BridgeMove.follow`, `BridgeMove.goal`, `BridgeMove.steering`, `BridgeMove.pathing`.

Indoor pin, latch, and retreat-freeze addendum: `pinProbeRaw` indoor branches retain single-axis near blocks and probe the complementary axis at 3.4 tiles, `retreatTick` bypasses the early `d > maxGap` return for indoor pinned/pressed bodies (`pinFar`), the `pinEscapeHeld`/`Follow`/`Allow` latch clears on `pinBlocked == nil and not confined and not detActive` and re-arms on new `confined` entries (`M.pinConfinedPrev`) with the indoor arrival follow-up gate refusing while still single-axis pinned, `clearRetreatPoint` uses indoor-only `ROUTE_EXIT_INDOOR_EXTRA = 5.0` as a fallback when no standard radius candidate passes, and the ordinary melee retreat step in `retreatTick` passes `forceStraight=true` to `BridgeMove.goStraight` to avoid the `follow stuck`/`F.pathUntil` to `goToward` same-tile zero-displacement freeze seen in `--trialfence` and `--trialindoorpinned`. Verified: LuaJIT `loadfile` OK, `dev/tools/melee_decision_test.lua` 14 cases/0 failures, `dev/static-check.sh` 38/38, budgets `BridgeMelee.tick=185, retreatTick=145, clearRetreatPoint=137`. Two consecutive `--trialfence` passes (`trialfence-freezefix-r1-20261227-150635` `first_hit=11.92` s, `trialfence-freezefix-r2-20261227-150759` `first_hit=20.20` s with fence hops and no freeze) and two consecutive `--trialindoorpinned` passes (`trialindoorpinned-singleaxis-r1-20261227-152149` `first_hit=7.09` s, `trialindoorpinned-singleaxis-r2-20261227-152247` `first_hit=12.47` s); `--trialindoorcornered45` archived `trialindoorcornered45-h4-compaxis-20261227-143613` (`front=0`, arrived f:64, `first_hit=7.85` s). `--trialindoorpinned2` archived `trialindoorpinned2-run2-20261227-153626` reproduces `blocked=EN` `route exit none` f:23-35 with zombies 0.7-1.0 tiles away and `first_hit=2.25` s.

Indoor stair stepwise retreat and exit-goal recovery addendum: `BridgeMelee.lua` adds `indoorDiag.stairNear`/`indoorDiag.stairStepFor`, local `stairRetreatClear`/`stairTopUpdate`, and `M.stairStep`/`M.stairTrack`/`M.stairTop`/`M.stairFightUntil`/`M.stairFightN`/`M.stairEntryLoggedKey`/`M.stairStepSig`/`M.stairCooldownUntil`. `retreatTick` drives one stair cell at a time with forward `BridgeMove.goStraight` + `stairRetreatClear` and `stepWhy="stair"` (no committed top landing path), pauses for at most one combat turn on the top stair step (`d >= 1.15`), and releases into normal combat after `STAIR_TOP_HOLD=300` ticks (`STAIR_COOLDOWN=900`). `BridgeMelee.ownsMove` owns movement while a stair step/top hold/fight pause is active. `clearRetreatPoint(..., { routeExit = true })` now sets `tightCorner = math.floor(bz) >= 1 or confined` and uses `minNeed`/`indoorMinE = STAND_ATTACK_REACH` (1.0) for `tightCorner` while keeping `frontN == 0`/`openN >= 3`. `indoorDiag.goalFor` takes an optional `avoidKey`; `retreatTick` drops a committed exit goal after two no-waypoint ticks (`M.exitAvoidKey`/`M.exitAvoidUntil=now+120`, `exit goal drop ... reason=no_way`, `melee.exit_drop`), though the single avoid key can alternate between two candidate doors. `stairNear` suppresses indoor door selection and the pin route-exit scan near a staircase. Verified: LuaJIT `loadfile` OK, budgets `BridgeMelee.tick=185, retreatTick=166, clearRetreatPoint=139`, `dev/tools/melee_decision_test.lua` 14 cases/0 failures, `dev/static-check.sh` 38/38; `--trialindoorstairsbottom` archives `trialindoorstairsbottom-fix10-20261227-172624` (no hit, top f:262), `trialindoorstairsbottom-fix15-20261227-173205` (`first_hit=9.53`), `trialindoorstairsbottom-fix15b-20261227-173303` (`first_hit=10.60`, top f:402), `trialindoorstairsbottom-fix16-20261227-174833` (`first_hit=15.44`), `trialindoorstairsbottom-fix17-20261227-175247` (`first_hit=10.04`); `--trialindoorcornered45` archives `indoorcornered45-run1-20261227-175353` and `indoorcornered45-fix1-20261227-175903` (exit-goal `no_way` drop alternation); `--trialindoor` archived `trialindoor-run1-20261227-180111`; `--trialboxedin` archived `trialboxedin-run1-20261227-180210`.
