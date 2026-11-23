{
  lib,
  stackCommon,
  ...
}: let
  clickAnnotations = lib.optionalAttrs (stackCommon.grafanaUrl != null) {
    click_url = "${stackCommon.grafanaUrl}/explore?orgId=1&left=%5B%22now-1h%22,%22now%22,%22loki%22,%7B%22expr%22:%22%7Binstance%3D%5C%22{{ $labels.instance }}%5C%22,service_name%3D%5C%22{{ $labels.service_name }}%5C%22%7D%22%7D%5D";
  };
in {
  groups = [
    {
      name = "loki-log-critical";
      rules = [
        {
          alert = "ContainerFatalLogEvent";
          expr = ''sum by (instance, service_name, log_source, alert_tier) (count_over_time({log_source="container", alert_tier=~"5|4|3|2", level=~"error|err|crit|alert|emerg"} |~ "(?i)(fatal|panic:|segfault|out of memory|oom-killer|database disk image is malformed|corrupt|unrecoverable)" != "No administrator action is needed" [5m])) >= 1'';
          "for" = "1m";
          keep_firing_for = "10m";
          labels = {
            severity = "critical";
          };
          annotations =
            {
              summary = "Fatal log event in {{ $labels.service_name }} on {{ $labels.instance }}";
              description = "Container {{ $labels.service_name }} on {{ $labels.instance }} logged a fatal/panic/OOM/corruption signature in the last 5 minutes.";
            }
            // clickAnnotations;
        }
        {
          alert = "HostCriticalLogEvent";
          expr = ''
            (sum by (instance, service_name, log_source, alert_tier) (count_over_time({log_source="host", alert_tier=~"5|4|3|2", level=~"emerg|alert|crit"} != "-startup-" [5m])) >= 1)
            or
            (sum by (instance, service_name, log_source, alert_tier) (count_over_time({log_source="host", alert_tier=~"5|4|3|2"} |~ "(?i)(Out of memory|Killed process|I/O error|EXT4-fs error|BTRFS error|XFS.*error|segfault at|Failed with result|Entered failed state)" != "-startup-" [5m])) >= 1)
          '';
          "for" = "1m";
          keep_firing_for = "10m";
          labels = {
            severity = "critical";
          };
          annotations =
            {
              summary = "Critical host event in {{ $labels.service_name }} on {{ $labels.instance }}";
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
          expr = ''sum by (instance, service_name, log_source, alert_tier) (count_over_time({alert_tier=~"5|4|3", level=~"error|err|crit|alert|emerg"} [10m])) >= 10'';
          "for" = "5m";
          keep_firing_for = "15m";
          labels = {
            severity = "warning";
          };
          annotations =
            {
              summary = "Sustained error logs in {{ $labels.service_name }} on {{ $labels.instance }}";
              description = "{{ $labels.service_name }} ({{ $labels.log_source }}) on {{ $labels.instance }} logged {{ $value }} error entries over 10 minutes.";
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
          expr = ''sum by (instance, service_name, log_source, alert_tier, ServiceName) (count_over_time({job="traefik-access", alert_tier=~"5|4|3"} | json | DownstreamStatus >= 500 [5m])) >= 20'';
          "for" = "3m";
          keep_firing_for = "10m";
          labels = {
            severity = "warning";
          };
          annotations =
            {
              summary = "Traefik 5xx spike for {{ $labels.ServiceName }} on {{ $labels.instance }}";
              description = "Traefik on {{ $labels.instance }} returned {{ $value }} HTTP 5xx responses for service {{ $labels.ServiceName }} in 5 minutes.";
            }
            // clickAnnotations;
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
              summary = "Authentication failure burst in {{ $labels.service_name }} on {{ $labels.instance }}";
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
          expr = ''sum by (instance, service_name, log_source, alert_tier) (count_over_time({alert_tier=~"5|4", level=~"warn|warning"} [15m])) >= 30'';
          "for" = "10m";
          keep_firing_for = "30m";
          labels = {
            severity = "info";
          };
          annotations =
            {
              summary = "Sustained warning logs in {{ $labels.service_name }} on {{ $labels.instance }}";
              description = "{{ $labels.service_name }} ({{ $labels.log_source }}) on {{ $labels.instance }} logged {{ $value }} warnings over 15 minutes.";
            }
            // clickAnnotations;
        }
      ];
    }
  ];
}
