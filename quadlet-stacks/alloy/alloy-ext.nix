{lib, ...}:
with lib; let
  alloyContainerOptions = {
    config,
    name,
    ...
  }: {
    options.alloy-ext = {
      loggingEnable = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Enable Alloy log scraping for this container.
        '';
      };

      metricsPort = mkOption {
        type = types.str;
        default = config.meta.metricsPort;
        description = ''
          Port where this container exposes Prometheus metrics.
          Setting this enables socket-based discovery for this container.
          Empty string disables metrics scraping via socket discovery.
        '';
      };

      metricsHost = mkOption {
        type = types.str;
        default = config.meta.internalHost;
        description = "Hostname for Prometheus scraping. Automatically uses the pod name if running inside a pod, otherwise defaults to the container name.";
      };

      metricsPath = mkOption {
        type = types.str;
        default = config.meta.metricsPath;
        description = "Path where Prometheus metrics are exposed.";
      };

      metricsEnabled = mkOption {
        type = types.bool;
        default = config.alloy-ext.metricsPort != "";
        readOnly = true;
        description = "Whether metrics are enabled (computed based on metricsPort).";
      };
    };

    config = mkMerge [
      # Metrics scrape labels — only emitted when a port is set
      (mkIf config.alloy-ext.metricsEnabled {
        containerConfig.labels."alloy.metrics-target" = "${config.alloy-ext.metricsHost}:${config.alloy-ext.metricsPort}";
        containerConfig.labels."alloy.metrics-path" = config.alloy-ext.metricsPath;
      })
    ];
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule alloyContainerOptions);
  };
}
