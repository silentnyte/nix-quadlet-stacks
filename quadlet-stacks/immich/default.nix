# Stack docs: <https://immich.app/docs/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  hmUser,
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
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  json = pkgs.formats.json {};
  utils = pkgs.callPackage ../../lib {inherit config;};

  # Runtime path where the templated config.json will be written by ExecStartPre
  runtimeConfigDir = "/run/user/${toString hmUser.uid}/${stack}";
  runtimeConfigPath = "${runtimeConfigDir}/config.json";

  # Build the complete config.json with gomplate template for the clientSecret
  # cfg.settings contains the fully merged configuration, including the oauth block added below
  configTemplateFile = json.generate "immich-config-template.json" cfg.settings;
  provisionConfigScript = utils.mkGomplateScript {
    name = "immich-config";
    templateFile = configTemplateFile;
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
      default = "v3.3.5";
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
      type = types.path;
      example = config.sops.secrets."${stack}/db_password".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    settings = mkOption {
      inherit (json) type;
      default = {};
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are serialized to JSON and provided to the container.

        <https://docs.immich.app/install/config-file>
      '';
    };

    settingsFile = mkOption {
      type = types.path;
      readOnly = true;
      internal = true;
      default = runtimeConfigPath;
      description = "Runtime path to the templated Immich configuration file.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settings = import ./settings-config.nix {inherit stackCommon;};

    virtualisation.quadlet = {
      pods.${stack} = {
        serviceConfig.ExecStartPre = getExe provisionConfigScript;

        podConfig = {
          userns = "keep-id";

          volumes = [
            "${cfg.dbPassword}:/run/secrets/db_password:ro"
          ];
        };
      };

      containers = {
        ${stackMain} = {
          meta =
            stackMeta
            // {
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

          stack-files = [
            "${cfg.settingsFile}:${configDir}/config.json"
          ];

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
              "${configDir}:/usr/src/app/config:rw"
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

            exec = "valkey-server --bind 127.0.0.1";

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

        ${stackML} = {
          meta = {
            parent = stack;
            displayName = "${stackMeta.displayName} Machine Learning";
            description = "Machine learning engine for ${stackMeta.displayName}";
          };

          containerConfig = {
            image = "ghcr.io/immich-app/immich-machine-learning:${cfg.imageVersion}";
            pod = "${stack}.pod";

            # Dockerfile HEALTHCHECK "python3 healthcheck.py"
            healthCmd = "python3 healthcheck.py";

            volumes = [
              "${dataDir}/model-cache:/cache:rw"
              # "tmpfs:/run"
              # "tmpfs:/tmp"
            ];

            environments = {
              # FIXME(immich): machine-learning GUNICORN run time socket permissions
              # Point the runtime directory to a writable path
              XDG_RUNTIME_DIR = "/tmp";
              # Set the Gunicorn control socket explicitly to the writable path
              GUNICORN_CMD_ARGS = "--control-socket /tmp/gunicorn.ctl";
              MPLCONFIGDIR = "/cache/matplotlib";
            };
          };
        };
      };
    };
  };
}
