# Home Chores Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the home-chores brain: the chore row table, the scan, the candidate ranking, idle behaviour, cooldowns, blacklist, and the chore commands. -->

## Existing Home Chores System (Mandatory)

`BridgeChores` (`client/work/BridgeChores.lua`, 3,151 lines) is the **policy** layer that decides what she does while in `home` mode. It owns no movement, no walker, and no timer of its own: every action starts an existing owner — `BridgeTask`, `BridgeShower`, `BridgeExercise`, `BridgeDeposit` — and movement reuses `Bridge.target`/`BridgeMove`.

| Axis | Owner |
|---|---|
| Enable | `BridgeChores.arm()`, `disarm()`, `isArmed()` |
| Tick | `BridgeChores.tick(body)` — the single per-tick entry |
| Chore table | `ROWS` — one entry per chore with `kind`, `group`, `flag`, `cooldownH`, `weight`, `idle` |
| Chore ids | `BridgeData.CHORE_IDS`, `CHORE_SET`, `CHORE_DEFAULT_ON`, `CHORE_LABELS` |
| On/off and visibility | `BridgeData.choreOn(store, id)`, `BridgeData.workShown(store, group)`, `Bridge.setChore(id, on)` |
| Scan | `scanStep`, `scanRow`/`scanCount`, `SCAN_ROWS`, `SCAN_CHUNK` |
| Ranking | `candidates(body)` with `compareCands`, `lastRow` anti-repeat |
| Start | `startRow(body, cand, h, quiet, chore)` |
| Idle | `idleTargets(body, h)` with `IDLE_ORDER`/`IDLE_WEIGHT` |
| Deposit hook | `startDeposit(body, h, now, force)` |
| Cooldown / retry / backoff | `S.cooldown`, `S.retry`, `S.fails`, `backoff(n)`, `S.blacklist` |
| Feedback | `noteManualStop(kind)`, `noteAbort(kind)`, `noteSeat(x, y, z)` |
| Status | `statusText()`, `status(id)`, `runnable(id)`, `cooldownLeft(id)`, `isRunning()`, `diag()` |
| Debug | `debugLine`, `debugText`, `debugReset`, `debugClearBlacklist`, `debugRescan`, `debugCancel`, `debugForce`, `debugNext`, `debugTargets`, `chunkDump` |
| Command entry | `BridgeChores.command(parts)` |
| Other | `invalidate()`, `clearStatus()`, `selftest()` |

### The chore table

Each `ROWS` entry names the `BridgeTask` kind it starts, plus a group and cooldown. The full id set is `BridgeData.CHORE_IDS`:

`tend`, `harvest`, `animals`, `troughs`, `clean`, `yard`, `chop`, `deposit`, `closeWindows`, `closeCurtains`, `corpses`, `wash`, `shower`, `bath`, `exercise`, `sit`, `read`, `brush`, `smoke`, `roam`.

Rows marked `idle = true` (`sit`, `read`, `exercise`, `wash`, `shower`, `bath`, `brush`, `smoke`, `roam`) are the fillers used when no need row is available. The rest are need rows driven by the scan. The `clean` row starts `BridgeTask.kinds.cleanUp`; that job's kinds, tools, fluids, and scrub loop are owned by `rules/cleaning.md`.

### Verified behaviour

- **Chores only run in `home` mode.** `tick` returns immediately unless `Bridge.mode == "home"`; leaving home clears `running`/`waiting` and drops `pendingStart`.
- **There must be a home.** No home, or no `BridgeHome.anchor` for her floor, sets mode `wait` and clears the running job.
- **Decision cadence is fixed.** `DECISION_GAP` (one game hour) between need decisions, `IDLE_GAP` (75 min) between idle decisions; both reset to 0 when an idle action is cancelled by a real need.
- **Ranking is one comparator.** `compareCands` orders by `group`, then `weight` descending, then `need` descending, then same-building, then distance. `candidates` also demotes the previous row when it has no new need, to avoid repeating the same chore forever.
- **The scan is incremental.** `scanStep` advances one `SCAN_ROWS` row per `SCAN_CHUNK` ticks; `scanReady` is set only once the scan completes. Idle behaviour is gated on `scanReady` so it does not pre-empt a real need.
- **A start has four results.** `BridgeTask.start` returning `started` sets `running`; `fetching` sets `waiting` (the home fetch is pending); `busy`/`no body`/`not drivable`/`unknown job`/`disabled` abort quietly; anything else counts a failure and invalidates the row.
- **Failure backoff doubles and caps.** `backoff(n)` is `START_FAIL * 2^(n-1)` capped at `START_FAIL_CAP`; a blacklist lasts `BLACKLIST` (45 min).
- **A manual stop is honoured for 3 hours.** `noteManualStop` sets a 3-hour cooldown; `noteAbort` sets a 15-minute retry.
- **Deposit is special-cased before ranking.** `startDeposit` runs first each decision and requires: enabled, on, inside home, at least one mark, something storable, and either full or off cooldown.
- **A seat is remembered.** `noteSeat` records `x:y:z`; a repeated sit prefers the known seat.
- **`playerBusy` pauses chores.** A player inventory transfer or action sets `playerBusyUntil` four game-hours ahead, and chores pause.

### Rules

1. **Chores decide; they never walk.** Do not add a walker, timer, or state machine to `BridgeChores`. Start an existing `BridgeTask` kind or call the owning module (`BridgeShower`, `BridgeExercise`, `BridgeDeposit`).
2. **A new chore is a `ROWS` entry plus a `CHORE_IDS` entry plus a `KIND_ROW` entry.** All three, in the same change, and the kind must already exist in `BridgeTask.kinds`. A row whose `kind` is not a real kind is a dead chore.
3. **`ROWS` is the only chore table.** Do not add a second list, a second weight, or a parallel cooldown. `CHORE_DEFAULT_ON` decides the default, not the row.
4. **Group visibility is upstream of the row.** `shown(row.group)` and `on(id)` both gate a candidate; a chore that never fires is usually a hidden group, not a ranking bug. Check `BridgeData.workShown` first.
5. **Do not reorder by editing `compareCands` casually.** Group, weight, need, same-building, distance is the contract; changing one term reorders every chore.
6. **Cooldowns are game-time, not wall-clock.** `S.cooldown` and `S.retry` store `Bridge.time`; a fix that uses real time will misbehave under fast-forward.
7. **The scan gate is real.** Idle actions require `scanReady`; a change that starts an idle action before the scan completes steals a pending need.
8. **Debug through `command`, not by editing.** `chores status`, `chores debug <id>`, `chores rescan`, `chores force <id>`, `chores cancel`, `chores next`, `chores targets <id>`, `chores blacklist clear` exist so a "she never does X" report does not become a code read. `statusText()` reports the running row, the waiting row, and the blacklist.
9. **`noteManualStop` is a contract, not a suggestion.** When the user stops a chore, call it; otherwise the chore restarts after the decision gap and looks like disobedience.
10. **Report a chore change with the row id, the cooldown/retry delta, and the ranking position before and after.** A change to `ROWS`, `candidates`, or `compareCands` that does not name all three is incomplete.
11. **`BridgeChores` is not `BridgeTask`.** Chores choose; `BridgeTask` executes. A chore that starts the wrong kind is a `ROWS` bug; a kind that fails is a `BridgeTask` bug. Name which before proposing anything.
