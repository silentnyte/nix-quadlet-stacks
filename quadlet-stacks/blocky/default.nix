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
      defaultSettings = import ./settings-config.nix {inherit lib systemInfo;};
      # Bind explicit loopback/LAN/IoT/IPv6 addresses in host network mode:
      # - 127.0.0.1:53 serves rootless Podman containers (host.containers.internal / pasta) without colliding with systemd-resolved (127.0.0.53:53)
      # - Omits tailscale0 intentionally
      dnsListenAddrs =
        [
          "127.0.0.1:53"
          "${hostIP}:53"
        ]
        ++ optional ((systemInfo.iotSubnet or null) != null) "${systemInfo.iotIP}:53"
        ++ optional ((systemInfo.hostIPv6 or null) != null && systemInfo.hostIPv6 != "") "[${systemInfo.hostIPv6}]:53";
    in
      # Apply mkDefault to leaves and merge recursively so customDNS.mapping doesn't clobber customDNS.zone/customTTL
      recursiveUpdate
      (mapAttrsRecursive (_: mkDefault) defaultSettings)
      {
        ports = {
          dns = mkDefault dnsListenAddrs;
          # Avoid startup race if IPv6/VLAN addresses finish DAD after network-online
          freeBind = mkDefault true;
        };
        customDNS.mapping = mkIf config.hmStacks.traefik.enable (mkDefault {
          "${config.hmStacks.traefik.domain}" = hostIP;
        });
        prometheus.enable = mkIf appCfg.alloy-ext.metricsEnabled (mkDefault true);
      };

    # Host-networked containers are not on traefik-proxy, so route the Blocky API via Traefik file provider
    hmStacks.traefik.extraDynamicConfig = mkIf config.hmStacks.traefik.enable {
      http = {
        routers.${stack} = {
          rule = "Host(`${appCfg.meta.subdomain}.${config.hmStacks.traefik.domain}`)";
          service = stack;
          entryPoints = [
            "websecure"
            "websecure-internal"
          ];
          tls = {};
          middlewares =
            ["private-chain@file"]
            ++ optional config.hmStacks.grafana.enable "cors-blocky@file";
        };
        services.${stack} = {
          loadBalancer = {
            servers = [
              {url = "http://host.containers.internal:${appCfg.meta.port}";}
            ];
          };
        };
      };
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
      }
    );

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          port = mkDefault "4000";
          metricsPort = mkDefault "4000";
          healthPath = mkDefault "/api/blocking/status";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY].enabled == true"
          ];
          # Host networking preserves real client source IPs for per-VLAN upstreams, clientGroupsBlock, and clientLookup
          internalHost = "host.containers.internal";
          hostNetwork = true;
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
        "${./allowlist.txt}:${configDir}/allowlist.txt"
        "${./denylist.txt}:${configDir}/denylist.txt"
      ];

      containerConfig = {
        image = "ghcr.io/0xerr0r/blocky:${cfg.imageVersion}";

        userns = "keep-id";
        user = "1000:100";

        # blocky does not contain dig. This can only be called externally
        # dig @127.0.0.1 -p 53 healthcheck.blocky +short +tries=1
        # Dockerfile HEALTHCHECK "/app/blocky healthcheck"
        healthCmd = null;

        volumes = [
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${configDir}:/config:rw"
        ];

        environments = {
          BLOCKY_CONFIG_FILE = "/config/config.yml";
        };
      };

      traefik-ext.enable = false;

      gatus-ext.extraEndpoints = [
        {
          displayName = "Blocky DNS Resolution";
          group = "Networking";
          url = "host.containers.internal";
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
