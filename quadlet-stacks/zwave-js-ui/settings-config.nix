{
  lib,
  cfg,
  mqttCfg,
}: {
  zwave = {
    serverEnabled = lib.mkDefault (cfg.wsPort != null);
    serverPort = lib.mkDefault 3000;
    serverHost = lib.mkDefault "0.0.0.0";
    securityKeys = lib.mkDefault {};
    securityKeysLongRange = lib.mkDefault {};
    serverServiceDiscoveryDisabled = lib.mkDefault false;
    rf = {
      region = lib.mkDefault 1;
    };
    enableSoftReset = lib.mkDefault false;
    logLevel = lib.mkDefault "warn";
    logToFile = lib.mkDefault "false";
  };

  mqtt =
    {
      disabled = lib.mkDefault (!cfg.mqtt.enable);
    }
    // lib.optionalAttrs cfg.mqtt.enable {
      host = lib.mkDefault "mosquitto";
      port = lib.mkDefault (lib.toInt (mqttCfg.meta.port or "1883"));
      prefix = lib.mkDefault "zwave";
      auth = lib.mkDefault true;
      username = lib.mkDefault "iot_client";
    };

  gateway = {
    authEnabled = lib.mkDefault (cfg.defaultPassword != null);
    hassDiscovery = lib.mkDefault cfg.mqtt.enable;
    logLevel = lib.mkDefault "warn";
    logToFile = lib.mkDefault "false";
  };
}
