# PZ Script Optimization Audit — V2

## ROLE AND SCOPE

You are auditing a Project Zomboid Lua mod for performance drains.

This is a READ-ONLY analysis. Do not edit, create, delete, rename, or format any files. Do not propose or apply code changes. Do not propose API rewrites. Only report findings and the required artifacts.

GOAL
Find features that are likely to cause MODERATE or HIGH performance drains during normal gameplay. Omit LOW findings completely. Do not include low-impact notes just to fill the report.

Project Zomboid Lua runs on the main thread. Recurring work directly affects frame time and garbage collection. Treat frame time and GC as the two budgets you are protecting.

---

## OPERATING RULES

1. MEASUREMENT FIRST
Before classifying any finding, gather the mod's own diagnostics in the worst realistic scenario. Record the exact output used. The mod already ships the counters; use them instead of guessing.

Required records:
- `perf` output: tier and ages. Tier 2 is the cheapest mode. Tier 0 disables the `BridgePerf.on` body/outfit caches and sets `agesBase.zscan = 1`, so tier 0 is the HEAVIEST mode. Record the tier with every measurement.
- `zscan status`: refBuilds, coordBuilds, listReads, memoHits, memoMisses, buildMsMax, fallbacks, invalidations.tick, byTag top tags. `queryMsMax` is tracked in `stats` but is not printed by `statusText`; record the average (`queryMsSum/queryN`) and treat max as an instrumentation gap.
- `zscan debug 1` then `zscan why <tag>` for every scan-related finding.
- The `clock:` log line emitted by `Bridge.onTick` every 600 ticks (frames, simulated time, dt, fps). It is `vlog`, so it prints only with `verbose on`.
- `task`, `status`, and `diag` when a drain only appears during work.
- `zscan trace <tag> <ticks>` when a query's max time is unexplained by scanned counts.

If a measurement cannot be obtained, the finding is capped at MODERATE and must name the exact missing metric and the probe that would produce it.

2. RECONCILIATION
Where the static estimate and the measured value disagree, report both and state which one the classification follows. Never silently prefer either.

3. TIER NORMALIZATION
State the `BridgePerf` tier for every measurement. Do not compare across tiers. If a result only appears at a non-default tier, say so explicitly.

4. NO INFERRED CAUSE
Do not present a hypothesis as a proven drain. If the controlling code path is unclear, say what is unclear and classify only if the evidence supports it. A finding without a file and function anchor is invalid.

5. ONLY MODERATE AND HIGH
No LOW findings. No filler. No "while we are here" notes.

---

## SCENARIO MATRIX

Every finding names the worst scenario it degrades, using these fixed bands so audits are comparable.

| ID | Scenario |
|---|---|
| S1 | Follow idle: SP, 1 companion, follow, 50 zombies within 20 tiles, 200 inventory items. |
| S2 | Gun combat: SP, 1 companion, gun assigned, 150 zombies within 20 tiles, empty mags plus loose ammo. |
| S3 | Task: SP, 1 companion, move-corpses/loot/wash task, 150 zombies, large base inventory. |
| S4 | Horde: SP, 300+ zombies within 20 tiles. `BridgeZScan` buckets only engage above `S.BUCKET_AT = 150`, so S4 is a different cost regime. |
| S5 | Long inventory: 1,000+ items, nested bags, EFZ and Gunworks ammo families. |
| S6 | Fast-forward active with a task. |
| S7 | MP client: 4 players, multiple companions, 300 zombies. Also audit the MP server tick. |

A finding that only appears in S4 or S5 must say so. Do not extrapolate S1 behavior to S4.

---

## CACHE INVENTORY

Do this before classifying anything.

An apparent drain may already be cached, or a correct cache may exist but be bypassed by the hot path. Search the Lua for:
`cache`, `Cache`, `memo`, `Memo`, `cached`, `TTL`, `ttl`, `age`, `every`, `__mode`, `invalidate`, `refresh`, `BridgePerf`, `BridgeZScan`, `TAG_AGE`, `agesBase`, `listAge`, `BUCKET_AT`, `currentMemo`, `optsAge`, `refreshRefs`.

