# Stack docs: <https://zwave-js.github.io/zwave-js-ui>
{
  config,
  lib,
  pkgs,
  stackCommon,
  systemInfo,
  ...
}:
with lib; let
  stack = "zwave-js-ui";
  stackMeta = {
    displayName = "Z-Wave JS UI";
    group = "Automation";
    description = "Z-Wave control panel and MQTT gateway";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  mqttCfg = config.virtualisation.quadlet.containers.mosquitto;
  dataDir = "${stackCommon.stacksDataDir}/${stack}";

  json = pkgs.formats.json {};

  provisionSettingsScript = pkgs.callPackage ./provision-settings.nix {
    inherit cfg dataDir;
  };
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
      default = optional (cfg.serialPort != null && hasPrefix "/dev/" cfg.serialPort) "${cfg.serialPort}:${cfg.serialPort}";
      description = "List of host USB serial devices to pass to container (e.g. ['/dev/serial/by-id/...:/dev/zwave']). Defaults to serialPort when it is a local /dev path.";
    };

    defaultUsername = mkOption {
      type = types.nullOr types.str;
      default = systemInfo.adminUser.userName;
      description = "Default username for Z-Wave JS UI web control panel when authentication is enabled (DEFAULT_USERNAME).";
    };

    defaultPassword = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/default_password".path;
      description = "Path to secret file containing the default password for Z-Wave JS UI when authentication is enabled (DEFAULT_PASSWORD).";
    };

    sessionSecret = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/session_secret".path;
      description = "Path to the sops-managed secret file containing the web UI session secret (SESSION_SECRET).";
    };

    securityKeys = {
      s0Legacy = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/s0_legacy".path;
        description = "Path to secret containing the S0 Legacy key (32 hex characters).";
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

      s2Unauthenticated = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/s2_unauthenticated".path;
        description = "Path to secret containing the S2 Unauthenticated key (32 hex characters).";
      };

      lrS2Authenticated = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/lr_s2_authenticated".path;
        description = "Path to secret containing the Long Range S2 Authenticated key (32 hex characters).";
      };

      lrS2AccessControl = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/lr_s2_access_control".path;
        description = "Path to secret containing the Long Range S2 Access Control key (32 hex characters).";
      };
    };

    trustProxy = mkOption {
      type = types.str;
      default = "1";
      description = "Configures Express trust proxy setting. Accepts hop count ('1'), CIDRs, or presets like 'loopback,linklocal,uniquelocal'. Avoid 'true' which triggers ERR_ERL_PERMISSIVE_TRUST_PROXY.";
    };

    mqtt = {
      enable = mkOption {
        type = types.bool;
        default = cfg.mqtt.password != null;
        description = "Whether to enable MQTT gateway functionality in Z-Wave JS UI. Defaults to true when mqtt.password is configured.";
      };

      name = mkOption {
        type = types.str;
        default = "zwave";
        description = "A unique name that identifies the Gateway when connecting to the MQTT broker.";
      };

      discoveryPrefix = mkOption {
        type = types.str;
        default = "zwavejs2mqtt_";
        description = "Prefix used for MQTT Discovery unique_id of entities (UID_DISCOVERY_PREFIX).";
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
        default = "mqtt_user";
        description = "MQTT username.";
      };

      password = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/mqtt_user_password".path;
        description = "Path to the secret file containing the MQTT password.";
      };

      prefix = mkOption {
        type = types.str;
        default = "zwave";
        description = "Base MQTT topic prefix where all values are published.";
      };
    };

    settings = mkOption {
      inherit (json) type;
      default = {};
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are merged and provided to the container via `settingsFile`.

        <https://zwave-js.github.io/zwave-js-ui/#/guide/settings>
      '';
    };

    settingsFile = mkOption {
      type = types.path;
      description = "Generated configuration JSON file for ${stackMeta.displayName}.";
      default = json.generate "settings.json" cfg.settings;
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
    hmStacks.${stack}.settings = import ./settings-config.nix lib cfg;

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "8091";
          subdomain = mkDefault "zwave";
          icon = mkDefault "z-wave-js-ui";
          healthPath = mkDefault "/health/";
        };

      serviceConfig.ExecStartPre = [
        (getExe provisionSettingsScript)
      ];

      stack-secrets =
        optionalAttrs (cfg.sessionSecret != null) {
          "session_secret" = {
            source = cfg.sessionSecret;
            type = "env";
            target = "SESSION_SECRET";
          };
        }
        // optionalAttrs (cfg.defaultPassword != null) {
          "default_password" = {
            source = cfg.defaultPassword;
            type = "env";
            target = "DEFAULT_PASSWORD";
          };
        }
        // optionalAttrs (cfg.securityKeys.s2Unauthenticated != null) {
          "s2_unauthenticated" = {
            source = cfg.securityKeys.s2Unauthenticated;
            type = "env";
            target = "KEY_S2_Unauthenticated";
          };
        }
        // optionalAttrs (cfg.securityKeys.s2Authenticated != null) {
          "s2_authenticated" = {
            source = cfg.securityKeys.s2Authenticated;
            type = "env";
            target = "KEY_S2_Authenticated";
          };
        }
        // optionalAttrs (cfg.securityKeys.s2AccessControl != null) {
          "s2_access_control" = {
            source = cfg.securityKeys.s2AccessControl;
            type = "env";
            target = "KEY_S2_AccessControl";
          };
        }
        // optionalAttrs (cfg.securityKeys.s0Legacy != null) {
          "s0_legacy" = {
            source = cfg.securityKeys.s0Legacy;
            type = "env";
            target = "KEY_S0_Legacy";
          };
        }
        // optionalAttrs (cfg.securityKeys.lrS2Authenticated != null) {
          "lr_s2_authenticated" = {
            source = cfg.securityKeys.lrS2Authenticated;
            type = "env";
            target = "KEY_LR_S2_Authenticated";
          };
        }
        // optionalAttrs (cfg.securityKeys.lrS2AccessControl != null) {
          "lr_s2_access_control" = {
            source = cfg.securityKeys.lrS2AccessControl;
            type = "env";
            target = "KEY_LR_S2_AccessControl";
          };
        };

      containerConfig = {
        image = "docker.io/zwavejs/zwave-js-ui:${cfg.imageVersion}";

        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        publishPorts = optional (cfg.wsPort != null) "127.0.0.1:${toString cfg.wsPort}:3000";

        volumes = [
          "${dataDir}:/usr/src/app/store:rw"
        ];

        inherit (cfg) devices;
        addGroups = ["keep-groups"];

        environments =
          {
            PORT = appCfg.meta.port;
            TRUST_PROXY = cfg.trustProxy;
          }
          // optionalAttrs (cfg.defaultUsername != null) {
            DEFAULT_USERNAME = cfg.defaultUsername;
          }
          // optionalAttrs (cfg.serialPort != null) {
            ZWAVE_PORT = cfg.serialPort;
          }
          // optionalAttrs cfg.mqtt.enable (
            optionalAttrs (cfg.mqtt.name != null) {
              MQTT_NAME = cfg.mqtt.name;
            }
            // optionalAttrs (cfg.mqtt.discoveryPrefix != null) {
              UID_DISCOVERY_PREFIX = cfg.mqtt.discoveryPrefix;
            }
          );
      };
    };
  };
}
