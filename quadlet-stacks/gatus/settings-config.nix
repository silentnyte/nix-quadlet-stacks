{
  lib,
  stackCommon,
  systemInfo,
  ...
}: let
  hasNtfy = stackCommon.ntfyUrl != null;
  hasSmtp = stackCommon.smtp.host != null && stackCommon.smtp.password != null;

  defaultAlert = {
    "failure-threshold" = 3;
    "success-threshold" = 2;
    "send-on-resolved" = true;
  };
in {
  storage = {
    type = "sqlite";
    path = "/data/data.db";
  };

  alerting =
    lib.optionalAttrs hasNtfy {
      ntfy = {
        url = "$NTFY_URL";
        token = "$NTFY_ALERT_TOKEN";
        topic = "alerts-high";
        priority = 4;
        "default-alert" = defaultAlert;
      };
    }
    // lib.optionalAttrs hasSmtp {
      email = {
        from = "$SMTP_FROM";
        username = "$SMTP_USERNAME";
        password = "$SMTP_PASSWORD";
        host = stackCommon.smtp.host;
        port = stackCommon.smtp.port;
        to = systemInfo.adminUser.email;
        "default-alert" = defaultAlert;
      };
    };

  endpoints = [
    # Endpoints are now declared via gatus-ext in individual container modules
    # and automatically collected into the Gatus configuration.
  ];
}
