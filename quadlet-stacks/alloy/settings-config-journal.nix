# config.alloy based journal log and metrics scraping
{
  lib,
  cfg,
  stackCommon,
  systemInfo,
  loggingContainerRegex,
  osConfig,
  appCfg,
  ...
}: let
  hasLoki = stackCommon.lokiUrl != null;
  hasPrometheus = stackCommon.prometheusUrl != null;
  hasOpenObserve = stackCommon.openobserveUrl != null && cfg.openobserveToken != null;

  hasLogSink = hasLoki || hasOpenObserve;
  hasMetricSink = hasPrometheus || hasOpenObserve;
in ''
  livedebugging {
      enabled = false
  }

  ${lib.optionalString hasLogSink ''
    // ==========================================
    // LOG SOURCES & PROCESSING
    // ==========================================

    loki.source.journal "journal_logs" {
        path           = "/var/log/journal"
        max_age        = "4h"
        format_as_json = false
        relabel_rules  = loki.relabel.journal_relabel.rules
        forward_to     = [
            ${lib.optionalString hasLoki "loki.write.local_loki.receiver,"}
            ${lib.optionalString hasOpenObserve "otelcol.receiver.loki.logs.receiver,"}
        ]
    }

    ${lib.optionalString cfg.scrapeBlockyQueryLogs ''
      local.file_match "blocky_logs" {
          path_targets = [{
              __path__     = "/var/log/blocky/*",
              service_name = "blocky",
              job          = "blocky-queries",
              instance     = "${systemInfo.hostName}",
          }]
      }

      loki.source.file "blocky_logs" {
          targets    = local.file_match.blocky_logs.targets
          forward_to = [
              ${lib.optionalString hasLoki "loki.write.local_loki.receiver,"}
              ${lib.optionalString hasOpenObserve "otelcol.receiver.loki.logs.receiver,"}
          ]
      }
    ''}

    ${lib.optionalString cfg.scrapeTraefikAccessLogs ''
      local.file_match "traefik_access_logs" {
          path_targets = [{
              __path__     = "/var/log/traefik/access.log",
              service_name = "traefik",
              job          = "traefik-access",
              instance     = "${systemInfo.hostName}",
          }]
      }

      loki.source.file "traefik_access_logs" {
          targets    = local.file_match.traefik_access_logs.targets
          forward_to = [
              ${lib.optionalString hasLoki "loki.write.local_loki.receiver,"}
              ${lib.optionalString hasOpenObserve "otelcol.receiver.loki.logs.receiver,"}
          ]
      }
    ''}

    loki.relabel "journal_relabel" {
        forward_to = []

        // --- FILTER BY ENABLED CONTAINERS ---
        rule {
            source_labels = ["__journal_container_name"]
            regex         = "^(${loggingContainerRegex})$"
            action        = "keep"
        }

        // Drop known-noisy queries / ingestion loops
        rule {
            source_labels = ["__journal_message"]
            regex         = "(?i).*(query=|POST /api/default/v1/.* 200).*"
            action        = "drop"
        }

        // Drop CrowdSec LAPI heartbeat & decisions polling noise
        rule {
            source_labels = ["__journal_container_name", "__journal_message"]
            regex         = "crowdsec;.*(v1/heartbeat|v1/decisions/stream).* 200 .*"
            separator     = ";"
            action        = "drop"
        }

        // Drop routine HTTP 200 healthcheck noise
        rule {
            source_labels = ["__journal_message"]
            regex         = "(?i).*(GET /health|GET /api/healthz|GET /ping).* 200 .*"
            action        = "drop"
        }

        // Global priority floor (defaults to 6, dropping 7/debug)
        rule {
            source_labels = ["__journal_priority"]
            regex         = "[0-" + coalesce(sys.env("JOURNAL_MAX_PRIORITY"), "6") + "]"
            action        = "keep"
        }

        // Extract service name: fallback to container name, override with user unit if present
        rule {
            source_labels = ["__journal_container_name"]
            target_label  = "service_name"
        }

        rule {
            source_labels = ["__journal__systemd_user_unit"]
            regex         = "(.+)\\.service"
            target_label  = "service_name"
        }

        rule {
            source_labels = ["__journal__transport"]
            target_label  = "transport"
        }

        rule {
            source_labels = ["__journal_container_name"]
            target_label  = "container_name"
        }

        rule {
            source_labels = ["__journal_priority"]
            target_label  = "priority"
        }

        rule {
            source_labels = ["__journal_priority_keyword"]
            target_label  = "level"
        }

        rule {
            source_labels = ["__journal__hostname"]
            target_label  = "instance"
        }

        // --- OVERRIDE LEVEL & PRIORITY FROM MESSAGE BODY ---
        rule {
            source_labels = ["__journal_message"]
            regex         = ".*(level=info|\\bINFO\\b|\\bLOG\\b|checkpoint|\\x1b\\[[0-9;]*minfo\\x1b\\[0m).*"
            target_label  = "priority"
            replacement   = "6"
        }
        rule {
            source_labels = ["__journal_message"]
            regex         = ".*(level=info|\\bINFO\\b|\\bLOG\\b|checkpoint|\\x1b\\[[0-9;]*minfo\\x1b\\[0m).*"
            target_label  = "level"
            replacement   = "info"
        }
        rule {
            source_labels = ["__journal_message"]
            regex         = ".*(\\bNOTICE\\b).*"
            target_label  = "priority"
            replacement   = "5"
        }
        rule {
            source_labels = ["__journal_message"]
            regex         = ".*(\\bNOTICE\\b).*"
            target_label  = "level"
            replacement   = "notice"
        }
        rule {
            source_labels = ["__journal_message"]
            regex         = ".*(level=warn|\\bWARN\\b|\\bWARNING\\b|\\bDETAIL\\b|\\bHINT\\b).*"
            target_label  = "priority"
            replacement   = "4"
        }
        rule {
            source_labels = ["__journal_message"]
            regex         = ".*(level=warn|\\bWARN\\b|\\bWARNING\\b|\\bDETAIL\\b|\\bHINT\\b).*"
            target_label  = "level"
            replacement   = "warn"
        }
        rule {
            source_labels = ["__journal_message"]
            regex         = ".*(level=err|\\bERR\\b|\\bFATAL\\b|\\bPANIC\\b).*"
            target_label  = "priority"
            replacement   = "3"
        }
        rule {
            source_labels = ["__journal_message"]
            regex         = ".*(level=err|\\bERR\\b|\\bFATAL\\b|\\bPANIC\\b).*"
            target_label  = "level"
            replacement   = "error"
        }
    }
  ''}

  ${lib.optionalString hasMetricSink ''
    // ==========================================
    // METRICS SOURCES & SCRAPING
    // ==========================================

    discovery.docker "containers" {
        host = "${appCfg.socket-proxy-ext.socketHost}"
    }

    discovery.relabel "container_metrics" {
        targets = discovery.docker.containers.targets

        rule {
            source_labels = ["__meta_docker_container_label_alloy_metrics_target"]
            regex         = ".+"
            action        = "keep"
        }

        rule {
            source_labels = ["__meta_docker_container_label_alloy_metrics_target"]
            target_label  = "__address__"
        }

        rule {
            source_labels = ["__meta_docker_container_label_alloy_metrics_path"]
            regex         = "(.+)"
            target_label  = "__metrics_path__"
        }

        rule {
            source_labels = ["__meta_docker_container_name"]
            regex         = "/(.*)"
            replacement   = "$1"
            target_label  = "job"
        }

        rule {
            target_label = "instance"
            replacement  = "${systemInfo.hostName}"
        }
    }

    prometheus.scrape "container_metrics" {
        targets         = discovery.relabel.container_metrics.output
        scrape_interval = "20s"
        forward_to      = [
            ${lib.optionalString hasPrometheus "prometheus.remote_write.local_prometheus.receiver,"}
            ${lib.optionalString hasOpenObserve "otelcol.receiver.prometheus.metrics.receiver,"}
        ]
    }

    ${lib.optionalString osConfig.nsModules.nsNodeExporter.enable ''
      prometheus.scrape "service_metrics" {
          targets = [
              {__address__ = "host.containers.internal:9100", instance = "${systemInfo.hostName}", job = "node-exporter"},
          ]
          honor_timestamps = false
          metrics_path     = "/metrics"
          scheme           = "http"
          scrape_interval  = "20s"
          forward_to       = [
              ${lib.optionalString hasPrometheus "prometheus.remote_write.local_prometheus.receiver,"}
              ${lib.optionalString hasOpenObserve "otelcol.receiver.prometheus.metrics.receiver,"}
          ]
      }
    ''}
  ''}

  // ==========================================
  // NATIVE EXPORTERS (Loki & Prometheus)
  // ==========================================

  ${lib.optionalString hasLoki ''
    loki.write "local_loki" {
        endpoint {
            url         = "${stackCommon.lokiUrl}/loki/api/v1/push"
            batch_wait  = "5s"
            batch_size  = "1MiB"
        }
    }
  ''}

  ${lib.optionalString hasPrometheus ''
    prometheus.remote_write "local_prometheus" {
        endpoint {
            url = "${stackCommon.prometheusUrl}/api/v1/write"
            send_exemplars = false
            queue_config {
                capacity             = 2500
                max_shards           = 10
                max_samples_per_send = 500
                batch_send_deadline  = "5s"
            }
        }
    }
  ''}

  // ==========================================
  // OPENOBSERVE (OTEL) PIPELINE
  // ==========================================

  ${lib.optionalString hasOpenObserve ''
    ${lib.optionalString hasLogSink ''
      otelcol.receiver.loki "logs" {
          output {
              logs = [otelcol.processor.resourcedetection.default.input]
          }
      }
    ''}

    ${lib.optionalString hasMetricSink ''
      otelcol.receiver.prometheus "metrics" {
          output {
              metrics = [otelcol.processor.resourcedetection.default.input]
          }
      }
    ''}

    otelcol.processor.resourcedetection "default" {
        detectors = ["env", "system"]
        output {
            ${lib.optionalString hasLogSink "logs = [otelcol.processor.batch.default.input]"}
            ${lib.optionalString hasMetricSink "metrics = [otelcol.processor.batch.default.input]"}
        }
    }

    otelcol.processor.batch "default" {
        timeout             = "5s"
        send_batch_size     = 1024
        send_batch_max_size = 2048

        output {
            ${lib.optionalString hasLogSink "logs = [otelcol.exporter.otlphttp.local_openobserve_logs.input]"}
            ${lib.optionalString hasMetricSink "metrics = [otelcol.exporter.otlphttp.local_openobserve_metrics.input]"}
        }
    }

    local.file "openobserve_token" {
        filename = "/run/secrets/openobserve_token"
    }

    ${lib.optionalString hasLogSink ''
      otelcol.exporter.otlphttp "local_openobserve_logs" {
          client {
              endpoint = "${stackCommon.openobserveUrl}/api/default"
              headers = {
                  "Authorization" = "Basic " + local.file.openobserve_token.content,
                  "organization"  = "default",
                  "stream-name"   = "logs",
              }
          }
      }
    ''}

    ${lib.optionalString hasMetricSink ''
      otelcol.exporter.otlphttp "local_openobserve_metrics" {
          client {
              endpoint = "${stackCommon.openobserveUrl}/api/default"
              headers = {
                  "Authorization" = "Basic " + local.file.openobserve_token.content,
                  "organization"  = "default",
                  "stream-name"   = "metrics",
              }
          }
      }
    ''}
  ''}
''
