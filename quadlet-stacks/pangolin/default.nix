# Stack docs: <https://docs.pangolin.net/>
#
# ### Initial Setup
# To complete initial setup, navigate to: <https://pangolin.example.com/auth/initial-setup>
#
# **Advanced Configuration Reference**: <https://docs.pangolin.net/self-host/advanced/config-file>
#
# ### OIDC Configuration
# Configure the OIDC Identity Provider in the Pangolin Admin UI Dashboard
# #### Server Admin -> Identity Providers -> OAuth2/OIDC
#
# - **Client ID**: `<stack-name>` (e.g. `pangolin`)
# - **Client Secret**: Raw secret value from your sops secret file
# - **Authorization URL**: `https://auth.<domain>/api/oidc/authorization`
# - **Token URL**: `https://auth.<domain>/api/oidc/token`
# - **Scopes**: `openid profile email groups`
#
# #### Auto Provision Settings > Organization Policy > Raw Expression
#   ```text
#   [contains(groups || `[]`, 'pangolin_admin') && ['Admin'] || contains(groups || `[]`, 'pangolin_users') && ['Member'] || ['Member']][]
#   ```
#
#
# ### Suggested App Routing Through Pangolin
#
# #### Truly Public Resources (No Pangolin Auth)
# - **Authelia**: Required if you have enabled OIDC for Pangolin
# - **ntfy**: Ensure you configure auth tokens/passwords for topics
# - **immich**: Required to allow remote background synchronization for mobile clients
#
# #### Pangolin-Protected Resources (Pangolin SSO / 2FA Gate)
# - Any web application accessed primarily through a desktop/mobile browser
{
  config,
  lib,
  pkgs,
  stackCommon,
  systemInfo,
  ...
}:
with lib; let
  stack = "pangolin";
  stackMain = "${stack}-main";
  stackGerbil = "${stack}-gerbil";
  stackDb = "${stack}-db";
  stackMeta = {
    displayName = "Pangolin";
    group = "Networking";
    description = "Secure identity-based remote access powered by WireGuard";
  };

  dbUser = "${stack}_db_user";

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/fosrl/pangolin
    imageVersion = mkOption {
      type = types.str;
      default = "postgresql-1.24.0";
      description = "The specific container image tag/version to deploy.";
    };

    imageVersionPostgres = mkOption {
      type = types.str;
      default = stackCommon.imageVersionPostgres;
      description = "The specific container image tag/version to deploy for database.";
    };

    # renovate: datasource=docker depName=docker.io/fosrl/gerbil
    imageVersionGerbil = mkOption {
      type = types.str;
      default = "1.5.2";
      description = "The specific container image tag/version to deploy for gerbil.";
    };

    dbPassword = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/db_password".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    serverSecret = mkOption {
      type = types.str;
      example = config.sops.secrets."${stack}/server_secret".path;
      description = "The server secret for Pangolin.";
    };

    dbConnection = mkOption {
      type = types.str;
      example = config.sops.secrets."${stack}/db_connection".path;
      description = "The database connection string.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "config.yml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://docs.pangolin.net/self-host/advanced/config-file>
      '';
    };

    dashboardUrl = mkOption {
      type = types.str;
      default = "https://pangolin.${config.hmStacks.traefik.domain}";
      description = "The public dashboard URL for Pangolin (e.g., https://pangolin.example.com).";
    };

    domains = mkOption {
      type = types.listOf (types.submodule {
        options = {
          baseDomain = mkOption {
            type = types.str;
            description = "The base domain for this domain entry.";
          };
          certResolver = mkOption {
            type = types.str;
            default = "letsencrypt";
            description = "The certificate resolver to use.";
          };
          preferWildcardCert = mkOption {
            type = types.bool;
            default = true;
            description = "Whether to prefer wildcard certificates.";
          };
        };
      });
      default = [];
      description = "List of domains to configure for Pangolin.";
    };

    gerbilBaseEndpoint = mkOption {
      type = types.str;
      default = "pangolin.${config.hmStacks.traefik.domain}";
      description = "The base endpoint URL for Gerbil (e.g., pangolin.example.com).";
    };

    pangolinBadger = {
      # renovate: datasource=github-releases depName=fosrl/badger
      pluginVersion = mkOption {
        type = types.str;
        default = "v1.2.0";
        description = "The specific Traefik badger plugin version to deploy.";
      };
    };

    addHosts = mkOption {
      type = types.listOf types.str;
      default = [
        "auth.${systemInfo.domain}:${systemInfo.hostIP}"
      ];
      description = "List of additional hosts to add to the Pangolin pod /etc/hosts.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.traefik.settingsTraefikFile = {
      providers.http = {
        endpoint = "http://${stack}:3001/api/v1/traefik-config";
        pollInterval = "5s";
      };

      experimental.plugins.badger = {
        moduleName = "github.com/fosrl/badger";
        version = cfg.pangolinBadger.pluginVersion;
      };
    };

    # hmStacks.crowdsec.acquis = mkIf (config.hmStacks.crowdsec.enable && config.hmStacks.crowdsec.acquis.enable) {
    #   settingsAcquisFile.pangolin-traefik = {
    #     source = "file";
    #     filenames = [
    #       "/var/log/pangolin-traefik/access.log"
    #     ];
    #     labels = {
    #       type = "traefik";
    #     };
    #   };

    #   collections = ["crowdsecurity/traefik" "crowdsecurity/appsec-virtual-patching" "crowdsecurity/appsec-generic-rules" "crowdsecurity/linux" "crowdsecurity/iptables"];
    # };

    # virtualisation.quadlet.containers.crowdsec = mkIf config.hmStacks.crowdsec.enable {
    #   containerConfig.volumes = [
    #     "${dataDir}/traefik/logs:/var/log/pangolin-traefik:ro"
    #   ];
    # };

    # Create host directories if they do not exist
    hmStacks.${stack}.settingsFile = mkDefault (import ./settings-config.nix {
      inherit cfg lib stack stackCommon;
    });

    virtualisation.quadlet = {
      pods.${stack} = {
        podConfig = {
          userns = "keep-id";

          # Since all containers run in the same pod (sharing the network namespace),
          # Podman doesn't register separate DNS records for each container name.
          # Map container hostnames to loopback so they can resolve and connect internally.
          addHosts =
            [
              "pangolin-main:127.0.0.1"
              "pangolin-gerbil:127.0.0.1"
              "pangolin-db:127.0.0.1"
            ]
            ++ cfg.addHosts;

          volumes = [
            "${cfg.dbPassword}:/run/secrets/db_password:ro"
          ];

          publishPorts = [
            "51820:51820/udp"
            "21820:21820/udp"
          ];
        };
      };

      containers = {
        ${stackMain} = {
          meta =
            stackMeta
            // {
              ip = mkDefault "${config.hmStacks.traefik.network.subnet}.11";
              port = mkDefault "3002";
              healthPath = mkDefault "/";
            };

          serviceConfig = {
            TimeoutStartSec = "300";
          };

          unitConfig = {
            Requires = ["${stackDb}.service"];
            After = ["${stackDb}.service"];
          };

          stack-files = [
            "${cfg.settingsFile}:${configDir}/config.yml"
          ];

          stack-secrets =
            {
              "server_secret" = {
                source = cfg.serverSecret;
                type = "env";
                target = "SERVER_SECRET";
              };

              "db_connection" = {
                source = cfg.dbConnection;
                type = "env";
                target = "POSTGRES_CONNECTION_STRING";
              };
            }
            // optionalAttrs (stackCommon.smtp.username != null) {
              "smtp_user" = {
                source = stackCommon.smtp.username;
                type = "env";
                target = "EMAIL_SMTP_USER";
              };
            }
            // optionalAttrs (stackCommon.smtp.password != null) {
              "smtp_password" = {
                source = stackCommon.smtp.password;
                type = "env";
                target = "EMAIL_SMTP_PASS";
              };
            };

          containerConfig = {
            image = "ghcr.io/fosrl/pangolin:${cfg.imageVersion}";
            pod = "${stack}.pod";

            healthCmd = "curl -fsS -o /dev/null --max-time 3 http://127.0.0.1:3001/api/v1/";

            volumes = [
              "${configDir}:/app/config:rw"
              "${dataDir}/next-cache:/app/.next/cache:rw"
            ];

            # Manual labels for the two extra routers traefik-ext cannot express
            # (different port + path conditions). traefik-ext handles pangolin-main.
            labels = {
              # API Router (Port 3000)
              "traefik.http.routers.pangolin-api.rule" = "Host(`${appCfg.meta.externalHost}`) && PathPrefix(`/api/v1`)";
              "traefik.http.routers.pangolin-api.entrypoints" = "websecure";
              "traefik.http.routers.pangolin-api.tls" = "true";
              "traefik.http.routers.pangolin-api.tls.certresolver" = "letsencrypt";
              "traefik.http.routers.pangolin-api.service" = "pangolin-api-svc";
              # "traefik.http.routers.pangolin-api.middlewares" = "private-chain@file";
              # "traefik.http.routers.pangolin-api.priority" = "100";
              "traefik.http.services.pangolin-api-svc.loadbalancer.server.port" = "3000";

              # WebSocket Router (Port 3000, reuses the API service)
              "traefik.http.routers.pangolin-ws.rule" = "Host(`${appCfg.meta.externalHost}`) && PathPrefix(`/ws`)";
              "traefik.http.routers.pangolin-ws.entrypoints" = "websecure";
              "traefik.http.routers.pangolin-ws.tls" = "true";
              "traefik.http.routers.pangolin-ws.service" = "pangolin-api-svc";
              "traefik.http.routers.pangolin-ws.middlewares" = "private-chain@file";
            };
          };

          # traefik-ext handles the Next.js UI router (port 3002, !PathPrefix rule)
          traefik-ext = {
            internalHost = stack;
            rule = "Host(`${appCfg.meta.externalHost}`) && !PathPrefix(`/api/v1`)";
          };
        };

        ${stackGerbil} = {
          meta = {
            parent = stack;
            displayName = "${stackMeta.displayName} Gerbil";
            description = "${stackMeta.displayName} control plane agent";
          };

          serviceConfig = {
            TimeoutStartSec = "300";
          };
          unitConfig = {
            Requires = ["${stackMain}.service"];
            After = ["${stackMain}.service"];
          };

          containerConfig = {
            image = "docker.io/fosrl/gerbil:${cfg.imageVersionGerbil}";
            pod = "${stack}.pod";

            user = "0:0";

            healthCmd = "wget -q -O /dev/null -T 3 -t 1 http://127.0.0.1:3004/";

            addCapabilities = [
              "NET_ADMIN"
              "SYS_MODULE"
            ];

            volumes = [
              "${dataDir}/gerbil:/var/config:rw,U"
            ];

            exec = "--reachableAt=http://${stackGerbil}:3004 --generateAndSaveKeyTo=/var/config/key --remoteConfig=http://${stackMain}:3001/api/v1/gerbil/get-config --reportBandwidthTo=http://${stackMain}:3001/api/v1/gerbil/receive-bandwidth";
          };
        };

        ${stackDb} = {
          meta = {
            parent = stack;
            displayName = "${stackMeta.displayName} Database";
            description = "PostgreSQL database for ${stackMeta.displayName}";
          };

          serviceConfig = {
            TimeoutStartSec = "300";
          };
          containerConfig = {
            image = "docker.io/postgres:${cfg.imageVersionPostgres}";
            pod = "${stack}.pod";

            healthCmd = "pg_isready -d ${stack} -U ${dbUser}";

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

        # Join Traefik to the Pangolin pod's network namespace so it has direct
        # access to the wg0 WireGuard interface.
        traefik.containerConfig = {
          pod = "${stack}.pod";
          # user = "0:0";
          # environments = {
          #   LISTEN_FDS = "2";
          #   LISTEN_FDNAMES = "web:websecure";
          # };
        };
      };
    };
  };
}
