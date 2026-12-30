# Animation, Pose, Social Emote, and Visual State Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of animation: the social emote system, the bump/AnimSet task path, hand models, props, and the body-visual layers. -->

## Current combat animation ownership (authoritative update)

Combat ownership is defined in `rules/combat.md`. Current invariants supersede older combat animation/timing details below:

- Combat animation metadata is split: `BridgeFight.lua` owns local `CLIP_FRAMES`, `HIT_REACTION`, `CRIT_REACTION`, `ATTACK_NODES`, and `BACK_ATTACK`, exposed through `attackAnims`, `swingTiming`, `swingFrames`, `isAttackNode`, `backAttackNode`, `BUTTSTROKE_ANIM`, and `SHOVE_TIMING`/`SHOVE.TIMING` (including `Shove`, `ShoveRifle`, `AttackBareHands1..6`, and `AttackStomp/AttackStompB`). `ATTACK_NODES` includes `NA_ShoveBwd` alongside `Shove`/`ShoveRifle`; `swingTiming("NA_ShoveBwd")` falls back to `Shove` `{50, 8}`. `BridgeMelee.lua` owns local `SECOND_NODE` and `swingBackStep`; there is no `BridgeFight.ANIM_DEFS` aggregate.
- `HIT_VAR` is local to `BridgeMelee.lua` (`NotAloneHitNow`), not exported by `BridgeFight`; `SECOND_NODE` is read inside `startAttack` to avoid repeating the current bump.
- Swing prep is split: `startAttack` computes swing frames, writes `NotAloneCombatSpeed`, and calls `BridgeMelee.beginSwing`; `beginSwing` stops the path, transitions idle, faces the target, resets `HIT_VAR`/`BumpAnimFinished`, sets `M.swingWasBwd`/`swingMoveTicks`, plays the swing sound/voice, sets the `melee` pose token via `BridgeMelee.setPose`, and sends the MP look command. `swingTick` checks body action state/bump type against the active animation, handles `HIT_VAR`, calls `BridgeFight.hitTarget`/`multiHit`/`shoveResolve`, and sets `BridgeWeapon.lastFight`; it also owns the pressured `swingBackStep`/`setCombatPose(body, "melee", ...)` motion, skips it for `NA_ShoveBwd` and once `BumpAnimFinished` is set, and ends a backstep swing at clip completion when `P.hit` is already true. There is no `prepareSwingExec`, `swingExecTick`, `hitMarked`, or `clearHitMark`.
- Pose writes use the `BridgeFight` token arbiter (`setCombatPose`/`clearCombatPose`/`resetCombatPose`; tokens `aim`, `melee`, `melee_step`, `gun_step`; see `rules\combat.md` and `rules\movement.md`). `BridgeMelee.setPose`/`clearPose` delegate to it (default token `melee`); `FOOT` uses `gun_step`; aim uses `aim`; follow backstep remains `FollowWalkBwd` and is preserved by `resetCombatPose` because it is not a combat-pose bump. `BridgeFight.staleEnd` exists and is ticked from `Events.OnTickEvenPaused`; it clears a stale `BumpAnimFinished` on an old swing clip. There is no `consumeClipFinished`.
- `BridgeMelee.update` builds one snapshot per tick when `FLEE.ON` and not passive and feeds it to flee, gun, and Melee; `BridgeFight.update` delegates to `BridgeMelee.update`. `BridgeMelee.publishFacade` is the single compatibility-facade publisher (it copies `state`, `target`, `info`, `targetInfo`, `swingLen`, `gunShoveSwing`, `flee`, and `lastSwingAt` to `BridgeFight`; `stepBump` is mirrored by the pose arbiter). `BridgeMelee.ownsBump`/`ownsMove` remain the swing/`melee_step` pose guards read by `BridgeBodyAI` and `BridgeFastForward`.

## Existing Animation Systems (Mandatory)

