# Stack docs: <https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md>
#
# ## Default On-Demand Model Presets (12 GB VRAM Tuned)
# By default, `llama-server` runs in **router mode** with 8 presets configured in `settings`.
# Models are **not downloaded at startup** — they download into `~/stacks/data/llama-cpp/cache`
# automatically the first time you request them (or when triggered via `POST /models`):
#
# - **`bonsai2.5-27b`** (daily coding/agent/vision, ternary Qwen3.8-27B, embedded MTP n=3, 48K ctx): <https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-GGUF> (`Q2_0-mtp`, 7.37 GiB + 0.63 GB `mmproj-Q8_0`; upstream `llama.cpp` compatible packing)
# - **`bonsai2.5-text-27b`** (daily coding/agent, text-only, embedded MTP n=3, 64K ctx): shares the `bonsai2.5-27b` GGUF with `no-mmproj = true`
# - **`gemma4-12b`** (fast long-context chat, prose, multimodal, MTP n=2, 128K ctx): <https://huggingface.co/unsloth/gemma-4-12b-it-GGUF> (`UD-Q5_K_XL`, 8.01 GB + 0.16 GB `mmproj` + 0.43 GB `mtp`)
# - **`gemma4-text-12b`** (fast long-context chat/prose, text-only, MTP n=2, 160K ctx): shares the `gemma4-12b` GGUF with `no-mmproj = true`
# - **`qwen4-35b-a3b`** (heavyweight coding/agent/vision MoE, MTP n=2, 112K ctx): <https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF> (`UD-IQ4_XS`, 20.5 GB weights + 11.5 GB SSD engram + 0.90 GB `mmproj`; `n-cpu-moe = 29`)
# - **`qwen4-text-35b-a3b`** (ultra-long-context coding/agent MoE, text-only, MTP n=2, 208K ctx): shares the `qwen4-35b-a3b` GGUF with `no-mmproj = true` and `n-cpu-moe = 30`
# - **`glm-ocr-0.9b`** (dedicated document/table/formula OCR → Markdown, 16K ctx): <https://huggingface.co/ggml-org/GLM-OCR-GGUF> (`Q8_0`, 906 MiB + 462 MiB `mmproj-Q8_0`)
# - **`zeta2-8b`** (Zed local next-edit prediction, Apache 2.0, 32K ctx): <https://huggingface.co/bartowski/zed-industries_zeta-2-GGUF> (`Q4_K_M`, 4.87 GiB; best paired with cloud agent/chat so it stays resident in VRAM)
#
# ## Always-On CPU Sidecar (`cpuSidecar.enable = true`, 0 VRAM)
# Enables a sibling CPU-only `llama-cpp-cpu` container (`:8081`, `LLAMA_ARG_N_GPU_LAYERS=0`,
# `LLAMA_ARG_MODELS_MAX=4`, separate cache under `~/stacks/data/llama-cpp-cpu/cache`) sharing
# `imageVersion`, `apiKey`, and `hfToken` so lightweight background models never evict the GPU LLM:
#
# - **`qwen3-embedding-0.6b`** (RAG embeddings, `pooling=last`, 4K ctx): <https://huggingface.co/Qwen/Qwen3-Embedding-0.6B-GGUF> (`Q8_0`, 610 MiB)
# - **`qwen3-reranker-0.6b`** (RAG reranking `/v1/rerank`, `pooling=rank`, 4K ctx): <https://huggingface.co/Voodisss/Qwen3-Reranker-0.6B-GGUF-llama_cpp> (`Q8_0`, 610 MiB; retains `cls.output.weight` and `pooling_type=RANK`)
# - **`qwen2.5-coder-1.5b`** (Tab/FIM inline autocomplete, 8K ctx): <https://huggingface.co/mradermacher/Qwen2.5-Coder-1.5B-GGUF> (`Q4_K_M`, 986 MB)
# - **`qwen3.5-2b`** (fast non-thinking thread titles, commit messages, summaries, 8K ctx): <https://huggingface.co/unsloth/Qwen3.5-2B-GGUF> (`Q4_K_M`, 1.28 GB; text-only with `no-mmproj = true`)
#
# ### Pre-downloading to Cache via Hugging Face CLI (`hf`, Fish)
# Run via `nix run` (no `pip` needed) as `vops` so files under `~/stacks/data/llama-cpp/cache`
# keep `vops:users` (`1000:100`) ownership for rootless Podman:
# ```fish
# set -l hf_cache /home/vops/stacks/data/llama-cpp/cache
# # Optional (required for gated repos or higher rate limits):
# set -x HF_TOKEN "<your-hf-token>"
#
# # 1. Ternary Bonsai 2.5 27B (Q2_0-mtp, 7.37 GiB + 0.63 GB mmproj-Q8_0)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   prism-ml/Ternary-Bonsai-2.5-27B-GGUF Ternary-Bonsai-2.5-27B-Q2_0-mtp.gguf Ternary-Bonsai-2.5-27B-mmproj-Q8_0.gguf
#
# # 2. Gemma 4 12B IT (UD-Q5_K_XL, 8.01 GB + 0.16 GB mmproj + 0.43 GB MTP)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   unsloth/gemma-4-12b-it-GGUF gemma-4-12b-it-UD-Q5_K_XL.gguf mmproj-BF16.gguf mtp-gemma-4-12b-it.gguf
#
# # 3. Qwen4-35B-A3B (UD-IQ4_XS, 32.0 GB weights+engram + 0.90 GB mmproj)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   unsloth/Qwen4-35B-A3B-GGUF --include "UD-IQ4_XS/*" --include "mmproj-BF16.gguf"
#
# # 4. GLM-OCR 0.9B (Q8_0, 906 MiB + 462 MiB mmproj-Q8_0)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   ggml-org/GLM-OCR-GGUF GLM-OCR-Q8_0.gguf mmproj-GLM-OCR-Q8_0.gguf
#
# # 5. Zed Zeta2 8B (Q4_K_M, 4.87 GiB — optional, for Zed local Edit Predictions)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   bartowski/zed-industries_zeta-2-GGUF zed-industries_zeta-2-Q4_K_M.gguf
#
# # CPU sidecar cache (optional pre-download; models also auto-download on first request)
# set -l cpu_cache /home/vops/stacks/data/llama-cpp-cpu/cache
# sudo -u vops env HF_HUB_CACHE=$cpu_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   Qwen/Qwen3-Embedding-0.6B-GGUF Qwen3-Embedding-0.6B-Q8_0.gguf
# sudo -u vops env HF_HUB_CACHE=$cpu_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   Voodisss/Qwen3-Reranker-0.6B-GGUF-llama_cpp Qwen3-Reranker-0.6B.Q8_0.gguf
# sudo -u vops env HF_HUB_CACHE=$cpu_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   mradermacher/Qwen2.5-Coder-1.5B-GGUF Qwen2.5-Coder-1.5B.Q4_K_M.gguf
# sudo -u vops env HF_HUB_CACHE=$cpu_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   unsloth/Qwen3.5-2B-GGUF Qwen3.5-2B-Q4_K_M.gguf
# ```
# *(Omit `--local-dir` so `hf` writes the standard Hub layout expected by `LLAMA_CACHE`; restart `llama-cpp.service` if already running.)*
#
# ### Trigger Downloads Explicitly via Router API (Optional)
# ```fish
# curl -X POST http://localhost:8080/models \
#   -H "Content-Type: application/json" \
#   -d '{"model": "prism-ml/Ternary-Bonsai-2.5-27B-GGUF:Q2_0-mtp"}'
#
# curl -X POST http://localhost:8080/models \
#   -H "Content-Type: application/json" \
#   -d '{"model": "ggml-org/GLM-OCR-GGUF:Q8_0"}'
#
# # List available/downloading models
# curl -s http://localhost:8080/models | jq .
# ```
#
# ### Manual GGUF Placement
# You can also place `.gguf` files directly in `~/stacks/data/llama-cpp/models` (mounted at `/models`).
# For multimodal models, put the model GGUF and its `mmproj-*.gguf` together inside a subdirectory.
#
# ### Benchmarking Context Limits (`llama-ctx-bench`, Fish)
# `--auto-ctx` runs a fast 2-point `--no-decode` VRAM probe per config group, projects the max
# 16K-aligned context for `--target-free-mib` (default `1024 MiB`), and runs decode only at the
# projected boundary (manual `--ctx` sweeps also early-stop on `fit=WARN` / low VRAM by default):
# ```fish
# # List cached models
# llama-ctx-bench --list
#
# # 1. Ternary Bonsai 2.5 27B (multimodal + text-only with embedded MTP n=3, p_min=0.1)
# llama-ctx-bench --model Ternary-Bonsai-2.5-27B --auto-ctx --mmproj both \
#   --mtp on --spec-draft-n-max 3 --spec-draft-p-min 0.1 \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/bonsai2.5-27b-(date +%Y%m%d-%H%M%S).md
#
# # 2. Gemma 4 12B (multimodal + text-only with MTP n=2; --target-free-mib 900 targets 128K / 160K)
# llama-ctx-bench --model gemma-4-12b --auto-ctx --target-free-mib 900 --mmproj both \
#   --mtp on --spec-draft-n-max 2 \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/gemma4-12b-(date +%Y%m%d-%H%M%S).md
#
# # 3. Qwen4-35B-A3B (SSD engram + RAM MoE offload; lock winning MTP n=2 and split by mmproj)
# llama-ctx-bench --model Qwen4-35B-A3B --auto-ctx --mmproj on \
#   --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU \
#   --n-cpu-moe 29,30 --mtp on --spec-draft-n-max 2 \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/qwen4-35b-a3b-mm-(date +%Y%m%d-%H%M%S).md
# llama-ctx-bench --model Qwen4-35B-A3B --auto-ctx --mmproj off \
#   --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU \
#   --n-cpu-moe 28,30 --mtp on --spec-draft-n-max 2 \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/qwen4-35b-a3b-text-(date +%Y%m%d-%H%M%S).md
#
# # 4. Zed Zeta2 8B (GPU edit prediction latency/throughput check at 16K ctx)
# llama-ctx-bench --model zeta-2 --ctx 16k --mmproj off \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/zeta2-8b-(date +%Y%m%d-%H%M%S).md
#
# # 5. CPU Sidecar models (--cpu defaults to /home/vops/stacks/data/llama-cpp-cpu, --threads 8, 0 VRAM)
# llama-ctx-bench --cpu --list
# llama-ctx-bench --cpu --model Qwen3-Embedding --mode embedding --ctx 4k \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/cpu-qwen3-embedding-0.6b-(date +%Y%m%d-%H%M%S).md
# llama-ctx-bench --cpu --model Qwen3-Reranker --mode rerank --ctx 4k \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/cpu-qwen3-reranker-0.6b-(date +%Y%m%d-%H%M%S).md
# llama-ctx-bench --cpu --model Qwen2.5-Coder-1.5B.Q4_K_M --mode chat --ctx 8k \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/cpu-qwen2.5-coder-1.5b-(date +%Y%m%d-%H%M%S).md
# llama-ctx-bench --cpu --model Qwen3.5-2B --mode chat --mmproj off --ctx 8k \
#   --extra-arg=--reasoning --extra-arg=off \
#   -o /persist/storage/nix-platform/_performance/llama-cpp/cpu-qwen3.5-2b-(date +%Y%m%d-%H%M%S).md
# ```
#
# ## Modes of Operation
#
# ### 1. Router Mode (Default)
# When no single model is set (`LLAMA_ARG_MODEL`, `LLAMA_ARG_HF_REPO`, etc.), `llama-server`
# runs in **router mode**, dynamically loading and unloading models on demand from `/models`,
# `/root/.cache/llama.cpp`, and `settings` presets (`LLAMA_ARG_MODELS_MAX=1` keeps one model
# resident in VRAM at a time).
#
# ### 2. Single-Model Mode
# Set `LLAMA_ARG_MODEL` or `LLAMA_ARG_HF_REPO` in `extraEnv` to serve one model directly:
# ```nix
# extraEnv = {
#   LLAMA_ARG_HF_REPO = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
#   LLAMA_ARG_CTX_SIZE = "32768";
# };
# ```
#
# ## Client Configuration (OpenAI-Compatible)
# - Primary GPU server: `http://localhost:8080/v1` (Web UI: `http://localhost:8080`)
# - CPU sidecar (`cpuSidecar.enable = true`): `http://localhost:8081/v1` (`/v1/embeddings`, `/v1/rerank`, `/v1/completions`)
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "llama-cpp";
  stackCpu = "${stack}-cpu";
  stackMeta = {
    displayName = "llama.cpp";
    group = "AI";
    description = "Local LLM inference server with OpenAI/Anthropic-compatible API and web UI";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  cpuAppCfg = config.virtualisation.quadlet.containers.${stackCpu};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
  cpuDataDir = "${stackCommon.stacksDataDir}/${stackCpu}";
  cpuConfigDir = "${stackCommon.stacksConfigDir}/${stackCpu}";

  ini = pkgs.formats.ini {};
  hasPresets = cfg.settings != null && !(cfg.settings.__empty or false);
  hasCpuPresets = cfg.cpuSidecar.settings != null && !(cfg.cpuSidecar.settings.__empty or false);

  singleModelMode =
    cfg.extraEnv ? LLAMA_ARG_MODEL
    || cfg.extraEnv ? LLAMA_ARG_HF_REPO
    || cfg.extraEnv ? LLAMA_ARG_MODEL_URL
    || cfg.extraEnv ? LLAMA_ARG_DOCKER_REPO;

  # Compose upstream GHCR tag: server[-<backend>][-<version>] (e.g., server-cuda13-v1.2.0, server-v1.2.0)
  mkImageTag = backend:
    "server"
    + optionalString (backend != "cpu") "-${backend}"
    + optionalString (cfg.imageVersion != "latest") "-${cfg.imageVersion}";

  sharedSecrets =
    optionalAttrs (cfg.apiKey != null) {
      "api_key" = {source = cfg.apiKey;};
    }
    // optionalAttrs (cfg.hfToken != null) {
      "hf_token" = {
        source = cfg.hfToken;
        type = "env";
        target = "HF_TOKEN";
      };
    };
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # Keep floating `latest` until v1.3+: v1.2.0 (Dec 16) predates critical Qwen4 mmap-prefetch (#34074),
    # small-k MMVQ (#33019), and ternary CUDA (#31512) fixes that double/quadruple throughput.
    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The llama.cpp release version tag (e.g., `v1.2.0`, or `latest` for the rolling upstream tag).";
    };

    backend = mkOption {
      type = types.enum ["cpu" "cuda" "cuda12" "cuda13" "rocm" "vulkan" "intel"];
      default = "cpu";
      description = "Hardware acceleration image variant (`cpu`, `cuda`, `cuda12`, `cuda13`, `rocm`, `vulkan`, or `intel`).";
    };

    devices = mkOption {
      type = types.listOf types.str;
      default = [];
      example = [
        "nvidia.com/gpu=all"
      ];
      description = "List of host GPU/accelerator devices to pass to the container (e.g., `nvidia.com/gpu=all`, `/dev/kfd`, `/dev/dri`).";
    };

    apiKey = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."llama-cpp/api_key".path;
      description = "Optional path to a sops-managed file containing API keys (one per line) passed via `--api-key-file`.";
    };

    hfToken = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."llama-cpp/hf_token".path;
      description = "Optional path to a sops-managed Hugging Face token (`HF_TOKEN`) for downloading gated models.";
    };

    settings = mkSettingsOption {
      format = ini;
      fileName = "presets.ini";
      default = null;
      example = {
        "*" = {
          dedup-cache-models = true;
        };
        "bonsai2.5-27b" = {
          hf-repo = "prism-ml/Ternary-Bonsai-2.5-27B-GGUF:Q2_0-mtp";
          ctx-size = 49152;
        };
        "gemma4-12b" = {
          hf-repo = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
          ctx-size = 131072;
        };
        "glm-ocr-0.9b" = {
          hf-repo = "ggml-org/GLM-OCR-GGUF:Q8_0";
          ctx-size = 16384;
          temp = "0.0";
        };
      };
      description = ''
        Router-mode model presets configuration (`--models-preset`).
        Serialized to INI and mounted via `stack-files`. Defaults to on-demand 12 GB VRAM presets
        (`bonsai2.5-27b`, `bonsai2.5-text-27b`, `gemma4-12b`, `gemma4-text-12b`, `qwen4-35b-a3b`,
        `qwen4-text-35b-a3b`, `glm-ocr-0.9b`, `zeta2-8b`). Override with a custom attrset, a path
        to an external `presets.ini`, or `null` to disable presets.

        <https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md#model-presets>
      '';
    };

    extraEnv = mkOption {
      type = types.attrsOf types.str;
      default = {};
      example = {
        LLAMA_ARG_FIT_TARGET = "256";
        LLAMA_ARG_CACHE_TYPE_K = "q8_0";
        LLAMA_ARG_CACHE_TYPE_V = "q8_0";
        LLAMA_ARG_N_PARALLEL = "1";
      };
      description = "Extra environment variables to pass to the llama.cpp server container (overrides default `LLAMA_ARG_*` flags).";
    };

    extraFlags = mkOption {
      type = types.listOf types.str;
      default = [];
      example = [
        "--sleep-idle-seconds"
        "1800"
      ];
      description = "Extra CLI flags appended to the `llama-server` container entrypoint.";
    };

    cpuSidecar = {
      enable = mkEnableOption "always-on CPU-only llama.cpp sidecar container (`llama-cpp-cpu`, port 8081, 0 VRAM) for RAG embeddings, reranking, and lightweight FIM autocomplete";

      settings = mkSettingsOption {
        format = ini;
        fileName = "presets-cpu.ini";
        default = null;
        example = {
          "*" = {
            dedup-cache-models = true;
          };
          "qwen3-embedding-0.6b" = {
            hf-repo = "Qwen/Qwen3-Embedding-0.6B-GGUF:Q8_0";
            embedding = true;
            pooling = "last";
            ctx-size = 4096;
            ubatch-size = 4096;
          };
        };
        description = ''
          Router-mode model presets configuration for the CPU sidecar (`--models-preset`).
          Defaults to `qwen3-embedding-0.6b`, `qwen3-reranker-0.6b`, `qwen2.5-coder-1.5b`,
          and `qwen3.5-2b`.
        '';
      };

      extraEnv = mkOption {
        type = types.attrsOf types.str;
        default = {};
        example = {
          LLAMA_ARG_THREADS = "8";
          LLAMA_ARG_MODELS_MAX = "4";
        };
        description = "Extra environment variables to pass to the CPU sidecar container (overrides default `LLAMA_ARG_*` flags).";
      };

      extraFlags = mkOption {
        type = types.listOf types.str;
        default = [];
        example = [
          "--sleep-idle-seconds"
          "1800"
        ];
        description = "Extra CLI flags appended to the CPU sidecar `llama-server` entrypoint.";
      };
    };

    # --- Observability ---
    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./grafana_dashboard.json) ./grafana_dashboard.json;
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };

    openobserveDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./o2_dashboard.json) ./o2_dashboard.json;
      description = "List of OpenObserve dashboard JSON files to provision for this stack.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack} = {
      # On-demand 12 GB VRAM presets: models download only when first requested.
      # Use `-` instead of `:` in preset names because llama.cpp parses `:...` as a quant tag and mangles suffixes.
      settings = mkDefault {
        "*" = {
          dedup-cache-models = true;
        };
        "bonsai2.5-27b" = {
          # Q2_0-mtp is upstream llama.cpp compatible; 48K fits ~10.65 GiB (~1.3 GiB free, 63.5 t/s)
          hf-repo = "prism-ml/Ternary-Bonsai-2.5-27B-GGUF:Q2_0-mtp";
          tags = "coding,vision,48K";
          ctx-size = 49152;
          # Avoid slow 4 KiB mmap page-faults over WSL2 VHDX (~34s -> ~3-6s load)
          load-mode = "none";
          # Built-in MTP draft head (PrismML CUDA recommended: n_max = 3, p_min = 0.1)
          spec-type = "draft-mtp";
          spec-draft-n-max = 3;
          spec-draft-p-min = "0.1";
          # PrismML thinking-mode defaults (clients should set max_tokens >= 16384; xhigh reasoning is default,
          # use reasoning_effort="medium" for faster replies; low is unsupported and behaves like xhigh).
          # PrismML requires min-p=0.0 explicitly to override llama.cpp's 0.05 default.
          # For non-thinking/instruct: temp=0.7, top-p=0.80, top-k=20, min-p=0.0, presence-penalty=1.5, repeat-penalty=1.0
          temp = "1.0";
          top-p = "0.95";
          top-k = 20;
          min-p = "0.0";
          presence-penalty = "0.0";
          repeat-penalty = "1.0";
        };
        "bonsai2.5-text-27b" = {
          hf-repo = "prism-ml/Ternary-Bonsai-2.5-27B-GGUF:Q2_0-mtp";
          tags = "coding,text,64K";
          # Dropping mmproj-Q8_0 (~852 MiB) fits 64K + MTP (~10.44 GiB, ~1.50 GiB free, 63.6 t/s)
          ctx-size = 65536;
          load-mode = "none";
          no-mmproj = true;
          spec-type = "draft-mtp";
          spec-draft-n-max = 3;
          spec-draft-p-min = "0.1";
          temp = "1.0";
          top-p = "0.95";
          top-k = 20;
          min-p = "0.0";
          presence-penalty = "0.0";
          repeat-penalty = "1.0";
        };
        "gemma4-12b" = {
          hf-repo = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
          tags = "chat,vision,128K";
          # 128K ctx + mmproj + MTP n=2 keeps ~935 MiB free VRAM (~358 MiB/32K KV; safer margin under Windows WDDM load)
          ctx-size = 131072;
          load-mode = "none";
          # Auto-downloads mtp-gemma-4-12b-it.gguf (0.43 GiB) for ~1.5x faster decode
          spec-type = "draft-mtp";
          spec-draft-n-max = 2;
          # Google/Unsloth recommended Gemma 4 sampling defaults
          temp = "1.0";
          top-p = "0.95";
          top-k = 64;
        };
        "gemma4-text-12b" = {
          hf-repo = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
          tags = "chat,text,160K";
          # Text-only preset drops ~330 MiB mmproj overhead to fit 160K + MTP with ~940 MiB free VRAM
          ctx-size = 163840;
          load-mode = "none";
          no-mmproj = true;
          spec-type = "draft-mtp";
          spec-draft-n-max = 2;
          temp = "1.0";
          top-p = "0.95";
          top-k = 64;
        };
        "qwen4-35b-a3b" = {
          hf-repo = "unsloth/Qwen4-35B-A3B-GGUF:UD-IQ4_XS";
          tags = "agent,vision,112K";
          # 11 MoE layers on GPU + 29 in RAM + SSD engram fits 112K + mmproj + MTP n=2 (~10.84 GiB, ~1.11 GiB free, 25.2 t/s warm)
          load-mode = "mmap";
          lazy-mode = "on";
          override-tensor = "per_layer_token_embd=CPU";
          n-cpu-moe = 29;
          spec-type = "draft-mtp";
          spec-draft-n-max = 2;
          ctx-size = 114688;
          # Official Qwen4 thinking-mode sampling defaults
          temp = "1.0";
          top-p = "0.95";
          top-k = 20;
          min-p = "0.0";
        };
        "qwen4-text-35b-a3b" = {
          hf-repo = "unsloth/Qwen4-35B-A3B-GGUF:UD-IQ4_XS";
          tags = "agent,text,208K";
          # Dropping ~1.1 GiB mmproj with 30 CPU MoE layers fits 208K + MTP n=2 (~11.03 GiB, 919 MiB free, 28.9 t/s warm)
          load-mode = "mmap";
          lazy-mode = "on";
          override-tensor = "per_layer_token_embd=CPU";
          n-cpu-moe = 30;
          no-mmproj = true;
          spec-type = "draft-mtp";
          spec-draft-n-max = 2;
          ctx-size = 212992;
          temp = "1.0";
          top-p = "0.95";
          top-k = 20;
          min-p = "0.0";
        };
        "glm-ocr-0.9b" = {
          # Dedicated PDF/table/formula OCR -> Markdown (~1.37 GB disk with mmproj-Q8_0, ~2-3 GiB VRAM)
          hf-repo = "ggml-org/GLM-OCR-GGUF:Q8_0";
          tags = "ocr,vision,16K";
          ctx-size = 16384;
          load-mode = "none";
          temp = "0.0";
        };
        "zeta2-8b" = {
          # Zed local next-edit prediction (Apache 2.0, 4.87 GiB); best paired with cloud agent/chat
          hf-repo = "bartowski/zed-industries_zeta-2-GGUF:Q4_K_M";
          tags = "zed-edit,32K";
          ctx-size = 32768;
          load-mode = "none";
          temp = "0.0";
        };
      };

      # All four CPU sidecar presets total ~3.5 GiB weights combined so all can stay resident concurrently
      cpuSidecar.settings = mkIf cfg.cpuSidecar.enable (mkDefault {
        "*" = {
          dedup-cache-models = true;
          # Faster sequential loads on WSL2 VHDX for small resident CPU models
          load-mode = "none";
        };
        "qwen3-embedding-0.6b" = {
          hf-repo = "Qwen/Qwen3-Embedding-0.6B-GGUF:Q8_0";
          tags = "embeddings,cpu,4K";
          embedding = true;
          # Qwen3-Embedding requires last-token pooling for valid retrieval vectors
          pooling = "last";
          ctx-size = 4096;
          ubatch-size = 4096;
        };
        "qwen3-reranker-0.6b" = {
          # Verified conversion retaining cls.output.weight and pooling_type=RANK metadata
          hf-repo = "Voodisss/Qwen3-Reranker-0.6B-GGUF-llama_cpp:Q8_0";
          tags = "rerank,cpu,4K";
          reranking = true;
          pooling = "rank";
          ctx-size = 4096;
          ubatch-size = 4096;
        };
        "qwen2.5-coder-1.5b" = {
          # Base FIM Q4_K_M GGUF (986 MB) for faster DDR5-bound Tab/FIM autocomplete vs Q8_0
          hf-repo = "mradermacher/Qwen2.5-Coder-1.5B-GGUF:Q4_K_M";
          tags = "fim,autocomplete,cpu,8K";
          ctx-size = 8192;
          temp = "0.0";
        };
        "qwen3.5-2b" = {
          # Non-thinking Q4_K_M GGUF (1.28 GB) for background titles, commit messages, and summaries (0 VRAM)
          hf-repo = "unsloth/Qwen3.5-2B-GGUF:Q4_K_M";
          tags = "chat,titles,cpu,8K";
          # Skip 671 MB mmproj-BF16 sidecar on CPU text-only workload and lock thinking off
          no-mmproj = true;
          reasoning = "off";
          ctx-size = 8192;
          # Qwen3.5 non-thinking sampling defaults (presence-penalty prevents low-temp repetition loops)
          temp = "0.7";
          top-p = "0.8";
          top-k = 20;
          presence-penalty = "1.5";
        };
      });
    };

    virtualisation.quadlet.containers = {
      ${stack} = {
        meta =
          stackMeta
          // {
            port = mkDefault "8080";
            healthPath = mkDefault "/health";
          };

        stack-files = optional hasPresets "${cfg.settings}:${configDir}/presets.ini";
        stack-secrets = sharedSecrets;

        containerConfig = {
          image = "ghcr.io/ggml-org/llama.cpp:${mkImageTag cfg.backend}";

          publishPorts = ["${appCfg.meta.port}:${appCfg.meta.port}"];

          healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

          devices = mkIf (cfg.devices != []) cfg.devices;
          # Preserve host supplementary groups (e.g., render/video) for rootless GPU device access
          addGroups = mkIf (cfg.devices != []) ["keep-groups"];

          exec = mkIf (cfg.extraFlags != []) (escapeShellArgs cfg.extraFlags);

          volumes =
            [
              "${dataDir}/models:/models:rw"
              "${dataDir}/cache:/root/.cache/llama.cpp:rw"
            ]
            ++ optional hasPresets "${configDir}:/config:ro";

          environments =
            {
              LLAMA_ARG_HOST = "0.0.0.0";
              LLAMA_ARG_PORT = appCfg.meta.port;
              LLAMA_CACHE = "/root/.cache/llama.cpp";
              # Tune for tight 12 GB VRAM: reclaim margin (256 MiB vs 1024 MiB default),
              # single active slot, flash attention, and q8_0 KV cache with prompt prefix reuse
              LLAMA_ARG_FIT = "on";
              LLAMA_ARG_FIT_TARGET = "256";
              LLAMA_ARG_N_PARALLEL = "1";
              LLAMA_ARG_FLASH_ATTN = "on";
              LLAMA_ARG_CACHE_TYPE_K = "q8_0";
              LLAMA_ARG_CACHE_TYPE_V = "q8_0";
              LLAMA_ARG_CACHE_REUSE = "256";
            }
            // optionalAttrs (cfg.backend != "cpu") {
              LLAMA_ARG_N_GPU_LAYERS = "all";
            }
            # Enable local GGUF auto-discovery & single-resident VRAM budget in router mode
            // optionalAttrs (!singleModelMode) {
              LLAMA_ARG_MODELS_DIR = "/models";
              LLAMA_ARG_MODELS_MAX = "1";
            }
            // optionalAttrs hasPresets {
              LLAMA_ARG_MODELS_PRESET = "/config/presets.ini";
            }
            // optionalAttrs (cfg.apiKey != null) {
              LLAMA_ARG_API_KEY_FILE = "/run/secrets/api_key";
            }
            // cfg.extraEnv;
        };
      };

      ${stackCpu} = mkIf cfg.cpuSidecar.enable {
        meta =
          stackMeta
          // {
            displayName = "${stackMeta.displayName} CPU Sidecar";
            description = "Always-on CPU-only llama.cpp sidecar for RAG embeddings, reranking, and lightweight FIM autocomplete";
            port = mkDefault "8081";
            healthPath = mkDefault "/health";
          };

        stack-files = optional hasCpuPresets "${cfg.cpuSidecar.settings}:${cpuConfigDir}/presets.ini";
        stack-secrets = sharedSecrets;

        containerConfig = {
          image = "ghcr.io/ggml-org/llama.cpp:${mkImageTag "cpu"}";

          publishPorts = ["${cpuAppCfg.meta.port}:${cpuAppCfg.meta.port}"];

          healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${cpuAppCfg.meta.port}${cpuAppCfg.meta.healthPath}";

          exec = mkIf (cfg.cpuSidecar.extraFlags != []) (escapeShellArgs cfg.cpuSidecar.extraFlags);

          volumes =
            [
              "${cpuDataDir}/models:/models:rw"
              "${cpuDataDir}/cache:/root/.cache/llama.cpp:rw"
            ]
            ++ optional hasCpuPresets "${cpuConfigDir}:/config:ro";

          environments =
            {
              LLAMA_ARG_HOST = "0.0.0.0";
              LLAMA_ARG_PORT = cpuAppCfg.meta.port;
              LLAMA_CACHE = "/root/.cache/llama.cpp";
              # Strictly CPU-only (0 VRAM) tuned for 8 P-cores, single slot, q8_0 KV, and all 4 tiny models resident
              LLAMA_ARG_N_GPU_LAYERS = "0";
              LLAMA_ARG_THREADS = "8";
              LLAMA_ARG_N_PARALLEL = "1";
              LLAMA_ARG_FLASH_ATTN = "on";
              LLAMA_ARG_CACHE_TYPE_K = "q8_0";
              LLAMA_ARG_CACHE_TYPE_V = "q8_0";
              LLAMA_ARG_CACHE_REUSE = "256";
              LLAMA_ARG_MODELS_DIR = "/models";
              LLAMA_ARG_MODELS_MAX = "4";
            }
            // optionalAttrs hasCpuPresets {
              LLAMA_ARG_MODELS_PRESET = "/config/presets.ini";
            }
            // optionalAttrs (cfg.apiKey != null) {
              LLAMA_ARG_API_KEY_FILE = "/run/secrets/api_key";
            }
            // cfg.cpuSidecar.extraEnv;
        };
      };
    };
  };
}
