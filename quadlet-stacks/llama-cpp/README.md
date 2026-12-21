# llama.cpp Stack

Local LLM inference server with OpenAI/Anthropic-compatible API and web UI

**Official Documentation & Config Instructions**: <https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md>

## Additional Instructions & Links

## Default On-Demand Model Presets (12 GB VRAM Tuned)
By default, `llama-server` runs in **router mode** with 8 presets configured in `settings`.
Models are **not downloaded at startup** — they download into `~/stacks/data/llama-cpp/cache`
automatically the first time you request them (or when triggered via `POST /models`):

- **`bonsai2.5-27b`** (daily coding/agent/vision, ternary Qwen3.8-27B, embedded MTP n=3, 48K ctx): <https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-GGUF> (`Q2_0-mtp`, 7.37 GiB + 0.63 GB `mmproj-Q8_0`; upstream `llama.cpp` compatible packing)
- **`bonsai2.5-text-27b`** (daily coding/agent, text-only, embedded MTP n=3, 64K ctx): shares the `bonsai2.5-27b` GGUF with `no-mmproj = true`
- **`gemma4-12b`** (fast long-context chat, prose, multimodal, MTP n=2, 128K ctx): <https://huggingface.co/unsloth/gemma-4-12b-it-GGUF> (`UD-Q5_K_XL`, 8.01 GB + 0.16 GB `mmproj` + 0.43 GB `mtp`)
- **`gemma4-text-12b`** (fast long-context chat/prose, text-only, MTP n=2, 160K ctx): shares the `gemma4-12b` GGUF with `no-mmproj = true`
- **`qwen4-35b-a3b`** (heavyweight coding/agent/vision MoE, MTP n=2, 112K ctx): <https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF> (`UD-IQ4_XS`, 20.5 GB weights + 11.5 GB SSD engram + 0.90 GB `mmproj`; `n-cpu-moe = 29`)
- **`qwen4-text-35b-a3b`** (ultra-long-context coding/agent MoE, text-only, MTP n=2, 208K ctx): shares the `qwen4-35b-a3b` GGUF with `no-mmproj = true` and `n-cpu-moe = 30`
- **`glm-ocr-0.9b`** (dedicated document/table/formula OCR → Markdown, 16K ctx): <https://huggingface.co/ggml-org/GLM-OCR-GGUF> (`Q8_0`, 906 MiB + 462 MiB `mmproj-Q8_0`)
- **`zeta2-8b`** (Zed local next-edit prediction, Apache 2.0, 32K ctx): <https://huggingface.co/bartowski/zed-industries_zeta-2-GGUF> (`Q4_K_M`, 4.87 GiB; best paired with cloud agent/chat so it stays resident in VRAM)

## Always-On CPU Sidecar (`cpuSidecar.enable = true`, 0 VRAM)
Enables a sibling CPU-only `llama-cpp-cpu` container (`:8081`, `LLAMA_ARG_N_GPU_LAYERS=0`,
`LLAMA_ARG_MODELS_MAX=4`, separate cache under `~/stacks/data/llama-cpp-cpu/cache`) sharing
`imageVersion`, `apiKey`, and `hfToken` so lightweight background models never evict the GPU LLM:

- **`qwen3-embedding-0.6b`** (RAG embeddings, `pooling=last`, 4K ctx): <https://huggingface.co/Qwen/Qwen3-Embedding-0.6B-GGUF> (`Q8_0`, 610 MiB)
- **`qwen3-reranker-0.6b`** (RAG reranking `/v1/rerank`, `pooling=rank`, 4K ctx): <https://huggingface.co/Voodisss/Qwen3-Reranker-0.6B-GGUF-llama_cpp> (`Q8_0`, 610 MiB; retains `cls.output.weight` and `pooling_type=RANK`)
- **`qwen2.5-coder-1.5b`** (Tab/FIM inline autocomplete, 8K ctx): <https://huggingface.co/mradermacher/Qwen2.5-Coder-1.5B-GGUF> (`Q4_K_M`, 986 MB)
- **`qwen3.5-2b`** (fast non-thinking thread titles, commit messages, summaries, 8K ctx): <https://huggingface.co/unsloth/Qwen3.5-2B-GGUF> (`Q4_K_M`, 1.28 GB; text-only with `no-mmproj = true`)

