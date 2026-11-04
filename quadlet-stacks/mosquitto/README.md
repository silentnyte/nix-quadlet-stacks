# Eclipse Mosquitto Stack

Lightweight MQTT message broker for IoT and home automation

**Official Documentation & Config Instructions**: <https://mosquitto.org/documentation/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.mosquitto = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  allowAnonymous = true;
  clientPasswords = config.sops.secrets."mosquitto/client_passwords".path;
  settings = ''
    listener 1883
    allow_anonymous true
    persistence true
    persistence_location /mosquitto/data/
    
    
  '';
  settingsFile = {
      # settings
    };
  websocketPort = 25;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `allowAnonymous` | `bool` | `true` | Whether to allow anonymous connections without authentication. |
| `clientPasswords` | `null or path` | `null` | Path to a sops-managed password_file containing Mosquitto credentials. |
| `settings` | `strs concatenated with "\n"` | `'' listener 1883 allow_anonymous true persistence true persistence_location /mosquitto/data/ ''` | Raw configuration content for mosquitto.conf. |
| `settingsFile` | `path` | `<derivation mosquitto.conf>` | Path to the mosquitto.conf configuration file. |
| `websocketPort` | `port` | `null` | Optional port for MQTT over WebSockets. |