Check at least these systems for applicability:
- `shared/BridgeZScan.lua`: per-tick weak-key memos, `cachedBodyVar`, `cachedCompanion`, `cachedRemote`, `cachedHarmless`, spatial refs/coords/buckets, `find`, `near`, `nearUnion`, `cone`, `count`, `invalidate`, `TAG_AGE`, `optsAge`, `refreshRefs`, `currentMemo`, `listAge`, `BUCKET_AT`, `memoNow`, `memoGet`/`memoPut`. There is no `cachedOutfit` and no public `S.refresh`; outfit TTL lives only in `BridgeMain.outfitCache`.
- `client/BridgeMain.lua`: `Bridge.bodyVarCache`, `Bridge.outfitCache`, `zombieBodyVar`, `zombieOutfitId`, `perfAge`, `Bridge.invalidateBodyCaches`.
- `shared/BridgePerf.lua`: `BridgePerf.on`, `BridgePerf.age`, `BridgePerf.every`, `BridgePerf.set`, `ages`, `agesBase`, `everyBase`, `everyTier2`, tier/status controls.
- `client/inventory/BridgeDeposit.lua`: `poolCache`, `catCache`, `catTypeCache`, `fullCache`, `contIds`, `cacheOn`.
- `client/inventory/BridgeFetch.lua`: `ammoCache`, `invalidateAmmoCache`.
- `client/inventory/BridgeHomeCache.lua`: `HOME_CAP` (400), `HOME_TTL` (120), `builtAt`/`builtSeq`/`builtKey`, `targets`, `items`, `dropEntry`, `invalidate`; consumed by `BridgeFetch.targets` and `BridgeFetch.items`.
- `client/combat/BridgeFight.lua`, `BridgeGunfight.lua`, `BridgeGun.lua`: `reachCache`, `buttstrokeCache`, `hitCapCache`, `meleeCache`, `nearestCache`, `cachedGunItem`, `oursMemo`, `footState`.
- `client/movement/BridgeMove.lua`, `BridgeDoors.lua`, `client/world/BridgeHome.lua`: `nearCache`, `graphCache`, `floorCache`, `includedCache`, `anchorCache`.
- `client/movement/BridgeRoute.lua`: `F.cache` (position-keyed route cache).
- `client/core/BridgeBackup.lua`, `compat/BridgeCompatClient.lua`, `ui/BridgeLooks.lua`, `BridgePregame.lua`, `ui/BridgeAppearance.lua`: `recvCache`, `issuedCache`, `herCachedBody`, `BridgeLooks._cache`, `clothTintCache`, `clothOptionCache`, `itemLabelCache`, `furTagCache`.
- `client/work/BridgeChores.lua`: `statusCache` (2,000 ms TTL), `seatList`, `showerObj`, `bathObj`, `standCache`, `cooldown`.
- `shared/BridgeGunRules.lua`: `gunworksAmmoCache`, `gunworksMagazineCache`, `gunworksSpeedLoaderCache`.
- Shared frame cache: `client/world/BridgeScan.lua` (`frame`, `maxAge`, consumed by `BridgeCallout`, `BridgeAmbient`, `BridgeSocial`, `BridgeMoments`).
- Per-tick memos: `client/world/BridgeSight.lua` (`memo`, `scaleTick`, `byBody`), `client/world/BridgeLight.lua` (`entries`).

Distinguish real caches from weak-key identity/state tables. These are not hit/miss caches unless they store computed results:
`Bridge.checked`, `BridgeParked.locked/extra`, `BridgeGear.attached`, `BridgeKills.pending`, `BridgeGunfight.standHold`, `BridgeInventory.customKeys`, `BridgeInventory.modelDiagKeys`.

State tables are still a memory concern. Add them to the retained-state ledger (below), not the cache ledger.

---

## CACHE LEDGER

Produce one row per cache. A finding that references a cache must point to its ledger row.

