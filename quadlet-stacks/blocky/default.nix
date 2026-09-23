# Stack docs: <https://0xerr0r.github.io/blocky/latest/installation/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "blocky";
  inherit (systemInfo) hostIP;
  stackMetadata = {
    displayName = "Blocky";
    group = "Networking";
    description = "Proxies DNS requests and blocks ads";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.str;
      default = "4000";
      description = "The internal container port exposed to the reverse proxy or network.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "config.yml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://0xerr0r.github.io/blocky/latest/configuration/>
      '';
    };

    # TODO(grafana): find a way to assign the blocky URL in the grafana dashboard https://github.com/VolkovLabs/volkovlabs-env-datasource
    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./grafana_dashboard.json) ./grafana_dashboard.json;
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };

    openobserveDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./o2_dashboard.json) ./o2_dashboard.json;
      description = "List of OpenObserve dashboard JSON files to provision for this stack.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settingsFile = let
      defaultSettings = import ./settings-config.nix;
    in {
      upstreams = mkDefault defaultSettings.upstreams;
      bootstrapDns = mkDefault defaultSettings.bootstrapDns;
      blocking = mkDefault defaultSettings.blocking;
      ports = mkDefault defaultSettings.ports;
      customDNS.mapping = mkIf config.hmStacks.traefik.enable (mkDefault {
        "${config.hmStacks.traefik.domain}" = hostIP;
      });
      prometheus.enable = mkIf appCfg.alloy-ext.metricsEnabled (mkDefault true);
    };

    # Inject CORS middleware into Traefik's dynamic config so the Grafana canvas
    # buttons (which run browser-side) can call the Blocky API cross-origin.
    hmStacks.traefik.dynamicConfig = mkIf (config.hmStacks.traefik.enable && config.hmStacks.grafana.enable) (
      mkDefault {
        http.middlewares.cors-blocky.headers = {
          accessControlAllowOriginList = [stackCommon.grafanaUrl];
          accessControlAllowMethods = ["GET" "OPTIONS"];
          accessControlAllowHeaders = ["*"];
          accessControlMaxAge = 100;
          addVaryHeader = true;
        };
        http.middlewares.public-chain.chain.middlewares = mkOrder 50 ["cors-blocky"];
      }
    );

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      unitConfig = {
        Wants = [
          "podman-user-wait-network-online.service"
        ];
        After = [
          "podman-user-wait-network-online.service"
        ];
      };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/config.yml"
      ];

      containerConfig = {
        image = "ghcr.io/0xerr0r/blocky:${cfg.imageVersion}";
        publishPorts = [
          "${hostIP}:53:53/udp"
          "${hostIP}:53:53/tcp"
        ];

        volumes = [
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${configDir}:/config:rw"
        ];

        environments = {
          BLOCKY_CONFIG_FILE = "/config/config.yml";
        };
      };

      traefik-ext = {
        enable = true;
        inherit (cfg) port;
        extraMiddleware = optional config.hmStacks.grafana.enable "cors-blocky";
        # extraMiddleware = optionals config.hmStacks.grafana.enable ["cors-blocky"];
      };

      alloy-ext = {
        metricsPort = cfg.port;
      };

      homepage-ext = {
        enable = true;
      };

      gatus-ext = {
        enable = true;
        endpoint = "/api/blocking/status";
        conditions = [
          "[STATUS] == 200"
          "[BODY].enabled == true"
        ];
        extraEndpoints = [
          {
            displayName = "Blocky DNS Resolution";
            group = "Networking";
            url = "blocky";
            extraConfig = {
              dns = {
                query-name = "google.com";
                query-type = "A";
              };
            };
            conditions = [
              "[DNS_RCODE] == NOERROR"
            ];
          }
        ];
      };
    };
  };
}
