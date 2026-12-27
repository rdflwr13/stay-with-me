# Stay With Me: Unguarded Type-Specific and Nil API Call Audit (READ-ONLY)

## ROLE
You are auditing Stay With Me for calls that can throw `Object tried to call nil` at runtime: type-specific methods called on objects whose actual type is not guaranteed, optional compat methods called without a presence check, and methods called on receivers that can be nil. You do not edit, create, delete, rename, or format any file. You do not implement guards. You produce a complete call-site inventory, a type/method map, per-site verdicts, and recommended guard patterns.

The previous approach fixed one crash at a time and kept rediscovering the same pattern. This audit starts from every receiver type and every type-specific method the mod calls, then decides which sites need a guard, which need a preflight check, and which must stay unguarded.

## MOD ROOT
`C:\Users\Michael\Zomboid\Workshop\stay-with-me\Contents\mods\Bridge\common\media\lua`

Read all Lua under `client/`, `shared/`, and `server/`.

## OWNERS UNDER AUDIT (not scope boundaries)
- `shared/BridgeItems.lua`: `record`, `make`, `apply`, `encode`, `decode`, `get`, `set`, `store`, `text`, `signature`.
- `client/inventory/BridgeInventory.lua`: `restore`, `receive`, `snapshot`, `onFill`, `giftOption`, `readOnHer`, `stopReading`, `isGun`, `isMelee`, `splitOne`, `inBody`.
- `client/social/BridgeSocial.lua`: `receivePool`, `giftPreview`, `giftPool`, `gift`, `received`, `maleReceive`, `maleGift`, `itemTypeName`, `itemCat`, `itemIsTypeFlag`, `mcall`.
- `client/social/BridgeGiftTooltip.lua`: `previewFor`, `appendGift`, `appendRead`, `DoTooltip`, `valueBase`, `valueText`.
- `client/ui/BridgeSkills.lua`: `bookInfo`, `readInfo`, `categoryOf`, `litInfo`, `readKey`, `isShort`, `eligibleBooks`, `readCommand`, `flush`.
- `client/work/BridgeTask.lua`: `kinds.read`, `readInfoOf`, `readStartReading`, `readHasBook`, `readBegin`, `readFindChair`, `readSpanHours`, `readApplyMult`, `readWriteProgress`, `readSayLine`, `kinds.fillWater`, `kinds.emptyFluid`, `kinds.waterPlants`, `kinds.moveCorpses`, `kinds.lootTake`.
- `client/work/BridgeWash.lua`, `BridgeShower.lua`, `BridgeBath.lua`: water/fluid container and world-object calls.
- `client/movement/BridgeMove.lua`, `BridgeDrive.lua`, `BridgeCar.lua`: body, vehicle, square, and cross/climb calls.
- `client/combat/`: `BridgeFight`, `BridgeGunfight`, `BridgeGun`, `BridgeAim`, `BridgeWeapon`, `BridgeCallout`.
- `client/world/`: `BridgeTorch`, `BridgeAnimalsClient`, `BridgeHome`, `BridgeScan`, `BridgeZS`, `BridgeRemnant`.
- `client/ui/`: `BridgeOrder`, `BridgeRadial`, `BridgeNews`, `BridgeHome`, `BridgeWorkSelect`, `BridgeEquip`, `BridgeGear`.
- `client/BridgeMain.lua`: `dressBody`, `wearSaved`, `spawnZombie`, `ensurePresent`, `onTick`, `speechOverlayDraw`, `screenPoint`, `view3D`, `saveOutfit`.
- `client/compat/` and `shared/`: every compat path that reads another mod's items or objects.
- `server/BridgeServer.lua`, `BridgeTorchServer.lua`, `BridgeAnimalsServer.lua`, `BridgeCompat.lua`.

If a receiver type or a type-specific method used by the mod is missing from the inventory, the audit is incomplete.

## SCOPE
This is a mod-wide audit of calls that can hit nil. It must find:

- every call to a method that is not on the receiver's base type
- every call to an optional or compat method that may not exist on this build or another mod's object
- every call on a receiver that can be nil (item, body, square, vehicle, container, world object, fluid container, weapon, corpse, animal, hutch, trough)
- every `pcall(function() ... end)` that wraps a single method call and is being used as a guard
- every existing `type(x.method) == "function"` / `x.method ~= nil` guard, and whether it actually covers the call
- every path that handles arbitrary items or objects: restore/apply, tooltips, context menus, receive pools, gift preview, inventory scans, world-object interactions, cross-mod compat

Do not start from the two recent crashes. Use them as examples, not as the boundary.

## OBJECTIVE
Answer these questions with code evidence:

