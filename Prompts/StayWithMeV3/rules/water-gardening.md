# Water, Fluid, and Gardening Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the water/fluid index and the gardening/farming index. -->

### Existing Water and Fluid System (Mandatory — Complete Index)

Water is not one module, and it is not one job. It is already fully implemented. The following table is the complete list of owners. Any new water code must call one of these rows. A row that is `unknown` blocks the work. A water consumer not in this index defaults to `BridgeWash.waterList` + `BridgeWash.waterUnits` + `BridgeWash.spotNear`/`besideWater`, but only when no row fits; every new consumer is added to this index pointing to an existing owner, not a new one.

| Axis | Owner |
|---|---|
| Water fluid test | `client/work/BridgeWash.lua`: `isWaterFluid`, `safeCall` |
| Water object test | `client/work/BridgeWash.lua`: `isWaterObject`, `objInfo` |
| Water amount / proxy | `client/work/BridgeWash.lua`: `waterUnits` (canonical menu/job water check, proxies included), `waterSquare`, `waterProxy` |
| Water object on a square | `client/work/BridgeWash.lua`: `waterOn` |
| Water scan | `client/work/BridgeWash.lua`: `waterList` (optional centre coordinates), `findWater`. A second consumer exists: `BridgeAreaScan` calls `waterList` read-only for proximity shaping; see `rules/area-scan.md`. |
| Container eligibility | `client/work/BridgeWash.lua`: `isFillable`, `fillables`, `emptyables`, `groupByName`; `shared/BridgeGardening.lua`: `isWaterContainer`. `fillables`/`emptyables` iterate `BridgeInventoryScan.items(body, { excludeWorn = true })`, so a worn container is not offered; traversal is owned by `rules/inventory-scan.md`. |
| Container capacity | `client/inventory/BridgeInventory.lua`: `roomVerdict(container, body, amount)`, whose test is `container:hasRoomFor(body, item) ~= false`; it covers the item's container and her main inventory. `getFreeInventoryCapacity`/`hasFullInventory` are main-inventory getters that ignore carried bags and do not know the item. |
| Fill sound | `client/work/BridgeWash.lua`: `fillSoundFor` |
| Wash water accounting | `client/work/BridgeWash.lua`: `waterNeeded`, `waterUnits`, `washTicks`, `dirtyGear`, `dirtyParts`, `soapItem`, `hasSoap` |
| Wash job water use | `client/work/BridgeWash.lua`: `start`, `nextWater`, `clean`, `update`, `stop`, `spotNear`, `besideWater` |
| Fill job functions | `client/work/tasks/BridgeTaskFillWater.lua`: `kinds.fillWater`, `fillRun`, `fillSay`, `fillCurrentItem`, `fillSoundStart`, `fillApply`, `fillAnimFor`, `fillTicksFor` |
| Fill job state fields | `client/work/BridgeTask.lua`: `fillSink`, `fillItems`, `fillItem`, `fillIndex`, `fillPhase`, `fillTicks`, `fillAmount`, `fillTainted`, `fillSoundEmitter`, `fillSoundHandle`, `fillSoundAt`, `fillSoundStop` |
| Fill timing | `client/work/tasks/BridgeTaskFillWater.lua`: `fillTicksFor` (file-local) |
| Fill transfer | `client/work/tasks/BridgeTaskFillWater.lua`: `fillApply` (file-local) |
| Fill animation | `client/work/tasks/BridgeTaskFillWater.lua`: `fillAnimFor` (file-local) with `fillBottle`/`fillBucket`; `media/AnimSets/zombie/bumped/na_fillbottle.xml`, `na_fillbucket.xml` |
| Pour animation | Bump type `pourFluid` with `PourType`, set in `client/work/BridgeTask.lua` by `waterPourStep`/`waterPourStart` and in `client/work/tasks/BridgeTaskFeedPlants.lua` by `kinds.feedPlants`; `media/AnimSets/zombie/bumped/na_pour.xml`, `na_pourbucket.xml`, `na_waterplant*.xml` |
| Fill progress display | `client/work/BridgeTask.lua`: `BridgeTask.progress` (fill/waterFill branches); `client/ui/BridgeProgress.lua`: `show` |
| Hand prop for containers | `client/work/BridgeTask.lua`: `holdFillItem`, `fillPropFor`, `ensureInMain`, `FILL_PROP_TYPE`; `Bridge.ReadBookProp`, `BucketProp`, `WateringCanProp`, `FluidProp` |
| Empty job | `client/work/tasks/BridgeTaskEmptyFluid.lua`: `kinds.emptyFluid`, `emptyTicksFor` (file-local). `EMPTY_ANIM` stays in `client/work/BridgeTask.lua` |
| Cleaning fluid spend | Owned by `rules/cleaning.md` → Fluid spend |
| Bath / TABAS | `client/work/BridgeBath.lua`: `sinkProxy`, `faucetAmount`, `useFaucet`, `tfcHasWater`, `sinkFor`, `showerUsable`; reads `TABAS_WaterReader` |
| Shower | `client/work/BridgeShower.lua`: `ready`, `progress`, `setProgress`, `strip`, `restorePreShower`, `restorePersisted`, `spawnShowerWater`, `removeShowerWater`, `cooldownLeft` |
| Fetch fluid needs | `client/inventory/BridgeFetch.lua`: `fluidNeed`, `cleanerFluidAmt`, `petrolAmt`, `pullLoose`, the fluid rows in `NEEDS`; container fetch via `fetchSupply`. Mechanism and return codes: `rules/items-ammo.md` → Existing Home Fetch System |
| Server drain authority | `server/BridgeServer.lua`: `Commands.water` (object or square, 20-tile player guard, 60 L cap, `hasWater` and fluid-container branches) |
| Server plant water | `server/BridgeServer.lua`: `Commands.waterPlants`, `waterPlantResult` |
| Plant water target state | `shared/BridgeGardening.lua`: `waterSpots`, `needsWater`, `waterUsesFor`, `findWaterContainer`, `containerUses`, `useContainerWater`, `waterAt`, `requestWater`, `onWaterResult`, `WATER_THRESHOLD`, `WATER_MAX_USES`, `WATER_PER_USE_ML` |
| Water job | `client/work/BridgeTask.lua`: `kinds.waterPlants`, `waterUpdate`, `waterRefill`, `waterPourStep`, `waterHands`, `waterLeave`; `shared/BridgeGardening.lua` registration in `install` |
| Plant watering (vanilla) | `media/lua/shared/Farming/TimedActions/ISWaterPlantAction.lua`; `CFarmingSystem.instance:sendCommand(character, 'water', args)`; `SPlantGlobalObject:water(waterSource, uses)`; `ISFarmingMenu.getWaterUsesFloat` / `getWaterUsesInteger` |
| Plant cure (vanilla) | `media/lua/shared/Farming/TimedActions/ISCurePlantAction.lua`; `SPlantGlobalObject:cureMildew`, `cureFlies`, `cureAphids`, `cureSlugs` |
| Plant feeding (vanilla) | `media/lua/shared/Farming/TimedActions/ISFertilizeAction.lua`; `SPlantGlobalObject:fertilize`, `compostPlant` |
| Emptying (vanilla) | `media/lua/shared/Fluids/ISFluidEmptyAction.lua`; `container:getFluidContainer():adjustAmount(...)` |
| Fluid constants | `Fluid.Water`, `Fluid.TaintedWater`, `Fluid.Bleach`, `Fluid.CleaningLiquid`, `Fluid.Petrol`; `ZomboidGlobals.farmingFluidContainerMillilitresPerUse` (200 ml per plant use) |
| Engine container API | `getFluidContainer`, `getAmount`, `getFreeCapacity`, `addFluid`, `adjustAmount`, `useFluid`, `contains`, `getPrimaryFluid`, `getFluidTypeString`, `isWaterSource`, `canStoreWater` |
| Taint | `isTaintedWater`, `isDirtyWater`, `Fluid.TaintedWater` |
| World-object water destination (feeding trough) | `IsoFeedingTrough`: `getWater`, `getMaxWater`, `addWater(FluidType, float)`, `getFluidContainer`, `sendSyncEntity`, `checkOverlayAfterAnimalEat` |
| Trough client lookup | `CFeedingTroughSystem.instance:getLuaObjectOnSquare`, `lua:getIsoObject()` |
| Trough menu | `ISFeedingTroughMenu.OnFillWorldObjectContextMenu`, `context.troughSubmenu` |