| Cache | Owner (file:function) | Key scope | Value stored | TTL driver | Invalidation triggers | Bound (weak / cap / TTL / none) | Callers that reach it | Callers that bypass it | Perf-tier effect | Hit-rate instrument |
|---|---|---|---|---|---|---|---|---|---|---|

Key scope must distinguish at least: per entity, per position, per tick, per snapshot rebuild, per cell, per session, per model, per container.

Rules:
- A position-keyed memo is INEFFECTIVE for moving callers. `BridgeZScan` memo keys include `round2(x)` and `round2(y)`, so a moving caller changes the key on most frames. Classify as INEFFECTIVE only when `zscan status` memo hit/miss confirms it; otherwise mark UNVERIFIED.
- A cache whose lookup allocates tables or closures, or performs Java calls, is part of the cost. Report it.
- A cache that is never populated is a STUB, not a cache. No such stub exists in the current tree; `cachedOutfit` was removed.
- `BridgePerf.on` requires tier >= 1. At tier 0 the body/outfit caches are off. Record this per row.

Cache status values:
- `UNCACHED`: no applicable cache exists.
- `BYPASSED`: an applicable cache exists but this hot path does not use it.
- `INEFFECTIVE`: a cache exists but its TTL, invalidation, key scope, or hit rate makes it behave like uncached.
- `CACHED`: an applicable cache is used and valid. This is not a drain unless the cache itself performs expensive work, allocates heavily, or scans per tick.
- `STUB`: a cache accessor exists but always returns nil or is never populated. No current instance; verify before using this status.
- `GATED`: the cache holds valid data but the accessor only returns it on a narrow tick. Candidate: `currentMemo` compares `memo.tick` to `snap.tick`; whether that starves `cachedBodyVar`, `cachedCompanion`, `cachedRemote`, and `cachedHarmless` at tier 2 is UNVERIFIED and must be measured with `zscan status` memo counters before it is claimed.
- `SUPERSEDED`: a cache exists but a different cache is actually used on the hot path (for example outfit TTL lives in `BridgeMain.outfitCache`, not in ZScan).
- `BYPASSED-BY-DEFAULT-AGE`: a query omits `age` and its tag is missing from `S.TAG_AGE`, so `optsAge` returns 1 and `refreshRefs` re-reads the full zombie list, defeating `S.listAge = 15`.
- `N/A`: the value is live per-frame state, I/O, logging, or network traffic and is not safely cacheable.

---

## RETAINED-STATE LEDGER

Weak-key identity tables and extended-state tables are not caches, but they are memory.

| Table | Owner (file:function) | Key | Metatable | Eviction | Growth bound |
|---|---|---|---|---|---|

Flag unbounded growth keyed by entity, item, or session.

---

## ZSCAN RULES

- `BridgeZScan` is for list, radius, cone, union, and count queries, and for per-tick predicate memoization.
- `BridgeZScan` does not remove per-entity engine callbacks such as `OnZombieUpdate` or `OnZombieDead`. A per-zombie callback is still called per zombie.
- If a per-zombie callback repeats `getVariableBoolean`, `getPersistentOutfitID`, `getModData`, or similar work and an applicable memo/cache exists, classify it as `BYPASSED`, not as "fixed by ZScan".
- If a full zombie/scene scan is driven from an event, check whether `BridgeZScan.find` or `BridgeZScan.near` is the applicable replacement and whether the scan is already indexed.
- Direct `getCell():getZombieList()` on a hot path is `BYPASSED` when a ZScan query exists for that shape.
- A query with no `opts.tag`, or with a tag missing from `S.TAG_AGE`, forces age 1 and a full list rebuild. Treat that as `BYPASSED-BY-DEFAULT-AGE`.
- The degraded mode matters: when `BridgeZScan.enabled` is false or a query returns nil, consumers fall back to `getCell():getZombieList()`. Audit that fallback separately.

---

## CACHE CORRECTNESS

