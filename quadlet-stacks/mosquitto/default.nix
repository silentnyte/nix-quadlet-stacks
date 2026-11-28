# Stack docs: <https://mosquitto.org/documentation/>
{
  config,
  lib,
  stackCommon,
  mkSettingsOption,
  linesFormat,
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
      default = "2.1.2-alpine";
      description = "The specific container image tag/version to deploy.";
    };

    websocketPort = mkOption {
      type = types.nullOr types.port;
      default = null;
      example = 9001;
      description = "Optional port for MQTT over WebSockets.";
    };

    allowAnonymous = mkOption {
      type = types.bool;
      default = cfg.clientPasswords == null;
      description = "Whether to allow anonymous connections without authentication.";
    };

    clientPasswords = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/client_passwords".path;
      description = "Path to a sops-managed password_file containing Mosquitto credentials.";
    };

    settings = mkSettingsOption {
      format = linesFormat;
      fileName = "mosquitto.conf";
      default = ''
        listener ${appCfg.meta.port}
        allow_anonymous ${boolToString cfg.allowAnonymous}
        persistence true
        persistence_location /mosquitto/data/
        ${optionalString (cfg.clientPasswords != null) "password_file /run/secrets/client_passwords"}
        ${optionalString (cfg.websocketPort != null) ''
          listener ${toString cfg.websocketPort}
          protocol websockets
        ''}
      '';
      description = "Configuration content for mosquitto.conf. Mounted via stack-files. Override with a custom path to supply an external file.";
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

      traefik-ext = {
        # Only expose the optional WebSocket listener via Traefik; raw MQTT (1883) uses publishPorts
        enable = mkDefault (cfg.websocketPort != null);
        port = mkIf (cfg.websocketPort != null) (mkDefault (toString cfg.websocketPort));
      };

      homepage-ext = {
        hideVisitURL = true;
      };

      stack-files = [
        "${cfg.settings}:${configDir}/mosquitto.conf"
      ];

      stack-secrets = mkIf (cfg.clientPasswords != null) {
        "client_passwords" = {
          source = cfg.clientPasswords;
        };
      };

      containerConfig = {
        image = "docker.io/library/eclipse-mosquitto:${cfg.imageVersion}";

        userns = "keep-id";
        user = "1000:100";

        # Avoid `nc -z` TCP connect probes, which trigger per-minute connect/disconnect log spam
        # healthCmd = "nc -z -w 3 127.0.0.1 ${appCfg.meta.port} || exit 1";
        healthCmd = "netstat -lnt | grep -q ':${appCfg.meta.port} '";
        healthInterval = "60s";

        publishPorts = ["${appCfg.meta.port}:1883"];

        volumes = [
          "${dataDir}:/mosquitto/data:rw"
          "${configDir}:/mosquitto/config:rw"
        ];

        # Keep mosquitto on traefik-proxy for sibling IoT DNS when traefik-ext isn't already adding it
        networks = mkIf (config.hmStacks.traefik.enable && !appCfg.traefik-ext.enable) [config.hmStacks.traefik.network.name];
      };
    };
  };
}
