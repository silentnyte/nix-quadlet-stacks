# Matter Server Stack

Matter Controller and server implementation in JavaScript

**Official Documentation & Config Instructions**: <https://github.com/matter-js/matterjs-server>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.matter-server = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  extraEnv = {
      # settings
    };
  primaryInterface = "value";
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `extraEnv` | `attrsOf str` | `{ }` | Extra environment variables passed to the container. |
| `primaryInterface` | `null or str` | `null` | Primary network interface for mDNS discovery (PRIMARY_INTERFACE). Prevents mDNS packet routing issues across multiple host network interfaces. |

