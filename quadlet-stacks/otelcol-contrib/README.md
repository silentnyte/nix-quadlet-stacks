# OTel Collector Stack

Collects and routes telemetry data.

**Official Documentation & Config Instructions**: <https://opentelemetry.io/docs/collector/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.otelcol-contrib = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  openobserveToken = config.sops.secrets."otelcol-contrib/openobserve_token".path;
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `openobserveToken` | `path` | `None` | Path to the base64-encoded OpenObserve admin password secret file. |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for OTel Collector. These values are serialized to YAML and provided to the container. <https://opentelemetry.io/docs/collector/configuration/> |

