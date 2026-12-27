# Cleaning Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the clean-up system: stain/dirt detection (BridgeClean), the square kind table, tool and fluid requirements, the scrub loop, and the server clean command. -->

## Existing Clean-Up System (Mandatory)

Cleaning is already implemented and is split three ways: `shared/BridgeClean.lua` (549 lines) detects and mutates squares, `client/work/tasks/BridgeTaskCleanUp.lua` (`BridgeTask.kinds.cleanUp`) runs the job, and `server/BridgeServer.lua` (`Commands.cleanSquare`) is the MP authority. Do not add a second stain detector, a second square-clean predicate, or a second scrub loop.

| Axis | Owner |
|---|---|
| Detection | `shared/BridgeClean.lua`: `squareDirt`, `squareBlood`, `squareGrime`, `squareAsh`, `squareGlass`, `squareVine`, `squareWindow`, `squareGraffiti`, `squareStains` |
| Kind list | `BridgeClean.squareCleanKinds`, `squareCleanKind` (first element) |
| Kind precedence | `squareCleanKinds` fixed order: `vine`, `window`, `glass`, `ashes`, `graffiti`, `blood`, `grime` |
| Square mutation | `BridgeClean.applyClean(square, kind, body)` |
| Dirt removal | `BridgeClean.removeSquareDirt` |
| Wall/floor test | `BridgeClean.stainIsWall` |
| Sprite prefixes | `DIRT_PREFIXES`, `BLOOD_PREFIXES`, `GRIME_PREFIXES`, `GLASS_PREFIX`, `VINE_PREFIX`, `ASH_SPRITES` |
| Prefix scan | `squareHasPrefix(square, set)` — texture name, overlay sprite name, attached-anim parent sprite name |
| Job | `client/work/tasks/BridgeTaskCleanUp.lua`: `kinds.cleanUp.available`/`missing`/`update`/`leave` |
| Tool selection | `cleanKindTool`, `cleanGear` (120-tick cache), `findCleanStainItem`, `findAshTool`, `findCutTool`, `findStainCleaner`, `findPetrol` |
| Tool ranking | `stainRank` — Mop 3, Broom 2, other stain tool 1; `findCleanStainItem` takes the highest |
| Hands | `beginCleanHands`, `endCleanHands`, `stowCleanWeapon` |
| Fluid spend | `cleanSpend`, `noteCleanSpend`, `chargeCleanSpend`, `CLEAN_FLUID_PER_SQUARE` |
| Target set | `BridgeWorkSelect.stainsIn` (delegates to `BridgeClean.squareCleanKind`), `MAX_STAINS` (80) |
| Menu entry | `BridgeMenu.onJobCleanUp` → `BridgeWorkSelect.begin(owner, "cleanUp")` |
| Chore row | `BridgeChores.ROWS.clean` — `kind = "cleanUp"`, `flag = "CLEANING_ENABLED"`, `cooldownH = 2`, `weight = 4` |
| Enable flag | `BridgeTask.CLEANING_ENABLED` (1 = on); gates `kinds.cleanUp.update`, `BridgeFetch.jobEnabled`, `BridgeWorkSelect` |
| Server | `BridgeServer.Commands.cleanSquare` |
| Climb hand-off | `BridgeMove.glassStep` → `BridgeTask.requireGlass` |

### Dirt, stain, and blood detection

Each predicate scans the square's objects once and matches a sprite prefix against three name sources: `getTextureName()`, `getOverlaySprite():getName()`, and each attached anim's `getParentSprite():getName()`.

