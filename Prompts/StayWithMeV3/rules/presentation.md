# Light, Home Zone, and Translation Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of lighting, the home zone, and user-facing text. Animation and audio are separate: rules/animation.md and rules/sound.md. -->

### Existing Home Zone System

`BridgeHome` is the player's home zone marker. It stores the home rectangle and floor range, draws the designation zone, and owns `get`, `contains`, `center`, `includedFloors`, `allFloorsOn`, `syncHandle`, `requestSet`, `confirmClear`, and `statusText`. It is not just a deposit, loot, or storage system. `BridgeDeposit`, `BridgeFetch`, `BridgeSocial`, `BridgeCallout`, and `BridgeMenu` are consumers of the home zone.

Do not create a parallel home-zone, designation, or floor-range tracker. Extend `BridgeHome` and its existing functions.


### Existing Light and Torch System (Mandatory)

Light is already implemented. Extend these owners; do not add a second light system (one-owner and optional-module rules in `rules/edit-gate.md`).

- `BridgeLight` samples the world light. Public: `at`, `decide`, `invalidate`, `probe`, `statusText`, `selftest`; the samplers (`sampleRaw`, `sampleCheap`, `sampleScans`) are locals.
- `BridgeTorch` owns the decision and the beam. Public: `update`, `renderFrame`, `kickProbe`, `report`, `roomLit`, `externalLight`, `darkHere`, `offForCar`, `onServerState`, `clearAll`; `placeBeam`, `setBeamActive`, `releaseEntry`, `probeTick` are locals — do not call them from another file.
- `BridgeAreaScan` exposes `light = { lvl, dark }` from `BridgeLight.at(body)`; the awareness layer renders the room-light word from `lvl`. The light system itself is unchanged.
- `BridgeTorchShared` owns the policy: `wantOn`, `isDark`, `CFG`, `findTorch`, `findBattery`, `charge`, `rangeOf`, `beamPoint`, `drain`, `swapBattery`, `darkAt`, `apply`, `keyOf`, `inCombat`. `ensureBattery` and the test `override` are locals. `findTorch`/`findBattery` iterate `BridgeInventoryScan.items(body)`; the old shared `eachItem` helper was deleted in favour of it (see `rules/inventory-scan.md`). `BridgeHeal` keeps its own local `eachItem`, which also calls the scanner.

Ambient is `raw` minus `torchLight`, where `torchLight = max(r,g,b) * (1 - dist/radius)` (linear falloff, validated against `getLightLevel`). Do not re-enable the beam-off probe (`kickProbe`/`probeTick`): `kickProbe` has no caller, the path is inert, and re-enabling it caused the strobe.

`wantOn` turns off for `roomLight` (switch on), `daylight`, `foreignLight*`, `vehicleLight`, no torch, empty charge, owner not within `CFG.NEAR` (20 tiles, same floor, `|dz| < 1`), or `lvl >= DARK_HI`; otherwise on. Hysteresis: off needs `DARK_HI` 0.55, on needs below `DARK_LO` 0.45, or `DARK_LO_IN` 0.50 indoors. The torch stays off while lying (`BridgeTask.isLying`).

`getLampostTotalR`/`getLightInfluenceR` are 0/empty in this build; do not rely on them.

**Two beam modes.** Point (fallback, always available): `placeBeam` walks forward up to `beamReach` (2, scaled) tiles, stops at a blocked tile, and adds an `IsoLightSource` via `cell:addLamppost`; `renderFrame` releases and re-places it every `BEAM_MS` (500 ms). Native (optional): the `ZombieTorch` shim from the `BridgeFlashlightBeam` mod drives the engine's real torch cone. `placeBeam` tries native first and **falls through to the point body when `ZombieTorch.set` returns false** (pool full, disabled, or `LightingJNI.init` false); an early `return` there leaves her dark. `beamMode` stays `nil` until resolved, so a class exposed after the Lua file loads is not missed; a bounded `OnTick` retry (600 ticks) then locks `"point"`.

**The engine never builds a torch for an `IsoZombie`.** `LightingJNI.checkLights` loops only `IsoPlayer` and `VehiclePart` (`LightingJNI.java`, build 42.20, `checkPlayerTorches` L168, player loop L442), and `IsoGameCharacter.TorchInfo.set` has only `(IsoPlayer, InventoryItem)` and `(VehiclePart)` overloads (L17607, L17625). That is the whole reason the plugin exists; do not expect a vanilla call path to light her. `LightingJNI.getTorches` has **no vanilla caller** — `Patch_GetTorches` feeds Viewpoint only, so it changes nothing in the base game.

**Do not call engine torch getters from Lua.** `getTorchDot` and `isTorchCone` do not exist on the mod's Lua side; they are read only inside the Java shim, which fills `TorchInfo` from `getLightDistance`/`getLightStrength`. Native ids are `ID_BASE = 3500`, `ID_COUNT = 8`, so at most 8 companions can hold a native cone; the rest fall back to the point light. All shim state is under a static lock and any `Throwable` calls `disable`, after which `available()` is false and every companion uses point mode.

**Torch mode is `off` or `auto` only.** `BridgeData.TORCH_MODES = { off, auto }`, `DEFAULT_TORCH = "off"`, and `cleanTorchMode` rejects anything else — `IGUI_NotAlone_OptTorchFollow` is translated but is not an accepted mode; add a "Follow" mode by extending `TORCH_MODES` first, not by adding the string.

**Weapon-mounted lights are a torch source, not a second light system.** `BridgeTorchShared.weaponLight(body)` checks primary then secondary hand and returns the first weapon part with `getLightStrength() > 0`; `findTorch` returns it before scanning her inventory.