Hard rules:
1. Before any water, fluid, fill, empty, pour, drink, wash, shower, bath, taint, container, or plant-watering feature, search every term in the index above plus `fillWater`, `emptyFluid`, `washSink`, `shower`, `BridgeWash`, `BridgeBath`, `BridgeShower`, `fillPhase`, `fillApply`, `fillTicksFor`, `fillables`, `IsoFeedingTrough`, `addWater`, `getWater`, `getMaxWater`, `FluidType`, `sendSyncEntity`, `checkOverlayAfterAnimalEat`, `CFeedingTroughSystem`, `SFeedingTroughSystem`, `SFeedingTroughGlobalObject`, `ISAddWaterToTrough`.
2. Do not add a second owner for any axis in the table; extend the existing owner. A menu or job water test must call `BridgeWash.waterUnits` or `isWaterObject`, never `getFluidContainer` alone: it returns nil for `waterProxy` while `getFluidAmount` is non-nil, so a `getFluidContainer`-only check rejects sinks the wash/fill path accepts. A new function whose name or purpose involves water, fluid, sink, source, container, fill, drain, spot, stand, reach, scan, find, or pick must be a thin wrapper that calls an existing owner and adds no selection logic, or it is rejected. Capacity is `BridgeInventory.roomVerdict(container, body, amount)`; a fill tests the item's container and `body:getInventory()` with `hasRoomFor(body, item) ~= false`, never a main-inventory getter alone.
3. Do not modify `BridgeBath.sinkProxy`, the `TABAS_WaterReader` path, or any third-party compat path for a non-TABAS feature. A bath or shower menu check must use `BridgeShower.waterAvailable(BridgeBath.sinkProxy(obj))`. It must not call `getTfcBaseOnBathObject`, `canTakeBath`, `getTubFluidContainer`, `TABAS_Iso`, `TABAS_WaterReader`, or any other TABAS water API directly. TABAS is only a source adapter behind the SWM wrapper; the water amount and predicate are always `BridgeWash.waterUnits` / `BridgeShower.waterAvailable`. A direct TABAS water call in a water path is a failed implementation.
4. Fill and empty go through `BridgeTask.kinds.fillWater` / `BridgeTask.kinds.emptyFluid` and engine container methods, never item replacement or `setAmount` arithmetic. A job needing a filled container calls the fill owner; it does not walk to water and fill itself (rule 11).
5. Taint comes from `isTaintedWater` / `isDirtyWater` and `Fluid.TaintedWater`, never a parallel boolean. The unit and setter argument type come from the vanilla call site: at a feeding trough `getWater()` and `getPrimaryFluidAmount()` are litres, and `addWater` takes a `FluidType` (`FluidType.Water` / `FluidType.TaintedWater`), not a `Fluid`.
6. Showers keep the existing outfit strip/restore path and cooldown fields. Do not add a second shower state machine.
7. Wash water accounting stays in `BridgeWash.waterNeeded` and `BridgeWash.waterUnits`; do not add per-module constants.
8. `BridgeFetch` fluid needs stay in the existing `fluid` need id and `fluidNeed`; do not add a second supply-needs system. This section owns only the water/gardening need ids and their predicates.
9. `BridgeShower.spawnShowerWater` creates a visual object, not a water source. Do not read it as a container.
10. Invariant: a fill, empty, wash, shower, and bath run consumes exactly the reported amount, respects taint, and never empties or duplicates a container twice. A world-object fill reports the amount actually added, measured before and after its own getter, and never marks a failed or partial fill done. A job whose targets may already be complete validates them in `BridgeTask.start` and refuses with the completion line before the start speech. A fill whose container has no room refuses in the same preflight with the capacity line; it never skips the item and finishes with the done line. Server water commands use the same 6-tile `companionAtRelaxed` reach. Verify in SP and MP.
11. **One fill walk per game.** `BridgeTask.kinds.fillWater` owns the walk, phases (`fillPhase`), timers, and transfer; any other water job calls it. `BridgeTask.phase` is not a fill sub-state for another job because `BridgeRoute.jobPolicy` writes it; `BridgeTask.walkTo` is a facade over `BridgeRoute.request`/`step`. A trough or other world-object job calls the existing fill walk with a destination adapter (rule 17).
12. **Plant watering uses the vanilla conversion.** One use = 200 ml (`ZomboidGlobals.farmingFluidContainerMillilitresPerUse`), level gain 10 per use, count from `getWaterUsesFloat`/`getWaterUsesInteger`; a parallel use counter is prohibited.
13. **Act on the authoritative plant.** In SP apply to `BridgeGardening.plantAt(sq, true)` (the server/system object, matching `sowLocal`); in MP send the server command. Never act on the client plant object. `CPlantGlobalObject` has no `water` method; `SFarmingSystem` does.
14. **Banned identifiers.** Do not create, revive, copy, or shadow these (they were the parallel water system; call the owners above): `waterContainerOf`, `gardenSource`, `gardenSources`, `sourceAllowed`, `tendNextSource`, `fillNeeded`, `remainingWaterUses`, `usesIn`, `gardenUses`, `consumeWaterUse`, `tendRefill`, `tendStage`, `tendFillItem`, `tendFillAmount`, `tendFillTicks`, `tendFillStart`, `tendSource`, `tendSources`, `tendSourceI`, `tendRescans`. The earlier `"fillBottle"` bump-type ban is withdrawn; see **Animation, Pose, and Visual State Ownership** item 11. No new counter or walker under any name. Never shadow `findWater`, `waterList`, `waterUnits`, `spotNear`, `besideWater`, `waterOn`, `waterSquare`, `waterProxy`, `isWaterObject`, or `isWaterFluid`.
15. **Prefer real water objects over square proxies.** Use a proxy only when the scan found no water object. Reject a source on the body's own square, and a natural-water source with no standable adjacent spot (`unreachable`; skip it). `waterList` ranked scans must not mix shore proxies with real objects. Water selection uses the ranked `waterList` and the reachable-stand `spotNear`/`besideWater`, with fallback to the next source.
16. **Plant-water container eligibility is owned by `BridgeGardening.isWaterContainer`.** Do not change the minimum capacity, the accepted fluids, or the container set without explicit approval. A container below one use (`WATER_PER_USE_ML`) cannot be used. State which container types become eligible or excluded.
17. **A water or gardening job owns plant targets, crop state, and refill policy only.** `BridgeGardening` may decide which plant needs water and how many uses; `waterRefill` policy is allowed. Delivery axes belong to the fill owner: `walkTo`, `fillTicksFor`, `fillApply`, `fillSoundFor`/`fillSoundStart`, `fillAnimFor`, `BridgeTask.progress`. A new source scan, source walk, fill timer, transfer, sound, animation, progress bar, use counter, or container selector is not. World-object destinations: the adapter owns only its level read, setter, sync, and source drain, and the action goes under that object's own submenu (`context.troughSubmenu` or the object display name), not only the top-level `Rin`. A fuel pump's power gate is `BridgeWash.fuelPower(pumpSquare)`, which tests that square.
18. **Destination state resets per plant, source, and world object.** A water job alternating plant and sink destinations clears the destination state at every switch: refill start, source change, plant pick, retry. A world-object job resets it on every target switch and clears pour start/span on completion, wait, skip, failure. A `diag` addition must be nil-safe and must not call a later-declared local. The destination state is `BridgeRoute.state`; see **Task walk destination state** item 26.

