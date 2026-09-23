# Home Assistant Stack

Controls and automates smart home devices

**Official Documentation & Config Instructions**: <https://www.home-assistant.io/docs/>

## Overview

This stack is configured using `hmStacks.homeassistant` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.homeassistant = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "8123";
};
```

