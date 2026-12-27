# Area and Animal Proximity (BridgeAreaScan, BridgeAnimalScan)

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the read-only area/proximity aggregator. Objects, doors/windows and fence edges are rules/object-scan.md; zombie index rules/zscan.md; water detection rules/water-gardening.md; torch/lamp light rules/presentation.md. -->

Both are **read-only aggregators**: they own caching and shaping, never detection.

## Contract

Every axis delegates. A missing delegate drops one field; nothing throws, and no field is detected here — add a delegate and shape its result.

`area(body, sq, z, red, opts)` — `red` is the player, needed only for the vehicle `mine` flag; without it every vehicle reports `mine = false`. `opts` is optional and carries `skipObjects`, `skipContainers`, `radius`, `maxObjects`, `maxContainers`, `maxContainerItems`, `los`. `scanOutdoor(body, sq, z, red, room, outside, opts)` picks the object scope: `room` when `room ~= nil and not outside`, else `outdoor`, with radius 0 indoors.

| Axis | Delegate | Returns | Loads |
|---|---|---|---|
| Room metadata | internal (`describe`) | `name`, `area`, `w`, `h`, `exits`, `words`, `tv`, `radio` | client and server |
| Objects | `BridgeObjectScan.scanNear` | `{ name, d, dir, room, wallBody, wallDecor, water, fullType }` array | client and server |
| Containers | `BridgeObjectScan.scanNear` | `{ name, dir, d, count, items, room }` array | client and server |
| Floor/surface items | `BridgeObjectScan.scanNear` | `{ name, d, dir, count, room, surface }` array | client and server |
| Light | `BridgeLight.at(body)` | `{ lvl, dark }` or nil | **client only** |
| Water sources | `BridgeWash.waterList` + `body:CanSee` when `opts.los` | one `{ kind, d, rank }` or nil | **client only** |
| Vehicles | `IsoCell:getVehicles` + `body:CanSee` when `opts.los` | `{ name, d, mine, drivable, fuel, condition }` | client and server |
| Animals | `BridgeAnimalScan.near` + `body:CanSee` when `opts.los` | `{ name, d }` | client and server |
| Trees | `snap` (or a stride-2 grid when nil) | `{ count, near, size }` or nil | client and server |
| Plants | `snap` via `BridgePlants.objectHasFlag` (or stride-2 grid) | array of `"bushes"`/`"tall grass"` or nil | client and server |
| Terrain | `isWaterSquare`, `getZoneType`, `BridgeMeet.isStreetSquare`, `BridgePlants.squareGrass` | `"water"`, `"forest"`, `"street"`, `"grass"`, or nil | partly client-only |
| POI name | `BridgeCallout.resolvePlace` | string or nil | **client only** |
| Nearest town | `BridgeCallout.nearestCity` | `{ label, d }` or nil | **client only** |

**`scanNear` is the single object/container/floor pass.** `BridgeObjectScan.scanNear` returns `{ objects, containers, floor }`; `objectsNear` and `containersNear` no longer exist. The area scan does not re-read container inventories — `scanNear` shapes them.

**LOS is opt-in.** When `opts.los` is true, `scanNear`, `waterNear`, `vehiclesNear`, and `animalsNear` call `body:CanSee(...)` and drop unseen entries. `CanSee` is a raycast on area-cache rebuild, not a per-frame cached flag.

**The object scan is not outdoor-only.** `objects` is populated indoors (room box, filtered) and outdoors. `describe` still builds `words`, but awareness no longer displays them — words are dead output; do not add a consumer.

