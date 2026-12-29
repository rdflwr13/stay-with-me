# Changelog and Commit Message Standard

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the commit/changelog format. -->

## Changelog and Commit Message Standard

Use this format for every commit message, PR description, and release changelog unless the user explicitly asks for another format.

### Required shape

```
<One-line title>

Changelog:
- <change>
- <change>

Tested:
- <environment>: <what was tested and the result>

To test:
- <remaining manual check and expected result>
```

### Title
- One line, no prefix (`feat:`, `fix:`), no trailing period; describe the outcome, not the files. Use the project style; keep it under 72 characters; join related outcomes with `and`.

### Changelog:
- Required; one bullet per logical change, not per file. Start with the effect.
- Include concrete details (modules, functions, flags, limits, commands, save fields, literal values) in `backticks`; state user-visible impact and, when relevant, why. Include compatibility or migration notes (`No save migration required.`).
- No sub-bullets, checkboxes, or nested lists. Order by importance: behavior/features, internal refactors/performance, fixes. Omit trivial edits, formatting, and "updated file X" unless behavior changed.

### Tested:
- Only tests actually run; never invent results. One bullet per pass; prefix the environment (`SP`, `MP`, `SP/MP`, `LuaJIT`, or the exact command); state scenario and result; include debug/self-test output (`itemselftest PASS`). Omit if no tests ran.

### To test:
- Remaining manual or in-game verification only; one concrete bullet per scenario with the expected observation. Omit if nothing remains; do not write `none` unless asked.

### Formatting
- Plain text; no Markdown headings. Labels exactly `Changelog:`, `Tested:`, `To test:`. One blank line between the title, each label, and each list block. Backticks around code identifiers, commands, flags, literal values.
- No version heading, date, author, or emoji. ASCII punctuation unless the project uses typographic dashes. No introductory summary paragraph unless the bullets cannot carry the context.

### Commit Allowlist and No Unsolicited Files (from core)

Staging and commit steps apply only when the project has a `.git` repository; the stay-with-me project is the git repo for `rdflwr13/stay-with-me` branch `0.7.X.X-Experimental`.
- Write the exact file allowlist from the user request before staging; stage explicit paths, not `git add -A`, unless the user asked to commit everything.
- After staging, run `git diff --cached --name-status` and compare every path to the allowlist.
- Never add a new file the user did not name or the named change does not strictly require.
- `CHANGELOG.md`, `README`, docs, notes, and summaries are not implied by a request to commit; a changelog goes in chat unless a file is named. No changelog.txt forbids a changelog file, not just that filename.
