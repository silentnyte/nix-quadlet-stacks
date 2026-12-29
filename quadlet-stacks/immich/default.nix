# Stack docs: <https://immich.app/docs/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "immich";
  stackMain = "${stack}-main";
  stackDb = "${stack}-db";
  stackRedis = "${stack}-redis";
  stackML = "${stack}-machine-learning";
  stackMeta = {
    displayName = "Immich";
    group = "Web Apps";
    description = "Manages, organizes, and backs up photos";
  };

  dbUser = "${stack}_db_user";

  cfg = config.hmStacks.${stack};
  # appCfg = config.virtualisation.quadlet.containers.${stackMain};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  mediaDir = "${stackCommon.stacksMediaDir}/${stack}";

  json = pkgs.formats.json {};
  utils = pkgs.callPackage ../../lib {inherit config;};

  # Runtime path where the templated config.json will be written by ExecStartPre
  runtimeConfigDir = "/run/user/${toString stackCommon.uid}/${stack}";
  runtimeConfigPath = "${runtimeConfigDir}/config.json";

  # Render the complete config.json at runtime with gomplate for secret substitution
  # cfg.settings contains the merged configuration (including oauth when OIDC is enabled)
  provisionConfigScript = utils.mkGomplateScript {
    name = "immich-config";
    templateFile = cfg.settings;
    inherit runtimeConfigPath;
    gomplateArgs = ["--left-delim" "[[" "--right-delim" "]]"];
  };
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/immich-app/immich-server
    imageVersion = mkOption {
      type = types.str;
      default = "v4.0.1";
      description = "The specific container image tag/version to deploy.";
    };

    # renovate: datasource=docker depName=ghcr.io/immich-app/postgres
    imageVersionDb = mkOption {
      type = types.str;
      default = "18-vectorchord1.1.1-pgvector0.8.5@sha256:e0b09660f2848fc32b5fa4a58936ddf1991efa7d03b9f043ff426a39f480ab47";
      description = "The specific container image tag/version to deploy for database.";
    };

    imageVersionRedisValkey = mkOption {
      type = types.str;
      default = stackCommon.imageVersionRedisValkey;
      description = "The specific container image tag/version to deploy for redis.";
    };

    dbPassword = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/db_password".path;
      description = "Path to the sops-managed PostgreSQL password file. Required unless `mlOnly` is enabled.";
    };

    mlOnly = mkEnableOption "machine-learning-only mode (deploys only the standalone `immich-machine-learning` container without server, database, or Redis)";

    machineLearning = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to deploy the local `immich-machine-learning` container. Set to `false` when using a remote ML instance (e.g., via `settings.machineLearning.urls`).";
      };

      backend = mkOption {
        type = types.enum [
          "cpu"
          "cuda"
          "openvino"
          "rocm"
          "armnn"
          "rknn"
        ];
        default = "cpu";
        description = "Hardware acceleration image variant for `immich-machine-learning` (`cpu`, `cuda`, `openvino`, `rocm`, `armnn`, or `rknn`).";
      };

      devices = mkOption {
        type = types.listOf types.str;
        default = [];
        example = [
          "/dev/dri:/dev/dri"
        ];
        description = "List of host GPU/accelerator devices to pass to `immich-machine-learning` (e.g., `/dev/dri:/dev/dri`, `nvidia.com/gpu=all`, `/dev/kfd`).";
      };

      extraEnv = mkOption {
        type = types.attrsOf types.str;
        default = {};
        description = "Extra environment variables to pass to the `immich-machine-learning` container.";
      };
    };

    settings = mkSettingsOption {
      format = json;
      fileName = "immich-config-template.json";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to JSON, rendered at startup via gomplate, and mounted via `stack-files`. Override with a custom path to supply an external template file.

        <https://docs.immich.app/install/config-file>
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.mlOnly || cfg.dbPassword != null;
        message = "hmStacks.immich: `dbPassword` must be set when `mlOnly` is false.";
      }
      {
        assertion = !(cfg.mlOnly && cfg.oidc.enable);
        message = "hmStacks.immich: `oidc.enable` cannot be enabled when `mlOnly` is true.";
      }
      {
        assertion = !(cfg.mlOnly && !cfg.machineLearning.enable);
        message = "hmStacks.immich: `machineLearning.enable` cannot be false when `mlOnly` is true.";
      }
    ];

    hmStacks.${stack}.settings = mkIf (!cfg.mlOnly) (import ./settings-config.nix {
      inherit lib stackCommon;
      localMlEnabled = cfg.machineLearning.enable;
    });

    virtualisation.quadlet = {
      pods = mkIf (!cfg.mlOnly) {
        ${stack} = {
          serviceConfig.ExecStartPre = getExe provisionConfigScript;

          podConfig = {
            userns = "keep-id";

            # Mounted at pod level so immich-db and immich-main share one secret volume without duplicating stack-secrets
            volumes = [
              "${cfg.dbPassword}:/run/secrets/db_password:ro"
            ];
          };
        };
      };

      containers = mkMerge [
        (mkIf (!cfg.mlOnly) {
          ${stackMain} = {
            meta =
              stackMeta
              // {
                alertTier = mkDefault 5;
                port = mkDefault "2283";
                subdomain = mkDefault "photos";
                healthPath = mkDefault "/api/server/ping";
                healthConditions = mkDefault [
                  "[STATUS] == 200"
                  "[BODY].res == pong"
                ];
              };

            unitConfig = {
              Requires = [
                "${stackRedis}.service"
                "${stackDb}.service"
              ];
              After = [
                "${stackRedis}.service"
                "${stackDb}.service"
              ];
            };

            containerConfig = {
              image = "ghcr.io/immich-app/immich-server:${cfg.imageVersion}";
              pod = "${stack}.pod";

              user = "1000:100";

              # Dockerfile HEALTHCHECK "immich-healthcheck"
              # healthStartupCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
              healthStartupRetries = 30;
              healthCmd = "immich-healthcheck";

              volumes = [
                "${mediaDir}/upload:/usr/src/app/upload:rw"
                # Mount tmpfs-rendered config (0600, contains OIDC/SMTP secrets) directly so secrets never hit persistent disk
                "${runtimeConfigDir}:/usr/src/app/config:ro"
              ];

              environments = {
                DB_HOSTNAME = stackDb;
                DB_USERNAME = "${dbUser}";
                DB_DATABASE_NAME = stack;
                REDIS_HOSTNAME = stackRedis;
                NODE_ENV = "production";
                DB_PASSWORD_FILE = "/run/secrets/db_password";
                IMMICH_CONFIG_FILE = "/usr/src/app/config/config.json";
                IMMICH_NOTIFICATION_SMTP_ENABLED = mkIf (stackCommon.smtp.host != null) "true";
              };
            };
          };

          ${stackRedis} = {
            meta = {
              parent = stack;
              displayName = "${stackMeta.displayName} Redis";
              description = "In-memory cache for ${stackMeta.displayName}";
            };

            containerConfig = {
              image = "docker.io/valkey/valkey:${cfg.imageVersionRedisValkey}";
              pod = "${stack}.pod";

              healthCmd = "valkey-cli ping || exit 1";
              healthInterval = "20s";

              # Save RDB at most once/hour (>=100 changes) and silence routine BullMQ snapshot logs
              exec = "valkey-server --bind 127.0.0.1 --save 3600 100 --appendonly no --loglevel warning";

              volumes = [
                "${dataDir}/redis:/data:rw,U"
              ];
            };
          };

          ${stackDb} = {
            backup-ext.type = "postgres";

            meta = {
              parent = stack;
              displayName = "${stackMeta.displayName} Database";
              description = "PostgreSQL database for ${stackMeta.displayName}";
            };

            containerConfig = {
              image = "ghcr.io/immich-app/postgres:${cfg.imageVersionDb}";
              pod = "${stack}.pod";

              # Dockerfile HEALTHCHECK "/usr/local/bin/healthcheck.sh"
              healthCmd = "pg_isready -d ${stack} -U ${dbUser}";
              healthInterval = "20s";

              volumes = [
                "${dataDir}/db:/var/lib/postgresql:rw,U"
              ];

              environments = {
                POSTGRES_DB = stack;
                POSTGRES_USER = "${dbUser}";
                POSTGRES_PASSWORD_FILE = "/run/secrets/db_password";
              };
            };
          };
        })

        (mkIf (cfg.mlOnly || cfg.machineLearning.enable) {
          ${stackML} = {
            meta =
              if cfg.mlOnly
              then {
                displayName = "${stackMeta.displayName} Machine Learning";
                inherit (stackMeta) group;
                icon = stack;
                description = "Machine learning engine for ${stackMeta.displayName}";
                port = mkDefault "3003";
                subdomain = mkDefault "immich-ml";
                healthPath = mkDefault "/ping";
                healthConditions = mkDefault [
                  "[STATUS] == 200"
                  "[BODY] == pong"
                ];
                # Remote ML has no built-in authentication — keep off public edge ingress discovery
                edge.enable = mkDefault false;
              }
              else {
                parent = stack;
                displayName = "${stackMeta.displayName} Machine Learning";
                description = "Machine learning engine for ${stackMeta.displayName}";
              };

            homepage-ext = mkIf cfg.mlOnly {
              hideVisitURL = mkDefault true;
            };

            containerConfig = {
              image = "ghcr.io/immich-app/immich-machine-learning:${cfg.imageVersion}${optionalString (cfg.machineLearning.backend != "cpu") "-${cfg.machineLearning.backend}"}";
              pod = mkIf (!cfg.mlOnly) "${stack}.pod";

              # Dockerfile HEALTHCHECK "python3 healthcheck.py"
              healthCmd = "python3 healthcheck.py";
              # Allow extra startup headroom for GPU/OpenVINO runtime initialization
              healthStartupRetries = 24;

              devices = mkIf (cfg.machineLearning.devices != []) cfg.machineLearning.devices;
              # Preserve host supplementary groups (e.g., render/video) for rootless GPU device access
              addGroups = mkIf (cfg.machineLearning.devices != []) ["keep-groups"];

              volumes = [
                "${dataDir}/model-cache:/cache:rw"
                # "tmpfs:/run"
                # "tmpfs:/tmp"
              ];

              environments =
                {
                  # FIXME(immich): machine-learning GUNICORN run time socket permissions
                  # Point the runtime directory to a writable path
                  XDG_RUNTIME_DIR = "/tmp";
                  # Set the Gunicorn control socket explicitly to the writable path
                  GUNICORN_CMD_ARGS = "--control-socket /tmp/gunicorn.ctl";
                  MPLCONFIGDIR = "/cache/matplotlib";
                }
                // cfg.machineLearning.extraEnv;
            };
          };
        })
      ];
    };
  };
}
