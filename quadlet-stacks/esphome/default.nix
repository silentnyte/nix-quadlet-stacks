# Stack docs: <https://esphome.io/>
{
  config,
  lib,
  stackCommon,
  systemInfo,
  ...
}:
with lib; let
  stack = "esphome";
  stackMeta = {
    displayName = "ESPHome";
    group = "Automation";
    description = "Control ESP8266 and ESP32 microcontrollers via simple configuration files";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/esphome/esphome
    imageVersion = mkOption {
      type = types.str;
      default = "2026.10.2";
      description = "The specific container image tag/version to deploy.";
    };

    devices = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "List of host USB serial devices to pass to container for flashing.";
    };

    secrets = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/secrets".path;
      description = "Path to the sops-managed secrets.yaml file containing ESPHome secrets (!secret).";
    };

    adminUser = mkOption {
      type = types.attrs;
      default = systemInfo.adminUser;
      description = "The administrative user record for initial setup or authentication.";
    };

    adminPassword = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/admin_password".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    enableRemoteBuildServer = mkOption {
      type = types.bool;
      default = false;
      description = "Enable the remote build server and publish port 6055.";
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
          port = mkDefault "6052";
          healthPath = mkDefault "/";
        };

      stack-files =
        optional (cfg.secrets != null) "${cfg.secrets}:${configDir}/secrets.yaml:0644";

      stack-secrets = optionalAttrs (cfg.adminPassword != null) {
        "admin_password" = {
          source = cfg.adminPassword;
          type = "env";
          target = "ESPHOME_PASSWORD";
        };
      };

      containerConfig = {
        image = "ghcr.io/esphome/esphome:${cfg.imageVersion}";

        # Required for ESPHome device discovery via pings (SSDTP/CoAP)
        addCapabilities = ["NET_RAW"];

        # Remote build server port
        publishPorts = mkIf cfg.enableRemoteBuildServer ["6055:6055"];

        healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        volumes = [
          "${configDir}:/config:rw"
          "${dataDir}/cache:/cache:rw"
        ];

        inherit (cfg) devices;
        addGroups = ["keep-groups"];

        environments = {
          ESPHOME_USERNAME = cfg.adminUser.userName;
          ESPHOME_DASHBOARD_USE_PING = "true";
          PLATFORMIO_CORE_DIR = "/cache/platformio";
        };
      };
    };
  };
}