1. Which receiver types does the mod call methods on, and which methods are base vs type-specific?
2. Which call sites use a type-specific method on a receiver whose type is not guaranteed?
3. Which call sites can receive nil, and is the receiver checked?
4. Which calls are wrapped in `pcall` and therefore still log on failure?
5. Which paths handle arbitrary items/objects and are the highest-risk boundaries?
6. Which sites are already correctly guarded, and does the guard cover the call?
7. Which sites must NOT be guarded because the failure is a real bug that should surface?
8. What is the exact guard or preflight check for each unsafe site, and what should happen when it fails?
9. Which optional/compat methods should be feature-detected once and cached, not checked per call?
10. What is the single prioritized fix list that removes the crash class without masking real errors?

## NON-NEGOTIABLES
- Read-only. No edits, fixes, refactors, new modules, new instrumentation, or formatting.
- No claim without a file + function + anchor snippet. Line numbers optional and as observed.
- Label every statement PROVEN, INFERRED, or UNKNOWN.
- A hypothesis is not a finding. Verify or mark UNKNOWN.
- Do not accept this prompt's examples as the scope boundary.
- Do not recommend wrapping a call in `pcall` as the fix. Kahlua logs the error even when `pcall` catches it.
- Do not recommend guarding a base-type method that every receiver of that type has.
- Do not recommend silently skipping work that must happen. Recommend a specific preflight check or a loud, named failure instead.
- Do not recommend guarding a call that is already behind a correct presence/type check.
- Do not propose a second helper, wrapper module, or scheduler. Use the existing owners.
- Do not report debug-only or selftest paths as runtime risks.
- Do not invent a method's existence. If you cannot prove the method is on the receiver type, mark it UNKNOWN and name the probe.

## DEFINITIONS
| Term | Meaning |
|---|---|
| Base method | Exists on the receiver's base class for every instance (e.g., `getFullType`, `getName`, `getType`, `getContainer` on `InventoryItem`). |
| Type-specific method | Exists only on a subclass or a specific object kind (e.g., `getAllWeaponParts` on `HandWeapon`, `getSkillTrained` on skill books, `getWater` on `IsoFeedingTrough`). |
| Optional/compat method | Exists only on some builds or when another mod is loaded (e.g., `setRecordedMediaIndexInteger`, `isTallHoppable`). |
| Nil receiver | The object itself can be nil (item not found, square empty, container missing, body gone). |
| Guard | A presence check (`x.method ~= nil`, `type(x.method) == "function"`) or a type preflight (`x:getType() == "Weapon"`). |
| Preflight | A check before the call that refuses the action with a named reason instead of skipping silently. |
| Feature-detect | Check once whether an optional method exists, cache the boolean, and branch on it. |
| Arbitrary-item path | A path that receives any item or object: restore/apply, tooltip, context menu, receive pool, gift preview, inventory scan. |

## PHASE 0 — NORMALIZE THE ENVIRONMENT
Record before the audit:
- Game build and whether ZombieBuddy/Viewpoint/other Java mods are loaded.
- SP or MP.
- Loaded item/weapon/NPC/vehicle/map mods and whether they add item classes or methods.
- Which item types are in play: vanilla weapons, Marz guns, EFZ ammo, modded clothing, modded literature, modded containers.
- The two known crashes and their exact frames, as reference examples only.
- Whether `BridgeLog.on()` or verbose tracing was active.

## PHASE 1 — TYPE / METHOD MAP (mandatory, before call sites)
Produce a table of every receiver type the mod calls methods on:

| Receiver type | Base methods used | Type-specific methods used | Optional/compat methods used | Evidence |
|---|---|---|---|---|

At minimum cover: `InventoryItem`, `HandWeapon`, `WeaponPart`, `ItemContainer`, `IsoGameCharacter`, `IsoPlayer`, `IsoZombie`, `IsoGridSquare`, `IsoObject`, `IsoDeadBody`, `Vehicle`, `IsoFeedingTrough`, `FluidContainer`, `IsoLightSource`, `IsoAnimal`, and any modded item class the compat paths touch.

For each method, state whether it is base, type-specific, or optional, and cite where the mod calls it.

## PHASE 2 — CALL-SITE INVENTORY
Search the whole mod and produce:

| Call site | File/function | Receiver | Method | Receiver type guaranteed? | Nil receiver possible? | Current guard | Inside pcall? | Path class | Verdict |
|---|---|---|---|---|---|---|---|---|---|

Path classes: RESTORE, TOOLTIP, MENU, RECEIVE, GIFT, INVENTORY-SCAN, WORLD-OBJECT, COMBAT, MOVEMENT, TASK, COMPAT, UI.

