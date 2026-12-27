# A-Life and Companion Body Lifecycle

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the companion body identity model, the ProjectALifeUID sentinel and its dual role, the A-Life executor hooks, multiplayer adoption/release, the exist/inList spawn state, and the SWM-TRIPWIRE / SWM-TRACE log lines. -->

Stay With Me's companion is a **zombie body** that SWM owns, flags, moves, and re-adopts across the multiplayer boundary. Two facts drive almost every bug here: the engine's zombie population and virtualization systems treat her like any other zombie, and her identity is split across three different ids.

## The sentinel rule — read this first

`ProjectALifeUID = "SWM:companion"` (`BridgeCompanion.MASK_UID`) must stay **and** the executor hooks must stay. They are one mechanism in two halves. Removing either half reintroduces companion deletion.

- **Why it protects:** A-Life's `ShellAdapter.clearZone` skips any body with `ProjectALifeUID ~= nil`, and `LoadSafe.plainZombie` returns false for it. Without the sentinel, an A-Life zone clear or load-safe pass deletes her.
- **Why it is dangerous:** A-Life's executor uses `ProjectALifeUID` as the shell's A-Life identity. `"SWM:companion"` is a string with no matching `ProjectALifeGeneration` and no actor record, so the executor classifies her as a stray shell and reaps her.
- **Why the hooks make it safe:** `BridgeALifeCompat` wraps the five executor entry points and returns early for a companion body, so the reap never runs.

A future edit that sees a fake A-Life UID on a body and removes it as "obviously wrong" reproduces the blink. Do not remove it, and do not remove the executor hooks without also re-wrapping `clearZone`, `LoadSafe`, and `AIFence`.

## Three identities

| Identity | Stable? | Use |
|---|---|---|
`getPersistentOutfitID()` | Yes, until the object is reused | Primary identity, stored as `storeId` / `rec.bodyId`. Compare against it. |
`getOnlineID()` | Changes on reuse | Network identity, stored as `onlineId`. A hint, never proof. |
`getID()` | Changes on reuse | Engine object id. Diagnostics only. |

SWM stores `storeId` and `onlineId`. When the engine recycles the object, `storeId` resets to 0 and `onlineId` changes; the logical companion returns later as a new object carrying the original ids. That replacement is the visible "blink."

## Body flags

The flag set is split across two writers. `BridgeCompanion` owns only the sentinel:

| Key | Kind | Written by |
|---|---|---|
`ProjectALifeUID = "SWM:companion"` | modData | `BridgeCompanion.mark` |
`NotAloneBody` | body variable | `BridgeServer` (`setVariable`) |
`SurvivorNPC` | body variable | `BridgeServer` (`setVariable`) |
`notAloneBody` | modData | `BridgeServer` (`getModData().notAloneBody`) |

`BridgeCompanion.mark` refuses to overwrite a `ProjectALifeUID` that is already set to another non-empty value, and is idempotent when it is already `SWM:companion`. `unmark` clears only the sentinel. `mark` does **not** set `NotAloneBody`/`SurvivorNPC`; do not claim it does.

`BridgeCompanion.masked(fn, ...)` temporarily sets the sentinel on every known companion body around an A-Life call, then restores the previous value, so A-Life sees them as foreign during that call. It restores only entries it changed to `MASK_UID`, and rethrows on error.

`BridgeCompanion.isBody(z)` is the recognizer: `Bridge.body`, the scan cache, then `deepIdentity` (body variable, modData, then `BridgeCompat.isOurBody` / `BridgeServer.isCompanionBody` / `Bridge.isCompanion`). `bodies()` merges `Bridge.body`, `BridgeServer.bodies`, and a cached `BridgeZScan`/zombie-list scan refreshed every 2 s.

## Executor hooks (the critical block)

Installed in `BridgeALifeCompat.install()` when `alife` exists. Each returns early for a companion body:

| Function | Label | Companion result |
|---|---|---|
`Executor.observe` | `alife.executor.observe` | `nil` (never observed) |
`Executor.readIdentityData` | `alife.executor.id` | `nil` (no identity) |
`Executor.adopt` | `alife.executor.adopt` | `false, "bridge_companion"` |
`Executor.reapStray` | `alife.executor.stray` | `false, "bridge_companion"` |
`Executor.killLocal` | `alife.executor.kill` | `false, "bridge_companion"` |

