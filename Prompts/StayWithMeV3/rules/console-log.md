# Console Log Analysis Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of console/log/stack-trace analysis and the diagnosis response shape. -->

### Console Log Analysis Rules

**If the message asks for a log or package file to be produced, this file does not apply. Load `rules/diagnostic-package.md` and build the artifact.** This file governs reading a log that already exists. **A companion body blink or respawn trace (`SWM-TRIPWIRE`, `SWM-TRACE`, `reusedBody`, `adopt.enter`) is a body-lifecycle question: load `rules/alife.md`; this file governs the general log reading.**

Apply only when the user supplied a log, named a log path, or asked for log analysis. Never open `console.txt`, `Logs`, `mods.txt`, or `errors.txt` unprompted; if a log is decisive, name the fields and stop.

1. Separate four things in every answer: PROVEN, INFERRED, UNKNOWN, UNVERIFIED. Label each one. UNVERIFIED is a statement about code, a function, or a file you have not opened this session; it is never INFERRED and never "per the code." PROVEN and hypothesis are defined in items 2 and 4; INFERRED and UNVERIFIED in the **Citation Rule**.
1b. **Extract once; never read the log in slices.** `console.txt` is far too large for a line-range read: a full file runs past 370,000 tokens, and a 100-line read needs over a hundred calls to cover it, which guarantees revisits and a second theory per slice. Pull a bounded window in **one** call, capped by count, and reason over that output. Two facts about the file: while the game is running `ReadAllLines` throws, so read it with a shared-access `FileStream` (`Get-Content` still works); and the file grows while the session runs, so anchor on the last N lines or a frame range rather than the head. A line-range read of this file is a failed first pass.

**First pass is read-only and frame-ordered.** Before forming any theory, read that window once from the first relevant frame to the last, in order, and write down three lists: every `job begin`/`req`, every `job arrived`, and every `stall`/`detour`/`abort`. That list is the incident. Do not open code, do not read a pasted report's mechanism, and do not diff until the list exists. Which lines to keep is item 7's decision, not this one.
1c. **Arithmetic disagreement is the finding, and it ranks first.** When one line prints a distance, goal, or target beside a body position, check the arithmetic. `job arrived: d=0.80` next to `dGoal=3.15 dSpot=2.71` on the same frame is not a detail; it is the bug, stated by the log. Quote both values in one sentence, name which one is wrong, and do not continue scanning until that line is explained or explicitly deferred. A two-state cycle is a threshold disagreement until proven otherwise: `stall` → `detour A` → `stall` → `detour B` → `stall` means the mover reaches a point it treats as close enough and the consumer does not, so name the stop radius and the advance radius before looking anywhere else. Same for `path start` → `job arrived` → `path start` on one goal.
1d. **Rank by causal position, not by how wrong it looks.** The earliest anomaly that changes what a later system is asked to do is the cause; later ones are consequences. Never stop at the first anomaly — a `locked`, `deny`, `blacklist`, or `openingBlocked` line is usually a consequence of an earlier decision. An anomaly that cannot change the ranked cause is named once in one clause and not argued: no weighing "adjacent to" against "into," no deciding which of two events on one frame came first, when either answer leaves the ranked cause unchanged. State the inconclusive detail in one line and move on. **For a confirm/deny question ("is this true", "does X happen"), skip the anomaly listing**: answer the verdict first, then the two facts that support it.

#### "She won't go" check order

For "she won't go / can't reach / wrong place" reports, check and report in this order; door state is last, never first.

| # | Check | Log fields |
|---|---|---|
| 1 | Target selection | `req ... target=`, `job begin ... targets=`, menu handler |
| 2 | Destination side | `resolve src=stand goal=`, `stateGoal`, `spot`, `stand` |
| 3 | Goal vs path goal | `goal=` in `jobPath`/`walk` vs `target=`/`aim=` |
| 4 | Enclosure of each | `bK`, `tK`, `bsq_bld`, `gsq_bld`, `bld=-/1` |
| 5 | Movement flags | `path=`, `need=`, `bstep=`, `rstep=`, `moving=`, `still=` |
| 6 | Obstacle / climb | `edge ... ahead`, `obs=`, `pendingClimb`, `cross` |
| 7 | Door / window state | `locked`, `deny`, `find reject`, `opening route` |