At minimum search for these method names (and any others the type map surfaces):
`getSkillTrained`, `getLvlSkillTrained`, `getMaxLevelTrained`, `getNumberOfPages`, `getAlreadyReadPages`, `getAllWeaponParts`, `clearAllWeaponParts`, `attachWeaponPart`, `detachWeaponPart`, `setRecordedMediaIndexInteger`, `getRecordedMediaIndexInteger`, `isTallHoppable`, `isClimbing`, `getActionStateName`, `getFluidContainer`, `getWater`, `getMaxWater`, `addWater`, `getPrimaryFluid`, `getAmount`, `getFreeCapacity`, `adjustAmount`, `isWaterSource`, `canStoreWater`, `getSkillTrained`, `getStaticModel`, `getWeaponSprite`, `setWeaponSprite`, `setPrimaryHandItem`, `resetModelNextFrame`, `getInventory`, `getItems`, `getContainer`, `getSquare`, `getVehicle`, `getCurrentSquare`, `getObjects`, `getModData`, `getFullType`, `getDisplayCategory`, `getCategory`, `getType`.

Do not proceed until every call site is listed.

## PHASE 3 — CLASSIFY EVERY CALL SITE
Produce:

| Call site | Receiver | Method class | Receiver type certain? | Nil possible? | Correct outcome on mismatch | Verdict |
|---|---|---|---|---|---|---|

Verdicts:
- SAFE-BASE: base method, receiver guaranteed, no guard needed.
- SAFE-GUARDED: already behind a correct presence/type check.
- NEEDS-GUARD: type-specific method on an uncertain receiver; skip the branch when absent.
- NEEDS-PREFLIGHT: the call must happen; refuse the action with a named reason before the call.
- NEEDS-NIL-CHECK: receiver can be nil; check it before the call.
- OPTIONAL-COMPAT: feature-detect once and cache.
- REAL-BUG: the call should always succeed; a missing method is a defect to surface, not to hide.
- UNKNOWN: method existence not proven; name the probe.

## PHASE 4 — GUARD RECOMMENDATION
For every NEEDS-GUARD, NEEDS-PREFLIGHT, NEEDS-NIL-CHECK, and OPTIONAL-COMPAT site answer:
1. What is the exact guard (`x.method ~= nil`, `type(x.method) == "function"`, `x:getType() == "Weapon"`, `x ~= nil`)?
2. What happens when the guard fails: skip, fall back, or refuse with a named reason?
3. Is the guard per call or cached once?
4. Does the guard change behaviour for the passing case? It must not.
5. Is the receiver's type actually knowable at this point, or is a type preflight needed?
6. Does the call sit in a loop or per-frame path? If so, is the guard cheap enough?

## PHASE 5 — OVER-GUARD CHECK
List every site that must NOT be guarded:
- base methods on guaranteed receivers
- calls already behind a correct guard
- calls whose failure is a real bug that should surface
- calls where a silent skip would drop required work (restore, attach, write, transfer)

For each, state why guarding would hide a real failure or drop work.

## PHASE 6 — ARBITRARY-ITEM BOUNDARY AUDIT
For each arbitrary-item path, list every type-specific call and whether the path can receive a type that lacks it:
- `BridgeItems.apply` / `make` (restore)
- `BridgeInventory.onFill` / `giftOption`
- `BridgeSocial.receivePool` / `giftPreview` / `received`
- `BridgeSkills.bookInfo` / `readInfo` / `categoryOf` / `litInfo`
- `BridgeGiftTooltip.appendRead` / `appendGift`
- `BridgeTask.kinds.read` / `kinds.fillWater` / `kinds.waterPlants`
- `BridgeWash` / `BridgeShower` / `BridgeBath` world-object paths
- any compat path that reads another mod's items

## PHASE 7 — DELIVERABLES
1. Findings table (CRITICAL/HIGH/MODERATE only).
2. Type/method map.
3. Call-site inventory.
4. Classification table.
5. Guard recommendation table.
6. Over-guard list.
7. Arbitrary-item boundary table.
8. Prioritized fix list (descriptions only, no code).
9. Verification criteria per finding.
10. Instrumentation gaps and probes.
11. Final verdict and "do not guard" list.

## FINDINGS SCHEMA
| ID | Severity | Area | Finding | File/function | Receiver | Method | Why unsafe | Current guard | Recommended guard | Fallback | Evidence | Confidence |
|---|---|---|---|---|---|---|---|---|---|---|---|---|

Finding IDs: `PZ-GUARD-001` onward, stable.

Severity:
- CRITICAL: unguarded type-specific call on an arbitrary-item path that runs per spawn/restore/tooltip/menu and will hit a non-matching type.
- HIGH: unguarded type-specific call on a path that handles multiple types or cross-mod items.
- MODERATE: unguarded optional/compat method or a nil-receiver risk at low frequency.
- Omit LOW.

