# Stack docs: <https://grafana.com/docs/alloy/latest/>
{
  config,
  lib,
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
      default = "v1.23.0";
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

    scrapeNodeExporter = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to scrape host Prometheus Node Exporter metrics on `host.containers.internal:9100`.";
    };

    hostLogging = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to scrape host systemd and kernel journal logs alongside container logs.";
      };

      alertTier = mkOption {
        type = types.enum [5 4 3 2 0];
        default = 5;
        description = "Default alert promotion/demotion tier (5, 4, 3, 2, 0) for host systemd and kernel logs.";
      };

      unitAlertTiers = mkOption {
        type = types.attrsOf (types.enum [5 4 3 2 0]);
        default = {};
        example = {
          "nix-gc" = 0;
          "cups" = 0;
          "borgbackup-local" = 3;
        };
        description = "Per-unit `service_name` regex/name overrides for host log alert tiers (5, 4, 3, 2, 0).";
      };
    };

    extraDropPatterns = mkOption {
      type = types.listOf types.str;
      default = [];
      example = [".*routine background sync.*"];
      description = "Additional regex patterns dropped in Alloy `loki.process` to suppress noisy log lines.";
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
    loggingContainers =
      filterAttrs (
        _: container: container.alloy-ext.loggingEnable
      )
      config.virtualisation.quadlet.containers;

    # Compute list of container names that actually have logging enabled
    loggingContainerNames = mapAttrsToList (containerName: _c: containerName) loggingContainers;

    # Create a regex to match only the precisely explicitly enabled containers
    loggingContainerRegex =
      if loggingContainerNames == []
      then "_NONE_ENABLED_"
      else builtins.concatStringsSep "|" (map lib.escapeRegex loggingContainerNames);

    # Group enabled logging containers by resolved meta.alertTier ("0"-"3")
    containersByTier =
      foldlAttrs (
        acc: containerName: container: let
          t = toString container.meta.alertTier;
        in
          acc // {${t} = (acc.${t} or []) ++ [containerName];}
      ) {}
      loggingContainers;

    containerTierRegexes = mapAttrs (_: names: builtins.concatStringsSep "|" (map lib.escapeRegex names)) containersByTier;

    traefikAlertTier = toString (config.virtualisation.quadlet.containers.traefik.meta.alertTier or 5);
    blockyAlertTier = toString (config.virtualisation.quadlet.containers.blocky.meta.alertTier or 5);
    anchoredUnitTierKeys = filter (k: hasPrefix "^" k || hasSuffix "$" k) (attrNames cfg.hostLogging.unitAlertTiers);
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
      {
        assertion = anchoredUnitTierKeys == [];
        message = "hmStacks.alloy.hostLogging.unitAlertTiers keys are already full-string anchored; remove leading '^' or trailing '$' from: ${concatStringsSep ", " anchoredUnitTierKeys}.";
      }
    ];

    hmStacks.${stack}.settings = mkDefault (
      import ./settings-config-journal.nix {
        inherit lib cfg stackCommon loggingContainerRegex containerTierRegexes traefikAlertTier blockyAlertTier appCfg;
      }
    );

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          port = mkDefault "12345";
          subdomain = mkDefault "${stack}.${stackCommon.subdomain}";
          healthPath = mkDefault "/-/ready";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY] == Alloy is ready."
          ];
          # Self-scraped in-memory via prometheus.exporter.self (avoids socket-proxy dependency and duplicate series)
          socketProxy = mkDefault true;
        };

      socket-proxy-ext = {
        targetLocation = "/run/podman/podman.sock";
        permissions.GET = with config.hmStacks.socket-proxy.sections; [
          containers
          networks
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
          OTEL_RESOURCE_ATTRIBUTES = "host.name=${stackCommon.hostName}";
          JOURNAL_MAX_PRIORITY = "6";
        };

        exec = "run --server.http.listen-addr=0.0.0.0:${appCfg.meta.port} --storage.path=/var/lib/alloy/data --disable-reporting=true /etc/alloy/config.alloy";
      };
    };
  });
}
