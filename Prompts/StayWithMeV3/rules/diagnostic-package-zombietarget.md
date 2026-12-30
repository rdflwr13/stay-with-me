# Diagnostic Package Rules — Stay With Me Zombie Target

<!-- Loaded with rules/diagnostic-package.md. Owner of the StayWithMeZombieTarget (BridgeZombieTarget) package overrides: candidate lists, whole-file rules, target README overrides, target local facts, target inventory, audit ratios, and the decompiled-Java exception. Where this file conflicts with the base, this file wins; all unnamed base rules still apply. -->

## Scope and load pair

Loaded with `rules/diagnostic-package.md` for artifact requests concerning `StayWithMeZombieTarget` (mod id `BridgeZombieTarget`) or zombies not targeting or attacking the companion NPC on MP/SP. The base file owns the artifact trigger, authorization, ambiguity question, README seven-section shape (except the overrides below), no-line-numbers rule, build-order core steps, zip verification, and generic no-fixes/no-speculation rules. Base movement examples in its README §3/§5 and "Two sections that make the package work" are replaced by the target examples below.

## Overrides to base

- **Write files first (skeleton):** create the package directory, copy or extract the log, copy all current `.java` files under `src\swmzombietarget` whole, and write the README skeleton with its seven headings. Involved decompiled classes are selected from the function inventory and template, then copied after the skeleton and before README completion and zipping. The base call-7 failure rule still applies.
- **Template and CODE rule:** use the target template below. All current target-mod `.java` files ship whole as `CODE-[File].txt`; the base `CODE-[File]-[area].txt` crop and 150-line rules are overridden. The base no-activity exclusion does not apply to the fixed target-mod source set.
- **Decompiled Java:** the base `Do not include decompiled Java unless...` prohibition is overridden. Ship every involved class from the candidate list whole as `JAVA-[Class].txt`.
- **README §3/§4/§5:** use the `CODE/JAVA file` wording and target field/asymmetry requirements below.
- **README §7:** add an `Excluded candidates` subsection for uninvolved candidate decompiled classes and the reason each was excluded; package contents still list only files in the zip.
- **Local facts, Build order step 3, Function inventory, Pre-zip audit, Do not:** use the target sections below. The target audit has five ratios and replaces the base four.

## Target template

```text
Build a diagnostic package for a bug so another LLM can solve it with no context.

Bug: [one sentence — zombies do not target/attack the companion NPC]
Symptom frames: [first frame] to [last frame]
Log: C:\Users\Michael\Zomboid\console.txt

Output: C:\Users\Michael\Zomboid\Backups\swm-zombietarget-[name]-package.zip

## Package contents — exactly these files, nothing else

1. README.md
2. LOG-[name].txt
3. CODE-[File].txt  (one per current .java file under src\swmzombietarget\; full file)
4. JAVA-[Class].txt  (one per involved decompiled game class; full file)

## LOG-[name].txt

Use the base lead-in/lead-out and 200-frame rules. If the range exceeds 200 frames,
extract only frames containing a state change: any `[SWM Zombie Target]` line
(`patch active on`, `companion target acquired on`, `companion target direct set
failed`, `companion out of acquisition range`, `acquisition call issued for
companion`, `mp: skipping remote zombie targeting`, `env client=`, `disabled:`),
target/attack state changes, `ZombieControl`, network/MP sync lines, and any line
whose fields disagree.
```

## Full-file rule for the targeting mod

Every current `.java` file under `C:\Users\Michael\Zomboid\Workshop\stay-with-me\src\swmzombietarget\` ships **whole**, one `CODE-` entry per file, header `########## FULL FILE  (<File>) ##########`. Do not crop, omit branches, or apply the 150-line cap; size is never a reason to crop. The current files are:

- `SwmZombieTarget.java`
- `CompanionInjury.java`
- `Patch_Spotted.java`
- `Patch_ZombieUpdate.java`
- `Patch_AttackExecute.java`
- `Patch_AttackGuard.java`
- `Patch_AttackAnimEvent.java`
- `Patch_GetBodyDamage.java`
- `Patch_BodyDamageUpdate.java`
- `Patch_CombatDamage.java`
- `Patch_BodyDamageHealth.java`
- `Patch_UpdateBandages.java`
- `Patch_PathToCharacter.java`
- `Patch_SendZombieHit.java`
- `Patch_HitPlayerSet.java`
- `Patch_HitPlayerConsistent.java`
- `Patch_HitPlayerProcess.java`
- `Patch_HitPacketLog.java`
- `Patch_HitPacketPlayerId.java`
- `Patch_AntiCheatTarget.java`
- `Patch_TargetVisible.java`
- `Patch_NoTeeth.java`
- `Patch_FenceLunge.java`

