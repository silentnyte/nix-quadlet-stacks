# Loki Stack

Aggregates and queries system application logs

**Official Documentation & Config Instructions**: <https://grafana.com/docs/loki/latest/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.loki = {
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
| `rules` | `path or YAML 1.1 value` | `{ }` | Loki Ruler LogQL alerting rules configuration structure. Serialized to YAML and mounted via `stack-files` into `/etc/loki/rules/fake/rules.yml`. Override with a custom path to supply an external file. <https://grafana.com/docs/loki/latest/alert/> |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Loki. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://grafana.com/docs/loki/latest/configure/> |

