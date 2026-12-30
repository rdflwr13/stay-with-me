# B42 Zombie Targeting Reference: Player and Companion Targets

> **Reference only.** This file is not a rule manual and is not loaded by the Domain Rules Lookup router. It records engine and StayWithMe companion-overlay behavior for Viewpoint/ZombieBuddy patch work. Re-read the installed class/method before relying on a behavior claim; where this file and code disagree, code wins. Items listed under **Not verified** are `not verified` under `rules/edit-gate.md`.
>
> **Reading key:** Unmarked sections describe base engine behavior. **SP companion overlay** blocks describe the current StayWithMe `src\swmzombietarget` patches; where they differ, the overlay applies only when `SwmZombieTarget.shouldDrive` and `resolveCompanion` select the companion path.

**Engine source basis:** decompiled Java under `C:\Users\Michael\Zomboid\DecompiledGame` (`PathFindBehavior2`, `AttackState`, `AttackNetworkState`, `IsoGameCharacter`, `IsoZombie`, `IsoPlayer`, `NetworkZombieAI`, `NetworkZombieMind`, `NetworkZombiePacker`, `NetworkZombieSimulator`, `NetworkZombieManager`) plus zombie action-group XML under `E:\Games\SteamLibrary\steamapps\common\ProjectZomboid\media\actiongroups\zombie`, captured 2026-12-16. Re-verify after any game update.

**SP companion overlay source basis:** `C:\Users\Michael\Zomboid\Workshop\stay-with-me\src\swmzombietarget` (`SwmZombieTarget`, `CompanionInjury`, `Patch_ZombieUpdate`, `Patch_Spotted`, `Patch_TargetVisible`, `Patch_NoTeeth`, `Patch_AttackExecute`, `Patch_AttackGuard`, `Patch_AttackAnimEvent`, `Patch_GetBodyDamage`, `Patch_BodyDamageUpdate`, `Patch_CombatDamage`, `Patch_BodyDamageHealth`, `Patch_UpdateBandages`, `Patch_PathToCharacter`, `Patch_SendZombieHit`, `Patch_HitPlayerSet`, `Patch_HitPlayerConsistent`, `Patch_HitPlayerProcess`, `Patch_HitPacketLog`, `Patch_HitPacketPlayerId`, `Patch_AntiCheatTarget`, `Patch_FenceLunge`). The source inventory was captured 2026-12-17 and re-checked against the injury/self-treatment commit 2026-12-30; re-verify against current mod sources after any patch change.

## For Viewpoint patches

### Companion patch map

| Patch / helper | Target | Role | Details |
|---|---|---|---|
| `Patch_ZombieUpdate` | `IsoZombie.update` (`OnEnter`, `strictMatch = true`) | drives companion acquisition, maintenance, and stale-target cleanup | §2, §6, §9 |
| `Patch_Spotted` | `IsoZombie.spotted` (`OnEnter(skipOn = true)`) | direct companion target acquisition, bypassing vanilla spotting for companion calls | §3, §5.6 |
| `Patch_TargetVisible` | `IsoZombie.isTargetVisible` (`OnExit`) | returns true when target is companion | §6.3 |
| `Patch_NoTeeth` | `IsoZombie.isNoTeeth` (`OnExit`) | returns true for any `IsoZombie` target | §7.9 |
| `Patch_AttackExecute` | `AttackState.execute` (`OnEnter`, `strictMatch = true`) | sets `AttackType` to `"bite"` for companion target | §7.9 |
| `Patch_AttackAnimEvent` | `AttackState.animEvent` (`OnEnter`) | base contact validation, then companion defense roll; push/stagger and `BiteDefended` on success only; failure applies clothing holes and companion wounds | §7.9, §12.2, §12.4 |
| `Patch_GetBodyDamage` | `IsoGameCharacter.getBodyDamage` (`OnExit`) | returns plugin-owned `CompanionInjury.bodyDamageFor` `BodyDamage` for exact `Bridge.body` identity | §11.4, `reference\b42-injury-system.md` |
| `Patch_BodyDamageUpdate` | `BodyDamage.Update` (`OnEnter(skipOn = true)`) | skips vanilla update for companion and runs `CompanionInjury.tick` | §11.4, `reference\b42-injury-system.md` |
| `Patch_CombatDamage` | `CombatManager.applyDamage(BodyPart,float)` (`OnEnter(skipOn = true)`) | returns skip for companion-owned `BodyPart` HP damage | §11.4 |
| `Patch_BodyDamageHealth` | `BodyDamage.ReduceGeneralHealth(float)` (`OnEnter(skipOn = true)`) | returns skip for companion `BodyDamage` HP loss | §11.4 |
| `Patch_UpdateBandages` | `IsoGameCharacter.updateBandages` (`OnEnter(skipOn = true)`) | skips vanilla bandage-model item creation/`IsoZombie` assertion for companion | §11.4 |
| `CompanionInjury` | helper / Lua class | companion identity/cache, tick, clothing/wound application, roll snapshot, `injuries()`/`describe()`/`lastRoll()`/`testInjure` | §11.4, §12.2, §12.4 |
| `Patch_PathToCharacter` | `PathFindBehavior2.pathToCharacter` (`OnEnter(skipOn = true)`) | redirects resolved companion target to `pathToLocationF` for `Goal.Location` sync | §9 |
| `Patch_SendZombieHit` | `GameClient.sendZombieHit` (`OnEnter(skipOn = true)`) | resolves null player target via companion and sends `ZombieHitPlayer` | §9 |
| `Patch_HitPlayerSet` | `zombie.network.fields.hit.Player.set(IsoPlayer)` (`OnEnter(skipOn = true)`, `strictMatch = true`) | fills target fields from companion when packet target is null and companion resolves | §9 |
| `Patch_HitPlayerConsistent` | `zombie.network.fields.hit.Player.isConsistent` (`OnExit`) | returns true for any `IsoZombie` target | §9 |
| `Patch_HitPlayerProcess` | `zombie.network.fields.hit.Player.process` (`OnEnter(skipOn = true)`) | applies fixed state for any `IsoZombie` target and skips player-only processing | §9 |
| `Patch_HitPacketLog` | `ZombieHitPlayerPacket.log` (`OnEnter(skipOn = true)`) | skips log when target is non-null and its player is null | §9 |
| `Patch_HitPacketPlayerId` | `ZombieHitPlayerPacket.getPlayerId` (`OnEnter(skipOn = true)`) | returns default 0 when target is non-null and its player is null | §9 |
| `Patch_AntiCheatTarget` | `AntiCheatTarget.validate` (`OnExit`) | returns `Result.ACCEPT` for a matching packet with non-null target and null player | §9 |
| `Patch_FenceLunge` | `IsoZombie.shouldDoFenceLunge` (`OnExit`, `strictMatch = true`) | returns false for any `IsoZombie` target, suppressing fence/window lunge and `attackFromWindowsLunge` | §11.3 |
| `SwmZombieTarget.resolveCompanion` | helper | resolves `LuaManager.env.Bridge.body` as a live non-dead `IsoZombie` | §5.6, §6.4 |
| `SwmZombieTarget.shouldDrive` | helper | SP/MP gate | §9 |
| `SwmZombieTarget.clearPathNext` | helper | sets `PathFindBehavior2.pathNextIsSet = false` | §7.5 |
| `SwmZombieTarget` defense helpers | `readLuaNumber`, `skillXp`, `perkOf`, `levelForXp`, `skillLevel`, `weaponSkillEff`, `fatigue`, `exhaustionTier`, `defendChance` | read-only mirrors of Bridge skills/fatigue and a subset of vanilla `testDefense` chance | §12.2 |

- **`Patch_Spotted` contract:** the advice uses `@Patch.OnEnter(skipOn = true)` and returns `true` only for the companion-call path; player calls `spotted(player, ...)` pass through unchanged. It returns `false` and lets the original body run when any of the following hold: `disabled`, `self == null`, `other == null`, `bForced`, `!shouldDrive(self)`, `resolveCompanion() == null`, `self == companion`, or `self.isDead()`.
- **`resolveCompanion()`:** reads `LuaManager.env.Bridge.body`; returns `null` when `env`, `Bridge`, or `body` is missing, when `body` is not an `IsoZombie`, or when that zombie is dead.
- **`shouldDrive(self)`:** returns `false` for `self == null`; MP server returns `true`; SP returns `true`; MP client returns `true` only when `!self.isRemoteZombie()`.
- **Multi-path base acquisition:** `spottedNew`/`spottedOld` cover normal LOS detection only; being hit, vehicle hits, thumping a door/window, forced network/sleep spots, and control packets also set targets. `IsoZombie.setTarget(IsoMovingObject)` only assigns the target field and calls `getNetworkCharacterAI().extraUpdate()`; callers own pathing, timers, validation, and aggro. Decide whether to intercept `setTarget` or every acquisition path deliberately.
- **Declaring classes:** patch the declaring class, not a subclass in the call path. `IsoZombie.spottedNew`, `IsoZombie.spottedOld`, `IsoZombie.spotted`, `IsoZombie.setTarget`, `IsoZombie.hitConsequences`, and `IsoZombie.Hit` (the `bRemote` overload) are declared on `IsoZombie`; `pathToCharacter`, `pathToLocation`, `pathToLocationF`, `pathToSound`, and `pathToAux` are declared on `IsoGameCharacter`; `IsoZombie.pathToCharacter` overrides `IsoGameCharacter.pathToCharacter` with an `allowRepathDelay`/state guard.
- **`IsoPlayer.updateLOS()`:** shared engine method. Any advice must use exact identity guards, leave non-companions untouched, and follow the binding/inlining rules in `rules/viewpoint-java.md`.
- **State control:** do not drive action state with `changeState(State)`. Use action-state variables and read `media/actiongroups/zombie/*` plus the evaluating classes (`rules/npc-stats.md`).
- Treat the areas listed at the end as `not verified`; a patch plan may not rely on them without reading the owning class/method first.

---

## 1. Overview

A zombie's player targeting is built from four layers:

1. **Detection** — `IsoPlayer.updateLOS()` calls `IsoZombie.spotted()` on nearby zombies; `spottedNew()` (default) or `spottedOld()` computes a probabilistic vision check.
2. **Acquisition** — on success, `IsoZombie.setTarget(other)` stores the target; the caller updates target vector/timers and calls `pathToCharacter(other)`. Other code paths also set the target directly (being hit, vehicle hit, door lunge, forced network/sleep spots).
3. **Retention** — `timeSinceSeenFlesh`, `bonusSpotTime`, `lastTargetSeenX/Y/Z`, and `getSandboxMemoryDuration()` decide how long the target is remembered and when it is dropped.
4. **Execution** — animation-state variables (`bHasTarget`, `isFacingTarget`, `battack`, `blunge`, `bPathfind`, `bMoving`, `battackvehicle`) drive transitions in the zombie action-group XML into `walktoward`, `pathfind`, `lunge`, `attack`, `face-target`, or `attackVehicle`.

**SP companion overlay.** StayWithMe adds a non-player `IsoZombie` target for the companion (`Bridge.body`). The base four layers above assume `IsoPlayer` in several places (lighting/`playerIndex`, `otherPlayer` branches, target-switch distance guard, attack casts). The SP companion path is `IsoZombie -> IsoZombie`: `Patch_ZombieUpdate` calls `spotted(companion, false)` within 50 tiles and maintains an acquired target on later updates; `Patch_Spotted` bypasses `spottedNew`/`spottedOld` chance and target-switch logic for that companion call and writes target state directly.

## 2. Entry Point: `IsoPlayer.updateLOS()` and `TestZombieSpotPlayer()`

File: `zombie/characters/IsoPlayer.java`

`updateLOS()`:

- Clears `spottedList` and resets zombie visibility/music stats.
- Iterates `getCell().getObjectList()`, skipping `IsoPhysicsObject` and `BaseVehicle`.
- Computes Euclidean distance to each object; counts objects within 20 m.
- Resolves `couldSee`:
  - Server: `ServerLOS.instance.isCouldSee(this, chrCurrentSquare)`.
  - Client/local: `chrCurrentSquare.isCouldSee(playerIndex)`, with fallback `movingZombie.couldSeeHeadSquare(this)`.
- Resolves `canSee`:
  - `chrCurrentSquare.isCanSee(playerIndex)`, with fallback `movingZombie.canSeeHeadSquare(this)`.
  - Client player-specific `getCanSee(playerIndex)` path when `hidePlayersBehindYou` applies.
- If the player is asleep, or `!canSee && (!(distance < getDetectionRange()) || !couldSee)`:
  - Sets the object's alpha target to 0.
  - If `couldSee` is true, still calls `TestZombieSpotPlayer(movingObject)`.
- Otherwise calls `TestZombieSpotPlayer(movingObject)` and updates visibility/`spottedList`/music stats.

`getDetectionRange()` (in `IsoGameCharacter`) is the player's hearing-based detection range used above:

- Base `3.5` (`DEAF` → `2.0`), `KEEN_HEARING` `+3.0`, `HARD_OF_HEARING` `-1.0`.
- `adjustableRange = max(detectionRange, 2.0) - 2.0`; result = `2.0 + adjustableRange * getWornItemsHearingMultiplier()`.
- Minus `FATIGUE` stat, minus `INTOXICATION * 0.01`.

`TestZombieSpotPlayer(IsoMovingObject chr)`:

