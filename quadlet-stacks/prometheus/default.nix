# Stack docs: <https://prometheus.io/docs/introduction/overview/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "prometheus";
  stackMeta = {
    displayName = "Prometheus";
    group = "Observability";
    description = "Collects and stores time-series monitoring metrics";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/prom/prometheus
    imageVersion = mkOption {
      type = types.str;
      default = "v3.15.1";
      description = "The specific container image tag/version to deploy.";
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "prometheus.yml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://prometheus.io/docs/prometheus/latest/configuration/configuration/>
      '';
    };

    rules = mkSettingsOption {
      format = yaml;
      fileName = "rules.yml";
      description = ''
        Prometheus alerting rules configuration structure.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/>
      '';
    };

    hostAlertTier = mkOption {
      type = types.enum [5 4 3 2 0];
      default = 5;
      description = "Alert promotion/demotion tier (5, 4, 3, 2, 0) for host resource alerting rules.";
    };

    pipelineAlertTier = mkOption {
      type = types.enum [5 4 3 2 0];
      default = 5;
      description = "Alert promotion/demotion tier (5, 4, 3, 2, 0) for Alloy/Loki log pipeline health rules.";
    };

    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./grafana_pipeline_metrics_dashboard.json) ./grafana_pipeline_metrics_dashboard.json;
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.common.prometheusUrl = mkDefault appCfg.meta.internalUrl;

    hmStacks.${stack} = {
      settings = let
        defaultSettings = import ./settings-prometheus.nix;
      in
        {
          global = mkDefault defaultSettings.global;
          scrape_configs = mkDefault defaultSettings.scrape_configs;
        }
        // lib.optionalAttrs (stackCommon.alertmanagerUrl != null) {
          rule_files = mkDefault ["/etc/prometheus/rules.yml"];
          alerting = mkDefault {
            alertmanagers = [
              {
                static_configs = [
                  {
                    targets = [
                      (replaceStrings ["http://" "https://"] ["" ""] stackCommon.alertmanagerUrl)
                    ];
                  }
                ];
              }
            ];
          };
        };
      rules = mkDefault (import ./settings-rules.nix {inherit cfg;});
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          port = mkDefault "9090";
          metricsPort = mkDefault "9090";
          ip = mkDefault "${config.hmStacks.traefik.network.subnet}.14";
          healthPath = mkDefault "/-/ready";
          healthConditions = [
            "[STATUS] == 200"
            "[BODY] == Prometheus Server is Ready."
          ];
        };

      stack-files = [
        "${cfg.settings}:${configDir}/prometheus.yml"
        "${cfg.rules}:${configDir}/rules.yml"
      ];

      containerConfig = {
        image = "docker.io/prom/prometheus:${cfg.imageVersion}";

        # Use keep-id to map host user (1000:100) to container user (1000:100)
        userns = "keep-id";
        user = "1000:100";

        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        volumes = [
          "${dataDir}:/prometheus:rw"
          "${configDir}:/etc/prometheus:rw"
        ];

        # web.enable-remote-write-receiver is needed for alloy or otelcol to send metrics to prometheus
        exec = "--config.file=/etc/prometheus/prometheus.yml --web.enable-remote-write-receiver --storage.tsdb.retention.time=14d";
      };
    };
  };
}
