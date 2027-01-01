# Area Selection and Work Select Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the area-selection layer: the drag box, the collector contract, the kind table, and the Work menu tree. -->

## Existing Area Selection System (Mandatory)

Area selection is already implemented and is the single entry point for every area job. It is `client/work/BridgeWorkSelect.lua`. Every area job's targets come from one collector, called through one kind table.

| Axis | Owner |
|---|---|
| Selection UI and box | `UI` (`ISPanelJoypad`), `UI:new`, `UI:bounds`, `UI:prerender`, `UI:confirmSelection`, `UI:cancelSelection` |
| Entry point | `BridgeWorkSelect.begin(playerObj, kind)` — `BridgeWorkSelect.kindAllowed(kind)` per-kind `*_ENABLED` gate, then `UI:new` |
| Automatic local entry | `BridgeWorkSelect.AUTO_KINDS` (kind → box side: cleanUp/clearPlants/moveCorpses/openings/lights 5, chopTree 3), `BridgeWorkSelect.startHere(kind)` — player-centered square (`BridgeData.owner():getCurrentSquare()`), `def.collect(rect)` only (no post-filter, no nearest-N), `noneSay`/`JobTooBig`/`NoCorpsePile`/`NotAvailable`/`Busy` gate speech, `def.destination` corpse-spot destination; refuses `"busy"` without touching an open drag-box UI; disabled when `BridgeTask == nil`/`ENABLED ~= 1` or `kindAllowed` false |
| Shared launch tail | `BridgeWorkSelect.launch(kind, targets, dest)` — door preflight for `openDoors`/`closeDoors` (`JobDoorLocked`/`JobDoorBarricaded`/`def.noneSay`), `BridgeCar` inside + `startDoorTask`, `def.start` when present, otherwise `BridgeTask.start(kind, targets, dest)`; used by `UI:start` and `startHere` (caller sorts first) |
| Kind table | `BridgeWorkSelect.kinds` — `collect`, `start`, `max`, `maxSide`, `min`, `noneSay`, `destination` |
| Count and validity | `UI:countTargets` (per-box cache), `UI:valid`, `UI:quickValid`, `UI:start` |
| Collectors | `treesIn`, `plantsIn`, `stainsIn`, `lootTargets`, `corpsesIn`, `hutchesIn`, `doorsIn`, `windowsIn`, `curtainsIn`, `lightsIn`, `troughsIn` |
| Target order | `BridgeWorkSelect.sortTargets` |
| Object cache | `BridgeWorkSelect.objectChunk(rect, ttl)` — keyed by the full rect, `ttl` only marks stale; there is **no size cap and no eviction**, only `clearChunks()`. Shared by `BridgeObjectScan`. |

### The collector contract

**A ring scan is a find tolerance, never an acceptance region.** `doorsIn`, `windowsIn`, `curtainsIn`, and `lightsIn` scan `b.x1-1 .. b.x2+1` because their objects are wall-mounted and their square can sit one tile outside the drawn box. The ring is only how the object is *found*. Every object must then pass an explicit membership test on its **own square**:

- `doorsIn`: `inside(dsq)` **or** `inside(osq)` — a door spans the two sides of its wall.
- `addWindow` / `addCurtain`: `inside(anchor)` **or** `inside(opp)` — same reason.
- `lightsIn`: `inside(sq)` only — a switch occupies one square and has no opposite.

**Room id and building id are not membership tests.** A wall tile and the tile beside it share a room id, so a room test keeps the switch on the far side of the wall. `sortTargets` uses `BridgeDoors.enclosureKey` to order, never to keep.

**The accept condition is the only filter.** Do not filter after `collect` returns — not in `UI:start`, not in `BridgeTask.start`, not in the job's `available`. `UI:countTargets`, `UI:valid`, and `UI:start` all call the same `def.collect(b)`; a post-filter makes the count disagree with the queue.

### Scan shapes

This split is the contract. Read it before touching any collector.

