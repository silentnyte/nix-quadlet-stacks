# ==============================================================================
# ALLOY-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.alloy-ext
#         - meta.metricsPort  -> sets alloy-ext.metricsPort (triggers metrics scraping)
#         - meta.internalHost -> sets alloy-ext.metricsHost (resolves pod hostname)
#         - meta.metricsPath  -> sets alloy-ext.metricsPath (scrape path)
#         - meta.logging      -> sets alloy-ext.loggingEnable (journald log scraping)
# Output: Injects discovery labels into `containerConfig.labels`:
#         - alloy.metrics-target = "<metricsHost>:<metricsPort>"
#         - alloy.metrics-path = "<metricsPath>"
#         Controls centralized logging collection via journald/alloy.
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{lib, ...}:
with lib; let
  alloyContainerOptions = {config, ...}: {
    options.alloy-ext = {
      loggingEnable = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Enable centralized Alloy/Loki log scraping for this container.
          When true, journald container logs are scraped and forwarded to Loki.
        '';
      };

      metricsPort = mkOption {
        type = types.str;
        default = config.meta.metricsPort;
        description = ''
          Port where this container exposes Prometheus metrics.
          When non-empty, emits `alloy.metrics-target` label for auto-discovery.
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
