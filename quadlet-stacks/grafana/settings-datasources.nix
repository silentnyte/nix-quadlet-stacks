{
  lib,
  stackCommon,
  ...
}: {
  apiVersion = 1;
  datasources =
    (lib.optional (stackCommon.lokiUrl != null) {
      name = "Loki";
      uid = "loki";
      type = "loki";
      access = "proxy";
      url = stackCommon.lokiUrl;
      version = 1;
      editable = false;
      isDefault = true;
      # Loki's /loki/api/v1/drilldown-limits probe checks X-Scope-OrgID even when auth_enabled = false
      jsonData.httpHeaderName1 = "X-Scope-OrgID";
      secureJsonData.httpHeaderValue1 = "fake";
    })
    ++ (lib.optional (stackCommon.prometheusUrl != null) {
      name = "Prometheus";
      uid = "prometheus";
      type = "prometheus";
      access = "proxy";
      url = stackCommon.prometheusUrl;
      version = 1;
      editable = false;
      isDefault = false;
    });
}
