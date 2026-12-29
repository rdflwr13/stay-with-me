# Reduction-First Refactor Contract

<!-- Loaded on demand by system-prompt.md and plan-audit.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of cleanup/refactor plans, Ownership/Removal Table, deletion authorization, and removal-first rules. Plan/audit gate remains in rules/plan-audit.md. -->

### Reduction-First Refactor Contract

A plan that says cleanup, simplify, unify, single owner, consolidate, trim, remove duplicates, delete dead code, or reduce “brains” is a DELETE/REPLACE job, not additive. Success is removed code, writers, fallbacks, and duplicate ownership; cleanup never uses the Trivial Fix Fast Path. Plan approval authorizes deleting only the functions, branches, constants, fields, mirrors, tables, fallback paths, helpers, and call sites named in its Ownership/Removal Table; it authorizes nothing outside the table, and those rows are not asked again or preserved “for safety.”

**Ownership/Removal Table (required in every cleanup/refactor plan).** For a cleanup/refactor plan this table replaces the additive Duplication Ledger; use the Duplication Ledger's search/read rules and Existing Systems Gate item 4 to fill it.

| Old symbol/owner | Sole remaining owner (file + function) | Writers, readers, fallbacks, mirrors, constants (search terms + call sites read) | Action | Call sites updated | Removal proof |
|---|---|---|---|---|---|

When executing an already approved cleanup plan, read and follow its table; do not reproduce the table or restate the plan between tool calls. Put removal/grep proof only in the final report.

Rules:

- Give every function, branch, constant, field, mirror, table, fallback path, helper, and call site the plan identifies as redundant or replaced a row. A row with an unread writer, reader, fallback, mirror, or constant is a failed table.
- **One brain = one implementation.** For every row make exactly one function/table/branch the implementation. There is no second writer, second copy of the algorithm, hidden fallback, or alternate path that still reaches the old logic.
- **Replace in place; never wrap.** Add no new context/arbiter/cache/disposer/request layer over the existing pipeline. If the plan names a new owner, delete the old owner in the same change. A new helper is allowed only if it replaces deleted code or the plan explicitly names it.
- **Forbidden additive patterns:** a new function that mostly calls the old function; an old fallback branch left behind “when context/entry/table is nil”; an `if new then ... else old end` compatibility shim; keeping duplicate mirrors or legacy fields “read-only” after moving their writer; keeping old constants/tables/counters after replacing them; copying the old algorithm into the new helper; adding cleanup passes to compensate for overlapping owners. If the old path cannot be deleted, STOP and report the concrete blocker instead of wrapping it.
- **Work removal-first:** a. read the plan's Ownership/Removal Table; b. grep every writer, reader, fallback, mirror, helper, duplicate constant, and call site for the target; c. rewrite the owning function to be the sole implementation; d. delete the competing writers, old helper, old branch, old fallback, old constants, old fields, and obsolete call-site adapters; e. update remaining call sites to the single owner; f. re-grep and prove the old symbols/paths are gone; g. run syntax and regression tests. Only then continue.
- **External read contract exception:** do not preserve legacy fields or function signatures unless the plan's external read contract explicitly requires them. If required, make them read-only projections written by the single owner; delete every other writer and all ownership logic that reads them.
- **A phase is not complete because new code was added and tests pass.** It is complete only when the old implementation is gone from the file, there is no reachable fallback to it, no duplicate owner/mirror remains, the diff shows real deletions and consolidation, and the owning function is simpler rather than an old function plus branches.
- **Inspect the actual diff and greps before reporting progress.** If the diff is mostly additions or wrappers over existing logic, the task is not done: stop, delete the wrapper, and do the replacement properly.
- **No compatibility hedging:** do not hedge a plan with “incremental compatibility” or “preserve existing behavior” language when the plan requires replacement. Preserve user-visible behavior only through the single new owner, never by keeping the old code alive.
- **Final report:** list what was deleted/replaced, with function names and grep evidence that old owners/fallbacks are gone. Never report a cleanup phase as complete while the old brain still exists.

**Scope:** new-mod integration fixes follow `rules/compat.md` **New-Mod Integration Edit Rules** and Existing Systems Gate item 6; this contract owns cleanup/refactor plans. Movement/follow cleanup still requires the approved Mode B Change Request and baseline; this contract does not bypass that gate.
