{
  lib,
  stackCommon,
  config,
  ...
}: let
  podmanExporterEnabled = config.hmStacks.podman-exporter.enable or false;
  podmanExporterPort = config.virtualisation.quadlet.containers.podman-exporter.meta.metricsPort or "9882";
in {
  receivers = {
    # otlp = {
    #   protocols = {
    #     grpc = {};
    #     http = {};
    #   };
    # };

    # Collect container logs from journal files
    # filelog = {
    #   include = ["/var/log/journal/*/*"];
    #   start_at = "end";
    #   operators = [
    #     {
    #       type = "regex_parser";
    #       regex = "^(?P<message>.*)$";
    #     }
    #   ];
    # };

    # Scrapes podman metrics via podman-exporter (falls back to collector self-scrape when disabled so Prometheus receiver stays valid)
    prometheus = {
      config = {
        scrape_configs =
          if podmanExporterEnabled
          then [
            {
              job_name = "podman";
              scrape_interval = "15s";
              static_configs = [
                {
                  targets = ["podman-exporter:${podmanExporterPort}"];
                }
              ];
            }
          ]
          else [
            {
              job_name = "otelcol";
              scrape_interval = "60s";
              static_configs = [
                {
                  targets = ["127.0.0.1:8888"];
                }
              ];
            }
          ];
      };
    };
  };

  extensions = {
    # Extensions can be added here if needed
  };

  processors = {
    batch = {};
    resourcedetection = {
      detectors = ["env" "system"];
    };
  };

  exporters = {
    # Export to OpenObserve via OTLP
    "otlphttp/openobserve" = {
      endpoint = "${stackCommon.openobserveUrl}/api/default";
      headers = {
        Authorization = "Basic \${file:/run/secrets/openobserve_token}";
      };
    };
  };

  service = {
    extensions = [];
    pipelines = {
      metrics = {
        receivers = ["prometheus"];
        processors = ["batch" "resourcedetection"];
        exporters = ["otlphttp/openobserve"];
      };
      # Uncomment alongside `receivers.otlp` above if ingesting OTLP logs/traces.
      # logs = {
      #   receivers = ["otlp"];
      #   processors = ["batch"];
      #   exporters = ["otlphttp/openobserve"];
      # };
      # traces = {
      #   receivers = ["otlp"];
      #   processors = ["batch"];
      #   exporters = ["otlphttp/openobserve"];
      # };
    };
  };
}