### Existing Gardening and Farming System (Mandatory)

Gardening is already implemented. It is not one function and not one job. Extend these owners; do not add a second plant scan, a second feed-kind test, or a single-supply gate. Water axes (`needsWater`, `waterSpots`, the water job, `WATER_*` constants) are owned by **Existing Water and Fluid System**.

| Axis | Owner |
|---|---|
| Plant read | `shared/BridgeGardening.lua`: `plantAt`, `propsOf`, `squareAt` |
| Plant state | `stateOf`, `seedOf`, `growOf`, `healthOf`, `waterOf`, `fertOf`, `compostOf` |
| Harvest test | `canHarvest` |
| Feed test | `needsFeed` |
| Cure test | `needsCure`, `diseaseOf` |
| Weed test | `needsWeed` |
| Feed kind | `feedKindFor`, `feedKindOf`, `isFeedItem` |
| Feed supply scan | `findFeed`, `supplyScan` |
| Need scan | `tendNeedScan` |
| Need ids | `tendNeeds` |
| Action selection | `tendActionFor` |
| Tend job | `BridgeTask.kinds.tendCrops`, `BridgeGardening.tendUpdate`/`tendLeave` |
| Harvest job | `BridgeTask.kinds.harvestCrops`, `BridgeGardening.cropsIn` |
| Dig job | `BridgeTask.kinds.digFurrows`, `BridgeGardening.digUpdate`/`digLeave`, `furrowSpots` |
| Sow job | `BridgeTask.kinds.sowSeeds`, `BridgeGardening.sowUpdate`/`sowLeave`/`sowSpots` |
| Feed job | `BridgeTask.kinds.fertilizePlants`, `feedUpdate`/`feedBegin`/`feedPlantStep`/`feedApply`/`feedLeave`, `BridgeGardening.feedSpots` |
| Shared plant read | `plantChunk` |
| Collector cache | `spotCache`, `SPOT_CACHE_TTL` |
| Fetch | `BridgeFetch.NEEDS` (`cropFeed`, `cropCompost`, `cropFertilizer`, `cure*`, `digTool`), `jobMissing`, `primeJob`, `findItem`, `has` — need ids owned here, mechanism owned by `rules/items-ammo.md` |
| Walk | `BridgeTask.walkTo` → `BridgeRoute.request`/`step` |
| Progress | `BridgeTask.progress` (dig/harvest/feed branches) |
| Speech | `BridgeTask.needText`/`needBody`/`tendNeedText`, `BridgeGardening.tendSay`, `speakMissing` |
| Menu | `BridgeMenu.onJobDigFurrows`, `onJobHarvestCrops`, `onJobTendCrops`, `onTendCrop`, `onPlantSeedFurrow`, `onJobWaterPlants`, `onJobFertilizePlants` |
| Chore | `BridgeChores` gardening rows (`tend`, `harvest`, `troughs`) — chore policy owned by `rules/chores.md` |
| Constants | `MAX_HARVESTS`, `MAX_TEND_PLANTS`, `MAX_WATER_PLANTS`, `MAX_FEED_PLANTS`, `MAX_SOWS`, `MAX_FURROWS`, `DIG_RANGE`, `DIG_TIME`, `DIG_SETTLE`, `FEED_YOUNG_GROWTH`, `PEST_LEVEL`, `CURES` |

