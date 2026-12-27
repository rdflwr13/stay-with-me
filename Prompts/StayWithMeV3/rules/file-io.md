# File I/O and Mod Storage

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of getModStorage resolution, the shared bridge files, submod storage, and the SWMSharedFile removal. -->

## The API

`getModStorage()` returns a `ModStorage` rooted at `<cacheDir>/mod_storage/<modid>/`. The mod id is the **nearest Lua frame's** mod, resolved by `ModStorage.resolve()` → `LuaManager.getCallingModId()`. The `name` passed to `reader`/`writer`/`appender` is relative to that root.

`getModStorage(modId)` calls `ModStorage.resolve(modId)`, which throws `SecurityException` (`"%s may not use the storage of mod %s, which is not on the call stack"`) unless `LuaManager.isModOnCallStack(modId)` is true. It is not a way to borrow another mod's folder.

`getModStorage()` with no mod frame throws `NullPointerException` with the message `No calling mod found in stack` (`Objects.requireNonNull` in `ModStorage.resolve()`).

Methods used by this mod: `reader(name)` → `BufferedReader`, or `null` when the file is absent; `writer(name)` → `LuaFileWriter` (truncate); `appender(name)` → `LuaFileWriter` (append); `exists(name)`. `ModStorage` applies its own name and extension rules; the helpers do not bypass them.

## Owner map

| Axis | Owner | File |
|---|---|---|
| Shared bridge file read | `Bridge.sharedReader` | `client/BridgeMain.lua` |
| Shared bridge file truncate-write | `Bridge.sharedWriter` | `client/BridgeMain.lua` |
| Shared bridge file append | `Bridge.sharedAppender` | `client/BridgeMain.lua` |
| Shared-file consumer | `LLMBridge` locals → `Bridge.shared*` | `StayWithMeLLMSupport` |
| LLM-private memory | `LLMStore` → `getModStorage()` | `StayWithMeLLMSupport` |
| Read-only mod assets | `getModFileReader` | `BridgeNews.lua`, `BridgeSpeech.lua` |

The three helpers are one-line forwards:

```lua
function Bridge.sharedReader(name)
    return getModStorage():reader(name)
end
```

Because the closure executes inside Bridge's mod frame, `getModStorage()` resolves to **Bridge**. That is the only reason a submod may reach Bridge's storage.

## Resolved paths

| File | Resolves to |
|---|---|
| `bridge/in.txt` | `C:\Users\Michael\Zomboid\mod_storage\bridge\bridge\in.txt` |
| `bridge/out.txt` | `C:\Users\Michael\Zomboid\mod_storage\bridge\bridge\out.txt` |
| `bridge/chat.txt` | `C:\Users\Michael\Zomboid\mod_storage\bridge\bridge\chat.txt` |
| `bridge/results.txt` | `C:\Users\Michael\Zomboid\mod_storage\bridge\bridge\results.txt` |
| LLM memory (`LLMStore.ROOT = "bridge/llm"`) | `C:\Users\Michael\Zomboid\mod_storage\staywithmellmsupport\bridge\llm\<world>\<player>\` |

The double `bridge` in the shared path is correct: the root is `mod_storage\bridge` and the name is `bridge/in.txt`. Do not "fix" it.

The LLM root is the **submod's** storage, not Bridge's: `LLMStore` calls `getModStorage()` from its own module, so the resolution is `staywithmellmsupport`. The `bridge/llm` segment is the `name` argument, which is why the folder reads `staywithmellmsupport\bridge\llm`. Moving that data into `mod_storage\bridge` would require a code change in `LLMStore`, not a file move.

## Call sites

- `Bridge.sharedReader`: `BridgeMain.lua` (in.txt presence check), `BridgeCommands.lua` (in.txt), `BridgeAgent.lua` (chat), `BridgeChat.lua` (in.txt).
- `Bridge.sharedWriter`: `BridgeCommands.lua` (out.txt rewrite).
- `Bridge.sharedAppender`: `BridgeAgent.lua` (results), `BridgeMeet.lua`, `BridgeChat.lua` (chat).
- `LLMBridge.lua`: `sharedReader`/`sharedAppender` for in, out, chat, and results.

## Failure modes

| Symptom | Cause | Fix |
|---|---|---|
| The LLM plugin writes under `staywithmellmsupport\...` for a shared file | The submod called `getModStorage()` itself | Call `Bridge.shared*`; the helper resolves to Bridge |
| `SecurityException` on `getModStorage("Bridge")` | Bridge is not on the call stack | Use `Bridge.shared*`, never the explicit id |
| `No calling mod found in stack` | `getModStorage()` outside mod Lua | Move the call into a mod function |
| Shared file missing | `reader` returns `null` → Lua `nil` | Nil-guard before `readLine` |
| Data under `Zomboid\Lua` | Leftover from the removed `SWMSharedFile` | Orphaned; do not migrate, do not recreate the shim |

## Banned

- `SWMSharedFile` in any form (Java class, Lua branch, jar entry). It is removed; `grep` finds zero.
- A symlink, junction, hard link, or folder copy to redirect a path.
- `getModStorage("Bridge")` from a submod.
- `getModFileReader` as a writable-storage substitute: it reads install assets (`media/...`) and is read-only.

## Verification

1. `grep -r SWMSharedFile` across the mod: zero hits.
2. `jar --list` on `StayWithMeLLMSupport.jar`: `META-INF/` plus `swmllm/support/LLM*.class` only.
3. Restart, then confirm `in.txt`, `out.txt`, `chat.txt`, and `results.txt` under `mod_storage\bridge\bridge`.
4. Confirm `LLMStore` writes stay under `mod_storage\staywithmellmsupport\bridge\llm`.
5. `luajit -e "assert(loadfile('<path>'))"` on every edited Lua file.
