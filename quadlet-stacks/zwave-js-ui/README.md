# Z-Wave JS UI Stack

Z-Wave control panel and MQTT gateway

**Official Documentation & Config Instructions**: <https://zwave-js.github.io/zwave-js-ui>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.zwave-js-ui = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  defaultPassword = config.sops.secrets."zwave-js-ui/default_password".path;
  defaultUsername = "admin";
  devices = [ ];
  mqtt = {
    discoveryPrefix = "zwavejs2mqtt_";
    enable = false;
    host = "mosquitto";
    name = "zwave";
    password = config.sops.secrets."zwave-js-ui/password".path;
    port = 1883;
    prefix = "zwave";
    user = "mqtt_user";
  };
  securityKeys = {
    lrS2AccessControl = config.sops.secrets."zwave-js-ui/lr_s2_access_control".path;
    lrS2Authenticated = config.sops.secrets."zwave-js-ui/lr_s2_authenticated".path;
    s0Legacy = config.sops.secrets."zwave-js-ui/s0_legacy".path;
    s2AccessControl = config.sops.secrets."zwave-js-ui/s2_access_control".path;
    s2Authenticated = config.sops.secrets."zwave-js-ui/s2_authenticated".path;
    s2Unauthenticated = config.sops.secrets."zwave-js-ui/s2_unauthenticated".path;
  };
  serialPort = "value";
  sessionSecret = config.sops.secrets."zwave-js-ui/session_secret".path;
  settings = {
      # settings
    };
  settingsFile = {
      # settings
    };
  trustProxy = "1";
  wsPort = 3000;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `defaultPassword` | `null or path` | `null` | Path to secret file containing the default password for Z-Wave JS UI when authentication is enabled (DEFAULT_PASSWORD). |
| `defaultUsername` | `null or str` | `"admin"` | Default username for Z-Wave JS UI web control panel when authentication is enabled (DEFAULT_USERNAME). |
| `devices` | `listOf str` | `[ ]` | List of host USB serial devices to pass to container (e.g. ['/dev/serial/by-id/...:/dev/zwave']). Defaults to serialPort when it is a local /dev path. |
| `mqtt.discoveryPrefix` | `str` | `"zwavejs2mqtt_"` | Prefix used for MQTT Discovery unique_id of entities (UID_DISCOVERY_PREFIX). |
| `mqtt.enable` | `bool` | `false` | Whether to enable MQTT gateway functionality in Z-Wave JS UI. Defaults to true when mqtt.password is configured. |
| `mqtt.host` | `str` | `"mosquitto"` | MQTT broker hostname or IP address. |
| `mqtt.name` | `str` | `"zwave"` | A unique name that identifies the Gateway when connecting to the MQTT broker. |
| `mqtt.password` | `null or path` | `null` | Path to the secret file containing the MQTT password. |
| `mqtt.port` | `port` | `1883` | MQTT broker port. |
| `mqtt.prefix` | `str` | `"zwave"` | Base MQTT topic prefix where all values are published. |
| `mqtt.user` | `null or str` | `"mqtt_user"` | MQTT username. |
| `securityKeys.lrS2AccessControl` | `null or path` | `null` | Path to secret containing the Long Range S2 Access Control key (32 hex characters). |
| `securityKeys.lrS2Authenticated` | `null or path` | `null` | Path to secret containing the Long Range S2 Authenticated key (32 hex characters). |
| `securityKeys.s0Legacy` | `null or path` | `null` | Path to secret containing the S0 Legacy key (32 hex characters). |
| `securityKeys.s2AccessControl` | `null or path` | `null` | Path to secret containing the S2 Access Control key (32 hex characters). |
| `securityKeys.s2Authenticated` | `null or path` | `null` | Path to secret containing the S2 Authenticated key (32 hex characters). |
| `securityKeys.s2Unauthenticated` | `null or path` | `null` | Path to secret containing the S2 Unauthenticated key (32 hex characters). |
| `serialPort` | `null or str` | `null` | Path to the host Z-Wave USB adapter device. |
| `sessionSecret` | `null or path` | `null` | Path to the sops-managed secret file containing the web UI session secret (SESSION_SECRET). |
| `settings` | `JSON value` | `{ }` | Structured configuration settings for Z-Wave JS UI. These values are merged and provided to the container via `settingsFile`. <https://zwave-js.github.io/zwave-js-ui/#/guide/settings> |
| `settingsFile` | `path` | `<derivation settings.json>` | Generated configuration JSON file for Z-Wave JS UI. |
| `trustProxy` | `str` | `"1"` | Configures Express trust proxy setting. Accepts hop count ('1'), CIDRs, or presets like 'loopback,linklocal,uniquelocal'. Avoid 'true' which triggers ERR_ERL_PERMISSIVE_TRUST_PROXY. |
| `wsPort` | `port` | `3000` | WebSocket server port for Home Assistant integration. Set to null to disable exposing on host. |