Three layers are in play. The first two are animation *subsystems* with their own lifecycles; the third is the *selector* that decides which AnimSet family is active. Name which layer you are touching before anything else.

| Layer | Owner | Used for |
|---|---|---|
| Social emote / paired animation | `client/social/BridgeZAnim.lua` — table `BridgeAnim` | Hugs, kisses, fist bumps, handshakes, slow dance, shoulder comfort, back hug. Body bump plus a player emote, paired and pinned. |
| Bump / AnimSet class | `media/AnimSets/zombie/*` plus a `BridgeTask.kinds.*` handler or movement/combat caller | Fill, pour, loot, dig, backstep, and follow-back poses driven by `setBumpType` on an AnimSet node. |
| AnimSet selection (appearance) | `BridgeData.ANIM_SETS`, `BridgeAppearance.animSetCombo`, `Bridge.setAnimSet`, `BridgeInventory.skin` | Which female animation family she uses: sets `SWMFemale*` body variables that the XML nodes read as conditions. |

The two subsystems share `setBumpType` and `BumpAnimFinished`, and nothing else. A change to one is not a change to the other, and neither is a change to the selector.

### AnimSet selection layer

The selector is data, not XML. "Change her idle animation" means the selector; "change a clip inside an animation set" means an XML node — and the second requires the user to name the node.

| Axis | Owner |
|---|---|
| Set list | `BridgeData.ANIM_SETS` — `default`, `female_idle`, `female_anim`, `female_animations`; each has `id`, `label`, `mod` |
| Set variables | `BridgeData.ANIM_SET_VARS` — `SWMFemaleIdle`, `SWMFemaleBobWalkSlow`, `SWMFemaleKateWalk`, `SWMFemaleKateRun`, `SWMFemaleKateWalkSlow` |
| Readers/validators | `BridgeData.animSetOf`, `animSetVars`, `cleanAnimSet`, `animSetModActive` |
| Apply to body | `BridgeInventory.skin` (sets the `SWMFemale*` variables) |
| Apply to preview | `BridgeAppearance.applyPreviewAnimSet` |
| Menu | `BridgeAppearance.animSetOptions`, `BridgeAppearanceForm:onAnimSet`, `Bridge.setAnimSet` |
| Weapon gate | `Bridge.weaponVar` writes `NotAloneWeapon` (`""` / `"2h"` / `"handgun"`, or `"bow"` for Fletcher hand bows), `NotAloneRifle` (`"1"`, or `""` for Fletcher hand bows), `SWMBowRangedType` (`"bow"` RadArchery / `"fletcher"` Fletcher / `"none"`), and `Weapon` (`"firearm"` only for Fletcher hand bows, else `""`); `Bridge.releaseForeign` clears the NotAlone weapon vars. Zombie bow nodes select their clip family by `SWMBowRangedType` (`*_fletcher.xml` = Fletcher clips, base bow nodes = RadArchery clips). Fletcher bow nodes mirror Fletcher's own AnimSet settings (maxTorsoTwist 45, SyncTrackingEnabled false, AimPitch blends, Nock timing) rather than the RadArchery node settings; `NA_FireBowFletcher` must not carry Fletcher's `SubStateBoneWeights` because SWM bump nodes are full-body, not overlays on an aim substate (it folds the spine between shots). Do not use `Fletcher_Bow_Nock` for companion reload (`NA_LoadBow`/`NA_UnloadBow`): its reach-to-quiver spine bend (about 106°) looks like folding in half on the companion; use the upright looped `Fletcher_Bow_HoldEmpty` instead. |

Rules:

- To change which set she uses, edit `BridgeData.ANIM_SETS` / `ANIM_SET_VARS` and the skin path — not XML.
- An XML node is condition-gated. `zombie/idle/na_female_idle.xml` requires `SWMFemaleIdle = true` **and** `NotAloneWeapon = ""`, so the female idle drops out when she is armed. `na_female_*.xml` also exist under `zombie/bumped/`, `zombie/pathfind/`, and `zombie/walktoward*/`; the folder is part of the identity, not a duplicate.
- There is no dedicated "swap to 2h" function. It is condition-driven by `Bridge.weaponVar`; do not add one.
- Do not put the `SWMFemale*` variables in a new table or write them from a second site. `BridgeInventory.skin` is the writer.

