# Edit Gate: Authorized Edits, Verification, and Reporting

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of authorized edit execution, verification, final reporting, and file/restore safety. Planning, design, audit, Duplication Ledger, Existing Systems Gate, Search Exhaustion, Plan Self-Audit, settings gates, and the full Reduction-First Refactor Contract live in the plan/audit gate and are not loaded for an authorized edit. -->

## Scope and Fast Paths

This file executes only when Task Classification selects **Edit**: the current message instructs a file change with an action verb and target. A question, challenge, rebuke, plan, audit, or failure review is answer-only and is not an edit. Plan authoring or a plan audit belongs in the plan/audit gate; executing a supplied or approved plan does not load it.

**Diagnosis exemption:** a log, bug, or "why" answer with no edit emits no ledger, ownership/self-audit/post-change table, or fix report — only the chain line, frames, owner, and cause. A "you broke X"/"it worked before" report is a diagnosis: diff your own changed files first (core **Read order**), report the hunk or absence, and make no edit.

**Trivial Fix Fast Path:** a fix is **trivial** when it adds no owner/state (module, table field, timer, persisted flag) and changes only code read this session. A new local variable/helper does not make it non-trivial. `client/movement/` files qualify for one decision branch in a read function, but an approved Movement Change Request and core **General Mutation Rules** item 1 still apply: the trivial path removes paperwork, not authorization. It reports the site, diff, and syntax check. A new owner/state or default/threshold/capacity/timeout change restores the full gate.

## Hard Refusals

- **No edit without current-message permission.** The current message must carry an action verb and target for this change. Prior instructions, plans, analyses, rebukes, and restatements do not authorize. A fix authorizes the named fix at one producing site, not a new owner.
- **STOP / read-only.** A STOP, "answer only," "no edits," or a read-only request forbids edits. A question or symptom report never authorizes removal, bypass, or a new owner.
- **Plan is not edit permission; executing one is an edit.** A plan alone is not authorization: the current message must tell you to implement it with an action verb and target. When so authorized, read the approved plan's rows and named targets, follow this edit gate, and do **not** load or apply the plan/audit gate. "Corrections" permits mechanical fixes only: paths, naming, obvious typo, stub/signature alignment. A mechanism, entry-point, owner, selector, patch-set, or runtime-behavior change is a new plan: stop. If a target/function named by the plan is missing or contradicts source, stop and report the concrete blocker with evidence; make no edit. If a core premise is invalid, report `PLAN REJECTED` with the core premise, evidence, contradiction, and minimal alternative; make no edit.
- **Shared code requires approval.** If the change touches shared code, stop and get explicit approval before editing.
- **Movement/follow requires an approved Mode B Change Request.** Missing or unapproved: stop and answer only. Once the current message approves it, execute it; do not reproduce the card before editing.
- **Cleanup/refactor plans are authorization only for the rows they name.** Read and follow the approved Ownership/Removal Table supplied by the plan/current message; do not load the plan/audit gate, reproduce the table, or restate the plan between tool calls. Do not invent facade methods, getters, helpers, or APIs not named by the plan. If an old path cannot be deleted, stop and report the concrete blocker instead of wrapping it.
- **New settings/Java need approval.** A new setting, toggle, mode, option, Java class, plugin attachment, or jar rebuild needs explicit user approval before editing.
- **Path-resolution errors are reported, not worked around.** Never create a link, copy, move, or delete as a path fix.
- **Reported file error.** Classify content or path/environment per core **Task Classification**; for content, fix only the named file. For path/environment, state the exact base path, the path the engine opened, and the supplying file, then stop.

## Execution Order

For an authorized edit, run these steps with tool reads before editing. Do not paste a plan, ledger, diff, or explanation before the edit; the final report carries the result.

