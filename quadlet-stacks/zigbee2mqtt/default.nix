# Stack docs: <https://www.zigbee2mqtt.io/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "zigbee2mqtt";
  stackMeta = {
    displayName = "Zigbee2MQTT";
    group = "Automation";
    description = "Zigbee to MQTT bridge";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  mqttCfg = config.virtualisation.quadlet.containers.mosquitto;
  dataDir = "${stackCommon.stacksDataDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/koenkk/zigbee2mqtt
    imageVersion = mkOption {
      type = types.str;
      default = "2.14.3";
      description = "The specific container image tag/version to deploy.";
    };

    devices = mkOption {
      type = types.listOf types.str;
      default = optional (cfg.serial.port != null && hasPrefix "/dev/" cfg.serial.port) "${cfg.serial.port}:${cfg.serial.port}";
      description = "List of host USB serial devices to pass to container (e.g. ['/dev/ttyACM0:/dev/ttyACM0']). Defaults to serial.port when it is a local /dev path.";
    };

    homeassistant = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to enable Home Assistant MQTT discovery.";
    };

    mqtt = {
      baseTopic = mkOption {
        type = types.str;
        default = "zigbee";
        description = "MQTT base topic prefix.";
      };

      server = mkOption {
        type = types.str;
        default = "mqtt://mosquitto:${mqttCfg.meta.port or "1883"}";
        description = "MQTT broker connection URL.";
      };

      user = mkOption {
        type = types.nullOr types.str;
        default = "mqtt_user";
        description = "MQTT username for broker authentication.";
      };

      password = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/mqtt_user_password".path;
        description = "Path to the sops-managed secret file containing the MQTT password.";
      };
    };

    serial = {
      port = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "/dev/serial/by-id/usb-Silicon_Labs_Sonoff_Zigbee_3.0_USB_Dongle_Plus-if00-port0";
        description = "Serial device path or network coordinator address (e.g. 'tcp://192.0.2.0:8485').";
      };

      adapter = mkOption {
        type = types.nullOr (types.enum ["zstack" "deconz" "ember" "zigate"]);
        default = null;
        description = "Adapter driver type to use (leave null for auto-detection).";
      };

      baudrate = mkOption {
        type = types.nullOr types.int;
        default = null;
        example = 115200;
        description = "Serial baud rate (e.g. 115200 for ember/Silicon Labs).";
      };

      rtscts = mkOption {
        type = types.nullOr types.bool;
        default = null;
        description = "Hardware flow control (RTS/CTS).";
      };
    };

    networkKey = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/network_key".path;
      description = "Path to the sops-managed secret file containing the Zigbee network key.";
    };

    settings = mkOption {
      inherit (yaml) type;
      default = {};
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Merged and serialized into `/app/data/configuration.yaml` via `settingsFile`.
        Note: Zigbee2MQTT automatically modifies `configuration.yaml` when pairing devices.
        If using declarative `settings`, configure `devices = "devices.yaml";` and `groups = "groups.yaml";`
        so pairing data is not overwritten on restarts.
        If this option is left empty ({}), Zigbee2MQTT manages its configuration dynamically in dataDir.

        <https://www.zigbee2mqtt.io/guide/configuration/>
      '';
    };

    settingsFile = mkOption {
      type = types.nullOr types.path;
      default =
        if cfg.settings != {}
        then yaml.generate "configuration.yaml" cfg.settings
        else null;
      description = "Generated configuration YAML file copied into Zigbee2MQTT data directory.";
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
          port = mkDefault "8080";
          subdomain = mkDefault "z2m";
          healthPath = mkDefault "/";
        };

      stack-files =
        optional (cfg.settingsFile != null) "${cfg.settingsFile}:${dataDir}/configuration.yaml:0644";

      stack-secrets =
        optionalAttrs (cfg.mqtt.password != null) {
          "mqtt_password" = {
            source = cfg.mqtt.password;
            type = "env";
            target = "ZIGBEE2MQTT_CONFIG_MQTT_PASSWORD";
          };
        }
        // optionalAttrs (cfg.networkKey != null) {
          "network_key" = {
            source = cfg.networkKey;
            type = "env";
            target = "ZIGBEE2MQTT_CONFIG_ADVANCED_NETWORK_KEY";
          };
        };

      containerConfig = {
        image = "docker.io/koenkk/zigbee2mqtt:${cfg.imageVersion}";

        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
        healthStartupRetries = 20;

        volumes = [
          "${dataDir}:/app/data:rw"
        ];

        inherit (cfg) devices;
        addGroups = ["keep-groups"];

        environments =
          {
            ZIGBEE2MQTT_DATA = "/app/data";
            ZIGBEE2MQTT_CONFIG_FRONTEND_ENABLED = "true";
            ZIGBEE2MQTT_CONFIG_FRONTEND_PORT = appCfg.meta.port;
            ZIGBEE2MQTT_CONFIG_MQTT_SERVER = cfg.mqtt.server;
            ZIGBEE2MQTT_CONFIG_MQTT_BASE_TOPIC = cfg.mqtt.baseTopic;
            ZIGBEE2MQTT_CONFIG_HOMEASSISTANT_ENABLED = boolToString cfg.homeassistant;
          }
          // optionalAttrs (appCfg.meta.externalUrl != "") {
            ZIGBEE2MQTT_CONFIG_FRONTEND_URL = appCfg.meta.externalUrl;
          }
          // optionalAttrs (cfg.mqtt.user != null) {
            ZIGBEE2MQTT_CONFIG_MQTT_USER = cfg.mqtt.user;
          }
          // optionalAttrs (cfg.serial.port != null) {
            ZIGBEE2MQTT_CONFIG_SERIAL_PORT = cfg.serial.port;
          }
          // optionalAttrs (cfg.serial.adapter != null) {
            ZIGBEE2MQTT_CONFIG_SERIAL_ADAPTER = cfg.serial.adapter;
          }
          // optionalAttrs (cfg.serial.baudrate != null) {
            ZIGBEE2MQTT_CONFIG_SERIAL_BAUDRATE = toString cfg.serial.baudrate;
          }
          // optionalAttrs (cfg.serial.rtscts != null) {
            ZIGBEE2MQTT_CONFIG_SERIAL_RTSCTS = boolToString cfg.serial.rtscts;
          };
      };
    };
  };
}
