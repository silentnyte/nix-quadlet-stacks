# Stack docs: <https://grafana.com/docs/loki/latest/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "loki";
  stackMeta = {
    displayName = "Loki";
    group = "Observability";
    description = "Aggregates and queries system application logs";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/grafana/loki
    imageVersion = mkOption {
      type = types.str;
      default = "3.7.11";
      description = "The specific container image tag/version to deploy.";
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "local-config.yaml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://grafana.com/docs/loki/latest/configure/>
      '';
    };

    rules = mkSettingsOption {
      format = yaml;
      fileName = "rules.yml";
      description = ''
        Loki Ruler LogQL alerting rules configuration structure.
        Serialized to YAML and mounted via `stack-files` into `/etc/loki/rules/fake/rules.yml`.
        Override with a custom path to supply an external file.

        <https://grafana.com/docs/loki/latest/alert/>
      '';
    };

    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = [
        ./grafana_logs_dashboard.json
      ];
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };

    openobserveDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./o2_dashboard.json) ./o2_dashboard.json;
      description = "List of OpenObserve dashboard JSON files to provision for this stack.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.common.lokiUrl = mkDefault appCfg.meta.internalUrl;

    hmStacks.${stack} = {
      settings = mkDefault (import ./settings-local-config.nix {inherit lib appCfg stackCommon;});
      rules = mkDefault (import ./settings-rules.nix {inherit lib stackCommon;});
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          ip = mkDefault "${config.hmStacks.traefik.network.subnet}.13";
          port = mkDefault "3100";
          healthPath = mkDefault "/ready";
          metricsPort = mkDefault "3100";
        };

      unitConfig = {
        Wants = "network-online.target";
        After = "network-online.target";
      };

      stack-files =
        [
          "${cfg.settings}:${configDir}/local-config.yaml"
        ]
        ++ optional (stackCommon.alertmanagerUrl != null) "${cfg.rules}:${configDir}/rules/fake/rules.yml";

      authelia-ext.enable = true;

      containerConfig = {
        image = "docker.io/grafana/loki:${cfg.imageVersion}";

        # Use keep-id to map host user (1000:100) to container user (1000:100)
        userns = "keep-id";
        user = "1000:100";

        healthCmd = null;

        volumes = [
          "${dataDir}:/loki:rw"
          "${configDir}:/etc/loki:rw"
        ];

        exec = "-config.file=/etc/loki/local-config.yaml";
      };

      homepage-ext = {
        hideVisitURL = stackCommon.grafanaUrl == null;
        href =
          if stackCommon.grafanaUrl != null
          then "${stackCommon.grafanaUrl}/d/logs-system"
          else "";
      };
    };
  };
}
