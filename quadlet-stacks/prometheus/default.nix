# Stack docs: <https://prometheus.io/docs/introduction/overview/>
{
  config,
  lib,
  pkgs,
  stackCommon,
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
      default = "v3.13.1";
      description = "The specific container image tag/version to deploy.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "prometheus.yml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://prometheus.io/docs/prometheus/latest/configuration/configuration/>
      '';
    };

    settingsRulesFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "rules.yml";
      description = ''
        Prometheus alerting rules (rules.yml).
        <https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.common.prometheusUrl = mkDefault appCfg.meta.internalUrl;

    hmStacks.${stack} = {
      settingsFile = let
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
      settingsRulesFile = mkDefault (import ./settings-rules.nix);
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "9090";
          ip = mkDefault "${config.hmStacks.traefik.network.subnet}.14";
          healthPath = mkDefault "/-/ready";
          healthConditions = [
            "[STATUS] == 200"
            "[BODY] == Prometheus Server is Ready."
          ];
        };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/prometheus.yml"
        "${cfg.settingsRulesFile}:${configDir}/rules.yml"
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
