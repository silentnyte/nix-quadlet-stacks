# Blocky Stack

Proxies DNS requests and blocks ads

**Official Documentation & Config Instructions**: <https://0xerr0r.github.io/blocky/latest/installation/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.blocky = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  settings = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Blocky. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://0xerr0r.github.io/blocky/latest/configuration/> |

