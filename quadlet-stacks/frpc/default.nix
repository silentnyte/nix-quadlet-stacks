# Stack docs: <https://gofrp.org/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "frpc";
  stackMeta = {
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
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/fatedier/frpc
    imageVersion = mkOption {
      type = types.str;
      default = "v0.72.1";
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
          localIP = "10.0.100.1";
          localPort = 443;
          remotePort = 443;
          transport.proxyProtocolVersion = "v2";
        };
      };
      description = "Map of proxy configurations to publish through frps.";
    };

    settings = mkSettingsOption {
      format = toml;
      fileName = "frpc.toml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to TOML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://gofrp.org/docs/reference/client-configures/>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settings = mkDefault (import ./settings-frpc.nix {inherit lib cfg stackCommon;});

    virtualisation.quadlet.containers.${stack} = {
      meta = stackMeta;

      stack-files = [
        "${cfg.settings}:${configDir}/frpc.toml"
      ];

      stack-secrets = optionalAttrs (!cfg.oidc.enable && cfg.token != null) {
        "frp_token" = {
          source = cfg.token;
        };
      };

      containerConfig = {
        image = "docker.io/fatedier/frpc:${cfg.imageVersion}";

        healthCmd = "frpc --version";
        healthInterval = "60s";

        networks = optional config.hmStacks.traefik.enable config.hmStacks.traefik.network.name;

        exec = "-c /etc/frp/frpc.toml";

        volumes = [
          "${configDir}:/etc/frp:ro"
        ];
      };
    };
  };
}
