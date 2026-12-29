# Doors and Windows: Tracking, Closing, and Settings

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of door/window records, closing policy, constants, regression checks, and window handling. Movement/footwork/follow motion and the Mode A/B/C movement edit contract remain in rules/movement.md; door edits follow that contract and its edit blacklist. -->

### Door Tracking and Closing System (Current Behavior)

Covers the door record, adoption, close-decision, and close-execution system in `client/movement/BridgeMove.lua`. It does not replace the existing `BridgeDoors` opening/route notes or the `doorStep`/`openAhead`/`glassStep` blacklist entries.

#### Current option and follow gate

Door modes: `off`, `opened`, `all` (`BridgeData.DOOR_MODES`). `followDoorModeOf(rec)` reads `rec.followDoorMode`; legacy `rec.followCloseDoors`: true → `opened`, false → `off`, absent → `DEFAULT_FOLLOW_DOOR_MODE` (`opened`). `workDoorModeOf(rec)` reads `rec.workDoorMode`, default `DEFAULT_WORK_DOOR_MODE` (`all`). F8 Settings `Doors` card has `OptDoorFollow`/`OptDoorWork` under `SettingsDoors`.

`BridgeMove.doorCloseMode()` returns `"all"` when `BridgeData == nil`, `BridgeData.followDoorModeOf(Bridge.store)` when `Bridge.follow == true`, otherwise `BridgeData.workDoorModeOf(Bridge.store)`.

`BridgeMove.closeBehind(body)` begins with:

```lua
local mode = BridgeMove.doorCloseMode()
if mode == "off" then
    BridgeMove.opened = {}
    BridgeMove.doorUse = {}
    BridgeMove.doorLoopDoor = nil
    BridgeMove.doorLoopUntil = nil
    return
end
if mode == "all" then BridgeMove.rememberDoorNear(body) end
```

- `off`: clears `opened`, `doorUse`, `doorLoopDoor`, `doorLoopUntil`; returns before `rememberDoorNear`; `keepOpenDoors`/`doorState` stay.
- `all`: calls `rememberDoorNear`; closes tracked doors only via `passed`; `back` disabled.
- `opened`: skips `rememberDoorNear`; removes `rec.byHer ~= true` as `left open: not her open`; closes her-opened via `passed`/`back`.
- Non-follow (`Bridge.follow == false`) uses work mode; `BridgeTask.start` sets false, so work/home/wait/rest use it.
- Defaults: follow `opened` (her-opened only); work `all` (her-opened and already-open walked-through doors).

#### Call sites

`BridgeMove.closeBehind(body)` is called from `BridgeRoute.jobPath`, `BridgeChores`, `BridgeTask.update`, and `BridgeBodyAI` every 5 zombie ticks (`zombieTicks % 5 == 0`); changes affect all four.

#### Door records

`BridgeMove.opened` is an array of records with a maximum of 4 entries; adding a fifth removes the oldest.

`BridgeMove.rememberDoor(body, door, kind, cells, north)` creates a record with:

| Field | Meaning |
|---|---|
| `door` | Door object. |
| `kind` | `single`, `double`, or `garage`. |
| `cells` | Door cells and opposite cells. |
| `north` | Whether the door edge is horizontal. |
| `tick` | `Bridge.time` when the record was created. |
| `keepOpen` | Whether the door is marked keep-open. |
| `edge` | `cells[1].y` for north doors, otherwise `cells[1].x`. |
| `side` | `DOOR.doorSide(rec, body:getX(), body:getY())` at creation. |
| `cx`, `cy` | Door center. For north doors `cy = edge`; otherwise `cx = edge`. |
| `byHer` | `true` when she opened the door through `BridgeMove.openDoor`; `false` when adopted already open by `rememberDoorNear`. |

Runtime fields added later: `retryAt` (time before which the record is not retried), `walkedLogged` (walked-away log written), `wait` (last `DOOR.closeWait` reason), `skipKind` (last skip reason), `ignoredLogged` (ignored log written).

#### rememberDoor

`BridgeMove.rememberDoor(body, door, kind, cells, north, byHer)`:

- Creates the record with `tick = Bridge.time` and `byHer = byHer == true`.
- Tracks `BridgeMove.doorUse[door]` in a 600-tick window; if the same door is remembered 4 or more times, sets `BridgeMove.doorLoopDoor`, sets `BridgeMove.doorLoopUntil = Bridge.time + 900`, and logs `door loop guard at x,y n=N`.
- Sets `keepOpen = true` when `BridgeMove.keepOpenDoors[door] == true`, or when `BridgeTask.active` and `BridgeTask.kind == "openDoors"`.
- Removes any existing record for the same door, appends the new record, trims the list to 4, and logs `door opened: <kind> at x,y, N parts`.

#### rememberDoorNear

`BridgeMove.rememberDoorNear(body)` scans only `body:getCurrentSquare()` on the same z. For each `DOOR.isDoor(object)` that `IsOpen()`, not already in `BridgeMove.opened`, and not `BridgeMove.doorIgnored(object)`, calls `BridgeMove.rememberDoor(body, anchor, kind, cells, north, false)` and logs `door adopt at x,y d=... body=...`.

Passive adoption: adopts open doors on her current square with `byHer = false`; runs inside `closeBehind` only in `all` mode.

#### openDoor

`BridgeMove.openDoor(body, object)`: if already open, returns true without `rememberDoor`. Otherwise checks barricade, lock, key, room, obstruction, calls `BridgeMove.toggleDoor`, and only after success records via `BridgeMove.rememberDoor(body, anchor, kind, cells, north, true)` when `doorCloseMode() ~= "off"`. `BridgeMove.doorStep` logs `door opened by hand after N ticks`.

#### Door constants

| Constant | Value | Meaning |
|---|---:|---|
| `DOOR.FORGET` | `6000` | Record timeout; older is removed as `left open: timeout`. |
| `DOOR.BACK` | `180` | Ticks before the `back` close path becomes eligible. |
| `DOOR.PASSED` | `0.5` | Minimum distance past the door edge to count as `passed`. |
| `DOOR.EDGE` | `0.4` | Used by `DOOR.doorwayBusy`. |
| `DOOR.REACH` | `4.5` | Maximum distance for the close path; not interaction range. |
| `DOOR.BACK_OFF` | `1.2` | Minimum distance from the door for the `back` path. |
| `DOOR.WAIT_PLAYER_BEHIND` | `1.0` | Player-behind wait radius. |
| `DOOR.WAIT_PLAYER_AT_DOOR` | `1.0` | Player-at-door wait radius. |
| `DOOR.WAIT_GOAL` | `2.0` | Goal-behind wait radius. |
| `DOOR.WAIT_OWN_BEHIND` | `2.0` | Other companion behind wait radius. |
| `DOOR.WAIT_OWN_AT_DOOR` | `1.5` | Other companion at-door wait radius. |
| `DOOR.RETRY` | `60` | Retry delay after walked-away or close-wait. |
| `DOOR.ACT_MAX` | `150` | Maximum door action lifetime. |
| `DOOR.SOUND_RADIUS` | `10` | Door sound radius. |
| `DOOR.SOUND_GAIN` | `0.7` | Door sound gain. |

Door action timing: single open 10 ticks / close 4 (`DOOR_HAND`); double or garage open 16 / close 8 (`DOOR_HAND_BIG`); after completion open 6 / close 4 (`DOOR_AFTER`).

#### closeBehind decision order

`mode = BridgeMove.doorCloseMode()` is resolved first. `off` clears `opened`, `doorUse`, `doorLoopDoor`, `doorLoopUntil` and returns. `all` calls `rememberDoorNear(body)`; `opened` skips it. Then for each record in `BridgeMove.opened`:

1. `open` is checked with `rec.door:IsOpen()`.
2. `side, off = DOOR.doorSide(rec, bx, by)`.
3. `passed = side ~= rec.side and off >= DOOR.PASSED`.
4. In `opened` mode, `rec.byHer ~= true` records are removed before the loop, logged `left open: not her open`.
5. Skip checks: `skipRoute` (`routeDoor == rec.door` and not `passed`); `skipJob` (`jobDoor == rec.door`); `skipKeep` (`rec.keepOpen == true` and open and `BridgeMove.doorStillNeeded`).
6. Removal checks: not open → `closed by someone else`; `Bridge.time - rec.tick > DOOR.FORGET` → `left open: timeout`; `abs(bz - rec.cells[1].z) >= 0.5` → `left open: other floor`; `DOOR.doorReach(rec, bx, by) > DOOR.REACH` → `retryAt = Bridge.time + 60`, log walked away once, keep record.
7. Close eligibility:

```lua
local back = false
if side == rec.side and off >= DOOR.BACK_OFF then
    if rec.byHer == true then
        back = (Bridge.time - rec.tick) >= DOOR.BACK
    else
        back = mode == "all"
    end
end
if (passed or back) and BridgeMove.doorAct == nil
    and Bridge.time >= (rec.retryAt or 0)
    and not BridgeMove.holdDoors then
```

8. Guards: `alone inside` — `passed` and player on `rec.side` within 2.5 tiles → remove as `left open: alone inside`; `last exit` — `BridgeMove.doorSealsHerIn(rec, body)` (bypassed when `Bridge.follow == true`) → remove as `left open: last exit`; `DOOR.closeWait` — if a reason returns, log once, set `rec.wait`, defer; else `BridgeMove.startDoorAct(body, "close", rec.door, rec, rec.cx, rec.cy, passed)`.

#### passed and back

`passed`: opposite side of the door from `rec.side`, at least 0.5 tiles off the door edge. `back`: same side as `rec.side`, at least 1.2 tiles off, within `DOOR.REACH`; it does not require passing through. `rec.byHer == true` requires at least 180 ticks since `rec.tick` in both `opened` and `all` modes. `rec.byHer == false` (adopted already-open door) is `all` mode only and closes immediately when same side and at least 1.2 tiles off. `opened` mode removes non-`byHer` records before the loop.

`BridgeMove.closeNow` logs `closed behind` when `passed` is true and `closed, did not go through` when `passed` is false (the `back` path).

#### DOOR.closeWait

`DOOR.closeWait(rec, body, passed)` returns a reason or nil: `player behind` (`passed`, player on `rec.side`, doorway or within 1.0); `player at door` (not `passed`, doorway or within 1.0); `goal behind` (`passed`, goal on `rec.side` within 2.0); `<companion> behind` (`passed`, another companion on `rec.side` within 2.0); `<companion> at door` (not `passed`, another companion within 1.5); `doorway busy` (`DOOR.doorwayBusy`). A reason defers; `closeNow` sets `rec.retryAt = Bridge.time + 30` during close.

#### doorSealsHerIn and roomExitCount

`BridgeMove.doorSealsHerIn(rec, body)` returns `BridgeAreaScan.roomExitCount(body, rec.door) == 0`. `BridgeAreaScan.roomExitCount(body, skipDoor)` reads `room.exits` from the body's current room, excludes `skipDoor` via `IsoRoomExit:getDoor(cell)` or matching square coordinates, and returns the count; `-1` if body square, room, or exits is missing. In `closeBehind`, the `doorSealsHerIn` guard is bypassed when `Bridge.follow == true`; it still runs in work mode.

#### closeNow

`BridgeMove.closeNow(body, rec, passed)` finds the record in `BridgeMove.opened`; ignored → removes/logs; not open → removes as `closed by someone else`; `DOOR.closeWait` again → on reason sets `rec.retryAt = Bridge.time + 30`, returns reason; single door obstructed → false; calls `BridgeMove.toggleDoor`; success logs `closed behind` if `passed` else `closed, did not go through`, increments `BridgeMove.closeStats.closed`, calls `BridgeDoors.relatch` if available; removes record; logs `door <why>: <kind> at x,y`.

#### toggleDoor

`BridgeMove.toggleDoor(body, door, kind)`: double doors reject on `IsoDoor.isDoubleDoorObstructed(door)`, use `IsoDoor.toggleDoubleDoor`; garage reject if a car is in the doorway, use `IsoDoor.toggleGarageDoor`; single unlock barricades if possible, use `door:ToggleDoor(actor)` if the player is near, else silent toggle plus `DirtySlice`, `RecalcLightTime`, `InvalidateSpecialObjectPaths`, `ToggleDoorSilent`, `RecalcProperties`, `syncIsoObject`, `OnContainerUpdate`, `invalidateRenderChunkLevel`. Plays door sound if state changed and the game did not already; logs `toggleDoor kind=... open=... wasOpen=... far=... engineSound=... sound=... at=x,y`; updates `BridgeMove.doorState[dkey] = { open = not wasOpen, at = Bridge.time }`; returns false if state unchanged.

#### startDoorAct and doorStep

