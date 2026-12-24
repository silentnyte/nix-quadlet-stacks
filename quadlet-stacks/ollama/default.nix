# Stack docs: <https://ollama.com/>
#
# ## Recommended Default Models (12 GB VRAM)
# 1. Pull the models you want:
#    ```fish
#    podman exec -it ollama ollama pull mimo-v2.6:9b
#    podman exec -it ollama ollama pull gemma4:12b
#    podman exec -it ollama ollama pull qwen3.5:9b
#    podman exec -it ollama ollama pull phi4:14b
#    ```
#    *(For higher-precision Hugging Face quants matching `llama-cpp`, Ollama also supports `hf.co/<repo>:<quant>`, e.g. `podman exec -it ollama ollama pull hf.co/bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF:Q6_K_L`.)*
# 2. Edit Zed’s `settings.json` → `language_models` → `ollama`
#
# ## Show available tools:
# `podman exec ollama ollama show gemma4:12b`
#
# ## Example (settings.json → language_models):
# ```json
# "language_models": {
#     "ollama": {
#         "api_url": "http://localhost:11434",
#         "available_models": [
#             {
#                 "name": "mimo-v2.6:9b",
#                 "display_name": "Mimo v2.6 9B (Local)",
#                 "max_tokens": 98304,
#                 "supports_tools": true,
#                 "supports_thinking": true
#             },
#             {
#                 "name": "gemma4:12b",
#                 "display_name": "Gemma 4 12B (Local)",
#                 "max_tokens": 32768,
#                 "supports_tools": true,
#                 "supports_thinking": true,
#                 "supports_images": true
#             },
#             {
#                 "name": "qwen3.5:9b",
#                 "display_name": "Qwen 3.5 9B (Local)",
#                 "max_tokens": 65536,
#                 "supports_tools": true,
#                 "supports_thinking": true,
#                 "supports_images": true
#             },
#             {
#                 "name": "phi4:14b",
#                 "display_name": "Phi-4 14B (Local)",
#                 "max_tokens": 16384,
#                 "supports_tools": false,
#                 "supports_thinking": false
#             }
#         ]
#     }
# },
# ```
#
# ## Environment variables:
# The container supports these Ollama env variables via `extraEnv`.
# Examples:
# ```nix
# extraEnv = {
#   OLLAMA_FLASH_ATTENTION = "1"; # enables flash attention; speeds up long sequences
#   OLLAMA_KV_CACHE_TYPE = "q8_0"; # quantized KV cache; "f16" is the unquantized default
#   OLLAMA_CONTEXT_LENGTH = "32768"; # default context
#   OLLAMA_KEEP_ALIVE = "10m"; # controls how long the server stays alive between restarts
# };
# ```
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "ollama";
  stackMeta = {
    displayName = "Ollama";
    group = "AI";
    description = "Local large language model runner and API server";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/ollama/ollama
    imageVersion = mkOption {
      type = types.str;
      default = "0.40.26";
      description = "The specific container image tag/version to deploy.";
    };

    rocm = mkEnableOption "AMD ROCm GPU support (uses the `-rocm` image tag suffix)";

    devices = mkOption {
      type = types.listOf types.str;
      default = [];
      example = [
        "/dev/kfd"
        "/dev/dri"
      ];
      description = "List of host GPU/accelerator devices to pass to the container (e.g., `/dev/kfd`, `/dev/dri`, or `nvidia.com/gpu=all`).";
    };

    extraEnv = mkOption {
      type = types.attrsOf types.str;
      default = {};
      example = {
        OLLAMA_FLASH_ATTENTION = "1"; # enables flash attention; speeds up long sequences
        OLLAMA_KV_CACHE_TYPE = "q8_0"; # quantized KV cache; "f16" is the unquantized default
        OLLAMA_CONTEXT_LENGTH = "98304"; # default context; drop to "32768" if using gemma4:12b or qwen2.5-coder:14b
        OLLAMA_KEEP_ALIVE = "10m"; # controls how long the server stays alive between restarts
      };
      description = "Extra environment variables to pass to the Ollama container (e.g., `OLLAMA_KEEP_ALIVE`, `OLLAMA_NUM_PARALLEL`, `OLLAMA_FLASH_ATTENTION`).";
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
    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "11434";
          healthPath = mkDefault "/";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY] == Ollama is running"
          ];
        };

      containerConfig = {
        image = "docker.io/ollama/ollama:${cfg.imageVersion}${optionalString cfg.rocm "-rocm"}";

        publishPorts = ["127.0.0.1:${appCfg.meta.port}:${appCfg.meta.port}"];

        healthCmd = "ollama list >/dev/null 2>&1";

        devices = mkIf (cfg.devices != []) cfg.devices;
        # Preserve host supplementary groups (e.g., render/video) for rootless GPU device access
        addGroups = mkIf (cfg.devices != []) ["keep-groups"];

        volumes = [
          "${dataDir}:/root/.ollama:rw"
        ];

        environments =
          {
            OLLAMA_HOST = "0.0.0.0:${appCfg.meta.port}";
          }
          // cfg.extraEnv;
      };
    };
  };
}
