# Blocky Stack

Proxies DNS requests and blocks ads

**Official Documentation & Config Instructions**: <https://0xerr0r.github.io/blocky/latest/installation/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.blocky = {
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
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Blocky. These values are serialized to YAML and provided to the container. <https://0xerr0r.github.io/blocky/latest/configuration/> |

