# UI Text and Fonts

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of font choice, text measurement, text drawing, custom sizes, UI scale interaction, and the duplicated `fitText`/`textW` helpers across the Stay With Me UI. -->

Project Zomboid draws text with bitmap fonts (`AngelCodeFont`) loaded from a `.fnt` descriptor plus a `.png` atlas. `UIFont` is an enum the `TextManager` resolves to a font. UI is drawn in UI pixels; `BridgeUIScale` scales the whole UI, so a font drawn at 16px at 1x is larger at 2x and 4x.

## Duplication warning — read this first

`fitText(font, text, maxW)` and `textW(font, text)` are **not** one helper in `BridgeWindow.lua`. They are defined locally in five files:

| File | `textW` | `fitText` |
|---|---|---|
`client/ui/BridgeWindow.lua` | yes | yes |
`BridgePregame.lua` | yes | yes |
`client/ui/BridgeAppearance.lua` | yes | yes |
`BridgeChoresTab.lua` | — | yes |
`BridgeNews.lua` | yes | yes |

Four copies of each. Editing one fixes one tab. **Do not add a sixth copy**; call an existing one if you can reach it, and when you change `fitText` or `textW`, check all five. `wrapHintText` exists only in `BridgeWindow.lua`.

## Measured line heights

From the game's `.fnt` files (verified in this build):

| `UIFont` | `lineHeight` |
|---|---:|
`NewSmall` | 13 |
`Small` | 16 |
`Medium` | 23 |
`Large` | 26 |
`Dialogue` | 20 |

Never hardcode these; call `getTextManager():getFontHeight(font)`. The numbers are here to sanity-check a measurement, not to replace it. Other faces exist (`Massive`, `Code*`, `Sdf*`, the `MainMenu` faces); none are used by this mod and their sizes drift.

`BridgeWindow.lua` defines `FONT_BODY = UIFont.Small` and `FONT_HEAD = UIFont.Medium`. `refreshFonts()` rebuilds `FONT_BODY`, `FONT_HEAD`, `FONT_S`, and `FONT_M` after a UI-scale change; it is defined in three files (`BridgeWindow`, `BridgePregame`, `BridgeAppearance`), not one.

## Measuring

```lua
local tm = getTextManager()
local h = tm:getFontHeight(UIFont.Small)
local w = tm:MeasureStringX(UIFont.Small, text)
local y = tm:MeasureStringY(UIFont.Small, text)
```

For zoomed text, multiply the measured width and height by the zoom factor. `getFontHeight` is per font and is the divisor for the zoom formula below.

## Drawing

On any `ISUIElement`:

```lua
self:drawText(text, x, y, r, g, b, a, font)
self:drawTextCentre(text, x, y, r, g, b, a, font)
self:drawTextRight(text, x, y, r, g, b, a, font)
self:drawTextUntrimmed(text, x, y, r, g, b, a, font)
```

The `TextManager` equivalents are `DrawString`, `DrawStringCentre`, and `DrawStringRight`, taking the font as the first argument.

## Custom sizes — `drawTextZoomed`

`UIFont` is a fixed enum. For any size you pick, use the vanilla zoomed method:

```lua
self:drawTextZoomed(text, x, y, zoom, r, g, b, a, font)
```

It calls `UIElement.DrawText(font, text, x, y, zoom, ...)`, which adds the element's absolute position to `x`/`y` and passes `zoom` through to `TextManager.DrawString` → `AngelCodeFont.drawString(x, y, scale, ...)`. **The origin is not scaled — only the glyphs and advance are.** So you position the already-zoomed top-left yourself.

```lua
local font = UIFont.Small
local desiredPixels = 20
local zoom = desiredPixels / getTextManager():getFontHeight(font)
```

Centering, with the zoom applied to both measured axes:

```lua
local tm = getTextManager()
local tw = tm:MeasureStringX(font, text) * zoom
local th = tm:getFontHeight(font) * zoom
local drawX = x + (width - tw) / 2
local drawY = y + (height - th) / 2
self:drawTextZoomed(text, drawX, drawY, zoom, 1, 1, 1, 1, font)
```

Do not ship a static px→zoom table. It is a function of `getFontHeight` and goes stale with the build; compute it.

## Which font path to use

- A specific pixel size independent of the enum → `drawTextZoomed` with a `UIFont` and a computed zoom.
- Text that should follow the game's font-size option → `UIFont.AutoNormSmall` / `AutoNormMedium` / `AutoNormLarge`.
- A size that must also follow `BridgeUIScale` → multiply the zoom by the current scale factor.

