# Appearance: BridgeAppearance UI

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the in-game Appearance window (BridgeAppearance.lua): the live construction path, the dead tab builders, the form control model, the candidate/apply flow, Size Matters controls, and the mod-detection pattern. No line numbers by design; they drift after any edit. -->

The Appearance window is one file, `client/ui/BridgeAppearance.lua` (~4,100 lines), and it contains a live path and a dead one. Editing the dead path is the single most expensive mistake in this area: the control appears in no window and the change looks like a no-op.

## Live path

```
BridgeAppearance.open(tab)
  -> BridgeAppearance.Window:new(...)
  -> Window:initialise()
  -> Window:createChildren()
       -> BridgeAppearance.buildForm(self)
            -> BridgeAppearanceForm:new(...)
            -> Form:initialise()
            -> Form:createChildren()
```

Everything the in-game window renders is created by `BridgeAppearance.buildForm` and `BridgeAppearanceForm`. The window is an `ISCollapsableWindow`; the form is a scrollable `ISPanel`; there is no tab panel.

## Entry points

| Entry | Call site | Purpose |
|---|---|---|
Radial menu | `BridgeRadial.lua` calls `BridgeAppearance.open("body")` | In-game window |
Companion window | `BridgeWindow.lua` calls `BridgeAppearance.open("body")` | In-game window |
Pregame | `BridgePregame.lua` uses `BridgeAppearance.candidate`, `applyToRecord`, `loadCandidate` | **Does not** use the in-game window |

Verified mod-wide: `BridgeAppearance.open` is called only from `BridgeRadial.lua` and `BridgeWindow.lua`. `BridgePregame.lua` never calls it.

## Dead code — do not edit for the in-game window

`BridgeAppearance.buildTabs` is defined once and **never called**, anywhere in the mod. Every panel it constructs is therefore dead in the in-game window:

| Symbol | Status |
|---|---|
`BridgeAppearance.buildTabs` | Defined, zero call sites |
`BridgeAppearanceBody` | Only instantiated inside `buildTabs` |
`BridgeAppearanceFace` | Only used by `buildTabs` |
`BridgeAppearanceHair` | Only used by `buildTabs` |
`BridgeAppearanceBeard` | Only used by `buildTabs` |
`BridgeAppearanceDetails` | Only used by `buildTabs` |
`BridgeAppearanceMakeup` | Only used by `buildTabs` |

`selectTab` exists on the window but scrolls the form to a section; it is not a tab panel and does not make `buildTabs` live.

A control added to `BridgeAppearanceBody` never appears. If a change is invisible but the window title changed, you are either editing one of these classes or the game is loading a different copy (see `rules/edit-gate.md` **Execution Order**, Verify).

## Form model

`BridgeAppearanceForm` keeps five collections built in `Form:createChildren`: `headings`, `dividers`, `labels`, `controls`, `makeupCombos` (plus `makeupOrder` and `sectionY`). Helpers:

- `Form:addHeading(key, text)` — section heading plus divider, both keyed.
- `Form:addLabel(key, text)` — an `ISLabel` keyed for re-layout; returns the label.
- `Form:addControl(control)` — registers a child in `controls`; returns it.

`Form:layout` is where geometry is assigned. It first hides every child, then walks sections in order using two **local** functions: `heading(key)` and `row(key, control, width)`. `row` is not a method; it is declared inside `layout`. `Form:refresh` re-selects every combo with `selectData`, then calls `refreshVoice`, `refreshDetailButtons`, `refreshSize`, `refreshRbs`, and finally `layout`.

## Adding a control

1. Confirm the target is the live path (`buildForm` / `BridgeAppearanceForm`), not a `buildTabs` panel.
2. Add the label in `Form:createChildren`: `self:addLabel("key", text)`.
3. Create the control and register it with `self:addControl(control)`.
4. If it is a combo, add it to the `comboList` table inside `Form:layout` so it shares the uniform width.
5. Lay it out with the local `row("key", control, width)` in the correct section of `Form:layout`.
6. Add a `selectData` call in `Form:refresh`.
7. Add the `on*` handler; it updates `BridgeAppearance.candidate`.
8. If persisted, add it to `Window:onApply` and to `applyToRecord`.
9. If previewed, add it to `Form:previewCandidate`.
10. Never add it to `BridgeAppearanceBody` or `buildTabs`.

## Candidate and apply

`BridgeAppearance.candidate` is the draft. `BridgeAppearance.open` seeds it from `Bridge.store`. `captureCandidate` and `restoreCandidate` back the Reset button. `applyToRecord` writes the candidate to the store for the pregame path.

The in-game Apply path is `Window:onApply`, which calls `Bridge.setSkin`, `setHair`, `setHairColor`, `setFace`, `setMuscle`, `setDetails`, `setMakeup`, `setBeard`, `setBeardColor`, `setVoice`, `setVsmBody`, `setRbsShape`, and then `BridgeLooks.remember`. Each `Bridge.set*` writes the store, sends the MP command, calls `BridgeInventory.skin`, and resets the model. A new persisted field needs a setter on that list, not an inline store write.

## Size Matters controls

Size Matters profile controls are owned by `shared/compat/BridgeSizeMatterCompat.lua`, not by the form.

