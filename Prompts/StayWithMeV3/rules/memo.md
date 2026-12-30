# BridgeMemo Shared Tick Cache Rules

<!-- Loaded on demand by system-prompt.md. Owner of the shared memo layer API, namespaces, TTL/cell rules, invalidation hooks, and diagnostics. Per-domain consumers stay owned by combat.md, movement.md, and zscan.md. -->

## Existing Memo System (Mandatory)

`BridgeMemo` (`shared/BridgeMemo.lua`, 493 lines) is the shared tick-aware memo layer for repeated read-only work. It is a single global (`BridgeMemo = BridgeMemo or {}`), auto-loaded from `shared/`, and safe when `Bridge`, `getCell`, `getTimestampMs`, or `BridgePerf` are absent.

| Axis | Owner |
|---|---|
| Read/write API | `get(ns, key, build, opts)`, `getFor(ns, obj, subkey, build, opts)`, `k(...)` |
| Control | `enabled`, `setOn(on)`, `tick()`, `invalidate(ns)`, `invalidateAll(reason)`, `reset()` |
| Diagnostics | `stats`, `statusText()`, `diagLine()`, `selftest()` |
| Command surface | `Bridge.run("memo status|reset|selftest|on|off")`; `memo=` in `Bridge.diagLines()` |
| TTL source | `BridgePerf.age(ageKind, 1)` with `BridgePerf.ages` / `agesBase` (`meleeFrame=2`, `meleeGeom=2`, `meleeStatic=30`, `moveGeom=2` at tier 2; all base 1) |
| Start invalidation | `Events.OnGameStart` and `Events.OnCreatePlayer` call `invalidateAll("start")` |

### Entry semantics

- `opts` is a table: `ttl` (explicit ticks), `ageKind` (`BridgePerf` key), `max` (per-namespace cap, default 64), `cellBound` (default true), `tag` (stats label).
- Effective TTL is `opts.ttl`, else `BridgePerf.age(opts.ageKind, 1)`, else 1. An entry is valid while `tick - entry.tick < ttl`.
- `cellBound` requires `entry.cell == getCell()` (both nil matches). `get` uses `key` (number/string/boolean interned via `indexKey`); `getFor` uses a weak-keyed outer map by entity `obj` and an inner map keyed by `subkey`. `obj == nil` bypasses the cache and calls `build()` directly.
- Every entry has an explicit `has` flag so cached `nil` / `false` values are distinct from misses. Build errors propagate to the caller; callers that need a fallback wrap their `build` in `pcall`.
- Each namespace is bounded by `max`; oldest entries are evicted with a `spills` increment, entry tables are pooled, and `getFor` never keeps a strong reference to `obj` (weak outer key + weak entry holder).
- Replacing an expired entry for the same key/object updates that entry in place (`tick`, `cell`, `has`, `value` and `key`/`idx` for `get`) instead of dropping/re-acquiring it; membership in `entries`/`map`/`outer` is kept, so only eviction or invalidation removes entries. `nowCell`/`nowMs` call `getCell`/`getTimestampMs` directly after their `type(...) == "function"` guard rather than wrapping each read in `pcall`.
- `enabled = false` makes `get`/`getFor` call `build()` directly without reading or storing entries.
- `stats[ns]` / per-namespace record fields are `hits`, `misses`, `builds`, `spills`, `lastMs`, `maxMs`, `count`. `reset()` zeroes counters only; `invalidate(ns)` drops entries; `invalidateAll(reason)` drops all entries.

### Namespaces and owners

| Namespace | Owner (file + function) | Options | Key | Invalidation |
|---|---|---|---|---|
| `move.lineClear` | `BridgeMove.lineClear` | `ageKind=moveGeom`, `max=128`, cell-bound | body square + quantized body/endpoint coords | `BridgeMove.invalidateGeom()` |
| `move.edge` | `BridgeMove.edgeBetween` | `ageKind=moveGeom`, `max=128`, cell-bound | body identity (or nil-body key) + ordered a/b squares + z | `BridgeMove.invalidateGeom()` |
| `move.climb` | local `stepNeedsClimb` | `ttl=1`, `max=128`, cell-bound | square objects `a`, `b` | `BridgeMove.invalidateGeom()` |
| `move.engine` | local `engineBlocked` | `ttl=1`, `max=128`, cell-bound | square objects `a`, `b` | `BridgeMove.invalidateGeom()` |
| `move.footBody` | `FOOT.footBodyClear` | `ttl=1`, `max=128`, cell-bound | quantized point, z, gap limit, skip id | `BridgeMove.invalidateGeom()` |
| `fight.snapshot` | `BridgeFight.combatSnapshot` | `ageKind=meleeFrame`, `max=8`, cell-bound | red, target, radius, aggLimit, mode | TTL from `BridgePerf.age("meleeFrame")` (2 ticks at tier 2, 1 at tier 0/1); `invalidateAll` on start |
| `melee.openings` | `exteriorOpeningsFor` | `ageKind=meleeStatic`, `max=64`, cell-bound | building, z | `clearMeleeMemo()` |
| `melee.kitchen` | `indoorDiag.findKitchen` | `ageKind=meleeStatic`, `max=64`, cell-bound | building def box + z | `clearMeleeMemo()` |
| `melee.stairNear` | `indoorDiag.stairNear` | `ageKind=meleeStatic`, `max=64`, cell-bound | body square, bK, limit | `clearMeleeMemo()` |
| `melee.stairStep` | `indoorDiag.stairStepFor` | `ttl=1`, `max=128`, cell-bound | target, S, bK, gz, descent, body square | `clearMeleeMemo()` |
| `melee.routeExit` | `clearRetreatPoint` route-exit branch | `ttl=1`, `max=128`, cell-bound | target, red, S, pin flags, confined, indoor, surround flag, body square | `clearMeleeMemo()` |
| `melee.pin` | local `pinProbe` | `ttl=1`, `max=128`, cell-bound | target, bK0, gz, body square | `clearMeleeMemo()` |
| `melee.vault` | local `vaultLandingSafe` | `ttl=1`, `max=128`, cell-bound | target, S, body square | `clearMeleeMemo()` |
| `melee.fence` | local `scanFenceEscape` | `ttl=1`, `max=128`, cell-bound | target, S, current square, wantDiag, body square | `clearMeleeMemo()` |
| `melee.valid` | `BridgeMelee.validTarget` | `ttl=1`, `max=128`, cell-bound | body, red, mode (outer key: zombie) | `clearMeleeMemo()` |