**Both modules live in `shared/`, but three delegates are client-only** (`BridgeWash`, `BridgeCallout`, `BridgeMeet`; terrain's street test is one of them). On a dedicated server the module loads with `S.enabled` true and water, terrain, POI, and town are silently absent — safe, not supported. A server-side caller gets a partial table and no error.

**Water is a single closest source, not a list.** `S.MAX_WATER = 1`, radius 6. `kind` names it: a rank-2 well, a rank-3 sink/bathtub/toilet/tap, a rank-1 pond/river by `IsoWaterGeometry:getSpeed()` against `S.RIVER_SPEED = 0.02` (shore vs open), else the object name. `rank` is returned so a caller can tell a well from a pond. Selection prefers the lowest rank, then distance; entries beyond `(radius + 1)² × 2` are rejected.

**Vehicles carry detail, not just a name.** `mine` is `red:getVehicle() == v`; `drivable` is `isEngineWorking()`; `fuel` is gas-tank amount/capacity as a 0..1 ratio; `condition` is `getEngineCondition()`. Any of the last three can be nil when the part lookup fails.

## Cache contract

- `describe(room, z)` — keyed `"<buildingId>|<roomId>@<z>"`, `S.TTL` 900 ticks, `S.MAX_ROOMS` 256; key underivable means the scan runs uncached.
- `area(body, sq, z, red, opts)` — separate cache keyed by the **exact square** `"o<floor(x)>:<floor(y)>@<z>"` plus an opts suffix (`|skipObjects|skipContainers|los|radius|maxObjects|maxContainers|maxContainerItems`). Same TTL and cap. A hit restores only outdoor fields; room fields are re-read from `describe`, which is itself cached. **Moving one tile is a miss**, so the 900-tick TTL only helps when standing still. Because the key is the square and not `red`, two calls from one square share the vehicle `mine` result computed for whichever `red` came first — pass the same player. Different `opts` produce different entries.
- `invalidate(reason)` clears both, and is wired to `OnGameStart` and `OnCreatePlayer`. The argument is unused.
- **`evict=` counts room-cache flushes only.** Area-cache overflow clears silently and increments nothing.

## Awareness options

`area` accepts the `opts` table `LLMAwareness.placeLine` passes:

| Option | Effect |
|---|---|
| `skipObjects` | Do not build the `objects` list. |
| `skipContainers` | Do not build `containers` or `floor`. |
| `radius` | Object radius override; defaults to `S.OBJECT_RADIUS` (8). |
| `maxObjects` | Object cap passed to `scanNear`. |
| `maxContainers` | Container group cap. |
| `maxContainerItems` | Items per container cap. |
| `los` | `scanNear`, `waterNear`, `vehiclesNear`, `animalsNear` drop entries failing `body:CanSee`. |

If both `skipObjects` and `skipContainers` are true, `scanOutdoor` does not call `scanNear` at all.

## Light and containers

- `light` is `{ lvl, dark }` from `BridgeLight.at(body)` when the module is present; client-only, nil on a dedicated server. `lvl` is the raw level the awareness room-light word uses. The light system itself is rules/presentation.md.
- `containers` groups by name, direction, and room; each entry carries `items` (name, rotten, count).
- `floor` groups world items by name, room, and `surface` (`getOffZ() > 0.1`), keeping floor and surface items separate.

## Behavioural traps

1. **`tv`/`radio` require both switches.** `getIsTurnedOn()` **and** `isReceivingSignal()` must be true. A TV on with no signal reports `false` — deliberate, because she cannot hear it. Do not "fix" this to turned-on alone.
2. **Room fields are suppressed by `isOutside()`.** A porch with a room def but `isOutside() == true` gets no name, words, devices, or exits.
3. **Outdoor fields are computed for every call, indoors included.** Intentional: a kitchen sink is a water source and a car outside is still nearby. Do not gate them on `outside`.
4. **`town` is nearest by centre distance, not containment.** A point inside Muldraugh but nearer Rosewood's centre reports Rosewood. `cityAt` (containment, local) is what the awareness layer uses instead; the area field is untouched. The `town`, `poi`, `trees`, `plants`, and `words` fields currently have **no reader** — do not build on them without checking the consumer.
5. **Animal `near` filters exact `z` and caps at `opts.max` (default 8).** `count` is the same query with `max = S.MAX_ANIMALS` (64). The snapshot holds at most 64 animals; the rest of a large farm is invisible until the 300-tick rebuild.
6. **Trees and plants are stride-2 samples when no snapshot, exact over `snap` when present.** The fallback grid uses `S.PLANT_RADIUS = 6` every other tile, so a tile-aware query can miss an object between samples; with a snapshot the check is exact over the returned squares. Treat `count` as "there is vegetation nearby", never exact.
7. **Terrain is a four-value ladder, checked in order:** `water` → `forest` (`getZoneType()` ending in `Forest`) → `street` → `grass` → nil. It stops at the first hit, so a grass square on a street reports `street`, and a water square reports `water` even if it also has grass. Do not add a fifth value without checking this order.

## Extending

Add a `local function` that returns a plain value or array, call it from `scanOutdoor`, add the field to the returned table. Do not add a second cache — the area cache already covers it, and a duplicate cache is the failure mode this module exists to avoid. A new axis with its own expensive enumeration gets a `BridgeZScan`-shaped module, not an inline walk.

## New exports on existing files

- `BridgeCallout.nearestCity(x, y)` → `box, distance` (nearest `CITY_BOXES` by centre distance, already square-rooted); `BridgeCallout.cityAt(x, y)` → the containing box only. The awareness layer prefers `cityAt`.
- `BridgeMeet.isStreetSquare(sq)` → boolean; sprite match on `street`/`road`/`tarmac`/`asphalt`/`pavement`, floor first then objects.
- `BridgePlants.objectHasFlag(object, flag)` → boolean; property-or-sprite flag test used by the snapshot path so nothing re-reads `getObjects()`.
- `BridgeAreaScan.roomExitCount(body, skipDoor)` → exit count from the body's current room `room.exits`, excluding `skipDoor` via `IsoRoomExit:getDoor(cell)` or matching square coordinates; `-1` when body square, room, or exits is missing. Used by `BridgeMove.doorSealsHerIn`, `BridgeTask` door stand `preferOutside`, and `U.closeUnsafe`.