1. **Authorization, baseline, and cause.** Confirm the current message authorizes this edit and target. Use the user-named pre-edit baseline; where none is named and the change spans files, touches a known-bad system, or is hard to reverse (not a trivial fix), create a timestamped zip in `C:\Users\Michael\Zomboid\Backups` and name it. Compare against the named baseline; when it is a backup, follow **Restore Source** below. Reproduce a behavior issue and capture the exact log lines; if unconvincing or unproven, apply **Unknown Cause Rule**.
2. **Read the exact target and owner.** Read the named file first, in full when required; read the owning Lua/Java function before editing or claiming behavior. For a UI/panel file, read the whole file even above ~2,000 lines and prove the panel is instantiated by the live path (a class whose only `:new` sits in an uncalled builder is dead code; `rules/appearance.md`). Verify the runtime class and method at the real call site; never infer from a name, icon, or screenshot.
3. **Ownership check.** Read the owning function and grep every function, table, timer, flag, helper, state, or call site the edit adds, replaces, or removes. If an existing owner does the job, call it; never copy its body, wrap it in a second owner, or add a parallel path. A new helper/file/state requires explicit authorization. If two plausible owners remain, stop and ask. For cleanup, use the approved plan table.
4. **Conditional domain checks — only when relevant.**
   - Water, fluid, container, filling, pouring, watering, or garden care: run the **Existing Water and Fluid System** check in `rules/water-gardening.md`.
   - Movement/follow: confirm the approved Mode B Change Request and follow `rules/movement.md`.
   - New-mod integration gap: keep the fix new-mod-only and inert when the mod is absent; follow `rules/compat.md`. Decide explicitly whether this is a new-mod integration gap or a genuine existing-behavior regression.
   - Jobs: preflight/order/capacity rules are owned by `rules/jobs.md` and `rules/items-ammo.md`.
   - Only load other domain files when their router triggers match.