| Shape | Collectors | Membership rule |
|---|---|---|
| Square scan of `b.x1..b.x2`, `b.y1..b.y2` | `treesIn`, `plantsIn`, `stainsIn`, `lootTargets`, `corpsesIn`, `hutchesIn` | implicit — the loop bounds are the box |
| Ring scan of `b.x1-1..b.x2+1` | `doorsIn`, `windowsIn`, `curtainsIn`, `lightsIn` | **explicit and mandatory** — the test above |
| Delegated to another module | `BridgeGardening.furrowSpots`/`sowSpots`, `BridgeDeposit.targetsIn`, `BridgeAnimalCare.targetsIn`, `BridgeWorkSelect.troughsIn` | owned by that module; do not re-filter here |

### Rules

1. **One selection UI, one kind table.** A new area job adds one `kinds.<kind>` row, one collector, one `begin` gate, one menu entry, and one `BridgeTask.kinds.<kind>` handler in `client/work/tasks/BridgeTask<Kind>.lua` — all in the same change. It does not add a second drag box, a second `kinds` table, or a second `sortTargets`.
2. **Square-scanning collectors must not grow a ring.** Adding `-1`/`+1` to `treesIn`-style loops selects outside the drawn box with no membership test to catch it. A wall-mounted object is a ring collector, and rule 3 below applies.
3. **A ring collector without a membership test is the bug.** It selects adjoining rooms. If you are adding a membership test, reuse the object's own-square test; do not invent a room, building, radius, or neighbour test. The shipped `lightsIn` defect was exactly a ring scan with no `inside(sq)`.
4. **`maxSide` is a hard reject, `max` is a target cap.** `UI:valid` rejects the box when `w > maxSide` or `h > maxSide`; `min`/`max` bound the target count. Do not change a kind's `maxSide`/`max`/`min` without explicit approval.
5. **A collector returns `{ x, y, z }` records**, plus `obj`/`cont`/`ref`/`north` where the job needs them. `x`/`y`/`z` is the target square, not the object's anchor when the two differ; `sortTargets` and `BridgeTask.start` both read them.
6. **`sortTargets` owns order, not membership.** Same-building first, then squared distance from `BridgeData.owner()`. It never drops a target. A different order is a `sortTargets` change, never a collector change.
7. **Do not rewrite a collector without stating old and new coverage**: squares scanned, objects found, objects kept, and the membership test. Fewer kept is a scope regression unless the user asked for the narrower set; more kept is the reported bug.
8. **A collector's log line is the proof.** `doorsIn` and `lightsIn` log `rect=.. squares=.. kept=..`. A selection report without a `rect=` line has not proven the drawn box; a box derived by subtracting a ring from a target AABB is circular — say the box is unproven and add the log line.

### Read order for an area-selection report

`BridgeMenu.onJob<Kind>` → `BridgeWorkSelect.begin` → `UI:onMouseDownOutside`/`onMouseMoveOutside` → `UI:bounds` → `UI:confirmSelection` → `UI:start` → `kinds.<kind>.collect` → the collector → its membership test. The box is `UI:bounds`; the target set is the collector. Do not start at the job's `update` or at `BridgeRoute`: those consume the set, they do not produce it.

`BridgeWorkSelect` decides *which* targets; `BridgeTask` decides *what to do* with them, with each kind's job code in `client/work/tasks/`. A target in the wrong room is a collector defect. A correct target a job cannot reach is a movement/route defect. Name which you are fixing before proposing anything.

## Work Menu Tree (Mandatory)

The Work menu is data. `BridgeMenu.WORK_ORDERABLE` is the ordered entry list (`{ id, label, build, parent }`), `BridgeMenu.WORK_ORDERABLE_BY_ID` is its index, and `BridgeMenu.fillJobs(jobs, only)` builds it in two passes: entries with `parent == nil` first, then entries whose parent was built.

1. **Nesting is `parent`, not a second builder.** A child sets `parent = "<id>"` and its `build` receives the parent's submenu. Do not build a child inside the parent's builder, and do not add a second `fillJobs`.
2. **A builder that can host children returns its submenu.** `buildWorkDoors` returns its `openings` submenu; a builder that returns nothing cannot be a parent.
3. **Order comes from `BridgeData.workOrder`, visibility from `workHidden`.** The two-pass loop preserves that order; do not sort or hardcode it. A child whose parent is hidden or absent falls back to the top level; do not drop it or error.
4. **A parent's enable gate includes its children's flags.** `buildWorkDoors` returns nil only when doors, windows, curtains, and lights are all disabled; otherwise a lights-only configuration loses the entry and the Lights child with it.