### Combat and follow-back animation nodes

Backstep nodes live under `media/AnimSets/zombie/bumped/`; all require `NotAloneBody = true`. Melee backstep nodes `NA_Backstep1H` and `NA_Backstep2H` use priority 17, `m_Looped = true`, `SpeedScale 0.80`, and Footstep events at 0.15/0.6 (`walk`); gun/rifle/bow backstep nodes keep `SpeedScale 1.00`; `NA_FollowWalkBwd` uses priority 6, looped, `1.00`. These are movement-driven bumps, not `BridgeTask.kinds.*` poses.

| Node `m_Name` | `BumpType` string | Clip / blend | Extra condition |
|---|---|---|---|
| `NA_BackstepHandgun` | `NA_BackstepHandgun` | `Bob_WalkBwdAimHandgun`, 0.15 | — |
| `NA_Backstep1H` | `NA_Backstep1H` | `Bob_WalkBwdAim1Hand`, 0.15, SpeedScale 0.80, Footstep 0.15/0.6 | — |
| `NA_Backstep2H` | `NA_Backstep2H` | `Bob_WalkBwdAimBat`, 0.15, SpeedScale 0.80, Footstep 0.15/0.6 | — |
| `NA_BackstepRifle` | `NA_BackstepRifle` | `Bob_WalkBwdAimRifle`, 0.15 | — |
| `NA_BackstepBow` | `NA_BackstepBow` | `Bob_RadBow_AimStrafe`, 0.15 | `SWMBowRangedType = "bow"` |
| `NA_BackstepBowFletcher` | `NA_BackstepBow` | `Fletcher_Bow_Hold` (+ `Fletcher_Bow_Hold_Up75`/`Up45` 2D blends), 0.30 | `SWMBowRangedType = "fletcher"` |
| `NA_FollowWalkBwd` | `FollowWalkBwd` | `Bob_WalkBwdNoAim1Hand`, 0.20 | `Footstep` at 0.2/0.65 (`walk`) |
| `NA_ShoveBwd` | `NA_ShoveBwd` | `NA_Bob_WalkBwd_Shove_Hit`, 0.20, SpeedScale 0.80, hit at `TimePc 0.15` | — (retreat/pressure shove) |

`NA_BackstepBowFletcher` is the node name; its `BumpType` string is still `NA_BackstepBow`, so both bow nodes compete on the same bump and `SWMBowRangedType` selects one. `NA_FollowWalkBwd` has no weapon variants.

`NA_ShoveBwd` is a non-looped priority-5 combat node requiring `NotAloneBody = true` and `BumpType = NA_ShoveBwd`; it fires `SetVariable NotAloneHitNow=true` at `TimePc 0.15` and `SetVariable BumpAnimFinished=true` at `Time End`. The authored `NA_Bob_WalkBwd_Shove_Hit` clip combines `Bob_Shove` upper-body timing with `Bob_WalkBwdNoAim1Hand` lower-body motion and `Translation_Data` root motion, supplying backward displacement directly; `BridgeMelee` selects it for retreating/pressured shoves (`pressing`, `underAttack`, `S.crowded`, `M.phase == "retreat_move"`, or `BridgeFight.stepOwner == "melee"`), registers it in `ATTACK_NODES`, and excludes it from scripted `swingBackStep` so it is not double-moved. `Shove` remains the stationary/unpressured default (`rules\combat.md`).

**Bump selection.** `FOOT.footBump(body)` reads `NotAloneWeapon`/`NotAloneRifle`: `handgun` → `NA_BackstepHandgun`; `2h` + `NotAloneRifle == "1"` → `NA_BackstepRifle`; `2h` → `NA_Backstep2H`; anything else, including `NotAloneWeapon == "bow"`, → `NA_Backstep1H`. Gun/melee steps use this result; `BridgeGunfight.update` overrides bow retreats with `NA_BackstepBow`. Follow backstep sets `FollowWalkBwd` directly.

