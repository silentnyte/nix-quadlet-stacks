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
