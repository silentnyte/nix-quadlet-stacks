# Stack docs: <https://github.com/matter-js/matterjs-server>
{
  config,
  lib,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "matter-server";
  stackMeta = {
    displayName = "Matter Server";
    group = "Automation";
    description = "Matter Controller and server implementation in JavaScript";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/matter-js/matterjs-server
    imageVersion = mkOption {
      type = types.str;
      default = "1.5.5";
      description = "The specific container image tag/version to deploy.";
    };

    matterPort = mkOption {
      type = types.nullOr types.port;
      default = 5540;
      description = "The UDP port used for Matter device communication.";
    };

    primaryInterface = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "eth0";
      description = "Primary network interface for mDNS discovery (PRIMARY_INTERFACE). Prevents mDNS packet routing issues across multiple host network interfaces.";
    };

    listenAddress = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "127.0.0.1";
      description = "IP address(es) to bind the WebSocket server (LISTEN_ADDRESS).";
    };

    enableTestNetDcl = mkOption {
      type = types.bool;
      default = false;
      description = "Enable test-net DCL certificates additionally to Production DCL (ENABLE_TEST_NET_DCL). Required for commissioning DIY, ESP32, or development Matter devices.";
    };

    bleProxy = mkOption {
      type = types.bool;
      default = false;
      description = "Expose /ble WebSocket endpoint for remote BLE proxy clients such as ESPHome Bluetooth Proxies (BLE_PROXY).";
    };

    # --- Observability ---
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
    hmStacks.traefik.extraDynamicConfig = {
      http = {
        routers.${stack} = {
          rule = "Host(`${appCfg.meta.subdomain}.${systemInfo.domain}`)";
          service = stack;
          entryPoints = [
            "websecure"
            "websecure-internal"
          ];
          tls = {};
          middlewares = ["private-chain@file"];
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

    virtualisation.quadlet.containers.${stack} = {
      traefik-ext.enable = false;

      meta =
        stackMeta
        // {
          port = mkDefault "5580";
          subdomain = mkDefault "matter";
          icon = mkDefault "matter";
          healthPath = mkDefault "/";
          internalHost = "host.containers.internal";
        };

      containerConfig = {
        image = "ghcr.io/matter-js/matterjs-server:${cfg.imageVersion}";

        # `lib.mkForce` is intentionally required here:
        # - `stack-defaults.nix` uses `mkBefore` (priority 100) on `networks` and `addHosts` so extension modules
        #   (`socket-proxy-ext`) concatenate lists rather than overwriting `traefik-proxy`.
        # - Because Podman prohibits mixing `"host"` networking or `publishPorts` with bridge networks,
        #   host-networked containers must use `mkForce` to replace the default list instead of merging.
        networks = lib.mkForce ["host"];

        userns = "keep-id";
        user = "1000:100";

        # healthCmd = "/usr/local/bin/healthcheck.sh";

        volumes = [
          "${dataDir}:/data:rw"
        ];

        environments =
          {
            STORAGE_PATH = "/data";
            PORT = appCfg.meta.port;
            LOG_LEVEL = "info";
            MATTER_LOG_FORMAT = "ansi";
            PRODUCTION_MODE = "true";
          }
          // optionalAttrs (cfg.primaryInterface != null) {
            PRIMARY_INTERFACE = cfg.primaryInterface;
          }
          // optionalAttrs (cfg.listenAddress != null) {
            LISTEN_ADDRESS = cfg.listenAddress;
          }
          // optionalAttrs cfg.enableTestNetDcl {
            ENABLE_TEST_NET_DCL = "true";
          }
          // optionalAttrs cfg.bleProxy {
            BLE_PROXY = "true";
          };
      };
    };
  };
}