| Constant | Values | Means |
|---|---|---|
| `DIRT_PREFIXES` | `overlay_grime`, `trash&junk`, `trash_`, `d_floorleaves`, `d_trash`, `LS_Scraps` | grime source, folded into `grime` |
| `GRIME_PREFIXES` | `overlay_grime` | wall or floor grime |
| `BLOOD_PREFIXES` | `overlay_blood`, `blood_floor`, `overlay_messages`, `LS_HScraps` | blood on floor or wall |
| `GLASS_PREFIX` | `brokenglass` | broken-glass shards on the square |
| `GLASS_ITEM` | `Base.BrokenGlass` | item granted to `body` when glass is cleared |
| `VINE_PREFIX` | `f_wallvines_` | wall vine, attached anim |
| `ASH_SPRITES` | `floors_burnt_01_1`, `floors_burnt_01_2` | burnt floor ash object |

**Blood has three sources and all three count.** `squareStains` reports blood when any of `square:haveBloodWall()`, `floorBloodHere(square)`, or `squareBlood(square)` is true. `floorBloodHere` reads `chunk.floorBloodSplats` and then `floorBloodSplatsFade`; if neither queue is readable it falls back to `square:haveBloodFloor()`. A missing floor-splat entry is not evidence there is no blood.

**Grime is `overlay_grime` OR any dirt prefix.** `squareGrime` and `squareDirt` are separate predicates and `squareStains` ORs them.

**Ash and glass skip the floor object and require a live object.** Both test `o:getObjectIndex() >= 0` before matching; a dead object is not a clean-up target.

**A smashed window is a clean-up target only while the glass is in.** `squareWindow` requires `instanceof(o, "IsoWindow")`, `isSmashed() == true`, and `isGlassRemoved() == false`. Once the glass is removed the square stops being a `window` target.

**Graffiti is name-matched, not flag-only.** `squareGraffiti` is true when `square:haveGraffiti()` is true **or** `graffitiObjects(square)` is non-empty; `graffitiObjects` collects `getGraffitiObject()` plus any object whose sprite name contains `graffiti`, de-duplicated by identity.

### Wall versus floor

`stainIsWall(square)` returns true when `square:haveBloodWall()` is true, or when some object's texture starts with `overlay_grime_wall`. It returns false when any object's texture starts with `overlay_grime_floor`, `d_trash`, or `d_floorleaves` — floor dirt wins over a wall match on the same square. Only `blood`, `grime`, and `graffiti` read this; `graffiti` is forced to wall. The result selects the scrub animation table.

### Tool and fluid requirements per kind

`cleanKindTool(body, kind)` returns `tool, cleaner, canDo`.

| Kind | Tool | Consumable | Result |
|---|---|---|---|
| `blood` | stain tool (`CLEAN_STAINS` tag, or `STAIN_TYPES`) | Bleach or CleaningLiquid >= `CLEAN_FLUID_PER_SQUARE` | needs both |
| `grime` | stain tool | Bleach or CleaningLiquid | needs both |
| `graffiti` | stain tool | Petrol | needs both |
| `ashes` | ash tool (`CLEAR_ASHES` tag, or `ASH_TYPES`) | none | needs tool |
| `vine` | cut tool (`CUT_PLANT` tag, not broken) | none | needs tool |
| `glass` | none | none | always doable |
| `window` | none | none | always doable |

`STAIN_TYPES`: `Broom`, `Broom_Twig`, `Mop`, `Sponge`, `BathTowel`, `DishCloth`, `GrillBrush`, `ToiletBrush`. `ASH_TYPES`: `Broom`, `Broom_Twig`, `Shovel`, `Shovel2`, `SpadeForged`, `SpadeWood`, `SnowShovel`, `HandShovel`, `EntrenchingTool`.

**`glass` and `window` never gate on a tool.** They fall through both `canDo` branches as true, and `update` routes them through the `kind == "glass" or kind == "window"` clause instead of a tool path. A report that she "can't clean the broken glass" is not a tool problem.

**A broken tool is not a tool.** Every predicate checks `isBroken()`.

### The scrub loop

Per square, `kinds.cleanUp.update` walks to `CLEAN_RANGE`, then swings.

