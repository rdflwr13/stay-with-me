#!/usr/bin/env bash
# dev/run-debug-client.sh
# --llmorders and --llmlive load StayWithMeLLMSupport into this run and seed the player's LLM mod
# options into the disposable cache (SWM_LLM_OPTIONS names another ModOptions.ini; see docs/running.md).
for arg in "$@"; do
    case "$arg" in
        --llmorders|--llmlive)
            llm_dir="$(cd "$(dirname "$0")/../../Contents/mods/StayWithMeLLMSupport" && pwd)"
            case ":${SWM_EXTRA_MODS:-}:" in
                *":$llm_dir:"*) ;;
                *) SWM_EXTRA_MODS="${SWM_EXTRA_MODS:+$SWM_EXTRA_MODS:}$llm_dir" ;;
            esac
            SEED_MOD_OPTIONS="${SWM_LLM_OPTIONS:-$HOME/Zomboid/Lua/ModOptions.ini}"
            if [ ! -f "$SEED_MOD_OPTIONS" ]; then
                echo "$arg needs the mod options file $SEED_MOD_OPTIONS; set SWM_LLM_OPTIONS to another copy" >&2
                exit 2
            fi
            export SWM_EXTRA_MODS SEED_MOD_OPTIONS
            ;;
    esac
done
. "$(dirname "$0")/harness/bin/run-client.sh"
