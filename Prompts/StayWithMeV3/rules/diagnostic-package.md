# Diagnostic Package Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the diagnostic package: the zip handoff for an LLM with no context, its file list, its extraction rules, and its README shape. -->

## When this loads

Load on any request to **produce** a log or package artifact: "package", "zip", "handoff", "give this to another LLM", "diagnostic log", "diagnostic log file", "log file", "log extract", "extract the log", "require a diagnostic log", "give me the log", "where is the zip". The trigger is the artifact, not the wording: if the message asks for a file to exist, this file loads. For StayWithMeZombieTarget/BridgeZombieTarget package requests, also load `rules/diagnostic-package-zombietarget.md`; that file owns the target-specific overrides (template, whole-file rules, README CODE/JAVA references, local facts, build-step 3, inventory, five ratios, and the decompiled-Java exception).

A request for an artifact is never answered with a diagnosis: prose, a summary, or "the cause is X" in place of the file is a failed delivery. Build the artifact first; analysis belongs in the README question section.

If the type is ambiguous (plain log extract vs the full package), ask one yes/no question and build nothing until it is answered; do not pick the cheaper artifact.

A pasted log with a "why" question is `rules/console-log.md`, not a package.

The message that asks for a package is the authorization to write the zip at the output path it names. It authorizes nothing else: no mod source edit, no log edit.

## Write the files first

**The zip is the deliverable. The checks exist to confirm it, not to gate it.** It is complete when the log extract, the involved files, and a README with the seven sections exist; more checking does not make it more complete.

Before reading the template below, do this: create the package directory, copy the log, copy every involved movement file whole, write the README skeleton with its seven headings. Then read the template, fill the README, and run the audit against what is already on disk.

An audit that runs before a file exists is the failure mode that produces four rounds of asking. If the skeleton is not on disk by call 7, say the task failed and why.

## The template

```
Build a diagnostic package for a bug so another LLM can solve it with no context.

Bug: [one sentence — what she does wrong]
Symptom frames: [first frame] to [last frame]
Log: C:\Users\Michael\Zomboid\console.txt

Output: C:\Users\Michael\Zomboid\Backups\swm-[name]-package.zip

## Package contents — exactly these files, nothing else

1. README.md
2. LOG-[name].txt
3. CODE-[File]-[area].txt  (one per source file that appears in the
   inventory; a module may need several, one per area)

## LOG-[name].txt

Extract only the frames in the symptom range, plus 5 frames of lead-in and 5 of
lead-out. Full lines, untrimmed, no filtering. If the range exceeds 200 frames,
extract only the frames that contain a state change: job begin/end, taskdiag,
route abort, body state, line hex, and any line whose fields disagree.

## Full-file rule for involved movement files

An involved movement file ships **whole**, not cropped. The reader checks these files directly, and a crop hides the competing rule that produces the bug.

The candidate set is every `.lua` under `client/movement/`: `BridgeMove`, `BridgeRoute`, `BridgeDoors`, `BridgeCar`, `BridgeDrive`, `BridgeLadder`, `BridgeParked`, `BridgeSeatPuppet`, `BridgeSeatPuppetWindow`, `BridgeWindow`. The folder is a candidate list, not a definition: `BridgeWindow.lua` is companion UI, not traversal (see `rules/movement.md`), and is included only when the defect is in the UI itself.

A file is **involved** when any of these holds:

1. Its name appears in the log window — a `[BridgeX]` tag, a `fn=` value, or a CODE reference.
2. It is on the call chain from the entry point to the decisive branch.
3. It owns a field the README quotes in the field-to-producer table.
4. It owns the decision the README question names.

Ship every involved movement file in full, one file per `CODE-` entry, header `########## FULL FILE  (<File>) ##########`. Do not crop it, do not omit branches, and do not apply the 150-line cap. Size is never the reason to crop an involved file, and a movement file with no inventory row is excluded with the reason, same as any other module.

Non-movement files keep the crop rule below.

## CODE-[File]-[area].txt

Crop to the functions that own the failure. Copy the code exactly as written.

- Do not number lines. No `11145:`, no `{line}:` prefixes, no line gutter of any kind.
- Header each block: `########## <function names>  (<File>) ##########`
- Include the full closure: the entry point, every function on the call chain to
  the decisive branch, the function that decides the branch, every producer of
  every field the README quotes, and every guard whose return value is visible in
  the log. A `refused`, `timeout`, `nil`, `exempt`, `not blacklisting`,
  `no safe detour`, or `unreachable` line names its own guard: ship it.
- "Nothing else" means no unrelated modules. It does not mean "the minimum that
  fits". A function named anywhere in the log window is never "nothing else".
- Never dump a whole file, **except an involved movement file** (see **Full-file rule for involved movement files**). For a non-movement function over 150 lines, include every branch the logged fields can reach and list the omitted branches by name in the README. The cap is per function, not per package.

## README.md

Sections, in this order:

1. **The symptom** — what the player sees, one paragraph.
2. **The exact log, verbatim** — the decisive frames only, as a fenced block,
   with the frame numbers. Include the frames where two fields disagree.
3. **The facts that matter** — one per independent constraint, each citing a
   frame. Every constraint the README states appears here. No fixed count.
   Follow it with a **field to producer** table: every field you quote, the
   function that writes it, and the CODE file that carries it.
   | Field | Written by | CODE file |
   A quoted field with no producer row is a claim the reviewer cannot check. If
   the producer is engine code, the row reads "engine, see the routed manual".
