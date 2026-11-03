# Zigbee2MQTT Stack

Zigbee to MQTT bridge

**Official Documentation & Config Instructions**: <https://www.zigbee2mqtt.io/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.zigbee2mqtt = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "null";
  devices = [ ];
  homeassistant = true;
  mqtt = {
    password = config.sops.secrets."zigbee2mqtt/password".path;
    server = "mqtt://mosquitto:1883";
    user = "zigbee2mqtt_mqtt_user";
  };
  networkKey = config.sops.secrets."zigbee2mqtt/network_key".path;
  serial = {
    adapter = "value";
    port = "value";
  };
  settings = {
      # settings
    };
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `devices` | `listOf str` | `[ ]` | List of host USB serial devices to pass to container (e.g. ['/dev/ttyACM0:/dev/ttyACM0']). |
| `homeassistant` | `bool` | `true` | Whether to enable Home Assistant MQTT discovery. |
| `mqtt.password` | `null or path` | `null` | Path to the sops-managed secret file containing the MQTT password. |
| `mqtt.server` | `str` | `"mqtt://mosquitto:1883"` | MQTT broker connection URL. |
| `mqtt.user` | `null or str` | `"zigbee2mqtt_mqtt_user"` | MQTT username for broker authentication. |
| `networkKey` | `null or path` | `null` | Path to the sops-managed secret file containing the Zigbee network key. |
| `serial.adapter` | `null or one of "zstack", "deconz", "ember", "zigate"` | `null` | Adapter driver type to use (leave null for auto-detection). |
| `serial.port` | `null or str` | `null` | Serial device path or network coordinator address (e.g. 'tcp://192.0.2.0:8485'). |
| `settings` | `YAML 1.1 value` | `{ }` | Structured configuration settings for Zigbee2MQTT. Merged and serialized into `/app/data/configuration.yaml` via `settingsFile`. Note: Zigbee2MQTT automatically modifies `configuration.yaml` when pairing devices. If this option is left empty ({}), Zigbee2MQTT manages its configuration dynamically in dataDir. <https://www.zigbee2mqtt.io/guide/configuration/> |
| `settingsFile` | `null or path` | `null` | Generated configuration YAML file copied into Zigbee2MQTT data directory. |

