{
  cfg ? {
    hostAlertTier = 5;
    pipelineAlertTier = 5;
  },
  stackCommon ? {
    grafanaUrl = null;
  },
  ...
}: let
  hostTier = toString (cfg.hostAlertTier or 5);
  pipelineTier = toString (cfg.pipelineAlertTier or 5);
  hasGrafana = (stackCommon.grafanaUrl or null) != null;
  hostClick =
    if hasGrafana
    then {
      click_url = "${stackCommon.grafanaUrl}/d/metrics-host?from=now-3h&to=now&var-instance={{ $labels.instance }}";
    }
    else {};
  pipelineClick =
    if hasGrafana
    then {
      click_url = "${stackCommon.grafanaUrl}/d/metrics-pipeline?from=now-3h&to=now&var-instance={{ $labels.instance }}";
    }
    else {};
  lokiLogsClick =
    if hasGrafana
    then {
      click_url = "${stackCommon.grafanaUrl}/d/logs-system?from=now-1h&to=now&var-instance={{ $labels.instance }}&var-service_name=loki";
    }
    else {};
  jobLogsClick =
    if hasGrafana
    then {
      click_url = "${stackCommon.grafanaUrl}/d/logs-system?from=now-1h&to=now&var-instance={{ $labels.instance }}&var-service_name={{ $labels.job }}";
    }
    else {};