- **Reach**: `CLEAN_RANGE` (1.45) normally, 1.0 for `glass`/`window`, +1.0 once in the `scrub` phase.
- **Work time**: `SCRUB_TIME` (2.5 s) per kind, `VINE_TIME` (100) for vine. Both scale by `U.ffMult()`.
- **Animation**: `window` → `LOOT_MID`, `glass` → `LOOT_LOW`, `ashes` → `ashCleanAnim(tool)`, `vine` → `vineCleanAnim(tool)` (axe/long-blade/knife variant), `grime` with a broom on a floor → `RAKE_ANIM`, otherwise a scrub table keyed by `implementVariant(tool)` (`Brush`, `Broom`, `Sponge`) against wall or floor.
- **Round cap**: after applying one kind, `cleanCanDo` with `cleanApplied` returns the next remaining kind; more than 8 rounds on one square drops the target.
- **Square timeout**: `SCRUB_TIMEOUT` (1 minute) drops the target as stubborn. `BridgeTask.since` is set when the target is selected and reset when the `scrub` phase begins, so the walk and the scrub each get their own minute; a slow walk is not charged against the scrub.
- **Swing guard**: `SCRUB_GUARD` (0.5 s) verifies the bump animation is still playing and restarts it at most via `animHold`; `SWING_MAX` (200) resets a stale swing.
- **Speech**: `CLEAN_SAY_COOLDOWN` (25 s) between lines, plus a 30% `ZombRand(100)` roll, keyed by `K.CLEAN_EVENT` (`EvCleaning`, `EvGraffiti`, `EvClearingAsh`, `EvGlassGround`, `EvGlassWindow`, `EvCutVines`).

### Fluid spend

`noteCleanSpend(cleaner)` collects the cleaner item; `chargeCleanSpend()` is the single debit and subtracts `CLEAN_FLUID_PER_SQUARE` (0.025) from each collected container, then `syncItemFields`. It is called on square completion, on target drop, and on `leave`. `noteCleanSpend` de-duplicates by item identity, so one cleaner is charged once per charge point regardless of how many kinds used it. Do not add a per-kind or per-module fluid constant.

### Applying the clean

`BridgeClean.applyClean(square, kind, body)` mutates per kind:

| Kind | Mutation |
|---|---|
| `blood` | `square:removeBlood(false, false)`, then transmit |
| `grime` | `square:removeGrime()`, `removeSquareDirt(square)`, then transmit |
| `ashes` | remove the ash tile object (`OnObjectAboutToBeRemoved`, `RemoveTileObject`, `removeFromWorld`), recalc |
| `glass` | remove the glass object; add `Base.BrokenGlass` to `body` when `body` is not nil; recalc |
| `graffiti` | `square:removeGraffiti()`, then remove every collected graffiti object, recalc |
| `window` | `w:removeBrokenGlass()`, `sync()`, `transmitUpdatedSpriteToClients` |
| `vine` | `RemoveAttachedAnim(index)` on this square **and on the square one z above**, then `removeErosionObject("WallVines")` |

`removeSquareDirt` splits by match source: a texture match collects the object for `RemoveTileObject`; an overlay match clears it with `setOverlaySprite(nil, false)`; an attached-anim match calls `RemoveAttachedAnim(i)`. Removing a grime square therefore does not only remove the tile.

### Multiplayer contract

`BridgeTask.applyClean` is the only client entry. In MP it applies locally through `BridgeClean.applyClean(square, kind, body)` **and** sends `sendClientCommand(owner, "Bridge", "cleanSquare", {x, y, z, kind})`. The server handler requires `companionAtRelaxed(player, args, 6)`, rejects any kind outside the seven, and re-applies with `body = nil`.

**The server call never grants the glass item**, because `body` is nil. Only the client path can add `Base.BrokenGlass`. Do not treat the server line as the item authority, and do not add a second grant in the server handler without checking for duplication first.

### Climb hand-off