- A hand item qualifies only if `instanceof(gun, "HandWeapon") and gun:isRanged()`. Melee weapons are also `HandWeapon`; without the `isRanged()` test a melee weapon with a light part lights her.
- `BridgeGunRules.eachWeaponPart(gun, fn)` is the single weapon-part walk (also used by `applySilencer`). Do not write a second `getAllWeaponParts` loop; add a predicate and call it.
- `getAllWeaponParts` exists only on `HandWeapon` (`HandWeapon.java` L1689; `WeaponPart` only calls it on another weapon). Test `type(gun.getAllWeaponParts) == "function"` before calling it — on a torch or bag the method is nil and Kahlua raises a hard engine exception that `pcall` does not catch. `pcall` is not proof a method exists. `partCount` needs the same guard because it runs before either hand is known to be a gun.
- `weaponMemo` is identity-keyed, not time-only: a hit needs the same primary and secondary items, the same part counts, and to be inside `memoTtl()`, so a swap, holster, or part add/remove is an immediate miss. A plain TTL cache would delay it.
- `WeaponPart extends InventoryItem implements Drainable` but does not override `IsDrainable`, so `charge(part)` returns 1. `drain` returns `false, "weapon-light"` before the `isDrainable` and charge checks, and `BridgeTorchServer.torchTick` kills the beam only on `"none"` or `"not-drainable"`, so `"weapon-light"` survives. Do not add a drain reason without checking that kill list.

**Build.** The shim lives in `Contents/mods/src/swmflashlight` and builds to `Contents/mods/StayWithMeFlashlightBeam/…/StayWithMeFlashlightBeam.jar`. Build and jar-layout rules are owned by `rules/viewpoint-java.md`; read it before touching either jar.

This section owns the ambient and torch light system only. The `lightsOn`/`lightsOff` **job** is not owned here: its targets come from `BridgeWorkSelect.lightsIn` (see `rules/workselect.md`), and its execution is the `U.lightSpec` path through `U.openingUpdate` in `BridgeTask.lua`, while its `lightsOn`/`lightsOff` job tables live in `client/work/tasks/BridgeTaskOpenings.lua` (which also owns `kinds.openDoors`). `IsoLightSwitch` has no `getOppositeSquare`; `U.lightStand` guards that before calling `BridgeTask.doorStand`.


### Key Bindings and Sandbox Controls (Mandatory)

- Keyboard/mouse hotkeys are Project Zomboid Key Bindings, not sandbox options. `BridgeRadial.installKeybind` (`Companion Wheel`, default `Mouse.BTN_3`), `BridgeMenu.installWindowKeybind` (`Companion Menu`, default `KEY_F8`), and `BridgeSeatPuppet.installKeybind` (`Companion Seat Puppet`, default `KEY_F7`, singleplayer only) append entries to the global `keyBinding` table under section `[Stay With Me]`.
- Their labels are `UI_optionscreen_binding_Stay With Me`, `UI_optionscreen_binding_Companion Wheel`, `UI_optionscreen_binding_Companion Menu`, and `UI_optionscreen_binding_Companion Seat Puppet` in every `Translate/<lang>/UI.json`. They must not be placed in `IG_UI.json` (see `rules/ui-text.md`); `MainOptions.lua` resolves them with `getText("UI_optionscreen_binding_" .. value)` and strips brackets from `[section]` entries.
- `MainOptions.loadKeys` registers `keyBinding` entries with `getCore():addKeyBinding` at main-menu startup and applies saved key-file overrides; runtime handlers check `getCore():isKey(name, key)`. Key Bindings is the sole owner. Do not re-add sandbox key options (`StayWithMe.CompanionWheelKey`, `CompanionMenuKey`, `SeatPuppetKey`) or an `OnGameStart` sandbox overwrite.
- Controller options (`StayWithMe.CompanionWheelController`, `CompanionWheelControllerButton`, `CompanionWheelSelectButton`) remain sandbox because PZ's Key Bindings screen has no controller-button binding; move them to SWM client settings if relocating them.

### Translations and User-Facing Text (Mandatory)

All user-facing text uses the mod's keys: `tr("Key")` for menu labels, `Bridge.speak("Suffix")` for speech (resolves `IGUI_NotAlone_Say_<Suffix>`), and `getText("IGUI_NotAlone_...")` where needed. Never hardcode English in `tip(...)`, `addOption(...)`, or `speakText(...)`.

- Ack lines use `Bridge.speakAck`/`Bridge.speakAckText` and still resolve `IGUI_NotAlone_Say_*`; they bypass the quiet gate. Automatic voice barks use `BridgeSound.voiceAuto`, not `BridgeSound.voice`.

New keys go in every packaged locale under `Translate/` in the file matching the key prefix: `IGUI_*` → `IG_UI.json`, `UI_*` → `UI.json` (key-binding labels and options-screen text), `Sandbox_*` → `Sandbox.json`; see `rules/ui-text.md` **Translation file routing**. If a locale is missing, state the English fallback behavior and get explicit approval before shipping. Menu keys use the `IGUI_NotAlone_` prefix; speech keys use `Say_*`. A hardcoded string in a menu or tooltip is a failed edit.

**Line consolidation.** When reducing user-facing lines, preserve the specific and remove the generic: a feature-specific line (e.g., `ReadStart`) outranks a shared generic (e.g., `JobStart`). Never delete the specific to keep the generic. If a simplification would make lines unreachable, report the count and choose the change preserving the most specific content; do not invalidate existing content. "One line like every other job" means one line, and it is the feature-specific line. Deleting it is a behavior change; see **Existing Systems Gate** items 6 and 16 in `rules/edit-gate.md`. Two named items are two entries. "Put X back" restores X's entry (or label), not a rename; if the user also says "don't remove Y," both X and Y must exist. Do not toggle one line between two labels.
