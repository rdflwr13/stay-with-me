# LLM Reasoning Level

<!-- Loaded on demand by system-prompt.md from C:\Users\Michael\Zomboid\Workshop\stay-with-me\Prompts\StayWithMeV3\rules\. Owner of the StayWithMeLLMSupport reasoning option, request-body reasoning fields, and last-prompt reasoning metadata. Awareness output is rules/awareness.md. -->

Owner for the `reasoning` and `sendTemperature` options in `StayWithMeLLMSupport`. The options are `PZAPI.ModOptions` controls persisted with the other LLM mod options; neither is stored in `settings.txt` (`LLMStore.writeSettings` writes only model, temperature, maxTokens, and systemPrompt) and both require no save migration.

## Option metadata (`LLMConfig.lua`)

- `LLMConfig.REASONING_LEVELS` ids: `off`, `low`, `medium`, `high` with labels `IGUI_StayWithMeLLM_ReasoningOff`, `IGUI_StayWithMeLLM_ReasoningLow`, `IGUI_StayWithMeLLM_ReasoningMedium`, `IGUI_StayWithMeLLM_ReasoningHigh`.
- `LLMConfig.defaults.reasoning = 1` (`off`).
- `LLMConfig.reasoning(index)` resolves a combo index or `LLMConfig.get("reasoning")`; missing/invalid values fall back to `off`.
- `LLMConfig.reasoningDialect(provider)` resolves `p = tonumber(provider) or 1` and reads `LLMConfig.PROVIDERS[p].reasoning`; a missing/non-numeric provider therefore defaults to provider 1 (OpenRouter -> `openrouter`), while an unknown numeric provider or a provider without a reasoning dialect returns `none`.
- Provider mapping: OpenRouter -> `openrouter`, OpenAI -> `openai`, every other provider including Custom -> `effort`.
- `LLMConfig.live("reasoning")` returns the combo element's `selected` index like `provider`; `LLMTest.connection()` reads the live provider and reasoning level and calls `api.test(level, dialect, sendTemperature)`.

## Send temperature option

- `LLMConfig.defaults.sendTemperature = true`; tickbox `sendTemperature` sits directly after the `temperature` slider. Unchecked omits `"temperature"` from every request body, including Test Connection. Absent stored value falls back to `true` (byte-identical body).
- `LLMConfig.get("sendTemperature")` returns the PZAPI `addTickBox` boolean; `false` is preserved because the nil/empty guard lets booleans through.
- `LLMConfig.live("sendTemperature")` reads the tickbox element with `el:isSelected(1)` under `pcall`, falling back to `LLMConfig.get(id)` when unavailable.
- `LLMTalk.submit` and `LLMAgent.tick` pass `LLMConfig.get("sendTemperature") ~= false` to `api.requestMessages`/`api.request`; `LLMTest.connection` passes `LLMConfig.live("sendTemperature") ~= false` to `api.test`. There is no model-name/capability auto-detection; the user toggles it explicitly.
- Translation keys `IGUI_StayWithMeLLM_OptSendTemperature` ("Send temperature") and `IGUI_StayWithMeLLM_OptSendTemperatureTip` ("Turn off for models that reject the temperature parameter, such as newer Claude models.") sit after the `OptReasoning` keys in every `IG_UI.json`.

## UI (`LLMModOptions.lua`)

The `reasoning` combo is placed directly under the model list status row (`modelsStatus`), before the provider-preset handlers. It is populated from `LLMConfig.REASONING_LEVELS` with the default selected. The `sendTemperature` tickbox is registered directly after the `temperature` slider.

The six reasoning labels/tooltip keys and the two temperature-send keys are present in all 28 `IG_UI.json` translations (`AR`, `CA`, `CH`, `CN`, `CS`, `DA`, `DE`, `EN`, `ES`, `ES_CL`, `ES_MX`, `FI`, `FR`, `HU`, `ID`, `IT`, `JP`, `KO`, `NL`, `NO`, `PL`, `PT`, `PTBR`, `RO`, `RU`, `TH`, `TR`, `UA`) under `Contents\mods\Bridge\common\media\lua\shared\Translate\<lang>\IG_UI.json`:
`OptReasoning`, `OptReasoningTip`, `ReasoningOff`, `ReasoningLow`, `ReasoningMedium`, `ReasoningHigh`, `OptSendTemperature`, `OptSendTemperatureTip`.

## Request body (`src\llmsupport\LLM.java`)

`LLM.request(system, user, maxTokens, temperature, reasoningLevel, reasoningDialect, sendTemperature)`, `LLM.requestMessages(packed, maxTokens, temperature, reasoningLevel, reasoningDialect, sendTemperature)`, and `LLM.test(reasoningLevel, reasoningDialect, sendTemperature)` pass the level/dialect and flag to `call`/`callPacked`, which use `appendOptions(body, maxTokens, temperature, level, dialect, sendTemperature)`. No overloads.

`appendOptions` normalizes level/dialect and treats reasoning as active only when the level is not empty/`off` and the dialect is not empty/`none`. `,"temperature":<temp>` is appended only when `sendTemperature` is true.

| Condition | Body fields appended |
|---|---|
| Not active, or dialect `none` | `"max_tokens":<tokens>` + (`,"temperature":<temp>` when `sendTemperature`) |
| `openai` active | `"max_completion_tokens":<tokens>,"reasoning_effort":"<level>"` (no `temperature` regardless of the flag) |
| `openrouter` active | `"max_tokens":<tokens>` + (`,"temperature":<temp>` when `sendTemperature`) + `,"reasoning":{"effort":"<level>"}` |
| `effort` active | `"max_tokens":<tokens>` + (`,"temperature":<temp>` when `sendTemperature`) + `,"reasoning_effort":"<level>"` |

`<tokens>` uses the existing fallback: `maxTokens > 0 ? maxTokens : 120`.
`LLM.test` sends temperature `0.0` and the flag; it uses 64 tokens when reasoning is active and 8 otherwise.

Rules:

- Default `off` + `sendTemperature` true must keep the request body byte-identical to the pre-reasoning path; there is no model capability auto-detection.
- `sendTemperature` false omits `"temperature"` from every branch; last-prompt metadata (`temp`) still records the slider value.
- Only reasoning-capable models honor the selected level; users choose `off` for models that do not.
- Reasoning level/dialect are written to last-prompt metadata by `LLMStore.writeLastPrompt` as `reasoning <level>` and `reasoningDialect <dialect>` whenever the meta fields are present; `LLMAgent.tick` and `LLMTalk.request` set both fields.
- `LLMConfig.live("reasoning")` and `LLMConfig.live("sendTemperature")` are used only for Test Connection; normal requests read the applied options through `LLMConfig.reasoning()` and `LLMConfig.get("sendTemperature")`.