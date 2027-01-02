# Zigbee2MQTT Stack

Zigbee to MQTT bridge

**Official Documentation & Config Instructions**: <https://www.zigbee2mqtt.io/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.zigbee2mqtt = {
  enable = true;
  port = "null";
  devices = [ ];
  homeassistant = true;
  mqtt = {
    password = config.sops.secrets."zigbee2mqtt/password".path;
    server = "mqtt://mosquitto:1883";
    user = "iot_client";
  };
  serial = {
    port = "value";
  };
  settings = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `devices` | `listOf str` | `[ ]` | List of host USB serial devices to pass to container (e.g. ['/dev/ttyACM0:/dev/ttyACM0']). Defaults to serial.port when it is a local /dev path. |
| `homeassistant` | `bool` | `true` | Whether to enable Home Assistant MQTT discovery. |
| `mqtt.password` | `null or path` | `null` | Path to the sops-managed secret file containing the MQTT password. |
| `mqtt.server` | `str` | `"mqtt://mosquitto:1883"` | MQTT broker connection URL. |
| `mqtt.user` | `null or str` | `"iot_client"` | MQTT username for broker authentication. |
| `serial.port` | `null or str` | `null` | Serial device path or network coordinator address (e.g. 'tcp://192.0.2.0:8485'). |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Zigbee2MQTT (e.g. `mqtt.base_topic`, `serial.adapter`, `serial.baudrate`, `serial.rtscts`). Merged and serialized into `/app/data/configuration.yaml` via `stack-files`. Note: Zigbee2MQTT automatically modifies `configuration.yaml` when pairing devices. If using declarative `settings`, configure `devices = "devices.yaml";` and `groups = "groups.yaml";` so pairing data is not overwritten on restarts. If this option is left empty ({}), Zigbee2MQTT manages its configuration dynamically in dataDir. <https://www.zigbee2mqtt.io/guide/configuration/> |

