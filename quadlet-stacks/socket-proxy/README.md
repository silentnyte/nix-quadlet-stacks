# Socket Proxy Stack

Security proxy for the Docker/Podman Socket

**Official Documentation & Config Instructions**: <https://github.com/wollomatic/socket-proxy>

## Overview

This stack is configured using `hmStacks.socket-proxy` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.socket-proxy = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
};
```

