# Jobs, Job Kinds, Pending/Result, and Job Simulation

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of BridgeTask kinds and their file map, pending/result symmetry, client actor proximity, and integrated job simulation. -->

## Job kinds

- **New job kind.** The `BridgeTask.kinds.<kind>` table goes in a **new file** `client/work/tasks/BridgeTask<Kind>.lua`, opened with `local T = BridgeTask` plus `local <name> = T.<name>` aliases for every core local it uses (`T.K`, `T.U`, `T.S`, `T.ensureInMain`, `T.holdFillItem`). The loader discovers the folder automatically: `LuaManager.searchFolders` recurses into subdirectories, so **there is no registration list to update**. Core stays in `BridgeTask.lua`: `walkTo`, `start`, `finish`, `progress`, the kind state fields, and its enabled/range/time constants.
- **Kind to file.** The file name is the kind name capitalised **only sometimes**; look it up here rather than guessing. Task files (`client/work/tasks/`): `brushTeeth`, `chopTree`, `cleanUp`, `clearPlants`, `cook`, `deposit`, `eat`, `emptyFluid`, `exercise`, `fillWater`, `lootArea`, `moveCorpses`, `pryDoor`, `smashWindow`, `smoke`, `washSink` → `BridgeTask<Kind>`; `openDoors`/`closeDoors`/`openWindows`/`closeWindows`/`openCurtains`/`closeCurtains`/`lightsOn`/`lightsOff` → `BridgeTaskOpenings`; `sit`/`read`/`lay`/`gift`/`roam` → `BridgeTaskSeat`; `shower`/`bath` → `BridgeTaskShowerBath`; `tendAnimals`/`animalCare` → `BridgeTaskHutch`; `fillTroughs` → `BridgeTaskTroughs`; `tendCrops`/`waterPlants`/`sowSeeds`/`digFurrows`/`harvestCrops`/`fertilizePlants` → `shared/work/BridgeGardening.lua`; `anim` → `client/social/BridgeZAnim.lua`; `climbLadder` → `client/world/BridgeLadder.lua`; `petAnimals` → `BridgeAnimalCare`. `BridgeTaskFeedPlants.lua` is a **helper** for the feed step (`feedApply`/`feedCommit`), not a kind; `feedPlants` registers nothing. `BridgeTaskHutch` and `BridgeTaskTroughs` also add their menu entries from `BridgeMenu`. `moveCorpses` lives in `BridgeTaskMoveCorpses.lua`: helpers `corpseBend` and `corpseDropLocal` are file-locals, `BridgeTask.corpseToServer` is exported, and `placeCarry`, `dropHere`, and `leave` are `kinds.moveCorpses` methods.
- **Before adding or extending a `BridgeTask.kind`, cover every surface:** `BridgeTask.kinds.<kind>` (available, missing, update, leave); `BridgeWorkSelect.kinds.<kind>` (collect, start); menu entry and handler; `BridgeFetch.jobEnabled`/`jobMissing`/`primeJob`; `BridgeTask.start` reset/filter/speech; `BridgeTask.finish` speech/reset; `BridgeTask.progress` branches; every server result handler; fast-forward lists; every `kind ==`/`kind ~=` branch. Search `kind ==`, `kind ~=`, `kinds.`, `Result`, `pending`, and `fast-forward`. A result handler that rejects the new kind is a failed implementation, not a follow-up bug.

## Pending and Result Symmetry (Mandatory)

- Every command that sets a pending state (`petPending`, `hutchPending`, `pendingStart`, or equivalent) must have a handler whose guard accepts the actual job kind and clears the pending state.
- A pending timeout must never be the first feedback for a normal path. If a 20-second timeout fires, the request and result pair is broken; do not treat the timeout as a reach failure.
- Failure speech must name the actual branch: pending timeout, result failure, missing tool, or unreachable path.
- A loop report requires counting request and result pairs per target before changing logic.

## Client Actor Proximity (Multiplayer)

- Server reach checks for companion actions must use the client-supplied actor position with a player-position cap, not the server-side body position.
- The server body can lag several tiles behind the client. A 6-tile server check can reject a valid action while the client is next to the target.
- Apply the same rule to animal, hutch, trough, and any interactive object command.
- The client position is data, not authority: cap it by the player position and keep the existing owner and id checks.

## Integrated Job Simulation (Mandatory)

- Component harnesses are not acceptance. Simulate the real job kind end-to-end: start the real kind, run at least two units or targets, deliver the real server result shape, clear pending, advance unit count, land the item or fluid, complete progress, and finish.
- Deliver a duplicate or late result and verify it is ignored.
- A test that only calls a result handler or only calls a dispatcher does not prove the job works.
- A job that can be started from a container must be tested from a container: the item is fetched, the transfer completes, and the action phase runs only after the item is hers. Audit the other item-consuming jobs (read, smoke, eat, drink, equip, fill, clean, heal, gift, craft, plant).

## Job tests

- For a multi-action job (`tendCrops`, gardening, cleaning), remove one supply and confirm the job still performs the other available actions instead of refusing; a whole-job refusal fails.
- For `digFurrows`, run with the tool in the home inventory and confirm `primeJob` fetches it; a preflight that rejects before the fetch fails.
- For a gardening collector change, compare old and new coverage: plants, squares, caps, and filters; fewer plants or squares is a scope regression.

## Preflight Refusal (Mandatory)

- A job must check required tools, containers, and target readiness before it starts and before it walks.
- Never walk to a target and then refuse it. That is a failed preflight, not a valid refusal.
- Menu readiness, job preflight, and in-job validity must use one shared predicate on the same container and the same amount.
- Missing-tool, not-ready, and no-room refusals each speak their own line once per job.
- Preflight order is fixed: ability first, then supplies in inventory, then the home fetch, then perform or reject.
- A preflight asks "can any action be performed with the supplies available or fetchable?", not "is this one specific supply present?" If any action is possible, start and do it; reject only when no action is possible.
- Never reject a whole multi-action job because one supply is missing. If it can water, cure, weed, harvest, or feed with another valid supply, do those and skip only the unavailable action.
- `def.available` is a supply check for several kinds (dig tool, sow seeds, water container, feed). Do not move `primeJob` after `def.available` unless the kind's `available` is proven independent of a fetchable supply. For `digFurrows`, the tool must be fetched before the tool check can reject.
- **Capacity is a preflight refusal.** A fill whose container has no room refuses before the start speech and before the walk, speaks the capacity line, and never skips the item and finishes with the done line.
- The context-menu option greys out with a capacity tooltip when the same predicate fails.

