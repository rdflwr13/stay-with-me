# B42.23 live fixes

Changelog:
- Split the live mod into `42.22/` (live version verbatim) and `42.23/` (live version plus B42.23 patches).
- Set `Bridge/42.22/mod.info` to `versionMin=42.22` and `Bridge/42.23/mod.info` to `modversion=0.7.2.1`, `versionMin=42.23`.
- Replace the removed 2-argument `setInvisible`/`setGodMod` calls with the 1-argument B42.23 signatures.
- Migrate `getFileReader`/`getFileWriter` to `getModStorage():reader/writer/appender` in the `42.23` tree.
- Update the `getFileReader`/`getFileWriter` guards to `getModStorage`.
- Add the `Events.OnDoTileBuilding2` no-op shim to `StayWithMeViewpointFix/42.23`.

Tested:
- LuaJIT: `assert(loadfile(...))` passed for all edited `42.23` Lua files.
- `42.23` tree: no remaining `getFileReader`, `getFileWriter`, or 2-argument `setInvisible`/`setGodMod`.
- `42.22` tree: 44 old calls remain, confirming it is the live version verbatim.

To test:
- Launch 42.22 and confirm the live behavior is unchanged.
- Launch 42.23 and confirm no `expected 1 argument, got 2`, no `getFileReader`/`getFileWriter` notices, and no `attempted index: Remove of non-table`.
