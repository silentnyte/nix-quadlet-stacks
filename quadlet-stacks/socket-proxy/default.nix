# Stack docs: <https://github.com/wollomatic/socket-proxy>
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "socket-proxy";
  stackMeta = {
    displayName = "Socket Proxy";
    group = "Networking";
    description = "Security proxy for the Docker/Podman Socket";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/wollomatic/socket-proxy
    imageVersion = mkOption {
      type = types.str;
      default = "1.13.2";
      description = "The specific container image tag/version to deploy.";
    };

    address = mkOption {
      type = types.str;
      default = "tcp://${stack}:${appCfg.meta.port}";
      description = "The internal address of the Socket Proxy service.";
      readOnly = true;
      visible = false;
    };

    sections = mkOption {
      type = types.attrsOf types.str;
      readOnly = true;
      visible = false;
      default = import ./sections.nix;
      description = ''
        Regex allowlists for Docker API sections, one per section.
        See <https://github.com/wollomatic/socket-proxy/wiki/Docker-API-regex-pattern-index>
      '';
    };
  };

  config = mkIf cfg.enable {
    # Internal bridge network blocks internet egress from socket-proxy
    virtualisation.quadlet.networks.${stack} = {
      networkConfig = {
        driver = "bridge";
        internal = true;
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          port = mkDefault "2375";
          icon = mkDefault "haproxy";
          # healthPath = mkDefault "/_ping";
          # healthConditions = mkDefault ["[STATUS] == 200"];
        };

      unitConfig = {
        Wants = [
          "podman-user-wait-network-online.service"
        ];
        After = [
          "podman-user-wait-network-online.service"
        ];
      };

      healthCheck.enable = mkDefault false;

      containerConfig = {
        image = "ghcr.io/wollomatic/socket-proxy:${cfg.imageVersion}";

        user = "0:0";

        healthCmd = mkIf appCfg.healthCheck.enable "./healthcheck";
        healthInterval = mkIf appCfg.healthCheck.enable "60s";

        networks = [stack];

        volumes = [
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${stackCommon.socketLocation}:/var/run/docker.sock:ro"
        ];

        environments = {
          SP_PROXYCONTAINERNAME = stack;
          SP_LISTENIP = "0.0.0.0";
          SP_PROXYPORT = appCfg.meta.port;
          SP_WATCHDOGINTERVAL = "300";
          SP_STOPONWATCHDOG = "true";
          SP_ALLOWHEALTHCHECK = mkIf appCfg.healthCheck.enable "true";
        };
      };

      traefik-ext.enable = false;

      homepage-ext.hideVisitURL = true;
    };
  };
}
