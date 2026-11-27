# Stack docs: <https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md>
#
# ## Default On-Demand Model Presets (12 GB VRAM Tuned)
# By default, `llama-server` runs in **router mode** with 5 presets configured in `settings`.
# Models are **not downloaded at startup** — they download into `~/stacks/data/llama-cpp/cache`
# automatically the first time you request them (or when triggered via `POST /models`):
#
# - **`mimo-v2.6:9b`** (coding/agentic): <https://huggingface.co/bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF> (`Q6_K_L`, 7.55 GB)
# - **`gemma4:12b`** (coding, prose, multimodal, 160K ctx): <https://huggingface.co/unsloth/gemma-4-12b-it-GGUF> (`UD-Q5_K_XL`, 8.01 GB + 0.16 GB `mmproj`)
# - **`gemma4-text:12b`** (coding, prose, text-only, 192K ctx): shares the `gemma4:12b` GGUF with `no-mmproj = true`
# - **`qwen3.5:9b`** (coding, writing, long docs): <https://huggingface.co/unsloth/Qwen3.5-9B-GGUF> (`UD-Q6_K_XL`, 8.16 GB)
# - **`phi4:14b`** (reasoning, math, analysis): <https://huggingface.co/bartowski/phi-4-GGUF> (`Q4_K_L`, 8.79 GB)
#
# ### Pre-downloading to Cache via Hugging Face CLI (`hf`, Fish)
# Run via `nix run` (no `pip` needed) as `vops` so files under `~/stacks/data/llama-cpp/cache`
# keep `vops:users` (`1000:100`) ownership for rootless Podman:
# ```fish
# set -l hf_cache /home/vops/stacks/data/llama-cpp/cache
# # Optional (required for gated repos or higher rate limits):
# set -x HF_TOKEN "<your-hf-token>"
#
# # 1. MiMo-V2.6 9B (Q6_K_L, 7.55 GB)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF MiMo-V2.6-Distill-Qwen-9B-Q6_K_L.gguf
#
# # 2. Gemma 4 12B IT (UD-Q5_K_XL, 8.01 GB + 0.16 GB mmproj)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   unsloth/gemma-4-12b-it-GGUF gemma-4-12b-it-UD-Q5_K_XL.gguf mmproj-BF16.gguf
#
# # 3. Qwen 3.5 9B (UD-Q6_K_XL, 8.16 GB)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   unsloth/Qwen3.5-9B-GGUF Qwen3.5-9B-UD-Q6_K_XL.gguf
#
# # 4. Phi-4 14B (Q4_K_L, 8.79 GB)
# sudo -u vops env HF_HUB_CACHE=$hf_cache HF_TOKEN=$HF_TOKEN HF_XET_HIGH_PERFORMANCE=1 \
#   nix run nixpkgs#python3Packages.huggingface-hub -- download \
#   bartowski/phi-4-GGUF phi-4-Q4_K_L.gguf
# ```
# *(Omit `--local-dir` so `hf` writes the standard Hub layout expected by `LLAMA_CACHE`; restart `llama-cpp.service` if already running.)*
#
# ### Trigger Downloads Explicitly via Router API (Optional)
# ```fish
# curl -X POST http://localhost:8080/models \
#   -H "Content-Type: application/json" \
#   -d '{"model": "bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF:Q6_K_L"}'
#
# curl -X POST http://localhost:8080/models \
#   -H "Content-Type: application/json" \
#   -d '{"model": "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL"}'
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
# Sweep context sizes against cached models to measure VRAM, `--fit` pass/fail, and throughput:
# ```fish
# # List cached models
# llama-ctx-bench --list
#
# # 1. MiMo-V2.6 9B (text-only)
# llama-ctx-bench --model MiMo-V2.6 --ctx 32k,64k,96k,128k,160k,192k,256k --mmproj off -o /persist/storage/nix-platform/\_performance/llama-cpp/mimo-v2.6-9b-$(date +%Y%m%d-%H%M%S).md
#
# # 2. Gemma 4 12B (compares multimodal + text-only presets)
# llama-ctx-bench --model gemma-4-12b --ctx 64k,128k,160k,192k,224k,256k --mmproj both -o /persist/storage/nix-platform/\_performance/llama-cpp/gemma4-12b-$(date +%Y%m%d-%H%M%S).md
#
# # 3. Qwen 3.5 9B (text-only)
# llama-ctx-bench --model Qwen3.5-9B --ctx 32k,64k,96k,128k,160k,192k,256k --mmproj off -o /persist/storage/nix-platform/\_performance/llama-cpp/qwen3.5-9b-$(date +%Y%m%d-%H%M%S).md
#
# # 4. Phi-4 14B (native n_ctx_train = 16K; requires asymmetric or f16 KV cache)
# llama-ctx-bench --model phi-4 --ctx 4k,8k,12k,16k --kv q8_0:f16 --mmproj off -o /persist/storage/nix-platform/\_performance/llama-cpp/phi4-14b-(date +%Y%m%d-%H%M%S).md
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
# Point OpenAI-compatible clients (Zed, Open WebUI, etc.) to:
# - Base URL: `http://localhost:8080/v1` (or `https://llama-cpp.<domain>/v1` when proxied via Traefik)
# - Built-in Web UI: `http://localhost:8080`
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
  stackMeta = {
    displayName = "llama.cpp";
    group = "AI";
    description = "Local LLM inference server with OpenAI/Anthropic-compatible API and web UI";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  ini = pkgs.formats.ini {};
  hasPresets = cfg.settings != null && !(cfg.settings.__empty or false);

  singleModelMode =
    cfg.extraEnv ? LLAMA_ARG_MODEL
    || cfg.extraEnv ? LLAMA_ARG_HF_REPO
    || cfg.extraEnv ? LLAMA_ARG_MODEL_URL
    || cfg.extraEnv ? LLAMA_ARG_DOCKER_REPO;

  # Compose upstream GHCR tag: server[-<backend>][-<version>] (e.g., server-cuda-v1.1.0, server-cuda)
  imageTag =
    "server"
    + optionalString (cfg.backend != "cpu") "-${cfg.backend}"
    + optionalString (cfg.imageVersion != "latest") "-${cfg.imageVersion}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=github-releases depName=ggml-org/llama.cpp
    imageVersion = mkOption {
      type = types.str;
      default = "v1.1.0";
      description = "The llama.cpp release version tag (e.g., `v1.1.0`, or `latest` for the floating upstream tag).";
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
        "mimo-v2.6:9b" = {
          hf-repo = "bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF:Q6_K_L";
          ctx-size = 65536;
          no-mmproj = true;
        };
        "gemma4:12b" = {
          hf-repo = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
          ctx-size = 163840;
        };
        "gemma4-text:12b" = {
          hf-repo = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
          ctx-size = 196608;
          no-mmproj = true;
        };
      };
      description = ''
        Router-mode model presets configuration (`--models-preset`).
        Serialized to INI and mounted via `stack-files`. Defaults to on-demand 12 GB VRAM presets
        (`mimo-v2.6:9b`, `gemma4:12b`, `gemma4-text:12b`, `qwen3.5:9b`, `phi4:14b`). Override with
        a custom attrset, a path to an external `presets.ini`, or `null` to disable presets.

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
        "600"
      ];
      description = "Extra CLI flags appended to the `llama-server` container entrypoint.";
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
    # On-demand 12 GB VRAM presets: models download only when first requested
    hmStacks.${stack}.settings = mkDefault {
      "*" = {
        dedup-cache-models = true;
      };
      "mimo-v2.6:9b" = {
        hf-repo = "bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF:Q6_K_L";
        ctx-size = 163840;
        # Skip 0.86 GB vision projector for text-only coding; remove to enable image inputs
        no-mmproj = true;
      };
      "gemma4:12b" = {
        hf-repo = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
        # Max safe 32K-aligned ctx with q8_0 KV + mmproj on 12 GB VRAM (~10.6 GiB used, passes --fit)
        ctx-size = 163840;
      };
      "gemma4-text:12b" = {
        hf-repo = "unsloth/gemma-4-12b-it-GGUF:UD-Q5_K_XL";
        # Text-only preset drops ~330 MiB mmproj overhead to fit 192K ctx on 12 GB VRAM
        ctx-size = 196608;
        no-mmproj = true;
      };
      "qwen3.5:9b" = {
        hf-repo = "unsloth/Qwen3.5-9B-GGUF:UD-Q6_K_XL";
        ctx-size = 131072;
        # Skip 0.86 GB vision projector by default; remove to enable image inputs
        no-mmproj = true;
      };
      "phi4:14b" = {
        hf-repo = "bartowski/phi-4-GGUF:Q4_K_L";
        # Both-quantized KV crashes ggml_backend_sched_split_graph on Phi-4; q8_0/f16 fits 12K cleanly (~10.4 GiB)
        ctx-size = 12288;
        cache-type-k = "q8_0";
        cache-type-v = "f16";
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "8080";
          healthPath = mkDefault "/health";
        };

      stack-files = optional hasPresets "${cfg.settings}:${configDir}/presets.ini";

      stack-secrets =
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

      containerConfig = {
        image = "ghcr.io/ggml-org/llama.cpp:${imageTag}";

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
  };
}