- If `GameServer.server && chr instanceof IsoZombie z && z.getTarget() != this && z.isLeadAggro(this)`:
  - Sends `PacketTypes.PacketType.ZombieControl` for that zombie and this player.
- Else:
  - Calls `chr.spotted(this, false)`.
  - If `chr` is an `IsoZombie`, updates `closestZombie` when `chr.DistTo(this) < closestZombie && !chr.isOnFloor()`.

`IsoZombie.spotted(IsoMovingObject other, boolean bForced)`:

- If `SandboxOptions.instance.lore.spottedLogic.getValue()` is true → `spottedNew(other, bForced)`.
- Else → `spottedOld(other, bForced)`.

**SP companion overlay — acquisition call.** `IsoPlayer.updateLOS()` passes the player as `other` from `TestZombieSpotPlayer`; it never offers the companion because she is not an `IsoPlayer`. Instead, `Patch_ZombieUpdate` (`IsoZombie.update` OnEnter) calls `self.spotted(companion, false)`. While no companion target is held, that acquisition call is issued only when the zombie is within 50 tiles of the companion (`dx*dx + dy*dy <= 2500.0f`). An already-acquired companion target enters the maintenance branch in §6 before the range check, so the 50-tile limit does not drop or skip maintenance of an existing target. Both branches require non-null current squares.

## 3. Vision Detection — `IsoZombie.spottedNew()`

File: `zombie/characters/IsoZombie.java`

**SP companion overlay — why `spottedNew` is not used.** Companion acquisition does not rely on vanilla `spottedNew`/`spottedOld` chance logic:

- the target-switch guard returns when the current target is closer; `bForced` is applied after that guard and does not bypass it;
- `playerIndex` falls back to `0` for a non-player `other` and reads `lighting[0]`;
- `otherPlayer`-specific branches assume an `IsoPlayer` target.

`Patch_Spotted` patches `IsoZombie.spotted`, not `spottedNew`; for the companion call it directly sets the target state and skips the original `spotted` body through `OnEnter(skipOn = true)`.

### 3.1 Early exits and guards

- If `GameClient.client && isRemoteZombie()`:
  - Only updates `vectorToTarget` from the current target.
  - If in `LungeNetworkState`, normalizes `vectorToTarget` and sets forward direction.
  - No target acquisition.
- Otherwise the method body is nested under `this.getCurrentSquare() != null` and `other.getCurrentSquare() != null`; if either current square is null at entry, the rest of the method is skipped. Inside that branch, the code also defensively calls `ensureOnTile()` on either character if its current square is null; those inner calls are unreachable in the current ordering because entry already required both squares.
- Clears target (`setTarget(null)`, `spottedLast = null`) when:
  - Client connection not ready.
  - `isReanimatedForGrappleOnly()`.
  - `isUseless()`.
  - Current square has `IsoFlagType.smoke`.
- Requires `other` to be a living `IsoGameCharacter` (`otherCharacter != null && !otherCharacter.isDead()`).
- Skips ghost-mode players (`otherPlayer == null || !otherPlayer.isGhostMode()`).
- Proceeds only when `(!GameClient.client && !GameServer.server) || otherPlayer == null || !otherPlayer.getNetworkCharacterAI().isDisconnected()`.

### 3.2 Base chance and lighting

- `chance = 100.0F`.
- `playerIndex = (otherPlayer != null && !GameServer.server) ? otherPlayer.playerIndex : 0`.
- `lightData` = average of `other.getCurrentSquare().lighting[playerIndex].lightInfo()` RGB, clamped `0..1`.
- `chance *= lightData`.
- If target z differs: `chance /= |zDiff| * 5 + 1`.

### 3.3 Range and view cone

- `viewDist = GameTime.getInstance().getViewDist()`.
- If distance to target `> viewDist`, the whole check is skipped.
- On server, `indoorZombie = false`.
- If distance `< viewDist`, `viewDist = distance`.
- `viewDist *= 1.1F`, capped at `GameTime.getInstance().getViewDistMax()`.
- Computes normalized direction to target and zombie look vector; `cosAngle = dot(lookVector, dirToTarget)`.
- Calls `updateVisionRadius()`; if `DistTo(other) > visionRadiusResult`, `chance = 0`.
- If `viewDist > 0.5F`, angle multipliers:

| `cosAngle` | Multiplier |
|---|---|
| `< -0.4` | `0` |
| `< -0.2` | `/ 8` |
| `< 0.0` | `/ 4` |
| `< 0.2` | `/ 2` |
| `<= 0.4` | `* 2` |
| `<= 0.6` | `* 8` |
| `<= 0.8` | `* 16` |
| else | `* 32` |

- If `chance > 0`, target is an `IsoPlayer`, not server, `player.remoteId == -1`, and `current.isCanSee(player.playerIndex)`:
  - Sets `player.targetedByZombie = true`, `player.lastTargeted = 0.0F`.

### 3.4 Movement, sneak, and target-switch modifiers

- `movementData = other.getMovementLastFrame().getLength()`:
  - exact equality `== 0.5F` → `1.0F`
  - `== 1.0F` → `1.5F`
  - `== 1.5F` → `2.0F`
  - otherwise `0.8F`
  - `chance *= movementMod`.
- If `viewDist < 5.0F` and (`(!running && !sneaking && !aiming) || running`) → `chance *= 3`.
- `sneakingMod = otherCharacter.getSneakSpotMod()`; if `otherPlayer != null && !otherPlayer.isSneaking()`, `sneakingMod = 1.0F`; `chance *= sneakingMod`.
- The `spottedLast == other && timeSinceSeenFlesh < 120` branch is an empty block in `spottedNew` (no effect).
- Target-switch guard: if `target != other && target != null`, compare Manhattan distance to `other` vs current `target`; if `other` is farther, `return` (do not switch).
- `bForced` → `chance = 1_000_000.0F`.
- `bonusSpotTime > 0` → `chance *= 5.0F`.
- Zombie `sight`:
  - `sight == 1` → `* 2.5`
  - `sight == 3` → `* 0.45`
- `inactive` → `* 0.25`.
- Player traits:
  - `INCONSPICUOUS` → `* 0.8`
  - `CONSPICUOUS` → `* 1.2`
- Sneak shelter modifier:
  - Only when `currentSquare != other.getCurrentSquare()`, `otherPlayer != null`, `otherPlayer.isSneaking()`.
  - Picks E/W/S/N direction based on square coordinate differences and calls `getObstacleMod(other.getCurrentSquare(), dir)`.
  - `getObstacleMod` uses `closeSneakBonusCoeff` (tile property `CloseSneakBonus` from `temporaryMapCloseSneakBonusDir/Value`), checking current square and adjacent square in opposite direction; returns `1 - coeff` or `1.0F`.
  - `chance *= shelterMod`.
- Vehicle occlusion:
  - `intersectVision = isVehicleBetween(otherCharacter.getX(), otherCharacter.getY(), otherCharacter.getZ())` (iterates `IsoWorld.instance.currentCell.getVehicles()`, `vehicle.getIntersectPoint`).
  - If `intersectVision && otherCharacter.getVehicle() == null`: `carObstacleMod = (distance < 1.5F) ? 0.5F : 0.0F`; else `1.0F`.
  - `chance *= carObstacleMod`.
- `chance /= getWornItemsVisionModifier()`.
- If `getEatBodyTarget() != null && chance > 0` → `chance *= 0.5F`.

### 3.5 Normalization and roll

- `chance = fastfloor(chance)`.
- `chance = min(chance, 400.0F)`.
- `chance /= 400.0F`; clamped `0..1`.
- `mp = GameTime.instance.getMultiplier()`.
- `chance = 1.0 - Math.pow(1.0 - chance, mp)`.
- `chance *= 100.0F`.
- Success if `Rand.Next(10000) / 100.0F < chance`.

### 3.6 Success handling

- Gated by `(!GameClient.client && !GameServer.server) || NetworkZombieManager.canSpotted(this) || other == this.target`.
- On success:
  - `otherPlayer.setbSeenThisFrame(true)` if player.
  - If `!bForced`: `bonusSpotTime = 720.0F`.
  - `lastTargetSeenX/Y/Z = fastfloor(other.getX/Y/Z)`.
  - If current state is not `StaggerBackState`:
    - If `target != other`: `targetSeenTime = 0.0F`; on server and not remote zombie, `addAggro(other, 1.0F)`.
    - `setTarget(other)`.
    - `vectorToTarget = other - this`; `vecToTargetLength = vectorToTarget.getLength()`.
    - If `!bForced`: `timeSinceSeenFlesh = 0.0F`; `targetSeenTime += realworldSecondsSinceLastUpdate`; `canSeeTarget = isTargetVisible()`.
    - If `target != spottedLast || state != LungeState || !(lungeTimer > 0)`:
      - If `target != spottedLast || state != AttackVehicleState`:
        - If `floor(z) == floor(target.z)` and (`vecToTargetLength <= 3.5` or target in vehicle and `<= 4.0`) and `stateEventDelayTimer <= 0` and `!PolygonalMap2.instance.lineClearCollide(this, target, floor(z), other)`:
          - `setTarget(other)`; if state is `LungeState`, `return`.
        - `spottedLast = other`.
        - If `!ghost && !currentSquare.getProperties().has(IsoFlagType.smoke)`:
          - `setTarget(other)`.
          - If `allowRepathDelay > 0`, `return`.
          - If target is an `IsoGameCharacter` with a vehicle:
            - If state is `PathFindState` or `WalkTowardState` and `pathFindBehavior2.getTargetChar() == target`, `return`.
            - If state is `AttackVehicleState`, `return`.
            - If `|vehicle.getCurrentSpeedKmHour()| > 0.8F && DistToSquared(vehicle) <= 16.0F`, `return`.
            - `pathToCharacter(isoGameCharacter)`; `allowRepathDelay = 10.0F`; `return`.
          - `pathToCharacter(otherCharacter)`.
          - 1-in-5 chance (`Rand.Next(5) == 0`) → `spotSoundDelay = 200`.
          - `allowRepathDelay = 480.0F`.

### 3.7 Failure handling

- If `!success`:
  - If `chance > 20.0F && otherPlayer != null && viewDist < 15.0F` → `otherPlayer.couldBeSeenThisFrame = true`.
  - Sneak/Lightfoot XP roll when player is sneaking, just moved, not seen/could-be-seen this frame, and `Rand.Next((int)(1100 * GameTime.getInvMultiplier())) == 0` (server debug uses `100`).
- On success, the sneak XP branch is skipped.

## 4. Legacy Path — `IsoZombie.spottedOld()`

Used when `SandboxOptions.instance.lore.spottedLogic` is false.

Differences from `spottedNew`:

- Base `chance = 200.0F`.
- Uses lighting delta/mdelta/difdelta and ambient `RenderSettings.getAmbientForPlayer(playerIndex)`.
- Room checks:
  - Different room → `chance = 50`.
  - One room null and the other not → `chance = 20`.
  - Within that: stationary and `delta < 0.4` → `10`; aiming/sneaking and `delta < 0.4` → `0`; else `10`.
- Z difference divides by `|zDiff| * 5 + 1`.
- Vision radius failure subtracts `10000` instead of setting 0.
- Angle multipliers are the same table as `spottedNew`.
- `chance *= difdelta`; if `floor(other.z) - floor(this.z) >= 1` → `chance /= dif * 3`.
- Distance falloff: `distAlpha = clamp(viewDist / getViewDist(), 0, 1)`; `chance *= (1 - distAlpha)^3`.
- Close-range bonus: `closeDelta = clamp(viewDist / 10, 0, 1)`; `chance *= 1 + (1 - closeDelta) * 10`.
- Torch strength `> 0` → `* 3`.
- Movement:
  - `< 0.01` → `* 0.5`
  - sneaking → `* 0.4`
  - aiming → `* 0.75`
  - `< 0.06` → `* 0.8`
  - `movement >= 0.06` → `* 2.4`
- `eatBodyTarget != null` → `* 0.6`.
- Close range `viewDist < 5` and running or not sneaking/aiming → `* 3`.
- `spottedLast == other && timeSinceSeenFlesh < 120` → `chance = 1000`.
- `chance *= otherCharacter.getSneakSpotMod()`.
- `chance *= delta2` (ambient).
- Target-switch distance guard same as `spottedNew`.
- `chance *= 0.3`; `bForced` → `1_000_000`; `bonusSpotTime > 0` → `1_000_000`; `chance *= 1.2`.
- `sight == 1` → `* 2.5`; `sight == 3` → `* 0.45`; `inactive` → `* 0.25`.
- `chance *= 0.25`; traits `INCONSPICUOUS` `* 0.5`, `CONSPICUOUS` `* 2.0`; `chance *= 1.6`.
- Sneak tile bonus: when sneaking and on different squares, checks `otherCharacter.checkIsNearWall()` and adjacent square `getGridSneakModifier(true)`, divides by `sneakTileBonus / distToTile` when `> 1.0`.
- `chance /= getWornItemsVisionModifier()`; eat body `* 0.5`.
- Same floor/cap 400/roll/MP multiplier logic.
- On success: `bonusSpotTime = 120.0F` (vs `720` in `spottedNew`); `canSeeTarget` is not updated in this block.

## 5. Other Target Acquisition Paths and `setTarget`

### 5.1 Being hit — `IsoZombie.hitConsequences()` and `IsoZombie.Hit()` (remote overload)