The current set is 23 files; update this list when a new `.java` file is added under this folder (the set updates automatically, but the diagnostics package still ships every current file whole). The compiled `.jar` and `mod.info` are not source files and are not shipped. All target-mod files are always shipped for a target package; this overrides the base no-activity exclusion for the fixed set.

## Full-file rule for decompiled game code

Copy involved classes verbatim from `C:\Users\Michael\Zomboid\DecompiledGame\`, one `JAVA-` entry per class, header `########## FULL FILE  (<Class>) ##########`. Do not crop to methods or omit branches.

Candidate set:

- `zombie/characters/IsoZombie.java` — `spotted`, `spottedNew`, `spottedOld`, `setTarget`, `getShouldAttack`, `update`, `updateInternal`, `isTargetVisible`, `isNoTeeth`, `blunge`, `registerVariableCallbacks`, `pathToCharacter`, `getSandboxMemoryDuration`, `hitConsequences`, `Hit`, `updateVisionRadius`.
- `zombie/characters/IsoPlayer.java` — `updateLOS`, `TestZombieSpotPlayer`.
- `zombie/characters/IsoGameCharacter.java` — `pathToCharacter`, `pathToAux`, `hasHitReaction`, `setHitReaction`, `testDefense`, `postUpdateAnimating`, `getBodyDamage`, `updateBandages`, `addHole`, `addHoleFromZombieAttacks`, `addBlood`, `splatBloodFloorBig`.
- `zombie/ai/states/AttackState.java` — `execute`, `animEvent`, `triggerPlayerReaction`, `exit`.
- `zombie/ai/states/AttackNetworkState.java` — MP attack state and `animEvent`.
- `zombie/ai/states/LungeState.java`, `zombie/ai/states/LungeNetworkState.java`.
- `zombie/ai/states/WalkTowardState.java`, `zombie/ai/states/WalkTowardNetworkState.java`, `zombie/ai/states/PathFindState.java`, `zombie/ai/states/ZombieFaceTargetState.java`, `zombie/ai/states/ZombieHitReactionState.java`, `zombie/ai/states/StaggerBackState.java`.
- `zombie/characters/NetworkZombieAI.java`, `zombie/characters/NetworkZombieMind.java`, `zombie/popman/NetworkZombieManager.java` (`canSpotted`), `zombie/network/packets/character/ZombieControlPacket.java`.
- `zombie/characters/component/StateMachineComponent.java` — action-state change sync.
- `zombie/characters/BodyDamage/BodyDamage.java` — `Update`, `ReduceGeneralHealth`, `AddRandomDamageFromZombie`, `SetScratched`, `SetCut`, `SetBitten`, `calculateOverallHealth`, infection fields/timestamps.
- `zombie/characters/BodyDamage/BodyPart.java` — `DamageUpdate`, `SetBitten`, `setScratched`/`setCut`, `SetScratched`/`SetCut`/`SetBitten` callers, wound flags/timers, `bandaged`/`stitched` clearing behavior.
- `zombie/CombatManager.java` — `applyDamage(BodyPart,float)`.
- `zombie/pathfind/PathFindBehavior2.java` — `pathToCharacter`, `pathToLocation`, `pathToLocationF`, `Goal`, `getTargetChar` — companion goal serialization.
- `zombie/network/fields/hit/Player.java`, `zombie/network/fields/hit/Character.java`, `zombie/network/fields/hit/Zombie.java`, `zombie/network/fields/hit/Bite.java` — companion hit packet target/state fields and processing.
- `zombie/network/packets/hit/ZombieHitPlayerPacket.java` — `set`, `log`, `getPlayerId`, packet target.
- `zombie/network/GameClient.java` — `sendZombieHit`, `connection`.
- `zombie/network/anticheats/AntiCheatTarget.java`, `zombie/network/anticheats/Result.java` — companion packet validation.
- `zombie/network/PacketTypes.java`, `zombie/core/raknet/UdpConnection.java`, `zombie/core/network/ByteBufferWriter.java` — `ZombieHitPlayer` send path.
- `zombie/SandboxOptions.java`, `zombie/characters/skills/PerkFactory.java`, `zombie/inventory/types/HandWeapon.java`, `zombie/scripting/objects/WeaponCategory.java`, `zombie/core/random/Rand.java`, `zombie/AttackType.java` — companion defense roll inputs and hit packet flags.

