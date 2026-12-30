# B42 Java Injury/Wound System Reference

> **Reference only.** This file is not a rule manual and is not loaded by the Domain Rules Lookup router. Re-read the owning class/method before relying on a behavior claim; where this file and code disagree, code wins. Items listed under **Not verified** are `not verified` under `rules/edit-gate.md`.

Source basis: decompiled Java under `C:\Users\Michael\Zomboid\DecompiledGame` (Vineflower over the installed game jar) plus the installed game media attack AnimSet, captured 2026-12-17. Re-verify after any game update.

**Companion/non-player key fact (base engine):** `BodyDamage` is created for `IsoPlayer && !IsoAnimal` (with `Moodles` and `XP`) and separately for `IsoAnimal` (with `BodyDamage` only). It is `null` for `IsoZombie` and other characters; `getMoodles()` is also null on `IsoZombie`. The per-tick `BodyDamage.Update()` guard also skips `IsoZombie` and animals, so an `IsoAnimal`'s `BodyDamage` instance never ticks through `Update()` either.

**StayWithMe companion overlay (SP, `src\swmzombietarget`):** `Patch_GetBodyDamage` returns a plugin-owned `BodyDamage` for the exact `Bridge.body` `IsoZombie` identity (`CompanionInjury.bodyDamageFor`, `WeakHashMap` cache, no `isDead()` in the advice). `Patch_BodyDamageUpdate` skips vanilla `BodyDamage.Update()` for her and calls `CompanionInjury.tick`, which runs `BodyPart.DamageUpdate()` for all 17 parts, propagates part infection/fake flags and infection timestamps (no mortality health drain/death), and calls `calculateOverallHealth()`. `Patch_CombatDamage` (`CombatManager.applyDamage(BodyPart,float)`) and `Patch_BodyDamageHealth` (`BodyDamage.ReduceGeneralHealth(float)`) skip companion HP loss; `Patch_UpdateBandages` skips vanilla `updateBandages()`/`Bandages.update` companion bandage-model item creation. `getMoodles()` remains null on her. Lua APIs: `swmzombietarget.CompanionInjury.injuries()`/`describe()`/`lastRoll()`/`testInjure`; `BridgeHeal` manual self-treatment (`heal self`, `wounds self`).

For the zombie attack-state chain, attack overlays, `AttackState`/`AttackNetworkState` differences, and defense/shove flow, see `reference\b42-zombie-targeting.md` §§7.9, 11, 12. This reference owns the per-character wound container, per-part wound state, injury math, weapon/animal/fire/vehicle damage paths, injury effects, Lua hooks, and MP injury touchpoints.

## 1. Big picture

| Layer | Owner | Role |
|---|---|---|
| Per-character wound container | `zombie.characters.BodyDamage.BodyDamage` | 17 `BodyPart`s, overall health, infection, pain, regen, death roll-up, per-tick `Update()` |
| Per-part wound state | `zombie.characters.BodyDamage.BodyPart` (`BodyPartType`, `BodyPartLast`, `BodyPartContacts`) | Wound flags/timers, bleeding, bandage/splint/stitch state, healing/damage tick `DamageUpdate()`, `getPain()` |
| Character plumbing and delivery | `IsoGameCharacter` / `IsoPlayer` / `IsoZombie`, `CombatManager`, `AttackState`, `ZombieHitReactionState` | Owns the `BodyDamage` instance, applies attacks/weapons/animals/fire/vehicles, per-tick calls, movement/combat penalties, death detection |

`IsoGameCharacter` constructor:

- `IsoPlayer && !IsoAnimal`: creates `BodyDamage`, `Moodles`, and `XP`.
- `IsoAnimal`: creates `BodyDamage`; `Moodles` and `XP` are null.
- All other characters, including `IsoZombie`: `bodyDamage`, `moodles`, and `xp` are null in the base constructor.
- StayWithMe companion overlay: the `IsoZombie` companion still has null `moodles`/`xp`, but `Patch_GetBodyDamage` returns her plugin-owned `BodyDamage` from `CompanionInjury.bodyDamageFor`; do not treat `getBodyDamage()` as null when the Zombie Target plugin is loaded.

## 2. Data model

### 2.1 `BodyPartType`

Enum ordinal is the canonical part index: `Hand_L, Hand_R, ForeArm_L, ForeArm_R, UpperArm_L, UpperArm_R, Torso_Upper, Torso_Lower, Head, Neck, Groin, UpperLeg_L, UpperLeg_R, LowerLeg_L, LowerLeg_R, Foot_L, Foot_R, MAX`.

Each constant carries display name key, wound/bandage model names, pain modifier, damage modifier, bleeding-time modifier, skin surface, distance to core, umbrella mod, max action penalty, and max movement penalty. Helpers include `FromIndex`, `ToIndex`, `FromString`, `index()`, `getPainModifyer`, `getDamageModifyer`, `getBleedingTimeModifyer`, `GetSkinSurface`, `GetDistToCore`, `GetUmbrellaMod`, `GetMaxActionPenalty`, `GetMaxMovementPenalty`, gender-suffixed wound models, and `getRandom()`.

Modifiers used by the injury math:

| Part | painModifier | damageModifier | bleedingTimeModifier |
|---|---|---|---|
| Hand L/R | 0.5 | 0.1 | 0.2 |
| ForeArm L/R | 0.6 | 0.2 | 0.3 |
| UpperArm L/R | 0.6 | 0.3 | 0.4 |
| Torso_Upper | 0.7 | 0.35 | 0.5 |
| Torso_Lower | 0.78 | 0.4 | 0.9 |
| Head | 0.8 | 0.6 | 1.0 |
| Neck | 0.8 | 0.7 | 1.5 |
| Groin | 0.7 | 0.4 | 0.5 |
| UpperLeg L/R | 0.7 | 0.3 | 0.4 |
| LowerLeg L/R | 0.6 | 0.2 | 0.3 |
| Foot L/R | 0.5 | 0.2 | 0.2 |

### 2.2 `BodyPart`

State fields:

- **Core:** `health` (0–100), `type`, `parentChar`, `damageScaler` (`0.0057142857`; `×5` for Neck), per-part wound speed modifiers (`scratch`/`cut`/`burn`/`deepWoundSpeedModifier`, set in constructor by body region).
- **Wound flags:** `bandaged`, `bitten`, `bleeding`, `isBleedingStemmed`, `isCauterized`, `scratched`, `stitched`, `deepWounded`, `cut`, `isInfected`, `isFakeInfected`, `infectedWound`, `haveGlass`, `haveBullet`, `splint`, `needBurnWash`.
- **Wound timers:** `biteTime`, `scratchTime`, `cutTime`, `deepWoundTime`, `bleedingTime`, `burnTime`, `stitchTime`, `fractureTime`, `bandageLife`.
- **Other:** `bandageType`, `alcoholicBandage`, `alcoholLevel`, `additionalPain`, `stiffness`, `woundInfectionLevel`, `wetness`, `plantainFactor`, `comfreyFactor`, `garlicFactor`, `splintFactor`, `splintItem`, `lastTimeBurnWash`, `manipulatingUsername`, XP flags (`getBandageXp`, `getStitchXp`, `getSplintXp`), `thermalNode`.

`DamageUpdate()` per-tick damage constants, scaled by `damageScaler * GameTime.getMultiplier()`: bite `2.1875`, scratch `0.9375`, cut `1.875`, deep wound `3.125`, burn `3.75`, bullet `3.125`, fracture `3.125`, bleed `0.2857143`.

Wound creation methods and sandbox/trait scaling (`injurySeverity` 1 = ×0.5, 3 = ×1.5; `FAST_HEALER`/`SLOW_HEALER`):

- `SetBitten(bool)`: bitten and bleeding true; clears bandage/stitch/stone; sets `isInfectedWound=true`; `biteTime` 50–80 (30–50 fast, 80–150 slow); applies zombie infection unless `lore.transmission == 4`; if `lore.mortality == 7` converts to fake infection; calls `generateBleeding()`.
- `SetBitten(bool, bool infected)`: alternate form without timers.
- `setScratched(bool, forceNoInfection)`: `scratchTime` 7–15, `generateZombieInfection(7)`; not bleeding by itself (bleeding comes from `generateBleeding()` through window/weapon paths; zombie scratch in `AddRandomDamageFromZombie` calls `SetScratched` + `addBlood`).
- `setCut(bool, forceNoInfection)`: `cutTime` 10–20, `generateBleeding()`, `generateZombieInfection(25)`.
- `generateDeepWound()` / `generateDeepShardWound()`: `deepWoundTime` 15–20; shard also sets `haveGlass`.
- `generateFracture(float)` (gated by `SandboxOptions.boneFracture`, plays `FirstAidFracture`), `generateFractureNew`.
- `SetScratchedWindow(bool)`: window glass cut path.
- `setHaveBullet(bool, doctorLevel)`: removal leaves a deep wound.
- `setBurned()`: `burnTime` 50–100, needs wash.
- `setStitched`, `setBandaged(bandaged, bandageLife, isAlcoholic, bandageType)` (visible flags follow timers when unbandaging), `SetBleedingStemmed`, `SetCauterized`, `setWoundInfectionLevel`, `setSplint`, `SetInfected`, `SetFakeInfected`.
- `generateBleeding()`: `bleedingTime = Σ random fraction of each active injury timer` (scratch 30–60%, cut 70–100%, burn 30–60%, deep wound 70–100%, glass 5–10, bullet 5–10, bite 7.5–15) × `injurySeverity` × `BodyPartType.getBleedingTimeModifyer`.
- `generateZombieInfection(baseChance)`: roll below base chance → `isInfected`; `lore.transmission == 2 || 4` clears infection; `lore.mortality == 7` → fake infected.

`DamageUpdate()` (called from `BodyDamage.Update()`):

1. Wound damage through `CombatManager.getInstance().applyDamage(this, dmg)`, blocked when `parent.isInvulnerable()`: deep wound, scratch (not bandaged), cut (not bandaged), bite (not bandaged), bullet, burn (not bandaged), fracture (not splinted). Bandaged halves deep-wound/bullet damage.
2. Bleeding: `parentChar.getBodyDamage().ReduceGeneralHealth(...)`, Lua event `OnPlayerGetDamage(parent, "BLEEDING", amount)`, and occasional `addBlood`.
3. Timer decay: bite/burn (`1e-4` bandaged, `5e-6` not), bleeding (`2e-4` bandaged, `2e-5` not; `bandageLife` drains faster if deep wound), scratch (`1.5e-4` bandaged / `1e-5` not; plantain speeds), cut (`5e-5`/`1e-6`), deep wound (`2e-5`/`2e-6`; min 3 while glass/unbandaged), stitch time counts up to 50 with infection rolls, fracture (`5e-5 * splintFactor` or `5e-6`; comfrey speeds), stiffness decay (only if `parentChar instanceof IsoPlayer` with `Fitness`), additional pain decay.
4. Wound infection: uninfected open wounds roll for `isInfectedWound` (base 40000 adjusted down by no/dirty bandage, scratch/cut/deep/glass/burn/dirty/bloody clothing; min 5000; `Rand.AdjustForFramerate`); infected wound level rises `1e-5..2e-4`/tick, reduced by alcohol/`reduceInfectionPower`/garlic/alcoholic bandage, capped at 10.
5. Healing completion: timers at 0 clear flags, bleeding, poultice factors; `bandageLife < 0` → 0; wound infection clears when no wounds remain; `health` clamped ≥ 0.

`getPain()`: `scratchTime * 1.7 + cutTime * 2.5 + (bite: 30 bandaged / 50 not) + deepWoundTime * 3.7 + stitch term + fracture (half if splinted) + bullet 50 + glass 10 + burnTime + woundInfectionLevel + additionalPain (+ stiffness / 3.5)`; bandaged divides by 1.5; ×0.7 or ×1.3 by `injurySeverity`.

`HasInjury()`: any of bitten/scratched/deepWounded/bleeding/biteTime/scratchTime/cutTime/fractureTime/haveBullet/burnTime.

MP: `sync(BodyPart other, BodyDamageSync.Updater)` diffs field IDs 1–41; `sync(ByteBufferReader, id)` / `syncWrite(ByteBufferWriter, id)` handle them (1 health, 2–11 flags, 12–23 floats, 24 bandageType, 25–27 XP flags, 28–34 fracture/splint/bullet/burn/wash, 35 splintItem, 36–38 poultice factors, 39 cut, 40 cutTime, 41 stiffness).

### 2.3 `BodyPartLast` and `BodyPartContacts`

