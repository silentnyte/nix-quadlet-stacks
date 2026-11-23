{
  cfg ? {
    hostAlertTier = 5;
    pipelineAlertTier = 5;
  },
  ...
}: let
  hostTier = toString (cfg.hostAlertTier or 5);
  pipelineTier = toString (cfg.pipelineAlertTier or 5);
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
          annotations = {
            summary = "High temperature on {{ $labels.instance }}";
            description = "Hardware temperature sensor on {{ $labels.instance }} is above 75°C for 5 minutes.";
          };
        }
        {
          alert = "HostTemperatureCritical";
          expr = ''(node_hwmon_temp_celsius >= node_hwmon_temp_crit_celsius) or (node_thermal_zone_temp > 85)'';
          "for" = "1m";
          labels = {
            severity = "critical";
            alert_tier = hostTier;
          };
          annotations = {
            summary = "CRITICAL temperature on {{ $labels.instance }}";
            description = "Hardware temperature sensor on {{ $labels.instance }} reached critical threshold (>85°C).";
          };
        }
        {
          alert = "HostCpuStarvation";
          expr = ''node_load15 / count without (cpu, mode) (node_cpu_seconds_total{mode="idle"}) > 2.0'';
          "for" = "15m";
          labels = {
            severity = "warning";
            alert_tier = hostTier;
          };
          annotations = {
            summary = "High CPU load starvation on {{ $labels.instance }}";
            description = "15-minute load average on {{ $labels.instance }} is more than 2x the available CPU cores.";
          };
        }
        {
          alert = "HostSustainedCpuSaturation";
          expr = ''(1 - avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m]))) * 100 > 95'';
          "for" = "30m";
          labels = {
            severity = "warning";
            alert_tier = hostTier;
          };
          annotations = {
            summary = "Sustained CPU saturation on {{ $labels.instance }}";
            description = "CPU utilization on {{ $labels.instance }} has been above 95% continuously for more than 30 minutes.";
          };
        }
        {
          alert = "HostMemoryExhausted";
          expr = ''(node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) < 0.05'';
          "for" = "5m";
          labels = {
            severity = "critical";
            alert_tier = hostTier;
          };
          annotations = {
            summary = "Critically low memory on {{ $labels.instance }}";
            description = "Available RAM on {{ $labels.instance }} is below 5% for more than 5 minutes.";
          };
        }
        {
          alert = "DiskSpaceCritical";
          expr = ''(node_filesystem_avail_bytes{mountpoint="/", fstype!~"rootfs|overlay"} / node_filesystem_size_bytes{mountpoint="/", fstype!~"rootfs|overlay"}) < 0.10'';
          "for" = "5m";
          labels = {
            severity = "critical";
            alert_tier = hostTier;
          };
          annotations = {
            summary = "Disk space critically low on {{ $labels.instance }}";
            description = "Root partition on {{ $labels.instance }} has less than 10% free space remaining.";
          };
        }
        {
          alert = "DiskFillingFast";
          expr = ''(predict_linear(node_filesystem_free_bytes{mountpoint="/", fstype!~"rootfs|overlay"}[4h], 24 * 3600) < 0) and (node_filesystem_avail_bytes{mountpoint="/", fstype!~"rootfs|overlay"} / node_filesystem_size_bytes{mountpoint="/", fstype!~"rootfs|overlay"} < 0.25)'';
          "for" = "15m";
          labels = {
            severity = "warning";
            alert_tier = hostTier;
          };
          annotations = {
            summary = "Disk filling rapidly on {{ $labels.instance }}";
            description = "At the current 4-hour write rate, root filesystem on {{ $labels.instance }} is predicted to fill within 24 hours.";
          };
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
          annotations = {
            summary = "Loki is down on {{ $labels.instance }}";
            description = "Central Loki instance on {{ $labels.instance }} is unreachable or failing metrics scrapes for 3 minutes.";
          };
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
          annotations = {
            summary = "Alloy collector down on {{ $labels.instance }}";
            description = "Grafana Alloy on {{ $labels.instance }} stopped reporting metrics or failed self-scrape for 5 minutes.";
          };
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
          annotations = {
            summary = "Alloy dropping logs on {{ $labels.instance }}";
            description = "Grafana Alloy on {{ $labels.instance }} permanently dropped {{ $value | printf \"%.0f\" }} log entries over the last 10 minutes.";
          };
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
          annotations = {
            summary = "Alloy Prometheus remote_write failures on {{ $labels.instance }}";
            description = "Grafana Alloy on {{ $labels.instance }} failed to remote-write {{ $value | printf \"%.0f\" }} metric samples over the last 10 minutes.";
          };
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
          annotations = {
            summary = "Alloy log scraping stalled on {{ $labels.instance }}";
            description = "Alloy is running on {{ $labels.instance }} but shipped zero log entries to Loki over 15 minutes.";
          };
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
          annotations = {
            summary = "Loki ruler evaluation failures on {{ $labels.instance }}";
            description = "Loki Ruler on {{ $labels.instance }} failed {{ $value | printf \"%.0f\" }} LogQL rule evaluations in 15 minutes.";
          };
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
          annotations = {
            summary = "Loki discarding incoming logs ({{ $labels.reason }})";
            description = "Loki on {{ $labels.instance }} is rejecting incoming log samples (reason: {{ $labels.reason }}).";
          };
        }
      ];
    }
  ];
}
