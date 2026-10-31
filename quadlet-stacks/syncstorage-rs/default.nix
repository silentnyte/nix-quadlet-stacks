# Stack docs: <https://mozilla-services.github.io/syncstorage-rs/>
#
# ### Enable Sync in Firefox:
# - Go to about:config in Firefox
# - Find the identity.sync.tokenserver.uri configuration
# - Change the value to https://<appCfg.meta.externalUrl>/1.0/sync/1.5
# - Restart Firefox
# - Go to about:preferences#sync
# - Create Mozilla account and login
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "syncstorage-rs";
  stackMain = "${stack}-main";
  stackDb = "${stack}-db";
  dbUser = "${stack}_db_user";

  stackMeta = {
    displayName = "Firefox Sync";
    group = "Services";
    description = "Mozilla Firefox Syncstorage & Tokenserver (syncstorage-rs)";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  toml = pkgs.formats.toml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/mozilla-services/syncstorage-rs/syncserver-postgres
    imageVersion = mkOption {
      type = types.str;
      default = "0.24.0";
      description = "The specific container image tag/version to deploy.";
    };

    imageVersionPostgres = mkOption {
      type = types.str;
      default = stackCommon.imageVersionPostgres;
      description = "The PostgreSQL container image tag/version.";
    };

    masterSecret = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/master_secret".path;
      description = "Path to the sops-managed secret file containing the master secret used for cryptographic operations.";
    };

    databaseUrl = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/database_url".path;
      description = ''
        Path to the sops-managed secret (or sops template) containing the database connection URL
        (e.g., postgres://${dbUser}:<password>@127.0.0.1:5432/${stack}).
      '';
    };

    tokenserverDatabaseUrl = mkOption {
      type = types.path;
      default = cfg.databaseUrl;
      example = config.sops.secrets."${stack}/tokenserver_database_url".path;
      description = ''
        Path to the sops-managed secret file containing the tokenserver database URL.
        Defaults to databaseUrl.
      '';
    };

    dbPassword = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/db_password".path;
      description = "Path to the sops-managed secret file containing the database password for the built-in PostgreSQL container.";
    };

    fxaEmailDomain = mkOption {
      type = types.str;
      default = "api.accounts.firefox.com";
      description = "The Firefox Accounts email domain for token validation.";
    };

    fxaOAuthServerUrl = mkOption {
      type = types.str;
      default = "https://oauth.accounts.firefox.com";
      description = "The Firefox Accounts OAuth server URL.";
    };

    initNodeUrl = mkOption {
      type = types.str;
      default = appCfg.meta.externalUrl;
      description = "The public storage node URL where clients will access the sync server.";
    };

    humanLogs = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to emit human-readable logs instead of JSON.";
    };

    logLevel = mkOption {
      type = types.str;
      default = "warn";
      description = "Rust log level (e.g., info, debug, warn).";
    };

    settingsFile = mkOption {
      type = types.nullOr toml.type;
      default = null;
      apply = s:
        if (s != null && isAttrs s)
        then (toml.generate "local.toml" s)
        else s;
      description = ''
        Optional structured TOML configuration settings for syncstorage-rs.
        If provided, the file will be generated and copied to configDir via stack-files.
      '';
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet = {
      pods.${stack} = {
        podConfig = {
          userns = "keep-id";
        };
      };

      containers = {
        ${stackMain} = {
          meta =
            stackMeta
            // {
              port = mkDefault "8000";
              subdomain = mkDefault "fxsync";
              icon = mkDefault "firefox";
              healthPath = mkDefault "/__heartbeat__";
            };

          unitConfig = {
            Requires = ["${stackDb}.service"];
            After = ["${stackDb}.service"];
          };

          stack-files = mkIf (cfg.settingsFile != null) [
            "${cfg.settingsFile}:${configDir}/local.toml"
          ];

          stack-secrets = {
            "master_secret" = {
              source = cfg.masterSecret;
              type = "env";
              target = "SYNC_MASTER_SECRET";
            };
            "database_url" = {
              source = cfg.databaseUrl;
              type = "env";
              target = "SYNC_SYNCSTORAGE__DATABASE_URL";
            };
            "tokenserver_database_url" = {
              source = cfg.tokenserverDatabaseUrl;
              type = "env";
              target = "SYNC_TOKENSERVER__DATABASE_URL";
            };
          };

          containerConfig = {
            image = "ghcr.io/mozilla-services/syncstorage-rs/syncserver-postgres:${cfg.imageVersion}";

            pod = "${stack}.pod";

            user = "1000:100";

            healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

            volumes = mkIf (cfg.settingsFile != null) [
              "${configDir}:/app/config:ro"
            ];

            environments = {
              SYNC_HOST = "0.0.0.0";
              SYNC_PORT = appCfg.meta.port;
              SYNC_TOKENSERVER__ENABLED = "true";
              SYNC_TOKENSERVER__RUN_MIGRATIONS = "true";
              SYNC_TOKENSERVER__FXA_EMAIL_DOMAIN = cfg.fxaEmailDomain;
              SYNC_TOKENSERVER__FXA_OAUTH_SERVER_URL = cfg.fxaOAuthServerUrl;
              SYNC_TOKENSERVER__INIT_NODE_URL = cfg.initNodeUrl;
              SYNC_HUMAN_LOGS = boolToString cfg.humanLogs;
              RUST_LOG = cfg.logLevel;
            };
          };
        };

        ${stackDb} = {
          # Client-replicated: all connected Firefox browsers maintain local copy and re-sync
          # backup-ext.type = "postgres";

          meta = {
            parent = stack;
            displayName = "${stackMeta.displayName} Database";
            description = "PostgreSQL database for ${stackMeta.displayName}";
          };

          containerConfig = {
            image = "docker.io/postgres:${cfg.imageVersionPostgres}";
            pod = "${stack}.pod";

            healthCmd = "pg_isready -d ${stack} -U ${dbUser}";
            healthInterval = "20s";

            volumes = [
              "${dataDir}/db:/var/lib/postgresql:rw,U"
            ];

            environments =
              {
                POSTGRES_DB = stack;
                POSTGRES_USER = dbUser;
              }
              // optionalAttrs (cfg.dbPassword != null) {
                POSTGRES_PASSWORD_FILE = "/run/secrets/db_password";
              };
          };

          stack-secrets = mkIf (cfg.dbPassword != null) {
            "db_password" = {source = cfg.dbPassword;};
          };
        };
      };
    };
  };
}
