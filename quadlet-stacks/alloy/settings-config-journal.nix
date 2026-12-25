# config.alloy based journal log (container + host) and metrics scraping
{
  lib,
  cfg,
  stackCommon,
  systemInfo,
  loggingContainerRegex,
  containerTierRegexes ? {},
  traefikAlertTier ? "5",
  blockyAlertTier ? "5",
  osConfig,
  appCfg,
  ...
}: let
  hasLoki = stackCommon.lokiUrl != null;
  hasPrometheus = stackCommon.prometheusUrl != null;
  hasOpenObserve = stackCommon.openobserveUrl != null && cfg.openobserveToken != null;

  hasLogSink = hasLoki || hasOpenObserve;
  hasMetricSink = hasPrometheus || hasOpenObserve;

  # Multi-line Alloy lists require a trailing comma on every element, including the last
  logReceivers = lib.concatStringsSep "\n        " (
    map (r: "${r},") (
      lib.optional hasLoki "loki.write.local_loki.receiver"
      ++ lib.optional hasOpenObserve "otelcol.receiver.loki.logs.receiver"
    )
  );

  metricReceivers = lib.concatStringsSep "\n        " (
    map (r: "${r},") (
      lib.optional hasPrometheus "prometheus.remote_write.local_prometheus.receiver"
      ++ lib.optional hasOpenObserve "otelcol.receiver.prometheus.metrics.receiver"
    )
  );

  hostUnitsByTier =
    lib.foldlAttrs (
      acc: unitPattern: tier: let
        t = toString tier;
      in
        acc // {${t} = (acc.${t} or []) ++ [unitPattern];}
    ) {}
    cfg.hostLogging.unitAlertTiers;

  # Override syslog priority (3-7 only, preserving 0-2 emerg/alert/crit) from log message body.
  # Bare-word matches run first so explicit structured levels (level=/JSON/ANSI/zerolog) always win.
  priorityBodyOverrides = [
    {
      priority = "6";
      pattern = ''\bINFO\b|\bLOG\b|checkpoint'';
    }
    {
      priority = "5";
      pattern = ''\bNOTICE\b'';
    }
    {
      priority = "4";
      pattern = ''\bWARN\b|\bWARNING\b'';
    }
    {
      priority = "3";
      pattern = ''\bERR\b|\bERROR\b|\bCRIT(ICAL)?\b|\bFATAL\b|\bPANIC\b|\bFTL\b|\bPNC\b'';
    }
    {
      priority = "6";
      pattern = ''level=info|"level"\s*:\s*"info"|\x1b\[[0-9;]*minfo\x1b\[0m'';
    }
    {
      priority = "4";
      pattern = ''level=warn|"level"\s*:\s*"warn(ing)?"'';
    }
    {
      priority = "3";
      pattern = ''level=err|"level"\s*:\s*"(err|error|fatal|panic|crit)"'';
    }
    # Timestamp-anchored zerolog levels (ANSI-tolerant); kept separate so `^` anchors right after `[3-7];`
    {
      priority = "7";
      pattern = ''^(\x1b\[[0-9;]*m)*\S+ (\x1b\[[0-9;]*m)*(DBG|TRC)\b'';
    }
    {
      priority = "6";
      pattern = ''^(\x1b\[[0-9;]*m)*\S+ (\x1b\[[0-9;]*m)*INF\b'';
    }
    {
      priority = "4";
      pattern = ''^(\x1b\[[0-9;]*m)*\S+ (\x1b\[[0-9;]*m)*WRN\b'';
    }
    {
      priority = "3";
      pattern = ''^(\x1b\[[0-9;]*m)*\S+ (\x1b\[[0-9;]*m)*(ERR|FTL|PNC)\b'';
    }
  ];

  priorityLevels = {
    "0" = "emerg";
    "1" = "alert";
    "2" = "crit";
    "3" = "error";
    "4" = "warn";
    "5" = "notice";
    "6" = "info";
    "7" = "debug";
  };

  # Scan message body once per severity into internal __tmp_priority, enforce priority floor, then derive `level`
  levelNormalizationRules = ''
    // --- OVERRIDE PRIORITY FROM MESSAGE BODY (only for priorities 3-7; preserves 0-2) ---
    ${lib.concatMapStrings (o: ''
        rule {
            source_labels = ["__tmp_priority", "__journal_message"]
            separator     = ";"
            regex         = ${builtins.toJSON (
          if lib.hasPrefix "^" o.pattern
          then "^[3-7];(${lib.removePrefix "^" o.pattern}).*"
          else "^[3-7];.*(${o.pattern}).*"
        )}
            target_label  = "__tmp_priority"
            replacement   = "${o.priority}"
        }
      '')
      priorityBodyOverrides}

    // Re-apply priority floor after body overrides (drops stderr DBG/TRC downgraded to 7 when max is 6)
    rule {
        source_labels = ["__tmp_priority"]
        regex         = "[0-" + coalesce(sys.env("JOURNAL_MAX_PRIORITY"), "6") + "]"
        action        = "keep"
    }

    // --- DERIVE CANONICAL LEVEL LABEL FROM RESOLVED PRIORITY ---
    ${lib.concatStrings (lib.mapAttrsToList (p: l: ''
        rule {
            source_labels = ["__tmp_priority"]
            regex         = "${p}"
            target_label  = "level"
            replacement   = "${l}"
        }
      '')
      priorityLevels)}
  '';

  extraDropStages =
    lib.concatMapStrings (pat: ''
      stage.drop {
          expression          = ${builtins.toJSON pat}
          drop_counter_reason = "custom_drop_pattern"
      }
    '')
    cfg.extraDropPatterns;
in ''
  livedebugging {
      enabled = false
  }

  ${lib.optionalString hasLogSink ''
    // ==========================================
    // LOG SOURCES & PROCESSING
    // ==========================================

    // Single journal reader handles both container and (optional) host scopes via __tmp_scope
    loki.source.journal "journal_logs" {
        path           = "/var/log/journal"
        max_age        = "4h"
        format_as_json = false
        relabel_rules  = loki.relabel.journal_relabel.rules
        forward_to     = [loki.process.journal_process.receiver]
    }

    loki.relabel "journal_relabel" {
        forward_to = []

        // Tag enabled containers and (optionally) host entries; drop everything else early
        rule {
            source_labels = ["__journal_container_name"]
            regex         = "^(${loggingContainerRegex})$"
            target_label  = "__tmp_scope"
            replacement   = "container"
        }

        ${lib.optionalString cfg.hostLogging.enable ''
      rule {
          source_labels = ["__journal_container_name"]
          regex         = ""
          target_label  = "__tmp_scope"
          replacement   = "host"
      }
    ''}

        rule {
            source_labels = ["__tmp_scope"]
            regex         = ""
            action        = "drop"
        }

        // Global priority floor (defaults to 6, dropping 7/debug)
        rule {
            source_labels = ["__journal_priority"]
            regex         = "[0-" + coalesce(sys.env("JOURNAL_MAX_PRIORITY"), "6") + "]"
            action        = "keep"
        }

        rule {
            source_labels = ["__tmp_scope"]
            target_label  = "log_source"
        }

        // Capture diagnostic fields for Structured Metadata (dropped from index in journal_process)
        rule {
            source_labels = ["__journal__systemd_unit"]
            target_label  = "systemd_unit"
        }

        rule {
            source_labels = ["__journal__systemd_user_unit"]
            regex         = "(.+)"
            target_label  = "systemd_unit"
        }

        rule {
            source_labels = ["__journal__pid"]
            target_label  = "pid"
        }

        rule {
            source_labels = ["__journal_syslog_identifier"]
            target_label  = "syslog_id"
        }

        rule {
            source_labels = ["__journal__hostname"]
            target_label  = "instance"
        }

        rule {
            source_labels = ["__journal_priority"]
            target_label  = "__tmp_priority"
        }

        // --- CONTAINER LOG LABELS ---
        rule {
            source_labels = ["__tmp_scope"]
            regex         = "container"
            target_label  = "alert_tier"
            replacement   = "4"
        }

        ${lib.concatStrings (lib.mapAttrsToList (t: regex: ''
        rule {
            source_labels = ["__tmp_scope", "__journal_container_name"]
            separator     = ";"
            regex         = "container;(${regex})"
            target_label  = "alert_tier"
            replacement   = "${t}"
        }
      '')
      containerTierRegexes)}

        // Extract service name: container name, overridden by Quadlet user unit if present
        rule {
            source_labels = ["__tmp_scope", "__journal_container_name"]
            separator     = ";"
            regex         = "container;(.+)"
            target_label  = "service_name"
            replacement   = "$1"
        }

        rule {
            source_labels = ["__tmp_scope", "__journal__systemd_user_unit"]
            separator     = ";"
            regex         = "container;(.+)\\.service"
            target_label  = "service_name"
            replacement   = "$1"
        }

        ${lib.optionalString cfg.hostLogging.enable ''
      // --- HOST LOG LABELS ---
      // Derive service_name: transport -> syslog identifier -> systemd unit -> manager UNIT/USER_UNIT
      rule {
          source_labels = ["__tmp_scope", "__journal__transport"]
          separator     = ";"
          regex         = "host;(.+)"
          target_label  = "service_name"
          replacement   = "$1"
      }

      rule {
          source_labels = ["__tmp_scope", "__journal_syslog_identifier"]
          separator     = ";"
          regex         = "host;(.+)"
          target_label  = "service_name"
          replacement   = "$1"
      }

      rule {
          source_labels = ["__tmp_scope", "__journal__systemd_unit"]
          separator     = ";"
          regex         = "host;(.+)\\.(service|scope)"
          target_label  = "service_name"
          replacement   = "$1"
      }

      rule {
          source_labels = ["__tmp_scope", "__journal_unit"]
          separator     = ";"
          regex         = "host;(.+)\\.(service|scope)"
          target_label  = "service_name"
          replacement   = "$1"
      }

      rule {
          source_labels = ["__tmp_scope", "__journal__systemd_user_unit"]
          separator     = ";"
          regex         = "host;(.+)\\.service"
          target_label  = "service_name"
          replacement   = "$1"
      }

      rule {
          source_labels = ["__tmp_scope", "__journal_user_unit"]
          separator     = ";"
          regex         = "host;(.+)\\.(service|scope)"
          target_label  = "service_name"
          replacement   = "$1"
      }

      // Collapse high-cardinality transient systemd scope/unit names into bounded labels
      rule {
          source_labels = ["__tmp_scope", "service_name"]
          separator     = ";"
          regex         = "host;session-\\d+"
          target_label  = "service_name"
          replacement   = "session"
      }

      rule {
          source_labels = ["__tmp_scope", "service_name"]
          separator     = ";"
          regex         = "host;run-(r[0-9a-f]+|p\\d+-i\\d+|u\\d+)"
          target_label  = "service_name"
          replacement   = "systemd-run"
      }

      rule {
          source_labels = ["__tmp_scope", "service_name"]
          separator     = ";"
          regex         = "host;libpod-(conmon-)?[0-9a-f]+"
          target_label  = "service_name"
          replacement   = "libpod"
      }

      rule {
          source_labels = ["__tmp_scope", "service_name"]
          separator     = ";"
          regex         = "host;podman-\\d+"
          target_label  = "service_name"
          replacement   = "podman"
      }

      // Collapse Podman 5+/6+ transient healthcheck units into a bounded service name
      rule {
          source_labels = ["__tmp_scope", "service_name"]
          separator     = ";"
          regex         = "host;(?:libpod-healthcheck-)?[0-9a-f]{64}(?:-startup)?-[0-9a-f]{1,16}"
          target_label  = "service_name"
          replacement   = "podman-healthcheck"
      }

      rule {
          source_labels = ["__tmp_scope"]
          regex         = "host"
          target_label  = "alert_tier"
          replacement   = "${toString cfg.hostLogging.alertTier}"
      }

      ${lib.concatStrings (lib.mapAttrsToList (t: patterns: ''
          rule {
              source_labels = ["__tmp_scope", "service_name"]
              separator     = ";"
              regex         = "host;(?:${lib.concatStringsSep "|" (map (p: "(?:${p})") patterns)})"
              target_label  = "alert_tier"
              replacement   = "${t}"
          }
        '')
        hostUnitsByTier)}
    ''}

        ${levelNormalizationRules}
    }

    loki.process "journal_process" {
        forward_to = [
            ${logReceivers}
        ]

        // Drop stale pre-RTC initrd/boot journal entries read past cursor before Loki rejects them with HTTP 400
        stage.drop {
            older_than          = "24h"
            drop_counter_reason = "timestamp_too_old"
        }

        // Drop high-volume noise before multiline buffering (stage.drop regexes are unanchored)
        // Scope ingestion/query noise drops to log backends and non-error/non-warn lines
        stage.match {
            selector = "{service_name=~\"loki|openobserve\", level!~\"warn|error|crit|alert|emerg\"}"

            stage.drop {
                expression          = "(?i)(query=|POST /api/default/v1/.* 200)"
                drop_counter_reason = "ingestion_loop_noise"
            }
        }

        // Drop CrowdSec LAPI heartbeat & decisions polling noise
        stage.match {
            selector = "{service_name=\"crowdsec\"}"

            stage.drop {
                expression          = "(v1/heartbeat|v1/decisions/stream).* 200 "
                drop_counter_reason = "crowdsec_lapi_polling"
            }
        }

        // Drop routine HTTP 200 healthcheck noise
        stage.drop {
            expression          = "GET /(health|healthz|api/healthz|ping|ready|metrics).* 200 "
            drop_counter_reason = "routine_healthcheck"
        }

        // Catch remaining Podman healthcheck wrapper messages (with or without intermediate CLI flags)
        stage.drop {
            expression          = "podman-wrapped(?: .*)? healthcheck"
            drop_counter_reason = "podman_transient_healthcheck"
        }

        // Drop routine healthy Podman 5+ transient healthcheck notices (preserves unhealthy events under podman-healthcheck)
        stage.match {
            selector = "{service_name=\"podman-healthcheck\", log_source=\"host\", level!~\"warn|error|crit|alert|emerg\"}"

            stage.drop {
                expression          = "health_status=healthy"
                drop_counter_reason = "podman_healthy_status"
            }
        }

        // Drop routine HTTP 200 Podman API socket polling noise from Alloy, podman-exporter, Homepage, and Dynacat
        stage.match {
            selector = "{service_name=\"podman\", log_source=\"host\", level!~\"warn|error|crit|alert|emerg\"}"

            stage.drop {
                expression          = "(GET /v[0-9.]+/(containers|networks|images|info|events|libpod/).*HTTP/1\\.1\" 200 |List containers: received `last` parameter)"
                drop_counter_reason = "podman_api_polling"
            }
        }

        ${extraDropStages}

        // Promote diagnostic journal metadata out of the inverted index into Structured Metadata
        stage.structured_metadata {
            values = {
                systemd_unit = "systemd_unit",
                pid          = "pid",
                syslog_id    = "syslog_id",
            }
        }

        stage.label_drop {
            values = ["systemd_unit", "pid", "syslog_id"]
        }

        // Collapse indented stack trace frames into a single container log event (host journal entries are single-line)
        stage.match {
            selector = "{log_source=\"container\"}"

            stage.multiline {
                firstline     = "^\\S"
                max_wait_time = "3s"
                max_lines     = 64
            }
        }
    }

    ${lib.optionalString cfg.scrapeBlockyQueryLogs ''
      // Ignore historical daily Blocky CSV files (>25h covers midnight rollover)
      local.file_match "blocky_logs" {
          path_targets = [{
              __path__     = "/var/log/blocky/*.log",
              service_name = "blocky",
              job          = "blocky-queries",
              log_source   = "container",
              alert_tier   = "${blockyAlertTier}",
              instance     = "${systemInfo.hostName}",
          }]
          ignore_older_than = "25h"
          sync_period       = "1m"
      }

      loki.source.file "blocky_logs" {
          targets       = local.file_match.blocky_logs.targets
          tail_from_end = true
          file_watch {
              min_poll_frequency = "1s"
              max_poll_frequency = "30s"
          }
          forward_to = [loki.process.blocky_query_process.receiver]
      }

      // Parse Blocky 10-column TSV once at ingest; keep only low-cardinality enums as stream labels (no `level` -> no alert storm)
      loki.process "blocky_query_process" {
          forward_to = [
              ${logReceivers}
          ]

          stage.drop {
              older_than          = "24h"
              drop_counter_reason = "timestamp_too_old"
          }

          ${extraDropStages}

          // Answer column is CSV-quoted and may contain embedded tabs (e.g. HTTPS/SVCB records); trailing instance column is optional
          stage.regex {
              expression = "^(?P<ts>[^\\t]+)\\t(?P<client_ip>[^\\t]+)\\t(?P<raw_client>[^\\t]+)\\t(?P<duration_ms>[^\\t]+)\\t(?P<reason>[^\\t]+)\\t(?P<question>[^\\t]+)\\t(?:\"(?:[^\"]|\"\")*\"|[^\\t]*)\\t(?P<response_code>[^\\t]+)\\t(?P<response_type>[^\\t]+)\\t(?P<query_type>[^\\t]+)(?:\\t[^\\t]*)?$"
          }

          // Extract denylist group name only (stops before `: <rule>` suffix in `BLOCKED (telemetry: *.example.com)`)
          stage.regex {
              source     = "reason"
              expression = "^BLOCKED \\((?P<block_group>[^:),]+)"
          }

          stage.template {
              source   = "client"
              template = "{{ if and .raw_client (ne .raw_client \"-\") }}{{ .raw_client }}{{ else }}{{ .client_ip }}{{ end }}"
          }

          stage.labels {
              values = {
                  response_type = "",
                  response_code = "",
              }
          }

          // Omit `answer` from Structured Metadata to avoid large-TXT max_structured_metadata_size rejections
          stage.structured_metadata {
              values = {
                  client      = "client",
                  client_ip   = "client_ip",
                  duration_ms = "duration_ms",
                  reason      = "reason",
                  block_group = "block_group",
                  question    = "question",
                  query_type  = "query_type",
              }
          }
      }
    ''}

    ${lib.optionalString cfg.scrapeTraefikAccessLogs ''
      // Single fixed path rotated to access-YYYYMMDD-HHMMSS.log; no globbing component needed
      loki.source.file "traefik_access_logs" {
          targets = [{
              __path__     = "/var/log/traefik/access.log",
              service_name = "traefik",
              job          = "traefik-access",
              log_source   = "container",
              alert_tier   = "${traefikAlertTier}",
              instance     = "${systemInfo.hostName}",
          }]
          tail_from_end = true
          file_watch {
              min_poll_frequency = "1s"
              max_poll_frequency = "30s"
          }
          forward_to = [loki.process.traefik_access_process.receiver]
      }

      // Parse Traefik JSON access logs once at ingest; keep only low-cardinality fields as stream labels (no `level` -> no alert storm)
      loki.process "traefik_access_process" {
          forward_to = [
              ${logReceivers}
          ]

          stage.drop {
              older_than          = "24h"
              drop_counter_reason = "timestamp_too_old"
          }

          ${extraDropStages}

          stage.json {
              expressions = {
                  router      = "RouterName",
                  service     = "ServiceName",
                  entrypoint  = "entryPointName",
                  status_code = "DownstreamStatus",
                  client_ip   = "ClientHost",
                  http_method = "RequestMethod",
                  http_host   = "RequestHost",
                  raw_path    = "RequestPath",
                  duration_ns = "Duration",
              }
          }

          // Strip query string (avoids leaking tokens/OAuth callbacks) and cap length for Loki structured metadata limits
          stage.template {
              source   = "url_path"
              template = "{{ if .raw_path }}{{ trunc 256 (first (splitList \"?\" .raw_path)) }}{{ end }}"
          }

          stage.template {
              source   = "status_class"
              template = "{{ if .status_code }}{{ substr 0 1 .status_code }}xx{{ else }}unknown{{ end }}"
          }

          // Preserve sub-millisecond precision for local LAN/Podman requests
          stage.template {
              source   = "duration_ms"
              template = "{{ if .duration_ns }}{{ printf \"%.2f\" (divf (float64 .duration_ns) 1000000.0) }}{{ end }}"
          }

          // Classify RFC1918, loopback, CGNAT/Tailscale, ULA, and link-local IPv6 as internal
          stage.regex {
              source     = "client_ip"
              expression = "^(?P<is_internal>(?:10\\.|127\\.|172\\.(?:1[6-9]|2[0-9]|3[0-1])\\.|192\\.168\\.|100\\.(?:6[4-9]|[7-9][0-9]|1[0-1][0-9]|12[0-7])\\.|::1$|f[cd][0-9a-f]{2}:|fe80:))"
          }

          stage.template {
              source   = "traffic_scope"
              template = "{{ if .is_internal }}internal{{ else }}external{{ end }}"
          }

          stage.labels {
              values = {
                  entrypoint    = "",
                  status_class  = "",
                  traffic_scope = "",
              }
          }

          stage.structured_metadata {
              values = {
                  router      = "router",
                  service     = "service",
                  status_code = "status_code",
                  client_ip   = "client_ip",
                  http_method = "http_method",
                  http_host   = "http_host",
                  url_path    = "url_path",
                  duration_ms = "duration_ms",
              }
          }
      }
    ''}
  ''}

  ${lib.optionalString hasMetricSink ''
    // ==========================================
    // METRICS SOURCES & SCRAPING
    // ==========================================

    // Scrape Alloy's own operational metrics in-memory (independent of socket-proxy availability)
    prometheus.exporter.self "alloy_self" {}

    discovery.relabel "alloy_self" {
        targets = prometheus.exporter.self.alloy_self.targets

        rule {
            target_label = "job"
            replacement  = "alloy"
        }

        rule {
            target_label = "instance"
            replacement  = "${systemInfo.hostName}"
        }
    }

    prometheus.scrape "alloy_self" {
        targets         = discovery.relabel.alloy_self.output
        scrape_interval = "20s"
        forward_to      = [
            ${metricReceivers}
        ]
    }

    discovery.docker "containers" {
        host = "${appCfg.socket-proxy-ext.socketHost}"

        // Filter server-side by the label emitted by alloy-ext.nix
        filter {
            name   = "label"
            values = ["alloy.metrics-target"]
        }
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
            ${metricReceivers}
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
          forward_to       = [prometheus.relabel.node_exporter.receiver]
      }

      prometheus.relabel "node_exporter" {
          forward_to = [
              ${metricReceivers}
          ]

          // Drop high-cardinality ephemeral container virtual network interfaces
          rule {
              source_labels = ["__name__", "device"]
              separator     = ";"
              regex         = "node_network_.*;(veth.*|podman.*|cni-.*|docker.*|br-.*)"
              action        = "drop"
          }

          // Drop high-cardinality ephemeral/virtual container filesystems
          rule {
              source_labels = ["__name__", "fstype"]
              separator     = ";"
              regex         = "node_filesystem_.*;(tmpfs|overlay|squashfs|nsfs|autofs|ramfs|tracefs|debugfs|cgroup2?|mqueue|hugetlbfs|pstore|rpc_pipefs)"
              action        = "drop"
          }
      }
    ''}
  ''}

  // ==========================================
  // NATIVE EXPORTERS (Loki & Prometheus)
  // ==========================================

  ${lib.optionalString hasLoki ''
    loki.write "local_loki" {
        endpoint {
            url                 = "${stackCommon.lokiUrl}/loki/api/v1/push"
            batch_wait          = "5s"
            batch_size          = "1MiB"
            min_backoff_period  = "1s"
            max_backoff_period  = "1m"
            max_backoff_retries = 20
        }
    }
  ''}

  ${lib.optionalString hasPrometheus ''
    prometheus.remote_write "local_prometheus" {
        endpoint {
            url            = "${stackCommon.prometheusUrl}/api/v1/write"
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
    otelcol.receiver.loki "logs" {
        output {
            logs = [otelcol.processor.memory_limiter.default.input]
        }
    }

    otelcol.receiver.prometheus "metrics" {
        output {
            metrics = [otelcol.processor.memory_limiter.default.input]
        }
    }

    // Protect Alloy against OOM during OpenObserve outages or burst backfills
    otelcol.processor.memory_limiter "default" {
        check_interval = "1s"
        limit          = "768MiB"
        spike_limit    = "192MiB"

        output {
            logs    = [otelcol.processor.resourcedetection.default.input]
            metrics = [otelcol.processor.resourcedetection.default.input]
        }
    }

    // Rely on OTEL_RESOURCE_ATTRIBUTES (host.name) rather than container-scoped system detector
    otelcol.processor.resourcedetection "default" {
        detectors = ["env"]

        output {
            logs    = [otelcol.processor.batch.default.input]
            metrics = [otelcol.processor.batch.default.input]
        }
    }

    otelcol.processor.batch "default" {
        timeout             = "5s"
        send_batch_size     = 1024
        send_batch_max_size = 2048

        output {
            logs    = [otelcol.exporter.otlphttp.local_openobserve_logs.input]
            metrics = [otelcol.exporter.otlphttp.local_openobserve_metrics.input]
        }
    }

    local.file "openobserve_token" {
        filename  = "/run/secrets/openobserve_token"
        is_secret = true
    }

    // Trim trailing newline from secret file while keeping token stored as secret in auth handler
    otelcol.auth.bearer "openobserve" {
        scheme = "Basic"
        token  = string.trim_space(convert.nonsensitive(local.file.openobserve_token.content))
    }

    otelcol.exporter.otlphttp "local_openobserve_logs" {
        client {
            endpoint = "${stackCommon.openobserveUrl}/api/default"
            auth     = otelcol.auth.bearer.openobserve.handler
            headers = {
                "organization" = "default",
                "stream-name"  = "logs",
            }
        }

        sending_queue {
            enabled       = true
            num_consumers = 4
            queue_size    = 100
        }

        retry_on_failure {
            enabled          = true
            initial_interval = "5s"
            max_interval     = "30s"
            max_elapsed_time = "5m"
        }
    }

    otelcol.exporter.otlphttp "local_openobserve_metrics" {
        client {
            endpoint = "${stackCommon.openobserveUrl}/api/default"
            auth     = otelcol.auth.bearer.openobserve.handler
            headers = {
                "organization" = "default",
            }
        }

        sending_queue {
            enabled       = true
            num_consumers = 4
            queue_size    = 100
        }

        retry_on_failure {
            enabled          = true
            initial_interval = "5s"
            max_interval     = "30s"
            max_elapsed_time = "5m"
        }
    }
  ''}
''
