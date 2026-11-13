# Prometheus Stack

Collects and stores time-series monitoring metrics

**Official Documentation & Config Instructions**: <https://prometheus.io/docs/introduction/overview/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.prometheus = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  rules = {
      # settings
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
| `rules` | `path or YAML 1.1 value` | `{ }` | Prometheus alerting rules configuration structure. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/> |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Prometheus. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://prometheus.io/docs/prometheus/latest/configuration/configuration/> |

