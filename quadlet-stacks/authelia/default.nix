# Stack docs: <https://www.authelia.com/integration/prologue/get-started/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "authelia";
  stackMain = "${stack}-main";
  stackRedis = "${stack}-redis";
  stackMeta = {
    displayName = "Authelia";
    group = "Security";
    description = "Provides Single Sign-On and user authentication";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/authelia/authelia
    imageVersion = mkOption {
      type = types.str;
      default = "4.39.28";
      description = "The specific container image tag/version to deploy.";
    };

    imageVersionRedisValkey = mkOption {
      type = types.str;
      default = stackCommon.imageVersionRedisValkey;
      description = "The specific container image tag/version to deploy for redis.";
    };

    jwtSecret = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/jwt_secret".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    sessionSecret = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/session_secret".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    encryptionKey = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/encryption_key".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    sessionProvider = mkOption {
      type = types.enum ["memory" "redis"];
      default = "memory";
      description = "Session provider for Authelia (memory or redis)";
    };

    settings = mkOption {
      inherit (yaml) type;
      default = {};
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are merged and provided to the container via `settingsFile`.

        <https://github.com/authelia/authelia/blob/master/config.template.yml>
      '';
    };

    settingsFile = mkOption {
      type = types.path;
      description = "Generated configuration YAML file mounted into Authelia.";
      default = yaml.generate "configuration.yml" cfg.settings;
    };
  };

  config = mkIf cfg.enable {
    hmStacks.common.authUrl = mkDefault appCfg.meta.externalUrl;

    assertions = [
      {
        assertion = config.hmStacks.lldap.enable;
        message = "Authelia requires the `lldap` stack to be enabled";
      }
    ];

    hmStacks.${stack}.settings = mkDefault (
      import ./settings-config.nix
      lib
      cfg
      appCfg
      config.hmStacks.lldap
      config.hmStacks.traefik
      stackCommon
    );

    # Register the authelia middlewares in the Traefik dynamic config.
    hmStacks.traefik.dynamicConfig = mkIf config.hmStacks.traefik.enable (
      mkDefault {
        http.middlewares = {
          # default forwardAuth middleware
          authelia.forwardAuth = {
            address = "${appCfg.meta.internalUrl}/api/authz/forward-auth?authelia_url=${appCfg.meta.externalUrl}/";
            trustForwardHeader = true;
            authResponseHeaders = [
              "Remote-User"
              "Remote-Groups"
              "Remote-Email"
              "Remote-Name"
            ];
            # FIXME(authelia): authelia.forwardAuth.max setting breaks traefik
            # maxBodySize = mkDefault 10485760;
            maxResponseBodySize = mkDefault 8192;
          };

          # forwardAuth middleware for headless clients like Subsonic
          authelia-basic.forwardAuth = {
            address = "${appCfg.meta.internalUrl}/api/authz/forward-auth?auth=basic";
            trustForwardHeader = true;
            authResponseHeaders = ["Remote-User"];
            maxResponseBodySize = mkDefault 8192;
          };
        };
      }
    );

    hmStacks.crowdsec.acquis = mkIf config.hmStacks.crowdsec.acquis.enable {
      settingsAcquisFile.authelia = {
        source = "docker";
        container_name = [stackMain];
        labels = {
          type = "authelia";
        };
      };

      collections = ["LePresidente/authelia"];
    };

    virtualisation.quadlet = {
      pods.${stack} = {
        unitConfig = {
          Requires = ["lldap.service"];
          After = ["lldap.service"];
        };

        podConfig = {
          userns = "keep-id";

          volumes = [
            "${dataDir}:/data:rw"
          ];
        };
      };

      containers = {
        ${stackMain} = {
          backup-ext = {
            type = "sqlite";
            paths = ["${dataDir}/db.sqlite3"];
          };

          meta =
            stackMeta
            // {
              port = mkDefault "9091";
              subdomain = mkDefault "auth";
              healthPath = mkDefault "/api/health";
              healthConditions = mkDefault [
                "[STATUS] == 200"
                "[BODY].status == OK"
              ];
            };

          unitConfig = mkIf (cfg.sessionProvider == "redis") {
            Requires = ["${stackRedis}.service"];
            After = ["${stackRedis}.service"];
          };

          stack-secrets =
            {
              "jwt_secret" = {source = cfg.jwtSecret;};
              "session_secret" = {source = cfg.sessionSecret;};
              "encryption_key" = {source = cfg.encryptionKey;};
            }
            // optionalAttrs config.hmStacks.lldap.enable {
              "ldap_password" = {source = config.hmStacks.lldap.adminPassword;};
            }
            // optionalAttrs (stackCommon.smtp.username != null) {
              "smtp_username" = {
                source = stackCommon.smtp.username;
                type = "env";
                target = "AUTHELIA_NOTIFIER_SMTP_USERNAME";
              };
            }
            // optionalAttrs (stackCommon.smtp.password != null) {
              "smtp_password" = {source = stackCommon.smtp.password;};
            }
            // optionalAttrs (stackCommon.smtp.fromAddress != null) {
              "smtp_from" = {
                source = stackCommon.smtp.fromAddress;
                type = "env";
                target = "AUTHELIA_NOTIFIER_SMTP_SENDER";
              };
            };

          stack-files = [
            "${cfg.settingsFile}:${configDir}/configuration.yml"
          ];

          containerConfig = {
            image = "ghcr.io/authelia/authelia:${cfg.imageVersion}";
            pod = "${stack}.pod";

            user = "1000:100";

            # TODO(healthStartupCmd): not able to set to healthCmd. healthStartupCmd timer is never created or started.
            # Dockerfile HEALTHCHECK "/app/healthcheck.sh"
            healthStartupCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
            healthCmd = "/app/healthcheck.sh";

            volumes = [
              "${configDir}:/config:rw"
            ];

            environments = {
              AUTHELIA_IDENTITY_VALIDATION_RESET_PASSWORD_JWT_SECRET_FILE = "/run/secrets/jwt_secret";
              AUTHELIA_SESSION_SECRET_FILE = "/run/secrets/session_secret";
              AUTHELIA_STORAGE_ENCRYPTION_KEY_FILE = "/run/secrets/encryption_key";
              AUTHELIA_AUTHENTICATION_BACKEND_LDAP_PASSWORD_FILE = mkIf config.hmStacks.lldap.enable "/run/secrets/ldap_password";
              AUTHELIA_NOTIFIER_SMTP_PASSWORD_FILE = mkIf (stackCommon.smtp.password != null) "/run/secrets/smtp_password";
            };
          };
        };

        ${stackRedis} = mkIf (cfg.sessionProvider == "redis") {
          meta = {
            parent = stack;
            displayName = "${stackMeta.displayName} Redis";
            description = "In-memory session storage for ${stackMeta.displayName}";
          };

          containerConfig = {
            image = "docker.io/valkey/valkey:${cfg.imageVersionRedisValkey}";
            pod = "${stack}.pod";

            healthCmd = "valkey-cli ping || exit 1";
            healthInterval = "20s";

            exec = "valkey-server --bind 127.0.0.1";
          };
        };
      };
    };
  };
}
