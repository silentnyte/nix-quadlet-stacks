lib: stackCommon: podmanExporterCfg: {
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

    # Scrapes podman metrics via podman-exporter
    prometheus = {
      config = {
        scrape_configs = lib.optional podmanExporterCfg.enable {
          job_name = "podman";
          scrape_interval = "15s";
          static_configs = [
            {
              targets = ["podman-exporter:${podmanExporterCfg.metricsPort}"];
            }
          ];
        };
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
        Authorization = "Basic \${env:ADMIN_PASSWORD_BASE64}";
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
      logs = {
        receivers = ["otlp"];
        processors = ["batch"];
        exporters = ["otlphttp/openobserve"];
      };
      traces = {
        receivers = ["otlp"];
        processors = ["batch"];
        exporters = ["otlphttp/openobserve"];
      };
    };
  };
}
