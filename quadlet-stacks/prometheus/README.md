# Prometheus Stack

Collects and stores time-series monitoring metrics

**Official Documentation & Config Instructions**: <https://prometheus.io/docs/introduction/overview/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.prometheus = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  settingsFile = {
      # settings
    };
  settingsRulesFile = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Prometheus. These values are serialized to YAML and provided to the container. <https://prometheus.io/docs/prometheus/latest/configuration/configuration/> |
| `settingsRulesFile` | `YAML 1.1 value` | `None` | Prometheus alerting rules (rules.yml). <https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/> |

