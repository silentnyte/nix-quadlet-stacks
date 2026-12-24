# Stack docs: <https://github.com/dani-garcia/vaultwarden#features>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "vaultwarden";
  stackMeta = {
    displayName = "Vaultwarden";
    group = "Security";
    description = "Manages and secures user passwords";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/dani-garcia/vaultwarden
    imageVersion = mkOption {
      type = types.str;
      default = "1.38.0";
      description = "The specific container image tag/version to deploy.";
    };

    adminToken = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/admin_token".path;
      description = "Path to the admin token secret file (ADMIN_TOKEN_FILE).";
    };
  };

  imports = [./oidc.nix];

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      backup-ext = {
        type = "sqlite";
        paths = ["${dataDir}/db.sqlite3"];
      };

      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          port = mkDefault "80";
          subdomain = mkDefault "vault";
          healthPath = mkDefault "/alive";
        };

      stack-secrets =
        {
          "admin_token" = {source = cfg.adminToken;};
        }
        // optionalAttrs (stackCommon.smtp.username != null) {
          "smtp_username" = {
            source = stackCommon.smtp.username;
            type = "env";
            target = "SMTP_USERNAME";
          };
        }
        // optionalAttrs (stackCommon.smtp.password != null) {
          "smtp_password" = {
            source = stackCommon.smtp.password;
            type = "env";
            target = "SMTP_PASSWORD";
          };
        }
        // optionalAttrs (stackCommon.smtp.fromAddress != null) {
          "smtp_from" = {
            source = stackCommon.smtp.fromAddress;
            type = "env";
            target = "SMTP_FROM";
          };
        };

      containerConfig = {
        image = "ghcr.io/dani-garcia/vaultwarden:${cfg.imageVersion}";

        # Dockerfile HEALTHCHECK "/healthcheck.sh"
        # healthStartupCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*'S -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
        healthCmd = "/healthcheck.sh";

        volumes = [
          "${dataDir}:/data:rw"
        ];

        # <https://github.com/dani-garcia/vaultwarden/blob/main/.env.template>
        environments =
          {
            DOMAIN = appCfg.meta.externalUrl;
            ADMIN_TOKEN_FILE = "/run/secrets/admin_token";
            # ADMIN_SESSION_LIFETIME = 30;
            SIGNUPS_ALLOWED = "false";
            INVITATIONS_ALLOWED = "false";
          }
          // optionalAttrs (stackCommon.smtp.host != null) {
            SMTP_HOST = stackCommon.smtp.host;
          }
          // optionalAttrs (stackCommon.smtp.port != null) {
            SMTP_PORT = toString stackCommon.smtp.port;
          }
          // optionalAttrs (stackCommon.smtp.fromName != null) {
            SMTP_FROM_NAME = toString stackCommon.smtp.fromName;
          };
      };
    };
  };
}
