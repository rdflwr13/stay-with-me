# Equipment, Gear Attachment, and Transmog Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the equipment window, hotbar gear attachment, and outfit transmog. -->

## Existing Equipment Systems (Mandatory)

Three modules, three layers. Name the layer before touching anything.

| Layer | File | Lines | Exports |
|---|---|---|---|
| Equipment UI (paper doll, slots, drag/drop) | `client/inventory/BridgeEquip.lua` | 2,182 | `BridgeEquip`, `BridgeEquipSlot`, `BridgeEquipSuperSlot`, `BridgeEquipPopup`, `BridgeEquipWindow` |
| Hotbar gear attachment (attach/detach, slots from worn items) | `client/inventory/BridgeGear.lua` | 582 | `BridgeGear` |
| Outfit transmog (visual overrides, server round-trip) | `client/inventory/BridgeTransmog.lua` | 781 | `BridgeTransmog` |

`BridgeClothing.lua` (33 lines) is a stub table; it owns nothing.

### BridgeEquip (UI layer)

`BridgeEquip` is the paper-doll window. It decides **which slot accepts which item**; it does not perform attachment itself.

| Axis | Owner |
|---|---|
| Window lifecycle | `BridgeEquip.open(playerNum)`, `toggle`, `close`, `withinRange(playerNum)`, `savePosition`/`loadPosition` |
| Window internals | `BridgeEquipWindow:createChildren`, `relayout`, `prerender`, `render`, `refreshAvatar`, `setCollapsed`/`uncollapse`, `onScale` |
| Slot geometry | `BridgeEquipSlot:new`, `render`, `onMouseDown`/`onMouseMove`/`onMouseUp`, `mousePositionToSlotIndex`, `itemAtCursor` |
| Slot acceptance | `BridgeEquipSlot:acceptItem`, `canAccept`, `arm`, `maybeStartDrag` |
| Multi-slot region | `BridgeEquipSuperSlot:refreshItems`, `gearTarget(item)`, `acceptItem`, `conflicts(item)`, `itemAtCursor`, `togglePopup` |
| Popup chooser | `BridgeEquipPopup:applyItems`, `createChildren`, `prerender`, `onMouseUpOutside` |
| Tooltip | `BridgeEquip.showTooltip`, `hideTooltip` |
| Description text | `BridgeEquipWindow:makeDesc(st)`, `liveKey(st)` |
| Scale/colourblind | `BridgeEquip.applyScale`, `scaleValue`, `subscribeScale`, `setColorblind` |

Verified behaviour:

- **A gear region delegates to `BridgeGear`.** `gearTarget(item)` returns a `BridgeGear.slotsFor` entry whose `providerId` matches a worn item in that region; `acceptItem` then calls `BridgeGear.attachSlot` (item already hers) or `BridgeGear.attachOnHerTo` (item comes from the player).
- **A gear region falls back to clothing.** When `gearTarget` is nil, `acceptItem` calls `acceptClothing(b, player, item, self.region)`.
- **A conflict is a worn-item body location.** `conflicts(item)` is true when another worn item shares the location or `getBodyLocationGroup():isExclusive` says so.
- **`install()` and `primeFurRegion()` are one-time setup**, not per-open.

### BridgeGear (attachment layer)

`BridgeGear.attached` is the in-memory map `item → { location, type, index, animset, providerId, providerName, providerType, body }`. It is the source of truth for what is attached; the engine's attached-item state is a mirror that `sync` repairs.

| Axis | Owner |
|---|---|
| Eligibility | `canAttach(item)` — not the primary weapon, not broken, has an `AttachmentType`, and is either a gun or has a `StaticModel` |
| Slot discovery | `slotsFor(b, item)` — `ISHotbarAttachDefinition` plus attachments provided by worn items; `firstSlot`, `slotStill`, `locationOf` |
| Attach | `attachSlot(b, item, slot, quiet)` — the only attach path; `attach(b, item, quiet)` is `firstSlot` + `attachSlot` |
| Attach from the player | `attachOnHerTo(player, item, slot)`, `finishAttach(id)` |
| Detach | `detach(b, item)`, `release(b, item)` |
| Repair | `sync(b)` — re-seats, clears hands-off and dropped attachments, then `clearStaleAttachment` |
| Reset | `reset(b)` |
| Menu | `menu(context, b, player, list)`, `install()` |
| Queries | `isPrimary(item)`, `isGear(b, item)` |

Verified behaviour:

