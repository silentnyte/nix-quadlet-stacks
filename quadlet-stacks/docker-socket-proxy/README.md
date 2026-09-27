# Docker Socket Proxy Stack

Secures and proxies Docker socket access

**Official Documentation & Config Instructions**: <https://github.com/Tecnativa/docker-socket-proxy>

## Overview

This stack is configured using `hmStacks.docker-socket-proxy` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.docker-socket-proxy = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
};
```

