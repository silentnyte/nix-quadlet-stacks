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
  devices = [ ];
  extraEnv = {
      # settings
    };
  mqtt = {
    enable = false;
    password = config.sops.secrets."zwave-js-ui/password".path;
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
  wsPort = 3000;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `defaultPassword` | `null or path` | `null` | Path to secret file containing the default password for Z-Wave JS UI when authentication is enabled (DEFAULT_PASSWORD). |
| `devices` | `listOf str` | `[ ]` | List of host USB serial devices to pass to container (e.g. ['/dev/serial/by-id/...:/dev/zwave']). Defaults to serialPort when it is a local /dev path. |
| `extraEnv` | `attrsOf str` | `{ }` | Extra environment variables passed to the container. |
| `mqtt.enable` | `bool` | `false` | Whether to enable MQTT gateway functionality in Z-Wave JS UI. Defaults to true when mqtt.password is configured. |
| `mqtt.password` | `null or path` | `null` | Path to the secret file containing the MQTT password. |
| `securityKeys.lrS2AccessControl` | `null or path` | `null` | Path to secret containing the Long Range S2 Access Control key (32 hex characters). |
| `securityKeys.lrS2Authenticated` | `null or path` | `null` | Path to secret containing the Long Range S2 Authenticated key (32 hex characters). |
| `securityKeys.s0Legacy` | `null or path` | `null` | Path to secret containing the S0 Legacy key (32 hex characters). |
| `securityKeys.s2AccessControl` | `null or path` | `null` | Path to secret containing the S2 Access Control key (32 hex characters). |
| `securityKeys.s2Authenticated` | `null or path` | `null` | Path to secret containing the S2 Authenticated key (32 hex characters). |
| `securityKeys.s2Unauthenticated` | `null or path` | `null` | Path to secret containing the S2 Unauthenticated key (32 hex characters). |
| `serialPort` | `null or str` | `null` | Path to the host Z-Wave USB adapter device. |
| `sessionSecret` | `null or path` | `null` | Path to the sops-managed secret file containing the web UI session secret (SESSION_SECRET). |
| `settings` | `path or JSON value` | `{ }` | Structured configuration settings for Z-Wave JS UI. Merged into `/tmp/stacks/data/zwave-js-ui/settings.json` on startup. Override with a custom path to supply an external file. <https://zwave-js.github.io/zwave-js-ui/#/guide/settings> |
| `wsPort` | `port` | `3000` | WebSocket server port for Home Assistant integration. Set to null to disable exposing on host. |

