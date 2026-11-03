# Stack docs: <https://zwave-js.github.io/zwave-js-ui>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "zwave-js-ui";
  stackMeta = {
    displayName = "Z-Wave JS UI";
    group = "Automation";
    description = "Z-Wave control panel and MQTT gateway";
  };

  mqttUser = "${stack}_mqtt_user";

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  mqttCfg = config.virtualisation.quadlet.containers.mosquitto;
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/zwavejs/zwave-js-ui
    imageVersion = mkOption {
      type = types.str;
      default = "11.25.2";
      description = "The specific container image tag/version to deploy.";
    };

    wsPort = mkOption {
      type = types.nullOr types.port;
      default = 3000;
      description = "WebSocket server port for Home Assistant integration. Set to null to disable exposing on host.";
    };

    serialPort = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "/dev/serial/by-id/usb-0658_0200-if00";
      description = "Path to the host Z-Wave USB adapter device.";
    };

    devices = mkOption {
      type = types.listOf types.str;
      default = optional (cfg.serialPort != null) "${cfg.serialPort}:${cfg.serialPort}";
      description = "List of host USB serial devices to pass to container (e.g. ['/dev/serial/by-id/...:/dev/zwave']).";
    };

    sessionSecret = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/session_secret".path;
      description = "Path to the sops-managed secret file containing the web UI session secret.";
    };

    securityKeys = {
      s2Unauthenticated = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/s2_unauthenticated".path;
        description = "Path to secret containing the S2 Unauthenticated key (32 hex characters).";
      };

      s2Authenticated = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/s2_authenticated".path;
        description = "Path to secret containing the S2 Authenticated key (32 hex characters).";
      };

      s2AccessControl = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/s2_access_control".path;
        description = "Path to secret containing the S2 Access Control key (32 hex characters).";
      };

      s0Legacy = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/s0_legacy".path;
        description = "Path to secret containing the S0 Legacy key (32 hex characters).";
      };
    };

    mqtt = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to enable the MQTT gateway in Z-Wave JS UI.";
      };

      host = mkOption {
        type = types.str;
        default = "mosquitto";
        description = "MQTT broker hostname or IP address.";
      };

      port = mkOption {
        type = types.port;
        default = toInt (mqttCfg.meta.port or "1883");
        description = "MQTT broker port.";
      };

      user = mkOption {
        type = types.nullOr types.str;
        default = mqttUser;
        description = "MQTT username.";
      };

      password = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/mqtt_password".path;
        description = "Path to the secret file containing the MQTT password.";
      };

      prefix = mkOption {
        type = types.str;
        default = "zwave";
        description = "Base MQTT topic prefix.";
      };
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
          port = mkDefault "8091";
          subdomain = mkDefault "zwave";
          icon = mkDefault "z-wave-js-ui";
          healthPath = mkDefault "/health";
        };

      stack-secrets =
        optionalAttrs (cfg.sessionSecret != null) {
          "session_secret" = {
            source = cfg.sessionSecret;
            type = "env";
            target = "SESSION_SECRET";
          };
        }
        // optionalAttrs (cfg.securityKeys.s2Unauthenticated != null) {
          "s2_unauthenticated" = {
            source = cfg.securityKeys.s2Unauthenticated;
            type = "env";
            target = "S2_UNAUTHENTICATED";
          };
        }
        // optionalAttrs (cfg.securityKeys.s2Authenticated != null) {
          "s2_authenticated" = {
            source = cfg.securityKeys.s2Authenticated;
            type = "env";
            target = "S2_AUTHENTICATED";
          };
        }
        // optionalAttrs (cfg.securityKeys.s2AccessControl != null) {
          "s2_access_control" = {
            source = cfg.securityKeys.s2AccessControl;
            type = "env";
            target = "S2_ACCESS_CONTROL";
          };
        }
        // optionalAttrs (cfg.securityKeys.s0Legacy != null) {
          "s0_legacy" = {
            source = cfg.securityKeys.s0Legacy;
            type = "env";
            target = "S0_LEGACY";
          };
        }
        // optionalAttrs (cfg.mqtt.enable && cfg.mqtt.password != null) {
          "mqtt_password" = {
            source = cfg.mqtt.password;
            type = "env";
            target = "MQTT_PASSWORD";
          };
        };

      containerConfig = {
        image = "docker.io/zwavejs/zwave-js-ui:${cfg.imageVersion}";

        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        publishPorts = optional (cfg.wsPort != null) "${toString cfg.wsPort}:3000";

        volumes = [
          "${dataDir}:/usr/src/app/store:rw"
        ];

        inherit (cfg) devices;
        addGroups = ["keep-groups"];

        environments =
          {
            WS_SERVER = "true";
            WS_PORT = toString cfg.wsPort;
          }
          // optionalAttrs (cfg.serialPort != null) {
            ZWAVE_PORT = cfg.serialPort;
          }
          // optionalAttrs cfg.mqtt.enable ({
              MQTT_HOST = cfg.mqtt.host;
              MQTT_PORT = toString cfg.mqtt.port;
              MQTT_PREFIX = cfg.mqtt.prefix;
            }
            // optionalAttrs (cfg.mqtt.user != null) {
              MQTT_USER = cfg.mqtt.user;
            });
      };
    };
  };
}
