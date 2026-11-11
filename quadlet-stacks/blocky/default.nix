# Stack docs: <https://0xerr0r.github.io/blocky/latest/installation/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "blocky";
  inherit (systemInfo) hostIP;
  stackMeta = {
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
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/0xerr0r/blocky
    imageVersion = mkOption {
      type = types.str;
      default = "v0.35.0";
      description = "The specific container image tag/version to deploy.";
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.yml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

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
    hmStacks.${stack}.settings = let
      defaultSettings = import ./settings-config.nix;
    in
      (mapAttrs (_: mkDefault) defaultSettings)
      // {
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
      meta =
        stackMeta
        // {
          port = mkDefault "4000";
          metricsPort = mkDefault "4000";
          healthPath = mkDefault "/api/blocking/status";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY].enabled == true"
          ];
        };

      unitConfig = {
        Wants = [
          "podman-user-wait-network-online.service"
        ];
        After = [
          "podman-user-wait-network-online.service"
        ];
      };

      stack-files = [
        "${cfg.settings}:${configDir}/config.yml"
      ];

      containerConfig = {
        image = "ghcr.io/0xerr0r/blocky:${cfg.imageVersion}";

        userns = "keep-id";
        user = "1000:100";

        # blocky does not contain dig. This can only be called externally
        # dig @127.0.0.1 -p 53 healthcheck.blocky +short +tries=1
        # Dockerfile HEALTHCHECK "/app/blocky healthcheck"
        healthCmd = null;

        publishPorts =
          [
            "${hostIP}:53:53/udp"
            "${hostIP}:53:53/tcp"
          ]
          ++ lib.optional ((systemInfo.iotSubnet or null) != null) "${systemInfo.iotIP}:53:53/udp"
          ++ lib.optional ((systemInfo.iotSubnet or null) != null) "${systemInfo.iotIP}:53:53/tcp"
          ++ lib.optional ((systemInfo.hostIPv6 or null) != null && systemInfo.hostIPv6 != "")
          "[${systemInfo.hostIPv6}]:53:53/udp"
          ++ lib.optional ((systemInfo.hostIPv6 or null) != null && systemInfo.hostIPv6 != "")
          "[${systemInfo.hostIPv6}]:53:53/tcp";

        volumes = [
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${configDir}:/config:rw"
        ];

        environments = {
          BLOCKY_CONFIG_FILE = "/config/config.yml";
        };
      };

      traefik-ext.extraMiddleware = optional config.hmStacks.grafana.enable "cors-blocky";

      gatus-ext.extraEndpoints = [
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
}