`BridgeMove.glassStep` clears window glass before a climb. It calls `BridgeTask.requireGlass(sq)` first: if a `cleanUp` job is already active and the square is the current target or in its queue, that returns true and the climb defers to the job (setting `mustTarget` when the square is queued). Only when no job claims it does `glassStep` call `BridgeTask.applyClean(body, sq, "window")` directly. Do not clear the glass from both paths.

### Fetch needs

`BridgeFetch` maps the missing cleaning supplies to five need ids, in this order: `implement` (`cleanImplement`), `fluid` (`cleanerFluid`), `petrol`, `ash` (`ashTool`), `cut` (`cutTool`). Needs are gathered per target square by re-running `cleanKindTool` across `squareCleanKinds`, and are only reported when no square in the set is doable (`not canAny`). `kinds.cleanUp.missing` reports `"implement"` when no stain tool, ash tool, and cut tool all fail to exist.

**`available` does not check supplies.** `kinds.cleanUp.available` returns `true` unconditionally; supply gating is `missing` plus `BridgeFetch`. A menu entry that appears enabled can still start and immediately report a need.

### Hard rules

1. Before any cleaning change, read `BridgeClean.lua` whole; the predicates are prefix tables, not per-object type checks, and an added prefix changes every square it matches.
2. Do not add a second stain, blood, grime, ash, glass, graffiti, window, or vine detector. Extend the matching constant or predicate.
3. Do not change `squareCleanKinds` order. It is the precedence contract: a square with several kinds is cleaned in that order, and `cleanApplied` advances through it.
4. Do not add a per-kind fluid constant. `CLEAN_FLUID_PER_SQUARE` is the single rate.
5. Do not make `glass` or `window` require a tool; that inverts a verified behaviour.
6. Do not clear window glass from both `BridgeMove.glassStep` and `BridgeTask.requireGlass`.
7. Do not grant `Base.BrokenGlass` in the server handler; the server path passes `body = nil` by design.
8. Vine removal touches `z` and `z+1`. Do not remove the upper-square call.
9. A missing stain tool, ash tool, or cut tool is reported through `kinds.cleanUp.missing` and `BridgeFetch`; do not make a job silently skip.
10. `CLEANING_ENABLED` is the single off switch; it gates the job, the fetch path, and the menu. Do not add a second cleaning flag.

### Failure modes and reads

| Symptom | Read first |
|---|---|
| She starts clean-up and stops immediately | `kinds.cleanUp.missing` return, `BridgeFetch.jobMissing("cleanUp")`, `CLEANING_ENABLED` |
| She walks to a square and never swings | `cleanKindTool` for each kind, `cleanCanDo`, the `tool ~= nil or kind == "glass"` gate in `update` |
| She cannot clean blood or grime | `findCleanStainItem`, `findStainCleaner`, `cleanerHasFluid` (Bleach/CleaningLiquid >= 0.025) |
| She cannot clean graffiti | `findPetrol`, `petrolHasFluid` (Petrol >= 0.025) |
| The square is not in the target set | `BridgeWorkSelect.stainsIn` → `BridgeClean.squareCleanKind`; a kind that reports nil is invisible to selection |
| She drops a square as stubborn | `SCRUB_TIMEOUT` (60 s per phase, reset on scrub entry) or `cleanRounds > 8` |
| Grime survives a clean | `removeSquareDirt` path — overlay vs texture vs attached anim |
| The wrong scrub animation plays | `stainIsWall`, then `implementVariant` and the wall/floor table |
| Glass is cleared twice, or not at all, in MP | `BridgeTask.applyClean` (client) versus `Commands.cleanSquare` (server, `body = nil`) |
| She climbs through a smashed window without cleaning | `BridgeMove.glassStep`, then `BridgeTask.requireGlass` |

Cleaning shares only the fluid-spend rate and the fetch needs with the water system; the water index owns `BridgeWash` and lives in `rules/water-gardening.md`.
