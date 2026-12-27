# LLM Reasoning Level

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the StayWithMeLLMSupport reasoning option, request-body reasoning fields, and last-prompt reasoning metadata. Awareness output is rules/awareness.md. -->

Owner for the `reasoning` option in `StayWithMeLLMSupport`. The option is a `PZAPI.ModOptions` combo persisted with the other LLM mod options; it is not stored in `settings.txt` (`LLMStore.writeSettings` writes only model, temperature, maxTokens, and systemPrompt) and requires no save migration.

## Option metadata (`LLMConfig.lua`)

- `LLMConfig.REASONING_LEVELS` ids: `off`, `low`, `medium`, `high` with labels `IGUI_StayWithMeLLM_ReasoningOff`, `IGUI_StayWithMeLLM_ReasoningLow`, `IGUI_StayWithMeLLM_ReasoningMedium`, `IGUI_StayWithMeLLM_ReasoningHigh`.
- `LLMConfig.defaults.reasoning = 1` (`off`).
- `LLMConfig.reasoning(index)` resolves a combo index or `LLMConfig.get("reasoning")`; missing/invalid values fall back to `off`.
- `LLMConfig.reasoningDialect(provider)` resolves `p = tonumber(provider) or 1` and reads `LLMConfig.PROVIDERS[p].reasoning`; a missing/non-numeric provider therefore defaults to provider 1 (OpenRouter -> `openrouter`), while an unknown numeric provider or a provider without a reasoning dialect returns `none`.
- Provider mapping: OpenRouter -> `openrouter`, OpenAI -> `openai`, every other provider including Custom -> `effort`.
- `LLMConfig.live("reasoning")` returns the combo element's `selected` index like `provider`; `LLMTest.connection()` reads the live provider and reasoning level and calls `api.test(level, dialect)`.

## UI (`LLMModOptions.lua`)

The `reasoning` combo is placed directly under the model list status row (`modelsStatus`), before the provider-preset handlers. It is populated from `LLMConfig.REASONING_LEVELS` with the default selected.

The six labels/tooltip keys are present in all seven `IG_UI.json` translations (`EN`, `ES`, `DE`, `FR`, `IT`, `PTBR`, `RU`) under `Contents\mods\Bridge\common\media\lua\shared\Translate\<lang>\IG_UI.json`:
`OptReasoning`, `OptReasoningTip`, `ReasoningOff`, `ReasoningLow`, `ReasoningMedium`, `ReasoningHigh`.

## Request body (`src\llmsupport\LLM.java`)

`LLM.request(system, user, maxTokens, temperature, reasoningLevel, reasoningDialect)`, `LLM.requestMessages(packed, maxTokens, temperature, reasoningLevel, reasoningDialect)`, and `LLM.test(reasoningLevel, reasoningDialect)` pass the level/dialect to `call`/`callPacked`, which use `appendOptions(body, maxTokens, temperature, level, dialect)`.

`appendOptions` normalizes level/dialect and treats reasoning as active only when the level is not empty/`off` and the dialect is not empty/`none`.

| Condition | Body fields appended |
|---|---|
| Not active, or dialect `none` | `"max_tokens":<tokens>,"temperature":<temp>` (unchanged from pre-reasoning behavior) |
| `openai` active | `"max_completion_tokens":<tokens>,"reasoning_effort":"<level>"` (no `temperature`) |
| `openrouter` active | `"max_tokens":<tokens>,"temperature":<temp>,"reasoning":{"effort":"<level>"}` |
| `effort` active | `"max_tokens":<tokens>,"temperature":<temp>,"reasoning_effort":"<level>"` |

`<tokens>` uses the existing fallback: `maxTokens > 0 ? maxTokens : 120`.
`LLM.test` uses 64 tokens when reasoning is active and 8 otherwise.

Rules:

- Default `off` must keep the request body byte-identical to the pre-reasoning path; there is no model capability auto-detection.
- Only reasoning-capable models honor the selected level; users choose `off` for models that do not.
- Reasoning level/dialect are written to last-prompt metadata by `LLMStore.writeLastPrompt` as `reasoning <level>` and `reasoningDialect <dialect>` whenever the meta fields are present; `LLMAgent.tick` and `LLMTalk.request` set both fields.
- `LLMConfig.live("reasoning")` is used only for Test Connection; normal requests read the applied option through `LLMConfig.reasoning()`.