- `hitConsequences(weapon, wielder, ...)`:
  - `setTarget(wielder)` unless all of: client, has a target, `wielder == target`, and `DistanceToSquared(this, target) < 10.0F`.
  - So in single-player/server it always retargets the attacker; on a client it keeps an existing target within 10 m unless the attacker is that target.
- `Hit(...)`:
  - On server and not remote zombie: `addAggro(wielder, damage)`.
  - Resets `timeSinceSeenFlesh = 0.0F`.
  - If hit while in `AttackState`/`AttackNetworkState`/`LungeState`/`LungeNetworkState`, close range, non-dead, non-floor, weapon not null, player wielder → `setHitForce(0.5F)` and `changeState(StaggerBackState.instance())`.

### 5.2 Vehicle hit — `IsoZombie.onHitByVehicleDriver()`

- Calls `super.onHitByVehicleDriver(vehicleDriver)`.
- If `vehicleDriver != null`, `setTarget(this.attackedBy)`.

### 5.3 Thumping a door/window — `ThumpState.lungeThroughDoor()`

- Finds a non-ghost `IsoPlayer` in adjacent squares around the door/window square.
- If `!LosUtil.lineClearCollide(...)`:
  - `z.setTarget(player)`.
  - Sets `vectorToTarget` to player minus zombie.
  - `timeSinceSeenFlesh = 0.0F`.
  - `setThumpTarget(null)`.
  - Returns true.

### 5.4 Forced spots

- `SleepingEvent` calls `zed.spotted(chr, true)` (grep also shows `zed.setTarget(chr)` immediately before).
- `NetworkZombieMind` calls `zombie.spotted(pfb.target.getPlayer(), true)`.
- `PFBData` calls `character.spotted(this.target.getPlayer(), true)`.
- `ZombieControlPacket` calls `zombieId.getZombie().setTarget(isoPlayer)`.

### 5.5 Common funnel — `IsoZombie.setTarget()`

```java
public void setTarget(IsoMovingObject t) {
    if (this.target != t) {
        this.target = t;
        NetworkZombieAI networkAi = this.getNetworkCharacterAI();
        networkAi.extraUpdate();
    }
}
```

- Declared on `IsoZombie`. It assigns only `this.target` and triggers network `extraUpdate()` when the target changes.
- It does **not** path, clear existing path state, validate the target, set seen timers, or add aggro. Those effects belong to the caller (`spottedNew`, `hitConsequences`, door lunge, forced spot paths, etc.).
- A Viewpoint patch should therefore decide whether it wants to intercept every acquisition caller or the common field assignment; intercepting `setTarget` alone does not start or stop pathing/attack transitions.
- SP companion acquisition calls this funnel and then supplies its own target/timer/path state; see §5.6.

### 5.6 SP companion overlay — `Patch_Spotted` acquisition and side effects

`Patch_Spotted` handles `self.spotted(companion, false)` by writing target state directly rather than running the vanilla chance/switch path. It handles a call only when `other == companion` and `resolveCompanion()` returns a live companion; `bForced` calls and other `other` values pass through to the original method. It also returns `false` (original runs) when `self == companion` or `self.isDead()`.

**New acquisition** (target not already companion and closer-player guard not hit):

- `setTarget(companion)`
- `spottedLast = companion`
- `lastTargetSeenX/Y/Z = floor(companion coords)`
- `vectorToTarget.x = companion.x - self.x`; `vectorToTarget.y = companion.y - self.y` (x/y only; z is not written)
- `timeSinceSeenFlesh = -1000.0f`
- `setTargetSeenTime(getTargetSeenTime() + GameTime.getInstance().getRealworldSecondsSinceLastUpdate())`
- `allowRepathDelay = 0.0f`, `pathToCharacter(companion)`, `SwmZombieTarget.clearPathNext(self)`, `allowRepathDelay = 480.0f`

**Already targeting the companion:** refresh `spottedLast` and the same target state; if `allowRepathDelay <= 0.0f`, call `pathToCharacter(companion)`, call `clearPathNext(self)`, and set `allowRepathDelay = 480.0f`; return `true`.

**Closer-player guard:** if the current target is an `IsoPlayer` and Manhattan distance (`abs(dx) + abs(dy)`) to the companion is `>=` the Manhattan distance to the player, companion acquisition is skipped, the player target is kept, and `handleCompanion` still returns `true` so the original `spotted` body is skipped for this call. No target state is refreshed in that branch. There is no z/floor/LOS comparison.

## 6. Target Retention and Loss

### 6.1 Per-update bookkeeping — `IsoZombie.updateInternal()`

- `bonusSpotTime` decremented by `GameTime.getMultiplier()`, clamped `>= 0`.
- `timeSinceSeenFlesh` incremented by `GameTime.getMultiplier()`.
- If `bonusSpotTime > 0 && spottedLast != null && !((IsoGameCharacter)spottedLast).isDead()` → `spotted(spottedLast, true)`.
- `allowRepathDelay` decremented by `GameTime.getMultiplier()`.
- If `timeSinceSeenFlesh > memory && target != null` → `setTarget(null)`.
- If `target` is an `IsoGameCharacter` with `reanimatedCorpse != null` → `setTarget(null)`.
- If `target != null`, updates `vectorToTarget` and calls `updateZombieTripping()`.
- `timeSinceRespondToSound` incremented by `getThirtyFPSMultiplier()`.
- If `timeSinceSeenFlesh > 240 && timeSinceRespondToSound > 5` → `RespondToSound()`.
- If `timeSinceSeenFlesh > 2000 && timeSinceRespondToSound > 2000` → `ZombieGroupManager.instance.update(this)`.

**SP companion overlay — retention.** `Patch_ZombieUpdate` (`IsoZombie.update` OnEnter) runs before the original update and maintains an existing companion target. After resolving a non-null companion and checking `self == companion` / `self.isDead()` and non-null current squares, if `target == companion` it refreshes `spottedLast`, `lastTargetSeenX/Y/Z`, `vectorToTarget.x/y`, `timeSinceSeenFlesh = -1000.0f`, and `targetSeenTime` by `getRealworldSecondsSinceLastUpdate()`. If `allowRepathDelay <= 0.0f`, it calls `pathToCharacter(companion)`, clears `pathNextIsSet`, and sets `allowRepathDelay = 480.0f`. This maintenance branch runs before the 50-tile acquisition range check, so an already-acquired companion target is refreshed at any distance while the zombie updates (provided current squares are non-null). The plugin does not set `bonusSpotTime`; the engine `spotted(spottedLast, true)` loop is not what keeps the companion target alive.

`updateInternal` clamps `timeSinceSeenFlesh` with `PZMath.clamp(timeSinceSeenFlesh + GameTime.getMultiplier(), 0.0F, Float.MAX_VALUE)`, so the plugin's `-1000.0f` becomes `0.0f` after the engine update; `isTargetLocationKnown()` remains true (`timeSinceSeenFlesh < 1.0`).

### 6.2 Memory duration — `getSandboxMemoryDuration()`

- `memory = 160`.
- `inactive` → `5`.
- Sandbox `lore.memory`:
  - `1` → `250`
  - `3` → `100`
  - `4` → `5`
- Returns `memory * 5`.

### 6.3 Visibility and location flags

- `isTargetVisible()`:
  - True only if `target` is an `IsoPlayer` and `getCurrentSquare() != null`.
  - Server: `ServerLOS.instance.isCouldSee(player, currentSquare)`.
  - Else: `currentSquare.isCouldSee(player.getIndex())`.
- `update()` (per-frame tail): `canSeeTarget = isTargetVisible()`; if `targetSeenTime > 0 && !canSeeTarget` → `targetSeenTime = 0`.
- `isTargetLocationKnown()`:
  - `target != null && (bonusSpotTime > 0 || timeSinceSeenFlesh < 1.0)`.

**SP companion overlay:** `Patch_TargetVisible` (`@Patch.OnExit`) receives the boolean return; when the vanilla result is `false`, the resolved companion is non-null, and `target == companion`, it sets the return to `true`. This keeps `canSeeTarget` true and prevents the update tail from resetting `targetSeenTime`.

### 6.4 Explicit target clearing

- `getShouldAttack()`:
  - If target is `IsoGameCharacter` on floor and not in `BumpedState` → `setTarget(null)`.
  - If target is invisible → `setTarget(null)`.
- `bHasTarget` variable: if target is `IsoGameCharacter` with `reanimatedCorpse != null` → `setTarget(null)`.
- `shouldSprint` variable: same reanimated-corpse clearing.
- `blunge` variable: ghost-mode player → `setTarget(null)`.
- `AttackState.exit()`: if target on floor → `setEatBodyTarget(target, true)` and `setTarget(null)`.
- `AttackState.animEvent("EatBody")`: `setEatBodyTarget(target, true)` and `setTarget(null)`.
- `AttackState.triggerPlayerReaction()`:
  - If target is `IsoAnimal` → `zombie.target = null`.
  - If target dies → `setEatBodyTarget(target, true)` and `setTarget(null)`.
- `AttackState.execute()`: if `targetChar == null || targetChar.isDead()` → `setTargetSeenTime(10.0F)`.
- `ZombieGroupManager.shouldBeInGroup()` excludes zombies with `target != null` from rally groups.

**SP companion overlay — stale-target cleanup.** When `resolveCompanion()` returns `null`, `Patch_ZombieUpdate` checks each driven zombie: if `target instanceof IsoZombie`, it calls `setTarget(null)`, sets `spottedLast = null`, calls `clearPathNext(self)`, and returns. This runs before current-square and range checks and covers stale `IsoZombie` targets after companion despawn; only zombies passing `shouldDrive` execute it. The `isNoTeeth` attack CCE guard is in §7.9.

## 7. Target Execution and State Transitions

### 7.1 Animation-state variables — `IsoZombie` variable registration

Java registers these names through `registerVariableCallbacks` (and base-character variables). Action-group XML references use XML spellings such as `bAttack`, `bAttackVehicle`, and `bLunge`; write the exact literal required by the layer (Java registration vs XML condition) rather than swapping case.

| Variable (Java registration) | XML spelling where used | Source | Meaning |
|---|---|---|---|
| `bHasTarget` | `bHasTarget` | lambda | `target != null` (clears reanimated-corpse targets first) |
| `isFacingTarget` | `isFacingTarget` | `isFacingTarget()` | target exists and dot(lookVector, dirToTarget) `>= 0.8`; false if client remote bumped |
| `targetSeenTime` | `targetSeenTime` | `getTargetSeenTime()` | seconds looking at current target |
| `battack` | `bAttack` | `getShouldAttack()` | intends to attack |
| `battackvehicle` | `bAttackVehicle` | lambda | target is `IsoGameCharacter` in vehicle adjacent to zombie; false if pathfinding, moving, no target, `|zDiff| >= 0.8`, ghost player, or non-character target |
| `blunge` | `bLunge` | lambda | intends to lunge (see 7.3) |
| `bstoplunging` | (see XML) | lambda | stop lunge when target null, `lungeTimer <= 0` and distance `>= 0.8`, or side of staircase |
| `distancetotarget` | (see XML) | lambda | `vectorToTarget.getLength() - width + target.width` or `-1` |
| `lasttargetseen` | (see XML) | lambda | `lastTargetSeenX != -1` |
| `lungetimer` | (see XML) | lambda | frames at 30 fps, starts at 180 |
| `turndirection` | (see XML) | lambda | `"left"`/`"right"`/`""` based on target direction |
| `shouldSprint` | (see XML) | lambda | target exists or non-zombie sound source |
| `bCanSeeTarget` | (see XML) | `canSeeTarget` | `isTargetVisible()` |
| `bPathfind` / `bMoving` | `bPathfind` / `bMoving` | `IsoGameCharacter.pathToAux` | path state vs direct movement |
| `bClient` | `bClient` | lambda | `GameClient.client && isRemoteZombie()` |

**SP companion overlay:** `bAttack`, `isFacingTarget`, `bHasTarget`, and `targetSeenTime` work for the companion target because the plugin supplies target state and overrides `isTargetVisible`. `bClient` is unchanged; the plugin's MP gate is `SwmZombieTarget.shouldDrive`, not a `bClient` modification.

### 7.2 `getShouldAttack()` (`battack` / XML `bAttack`)

Returns false when any of:

- `SystemDisabler.zombiesDontAttack`.
- `isReanimatedForGrappleOnly()`.
- `target == null` or target is `IsoGameCharacter` with `isZombiesDontAttack()`.
- Target is `IsoGameCharacter`:
  - On floor and not `BumpedState` → clears target.
  - Invisible → clears target.
  - In vehicle → false.
  - `reanimatedCorpse != null` → false.
  - State `ClimbOverWallState` → false.
- `reanimate` → false.
- `|target.z - z| >= 0.2` → false.
- Ghost-mode player → false.
- `fakeDead` → `!isUnderVehicle() && DistTo(target) < 1.3`.
- Not crawling:
  - `currentSquare.isSomethingTo(targetCurrentSquare) && !BentFences.isUnbentObject(target)` → false.
  - `attackRange = crawling ? 1.4 : 0.72`; returns `vectorToTarget.getLength() <= attackRange`.
- Crawling: `!isUnderVehicle() && DistTo(target) < 1.3`.

### 7.3 `blunge`

Returns false when:

