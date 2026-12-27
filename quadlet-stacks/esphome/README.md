# ESPHome Stack

Control ESP8266 and ESP32 microcontrollers via simple configuration files

**Official Documentation & Config Instructions**: <https://esphome.io/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.esphome = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  adminPassword = config.sops.secrets."esphome/admin_password".path;
  adminUser = {
    displayName = "value";
    email = "admin@example.com";
    userName = "admin";
  };
  devices = [ ];
  enableRemoteBuildServer = false;
  secrets = config.sops.secrets."esphome/secrets".path;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `adminUser.displayName` | `null or str` | `null` | Optional human-readable display name. |
| `adminUser.email` | `str` | `"admin@example.com"` | Email address for account setup, notifications, or TLS certificates. |
| `adminUser.userName` | `str` | `"admin"` | Login username. |
| `devices` | `listOf str` | `[ ]` | List of host USB serial devices to pass to container for flashing. |
| `enableRemoteBuildServer` | `bool` | `false` | Enable the remote build server and publish port 6055. |
| `secrets` | `null or path` | `null` | Path to the sops-managed secrets.yaml file containing ESPHome secrets (!secret). |