4. **The code path** — the functions in call order, each with its file name and
   the relevant branch quoted. Show the branch that actually ran, not the
   branch that should have. Open it with the **function inventory** (see that section): every
   distinct function the log window names, in frame order, marked
   `included` with its CODE file or `excluded` with the reason. An unmarked row
   rejects the package.
5. **The asymmetry** — if a sibling path (sit vs read, menu vs chore, shower vs
   bath) handles the same case differently, quote both and name the difference.
   Every code block quoted here must also exist verbatim in a CODE file.
6. **The question** — one sentence, then 3-5 candidate causes, each falsifiable
   from the log or the code. Mark the one you could not rule out.
7. **Files in this package** — table of filename, contents, why included.

## Rules

- Every claim cites a frame number or a file and function name. No exceptions.
- Do not include a cause you cannot point at in the log or the code. If you
  cannot name the owner, write UNKNOWN and say what would settle it.
- Do not include fixes. The package is a question, not an answer.
- Do not include files the log shows no activity in.
- Verify the zip: list entries with sizes before reporting.
```

## No line numbers anywhere

Code goes in as written, with no line gutter. Log lines keep their `f:<n>` frame token because that is the reviewer's only address into the incident.

The reason is the Citation Rule: line numbers drift after every edit, and a package is read later, by a different model, against a tree that may have moved on. A `11145:` prefix in the handoff is a false location the moment anything above it changes, and the reviewer will cite it back to you as fact.

## Two sections that make the package work

**Section 3, the facts that matter.** `onTarget=true` and `phase=nil` are what constrain the reviewer's answer; a multi-stage failure usually has four or more, and each independent one belongs there. The field-to-producer table makes each checkable rather than asserted.

**Section 5, the asymmetry.** That `kinds.sit.update` has a bad-spot check and a `sitCloseAt` dwell which `kinds.read.update` lacks (both in `client/work/tasks/BridgeTaskSeat.lua`) is what turns "she falls" into a specific question.

## Local facts this template depends on

| Fact | Value |
|---|---|
Log path | `C:\Users\Michael\Zomboid\console.txt`, ~13,550 lines, ~1.66 MB |
Tripwire volume | `[SWM-TRIPWIRE] currentBody_lost` is deduplicated by `BridgeServer.lostLogged`; one line is not proof the body stayed lost. |
Frame format | `LOG  : Lua          f:319> [BridgeRoute] ...` — the frame is the `f:<n>` token |
Output dir | `C:\Users\Michael\Zomboid\Backups\` (exists) |
Mod source root | `Contents\mods\Bridge\common\media\lua` under the Workshop path |
Movement folder | `client\movement\` under the mod source root. Every involved file here ships whole. |

## Build order

1. Read the log once, frame-ordered, and write the three lists from `rules/console-log.md` 1b. Those lists identify the decisive frames; do not guess a range. One pass, no re-reads.
2. Extract `LOG-[name].txt` by the `f:<n>` token, never by line number. Frames repeat across many consecutive lines, so a line offset silently drops evidence.
3. Copy every involved movement file whole. Then identify the owning functions in the remaining modules from the code path and crop those verbatim. The producer trace stops at the mod boundary; if the decisive field is produced by engine code, cite the engine section of the routed manual rather than decompiled source.
4. Fill the README, last, after the crops, so its file table can state what was excluded and why.
5. Build the zip, list entries with sizes, and report that listing. A package reported without its entry listing is unverified.
6. **Cap the inventory work.** One pass over the log window's distinct line shapes. Do not re-measure a function extent you already measured, and do not enumerate shapes twice. If a file path is uncertain, resolve it once with a single glob before writing.

## Function inventory — build this before cropping

For every distinctive log string in the symptom window, grep the mod's Lua for the format-string literal and name the enclosing function. Start from `path start`, `path result`, `stall result`, `stuck start`, `stuck recover`, `opening route`, `opening waypoint`, `openings:`, `obstacle=`, `trace cross`, and `route goal`. Map each hit to its enclosing `function`/`local function` line. That list is the package's table of contents, and it comes from the log, not from a mental model of the chain.

`fn=` is **not** a call graph. `BridgeRoute` and `BridgeMove` emit `fn=BridgeRoute` / `fn=BridgeMove` unless the call site passes an explicit one, and only a handful of those exist (`BridgeDoors.findOpening`, `BridgeTask.U.openingUpdate`, `BridgeRoute.openingWay`, `BridgeMove.crossStep`, `BridgeRoute.traceCross`, `BridgeAim.step`, `BridgeLog.invariant`). Do not inventory from it.

## Pre-zip audit — report these four ratios

1. Inventory rows: total / `included` / `excluded` / **unmarked (must be 0)**.
2. Quoted log fields: total / rows in the field-to-producer table (must be equal).
3. Code blocks quoted in README section 5 / present verbatim in a CODE file (must be equal).
4. Involved movement files: total / shipped whole (must be equal).

Report the four in the final message. A package reported without them is unverified, the same way a zip reported without its entry listing is unverified.

## Do not

- Do not include decompiled Java unless the decisive field is produced there and the routed manual is silent or marks that point unverified.
- Do not reuse a previous package's structure for a different symptom; the file list comes from the log, not from the last one.
- Do not exclude a function because its log line is absent. `[BridgeRoute]` and `[BridgeMove]` lines are gated by `BridgeLog.on()`, and several are 60-tick or transition gated, so absence proves only that the line was not written. See `rules/console-log.md` item 7.
