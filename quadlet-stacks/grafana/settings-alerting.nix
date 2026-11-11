{
  appCfg,
  stackCommon,
  ...
}: {
  apiVersion = 1;
  contactPoints = [
    {
      orgId = 1;
      name = "alertmanager";
      receivers = [
        {
          uid = "alertmanager";
          type = "prometheus-alertmanager";
          settings = {
            url = stackCommon.alertmanagerUrl;
          };
        }
      ];
    }
  ];
  policies = [
    {
      orgId = 1;
      receiver = "alertmanager";
      group_by = ["alertname" "grafana_folder"];
    }
  ];
  groups = [
    {
      orgId = 1;
      name = "error-logs";
      folder = "Logs";
      interval = "1m";
      rules = [
        {
          uid = "error-logs-1";
          title = "ErrorLogEvents";
          condition = "C";
          data = [
            {
              refId = "A";
              datasourceUid = "loki";
              relativeTimeRange = {
                from = 300;
                to = 0;
              };
              model = {
                # Disabled to reduce alert fatigue
                # expr = ''sum by (container_name, log_message) (count_over_time({level=~"error|warn"} | regexp "(?s)(?P<log_message>.*)" [5m])) > 0'';
                expr = ''sum by (container_name, level, instance) (count_over_time({level=~"error|warn"} [5m])) > 0'';
                hide = false;
                refId = "A";
              };
            }
            {
              refId = "B";
              datasourceUid = "__expr__";
              model = {
                refId = "B";
                type = "reduce";
                datasource = {
                  type = "__expr__";
                  uid = "__expr__";
                };
                expression = "A";
                reducer = "last";
                settings = {
                  mode = "dropNN";
                };
              };
            }
            {
              refId = "C";
              datasourceUid = "__expr__";
              model = {
                refId = "C";
                type = "math";
                datasource = {
                  type = "__expr__";
                  uid = "__expr__";
                };
                expression = "$B > 0";
              };
            }
          ];
          annotations = {
            summary = "{{ $labels.level | toUpper }} in {{ $labels.container_name }} on {{ $labels.instance }}";
            description = "Container {{ $labels.container_name }} (level: {{ $labels.level | toUpper }}) on host {{ $labels.instance }} reported error/warning log events in the last 5 minutes.\n\nView logs: ${appCfg.meta.externalUrl}/explore?left=%5B%22now-1h%22,%22now%22,%22loki%22,%7B%22expr%22:%22%7Bcontainer_name%3D%5C%22{{ $labels.container_name }}%5C%22,level%3D%5C%22{{ $labels.level }}%5C%22,instance%3D%5C%22{{ $labels.instance }}%5C%22%7D%22%7D%5D";
          };
          labels = {
            severity = "warning";
          };
        }
      ];
    }
  ];
}
