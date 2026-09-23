# Stack docs: <https://github.com/containers/prometheus-podman-exporter#prometheus-podman-exporter>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "podman-exporter";
  stackMetadata = {
    displayName = "Podman Exporter";
    group = "Observability";
    description = "Exports Podman container metrics";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
in {
  # FIXME(podman-exporter): Unable to use docker-socket-proxy due to permissions issues
  # imports = [
  #   (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
  #     stack = name;
  #     targetLocation = "/run/podman/podman.sock";
  #   })
  # ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    metricsPort = mkOption {
      type = types.str;
      default = "9882";
      description = "The internal container port for metrics endpoint.";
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
    assertions = [
      {
        assertion = (config.hmStacks.alloy.enable or false) || (config.hmStacks.otel-collector.enable or false) || (config.hmStacks.prometheus.enable or false);
        message = "podman-exporter requires either alloy, otel-collector or prometheus to be enabled.";
      }
    ];

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      containerConfig = {
        image = "quay.io/navidys/prometheus-podman-exporter:${cfg.imageVersion}";

        # Use keep-id to map host user (1000:100) to container user (1000:100)
        userns = "keep-id";
        user = "1000:100";

        volumes = [
          "${stackCommon.socketLocation}:/run/podman/podman.sock:ro"
          # Socket mount is managed by mkSocketProxyOptionModule
        ];

        environments = {
          CONTAINER_HOST = "unix:///run/podman/podman.sock";
          # CONTAINER_HOST = config.hmStacks.docker-socket-proxy.address;
          # FIXME(podman-exporter): Prevent "stat /.config: no such file or directory" error when using 'user = "1000"'
          HOME = "/tmp";
        };

        # Security option to disable SELinux labeling
        securityLabelDisable = true;

        # Enhance all metrics with container name and other info fields
        # (same fields as podman_container_info), so Grafana can identify
        # containers by name instead of just the short hex ID.
        # <https://github.com/containers/prometheus-podman-exporter#usage-and-options>
        # exec = "--collector.enhance-metrics";

        labels = {
        };
      };

      traefik-ext = {
        enable = false;
      };

      alloy-ext = {
        inherit (cfg) metricsPort;
      };

      homepage-ext = {
        enable = true;
        icon = "podman.png";
        hideVisitURL = stackCommon.grafanaUrl == null;
        href =
          if stackCommon.grafanaUrl != null
          then "${stackCommon.grafanaUrl}/d/${stack}"
          else "";
      };

      gatus-ext = {
        enable = true;
        baseUrl = "${appCfg.traefik-ext.internalUrl}:${cfg.metricsPort}";
        endpoint = "/metrics";
        conditions = [
          "[CONNECTED] == true"
        ];
      };
    };
  };
}
