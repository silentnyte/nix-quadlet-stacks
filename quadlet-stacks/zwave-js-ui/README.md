# Z-Wave JS UI Stack

Z-Wave control panel and MQTT gateway

**Official Documentation & Config Instructions**: <https://zwave-js.github.io/zwave-js-ui>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.zwave-js-ui = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  devices = [ ];
  mqtt = {
    enable = false;
    host = "mosquitto";
    password = config.sops.secrets."zwave-js-ui/password".path;
    port = 1883;
    prefix = "zwave";
    user = "zwave-js-ui_mqtt_user";
  };
  securityKeys = {
    s0Legacy = config.sops.secrets."zwave-js-ui/s0_legacy".path;
    s2AccessControl = config.sops.secrets."zwave-js-ui/s2_access_control".path;
    s2Authenticated = config.sops.secrets."zwave-js-ui/s2_authenticated".path;
    s2Unauthenticated = config.sops.secrets."zwave-js-ui/s2_unauthenticated".path;
  };
  serialPort = "value";
  sessionSecret = config.sops.secrets."zwave-js-ui/session_secret".path;
  wsPort = 3000;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `devices` | `listOf str` | `[ ]` | List of host USB serial devices to pass to container (e.g. ['/dev/serial/by-id/...:/dev/zwave']). |
| `mqtt.enable` | `bool` | `false` | Whether to enable the MQTT gateway in Z-Wave JS UI. |
| `mqtt.host` | `str` | `"mosquitto"` | MQTT broker hostname or IP address. |
| `mqtt.password` | `null or path` | `null` | Path to the secret file containing the MQTT password. |
| `mqtt.port` | `port` | `1883` | MQTT broker port. |
| `mqtt.prefix` | `str` | `"zwave"` | Base MQTT topic prefix. |
| `mqtt.user` | `null or str` | `"zwave-js-ui_mqtt_user"` | MQTT username. |
| `securityKeys.s0Legacy` | `null or path` | `null` | Path to secret containing the S0 Legacy key (32 hex characters). |
| `securityKeys.s2AccessControl` | `null or path` | `null` | Path to secret containing the S2 Access Control key (32 hex characters). |
| `securityKeys.s2Authenticated` | `null or path` | `null` | Path to secret containing the S2 Authenticated key (32 hex characters). |
| `securityKeys.s2Unauthenticated` | `null or path` | `null` | Path to secret containing the S2 Unauthenticated key (32 hex characters). |
| `serialPort` | `null or str` | `null` | Path to the host Z-Wave USB adapter device. |
| `sessionSecret` | `null or path` | `null` | Path to the sops-managed secret file containing the web UI session secret. |
| `wsPort` | `port` | `3000` | WebSocket server port for Home Assistant integration. Set to null to disable exposing on host. |

