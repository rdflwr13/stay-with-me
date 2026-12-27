# Prompt Set Manifest

Prompt set root: `C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\`. Generated 2026-12-21 (rev 84). Every count below is measured from the file, not estimated.

Regenerated after the prior copy was lost to a bad write; wording follows the current tree.

Mod layout note: per-kind job code was split out of `client/work/BridgeTask.lua` (now 6,597 lines) into `client/work/tasks/BridgeTask<Kind>.lua` (21 files, 11,159 lines). The kind-to-file map is in `rules/jobs.md`. Core stays in `BridgeTask.lua`: `walkTo`, `start`, `finish`, `progress`, kind state fields, and constants. The client bootstrap `client/BridgeMain.lua` was split into `client/core/` (`BridgeItemLog`, `BridgeSpawn`, `BridgeSettings`, `BridgeBodyAI`, `BridgeCommands`), `client/social/` (`BridgeSpeech`, `BridgeOutfit`, `BridgeMourn`), and `client/world/` (`BridgeClaim`); `BridgeMain.lua` keeps `Bridge`, `CFG`, shared helpers, and event registrations.

## Load table

| Task | Files loaded | Words |
|---|---|---|
| Answer-only, no domain match | core | 6565 |
| Authorized edit (base) | core + edit-gate | 8903 |
| Plan, design, or audit (base) | core + plan-audit | 11576 |
| Movement / follow | core + edit-gate + movement.md | 16869 |
| Console log / stack trace | core + edit-gate + console-log.md | 10928 |
| Water / fluid / gardening | core + edit-gate + water-gardening.md | 11084 |
| Items / inventory / deposit / fetch | core + edit-gate + items-ammo.md | 11122 |
| Equipment / gear / magazines | core + edit-gate + equipment.md | 11172 |
| Gun system / ammo / bow | core + edit-gate + guns.md | 12463 |
| Area selection / work select | core + edit-gate + workselect.md | 9981 |
| Animation | core + edit-gate + animation.md | 11449 |
| Appearance | core + edit-gate + appearance.md | 9768 |
| A-Life / body lifecycle | core + edit-gate + alife.md | 10507 |
| Optional-mod compatibility guards | core + edit-gate + compat.md | 9410 |
| NPC stats | core + edit-gate + npc-stats.md | 11078 |
| Companion skills, XP, and weapon stats | core + edit-gate + skills.md | 10080 |
| Combat targeting | core + edit-gate + combat.md | 10780 |
| Sound / voice | core + edit-gate + sound.md | 10660 |
| Light / home / translations | core + edit-gate + presentation.md | 10133 |
| UI text / fonts | core + edit-gate + ui-text.md | 9918 |
| Viewpoint / Java | core + edit-gate + viewpoint-java.md | 10163 |
| Lua locals | core + edit-gate + lua-locals.md | 10569 |
| Zombie scan | core + edit-gate + zscan.md | 9897 |
| Object scan | core + edit-gate + object-scan.md | 9854 |
| Area / animal proximity | core + edit-gate + area-scan.md | 10331 |
| Inventory scan | core + edit-gate + inventory-scan.md | 9403 |
| Home chores | core + edit-gate + chores.md | 9882 |
| Cleaning | core + edit-gate + cleaning.md | 10801 |
| LLM awareness output | core + edit-gate + awareness.md | 9494 |
| LLM reasoning option and request body | core + edit-gate + llm-reasoning.md | 9332 |
| Git / changelog | core + edit-gate + git-changelog.md | 9338 |
| PZ_DevHarness / in-game test runs | core + edit-gate + dev-harness.md | 10138 |
| Diagnostic package â€” zombie target | core + edit-gate + diagnostic-package.md + diagnostic-package-zombietarget.md | 12666 |
| Diagnostic package | core + edit-gate + diagnostic-package.md | 10897 |
| File I/O / mod storage | core + edit-gate + file-io.md | 9528 |
| UI window (F8) | core + edit-gate + ui-window.md | 10132 |
| Jobs and kinds | core + edit-gate + jobs.md | 9856 |

## Per-file counts

| File | Words |
|---|---|
| `system-prompt.md` | 6565 |
| `rules\edit-gate.md` | 2338 |
| `rules\plan-audit.md` | 5011 |
| `rules\file-io.md` | 625 |
| `rules\guns.md` | 3560 |
| `rules\jobs.md` | 953 |
| `rules\ui-window.md` | 1229 |
| `rules\movement.md` | 7966 |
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
| `rules\animation.md` | 2546 |
| `rules\lua-locals.md` | 1666 |
| `rules\area-scan.md` | 1428 |
| `rules\presentation.md` | 1230 |
| `rules\workselect.md` | 1078 |
| `rules\combat.md` | 1877 |
| `rules\ui-text.md` | 1015 |
| `rules\chores.md` | 979 |
| `rules\object-scan.md` | 951 |
| `rules\appearance.md` | 865 |
| `rules\zscan.md` | 994 |
| `rules\awareness.md` | 591 |
| `rules\llm-reasoning.md` | 429 |
| `rules\inventory-scan.md` | 500 |
| `rules\viewpoint-java.md` | 1260 |
| `rules\npc-stats.md` | 2175 |
| `rules\skills.md` | 1177 |
| `rules\git-changelog.md` | 435 |
| `rules\dev-harness.md` | 1235 |

## Reference documents (not loaded)

| File | Words |
|---|---|
| `reference\b42-zombie-targeting.md` | 10066 |
| `reference\b42-injury-system.md` | 3604 |

**Always-loaded cost: ~6565 words instead of ~68901 (a ~90.5% cut).**
