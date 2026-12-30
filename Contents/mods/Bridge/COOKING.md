# Companion Cooking

Stay With Me can cook food for the player at a nearby heat source. The system is attended: she stays at the appliance, watches the engine's cooking state, and turns it off herself when done. There is no autonomy or chore scheduling for cooking and no work-select drag-box kind.

## How to tell her to cook

- **Inventory menu:** on a single food item (or unopened can) open the companion submenu and choose **Cook** or **Reheat**. The option is disabled with a reason tooltip when the item is refused (`BridgeTask.cookRefusal`) or while she is busy (`IGUI_NotAlone_Say_Busy`). Clicking calls `BridgeInventory.cookOnHer`; if the item is in a lootable container she fetches it first through a quiet `lootArea` and then starts `cook` via `BridgeTask.nextJob`.
- **Commands:** `cook` picks the first acceptable item with her (raw cookable, then cold cooked, then openable can) and `cook <Type>` names an item type, both through `BridgeOrders.cook`.
- **Item already on an appliance:** if the item is sitting in an `IsoStove`, `IsoBarbecue`, or `IsoFireplace` container and no task is active, `cookOnHer` passes `opts.appliance` to the job. `cookUpdatePrepare` pre-binds `cook.source` and jumps to `walk`, so the job resumes in place instead of looting the item out and putting it back.

## Heat sources

`BridgeTask.cookSources` scans up to `BridgeTask.COOK_SCAN_RADIUS` (12) tiles on her floor and building, in priority order:

1. Powered `IsoStove` with a stove container (`200` max temperature).
2. Powered microwave `IsoStove` (`100` max temperature, timer `3600`), refused when its container holds a metal item (`getMetalValue() > 0` or `ItemTag.HAS_METAL`) or when the food is `isBadInMicrowave` and a regular stove is available.
3. `IsoBarbecue` or `IsoFireplace` with fuel or a fuel item/tank, lit directly or ignited with a starter (`ItemTag.START_FIRE`, `Lighter`, `Matches`) plus tinder (`ISCampingMenu.isValidTinder`) or petrol (`ISCampingMenu.isPetrol`). Kindling is not used.

Preflight failures speak `CookNoHeat`, `CookNoPower`, `CookNoFuel`, or `CookNoStarter` before any walk. The cooking job's single state machine lives in `BridgeTaskCook.lua` with phases `prepare`, `fetch`, `open_anim`, `opener`, `source`, `walk`, `ignite`, `place`, `cook`, and `take`; `leave` turns off the appliance and returns the item on cancel.

## Cooking behavior

- **Raw cooking:** waits for `item:isCooked()` while at the appliance; handles `replaceOnCooked` by re-binding to the replacement item found in the container.
- **Reheat:** cooked cookable items below heat `1.4` (`BridgeTask.COOK_REHEAT_HEAT`) stop once heat reaches `1.4` and the item is still cooked.
- **Frozen items:** waits for `item:isFrozen()` to clear before expecting cooking progress.
- **Burn guard:** `isBurnt()` stops the job with `CookBurnt`; the appliance is turned off and the item returned.
- **Timeout:** `max(60, (minutesToCook or 10) * 2 + 5)` game minutes, scaled by `BridgeTask.ffMult()`, ends with `CookTimeout`.
- **Cleanup:** `take` turns the appliance off first, moves the item to her inventory, increments `doneCount`, and awards Cooking XP.

## Can opening and animation

Can opening uses only a `canopener`-tag item (`Base.TinOpener`) in her inventory or a home container, and never a knife or sharpened stone. `BridgeCooking.openCan` drives the vanilla `CraftRecipeData` pipeline for `OpenCannedFood`, `OpenCannedFood2`, `OpenWaterRationCan`, `OpenUnlabeledCan`, and `OpenDentedUnlabeledCan` without `CraftRecipeData.perform` (no `(IsoPlayer)` craft-history cast). Opened outputs that are not cookable finish the job immediately with `doneCount+1` and 3 Cooking XP; otherwise the opened item continues to the heat source. On a dedicated server (`Bridge.mp`) the two recipes whose `OnCreate` casts to `IsoPlayer` (`OpenUnlabeledCan`, `OpenDentedUnlabeledCan`) are refused with `CookCantOpen`; singleplayer supports all five.