`BridgeMove.startDoorAct(body, want, door, rec, fx, fy, passed)` refuses if `BridgeMove.doorAct ~= nil`, `door == nil`, or `BridgeFight.target ~= nil`; creates `BridgeMove.doorAct` with `want`, `door`, `kind`, `rec`, `fx`, `fy`, `passed`, `t0`, `lastFrame`.

`BridgeMove.doorStep(body)` times out after 10 frameless ticks or `DOOR.ACT_MAX`; stops path; faces door; waits hand delay (single open 10/close 4, double/garage 16/8); logs `door reach: <want> <door> reach=...` once; calls `openDoor`/`closeNow`; on wait reason sets `rec.retryAt = Bridge.time + 30`, clears `doorAct`, logs `close_wait`; waits `DOOR_AFTER` ticks before clearing `doorAct`.

#### Door mode transitions and stale state

For every mode switch (follow/work, `followDoorMode`/`workDoorMode`, despawn), before editing state, read the current owner and verify what happens to existing `BridgeMove.opened` records; fields cleared/preserved (`opened`, `keepOpenDoors`, `doorUse`, `doorLoopDoor`/`doorLoopUntil`, `doorState`, `closeStats`); removal order vs guards; and the exact log for each removal/close/skip. Verify despawn mode and whether `Bridge.follow` is valid there (despawn does not read it; `BridgeTask.closeOpenedDoors` reads `BridgeMove.doorCloseMode()`). Record the result in the final report; do not emit it before editing.

#### Current behavior matrix

| Situation | Current behavior |
|---|---|
| Follow `opened` (default) | No adoption; her-opened close via `passed`/`back`; non-`byHer` removed `left open: not her open`. |
| Follow `off` | Clears `opened`, `doorUse`, `doorLoopDoor/Until`; returns; no adoption/closing. |
| Follow `all` | Adopts open doors on her current square; closes her-opened via `passed` or `back` after 180 ticks, adopted via `passed` or immediate `back`. |
| Work/home/wait/rest/jobs | `Bridge.follow == false`; `workDoorMode` default `all`. |
| Opened by her / already open on her square | `openDoor` records `byHer=true` after `toggleDoor` (mode ≠ `off`); `rememberDoorNear` adopts `byHer=false` only in `all`. |
| Never passed through | `opened`: her-opened may `back` (180 ticks, same side, ≥1.2 off, ≤4.5); `all`: her-opened `back` after 180 ticks, adopted `back` immediately. |
| Passed through | Closes via `passed` from up to 4.5 tiles. |
| Closed by someone else / ignored | Record removed / removed and logged. |
| `skipRoute` / `skipJob` / `skipKeep` | Route door before passing / current job door / keep-open still needed. |
| `alone inside` / `last exit` / `closeWait` | Removed `left open: alone inside` / `left open: last exit` (work mode; follow bypasses `doorSealsHerIn`) / wait defers. |
| Explicit `closeDoors` job | Separate `BridgeTask` path; not `closeBehind`. |


#### Door invariants (hard rules)

1. Opener tracking is `rec.byHer` (`true` only via `BridgeMove.openDoor`; `false` when `rememberDoorNear` adopts an already-open door). Never add another source field or infer opener identity.
2. Defaults: follow `opened` (her-opened only); work `all` (her-opened and already-open passed doors); never describe one as the other.
3. `back`: `rec.byHer == true` in `opened` or `all` after 180 ticks; `rec.byHer == false` in `all` immediately; same side, ≥1.2 off, within `DOOR.REACH`. `opened` removes non-`byHer` records before the loop.
4. `doorSealsHerIn` is bypassed in follow mode (`Bridge.follow == true`); `alone inside` still runs whenever `closeBehind` runs. In work mode `doorSealsHerIn` still runs.
5. `door opened` is logged for hand-opened (`byHer=true`) and adopted (`byHer=false`) doors; `rec.byHer` distinguishes them. `closed behind` = `passed`; `closed, did not go through` = `back` (`opened` her-opened; `all` her-opened after 180 ticks or adopted immediately).
6. `BridgeMove.opened` holds at most 4 records; older linger until timeout/removal. `BridgeTask.start` sets `Bridge.follow=false`; `closeBehind` has four call sites.
7. Do not assume one open/close path covers all jobs. Direct toggle paths: `U.doorSpec.finishAct`, `BridgeTask.closeOpenedDoors`, `BridgeMove.closeNow`, `BridgeMove.openDoor`; each calls `BridgeMove.toggleDoor` without `passed`/`back`/guards. `holdDoors` is set by explicit `openDoors` jobs and `BridgeDeposit`; `lootArea` does not set it.
8. **Despawn sweep:** `Bridge.despawn` calls `BridgeTask.closeOpenedDoors` only when `not Bridge.mp` and `Bridge.alive()`. Modes via `doorCloseMode()`: `off` clears `opened`, returns 0; `opened` removes non-`byHer` unclosed, closes `byHer`; `all` close-all. Walks `opened` backward; keeps open/non-dead/non-obstructed/non-barricaded doors on the owner's square/opposite; removes dead/blocked/non-open records; toggles others via `toggleDoor`; logs `despawn close sweep n=%d kept=%d` (BridgeLog on) for non-off. Ignores `Bridge.follow`, `passed`, `back`, guards; only `opened` touched (`keepOpenDoors`, `doorUse`, `doorIgnore`, loop guard, `doorState`, `closeStats` untouched).

