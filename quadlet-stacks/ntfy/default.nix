# Stack docs: <https://docs.ntfy.sh/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "ntfy";
  stackMeta = {
    displayName = "Ntfy";
    group = "Observability";
    description = "Sends push notifications to mobile and web";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/binwiederhier/ntfy
    imageVersion = mkOption {
      type = types.str;
      default = "v2.37.0";
      description = "The specific container image tag/version to deploy.";
    };

    ntfyAlertToken = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/ntfy_alert_token".path;
      description = "Path to the ntfy alert token secret file (NTFY_ALERT_TOKEN).";
    };

    ntfyAuthTokens = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/ntfy_auth_tokens".path;
      description = "Path to the ntfy auth tokens secret file (NTFY_AUTH_TOKENS).";
    };

    ntfyAuthUsers = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/ntfy_auth_users".path;
      description = "Path to the ntfy auth users secret file (NTFY_AUTH_USERS).";
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "server.yml";
      default = {};
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        The final configuration file will be templated with `gomplate`, so secrets can be read from files or environment variables.
        - <https://docs.ntfy.sh/config/#config-options>
        - <https://docs.ntfy.sh/config/#configuring-the-ntfy-server>
        - <https://github.com/binwiederhier/ntfy/blob/main/server/server.yml>
      '';
      example = {
        enable-login = true;
        auth-default-access = "deny-all";
        web-push-private-key = "{{ file.Read `/run/secrets/web_push_private_key` }}";
      };
    };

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
    hmStacks.common.ntfyUrl = mkDefault appCfg.meta.internalUrl;

    virtualisation.quadlet.containers.${stack} = {
      # Ephemeral cache and tokens provisioned declaratively via stack-secrets
      # backup-ext = {
      #   type = "sqlite";
      #   paths = ["${dataDir}/auth.db"];
      # };

      meta =
        stackMeta
        // {
          port = mkDefault "80";
          metricsPort = mkDefault "80";
          healthPath = mkDefault "/v1/health";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY].healthy == true"
          ];
        };

      stack-secrets = {
        "ntfy_auth_tokens" = {
          source = cfg.ntfyAuthTokens;
          type = "env";
          target = "NTFY_AUTH_TOKENS";
        };
        "ntfy_auth_users" = {
          source = cfg.ntfyAuthUsers;
          type = "env";
          target = "NTFY_AUTH_USERS";
        };
      };

      stack-files =
        optional (!(cfg.settings.__empty or false)) "${cfg.settings}:${configDir}/server.yml";

      containerConfig = {
        image = "docker.io/binwiederhier/ntfy:${cfg.imageVersion}";

        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        exec = "serve";

        volumes =
          [
            "${dataDir}:/var/lib/ntfy:rw"
          ]
          ++ optional (!(cfg.settings.__empty or false)) "${configDir}:/etc/ntfy:rw";

        environments = {
          NTFY_BASE_URL = appCfg.meta.externalUrl;
          NTFY_BEHIND_PROXY = "true";
          NTFY_AUTH_FILE = "/var/lib/ntfy/auth.db";
          NTFY_AUTH_DEFAULT_ACCESS = "deny-all";
          NTFY_ENABLE_LOGIN = "true";
          NTFY_ATTACHMENT_CACHE_DIR = "/var/lib/ntfy/attachments";
          NTFY_REQUIRE_LOGIN = "true";
          NTFY_CACHE_FILE = "/var/lib/ntfy/cache.db";
          # NTFY_UPSTREAM_BASE_URL = "https://ntfy.sh";
          # NTFY_AUTH_USERS is set via stack-secrets (NTFY_AUTH_USERS)
          # Required for UnifiedPush "*:up*:write-only"
          NTFY_AUTH_ACCESS = "*:up*:write-only,alert-user:alerts*:write-only";
          # NTFY_AUTH_TOKENS is set via stack-secrets (NTFY_AUTH_TOKENS)
          # NTFY_MESSAGE_SIZE_LIMIT = "65536"; # Increase from 4KB to 64KB for log alerts
          NTFY_ENABLE_METRICS = boolToString appCfg.alloy-ext.metricsEnabled;
          NTFY_LOG_LEVEL = "warn";
        };
      };

      # ntfy cannot deliver alerts about itself being down; fall back to email when SMTP is configured
      gatus-ext.alerts = mkIf (stackCommon.smtp.host != null && stackCommon.smtp.password != null) (mkDefault [
        {
          type = "email";
        }
      ]);
    };
  };
}
