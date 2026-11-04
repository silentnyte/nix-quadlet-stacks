lib: cfg: {
  zwave = {
    port = lib.mkDefault (
      if cfg.serialPort != null
      then cfg.serialPort
      else "/dev/zwave"
    );
    commandsTimeout = lib.mkDefault 60;
    logLevel = lib.mkDefault "info";
    logEnabled = lib.mkDefault true;
    enableSoftReset = lib.mkDefault false;
  };

  mqtt =
    {
      disabled = lib.mkDefault (!cfg.mqtt.enable);
    }
    // lib.optionalAttrs cfg.mqtt.enable {
      name = lib.mkDefault cfg.mqtt.name;
      host = lib.mkDefault cfg.mqtt.host;
      port = lib.mkDefault cfg.mqtt.port;
      prefix = lib.mkDefault cfg.mqtt.prefix;
      discoveryPrefix = lib.mkDefault cfg.mqtt.discoveryPrefix;
      auth = lib.mkDefault (cfg.mqtt.user != null || cfg.mqtt.password != null);
      user = lib.mkDefault (
        if cfg.mqtt.user != null
        then cfg.mqtt.user
        else ""
      );
    };
}
