# LLM Awareness Output (LLMAwareness)

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the text the companion hands to an LLM. The area data it renders is rules/area-scan.md; objects and state labels rules/object-scan.md. -->

`StayWithMeLLMSupport` builds one block per turn from the companion's point of view. It is a rendering layer: it reads `BridgeAreaScan.area` and shapes prose, never detecting anything itself.

## Shape

Sections in fixed order, joined into one block under `[AWARENESS]`:

`IDENTITY` · `TIME` · `GEAR` · `SELF` · `PLAYER` · `THREAT` · `PLACE`

`PLACE` is one line per fact: location line, distance from the player, room line, objects grouped by category, `Nearby` (water, vehicles, animals), then `Nearby loot`. `Nearby loot` excludes containers and bodies by kind; containers appear under `Objects` with `(c)`, and bodies feed the `THREAT` count instead.

`[COMPANION STATUS]` (`selfLine`, built by `LLMAwareness.availabilityLine`) carries the action availability bullet: `Not yet: shower (23.4h), eat (2.5h), exercise (tired), smoke (no cigarettes).` It reads the cooldown owners (`BridgeShower.cooldownLeft`/`bathCooldownLeft`, `BridgeExercise.cooldownLeft`/`fatigue`/`combatRecent`, `BridgeTask.eatCooldownLeft`/`smokeCooldownLeft`, `BridgeTask.active` for busy) plus supply reasons (`BridgeTask.eatPick` nil → `no food`; `BridgeTask.smokePick` nil → `no cigarettes`; `BridgeTask.smokeFireSource` nil → `no lighter`) and is omitted when nothing is blocked. Cooldown wins over busy, busy over supply. It is the single formatter for that list; `LLMOrders.block` repeats it as an order rule only when `LLMAwareness.enabled()` is false (awareness mode `off`), so the two prompt blocks never duplicate it.

## The legend

`PLACE` carries the legend on its second line:

```
(c) = container. (L) = locked. (U) = unlocked. (B) = barricaded. (O) = open. (C) = closed. Do not mention anything not listed here.
```

The legend is owned here. `(L)`/`(U)` apply to doors, `(C)` to windows; see `rules/object-scan.md` for the codes themselves.

Object category order is fixed: **Doors → Windows → Barriers → Hedges → Containers → Lights → Plants → Misc**, matched by word (`door`, `window`, `lamp`/`light`, `fence`/`wall`/`gate`, `hedge`/`bush`, `bin`/`box`/`crate`/`(c)`, `tree`/`holly`/`plant`/`grass`, else Misc).

## Character cap

`LLMConfig.awarenessChars()` picks `AWARENESS_SIZES = {400, 700, 1200, 2000}`, default index 3 (1200). `fit()` drops whole sections in `DROP_ORDER = {self, gear, player, place}` until the block fits, then hard-truncates at the cap.

**`place` is dropped last**, so the legend survives longest — but a hard truncation at the cap can still cut `PLACE` mid-line and lose the legend. If `PLACE` is missing, the model has no key for `(c)`/`(L)`/`(U)`/`(B)`/`(O)`/`(C)`. Do not rely on the legend being present at Small.

`MAX_ITEMS = 48` caps the loot lines; over that it appends "and N more kinds".

## Rules

- The output must not contain raw coordinates, item counts as a list, or anything not in the block. The header already forbids reciting numbers — keep the fragment format.
- `town`/`poi` here come from `BridgeCallout.cityAt`/`resolvePlace` directly, not from `BridgeAreaScan`'s `town`/`poi` fields (which have no reader). See `rules/area-scan.md`.
- The `electricity here` / `no electricity here` line is built from `sq:hasGridPower()` on **her own square**, under the `Power` category. It is not a world object's power state: a pump or generator gate checks its own square (`BridgeWash.fuelPower(pumpSquare)`).
- A new line is added as a section or a `PLACE` bullet, in the fixed order; do not renumber.

## BridgeBuildingScan

`client/world/BridgeBuildingScan.lua` owns the `[NEARBY BUILDINGS]` data.

- `near(x, y, z, radius, opts)` uses `IsoMetaGrid.getBuildingsIntersecting`, not the whole-map `getBuildings()`.
- `S.RADIUS = 30`, `S.MAX = 8`, `S.PER_DIR = 3`, `S.TTL_MS = 120000`, `S.EMPTY_TTL_MS = 5000`, `S.DEBUG = false`.
- `recordFromDef` stores `floors`, `basement`, `rooms`, `bedrooms`, `kitchens`, `visited`, `alarmed`, `water`, `toxic`, `label`, `kind`.
- `keyLabel` uses `ItemPickerJava.KeyNamer.getName`, `roomHas` for garage/bedroom, and `KEY_LABEL`.
- Diagnostics are `S.statsText`, `S.invalidate`, `S.DEBUG`.
- Codes: `2F` floors, `BS` basement, `R` rooms, `V` visited, `A` alarmed, `W` water, `T` toxic.

## Awareness settings

`LLMConfig.AWARENESS_MODES` owns the presets: `off`, `location`, `location_gear`, `location_buildings_gear`, `location_buildings_objects_gear`, and the default `everything` ("Location + Buildings + Objects + Gear + Containers"). Each carries a `sections` set and default caps. `LLMConfig.awarenessMode()` resolves the mode; `LLMConfig.awarenessLimit(id, fallback)` resolves a slider override.

Sliders: `awarenessRadius`, `awarenessMaxObjects`, `awarenessMaxContainers`, `awarenessMaxContainerItems`, `awarenessMaxBuildings`, plus the tickbox `awarenessLineOfSight` (default on). `0` means "use the mode default". The mode chooses which sections are sent; the sliders choose the caps, and they reach `BridgeAreaScan.area` as `opts`.
