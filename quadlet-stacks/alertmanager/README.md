# Alertmanager Stack

Handles and routes alerts

**Official Documentation & Config Instructions**: <https://prometheus.io/docs/prometheus/latest/getting_started/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.alertmanager = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  ntfy = {
    enable = true;
    imageVersion = "x.y.z"; # Replace with desired version tag
    settingsFile = {
        # settings
      };
    tokenFile = config.sops.secrets."alertmanager/token_file".path;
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
| `ntfy.enable` | `bool` | `true` | Whether to enable Forward to ntfy. |
| `ntfy.imageVersion` | `str` | - | The specific container image tag/version to deploy. |
| `ntfy.settingsFile` | `YAML 1.1 value` | `{ }` | Structured configuration settings for alertmanager-ntfy. These values are serialized to YAML and provided to the container. <https://github.com/alexbakker/alertmanager-ntfy/blob/master/config.example.yml> |
| `ntfy.tokenFile` | `null or path` | `null` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. Used as a config file for alertmanager-ntfy. |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Alertmanager. These values are serialized to YAML and provided to the container. <https://prometheus.io/docs/alerting/latest/configuration/> |

