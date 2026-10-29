{
  groups = [
    {
      name = "alerts-host-resources";
      rules = [
        {
          alert = "HostDown";
          expr = ''up{job=~".*node.*"} == 0'';
          "for" = "2m";
          labels = {
            severity = "critical";
          };
          annotations = {
            summary = "Host {{ $labels.instance }} is down";
            description = "Node exporter on {{ $labels.instance }} has been unreachable for more than 2 minutes.";
          };
        }
        {
          alert = "HostTemperatureHigh";
          expr = ''(node_hwmon_temp_celsius > 75) or (node_thermal_zone_temp > 75)'';
          "for" = "5m";
          labels = {
            severity = "warning";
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
          };
          annotations = {
            summary = "Disk filling rapidly on {{ $labels.instance }}";
            description = "At the current 4-hour write rate, root filesystem on {{ $labels.instance }} is predicted to fill within 24 hours.";
          };
        }
      ];
    }
  ];
}
