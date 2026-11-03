# ESPHome Stack

Control ESP8266 and ESP32 microcontrollers via simple configuration files

**Official Documentation & Config Instructions**: <https://esphome.io/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.esphome = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  devices = [ ];
  password = config.sops.secrets."esphome/password".path;
  secrets = config.sops.secrets."esphome/secrets".path;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `devices` | `listOf str` | `[ ]` | List of host USB serial devices to pass to container for flashing. |
| `password` | `null or path` | `null` | Path to the sops-managed secret file containing the ESPHome dashboard password. |
| `secrets` | `null or path` | `null` | Path to the sops-managed secrets.yaml file containing ESPHome secrets (!secret). |

