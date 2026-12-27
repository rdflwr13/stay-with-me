# Gun System, Ammunition Resolution, Damage, and Bow Compatibility Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of BridgeGunRules, BridgeGunfight firing/reload mechanics, BridgeGunServer, home ammo fetch, and BridgeBowCompat. BridgeGunfight is split across client/combat/BridgeGunfight.lua, BridgeGunfightTarget.lua, BridgeGunfightFire.lua, and BridgeGunfightReload.lua. Targeting: rules/combat.md; magazine care: rules/equipment.md; ammo freeze, item records, fetch shells: rules/items-ammo.md. -->

### Gunfight Split Layout (Mandatory)

`BridgeGunfight` is one logical module split across four files under `client/combat/`. Do not call a submodule's file-local function from another file, and do not treat `GF._` exports as public module API: they are internal cross-file entry points for the BridgeGunfight split only.

| File | Owns |
|---|---|
| `BridgeGunfight.lua` | Core state, shared `U`/`M`/`C` tables, assignment/draw/stow, `update`/`tick`/`reset`/`followTick`, shared presence/mark/plant helpers. Internal cross-file exports: `GF._.hasMagProfile`, `magCareProgress`, `lineClearFor`, `clearNeedCache`, `clearAmmoPresence`, `presenceTtl`/`presenceRead`/`presenceWrite`, `tellServer`, `plant`, `maintenancePlant`. |
| `BridgeGunfightTarget.lua` | Gun targeting/picking/peek, close-quarters/band math, hold-band/line checks, reposition, reload-flee, climb/fence approach, and standoff. Public: `validTarget`, `closeQuarters`, `preferredBand`, `retreatDistance`, `holdBand`, `facingOf`, `inGunArc`, `crowdDanger`, `startFenceApproach`. Internal: `GF._.zsAlive`, `zsHealth`, `targetOk`, `pickTarget`, `peekTick`, `blockedBy`, `blockedRetarget`, `stopForAim`, `repositionTick`, `meleeEligible`, `reloadFleeTick`, `climbTick`, `fenceApproachTick`, `standoffTick`. Local: `zsRisen`, `zsHarmless`, `standoffClear`, `standoffLeash`, `standoffWithinLeash`, `standoffMeleeEligible`, `standoffDetourTick`, `standoffStop`, and other file-only helpers. |
| `BridgeGunfightFire.lua` | Ammo readiness, firing, hit/shot FX, home-ammo opening, out-of-ammo/melee fallback, and client MP shot results. Public: `hasAmmo`, `hasPrepAmmo`, `recoveringAmmo`, `reloadSourceReady`, `readyAmmo`, `onResult`, `onFx`. Internal: `GF._.fire`, `isBowGun`, `reserveNear`, `meleeReady`, `noMeleeFree`, `reloadFleeNeeded`, `meleeThreat`, `reloadBlocked`, `meleeReleaseReady`, `swingRecoveryReady`, `transferHoldsReload`, `idleReloadWanted`, `refillNeed`, `startAmmoOpen`, `homeAmmo`, `ammoOpenTick`, `trulyOutOfAmmo`, `forceMeleeFallback`, `outOfAmmo`. Local: `applyGunHit`, `shotFx`, `checkLowAmmo`, `loadableReserve`, `gunCandidates`, `finishAmmoOpen`, and other file-only helpers. |
| `BridgeGunfightReload.lua` | Reload state machine, magazine care, manual eject/unload, reload cancellation, and reload MP results. Public: `clearManualEjectHold`, `manualEjectHoldActive`, `cancelMagCare`, `magazineCareNow`, `interruptReload`, `ejectMagDesc`, `canEjectGun`, `canUnloadRounds`, `unloadRoundTicks`, `ejectNow`, `resetAim`, `interruptForFlee`, `finishManualEject`, `fastForwardTick`, `onReloadResult`. Internal: `GF._.startReload`, `reloadTick`, `cancelReload`, `magazineCare`, `advanceMagCare`, `magCareBegin`, `magCareEnd`, `clearReloadSpeed`, `tellReload`. Local: `advanceReload`, `finishReload`, `finishMagCare`, `beginReload`, `setReloadStage`, `reloadMoving`, and other file-only helpers. |

### Gun Ownership Map (Mandatory)

