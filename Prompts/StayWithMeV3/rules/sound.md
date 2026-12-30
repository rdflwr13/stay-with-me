# Sound, Voice, and Audio Rules

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the audio layer: one-shot voice lines, styled playback, world sounds, fence material, voice prefixes and styles, the moodle parameter, sound lifecycle and stop patterns, the sound-script inventory, the consumer index, and breathing audio. -->

## Existing Sound, Voice, and Audio Systems (Mandatory)

Three files own the audio **layer**. Name the layer before you touch anything; `BridgeBreath` and the task files are consumers through this layer.

| Layer | Owner |
|---|---|
| Emitter playback | `client/world/BridgeSound.lua` (198 lines) — `BridgeSound.*` |
| Voice-prefix suppression | `shared/BridgeVoice.lua` (318 lines) — `BridgeVoice.*` |
| Style source | `BridgeData.voiceOf`, `BridgeData.defaultVoice`, `BridgeData.cleanVoice`, `BridgeVoice.engineStyles`/`registerStyle`/`stylesFor`/`findStyle`/`applyStyle` |

### BridgeSound

| Axis | Owner | What it does |
|---|---|---|
| Styled playback (private) | `playStyled(emitter, sound, voiceType, pitch)` | Tries `emitter:playVocals(sound)`; on `nil`/`0` falls back to `emitter:playSound(sound)`; on success sets `CharacterVoiceType` and `CharacterVoicePitch`. Returns `id, path` where `path` is `"vocals"` or `"sound"`. |
| One-shot voice line | `BridgeSound.voice(body, name, gap, style)` | Applies the gap per `prefix..suffix` key, builds the sound name from the style prefix, plays it, retries once with `BridgeData.defaultVoice` prefix on failure, returns a description string. Refusals are `"no body"`, `"too soon"`, `"no emitter"`. |
| Persistent event | `BridgeSound.event(body, sound, style)` | Calls `playStyled` and returns the raw handle so the caller can stop it. |
| One-shot SFX | `BridgeSound.sfx(body, sound)`, `BridgeSound.sfxAt(body, sound, volume)` | Plain `playSound`, nothing vocal. `sfxAt` adds `setVolume`. |
| World sound | `BridgeSound.world(sound, square, radius, gain)` | `getSoundManager():PlayWorldSound(sound, square, 0, r, g, true)`; defaults `r=10`, `g=1.0`. |
| Fence material | `BridgeSound.fenceMaterial(body, high)`, `BridgeSound.fence(body, sound, high)` | Scans her square plus four neighbours for `isHoppable`/`isTallHoppable`, reads `FenceTypeLow`/`FenceTypeHigh`, maps the name through the `FENCE_LOW`/`FENCE_HIGH` tables, and sets the FMOD parameter on the handle. Unknown material falls back to `Wood` (0). |
| Preview | `BridgeSound.preview(body, style, name)` | `voice` with gap 0, default name `ShoutHey`. |
| Diagnostics | `BridgeSound.info`, `last`, `logged`, `history` | `info` is the last result string; `logged` dedupes log lines so a repeated sound logs once; `history` appends each `sfx` sound name (capped at 128) for harness/dev inspection. |
| Zombie-target callbacks | `SWMZombieTargetDefenseFail(roll)`, `SWMZombieTargetSfx(name)` | Lua callbacks from the targeting plugin; `SWMZombieTargetDefenseFail` routes to `BridgeSound.defenseFail`, and `SWMZombieTargetSfx` plays `BridgeSound.sfx(Bridge.body, name)` (used for `ZombieRipClothing` after companion clothing holes). |
| Automatic voice bark | `BridgeSound.voiceAuto(body, name, gap, style)` | Returns `"quiet"` when `Bridge.quiet()`; otherwise calls `BridgeSound.voice`. Use for automatic barks. |

### Speech lines (BridgeSpeech)

`client/social/BridgeSpeech.lua` owns the text speech API. `BridgeSound` owns playback; `Bridge.speak*` resolves the line and calls `Bridge.speakText`.

