# Stack docs: <https://grafana.com/docs/loki/latest/>
{
  config,
  lib,
  pkgs,
  stackCommon,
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
      default = "3.7.3";
      description = "The specific container image tag/version to deploy.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "local-config.yaml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://grafana.com/docs/loki/latest/configure/>
      '';
    };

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
    hmStacks.common.lokiUrl = mkDefault appCfg.meta.internalUrl;

    hmStacks.${stack}.settingsFile = mkDefault (import ./settings-local-config.nix lib appCfg stackCommon);

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          ip = mkDefault "${config.hmStacks.traefik.network.subnet}.13";
          port = mkDefault "3100";
          healthPath = mkDefault "/ready";
          metricsPort = mkDefault "3100";
        };

      unitConfig = {
        Wants = "network-online.target";
        After = "network-online.target";
      };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/local-config.yaml"
      ];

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
          then "${stackCommon.grafanaUrl}/d/${stack}"
          else "";
      };
    };
  };
}
