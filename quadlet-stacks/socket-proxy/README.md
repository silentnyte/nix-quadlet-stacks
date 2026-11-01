# Socket Proxy Stack

Security proxy for the Docker/Podman Socket

**Official Documentation & Config Instructions**: <https://github.com/wollomatic/socket-proxy>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.socket-proxy = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