For every cache mentioned, check:
- TTL and expiry behavior.
- Invalidation points, and whether the hot path can read stale data.
- Key scope: per zombie, per car, per seat, per model, per tick, per session, per position.
- Memory bounds: weak keys, size cap, TTL, or unbounded growth.
- Whether `BridgePerf` tiering disables the cache or changes its TTL.
- Whether a cache lookup itself allocates tables/closures or performs Java calls.
- Whether the accessor is reachable on the hot path at all, and whether the caller has a fallback that supersedes it.

A cache declared in a file is not proof of a cache on the hot path. Cite the accessor call site and the miss branch.

---

## FRAME AND EVENT ANALYSIS

These artifacts are mandatory. They catch the aggregate cost that per-feature findings miss.

1. FRAME CALL-GRAPH
For the companion frame entry (`Bridge.onZombieUpdate` -> `runBodyUpdate` -> `updateZombieBody` -> frame body; `runBodyUpdate` is gated by `bodyAiDue`) and every `OnTick` handler, produce:

| Step | Call | Runs every frame? | Gate (constant / `Bridge.every` / `tick %`) | Early-out returns | Downstream skipped |
|---|---|---|---|---|---|

Show which subsystems are skipped by each early return. State the total number of engine/Lua calls per companion frame in follow mode, idle mode, combat mode, task mode, and gun-assigned mode.

2. EVENT FAN-OUT

| Event | Handler count | Unconditional handlers | Gated handlers (N) | Worst per-fire work | Notes |
|---|---|---|---|---|---|

Cover at minimum: `OnTick`, `OnTickEvenPaused`, `OnPlayerUpdate`, `OnZombieUpdate`, `OnPreUIDraw`, `OnPostUIDraw`, `OnPostRender`, `OnRenderTick`, `OnGameStart`, `OnSave`, `OnZombieDead`, `OnZombieCreate`, plus compat-module `OnTick` hooks.

3. PHASE COLLISION

| Gate | Call site | N | Phase / remainder | Ticks that co-fire | Aggregate work on those ticks |
|---|---|---|---|---|---|

List every `Bridge.every(n, phase)` call site and every `tick % n == k` gate. Report periodic spike frames separately from steady-state frames. Do not classify a gate as free because it is "gated"; a high N with several modules aligned is a spike.

4. `Bridge.every` SEMANTICS
State the actual N and the tick alignment. `Bridge.every` is not a per-frame gate and it does not smooth load; it concentrates it.

---

## ALLOCATION AND GC BUDGET

For each hot call, state tables, closures, and formatted strings allocated per invocation, then multiply by invocations per frame.

Examples that must be accounted for:
- `BridgeZScan.near`/`nearUnion`/`cone` allocate `seen` and `cand` in the scan helpers, the result array in `refsOf`, and an adapter table in `toList`. `round2` is arithmetic only; the `string.format` calls in ZScan are diagnostics, not per-query.
- `BridgeScan.build` reuses `entryPool`; it allocates a new entry table only when the pool is exhausted, and clears stale `e.z` for unused entries.
- `BridgeSight` allocates one `{ tick, value }` table per body per tick when night-sight scale is below 1; the `byBody` weak table itself is created once and only replaced by `reset()`.
- `BridgeScan.frame` and consumer functions allocate result lists per call (`f.zombies()`, `f.downed()`); `f.count`, `f.seen`, `f.attackers` do not.

Report any repeating allocation above roughly 100 small tables per second as MODERATE and above 1,000 per second as HIGH. State whether the allocation is per frame, per entity per frame, per query, or per action.

---

## ANTI-PATTERN CATALOG

Search for each of these and report matches that occur on a hot path.