**Companion self-treatment bumps.** `BridgeHeal.SELF_ANIM` maps wound part keys to existing `zombie/bumped` `BumpType` nodes requiring `NotAloneBody = true`: `Head` → `BandageHead`; `Neck`/`Torso_Upper` → `BandageUpperBody`; `Torso_Lower`/`Groin` → `BandageLowerBody`; `UpperArm_*`/`ForeArm_*`/`Hand_*` → `BandageLeftArm`/`BandageRightArm`; `UpperLeg_*`/`LowerLeg_*`/`Foot_*` → `BandageLeftLeg`/`BandageRightLeg`. `BridgeHeal.selfUpdate` sets the mapped bump during an active self-treatment step and clears it at step end; owner-treatment on the player keeps `PART_ANIM` (`TreatHigh`/`TreatMid`/`TreatLow`). Add no new AnimSet for self-treatment; self/owner treatment state and sound ownership live in `rules\npc-stats.md`.

**Backwards flag and cleanup.** `FOOT.footStart` applies the gun backstep pose through `BridgeFight.setCombatPose(body, "gun_step", FOOT.footBump(body), true)`; `FOOT.footTick` reasserts the `gun_step` token and faces the threat. `BridgeFight.footEnd` clears the `gun_step` token through `clearCombatPose`; the pose arbiter clears or restores the bump/backwards state for the next top token, and only when `stepOwner ~= "melee"` does `footEnd` clear the step record and cooldown. `BridgeMove.backTick`/`backEnd` remain the direct `FollowWalkBwd` owner: `backTick` sets the bump and backwards flag, and `backEnd` clears `FollowWalkBwd` if current and clears backwards unless `BridgeFight.state == "step"` and `BridgeFight.stepBump ~= nil`. `resetCombatPose` preserves non-combat bumps such as `FollowWalkBwd`. Do not clear another owner's bump or backwards flag, and do not write combat body poses outside the pose arbiter. `BridgeFastForward.HOLD_SKIP` includes `FollowWalkBwd`; see `rules\movement.md`. Node data is verified from XML; no in-game verification of the backwards transitions has been run.

**Aim bumps.** `BridgeFight.aimBumpFor(item, moving)` (file-local `aimBump`) returns nil for unarmed/BareHands, otherwise `NA_AimWalk` when moving or `NA_Aim` when idle, suffixed `1H` for one-handed/knife, `Heavy` for heavy, `Spear` for spear, and `2H` otherwise. `BridgeFight.aimBump` is the active mirrored name, not the function. Aim bumps are the `aim` combat-pose token (`rules\movement.md`); `plantWalkAim` refuses while `actionBusy()` (door/window/cross/pendingClimb).

**Melee swing and hit-reaction nodes.** `BridgeFight.attackAnims(item, prone, crit)` selects attack clip families (see `rules\combat.md` for the call and timing rules). `HIT_REACTION`/`CRIT_REACTION` map attack nodes to zombie reactions (`HeadLeft`, `HeadTop`, `Uppercut`, `Floor`, `HitSpearDeath1`, `KnifeDeath`, etc.) and auto-generate `Bwd`/`NA_*Bwd` variants. `ATTACK_NODES` + `isAttackNode(name)` recognise attack poses (including `NA_ShoveBwd`); `BACK_ATTACK` + `backAttackNode(name)` maps `AttackS1B`/`AttackS2B`/`AttackKnifeB` back to the base node and returns `NA_<base>Bwd`; `NA_ShoveBwd` is not in `BACK_ATTACK` and is selected explicitly by `BridgeMelee.tick`/`startShove`. `SECOND_NODE` supplies the alternate clip used by `startAttack` to avoid repeating the current bump. `BUTTSTROKE_ANIM = "ShoveRifle"` is used when the Buttstroke mod is active. Call-site selection, swing timing, and hit resolution belong to `rules\combat.md`.