5. **Edit one target/site.** Change only the named hunk through `edit`/`write`; never pre-write the replacement in chat. Preserve the must-not-change list and every existing mode/branch not named for removal. For a named symptom, record the user's exact words, producing site (function + exact condition), before/after, proof, regression proof, and rewrite flag for the final report; a user-facing line removal must not remove unreachable keys without naming them. Batch write safety: glob exact paths and confirm each exists; use the edit tool under ~ten sites; reserve batch regex for large mechanical renames and diff immediately.
6. **Verify.**
   - **Bytes and syntax:** line endings match the pre-edit file; the diff against the named baseline contains only intended hunks; first three bytes are not `EF BB BF`; syntax-check every edited file (Lua `luajit -e "assert(loadfile('<path>'))"`, or the game's LuaJIT if PUC rejects Kahlua syntax; parse XML/JSON). A pure-logic branch gets a LuaJIT simulation with stub objects.
   - **Behavior:** run the vanilla baseline, at least one existing-mod regression test, and the new-mod test when applicable; include exact passing/failing log lines. Verify at least one row per mode/transition when modes change (`setup | action | expected state | expected log line`).
   - **PZ_DevHarness in-game runs:** follow `rules/dev-harness.md`; run setup and PASS criteria are owned there.
   - **Real owner:** simulate the owner, not a copy. Drive the existing owner function; for navigation use `BridgeRoute.step`/`followPolicy`/`jobPolicy`, for capacity use real `BridgeInventory.roomVerdict`/`hasRoomFor`. A stub or copied walker proves nothing.
   - **Loaded copy and optional modules:** confirm the game loads the edited copy, not a stale workshop copy or backup; restart does not reload Lua. If the edit touches an optional module, load once with the module absent and clean `console.txt`; optional modules are guarded at every level (`rules/compat.md`, `rules/alife.md`). Guards and filters must log allowed/skipped counts and reasons; a silent `continue` is unverified.
   - **Bounded verification:** verify each fact once and cite the result; a second identical call is a loop. Verification is bounded by edit size: one-function fix gets one pass over changed files — diff, BOM, line endings, syntax; no whole-tree hashes, repo-wide brace scans, or re-reading this session. If verification outnumbers the edit, stop and report `Unchecked:`. A re-test after a change is required.
   - **Engine API:** prove a method at an existing Lua call site or with `type(obj.method) == "function"`; `pcall` is not proof it exists. Never infer a method or signature from a name, item script, or another mod.
   - **No proof, no claim:** engine calls, walking, hand models, save formats, and network messages cannot be reported fixed while unverified. `Verified in game` without a line, `used pcall`, `reused the owner`, `should work`, and `tested` are not artifacts. Separate verified facts from unverified items; never present an unverified item as working or expected.
   - **Invariant sync:** if the edit changes a documented invariant, update the owning rules file in the same change; never leave code and manual contradicting.
7. **Report once.** Emit the final report below after verification. Do not paste the plan, ledger, tool output, or implementation between calls.

## Ownership Rules for Edits

- **One owner, one implementation.** One source scanner, selector, timer, transfer, animation helper, sound path, logging line, progress bar, context-menu builder, or server command. No parallel job, phase field, use counter, or wrapper may reproduce an owner's behavior.
- **Exporting is not reuse.** Wrapping a private helper in new walk, timer, phase, sound, or selection logic is duplication; reuse means the owner's state machine runs.
- **New code is the exception.** A new state object, tick loop, timer, sound path, cache, module, or file is allowed only when no owner exists for that axis and the user authorizes it. If the user names a new file/method, build it as instructed; movement/follow still rejects a new helper, flag, blacklist, or rule by default.
- **Second-System Test.** Before reporting complete, mentally delete every function you added. If the feature stops and an existing owner could have done the job, you built a second system: revert it and call that owner.
- **Cleanup/refactor execution.** Follow the approved Ownership/Removal Table supplied by the approved plan/current message; replace in place, delete the old implementation and every competing writer/fallback/mirror/call site, update remaining callers, and re-grep to prove the old symbols and paths are gone. No compatibility hedge keeps the old brain alive. If the plan requires preserving an external read contract, the retained field is a read-only projection written by the sole owner; delete every other writer.
- **Invariant sync.** If code changes a documented invariant, update the owning rules file in the same change; never leave code and manual contradicting. Report it.

## Final Report

After verification, emit the completed report once. A trivial fix reports only its site and verification. Otherwise include:

- **Changed:** files, functions, and exact condition or owner changed.
- **Scope:** diff against the named baseline; must-not-change and untouched files; every removed user-facing key searched and unused keys reported.
- **Owner/replacement:** existing owner used or sole remaining owner; new code is policy, not a delivery axis already owned.
- **State contract:** every shared state field the owner reads is reset or written by that owner; no unnamed phase, acceptance, target, selector, or helper changed.
- **Removed/replaced (cleanup or new code):** old symbols deleted and grep evidence they are gone; no duplicate owner/mirror/fallback remains.
- **Evidence:** verification commands/results, exact log lines, file/byte/syntax checks, artifact paths, how each file was written (editor tool vs shell), byte check result. No artifact, no pass.
- **Domain proof when triggered:** water table rows and owning axes; movement baseline/policy rows and `BridgeRoute.lua` + `BridgeMove.lua` diff; inventory/equipment owner lookup; engine API call-site proof; gardening need ids and coverage; reported file error paths.
- **Invariant sync:** rules file updated or proof no documented invariant changed.
- **Unverified:** exact behaviour and single test that proves it; separate from verified items.

## Write and Artifact Safety (core General Mutation Rules item 8)

1. **Never write mod source files (`.lua`, `.xml`, `.json`, `.txt`) with shell text cmdlets.** `Set-Content`, `Out-File`, `Add-Content`, redirection, and here-strings are forbidden for source edits, even one-line: PowerShell 5.1 `-Encoding UTF8` writes a BOM and may append a newline. Use the file editing tool. If a shell write is unavoidable, use `[System.IO.File]::WriteAllText(path, text, (New-Object System.Text.UTF8Encoding($false)))` and check the first three bytes are not `EF BB BF`. A BOM in a `.lua` is a hard Kahlua load failure at `f:0` (`ArrayIndexOutOfBoundsException` in `LexState.token2str`).
2. **Never truncate a user-supplied document.** To add or change one item, reproduce the complete original with only the named change; no summarizing, excerpting, reordering, merging, or reconstructing from memory. "Rest unchanged", ellipses, omitted sections, or a pointer to another message is a failed delivery. The artifact must be complete, in the requested location, byte-for-byte except the named change.

## Restore Source (core Backup and Restore Ban item 6)

**Mandatory preflight before any restore, revert, or cleanup that could change existing files:**

- Create a fresh timestamped snapshot of the entire current live working tree, including uncommitted and untracked files; record the snapshot path and file hashes.
- Compare the candidate backup against the live files and report every file that would be overwritten, added, or deleted, plus the backup's timestamp.
- If the backup predates live files or uncommitted work, or its contents mismatch, refuse the restore and report the mismatch; never overwrite newer work.
- Wait for explicit confirmation after that report before writing anything.

6. **The only restore source is a zip in `C:\Users\Michael\Zomboid\Backups\`.** Use the exact zip and exact destination file paths the current message names; require explicit overwrite confirmation after the preflight report. If the user describes a backup without naming an exact archive and destination, identify the candidate if possible, state its path and timestamp, and stop for explicit confirmation; do not restore an inferred or latest zip. If no candidate exists, stop.
7. **Git is never a restore, recovery, or reconstruction source.** No `clone`, `fetch`, `pull`, `ls-remote`, `checkout`, `reset`, `restore`, `stash`, `worktree`, `clean`, or `archive`; do not inspect `.git`. Only a current message that says "use git" and names the exact action authorizes any git command.
8. **Missing or damaged `.git`:** report one line and stop; do not clone, scan for remotes, repair, or fetch a missing file.
9. **Restore only what the zip contains.** Extract to a temp directory and copy over live files. Never delete files the zip lacks (including `.git` and metadata) unless the user says "full mirror" or "delete extras" and confirms after you state what will be deleted. Diff live against the extracted zip; report zip path, target path, and missing files.
