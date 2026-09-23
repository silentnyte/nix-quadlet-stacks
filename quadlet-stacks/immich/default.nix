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
  stackMetadata = {
    displayName = "Immich";
    group = "Web Apps";
    description = "Manages, organizes, and backs up photos";
  };

  cfg = config.hmStacks.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  mediaDir = "${stackCommon.stacksMediaDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  json = pkgs.formats.json {};
  utils = pkgs.callPackage ../../lib/utils.nix {inherit config;};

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
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    imageVersionDb = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy for database.";
    };

    imageVersionRedisValkey = mkOption {
      type = types.str;
      default = stackCommon.imageVersionRedisValkey;
      description = "The specific container image tag/version to deploy for redis.";
    };

    port = mkOption {
      type = types.str;
      default = "2283";
      description = "The internal container port exposed to the reverse proxy or network.";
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
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to JSON and provided to the container.

        <https://docs.immich.app/install/config-file>
      '';
    };

    settingsFile = mkOption {
      type = types.path;
      internal = true;
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack} = {
      settings = import ./settings-config.nix stackCommon;
      settingsFile = runtimeConfigPath;
    };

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
          inherit stackMetadata;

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
            # user = "1000:100";

            volumes = [
              "${mediaDir}/upload:/usr/src/app/upload:rw"
              "${configDir}:/usr/src/app/config:rw"
            ];

            environments = {
              DB_HOSTNAME = stackDb;
              DB_USERNAME = "${stack}_db_user";
              DB_DATABASE_NAME = stack;
              REDIS_HOSTNAME = stackRedis;
              NODE_ENV = "production";
              DB_PASSWORD_FILE = "/run/secrets/db_password";
              IMMICH_CONFIG_FILE = "/usr/src/app/config/config.json";
              IMMICH_NOTIFICATION_SMTP_ENABLED = mkIf (stackCommon.smtp.host != null) "true";
            };
          };

          traefik-ext = {
            enable = true;
            subdomain = "photos";
            inherit (cfg) port;
            internalHost = stack;
          };

          homepage-ext = {
            enable = true;
            icon = "immich.png";
          };

          gatus-ext = {
            enable = true;
            # FIXME(gatus-ext): Incorrectly inheriting traefik-ext.internalUrl for a pod
            baseUrl = "http://${stack}:${cfg.port}";
            endpoint = "/api/server/ping";
            conditions = [
              "[STATUS] == 200"
              "[BODY].res == pong"
            ];
          };
        };

        ${stackRedis} = {
          containerConfig = {
            image = "docker.io/valkey/valkey:${cfg.imageVersionRedisValkey}";
            pod = "${stack}.pod";
            exec = "valkey-server --bind 127.0.0.1";
            volumes = [
              "${dataDir}/redis:/data:rw"
            ];
          };
        };

        ${stackDb} = {
          containerConfig = {
            image = "ghcr.io/immich-app/postgres:${cfg.imageVersionDb}";
            pod = "${stack}.pod";

            volumes = [
              "${dataDir}/db:/var/lib/postgresql:rw"
            ];

            environments = {
              POSTGRES_DB = stack;
              POSTGRES_USER = "${stack}_db_user";
              POSTGRES_PASSWORD_FILE = "/run/secrets/db_password";
            };
          };
        };

        ${stackML} = {
          containerConfig = {
            image = "ghcr.io/immich-app/immich-machine-learning:${cfg.imageVersion}";
            pod = "${stack}.pod";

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