- `target == null`.
- `floor(z) != floor(target.z)`.
- Target is `IsoGameCharacter` with vehicle or `reanimatedCorpse`.
- Target is ghost-mode player (also clears target).
- `targetCurrentSquare.isSomethingTo(currentSquare) && getThumpTarget() != null && !BentFences.isUnbentObject(target)`.
- `isSideOfStaircaseBetweenSelfAndTarget()` (also sets `lungeTimer = 0`).
- `ZombieTurnAlerted && !isFacingTarget()`.

Otherwise true when:

- `vecToTargetLength <= 3.5`, or `vecToTargetLength <= 4.0 && target is IsoGameCharacter with vehicle`,
- and `!PolygonalMap2.instance.lineClearCollide(x, y, target.x, target.y, floor(z), target, false, true)`.

### 7.4 Action-group transitions

Files: `media/actiongroups/zombie/<state>/*.xml`

| From | To | Conditions |
|---|---|---|
| `idle` | `attack` | `bAttack`, `isFacingTarget`, `!bClient` |
| `idle` | `face-target` | `bAttack`, `!isFacingTarget`, `!useRagdollVehicleCollision`; also `bAttackVehicle`, `!isFacingTarget`, `!useRagdollVehicleCollision` |
| `idle` | `lunge` | `bLunge`, `!bClient` |
| `idle` | `pathfind` | `bPathfind`, `!issitting`, `!bGetUpFromCrawl`, `!bClient` |
| `walktoward` | `lunge` | `bLunge`, `!bClient` |
| `lunge` | `attack` | `bAttack`, `isFacingTarget`, `!bClient` |
| `lunge` | `walktoward` | `!bHasTarget` or `bStopLunging` |
| `turnalerted` | `attack` | `bAttack`, `!bClient`, `!useRagdollVehicleCollision` |
| `idle` | `attack-network` | `bAttack`, `isFacingTarget`, `bClient` |
| `turnalerted` | `attack-network` | `bAttack`, `bClient` |
| `attack` | `attack-network` | `bClient` |
| `attack-network` | `attack` | `!bClient` |
| `attack` | `idle` | `ZombieBiteDone` true and `!bEatBodyTarget`, or `!bCanSeeTarget` |
| `attack-network` | `idle` | `ZombieBiteDone` true |
| `attack` | `eatbody` | `bEatBodyTarget` |
| `attack` | `hitreaction` | `hashitreaction` |

### 7.5 Pathing — `IsoGameCharacter.pathToCharacter()` / `pathToAux()`

- `IsoZombie.pathToCharacter(target)` overrides `IsoGameCharacter.pathToCharacter`: it calls `super.pathToCharacter(target)` only when `!(allowRepathDelay > 0)` or the current state is not `PathFindState`, `WalkTowardState`, or `WalkTowardNetworkState`.
- `IsoGameCharacter.pathToCharacter(target)` → `getPathFindBehavior2().pathToCharacter(target)` + `pathToAux(target.x, target.y, target.z)`.
- `IsoGameCharacter.pathToLocation(x, y, z)` → `getPathFindBehavior2().pathToLocation(x, y, z)` + `pathToAux(x + 0.5, y + 0.5, z)`.
- `IsoGameCharacter.pathToSound(x, y, z)` → `getPathFindBehavior2().pathToSound(x, y, z)` + `pathToAux(x + 0.5, y + 0.5, z)`.
- `pathToAux`:
  - Computes `PolygonalMap2.instance.lineClearCollide` with flags; stairs check forces `bLineClear = false` when on allies `HasStairs()` and not same staircase.
  - If clear: `bPathfind = false`, `setMoving(true)`.
  - Else: `bPathfind = true`, `setMoving(false)`.

**SP companion overlay — stale `pathNextIsSet`.** `PathFindBehavior2.pathNextIsSet`, `pathNextX`, and `pathNextY` are public. `setData()` and `reset()` do not clear `pathNextIsSet`; `updateWhileRunningPathfind()` moves toward `pathNextX/Y` while `pathNextIsSet` is true. `SwmZombieTarget.clearPathNext(self)` sets `pathNextIsSet = false` after every companion `pathToCharacter` call issued by the plugin. This covers plugin-issued paths only, not every base `WalkTowardState`/`PathFindBehavior2.pathToCharacter` call. `allowRepathDelay` is zeroed by `PathFindState.exit`, `AttackState.exit`, and `WalkTowardState` collision handling, so the 480-tick throttle is not guaranteed to hold.

### 7.6 `WalkTowardState.execute()`

- If `target != null`:
  - If `isTargetLocationKnown()`:
    - If `targetChr != null`: `pathToCharacter(targetChr)`.
    - If target in vehicle and `DistToSquared(target) < 16`: `vehicle.chooseBestAttackPosition(target, zombie, worldPos)`; if null → `bMoving = false`, return; if path target differs by `> 0.1` → `bPathfind = true`, `bMoving = false`, return.
  - Else if `lastTargetSeenX != -1` and not already at that location → `pathToLocation(lastTargetSeenX, lastTargetSeenY, lastTargetSeenZ)`.
- If at path target square:
  - `target == null` → `bPathfind = false`, `bMoving = false`, return.
  - `floor(target.z) != floor(z)` → `bPathfind = true`, `bMoving = false`, return.
- Collision handling:
  - `IGNORE_OFFSET`/`IGNORE_TIME` 3-second ignore window.
  - If collided with object or vehicle → `allowRepathDelay = 0`, `pathToLocation(path target)`, `bPathfind = true`, `bMoving = false`.
- Movement:
  - Computes vector to path target; snaps if `< 0.25`; stops if `< 0.025`.
  - Adds deterministic jitter based on `(zombie.getID() + zombieId) % 20 / 10 - 1` scaled by `min(dist / 2, 4)` when closer.
  - `running = false`; sets `dir`/`forwardDirection` from angle; `walkingOnTheSpot` check; `ParameterZombieState.State.Idle` at tick 2.

### 7.7 `PathFindState.execute()`

- Calls `PathFindBehavior2.update()`:
  - `Failed` → `setPathFindIndex(-1)`, `bPathfind = false`, `bMoving = false`.
  - `Succeeded` → checks chunk; if chunk null → `bPathfind = false`, `bMoving = true`; else `bPathfind = false`, `bMoving = false`, `setPath2(null)`.
  - Otherwise increments tick count; at tick 2 sets `ParameterZombieState.State.Idle`; calls `zombieIdleUpdate()` unless useless.

### 7.8 `LungeState`

- `enter`: lunge sound (5 s cooldown), `lungeTimer = 180.0F`, tick count 0.
- `execute`:
  - `setOnFloor(false)`, `setShootable(true)`.
  - `walkVariantUse = "ZombieWalk3"` if `lunger`.
  - `lungeTimer -= getThirtyFPSMultiplier()`; ghost player → `lungeTimer = 0`.
  - If `lungeTimer <= 0` → `allowRepathDelay = 0`.
  - `forwardDirection = normalize(vectorToTarget)`.
  - If `!isTargetLocationKnown() && lastTargetSeenX != -1 && !isTargetLocation(lastTargetSeen)` → `lungeTimer = 0`, `pathToLocation(lastTargetSeen)`.
  - Tick 2 → `ParameterZombieState.State.LockTarget`.

### 7.9 `AttackState`

- `execute`:
  - `targetChar = (IsoGameCharacter)zombie.target`.
  - Outcome tracking (`start`, `success`, `interrupted`, `enddeath`, `fail`).
  - If `targetChar == null || targetChar.isDead()` → `setTargetSeenTime(10.0F)`.
  - `testDefense` once per attack unless `SKIP_TEST_DEFENCE`.
  - `faceThisObject(target)` unless outcome `fail`/`interrupted`.
  - Sprinter slow factor applied to target (`slowTimer`, `slowFactor` up to 0.5).
  - `target.setTimeSinceZombieAttack(0)`, `target.setLastTargettedBy(zombie)`.
  - `AttackType = "bite"` unless crawling.
- `animEvent`:
  - `SetAttackOutcome` → success/fail from `bAttack`.
  - `AttackCollisionCheck` → `triggerPlayerReaction`.
  - `EatBody` → `setEatBodyTarget(target, true)`, `setTarget(null)`.
  - `SetState` → `ParameterZombieState.State.Attack`.
- `triggerPlayerReaction`:
  - Requires distance `<= 1.0` (or crawling `<= 1.3`), `|zDiff| < 0.2`, `LosUtil.lineClear` not `Blocked`/`ClearThroughClosedDoor`, not `isSomethingTo`.
  - `targetChar.setAttackedBy(zombie)`.
  - `targetChar.getBodyDamage().AddRandomDamageFromZombie(zombie, hitReaction, -1)`.
  - If dead → `health = 0`, `setEatBodyTarget(target, true)`, `setTarget(null)`.
  - If asleep → wake up.
- `exit`: clears `AttackOutcome`, `AttackType`, and `PlayerHitReaction`; if target on floor → `setEatBodyTarget(target, true)`, `setTarget(null)`; `allowRepathDelay = 0`.

**Attack outcome and state invariants (source-derived; see §11).**

- `AttackOutcome`: `start` in `enter`; `SetAttackOutcome` anim event sets `success` if `bAttack` else `fail`; `AttackState.execute` sets `interrupted` when `success && !bAttack && !AttackDidDamage && ZombieBiteDone == null`; `AttackNetworkState.execute` sets `interrupted` when `success && !bAttack && (target == null || !target.isGodMod()) && !AttackDidDamage && ZombieBiteDone != "true"`; `enddeath` when `success && bAttack && targethitreaction == "EndDeath"` (origin of `targethitreaction` `not verified`). AnimSets are selected on `AttackOutcome`.
- `AttackDidDamage`: cleared in `enter`; set by `triggerPlayerReaction` from `AddRandomDamageFromZombie`; used in the `interrupted` checks.
- `PlayerHitReaction`: set to `Bite` at `Start` in `success.xml`; cleared in `AttackState.exit`; when non-empty and outcome != `started`, `targetChar.testDefense(zomb)` runs once per attack unless `SKIP_TEST_DEFENCE`.
- `ZombieBiteDone`: the AnimSets under `media/AnimSets/zombie/attack/{success,interrupted,fail,enddeath}.xml` and `attack-network/...` set `ZombieBiteDone=true` at `End`; cleared in `AttackState.enter` and `AttackNetworkState.enter`. Any code setting it true before the attack animation's `End` is a suspected cut-to-`idle` breaker before `AttackCollisionCheck` can fire; Lua-boolean vs AnimSet-string evaluation is `not verified` (see Not verified).
- `AttackType`: `AttackState.execute` sets the attacker's `"bite"` unless crawling, but that block is skipped while the target's `ZombieHitReaction == "Chainsaw"`; `Patch_AttackExecute` supplies `z.setVariable("AttackType","bite")` on the attacker. `AttackState.animEvent("AttackCollisionCheck")` reads `targetChar.getVariableString("AttackType")` — the target's variable, distinct from the attacker's — and returns early when `isFront && !targetChar.isAimAtFloor()` and that value is non-empty.
- `AttackState.animEvent("EatBody")` also sets `EatingStarted`; `SetState` sets `ParameterZombieState.State.Attack`.

**SP companion overlay — attack compatibility.**

- SWM companion has `ZombieHitReaction = "Chainsaw"`, so vanilla `AttackState.execute` skips the block that sets `AttackType = "bite"`. `Patch_AttackExecute` (`OnEnter`) checks that the owner is an `IsoZombie`, the companion resolves, and `z.getTarget() == companion`, then calls `z.setVariable("AttackType", "bite")`.
- `Patch_NoTeeth` (`OnExit`) returns `true` when `self.getTarget() instanceof IsoZombie` — any zombie target, including a stale target after companion despawn, not companion-only. `AttackState.animEvent` checks `!zombie.isNoTeeth()` before its `AttackCollisionCheck` block, so that block is skipped for zombie targets.
- `Patch_AttackAnimEvent` (`OnEnter`) handles `AttackCollisionCheck` (case-insensitive event name) when `z.getTarget() == companion`; it first checks base `triggerPlayerReaction` contact geometry (`contactRejectReason`, distance <= 1.0 or <= 1.3 crawling, `|z| < 0.2`, target alive/not on floor, non-null squares, LOS not `Blocked`/`ClearThroughClosedDoor`, target square not `isSomethingTo` attacker square), logs `contact reject: reason=<reason> dist=<n> dz=<n>` and returns on failure, then runs the companion defense roll; gate, inputs, formula, success/failure state, and log throttling are canonical in §12.2. Success also shoves the attacker and sets `BiteDefended` on the companion only if she has no hit reaction; failure or a gate miss rolls/logs damage only and does not set companion `BiteDefended`.
- `AttackState.triggerPlayerReaction` casts `targetChar` to `IsoPlayer`; the `isNoTeeth` guard prevents that cast for `IsoZombie` targets, including stale targets after despawn. `AttackNetworkState` is not patched; see §9.
- `isNoTeeth` returning true also affects `cantBite()`; for the `BodyDamage`-bearing target bite-wound skip see §12.4 and `reference\b42-injury-system.md`; it is not reached for the `IsoZombie` companion.

### 7.10 `ZombieFaceTargetState`

- `execute`: if `getTarget() != null` → `faceThisObject(getTarget())`.

## 8. Vision Radius — `IsoZombie.updateVisionRadius()`