Other hook families exist for identity/targeting, perception, horde, shell lifecycle, and Jimmy's shared data. When adding one, follow the return contract: `observe`/`readIdentityData` → `nil`; `adopt`/`reapStray`/`killLocal` → `false, "bridge_companion"`; `cleanupShell`/`scrubShell` → `true`; `scrubForTurn` → `0`; `dehydrate`/`release`/`parkForOwner` → `false`.

Hook helpers: `installOne` skips a non-table module (`"absent"`) or non-function member (`"missing"`), and wraps once per label in `M.wrapped`; `hookFirst`/`hookSecond` intercept when the named argument is a companion body; `hookMasked` calls the original inside `BridgeCompanion.masked`. Missing functions are recorded in `M.missing` and reported by `M.status()`.

## Install lifecycle and rescue

`BridgeALifeCompat` installs on `Events.OnGameStart`, `Events.OnServerStarted`, and every 600 ticks on `Events.OnTick`. `M.install` is idempotent — a label already in `M.wrapped` is not wrapped again — and every call site is `pcall`-wrapped.

`M.rescue(body)` clears leftover A-Life state on a companion body: cancels bites and aggro (`cancelBite`, `stopAggro`, `release`, `endChase`, `dropSprint`, `dropLunge`), clears `RESCUE_FIELDS` from modData, clears the horde chase/lunge markers, resets bite bump variables and `BumpDone`/`BumpAnimFinished`, clears `getEatBodyTarget`, and removes any early `Executor.strays[body]` entry.

## The removal chain (why she was deleted once)

```
ALifeAIFence sweep
  -> executor.observe(shell)
     -> readIdentityData -> "SWM:companion", nil
     -> adopt -> no record -> reason = "no_record"
     -> reapStray -> scrubBody -> AIFence.releaseBody (clears equipment/animation)
                  -> removeFromWorld / removeFromSquare
  -> engine recycles the object: clearVariables() wipes NotAloneBody/SurvivorNPC,
     persistent outfit id resets to 0, new online id assigned
  -> client sees reusedBody (was=<id>, now=0), releases, re-adopts the new object
```

This is why the five executor hooks exist. It was **not** the A-Life horde, SWM's server respawn, SWM's `sweepStaleBodies`/`restartPass`, or base-game virtualization — virtualization is the consequence (it recycles the object after A-Life removes her), not the cause.

## Multiplayer body lifecycle

**Server authority.** `BridgeServer.tick` runs `sweepStaleBodies("tick")` every 60 ticks and `restartPass()` every 30. `Commands.spawn` creates a body, accepts it only if marked with a unique persistent outfit id, applies companion flags, records `rec.bodyId`/`rec.onlineId`, and sends `spawned`. `currentBody` returns the cached body when it still matches `rec.bodyId`, is alive, and `isExistInTheWorld()`; otherwise it looks the body up by identity and re-marks it (`kept by identity`). `Commands.respawn` refuses to remove a live body (`respawn refused`) and re-sends `spawned`; otherwise it removes and respawns.

**Client.** `Bridge.adoptServerBody(zombie)` clears caches, sets `Bridge.body`, re-applies outfit/inventory, and marks her. `reusedBody(z)` is true when `Bridge.touched[z] ~= z:getPersistentOutfitID()`. `aliveUncached()` checks `NotAloneBody`, then `modData.notAloneBody`, then the persistent outfit id against `Bridge.store.bodyId`. `lostBodyCheck()` asks for a respawn when she is not alive and not in the client list; `failSafeRespawn(why)` puts her back at the player.

**`Bridge.body = nil` sites:** `onZombieUpdate` reused path, `release`/`unmark`, `clear.ownRemoved`, `clear.dying`, `clear.gone`, `clear.died`, `clear.lose`, `failSafe.clear`, and end-of-session cleanup. Each clears for a different reason; when debugging "she vanished," identify *which* site ran.

## The `exist=false inList=true` trap

`isExistInTheWorld()` is `square ~= null and square.getMovingObjects().contains(this)`. A freshly spawned zombie is in `getCell():getZombieList()` but `this.square` is still null until `IsoMovingObject.update()` sets `this.square = this.current`. So `exist=false inList=true` is **normal immediately after spawn** and must not be used as a spawn-time validity check.

