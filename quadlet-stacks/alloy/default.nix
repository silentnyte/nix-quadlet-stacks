# Stack docs: <https://grafana.com/docs/alloy/latest/>
{
  config,
  osConfig,
  lib,
  systemInfo,
  stackCommon,
  mkSettingsOption,
  linesFormat,
  ...
}:
with lib; let
  stack = "alloy";
  stackMeta = {
    displayName = "Alloy";
    group = "Observability";
    description = "Collects, processes, and routes telemetry data";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/grafana/alloy
    imageVersion = mkOption {
      type = types.str;
      default = "v1.21.3";
      description = "The specific container image tag/version to deploy.";
    };

    openobserveToken = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/openobserve_token".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    scrapeBlockyQueryLogs = mkOption {
      type = types.bool;
      default = config.hmStacks.blocky.enable or false;
      description = "Whether to mount and scrape Blocky CSV query logs.";
    };

    scrapeTraefikAccessLogs = mkOption {
      type = types.bool;
      default = config.hmStacks.traefik.enable or false;
      description = "Whether to mount and scrape Traefik JSON access logs.";
    };

    settings = mkSettingsOption {
      format = linesFormat;
      fileName = "config.alloy";
      default = "";
      description = ''
        Structured configuration settings (Alloy syntax) for ${stackMeta.displayName}.
        Provided to the container via `stack-files`. Override with a custom path to supply an external file.

        <https://grafana.com/docs/alloy/latest/configure/>
      '';
    };
  };

  config = mkIf cfg.enable (let
    # Compute list of container names that actually have logging enabled
    loggingContainerNames = mapAttrsToList (containerName: _c: containerName) (
      filterAttrs (
        _: container: container.alloy-ext.loggingEnable
      )
      config.virtualisation.quadlet.containers
    );

    # Create a regex to match only the precisely explicitly enabled containers
    loggingContainerRegex =
      if loggingContainerNames == []
      then "_NONE_ENABLED_"
      else builtins.concatStringsSep "|" loggingContainerNames;
  in {
    assertions = [
      {
        assertion = (stackCommon.lokiUrl != null) || (stackCommon.prometheusUrl != null) || (stackCommon.openobserveUrl != null && cfg.openobserveToken != null);
        message = "Alloy requires either loki, prometheus or openobserve url (with openobserveToken) to be set.";
      }
      {
        assertion = !cfg.scrapeBlockyQueryLogs || (config.hmStacks.blocky.enable or false);
        message = "hmStacks.alloy.scrapeBlockyQueryLogs is enabled, but hmStacks.blocky.enable is false.";
      }
      {
        assertion = !cfg.scrapeTraefikAccessLogs || (config.hmStacks.traefik.enable or false);
        message = "hmStacks.alloy.scrapeTraefikAccessLogs is enabled, but hmStacks.traefik.enable is false.";
      }
    ];

    hmStacks.${stack}.settings = mkDefault (
      import ./settings-config-journal.nix {
        inherit lib cfg stackCommon systemInfo loggingContainerRegex osConfig appCfg;
      }
    );

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "12345";
          subdomain = mkDefault "${stack}.${systemInfo.subdomain}";
          healthPath = mkDefault "/-/ready";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY] == Alloy is ready."
          ];
          metricsPort = mkDefault "12345";
          socketProxy = mkDefault true;
        };

      socket-proxy-ext = {
        targetLocation = "/run/podman/podman.sock";
        permissions.GET = [
          config.hmStacks.socket-proxy.sections.containers
          config.hmStacks.socket-proxy.sections.networks
        ];
      };

      unitConfig = {
        Wants = concatStringsSep " " (
          (optional config.hmStacks.socket-proxy.enable "socket-proxy.service")
          ++ (optional config.hmStacks.loki.enable "loki.service")
          ++ (optional config.hmStacks.prometheus.enable "prometheus.service")
          # alertmanager is in a POD, so we depend on the POD service
          ++ (optional config.hmStacks.alertmanager.enable "alertmanager-pod.service")
          ++ (optional config.hmStacks.openobserve.enable "openobserve.service")
          ++ (optional cfg.scrapeBlockyQueryLogs "blocky.service")
          ++ (optional cfg.scrapeTraefikAccessLogs "traefik.service")
        );
        After = concatStringsSep " " (
          (optional config.hmStacks.socket-proxy.enable "socket-proxy.service")
          ++ (optional config.hmStacks.loki.enable "loki.service")
          ++ (optional config.hmStacks.prometheus.enable "prometheus.service")
          # alertmanager is in a POD, so we depend on the POD service
          ++ (optional config.hmStacks.alertmanager.enable "alertmanager-pod.service")
          ++ (optional config.hmStacks.openobserve.enable "openobserve.service")
          ++ (optional cfg.scrapeBlockyQueryLogs "blocky.service")
          ++ (optional cfg.scrapeTraefikAccessLogs "traefik.service")
        );
      };

      stack-secrets = mkIf (cfg.openobserveToken != null) {
        "openobserve_token" = {source = cfg.openobserveToken;};
      };

      stack-files = [
        "${cfg.settings}:${configDir}/config.alloy"
      ];

      containerConfig = {
        image = "docker.io/grafana/alloy:${cfg.imageVersion}";

        healthCmd = null;

        volumes =
          [
            "${configDir}:/etc/alloy:rw"
            "${dataDir}:/var/lib/alloy:rw"
            # Mount journal for reading Podman container logs
            "/var/log/journal:/var/log/journal:ro" # Persistent logs (Read-Only)
            "/run/systemd/journal:/run/systemd/journal:ro" # Runtime logs/socket (Read-Only)
            "/etc/machine-id:/etc/machine-id:ro" # Machine ID (Read-Only)
            # Socket mount is managed by socket-proxy-ext
          ]
          ++ optional cfg.scrapeBlockyQueryLogs "${stackCommon.stacksConfigDir}/blocky/logs:/var/log/blocky:ro"
          ++ optional cfg.scrapeTraefikAccessLogs "${stackCommon.stacksDataDir}/traefik/logs:/var/log/traefik:ro";

        # Preserve host vops's supplementary systemd-journal group to read 0640 /var/log/journal
        addGroups = ["keep-groups"];

        environments = {
          OTEL_RESOURCE_ATTRIBUTES = "host.name=${systemInfo.hostName}";
          JOURNAL_MAX_PRIORITY = "6";
        };

        exec = "run --server.http.listen-addr=0.0.0.0:${appCfg.meta.port} --storage.path=/var/lib/alloy/data --disable-reporting=true /etc/alloy/config.alloy";
      };
    };
  });
}
