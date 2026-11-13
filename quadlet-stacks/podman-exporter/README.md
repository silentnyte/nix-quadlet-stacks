# Podman Exporter Stack

Exports Podman container metrics

**Official Documentation & Config Instructions**: <https://github.com/containers/prometheus-podman-exporter#prometheus-podman-exporter>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.podman-exporter = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