`setCurrentSquareFromPosition()` sets `this.current`, not `this.square`; it does not make `isExistInTheWorld()` true. `setSquare()` sets `this.square`. `setMovingSquare()` maintains the square's moving-objects list.

## Optional-module guard

Never index an optional module without an existence guard:

```lua
if type(optional) == "table" and type(optional.Service) == "table" then
```

Never `if type(optional.Service) == "table" then` — it throws `attempt to index a nil value` when the module is absent. This applies to `ProjectALife`, `ProjectALifeJimmy`, `ALifeStayWithMeCompat`, Bandits, and any third-party table, at every level of `install()`.

This shipped once: three new hook blocks copied the inner check without the outer guard, and every install tick threw for users without A-Life. It is fixed, and the rule exists because of it. The full guard rule and release test are in `rules/compat.md` and `rules/edit-gate.md` **Execution Order** (Verify).

## Log lines

**Server `[SWM-TRIPWIRE]`:**

```
[SWM-TRIPWIRE] side=server event=<event> storeId=<pid> onlineId=<oid> id=<engine id> exist=<bool> inList=<bool> state=<action state> reason=<...> caller=<function>
```

Events include `currentBody_enter`/`currentBody_lost`, `kept by identity`, `spawn_enter`, `respawn_enter`/`respawn refused`, `removeBody`, `releaseBody`, `forget`, `staleRemoveBody`, `sweepStale`, `restartPass`, `despawn`, `respawn`, and the A-Life attempts `dehydrate`, `cleanupShell`, `scrubShell_skip`, `executor_release`, `parkForOwner`, `clearZone_except`, `scrubForTurn_skip`.

`currentBody_lost` is deduplicated in memory by `BridgeServer.lostLogged[who]`: it logs once per player per lost `rec.bodyId`. The marker clears when `currentBody` finds the body again (reclaim) and when `rec.bodyId` is nil. So a repeated `currentBody_lost` line for the same player and body id means the body was lost again after a successful reclaim; a missing repeat does **not** mean the loss stopped.

**Client `[SWM-TRACE]`:**

```
[SWM-TRACE] t=<tick> ev=<event> store=<pid> sid=<pid> oid=<oid> id=<engine id> sq=<has current square> ex=<isExistInTheWorld> dead=<bool> body=<has Bridge.body> <extra>
```

Events include `alive.nil`/`alive.dead`, `release`, `reusedBody` (`was`/`now`), `adopt.enter`/`adopt.set`, `onZombieUpdate.reused`, the `clear.*` family, `failSafe.enter`/`failSafe.clear`, and `lostBody.enter`/`lostBody.ask`.

**Reading a blink:** find `reusedBody` and its `was`/`now` (`now = 0` means the engine reset the object). Then check for a server `SWM-TRIPWIRE` removal line with the same `storeId` — its `caller` names the remover; if there is none, the remover is outside the instrumented paths. Then check `adopt.enter`/`adopt.set` for the replacement id, and `lostBody.ask` for whether the client asked for a respawn.

## Hard rules

1. **The sentinel and the executor hooks are one mechanism.** Keep both. Removing `ProjectALifeUID` reintroduces zone-clear deletion; removing the hooks reintroduces executor reaping.
2. **`BridgeCompanion.mark` sets only `ProjectALifeUID`.** `NotAloneBody`, `SurvivorNPC`, and `modData.notAloneBody` are set by `BridgeServer`. Do not attribute all four to `mark`.
3. **Never index an optional module without the outer `type(module) == "table"` guard.**
4. **`exist=false inList=true` is normal after spawn.** Do not reject a body on `isExistInTheWorld()` at spawn time.
5. **`getPersistentOutfitID()` is the primary identity.** `getOnlineID()` and `getID()` change on object reuse; never use them as proof of identity.
6. **When she vanishes, name the `Bridge.body = nil` site.** "She disappeared" is not a diagnosis; the clearing site is.
7. **Add a new A-Life hook only with the outer guard, an `isBody` check on the correct argument, the documented return contract, and a `M.selftest` check that passes with the module absent.**
8. **Do not guess a removal path.** If no instrumented line matches, add a wrapper at the suspect path before changing behaviour.
9. **`currentBody_lost` is deduplicated.** `BridgeServer.lostLogged` holds one body id per player; do not remove it without replacing the dedup, or the tripwire returns to one line per tick.
