# n8n Stack

Automates workflows using a visual editor

**Official Documentation & Config Instructions**: <https://docs.n8n.io/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.n8n = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