- `for i = 0, list:size() - 1` and `for i = 0, worn:size() - 1`: `size()` is re-evaluated every iteration, adding a Java boundary call per element.
- `pcall(` inside a loop body over zombies, items, or containers (`footBodyOk`, `readOne`, `readPos`, `readAliveHp`, `readBodyVar`, `readHarmless`, `readAction`, `seenBy`).
- Untagged scan calls: `BridgeZS.near(` or `BridgeZScan.near(` with no `opts.tag`. This forces age 1 and a full list rebuild.
- Direct `getCell():getZombieList()` on a hot path where a ZScan query exists.
- `string.format(` in per-query or per-entity code. In `BridgeZScan` the `string.format` calls are diagnostics only; `round2` is arithmetic.
- `getItemByIndex`, `getItems`, `getWornItems`, `instanceof`, `getModData`, `getPersistentOutfitID` in loops.
- `print(`, `log(`, `vlog(` not behind `Bridge.every` or a transition flag.
- Closures or `setmetatable` created per entity or per frame.
- `getFileReader`/`getFileWriter` or network sends on any recurring path.

Logging, file IO, and network sends are never fixed by caching. Report them separately when they occur on a hot path.

---

## SEVERITY RUBRIC

Classify using frequency x input size x per-call cost x allocation/IO/network behavior.

HIGH if any of these are true:
- Runs on `OnTick`, `OnPlayerUpdate`, `OnZombieUpdate`, `OnRender`/`OnPostRender`, or another per-frame event and does more than trivial work.
- Runs per companion, zombie, corpse, item, or container per tick.
- Performs a full inventory, container, zombie, or world scan repeatedly.
- Performs a full inventory scan per round, bullet, or item during reload or combat.
- Creates large Lua tables or many closures every tick or per entity per tick.
- Logs, writes files, or sends network messages from a per-tick or per-round path.
- Is estimated above roughly 1 ms per frame steady state, above roughly 5 ms in a single spike, or above roughly 10% of a 60 FPS frame budget.
- Retains unbounded memory keyed by item, entity, or session.
- Is a cache-bypass on a hot path where the bypassed work is itself expensive (full scan, Java boundary call, closure allocation).

MODERATE if any of these are true:
- Runs several times per second, or on a common action or reload path, and does non-trivial work.
- Does an O(N) inventory or container scan on an event that is not per-frame but occurs frequently.
- Repeats expensive Java/Lua boundary calls such as `instanceof`, `getItems`, `getItemWithIDRecursiv`, `instanceItem`, `getModData`, or script lookups on a common path.
- Creates noticeable temporary tables or closures at a few hundred per second.
- Logs or formats diagnostic strings once per second or once per reload or action.
- Is estimated around 0.2-1 ms per frame, around 1-5 ms per spike, or enough to cause visible GC or log churn.
- Scales linearly with companion count, inventory size, or nearby zombie count in a way that becomes high under realistic load.
- Is cached but the cache is ineffective because its TTL, invalidation, or key scope causes it to be recomputed on the same hot path.
- Is a per-frame callback whose per-entity work is cheap but whose entity count is large (for example `OnZombieUpdate` cache lookups per zombie per frame).

LOW, and therefore omitted:
- One-time startup setup unless it blocks startup for more than 100 ms.
- Rare UI actions.
- Negligible constant work.
- True one-time caches with clear bounds.
- Correctly cached values on a cold path.

---

## SCORING AND BUDGET

For each finding:

Score = Frequency(Hz) x Entities x CostPerCall(ms) x (1 + AllocFactor)

Show all four factors separately so the score can be recomputed. Mark cost and score ESTIMATED unless measured.

BUDGET LEDGER

| Scenario | Sum of HIGH estimates | Sum of MODERATE estimates | Mod budget allocation | Verdict |
|---|---|---|---|---|

State the target: 16.7 ms at 60 FPS, and a mod allocation (for example <= 2 ms steady state). If the sum exceeds the allocation, escalate the largest contributors explicitly. Ten MODERATE findings can be one HIGH frame.

---

## EVIDENCE REQUIREMENTS