| Area | Owner |
|---|---|
| Gun description and stats | `BridgeGunRules.describe(item)` — identity, range, damage, accuracy, sound, projectiles, ammo, reload, classification |
| Per-shot descriptor | `BridgeGunRules.shotDesc(desc, item)` — `ggsShotDesc` then `applySilencer` |
| Reload family | `BridgeGunRules.familyOf(desc)` |
| Accepted ammo, boxes, cartons | `BridgeGunRules.ammoTypesFor(desc, owner)`, `ammoAccept(desc)`, `boxTypesFor(roundType, gun)` |
| Box and carton resolution | `unpackOf`, `exactOutput`, `cartonBreakdown`, `findAmmoBox`, `openAmmoBox` |
| Loose rounds | `findLooseRounds`, `removeOneLooseRound`, `removeItemById`, `takeLooseRounds` |
| Reload state machine | `BridgeGunfightReload.lua`: internal `GF._.startReload` and `GF._.reloadTick`; local `advanceReload` and `finishReload` |
| Shot resolution and formulas | `BridgeGunfightFire.lua` local `applyGunHit` (hit/crit application); exported `hitChance`, `aimTicks`, `effectiveRange`, `reloadFactor`, `rollDamage`, `NPC_DAMAGE_SCALE` |
| Home ammo fetch | `BridgeFetch.findAmmo`, `hasAmmoStock`, `homeLoose`, `pullLoose`, `pullAmmo`; `BridgeGunfightFire.lua` internal `GF._.homeAmmo`/`startAmmoOpen`/`ammoOpenTick`; core state `BridgeGunfight.ammoBorrow` |
| Multiplayer authority | `BridgeGunServer.Commands.gunShot`/`gunReload`; `BridgeServer.gunDescFor`; results `gunResult` (`BridgeGunfightFire.lua` `onResult`)/`gunReloadResult` (`BridgeGunfightReload.lua` `onReloadResult`) |
| Bow compatibility | `BridgeBowCompat.lua` |
| Gun standoff / backstep | `BridgeGunfightTarget.lua`: internal `GF._.standoffTick`; public `preferredBand`, `retreatDistance`, `crowdDanger`; local `standoffDetourTick`, `standoffStop` |

`startReload`, `advanceReload`, `reloadTick`, `finishReload`, and `applyGunHit` are not public `BridgeGunfight.*` functions. In `BridgeGunfightReload.lua`, `startReload`/`reloadTick` are internal cross-file `GF._` functions and `advanceReload`/`finishReload` are file-local; `applyGunHit` is file-local in `BridgeGunfightFire.lua`. Call `GF._` functions only from another BridgeGunfight split file, never from outside the split.

`BridgeGunRules.MARK = "bridgePrimaryGun"` is the assigned-gun mark stored in the item's modData, set/cleared by `BridgeGunfight` locals `setMark` on assign/unassign, and read by `isAssigned`/`marked`. `BridgeGunfight.assignedId` is the in-memory holder; both must agree.

### Reload Families (Mandatory)

`BridgeGunRules.familyOf(desc)` returns, in this exact order:

1. Non-table desc → `unsupported`.
2. `external == true` or `magazineType ~= nil`: reload type contains `handgun` or `kind == "Handgun"` → `handgun`; otherwise `rifle`.
3. Non-external reload type contains `shotgun` → `shotgun`; contains `revolver` → `revolver`; contains `boltactionnomag` → `rifle_nomag`.
4. `ammoTypeKey == nil` → `unsupported`.
5. `projectileCount > 1` → `shotgun`.
6. `kind == "Handgun"` → `revolver`.
7. Otherwise `rifle_nomag`.

Family controls reload stages, bump animations, and whether magazine care applies (`rules/equipment.md`).

### Reload and Ammo State Contracts

- **Overview:** `startReload` picks an ammo source and starts; `advanceReload` runs load/rack stages and consumes loose rounds or magazines; `reloadTick` keeps animation/timing; `finishReload` applies rounds and returns to aim. Unload/eject/magazine care use the same family logic.
- **`BridgeGunRules.setRounds(item, rounds, containsClip)`:** clamps negative to 0; Gunsmith internal guns force `containsClip = false`; non-gun items clamp to `getMaxAmmo()`; `containsClip == true` sets the clip flag then `setCurrentAmmoCount`; otherwise sets count then `setContainsClip` only when `containsClip` is non-nil.
- **`BridgeGunRules.loadedRoundType(item)`:** Gunsmith loaded type first, then the last entry of `modData.AmmoList`, then `getAmmoType():getItemKey()`.
- **`BridgeGunRules.ammoListOf(item)` / `setAmmoList(item, list)`:** read/write the multi-round `modData.AmmoList` copy used for multi-ammo guns.

### Gun Standoff and Backstep Policy

