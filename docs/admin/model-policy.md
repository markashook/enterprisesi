# Managed WSLC model policy

Deliver approved checkpoints through the organization's offline software-distribution process. Put each complete Hugging Face-style checkpoint in its own folder under `C:\ProgramData\EnterpriseSI\Models` (or under `Models` in the configured ProgramData root). The [Manager Service](../engineering/architecture.md#manager-service) mounts the [Model Store](../engineering/architecture.md#model-store) read-only at `/models` in the [Inference Runtime](../engineering/architecture.md#inference-runtime) container.

For example, the `approved-chat` alias can point to `Models\approved-chat-model` containing:

```text
approved-chat-model/
  config.json
  tokenizer.json
  tokenizer_config.json
  model.safetensors
  inference-settings.json
```

Keep all checkpoint shards, any shard index, the tokenizer (`tokenizer.json` or `tekken.json`), the chat template, and any other metadata required by the model. Keep the upstream filenames. Copy actual files into the store when using a checkpoint exported from a cache that uses file links. [mistral.rs local model requirements](https://docs.mistralrs.dev/guides/models/run-any-model/#local-model-directories)

Put a JSON object named `inference-settings.json` beside the weights. For example:

```json
{
  "isq": "Q4K",
  "dtype": "auto",
  "max_model_len": 4096
}
```

All three keys are optional. `isq` selects quantization at load time from the delivered weights. Choose a quantization supported by the checkpoint and device. `dtype` accepts `auto`, `f16`, `bf16`, or `f32`. `max_model_len` limits the combined prompt and output length in tokens. Use `{}` for the runtime defaults. [mistral.rs quantization types](https://docs.mistralrs.dev/reference/quantization-types/)

Existing checkpoints with a `mistralrs.json` sidecar remain supported. When both sidecars are present, the [Inference Runtime](../engineering/architecture.md#inference-runtime) uses `inference-settings.json`.

Before initial deployment, use the package's [approved-model example](../../config/approved-models.example.json) to seed the installed list. After install, edit `C:\ProgramData\EnterpriseSI\Config\approved-models.json` to change `Alias`, `ModelDirectory`, or `Enabled`. `ModelDirectory` is the single folder name under `Models`. Enable an entry after staging its checkpoint and settings. Restart [`EnterpriseSI-Manager`](../engineering/architecture.md#manager-service) to apply changes to the approved list or a sidecar, then validate each enabled alias with an authenticated chat. The [Inference Runtime](../engineering/architecture.md#inference-runtime) loads all enabled checkpoints at startup. Size the set of models for the workstation's available RAM or VRAM.

The sample entries ship disabled so the [API Gateway](../engineering/architecture.md#api-gateway) can be installed before offline model delivery. In this state the [Manager Service](../engineering/architecture.md#manager-service) runs the [API Gateway](../engineering/architecture.md#api-gateway) and validation reports inference as `SKIP`. Keep `RuntimeModelPullsEnabled` false. The [Manager Service](../engineering/architecture.md#manager-service) starts the [Inference Runtime](../engineering/architecture.md#inference-runtime) from its selected local image tar with image pulls and Hugging Face downloads disabled.
