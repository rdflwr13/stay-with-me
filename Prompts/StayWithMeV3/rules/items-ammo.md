# Companion Items, Inventory, and Ammunition Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the companion item system and ammunition hard rules. -->

**Ammunition edit invariant:** loose ammo changes use the game's APIs — `RemoveOneOf` + `sendRemoveItemFromContainer`, never `setCount` or bulk removal.

### Existing Companion Item System (Mandatory)

Her inventory has two representations. Both already exist and both must be preserved.

1. Server record. `shared/BridgeItems.lua` is the only item codec: `record`, `make`, `apply`, `encode`, `decode`, `get`, `set`, `store`, `text`, `signature`. The authoritative snapshot is `rec.items` on the server record, guarded by `rec.iseq` and sent with `transmit()`.
2. Client live containers. `client/inventory/BridgeInventory.lua` builds her real `ItemContainer`s with `restore`, adds items with `receive`, reads them back with `snapshot`, and invalidates caches with `resetWornBags`. `Bridge.saveOutfit` in `client/social/BridgeOutfit.lua` mirrors the live snapshot back to the server through the `outfit` command.

**Traversal is not this file's job.** Every walk over her containers goes through `BridgeInventoryScan.items`/`itemsFrom`/`containers`; cache, worn-exclusion, and list aliasing are owned by `rules/inventory-scan.md`. "Carried" means reachable through that scan; a worn bag is excluded with its contents when `excludeWorn` is set.

**Capacity is not traversal.** A transfer that adds weight to one of her containers calls `BridgeInventory.roomVerdict(container, body, item)` (`container:hasRoomFor(body, item) ~= false`), never `getFreeInventoryCapacity`/`hasFullInventory`, which cover the main inventory only. `ensureInMain` exists twice: `BridgeGunfight.lua`'s local checks the `AddItem` return and reverts on failure; `BridgeTask.lua`'s local does not, and can lose the item if the add fails.

New items reach her only by these routes:
- Server-decided handoff: the server appends `BridgeItems.record(...)` to `rec.items`, bumps `rec.iseq`, and replies with the record list; the client materializes with `BridgeItems.make` (`Commands.give` -> `gave` -> `BridgeInventory.receive`; `Commands.take` -> `took`; `Commands.outfit`).
- Existing-item movement: the game's `ISInventoryTransferAction`, owned by `BridgeTask.lootTake` with `BridgeTask.lootDests` and `BridgeTask.remainingCapacity`, all in `client/work/tasks/BridgeTaskLootArea.lua`.

Inventory and loot owners: loot job `BridgeTask.kinds.lootArea` in `client/work/tasks/BridgeTaskLootArea.lua` (`available`, `missing`, `update`, `leave`), `current`, `phase`; targets `BridgeWorkSelect.lootTargetFor`/`lootTargetForContainer`/`outerWorldContainer`/`lootTargetsForObject`/`lootTargets`; menu `BridgeMenu.onLootThis`/`onLootMenu`/`lootTargetsUnder`/`lootTargetsForItems`/`lootIcon`; walk `BridgeTask.walkTo` (over `BridgeRoute.request`/`step`); weight/time `lootWeight`/`actualWeight`/`batchWeight`/`transferTime`; filter/scan `lootFilter`/`lootItems`/`lootScan`/`lootAnyFits`/`lootQueueFits`; animation `lootAnim` (all in `tasks/BridgeTaskLootArea.lua`), `BridgeInventory.lootAnimFor`/`lootFor`; speech `lootSay`/`lootSayFull`; abort `lootAbortAct`; constants `LOOTING_ENABLED`/`LOOT_RANGE`/`LOOT_TRANSFER_WAIT`/`LOOT_ITEM_TIME`/`LOOT_BATCH_MAX`/`TRANSFER_WEIGHT_BUDGET`/`transferMode` (these stay in `client/work/BridgeTask.lua`); deposit axes: the deposit table below; fetch axes: the fetch table below. New item features call these owners; rules 1-2 own the record and containers.

