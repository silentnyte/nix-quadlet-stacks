# Ollama Stack

Local large language model runner and API server

**Official Documentation & Config Instructions**: <https://ollama.com/>

## Additional Instructions & Links

## Recommended Default Models (12 GB VRAM)
1. Pull the models you want:
   ```fish
   podman exec -it ollama ollama pull mimo-v2.6:9b
   podman exec -it ollama ollama pull gemma4:12b
   podman exec -it ollama ollama pull qwen3.5:9b
   podman exec -it ollama ollama pull phi4:14b
   ```
   *(For higher-precision Hugging Face quants matching `llama-cpp`, Ollama also supports `hf.co/<repo>:<quant>`, e.g. `podman exec -it ollama ollama pull hf.co/bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF:Q6_K_L`.)*
2. Edit Zed’s `settings.json` → `language_models` → `ollama`

## Show available tools:
`podman exec ollama ollama show gemma4:12b`

## Example (settings.json → language_models):
```json
"language_models": {
    "ollama": {
        "api_url": "http://localhost:11434",
        "available_models": [
            {
                "name": "mimo-v2.6:9b",
                "display_name": "Mimo v2.6 9B (Local)",
                "max_tokens": 98304,
                "supports_tools": true,
                "supports_thinking": true
            },
            {
                "name": "gemma4:12b",
                "display_name": "Gemma 4 12B (Local)",
                "max_tokens": 32768,
                "supports_tools": true,
                "supports_thinking": true,
                "supports_images": true
            },
            {
                "name": "qwen3.5:9b",
                "display_name": "Qwen 3.5 9B (Local)",
                "max_tokens": 65536,
                "supports_tools": true,
                "supports_thinking": true,
                "supports_images": true
            },
            {
                "name": "phi4:14b",
                "display_name": "Phi-4 14B (Local)",
                "max_tokens": 16384,
                "supports_tools": false,
                "supports_thinking": false
            }
        ]
    }
},
```

## Environment variables:
The container supports these Ollama env variables via `extraEnv`.
Examples:
```nix
extraEnv = {
  OLLAMA_FLASH_ATTENTION = "1"; # enables flash attention; speeds up long sequences
  OLLAMA_KV_CACHE_TYPE = "q8_0"; # quantized KV cache; "f16" is the unquantized default
  OLLAMA_CONTEXT_LENGTH = "32768"; # default context
  OLLAMA_KEEP_ALIVE = "10m"; # controls how long the server stays alive between restarts
};
```

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.ollama = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  devices = [ ];
  extraEnv = {
      # settings
    };
  rocm = false;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `devices` | `listOf str` | `[ ]` | List of host GPU/accelerator devices to pass to the container (e.g., `/dev/kfd`, `/dev/dri`, or `nvidia.com/gpu=all`). |
| `extraEnv` | `attrsOf str` | `{ }` | Extra environment variables to pass to the Ollama container (e.g., `OLLAMA_KEEP_ALIVE`, `OLLAMA_NUM_PARALLEL`, `OLLAMA_FLASH_ATTENTION`). |
| `rocm` | `bool` | `false` | Whether to enable AMD ROCm GPU support (uses the `-rocm` image tag suffix). |

