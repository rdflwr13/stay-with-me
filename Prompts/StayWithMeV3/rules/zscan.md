# Zombie Scan (BridgeZScan) Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the zombie-spatial snapshot and query layer: the per-cell index, the memo, the canned profiles, and the diagnostics surface. -->

## Existing Zombie Scan System (Mandatory)

`BridgeZScan` (`shared/world/BridgeZScan.lua`, 2,229 lines) is the shared spatial index over the zombie list. Every "how many / which / nearest zombies" question in this mod goes through it. It exists so that thirty call sites do not each walk `getCell():getZombieList()` and each re-derive positions.

It is a **read layer with a cache**, not an AI system. It does not decide anything; it answers a query.

| Axis | Owner |
|---|---|
| Snapshot | `refreshRefs(maxAge)` internal; `buildRefs` reads the zombie list, `buildCoords` extracts x/y/z |
| Query entry points | `S.near(x, y, r, opts)`, `S.nearUnion(x1, y1, x2, y2, r, opts)`, `S.cone(x, y, fx, fy, minD, maxD, half, opts)`, `S.count(cx, cy, cz, r, profileOrFilter, opts)`, `S.countSeen(cx, cy, cz, r, a, b, opts)`, `S.find(pred, maxN, opts)` |
| Inclusion profiles | `S.PROFILES` — `canonical`, `alert`, `social`, `sleep`, `raw` |
| Per-zombie predicates | `S.isAlive`, `healthUp`, `isCompanion`, `isRemote`, `isHarmless`, `isDragged`, `isOwnerRisen`, `isThreat` |
| Lazy combat accessors | `S.lifeState(z)` (`invalid`/`dead`/`alive`), `S.action(z)` (`?` fallback), `S.prone(z)`, `S.attack(z)`, `S.crawling(z)`, `S.speedType(z)`, `S.forward(z)` (`fx, fy`), `S.targetOf(z)`; side-effect-free, memoized per snapshot tick, safe with `Bridge` nil |
| Cached variants | `S.cachedBodyVar`, `cachedCompanion`, `cachedRemote`, `cachedHarmless` |
| Line of sight | `S.canSee(z, a, b)` — memoized per viewer |
| Invalidation | `S.invalidate(reason)` — `reason` is `tick`, `cell`, or `start` |
| Position lookup | `S.pos(z)`, `S.ready()` |
| Diagnostics | `S.diagLine`, `statusText`, `tagsText`, `whyText(tag)`, `S.debugNear(x, y, r)`, `S.selftest()` |
| Toggles | `S.setOn(on)`, `S.setDebug(n)`, `S.trace(tag, ticks)`, `S.reset()` |
| Tunables | `S.listAge` (15), `S.TAG_AGE` (per-tag max age), `WARN_MS` (2.0), `BUCKET_AT`/`BUCKET`/`BUCKET_REPEAT` |

Verified behaviour:

- **The snapshot is per cell and per age.** `refreshRefs` rebuilds on a cell change, on a tick change when `maxAge <= 1`, and when the snapshot is older than the caller's `maxAge`; the zombie list itself is re-read only when older than `listAge`.
- **`TAG_AGE` decides freshness per caller.** `zscan` is the default; `zscanShort` and `zscanTight` are tighter. A caller passes its tag through `opts.tag`, which is why the same query from two systems can see two ages.
- **Queries are memoized and the memo is invalidated with the snapshot.** `memoGet`/`memoPut` key on rounded coordinates, radius, z-filter, and the filter function; `invalidate` clears both snapshot and memo.
- **Disabled means raw, not empty.** When `S.enabled` is false, `near`/`count`/`find` fall back to walking the raw zombie list and increment `stats.fallbacks`. A disabled scan is slower, not wrong.
- **`count` returns a number; `near`/`find` return a list.** `near` and `find` return an adapter with `size`/`get`; do not index them as a Lua array.
- **Profiles are the only canned filters.** `alert` = alive, hp up, not companion, not harmless; `social` = alive, not companion, not harmless; `sleep` = alive, not companion, not dragged; `raw` = everything.
- **Combat snapshot contract.** `fight.snapshot` is the combat tag (age `zscan`) and `PROFILES.canonical` is its stable query filter. `BridgeMelee.update` builds the per-tick snapshot via `BridgeFight.combatSnapshot(body, red)` when `FLEE.ON` and not passive; there is no caller-supplied `radius`/`opts` argument and no `BridgeMelee.snapshotRadius`. `BridgeFight.combatSnapshot` computes radius internally from `aggLimit` (`FOOT.CROWD` 3.5, or `max(FOOT.STAND_SCAN 7.0, BridgeFight.gunScanRadius)` when `BridgeGunfight.isAssigned(body)`), `BridgeMelee.engageRadius + 0.2`, `weaponReach.range + 0.5`, and `CROWD.RADIUS + 0.05`, capped at 80; the snapshot is memoized in `BridgeMemo` namespace `fight.snapshot` (`getFor` weakly keyed by body; key is red/target/radius/aggLimit/mode; TTL 1 tick with `ageKind = "meleeFrame"`, max 8, cell-bound) and each build gets its own `opts.out` buffer. It issues `BridgeZS.near` when `guardOnly` or the owner is on the same coordinates, otherwise `BridgeZS.nearUnion`, with `z`/`zTol = 0.8`, and falls back to `getCell():getZombieList()` if the scan returns nil. Hostile Knox NPCs are added through `BridgeKnoxNpc.near` when `near` exists and `allowMelee` is not false. Entries include `z`, coordinates, distances, `kind`, `pressing`, `crawling`, `downed`, `angle`, `threatScore`, `floorAnim`, `shoveable`, `targetable`, `danger`, `crowd`, `npc`, and action-derived flags `act`, `attackState`, `stagger`, `lunge`, `proneAsn`, `climbing`, `thump`, `getup` (from `S.action`), and are sorted by `threatScore` (then `dSelf`). Capability tables come from `BridgeFight.CLASS_KINDS`; `BridgeFight.threat`/`speedClass`/`speedScore`/`speedName` own shared scoring; `BridgeMelee` uses the snapshot and aggregate fields for validation, picking, ranking, retreat, and flee. `BridgeFight.shoveResolve` selects its own targets through `shoveTargets`/`arcTargets`; Melee supplies the primary trigger/decision, not a candidate list. `BridgeFight.crowdAround` reuses `combatSnapshot` for crowd count; `BridgeFight.missChance` and swarm callouts use `BridgeFight.crowd`. The raw zombie-list fallback is present in `combatSnapshot` and must not be copied into new call sites.
- **The diagnostics surface is the proof.** `diagLine()` and `statusText()` report rebuilds, memo hits/misses, query counts, and invalidations; `whyText(tag)` explains why a tag's last query rebuilt. Cross-system memo stats are in `Bridge.run("memo status")` (also `reset|selftest|on|off`), `memo=` in `Bridge.diagLines()`, and `rules/memo.md`. `selftest()` covers queries/profiles/`canSee`/counts, bucket parity, invalidation, and the lazy combat accessors (`lifeState`, `action`, `prone`, `attack`, `crawling`, `speedType`, `forward`, `targetOf`).

### Rules

1. **One scan layer.** Do not add a second zombie-list walk, a second position cache, or a per-system `for i = 0, list:size() - 1` loop. Add a query or a profile to `BridgeZScan`.
2. **Always pass a tag.** `opts.tag` selects the `TAG_AGE` freshness. A query without a tag uses the default age, which is slower and can starve a tight path. The tag also attributes the diagnostic counters.
3. **Do not read the zombie list directly when a query exists.** `near`, `nearUnion`, `cone`, `count`, `countSeen`, and `find` cover the shapes; a hand-rolled loop is the second system this module replaced.
4. **`invalidate` is the only correct cache reset.** Do not nil out internal state or force `listAge` to 1 to "make it fresh"; call `invalidate("tick"|"cell"|"start")`.
5. **A profile is not a filter you invent per call.** If a system needs a new inclusion rule, add a `PROFILES` entry; a closure passed as `filter` bypasses the memo's sharing and is not reusable.
6. **`canSee` is memoized per viewer; do not call `CanSee` yourself.** A direct `CanSee` loop costs a ray per zombie per frame and defeats the memo.
7. **Diagnose with the module's own tools first.** `Bridge.run("zscan status")`-style commands, `diagLine`, `whyText(tag)`, and `trace(tag, ticks)` exist so a "count is wrong" report does not become a code read. `setDebug(1)` and `trace(tag, 300)` are the sanctioned switches.
8. **A rebuild count is the first thing to check.** If `stats.invalidations` climbs every tick, the caller is passing `maxAge <= 1` or invalidating on tick; that is a caller bug, not a scan bug.
9. **Report a scan change with the query, the tag, and the rebuild/invalidation counts before and after.** A change to a query or a profile that does not name all three is incomplete.