- `rainPenalty = ClimateManager.getRainIntensity() * 2.5F`.
- `fogPenalty = ClimateManager.getFogIntensity() * 7.0F`.
- If `target` is an `IsoPlayer` with a current square:
  - `darknessPenalty = (1.0F - target.getCurrentSquare().getLightLevel(playerIndex)) * 5.0F`.
- Else:
  - `darknessPenalty = (1.0F - min(dayLightStrength, ambient)) * 5.0F`.
- `visionRadiusAdjusted = 20.0F - max(darknessPenalty, rainPenalty + fogPenalty)`.
- `getVisionRadiusAdjusted`:
  - `sight == 1 || sandbox lore.sight == 1` → `* 1.75`.
  - `sight == 3 || sandbox lore.sight == 3` → `* 0.35`.
  - `/= getWornItemsVisionModifier()`.
  - `eatBodyTarget != null` → `* 0.5`.
- `visionRadiusResult = clamp(visionRadiusAdjusted, 10.0F, 20.0F)`.

Supporting modifiers:

- `getWornItemsVisionModifier()` (`IsoGameCharacter.updateWornItemsVisionModifier`): starts at `1.0`, divides by each worn item's `getVisionModifier()`; `getWornItemsVisionMultiplier()` returns `1 / modifier`.
- `getSneakSpotMod()`: based on `PerkFactory.Perks.Sneak` level; observed mapping: level 0 → `0.95`, 1 → `0.9`, 2 → `0.8`, 3 → `0.75`, 4 → `0.7`, 5 → `0.65`, 6 → `0.6`, 7 → `0.55`, 8 → `0.5` (levels above 8 not read).

## 9. Multiplayer-Specific Behavior

- **Client remote zombies:** `spottedNew`/`spottedOld` do not run normal detection; only `vectorToTarget` and `LungeNetworkState` forward direction are updated.
- **Server spotting gate:** success requires `NetworkZombieManager.canSpotted(zombie)` unless `other == target`.
- **Server aggro:** `addAggro(other, 1.0F)` on target change; `aggroList` entries decay when `getAggro() <= 0`; `isLeadAggro(other)` returns true when the other is the lead and `leadAggro == 1.0F`.
- **Server control packet:** `TestZombieSpotPlayer` sends `ZombieControl` when the zombie already targets the player and `isLeadAggro(player)`; `ZombieControlPacket` calls `setTarget(isoPlayer)`.
- **Forced network spots:** `NetworkZombieMind` and `PFBData` call `spotted(player, true)`.
- **Multiplayer time scaling:** chance is transformed with `1 - (1 - chance)^GameTime.getMultiplier()` before the roll.
- **Server LOS:** `isTargetVisible()` uses `ServerLOS.instance.isCouldSee(player, currentSquare)`; `updateLOS()` uses `ServerLOS` for `couldSee`.
- **Disconnected players:** skipped in `spottedNew`/`spottedOld` when `otherPlayer.getNetworkCharacterAI().isDisconnected()`.
- **`targetedByZombie` flag:** only set when `!GameServer.server`, `player.remoteId == -1`, and `current.isCanSee(player.playerIndex)`.
- **`indoorZombie`:** set to false on server during `spottedNew`.

**SP companion overlay — current guard behavior.**

- SP: `SwmZombieTarget.shouldDrive` returns `true` for a non-null zombie; all driven zombies are eligible.
- MP server: `shouldDrive` returns `true`; companion resolution still requires `LuaManager.env.Bridge.body` to be a server-side live `IsoZombie`.
- MP client: only zombies with `!self.isRemoteZombie()` are eligible; remote client zombies are skipped and logged once (`mp: skipping remote zombie targeting`).

**MP companion patches and remaining gaps (unverified in game).**

- `NetworkZombieAI.set/parse` serializes `target` through `IAnimatable.getOnlineID()` and resolves only through `IDToPlayerMap`; a companion target becomes `-1`/`null`.
- Base `NetworkZombieMind.set` serializes a character path goal only when `getTargetChar() instanceof IsoPlayer`; otherwise it logs `NetworkZombieMind: goal character is not set` and sends `Goal.None`. `Patch_PathToCharacter` redirects the resolved companion character goal to `Goal.Location`; non-companion character goals still hit this base branch.
- Base `NetworkZombiePacker.applyZombie`, `NetworkZombieSimulator.parseZombie`, `NetworkZombieManager.updateAuth`, `ZombieControlPacket`, and `AttackNetworkState.animEvent` remain player-target-oriented. The owning client simulates (`isZombieSimulated`) and reports `realState` from `getAdvancedAnimator().getCurrentStateName()`; the server applies and relays it, so a client-side cut to `idle` (for example from `ZombieBiteDone`) is what the server and other clients see.
- `IsoZombie.updateInternal` fires `OnZombieUpdate` before `super.update()`; `IsoGameCharacter.postupdate` → `postUpdateAnimating` → `getActionContext().update()` runs after. Any `OnZombieUpdate` handler that sets an attack variable (for example `ZombieBiteDone`) wins over the transition check in the same tick.
- Base engine still lacks server-side companion identity in the serialized `target`; the new `Goal.Location` and hit-packet paths are unverified in game.

**Companion path-goal fix (`Patch_PathToCharacter`).** `WalkTowardState.execute` calls `zomb.getPathFindBehavior2().pathToCharacter(targetChr)` directly when `zomb.isTargetLocationKnown()` is true, bypassing `SwmZombieTarget.pathToCompanion`. `Patch_PathToCharacter` intercepts `PathFindBehavior2.pathToCharacter(IsoGameCharacter)`; when the target is the resolved companion it calls `pathToLocationF(target.getX(), target.getY(), target.getZ())` and skips the original. `pathToLocationF` sets `Goal.Location`, which serializes through the vanilla `NetworkZombieMind.set` location branch and stops the per-packet `NetworkZombieMind: goal character is not set` error. The first redirect logs `[SWM Zombie Target] patch active on zombie.pathfind.PathFindBehavior2.pathToCharacter (companion target)`.

**Companion defense MP chain.** After a successful defense roll on a client, `Patch_AttackAnimEvent` calls `GameClient.sendZombieHit(z, null, false, null, -1)`. `Patch_SendZombieHit` intercepts null-target sends when the companion resolves, skips remote zombies and missing connections, and sends a `ZombieHitPlayerPacket` built while `Patch_HitPlayerSet` fills the packet target from the companion. On the server, `Patch_HitPlayerConsistent` accepts any `IsoZombie` target, `Patch_HitPlayerProcess` applies fixed state (`BiteDefended`, empty `PlayerHitReaction`, `Chainsaw`, false flags) for any `IsoZombie` target and skips player-only processing, `Patch_HitPacketLog`/`Patch_HitPacketPlayerId` avoid null-player accesses for any non-null target with a null player, and `Patch_AntiCheatTarget` returns `Result.ACCEPT` for any matching packet whose target is non-null and has a null player. These hit-packet patches are not companion-identity-guarded. Server resolution through `ServerMap.instance.zombieMap`/online ID and the whole chain remain unverified in game.

## 10. Quick Reference: Target Lifecycle

1. `IsoPlayer.updateLOS()` → `TestZombieSpotPlayer(zombie)` → `zombie.spotted(player, false)`.
2. `spottedNew` computes chance from light, z-level, view distance, cone angle, vision radius, movement, sneak, traits, shelter, vehicles, worn items, sight, inactivity, eat-body state, and MP multiplier.
3. Roll succeeds → `lastTargetSeen`, `setTarget(player)`, `timeSinceSeenFlesh = 0`, `bonusSpotTime = 720`, `spottedLast = player`, `pathToCharacter(player)`, `allowRepathDelay = 480`.
4. `updateInternal()` re-spots `spottedLast` while `bonusSpotTime > 0`; increments `timeSinceSeenFlesh`; clears target when it exceeds `getSandboxMemoryDuration()`.
5. `getShouldAttack()`/`blunge`/`isFacingTarget` expose state variables; action-group XML transitions move the zombie through `walktoward`/`pathfind`/`lunge`/`attack`/`face-target`.
6. `AttackState` applies damage and converts downed/dead targets to `eatBodyTarget` while clearing `target`.

**SP companion target lifecycle:**

1. `Patch_ZombieUpdate` resolves the companion and calls `spotted(companion, false)` within 50 tiles for acquisition.
2. `Patch_Spotted` directly sets `target = companion`, writes target state, paths, and clears `pathNextIsSet`.
3. `Patch_ZombieUpdate` maintains `target == companion` before the range check and refreshes state/path/timers every update.
4. `Patch_TargetVisible` keeps `canSeeTarget` true for the live companion target.
5. `Patch_AttackExecute` sets `AttackType = "bite"`.
6. `Patch_NoTeeth` skips the player-reaction collision block; `Patch_AttackAnimEvent` rolls companion defense on `AttackCollisionCheck` (§12.2).
7. When companion resolution returns null, stale `IsoZombie` targets are cleared.

## 11. Companion attack invariants and breakers

**Scope.** The companion (`Bridge.body`) is an `IsoZombie`, not an `IsoPlayer`. This is the checklist of conditions that must hold for a zombie to acquire, enter, and complete an attack on her, and what commonly breaks the chain. Detailed mechanics remain owned by §§5–7 and §9; this section points to them instead of duplicating their formulas. Entries marked `not verified` are excluded from the hard digest in `rules/npc-stats.md`. No in-game attack-path verification has been run for the breakers below.

### 11.1 Target state — required and what loses it

**Required:** `target == companion` set by `Patch_Spotted` and maintained by `Patch_ZombieUpdate` when `shouldDrive(self)` is true (SP, MP server, MP client local `!isRemoteZombie()` zombie); `spottedLast`, `lastTargetSeenX/Y/Z`, `vectorToTarget`, `timeSinceSeenFlesh = -1000` (clamped to `0` by `updateInternal`), `targetSeenTime` refreshed; `isTargetVisible()` true through `Patch_TargetVisible`; `isTargetLocationKnown()` true (`bonusSpotTime > 0 || timeSinceSeenFlesh < 1.0`).

**Base `spottedNew` clears — apply only when the SP patch does not intercept the call** (`bForced`, `!shouldDrive`, `other != companion`, or `resolveCompanion() == null`): client connection not ready; `isReanimatedForGrappleOnly()`; `isUseless()`; current square has `IsoFlagType.smoke`; target-switch guard when current target is closer; client remote zombie early exit. `setUseless(true)` on the attacker is on this base-only list: `Patch_Spotted` and `Patch_ZombieUpdate` do not check `isUseless()`, so it does not clear an SP companion target by itself; its actual effect on the SP path is `not verified`.

**Clears/overwrites that matter while SP maintenance runs:** `updateInternal` clears when `timeSinceSeenFlesh > memory` if maintenance stops (`shouldDrive` false/disabled); `reanimatedCorpse != null` target clears via `updateInternal`, `bHasTarget`, and `shouldSprint`; `getShouldAttack()` clears target on floor (not `BumpedState`) or `isInvisible()`; `AttackState.exit()` and `AttackState.animEvent("EatBody")` convert on-floor/dead targets to `eatBodyTarget` and clear target; `AttackState.triggerPlayerReaction` clears animal targets/dead targets; any caller of `IsoZombie.setTarget` can replace it (`ZombieControlPacket` to `IsoPlayer`, forced spots, `hitConsequences`, `onHitByVehicleDriver`, `ThumpState.lungeThroughDoor`, mods). `bHasTarget`, `isFacingTarget`, `targetSeenTime`, and `isTargetLocationKnown` depend on this state.

### 11.2 Action state — reach and stay in `attack`

The transition table is §7.4. Key gates: `bAttack` (`getShouldAttack()`), `isFacingTarget` (dot `>= 0.8`; false if target null or client non-local bumped), `bCanSeeTarget` (`isTargetVisible()`; false sends `attack/to_idle`), `bLunge` (`blunge`), `bClient` (remote client uses `attack-network`; SWM patches only `AttackState`), `bEatBodyTarget` (blocks the bite-done→idle transition and sends to `eatbody`), `hashitreaction`, and `useRagdollVehicleCollision`.

`getShouldAttack()` is false when any of: `SystemDisabler.zombiesDontAttack`; `isReanimatedForGrappleOnly()`; target null or target `IsoGameCharacter.isZombiesDontAttack()`; target on floor and not `BumpedState` (also clears target); target invisible (also clears target); target in vehicle; target `reanimatedCorpse != null`; target state `ClimbOverWallState`; `reanimate`; `|target.z - z| >= 0.2`; ghost-mode player; `currentSquare.isSomethingTo(targetCurrentSquare)` unless `BentFences.isUnbentObject(target)`; or range failure (`vectorToTarget.length <= 0.72` non-crawling, `<= 1.4` crawling, `DistTo < 1.3` fake-dead/crawling).

`ZombieBiteDone` is the attack-finished signal: AnimSets under `media/AnimSets/zombie/attack/{success,interrupted,fail,enddeath}.xml` and `attack-network/...` set it at `End`; `AttackState.enter` and `AttackNetworkState.enter` clear it. Any code (Java, Lua, another mod) that sets `ZombieBiteDone=true` before the attack's `End` event is a suspected cut-to-`idle` breaker on the next action-context update before `AttackCollisionCheck` can fire; the Lua-boolean vs AnimSet-string evaluation is `not verified`.

### 11.3 Attack execution and outcomes