`BridgeGunfightTarget.lua` owns internal `GF._.standoffTick`, public `BridgeGunfight.preferredBand`/`retreatDistance`/`crowdDanger`, and local `standoffDetourTick`/`standoffStop`; `FOOT` step execution and follow backstep are in `rules\movement.md`; nodes/clips in `rules\animation.md`.

- **Gates:** `GUN.STANDOFF_ON == true`; body/red/mode/BridgeMove present; not `BridgeFight.flee`, `BridgeFight.state == "swing"`, `reloadFlee`, or `followHold`; stance other than `"melee"` unless `K.RELOAD_STANDOFF` and `recoveringAmmo(body)` with no melee fight; `gunShoveAt == nil`; `BridgeData.gunUseOf(Bridge.store) ~= "off"`; scan `S` from `BridgeGunfight.scan` or `BridgeFight.scan(body, red)`.
- **Band math:** `preferredBand(body, mode)` starts from gun range (`BridgeGunRules.range(gunItem)` or `gun.range`), uses half-base pellet/close-quarters clamps or `clamp(base * GUN.PREF_FACTOR 0.62, GUN.PREF_MIN 6.0, GUN.PREF_MAX 13.0)`, caps at `modeRange * GUN.MODE_RANGE_CAP 0.8` when `modeRange > 0`, floors at `GUN.PREF_FLOOR 3.0`; `floor = preferred * GUN.BAND_FLOOR 0.85`; `ceiling = max(preferred * GUN.BAND_CEILING 1.55, modeRange > 0 and modeRange or base)`. `retreatDistance(preferred, floor) = min(floor, max(GUN.RETREAT_MIN 3.0, preferred * GUN.RETREAT_FACTOR 0.5))`; stored in `BridgeGunfight.retreatAt`. `BridgeFight.gunScanRadius = max(7.0, preferred + 2.0)`; scan radius `max(GUN.STANDOFF_SCAN 7.0, gunScanRadius)`. Keep the formula: lower pellet/close-quarters preferred values can produce `floor < 3.0`.
- **Threat/need:** `stepping = stepOwner == "gun" and state == "step"`; `crowd = crowdDanger(S)`. A usable zombie is alive, health > 0, not harmless, not knocked down, and within `maxD`. While stepping, reuse `stepTarget` if usable within scan; else nearest of `BridgeGunfight.target` (within `retreatAt`), `S.pressThreat` (within `retreatAt`), `S.standThreat` (within `GUN.PERSONAL_SPACE 3.0`), then `S.standThreat` within scan if `crowd`. No threat clears detour and calls `standoffStop()`. `need = stepping or d <= retreatAt or crowd`; otherwise stop. Hold windows: `standoffHoldAt` (set `now + GUN.RETREAT_REPLAN` 15 after a failed step) blocks a new step; when `d >= retreatAt`, `retreatHoldUntil` and `standoffAt + RETREAT_REPLAN` also block. `standoffMeleeEligible(body, S)` or `BridgeGunfight.reposition` stops and returns false.
- **Movement handoff:** `standoffTick` calls `BridgeFight.footStepGun(body, red, threat, mode, opts)` with `gun`, `scan`, `preferred`, `floor = retreatAt + 0.01`, `ceiling`, `stopAt = retreatAt + GUN.RETREAT_EXIT_ADD 1.5`, `leashMult = GUN.STANDOFF_LEASH_MULT 1.5`, `stepMin = GUN.STEP_MIN 1.2`, `stepMax = GUN.STEP_MAX 3.5`, `stepScale = GUN.STEP_SCALE 0.8`, `allowShoot`, `flank`, and `validTarget = usable(z, scan)`. `footStepGun` sets `use.gun = true` and calls `FOOT.footTick(..., 0, use, use.scan)`. Gun `footStart` requires target alive, `validTarget`, `S.standD <= BridgeFight.gunScanRadius`, and passes only when `tooClose` (`d < opts.floor`), `crowded` (same predicate as movement), or `crowdDanger(S)`. Successful step sets `standoffMoving`/`moving`, `state = "backstep"`, `standoffAt = now`, clears detour, and logs `gun backstep ...`.
- **Detour fallback:** when a straight step cannot start while `d <= retreatAt`, or when `BridgeRoute.stall(body, nav, { ticks = 60, move = 0.3 })` returns `"stalled"`, `standoffDetourTick` asks `BridgeRoute.detour(..., { step = 1.6, ticks = 150 })`. It requires `standoffClear(body, px, py, bz)`, `standoffWithinLeash(red, px, py, standoffLeash(mode))` (`mode.leash * 1.5`), and the detour point not closer to the threat by more than 0.25. On success it calls `BridgeMove.goToward(..., true)`, sets `standoffMoving`/`moving`, `state = "backstep"`, `info = "backstep detour"`, `standoffDetourUntil = now + 150`; it ends early on threat death, timeout, `d >= retreatAt + 2.0`, or reaching within 0.6 of the point. Two blocked detours set `standoffHoldAt = now + 120` and clear the detour. When the straight step cannot start and `d <= retreatAt`, `tryEscapeClimb` runs if `now >= BridgeFight.stepReadyAt`.
- **State, bump, firing:** `retreat = standoffMoving == true or stepOwner == "gun"`; `state = retreat and "backstep" or "aim"`. `plant` uses `NA_BackstepBow`/`NA_AimBow` for bows and `NA_Backstep`/`NA_Aim` + `gun.kind` for others (`NA_BackstepBow` covers both bow types through `SWMBowRangedType`; nodes in `rules\animation.md`); it only calls `setBumpType` when the name changed. `GUN.SHOVE_RANGE` 1.05: a successful `BridgeFight.gunShove` clears `standoffMoving`/`moving` and returns false. `state == "backstep"` is also used for `"backstep before reload"` (`d < floor and retreat` when rounds are empty) and `"hold fire: <why> (retreating)"` when `standoffMoving` and the line is blocked. `standoffStop` sets `plantRequired = true` if it was moving and not satisfied, clears standoff/movement fields, and preserves `pendingClimb`/`cross`. `plantRequired` is not set while `state == "backstep"`, `standoffMoving`, or `stepOwner == "gun"`; while set and state is not backstep, shooting waits for `PLANT_TICKS` after `stationarySince`. Logs: `standoff detour ...`, `footwork ...`, `gun shove ...`, `standoff stop ...`.
- **Gun shove handoff:** `BridgeFight.gunShove(body, t)` delegates to `BridgeMelee.gunShove(body, t)`. Melee checks `SHOVE.ON`, `BridgeGunfight.gunShoveRetargetAt`, `shoveReady`, a standing/shoveable target, and `reach.shoveGunReach`; clears gun aim fields; sets `BridgeGunfight.gunShoveTarget`/`shovePreferred`; chooses `BridgeFight.BUTTSTROKE_ANIM` (`ShoveRifle`) when Buttstroke is active and the held weapon is a rifle; starts the shove; and sets `gunShoveAt`/`gunShoveRetargetAt`/info. There is no `BridgeMelee.requestShove` or `BridgeGunfight.beginGunShove`. Shove target/crit/damage rules are in `rules\combat.md`.

