# Companion Skills, XP, and Weapon Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the companion Lua skill store/XP/levels/books, Strength/Fitness/weapon-skill melee stat formulas, and BridgeWeapon assignment/weapon-skill source. Fatigue/endurance helpers stay in rules/npc-stats.md; Aiming/Reloading in rules/guns.md; gear attachment in rules/equipment.md; movement callers in rules/movement.md; melee targeting in rules/combat.md. -->

## Companion stats, XP, and weapon (Lua)

The companion's skills are stored and leveled in Lua (`BridgeSkills`), not read from Java perks. `BridgeSkills.applyEnginePerks(explicitBody)` mirrors every tracked `BridgeData.SKILL_KEYS` level onto her companion body with `setPerkLevelDebug` (never the player) and is called from `applyCarry` (the spawn/refresh hook and `skills` command) and after a level-up in `BridgeSkills.add`. Her skill levels, weapon skill, and stat modifiers live in `BridgeSkills` / `BridgeFight`; `getWeaponLevel()` reads `WeaponType`/`getPrimaryHandItem()`. Read `BridgeSkills`, not `body:getPerkLevel()` (except as read-back of the mirror), `body:getWeaponLevel()`, or moodles (null on her).

### Skill store and XP — `BridgeSkills` (`client\ui\BridgeSkills.lua`)