- **The primary weapon is never gear.** `canAttach` and `attachSlot` both return false when `BridgeGear.isPrimary(item)` (the item is `BridgeGunfight.assignedId`).
- **Attaching takes the item out of the hands.** `attachSlot` clears `BridgeWeapon.assignedId`/`attached`, clears primary and secondary hand items, and moves the item into her inventory if it was in another container.
- **The model is the engine's.** `setOnModel` must succeed or the attach fails; then `resetModelNextFrame()` and `saveLook()`.
- **`attachTo` bypasses slot discovery but still requires a model.** It is for restoring a known location, not for a user action.
- **`sync` has three outcomes per attached item:** hands-off (weapon or primary) → drop from the map; in-hand → clear the engine attachment; otherwise → re-seat only when the item is still hers, the slot still exists, and the provider is still worn.
- **Attachment animation is the `GEAR_BUMPS` table.** `attach`/`detach` bumps come from `WeaponAttach*`/`WeaponDetach*`, chosen by the slot's `animset` (`back`, `belt left/right`, `holster left/right`). `isGearBump` is the recogniser.
- **Speech is one line per move** through `sayGear("Equip"|"Unequip", fallback)`.

### BridgeTransmog (visual layer)

Transmog is a **visual override on the item's mod data**, reconciled with the server; it is not a second item and it does not change the item's type.

| Axis | Owner |
|---|---|
| Availability | `available()` — requires the `TransmogDE` logic table |
| Classification | `isDerivedItem`, `isTransmoggable`, `isCompanionItem` |
| Identity | `keyForItem(item)`, `findItemByKey(key)`, `walk(body, visit)` — keys are `fullType#n` over `BridgeInventory.snapshot` |
| Reconcile | `rebuildNow(body)`, `rebuild(body, force)`, `sync(body, force)`, `wornSignature(body)` |
| Apply | `applyLocal(item, op, data)`, `persistOutfit(item)` |
| Server round-trip | `send(op, item, data)`, `request(op, item, data)`, `requestModData()`, `onServerCommand(module, command, args)` |
| UI | `addMenu(context, item)`, `filterPane(pane)`, `filterRecord`, `visualRecord` |
| Errors | `badMessage(why)` |

Operations are a fixed set: `transmogrify`, `hide`, `show`, `remove`, `reset`, `color`, `texture`.

Verified behaviour:

- **A derived item is not a source item.** `isDerivedItem` checks `TransmogDE.isTransmogItem`; derived items are excluded from `isCompanionItem`, from `storable`, and from `slotsFor` provider scanning.
- **The key is positional, not an ID.** `keyForItem` walks the live snapshot and returns `fullType#occurrence`; `findItemByKey` reverses it. A re-order changes the key, which is why `wornSignature` exists.
- **The client applies locally and the server is authoritative.** `applyLocal` builds a temp item through `BridgeTransmogLogic.makeTempItem`, applies to it, and copies the result back into `item:getModData().Transmog`; `send` posts `iseq`, key, op, data, and a seed, and `onServerCommand` handles the reply.
- **`persistOutfit` is MP-only and is skipped while restoring.** It returns false when `not Bridge.mp` or `BridgeInventory.restoring == true`.

### Existing Magazine System (Mandatory — No Parallel Path)

Magazines are already implemented. Extend these owners; do not add a second magazine path.

| Axis | Owner |
|---|---|
| Magazine identity | `BridgeGunRules.isMagazineType`, `findLoadedMagazine`, `findPartialMagazine`, `magazineCount` |
| Magazine rounds | `roundsOf`, `setRounds`, `loadedRoundType`, `ammoListOf`, `setAmmoList` |
| Magazine item lifecycle | `insertMagazine`, `unloadMagazine`, `makeEmptyMagazine`, `stashMagazine`, `ejectMagazine` |
| Gun round pop | `popGunRound` |
| Mag-care stage | `BridgeGunfightReload.lua`: internal `GF._.magazineCare`, `GF._.advanceMagCare`, `GF._.magCareBegin`, `GF._.magCareEnd`; local `finishMagCare`; public manual entry `BridgeGunfight.magazineCareNow` |
| Gun/mag menu | `BridgeInventory.onFill` |
| MP load/unload | `BridgeGunServer.gunLoadOne` (magId branch), `gunUnloadOne` |

Gun description, reload family, ammo acceptance, loose-round removal, and box lookup contracts are owned by `rules/guns.md`; this section owns magazine-care stage flow and its menu gate.

A magazine descriptor is `BridgeGunRules.magazineDesc(magazine)`, not `describe`. `describe` is gun-shaped — it calls gun methods (`isPiercingBullets`, `getSwingSound`) — and is not the magazine path.

Hard rules:

