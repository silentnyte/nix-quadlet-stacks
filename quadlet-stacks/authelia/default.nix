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
  stackMetadata = {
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
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    imageVersionRedisValkey = mkOption {
      type = types.str;
      default = stackCommon.imageVersionRedisValkey;
      description = "The specific container image tag/version to deploy for redis.";
    };

    port = mkOption {
      type = types.str;
      default = "9091";
      description = "The internal container port exposed to the reverse proxy or network.";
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
        Structured configuration settings for ${stackMetadata.displayName}.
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
    hmStacks.common.authUrl = mkDefault appCfg.traefik-ext.url;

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
            address = "${appCfg.traefik-ext.internalUrl}/api/authz/forward-auth?authelia_url=${appCfg.traefik-ext.url}/";
            trustForwardHeader = true;
            authResponseHeaders = [
              "Remote-User"
              "Remote-Groups"
              "Remote-Email"
              "Remote-Name"
            ];
            # FIXME(authelia): authelia.forwardAuth.max setting breaks traefik
            # maxBodySize = mkDefault 10485760;
            # maxResponseBodySize = mkDefault 10485760;
          };

          # forwardAuth middleware for headless clients like Subsonic
          authelia-basic.forwardAuth = {
            address = "${appCfg.traefik-ext.internalUrl}/api/authz/forward-auth?auth=basic";
            trustForwardHeader = true;
            authResponseHeaders = ["Remote-User"];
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
          inherit stackMetadata;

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
            # user = "1000:100";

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

          traefik-ext = {
            enable = true;
            subdomain = "auth";
            inherit (cfg) port;
            internalHost = stack;
          };

          homepage-ext = {
            enable = true;
            icon = "authelia.png";
          };

          gatus-ext = {
            enable = true;
            endpoint = "/api/health";
            conditions = [
              "[STATUS] == 200"
              "[BODY].status == OK"
            ];
          };
        };

        ${stackRedis} = mkIf (cfg.sessionProvider == "redis") {
          containerConfig = {
            image = "docker.io/valkey/valkey:${cfg.imageVersionRedisValkey}";
            pod = "${stack}.pod";
            exec = "valkey-server --bind 127.0.0.1";
          };
        };
      };
    };
  };
}
