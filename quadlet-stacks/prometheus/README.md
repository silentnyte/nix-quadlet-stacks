# Prometheus Stack

Collects and stores time-series monitoring metrics

**Official Documentation & Config Instructions**: <https://prometheus.io/docs/introduction/overview/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.prometheus = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  hostAlertTier = 5;
  pipelineAlertTier = 5;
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
| `hostAlertTier` | `one of 5, 4, 3, 2, 0` | `5` | Alert promotion/demotion tier (5, 4, 3, 2, 0) for host resource alerting rules. |
| `pipelineAlertTier` | `one of 5, 4, 3, 2, 0` | `5` | Alert promotion/demotion tier (5, 4, 3, 2, 0) for Alloy/Loki log pipeline health rules. |
| `rules` | `path or YAML 1.1 value` | `{ }` | Prometheus alerting rules configuration structure. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/> |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Prometheus. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://prometheus.io/docs/prometheus/latest/configuration/configuration/> |