Hard rules:
1. Before any item creation, transfer, deposit, fetch, equip, gift, craft, or loot feature, search `BridgeItems`, `rec.items`, `iseq`, `outfit`, `receive`, `restore`, `lootTake`, `lootDests`, `remainingCapacity`, `ISInventoryTransferAction`, `sendAddItemToContainer`, `sendAddItemsToContainer`, `sendRemoveItemFromContainer`.
2. Do not add a second item format, encoder, snapshot field, or sync command. Extend `BridgeItems` and the existing commands.
3. Do not change `BridgeItems` field order, the encode/decode format, `rec.items`, `iseq` semantics, or the `give`/`gave`/`take`/`took`/`outfit` payloads.
4. Never assume the server can push new items into her live containers. `sendAddItemsToContainer` fails when the destination container's `ContainerID` cannot resolve; the observed failure is a server `NullPointerException` in `ContainerID.set` with `AddInventoryItemToContainer send failed`. Server-side item creation must end in `rec.items` plus a client materialization.
5. Vanilla creation APIs are acceptable for world containers, the player's inventory, and detached `ItemContainer.new(...)` sinks. They are not a delivery mechanism for her inventory.
6. Capacity is owned by `BridgeTask.lootDests` and `BridgeTask.remainingCapacity` in `client/work/tasks/BridgeTaskLootArea.lua` (worn bags first, main inventory last). Do not add a parallel weight or room check.
7. Do not mirror player XP, ammo state, or equipment state into the item record. Ammunition stays under the Ammunition-Specific Hard Rules.
8. After a client-side materialization, call `Bridge.itemsChanged()` so `Bridge.saveOutfit` runs. Do not change `rec.items` without bumping `iseq`.
9. New item features must not drop items on the ground. If no destination has room, refuse with the existing full/no-room speech and stop; do not drop the item on the ground. The one frozen exception is `BridgeGunRules.openAmmoBox`'s base-game ground spill for leftover box output (`rules/guns.md`); do not copy it.
10. Invariant: an item given, looted, crafted, harvested, fetched, deposited, equipped, and restored must survive a relog and a body respawn exactly once, with no duplicate and no ground drop. Verify in SP and MP.
11. A hand prop is not one of these records. Props (`Bridge.ReadBookProp`, `Bridge.BucketProp`, `Bridge.WateringCanProp`, `Bridge.FluidProp`) are `instanceItem` visuals held in the hand and must never be written into `rec.items` or `rec.h`. The real container remains the recorded item.
12. **Job item precondition.** Any job, task, or menu action using an inventory item (reading, smoking, eating, drinking, equipping, filling, cleaning, healing, gifting, crafting, planting, etc.) must first ensure it is in her inventory or a nested container. Check `U.ownedByBody(body, item)` or `BridgeTask.smokeOwned(body, item)`. If not hers, build the target with `BridgeWorkSelect.lootTargetForContainer(item:getContainer(), { item })`; never by hand. Walk with `BridgeTask.walkTo(body, target, BridgeTask.LOOT_RANGE, true)`; transfer only at `walk == "arrived"`. Then face with `body:faceLocationF(target.x + 0.5, target.y + 0.5)`, get the destination from `BridgeTask.lootDestFor(body, item, BridgeTask.lootDests(body))`, and call `BridgeTask.lootTake(body, target, item, dest)`; Wait `BridgeTask.LOOT_TRANSFER_WAIT`, re-check ownership, then run the action. `lootTake` without the walk is a cross-map grab; `ISInventoryTransferAction` does not check distance. Never call it directly for a world container, never hardcode a destination, and never finish with "item gone" while the item is still in a container. Do not add a new transfer, walker, timer, destination selector, or loot scan (one owner; this existing transfer path).

### Existing Home Fetch System (Mandatory)

Home fetch pulls a job's missing supplies out of the player's home containers before it starts. It is `client/inventory/BridgeFetch.lua` (1,510 lines). It is the acquisition layer, not a loot, deposit, or storage system.

