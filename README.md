# Stay With Me

A companion mod for Project Zomboid (Build 42). She walks with you, fights beside you, treats your wounds and waits for you at home. Singleplayer works, multiplayer is playable.

- Steam Workshop: https://steamcommunity.com/sharedfiles/filedetails/?id=3800989007
- Mod ID: `Bridge`

## Layout

`Contents/mods/Bridge` is the mod exactly as it ships on the Workshop. Lua lives in `common/media/lua` (`client`, `server`, `shared`). Per-job code is in `client/work/tasks/`, one file per `BridgeTask.kinds` entry, split out of `client/work/BridgeTask.lua`; the loader discovers that folder automatically, so a new file needs no registration.

The client bootstrap `client/BridgeMain.lua` was split into `client/core/` (`BridgeItemLog`, `BridgeSpawn`, `BridgeSettings`, `BridgeBodyAI`, `BridgeCommands`), `client/social/` (`BridgeSpeech`, `BridgeOutfit`, `BridgeMourn`), and `client/world/` (`BridgeClaim`). `BridgeMain.lua` keeps `Bridge`, `CFG`, shared helpers, and event registrations.

Shared code is grouped by concern: `shared/inventory/` holds the one inventory traversal (`BridgeInventoryScan`), `shared/world/` holds the spatial scanners (`BridgeZScan`, `BridgeAreaScan`, `BridgeAnimalScan`), `shared/animals/` and `shared/work/` hold animal and job helpers. New shared modules go in the matching folder rather than at the root of `shared`.

The blank lines in the Lua files are intentional: comments are stripped at build time and replaced with empty lines, so line numbers match error logs and the development source.

## Cooking

She can cook, reheat and open canned food at stoves, microwaves, barbecues and fireplaces. The menu, commands, appliances, animation/sound, dialog, Cooking skill and harness mode are documented in [`Contents/mods/Bridge/COOKING.md`](Contents/mods/Bridge/COOKING.md).

## AI agents

The mod can be driven by an AI agent through a few text files in `Zomboid/mod_storage/bridge/bridge/`. How it works and every command are in [`Contents/mods/Bridge/AI_AGENTS.md`](Contents/mods/Bridge/AI_AGENTS.md).

## Bugs and fixes

Bug reports are welcome in Issues. Pull requests are welcome too. Every change is tested in game before it is merged, so a merge can take time.

By submitting a pull request you agree that your contribution becomes part of this mod under the terms in `LICENSE.txt`.

## License

All rights reserved, see `LICENSE.txt`. You may read the code, change it for your own use and make other mods compatible with it. Do not reupload the mod or its parts without permission.