#### Window handling

Windows use the same `BridgeMove.doorCloseMode()` as doors; there is no separate window setting. `BridgeMove.noteWindowOpened(body, object, behind, byHer)` tracks in task mode, home mode, and follow mode when mode is not `off`; `opened` tracks only `byHer=true`, `all` tracks both; explicit `closeWindows` task tracks regardless. `BridgeMove.openWindows` records `byHer` and `behind`. `BridgeMove.closeWindows` clears on `off`, removes non-`byHer` without closing in `opened`, closes both in `all`, and bypasses the mode filter for explicit `closeWindows` tasks. Existing `crossed`/`near <= 2.0`/`goalAway`/`holdDoors`/`openingWay`/`pendingClimb`/`cross`/same-z guards remain. `BridgeBodyAI` calls `closeWindows` every 5 ticks; `BridgeRoute.jobPath` and `BridgeChores` also call it. `noteWindowOpened` is called with `byHer=true` when she opens a window (`handleObstacle`, `BridgeRoute` open path) and `byHer=false` when she climbs through an already-open window (`handleObstacle`, `BridgeRoute` reuse-arrived-window, `climbStep`).


#### Door regression additions

| Setup | Action | Expected state | Expected log line |
|---|---|---|---|
| real save legacy/default | open Settings/start follow | real default, no first-option fallback | existing save/settings log |
| direct job door target | `U.doorSpec.finishAct` open/close | toggle succeeds; no `closeBehind` cleanup | `toggleDoor kind=...` |
| follow `all`, open door on her square | walk away | adopted (`byHer=false`) | `door adopt at ...` |
| follow `all`, adopted door same side, ≥1.2 off, ≤`DOOR.REACH` | wait/walk away | immediate `back` closes unless guard blocks | `closed, did not go through` |
| follow `opened`, her-opened never passed, ≥180 ticks, ≥1.2 off, ≤`DOOR.REACH` | wait | `back` closes unless guard blocks | `closed, did not go through` |
| follow `opened`, non-`byHer` record | `closeBehind` | removed, not closed | `left open: not her open` |
| follow `all`, her-opened never passed, ≥180 ticks | wait | `back` closes unless guard blocks | `closed, did not go through` |
| guards (alone inside, last exit, closeWait, skipKeep, skipRoute, skipJob, ignored, timeout, other floor, reach) | approach/wait/close | guard outcome per section | matching `left open: ...` / skip / wait line |
| follow mode, single-exit room | close attempt | `doorSealsHerIn` bypassed; door closes | `closed behind` |
| work mode, single-exit room | close attempt | `last exit` guard keeps door open | `left open: last exit` |
| mode switch with existing records | follow→work / change mode | persist/guarded per rule | matching skip/close line |
| despawn SP alive (`all`/`opened`/`off`) | `Bridge.despawn` | sweep per mode; owner-square kept; `off` clears `opened` | `despawn close sweep n=... kept=...` (none for `off`) |
| despawn MP/not alive | `Bridge.despawn` | not called | (none) |
| MP settings sync | change door mode | server stores same value; clears legacy `followCloseDoors` | settings sync log |
| follow `opened`/`all` pass through; player closes→she opens→follows | run | closes via `passed`; `opened` skips adoption | `closed behind` |
| work mode / explicit `closeDoors` | run job | unchanged | existing job log |