For every finding:
- Anchor with file path, enclosing function, and a short unique code snippet.
- Report the line number as observed at audit time. Line numbers drift; the function anchor is primary.
- Name the enclosing function and the event or caller that drives it.
- State how often it runs: per tick, per entity per tick, per reload stage, per round, per inventory change, per action, or one-time.
- State the input size it scales with: items, containers, companions, zombies, body parts, mod items, network messages, etc.
- Identify the expensive operations: full scans, table allocation, closures, string formatting, Java calls, logging, file IO, network sends, or unbounded caches.
- State the existing cache, or state `no applicable cache found`.
- If a cache exists, name it and state why the hot path does or does not use it.
- If a cache is bypassed, cite both the cached alternative and the hot-path call.
- If a cache is ineffective, cite its TTL, invalidation, or key scope.
- State whether `BridgePerf` tier or `BridgePerf.on`/`age`/`every` changes the result.
- Name the scenario from the matrix.
- Give a cost estimate and mark it ESTIMATED, not measured, unless you actually measured it.
- State confidence: high, medium, or low.
- Do not claim a drain without code evidence.
- Do not report a feature as high only because it sounds complex; tie it to frequency and input size.
- Do not report a correctly cached path as a drain unless the cache itself is costly.
- If two modules scan the same radius in the same frame, emit one finding that names both call sites and the overlap.

---

## REQUIRED OUTPUT

Return the artifacts in this order.

1. MEASUREMENT RECORD
Tier, commands run, raw diagnostic output used, and the scenario each was run in.

2. FINDINGS TABLE

| ID | Severity | Feature | File:function (line) | Trigger / frequency | Scales with | Expensive operations | Existing cache / status | Scenario | Score | Why moderate/high | Evidence | Verification | Confidence |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|

3. FRAME CALL-GRAPH

4. EVENT FAN-OUT

5. PHASE COLLISION

6. CACHE LEDGER

7. RETAINED-STATE LEDGER

8. DEGRADED-MODE FINDINGS
Cost when `BridgeZScan.enabled` is false or a query returns nil, per consumer, with the fallback input size.

9. BUDGET LEDGER

10. INSTRUMENTATION GAPS

| Gap | Where the counter should live | Metric it would expose |
|---|---|---|

Every UNKNOWN or INEFFECTIVE finding must name the gap that prevents measuring it.

11. VERIFICATION CRITERIA
Per finding, using existing tools only: the `zscan status` field, the `clock:` fps line, a named selftest (`zscan`, `zsselftest`, `gunselftest`, `targetselftest`, `itemselftest`, and so on), and the scenario from the matrix. No implementation instructions.

12. RE-AUDIT DIFF
If a previous artifact exists, compare by stable finding ID: NEW, RESOLVED, REGRESSED, UNCHANGED. Do not renumber existing IDs.

Finding IDs use the form `PZ-<area>-<nnn>` and are stable across audits.

---

## RULES

- Only MODERATE and HIGH findings.
- No low findings.
- No script edits.
- No speculative API rewrites.
- No recommendations for unrelated refactors.
- If the code path is unclear, say what is unclear and classify only if the evidence supports it.
- Prefer the worst realistic gameplay scenario over average-case assumptions.
- Consider large inventories, multiple companions, large zombie counts, combat reloads, and EFZ/Gunworks ammo lists where relevant.
- Exclude the one-time `TW/Data` load and one-time EFZ grip-target construction unless they cause a measurable startup hitch.
- Search for an existing cache before reporting. Do not recommend a new cache without naming the existing cache or stating that none exists.
- Do not treat weak-key identity/state tables as caches.
- Do not claim ZScan fixes a per-entity event callback; it can only index scans and memoize predicate results.
- Caching does not remove file IO, logging, or network sends. Report those separately if they occur on a hot path.
- Report each cost center once, at the shared helper that pays it, and cross-reference consumers.
- A cache lookup is not free. A position-keyed cache is uncached for a moving caller.
- A cache on a narrow tick is not a cache on the other ticks.
- `BridgePerf` tier 2 is cheapest; tier 0 is heaviest. Normalize or declare.
- `BridgeScan.frame` is a shared cache used by Callout, Ambient, Social, and Moments. Check it before flagging a scan as duplicate.
- Do not present a hypothesis as a proven drain. If the controlling code path is not proven, classify only with the evidence you have and mark confidence accordingly.
- If no finding reaches MODERATE, state that explicitly and return the artifacts with an empty findings table.