- `M.DETAILS` has 23 entries: 1..20 legacy shape details, 21 `Head_Size` (`key = "head"`, 50..200, default 100, `Neck` group), 22 `Shoulders` (`key = "shoulders"`, `Arms`), and 23 `Width` (`key = "width"`, `Torso`). Serializer slots are 21 head, 22 `extended`, 23 shoulders, 24 width; only `DETAILS[i].key` maps UI indexes to serializer keys.
- `M.GROUPS` order: Torso `{ 23, 5, 6, 8, 9, 10 }`, Breast `{ 7, 17, 18 }`, Arms `{ 22, 1, 2, 3, 4 }`, Pelvis `{ 11, 12, 19, 20 }`, Legs `{ 13, 14, 15 }`, Neck `{ 16, 21 }`.
- There is no Range/Standard/Extended toggle. `detailBounds` returns ±200 for detail/shoulder/width sliders (50..200 for head); `shapeBounds`/`muscleBounds` pass an extended `VSM_Details` probe to `VSMMorphPolicy.range` so defaults are −200..200 / 0..200 while custom sandbox ranges still win. `detailSet` and `cleanProfile` force the `extended` slot on before encoding so Size Matters accepts values above 100.
- Both `BridgeAppearanceForm` and `BridgePregameScreen` build the same rows from `DETAILS`/`GROUPS` and call `detailBounds`, `detailAt`, `detailSet`, `shapeBounds`, `muscleBounds`, and `headPercent`; keep UI changes in both. Labels use `SizeDetail_Head_Size`, `SizeDetail_Shoulders`, `SizeDetail_Width`.
- `BridgeSizeMatterCompat.vsmPoseRows`, `BridgeAppearanceForm.vsmPoseRows`, and `BridgePregameScreen.vsmPoseRows` are markers that make Size Matters' external `VSMCompanionPose` back off. Keep them while `#DETAILS ~= 20`.
- Preview headroom is owned by `BridgeAppearance.applyHeadroom(owner, baseZoom, baseY)`: only when `owner.zoom` is nil or 0, head > 125% sets preview zoom `baseZoom - 4 * (head - 125) / 75` and Y offset `baseY - 0.065 * extra`. `BridgeAppearance.Window:applyHeadroom` delegates with in-game base `0 / -0.5`; the pregame preview (`BridgePregameScreen`) calls it with base `-3 / -0.5` (vanilla `CharacterCreationAvatar:setFacePreview(false)` sets zoom `-3` and Y offset `0`, which `UI3DModel` renders as the `-0.5` default). It is called at the end of `BridgeAppearance.updateSizePreview` (both preview paths) and `BridgeAppearance.Window:setZoom`; manual zoom (nonzero `owner.zoom`) is never overwritten.
- `BridgeAppearance.instance` has two owner shapes: `BridgeAppearance.Window` (has `form` and `zoom`) and `BridgePregameScreen` (no `form`, no `zoom`). `BridgePregame.show` sets `BridgeAppearance.instance = screen`; in `BridgeAppearance.updateSizePreview` the `w.form == nil` branch applies the candidate profile to `w.preview` through `BridgeSizeMatterCompat.applyProfilePreview` and then calls `BridgeAppearance.applyHeadroom(w, -3, -0.5)`.
- Companion apply path: `BridgeInventory.skin` and `BridgeBodyAI.applyLook` call `BridgeSizeMatterCompat.neutralize`; `BridgeServer.Commands.spawn` eagerly calls `applyProfile(body, rec)` after `companionFlags` so `VSM_*` modData exists before the first model build. `applyProfile` calls `releaseAnimationPlayer()` before `resetModelNextFrame()` only when `VSM_BodyModel` changes. `cleanProfile`/`neutralProfile` fall back to `tomb` when TombBody is available, else `original`; explicit `original`/`tomb` values stay unchanged.

## Mod detection

Use the existing pattern, not a new helper. Reference implementations: `BridgeData.horseModActive`, `BridgeData.npcfwActive`, `BridgeKnoxSurvivorsCompat.hasMod`.

Verified shape (from `BridgeData.horseModActive`):

```lua
if getActivatedMods == nil then return false end
local ok, active = pcall(function()
    local mods = getActivatedMods()
    if mods == nil then return nil end
    return mods:contains(ID) or mods:contains("\\" .. ID)
end)
if not ok or active == nil then return false end
```

Rules that hold in all three references: guard `getActivatedMods` for nil before calling it; wrap the call in `pcall`; test both the bare ID and the `\`-prefixed ID; cache the result in a module field. `BridgeKnoxSurvivorsCompat.hasMod` additionally handles a plain table (`ipairs`) and a `size()`/`get(i)` collection, because `getActivatedMods` may return either shape. If a mod is not detected, this function is the first thing to log — the ID, both `contains` results, and the collection type.

## Before testing

The game may load a published workshop copy or an `Old` backup instead of the authoring folder. Confirm the loaded path, sync edited files to it, and remove stale copies. Then restart the game; a save reload does not reload Lua. If the window title changes but the contents do not, the loaded copy is wrong or the edited panel is dead code — check the second before changing more code.