| Axis | Owner | What it does |
|---|---|---|
| Text speech | `Bridge.speakText(text, opts)` | The single quiet gate. If `Bridge.quiet()` and `opts.ack ~= true`, records `lastSpokeText`/`lastSpokeWhere = "quiet"`, calls `Bridge.markSpeech()`, writes `Bridge.bridgeEvent(opts.kind or "line", text)`, and returns the text without speaking. Otherwise speaks. |
| Keyed speech | `Bridge.speak(key, a, b, opts)` | Resolves `BridgeSpeech.getSay(key, a, b)`, rebuilds `opts` as `{ ack, kind = opts.kind or key }` (any other field is dropped), and calls `speakText`. |
| Job speech | `Bridge.speakJob(key, a, b, opts)` | Requires `Bridge.speechAllowed(key, "ambient")`, within 12 tiles same floor, under the `T.jobSay` cap, then calls `Bridge.speak`. |
| Job text | `Bridge.speakJobText(text, opts)` | Same three gates (`speechAllowed`, distance, `T.jobSay`), `opts.kind = "job"`, then `speakText`. |
| Ack speech | `Bridge.speakAck(key, a, b)` | `Bridge.speak(key, a, b, { ack = true })`. Skips only the quiet branch; still resolves `getSay`. |
| Ack text | `Bridge.speakAckText(text)` | `Bridge.speakText(text, { ack = true })`. Skips only the quiet branch. |
| Variant speech | `Bridge.speakPick(base, count, a, b)` | Picks `base .. n` (1..`count`, `ZombRand`) when `BridgeSpeech.exists("IGUI_NotAlone_Say_" .. base .. n)` is true, otherwise falls back to `base`; calls `Bridge.speak`. Used for numbered Say lines such as `CooldownEat2`. |
| Quiet predicate | `Bridge.quiet()` | True when `Bridge.muteLines` or `Bridge.quietLines` is set by `quiet on`. |
| Event kind | `opts.kind` | `"line"` for direct `speakText`, the key for `speak`/`speakJob`, `"job"` for `speakJobText`. Used only on the quiet path's `Bridge.bridgeEvent`. |

`BridgeAmbient.update` returns early while quiet and clears `BridgeAmbient.prev`; `BridgeSocial.update` reads `Bridge.quiet()` before `zombiesNear(12)`. `BridgeSleep` and the mourn MP path use `Bridge.speakText`, not `Bridge.say`. `Bridge.say` is still defined in `BridgeMain.lua` and stays the direct-reply path for `cmd say`.

### BridgeVoice

`BridgeVoice` suppresses vanilla zombie vocal aliases and manages voice style.

| Axis | Owner |
|---|---|
| Alias list | `BridgeVoice.ZOMBIE_ALIASES` — 30 vanilla aliases; the only set `suppress` stops |
| Silence marker | `BridgeVoice.SILENT_PREFIX = "NotAZombie"` |
| Prefix write | `BridgeVoice.applyPrefix(body)` — sets the descriptor prefix to `NotAZombie`, memoized for 10 ticks |
| Prefix restore | `BridgeVoice.restore(body)` — only if the prefix is `NotAZombie`; restores `FemaleZombie`/`MaleZombie` by `isFemale()` |
| Alias stop | `BridgeVoice.suppress(body)` — `stopSoundByName` for every alias |
| Both | `BridgeVoice.ensure(body)` — `applyPrefix` then `suppress` |
| Style list | `BridgeVoice.engineStyles()` — engine styles via `getAllVoiceStyles()`, falling back to the 8-entry `VANILLA_STYLES` table when the engine returns none |
| Style registry | `BridgeVoice.registry`, `registerStyle(style)` — validated: name/prefix ≤48 chars, prefix `[%w_]` only, `type` clamped 0..15, duplicate `prefix:type` rejected |
| Style filter | `BridgeVoice.stylesFor(gender)` — `male` → bodyType 2, otherwise 1; bodyType 0 means any |
| Style lookup | `BridgeVoice.findStyle(name, prefix, type)` |
| Style apply | `BridgeVoice.applyStyle(body, voice)` — `setVoiceType`, `setVoicePitch` |
| Diagnostics | `BridgeVoice.info(body)` — `prefix`, `vname`, and which aliases are currently playing |