### Pre-downloading to Cache via Hugging Face CLI (`hf`, Fish)
Run via `nix run` (no `pip` needed) as `vops` so files under `~/stacks/data/llama-cpp/cache`
keep `vops:users` (`1000:100`) ownership for rootless Podman:
```fish
set -l hf_cache /home/vops/stacks/data/llama-cpp/cache
# Optional (required for gated repos or higher rate limits):
set -x HF_TOKEN "<your-hf-token>"

# 1. Ternary Bonsai 2.5 27B (Q2_0-mtp, 7.37 GiB + 0.63 GB mmproj-Q8_0)
sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  prism-ml/Ternary-Bonsai-2.5-27B-GGUF Ternary-Bonsai-2.5-27B-Q2_0-mtp.gguf Ternary-Bonsai-2.5-27B-mmproj-Q8_0.gguf

# 2. Gemma 4 12B IT (UD-Q5_K_XL, 8.01 GB + 0.16 GB mmproj + 0.43 GB MTP)
sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  unsloth/gemma-4-12b-it-GGUF gemma-4-12b-it-UD-Q5_K_XL.gguf mmproj-BF16.gguf mtp-gemma-4-12b-it.gguf

# 3. Qwen4-35B-A3B (UD-IQ4_XS, 32.0 GB weights+engram + 0.90 GB mmproj)
sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  unsloth/Qwen4-35B-A3B-GGUF --include "UD-IQ4_XS/*" --include "mmproj-BF16.gguf"

# 4. GLM-OCR 0.9B (Q8_0, 906 MiB + 462 MiB mmproj-Q8_0)
sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  ggml-org/GLM-OCR-GGUF GLM-OCR-Q8_0.gguf mmproj-GLM-OCR-Q8_0.gguf

# 5. Zed Zeta2 8B (Q4_K_M, 4.87 GiB — optional, for Zed local Edit Predictions)
sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  bartowski/zed-industries_zeta-2-GGUF zed-industries_zeta-2-Q4_K_M.gguf

# CPU sidecar cache (optional pre-download; models also auto-download on first request)
set -l cpu_cache /home/vops/stacks/data/llama-cpp-cpu/cache
sudo -u vops env HF_HUB_CACHE=$cpu_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  Qwen/Qwen3-Embedding-0.6B-GGUF Qwen3-Embedding-0.6B-Q8_0.gguf
sudo -u vops env HF_HUB_CACHE=$cpu_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  Voodisss/Qwen3-Reranker-0.6B-GGUF-llama_cpp Qwen3-Reranker-0.6B.Q8_0.gguf
sudo -u vops env HF_HUB_CACHE=$cpu_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  mradermacher/Qwen2.5-Coder-1.5B-GGUF Qwen2.5-Coder-1.5B.Q4_K_M.gguf
sudo -u vops env HF_HUB_CACHE=$cpu_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
  nix run nixpkgs#python3Packages.huggingface-hub -- download \
  unsloth/Qwen3.5-2B-GGUF Qwen3.5-2B-Q4_K_M.gguf
```
*(Omit `--local-dir` so `hf` writes the standard Hub layout expected by `LLAMA_CACHE`; restart `llama-cpp.service` if already running.)*

### Trigger Downloads Explicitly via Router API (Optional)
```fish
curl -X POST http://localhost:8080/models \
  -H "Content-Type: application/json" \
  -d '{"model": "prism-ml/Ternary-Bonsai-2.5-27B-GGUF:Q2_0-mtp"}'

curl -X POST http://localhost:8080/models \
  -H "Content-Type: application/json" \
  -d '{"model": "ggml-org/GLM-OCR-GGUF:Q8_0"}'

# List available/downloading models
curl -s http://localhost:8080/models | jq .
```

### Manual GGUF Placement
You can also place `.gguf` files directly in `~/stacks/data/llama-cpp/models` (mounted at `/models`).
For multimodal models, put the model GGUF and its `mmproj-*.gguf` together inside a subdirectory.