- **Storage:** `Bridge.store.skills` (via `BridgeData.skillsOf(Bridge.store)`). `BridgeData.SKILL_KEYS` (`shared\BridgeData.lua`) = `Strength, Axe, Blunt, SmallBlunt, LongBlade, SmallBlade, Spear, Maintenance, Fitness, Aiming, Reloading, Doctor, Agriculture, Husbandry, Cooking`; values are raw **XP** numbers. `BridgeData.SKILL_PERK = { Agriculture = "Farming" }`; `BridgeData.perkKey(k)` resolves the alias. `BridgeData.cleanSkills` clamps each key to `0..skillCap(k)` where `skillCap` = level-10 total XP from `PerkFactory.getPerk(Perks[perk]):getTotalXpForLevel(10)`.
- **Levels:** `BridgeSkills.MAX_LEVEL = 10`; `BridgeSkills.TRACKED = BridgeData.SKILL_KEYS`. `BridgeSkills.get(perk)` = raw XP; `BridgeSkills.level(perk)` = 0..10 via `levelForXp(perkOf(perk), xp)` using `p:getTotalXpForLevel(n)` (n = 1..10, cached); `BridgeSkills.progress(perk)` = 0..1 toward the next level. `perkOf` maps via `BridgeData.perkKey` then `PerkFactory.getPerk(Perks[key])`.
- **XP award:** `BridgeSkills.add(perk, amount, reason, skipMultiplier, force)` is the only XP path. Without `force` it skips when `BridgeMeet.quietCombat()` is true; a truthy `force` bypasses that guard for direct command/testing paths. It multiplies by `xpMultiplier(perk)` unless `skipMultiplier`, clamps at the level-10 total XP, and on level-up calls `onLevel` (chat line, `GainExperienceLevel` sound), `flush()`, `applyCarry` for `Strength`, and `applyEnginePerks`. `xpMultiplier(perk)` = `SandboxVars.MultiplierConfig` value (`GlobalToggle` → `Global`, else `cfg[perk]`) × the active skill-book multiplier `Bridge.store.bookXp[key].m`.
- **Direct `in.txt` commands:** `skills add <Perk> <xp>` (alias `skills give`) and `skills set <Perk> <xp>` are handled in `BridgeCommands.lua`; `skills` is in `CFG.SAFE_COMMANDS` (`BridgeMain.lua`). Names match `BridgeSkills.TRACKED`/`BridgeData.SKILL_KEYS` case-insensitively; unknown names return the tracked list. `add` requires `xp > 0` and calls `BridgeSkills.add(key, xp, "command", true, true)` (no multiplier, quiet-combat bypass). `set` requires `xp >= 0`, clamps to `BridgeData.skillCap(key)`; increases go through `BridgeSkills.add` with the same flags; decreases write `store[key]` directly, clear `BridgeSkills.xpAccum[key]`, set `BridgeSkills.dirty = true`, and call `applyCarry` for `Strength`. Both call `BridgeSkills.flush()` immediately for MP sync.
- **Reading/books:** `BridgeSkills.bookInfo(item)`, `bookMult(key)`, `categoryOf(item)` classify skill books (statuses `ok`/`read`/`too_hard`/`obsolete`/`not_tracked`); `eligibleBooks`/`eligibleBooksFromHome` pick books for reading. Books are tracked in `Bridge.store.bookXp` (`BridgeData.bookXpOf`).
- **Strength carry:** `BridgeSkills.applyCarry(explicitBody)` sets `body:setMaxWeight(cap)` and `body:getInventory():setCapacity(cap)` from `BridgeData.carryForStrengthLevel(BridgeSkills.level("Strength"))` — `BridgeData.STRENGTH_CARRY = { 15, 16, 17, 18, 20, 21, 23, 24, 25, 27, 29 }` + sandbox `CarryCapacityBonus`. `applyCarry` also calls `BridgeSkills.applyEnginePerks(body)`.
- **Maintenance XP:** `BridgeSkills.rollMaintenance(item)` returns 0 unless a non-ranged `HandWeapon` other than `Base.BareHands` and `ZombRand(100) < 50`; returns `2` (or `2 * 10 / oneIn` when `oneIn > 10`). Called by `BridgeFight` on a swing/hit (`BridgeSkills.add("Maintenance", mxp, "hit")`).
- **Bow extension:** `BridgeBowCompat` adds `Archery` to `BridgeData.SKILL_KEYS`/`BridgeSkills.TRACKED` when RadArchery/Fletcher is active; `archeryLevel()` is nil on a dedicated server (see `rules\guns.md`).
- **Scope:** `BridgeSkills` is client Lua (`client\ui\`); shared callers nil-guard it. Do not assume it exists on a dedicated server.

### Melee stat and weapon-skill use — `BridgeFight` (`client\combat\BridgeFight.lua`)

- **Weapon item:** local `weapon(body)` = `body:getPrimaryHandItem()` when it is a non-ranged, non-`Throw` `HandWeapon`; else `Base.BareHands`.
- **Weapon skill:** local `weaponSkill(item)` → `cat = BridgeSkills.categoryFor(item)` (maps a weapon item to a skill name via `WeaponCategory`: `AXE→Axe, BLUNT→Blunt, SMALL_BLUNT→SmallBlunt, LONG_BLADE→LongBlade, SMALL_BLADE→SmallBlade, SPEAR→Spear`), `raw = BridgeSkills.level(cat)`, `eff = (cat == "Axe") and raw or max(0, raw - 1)`. Returns `cat, raw, eff`.
- **Strength / Fitness:** local `strengthLevel()` = `BridgeSkills.level("Strength")`, fallback `STR.CENTER = 5`; local `fitnessLevel()` = `BridgeSkills.level("Fitness")`, fallback `0`.
- **Formulas:**
  - `damageMultiplier(skillEff, str) = 1 + SKILL_DMG_PER_LEVEL * skillEff + STR.DMG_PER_LEVEL * (str - STR.CENTER)`
  - `pushMultiplier(str) = STR.PUSH_BASE + STR.PUSH_PER_LEVEL * str`
  - `fitnessSpeedAdd(n) = FIT.SPEED_PER_LEVEL * n` (`n` clamped `0..10`)
  - `fitnessDrainMult(n)` and `fitnessRecoverMult(n)` are defined with the fatigue constants in `rules\npc-stats.md` (`Endurance: one source`): `max(FIT.DRAIN_MIN 0.43, FIT.DRAIN_BASE 1.00 - FIT.DRAIN_PER_LEVEL 0.057 * n)` and `min(FIT.RECOVER_MAX 1.60, FIT.RECOVER_BASE 1.00 + FIT.RECOVER_PER_LEVEL 0.06 * n)`, `n` clamped `0..10`.
- **Constants (same file):** `CRIT_PER_LEVEL = 3`, `SKILL_DMG_PER_LEVEL = 0.10`, `SKILL_SPEED_PER_LEVEL = 0.03`; `STR.DMG_PER_LEVEL = 0.05`, `STR.CENTER = 5`, `STR.PUSH_BASE = 0.75`, `STR.PUSH_PER_LEVEL = 0.05`; `FIT.SPEED_PER_LEVEL = 0.02`. Fatigue constants (`FIT.DRAIN_*`, `FIT.RECOVER_*`) are listed in `rules\npc-stats.md`.
- **XP awards in melee:** the shared post-contact path is `BridgeFight.applyContactOutcome` (called from hit and shove resolution): `BridgeSkills.add("Strength", 1, "hit")`; weapon skill `BridgeSkills.add(cat, min((BridgeFight.lastRawDmg or 0) * 0.9, 3), "swing")`; Maintenance via `rollMaintenance(w)`; `BridgeSkills.add("Fitness", 1, "swing")` when the endurance warning threshold is crossed. Attack order and `lastRawDmg` timing are in `rules\combat.md`.
- **Crit chance:** `critRoll` uses `CRIT_PER_LEVEL` (3) with effective weapon skill, the active profile's fatigue penalty, and a 10..90 clamp; `rules\combat.md` owns the roll and `computeSwing` sequencing.
- **Fatigue:** `BridgeFight.fatigue` `0..1`, `exhaustionLevel(stamina)` tiers `0..4`, `EXHAUSTION_PROFILES` by sandbox `ExhaustionImpact`, `BridgeExercise.fatigue()`/`stamina()` — owned by `rules\npc-stats.md` (`Endurance: one source`).
- **Guns:** `Aiming` / `Reloading` formulas and XP awards are owned by `rules\guns.md` (**Damage, Accuracy, and Skills**).

### Weapon ownership — `BridgeWeapon` (`client\combat\BridgeWeapon.lua`)

- **Assigned melee weapon:** `BridgeWeapon.assignedId`, `BridgeWeapon.assignedItem`, `BridgeWeapon.assigned(body)`. `BridgeWeapon.isMelee(item)` = weapon, `!isRanged()`, `getCondition() > 0`. The local `assignedImpl` resolves by ID from the hands or `body:getInventory():getItemWithID(id)` and clears the assignment when the item is gone or not usable.
- **Other entry points:** `assign`, `unassign`, `release`, `bestOwn(body, mainOnly)`, `ownChoice`, `fight`, `draw`, `putAway`, `startMove`, `update` (see `rules\movement.md` file map and `rules\equipment.md`).
- **Gear interaction:** gear attachment is owned by `rules\equipment.md` (`BridgeGear.attachSlot` clears weapon assignment and `canAttach` rejects the primary weapon; `BridgeGear.isPrimary` = `BridgeGunfight.assignedId`). Guns' assigned weapon is `BridgeGunfight.assignedId`. This manual owns only weapon assignment/query and the skill source below; do not duplicate gear rules here.
- **Skill source:** the swing's skill category is taken from the item in her primary hand at swing time (`BridgeFight.weapon`), not from `BridgeWeapon.assignedId` directly.

### Rules

1. **One skill store.** Read companion levels via `BridgeSkills.level(perk)` and `BridgeSkills.progress`; add normal/gameplay XP only through `BridgeSkills.add`. The admin `skills set` decrease in `BridgeCommands.lua` is the only direct `store[key]` write exception (it clears `xpAccum`, marks dirty, applies Strength carry, and flushes). Do not add a second skill/XP table; the only Java perk write is `BridgeSkills.applyEnginePerks` (`setPerkLevelDebug` on her companion body, never the player).
2. **New tracked skills** go in `BridgeData.SKILL_KEYS` (`cleanSkills`, `skillCap`, `skillsOf` iterate it) and inherit `BridgeSkills.TRACKED`; add a `BridgeData.SKILL_PERK` alias only when the Perks key differs. `applyEnginePerks` iterates `SKILL_KEYS` via `perkOf`/`perkKey`, so a key with a matching `Perks` entry (e.g. `Cooking`) needs no extra list.
3. **One weapon-skill rule.** The effective level is `raw` for `Axe`, else `max(0, raw - 1)`; category comes from `BridgeSkills.categoryFor`. Do not add a second category map or effective-level rule.
4. **One stat source for melee:** `weaponSkill`, `strengthLevel`, `fitnessLevel`, `BridgeFight.fatigue`; do not read `body:getPerkLevel`/`getWeaponLevel`/moodles as a proxy for her stats.
5. **Endurance** stays `BridgeFight.fatigue` / `BridgeExercise` and owns `fitnessDrainMult`/`fitnessRecoverMult` in `rules\npc-stats.md`; do not add a second fatigue/stamina source for skills.
6. **Guns** stay on `rules\guns.md`; **gear attachment** stays on `rules\equipment.md`; **movement callers** stay on `rules\movement.md`; **melee targeting** stays on `rules\combat.md`; companion skills/XP/weapon-assignment and melee stat formulas stay here.

### Not verified

- Java perk state on a freshly spawned companion body (`PerkInfo` empty → `getPerkLevel` 0) is inferred from `IsoGameCharacter.getPerkLevel`/`getPerkInfo`; engine-side perk assignment on `IsoZombie` was not traced.
- `BridgeBowCompat` Archery behavior is recorded from `rules\guns.md`, not re-read in code.
- `BridgeWeapon.bestOwn`/`ownChoice` bodies were not read; only their names and call sites in `rules\movement.md`/`rules\guns.md`.
