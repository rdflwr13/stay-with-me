# Object Scan (BridgeObjectScan)

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the client-side object/container/floor snapshot behind the area scan. The aggregator and its cache are rules/area-scan.md; the shared chunk cache is rules/workselect.md; zombie index rules/zscan.md. -->

`client/world/BridgeObjectScan.lua` is the **client-side** provider: it turns a square, a radius, and a scope into named nearby objects, containers, and floor items. It does not detect water, vehicles, or animals; `BridgeAreaScan` shapes those.

## Contract

`snapshot(body, sq, z, radius, scope)` → filtered snapshot records or nil.
`scanNear(body, sq, z, radius, scope, snap, opts)` → `{ objects, containers, floor }` or nil.

Both go through `BridgeWorkSelect.objectChunk(rect, S.TTL_MS)`, so one rect is scanned once and shared. Pass the `snap` into `scanNear`; do not call `snapshot` twice for one area build. **`scanNear` is the single object/container/floor pass** — `objectsNear` and `containersNear` no longer exist.

- `scope = "room"` — rect is the `RoomDef` box expanded by one tile (`x1 - 1 .. x2`, `y1 - 1 .. y2`; `getX2`/`getY2` are exclusive) so wall squares are included. Keeps a square when `getRoom()` is the room, `getRoomIDString()` matches, **or** the square holds a wall, door, or window. Radius is irrelevant; the caller passes 0. L-shaped rooms are handled by the filter, not the box.
- `scope = "outdoor"` — rect is `x ± radius` (`S.RADIUS` 8). Keeps a square when `getRoom() == nil`, **or** when a room square holds a door or window. That is how nearby doors and windows are found without a line-of-sight ray.

A record carries `x, y, z, sq`, the object lists `objects`/`special`/`world`, `winNorth`/`winSouth`, `tree`/`hutch`/`trough`, and the cached `room` name so `scanNear` does not re-read the room per object.

## scanNear

One walk of the snapshot builds three lists:

- `objects` — `{ name, d, dir, room, wallBody, wallDecor, water, fullType }`.
- `containers` — `{ name, dir, d, count, items, room }`.
- `floor` — `{ name, d, dir, count, room, surface }`.

Per object it computes `labelFor`, `stableKey`, `getContainerCount`, `isWall`, `hasProperty("WallOverlay")`, `hasWater`, and (when `opts.los`) `body:CanSee` **once**; the object and container groupings share those values. `opts` carries `max`, `maxGroups`, `maxItems`, `los`, `skipObjects`, `skipContainers`. If both skip flags are true, the area scan does not call `scanNear` at all.

`IsoWorldInventoryObject` is handled before the normal path: the label is `getItem():getDisplayName()`/`getName()`, and `getItem():getFullType()` decides furniture/appliance/decor/plant (→ `objects`) vs everything else (→ `floor`).

## Naming and grouping

`addObject` dedupes by `key .. "|" .. room`, groups by `name .. "|" .. dir .. "|" .. room`, keeps the nearest distance, counts duplicates, and marks the group a container if any member is. A count above one renders `"<n> <plural(name)>"`; a container group appends `(c)`. `here` groups merge into the nearest same-name group.

`addContainer` groups by `name .. "|" .. dir .. "|" .. room`; each group carries `items` (name, rotten, count) and `room`.

`addFloorItem` groups by `name .. "|" .. room .. "|" .. (surface and "s" or "f")`; `surface` is `getOffZ() > 0.1`, so floor and surface items stay separate.

`stableKey` is `BridgeDoors.key(obj)` for doors; otherwise square + `getObjectIndex()` + north + sprite + object/tile name.

`labelFor` calls `BridgeAreaScan.wordFor`, turns `_` into spaces, splits a leading digit from an uppercase letter (`4Stones` → `4 Stones`), normalises any name containing `mirror` to `Mirror`, applies `LABEL_FIX` (`fancy black leather` → `Sofa`), and **rejects empty names and anything starting with `Iso`**. A skipped name means a skipped object — this is why `wordFor` must return a real name.

## Door and window state

First match wins:

| Door | Window |
|---|---|
| `(D)` destroyed | `(S)` smashed |
| `(B)` barricaded | `(B)` barricaded |
| `(L)` locked | `(O)` open |
| `(O)` open | `(L)` locked |
| `(X)` obstructed | `(F)` fixed/unopenable |
| `(H)` hoppable | `(C)` closed |
| `(U)` unlocked | |

A locked door that is also open reports `(L)`, not `(O)`. Door locks use `BridgeDoors.isLockedAny` (covers key, padlock, code). Window `(F)` is `canOpen() == false`.

## Fence edges

Fences are edges, not objects, and are detected **from the snapshot only** — no `BridgeMove.edgeBetween`, `getObjects`, or `getGridSquare`. Build `byKey` from the snapshot, then check each square's north and east neighbour:

- `low` = `a.sq:isHoppableTo(b.sq)`.
- `tall` = the owner square (larger coordinate) holds `isTallHoppable()` with `TallHoppableN` for a north edge or `TallHoppableW` for a west edge.
- Skip the edge when either square holds a hedge (`canBeCut`).
- Add `Fence` at the midpoint, deduped by sorted square coordinates.

An edge that is neither low-hoppable nor tall-hoppable is not reported; a plain wall is not a `Fence`.

## Caps

- `S.MAX_OBJECTS = 20` caps `objects` after distance sort. `opts.max` overrides it; `0` returns nil.
- `S.CONTAINER_RADIUS = 4` is the container/floor distance filter. `opts.maxGroups` and `opts.maxItems` cap the container output.
- `BridgeAreaScan.S.MAX_OBJECTS = 8` is legacy and unused.
- The `objectChunk` cache has **no size cap and no eviction** — only `clearChunks()` empties it. The 120 s TTL marks entries stale, it does not free them; the outdoor rect shifts every tile, so walking accumulates one entry per tile. See `rules/workselect.md`.
- An object with `canBeRemoved` and not `canBeCut` is skipped; `canBeCut` objects are kept and surface as Hedges/Plants.

## Known duplication

`scanNear` is one object pass, but `checkEdge` re-walks the owner's lists via `tallHoppable`, and `hasHedge` walks both edges. If this becomes hot, precompute `rec.tallN`/`rec.tallW`/`rec.hedge` in the main pass.

## Rules

- A new nearby-object need changes this file's iteration or `labelFor`, not a second square walk inside `BridgeAreaScan`. Do not add a door/window raycast; the room-square filter already covers them.
- LOS (`opts.los`) is a `body:CanSee` raycast on rebuild, not a per-frame cached flag.
- After a world change that alters chunks, `clearChunks()` is the only invalidation.