**Not verified:** `allows` gating of the `standoffTick` call; `K.PLANT_TICKS` value; `crowdDanger`, `standoffClear`, `standoffWithinLeash`, `standoffMeleeEligible`, `tryEscapeClimb`, `BridgeMelee.gunShove` internals; usage sites of `GUN.STANDOFF_MIN`, `STANDOFF_EXIT`, `STANDOFF_MAX`, `STANDOFF_STUCK`, `STANDOFF_ARRIVE`; in-game verification.

### Ammunition Acceptance and Box/Carton Resolution

- **`ammoAccept(desc)`** returns `{ rounds, boxes, cartons }`: rounds from `ammoTypesFor(desc)` plus `desc.ammoTypeKey`; boxes from `desc.ammoBox` (when it matches round type) and `boxTypesFor(roundType, desc)` (only if `itemExists`); cartons only when at least one box was found, scanned from item scripts whose full name contains `Carton`, walking `unpackUp` up to two levels into the box set, sorted.
- **`boxNameCandidates(roundType)`** generates `<Bare>Box`, `<Bare>_Box`, replacements of `Bullet`/`Bullets`/`Shell`/`Shells` with `Box`, `_Bullet`/`_Shell` with `_Box`, and stripped `_?Bullets?`/`_?Shells?` plus `Box`. `boxTypesFor` resolves candidates across the gun module, round module, `MarzGuns`, and `Base`, then merges `Gunsmith.boxTypes`. It never generates `Pack` or `Crate` names.
- **`unpackUp(fullType)`** only maps `Crate` → `Carton` and `Carton` → `Box`, and returns nil unless the target item exists.
- **`unpackOf(itemType)`** resolves a recipe from `getDoubleClickRecipe` → `getCraftRecipe`, falling back to the unpack recipe index (`findUnpackRecipe`); it requires the item to be non-ammo with `getMaxAmmo() <= 0`, appends `unpackUp(itemType)` to candidate outputs, and returns `{ out, exactOut, amount, ticks, recipe }` with `ticks = max(15, floor(recipeTime * 5))` (default 75). It is cached in `BridgeGunRules.unpackCache`.
- **`cartonBreakdown(itemType)`** requires a recipe, `amount > 1`, a single exact output (or `spec.out[1]` when exactly one output), and `unpackUp(itemType) == out`; returns `{ out, amount, ticks }`.
- **`findAmmoBox(body, gun, items, owner)`** builds the wanted map from `ammoTypesFor`: `gun.ammoBox` is only a fast path when `exactOutput(unpackOf(gun.ammoBox)) == types[1]`; each `boxTypesFor` box is wanted at depth 1 when its exact output is that round type; each `cartonCandidatesFor(boxType)` (which only replaces `Box` with `Carton`) is wanted at depth 2 when `cartonBreakdown(carton).out == boxType`. Selection is lowest round rank, then lowest depth, then first in `items`. Cached on `gun._ammoWantedCache` (including owner, module flags, ammo key/family and first/last accepted type); invalidated by `invalidateAmmoTypes`.
- **`openAmmoBox(body, item, outType, amount)`** removes one box unit (decrement count, or remove item), fills worn bags first then the main inventory, and **drops any leftover output on the ground square** (`AddWorldInventoryItem`) returning `false`. This is the frozen exception in Hard Rule 4.