### Social Animation System (BridgeAnim)

`BridgeZAnim.lua` exports `BridgeAnim`; it is the only owner of paired emotes and the optional HugThePlushie solo plushie hug.

| Axis | Owner |
|---|---|
| Entry point | `BridgeAnim.play(action)` — resolves the action to a variant, sets `BridgeTask.hugVariant`, calls `BridgeTask.start("anim", {})` |
| Gating | `BridgeAnim.reason()` — returns a refusal string or nil; `available` in the task table is exactly `reason() == nil` |
| Variants | `BridgeAnim.VARIANTS` — 15 entries built by `pair()`; each has `label`, `bump`, `emote`, `ms`, `gap`, `mode`, and optional `loopUntilStop`. `ms` and `gap` belong to the clip, do not tune them by eye |
| Pools | `BridgeAnim.POOLS` (`hug`, `kiss`, `shake`, `comfort`) |
| External action names | `BridgeAnim.SHIP` — maps `Handshake`/`FistBump`/`Hug`/`Kiss`/`SlowDance`/`SlowDance2`/`ShoulderMassage`/`Comfort` to a variant or a pool |
| Selection | `BridgeAnim.pick`, `resolve`, `taskConfig` |
| Task kind | `BridgeTask.kinds.anim` — `{ noTargets = true, restoreMode = true, dangerRadius = 3.0 }`, with `available`, `missing`, `update` |
| Solo plushie hug (soft support) | `BridgeAnim.plushieModActive`/`plushieClip`/`plushieVariant`/`plushieReason`/`playPlushie`/`stopPlushie`/`plushieMenu`; variant `plushie_<clip>` (`bump="NA<clip>"`, `solo=true`, `loopUntilStop=true`, `mode="solo"`, `ms=3900`). `BridgeTask.holdModelProp` sets a `Bridge.FluidProp` clone in her secondary hand from `fillPropFor(item, true)` (`getStaticModel()`, falling back to `getWorldStaticModel()` because vanilla plushies carry only `WorldStaticModel`). `soloHugUpdate` stashes her hands (`hugHandMain`/`hugHandSec`, `hugStowed=true`, `hugSolo=true`), sets the bump, speaks `HugPlushie1..3`; `finishHug` speaks `HugPlushieEnd`; `leave` skips the player-side block when `hugSolo` and clears `hugProp` before the `hugStowed` restore. `reason(true)` skips only `playerReady`. Nodes: `AnimSets/zombie/bumped/na_<clip lower>.xml` (`m_Name`/`BumpType` `NA<clip>`, `m_AnimName` `Bob_<clip>`, looped, `NotAloneBody`). Trigger: inventory `BridgeInventory.onFill` calls `BridgeAnim.plushieMenu` for one item. |
| Debug | `BridgeAnim.log`, `dump`, `test` |

Verified behaviour:

- **The movements are the mod's own.** Clips are `media/anims_X/Bob/Bob_SWM<Name>{A,B}.X`, A leads. The player's nodes are `AnimSets/player/emote/swm*.xml`, hers are `AnimSets/zombie/bumped/na_swm*.xml`. No other mod is needed, `BridgeAnim.enabled()` is always true.
- **She walks up first.** `walkUp` uses `BridgeMove.goStraight` to `spotFor`, going round the player when the spot is behind him. `settleAt` closes the last bit. If she can't walk there she is placed as before.
- **Nothing starts until both stand exactly.** The player's emote is an event and is lost while he is turning. `turned` waits for the engine's turn and finishes the last degrees with `setTargetAndCurrentDirection`; without it the clip was cancelled after 4 seconds or the hands missed.
- **`reason()` refuses when any of these hold:** companion not present, body kind not `zombie`, `BridgeTask.kinds.anim` not loaded, `BridgeTask.ENABLED ~= 1`, not drivable, `BridgeTask.active`, seated or lying, in a vehicle, `BridgeHeal.active`, `BridgeWash.state ~= "idle"`, or `BridgeFight.target`/`state` busy.
- **`playerReady` refuses when:** no owner, different floor (`dz >= 0.5`), beyond `BridgeAnim.RANGE` (1.6), player in a vehicle, player aiming, player asleep.
- **The play sequence is: body bump, then player emote.** `body:setBumpType(v.bump)`, `owner:playEmote(v.emote)`, and `body:setVariable("BumpAnimFinished", false)`. Before it, `body:setVariable("bPathfind", false)` and `setVariable("bMoving", false)` stop locomotion.
- **`hugVariant` is the handoff.** `play` writes `BridgeTask.hugVariant`; `taskConfig()` reads it. A variant not in `VARIANTS` falls back to `hugYou`.
- **Duration is variant-driven.** `hugEndAt = Bridge.time + floor(ms/1000 * 60) + END_BUFFER`, with `END_BUFFER = 6`. Only `sm` is used for timing; do not compute a second clock.
- **`EmotePlaying` is cleared conditionally.** On the end path, `owner:setVariable("EmotePlaying", false)` runs only if `owner:getVariableString("emote") == v.emote`; a dead player skips it.
- **`loopUntilStop` variants (back hug, dance, solo plushie hug) do not self-terminate.** They end on `finishHug`/`cancelHug`, which set `BridgeTask.hugEndReason` and call `BridgeTask.finish`/`cancel`. The re-assert loop is one shared helper (`loopKeepAlive`), called by both the paired `update` and `soloHugUpdate`. `BridgeAnim.plushieMenu` returns option label/availability only when `HugThePlushie` is active and `HugThePlushie_PlushieHugAnims.get` returns a clip; a missing mod leaves the menu and clip lookup inert (nil).
- **`pinPlayer` variants pin the player.** Do not add a second pin or unpin path.

### Rules

1. Before writing any animation, pose, mount, emote, stance, or visual-state code, inventory this mod's existing system first. No exceptions.
2. Run these searches before the first edit: `setBumpType`, `BumpType`, `BumpAnimFinished`, `PerformingAction`, `PourType`, `BridgeAnim`, `BridgeTask.kinds.anim`, `BridgeTask.kinds.`, `zombie/bumped`, `zombie/idle`, `AnimSets`, `setVariable`, `playEmote`. Read `client/social/BridgeZAnim.lua`, the matching `BridgeTask.kinds.*` handler, and the matching `media/AnimSets/...` nodes end-to-end.
3. Before editing, verify the three owners from the owning source reads: existing animation owner, state owner, downstream consumer. If any is unknown, stop and inspect. Report the ownership map only in a plan or final report; do not write it before editing.
4. Reuse the existing mechanism; add no second animation state machine, AnimSet tree, pose system, or helper unless the owner is proven unable and the user approves (one-owner and optional-module rules in `rules/edit-gate.md`).
5. Never treat an active state such as `bumped` as a bug. Read `getAnimationStateName()`, `getBumpType()`, `getVariableBoolean("BumpAnimFinished")`, and the current track before changing state.
6. Never force engine state through guessed Java/Kahlua calls. Only call a method if an existing Lua call site proves it is exposed. If no call site exists, add a read-only probe log or stop. Do not guess `AdvancedAnimator`, `ActionContext`, or similar APIs.
7. When using a reference mod, map its assumptions to this mod first. Do not copy its animation architecture until the existing one has been checked.
8. For a visual bug, identify position, state, bump type, animation node, or visual layer before editing; fix the lowest wrong layer. A character or puppet rebuilt from another body must reproduce every visual layer the owner uses: `HumanVisual:getBodyVisuals()` for texture-only clothing, face, muscle, and makeup, and `getItemVisuals()` for modeled clothing. `getItemVisuals()` alone is incomplete; texture-only clothing (empty model, base texture) renders through `hv:addBodyVisualFromItemType`, not a detached `ItemVisual`. When the user names a working mod, read its capture and dress path and reproduce both layers before changing the local path.
9. Use the existing/reference position sequence. Do not add `setSquare(getCurrentSquare())` after `setCurrentSquareFromPosition()` and `setMovingSquareNow()`. That reasserts a stale square and causes snap-back teleports.
10. **A bump name must be an existing `AnimSet` node name.** `setBumpType("Something")` does nothing if no node named `Something` exists. Verify the node in `media/AnimSets` before using the name.
11. **A node's conditions must be satisfied or it will not play.** Verified facts:
    - Zombie fill nodes are `NA_FillBottle` (`BumpType = fillBottle`, `Bob_IdleFill_Bottle`) and `NA_FillBucket` (`BumpType = fillBucket`, `Bob_IdleFill_Bucket`). They key on `BumpType` only. Do not require `PerformingAction` or `PourType` for them.
    - `FillBottleFromTap` requires `PerformingAction = "fill_container_tap"`, and `FillBucketFromTap` extends it and requires `PourType = "Bucket"`. These are **player action nodes**; the zombie animset has no such nodes. Do not use them on the companion.
    - `fillBottle` **is** the correct zombie bump and is not a node name to avoid; the earlier rule that called it invalid was wrong.
    - `Pour` is the player action; the zombie pour is `pourFluid` with `PourType`, using `NA_Pour` for `Bottle` and `NA_PourBucket` for `Bucket`.
    - Valid verified nodes include `NA_Pour`, `NA_PourBucket`, `NA_FillBottle`, `NA_FillBucket`, `Loot`, `LootLow`, `NA_DigShovel`.