Hard rules:

1. One owner per axis. Do not add a second plant scan, feed-kind test, need-id mapper, or collector cache.
2. Compost and fertilizer are both valid; `feedKindFor` decides. Never make a job compost-only or fertilizer-only.
3. `tendNeedScan`/`tendNeeds` report the need the job can act on; a nil `feedKindFor` reports the missing supply and the job still starts if any other action is possible. Order, the multi-action rule, and `primeJob`-before-`def.available` are owned by **Preflight Refusal** in `rules/jobs.md`.
4. Do not change `feedKindFor`/`needsFeed` semantics or the `FEED_YOUNG_GROWTH`/`PEST_LEVEL` thresholds without explicit approval.
5. Do not change `tendNeeds` ids without updating `BridgeFetch`.
6. `plantChunk` is the shared plant read; `cropsIn`/`sowSpots` use `plantChunk(b, 0)`, `waterSpots`/`feedSpots`/`tendSpots` use `plantChunk(b, SPOT_CACHE_TTL)`. Do not change those TTLs without approval; `plantChunk` returns a copy, do not mutate the cached list.
7. `spotCache` remains the collector cache; no second cache or loop.
8. Do not rewrite a collector without comparing old and new coverage; the rule is in `rules/workselect.md` and the report fields are in `rules/edit-gate.md` **Final Report** domain proof.
9. `digUpdate` owns the dig walk and phase, not `BridgeFastForward`; a dig symptom that touches `BridgeRoute` or `BridgeMove` goes through the movement gate (`rules/movement.md`).
10. Speech is one line per job. If a skill issue and a supply need coexist, combine them (`JobNeedCureSkillList`) or suppress the separate line; do not speak both back-to-back.