A class is **involved** when any of these holds:

1. The log window names the class or a method in it.
2. It is on the call chain from the entry point to the decisive branch.
3. It owns a field the README quotes in the field-to-producer table.
4. It owns the decision the README question names.

Ship every involved class whole. An uninvolved candidate is excluded only with the reason stated under the README §7 `Excluded candidates` subsection.

## README deltas

The base seven-section shape and ordering apply. Overrides:

- **§3 field to producer table:** use `| Field | Written by | CODE/JAVA file |`. Every quoted field gets a row naming the function that writes it and the CODE or JAVA file that carries it. If the producer is engine code, the row reads `engine, see the JAVA file`. Base §3 examples are replaced by target fields such as `target == companion`, `timeSinceSeenFlesh`, `bonusSpotTime`, `allowRepathDelay`, `disabled`, `bound`, and the action state.
- **§4 code path:** the function inventory marks each row `included` with its CODE or JAVA file, or `excluded` with the reason.
- **§5 asymmetry:** every code block quoted must also exist verbatim in a CODE or JAVA file. Include relevant target asymmetries: `SwmZombieTarget.shouldDrive` (server and non-remote client zombies) versus `Patch_ZombieUpdate` logging `mp: skipping remote zombie targeting` and returning for a remote zombie; `AttackState` versus `AttackNetworkState` — `Patch_AttackExecute` and `Patch_AttackAnimEvent` bind to `zombie.ai.states.AttackState` only, while `AttackNetworkState.animEvent` handles collision only when `zombie.target instanceof IsoPlayer`; `Patch_Spotted` versus `Patch_ZombieUpdate`; SP versus MP; server versus client.
- **Companion defense/MP asymmetry:** `Patch_AttackAnimEvent` is bound to `AttackState` only; successful rolls on a client call `GameClient.sendZombieHit(z, null, false, null, -1)`, while `AttackNetworkState` remains unpatched. Hit-packet patches `Patch_SendZombieHit`/`Patch_HitPlayerSet`/`Patch_HitPlayerConsistent`/`Patch_HitPlayerProcess`/`Patch_HitPacketLog`/`Patch_HitPacketPlayerId`/`Patch_AntiCheatTarget` act on null-target/null-player or `IsoZombie` predicates, not companion-only identity checks; only `Patch_PathToCharacter` strictly matches the resolved companion target. `Patch_HitPlayerProcess` applies fixed `BiteDefended`/empty `PlayerHitReaction`/`Chainsaw`/false flags for an `IsoZombie` target. `Patch_PathToCharacter` only redirects the resolved companion to `pathToLocationF`; non-companion `Goal.Character` targets still take the original path.
- **§7 files in this package:** table of filename, contents, why included, plus an `Excluded candidates` subsection listing any excluded candidate decompiled class and the reason. Keep zip contents exact.

## Local facts