### Benchmarking Context Limits (`llama-ctx-bench`, Fish)
`--auto-ctx` runs a fast 2-point `--no-decode` VRAM probe per config group, projects the max
16K-aligned context for `--target-free-mib` (default `1024 MiB`), and runs decode only at the
projected boundary (manual `--ctx` sweeps also early-stop on `fit=WARN` / low VRAM by default):
```fish
# List cached models
llama-ctx-bench --list

# 1. Ternary Bonsai 2.5 27B (multimodal + text-only with embedded MTP n=3, p_min=0.1)
llama-ctx-bench --model Ternary-Bonsai-2.5-27B --auto-ctx --mmproj both \
  --mtp on --spec-draft-n-max 3 --spec-draft-p-min 0.1 \
  -o /persist/storage/nix-platform/_performance/llama-cpp/bonsai2.5-27b-(date +%Y%m%d-%H%M%S).md

# 2. Gemma 4 12B (multimodal + text-only with MTP n=2; --target-free-mib 900 targets 128K / 160K)
llama-ctx-bench --model gemma-4-12b --auto-ctx --target-free-mib 900 --mmproj both \
  --mtp on --spec-draft-n-max 2 \
  -o /persist/storage/nix-platform/_performance/llama-cpp/gemma4-12b-(date +%Y%m%d-%H%M%S).md

# 3. Qwen4-35B-A3B (SSD engram + RAM MoE offload; lock winning MTP n=2 and split by mmproj)
llama-ctx-bench --model Qwen4-35B-A3B --auto-ctx --mmproj on \
  --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU \
  --n-cpu-moe 29,30 --mtp on --spec-draft-n-max 2 \
  -o /persist/storage/nix-platform/_performance/llama-cpp/qwen4-35b-a3b-mm-(date +%Y%m%d-%H%M%S).md
llama-ctx-bench --model Qwen4-35B-A3B --auto-ctx --mmproj off \
  --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU \
  --n-cpu-moe 28,30 --mtp on --spec-draft-n-max 2 \
  -o /persist/storage/nix-platform/_performance/llama-cpp/qwen4-35b-a3b-text-(date +%Y%m%d-%H%M%S).md

# 4. Zed Zeta2 8B (GPU edit prediction latency/throughput check at 16K ctx)
llama-ctx-bench --model zeta-2 --ctx 16k --mmproj off \
  -o /persist/storage/nix-platform/_performance/llama-cpp/zeta2-8b-(date +%Y%m%d-%H%M%S).md

# 5. CPU Sidecar models (--cpu defaults to /home/vops/stacks/data/llama-cpp-cpu, --threads 8, 0 VRAM)
llama-ctx-bench --cpu --list
llama-ctx-bench --cpu --model Qwen3-Embedding --mode embedding --ctx 4k \
  -o /persist/storage/nix-platform/_performance/llama-cpp/cpu-qwen3-embedding-0.6b-(date +%Y%m%d-%H%M%S).md
llama-ctx-bench --cpu --model Qwen3-Reranker --mode rerank --ctx 4k \
  -o /persist/storage/nix-platform/_performance/llama-cpp/cpu-qwen3-reranker-0.6b-(date +%Y%m%d-%H%M%S).md
llama-ctx-bench --cpu --model Qwen2.5-Coder-1.5B.Q4_K_M --mode chat --ctx 8k \
  -o /persist/storage/nix-platform/_performance/llama-cpp/cpu-qwen2.5-coder-1.5b-(date +%Y%m%d-%H%M%S).md
llama-ctx-bench --cpu --model Qwen3.5-2B --mode chat --mmproj off --ctx 8k \
  --extra-arg=--reasoning --extra-arg=off \
  -o /persist/storage/nix-platform/_performance/llama-cpp/cpu-qwen3.5-2b-(date +%Y%m%d-%H%M%S).md
```

## Modes of Operation