### Sound lifecycle and stop

Return values, verified in `BridgeSound.lua`: `sfx` and `sfxAt` return the sound id, or `nil` when the body is nil or `playSound` returns `0`. `event` returns the raw handle (`0` on nil body or emitter). `world` returns the id. `voice`, `preview`, and `fence` return description strings, not ids.

One-shot vs persistent: `sfx`/`sfxAt` are plain one-shot `playSound` calls; a sound whose script sets `loop = true` loops until stopped. `event` is the persistent wrapper, but it is voice-styled, so it is **not** the right wrapper for a plain SFX loop.

Stop patterns in use:

- `body:getEmitter():stopSound(id)` — stops one handle. Used by `BridgeTaskBrushTeeth`, `BridgeTaskShowerBath`, `BridgeTaskFillWater`, `BridgeTaskEmptyFluid`, and `BridgeBreath`.
- `body:getEmitter():stopSoundByName(name)` — stops every instance of that name. Used by `BridgeVoice.suppress`, `BridgeOutfit` (surprised-player cue), and `BridgeTask.kinds.eat.leave`.

**The invariant:** whoever starts a sound that can loop stops it in `leave`/teardown, by handle or by name. Both patterns are in use and correct; match the stop to how the sound was started. A job that starts audio must stop it in its own `leave`.

**Logging caveat:** `BridgeSound.logged` dedupes log lines, not playback. A looping sound logs once and is silent in the log afterward; absence of repeat `[BridgeSound]` lines is not proof it stopped.

### BridgeBreath (breathing audio)

`client/world/BridgeBreath.lua` is a fourth audio producer and the only owner of breathing. Do not add a second breath loop.

- `BridgeBreath.tick` runs on `Bridge.every(5)`.
- Plays `NA_BreathFemale` / `NA_BreathMale` via `BridgeSound.sfxAt` at `SOUND_GAIN (0.6) * breathingVolume`, multiplied by `getSoundManager():getSoundVolume()` when available.
- `loop = false`; stops by handle with `body:getEmitter():stopSound(id)`.
- `tierFor(stamina)`: `0` when stamina ≥ 0.75 (no breath), `1` above 0.50, `2` above 0.25, `3` above 0.10, `4` otherwise; defers to `BridgeFight.exhaustionLevel` when present.
- `intervalFor(tier)`: 480 / 360 / 300 ticks for tiers 1–3, 120 for tier 4. `RETRY_TICKS = 60`, `BUSY_RETRY_TICKS = 10`.
- `breathingVolume`: sandbox `BreathingVolume` (1–4) maps to `0 / 0.5 / 1 / 1.5`.
- Stops when not the owner client, kind is not `zombie`, volume is 0, body dead, invisible, in a vehicle, or no emitter. It checks `emitter:isPlaying(alias)` before replaying.

### Sound script inventory

`Contents/mods/Bridge/common/media/scripts/sounds_staywithme.txt`:

| Sound | Clip | Category | Notes |
|---|---|---|---|
| `NA_HeadSmash` / `NA_HeadStab` / `NA_HeadSlice` | vanilla `Zombie/Head*` | Zombie | `distanceMax = 20`, `volume = 1.0` |
| `NA_BreathFemale` / `NA_BreathMale` | `media/sound/na_breath_*.ogg` | Object | `loop = false`, `is3D`, `distanceMax = 4`, `volume = 0.6` |
| `NA_BrushTeeth1..4` | `media/sound/Brush_Teeth*.ogg` | SFX | `loop = false`, `is3D`, `distanceMax = 20`, `volume = 0.2` |

No `Eating` sound is defined here; the eat task uses a vanilla eating sound. New mod sounds go in this file.

### Vanilla eating sounds

