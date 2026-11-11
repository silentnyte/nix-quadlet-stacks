# Stack docs: <https://gofrp.org/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  systemInfo ? {},
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "frps";
  stackMeta = {
    displayName = "FRP Server";
    group = "Networking";
    description = "Fast Reverse Proxy server for exposing internal services and game ports";
  };

  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  toml = pkgs.formats.toml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/fatedier/frps
    imageVersion = mkOption {
      type = types.str;
      default = "v0.71.1";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.str;
      default = "7000";
      description = "The tunnel control port that frps listens on.";
    };

    vhostHTTPPort = mkOption {
      type = types.nullOr types.port;
      default = null;
      description = "Port to listen on for HTTP vhost requests.";
    };

    vhostHTTPSPort = mkOption {
      type = types.nullOr types.port;
      default = null;
      description = "Port to listen on for HTTPS vhost requests.";
    };

    token = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Path to the sops-managed pre-shared authentication token secret file.";
    };

    oidc = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to use OIDC authentication instead of token.";
      };

      issuer = mkOption {
        type = types.str;
        default =
          if stackCommon.authUrl != null
          then stackCommon.authUrl
          else "";
        example = "https://auth.example.com";
        description = "OIDC issuer URL to verify tokens against.";
      };

      audience = mkOption {
        type = types.str;
        default =
          if stackCommon.authUrl != null
          then stackCommon.authUrl
          else "";
        example = "https://auth.example.com";
        description = "Audience that the OIDC token should contain. If empty, audience verification is skipped.";
      };

      skipExpiryCheck = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to skip checking if the OIDC token is expired.";
      };

      skipIssuerCheck = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to skip checking if the OIDC token's issuer matches.";
      };
    };

    tls = {
      force = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to enforce TLS encryption for all incoming client connections.";
      };
    };

    useHostNetwork = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to run frps using host networking to allow dynamic binding of game/web ports.";
    };

    publishPorts = mkOption {
      type = types.listOf types.str;
      default =
        ["${cfg.port}:${cfg.port}"]
        ++ optional (cfg.vhostHTTPPort != null) "${toString cfg.vhostHTTPPort}:${toString cfg.vhostHTTPPort}"
        ++ optional (cfg.vhostHTTPSPort != null) "${toString cfg.vhostHTTPSPort}:${toString cfg.vhostHTTPSPort}"
        ++ cfg.additionalPublishPorts;
      example = ["7000:7000" "443:443" "80:80"];
      description = "List of ports to publish from the container to the host in bridge mode.";
    };

    additionalPublishPorts = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["25565:25565" "8211:8211/udp"];
      description = "Additional host:container ports to publish, appended to publishPorts.";
    };

    allowPorts = mkOption {
      type = types.listOf (types.attrsOf types.int);
      default = [];
      example = [
        {
          start = 25565;
          end = 25565;
        }
        {
          start = 8211;
          end = 8211;
        }
      ];
      description = "Whitelist of allowed client remote ports to prevent unauthorized port bindings.";
    };

    webServer = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to enable the frps administrative web dashboard.";
      };

      addr = mkOption {
        type = types.str;
        default = "127.0.0.1";
        description = "Listen address for the admin dashboard (bind to 127.0.0.1 for security).";
      };

      port = mkOption {
        type = types.int;
        default = 7500;
        description = "Listen port for the admin dashboard.";
      };

      adminUser = mkOption {
        type = types.str;
        default = systemInfo.adminUser;
        description = "Admin dashboard username.";
      };

      adminPassword = mkOption {
        type = types.nullOr types.path;
        example = config.sops.secrets."${stack}/admin_password".path;
        description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
      };
    };

    traefikPassthrough = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to configure Traefik TCP SNI passthrough to FRPS.";
      };

      domains = mkOption {
        type = types.listOf types.str;
        default = [];
        example = ["vault.example.com" "photos.example.com"];
        description = "List of domain names to route through Traefik TCP passthrough to FRPS.";
      };

      entryPoints = mkOption {
        type = types.listOf types.str;
        default = ["websecure"];
        description = "Traefik entrypoints to bind the TCP passthrough router to.";
      };

      serverAddress = mkOption {
        type = types.str;
        default =
          if cfg.useHostNetwork
          then "host.containers.internal"
          else "frps";
        description = "IP or hostname of the FRPS service reachable by Traefik.";
      };
    };

    routesFile = mkOption {
      type = types.package;
      description = "Generated Traefik TCP passthrough routing YAML file for FRPS.";
      default = let
        rule = concatMapStringsSep " || " (d: "HostSNI(`${d}`)") cfg.traefikPassthrough.domains;
        entryPointsList = concatMapStringsSep "\n        " (ep: "- \"${ep}\"") cfg.traefikPassthrough.entryPoints;
      in
        pkgs.writeText "10-frp-routes.yml" ''
          tcp:
            routers:
              frps-passthrough:
                rule: "${rule}"
                service: "frps-passthrough"
                entryPoints:
                  ${entryPointsList}
                tls:
                  passthrough: true
            services:
              frps-passthrough:
                loadBalancer:
                  servers:
                    - address: "${cfg.traefikPassthrough.serverAddress}:${toString cfg.vhostHTTPSPort}"
        '';
    };

    settings = mkSettingsOption {
      format = toml;
      fileName = "frps.toml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to TOML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://gofrp.org/docs/reference/server-configures/>
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !cfg.traefikPassthrough.enable || (cfg.vhostHTTPSPort != null);
        message = "hmStacks.${stack}.traefikPassthrough.enable requires hmStacks.${stack}.vhostHTTPSPort to be set.";
      }
    ];

    virtualisation.quadlet.containers.traefik.stack-files =
      mkIf (
        cfg.traefikPassthrough.enable
        && (config.hmStacks.traefik.enable or false)
        && cfg.traefikPassthrough.domains != []
      ) [
        "${cfg.routesFile}:${stackCommon.stacksConfigDir}/traefik/conf.d/10-frp-routes.yml"
      ];

    hmStacks.${stack}.settings = mkDefault (import ./settings-frps.nix {inherit lib cfg;});

    virtualisation.quadlet.containers.${stack} = {
      meta = stackMeta;

      stack-files = [
        "${cfg.settings}:${configDir}/frps.toml"
      ];

      stack-secrets =
        (optionalAttrs (!cfg.oidc.enable && cfg.token != null) {
          "frp_token" = {
            source = cfg.token;
          };
        })
        // (optionalAttrs (cfg.webServer.enable && cfg.webServer.adminPassword != null) {
          "frps_admin_password" = {
            source = cfg.webServer.adminPassword;
            type = "env";
            target = "FRPS_ADMIN_PASSWORD";
          };
        });

      containerConfig =
        {
          image = "docker.io/fatedier/frps:${cfg.imageVersion}";

          healthCmd = "frps --version";
          healthInterval = "60s";

          exec = "-c /etc/frp/frps.toml";

          volumes = [
            "${configDir}:/etc/frp:ro"
          ];
        }
        // optionalAttrs cfg.useHostNetwork {
          # `mkForce` is required because `stack-defaults.nix` uses `mkBefore` (priority 100) for bridge network merging,
          # and Podman prohibits combining `"host"` networking with bridge networks.
          networks = mkForce ["host"];
        }
        // optionalAttrs (!cfg.useHostNetwork && cfg.publishPorts != []) {
          inherit (cfg) publishPorts;
        };
    };
  };
}
