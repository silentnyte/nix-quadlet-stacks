# Stack docs: <https://mosquitto.org/documentation/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "mosquitto";
  stackMeta = {
    displayName = "Eclipse Mosquitto";
    group = "Automation";
    description = "Lightweight MQTT message broker for IoT and home automation";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/library/eclipse-mosquitto
    imageVersion = mkOption {
      type = types.str;
      default = "2.1.2";
      description = "The specific container image tag/version to deploy.";
    };

    websocketPort = mkOption {
      type = types.nullOr types.port;
      default = null;
      description = "Optional port for MQTT over WebSockets.";
    };

    allowAnonymous = mkOption {
      type = types.bool;
      default = cfg.password == null;
      description = "Whether to allow anonymous connections without authentication.";
    };

    password = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/passwords".path;
      description = "Path to a sops-managed password file containing Mosquitto credentials.";
    };

    settings = mkOption {
      type = types.lines;
      default = ''
        listener ${appCfg.meta.port}
        allow_anonymous ${boolToString cfg.allowAnonymous}
        persistence true
        persistence_location /mosquitto/data/
        ${optionalString (cfg.password != null) "password_file /run/secrets/password_file"}
        ${optionalString (cfg.websocketPort != null) ''
          listener ${toString cfg.websocketPort}
          protocol websockets
        ''}
      '';
      description = "Raw configuration content for mosquitto.conf.";
    };

    settingsFile = mkOption {
      type = types.path;
      default = pkgs.writeText "mosquitto.conf" cfg.settings;
      description = "Path to the mosquitto.conf configuration file.";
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
          port = mkDefault "1883";
          subdomain = mkDefault "mqtt";
          healthPath = mkDefault "";
        };

      traefik-ext.enable = false;

      homepage-ext = {
        hideVisitURL = true;
      };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/mosquitto.conf"
      ];

      stack-secrets = mkIf (cfg.password != null) {
        "password_file" = {
          source = cfg.password;
        };
      };

      containerConfig = {
        image = "docker.io/library/eclipse-mosquitto:${cfg.imageVersion}";

        healthCmd = "mosquitto_sub -t '$$SYS/broker/uptime' -C 1 -E -i healthcheck -W 3";
        healthInterval = "60s";

        publishPorts =
          ["${appCfg.meta.port}:1883"]
          ++ optional (cfg.websocketPort != null) "${toString cfg.websocketPort}:${toString cfg.websocketPort}";

        volumes = [
          "${dataDir}:/mosquitto/data:rw"
          "${configDir}/mosquitto.conf:/mosquitto/config/mosquitto.conf:ro"
        ];
      };
    };
  };
}
