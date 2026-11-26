{
  lib,
  stackCommon,
  ...
}:
with lib; {
  ntfy = {
    baseurl = stackCommon.ntfyUrl;
    notification = {
      topic = mkDefault ''
        labels.alert_tier == "2" ? "alerts-low" :
        (labels.alert_tier == "3" ? (labels.severity == "critical" ? "alerts-default" : "alerts-low") :
        (labels.alert_tier == "4" ? (labels.severity == "critical" ? "alerts-high" : (labels.severity == "warning" ? "alerts-default" : "alerts-low")) :
        (labels.severity == "critical" ? "alerts-urgent" : (labels.severity == "warning" ? "alerts-high" : "alerts-default"))))
      '';
      priority = mkDefault ''
        status == "resolved" ? "2" :
        (labels.alert_tier == "2" ? "2" :
        (labels.alert_tier == "3" ? (labels.severity == "critical" ? "3" : "2") :
        (labels.alert_tier == "4" ? (labels.severity == "critical" ? "4" : (labels.severity == "warning" ? "3" : "2")) :
        (labels.severity == "critical" ? "5" : (labels.severity == "warning" ? "4" : "3")))))
      '';
      tags = mkDefault [
        {
          tag = "white_check_mark";
          condition = ''status == "resolved"'';
        }
        {
          tag = "rotating_light";
          condition = ''status == "firing" && (labels.alert_tier == "5" || labels.alert_tier == nil) && labels.severity == "critical"'';
        }
        {
          tag = "warning";
          condition = ''status == "firing" && (((labels.alert_tier == "5" || labels.alert_tier == nil) && labels.severity == "warning") || (labels.alert_tier == "4" && labels.severity == "critical"))'';
        }
        {
          tag = "bell";
          condition = ''status == "firing" && (((labels.alert_tier == "5" || labels.alert_tier == nil) && labels.severity == "info") || (labels.alert_tier == "4" && labels.severity == "warning") || (labels.alert_tier == "3" && labels.severity == "critical"))'';
        }
        {
          tag = "information_source";
          condition = ''status == "firing" && ((labels.alert_tier == "4" && labels.severity == "info") || (labels.alert_tier == "3" && labels.severity == "warning") || (labels.alert_tier == "2" && labels.severity == "critical"))'';
        }
      ];
      templates = {
        title = mkDefault ''{{ if eq .Status "resolved" }}[RESOLVED] {{ end }}{{ with .Labels.service_name }}{{ . }} ({{ or $.Labels.instance "unknown" }}){{ else }}{{ or .Labels.instance "unknown" }}{{ end }}: {{ index .Annotations "summary" }}'';
        description = mkDefault "{{ index .Annotations \"description\" }}\nRule: {{ .Labels.alertname }} · Severity: {{ .Labels.severity }}{{ with .Labels.log_source }} · Source: {{ . }}{{ end }}{{ with .Labels.alert_tier }} · T{{ . }}{{ end }}";
      };
      headers = {
        X-Click = mkDefault ''{{ or (index .Annotations "click_url") .GeneratorURL }}'';
      };
    };
  };
}