### Loose Round Lookup and Removal

- **`findLooseRounds(body, desc, need, items, owner)`** scans `items` or `BridgeInventoryScan.items(body)`, groups matches by `ammoTypesFor` priority, and returns `entries, total` in that type order, stopping once `total >= need`; each entry has `{ item, count, type }`.
- **`removeOneLooseRound(body, desc, items, owner)`** loops accepted types in `ammoTypesFor` priority order; for each type, scans `items` (or `BridgeInventoryScan.items(body)`) for the first item whose full type is that key with `itemCount > 0`. It gets the item's owning container with `found:getContainer()` and removes one round with `container:RemoveOneOf(key, false)`. On success it calls `BridgeGunRules.bumpItems()` and returns the actual ammo item, not the enclosing bag. A count > 1 is decremented by the engine, not removed whole.
- **`removeItemById(body, id)`:** still exists and is used elsewhere (`BridgeGunServer`, `BridgeGardening`, EFZ fallback): count > 1 → `setItemCount(count − 1)` plus `sendItemStats` when `canSync`; count == 1 → `container:Remove`, `bumpItems`, plus `sendRemoveItemFromContainer` when `canSync`; returns the item. It is not used by `removeOneLooseRound`.
- **Engine detail:** `ItemContainer:RemoveOneOf(key, true)` recurses into nested bags and returns the outer container item (the bag), not the ammo. `RemoveOneOf(key, false)` on the item's owning container removes the round and returns the actual ammo item; never use `true` for loose-round removal.

### Home Ammo Fetch (BridgeFetch)