| Fact | Value |
|---|---|
| Log path | `C:\Users\Michael\Zomboid\console.txt` |
| Mod source root | `C:\Users\Michael\Zomboid\Workshop\stay-with-me\src\swmzombietarget\` |
| Targeting mod folder | `C:\Users\Michael\Zomboid\Workshop\stay-with-me\Contents\mods\StayWithMeZombieTarget\` — mod id `BridgeZombieTarget` |
| `mod.info` values | `require=\ZombieBuddy,\Bridge`; `versionMin=42.23`; `ZBVersionMin=2.3.0`; `javaJarFile=media/java/client/StayWithMeZombieTarget.jar`; `javaPkgName=swmzombietarget` |
| Compiled jar path | `<mod folder>\common\media\java\client\StayWithMeZombieTarget.jar` — not a package file |
| Decompiled root | `C:\Users\Michael\Zomboid\DecompiledGame\` |
| Log prefix | `[SWM Zombie Target] ` (`SwmZombieTarget.PREFIX`) |
| Companion resolution | `SwmZombieTarget.resolveCompanion()` reads `LuaManager.env.Bridge.body` and returns it only when it is a non-dead `IsoZombie` |
| Frame format | `LOG  : Lua          f:319> ...` — the frame is the `f:<n>` token |
| Output dir | `C:\Users\Michael\Zomboid\Backups\` (exists) |

## Build order delta

Base build-order steps 1, 2, 4, 5, and 6 apply. Step 3 is replaced by:

3. Copy all current `.java` files under `src\swmzombietarget\` whole (currently the twenty-three files above). After the function inventory identifies involved decompiled classes, copy each involved class whole from `C:\Users\Michael\Zomboid\DecompiledGame\`. The producer trace stops at the mod boundary; when the decisive field is produced by engine code, ship the owning class whole rather than citing it second-hand.

## Function inventory delta

For every distinctive log string in the symptom window, grep the targeting-mod Java source for the format-string literal and name the enclosing method. Start from `patch active on`, `defense roll:`, `damage roll:`, `clothing:`, `injury applied:`, `attached companion BodyDamage`, `testInjure:`, `companion tick error:`, `companion BodyDamage attach failed:`, `companion target acquired on`, `companion target direct set failed`, `companion out of acquisition range`, `acquisition call issued for companion`, `mp: skipping remote zombie targeting`, `env client=`, and `disabled:` (note: `disabled:` has two emitters, `Patch_Spotted.disable` and `Patch_ZombieUpdate.disable`).

Map every engine method named by a `@Patch` annotation or by the log window (`IsoZombie.spotted`, `IsoZombie.update`, `IsoZombie.isTargetVisible`, `IsoZombie.isNoTeeth`, `AttackState.execute`, `AttackState.animEvent`, `IsoPlayer.updateLOS`, `TestZombieSpotPlayer`, `AttackNetworkState.animEvent`, `ZombieControlPacket`, `NetworkZombieManager.canSpotted`, `PathFindBehavior2.pathToCharacter`, `GameClient.sendZombieHit`, `zombie.network.fields.hit.Player.set`/`isConsistent`/`process`, `ZombieHitPlayerPacket.log`/`getPlayerId`, `AntiCheatTarget.validate`, `IsoGameCharacter.getBodyDamage`/`updateBandages`, `BodyDamage.Update`/`ReduceGeneralHealth`, `CombatManager.applyDamage(BodyPart,float)`, `BodyPart.DamageUpdate`, `IsoGameCharacter.addHole`/`addHoleFromZombieAttacks`/`addBlood`) to its enclosing class. This list is the package table of contents and comes from the log and annotations, not a mental model of the chain.

`[SWM Zombie Target]` lines are one-shot or throttled: `bound`, `envLogged`, `callLogged`, `remoteSkipLogged`, and `rangeSkipCount` print only on the first occurrence or on a 5-second throttle. Absence of a line proves only that the line was not written, not that the branch did not run.

## Pre-zip audit — five ratios

1. Inventory rows: total / `included` / `excluded` / **unmarked (must be 0)**.
2. Quoted log fields: total / rows in the field-to-producer table (must be equal).
3. Code blocks quoted in README §5 / present verbatim in a CODE or JAVA file (must be equal).
4. Targeting-mod files: all current `.java` files under `src\swmzombietarget` (currently 23) / shipped whole (must be equal).
5. Involved decompiled classes: involved total / shipped whole (must be equal); uninvolved candidate classes are listed under README §7 `Excluded candidates`.

Report all five in the final message. A package reported without them is unverified, just as a zip reported without its entry listing is unverified.

## Do not

- Do not include Lua (`Bridge`) files, movement files, or action-group XML; the package is the targeting mod plus decompiled Java only.
- Do not crop a targeting-mod file or a decompiled class; both ship whole.
- Do not include a decompiled class the log or code path does not name; no fishing.
- Do not omit a current target-mod `.java` file for no activity in the log; all current files in the fixed set ship.
- Do not include fixes. The package is a question, not an answer.
- Do not reuse a previous package's structure for a different symptom; the file list comes from the log, not the last package.
- Do not exclude a function because its log line is absent. `[SWM Zombie Target]` lines and several engine lines are one-shot or throttled, so absence proves only that the line was not written. See `rules/console-log.md` item 7.
