# n8n Stack

Automates workflows using a visual editor

**Official Documentation & Config Instructions**: <https://docs.n8n.io/>

## Overview

This stack is configured using `hmStacks.n8n` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.n8n = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "5678";
};
```