1. Do not add a second stage machine. A manual entry point must call the existing `magazineCare`/`advanceMagCare` stage, not re-assign `magCareStage`, `magCareStageAt`, `magCareStageTicks`, `magCareMagId`, `magCareMag`, `magCareItems`, `magCareRounds`, or `magCareUntil`.
2. Do not add a second magazine descriptor. `BridgeGunRules.describe` is gun-only and calls gun methods. Use `roundsOf`/`getMaxAmmo`/`getAmmoType`, `magazineDesc`, or the existing magazine helpers.
3. Do not add a second family resolver. Use `BridgeGunRules.familyOf` on the gun desc or the existing bump. Never call `hasTag` with a string — see **Engine API** under **Execution Order** in `rules/edit-gate.md`.
4. Do not add a second round-pop, menu path, or MP command. Extend `popGunRound`/`gunUnloadOne`/`onFill`, or add a thin wrapper that calls them.
5. Before adding any function whose name or purpose contains magazine, mag, ammo, reload, gun, or inventory, name the existing owner it extends. If there is none, stop and report.
6. Before reporting complete, grep changed files for `hasTag("`, `describe(mag`, `magFamily`, `magCareFamily`, and any new `magCareStage =` outside the existing owner.

Known violation to remove: `BridgeGunfightReload.lua` public `BridgeGunfight.magazineCareNow` re-assigns the `magCareStage` block (`magCareStage`, `magCareStageAt`, `magCareStageTicks`, `magCareMagId`, `magCareMag`, `magCareItems`, `magCareRounds`, `magCareUntil`) and then calls `GF._.magCareBegin`, instead of routing through the existing stage entry. It is the remaining parallel path; collapse it into the existing owner rather than extending it.

Facts to know before touching this path:

- `describe()` is gun-shaped and is not the magazine path; use `roundsOf` / `getMaxAmmo` / `getAmmoType` or `magazineDesc`. (The gun-only calls it reaches are `isPiercingBullets` and `getSwingSound`; a magazine does not belong on it.)
- `hasTag` takes `ItemTag`, not `String` — see **Engine API** under **Execution Order** in `rules/edit-gate.md`.
- The `onFill` menu gate runs in this order: `playerNum` must be 0, then `body()`; if `body()` is nil it delegates to `BridgeParked.onFill` and falls back to `Bridge.body`, and returns only when that is also nil. Then the item container, `getOptionFromName`, the container check (`inMain`), and only then the wear/weapon/magazine options. A parked companion is **not** an automatic early return; do not claim it is.

### Mag-care drivers and the descriptor contract

`GF._.advanceMagCare(body, gun)` and `GF._.magazineCare(body, gun, force, items)` are internal cross-file functions in `BridgeGunfightReload.lua`, not file-local in `BridgeGunfight.lua`. `advanceMagCare` has three call sites, and the second argument is the hazard.

| Driver | Passes | Runs |
|---|---|---|
| `BridgeGunfightReload.lua` `GF._.magazineCare` re-entry | its own `gun` param | care already in a stage |
| `BridgeGunfightReload.lua` `BridgeGunfight.fastForwardTick` | `magCareDesc or BridgeGunfight.gun` | fast-forward flag engaged |
| `BridgeGunfight.lua` `BridgeGunfight.tick` | `magCareDesc or BridgeGunfight.gun` | every tick while `magCareMode ~= nil` |
| `BridgeGunfight.lua` `BridgeGunfight.followTick` → `GF._.magazineCare(body, BridgeGunfight.gun, true)` | bare `gun`, safe only because that branch is guarded by `magCareMode == nil` | follow hold, automatic care only |