## `zomboidNormalXX` (11–24)

The game ships `zomboidNormal11.fnt` … `zomboidNormal24.fnt`, exposed through:

```lua
local font = getTextManager():getNormalFromFontSize(points) -- 11..24
```

`TextManager` allocates `normal = new AngelCodeFont[14]` and returns `normal[points - 11]`, so the range is exactly 11–24 and anything else is out of bounds. These are the Latin `Corbel` face; do not use them for CJK or Cyrillic. They are for measurement and direct `AngelCodeFont` drawing; for ordinary UI text prefer `drawTextZoomed`.

## Custom font files

1. Put the `.fnt` and its `.png` atlas under `media/fonts/` in the mod.
2. `local font = AngelCodeFont.new("media/fonts/myfont.fnt", "media/fonts/myfont_0.png")` — the game resolves mod virtual paths.
3. Draw with `font:drawString(x, y, text, r, g, b, a)` or `getTextManager():DrawStringCentre(font, ...)`.

Keep the `.png` name aligned with the `page file=` entry in the `.fnt`.

## Translations and glyph coverage

All user-facing text goes through `tr(key)` / `BridgeData.text`. A missing glyph is **invisible, not a box** — `AngelCodeFont` skips null entries, so a silent gap means glyph coverage, not position. `Small`/`Medium`/`Large` use the game's language font sets and cover the supported languages; `zomboidNormalXX` do not. Test long translations (German, Russian, Chinese) for clipping.

## Translation file routing

`zombie.core.Translator.getTextInternal` routes a lookup by key prefix to a separate map, and each map is loaded from the same-named JSON file under `media/lua/shared/Translate/<lang>/` (`Translator.BY_NAME`):

- `UI_*` → `UI.json`
- `IGUI_*` → `IG_UI.json`
- `Sandbox_*` → `Sandbox.json`

A key put in the wrong file is never found: `getText` returns the raw key string. This is why Key Bindings labels (`UI_optionscreen_binding_*`) belong in `UI.json`, not `IG_UI.json`. A missing key in the correct file also returns the raw key; there is no cross-file or automatic English fallback beyond the game's language fallback chain.

Key Binding screen labels: `MainOptions.lua` calls `getText("UI_optionscreen_binding_" .. value)` for every non-section entry in the global `keyBinding` table; section entries `[Name]` strip the brackets and use `UI_optionscreen_binding_Name`. SMW's labels live in `Translate/<lang>/UI.json` in all 28 locales: `UI_optionscreen_binding_Stay With Me`, `..._Companion Wheel`, `..._Companion Menu`, and `..._Companion Seat Puppet`.

## Reference: the tab bar

`BridgeWindowMain:buildPages` sets the tab metrics:

```lua
self.panel.tabFont = UIFont.Small
self.panel.tabZoom = 1.25
self.panel.tabHeight = math.floor(
    getTextManager():getFontHeight(self.panel.tabFont) * self.panel.tabZoom)
```

Then each view's width:

```lua
for _, viewObject in ipairs(self.panel.viewList) do
    viewObject.tabWidth = math.floor(
        getTextManager():MeasureStringX(self.panel.tabFont, viewObject.name) * self.panel.tabZoom
    ) + self.panel.tabPadX
    if viewObject.tabWidth > self.panel.maxLength then
        self.panel.maxLength = viewObject.tabWidth
    end
end
```

`BridgeWindowMain.renderTabs` centers each label:

```lua
local font, zoom = panel.tabFont, panel.tabZoom or 1.25
local textY = math.floor(
    (panel.tabHeight - getTextManager():getFontHeight(font) * zoom) / 2)
local tw = getTextManager():MeasureStringX(font, viewObject.name) * zoom
panel:drawTextZoomed(viewObject.name, x + (tabWidth - tw) / 2, textY,
    zoom, 1, 1, 1, 1, font)
```

To change the tab text size, change only `tabZoom`.

## Pitfalls

- `UIFont` is fixed; a custom pixel size needs `drawTextZoomed`.
- `drawTextZoomed` scales glyphs and advance, not the origin — measure with the zoom factor when centering.
- A missing glyph is invisible, not a box.
- `getNormalFromFontSize` accepts only 11–24.
- `zomboidNormalXX` are Latin-only.
- `fitText`/`textW` have four copies each; a fix in one is a fix in one.
- Verify at 1x and 4x UI scale; a layout that clips at 4x is not fixed at 1x. Restart the game to test Lua and font changes.
