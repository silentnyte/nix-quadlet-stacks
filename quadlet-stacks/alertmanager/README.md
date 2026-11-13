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
    settings = {
        # settings
      };
    tokenFile = config.sops.secrets."alertmanager/token_file".path;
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
| `ntfy.enable` | `bool` | `true` | Whether to enable Forward to ntfy. |
| `ntfy.imageVersion` | `str` | - | The specific container image tag/version to deploy. |
| `ntfy.settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for alertmanager-ntfy. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://github.com/alexbakker/alertmanager-ntfy/blob/master/config.example.yml> |
| `ntfy.tokenFile` | `null or path` | `null` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. Used as a config file for alertmanager-ntfy. |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Alertmanager. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://prometheus.io/docs/alerting/latest/configuration/> |