- **`BridgeFetch.findAmmo(gun, minRounds)`** returns `item, kind, value`. Kinds: `1` magazine (`roundsOf(it) > minRounds`), `2` loose rounds, `3` box, `4` carton (its box's exact output is accepted). Rank order is 1 → 2 → 3 → 4; within a kind higher `value` wins, then nearer distance (distance includes `+20` per floor). Gating: `useMag = gun.magazineType ~= nil or gun.hasClipProfile`; `useBox = useLoose = (not useMag) or gunMagCare`. **A magazine gun skips loose rounds, boxes, and cartons unless `gunMagCare` is on.** `hasAmmoStock(gun)` = `availableAmmo()` and `findAmmo(gun) ~= nil`.
- **Cache:** `BridgeFetch.ammoCache` keyed by gun fullType, home rect, owner, `gunMagCare`, included floors, and `minRounds`; TTL `AMMO_CACHE_TTL` (120, BridgePerf-overridable); discarded when the cached item has no container; cleared by `invalidateAmmoCache` (called by `pullItem` with label `"ammo"` and by `pullLoose`). Scan caps `AMMO_SCAN_CAP` (240).
- **`pullAmmo(gun, minRounds, need)`** returns `unavailable` when `availableAmmo()` is false, `absent` when nothing matches. Kind `2` → `pullLoose(gun, need)` (one best type, nearest containers first); kind `1`/`3` → `pullItem(item, "ammo")`; kind `4` validates `cartonBreakdown` and that the box's unpack exact output is an accepted round, otherwise returns **`unsupported`** and leaves the carton in storage. SP sets `BridgeGunfight.ammoBorrow = { src, itemId, cartonType, boxType, count = amount − 1 }` and clears it if the move fails; MP sends `pullItem(item, "ammo", { breakCarton = true })`, returns `requested`, and does **not** set `ammoBorrow`. Other paths clear `ammoBorrow`.

### Damage, Accuracy, and Skills

- **`rollDamage(gun)`:** `lo = minDamage or 1`, `hi = maxDamage or lo` (if `hi < lo` then `hi = lo`), `roll = ZombRand(0, 1001) / 1000`, `dmg = lo + (hi − lo) × roll`, returns `dmg × NPC_DAMAGE_SCALE` (`3.0`); non-table returns `3.0`. Crit is applied by `BridgeGunfightFire.lua` hit sites: `dmg × clamp(gun.critMult or 2, 1, 5)` (clamped 1..5), not inside `rollDamage`.
- **`hitChance(gun, distance, moving, aimingLevel)`:** `base = clamp(((hitChance or 50) + AIM_BONUS + 1.5 × level) / 100, 0, 1)`. `r = max(1, gun.range or MAX_RANGE)`. If `d <= r × 0.4`: `chance = base × CLOSE_BONUS` (1.15); else `far = min(1, (d − 0.4r) / 0.6r)`, `chance = base × (1 − FAR_PENALTY × far)` (`FAR_PENALTY` 0.25). If moving: `× MOVING_FACTOR` (0.85). Clamp to `MIN_CHANCE`/`MAX_CHANCE` (15..95) and return percent. Constants: `AIM_BONUS` 10, `MAX_RANGE` 60, `MIN_RANGE` 3.
- **`aimTicks(desc, aimingLevel)`:** `floor(aimingTime × 0.6 × (1 − 0.02 × level) + 0.5)`, minimum 10 (non-table returns 10; default `aimingTime` 40).
- **`effectiveRange(desc, aimingLevel)`:** `(range or maxRange) × (1 + 0.10 × level)`, clamped 1..60.
- **`reloadFactor(reloadingLevel)`:** `1 − 0.04 × level`, minimum 0.6.
- **Skills:** guns use `Aiming` for accuracy, aim time and range, and `Reloading` for reload speed. `BridgeGunfightFire.lua` awards `BridgeSkills.add("Aiming", 0.5, "shot")` per shot and `Aiming` 1 on hit (client and remote-result paths); `BridgeGunfightReload.lua` awards `Reloading` per round loaded in `advanceMagCare`/`advanceReload`. The hit console line is `shot hit <weapon> d=... chance=... roll=... dmg=... hp=before->after`. Companion skill store, Strength/Fitness/weapon-skill formulas, and `BridgeSkills.add`: `rules\skills.md`; Aiming/Reloading formulas stay here.
- **Bows:** with RadArchery or Fletcher active, `BridgeBowCompat` adds `Archery` to `BridgeData.SKILL_KEYS`/`BridgeSkills.TRACKED` and substitutes `BridgeSkills.level("Archery")` for the passed aiming level in `hitChance`/`aimTicks`/`effectiveRange` only when `archeryLevel()` is non-nil (it returns nil on a dedicated server, so server checks use the passed Aiming level). Companion bow shots still award Aiming XP at the existing hit sites; Archery rises through skill sharing or `add`.

### Settings (BridgeData.OPTIONS)

| Key | Default | Actual effect |
|---|---|---|
| `gunUse` | `"always"` | `always` or `off` |
| `ammoReserve` | `"free"` | `free`, `conserve`, `emergency` |
| `gunMelee` | `true` | Use melee when appropriate |
| `gunReloadIdle` | `true` | Reload between fights while idle |
| `gunMagCare` | `false` | Fill magazines while idle; also enables loose/box/carton candidates in `findAmmo` for magazine guns |
| `homeResources` | `true` | Use home resources |
| `homeAmmo` | `false` | Use home ammunition (`availableAmmo`) |
| `homeAllFloors` | `false` | Include all home floors |

There is no `ammoBreakdown` option key; breakdown is automatic in `findAmmoBox` and `BridgeFetch`. `ChangeLog.txt` describes "Ammo Breakdown" as a feature, not a setting.

### Multiplayer

- Client sends commands `gunShot` / `gunReload`; `BridgeGunServer` is authoritative and replies with `gunResult` (handled by `BridgeGunfight.onResult` in `BridgeGunfightFire.lua`) and `gunReloadResult` (`BridgeGunfight.onReloadResult` in `BridgeGunfightReload.lua`). `BridgeServer.gunDescFor(who, gunType, item)` describes the gun on the server and is owned by `server/BridgeServer.lua`; the server uses `BridgeGunRules.shotDesc(desc, held or gun)`.
- `clientAmmo` (`K.reloadClientAmmo` / `args.clientAmmo`) controls whether the client removes loose rounds/magazine locally after server approval.
- Remote shot FX are applied in `BridgeGunfight.onFx` (`BridgeGunfightFire.lua`); when `args.sound == "BowRelease"`, flash and smoke are suppressed.
- Known MP bow limitations: server-side bow accuracy/range uses the passed Aiming level; server-side bow damage uses `shotDesc` with the held item when available, so if `RadArchery_loadedArrow`/`fl_nocked` modData is not synced it can fall back to the bow script's default arrow.

### Bow Compatibility (RadArchery and Fletcher)

- Activates for `RadArchery`, `RadArcheryRestrung`, and `Fletcher` (mod ID list; `\`-prefixed ID accepted). Retries install every 60 ticks while active; wraps only after `BridgeGunRules` exports exist.
- Bow detection: RadArchery `RadArchery.Bows` keyed by item type; Fletcher `Fletcher.isHandBow` (fallback `isLauncher` + `launcherKind == "bow"`). `isBowDesc` accepts Fletcher `BOW_DEFS[fullType].kind == "bow"` or `Base.*` + `RadArchery.Bows`. Arrow list: Fletcher `arrowsByRank("arrow")` excluding `ARROW_DEFS[t].special`, or RadArchery `BowArrows` ordered by `BowArrowPreference`, returned as full item types by `ammoTypesFor`.
- Arrow damage multiplier resolves Fletcher `md.fl_nocked`/`Fletcher.bowArrow(item)` → `ARROW_DEFS[arrow].damage`, or RadArchery `RadArchery_loadedArrow` modData → `lastArrowByBowType[bowFullType]` → `ArrowByItemKey`/`AmmoByItemKey` entry `damageMulti` → fallback `RadArchery.loadedArrow(item)`. `applyBowFields` scales script min/max damage and sets `sound = "BowRelease"`, `flash = false`, `smoke = false` in both `describe` and `shotDesc`.
- `setRounds` forces `containsClip = false` for bows; Fletcher bows also set `setRoundChambered(rounds > 0)` and call `Fletcher.afterLoadAmmo`/`afterUnload`. `loadedRoundType` returns the loaded arrow (Fletcher `md.fl_nocked`/`bowArrow`, or RadArchery modData, then last arrow by bow type), then falls back to base.
- `findLooseRounds` / `removeOneLooseRound` wrappers: for Fletcher bows (hand bows) wrap both functions and merge `BridgeInventoryScan.items(body)` (or the caller's `items`) with the contents of `Fletcher.wornQuivers(body)` (`wornQuiver`/`wornBackQuiver`), deduped by item object, before delegating to the base `BridgeGunRules` function; explicit `items` arguments are preserved. On removal of an arrow (`Fletcher.ARROW_DEFS`, `ArrowByItemKey`, or `AmmoByItemKey`), records it in `lastArrowByBowType[bowFullType]` and writes `fl_nocked` + `Fletcher.setBowArrow` and/or `RadArchery_loadedArrow` on matching bows in primary/secondary hand, inventory, and `BridgeGunfight.gunItem`.
- Packs/crates are recipe-driven, not hardcoded: `boxTypesFor` adds `Base.RadPinpointCarbonArrowPack` as a box type for `Base.RadPinpointCarbonArrow`; `findAmmoBox` returns `Base.RadPinpointCarbonArrowCrate` with `out = ARROW_PACK` and `amount = unpackOf(crate).amount`; `cartonBreakdown` returns the crate breakdown to `ARROW_PACK`. Fletcher `Fletcher.CarbonArrowBox` uses the generic path: `boxTypesFor` derives it from `Fletcher.CarbonArrow`; `BridgeGunRules.recipeAcceptsOut`/`findUnpackRecipe` accepts a Fletcher-module output whose item script DisplayCategory is `Ammo`, so `unpackOf("Fletcher.CarbonArrowBox")` resolves `FL_OpenCarbonArrows` (`out = Fletcher.CarbonArrow`, `amount = 6`, `ticks = 150`). No parallel box resolver or hardcoded Fletcher box table. (The 12-arrow / 5-pack counts live in the RadArchery item scripts.)
- `RadArchery.unnockNow` is wrapped: players call the original; non-players get `loadedArrow` → `stowArrow` (default `"Base.RadCarvedArrow"`) → `setCurrentAmmoCount(0)`.
- `BridgeBowCompat.syncFletcherVisual(body, item)` syncs Fletcher hand-bow looks on the companion: worn `fletcher:bow` visual via `Fletcher.wantedVisual(body, bow, def, loading, aiming)` (`loading` = `BridgeGunfight.reloadStage ~= nil` or state `reload`/`reload-flee`; `aiming` = state `aim`/`backstep`/`peek`/`sidestep`), `Fletcher.HELD_SPRITE` on the held item, nocked-arrow visual via `Fletcher.wantsArrow`/`arrowVisualFor`/`syncArrowVisual`, stray hidden visual cleanup, and `Fletcher.syncBowSprites` when no hand bow is held so stowed bows get `_Back`/`_BackBag`. Called from `Bridge.weaponVar`, `BridgeGunfight.stow`, `U.attachGun`, and `BridgeGunfight.tick`. `Bridge.weaponVar` sets `SWMBowRangedType` (`"bow"` for RadArchery bows, `"fletcher"` for Fletcher hand bows, `"none"` otherwise); for Fletcher bows it sets `NotAloneWeapon = "bow"`, `NotAloneRifle = ""`, `Weapon = "firearm"` so custom 2h/rifle nodes do not override the bow nodes. SWM zombie bow AnimSet nodes are split by `SWMBowRangedType`: RadArchery nodes (`"bow"`) use `Bob_Rad*_Bow` clips; Fletcher nodes (`"fletcher"`, `*_fletcher.xml`) use Fletcher's shipped `Fletcher_Bow_*` clips (Idle, Hold, Release, Nock, Strafe_WalkBwdAimRifle, Carry_*).
- Not handled by the compat: Fletcher crossbows, bolts, `Fletcher.AluminumBoltBox`, Fletcher special arrows (fire/flare/bomb/noise/message/rope/fishing), arrowhead packs, launchers, firecracker arrow detonation, lodged arrow recovery, broken-arrow mechanics, and RadArchery's player-only nock/unnock animation for companions.

### Compatibility Wrapper Chain

`describe` consults WeaponSystems `Magazine` (`GetMagazineTypesForGun`), Gunworks ammo/speed-loader modules, `XannyArmsCore` magazine options, Gunsmith magazine/ammo/box hooks, and `ggsEnrichDesc`; `shotDesc` wraps `ggsShotDesc` and `applySilencer`; `MarzGuns` rifles get multi-hit except the six excluded types (`MARZ_RIFLE_EXCLUDE`). EFZ wraps the exported functions at the file tail (`describe`, `findLooseRounds`, `removeOneLooseRound`, `findAmmoBox`, `ammoAccept`) with base-path-first forwarding, `desc.efzAmmo` fast paths, and record migration (`efzMigrateRecord`/`efzNoteSizes`). Bow compat (`BridgeBowCompat`) is another wrapper layer. New mod support wraps the existing owner chain; never intercept the vanilla path or add a parallel lookup, removal, or box resolver.

### Gun System Hard Rules

1. No second family resolver, ammo acceptance table, loose lookup, box/carton resolver, or ammo cache. Extend `BridgeGunRules`/`BridgeFetch` owners.
2. Original exact-match path runs first; a mod fallback runs only after nil/empty. Never alter `Base.556Box` or `Base.556Bullets` (`rules/items-ammo.md` Ammunition-Specific Hard Rules).
3. A removal must return the real removed item and bump items; remove from the item's own container with `RemoveOneOf(key, false)`, never `RemoveOneOf(key, true)` for nested containers, and never return a stand-in.
4. `openAmmoBox`'s ground spill is frozen base-game behaviour; do not copy it into new code and do not change it without a user request.
5. No new settings key for gun or ammo behaviour; reuse `gunUse`, `ammoReserve`, `gunMagCare`, `homeAmmo`, `homeAllFloors`.
6. Bow compat reads `RadArchery`/`Fletcher` tables rather than hardcoding arrow item types beyond the existing constants; Fletcher crossbows, bolts, `AluminumBoltBox`, special arrows, arrowhead packs, and launchers are out of scope until the user asks.
7. After any change to ammo acceptance, box/carton, or fetch paths, run the mandatory ammo regression set (`rules/items-ammo.md` rule 6) plus one carton and one arrow-crate case.
8. Ammo state stays out of `rec.items` (`rules/items-ammo.md` rule 7).