Base and SP details are in §7.9. Required: attacker's `AttackType`/outcome state is not skipped by the companion `ZombieHitReaction == "Chainsaw"` guard (supplied by `Patch_AttackExecute`); `AttackOutcome` remains `success` for the bite animation (not forced to `fail`/`interrupted`); `AttackDidDamage` and `PlayerHitReaction` follow the attack; `Patch_AttackAnimEvent` rolls companion defense on `AttackCollisionCheck` (§12.2); `Patch_NoTeeth` keeps the vanilla player-reaction block skipped for `IsoZombie` targets; `Patch_FenceLunge` makes `IsoZombie.shouldDoFenceLunge()` return false for any `IsoZombie` target, so the `"lunge"` outcome and `attackFromWindowsLunge` (which dereferences null `getMoodles()` and other player-only state on her) never run; `targetChar.testDefense` never runs with null moodles; target is not converted to eat-body/dead mid-attack.

### 11.4 Hit reaction and damage on her

- `AttackState.triggerPlayerReaction` → `BodyDamage.AddRandomDamageFromZombie` → `setHitReaction("Bite"/"Scratch"/"Laceration")`; `hashitreaction` reads `hasHitReaction()`; the action graph enters `hitreaction` (`ZombieHitReactionState`), which handles `KnockDown`, `DoDeath`, `SplatBlood`, and clears `hitReaction` in `exit` when alive.
- `BodyDamage` and `Moodles` are `null` on an unpatched `IsoZombie` (`BodyDamage` is created for `IsoPlayer && !IsoAnimal` and separately for `IsoAnimal`). `getMoodles()` is still null on her. StayWithMe's `Patch_GetBodyDamage` returns a plugin-owned `BodyDamage` for the exact `Bridge.body` identity; `Patch_BodyDamageUpdate` skips vanilla `BodyDamage.Update()` for her and runs `CompanionInjury.tick` (`BodyPart.DamageUpdate()` for all 17 parts, infection propagation/timestamps, `calculateOverallHealth()`); `Patch_CombatDamage` and `Patch_BodyDamageHealth` suppress companion HP loss; `Patch_UpdateBandages` skips vanilla bandage-model item creation. Vanilla `AttackState.triggerPlayerReaction` remains unreachable for her because `Patch_NoTeeth` skips the vanilla `AttackCollisionCheck` block; the plugin applies clothing/wounds from `Patch_AttackAnimEvent.applyFailure` instead. Full injury system: `reference\b42-injury-system.md`.
- `IsoZombie.cantBite()` returns `isNoTeeth()` at the end. `Patch_NoTeeth` makes it true for any `IsoZombie` target; for a target that actually owns `BodyDamage` (`IsoPlayer`/`IsoAnimal`), vanilla `AddRandomDamageFromZombie` sees `!zombie.cantBite()` false and skips its bite-override branch. For the companion the vanilla call remains unreachable because the collision block is skipped; the plugin's `applyWound` applies scratches, lacerations, and bites directly to her `BodyDamage`.
- `setNoTeeth(true)` on the attacking zombie skips the vanilla `AttackCollisionCheck` block in `AttackState.animEvent`; it does not skip `Patch_AttackAnimEvent` (`OnEnter` advice).
- `ZombieHitReaction` on her: `"Chainsaw"` (SWM) skips the `AttackState.execute` block; `"KnifeDeath"` changes the `AttackCollisionCheck` knife roll and `testDefense` (+30 defend chance); any other non-empty value lets `AttackState.execute` run and risks the `testDefense` crash on null moodles.
- `isGodMod()` on her: `AttackNetworkState.execute` checks `!targetChar.isGodMod()` for `interrupted`; `BridgeServer.companionFlags` sets `setGodMod(true)` and `setInvulnerable(true)`. `isOnFloor()` clears target via `getShouldAttack` and converts to eat-body; `isInvisible()` clears target; `isAimAtFloor()` participates in the `AttackCollisionCheck` early return and shove checks; `isAsleep()` is woken by `triggerPlayerReaction` (server `WAKE_UP`).

### 11.5 External-mod breakers (examples)

| Variable / call | Set by example | Effect on her |
|---|---|---|
| `ZombieBiteDone=true` | Bandits `UpdateZombies` for a zombie targeting an `IsoZombie`; any mod | Suspected `attack`/`attack-network` → `idle` before `AttackCollisionCheck`; semantics `not verified` |
| `setNoTeeth(true)` on attacker | Bandits `UpdateZombies`; `Bandit.Banditize` | Skips vanilla `AttackCollisionCheck` block; SWM `Patch_NoTeeth` already forces the skip for `IsoZombie` targets and `Patch_AttackAnimEvent` still runs |
| `setZombiesDontAttack(true)` on her | Bandits `bandit:setZombiesDontAttack(true)` for bandits | `getShouldAttack()` false → no attack |
| `setTarget(nil)` / `setTarget(other)` | Any mod; `ZombieControlPacket` (player only) | Loses companion target |
| `ZombieHitReaction` cleared/changed on her | Any mod | `AttackState.execute` block runs → `testDefense` null-moodles crash; `AttackType` not set |
| `AttackOutcome` set to `fail`/`interrupted` | Any mod | AnimSet selects fail/interrupted instead of success |
| `AttackDidDamage=true` | Any mod | Suppresses `interrupted` outcome |
| `PlayerHitReaction` non-empty | Any mod | Triggers `testDefense` once per attack |
| `bAttack` forced false | Any mod | `SetAttackOutcome` → fail; no attack transition |
| `bEatBodyTarget` true | Target on floor / eat body | `attack/to_eatbody`; blocks `ZombieBiteDone` → idle |
| `setUseless(true)` on attacker | Bandits distant bandits; any mod | Base `spottedNew` clears target; SP `Patch_Spotted`/`Patch_ZombieUpdate` do not check `isUseless()`, so effect on companion maintenance is `not verified` |
| `NoLungeAttack` | Bandits (only when target has `Bandit` var) | Not her (no `Bandit` var) |
| `SystemDisabler.zombiesDontAttack` | Engine/system | `getShouldAttack()` false |

### 11.6 MP-specific breaks

See §9 for the detailed MP patches and remaining gaps. Base: `NetworkZombieAI.set`/`parse` and `NetworkZombiePacker.applyZombie` serialize target via `getOnlineID()` and resolve only through `IDToPlayerMap` (companion target → null); base `NetworkZombieMind.set` serializes a character path goal only when `getTargetChar() instanceof IsoPlayer`, else sends `Goal.None` and logs the "goal character is not set" error, but `Patch_PathToCharacter` redirects the resolved companion target to `Goal.Location` before that check; the owning client simulates and reports `realState` from `getCurrentStateName()`, so client-side `ZombieBiteDone` cuts are relayed; `shouldDrive` skips remote client zombies. The companion hit-packet patches are unverified and generally match null-player/`IsoZombie` predicates rather than companion identity; `AttackNetworkState` remains unpatched: it sets `AttackType`/outcome fields, but its `execute` does not call `testDefense` and its remote-client `animEvent` collision handling only plays scratch/laceration/bite sounds and blood when `target instanceof IsoPlayer`; it calls neither `triggerPlayerReaction` nor companion handling (see §12.6).

### 11.7 Source references

- **Engine (decompiled, `C:\Users\Michael\Zomboid\DecompiledGame`)**: `zombie/characters/IsoZombie.java` (`getShouldAttack`, `isFacingTarget`, `isTargetVisible`, `isTargetLocationKnown`, `setTarget`, `isNoTeeth`, `cantBite`, `updateInternal`, `registerVariableCallbacks`); `zombie/characters/IsoGameCharacter.java` (`postupdate`, `postUpdateAnimating`, `testDefense`); `zombie/ai/states/AttackState.java` (`enter`, `execute`, `exit`, `animEvent`, `triggerPlayerReaction`); `zombie/ai/states/AttackNetworkState.java` (`enter`, `execute`, `animEvent`); `zombie/characters/BodyDamage/BodyDamage.java` (`AddRandomDamageFromZombie`, `Update`); `zombie/characters/NetworkZombieAI.java` (`set`, `parse`); `zombie/popman/NetworkZombiePacker.java` (`applyZombie`, `parseZombie`, `getZombieData`); `zombie/characters/NetworkZombieMind.java` (`set`); `zombie/popman/NetworkZombieSimulator.java` (`parseZombie`, `becomeLocal`); `zombie/popman/NetworkZombieManager.java` (`moveZombie`, `canSpotted`); `zombie/network/packets/character/ZombiePacket.java`; `zombie/Lua/Event.java` (`trigger`); `zombie/Lua/LuaManager.java` (`LoadDirBase`).
- **Defense/MP support classes (decompiled)**: `zombie/pathfind/PathFindBehavior2.java` (`pathToCharacter`, `pathToLocationF`, `Goal`); `zombie/network/GameClient.java` (`sendZombieHit`); `zombie/network/fields/hit/Player.java`, `Character.java`, `Zombie.java`, `Bite.java` (`set`, `isConsistent`, `process`); `zombie/network/packets/hit/ZombieHitPlayerPacket.java` (`set`, `log`, `getPlayerId`); `zombie/network/anticheats/AntiCheatTarget.java`, `Result.java`; `zombie/SandboxOptions.java`, `zombie/characters/skills/PerkFactory.java`, `zombie/inventory/types/HandWeapon.java`, `zombie/scripting/objects/WeaponCategory.java`, `zombie/core/random/Rand.java`, `zombie/AttackType.java`.
- **Data (`E:\Games\SteamLibrary\steamapps\common\ProjectZomboid\media`)**: `actiongroups/zombie/{idle,lunge,walktoward,turnalerted,attack,attack-network}/*.xml`; `AnimSets/zombie/attack/*.xml`; `AnimSets/zombie/attack-network/*.xml`.
- **SWM (`C:\Users\Michael\Zomboid\Workshop\stay-with-me`)**: `src/swmzombietarget/{SwmZombieTarget,Patch_ZombieUpdate,Patch_Spotted,Patch_TargetVisible,Patch_NoTeeth,Patch_AttackExecute,Patch_AttackGuard,Patch_AttackAnimEvent,Patch_PathToCharacter,Patch_SendZombieHit,Patch_HitPlayerSet,Patch_HitPlayerConsistent,Patch_HitPlayerProcess,Patch_HitPacketLog,Patch_HitPacketPlayerId,Patch_AntiCheatTarget,Patch_FenceLunge}.java`; `Contents/mods/Bridge/common/media/lua/client/BridgeMain.lua` (`humanize`), `.../client/core/BridgeBodyAI.lua`, `.../server/BridgeServer.lua` (`companionFlags`), `.../shared/compat/BridgeSharedCompat.lua` (`BridgeBandits`).
- **Bandits (example breaker)**: `Bandits/42.22/media/lua/client/BanditUpdate.lua` (`UpdateZombies`, `OnBanditUpdate`); `Bandits/42.22/media/lua/shared/Bandit.lua` (`Banditize`); `Bandits/42.22/media/lua/client/BanditZombie.lua`.

## 12. Vanilla attack resolution, defense, and drag-down

**Scope.** Base player-target attack mechanics from the decompiled classes and media XML, corrected against source. Companion-overlay behavior remains in §11; this section fills the defense, wound-roll, multi-attacker, and drag-down gaps useful to Viewpoint/ZombieBuddy patch planning. General `BodyDamage`/`BodyPart`, wound-timer, weapon/animal/fire/vehicle injury, and injury-effect mechanics are owned by `reference\b42-injury-system.md`. Items still unresolved are listed under Not verified.

### 12.1 Attack AnimSet timeline and `AttackState` core

| File | Conditions / events |
|---|---|
| `start.xml` (`Zombie_Bite_Start`) | `AttackType=bite`, `targetSeenTime > 0.5`, `AttackOutcome=start`; `SetState` at Start; `SetAttackOutcome` at End. |
| `success.xml` (`Zombie_Bite_Success`) | `AttackOutcome=success`; `PlayerHitReaction=Bite` at Start; `AttackCollisionCheck` at TimePc `0.2` (parameter `Bite`); `ZombieBiteDone=true` at End. |
| `fail.xml` (`Zombie_Bite_Fail`) | `AttackOutcome=fail`; speed `0.96`; `ZombieBiteDone=true` at End. |
| `interrupted.xml` (`Zombie_Bite_Fail`) | `AttackOutcome=interrupted`; speed `0.80`; `ZombieBiteDone=true` at End. |
| `enddeath.xml` (`Zombie_EndDeath`) | `AttackOutcome=enddeath`; `EatBody` at TimePc `0.98`; `ZombieBiteDone=true` at End. |
| `gracePeriod.xml` (`Zombie_Idle_Lunge`) | Conditions `targetSeenTime < 0.5`, `AttackType=bite`, `bHasTarget=true`, `AttackOutcome=start`; **no events** — it does not set `ZombieBiteDone`. |

- `AttackState.enter`: `setAttackOutcome("start")`, clears `AttackDidDamage` and `ZombieBiteDone`, sets `SKIP_TEST_DEFENCE=false`.
- `AttackState.execute` (when `targetChar == null` or target `ZombieHitReaction != "Chainsaw"`): outcome fix-ups (`success` + `bAttack` + `targethitreaction == "EndDeath"` → `enddeath`; `success` + `!bAttack` + `!AttackDidDamage` + `ZombieBiteDone == null` → `interrupted`); `setTargetSeenTime(10)` on dead/null target; defense check; face target unless `fail`/`interrupted`; `setShootable(true)`; `setOnFloor(false)` when non-crawling; sprinter slow (`slowTimer` floor 30, added per tick, capped 60; `slowFactor += 0.03`, capped `0.5`); target `setTimeSinceZombieAttack(0)`/`setLastTargettedBy(zomb)`; set attacker `AttackType = "bite"` unless crawling.
- Note: `"Chainsaw"` is checked on **target** `ZombieHitReaction`; the default `AttackType` is set on the **attacker** via `setVariable`.

