#!/bin/bash
set -euo pipefail

models=${OLLAMA_MODELS_TO_PULL:?Set OLLAMA_MODELS_TO_PULL to a pipe-delimited model list}
offline=${ENTERPRISEAI_OFFLINE:-false}
if [[ "$offline" != true && "$offline" != false ]]; then
    echo 'ENTERPRISEAI_OFFLINE must be true or false.' >&2
    exit 1
fi
if [[ "$models" == *$'\n'* || "$models" == *$'\r'* ]]; then
    echo 'Invalid Ollama model list: line breaks are not allowed.' >&2
    exit 1
fi
if [[ "$models" == \|* || "$models" == *\| || "$models" == *\|\|* ]]; then
    echo 'Model names must not be empty.' >&2
    exit 1
fi
IFS='|' read -r -a model_names <<< "$models"
declare -A seen_models=()
for model in "${model_names[@]}"; do
    if [[ ! "$model" =~ ^[a-zA-Z0-9][a-zA-Z0-9._/-]*(:[a-zA-Z0-9._-]+)?$ ]]; then
        echo "Invalid Ollama model name: $model" >&2
        exit 1
    fi
    if [[ -n "${seen_models[$model]:-}" ]]; then
        echo "Invalid Ollama model list: duplicate model $model." >&2
        exit 1
    fi
    seen_models[$model]=1
done

ollama serve &
server_pid=$!
trap 'kill "$server_pid"; wait "$server_pid" || true' EXIT
ready=false
for ((attempt=0; attempt<60; attempt++)); do
    if ollama list >/dev/null 2>&1; then
        ready=true
        break
    fi
    sleep 1
done
if [[ "$ready" != true ]]; then
    echo 'The provisioning Ollama server did not become ready.' >&2
    exit 1
fi

config=/config/config.yaml.tmp
printf 'model_list:\n' > "$config"
for model in "${model_names[@]}"; do
    if ! ollama show "$model" >/dev/null 2>&1; then
        if [[ "$offline" == true ]]; then
            echo "Model $model is not installed; offline provisioning cannot pull it." >&2
            exit 1
        fi
        ollama pull "$model"
    fi
    printf '  - model_name: local/%s\n    litellm_params:\n      model: ollama_chat/%s\n      api_base: http://ollama:11434\n' \
        "$model" "$model" >> "$config"
done
cat /opt/enterprisesi/settings.yaml >> "$config"
mv "$config" /config/config.yaml
