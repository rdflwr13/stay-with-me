# BridgeWindow (F8 companion window)

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the F8 companion window: width and height owners, the settings page, BridgeWindow.TICKS, and the window-size gate. -->

**Owner file:** `client/ui/BridgeWindow.lua`. This is the F8 companion window, not traversal. It defines `BridgeWindowMain` (the `ISCollapsableWindow`), `BridgeWindowInfo`, `BridgeWindowSettings`, `BridgeWindowSkills`, `BridgeLootSettings`, and `BridgeReportTab`, plus `BridgeWindow.TICKS`, `LOOT_TICKS`, and `STORE_TICKS`. `BridgeOrder`, `BridgeHomeChoresTab`, and `BridgeUIScale` are separate files under `client/ui/`.

**Entry point:** `BridgeWindow.toggle(x, y)` creates `BridgeWindowMain` with `width = BridgeWindow.neededSize()` and `height = BridgeWindow.HEIGHT`; `BridgeWindow.instance` holds the open window and `BridgeWindowMain:close` clears it.

## Width owner

`BridgeWindow.neededSize()` returns `max(BridgeWindow.WIDTH, ceil(w))`. It computes `w` from:

- the avatar/text column (`textX + colW + PAD`), where `colW` is the max of the name, status, relationship bar, exercise, goodbye/call, appearance, and look/edit labels;
- info/settings labels, rename, appearance, gender, kills, goodbye, exercise;
- `BridgeWindow.TICKS`: a per-tick width `PAD*2 + BTN_H + gap + label + PAD`, and the two-column settings width `settingsLabelW` (TICKS labels plus `OptDoorFollow`/`OptDoorWork`) → `settingsColW = settingsLabelW + 28` → `PAD*2 + settingsColW*2 + PAD + BOX*4`;
- aim sense, window name, UI scale, report, news, skills, loot settings, home tab, chores tab.

**Applied by:** `BridgeWindowMain:applyScaleRevision()` sets `self.baseWidth = BridgeWindow.neededSize()` and `self:setWidth(self.baseWidth)`. `BridgeWindowMain:fitHeight()` caps `baseWidth` to `screenWidth - PAD*2`, sets window and panel width, and recomputes `contentH` when `contentBrand` changes. `BridgeWindowMain:createChildren()` uses `self.baseWidth = self.baseWidth or self:getWidth()`.

## Height owner

`BridgeWindow.contentHeight(kind, width)` dispatches: `info` → `infoHeight()`, `settings` → `settingsHeight(width)`, `skills` → `skillsPageHeight(width)`, `homechores` → `BridgeHomeChoresTab.heightFor(width)`, `order` → `BridgeOrder.heightFor(width)`, `loot` → `BridgeLootSettings.heightFor(width)`, `report` → `BridgeReportTab.heightFor(width)`, fallback `BridgeWindow.HEIGHT`.

`BridgeWindowMain:fitHeight()` uses `contentH`, `titleBarHeight`, `resizeWidgetHeight`, `panel.tabHeight`, caps to `screenHeight - PAD*2`, sets the active view height and the window/panel height, and clamps the window on screen. `applyScaleRevision` rebuilds pages when `BridgeUIScale.revision` or `BridgeWindow.scalePending` changes; `prerender` calls it and `fitHeight()` every frame.

## BridgeWindow.TICKS

10 entries, three sections: **SettingsCare 3** (`autoHeal`, `redKit`, `mood`), **SettingsSocial 4** (`gifts`, `romance`, `sitWithRed`, `exerciseWithMe`), **SettingsFeedback 3** (`xpPopups`, `relPopups`, `fatigueBar`). EN headers: `Health & Care`, `Social & Affection`, `Notifications`. `BridgeWindowSettings:createChildren` builds the ticks, `prerender` syncs `optionOf`, and `neededSize` reads them for width.

The `settingsLabelW` loop iterates **every** `TICKS` entry with no exclusion, and also includes `OptUIScale`, `OptAimSense`, `OptDoorFollow`, `OptDoorWork` for the dropdown label column. `neededSize` also includes `OptFollowCloseDist`/`OptFollowFarDist` and the `5.0 tiles` value width for the full-width Follow Distance card. A tick added to a full-width section would widen the two-column calculation unless excluded — exclude full-width cards from that loop.

## BridgeWindowSettings

