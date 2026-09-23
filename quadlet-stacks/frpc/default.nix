# Stack docs: <https://gofrp.org/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "frpc";
  stackMetadata = {
    displayName = "FRP Client";
    group = "Networking";
    description = "Fast Reverse Proxy client for publishing local services and game servers to an frps server";
  };

  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  toml = pkgs.formats.toml {};
in {
  imports = [
    ./oidc.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    serverAddr = mkOption {
      type = types.str;
      example = "vps.example.org";
      description = "Address of the remote frps server.";
    };

    serverPort = mkOption {
      type = types.str;
      default = "7000";
      description = "Port of the remote frps server.";
    };

    token = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Path to the sops-managed pre-shared authentication token secret file.";
    };

    tls = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to use TLS encryption when connecting to the frps server.";
      };
    };

    proxies = mkOption {
      type = types.attrsOf (
        types.submodule {
          freeformType = toml.type;
          options = {
            type = mkOption {
              type = types.enum ["tcp" "udp" "http" "https" "tcpmux" "stcp" "sudp" "xtcp"];
              default = "tcp";
              description = "Proxy protocol type.";
            };

            localIP = mkOption {
              type = types.str;
              default = "traefik";
              description = "Local IP address or hostname of the target service.";
            };

            localPort = mkOption {
              type = types.int;
              description = "Local port of the target service.";
            };

            # remotePort = mkOption {
            #   type = types.nullOr types.int;
            #   default = null;
            #   description = "Remote port to bind on the frps server.";
            # };
          };
        }
      );
      default = {};
      example = {
        traefik-https = {
          type = "tcp";
          localIP = "192.0.2.1";
          localPort = 443;
          remotePort = 443;
          transport.proxyProtocolVersion = "v2";
        };
      };
      description = "Map of proxy configurations to publish through frps.";
    };

    settingsFile = mkOption {
      inherit (toml) type;
      apply = toml.generate "frpc.toml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to TOML and provided to the container.

        <https://gofrp.org/docs/reference/client-configures/>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settingsFile = mkDefault (import ./settings-frpc.nix lib cfg stackCommon);

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      stack-files = [
        "${cfg.settingsFile}:${configDir}/frpc.toml"
      ];

      stack-secrets = optionalAttrs (!cfg.oidc.enable && cfg.token != null) {
        "frp_token" = {
          source = cfg.token;
        };
      };

      containerConfig = {
        image = "docker.io/fatedier/frpc:${cfg.imageVersion}";

        networks = optional config.hmStacks.traefik.enable config.hmStacks.traefik.network.name;

        exec = "-c /etc/frp/frpc.toml";

        volumes = [
          "${configDir}:/etc/frp:ro"
        ];
      };

      traefik-ext = {
        enable = false;
      };

      homepage-ext = {
        enable = false;
      };

      gatus-ext = {
        enable = false;
      };
    };
  };
}