### 1. Router Mode (Default)
When no single model is set (`LLAMA_ARG_MODEL`, `LLAMA_ARG_HF_REPO`, etc.), `llama-server`
runs in **router mode**, dynamically loading and unloading models on demand from `/models`,
`/root/.cache/llama.cpp`, and `settings` presets (`LLAMA_ARG_MODELS_MAX=1` keeps one model
resident in VRAM at a time).

### 2. Single-Model Mode
Set `LLAMA_ARG_MODEL` or `LLAMA_ARG_HF_REPO` in `extraEnv` to serve one model directly:
```nix
extraEnv = {
  LLAMA_ARG_HF_REPO = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
  LLAMA_ARG_CTX_SIZE = "32768";
};
```

## Client Configuration (OpenAI-Compatible)
- Primary GPU server: `http://localhost:8080/v1` (Web UI: `http://localhost:8080`)
- CPU sidecar (`cpuSidecar.enable = true`): `http://localhost:8081/v1` (`/v1/embeddings`, `/v1/rerank`, `/v1/completions`)

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.llama-cpp = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  apiKey = config.sops.secrets."llama-cpp/api_key".path;
  backend = "cpu";
  cpuSidecar = {
    enable = false;
    extraEnv = {
        # settings
      };
    extraFlags = [ ];
    settings = {
        # settings
      };
  };
  devices = [ ];
  extraEnv = {
      # settings
    };
  extraFlags = [ ];
  hfToken = config.sops.secrets."llama-cpp/hf_token".path;
  settings = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `apiKey` | `null or path` | `null` | Optional path to a sops-managed file containing API keys (one per line) passed via `--api-key-file`. |
| `backend` | `one of "cpu", "cuda", "cuda12", "cuda13", "rocm", "vulkan", "intel"` | `"cpu"` | Hardware acceleration image variant (`cpu`, `cuda`, `cuda12`, `cuda13`, `rocm`, `vulkan`, or `intel`). |
| `cpuSidecar.enable` | `bool` | `false` | Whether to enable always-on CPU-only llama.cpp sidecar container (`llama-cpp-cpu`, port 8081, 0 VRAM) for RAG embeddings, reranking, and lightweight FIM autocomplete. |
| `cpuSidecar.extraEnv` | `attrsOf str` | `{ }` | Extra environment variables to pass to the CPU sidecar container (overrides default `LLAMA_ARG_*` flags). |
| `cpuSidecar.extraFlags` | `listOf str` | `[ ]` | Extra CLI flags appended to the CPU sidecar `llama-server` entrypoint. |
| `cpuSidecar.settings` | `null or path or attrsOf section of an INI file (attrs of INI atom (null, bool, int, float or str))` | `null` | Router-mode model presets configuration for the CPU sidecar (`--models-preset`). Defaults to `qwen3-embedding-0.6b`, `qwen3-reranker-0.6b`, `qwen2.5-coder-1.5b`, and `qwen3.5-2b`. |
| `devices` | `listOf str` | `[ ]` | List of host GPU/accelerator devices to pass to the container (e.g., `nvidia.com/gpu=all`, `/dev/kfd`, `/dev/dri`). |
| `extraEnv` | `attrsOf str` | `{ }` | Extra environment variables to pass to the llama.cpp server container (overrides default `LLAMA_ARG_*` flags). |
| `extraFlags` | `listOf str` | `[ ]` | Extra CLI flags appended to the `llama-server` container entrypoint. |
| `hfToken` | `null or path` | `null` | Optional path to a sops-managed Hugging Face token (`HF_TOKEN`) for downloading gated models. |
| `settings` | `null or path or attrsOf section of an INI file (attrs of INI atom (null, bool, int, float or str))` | `null` | Router-mode model presets configuration (`--models-preset`). Serialized to INI and mounted via `stack-files`. Defaults to on-demand 12 GB VRAM presets (`bonsai2.5-27b`, `bonsai2.5-text-27b`, `gemma4-12b`, `gemma4-text-12b`, `qwen4-35b-a3b`, `qwen4-text-35b-a3b`, `glm-ocr-0.9b`, `zeta2-8b`). Override with a custom attrset, a path to an external `presets.ini`, or `null` to disable presets. <https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md#model-presets> |