### 12.2 Player defense and `PlayerHitReactionState`

- `AttackState.execute` calls `targetChar.testDefense(zomb)` once when target non-null, `!SKIP_TEST_DEFENCE`, outcome is not the literal `"started"`, and attacker `PlayerHitReaction` is non-empty; it sets `SKIP_TEST_DEFENCE=true` first.
- `IsoGameCharacter.testDefense` requires `testDotSide(zomb) == "FRONT"`, `!zomb.crawling`, and `getSurroundingAttackingZombies() <= 3`. `defendChance = 0` plus: `+30` if `HitReaction.KNIFE_DEATH.getValue().equals(target.getVariableString("ZombieHitReaction"))` (`"KnifeDeath"`); `+ weaponLevel * 3`, `+ Fitness * 2`, `+ Strength * 2`; `- surroundingAttackingZombies * 5`; `- ENDURANCE * 2`, `- HEAVY_LOAD * 2`, `- TIRED * 3`, `- DRUNK * 2`; lore strength `1` `-7`, `3` `+7`. Success when `Rand.Next(100) < defendChance`: `setAttackedBy(zomb)` and target `setHitReaction(PlayerHitReaction + "Defended")` (normally `BiteDefended`).
- Player hit reaction graph: `hitreaction` (`hashitreaction`) → `PlayerHitReactionState`; enter sets `ignoreMovement(true)`, force-stops the first current action, `setIsAiming(false)`; exit sets `ignoreMovement(false)` and clears `hitReaction`.
- `PlayerHitReactionState.animEvent` (when `attackedBy` is an `IsoZombie`): `PushAwayZombie` sets attacker `hitForce 0.03`, `playerAttackPosition = null`, `setStaggerBack(true)`; `Defend` sets attacker `hitReaction = "BiteDefended"` (hard-coded literal) and sends `GameClient.sendZombieHit` on client; `DeathSound` plays voice/sound with one-shot guard; `Death` sets target `setOnFloor(true)` and calls `Kill(attackedBy)` only when `!GameServer.server`.
- Defense follow-through: `success.xml` sets `PlayerHitReaction=Bite` at Start; `Defend` from the player reaction sets attacker `hitReaction=BiteDefended`; the zombie action graph transitions via `attack/to_hitreaction.xml` (`hashitreaction`) into `ZombieHitReactionState` (`Zombie_Bite_Defended` AnimSet). Whether that state transition exits before the zombie `AttackCollisionCheck` at TimePc 0.2 is animation/tick-timing dependent; the exact ordering is not runtime-verified here.

**SP companion defense roll (`Patch_AttackAnimEvent`).** On `AttackCollisionCheck` when `z.getTarget() == companion`, base contact geometry is validated first by `contactRejectReason`: target alive and not on floor, both current squares non-null, `z.DistTo(companion) <= 1.0` (crawling `<= 1.3`), `abs(z.z - companion.z) < 0.2`, `LosUtil.lineClear(...)` not `Blocked`/`ClearThroughClosedDoor`, and `!companion.getSquare().isSomethingTo(z.getCurrentSquare())`. Rejects log `[SWM Zombie Target] contact reject: reason=<reason> dist=<n> dz=<n> (rejects=<n>)` (first five, then at most once per 5 seconds) and return before any defense or damage roll. For an accepted contact, the defense gate is `"FRONT".equals(companion.testDotSide(z))`, `!z.crawling`, and `companion.getSurroundingAttackingZombies() <= 3`. Inputs: `weaponEff` from `SwmZombieTarget.weaponSkillEff` (primary-hand `HandWeapon`, non-ranged, swing not `"Throw"`, category order Axe/Blunt/SmallBlunt/LongBlade/SmallBlade/Spear; raw `BridgeSkills` level; Axe raw, others `max(0, raw - 1)`), `fitness`/`strength` from `BridgeSkills.level`, and `exhaustionTier` from `SwmZombieTarget.exhaustionTier(SwmZombieTarget.fatigue())` (`stamina = 1 - fatigue`; `>0.75`→0, `>0.50`→1, `>0.25`→2, `>0.10`→3, else `4`). `chance = 15 + (companion.getVariableString("ZombieHitReaction") == "KnifeDeath" ? 30 : 0) + weaponEff*3 + fitness*2 + strength*2 - surrounding*5 - exhaustionTier*2` (the flat `15` is the companion passive defense bonus; not present in vanilla `testDefense`); lore strength `1` `-7`, `3` `+7` (default `2` none). There are no heavy-load, tired, or drunk moodle terms. `Rand.Next(100) < chance` wins only for `0..chance-1`, so `chance <= 0` cannot succeed. Success: `companion.setAttackedBy(z)`; companion `setHitReaction("BiteDefended")` (always); attacker `setHitReaction("BiteDefended")` only — no `setHitForce(0.03f)`, `setPlayerAttackPosition(null)`, or `setStaggerBack(true)` (those belong to `PlayerHitReactionState.animEvent`'s `PushAwayZombie` branch, not the player `BiteDefended` node's `Defend` event, and setting `bStaggerBack` alongside `hitreaction` routed the attacker to `staggerback` instead of `Zombie_Bite_Defended`). With only `hitreaction` set, `attack/to_hitreaction.xml` moves the attacker to `ZombieHitReactionState` (`Zombie_Bite_Defended` AnimSet). Her companion `hitreaction=BiteDefended` node is SWM `NA_ZHitreactionBiteDefended`, playing vanilla player clip `Bob_BiteDefend` at the player node's speed 1.12 and blend 0.20 (previously generic `Bob_HitReact_01` at 0.96/0.25). If `GameClient.client`, `GameClient.sendZombieHit(z, null, false, null, -1)`. Failure or a gate miss runs `SwmZombieTarget.rollDamage` + `logDamageRoll`; when `!roll.noHit`, it sets companion `attackedBy=z`, `hitFromBehind` for `BEHIND`, and `hitReaction=roll.hitReaction` (`Bite`/`BiteLEFT`/`BiteRIGHT`), calls `CompanionInjury.recordRoll(roll)`, then for a valid `partIndex` calls `CompanionInjury.applyClothing(companion, roll)` and `CompanionInjury.applyWound(companion, roll)`, and finally calls `SWMZombieTargetDefenseFail(rollInfo)`. `recordRoll` stores the roll snapshot returned by `CompanionInjury.lastRoll()`. `applyClothing`: unblocked `addHole(part, true)`; blocked mirrors vanilla outer-layer selection and `baseDef = max(30, 100 - clothing.getDefForPart(part, !scratch, false) / 1.5)` then `addHole(part)` on `Rand.Next(100) < baseDef`; a hole emits `ZombieRipClothing` only through `SWMZombieTargetSfx` -> `BridgeSound.sfx(Bridge.body, name)` and logs `clothing: part=... blocked=... added=... item=... condBefore=... condAfter=...`. `applyWound` skips `noHit`/`blocked`/`NONE`/invalid parts, calls `BodyDamage.SetScratched`/`SetCut`/`SetBitten` at `roll.partIndex`, adds matching blood (`addBlood`, bite splat), never calls `AddDamage`, and logs `injury applied: part=... kind=... flags=...`. `SWMZombieTargetTest` may override `part`/`partIndex`, `woundKind`, and `blocked` after normal roll fields in `SwmZombieTarget.rollDamage`. Companion nodes `NA_ZHitreactionBite`/`NA_ZHitreactionBiteLEFT`/`NA_ZHitreactionBiteRIGHT` play `Bob_BiteReact_1Hand`/`_L`/`_R` (speed 1.12, blend 0.20) under `NotAloneBody` + `hitreaction`; `NA_ZHitreactionAny` (`Bob_Idle`) is only the fallback. `BridgeSound.defenseFail` plays impact `BridgeSound.sfx` (`ZombieScratch` for scratch/laceration, `z.getBiteSoundName()` or `NeckBite` for bite) and, when `!blocked && woundKind ~= "NONE"`, `BridgeSound.voiceAuto` `PainFromScratch`/`PainFromLacerate`/`PainFromBite` with gap 30; blocked clothing gets impact SFX only, `noHit`/`NONE` nothing. `ZombieRipClothing` is emitted only through `SWMZombieTargetSfx`/BridgeSound when `applyClothing` added a hole. It does not set companion `BiteDefended`. First call logs `[SWM Zombie Target] patch active on zombie.ai.states.AttackState.animEvent (defense roll)`. Roll line is `[SWM Zombie Target] defense roll: success|fail chance=<n> roll=<n> fitness=<n> strength=<n> weaponEff=<n> exhaustionTier=<n> surrounding=<n> (successes=<n> failures=<n>)`; rolls always log for the first five, then at most once per 5 seconds.

### 12.3 Active defense and shove checks

- `AttackCollisionCheck` early return condition is exact: `isFront && !targetChar.isAimAtFloor() && !StringUtils.isNullOrEmpty(targetChar.getVariableString("AttackType"))` → return. `IsoPlayer` registers `attacktype` from `getAttackTypeAnimationKey()` (`AttackType.NONE` maps to `""`), so a mid-attack shove/attack with non-empty `AttackType` avoids collision in that geometry. Note `Patch_AttackExecute` sets the attacker zombie's `AttackType`, not the target player's `targetChar` value.
- In `triggerPlayerReaction`, after side/behind branch selection, the damage block requires `!isDoShove() || !isFront || isAimAtFloor()`. When the target is shoving (`isDoShove()`), the zombie is in front, and the target is not aiming at floor, the damage block is skipped. The side-hit inner check is `!isDoShove() || isFront || isBack || Rand.Next(100) <= 75`: a side hit while shoving can still land on the `<=75` outcomes (76 of 100 for a 0–99 roll), while behind is not spared by the shove.
- Shove setup: melee input calls `setDoShove(true)` → `AttemptAttack`; `CombatManager.calculateAttackVars` sets `doShove` for unarmed/bare hands or no target in weapon range and computes `aimAtFloor` (shove clears the floor aim); `SwipeStatePlayer` plays the player attack animation and its own `AttackCollisionCheck`. `IsoLivingCharacter` exposes `isDoShove`, `isDoStomp` (`doShove && isAimAtFloor`), and `isDoHandToHandAttack`. Uninspected combat/shove application beyond these points is listed under Not verified.

### 12.4 Wound roll, body part, and `cantBite`

`BodyDamage.AddRandomDamageFromZombie(zombie, hitReaction, partIndex)`:

- `hitReaction` defaults to `"Bite"` when empty. Thresholds: `baseChance = 15 + getMeleeCombatMod()`, `baseBiteChance = 85`, `baseLacerationChance = 65`.
- `zombiesAttacking = max(getSurroundingAttackingZombies(), 1)`; subtract `(n-1)*10` from `baseChance`, `(n-1)*30` from `baseBiteChance`, `(n-1)*15` from `baseLacerationChance`.
- `THICK_SKINNED`: `baseChance = (int)(baseChance * 1.3)`; `THIN_SKINNED`: `(int)(baseChance / 1.3)`.
- Drag-down override runs before side modifiers (see §12.5). Side modifiers when not overridden: behind `-15/-25/-35`; left/right `-30/-7/-27`; lore `rearVulnerability` `1` adds back the full amounts, `2` adds `+7/+17/+23` behind or `+15/+4/+15` side; behind with `zombiesAttacking > 2` adds `-15` to `baseBiteChance` and `baseLacerationChance`.
- Body part when `partIndex < 0`: non-crawler selects uniformly from `Hand_L..Neck`, except 10% from `Hand_L..Groin`; computes `chanceToGetNeck = 10 * zombiesAttacking` (`+5` behind, `+2` side) but **applies it only when `isBehind`** (`if (isBehind && Rand.Next(100) < chanceToGetNeck) partIndex = Neck`). If part is Head or Neck, `percent` is `70` front, `90` behind, `80` side; `if (Rand.Next(100) > percent)` rerolls to a non-head/neck/groin torso part (with a 0–99 roll the reroll probabilities are about 29%/9%/19% — the threshold is keep-chance, not reroll-chance). Crawler: `Rand.Next(2) != 0` returns false immediately (50%); otherwise picks `Groin..MAX` 10% or `UpperLeg_L..MAX` 90%.
- `zombie.inactive` adds `+20` to all three thresholds.
- Damage `= (Rand.Next(1000) / 1000.0F) * (Rand.Next(10) + 10)` → 10 up to under 20 (`10–<20`).
- Wound branch is entered when `Rand.Next(100) > baseChance`; default sets `zombie.scratch = true`. Then `Rand.Next(100) > baseLacerationChance` sets `scratch=false`, `laceration=true`; then `Rand.Next(100) > baseBiteChance && !zombie.cantBite()` sets `scratch=false`, `laceration=false` (bite override). Because the comparisons are `>`, lower thresholds mean higher event probability for all three values; do not read them as raw percentages.
- Clothing defense: scratch/laceration use `getBodyPartClothingDefense(partIndex, false, false)`, bite uses `(partIndex, true, false)`; `Rand.Next(100) < defense` calls `addHoleFromZombieAttacks(...)` and returns `false` before damage/wound application; unblocked branches call `addHole(partIndex, true)`, and the `!holeDone` fallthrough calls `addHoleFromZombieAttacks` when no wound branch ran. State/sound changes and spiked-clothing effects run before that return; a blocked bite can still spike the zombie without `Kill`, while an unblocked spiked bite calls `spikePart(Head)` and `zombie.Kill(null)`. Full clothing-defense, hole, and condition mechanics (helper math, layer selection, patch removal, condition loss) are owned by `reference\b42-injury-system.md` §4.5; the StayWithMe plugin's `SwmZombieTarget.rollDamage` reads `getBodyPartClothingDefense` for its `blocked` field, and on companion failure `Patch_AttackAnimEvent` applies holes/condition through `CompanionInjury.applyClothing` instead of `addHoleFromZombieAttacks` (ripping sound routed through `SWMZombieTargetSfx`/BridgeSound).
- Wound effects: scratch sets `ParameterZombieState.State.AttackScratch`, `AddDamage`, `SetScratched`, blood; laceration sets `AttackLacerate`, `AddDamage`, `SetCut`; bite sets `AttackBite`, `AddDamage`, `SetBitten`, blood (Neck adds extra blood/splats). Pain stats: scratch/laceration pain type 1, bite pain type 2; returns `true` when a wound path completes (also client early return after `GameClient.sendZombieHit`).
- **Companion interaction:** `IsoZombie.cantBite()` ends with `return isNoTeeth();`. `Patch_NoTeeth` forces `isNoTeeth()` true for any `IsoZombie` target; for a target that actually owns `BodyDamage` (`IsoPlayer`/`IsoAnimal`), vanilla `AddRandomDamageFromZombie` sees `!zombie.cantBite()` false and skips the bite-override branch. For the companion the vanilla call remains unreachable because `Patch_NoTeeth` skips the vanilla `AttackCollisionCheck` block before any `IsoPlayer` cast; the plugin's `Patch_AttackAnimEvent` handles companion clothing/wounds via `CompanionInjury.applyClothing`/`applyWound` and `SWMZombieTargetTest` overrides. See `reference\b42-injury-system.md` §8.

