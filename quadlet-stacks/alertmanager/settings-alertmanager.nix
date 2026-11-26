{lib, ...}:
with lib; let
  mkRoute = {
    receiver,
    groupWait,
    groupInterval,
    repeatInterval,
  }: matchers: {
    inherit matchers receiver;
    group_wait = groupWait;
    group_interval = groupInterval;
    repeat_interval = repeatInterval;
  };

  urgentNoResolveRoute = mkRoute {
    receiver = "ntfy-urgent-no-resolve";
    groupWait = "30s";
    groupInterval = "5m";
    repeatInterval = "1h";
  };

  highNoResolveRoute = mkRoute {
    receiver = "ntfy-high-no-resolve";
    groupWait = "5m";
    groupInterval = "1h";
    repeatInterval = "1h";
  };

  urgentRoute = mkRoute {
    receiver = "ntfy-urgent";
    groupWait = "30s";
    groupInterval = "5m";
    repeatInterval = "1h";
  };

  highRoute = mkRoute {
    receiver = "ntfy-high";
    groupWait = "5m";
    groupInterval = "1h";
    repeatInterval = "1h";
  };

  defaultRoute = mkRoute {
    receiver = "ntfy-default";
    groupWait = "5m";
    groupInterval = "24h";
    repeatInterval = "24h";
  };

  lowRoute = mkRoute {
    receiver = "ntfy-low";
    groupWait = "10m";
    groupInterval = "120h";
    repeatInterval = "120h";
  };

  mkNtfyReceiver = name: sendResolved: {
    inherit name;
    webhook_configs = [
      {
        url = "http://127.0.0.1:8000/hook";
        send_resolved = sendResolved;
      }
    ];
  };
in {
  route = {
    receiver = "ntfy-default";
    group_by = mkDefault ["alertname" "instance" "service_name"];
    group_wait = mkDefault "5m";
    group_interval = mkDefault "24h";
    repeat_interval = mkDefault "24h";
    routes = [
      # Silenced (tier 0) and events demoted below priority 2 (low) are dropped
      {
        matchers = ["alert_tier=\"0\""];
        receiver = "null";
      }
      {
        matchers = ["alert_tier=\"3\"" "severity=\"info\""];
        receiver = "null";
      }
      {
        matchers = ["alert_tier=\"2\"" "severity=~\"warning|info\""];
        receiver = "null";
      }
      # One-shot log event alerts: omit resolved pings when the rolling 5m window ages out
      (urgentNoResolveRoute ["alertname=~\"ContainerFatalLogEvent|HostCriticalLogEvent\"" "alert_tier=~\"5|\"" "severity=\"critical\""])
      (highNoResolveRoute ["alertname=~\"ContainerFatalLogEvent|HostCriticalLogEvent\"" "alert_tier=\"4\"" "severity=\"critical\""])
      # Priority 5 — Urgent (immediate)
      (urgentRoute ["alert_tier=~\"5|\"" "severity=\"critical\""])
      # Priority 4 — High (hourly)
      (highRoute ["alert_tier=~\"5|\"" "severity=\"warning\""])
      (highRoute ["alert_tier=\"4\"" "severity=\"critical\""])
      # Priority 3 — Default (daily)
      (defaultRoute ["alert_tier=~\"5|\"" "severity=\"info\""])
      (defaultRoute ["alert_tier=\"4\"" "severity=\"warning\""])
      (defaultRoute ["alert_tier=\"3\"" "severity=\"critical\""])
      # Priority 2 — Low (weekly)
      (lowRoute ["alert_tier=\"4\"" "severity=\"info\""])
      (lowRoute ["alert_tier=\"3\"" "severity=\"warning\""])
      (lowRoute ["alert_tier=\"2\"" "severity=\"critical\""])
    ];
  };
  inhibit_rules = [
    {
      source_matchers = ["severity=\"critical\""];
      target_matchers = ["severity=~\"warning|info\""];
      equal = ["instance" "service_name"];
    }
    {
      source_matchers = ["alertname=~\"LokiDown|AlloyTargetDown\""];
      target_matchers = ["alertname=~\"AlloyLogScrapingStalled|AlloyDroppingLogs|ContainerFatalLogEvent|HostCriticalLogEvent|SustainedErrorLogSpike|SustainedWarningLogSpike\""];
      equal = ["instance"];
    }
    {
      # Suppress transient shutdown/boot log alerts for 10m after a host boots
      source_matchers = ["alertname=\"HostRecentlyRebooted\""];
      target_matchers = ["alertname=~\"HostCriticalLogEvent|SustainedErrorLogSpike|SustainedWarningLogSpike\""];
      equal = ["instance"];
    }
  ];
  receivers = [
    (mkNtfyReceiver "ntfy-urgent" true)
    (mkNtfyReceiver "ntfy-urgent-no-resolve" false)
    (mkNtfyReceiver "ntfy-high" true)
    (mkNtfyReceiver "ntfy-high-no-resolve" false)
    (mkNtfyReceiver "ntfy-default" false)
    (mkNtfyReceiver "ntfy-low" false)
    {
      name = "null";
    }
  ];
}
