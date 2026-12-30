# Prompt Set Manifest

Prompt set root: `C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\`. Generated 2026-12-30 (rev 91). Every count below is measured from the file, not estimated. (Rev 91 remeasured `system-prompt.md` and added `rules\llm-orders.md`; other rows are from rev 90 and may lag later edits.)

Regenerated after the prior copy was lost to a bad write; wording follows the current tree.

Mod layout note: per-kind job code was split out of `client/work/BridgeTask.lua` (now 6,597 lines) into `client/work/tasks/BridgeTask<Kind>.lua` (21 files, 11,159 lines). The kind-to-file map is in `rules/jobs.md`. Core stays in `BridgeTask.lua`: `walkTo`, `start`, `finish`, `progress`, kind state fields, and constants. The client bootstrap `client/BridgeMain.lua` was split into `client/core/` (`BridgeItemLog`, `BridgeSpawn`, `BridgeSettings`, `BridgeBodyAI`, `BridgeCommands`), `client/social/` (`BridgeSpeech`, `BridgeOutfit`, `BridgeMourn`), and `client/world/` (`BridgeClaim`); `BridgeMain.lua` keeps `Bridge`, `CFG`, shared helpers, and event registrations.

## Load table

| Task | Files loaded | Words |
|---|---|---|
| Answer-only, no domain match | core | 6749 |
| Authorized edit (base) | core + edit-gate | 9202 |
| Plan, design, or audit (base) | core + plan-audit | 10672 |
| Cleanup/refactor plan | core + plan-audit + refactor-contract.md | 9950 |
| Movement / follow | core + edit-gate + movement.md | 14400 |
| Console log / stack trace | core + edit-gate + console-log.md | 11227 |
| Water / fluid / gardening | core + edit-gate + water-gardening.md | 11383 |
| Items / inventory / deposit / fetch | core + edit-gate + items-ammo.md | 11421 |
| Equipment / gear / magazines | core + edit-gate + equipment.md | 11471 |
| Gun system / ammo / bow | core + edit-gate + guns.md | 12923 |
| Area selection / work select | core + edit-gate + workselect.md | 10280 |
| Animation | core + edit-gate + animation.md | 12017 |
| Appearance | core + edit-gate + appearance.md | 10471 |
| A-Life / body lifecycle | core + edit-gate + alife.md | 10806 |
| Optional-mod compatibility guards | core + edit-gate + compat.md | 9709 |
| NPC stats | core + edit-gate + npc-stats.md | 11406 |
| Companion skills, XP, and weapon stats | core + edit-gate + skills.md | 10379 |
| Combat targeting | core + edit-gate + combat.md | 13319 |
| Sound / voice | core + edit-gate + sound.md | 10959 |
| Light / home / translations | core + edit-gate + presentation.md | 10609 |
| UI text / fonts | core + edit-gate + ui-text.md | 10358 |
| Viewpoint / Java | core + edit-gate + viewpoint-java.md | 10462 |
| Lua locals | core + edit-gate + lua-locals.md | 10868 |
| Zombie scan | core + edit-gate + zscan.md | 10296 |
| Object scan | core + edit-gate + object-scan.md | 10153 |
| Area / animal proximity | core + edit-gate + area-scan.md | 10630 |
| Inventory scan | core + edit-gate + inventory-scan.md | 9702 |
| Home chores | core + edit-gate + chores.md | 10181 |
| Cleaning | core + edit-gate + cleaning.md | 11100 |
| LLM awareness output | core + edit-gate + awareness.md | 9793 |
| LLM reasoning option and request body | core + edit-gate + llm-reasoning.md | 9631 |
| LLM orders | core + edit-gate + llm-orders.md | 11355 |
| Git / changelog | core + edit-gate + git-changelog.md | 9637 |
| PZ_DevHarness / in-game test runs | core + edit-gate + dev-harness.md | 11076 |
| PZ_DevHarness trace/tools | core + edit-gate + dev-harness.md + dev-harness-trace.md | 14477 |
| Diagnostic package â€” zombie target | core + edit-gate + diagnostic-package.md + diagnostic-package-zombietarget.md | 12965 |
| Diagnostic package | core + edit-gate + diagnostic-package.md | 11196 |
| File I/O / mod storage | core + edit-gate + file-io.md | 9827 |
| UI window (F8) | core + edit-gate + ui-window.md | 10431 |
| Jobs and kinds | core + edit-gate + jobs.md | 10155 |
| Shared tick memo | core + edit-gate + memo.md | 10303 |

## Per-file counts

| File | Words |
|---|---|
| `system-prompt.md` | 6817 |
| `rules\edit-gate.md` | 2453 |
| `rules\plan-audit.md` | 3923 |
| `rules\refactor-contract.md` | 748 |
| `rules\file-io.md` | 625 |
| `rules\guns.md` | 3721 |
| `rules\jobs.md` | 953 |
| `rules\memo.md` | 1101 |
| `rules\ui-window.md` | 1229 |
| `rules\movement.md` | 5198 |
| `rules\doors.md` | 2611 |
| `rules\items-ammo.md` | 2219 |
| `rules\water-gardening.md` | 2181 |
| `rules\equipment.md` | 2269 |
| `rules\diagnostic-package.md` | 1994 |
| `rules\diagnostic-package-zombietarget.md` | 1769 |
| `rules\console-log.md` | 2025 |
| `rules\sound.md` | 1757 |
| `rules\cleaning.md` | 1898 |
| `rules\alife.md` | 1604 |
| `rules\compat.md` | 507 |
| `rules\animation.md` | 2815 |
| `rules\lua-locals.md` | 1666 |
| `rules\area-scan.md` | 1428 |
| `rules\presentation.md` | 1407 |
| `rules\workselect.md` | 1078 |
| `rules\combat.md` | 4117 |
| `rules\ui-text.md` | 1156 |
| `rules\chores.md` | 979 |
| `rules\object-scan.md` | 951 |
| `rules\appearance.md` | 1269 |
| `rules\zscan.md` | 1094 |
| `rules\awareness.md` | 591 |
| `rules\llm-reasoning.md` | 429 |
| `rules\llm-orders.md` | 2085 |
| `rules\inventory-scan.md` | 500 |
| `rules\viewpoint-java.md` | 1260 |
| `rules\npc-stats.md` | 2204 |
| `rules\skills.md` | 1177 |
| `rules\git-changelog.md` | 435 |
| `rules\dev-harness.md` | 1874 |
| `rules\dev-harness-trace.md` | 3401 |

## Reference documents (not loaded)

| File | Words |
|---|---|
| `reference\b42-zombie-targeting.md` | 10119 |
| `reference\b42-injury-system.md` | 4172 |

**Always-loaded cost: ~6817 words instead of ~79518 (a ~91.4% cut).**