### 12.5 Multiple attackers and drag-down / `EndDeath`

- `IsoGameCharacter.getSurroundingAttackingZombies(includeCrawlers)` counts zombies in the current square and 8 neighbors with `zombie.target == this`, `DistToSquared(zombie) < 0.81`, not crawling unless `includeCrawlers`, and current state `AttackState`, `AttackNetworkState`, `LungeState`, or `LungeNetworkState`. `testDefense` is disabled at 4+ (`<= 3` requirement) and each attacker `-5` defense chance.
- Per-hit scaling and drag-down use this count as described in §12.4; `zombiesAttacking` is floored at 1 for thresholds, while drag-down uses the actual `dragDownZeds = getSurroundingAttackingZombies(lore.zombiesCrawlersDragDown)`.
- Drag-down trigger in `AddRandomDamageFromZombie`: `neededZedToDragDown = 3` (lore strength `1` → `2`, `3` → `6`). When target `hitReaction != "EndDeath"`, `!isGodMod()`, `dragDownZeds >= neededZedToDragDown`, `lore.zombiesDragDown` (default true), and `!isSitOnGround()`: sets all three chances to `0`, `setHitReaction("EndDeath")`, `setDeathDragDown(true)`. Otherwise `setHitReaction(hitReaction)`.
- `IsoPlayer.updateDeathDragDown`: if `deathDragDown`, not god-mode, and `hitReaction != "EndDeath"`, scans the 3×3 squares for a live non-floor zombie; if found sets `attackedBy`, `hitReaction="EndDeath"`, `blockMovement=true`, and returns. If none, `setDeathDragDown(false)`; on client only warns, `setHitFromBehind(false)`, and `Kill(null)`.
- Player reaction chain: `hitreaction`; `hitreaction/to_hitreaction-endDeath.xml` when `hitReaction == "EndDeath"`; `AnimSets/player/hitreaction-endDeath/EndDeath.xml` (`Bob_EndDeath`) emits `DeathSound` at Start and `Death` at End (`setOnFloor(true)`; `Kill(attackedBy)` skipped on server).
- Attacker chain: `AttackState.execute` sees `success` + `bAttack` + `targethitreaction == "EndDeath"` → outcome `enddeath`; `enddeath.xml` emits `EatBody` at 98%, setting `EatingStarted=true`, `setEatBodyTarget(target, true)`, `setTarget(null)`; `AttackState.exit` also converts an on-floor target to eat-body and clears target.
- Sandbox defaults: `ZombieLore.ZombiesDragDown` true, `ZombieLore.ZombiesCrawlersDragDown` false; MP field flags exist in `network/fields/hit/Player.java` and `Bite.java` (`grepped only`).

### 12.6 `AttackNetworkState` is not a mirror

`AttackNetworkState.enter`/`execute` set `AttackType="bite"` when not crawling and maintain an `attackOutcome` field, clearing `AttackDidDamage`/`ZombieBiteDone` on enter. Differences from `AttackState`: `execute` sets `SKIP_TEST_DEFENCE=true` when `PlayerHitReaction` is non-empty but does **not** call `testDefense`; its `animEvent` branch runs only for `GameClient.client && zombie.isRemoteZombie()`, handles `SetAttackOutcome` from stored outcome, plays scratch/laceration/bite sounds and blood only when `zombie.target instanceof IsoPlayer`, and handles `EatBody`/`SetState`; it never calls `triggerPlayerReaction`. For an `IsoZombie` companion target in network state, no collision/reaction handling runs. SWM patches only `AttackState`.

## Appendix A. Hearing/Pathing Context — `IsoZombie.RespondToSound()`

Sound does **not** set `target`. It drives pathing and the `soundSourceTarget` field and is included only because `updateInternal()` invokes it after the target is lost.

- Called from `updateInternal()` when `timeSinceSeenFlesh > 240.0F && timeSinceRespondToSound > 5.0F`.
- Skips if `ghost`, `isUseless()`, server, or client remote zombie.
- Repeating-sound early stop: if in `PathFindState`/`WalkTowardState` with goal sound, same z, `soundSourceRepeating`, `DistToSquared(pathTarget) < 16`, `LosUtil.lineClear != Blocked`, and `!isNearSirenVehicle()` → clears `bPathfind`, `bMoving`, `setPath2(null)`.
- `soundReactDelay` counts down; returns while `> 0`.
- Sound selection:
  - `WorldSoundManager.instance.getSoundZomb(this)` + `getSoundAttract(sound, this)`.
  - If `attract <= 0` → `sound = null`.
  - Else stores `soundAttract`, `soundAttractTimeout = 60`.
  - Also checks `getBiggestSoundZomb(floor(x), floor(y), floor(z), true, this)`; uses it if `soundAttractTimeout == 0` or `soundAttract * 2 < soundB.attract`.
  - Repeating sound within `dist < 25` and `LosUtil.lineClear != Blocked` → `sound = null`.
- `shouldStopThumpingToRespondToSound(sound)`:
  - False if sound null, source is zombie, radius `< 10`, not in `ThumpState`.
  - If target is `IsoGameCharacter`: returns false when target location known and dot with forward direction `> 0`; or when location unknown and dot with `lastTargetSeenX/Y > 0`.
  - Otherwise returns `dot(sound.x, sound.y) < 0`.
- If sound found:
  - `soundSourceTarget = sound.source`.
  - `soundReactDelay = Rand.Next(0, 16)`.
  - `delayedSound = sound.x/y/z`.
  - `soundSourceRepeating`, `soundSourceIsPlayer`, `soundSourceIsPlayerBase` copied.
- When `delayedSound.x != -1 && soundReactDelay == 0`:
  - `dist = Manhattan(zombie, sound) / 2.5F`; random offset `Rand.Next(-dist, dist)` added to soundX/Y.
  - If already in `PathFindState`/`WalkTowardState` with goal location or sound:
    - If not `IsoUtils.isSimilarDirection(...)` → `setTurnAlertedValues`, `pathToSound`, `setLastHeardSound`, `allowRepathDelay = 120`, `timeSinceRespondToSound = 0`; then `return`.
  - If `timeSinceRespondToSound < 60` → `return`.
  - If not similar direction → `setTurnAlertedValues(soundX, soundY)`.
  - If `LosUtil.lineClear(...) != Blocked`:
    - `pathToSound(soundX, soundY, soundZ)`; `setLastHeardSound(pathTarget)`.
  - Else:
    - `offsetHearing = 2`; rain `> 0.5` → `5`; sandbox `lore.hearing == 1` → `-2`; `== 3` → `+2`; clamped `2..10`.
    - Random `heardX/Y` in `[-offsetHearing, offsetHearing]`.
    - `pathToSound(soundX + heardX, soundY + heardY, soundZ)`; `setLastHeardSound(pathTarget + heard)`.
  - `allowRepathDelay = 120`; `timeSinceRespondToSound = 0`.

`shouldSprint` returns true when `target != null` or `soundSourceTarget != null && !(soundSourceTarget instanceof IsoZombie)`.

## Not verified

### Base engine still not verified

- `AttackVehicleState` internals (only its `isPassengerExposed` and `isCharacterAdjacentTo` references were seen).
- `WorldSoundManager.getSoundAttract` / `getBiggestSoundZomb` selection internals.
- `SleepingEvent` context around `zed.spotted(chr, true)` (only the grep match was read).
- `getSneakSpotMod` levels 9–10.
- Lua-side `OnZombieUpdate` hooks and any mod overrides.
- Action-group XML transitions not listed in section 7.4 (e.g., `attack`, `face-target`, `pathfind` exit transitions, `attackVehicle` group).
- Network internals inspected for the base path (`NetworkZombieManager.canSpotted`, `NetworkZombieAI`, `NetworkZombieMind`, `NetworkZombiePacker`, `NetworkZombieSimulator`) are narrowed to the MP companion behavior below; do not treat inspected pieces as proof of companion support.

### SP companion overlay — known gaps / not verified

- Companion on-floor, different-floor, and no-LOS edge cases; the current SP implementation does not filter these (null current squares are skipped before both branches).
- Long-range companion target retention because the maintenance branch runs before the 50-tile acquisition check.
- Full MP server/remote companion targeting and target/path-goal serialization: `Patch_PathToCharacter` covers the local companion character goal by sending `Goal.Location`, but remote companion targeting/character sync is still not verified; the companion must also resolve on the server through `ServerMap.instance.zombieMap`/the online ID for the companion hit packet chain.
- SP companion defense roll path verified in `BRIDGE_1V1_DEFENSE` (test-only `chance=100`: roll executes, companion `BiteDefended` reaction, attacker enters `hitreaction`/`Zombie_Bite_Defended`, no companion attack). The MP hit-packet chain (`Patch_SendZombieHit` packet, `Patch_HitPlayerSet`/`Patch_HitPlayerProcess` server application) still has no in-game verification.
- `AttackNetworkState` companion reaction behavior; the current SP implementation does not patch it.
- `PathFindBehavior2.pathNextIsSet` clearing covers only paths issued by this plugin, not every base `WalkTowardState`/`PathFindBehavior2.pathToCharacter` call.
- Lua boolean `true` set by another mod versus AnimSet string `"true"` for `<isTrue>ZombieBiteDone</isTrue>` under `ActionContext`/`CharacterVariableCondition`; AnimSet values are confirmed as literal `ZombieBiteDone=true`, but whether a Lua boolean satisfies `<isTrue>` identically remains `not verified`.
- Origin/type of `targethitreaction` used in `AttackState.execute`'s enddeath check not traced.
- Defense-to-`AttackCollisionCheck` ordering (whether the zombie leaves `attack` before TimePc 0.2) is timing-dependent and not runtime-verified.
- Effect of `setUseless(true)` on a target under SP companion maintenance; `Patch_Spotted`/`Patch_ZombieUpdate` do not check `isUseless()`.
- `Rand.NextBool(int)`/knife-skip exact probability semantics (the int parameter is named `invProbability`), `SwipeStatePlayer`/`CombatManager.calculateAttackVars` beyond `calculateAttackVars`, and `AttackNetworkState` full network sync internals were not read in full.
- In-game attack-path verification covers the SP companion defense roll (`BRIDGE_1V1_DEFENSE`, test-only `chance=100`: 3/3 success rolls; companion `BiteDefended` -> `Bob_BiteDefend`; attacker `hitreaction` -> `Zombie_Bite_Defended`; no attacker `staggerback`) and the forced-failure path (`chance=0`: `chr=Bite` hitreaction, `BridgeSound` `ZombieScratch` + `VoiceFemalePainFromScratch`/`VoiceFemalePainFromLacerate` logs). `ZombieBiteDone`, `AttackType`, `cantBite`, clothing-blocked failure, bite SFX, drag-down, and MP remain unverified in game.
- Source-snapshot claims about `NetworkZombieMind` goal logging/`Goal.None` and `NetworkZombieAI` serialization are observed from the current sources, not guaranteed engine behavior.

Reference only: re-read the owning class/method before relying on any behavior here. Return to `rules/npc-stats.md`, `rules/viewpoint-java.md`, and `rules/edit-gate.md` 10a for planning and patch rules.
