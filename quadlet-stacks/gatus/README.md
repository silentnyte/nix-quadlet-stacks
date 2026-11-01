# Gatus Stack

Monitors service health and uptime dynamically

**Official Documentation & Config Instructions**: <https://gatus.io/docs>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.gatus = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  extraEndpoints = [ ];
  ntfyAlertToken = config.sops.secrets."gatus/ntfy_alert_token".path;
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `extraEndpoints` | `listOf (attribute set)` | `[ ]` | List of additional Gatus endpoint definitions to monitor directly. <https://gatus.io/docs/endpoints> |
| `ntfyAlertToken` | `null or path` | `"<dummy-secret>"` | Path to the ntfy admin token secret file (NTFY_ALERT_TOKEN). |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Gatus. These values are serialized to YAML and provided to the container. <https://gatus.io/docs> |