Before the actual open, the `open_anim` phase plays the `NA_OpenTinCan` bump (`Contents/mods/Bridge/common/media/AnimSets/zombie/bumped/na_opentincan.xml`, clip `Bob_IdleOpenCan`, non-looped, holds for `BridgeTask.COOK_OPEN_TICKS = 80` scaled by `ffMult()`) and plays the vanilla `OpenCannedFoodWithCanOpener` sound through `BridgeSound.sfx`. `leave` clears the bump and stops the sound by name.

## Dialog

- Start: `CookStart` acknowledgement.
- During cooking: `BridgeMoments` lines — `EvCooking` once the item is on the heat, `EvThawing` once when waiting for a frozen item, and `EvCookingWork` throttled by `BridgeTask.COOK_WORK_SAY_COOLDOWN` (25 s) with `BridgeTask.COOK_WORK_SAY_CHANCE` (30% checked each second).
- Done: `CookDone`/`CookDone2`/`CookDone3` via `Bridge.speakPick`, or `CookOpened` for an opened-can-only result.
- Failures: `CookBurnt`, `CookTimeout`, `CookNoHeat`, `CookNoPower`, `CookNoFuel`, `CookNoStarter`, `CookNoCanOpener`, `CookCantOpen`, `CookNoPath`, `CookNotFood`, `CookNotNeeded`.

## Cooking skill

`Cooking` is in `BridgeData.SKILL_KEYS`. XP is awarded once per completed item through `BridgeSkills.add("Cooking", xp, "cook")`: raw cook `10`, reheat `1`, can open `3` (`BridgeCooking.XP_*` constants). `BridgeSkills.applyEnginePerks(explicitBody)` mirrors every tracked skill level onto her body with `setPerkLevelDebug` (never the player) and is called from `BridgeSkills.applyCarry` (spawn/refresh hook and `skills` command) and after a level change in `BridgeSkills.add`.

## Multiplayer

In `Bridge.mp` every mutation (`heat`, `off`, `place`, `take`, `openCan`) is sent to `BridgeServer.Commands.cook` in `server/world/BridgeWorldServer.lua` using `BridgeServer.companionAtRelaxed`; the server applies the action on the server objects and replies with `cookResult`. `BridgeTask.cookResult` (called from `BridgeClaim.lua`) ignores duplicate or late ids and rejects the job after a 20 s pending timeout. Real MP round-trip behavior is not exercised by the harness and remains unverified.

## Files

- `shared/work/BridgeCooking.lua` — shared can-opening, heat/ignition application, place/take, object kind, inventory change signal.
- `client/work/tasks/BridgeTaskCook.lua` — `BridgeTask.kinds.cook`, state machine, source scan, dialog, animation and sound, result handler.
- `client/work/BridgeTask.lua` — cook reset, preflight target refusal, start/finish speech, watchdog exemption.
- `client/inventory/BridgeInventory.lua` — `Cook`/`Reheat` menu option and `cookOnHer`.
- `client/misc/BridgeOrders.lua` — `cook [Type]` order.
- `client/ui/BridgeSkills.lua` — `applyEnginePerks` and Cooking level-up mirroring.
- `client/core/BridgeFastForward.lua` — `cook` in `FF_KINDS`.
- `server/world/BridgeWorldServer.lua`, `client/world/BridgeClaim.lua` — MP `cook` command and `cookResult` dispatch.
- `common/media/AnimSets/zombie/bumped/na_opentincan.xml` — can-opening bump node.
- `shared/Translate/EN/IG_UI.json` — menu labels and Say/Soc lines.

## Harness

`bash dev/run-debug-client.sh --cooktrial` runs `BridgeCookTrial.lua` (starts at `5721,5722,0`, multiplier 20 for fast-forward). It stages a powered indoor square, strips nearby map appliances, and runs `menu`, `busy_menu`, `in_stove`, `detect`, `nopower`, `raw_cook`, `reheat`, `frozen`, `burn`, `bbq`, `fireplace`, `bbq_nofuel`, `microwave`, `microwave_metal`, `canopen`, `can_noopener`, `skill_mirror`, `cancel_cleanup`, and `mp_result_sim`, printing `BRIDGE_COOK CHECK` and `BRIDGE_COOK RESULT` lines.
