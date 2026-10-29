{
  storage = {
    type = "sqlite";
    path = "/data/data.db";
  };

  alerting = {
    ntfy = {
      url = "$NTFY_URL";
      token = "$NTFY_ALERT_TOKEN";
      topic = "alerts-gatus";
      priority = 2;
      "default-alert" = {
        "failure-threshold" = 1;
        "send-on-resolved" = true;
      };
    };
  };

  endpoints = [
    # Endpoints are now declared via gatus-ext in individual container modules
    # and automatically collected into the Gatus configuration.
  ];
}