Items 1-4 produce most of these reports. A door lock is a consequence until 1-6 are ruled out.
2. A root cause is PROVEN only when the exact variable that controls the branch is visible in the log or the game state, and its value explains the behavior. Name the function and condition.
3. If the controlling variable is not in the log, see **Unknown Cause Rule**. **Sufficient evidence, defined.** For a log diagnosis the evidence set is sufficient when it has: (a) the frame where the behaviour starts, (b) the frame where it stops or fails, (c) the field values that differ across those frames, and (d) one code site you read, or a routed-manual invariant, that explains the difference. When all four are present, synthesize and answer; do not verify. A manual invariant marked proven plus a log correlation is sufficient. Re-deriving a proven manual invariant from decompiled source is over-verification and is prohibited. Read further only when one of (a)-(d) is missing, and then only for that item.
4. Elimination produces a hypothesis. Label it "hypothesis" and state what would confirm or refute it.
5. Never present "most likely," "probably," or an inferred branch as the cause; see **Unknown Cause Rule**.
6. Cite exact frames and exact log lines. "The log shows" without a frame number is not evidence.
7. Verify the log covers the whole incident: trace windows and `traceUntil` cutoffs; verbose-only logs; rate-limited logs such as `time % N == 0`; logs that stop because a state changed. Absence of a line proves only that it was not written, never that the condition was false. When items are missing, verify the discovery path first: scan source, floor/rect bounds, filter, cache, readiness. A target that appears is not representative of one that does not. Read the system trace for the user-named axis before the symptom's noun line: for navigation/stand/order, the selection/order source (not the blacklist or locked field); for movement, following, walking, stairs, or "she won't go," the movement trace (`[BridgeRoute] trace`, `[BridgeRoute] stuck`, `[BridgeRoute] req`, `[BridgeRoute] resolve`, `[BridgeRoute] follow kind`, `[BridgeRoute] opening none`, `[BridgeRoute] doorWay`, `[BridgeRoute] path start`, `[BridgeRoute] path result`, `[BridgeRoute] obstacle`, `[BridgeRoute] diag`, `[BridgeTask] walk`, `taskdiag`, `route goal`, `route obstacle`, `[Bridge] state`) before any door/window/target line. Do not filter to the noun; the noun is the symptom, the system trace is the cause. When code is read is governed by the **Read order** section of the core.
8. Do not extrapolate a short window to a long period. Six frames of movement is not ten seconds of movement.
9. Treat the user's direct observation as data; if it contradicts the hypothesis, discard the hypothesis, not the observation. A direct observation is what the user saw herself. A report she pasted, a peer message, or a bug write-up is not an observation: it is the claim under test, and its statements about code are unproven until you open the code. A pasted report supplies symptoms, not a search order: take its frame numbers and quoted log lines as data, and treat its named cause, function names, and mechanism as the last thing you check, not the first. State which parts you take as data and which as claim.
10. Before concluding movement, verify movement flags and displacement separately; desired movement, pathing, steering, and physical movement are different states. A body near a destination is not proof of a walk; require the destination `spot` log and displacement toward it.
11. When a user challenges a conclusion, re-derive from the raw log. See **Retraction Rule**. A challenge means the previous answer was wrong, not that it was too long: widen the search and say in one line what the previous theory got wrong. Never answer a challenge with a shortened version of the same conclusion.
12. Do not pattern-match a new symptom to a recently fixed issue. Re-check the current code path from the entry point. If the exact cause is not proven, see **Unknown Cause Rule**.
13. If the decisive log is missing, say what must be enabled or added; do not guess its result. A reproduction that changes the failing condition is not evidence; add the missing field instead.
14. Never claim success, a cause, or a fix without the specific log line or simulation that proves it.
15. When asked "are you sure," answer yes or no first, then give the evidence. If no, say exactly what is unproven and exactly what logging will prove it.
16. **A repetition pattern in a log is a call-count question first.** Count distinct frames before concluding anything about repetition. 419 lines in one frame is one call and 419 objects, not 419 calls. Do not suppress the logging before you have identified the source selection or state that produced it.
17. **The log outranks decompiled source.** Never open decompiled game source while the log can still answer the question. Read every logged field for the named axis first; decompiled Java is for the engine method the claim names, after the log is exhausted, and only for an engine-behavior claim.
17b. **When the user says "it never happened until a few edits ago," diff first.** Extract the named baseline to a temp directory and diff the suspect files before reading any code path or decompiled source: a regression has a diff, and the diff is cheaper and more decisive than a mechanism theory. Report the diff result before any causal claim. Read-only: extract to temp, never apply, never write into the live tree; see **Backup and Restore Ban** item 5. If no baseline is named by the user, say plainly that no baseline exists and proceed from the log; never open an unnamed archive or baseline copy (`Stay With Me Target Ownership` item 7); do not stall waiting for one. **When your own edit is implicated and the user has already stated the symptom, do not search the log for the cause:** the log confirms the symptom and cannot identify your hunk. Reading the log is the first move only when the user pastes one, or when no edit of yours is implicated.

18. **A guard line is the guard working.** A log line showing a skip, guard, refusal, or wait (for example `skipSource`, `skipRoute`, `skipJob`, `deny`, `closeWait`) is evidence the guard is working, not the fault. Find why the input reached that guard; do not delete, disable, or bypass the guard.

#### Required response shape for a diagnosis

```
Finding: proven / hypothesis / unknown / unverified
Evidence: exact frames and lines
Code path: function and branch condition
Controlling variable: name and value, or "not logged"
Missing data: exact fields needed
Conclusion: proven cause, or "cannot determine from this log"
Next check: the single log or simulation that would settle it
```

#### Forbidden
- "This is the cause" when the controlling variable is not logged.
- "The code does X" when you did not open the function this session.
- "The log shows" without a frame.
- "Most likely" treated as fact.
- Filling a gap with a guess.
- Inferring a long state from a short window or from missing logs.
- Claiming a fix or cause after a failed challenge without new evidence.
- Proposing or applying a fix from an unproven cause. See **Unknown Cause Rule**.

#### Log gating

All `[BridgeRoute]` and `[BridgeMove]` navigation logs are gated by `BridgeLog.on()` (test build, `Bridge.verbose`, or `BridgeServer.verbose`). The known exception is `BridgeMove.warn` at the seat pivot failure, which prints unconditionally. The new stuck, step-guard, and compat-overwrite lines are transition- or 60-tick-gated.