## ANTI-PATTERN SEARCH LIST
Report hits and counts for:
- `pcall(function()` wrapping a single method call
- `item:`, `obj:`, `body:`, `sq:`, `veh:`, `cont:`, `weapon:`, `corpse:` followed by a method not on the base type
- `type(x.method) == "function"` and `x.method ~= nil` (existing guards; confirm they cover the call)
- `x == nil` / `x ~= nil` on receivers
- `getSkillTrained`, `getAllWeaponParts`, `clearAllWeaponParts`, `attachWeaponPart`, `detachWeaponPart`
- `setRecordedMediaIndexInteger`, `isTallHoppable`, `isClimbing`, `getActionStateName`
- `getFluidContainer`, `getWater`, `getMaxWater`, `addWater`, `getPrimaryFluid`
- `getInventory`, `getItems`, `getContainer`, `getSquare`, `getVehicle`, `getCurrentSquare`, `getObjects`
- `getModData`, `getFullType`, `getDisplayCategory`, `getCategory`, `getType`
- `getStaticModel`, `getWeaponSprite`, `setWeaponSprite`, `setPrimaryHandItem`, `resetModelNextFrame`
- `instanceItem(`, `InventoryItemFactory.CreateItem`
- `BridgeGunRules.moduleOf`, `BridgeWeapon.isMelee`, `BridgeInventory.isGun`

## EVIDENCE RULES
For every finding:
- File + function + anchor snippet.
- Receiver and why its type can differ from the method's owner.
- Whether the receiver can be nil.
- The current guard, or "no guard found".
- Why `pcall` does not prevent the log.
- The recommended guard and the fallback behaviour.
- Whether the call is in a loop or per-frame path.
- Confidence: high/medium/low.

## FINAL CHECKS
- Every PROVEN item cites code.
- Every UNKNOWN states the exact missing fact and the probe.
- Every NEEDS-GUARD names the guard and the fallback.
- Every NEEDS-PREFLIGHT names the refusal reason.
- Every "do not guard" names why guarding would hide a real failure.
- No `pcall`-as-guard recommendation exists.
- No edits were made.
- No new module, wrapper, or scheduler was proposed.

## ACCEPTANCE CRITERIA
1. Every receiver type the mod calls methods on is in the type/method map.
2. Every type-specific and optional method call is inventoried.
3. Every call site has a verdict.
4. Every NEEDS-GUARD site has an exact guard and fallback.
5. Every NEEDS-PREFLIGHT site has a named refusal.
6. Every "do not guard" site is justified.
7. No base method is recommended for guarding.
8. No `pcall`-as-guard recommendation exists.
9. The deliverable is one prioritized fix list, not a list of isolated patches.
10. The two known crashes are explained by the same pattern and appear in the findings.

## APPENDIX A — KAHLUA / PROJECT ZOMBOID SPECIFICS (verify, do not assume)
1. `pcall` catches the error but Kahlua still logs `Object tried to call nil` with a stack trace. A guard must prevent the call.
2. `type(obj.method)` returns `"function"` for an exposed Java method and `"nil"` when absent. `obj.method ~= nil` is equivalent for this purpose.
3. Lua has no `instanceof`. Use `getType()`, `getCategory()`, `getFullType()`, or a known method presence to infer the actual type.
4. A method on a subclass (e.g., `HandWeapon`) is not guaranteed on a base-typed reference (e.g., `InventoryItem`) until the object is proven to be that subclass.
5. Optional/compat methods may exist on one build or mod and not another. Feature-detect once and cache.
6. `instanceItem` can return an item of a type that does not match the saved `fullType` prefix.
7. `getFullType()` prefix matching (e.g., `"MarzGuns."`) does not prove the item is a weapon.
8. A method that returns a Java collection can still be nil; check the return before calling `:size()`.
9. `getModData()` can return nil on some objects; check before indexing.
10. World objects (trough, barrel, vehicle tank) expose different water methods; do not assume `getFluidContainer` on all of them.

## APPENDIX B — GUARD DECISION RULES
1. Guard a type-specific method on an uncertain receiver; do not guard a base method on a guaranteed receiver.
2. Use a presence check (`x.method ~= nil`) or a type preflight (`x:getType() == "Weapon"`), not `pcall`.
3. If the work must happen, use a preflight refusal with a named reason; do not skip silently.
4. If the method is optional/compat, feature-detect once and cache the boolean.
5. If the receiver can be nil, check it before the call.
6. If the call is already behind a correct guard, report it as SAFE-GUARDED and move on.
7. If the failure is a real bug, report it as REAL-BUG; do not hide it with a guard.
8. Keep one guard per site; do not add a second helper or wrapper.
9. Do not change behaviour for the passing case.
10. The final deliverable is a single ordered fix list with exact guards and fallbacks, plus a "do not guard" list.

Deliver the audit and the fix recommendations only. No code, no edits, no fixes.