`media/scripts/generated/sounds/player/sounds_player_eating.txt` defines one-shot: `Eating`, `EatingCrispy`, `EatingDeadAnimal`, `EatingFruit`, `EatingMushy`, `EatingSoup`, `Swallowing`. `BridgeTask.EAT_SOUND = "Eating"`. The eat task plays `item:getCustomEatSound()` or the fallback `"Eating"` via `BridgeSound.sfx`, and `eat.leave` stops it (see **Sound lifecycle and stop**).

### Hard rules

1. Do not use `BridgeSound.voice` for a persistent event; it applies a gap and returns a description string.
2. Do not duplicate `playStyled`; call it.
3. Keep `BridgeSound.voice`, `sfx`, `sfxAt`, `preview`, `fence`, `world`, `event`, and `playStyled` behavior unchanged; return types are in **Sound lifecycle and stop**.
4. Do not read the descriptor prefix for style; use `BridgeData.voiceOf`/`defaultVoice`/`cleanVoice`. The companion descriptor is `NotAZombie` by design.
5. Do not add `VoiceMale` or `VoiceFemale` to `BridgeVoice.ZOMBIE_ALIASES`.
6. Persistent voice paths: `IsoPlayer.updateVocalProperties` uses `playSoundLocal(prefix)` and `ParameterMoodles`; `IsoZombie.updateVocalProperties` uses `ZombieVocalsManager`. Do not assume the player path runs for the companion.
7. `MoodleEndurance` is the FMOD parameter built by `ParameterMoodles` as `"Moodle" + "Endurance"`. The engine value is `getMoodleLevel(ENDURANCE) / 4`, producing `0.00 / 0.25 / 0.50 / 0.75 / 1.00`. Verify the moodle thresholds before claiming an exact player mirror.
8. Stamina is `BridgeExercise.stamina()` with fallback `1 - BridgeFight.fatigue`; the full endurance model, and the rule against a second source, are owned by `rules/npc-stats.md`. Do not read `CharacterStat.ENDURANCE` as an additional trigger.
9. Cadence is `Bridge.every`. Do not add a private frame counter or a second tick loop.
10. MP owner gate is `Bridge.mp` plus `BridgeData.owner()`. Do not start client audio on every client unless the requirement explicitly says so.
11. Logging and debug are `BridgeLog.on()` and `Bridge.run("sound")`. Do not add per-tick logging; log state transitions only.
12. Do not edit base-game sound scripts, `SoundBanks.lua`, or `ZomboidSound.bank` for a Stay With Me audio feature. Use the existing `VoiceMale` / `VoiceFemale` aliases and the existing parameter path.
13. **A fence sound needs its material parameter or it is the wrong sound.** `fence` must set `FenceTypeLow`/`FenceTypeHigh` on the handle; a fence sound with no parameter is a wood fence by accident.
14. **A world sound comes from a square, not the body.** Use `BridgeSound.world(sound, square, radius, gain)` for anything heard at a location; `sfx`/`sfxAt` are body-emitter only.
15. A new voice is a `registerStyle` call with a valid prefix, not a second list, registry, or name map.
16. **`BridgeVoice.info` is the proof.** A voice-prefix claim is verified by `info(body)` reporting `prefix=NotAZombie` and `playing=none`; a style claim by the descriptor type and pitch.
17. There is no `BridgeSound.stop`; do not add one. Loop-stop ownership is the invariant above.
18. For a plain SFX loop use `sfx` and stop it; do not use `event`.
19. Absence of repeat `[BridgeSound]` lines is not proof a loop stopped; verify with the handle or `emitter:isPlaying`.
20. **`Bridge.speakText` is the only quiet gate.** `ack = true` bypasses it; do not add a second `Bridge.quiet()` check at a call site.
21. Automatic barks use `BridgeSound.voiceAuto`; `voice` is for direct and preview calls.
22. **`Bridge.speakAck`/`Bridge.speakAckText` are for immediate order acknowledgements only.** Do not use them for automatic lines.
