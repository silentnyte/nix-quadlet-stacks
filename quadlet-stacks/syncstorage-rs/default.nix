# Stack docs: <https://mozilla-services.github.io/syncstorage-rs/>
#
# ### Enable Sync in Firefox (Desktop):
# - Go to `about:config` in Firefox
# - Find `identity.sync.tokenserver.uri`
# - Set the value to `<appCfg.meta.externalUrl>/1.0/sync/1.5` (e.g., `https://fxsync.example.com/1.0/sync/1.5`)
# - Restart Firefox
# - Go to `about:preferences#sync` and sign in to your Mozilla account
#
# ### Enable Sync in Firefox (Android):
# - Go to **Settings -> About Firefox** and tap the Firefox logo 5 times to enable the debug menu
# - Go back to **Settings -> Sync Debug -> Custom Sync server**
# - Set the value to `<appCfg.meta.externalUrl>/1.0/sync/1.5` (e.g., `https://fxsync.example.com/1.0/sync/1.5`)
# - Force-stop and reopen Firefox, then sign into Mozilla account (or pair via QR code)
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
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

    extraEnv = mkOption {
      type = types.attrsOf types.str;
      default = {};
      description = "Extra environment variables passed to the container.";
    };

    settings = mkSettingsOption {
      format = toml;
      fileName = "local.toml";
      default = null;
      description = ''
        Optional structured TOML configuration settings for syncstorage-rs.
        If provided, the file will be serialized and copied to configDir via `stack-files`. Override with a custom path to supply an external file.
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

          stack-files = mkIf (cfg.settings != null) [
            "${cfg.settings}:${configDir}/local.toml"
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

            volumes = mkIf (cfg.settings != null) [
              "${configDir}:/app/config:ro"
            ];

            environments =
              {
                SYNC_HOST = "0.0.0.0";
                SYNC_PORT = appCfg.meta.port;
                SYNC_TOKENSERVER__ENABLED = "true";
                SYNC_TOKENSERVER__RUN_MIGRATIONS = "true";
                SYNC_TOKENSERVER__FXA_EMAIL_DOMAIN = "api.accounts.firefox.com";
                SYNC_TOKENSERVER__FXA_OAUTH_SERVER_URL = "https://oauth.accounts.firefox.com";
                SYNC_TOKENSERVER__INIT_NODE_URL = appCfg.meta.externalUrl;
                SYNC_HUMAN_LOGS = "false";
                RUST_LOG = "warn";
              }
              // cfg.extraEnv;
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
