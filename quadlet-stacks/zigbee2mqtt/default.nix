# Stack docs: <https://www.zigbee2mqtt.io/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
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
      server = mkOption {
        type = types.str;
        default = "mqtt://mosquitto:${mqttCfg.meta.port or "1883"}";
        description = "MQTT broker connection URL.";
      };

      user = mkOption {
        type = types.nullOr types.str;
        default = "iot_client";
        description = "MQTT username for broker authentication.";
      };

      password = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = literalExpression ''config.sops.secrets."mosquitto/iot_client_password".path'';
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
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "configuration.yaml";
      default = {};
      description = ''
        Structured configuration settings for ${stackMeta.displayName} (e.g. `mqtt.base_topic`, `serial.adapter`, `serial.baudrate`, `serial.rtscts`).
        Merged and serialized into `/app/data/configuration.yaml` via `stack-files`.
        Note: Zigbee2MQTT automatically modifies `configuration.yaml` when pairing devices.
        If using declarative `settings`, configure `devices = "devices.yaml";` and `groups = "groups.yaml";`
        so pairing data is not overwritten on restarts.
        If this option is left empty ({}), Zigbee2MQTT manages its configuration dynamically in dataDir.

        <https://www.zigbee2mqtt.io/guide/configuration/>
      '';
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

      authelia-ext.enable = true;

      stack-files =
        optional (!(cfg.settings.__empty or false)) "${cfg.settings}:${dataDir}/configuration.yaml";

      stack-secrets = optionalAttrs (cfg.mqtt.password != null) {
        "mqtt_password" = {
          source = cfg.mqtt.password;
          type = "env";
          target = "ZIGBEE2MQTT_CONFIG_MQTT_PASSWORD";
        };
      };

      containerConfig = {
        image = mkDefault "docker.io/koenkk/zigbee2mqtt:2.14.4";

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
            ZIGBEE2MQTT_CONFIG_HOMEASSISTANT_ENABLED = boolToString cfg.homeassistant;
          }
          # Preserve legacy "zigbee" base topic default unless explicitly set in `settings.mqtt.base_topic`
          // optionalAttrs (!(isAttrs cfg.settings && cfg.settings ? mqtt && cfg.settings.mqtt ? base_topic)) {
            ZIGBEE2MQTT_CONFIG_MQTT_BASE_TOPIC = mkDefault "zigbee";
          }
          // optionalAttrs (appCfg.meta.externalUrl != "") {
            ZIGBEE2MQTT_CONFIG_FRONTEND_URL = appCfg.meta.externalUrl;
          }
          // optionalAttrs (cfg.mqtt.user != null) {
            ZIGBEE2MQTT_CONFIG_MQTT_USER = cfg.mqtt.user;
          }
          // optionalAttrs (cfg.serial.port != null) {
            ZIGBEE2MQTT_CONFIG_SERIAL_PORT = cfg.serial.port;
          };
      };
    };
  };
}
