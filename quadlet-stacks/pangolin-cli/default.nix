# Stack docs: <https://github.com/fosrl/cli>
{
  config,
  lib,
  ...
}:
with lib; let
  stack = "pangolin-cli";
  stackMeta = {
    displayName = "Pangolin CLI";
    group = "Networking";
    description = "Official containerized version of the Pangolin CLI tool and VPN client";
  };

  cfg = config.hmStacks.${stack};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/fosrl/cli
    imageVersion = mkOption {
      type = types.str;
      default = "0.19.0";
      description = "The specific container image tag/version to deploy.";
    };

    pangolinEndpoint = mkOption {
      type = types.path;
      description = "Path to the Pangolin endpoint secret file (PANGOLIN_ENDPOINT).";
    };

    clientId = mkOption {
      type = types.path;
      description = "Path to the Pangolin client ID secret file (CLIENT_ID).";
    };

    clientSecret = mkOption {
      type = types.path;
      description = "Path to the Pangolin client secret file (CLIENT_SECRET).";
    };

    useHostNetwork = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to use host networking. Required for the VPN client to manage host interfaces.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          ip = mkDefault "${config.hmStacks.traefik.network.subnet}.22";
          icon = mkDefault "pangolin";
        };

      stack-secrets = {
        "endpoint" = {
          source = cfg.pangolinEndpoint;
          type = "env";
          target = "PANGOLIN_ENDPOINT";
        };
        "client_id" = {
          source = cfg.clientId;
          type = "env";
          target = "CLIENT_ID";
        };
        "client_secret" = {
          source = cfg.clientSecret;
          type = "env";
          target = "CLIENT_SECRET";
        };
      };

      containerConfig = {
        image = "ghcr.io/fosrl/cli:${cfg.imageVersion}";

        healthCmd = "pangolin-cli version";
        healthInterval = "60s";

        addCapabilities = [
          "NET_ADMIN"
        ];

        devices = [
          "/dev/net/tun:/dev/net/tun"
        ];
      };
    };
  };
}
