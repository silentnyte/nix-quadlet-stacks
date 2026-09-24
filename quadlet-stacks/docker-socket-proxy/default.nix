# Stack docs: <https://github.com/Tecnativa/docker-socket-proxy>
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "docker-socket-proxy";
  stackMeta = {
    displayName = "Docker Socket Proxy";
    group = "Networking";
    description = "Secures and proxies Docker socket access";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    address = mkOption {
      type = types.str;
      default = "tcp://${stack}:${appCfg.meta.port}";
      description = "The internal address of the Docker Socket Proxy service.";
      readOnly = true;
      visible = false;
    };
  };

  config = mkIf cfg.enable {
    # Create a network for other containers to connect
    virtualisation.quadlet.networks.docker-socket-proxy = {
      networkConfig = {
        driver = "bridge";
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "2375";
          icon = mkDefault "haproxy";
          healthConditions = mkDefault ["[CONNECTED] == true"];
        };

      unitConfig = {
        Wants = [
          "podman-user-wait-network-online.service"
        ];
        After = [
          "podman-user-wait-network-online.service"
        ];
      };

      containerConfig = {
        image = "ghcr.io/tecnativa/docker-socket-proxy:${cfg.imageVersion}";

        # Connect to the socket-proxy network
        networks = ["docker-socket-proxy"];

        volumes = [
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${stackCommon.socketLocation}:/var/run/docker.sock:ro"
        ];

        environments = {
          LOG_LEVEL = "notice";
          # <https://github.com/Tecnativa/docker-socket-proxy?tab=readme-ov-file#grant-or-revoke-access-to-certain-api-sections>
          # Enabled by default EVENTS, PING, VERSION
          # Disabled by default AUTH, SECRETS, POST
          CONFIGS = "1";
          CONTAINERS = "1";
          IMAGES = "1";
          INFO = "1";
          NETWORKS = "1";
          SERVICES = "1";
          TASKS = "1";
        };
      };

      traefik-ext.enable = false;

      homepage-ext.hideVisitURL = true;

      gatus-ext = {
        enable = true;
        baseUrl = cfg.address;
      };
    };
  };
}
