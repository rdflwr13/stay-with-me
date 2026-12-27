# Optional-Mod Compatibility Guards (`BridgeCompatClient.lua`)

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of optional-mod compatibility guards in Contents\mods\Bridge\common\media\lua\client\compat\BridgeCompatClient.lua; currently covers EFZ isLocalPlayer injection and the TchernoLib don't-attack guard. Other shims stay with their domain owners. -->

This manual owns the optional-mod shims in `Contents/mods/Bridge/common/media/lua/client/compat/BridgeCompatClient.lua` that have no domain owner. The current entries cover EFZ and TchernoLib; other shims in the same file are not restated here.

## EFZ compatibility (`Escape From Zomboid Firearms`)

- `efzActive()` is the existing activated-mod check (`efzOn` cache; `EscapeFromZomboidFirearms` or `EscapeFromZomboidFirearmsServer`, bare or `\`-prefixed).
- `BridgeEFZCompat.patchBody(body)` returns `false` immediately when `not efzActive()`. Do not inject `isLocalPlayer` onto `IsoZombie` when EFZ is inactive.
- The EFZ `Events.OnGameStart` handler skips `fromWorld()` and `patch(Bridge.body)` when `not efzActive()`.
- The EFZ `Events.OnTick` handler returns immediately when `not efzActive()`; this preserves the existing `efzRescan` guard.
- `BridgeEFZCompat.visible` and `gripUpdate` behavior are unchanged. The unrelated `swmInstallAutoAll` Auto All compatibility registration in the same block is not EFZ-gated and must keep running when EFZ is absent.

## TchernoLib don't-attack guard

- `BridgeCompatTcherno.patchDontAttack()` wraps `PlaVar.onZombieUpdateDontAttack` when `PlaVar` is a table and the handler is a function.
- It removes the original handler and any previous SWM wrapper, then adds an SWM wrapper that returns for nil targets or targets where `instanceof(target, "IsoPlayer")` is not true. `IsoPlayer` targets and `IsoAnimal` targets pass through to the original handler because `IsoAnimal extends IsoPlayer` in B42.
- Wrapping is idempotent through `PlaVar._swmDontAttackWrapped`.
- It is called from `Events.OnGameStart` and retried every 30 ticks from `Events.OnTick` until it succeeds or TchernoLib is confirmed absent (no `PlaVar` table and neither `TchernoLib` nor `\TchernoLib` in `getActivatedMods()`).
- On first wrap it logs once: `[BridgeCompat] guarded TchernoLib don't-attack target type`.
- Why: EFZ supplies `isLocalPlayer` on the companion `IsoZombie`; the wrapper keeps `PlaVar.onZombieUpdateDontAttack` from receiving a non-player target. The exact TchernoLib `PlaVar.getIsoPlayerKey` error path is not re-verified here.

## New-Mod Integration Edit Rules

These apply only to a new-mod integration fix, not to user-authorized cleanup/refactor plans:

1. Preserve the original function first; add the new-mod fallback after it.
2. Never rewrite, replace, or restructure a working function to support a new mod.
3. Never convert exact matching into global family matching.
4. Never change defaults to make the new mod work.
5. Never change save fields, encoder order, network messages, or event registration for a new-mod-only issue.
6. Always use a dedicated predicate such as `if isModXItem(desc) then ... end`.
7. New-mod code must be inert when the mod is absent and for base-game items and other mods.
8. Prefer one small wrapper over scattered shared-code edits.
9. No refactors, formatting changes, renames, or "while I'm here" edits.
10. No speculative API rewrites based on decompiled classes or another game version.
11. If the API is uncertain, add logging and stop; if the cause is uncertain, see **Unknown Cause Rule**.
12. Keep the old code path byte-identical wherever possible.
- Why: EFZ supplies `isLocalPlayer` on the companion `IsoZombie`; the wrapper keeps `PlaVar.onZombieUpdateDontAttack` from receiving a non-player target. The exact TchernoLib `PlaVar.getIsoPlayerKey` error path is not re-verified here.