`fight.snapshot` builds allocate their own `opts.out` buffer (`BridgeZScan` writes into it); never share one mutable `out` across memoized builds. Snapshot enemy entries also carry action-derived flags (`act`, `attackState`, `stagger`, `lunge`, `proneAsn`, `climbing`, `thump`, `getup`) computed from cached `BridgeZScan.action`. The snapshot also carries `ringMask`/`ringOctants`/`ringCount`/`ringNearest`/`ringMaxGap` and `threatN`/`threatCx`/`threatCy` (surround ring and full-ring centroid; see `rules/combat.md`); no new `BridgeMemo` namespace was added for the 2026-12-29 surround escape, and `melee.routeExit` keys include the surround flag.

### Invalidation rules

- `BridgeMove.invalidateGeom()` clears `move.lineClear`, `move.footBody`, `move.edge`, `move.climb`, `move.engine`. Call it from any code that mutates door/window/climb state: `BridgeMove.toggleDoor`, `toggleWindow`, `noteWindowOpened`, `glassStep`, `handleObstacle` window open, and `climbStep` start. External/world mutations are bounded by TTL 1 for volatile namespaces.
- `clearMeleeMemo()` (local to `BridgeMelee.lua`) clears all `melee.*` namespaces and is called from `BridgeMelee.suspend` and `BridgeMelee.resetCombat`. Do not clear across ordinary tick boundaries beyond TTL.
- `OnGameStart` / `OnCreatePlayer` invalidate all namespaces via `invalidateAll("start")`.
- Cell changes are handled by the default `cellBound = true`.

### Rules

1. **One memo layer.** Use `BridgeMemo` for repeated per-tick read-only work; do not add new single-slot `Hit`/`MEM.*` caches keyed on `Bridge.tick` or ad-hoc per-module tables for the same axis. If a new namespace is added, document it in the table above and set its owner + invalidation.
2. **Guard at call time.** Production modules must tolerate `BridgeMemo` being absent (direct LuaJIT harness/early load): check `BridgeMemo ~= nil and type(BridgeMemo.getFor) == "function"` and fall back to the direct call. Never assume load order at file load time.
3. **Honest freshness.** Tiers 0/1 keep base ages of 1 tick. Multi-tick TTLs must come from `BridgePerf.age` keys and must include mutable-position/square in the key and a cell bound.
4. **Invalidate after own mutations.** Any door/window/climb state change made through `BridgeMove` helpers calls `invalidateGeom()`; clear `melee.*` on combat reset/suspend, not per tick.
5. **No shared mutable build output.** Memoized builders return immutable or freshly allocated results; never return a shared buffer table.
6. **Diagnostics before tuning.** Read `Bridge.run("memo status")` / `memo=` diag line and `BridgeMemo.selftest()` before changing TTLs or caps; report hits/misses/builds/spills per namespace with any change.
7. **Not migrated on purpose.** `BridgeMove.underCar`, `BridgeMove.nearRed`, and `BridgeRoute` `F.cache`/aim caches are `Bridge.time`-based (seconds) caches; do not convert them to tick TTLs without an explicit freshness decision.

### Diagnostics and verification

- `BridgeMemo.statusText()` prints `memo enabled=... namespaces=...`, one line per namespace with `hits/misses/builds/spills/lastMs/maxMs/n`, plus totals.
- `BridgeMemo.diagLine()` prints compact `enabled=`, `ns=`, totals, and top namespaces; `Bridge.diagLines()` exposes it as `memo=`.
- `BridgeMemo.selftest()` covers TTL expiry, multi-entry retention, spill eviction, cell change, cached nil/false, invalidation, weak-key release, disabled bypass, and stats counts. `BridgeZScan.selftest()` covers the new lazy zombie accessors.
- Offline check: `dev/tools/melee_decision_test.lua` passes 14/14 with `BridgeMemo` absent, loaded/enabled, and loaded/disabled. In-game tier-2 hit-rate measurements are not yet recorded.