| Axis | Owner |
|---|---|
| Need registry | `BridgeFetch.NEEDS` — list of `{ id, matches, fluid? }`; `BridgeFetch.BY_ID` is its index, built at load |
| Presence test | `BridgeFetch.has(id)` — per-need "is it already hers" predicate |
| Home search | `homeTargets(perFloorCap, totalCap)` — home rect plus every included floor, `BridgeWorkSelect.lootTargets` per floor, dedupe by container, `buildingOk` filter, memoized for 120 s (`HOME_TARGET_TTL`) |
| Item pick | `BridgeFetch.findItem(needId)` — nearest-first by distance (`20` per floor of height); a `fluid` need scores by amount instead of distance |
| Transfer | `BridgeFetch.pull(needId)` → `pullItem(item, label, opts)`; `pullAmmo(gun, minRounds, need)` → `pullLoose(gun, want)` |
| Seeds | `seedStock(force)`, `sowWant(count)`, `sowNeed(count)`, `pullSeeds(kind, want)`, `invalidateSeedStock()` |
| Missing list | `BridgeFetch.jobMissing(kind, targets)` — the single "what does this job still need" function, gated by `jobEnabled(kind)` (each kind's `*_ENABLED == 1`) |
| Start gate | `BridgeFetch.primeJob(kind, targets)` |
| Pending handshake | `BridgeFetch.tick()` on `Events.OnTick`, driving `BridgeTask.pendingStart` |
| Availability | `BridgeFetch.available()` (`homeResources` option + home exists + `nearHome`), `BridgeFetch.availableAmmo()` (`homeAmmo` option) |

Hard rules:

1. **`NEEDS` is the only need registry.** A new supply need is one `NEEDS` row plus one `has()` branch plus the job's `jobMissing` branch, in the same change. Do not add a second supply list, a second presence map, or a second "what's missing" function.
2. **Return codes are the contract.** `pull`/`pullItem`/`pullAmmo`/`pullLoose`/`pullSeeds` return `have` (already hers), `absent` (not in the home), `requested` (MP command sent, waiting), `moved` (SP move done), `noroom` (no destination accepted it), `failed` (send or move error), `unavailable` (fetch is off or she is not near home); `pullAmmo` may also return `unsupported` when a carton's breakdown output is not an accepted round. A caller that branches on anything else is guessing.
3. **`primeJob` has exactly four outcomes.** `skip` (nothing missing), `ok` (all supplies present after the attempt), `pending` (MP request sent, supplies not yet arrived), `blocked` (no room → third return `"noroom"`; otherwise `"missing"`). A job starts only on `skip`/`ok`; `pending` hands control to `tick`; `blocked` refuses.
4. **`tick` is the only resumption path.** It re-runs `jobMissing` every `RECHECK_TICKS` (30), aborts on `BridgeTask.dangerNear` (rechecked every 6 s), times out at `PENDING_TIMEOUT` (240) and speaks `BridgeTask.speakMissing`, and calls `BridgeTask.start(on the same targets) only when the missing list is empty. Do not add a second poller, timer, or start path.
5. **SP and MP diverge in `pullItem`, deliberately.** MP queues `BridgeInventory.pending[id]` and sends the `fetchSupply` client command, returning `requested`; SP removes from the source container and adds to the destination directly, rolling back and returning `noroom` if the add fails. Do not make one path imitate the other.
6. **`available()` and `availableAmmo()` are different switches.** Fetch is off unless `homeResources` is on *and* she is `nearHome`; ammo fetch needs `homeAmmo`. A job that fetches while fetch is off must not report its supplies as missing.
7. **`jobMissing` is the preflight source of truth.** Do not re-implement the missing test inside a job; order and `primeJob`-before-`def.available` are owned by **Preflight Refusal**.
8. **Seeds are not a `NEEDS` row.** `sowSeeds` reports the literal `"seeds"`, and `primeJob` routes it to `sowWant`/`sowNeed`/`pullSeeds`; `seedStock` is cached for `SEED_STOCK_MS` (5000) over `SEED_SCAN_CONTAINERS` (60) / `SEED_SCAN_ITEMS` (800) and cleared by `invalidateSeedStock`. Do not add a seed entry to `NEEDS`.
9. **Ammo fetch is gated by its own section.** `pullAmmo`/`pullLoose`/`findAmmo`/`hasAmmoStock` and the `ammoCache` (`AMMO_CACHE_TTL` 120, `AMMO_SCAN_CAP` 240, cleared by `invalidateAmmoCache`) are frozen under **Ammunition-Specific Hard Rules** item 2. Do not change them here.
10. **Domain needs stay in their domain file.** The water and gardening needs (`waterContainer`, `cropFeed`, `cureMildew`/`cureFlies`/`cureSlugs`/`cureAphids`, `cleanerFluid`, `petrol`, `digTool`) are documented in `rules/water-gardening.md`. The medical, animal, and smoke needs are documented with their owners. This section owns the mechanism, not the per-need semantics.
11. **Fetch never drops an item.** A failed destination is `noroom` (item system rule 9).
12. **Report a fetch change with the need id, the return code path, and the SP/MP split.** A change to `NEEDS`, `has`, `jobMissing`, `primeJob`, or `tick` that does not name all four is incomplete; see Reporting item 11 for the gardening variant.

### Existing Deposit System (Mandatory)

Deposit moves carried items into marked storage. It is `client/inventory/BridgeDeposit.lua` (1,884 lines). 

| Axis | Owner |
|---|---|
| Eligibility | `BridgeDeposit.storable(item, body, homeOk)` — one predicate, see the exclusions below |
| Item list | `BridgeDeposit.storableItems(body)`, `explain(body)` (why an item was refused) |
| Areas | `targetsIn(b, cap)`, `targetsForObject(o)`, `targetsUnder(worldobjects)`, `homeTargets()` |
| Destination validity | `destUsable(t)` — not floor/body, not hers, not burning, not locked |
| Choosing a destination | `scoreDest(job, item)`, `refreshIndex(job)` — category and capacity scoring |
| Marks | `isMarked`, `toggleMark`, `seedMarks`, `clearMarks`, `markedTargets(prune)`, `markedCount`, `hasValidMarks`, `sendStoreRefs` |
| Start | `BridgeDeposit.start(destTargets, opts)`, `startHome(opts)`, `homeHere()`, `homeMarkHere()` |
| Execution | `depositItems(body, items, target)`, `update(body)`, `depositTake`, `removeDest` |
| Constants | `HOME_CAP` 240, `HOME_TARGET_TTL` 120, `AREA_CAP` 80, `VALIDATE_EVERY` 120 |

Verified behaviour:

- **`storable` excludes seven categories:** transmog-derived items; worn or equipped clothing; anything in either hand; the assigned gun; a gear-attached item (`BridgeGear.locationOf`); an item already busy; and an empty-required container that is a worn bag or not empty. It also respects `BridgeData.storePoolAllowed` and, outside the home, refuses `FUNCTIONAL_CATS` (tool/med pools).
- **A missing mark is a refusal, not a fallback.** `start` returns `unavailable` and speaks `JobNoMarked` when `home` is set and there are no resolved marks, and `JobNoStorage` when destinations exist but none fits.
- **`start` probes before starting.** It calls `refreshIndex` on a throwaway job and refuses if no item scores a destination. The real job starts only when at least one item fits.
- **MP filters destinations to those with a `ref`.** A destination without a server-side ref cannot be used in MP.

- **Marks are stored refs, not container objects.** `toggleMark` writes `BridgeData.cleanStoreRefs` on the store record and posts `sendStoreRefs`; it refuses body and floor refs and anything not at home.
- **Deposit is a task kind.** `start` (in `client/work/BridgeTask.lua`) calls `BridgeTask.start("deposit", …)`; the kind table lives in `client/work/tasks/BridgeTaskDeposit.lua`, whose `update` delegates to `BridgeDeposit.update` and stops at `finishJob`.

Hard rules:

1. **`storable` is the only eligibility filter.** Do not pre-filter in the menu, in `update`, or in `depositItems`; a post-filter makes the count disagree with the plan. This is the same rule as the work-select collector contract.
2. **Do not add a second destination scorer.** `scoreDest` tiers by category match, capacity, and distance; a new "best container" heuristic is a second system.
3. **Marks are refs with a key.** Use `BridgeInventory.destRef` and `BridgeData.storeRefKey`; do not compare containers by identity across a reload.
4. **A refused destination is marked bad for the job.** `removeDest` records it in `job.bad`; do not retry the same container in a loop.
5. **Deposit never drops.** A full destination is a refusal with speech, not a floor drop (item system rule 9).
6. **Deposit and fetch share the home zone.** Both call `BridgeHome.get()` and respect `homeResources`; do not add a second home lookup or floor list.
7. **Report a deposit change with the eligibility delta, the destination count, and the mark count.** A change to `storable`, `scoreDest`, or `targetsIn` that does not name all three is incomplete.

### Ammunition-Specific Hard Rules

Mechanics, owners, and formulas are in `rules/guns.md`; the freeze and EFZ policies below remain binding.

1. The base-game ammunition system is frozen unless the user explicitly requests a base-game ammunition change.
2. Do not touch `unpackOf`, `findAmmoBox`, `findLooseRounds`, `removeOneLooseRound`, `ammoAccept`, magazine helpers, `BridgeFetch` ammo paths, or `BridgeServer` ammo paths to add support for another mod.
3. The original exact-match path runs first, unchanged; the mod fallback runs only after it returns nil or finds nothing. Neither may alter `Base.556Box` or `Base.556Bullets`.
4. Family matching is allowed only behind an EFZ-specific descriptor flag.
5. EFZ box parsing must use a separate EFZ-only parser. It must not replace the vanilla box parser.
6. The mandatory ammo regression set is: `Base.556Box`, `Base.556Bullets`, one vanilla box for another calibre, one existing mod ammo item, one EFZ loose round, one EFZ `AB_` box.
7. If the vanilla cases fail after an EFZ change, revert the EFZ change. Do not rewrite vanilla parsing.