12. **Set the condition variables with the bump, and clear them after** only where the node requires them. Use `setVariable("PourType", ...)` for the pour nodes; do not add `PerformingAction` to the zombie fill nodes. Clear the variables in the shared clear function so they do not leak into other poses.
13. **Hand models are a separate owner.** A bump does not put an item in her hand. Vanilla actions use `setOverrideHandModels`, which is IsoPlayer-only and is never valid on the companion. Do not claim a pour or fill is animated if only a bump was set. The approved hand path is `setPrimaryHandItem` plus `resetModelNextFrame`, with `BridgeInventory.redress` when the model must rebuild, and `ensureInMain` when the item may be inside a bag.
14. **A zombie draws a hand item only from `WeaponSprite`.** `StaticModel` and `WorldStaticModel` are world models and do not render in the hand. The approved prop pattern is a `base:weapon` item with `WeaponSprite = <model>` (`Bridge.ReadBookProp`, `Bridge.BucketProp`, `Bridge.WateringCanProp`), or one generic prop whose `WeaponSprite` and `StaticModel` are set at runtime from the contained item's `getStaticModel()`. A hand write alone is not proof of a visible model; the write sequence is the one in item 13.
15. **`pcall` is not proof that an engine method exists.** See **Engine API** under **Execution Order** in `rules/edit-gate.md`.
16. **Engine AnimSets/AnimNodes emit events, not just clips.** Nodes emit `AnimEvent`s (e.g. `AttackCollisionCheck`, `SetVariable`, `AttackOutcome`) that reach the active `State.animEvent` through the state machine. Before claiming an attack/hit-reaction Java callback runs, read the emitting AnimSet node and actiongroup; do not drive state with `changeState`. B42 action-state details are owned by `rules/npc-stats.md`; the control-plane trace is `rules/edit-gate.md` 10a.

#### Forbidden

The diagnosis response shape and the generic diagnosis bans are owned by `rules/console-log.md`. These three are animation-specific:

- Setting a bump type that is not an `AnimSet` node for that character's animset.
- Claiming an animation works when only a bump was set and its condition variables were not.
- Claiming an item is visible in her hand without a `WeaponSprite` or a runtime `setWeaponSprite` proof.
