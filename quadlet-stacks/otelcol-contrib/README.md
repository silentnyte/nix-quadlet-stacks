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
  settings = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `openobserveToken` | `path` | `None` | Path to the base64-encoded OpenObserve admin password secret file. |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for OTel Collector. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://opentelemetry.io/docs/collector/configuration/> |

