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
  stackMetadata = {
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
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.str;
      default = "9090";
      description = "The internal container port exposed to the reverse proxy or network.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "prometheus.yml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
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
    hmStacks.common.prometheusUrl = mkDefault appCfg.traefik-ext.internalUrl;

    hmStacks.${stack} = {
      settingsFile = let
        defaultSettings = import ./settings-prometheus.nix;
      in {
        global = mkDefault defaultSettings.global;
        scrape_configs = mkDefault defaultSettings.scrape_configs;
      };
      settingsRulesFile = mkDefault {};
    };

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      stack-files = [
        "${cfg.settingsFile}:${configDir}/prometheus.yml"
        "${cfg.settingsRulesFile}:${configDir}/rules.yml"
      ];

      containerConfig =
        {
          image = "docker.io/prom/prometheus:${cfg.imageVersion}";

          # Use keep-id to map host user (1000:100) to container user (1000:100)
          userns = "keep-id";
          user = "1000:100";

          volumes = [
            "${dataDir}:/prometheus:rw"
            "${configDir}:/etc/prometheus:rw"
          ];

          # web.enable-remote-write-receiver is needed for alloy or otelcol to send metrics to prometheus
          exec = "--config.file=/etc/prometheus/prometheus.yml --web.enable-remote-write-receiver --storage.tsdb.retention.time=14d";
        }
        // lib.optionalAttrs config.hmStacks.traefik.enable {
          networks = ["${config.hmStacks.traefik.network.name}:ip=${config.hmStacks.traefik.network.subnet}.14"];
        };

      traefik-ext = {
        enable = true;
        inherit (cfg) port;
      };

      homepage-ext = {
        enable = true;
      };

      gatus-ext = {
        enable = true;
        endpoint = "/-/ready";
        conditions = [
          "[STATUS] == 200"
          "[BODY] == Prometheus Server is Ready."
        ];
      };
    };
  };
}
