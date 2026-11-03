# Stack docs: <https://github.com/matter-js/matterjs-server>
{
  config,
  lib,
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

    enableBluetooth = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to mount the host system D-Bus socket for Bluetooth/BLE Matter commissioning.";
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
    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "5580";
          subdomain = mkDefault "matter";
          icon = mkDefault "matterdotjs";
          healthPath = mkDefault "/";
        };

      containerConfig = {
        image = "ghcr.io/matter-js/matterjs-server:${cfg.imageVersion}";

        userns = "keep-id";
        user = "1000:100";

        healthCmd = "/usr/local/bin/healthcheck.sh";

        publishPorts =
          ["${appCfg.meta.port}:5580"]
          ++ optional (cfg.matterPort != null) "${toString cfg.matterPort}:5540/udp";

        volumes =
          [
            "${dataDir}:/data:rw"
          ]
          ++ optional cfg.enableBluetooth "/run/dbus/system_bus_socket:/run/dbus/system_bus_socket:ro";

        environments = {
          STORAGE_PATH = "/data";
          LOG_LEVEL = "info";
          MATTER_LOG_FORMAT = "ansi";
          PRODUCTION_MODE = "true";
        };
      };
    };
  };
}
