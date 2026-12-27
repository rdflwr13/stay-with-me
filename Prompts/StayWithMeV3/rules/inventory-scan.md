# Inventory Scan (BridgeInventoryScan)

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of inventory traversal. Item records, deposit, and home fetch are rules/items-ammo.md; the zombie spatial index rules/zscan.md; the area aggregator rules/area-scan.md. -->

`shared/inventory/BridgeInventoryScan.lua` is the **only** inventory walk. Every module that needs "the items she carries" calls it; nobody re-implements a container recursion.

## API

| Call | Returns | Cached |
|---|---|---|
`items(body, opts)` | flat array of items in her body inventory, recursing into containers | yes |
`itemsFrom(container, opts)` | the same walk from any container | **no** |
`containers(body, opts)` | every `ItemContainer` reachable from her body | no |
`invalidate(reason)` | drops the memo, bumps the epoch | — |

`opts`: `excludeWorn` (skip worn items), `maxDepth` (0 = top level only), `skip` (a set keyed by item). `skip` is why the cache can be bypassed: the key cannot be derived from it.

## Cache

A hit needs **both**: `Bridge.itemsChangedSeq` unchanged **and** `now - cached.tick < BridgePerf.age("items", 6)`. Change detection wins over the TTL — a bump makes the entry stale immediately, the 6-tick window is the freshness bound, not the only guard.

- Slots are per body (`__mode = "k"`, so a released body is collectable) and per options variant (`"d"`, `"w"`, `"w,m2"`, …).
- `skip` returns a `nil` key, which disables caching for that call. Use it when the excluded set is dynamic.
- `invalidate` is called by `BridgeGunRules.bumpItems`, and on `OnGameStart`/`OnCreatePlayer`.

## Traps

1. **The returned list is the cached list, by reference.** Sorting, `table.remove`, or in-place filtering corrupts every caller for the rest of the TTL. Copy before mutating.
2. **`itemsFrom` ignores `excludeWorn`.** With no body there is no worn set to read, so the option is turned off silently (a copy is made and `excludeWorn` set false). A caller who passes it gets every item. Use `items` when worn exclusion matters.
3. **`excludeWorn` filters worn *bags* too,** so an item inside a worn backpack is not returned. That is the fix for the worn-duplicate bug: the same item reached through `getWornItems` and through its container counted twice. "Carried" now means in the inventory tree, not on the body.
4. **Depth is not automatic.** `items` recurses to any depth unless `maxDepth` is set. A `maxDepth = 0` call sees only the top container; `BridgeWeapon.bestOwn` passes 0 or 2 by `mainOnly` for exactly this reason.

## Rules

- A new inventory consumer calls `BridgeInventoryScan.items` / `itemsFrom` / `containers`. A second `getItems()` recursion anywhere is a failed implementation, not a style choice.
- Mutating inventory must call `BridgeGunRules.bumpItems()` so the cache and the `itemsChangedSeq` agree. A write that skips the bump leaves every reader stale until the TTL.
- Worn detection uses `getWornItems`, which is where the duplicate came from; do not reintroduce a `getWornItems` loop beside the scanner.
- Capacity is not traversal. Whether one of her containers can take an item is `BridgeInventory.roomVerdict(container, body, item)` / `container:hasRoomFor(body, item) ~= false`, never `getFreeInventoryCapacity` or `hasFullInventory`, which cover the main inventory only.
