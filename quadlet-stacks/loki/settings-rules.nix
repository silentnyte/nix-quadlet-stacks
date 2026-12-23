{
  lib,
  stackCommon,
  ...
}: let
  clickAnnotations = lib.optionalAttrs (stackCommon.grafanaUrl != null) {
    click_url = "${stackCommon.grafanaUrl}/d/logs-system?from=now-1h&to=now&var-instance={{ $labels.instance }}&var-service_name={{ $labels.service_name }}";
  };
  traefikClickAnnotations = lib.optionalAttrs (stackCommon.grafanaUrl != null) {
    click_url = "${stackCommon.grafanaUrl}/d/logs-traefik?from=now-1h&to=now&var-instance={{ $labels.instance }}&var-service={{ $labels.service }}";
  };
in {
  groups = [
    {
      name = "loki-log-critical";
      rules = [
        {
          alert = "ContainerFatalLogEvent";
          expr = ''sum by (instance, service_name, log_source, alert_tier) (count_over_time({log_source="container", alert_tier=~"5|4|3|2", level=~"error|err|crit|alert|emerg"} |~ "(?i)(fatal|panic:|segfault|out of memory|oom-killer|database disk image is malformed|corrupt|unrecoverable)" != "No administrator action is needed" != "the database system is starting up" [5m])) >= 1'';
          "for" = "1m";
          keep_firing_for = "10m";
          labels = {
            severity = "critical";
          };
          annotations =
            {
              summary = "Fatal Container Log";
              description = "Container {{ $labels.service_name }} on {{ $labels.instance }} logged a fatal/panic/OOM/corruption signature in the last 5 minutes.";
            }
            // clickAnnotations;
        }
        {
          alert = "HostCriticalLogEvent";
          expr = ''
            (sum by (instance, service_name, log_source, alert_tier) (count_over_time({log_source="host", alert_tier=~"5|4|3|2", level=~"emerg|alert|crit"} != "-startup-" != "watchdog did not stop!" [5m])) >= 1)
            or
            (sum by (instance, service_name, log_source, alert_tier) (count_over_time({log_source="host", alert_tier=~"5|4|3|2"} |~ "(?i)(Out of memory|Killed process|I/O error|EXT4-fs error|BTRFS error|XFS.*error|segfault at|Failed with result|Entered failed state)" != "-startup-" != "watchdog did not stop!" [5m])) >= 1)
          '';
          "for" = "1m";
          keep_firing_for = "10m";
          labels = {
            severity = "critical";
          };
          annotations =
            {
              summary = "Critical Host Event";
              description = "Host unit {{ $labels.service_name }} on {{ $labels.instance }} reported a critical/kernel/unit-failure log event in the last 5 minutes.";
            }
            // clickAnnotations;
        }
      ];
    }
    {
      name = "loki-log-errors";
      rules = [
        {
          alert = "SustainedErrorLogSpike";
          # Lookback [3m] is strictly shorter than `for = 5m` so brief reboot/restart bursts cannot satisfy `for`
          expr = ''sum by (instance, service_name, log_source, alert_tier) (count_over_time({job!~"traefik-access|blocky-queries", alert_tier=~"5|4|3", level=~"error|err|crit|alert|emerg"} !~ "Failed to forward alert to ntfy.*(connection refused|no route to host|i/o timeout|502 Bad Gateway|503 Service Unavailable)" [3m])) >= 5'';
          "for" = "5m";
          keep_firing_for = "15m";
          labels = {
            severity = "warning";
          };
          annotations =
            {
              summary = "Error Log Spike";
              description = "{{ $labels.service_name }} ({{ $labels.log_source }}) on {{ $labels.instance }} logged {{ $value }} error entries over 3 minutes.";
            }
            // clickAnnotations;
        }
      ];
    }
    {
      name = "loki-log-security-and-edge";
      rules = [
        {
          alert = "TraefikUpstream5xxSpike";
          # Lookback [3m] is strictly shorter than `for = 5m` so brief restart/deploy 502 bursts cannot satisfy `for`
          expr = ''sum by (instance, service_name, log_source, alert_tier, service) (count_over_time({job="traefik-access", alert_tier=~"5|4|3", status_class="5xx"} | service != "" [3m])) >= 15'';
          "for" = "5m";
          keep_firing_for = "10m";
          labels = {
            severity = "warning";
          };
          annotations =
            {
              summary = "Upstream 5xx Spike ({{ $labels.service }})";
              description = "Traefik on {{ $labels.instance }} returned {{ $value }} HTTP 5xx responses for service {{ $labels.service }} in 3 minutes.";
            }
            // traefikClickAnnotations;
        }
        {
          alert = "AuthFailureBurst";
          expr = ''sum by (instance, service_name, log_source, alert_tier) (count_over_time({service_name=~"authelia|lldap|vaultwarden", alert_tier=~"5|4|3", level=~"warn|warning|error|err"} |~ "(?i)(unsuccessful|invalid credentials|authentication failed|failed login)" [5m])) >= 15'';
          "for" = "2m";
          keep_firing_for = "15m";
          labels = {
            severity = "warning";
          };
          annotations =
            {
              summary = "Auth Failure Burst";
              description = "{{ $labels.service_name }} on {{ $labels.instance }} logged {{ $value }} failed authentication attempts in 5 minutes.";
            }
            // clickAnnotations;
        }
      ];
    }
    {
      name = "loki-log-info";
      rules = [
        {
          alert = "SustainedWarningLogSpike";
          # Lookback [5m] is strictly shorter than `for = 10m` so brief bursts cannot satisfy `for`
          expr = ''sum by (instance, service_name, log_source, alert_tier) (count_over_time({job!~"traefik-access|blocky-queries", alert_tier=~"5|4", level=~"warn|warning"} [5m])) >= 15'';
          "for" = "10m";
          keep_firing_for = "30m";
          labels = {
            severity = "info";
          };
          annotations =
            {
              summary = "Warning Log Spike";
              description = "{{ $labels.service_name }} ({{ $labels.log_source }}) on {{ $labels.instance }} logged {{ $value }} warnings over 5 minutes.";
            }
            // clickAnnotations;
        }
      ];
    }
  ];
}
