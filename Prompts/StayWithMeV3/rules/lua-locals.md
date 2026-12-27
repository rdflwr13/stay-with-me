# Lua Local-Variable Budget Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the 200-local limit: what the limit actually counts, how to detect a violation before launch, how to diagnose the error when it appears, and the only fix that works. -->

## When this loads

Load on any of these:

- A log or stack trace containing `ArrayIndexOutOfBoundsException`, `Index 200 out of bounds for length 200`, `new_localvar`, `LexState`, `actvarline`, or `has more than 200 local variables`.
- A request to split, refactor, or reorganize a Lua file that is large or has many locals.
- A question about why a Lua file fails to load with no syntax error.
- Any edit that adds locals to a function already near the limit.
- A PZ_DevHarness run that fails to load a mod Lua file (the harness launches with `-debug`; launcher rules are in `rules/dev-harness.md`).

This file is authoritative over any intuition about "live locals." The intuition is wrong for this engine and it has already produced a failed fix once.

## The limit is cumulative registrations per function, not live locals

Lua's documented limit is 200 local variables per function. In Project Zomboid's Kahlua/LuaJ fork, what counts toward that limit depends on whether the game runs with `-debug`.

**Release mode (`Core.debug == false`).** Only `checklimit(fs.nactvar + n + 1, 200, "local variables")` runs. `nactvar` is the count of *currently active* locals, and `leaveblock()` resets it via `removevars(bl.nactvar)`. So in release mode the limit really is 200 live locals, and `do ... end` blocks do help.

**Debug mode (`Core.debug == true`, set by `-debug`).** `new_localvar` additionally executes:

```java
if (Core.debug) {
    fs.actvarline[fs.actvar[fs.nactvar + n]] = this.linenumber;
    fs.nactvarline = Math.max(fs.nactvarline, fs.actvar[fs.nactvar + n] + 1);
}
```

`actvarline` is `int[200]` (`FuncState.java:30`). It is indexed by `fs.actvar[...]`, which is the value returned by `registerlocalvar` — a **monotonically increasing** counter (`fs.nlocvars++`) that `leaveblock` never resets. So in debug mode the array is indexed by the *cumulative* number of locals ever declared in that function, and the 201st declaration throws `Index 200 out of bounds for length 200`.

**Consequences, in order of importance:**

1. The failure is **debug-mode only**. A mod that runs fine in normal play can crash on load under `-debug`. This is why the error looks like a phantom.
2. The failing unit is **one function**, never a file. Each `function` creates a fresh `FuncState` with `nlocvars = 0`.
3. `do ... end` blocks **do not help** in debug mode. They reduce `nactvar` (live locals) and add zero to `nlocvars` (cumulative). Wrapping sections in `do` blocks is a no-op for this error.
4. Only splitting into **separate functions** resets the budget, because only a new function gets a new `FuncState`.

## The error signature

```
SEVERE: Error found in LUA file: <path>
ERROR: General      f:0 st:0> LuaManager.RunLuaInternal> Exception thrown
    java.lang.ArrayIndexOutOfBoundsException: Index 200 out of bounds for length 200 at LexState.new_localvar(LexState.java:730).
```

The `SEVERE` line names the exact file. The stack frame `LexState.localstat` confirms it is a `local` statement, not a parameter list or a `for` header.

**Do not trust the line number in the stack trace.** The decompiled tree at `C:\Users\Michael\Zomboid\DecompiledGame` drifts from the running build. In the current decompile, `LexState.java:730` is inside `adjust_assign`, not `new_localvar`. Use the line number to locate the method name, then read the method, not the line.

## Detection: run this before launching

A scanner exists at `C:\Users\Michael\AppData\Local\Temp\kilo\lua-budget\budget.ps1`. It is validated against four synthetic cases and three real files. Run it on any file you are about to edit, and on every file after a large refactor.

```powershell
& powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Users\Michael\AppData\Local\Temp\kilo\lua-budget\budget.ps1" -Path "<file.lua>"
```

Output is either `OVER LIMIT (200):` with the offending function and its count, or `OK - highest:` with the top three. The count includes:

- every `local` name in a multi-name declaration (`local a, b, c` = 3)
- `local function name` = 1
- function parameters, plus 1 for an implicit `self` on `:` methods
- numeric `for` = 4 (index, limit, step, loop var)
- generic `for k, v in pairs(t)` = 3 + number of loop variables
- locals inside `do`, `if`, `while`, `repeat` blocks — attributed to the enclosing function, which is the whole point

**The scanner is the arbiter, not your estimate.** Two hand estimates of the same function gave 205 and 209; the scanner said 220. It is correct because it counts `for` control variables and multi-name declarations, which hand-counting misses.

### If the scanner is missing

Rebuild it from this specification rather than estimating by eye. The algorithm is a single pass with a stack:

1. Push `<main>` as a function frame with `Regs = 0`.
2. For each line, strip string literals and `--` comments first. A `--` inside a string is not a comment, and a `local` inside a string is not a declaration.
3. Tokenize for `local|function|for|if|elseif|while|do|repeat|end|until` in order.
4. `local` followed by `function` → add 1 to the nearest enclosing **function** frame.
5. `local` followed by names → add the count of comma-separated valid identifiers before `=`.
6. `function` → push a new function frame with `Regs` = parameter count (+1 for `:` methods).
7. `for` → add 4 (numeric) or 3 + loop-var count (generic) to the nearest enclosing function frame, then push a block frame.
8. `if`, `while`, `do`, `repeat` → push a block frame. `elseif` → no depth change. `do` following `for`/`while` on the same line → no new frame.
9. `end`, `until` → pop; if the popped frame is a function, record it.
10. **Every registration goes to the nearest enclosing function frame, skipping block frames.** This is the rule that makes `do` blocks transparent, and it is the rule a naive scanner gets wrong.

Validate any rebuild against these four cases before trusting it:

| Case | Expected |
|---|---|
| 200 `local` statements inside `do ... end` blocks in one function | 200, OK |
| 201 `local` statements inside `do ... end` blocks in one function | 201, OVER |
| Two functions of 150 locals each | max 150, OK |
| `local function f()` + 199 locals | 200, OK |

## Diagnosis when the error appears

1. **Read the `SEVERE` line.** It names the file. That is the only file in scope.
2. **Run the scanner on that file.** It names the function and the count. Do not guess from file size or line count — a 6,000-line file can be clean and an 800-line function can be the offender.
3. **Confirm the mode.** If the user is not running `-debug`, the error cannot come from this mechanism; look elsewhere. If they are, this is the cause.
4. **Do not count `local` keywords in the file.** The limit is per function and cumulative, so a file-wide count is meaningless in both directions.

## The fix

Split the offending function into separate functions. Each new `function` gets a fresh `FuncState` and a fresh 200 budget.

**What works:**

- Extract contiguous sections into `local function applyX(ctx)` helpers, passing shared state through a table.
- Each helper returns whether it changed anything; the caller ORs the results.
- Verify with the scanner afterward: every function must be under 200.

**What does not work, and must not be attempted:**

- Wrapping sections in `do ... end`. Zero effect on the cumulative counter. This was tried and failed.
- Renaming or reordering locals. The counter is positional, not name-based.
- Splitting the file into multiple files. The limit is per function, so file boundaries are irrelevant.
- Reducing the number of *live* locals. That is the release-mode limit, not the debug-mode one.

**Preserve behaviour when splitting.** A `do ... end` block and a `function` differ in three ways that matter:

1. `return` inside a `do` block returns from the enclosing function; inside a helper it returns from the helper. Check every `return`.
2. `break` inside a `do` block inside a loop breaks the loop; inside a helper it is a syntax error unless the helper has its own loop.
3. Locals declared in the block are visible after it; locals in a helper are not. Move anything read after the block into the shared context table.

Verify the split by comparing the statement multiset of the old body against the new bodies, ignoring `do`/`end` wrappers and the new function scaffolding. The only acceptable differences are the declarations that became context-table fields.

## Reporting

When you report on this error, state:

- The file from the `SEVERE` line.
- The function and count from the scanner.
- Whether the user is running `-debug`.
- Whether the fix was a function split (works) or a `do`-block wrap (does not).

Never report "the file is over 200 locals." The file is never the unit. Name the function.

## Local facts this file depends on

| Fact | Value |
|---|---|
| Limit | 200 cumulative local registrations per function, in `-debug` mode |
| Array | `FuncState.actvarline = new int[200]` |
| Guard | `LexState.new_localvar` → `checklimit(fs.nactvar + n + 1, 200, ...)` |
| Debug flag | `Core.debug`, set true by `-debug` (`GameWindow.java` `mainThreadInit`) |
| Reset point | A new `function` only; `leaveblock` resets `nactvar`, never `nlocvars` |
| Scanner | `C:\Users\Michael\AppData\Local\Temp\kilo\lua-budget\budget.ps1` |
| Decompiled source | `C:\Users\Michael\Zomboid\DecompiledGame\org\luaj\kahluafork\compiler\` |
| Prior failure | `BridgeServer.Commands.state`, 220 registrations, wrapped in `do` blocks, error survived |
| Working fix | Same function split into 34 helpers, max 54 registrations |

### Banned Lua Constructs (Kahlua)

- Never use the global `next(...)` function in this mod's Lua; it crashed in this build (`BridgeSeatPuppet.lua`). Use `pairs(t)`/`ipairs(t)` or `for k, v in pairs(t)`; if the table may not be a plain Lua table, wrap iteration in `pcall` and treat failure as "empty". Do not alias `next` or add a helper calling it.
- Before reporting a Lua edit complete, search changed files for `\bnext\s*\(` and remove matches. `next` is fine outside this mod (crash-driven).
- No `--` comments in this mod's Lua.