in {
  groups = [
    {
      name = "alerts-host-resources";
      rules = [
        {
          alert = "HostTemperatureHigh";
          expr = ''(node_hwmon_temp_celsius > 75) or (node_thermal_zone_temp > 75)'';
          "for" = "5m";
          labels = {
            severity = "warning";
            alert_tier = hostTier;
          };
          annotations =
            {
              summary = "High Temperature (>75°C)";
              description = "Hardware temperature sensor on {{ $labels.instance }} is above 75°C for 5 minutes.";
            }
            // hostClick;
        }
        {
          alert = "HostTemperatureCritical";
          expr = ''(node_hwmon_temp_celsius >= node_hwmon_temp_crit_celsius) or (node_thermal_zone_temp > 85)'';
          "for" = "1m";
          labels = {
            severity = "critical";
            alert_tier = hostTier;
          };
          annotations =
            {
              summary = "Critical Temperature (>85°C)";
              description = "Hardware temperature sensor on {{ $labels.instance }} reached critical threshold (>85°C).";
            }
            // hostClick;
        }
        {
          alert = "HostCpuStarvation";
          expr = ''node_load15 / count without (cpu, mode) (node_cpu_seconds_total{mode="idle"}) > 2.0'';
          "for" = "15m";
          labels = {
            severity = "warning";
            alert_tier = hostTier;
          };
          annotations =
            {
              summary = "High CPU Load";
              description = "15-minute load average on {{ $labels.instance }} is more than 2x the available CPU cores.";
            }
            // hostClick;
        }
        {
          alert = "HostSustainedCpuSaturation";
          expr = ''(1 - avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m]))) * 100 > 95'';
          "for" = "30m";
          labels = {
            severity = "warning";
            alert_tier = hostTier;
          };
          annotations =
            {
              summary = "Sustained CPU Saturation (>95%)";
              description = "CPU utilization on {{ $labels.instance }} has been above 95% continuously for more than 30 minutes.";
            }
            // hostClick;
        }
        {
          alert = "HostMemoryExhausted";
          expr = ''(node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) < 0.05'';
          "for" = "5m";
          labels = {
            severity = "critical";
            alert_tier = hostTier;
          };
          annotations =
            {
              summary = "Memory Exhausted (<5%)";
              description = "Available RAM on {{ $labels.instance }} is below 5% for more than 5 minutes.";
            }
            // hostClick;
        }
        {
          alert = "DiskSpaceCritical";
          # Allowlist real persistent mounts (skip bind mounts from nsPersistence to avoid duplicate alerts)
          expr = ''(node_filesystem_avail_bytes{mountpoint=~"/|/boot|/persist/state|/persist/storage", fstype!~"rootfs|overlay"} / node_filesystem_size_bytes{mountpoint=~"/|/boot|/persist/state|/persist/storage", fstype!~"rootfs|overlay"}) < 0.10'';
          "for" = "5m";
          labels = {
            severity = "critical";
            alert_tier = hostTier;
          };
          annotations =
            {
              summary = "Disk Space Critical (<10%)";
              description = "Filesystem {{ $labels.mountpoint }} on {{ $labels.instance }} has less than 10% free space remaining.";
            }
            // hostClick;
        }
        {
          alert = "DiskFillingFast";
          # Exclude /boot because NixOS rebuilds write bursts onto the small vfat partition and trip predict_linear
          expr = ''(predict_linear(node_filesystem_free_bytes{mountpoint=~"/|/persist/state|/persist/storage", fstype!~"rootfs|overlay"}[4h], 24 * 3600) < 0) and (node_filesystem_avail_bytes{mountpoint=~"/|/persist/state|/persist/storage", fstype!~"rootfs|overlay"} / node_filesystem_size_bytes{mountpoint=~"/|/persist/state|/persist/storage", fstype!~"rootfs|overlay"} < 0.25)'';
          "for" = "15m";
          labels = {
            severity = "warning";
            alert_tier = hostTier;
          };
          annotations =
            {
              summary = "Disk Filling Fast (<24h)";
              description = "At the current 4-hour write rate, filesystem {{ $labels.mountpoint }} on {{ $labels.instance }} is predicted to fill within 24 hours.";
            }
            // hostClick;
        }
        {
          alert = "HostRecentlyRebooted";
          # Silent (tier 0) inhibition source: suppresses transient shutdown/boot log alerts for 10m post-boot
          expr = ''(time() - node_boot_time_seconds) < 600'';
          "for" = "0s";
          labels = {
            severity = "info";
            alert_tier = "0";
          };
          annotations = {
            summary = "Recently Rebooted";
            description = "Inhibits transient shutdown and boot log alerts on {{ $labels.instance }} for 10 minutes after boot.";
          };
        }
        {
          alert = "ProcessFileDescriptorsHigh";
          # Catches FD leaks before EMFILE crashes across Prometheus-scraped processes (and low-ulimit regressions)
          expr = ''process_open_fds / (process_max_fds > 0) > 0.8'';
          "for" = "10m";
          labels = {
            severity = "warning";
            alert_tier = hostTier;
          };
          annotations =
            {
              summary = "High FD Usage ({{ $labels.job }})";
              description = "{{ $labels.job }} on {{ $labels.instance }} is using {{ $value | humanizePercentage }} of its file descriptor limit.";
            }
            // jobLogsClick;
        }
      ];
    }
    {
      name = "alerts-log-pipeline";
      rules = [
        {
          alert = "LokiDown";
          expr = ''up{job="loki"} == 0'';
          "for" = "3m";
          labels = {
            severity = "critical";
            alert_tier = pipelineTier;
            service_name = "loki";
          };
          annotations =
            {
              summary = "Service Down";
              description = "Central Loki instance on {{ $labels.instance }} is unreachable or failing metrics scrapes for 3 minutes.";
            }
            // pipelineClick;
        }
        {
          alert = "AlloyTargetDown";
          # Detect both failed self-scrape (up==0) and remote_write silence when Alloy container stops
          expr = ''(up{job="alloy"} == 0) or ((loki_write_sent_entries_total offset 10m) unless loki_write_sent_entries_total)'';
          "for" = "5m";
          labels = {
            severity = "critical";
            alert_tier = pipelineTier;
            service_name = "alloy";
          };
          annotations =
            {
              summary = "Collector Down";
              description = "Grafana Alloy on {{ $labels.instance }} stopped reporting metrics or failed self-scrape for 5 minutes.";
            }
            // pipelineClick;
        }
        {
          alert = "AlloyDroppingLogs";
          expr = ''sum by (instance) (increase(loki_write_dropped_entries_total[10m])) > 0'';
          "for" = "5m";
          labels = {
            severity = "critical";
            alert_tier = pipelineTier;
            service_name = "alloy";
          };
          annotations =
            {
              summary = "Dropping Logs";
              description = "Grafana Alloy on {{ $labels.instance }} permanently dropped {{ $value | printf \"%.0f\" }} log entries over the last 10 minutes.";
            }
            // pipelineClick;
        }
        {
          alert = "AlloyRemoteWriteFailures";
          expr = ''sum by (instance) (increase(prometheus_remote_storage_samples_failed_total[10m])) > 0'';
          "for" = "5m";
          labels = {
            severity = "warning";
            alert_tier = pipelineTier;
            service_name = "alloy";
          };
          annotations =
            {
              summary = "Remote Write Failures";
              description = "Grafana Alloy on {{ $labels.instance }} failed to remote-write {{ $value | printf \"%.0f\" }} metric samples over the last 10 minutes.";
            }
            // pipelineClick;
        }
        {
          alert = "AlloyLogScrapingStalled";
          expr = ''(sum by (instance) (rate(loki_write_sent_entries_total[15m])) == 0) and on (instance) (up{job="alloy"} == 1)'';
          "for" = "15m";
          labels = {
            severity = "warning";
            alert_tier = pipelineTier;
            service_name = "alloy";
          };
          annotations =
            {
              summary = "Log Scraping Stalled";
              description = "Alloy is running on {{ $labels.instance }} but shipped zero log entries to Loki over 15 minutes.";
            }
            // pipelineClick;
        }
        {
          alert = "LokiRulerEvalFailures";
          expr = ''sum by (instance) (increase(loki_ruler_evaluations_failed_total[15m])) > 0'';
          "for" = "10m";
          labels = {
            severity = "warning";
            alert_tier = pipelineTier;
            service_name = "loki";
          };
          annotations =
            {
              summary = "Ruler Eval Failures";
              description = "Loki Ruler on {{ $labels.instance }} failed {{ $value | printf \"%.0f\" }} LogQL rule evaluations in 15 minutes.";
            }
            // lokiLogsClick;
        }
        {
          alert = "LokiDiscardingLogs";
          expr = ''sum by (instance, reason) (rate(loki_discarded_samples_total[5m])) > 0'';
          "for" = "5m";
          labels = {
            severity = "warning";
            alert_tier = pipelineTier;
            service_name = "loki";
          };
          annotations =
            {
              summary = "Discarding Logs ({{ $labels.reason }})";
              description = "Loki on {{ $labels.instance }} is rejecting incoming log samples (reason: {{ $labels.reason }}).";
            }
            // lokiLogsClick;
        }
      ];
    }
  ];
}