- `BodyPartLast`: snapshot of `bandaged`, `bitten`, `scratched`, `cut`, `dirtyBandage`; `copy(BodyPart)`. Filled by `BodyDamage.setBodyPartsLastState()`; `IsoPlayer.postupdateInternal()` calls it each frame for UI diff support.
- `BodyPartContacts`: static tree rooted at `Torso_Upper`; `Neck → Head`, `Torso_Lower → Groin → UpperLegs → LowerLegs → Feet`, `UpperArm → ForeArm → Hand`; exposes `getParent`, `getChildren`, `getAllContacts`, `getNodeDepth`.

### 2.4 `BodyDamage`

Fields: `bodyParts(17)`, `bodyPartsLastState(17)`, `parentChar`, `stats` (parent's `Stats`), infection flags/timers (`isInfected`, `isFakeInfected`, `infectionTime`, `infectionMortalityDuration`, `infectionGrowthRate` 0.001, `reduceFakeInfection`), `overallBodyHealth` (100), regen/addition constants (`standardHealthAddition` 0.002, `reducedHealthAddition` 0.0013, `severlyReducedHealthAddition` 8e-4, `sleepingHealthAddition` 0.02, `healthFromFood` 0.015, `healthReductionFromSevereBadMoodles` 0.0165, `healthFromFoodTimer`), pain constants (`initialThumpPain` 14, `initialScratchPain` 18, `initialBitePain` 25, `initialWoundPain` 80, `continualPainIncrease` 0.001, `painReductionFromMeds` 30, `standardPainReductionWhenWell` 0.01), panic/drunk/cold/fire state, `thermoregulator` (only when `parentChar instanceof IsoPlayer`).

Constructor creates the 17 `BodyPart`s in enum order, matching `BodyPartLast` list, calls `RestoreToFullHealth()`, captures `stats`, creates `Thermoregulator` for `IsoPlayer`, and snapshots last state.

Key APIs:

- `AddRandomDamageFromZombie(IsoZombie zombie, String hitReaction, int partIndex)` — see §4.2.
- `DamageFromWeapon(HandWeapon, int partIndex)` / `applyDamageFromWeapon(partIndex, damage, damageType, pain)` — see §5.
- `DamageFromAnimal(IsoAnimal)` — random part, clothing defense, laceration/scratch, PAIN, spiked armor, syncDamage.
- `AddDamage` / `AddGeneralHealth` (splits addition across damaged parts) / `ReduceGeneralHealth` (`forceAwake` at overall ≤ 10; divides amount by 17 and applies `part.ReduceHealth(amount/17 / damageModifyer)`), `RestoreToFullHealth` (parts, stats reset, corpse sickness rate, infection/cold/timers, `MusicIntensityConfig.restoreToFullHealth`).
- `Update()` — see §3.
- `calculateOverallHealth()`: `100 - Σ (100 - part.health) * BodyPartType.getDamageModifyer(i) - getDamageFromPills()` (pills only for `IsoPlayer`), clamped ≤ 100; writes `overallBodyHealth`. `getHealth()` returns `overallBodyHealth`.
- `pickMortalityDuration()`: sandbox `lore.mortality` → 1: 0 instant; 2: 0–30 s; 3: 0.5–1 min; 4: 3–12 h; 5: 2–3 days; 6: 1–2 weeks (world hours); 7: −1 never; trait-modified.
- `getCurrentTimeForInfection()`: `IsoPlayer` → `getHoursSurvived()`, else `GameTime.getWorldAgeHours()`.
- Counters/inspection: `getNumPartsBleeding/Scratched/Bitten`, `HasInjury`, `IsBandaged/Bitten/Bleeding/Cauterized/Infected/Scratched/Cut/Stitched/Wounded`, `UseBandageOnMostNeededPart`, `getGeneralWoundInfectionLevel`.
- `AddRandomDamage()` debug all-in-one random injury; `setScratchedWindow`; `UpdateWetness`, `UpdateCold`, `TriggerSneezeCough`, `UpdateBoredom`, `UpdateStrength`, `UpdatePanicState`, `UpdateDiscomfort`, `UpdateIllness`, `UpdateDraggingCorpse` (player systems sharing the class; all read `getMoodles()`).
- `save(ByteBuffer)` / `load(ByteBuffer, worldVersion)`: per-part fields, main fields, thermoregulator; `saveMainFields`/`loadMainFields`; `loadMainFields` ends with `calculateOverallHealth()`.

## 3. Per-tick pipeline

`IsoGameCharacter.update()`:

```text
if (SystemDisabler.doCharacterStats && this.getBodyDamage() != null) {
    this.getBodyDamage().Update();
    this.updateBandages();  // s_bandages.update(this); helper class not read
}
if (SystemDisabler.doCharacterStats) this.calculateStats();
```

`BodyDamage.Update()`:

1. **Hard guard:** runs only when `!(parentChar instanceof IsoZombie) && !parentChar.isAnimal()`. Base `IsoZombie` has no `BodyDamage`; `IsoAnimal` owns one but this guard skips it. StayWithMe's companion overlay bypasses this method entirely with `Patch_BodyDamageUpdate` and runs `CompanionInjury.tick` instead.
2. MP client non-local `IsoPlayer`: `RestoreToFullHealth(); return;` (state is server-owned).
3. God mode (`parentChar.isGodMod()`): `RestoreToFullHealth(); ((IsoPlayer)parentChar).bleedingLevel = 0;`.
4. Otherwise:
   - `bleedingLevel` byte on `IsoPlayer` = `bleeding*2 + scratched + bitten*6` (0 if health ≥ 60 and n ≤ 3); random floor blood splats.
   - Thermoregulator update, corpse-drag, wetness, cold, boredom, strength, panic, temperature, discomfort, illness updates.
   - Infection propagation: any `part.IsInfected(i)` → `setInfected(true)` (fake → `ZOMBIE_INFECTION = ZOMBIE_FEVER`); infected start time/duration; fake infection → `ZOMBIE_FEVER` growth.
   - Health regen: `AddGeneralHealth(healthToAdd)` from `healthFromFoodTimer`, base `standardHealthAddition` scaled down by HUNGRY/SICK/THIRST moodle levels (sleeping adds `sleepingHealthAddition`; sleep set to 0 if HUNGRY/THIRST tier 4).
   - Damage: poison, HUNGRY tier 4, SICK tier 4 or high `generalWoundInfectionLevel`, BLEEDING tier 4, THIRST tier 4, HEAVY_LOAD (>2, not in vehicle/sleeping/sitting, metabolic target ≠ SeatedResting, health > 75) → summed into `healthToAdd` and applied by `ReduceGeneralHealth(healthToAdd)`; each source fires `LuaEventManager.triggerEvent("OnPlayerGetDamage", parentChar, "POISON"/"HUNGRY"/"SICK"/"BLEEDING"/"THIRST"/"HEAVYLOAD", amount)`.
   - Pain moderation via `stats` `CharacterStat.PAIN` (sum of part `getPain()` minus `painReduction`); painReduction decays.
   - Zombie infection mortality: `mortality == 1` → `ReduceGeneralHealth(110)` + `"INFECTION"` event + `ZOMBIE_INFECTION` max; else computes infection progress from `infectionTime`/`infectionMortalityDuration`, kills at 1.0 or drains health to the infection curve.
   - `for each part: bodyPart.DamageUpdate()`.
   - `calculateOverallHealth()`; if ≤ 0 sets `burntToDeath` when on fire and randomizes part health.
   - Fake infection / reduce-infection-power decay; PAIN decay.

All moodle reads (`getMoodles().getMoodleLevel(...)`) assume non-null `Moodles`; only `IsoPlayer` has one. Death is not a `BodyDamage` method; `IsoGameCharacter.isDead()` uses `this.health <= 0.0F || (getBodyDamage() != null && getBodyDamage().getHealth() <= 0.0F)`.

## 4. Zombie attack entry and injury-specific notes

For the full zombie attack AnimSet timeline, `AttackState`/`AttackNetworkState` paths, `testDefense`, shove checks, and companion attack invariants, see `reference\b42-zombie-targeting.md` §§7.9, 11, 12.

### 4.1 Entry guards

- `AttackState.animEvent` enters its collision block only when `!zombie.isNoTeeth()`. Inside it, `AttackState.animEvent` checks the early-return condition, knife-death roll, and calls `triggerPlayerReaction`.
- `AttackState.triggerPlayerReaction` requires the target not animal; distance/floor/line checks; then calls `targetChar.getBodyDamage().AddRandomDamageFromZombie(zombie, hitReaction, -1)` and `targetChar.getBodyDamage().Update()`. Those calls require a `BodyDamage`-bearing target, and the method’s shove checks cast `targetChar` to `IsoPlayer`.
- For the StayWithMe `IsoZombie` companion, `Patch_NoTeeth` skips this vanilla collision block before the cast, so vanilla `AddRandomDamageFromZombie`/`BodyDamage.Update()` do not run on her even though the plugin now supplies a `BodyDamage`. Never cite the `BodyDamage.Update()` IsoZombie guard as making these vanilla calls safe; the method is simply not reached. The companion overlay applies its own clothing/wound writes in `Patch_AttackAnimEvent.applyFailure` through `CompanionInjury.applyClothing`/`applyWound`.
- `Patch_NoTeeth` sets `isNoTeeth()` true for any `IsoZombie` target; `IsoZombie.cantBite()` ends with `return isNoTeeth();`. If vanilla `AddRandomDamageFromZombie` is reached on a target that actually has `BodyDamage` (`IsoPlayer`/`IsoAnimal`), `!zombie.cantBite()` false skips the bite-override branch. For the companion the vanilla call remains unreachable because the collision block is skipped.

### 4.2 `BodyDamage.AddRandomDamageFromZombie(zombie, hitReaction, partIndex)`

1. Empty `hitReaction` defaults to `"Bite"`; `parentChar.setVariable("hitpvp", false)`.
2. Thresholds: `baseChance = 15 + getMeleeCombatMod()`, `baseBiteChance = 85`, `baseLacerationChance = 65`.
   - `zombiesAttacking = max(getSurroundingAttackingZombies(), 1)`; subtract `(n-1)*10` from `baseChance`, `(n-1)*30` from `baseBiteChance`, `(n-1)*15` from `baseLacerationChance`.
   - `THICK_SKINNED`: `baseChance = (int)(baseChance * 1.3)`; `THIN_SKINNED`: `(int)(baseChance / 1.3)`.
3. Drag-down override runs before side modifiers; see §4.4. Otherwise `setHitReaction(hitReaction)`.
4. Side modifiers: behind `-15/-25/-35`; left/right `-30/-7/-27`; `rearVulnerability` 1 adds back the full amounts, 2 adds `+7/+17/+23` behind or `+15/+4/+15` side; behind with `zombiesAttacking > 2` adds `-15` to `baseBiteChance` and `baseLacerationChance`.
5. Part pick when `partIndex < 0`:
   - Non-crawler: 10% `Hand_L..Groin`, else `Hand_L..Neck`; computes `chanceToGetNeck = 10 * zombiesAttacking` (+5 behind, +2 side) but applies it **only** under `if (isBehind && Rand.Next(100) < chanceToGetNeck)`.
   - If Head or Neck: `percent` is 70 front / 90 behind / 80 side; `if (Rand.Next(100) > percent)` rerolls to a non-head/neck/groin torso part (with 0–99 rolls, reroll probability is about 29%/9%/19% — `percent` is keep-threshold).
   - Crawler: `Rand.Next(2) != 0` returns false immediately (50%); otherwise picks `Groin..MAX` 10% or `UpperLeg_L..MAX` 90%.
6. `zombie.inactive` adds `+20` to all three thresholds.
7. Damage `= (Rand.Next(1000) / 1000.0F) * (Rand.Next(10) + 10)` → 10 up to under 20 (`10–<20`).
8. Wound branch enters when `Rand.Next(100) > baseChance`; sets `zombie.scratch = true`. Then `Rand.Next(100) > baseLacerationChance` sets `scratch=false`, `laceration=true`; then `Rand.Next(100) > baseBiteChance && !zombie.cantBite()` sets `scratch=false`, `laceration=false` (bite override). Because all comparisons are `>`, lower thresholds mean higher event probability; do not read the initial values as raw percentages.
9. Clothing defense: scratch/laceration use `getBodyPartClothingDefense(partIndex, false, false)`, bite uses `(partIndex, true, false)`; `Rand.Next(100) < defense` calls `addHoleFromZombieAttacks(...)` and returns `false` before damage/wound application. Unblocked branches call `addHole(partIndex, true)` before the wound, and the `!holeDone` fallthrough calls `addHoleFromZombieAttacks` when no wound branch ran. State/sound changes and spiked-clothing effects run before that return; a blocked bite can still spike the zombie without `Kill`, while an unblocked spiked bite calls `spikePart(Head)` and `zombie.Kill(null)`. Full clothing-defense, hole, and condition mechanics: §4.5.
10. Wound effects: scratch sets `ParameterZombieState.State.AttackScratch`, `AddDamage`, `SetScratched`, blood; laceration sets `AttackLacerate`, `AddDamage`, `SetCut`; bite sets `AttackBite`, `AddDamage`, `SetBitten`, blood (Neck adds extra blood/splats). Pain stats: scratch/laceration pain type 1, bite pain type 2; returns `true` when a wound path completes (client early return after `GameClient.sendZombieHit`).
11. Server sync (`isoPlayer` only): `syncDamage()`, `syncVisuals()`.

### 4.3 Defense note

`IsoGameCharacter.testDefense` is a player-only defense path (reads `getMoodles()`): front-only, non-crawling attacker, `getSurroundingAttackingZombies() <= 3`. Full formula and `PlayerHitReactionState`/shove flow are in `reference\b42-zombie-targeting.md` §12.2–12.3. `IsoZombie.getMoodles()` is null, so any path reaching `testDefense` for a non-player target risks NPE.

### 4.4 Multiple attackers and drag-down

- `IsoGameCharacter.getSurroundingAttackingZombies(includeCrawlers)` counts zombies in the current square and 8 neighbors with `zombie.target == this`, `DistToSquared(zombie) < 0.81`, not crawling unless `includeCrawlers`, and current state `AttackState`, `AttackNetworkState`, `LungeState`, or `LungeNetworkState`.
- Drag-down `neededZedToDragDown`: 3 (lore strength 1 → 2; 3 → 6). `dragDownZeds = getSurroundingAttackingZombies(lore.zombiesCrawlersDragDown)`. If target `hitReaction != "EndDeath"`, `!isGodMod()`, `dragDownZeds >= needed`, `lore.zombiesDragDown` (default true), and `!isSitOnGround()`: sets all three chances to 0, `setHitReaction("EndDeath")`, `setDeathDragDown(true)`. Otherwise `setHitReaction(hitReaction)`.
- `IsoPlayer.updateDeathDragDown`: when `deathDragDown`, not god-mode, and `hitReaction != "EndDeath"`, scans the 3×3 squares for a live non-floor zombie. If found: `setAttackedBy`, `setHitReaction("EndDeath")`, `setBlockMovement(true)`, return. If none: `setDeathDragDown(false)`; on client only warns, `setHitFromBehind(false)`, and `Kill(null)`.
- `EndDeath` chain: `hitreaction/to_hitreaction-endDeath.xml`; `player/hitreaction-endDeath/EndDeath.xml` emits `DeathSound` at Start and `Death` at End (`setOnFloor(true)`; `Kill(attackedBy)` skipped on server). Attacker side: `AttackState.execute` sees `success + bAttack + targethitreaction == "EndDeath"` → `enddeath`; `enddeath.xml` emits `EatBody` at 98% (`EatingStarted=true`, `setEatBodyTarget(target, true)`, `setTarget(null)`). `AttackState.exit` also converts on-floor targets to eat-body.
- MP flags exist in `network/fields/hit/Player.java` and `Bite.java` (`grepped only`); sandbox `ZombieLore.ZombiesDragDown` default true, `ZombiesCrawlersDragDown` default false.

### 4.5 Clothing defense, holes, and condition damage

Vanilla zombie attacks damage clothing on both the blocked and unblocked branches (decompiled `IsoGameCharacter`, `BloodClothingType`, `Clothing`, `BodyDamage`):

- **Defense read (`IsoGameCharacter.getBodyPartClothingDefense(part, bite, bullet)`)**: iterates `getItemVisuals(tempItemVisuals)` from last to first; each visual whose script item's blood-clothing type covers `part` and whose `itemVisual.getHole(part) == 0` adds `clothing.getDefForPart(part, bite, bullet)`; result is `min(100, sum)`. `Clothing.getDefForPart` returns `0` when `getVisual().getHole(part) > 0`; otherwise scratch defense, or bite defense when `bite`, or bullet defense when `bullet`; Neck applies `scriptItem.neckProtectionModifier` when `< 1`; with a patch, `defense += patchDefense` when `!patch.hasHole`, else `defense = patchDefense` (scratch defense, or `biteDefense` for both `bite` and `bullet`). A holed layer contributes `0` and is skipped.
- **`BodyDamage.AddRandomDamageFromZombie` call sites**: scratch and laceration read `getBodyPartClothingDefense(partIndex, false, false)`; bite reads `(partIndex, true, false)`. `Rand.Next(100) < defense` → `parentChar.addHoleFromZombieAttacks(part, scratchOrBite)` and `return false` (no damage/wound; scratch/laceration/bite sounds and spiked effects already ran). Not blocked → `parentChar.addHole(part, true)` (all layers); if a hole was added, plays `ZombieRipClothing`; the wound then applies (and an unblocked spiked bite kills the zombie). After all branches, `if (!holeDone) parentChar.addHoleFromZombieAttacks(part, scratchOrBite)` covers attacks that produced no wound.
- **`scratchOrBite`**: starts `true`; set `false` only by the bite override (`Rand.Next(100) > baseBiteChance && !zombie.cantBite()`).
- **`IsoGameCharacter.addHoleFromZombieAttacks(part, scratch)`**: reverse-scans for the first `ItemVisual` covering `part` (no hole filter); when its inventory item is `Clothing`, `baseDef = max(30, 100 - clothing.getDefForPart(part, !scratch, false) / 1.5)` (`!scratch` selects bite defense when the bite override ran, scratch defense otherwise). `Rand.Next(100) < baseDef` → `addHole(part)` (single layer); if a hole was added, plays `ZombieRipClothing`. A blocked or no-wound attack therefore still has a 30–100% chance to hole clothing.
- **`IsoGameCharacter.addHole(part[, allLayers])`** delegates to `BloodClothingType.addHole(part, humanVisual, itemVisuals, allLayers)`, sets `updateModelTextures`, and fires `OnClothingUpdated` for the local player. `BloodClothingType.addHole` scans visuals from last to first for the first script item whose blood-clothing type covers `part`, whose inventory item is absent or not `isBroken()`, and whose `getHole(part) == 0`:
  - `Clothing` + `scriptItem.canHaveHoles`: `itemVisual.setHole(part)`, `clothing.removePatch(part)`, `setConditionAndSync(clothing, condition - clothing.getCondLossPerHole())` (server sends item stats); returns `addedHole = true`.
  - `Clothing` + `!canHaveHoles`: `Rand.NextBool(clothing.getConditionLowerChance())` → `setConditionAndSync(clothing, condition - 1)`; no hole.
  - No `Clothing` object + `canHaveHoles`: `itemVisual.setHole(part)`; `addedHole = true`.
  - Stops after the first layer unless `allLayers`; if no item hit or `allLayers`, calls `humanVisual.setHole(part)` (body visual).
- **Other hole callers**: `BodyDamage.DamageFromWeapon` (blocked weapon hit → `addHoleFromZombieAttacks(part, false)`; unblocked → `addHole(part)`), `BodyDamage.DamageFromAnimal`, `IsoGameCharacter.damageWhileInTrees` (gated `!this.isZombie()`), and the trip/fall block in `IsoGameCharacter` (`addHole(part)`).
- **Companion / StayWithMe plugin:** `SwmZombieTarget.rollDamage` now applies `SWMZombieTargetTest` overrides (`defendChance`, `part`/`partIndex`, `woundKind`, `blocked`) after normal roll fields; the vanilla zombie path still does not run on her (`Patch_NoTeeth` skips the `AttackCollisionCheck` block). On failure with `!noHit` and valid `partIndex`, `Patch_AttackAnimEvent.applyFailure` calls `CompanionInjury.applyClothing`: unblocked uses `companion.addHole(part, true)`; blocked mirrors vanilla outer-layer selection and `baseDef = max(30, 100 - clothing.getDefForPart(part, !scratch, false) / 1.5)`, calling `addHole(part)` on `Rand.Next(100) < baseDef`; a hole logs `clothing: part=... blocked=... added=... item=... condBefore=... condAfter=...` and plays `ZombieRipClothing` through `SWMZombieTargetSfx`/`BridgeSound.sfx` only when a hole was added. `CompanionInjury.applyWound` then applies `SetScratched`/`SetCut`/`SetBitten` at the exact `partIndex` with blood effects. Her clothes are now holed/condition-damaged by zombie attacks through this plugin overlay; the blocked helper does not call `addHoleFromZombieAttacks` (BridgeSound routes the rip sound).

## 5. Weapon / combat injury path (`CombatManager` + `IsoGameCharacter` + `IsoPlayer`)

- `IsoGameCharacter.Hit(weapon, wielder, damageSplit, bIgnoreDamage, modDelta[, bRemote])` → melee hit-time escalation; shove turns into ignored damage; Lua events `OnWeaponHitCharacter` and `OnPlayerGetDamage(parent, "WEAPONHIT", damageSplit)`; `WeaponHitCharacter` hook; `avoidDamage`/`noDamage`; `setAttackedBy`; `processHitDamage` (explosive shortcut, hit force, STRONG/WEAK/endurance knockback mods, player bonus/backstab ×1.5, `applyPlayerReceivedDamageModifier`, `applyWeaponLevelDamageModifier`, floor crit, crit multiplier, `applyOneHandedDamagePenalty`); then `hitConsequences`.
- `IsoGameCharacter.hitConsequences`: `applyGlobalDamageReductionMultipliers` + `CombatManager.applyDamage(this, damage)` → `IsoGameCharacter.applyDamage` → `this.health -= damage` (clamped 0). Generic character path (base zombies/others use this rather than a player `BodyDamage`); death → `Kill(weapon, wielder)`/`die()`. The companion overlay keeps her HP skip in the `CombatManager.applyDamage(BodyPart,float)` and `BodyDamage.ReduceGeneralHealth(float)` patches.
- `IsoPlayer.hitConsequences` override: `IsoAnimal` → `BodyDamage.DamageFromAnimal(animal)` + knockdown + `"HitReaction"`; `IsoPlayer` attacker → PvP knock-down/hit-reaction and `DamageFromWeapon` in non-client cases; other non-player wielder → `setKnockedDown(wielder.isCriticalHit())`, `getBodyDamage().DamageFromWeapon(weapon, -1)`, hit reaction from attacker’s `ZombieHitReaction` (`"Bite"` → side-suffixed bite reaction; otherwise `"HitReaction"` unless knocked down).
- `CombatManager.attackCollisionCheck(owner, weapon, swipeState, attackTypeModifier)`: builds hit list, per-target hit chance (`getHitData`), `getHitDamage` (damage split, moodle penalties, shove/stomp, melee/ranged hit location, `helmetFall`, knife-death effect, spiked armor), then `hitObject.Hit(weapon, owner, damageSplit, ignore, rangeDel)`.
- `getHitDamage`: melee part pick (`head`/`legs`/`body`), `applyMeleeHitLocationDamage` → `calculateHitLocationDamage`: `totalDefense = (0.5*clothingScratchDefense + clothingDefense) * lore.zombiesArmorFactor`, capped by `lore.zombiesMaxDefense` (≤100), damage × `|1 - totalDefense/100|`. Ranged uses `processHit` (hitReaction + ragdoll body part) then `applyRangeHitLocationDamage`; `applyKnifeDeathEffect` attaches knife for attacker `ZombieHitReaction == "KnifeDeath"`.
- `applyDamage(IsoGameCharacter, float)`: if `!isInvulnerable()` → `isoGameCharacter.applyDamage(damage)`. `applyDamage(BodyPart, float)`: if parent non-null and `!isInvulnerable()` → `bodyPart.ReduceHealth(damage)`.
- `getDamage`: melee damage multiplied by weapon mods; divided by clamped legs/arms `getPain()` (1–30) with moodle wiggles; trait damage modifiers.
- `getPainPenalty(owner)`: sum of arm part `getPain()` × config.
- `calculateTotalDefense`, `resolveSpikedArmorDamage`, `attachKnife`, `applyGlobalDamageReductionMultipliers` (`GLOBAL_MELEE_DAMAGE_REDUCTION_MULTIPLIER`), `applyWeaponLevelDamageModifier`, `applyPlayerReceivedDamageModifier`, `applyOneHandedDamagePenalty`.
- `processHit`: `ZombieHitReaction` variable `Shot` path, ballistics body part, `resolveHitReaction`, `applyBlood`, `setHitReaction` or `setStaggerBack(true)`; `HitReaction` enum values.
- `IsoPlayer` plumbing: `bleedingLevel` byte used by `BodyDamage.Update()`; `postupdateInternal` clears `hitReaction` outside a hit-reaction state and calls `BodyDamage.setBodyPartsLastState()`; hit-reaction states `hitreaction`, `hitreaction-bite`, `hitreaction-biteGeneric`, `hitreaction-crawlerBite`, `hitreaction-endDeath`, `hitreaction-shot`, `hitreaction-hit`, `hitreactionpvp`; player movement/combat injury speeds; vehicle run-over part damage (`getBodyDamage().Update()` after); broken-glass foot shards (`generateDeepShardWound`); `getTimedActionTimeModifier` thermoregulator; `start/stopReceivingBodyDamageUpdates` + `getBodyDamageRemote()` client mirror.

## 6. Injury effects on movement / combat (`IsoGameCharacter`)

- `calculateWalkSpeed()`: `getFootInjurySpeedModifier()` → `WalkInjury` variable; subtracts `|injurySpeed| / 1.5` from run speed; limp sneak scaling; `thermoregulator.getMovementModifier()` if present.
- `calculateCombatSpeed()`: `getArmsInjurySpeedModifier()` (hand/forearm/upper arm R), each injury modifier subtracts.
- `calculateInjurySpeed(part, doPain)`: `scratchTime/scratchModifier + cutTime/cutModifier + burnTime/burnModifier + deepWoundTime/deepWoundModifier + biteTime/20`, halved if bandaged; fracture overrides via `calcFractureInjurySpeed` (0.4/0.7/1.0 by fractureTime, reduced by splint); `+pain/10` when `doPain` and pain > 20. Foot special-case base 1.0 for severe conditions.
- Run speed pain/torso terms (`calculateRunSpeedModifier`): each torso/neck injury −0.1, bandaged +0.05, `UpperLeg_L` additionalPain > 20 penalty.
- God mode / invulnerability: `isGodMod()` reads `getCheats().isSet(GOD_MODE)`; `isInvulnerable()` returns `isGodMod()`; `setInvulnerable` sets GOD_MODE; `setHealth(0)` refused while invulnerable; `CombatManager.applyDamage` respects `isInvulnerable()`. Direct `BodyDamage`/`BodyPart` write APIs (`AddDamage`, `ReduceGeneralHealth`, `Create*`) do not check it, though `BodyDamage.Update()` restores full health when god mode is set for players.

## 7. Fire, vehicles, hit reactions

- `IsoGameCharacter.SetOnFire()`: for `IsoPlayer` sets a random part `setBurned()`.
- `ReduceHealthWhenBurning()`: god mode stops burning; `IsoPlayer` (not animal) → `getBodyDamage().ReduceGeneralHealth(dpm)` + `OnPlayerGetDamage("FIRE")` + `getBodyDamage().OnFire(true)`; zombie → `CombatManager.applyDamage(this, damage)`; animal → scaled generic damage.
- Vehicle impact: `onHitByVehicleApplyDamage`/`applyDamageFromVehicleHit` → `CombatManager.applyDamage(this, damage)`; `IsoPlayer` additionally applies per-body-part damage + `generateFracture` in its override (partially read).
- Zombie hit reactions (`ZombieHitReactionState`): `enter` sets `collideWhileHit=true`/clears `onknees`; `execute` turns toward player; `exit` clears `hitReaction` when alive and resets target/path; `animEvent` handles `DoDeath`→`Kill`, `PlayDeathSound`, `FallOnFront`, `KnockDown`, `SplatBlood`, `SetState`. Triggered through `hashitreaction` variable (`hasHitReaction()`/`getHitReaction()`/`setHitReaction()`), set by `BodyDamage.AddRandomDamageFromZombie`, `testDefense`, `CombatManager.processHit`, `IsoPlayer.hitConsequences`, etc.
- Variable bridge: `registerVariableCallbacks` registers `hashitreaction` (reads `hasHitReaction`) and `hitreaction` (get/set `hitReaction`).
- Persistence: `IsoGameCharacter.save`/`load` write/read `stats`, `getBodyDamage().save/load`, and `xp` only inside `if (!isZombie())`.

## 8. Non-player / companion implications

Verified from the constructor/update/death code:

- `IsoGameCharacter` creates `BodyDamage` for `IsoPlayer && !IsoAnimal` (also `Moodles`/`XP`) and for `IsoAnimal` (`BodyDamage` only); all other characters, including `IsoZombie`, have `bodyDamage = null`, `moodles = null`, `xp = null`. Fields are `final`. StayWithMe's `Patch_GetBodyDamage` overlays a plugin-owned `BodyDamage` for the companion identity without replacing the field; `xp`/`moodles` remain null.
- `getBodyDamage()` returns `this.bodyDamage` (null on unpatched `IsoZombie`); with the StayWithMe Zombie Target plugin it returns the companion's cached `BodyDamage` for `Bridge.body`. `getMoodles()` is still null on `IsoZombie`.
- `BodyDamage.Update()` guard excludes `IsoZombie` and animals; for `IsoAnimal` it has an instance but skips `Update()` (verify intended animal handling elsewhere). For the companion the plugin skips vanilla `Update()` via `Patch_BodyDamageUpdate` and runs `CompanionInjury.tick` (parts `DamageUpdate()`, infection propagation/timestamps, `calculateOverallHealth()`); HP loss through `CombatManager.applyDamage(BodyPart,float)` and `BodyDamage.ReduceGeneralHealth(float)` is skipped by companion-scoped patches.
- `IsoGameCharacter.isDead()` = `this.health <= 0.0F || (getBodyDamage() != null && getBodyDamage().getHealth() <= 0.0F)`; with the overlay, `getHealth()` is overall body health (remains 100 while HP loss is skipped).
- Vanilla `AddRandomDamageFromZombie`, `DamageFromWeapon`, and `BodyDamage.Update` are not called on the companion; the companion overlay writes her wound state directly (`SetScratched`/`SetCut`/`SetBitten`/blood) and covers part infection flags. Player-only branches (`IsoPlayer` casts, `getMoodles()`, thermoregulator) must stay out of companion code.
- General hit/fire/vehicle paths reduce `IsoGameCharacter.health` via `applyDamage(float)`; zombie `health` is separate from `BodyDamage.overallBodyHealth`.
- Companion clothing holes/condition run only through `CompanionInjury.applyClothing` in `Patch_AttackAnimEvent`; `Patch_UpdateBandages` skips vanilla `Bandages.update` companion bandage-model item creation. See §4.5.

## 9. Lua events and hooks in the injury path

- `OnPlayerGetDamage(character, source, amount)` with sources `"WEAPONHIT"`, `"FIRE"`, `"BLEEDING"`, `"POISON"`, `"HUNGRY"`, `"SICK"`, `"THIRST"`, `"HEAVYLOAD"`, `"INFECTION"`.
- `OnWeaponHitCharacter(wielder, target, weapon, damageSplit)`; `WeaponHitCharacter` Lua hook (can cancel via return); `OnWeaponHitXp`, `OnWeaponSwingHitPoint`, `OnZombieDead` (fire kill).

## 10. Sandbox / tuning inputs referenced by the read code

`injurySeverity` (1/2/3), `boneFracture`, `lore.transmission` (2/4 special), `lore.mortality` (1–7), `lore.strength` (1–3), `lore.zombiesDragDown`, `lore.zombiesCrawlersDragDown`, `rearVulnerability` (1/2), `woundInfectionFactor`, `decayingCorpseHealthImpact`, `bloodLevel`, `lore.zombiesArmorFactor`, `lore.zombiesMaxDefense`, `firearmUseDamageChance`, `firearmMoodleMultiplier`, `firearmWeatherMultiplier`, `firearmHeadGearEffect`, `pvpFirearmDamageModifier`, `pvpMeleeDamageModifier`, `multiHitZombies`, `fireSpread`.

## 11. MP touchpoints

- `BodyPart.sync*` field IDs 1–41; `BodyDamage.save/load`.
- `IsoPlayer.getBodyDamageRemote()` + `start/stopReceivingBodyDamageUpdates`; `BodyDamageUpdatePacket` referenced by `IsoPlayer`.
- `NetworkCharacterAI.syncDamage()` called from `BodyDamage.applyDamageFromWeapon`, `AddRandomDamageFromZombie`, `DamageFromAnimal`, and `IsoPlayer` vehicle hit.
- Client remote player’s `BodyDamage.Update()` restores full health.
- `IsoGameCharacter.receiveObjectChange` handles `ADD_RANDOM_DAMAGE_FROM_ZOMBIE` (calls `AddRandomDamageFromZombie` + `Update()` + death sound).

## 12. Source coverage and Not verified

**Decompiled engine (`C:\Users\Michael\Zomboid\DecompiledGame`) — coverage without line numbers:**

| File | Coverage |
|---|---|
| `zombie\characters\BodyDamage\BodyDamage.java` | Full, read in slices |
| `zombie\characters\BodyDamage\BodyPart.java` | Full |
| `zombie\characters\BodyDamage\BodyPartType.java` | Full |
| `zombie\characters\BodyDamage\BodyPartLast.java` | Full |
| `zombie\characters\BodyDamage\BodyPartContacts.java` | Full |
| `zombie\ai\states\AttackState.java` | Full |
| `zombie\ai\states\ZombieHitReactionState.java` | Full |
| `zombie\combat\HitReaction.java` | Full |
| `zombie\CombatManager.java` | Selected methods: `applyGlobalDamageReductionMultipliers`, `applyWeaponLevelDamageModifier`, `applyPlayerReceivedDamageModifier`, `applyOneHandedDamagePenalty`, `applyMeleeEnduranceLoss`, `calculateTotalDefense`, `applyMeleeHitLocationDamage`, `applyRangeHitLocationDamage`, `applyTotalDefense`, `calculateHitLocationDamage`, `resolveSpikedArmorDamage`, `applyKnifeDeathEffect`, `attachKnife`, and `applyDamage` overloads |
| `zombie\characters\IsoGameCharacter.java` | Targeted regions/methods: constructor/fields, callback registration, `getBodyDamage`/`getBodyDamageRemote`, `getHealth`/`setHealth`, `getMoodles`/`getStats`/`hasTrait`, `isDead`/`isAlive`, `isGodMod`/`isInvulnerable`/`setInvulnerable`, `Hit`/`processHitDamage`/`hitConsequences`, `testDefense`, `getSurroundingAttackingZombies`, `getBodyPartClothingDefense`, `addHoleFromZombieAttacks`, `addHole` overloads, `damageWhileInTrees`, the trip/fall hole block, `update` call site, fire, speed/injury, `applyDamage`, `save`/`load` guard |
| `zombie\characters\IsoPlayer.java` | Targeted grep only: `bleedingLevel`, hit-reaction state registration, `getMoveSpeed`, vehicle run-over injury, `postupdateInternal`, `hitConsequences`, remote body-damage updates, glass cuts, `getTimedActionTimeModifier` |
| `zombie\characters\IsoZombie.java` | Targeted grep only (`BodyDamage`, `IsoPlayer` casts, `hitConsequences`, `isNoTeeth`) |
| `zombie\characterTextures\BloodClothingType.java` | `addHole` overloads, `setConditionAndSync`, `addBasicPatch` |
| `zombie\inventory\types\Clothing.java` | `getDefForPart`; `getCondLossPerHole`/`getConditionLowerChance`/`removePatch`/`setCondition` are call sites only (bodies not read) |

**Game data (`E:\Games\SteamLibrary\steamapps\common\ProjectZomboid\media`):** the six zombie attack AnimSets `start.xml`, `success.xml`, `fail.xml`, `interrupted.xml`, `gracePeriod.xml`, and `enddeath.xml` were read and verified for this reference.

**Not read / out of scope:** `Thermoregulator.java`, `Metabolics.java`, `Nutrition.java`, `Fitness.java`, `Moodles*`, `Bandages`/`s_bandages` helper, `BodyDamageSync`, `BodyDamageUpdatePacket`, `NetworkCharacterAI`, health/moodle UI classes, remaining weapon/shot AnimSets and action groups, full `IsoGameCharacter`/`IsoPlayer`/`IsoZombie` bodies, `CombatManager` beyond the listed methods (the decompiled file continues beyond the read window).

**Not verified:**

- Exact `BodyPartType` modifier values and `getPain()` constants beyond the spot-checked enum entries; verify whole table before adding numeric tuning rules.
- Whether `IsoAnimal` body damage is processed elsewhere, given it owns a `BodyDamage` instance but `Update()` skips animals.
- Full combat/shove/ranged `CombatManager` application beyond the listed methods.
- Full MP injury sync internals (`BodyDamageSync`, `BodyDamageUpdatePacket`, `NetworkCharacterAI`).
- `Clothing.getCondLossPerHole()`, `getConditionLowerChance()`, `removePatch()`, and `setCondition()` bodies, `ItemVisual.setHole`/`getHole` internals, and per-item `canHaveHoles`/defense script values were not read; the exact condition-loss amount and hole thresholds for specific garments are unknown.
- Any in-game verification of wound rolls, defense, drag-down, or injury effects.

Reference only: re-read the owning class/method before relying on any behavior here. For attack entry, defense, and companion-targeting invariants return to `rules\npc-stats.md`, `reference\b42-zombie-targeting.md`, and `rules\edit-gate.md` 10a.