`advanceMagCare` uses `gun` for `removeOneLooseRound`, `findAmmoBox`, and `tonumber(gun and gun.maxAmmo)` — all three need a magazine-shaped descriptor. Automatic care leaves `magCareDesc` nil and relies on `BridgeGunfight.gun` (the assigned gun's `describe()`, non-nil by construction). Manual care sets `magCareDesc = magazineDesc(magazine)` and does not touch `BridgeGunfight.gun`, which is nil when nothing is assigned and stale when a different gun is. **Any new driver must pass `magCareDesc or BridgeGunfight.gun`; bare `gun` is a nil dereference or the wrong ammo type.** Both existing sites pass the pair — this is the invariant that keeps them correct, not a pending fix.

**The ammo-box branch is not a stage.** Magazine load has two round sources: loose rounds via `removeOneLooseRound`, and boxes via `findAmmoBox` → timed open → `openAmmoBox`. The box branch runs inline in `GF._.advanceMagCare`'s load path, immediately after `removeOneLooseRound` returns nil, tracked by two fields (`magCareBoxAt`, `magCareBoxTicks`) consumed by the same call — do not add `magCareStage = "box"`. Clear both in local `finishMagCare`, both start paths (`GF._.magazineCare`, `BridgeGunfight.magazineCareNow`), and `reset()`: a stale timer opens the next box instantly. Reuse `BridgeGunRules.openAmmoBox` (it owns stack decrement, worn-bag placement, inventory placement, and world drop) — do not write a second opener. After opening, re-read `BridgeInventoryScan.items(body)` into `magCareItems` and call `GF._.clearAmmoPresence()`; the box consumed an item and created new ones. The timer uses `U.actionElapsed`/`U.stageTicks`, so it scales with reload and game speed — never raw ticks. Box failure is terminal: `finishMagCare("ammo box failed")`, no retry loop. Standard ammo care opens boxes through a different path in `BridgeGunfightFire.lua` (`GF._.startAmmoOpen` → `GF._.ammoOpenTick` → local `finishAmmoOpen`) that owns `ammoItem` and `ammoBorrow`; **magazine care must not set `ammoItem`.** Two paths, one opener. The box stage plants `NA_OpenAmmoBox`, the round stage `NA_InsertBullets`; keep them distinct.

**Menu and entry gate move together.** `magazineCareNow` accepts load when loose rounds exist **or** `findAmmoBox ~= nil`; `BridgeInventory.onFill` disables Load Magazine only on `loose <= 0 and not box`. They match. Change one in the same commit, or the menu greys out an action the entry point accepts (or vice versa). `IGUI_NotAlone_MenuNoLooseRounds` is correct only when both sources are absent.

**The care bump survives fast-forward.** `BridgeFastForward.holdStand`'s `owned` test includes `reloadStage`, `magCareStage`, and `ammoItem`; while any is set it returns false without rewriting the bump. Do not remove `magCareStage` from that test — without it `holdStand` rewrites the bump to `Stand` and the animation desyncs from the stage.

| Symptom | Check |
|---|---|
| Manual care works at 1x, not under fast-forward | the driver's second argument (`magCareDesc or gun`) |
| Manual care throws `index nil` under fast-forward | same, plus the `gun and gun.maxAmmo` guard |
| Care stops at "no loose rounds" with boxes present | the box fallback after `removeOneLooseRound` returns nil |
| Load Magazine greyed out with boxes present | the `onFill` predicate, not the entry point |
| Box opens instantly next session | `magCareBoxAt` not cleared in `finishMagCare`/start/`reset` |
| Care bump reverts to `Stand` mid-stage | the `holdStand` `owned` test |

### Rules

1. **Name the layer first.** A UI bug is `BridgeEquip`; an attach/detach bug is `BridgeGear`; a visual-override bug is `BridgeTransmog`. Do not fix one in another.
2. **`BridgeGear.attachSlot` is the only attach path.** Do not call `setAttachedItem` directly to attach; that is `sync`'s repair job, and doing it without the map leaves `BridgeGear.attached` wrong.
3. **`BridgeGear.attached` is the source of truth.** Any code that changes engine attachment must update the map or call `sync`/`release`. A hand-written `setAttachedItem` with no map entry is the bug `sync` exists to repair.
4. **The primary weapon is never gear.** Do not add a slot path that can attach `BridgeGunfight.assignedId`.
5. **Do not add a second slot table.** `slotsFor` derives slots from `ISHotbarAttachDefinition` and the worn items' `getAttachmentsProvided`; a hardcoded slot list is a second system.
6. **Transmog is a mod-data override, not a new item.** Do not create an item, change `getFullType`, or write `rec.items` for a transmog. The operations are the fixed six.
7. **A transmog key is positional and must be re-derived.** Do not cache a key across a snapshot change; call `keyForItem` again or use `wornSignature`.
8. **`applyLocal` then `send`.** Do not send without applying locally (the UI would lag) and do not apply without sending in MP (the server would disagree).
9. **Do not touch `TransmogDE`.** It is the external logic owner; call it and handle failure, do not fork it.
10. **Do not add a second equipment window.** Extend `BridgeEquipWindow`; `BridgeEquip.open`/`toggle` are the only entry points.
11. **Gear speech and bumps are data.** A new slot animation is a `GEAR_BUMPS` entry, not a new play path.
12. **Verify with the map, not the model alone.** A gear claim is proven by `BridgeGear.attached[item]`, the engine `getAttachedItem(location)`, and a `getAttachedSlotType` read; a transmog claim is proven by `item:getModData().Transmog` on both sides.
