lib: cfg: {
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
    logLevel = lib.mkDefault "info";
    logToFile = lib.mkDefault "false";
  };

  mqtt =
    {
      disabled = lib.mkDefault (!cfg.mqtt.enable);
    }
    // lib.optionalAttrs cfg.mqtt.enable {
      host = lib.mkDefault cfg.mqtt.host;
      port = lib.mkDefault cfg.mqtt.port;
      prefix = lib.mkDefault cfg.mqtt.prefix;
      auth = lib.mkDefault (cfg.mqtt.user != null || cfg.mqtt.password != null);
      username = lib.mkDefault (
        if cfg.mqtt.user != null
        then cfg.mqtt.user
        else ""
      );
    };

  gateway = {
    authEnabled = lib.mkDefault (cfg.defaultPassword != null);
    hassDiscovery = lib.mkDefault cfg.mqtt.enable;
    logLevel = lib.mkDefault "info";
    logToFile = lib.mkDefault "false";
  };
}
