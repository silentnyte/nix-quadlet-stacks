# Loki Stack

Aggregates and queries system application logs

**Official Documentation & Config Instructions**: <https://grafana.com/docs/loki/latest/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.loki = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Loki. These values are serialized to YAML and provided to the container. <https://grafana.com/docs/loki/latest/configure/> |