An `ISPanel` page. `createChildren` builds a 3-row paired grid with `colW = floor((self.width - PAD*2 - gap)/2)`: row 1 `SettingsCare` (4-row card, 3 ticks) | `SettingsSocial` (4 rows); row 2 `SettingsInterface` (3-row card, 2 combos) | `SettingsFeedback` (3 rows); row 3 `SettingsDoors` (2 rows + `SettingsDoorsDesc` description line) | `SettingsFollowing` (2 label-above slider rows). `addCard` records `self.cards` and accepts an optional height override so paired cards share the taller row height; `addTick` records `self.ticks`/`self.tickByKey`. Dropdown rows use label-left with shared `dropLabelW` and `COMBO_H = FONT_S + round(3*S)`; `scaleCombo`/`aimCombo` are in `SettingsInterface`, `followDoorCombo`/`workDoorCombo` in `SettingsDoors`, populated from `BridgeWindow.DOOR_MODES` and initialised to `BridgeData.DEFAULT_FOLLOW_DOOR_MODE` / `DEFAULT_WORK_DOOR_MODE`. `SettingsFollowing` uses `followCloseSlider`/`followFarSlider` with `BridgeAppearanceSlider` or `ISSliderPanel`, `SLIDER_H`, `BridgeData.FOLLOW_CLOSE_MIN/MAX` / `FOLLOW_FAR_MIN/MAX`, and `ISTextEntryBox` (`followCloseEntry`/`followFarEntry`); each row has label above the slider/entry/unit line. `syncFollowDistUI` syncs sliders and entries from the store while skipping active drag/edit; `render` draws labels and `tiles`; slider `onRelease` and entry `onCommandEntered`/`onLostFocus` call `Bridge.setFollowDist`; `onFollowDistText` updates the slider live. Sliders and entries use `addChild`. `settingsHeight` sums `row1H + gap + row2H + gap + row3H`, where `row3H = max(doorsH, followH)` and `doorsH` includes `doorsDescH = FONT_S + 4`. `prerender` syncs combos, sliders, entries, and ticks; `render` draws cards, dropdown labels, and slider labels/units; `onTick` calls `Bridge.setOption`; `onAimSense`/`onFollowDoorMode`/`onWorkDoorMode` call setters; `onUIScale` sets `BridgeUIScale` and `BridgeWindow.scalePending`.

## Scale and text

`BridgeUIScale` owns the scale model (`MODE_AUTO`, `AUTO_MAX`, `revision`, `requested()`). `refreshFonts()` is defined in `BridgeWindow.lua`, not `BridgeUIScale.lua`, and derives `PAD`, `GROUP`, `ROW`, `BOX`, `AVATAR_W/H`, `REL_BAR_H`, `REL_LABEL_GAP`, `SKILL_GAP`, `WIDTH`, `HEIGHT`, `FONT_BODY`, `FONT_HEAD`, `FONT_S`, `FONT_M`, `BTN_H`, `COMBO_H`, `SLIDER_H` from it. `BridgeWindowMain:buildPages` sets `tabFont = UIFont.Small`, `tabZoom = 1.25`, `tabHeight`, per-view `tabWidth`; pages start at `contentHeight(kind, self.width)`.

`fitText(font, text, maxW)` and `textW(font, text)` are local to `BridgeWindow.lua` and duplicated in four other files — owned by `rules/ui-text.md`, which has the copy table. `fitText` is the clipping mechanism for a label; do not add a width constraint for a label that uses it.

## Rules

1. **Window size is a shared owner, not a local layout detail.** The width is owned by `neededSize()` and applied by `applyScaleRevision`/`fitHeight`; the height is owned by `contentHeight()` and `fitHeight`. Do not change either unless the plan names the exact function and the exact size behavior.
2. **No unplanned resize.** If the plan does not name `neededSize`, `contentHeight`, `settingsHeight`, `fitHeight`, `applyScaleRevision`, or a width/height change, do not add, remove, or alter a constraint. Adding a control, tick, card, label, or combo is not permission to resize. A plan's "fits without clipping" is a test, not permission.
3. **`BridgeWindow.TICKS` is a shared width input.** Adding a tick changes the whole F8 width unless excluded; a full-width card must not feed `settingsColW`.
4. **`fitText` is the clipping mechanism.** Do not add a `neededSize` line for a single label or combo option; measure a full-width card separately and keep it out of the two-column width. A combo option width is not a global F8 width input: `BridgeWindowSettings:createChildren` computes `comboW = colW - cardPad*2 - labelW` and clamps `if comboW < 40 then comboW = 40 end`; do not feed a single combo option into `neededSize`/`settingsColW`.
5. **Read the size owners before editing:** `neededSize()`, `applyScaleRevision()`, `fitHeight()`, `contentHeight()`, the target page's `createChildren`/`prerender`/`settingsHeight`/`render`, and `BridgeWindow.TICKS`. Diff the size calculation against the user-named pre-edit baseline.
6. **Verify the size owners and computed values before editing:** the width owner, the height owner, the old and new computed `neededSize()` and page-height values (`settingsHeight(width)` for Settings, or that page's `*Height(width)`), which width/height inputs change, and the exact hunk. If the plan does not name it, stop and report. Emit the calculation only in the plan or final report; do not write it before editing.
7. **After editing, diff and report** against the user-named pre-edit baseline: width/height delta and exact hunk. A size change not named in the plan is reverted and reported.
8. **Test at 1x and 4x UI scale.** A layout that fits at 1x can clip at 4x; `applyScaleRevision` rebuilds pages. Do not claim a size fix without both scales. State the 1x and 4x scale results and the `fitHeight` screen cap; make no "no clipping" claim without the calculation or test.
9. **No "while I'm here" UI changes.** Do not adjust padding, row heights, card widths, font sizes, tab metrics, or window minimums to make a new control fit; use the existing `fitText`/`colW`/`self.width` layout, or report that it does not fit.
10. **Report unplanned UI issues under `Unchecked:`.** Do not fix them.

## Pitfalls

- `neededSize()` is the whole F8 width; a label added to `TICKS` can widen every page.
- A full-width card tick must not feed `settingsColW`; the current loop does not filter, so exclude it when one is added.
- `settingsHeight` is page height, not window width.
- `BridgeWindowSettings:prerender` returns early when `Bridge == nil or Bridge.store == nil` (BridgeWindow.lua), so combos are not synced; the door combos select their defaults in `createChildren` so they do not show `Off` in that state.
- `fitHeight` caps to the screen; a `neededSize` change can still widen the window up to the cap.
