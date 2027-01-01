# Stack docs: <https://0xerr0r.github.io/blocky/latest/installation/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "blocky";
  inherit (stackCommon) hostIP;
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
    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.yml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://0xerr0r.github.io/blocky/latest/configuration/>
      '';
    };

    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = [
        ./grafana_logs_dashboard.json
        ./grafana_metrics_dashboard.json
      ];
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };

    openobserveDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./o2_dashboard.json) ./o2_dashboard.json;
      description = "List of OpenObserve dashboard JSON files to provision for this stack.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack} = {
      # Inject this host's live Blocky URL into the Canvas controls without committing private domains;
      # writeTextDir preserves the exact filename (no store-hash prefix) for Grafana stack-files.
      grafanaDashboards = let
        metricsDashboardDir = pkgs.writeTextDir "grafana_metrics_dashboard.json" (
          builtins.replaceStrings
          ["https://blocky.example.com"]
          [appCfg.meta.externalUrl]
          (builtins.readFile ./grafana_metrics_dashboard.json)
        );
      in
        mkDefault [
          ./grafana_logs_dashboard.json
          "${metricsDashboardDir}/grafana_metrics_dashboard.json"
        ];

      settings = let
        defaultSettings = import ./settings-config.nix {inherit lib stackCommon;};
        # Bind explicit loopback/LAN/IoT/IPv6 addresses in host network mode:
        # - 127.0.0.1:53 serves rootless Podman containers (host.containers.internal / pasta) without colliding with systemd-resolved (127.0.0.53:53)
        # - Omits tailscale0 intentionally
        dnsListenAddrs =
          [
            "127.0.0.1:53"
          ]
          ++ optional (hostIP != null && hostIP != "" && hostIP != "127.0.0.1") "${hostIP}:53"
          ++ optional (stackCommon.iotSubnet != null && stackCommon.iotIP != null) "${stackCommon.iotIP}:53"
          ++ optional (stackCommon.hostIPv6 != null && stackCommon.hostIPv6 != "") "[${stackCommon.hostIPv6}]:53";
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
          customDNS.mapping = mkIf (config.hmStacks.traefik.enable && hostIP != null) (mkDefault {
            "${config.hmStacks.traefik.domain}" = hostIP;
          });
          prometheus.enable = mkIf appCfg.alloy-ext.metricsEnabled (mkDefault true);
        };
    };

    # Host-networked containers are not on traefik-proxy, so route the Blocky API via Traefik file provider.
    # Also inject CORS middleware here when Grafana is configured so browser-side Canvas buttons can call Blocky.
    hmStacks.traefik.extraDynamicConfig = mkIf config.hmStacks.traefik.enable {
      http =
        {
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
              ++ optional (stackCommon.grafanaUrl != null) "cors-blocky@file"
              ++ optional ((config.hmStacks.authelia.enable or false) || (stackCommon.authUrl != null)) "authelia@file";
          };
          services.${stack} = {
            loadBalancer = {
              servers = [
                {url = "http://host.containers.internal:${appCfg.meta.port}";}
              ];
            };
          };
        }
        // optionalAttrs (stackCommon.grafanaUrl != null) {
          middlewares.cors-blocky.headers = {
            accessControlAllowOriginList = [stackCommon.grafanaUrl];
            accessControlAllowMethods = ["GET" "OPTIONS"];
            accessControlAllowHeaders = ["*"];
            accessControlMaxAge = 100;
            addVaryHeader = true;
          };
        };
    };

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

      serviceConfig.ExecStartPre = [
        # stack-defaults only creates top-level volume mount dirs; pre-create CSV queryLog subdir
        "${pkgs.coreutils}/bin/mkdir -p -m 0755 ${escapeShellArg "${configDir}/logs"}"
      ];

      stack-files = [
        "${cfg.settings}:${configDir}/config.yml"
        "${./allowlist.txt}:${configDir}/allowlist.txt"
        "${./denylist.txt}:${configDir}/denylist.txt"
      ];

      containerConfig = {
        image = mkDefault "ghcr.io/0xerr0r/blocky:v0.39.0";

        userns = "keep-id";
        user = stackCommon.uidGid;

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
